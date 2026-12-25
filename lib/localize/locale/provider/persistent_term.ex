defmodule Localize.Locale.Provider.PersistentTerm do
  @moduledoc """
  A locale data provider that stores locale data in `:persistent_term`.

  This provider loads CLDR locale data from `.etf` files in the
  `priv/localize/locales/` directory and caches it in `:persistent_term`
  for fast, concurrent access without copying.

  """

  @behaviour Localize.Locale.Provider

  alias Localize.Locale.Provider.Cache

  @env Mix.env()

  @doc """
  Loads locale data for the given locale.

  Locale data is resolved in the following order:

  1. If a fresh copy is present in the on-disk cache
     (see `Localize.Locale.Provider.Cache`), it is returned.

  2. In `:dev` and `:test` environments, the locale is generated
     from the CLDR sources via
     `Localize.Data.Locale.generate_and_transform/1` when the
     recorded sources are present (see `Localize.Data.sources_available?/0`),
     and downloaded as in step 3 when they are not.

  3. Otherwise, the locale is downloaded via
     `Localize.Locale.Provider.download_locale/1`, written to the
     cache, decoded, and returned.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, locale_data}` where `locale_data` is a map of the locale's
    CLDR data.

  * `{:error, exception}` if the locale data cannot be obtained.

  ### Examples

      iex> {:ok, data} = Localize.Locale.Provider.PersistentTerm.load(:en)
      iex> is_map(data.delimiters)
      true

  """
  @impl Localize.Locale.Provider
  @dialyzer {:nowarn_function, load: 1}
  @spec load(atom() | Localize.LanguageTag.t()) ::
          {:ok, map()} | {:error, Exception.t()}
  def load(locale) do
    # `matched_locale_id_from/1` validates and canonicalises non-CLDR forms
    # like `:"pt-BR"` (→ `:pt`), so the cache lookup and any
    # subsequent download/generation work directly on the canonical
    # id. `load_miss/2`'s second arg used to carry the raw input for
    # `to_string/1` reasons; with canonicalisation done upstream the
    # canonical id serves that role too.
    with {:ok, locale_id} <- matched_locale_id_from(locale) do
      case Cache.get(locale_id) do
        {:ok, locale_data} -> {:ok, locale_data}
        {:error, cache_error} -> load_miss(locale_id, locale_id, cache_error)
      end
    end
  end

  if @env in [:dev, :test] do
    # Generating from the sources is how a pipeline change is seen before its
    # data reaches the CDN. A checkout without them — CI, or a machine that
    # has never fetched them — downloads instead, as production does.
    defp load_miss(locale_id, locale, _cache_error) do
      if Localize.Data.sources_available?() do
        locale_string = to_string(locale)
        locale_data = Localize.Data.Locale.generate_and_transform(locale_string)
        {:ok, locale_data}
      else
        download_and_cache(locale_id)
      end
    end
  else
    defp load_miss(locale_id, _locale, cache_error) do
      if Localize.Locale.Provider.allow_download?(__MODULE__) do
        download_and_cache(locale_id)
      else
        {:error, cache_miss_reason(locale_id, cache_error)}
      end
    end

    # Without downloads there is no way to refresh the cache, so the
    # cache error *is* the outcome. A stale cached locale reports
    # staleness (the file exists but predates this release's data);
    # anything else reports the file as absent.
    defp cache_miss_reason(_locale_id, %Localize.LocaleIsStaleError{} = stale) do
      stale
    end

    defp cache_miss_reason(locale_id, _cache_error) do
      Localize.LocaleNotFoundInCacheError.exception(
        locale_id: locale_id,
        path: Cache.path(locale_id)
      )
    end
  end

  defp download_and_cache(locale_id) do
    case Localize.Locale.Provider.download_locale(locale_id) do
      {:ok, binary} ->
        _ = Cache.store(locale_id, binary)
        {:ok, :erlang.binary_to_term(binary)}

      {:error, exception} ->
        {:error, exception}
    end
  end

  @doc """
  Stores locale data in `:persistent_term`.

  ### Arguments

  * `locale_id` is a locale identifier atom.

  * `locale_data` is a map of locale data to store.

  ### Returns

  * `:ok`.

  * `{:error, %Localize.LiteralMemoryError{}}` where the VM reports that
    its literal memory, where `:persistent_term` keeps its terms, has no
    room for the locale: keeping it would stop the VM. A VM started with a
    larger literal area, `+MIscs` and its size in megabytes, holds more.

  ### Examples

      iex> {:ok, data} = Localize.Locale.Provider.PersistentTerm.load(:en)
      iex> Localize.Locale.Provider.PersistentTerm.store(:en, data)
      :ok

  """
  @impl Localize.Locale.Provider
  @spec store(atom(), map()) :: :ok | {:error, Exception.t()}
  def store(locale_id, locale_data) do
    Localize.LiteralMemory.put(
      locale_key(locale_id),
      locale_data,
      "the locale " <> inspect(locale_id)
    )
  end

  @doc """
  Returns whether locale data has been loaded into `:persistent_term`.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `true` if the locale data is stored in `:persistent_term`.

  * `false` otherwise.

  ### Examples

      iex> {:ok, data} = Localize.Locale.Provider.PersistentTerm.load(:en)
      iex> :ok = Localize.Locale.Provider.PersistentTerm.store(:en, data)
      iex> Localize.Locale.Provider.PersistentTerm.loaded?(:en)
      true

  """
  @impl Localize.Locale.Provider
  @spec loaded?(atom() | Localize.LanguageTag.t()) :: boolean()
  def loaded?(%Localize.LanguageTag{matched_locale_id: locale_id})
      when not is_nil(locale_id) do
    # The store is keyed by the id.
    # credo:disable-for-next-line Localize.Credo.LocaleIdPassedOn
    !!:persistent_term.get(locale_key(locale_id), nil)
  end

  def loaded?(locale) do
    case matched_locale_id_from(locale) do
      {:ok, locale_id} -> !!:persistent_term.get(locale_key(locale_id), nil)
      {:error, _} -> false
    end
  end

  @doc """
  Retrieves a value from locale data stored in `:persistent_term`.

  Navigates the locale data map using the provided list of keys.
  When the `:fallback` option is `true` and the key path is not
  found, parent locales are searched according to the CLDR locale
  inheritance chain.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  * `keys` is a list of keys to traverse in the locale data map. An
    empty list is the locale's data itself.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:fallback` is a boolean. When `true`, parent locales are
    searched if the key path is not found in the requested locale.
    The default is `false`.

  ### Returns

  * `{:ok, value}` if the key path resolves to a value.

  * `{:error, reason}` if the key path cannot be resolved.

  ### Examples

      iex> {:ok, data} = Localize.Locale.Provider.PersistentTerm.load(:en)
      iex> :ok = Localize.Locale.Provider.PersistentTerm.store(:en, data)
      iex> Localize.Locale.Provider.PersistentTerm.get(:en, [:delimiters, :quotation_start])
      {:ok, %{default: "“", variant: "‘"}}

  """
  @impl Localize.Locale.Provider
  @spec get(atom() | Localize.LanguageTag.t(), list(), Keyword.t()) ::
          {:ok, term()} | {:error, Exception.t()}
  def get(locale, keys, options \\ [])

  # `:inflection` is a locale-data category stored in its own
  # per-locale `:persistent_term` term (see `Localize.Inflection.Data`),
  # reached here so inflection reads ride the same provider entry point
  # as CLDR data — with the same fallback and on-demand download, via
  # `Localize.Inflection.Locale.resolve/1`. It is access-routing, not a
  # sub-key of the CLDR term. A custom provider can intercept
  # `[:inflection | _]` to override inflection data and delegate the
  # rest here.
  def get(locale, [:inflection | rest], _options) do
    with {:ok, resolved} <- Localize.Inflection.Locale.resolve(locale),
         :ok <- Localize.Inflection.Data.ensure_loaded(resolved) do
      data = Localize.Inflection.Data.metadata!(resolved)
      get_item(item_at(data, rest), resolved, [:inflection | rest])
    end
  end

  # A validated locale is a tag whose `:matched_locale_id` is a locale id or nil,
  # so the id is read out of it rather than derived. The plumbing of one
  # `Localize.Locale.get/3` used to derive it three times — here, in
  # `loaded?/1` and in the loader — and a date format makes 20 of those.
  def get(%Localize.LanguageTag{matched_locale_id: locale_id}, keys, _options)
      when not is_nil(locale_id) and is_list(keys) do
    # The store is keyed by the id.
    # credo:disable-for-next-line Localize.Credo.LocaleIdPassedOn
    read_item(locale_id, keys)
  end

  def get(locale, keys, _options) when is_list(keys) do
    with {:ok, locale_id} <- matched_locale_id_from(locale) do
      read_item(locale_id, keys)
    end
  end

  def get(_locale, keys, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(keys, "a list of keys")}
  end

  defp read_item(locale_id, keys) do
    case :persistent_term.get(locale_key(locale_id), :localize_locale_not_loaded) do
      :localize_locale_not_loaded ->
        {:error, Localize.ItemNotFoundError.exception(locale: locale_id, keys: keys)}

      locale_data ->
        get_item(item_at(locale_data, keys), locale_id, keys)
    end
  end

  defp get_item(nil, locale_id, keys) do
    {:error, Localize.ItemNotFoundError.exception(locale: locale_id, keys: keys)}
  end

  defp get_item(item, _locale_id, _keys) do
    {:ok, item}
  end

  # The value a key path leads to, or nil where it leads nowhere. No keys is
  # the data itself. A key below a value that is not a map or a keyword list
  # (a string, an atom, a struct) leads nowhere; `get_in/2` raised there,
  # and on an empty key list.
  defp item_at(value, []) do
    value
  end

  defp item_at(%{} = map, [key | rest]) do
    item_at(Map.get(map, key), rest)
  end

  defp item_at(list, [key | rest]) when is_list(list) and is_atom(key) do
    case List.keyfind(list, key, 0) do
      {^key, value} -> item_at(value, rest)
      nil -> nil
    end
  end

  defp item_at(_value, [_key | _rest]) do
    nil
  end

  # ── Helpers ──────────────────────────────────────────────────

  # A CLDR locale id names its own data; see
  # `Localize.Locale.data_load_locale_id/1`.
  defp matched_locale_id_from(locale) do
    Localize.Locale.data_load_locale_id(locale)
  end

  defp locale_key(locale_id) do
    {:localize, locale_id}
  end
end
