defmodule Localize.Language do
  @moduledoc """
  Provides language name localization functions built on the
  Unicode CLDR repository.

  Language display names are loaded on demand from the locale
  data provider. Each locale provides localized names for
  hundreds of language codes in one or more forms.

  ## Name alternatives

  CLDR records several names per language, selected with the `:prefer`
  option (`:style` is accepted as an older spelling):

  * `:standard` — the full display name (default).

  * `:short` — a shorter form when available (e.g., "Azeri"
    instead of "Azerbaijani"). Falls back to `:standard`
    when unavailable.

  * `:long` — a longer form when available (e.g., "Mandarin
    Chinese" instead of "Chinese"). Falls back to `:standard`
    when unavailable.

  * `:menu` — a menu-friendly form with the language family
    first, so related languages sort together (e.g., "Chinese,
    Mandarin" instead of "Mandarin Chinese"). Where CLDR gives
    the family and the qualifier separately rather than as one
    string, they are composed: `"ku"` is "Kurdish (Kurmanji)".
    Falls back to `:standard` when unavailable.

  * `:variant` — an alternative variant name (e.g., "Pushto"
    instead of "Pashto"). Falls back to `:standard` when
    unavailable.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.LanguageTag
  alias Localize.Locale.LocaleDisplay

  @preferences [:standard, :short, :long, :menu, :variant]

  # ── Display names ───────────────────────────────────────────

  @doc """
  Returns the localized display name for a language code.

  ### Arguments

  * `language` is a language code string (e.g., `"de"`,
    `"en-GB"`) or a `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  * `:prefer` is one of `:standard`, `:short`, `:long`, `:menu`,
    or `:variant`. The default is `:standard`. If the requested
    name is not available for a language, falls back to
    `:standard`. `:style` is accepted as an older spelling of
    this option.

  * `:fallback` is a boolean. When `true` and the language
    is not found in the specified locale, falls back to the
    default locale. The default is `false`.

  * `:capitalization` is the context the name stands in, as CLDR's
    context transforms case it: `:middle_of_sentence` (the default)
    leaves the name as CLDR writes it, `:begin_sentence` titlecases its
    first word, and `:ui_list_or_menu` or `:stand_alone` case it as the
    display locale's data says, so a French language name is "Français"
    in a menu. See `Localize.ContextTransform`.

  ### Returns

  * `{:ok, name}` where `name` is the localized language name.

  * `{:error, exception}` if the language code is not found
    in the locale.

  ### Examples

      iex> Localize.Language.display_name("de")
      {:ok, "German"}

      iex> Localize.Language.display_name("en-GB", prefer: :short)
      {:ok, "UK English"}

      iex> Localize.Language.display_name("en", locale: :de)
      {:ok, "Englisch"}

      iex> Localize.Language.display_name("pt-BR")
      {:ok, "Brazilian Portuguese"}

      iex> Localize.Language.display_name("ar-SA")
      {:ok, "Arabic"}

      iex> Localize.Language.display_name("ja")
      {:ok, "Japanese"}

  A bare language keeps its own name; an explicit region resolves to
  the region-specific name where CLDR defines one (per TR35 the display
  lookup canonicalizes but does not add likely subtags):

      iex> Localize.Language.display_name("en")
      {:ok, "English"}

      iex> Localize.Language.display_name("en-US")
      {:ok, "American English"}

  """
  @spec display_name(String.t() | LanguageTag.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def display_name(language, options \\ [])

  def display_name(language, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, style} <- LocaleDisplay.preference_from_options(options, @preferences),
         {:ok, fallback} <- validate_fallback(Keyword.get(options, :fallback, false)),
         {:ok, language_tag} <- Localize.validate_locale(language),
         {:ok, display_tag} <- Localize.Locale.display_locale(locale) do
      result =
        case lookup_language(language_tag, display_tag, style) do
          {:ok, _} = result -> result
          {:error, _} = error -> maybe_fallback_lookup(error, fallback, language_tag, style)
        end

      Localize.ContextTransform.capitalize(result, :languages, options, display_tag)
    end
  end

  def display_name(_language, options),
    do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  # When `:fallback` is enabled, retry the lookup against the default
  # locale; otherwise propagate the original error unchanged.
  defp maybe_fallback_lookup(_error, true, language_tag, style) do
    lookup_language(language_tag, Localize.default_locale(), style)
  end

  defp maybe_fallback_lookup(error, false, _language_tag, _style), do: error

  @doc """
  Same as `display_name/2` but raises on error.

  ### Arguments

  * `language` is a language code string (e.g., `"de"`,
    `"en-GB"`) or a `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * See `display_name/2` for the supported options.

  ### Returns

  * The localized language name as a string.

  * Raises an exception if the language code is not found
    in the locale.

  ### Examples

      iex> Localize.Language.display_name!("de")
      "German"

      iex> Localize.Language.display_name!("en-GB", prefer: :short)
      "UK English"

  """
  @spec display_name!(String.t() | LanguageTag.t(), Keyword.t()) :: String.t()
  def display_name!(language, options \\ []) do
    case display_name(language, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  # ── Per-locale language data ─────────────────────────────────

  @doc """
  Returns a sorted list of language codes that have localized
  names in a locale.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  ### Returns

  * `{:ok, codes}` where `codes` is a sorted list of language
    code strings.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, codes} = Localize.Language.languages_for()
      iex> "en" in codes
      true

      iex> {:ok, codes} = Localize.Language.languages_for(locale: :de)
      iex> "en" in codes
      true

  """
  @spec languages_for(Keyword.t()) ::
          {:ok, [String.t()]} | {:error, Exception.t()}
  def languages_for(options \\ [])

  def languages_for(options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.Locale.display_locale(locale),
         {:ok, languages} <- Localize.Locale.get(language_tag, [:languages]) do
      {:ok, languages |> Map.keys() |> Enum.sort()}
    end
  end

  def languages_for(options), do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  @doc """
  Returns a map of language codes to their localized names in a
  locale.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  ### Returns

  * `{:ok, languages_map}` where `languages_map` is a map of
    `%{language_code => %{standard: name, ...}}`.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, languages} = Localize.Language.language_names_for()
      iex> languages["de"]
      %{standard: "German"}

      iex> {:ok, languages} = Localize.Language.language_names_for(locale: :de)
      iex> languages["en"]
      %{standard: "Englisch"}

  """
  @spec language_names_for(Keyword.t()) ::
          {:ok, %{String.t() => map()}} | {:error, Exception.t()}
  def language_names_for(options \\ [])

  def language_names_for(options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.Locale.display_locale(locale) do
      Localize.Locale.get(language_tag, [:languages])
    end
  end

  def language_names_for(options), do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  @doc false
  # A locale's language display names keyed by the subtags of each CLDR code
  # (`display_key/4`), so a tag is looked up by its subtags, never by text
  # built from them: `{:en, nil, :GB, []}` is "British English". Read once
  # per locale and kept in `Localize.FormatCache`.
  @spec names_by_subtags(LanguageTag.t() | atom() | String.t()) ::
          {:ok, %{tuple() => map()}} | {:error, Exception.t()}
  def names_by_subtags(locale) do
    with {:ok, locale_id} <- Localize.Locale.matched_locale_id_from(locale) do
      key = {:localize, :language_names_by_subtags, locale_id}

      case Localize.FormatCache.lookup(key) do
        {:ok, names} -> {:ok, names}
        :miss -> store_names_by_subtags(key, locale_id)
      end
    end
  end

  defp store_names_by_subtags(key, locale_id) do
    with {:ok, languages} <- Localize.Locale.get(locale_id, [:languages]) do
      names =
        for {code, names} <- languages, {:ok, tag} <- [LanguageTag.parse(code)], into: %{} do
          {display_key(tag.language, tag.script, tag.territory, tag.language_variants), names}
        end

      Localize.FormatCache.store(key, names)
      {:ok, names}
    end
  end

  @doc false
  # The key a language display name is found by: the subtags, variants in
  # order.
  @spec display_key(atom(), atom() | nil, atom() | nil, [String.t()]) :: tuple()
  def display_key(language, script, territory, variants \\ []) do
    {language, script, territory, Enum.sort(variants)}
  end

  # ── Private helpers ─────────────────────────────────────────

  defp lookup_language(language_tag, locale_id, style) do
    with {:ok, names} <- names_by_subtags(locale_id) do
      language_tag
      |> candidate_keys()
      |> first_matching_name(names, style)
      |> case do
        {:ok, %{} = menu} ->
          compose_menu_name(menu, locale_id)

        {:ok, _} = result ->
          result

        :error ->
          {:error,
           Localize.UnknownLanguageError.exception(language: language_tag.canonical_locale_id)}
      end
    end
  end

  # TR35 `CoreAndExtension`: use the `menu="core"` value as the name and put
  # the `menu="extension"` value into `localePattern`. Reached only where the
  # locale ships no `alt="menu"` string of its own — 571 of the 2,589 menu
  # entries, across 446 locales, which previously fell back to the
  # unqualified name.
  defp compose_menu_name(%{core: core, extension: extension}, locale_id) do
    with {:ok, display_names} <- Localize.Locale.get(locale_id, [:locale_display_names]) do
      pattern = get_in(display_names, [:locale_display_pattern, :locale_pattern])

      {:ok,
       [core, extension]
       |> Localize.Substitution.substitute(pattern)
       |> List.to_string()}
    end
  end

  # Builds candidate CLDR language keys from the most specific subtag
  # combination to the least, mirroring the CLDR locale display name
  # fallback order used by `Localize.Locale.LocaleDisplay`:
  # lang-script-territory → lang-script → lang-territory → lang. Per
  # TR35 the tie between the two-subtag forms is broken in favour of the
  # subtag matching earlier in the identifier, so `lang-script` is tried
  # before `lang-territory`.
  #
  # The subtags are taken from the canonical-syntax form carried in
  # `canonical_locale_id` — the caller's request with aliases resolved
  # but no likely-subtags added — rather than the maximized struct
  # fields. Per TR35 the display algorithm canonicalizes but does not
  # maximize, so bare `"en"` resolves to "English" (not "American
  # English") while an explicit `"en-GB"` still resolves to "British
  # English". Falls back to the maximized fields when no canonical id is
  # present (e.g. a hand-built tag).
  defp candidate_keys(%LanguageTag{} = tag) do
    {language, script, territory} = display_subtags(tag)

    [
      display_key(language, script, territory),
      display_key(language, script, nil),
      display_key(language, nil, territory),
      display_key(language, nil, nil)
    ]
    |> Enum.uniq()
  end

  defp display_subtags(%LanguageTag{canonical_locale_id: id} = tag) when is_binary(id) do
    case LanguageTag.parse(id) do
      {:ok, %LanguageTag{language: language, script: script, territory: territory}} ->
        {language, script, territory}

      _ ->
        {tag.language, tag.script, tag.territory}
    end
  end

  defp display_subtags(%LanguageTag{} = tag), do: {tag.language, tag.script, tag.territory}

  # Returns the localized name for the first candidate code present in
  # the locale data, honoring the requested style and falling back to
  # the standard style for that same code before moving to the next,
  # less specific, candidate.
  defp first_matching_name([], _languages, _style), do: :error

  defp first_matching_name([key | rest], names, style) do
    case styled_name(names, key, style) do
      {:ok, _name} = result -> result
      :error -> first_matching_name(rest, names, style)
    end
  end

  defp styled_name(names, key, style) do
    case Map.fetch(names, key) do
      {:ok, names} -> resolve_style_with_standard(names, style)
      :error -> :error
    end
  end

  defp resolve_style_with_standard(names, style) do
    case resolve_style(names, style) do
      {:ok, _} = result -> result
      :error -> resolve_style(names, :standard)
    end
  end

  # CLDR ships menu names in two forms, and TR35 treats them as separate
  # parameters. `alt="menu"` is the locale's own composed string and is what
  # `PreferAlt` selects, so it wins where present. Where the locale supplies
  # only the `menu="core"` and `menu="extension"` halves, `CoreAndExtension`
  # applies: the map is returned here and composed by the caller, which has
  # the locale's `localePattern`.
  defp resolve_style(names, :menu) do
    case Map.fetch(names, :menu) do
      {:ok, %{alt: alt}} when is_binary(alt) ->
        {:ok, alt}

      {:ok, %{core: core, extension: extension} = menu}
      when is_binary(core) and is_binary(extension) ->
        {:ok, menu}

      _ ->
        :error
    end
  end

  defp resolve_style(names, style) do
    case Map.fetch(names, style) do
      {:ok, value} when is_binary(value) -> {:ok, value}
      _ -> :error
    end
  end

  # Invalid option values return error tuples like every other input
  # error, so the same failure class always exits through the same
  # channel; the `!` variants raise for all of them uniformly.

  defp validate_fallback(fallback) when is_boolean(fallback), do: {:ok, fallback}

  defp validate_fallback(fallback) do
    {:error,
     Localize.InvalidValueError.exception(
       value: fallback,
       expected: :fallback,
       allowed_values: [true, false]
     )}
  end
end
