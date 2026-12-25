defmodule Localize.Locale.CacheSweeper do
  @moduledoc false

  use GenServer

  @table :localize_locale_cache
  @sweep_interval_ms 10_000
  @default_max_entries 1_000

  # The top 50 languages by native speaker population, as the `matched_locale_id`
  # of their CLDR locale. One validated entry of each is kept in a sweep, so
  # however many spellings of a locale callers send, at most 50 entries are
  # kept by this.
  @never_evict MapSet.new([
                 :zh,
                 :es,
                 :en,
                 :hi,
                 :ar,
                 :bn,
                 :pt,
                 :ru,
                 :ja,
                 :pa,
                 :de,
                 :jv,
                 :ko,
                 :fr,
                 :te,
                 :mr,
                 :tr,
                 :ta,
                 :vi,
                 :ur,
                 :it,
                 :th,
                 :gu,
                 :pl,
                 :uk,
                 :ml,
                 :kn,
                 :or,
                 :my,
                 :sw,
                 :su,
                 :ro,
                 :nl,
                 :ha,
                 :az,
                 :si,
                 :hu,
                 :zu,
                 :cs,
                 :el,
                 :sv,
                 :be,
                 :da,
                 :fi,
                 :sk,
                 :no,
                 :he,
                 :id,
                 :ms,
                 :fil
               ])

  def start_link(_options) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  # The state is the random state that chooses which entries a sweep
  # evicts. It is kept here and passed along rather than left to `:rand`'s
  # implicit state, which lives in the process dictionary.
  @impl true
  def init([]) do
    schedule_sweep()
    {:ok, :rand.seed_s(:exsss)}
  end

  @impl true
  def handle_info(:sweep, random_state) do
    random_state = sweep(random_state)
    schedule_sweep()
    {:noreply, random_state}
  end

  defp schedule_sweep do
    Process.send_after(self(), :sweep, @sweep_interval_ms)
  end

  @doc false
  # The entries the locale-validation cache is trimmed to in a sweep, the
  # `:locale_cache_max_entries` setting. `Localize.Locale.Loader` stops
  # adding entries at twice this, so the cache is bounded between sweeps.
  @spec max_entries() :: non_neg_integer()
  def max_entries do
    Application.get_env(:localize, :locale_cache_max_entries, @default_max_entries)
  end

  defp sweep(random_state) do
    if :ets.whereis(@table) == :undefined do
      random_state
    else
      max_entries = max_entries()
      size = :ets.info(@table, :size)

      if size > max_entries do
        evict_random(:ets.first(@table), size - max_entries, %{}, random_state)
      else
        random_state
      end
    end
  end

  defp evict_random(:"$end_of_table", _remaining, _kept, random_state) do
    random_state
  end

  defp evict_random(_key, 0, _kept, random_state) do
    random_state
  end

  defp evict_random(key, remaining, kept, random_state) do
    next_key = :ets.next(@table, key)

    case pinned_locale(key, kept) do
      {:pin, locale_id} ->
        evict_random(next_key, remaining, Map.put(kept, locale_id, true), random_state)

      :evictable ->
        maybe_evict(key, next_key, remaining, kept, random_state)
    end
  end

  # A validated entry of a never-evicted locale, the first of its locale in
  # this sweep. Other entries, including other spellings of the same
  # locale, may be evicted.
  defp pinned_locale(key, kept) do
    case :ets.lookup(@table, key) do
      [{^key, {:ok, %Localize.LanguageTag{matched_locale_id: locale_id}}}] ->
        # The pinned set is keyed by the id.
        # credo:disable-for-next-line Localize.Credo.LocaleIdPassedOn
        pin_once(locale_id, kept)

      _other ->
        :evictable
    end
  end

  defp pin_once(locale_id, kept) do
    if MapSet.member?(@never_evict, locale_id) and not is_map_key(kept, locale_id) do
      {:pin, locale_id}
    else
      :evictable
    end
  end

  defp maybe_evict(key, next_key, remaining, kept, random_state) do
    {draw, random_state} = :rand.uniform_s(random_state)

    if draw < 0.5 do
      # Table is `:protected` and owned by `Localize.Locale.Loader`;
      # delete via the owner. Cast (not call) so the sweeper never
      # blocks the owner's load_and_store handler.
      GenServer.cast(Localize.Locale.Loader, {:cache_evict, key})
      evict_random(next_key, remaining - 1, kept, random_state)
    else
      evict_random(next_key, remaining, kept, random_state)
    end
  end
end
