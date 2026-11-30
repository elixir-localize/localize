defmodule Localize.Locale.Loader do
  # A GenServer that serializes locale data loading to prevent
  # race conditions.
  #
  # When multiple processes request the same locale concurrently,
  # the first request triggers the load and subsequent requests
  # wait for it to complete. This avoids duplicate loads and
  # redundant `:persistent_term.put/2` calls (each of which
  # triggers a global GC).
  #
  # The server is started as part of the `Localize` supervision
  # tree. All locale loading goes through `load_and_store/2` which
  # delegates to this server.
  #
  @moduledoc false

  use GenServer

  # ── Public API ────────────────────────────────────────────────

  @doc """
  Starts the loader GenServer.

  """
  def start_link(options \\ []) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @doc """
  Loads and stores locale data, serialized through the GenServer.

  If the locale is already loaded, returns `:ok` immediately
  without contacting the server. Otherwise, delegates to the
  GenServer which ensures only one load per locale occurs.

  ### Arguments

  * `locale` is a locale identifier atom or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:provider` is the module implementing `Localize.Locale.Provider`
    to use. The default is `Localize.Locale.default_provider/0`.

  ### Returns

  * `:ok` on success.

  * `{:error, exception}` if the locale data could not be loaded.

  """
  @spec load_and_store(Localize.Locale.Provider.locale(), Keyword.t()) ::
          :ok | {:error, Exception.t()}
  def load_and_store(locale, options \\ [])

  # A validated locale is a tag whose `:matched_locale_id` is a locale id or nil,
  # so the id is read out of it and the tag is what the provider is asked
  # with: nothing here derives a locale a second time.
  def load_and_store(%Localize.LanguageTag{matched_locale_id: locale_id} = locale, options)
      when not is_nil(locale_id) do
    provider = Keyword.get(options, :provider, Localize.Locale.default_provider())

    with :ok <- Localize.Locale.validate_provider(provider) do
      if provider.loaded?(locale) do
        :ok
      else
        GenServer.call(__MODULE__, {:load_and_store, locale_id, provider}, :infinity)
      end
    end
  end

  def load_and_store(locale, options) do
    provider = Keyword.get(options, :provider, Localize.Locale.default_provider())

    with :ok <- Localize.Locale.validate_provider(provider),
         {:ok, locale_id} <- Localize.Locale.data_load_locale_id(locale) do
      load_and_store_resolved(locale_id, provider)
    end
  end

  @doc false
  # The same work for a locale already resolved to a CLDR locale id, which
  # `Localize.Locale.get/3` has done at its own boundary. Validation happens
  # once, where the caller enters the library, and every step below trusts
  # the id: deriving it again cost about 485 ns a time, three times for each
  # of the 20 lookups one `Localize.Interval.to_string/3` makes.
  @spec load_and_store_resolved(atom(), module()) :: :ok | {:error, Exception.t()}
  def load_and_store_resolved(locale_id, provider) when is_atom(locale_id) do
    if provider.loaded?(locale_id) do
      :ok
    else
      GenServer.call(__MODULE__, {:load_and_store, locale_id, provider}, :infinity)
    end
  end

  @doc """
  Clears the locale validation cache.

  This is called when the supported locales change to ensure
  stale resolutions are not returned.

  """
  @spec clear_locale_cache() :: :ok
  def clear_locale_cache do
    GenServer.call(__MODULE__, :clear_locale_cache)
  end

  # ── GenServer callbacks ───────────────────────────────────────

  @impl GenServer
  def init(_options) do
    # Own the locale-validation cache so non-owner processes cannot
    # write to or delete from it. The table is `:protected`: any
    # process can read directly via `:ets.lookup/2`, but writes go
    # through this GenServer (see `cache_store/1` and `clear_cache/0`).
    # It also keeps each locale's RBNF lookup chain, which depends on the
    # supported locales as a validation does, so one clear forgets both
    # when they change.
    if :ets.whereis(:localize_locale_cache) == :undefined do
      :ets.new(:localize_locale_cache, [
        :set,
        :protected,
        :named_table,
        read_concurrency: true
      ])
    end

    {:ok, %{}}
  end

  @doc """
  Looks a key up in the locale-validation cache, which any process reads
  directly.

  """
  @spec cache_lookup(term()) :: {:ok, term()} | :miss
  def cache_lookup(key) do
    if :ets.whereis(:localize_locale_cache) == :undefined do
      :miss
    else
      case :ets.lookup(:localize_locale_cache, key) do
        [{^key, value}] -> {:ok, value}
        [] -> :miss
      end
    end
  end

  @doc """
  Inserts a `{cache_key, value}` pair into the locale-validation cache
  via the owner GenServer.

  Sent as a `cast/2` so the hot path never blocks on the owner's
  mailbox, and so a write originating *inside* the owner (e.g. when
  `validate_locale/1` is called transitively from
  `handle_call({:load_and_store, ...})`) cannot deadlock. Eventual-
  consistency is acceptable for a cache: a write that hasn't landed
  yet just looks like a miss, which triggers a recompute.

  """
  @spec cache_store({term(), term()}) :: :ok
  def cache_store({_key, _value} = entry) do
    if Process.whereis(__MODULE__) do
      GenServer.cast(__MODULE__, {:cache_store, entry})
    else
      :ok
    end
  end

  @doc """
  Clears all entries from the locale-validation cache via the owner.

  """
  @spec clear_cache() :: :ok
  # The owner clears the table itself when it is the caller, as it is when
  # resolving the default locale while loading a locale: a call to itself
  # would wait for ever.
  def clear_cache do
    owner = Process.whereis(__MODULE__)

    cond do
      is_nil(owner) -> :ok
      owner == self() -> delete_locale_cache()
      true -> GenServer.call(__MODULE__, :clear_locale_cache)
    end
  end

  @impl GenServer
  def handle_call(:clear_locale_cache, _from, state) do
    {:reply, delete_locale_cache(), state}
  end

  @impl GenServer
  def handle_call({:load_and_store, locale, provider}, _from, state) do
    # Double-check inside the serialized context — another
    # request may have loaded it while we were queued.
    result =
      if provider.loaded?(locale) do
        :ok
      else
        isolated_load_and_store(provider, locale)
      end

    {:reply, result, state}
  end

  @impl GenServer
  def handle_cast({:cache_store, {key, value}}, state) do
    if room_in_locale_cache?() do
      :ets.insert(:localize_locale_cache, {key, value})
    end

    {:noreply, state}
  end

  @impl GenServer
  def handle_cast({:cache_evict, key}, state) do
    if :ets.whereis(:localize_locale_cache) != :undefined do
      :ets.delete(:localize_locale_cache, key)
    end

    {:noreply, state}
  end

  # `provider.load/1` can reach data generation code that raises for a
  # locale it cannot build. The load runs in a process of its own, so a
  # raise there comes back as an error instead of taking this server —
  # and every later load — down with it.
  defp isolated_load_and_store(provider, locale) do
    load = fn -> Localize.Locale.Provider.load_with_fallback(provider, locale) end

    case Localize.Utils.Helpers.run_isolated(load) do
      {:ok, {:ok, locale_data, resolved_locale_id}} ->
        # Store under the *requested* locale id, not the resolved
        # fallback id. This is the behaviour of 0.29 — see
        # `test/localize/locale/loader_fallback_test.exs` and
        # issue #26. Storing under the resolved id meant that
        # subsequent `provider.get(requested_locale, _)` calls
        # missed the in-memory fallback data, surfacing as a
        # spurious `ItemNotFoundError` even though the data was
        # already loaded.
        #
        # `:name` keeps the id of the locale the data belongs to, so that
        # language rules follow the data rather than the request — see
        # `Localize.Locale.data_locale_id/1`.
        provider.store(locale, Map.put(locale_data, :name, resolved_locale_id))

      {:ok, {:error, _reason} = error} ->
        error

      {:error, _exception} = error ->
        error
    end
  end

  # The cache is keyed by the caller's input as given, and variants,
  # private use and extensions make the valid inputs unbounded. The
  # sweeper trims it every 10 seconds, but between sweeps a stream of
  # distinct locales (an `Accept-Language` header an attacker controls)
  # grew it by about 560 bytes each without limit. No entry is added once
  # it holds twice the sweeper's limit: such a locale is validated without
  # being cached, which costs about 40 µs. The table's size is
  # `:undefined` when it does not exist.
  defp room_in_locale_cache? do
    size = :ets.info(:localize_locale_cache, :size)
    is_integer(size) and size < locale_cache_limit()
  end

  @doc false
  # The most entries the locale-validation cache holds.
  @spec locale_cache_limit() :: non_neg_integer()
  def locale_cache_limit do
    2 * Localize.Locale.CacheSweeper.max_entries()
  end

  defp delete_locale_cache do
    table = :localize_locale_cache

    if :ets.whereis(table) != :undefined do
      :ets.delete_all_objects(table)
    end

    :ok
  end
end
