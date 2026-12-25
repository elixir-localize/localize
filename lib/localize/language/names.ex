defmodule Localize.Language.Names do
  @moduledoc false

  # Finds a locale's display names for a language by the subtags of the
  # language, so a tag is looked up by its subtags and never by text built
  # from them: `{:en, nil, :GB, []}` is "British English".
  #
  # A locale's data keys its names by CLDR's code for the language, such as
  # "en-GB". The codes that English names are parsed when Localize is
  # compiled, so finding one copies nothing: a module's literals are shared,
  # as is the locale data. Keeping a map of all of a locale's names in
  # `Localize.FormatCache` instead copied the whole map, some 670 names, out
  # of ETS for each name asked for.
  #
  # Few codes are named in a locale and not in English ("az-Arab", "apc").
  # Those a locale has are found once and kept in `Localize.FormatCache`;
  # most locales have none.

  alias Localize.LanguageTag

  @external_resource Application.app_dir(:localize, "priv/localize/locales/en.etf")

  @codes (
           path = Application.app_dir(:localize, "priv/localize/locales/en.etf")

           languages =
             if File.exists?(path) do
               path
               |> File.read!()
               |> :erlang.binary_to_term()
               |> Map.get(:languages, %{})
             else
               %{}
             end

           for {code, _names} <- languages, {:ok, tag} <- [LanguageTag.parse(code)], into: %{} do
             {language, script, territory, variants} = LanguageTag.subtags_key(tag)
             {{language, script, territory, Enum.sort(variants)}, code}
           end
         )

  @typedoc "The subtags a name is found by, the variants in order."
  @type key :: {atom(), atom() | nil, atom() | nil, [String.t()]}

  @typedoc "A locale's names by code, and its codes that English does not name."
  @type t :: {%{String.t() => map()}, %{key() => String.t()}}

  @doc """
  Returns the language names of a locale, to be read with `fetch/2`.

  ### Arguments

  * `locale` is a validated `t:Localize.LanguageTag.t/0` or a locale id.

  ### Returns

  * `{:ok, names}`, or

  * `{:error, exception}` if the locale's data cannot be loaded.

  """
  @spec for_locale(LanguageTag.t() | atom()) :: {:ok, t()} | {:error, Exception.t()}
  def for_locale(locale) do
    with {:ok, languages} <- Localize.Locale.get(locale, [:languages]),
         {:ok, other_codes} <- other_codes(locale, languages) do
      {:ok, {languages, other_codes}}
    end
  end

  @doc """
  Returns the names a locale has for the subtags of a language.

  ### Arguments

  * `names` is returned by `for_locale/1`.

  * `key` is returned by `key/4`.

  ### Returns

  * `{:ok, names}` where `names` is a map of the forms of the name, or

  * `:error` if the locale has no name for exactly those subtags.

  """
  @spec fetch(t(), key()) :: {:ok, map()} | :error
  def fetch({languages, other_codes}, key) do
    case @codes do
      %{^key => code} -> Map.fetch(languages, code)
      _not_named_in_english -> fetch_other(languages, other_codes, key)
    end
  end

  @doc """
  Returns the key a language's names are found by.

  ### Arguments

  * `language`, `script` and `territory` are subtags as atoms, the last two
    `nil` when absent.

  * `variants` is a list of variant subtags in any order.

  ### Returns

  * The key `fetch/2` takes.

  """
  @spec key(atom(), atom() | nil, atom() | nil, [String.t()]) :: key()
  def key(language, script, territory, variants \\ []) do
    {language, script, territory, Enum.sort(variants)}
  end

  defp fetch_other(languages, other_codes, key) do
    case other_codes do
      %{^key => code} -> Map.fetch(languages, code)
      _not_named -> :error
    end
  end

  defp other_codes(locale, languages) do
    with {:ok, locale_id} <- Localize.Locale.matched_locale_id_from(locale) do
      key = {:localize, :other_language_codes, locale_id}

      case Localize.FormatCache.lookup(key) do
        {:ok, codes} -> {:ok, codes}
        :miss -> {:ok, store_other_codes(key, languages)}
      end
    end
  end

  defp store_other_codes(cache_key, languages) do
    codes =
      for {code, _names} <- languages,
          {:ok, tag} <- [LanguageTag.parse(code)],
          key = key(tag.language, tag.script, tag.territory, tag.language_variants),
          not is_map_key(@codes, key),
          into: %{} do
        {key, code}
      end

    Localize.FormatCache.store(cache_key, codes)
    codes
  end
end
