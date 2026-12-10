defmodule Localize.Locale.LocaleDisplay do
  @moduledoc """
  Implements the CLDR locale display name algorithm to format
  locale identifiers for presentation.

  This module produces localized, human-readable display names
  for locale identifiers. For example, `"en-US"` can be displayed
  as `"English (United States)"` or `"American English"` depending
  on the display mode.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  # The closed vocabulary of display-name preferences. Every value is a
  # CLDR alternate we actually carry: `:standard` is the unqualified entry,
  # the rest name an `-alt-` variant. Each module declares the subset its
  # own data can supply.
  @known_preferences [:standard, :short, :long, :variant, :stand_alone, :menu]

  @basic_tag_order [:language, :script, :territory, :language_variants]
  @reinstate_subtags [:territory, :script]

  @type display_options :: [
          {:language_display, :standard | :dialect},
          {:key_value_display, :whole | :separate},
          {:prefer, atom()},
          {:locale, atom() | String.t() | Localize.LanguageTag.t()},
          {:capitalization, Localize.ContextTransform.context()}
        ]

  @doc """
  Returns a localized display name for a locale.

  ### Arguments

  * `language_tag` is a `t:Localize.LanguageTag.t/0`, a locale
    name string, or a locale atom.

  * `options` is a keyword list of options.

  ### Options

  * `:language_display` determines if a language is displayed
    in `:standard` format (the default) or `:dialect` format.

  * `:prefer` signals the preferred name for a subtag when
    there are alternatives: `:standard` (the default, the
    unqualified CLDR entry), `:short`, `:long`, `:variant`,
    `:stand_alone` or `:menu`. A subtag with no name for the
    requested preference falls back to its `:standard` name.

  * `:key_value_display` determines how a `-u-` key and value are
    written. `:whole` (the default) writes the value's full name,
    "Gregorian Calendar". `:separate` writes the key's name and the
    value's short `scope="core"` name, "Calendar: Gregorian", and
    writes whole any pair that lacks either name.

  * `:locale` is the locale in which to display the name.
    The default is `:en`. Pass `:root` (or `:und`) to render the
    bare subtag codes rather than translated names, which is what
    TR35 specifies for a locale carrying no display names.

  * `:capitalization` is the context the name stands in, as CLDR's
    context transforms case it: `:middle_of_sentence` (the default)
    leaves the name as CLDR writes it, `:begin_sentence` titlecases its
    first word, and `:ui_list_or_menu` or `:stand_alone` case it as the
    display locale's data says, so a French language name is "Français"
    in a menu. See `Localize.ContextTransform`.

  ### Returns

  * `{:ok, string}` representing a presentation-ready name.

  * `{:error, exception}` if the name cannot be produced.

  ### Examples

      iex> Localize.Locale.LocaleDisplay.display_name("en")
      {:ok, "English"}

      iex> Localize.Locale.LocaleDisplay.display_name("en-US")
      {:ok, "English (United States)"}

      iex> Localize.Locale.LocaleDisplay.display_name("en-US", language_display: :dialect)
      {:ok, "American English"}

      iex> Localize.Locale.LocaleDisplay.display_name("nl-BE", language_display: :dialect)
      {:ok, "Flemish"}

      iex> Localize.Locale.LocaleDisplay.display_name("nl-BE", locale: :root)
      {:ok, "nl (BE)"}

      iex> Localize.Locale.LocaleDisplay.display_name("en-u-ca-gregory")
      {:ok, "English (Gregorian Calendar)"}

      iex> Localize.Locale.LocaleDisplay.display_name("en-u-ca-gregory", key_value_display: :separate)
      {:ok, "English (Calendar: Gregorian)"}

  """
  @spec display_name(Localize.LanguageTag.t() | String.t() | atom(), display_options()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def display_name(locale, options \\ [])

  def display_name(locale, options) when is_keyword_list(options) do
    # Validate/normalize every input through the one canonical path
    # (`Localize.validate_locale/1`), then drive the display off the
    # canonical-syntax subtags carried in `canonical_locale_id`. This
    # keeps a string and an equivalent (maximized) `%LanguageTag{}`
    # rendering identically and prevents likely-subtags from leaking into
    # the output — bare `"en"` is "English", not "English (United States)".
    with {:ok, validated} <- Localize.validate_locale(locale) do
      do_display_name(display_parts(validated), validated, options)
    end
  end

  def display_name(_locale, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  # The parts a display name is written from, as a plain map: the subtags
  # as the caller asked for them rather than the maximized ones the tag
  # holds, its `-u-` and `-t-` extensions, and its other extensions with
  # its private use among them under "x". The tag itself is not changed.
  defp display_parts(%Localize.LanguageTag{} = validated) do
    {language, script, territory, variants} = requested_subtags(validated)

    %{
      language: language,
      script: script,
      territory: territory,
      language_variants: variants,
      locale: validated.locale,
      transform: validated.transform,
      extensions: extensions_with_private_use(validated)
    }
  end

  defp requested_subtags(%Localize.LanguageTag{} = validated) do
    case Localize.LanguageTag.requested_subtags(validated) do
      {:ok, subtags} -> subtags
      {:error, _exception} -> Localize.LanguageTag.subtags_key(validated)
    end
  end

  defp extensions_with_private_use(
         %Localize.LanguageTag{private_use: [_ | _] = private_use} = tag
       ) do
    Map.put_new(tag.extensions, "x", private_use)
  end

  defp extensions_with_private_use(%Localize.LanguageTag{extensions: extensions}) do
    extensions
  end

  defp do_display_name(parts, %Localize.LanguageTag{} = language_tag, options) do
    display_locale = resolve_display_locale(options)
    standard_or_dialect = Keyword.get(options, :language_display, :standard)

    with {:ok, prefer} <- preference_from_options(options, @known_preferences),
         :ok <- validate_language_display(standard_or_dialect),
         :ok <- validate_key_value_display(Keyword.get(options, :key_value_display, :whole)),
         {:ok, display_names} <- load_display_names(display_locale),
         {:ok, matched_tags, language_name} <-
           language_name(parts, language_tag, display_names, prefer, standard_or_dialect) do
      subtag_names =
        parts
        |> subtag_names(@basic_tag_order -- matched_tags, prefer, display_names)
        |> List.flatten()
        |> Enum.map(&replace_nested_brackets(&1, display_names))
        |> join_subtags(display_names)

      extension_names =
        parts
        |> extension_display_names(display_locale, display_names, options)
        |> join_subtags(display_names)

      name = format_display_name(language_name, subtag_names, extension_names, display_names)
      Localize.ContextTransform.capitalize({:ok, name}, :languages, options, display_locale)
    end
  end

  @doc """
  Same as `display_name/2` but raises on error.

  ### Arguments

  * `language_tag` is a `t:Localize.LanguageTag.t/0`, a locale
    name string, or a locale atom.

  * `options` is a keyword list of options.

  ### Options

  * See `display_name/2` for the supported options.

  ### Returns

  * A string representation of the language tag suitable for
    presentation.

  ### Raises

  * Raises an exception if the display name cannot be produced.

  ### Examples

      iex> Localize.Locale.LocaleDisplay.display_name!("en-US")
      "English (United States)"

      iex> Localize.Locale.LocaleDisplay.display_name!("en-US", language_display: :dialect)
      "American English"

  """
  @spec display_name!(Localize.LanguageTag.t() | String.t() | atom(), display_options()) ::
          String.t()
  def display_name!(language_tag, options \\ []) do
    case display_name(language_tag, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  # ── Data Loading ─────────────────────────────────────────────

  defp load_display_names(locale_id) do
    with {:ok, locale_display_names} <- Localize.Locale.get(locale_id, [:locale_display_names]),
         {:ok, languages} <- Localize.Locale.get(locale_id, [:languages]),
         {:ok, languages_by_subtags} <- Localize.Language.names_by_subtags(locale_id),
         {:ok, territories} <- Localize.Locale.get(locale_id, [:territories]),
         {:ok, bracket_replacements} <-
           Localize.Locale.get(locale_id, [:nested_bracket_replacement]) do
      display_names =
        locale_display_names
        |> Map.put(:language, languages)
        |> Map.put(:language_by_subtags, languages_by_subtags)
        |> Map.put(:territory, territories)
        |> Map.put(:nested_bracket_replacement, bracket_replacements)

      {:ok, display_names}
    end
  end

  @doc """
  Returns the localized name for a boolean keyword value.

  Many BCP 47 keyword types are boolean — `ka` (ignore symbols sorting),
  `kb` (reversed accent sorting), `kn` (numeric sorting). Rather than
  translate each separately, CLDR centralizes the two strings in
  `typeValues`, which TR35 intends to be shown beside the key's own name:
  "Ignore Symbols Sorting: On".

  The composition is the caller's — CLDR ships the two strings and the key
  names, but no separator between them.

  ### Arguments

  * `value` is `true`, `false`, or the CLDR spellings `"yes"` and `"no"`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, name}`.

  * `{:error, exception}` if the locale is unknown or ships no `typeValues`.

  ### Examples

      iex> Localize.Locale.LocaleDisplay.type_value_name(true, locale: :en)
      {:ok, "On"}

      iex> Localize.Locale.LocaleDisplay.type_value_name(false, locale: :en)
      {:ok, "Off"}

      iex> Localize.Locale.LocaleDisplay.type_value_name("yes", locale: :de)
      {:ok, "Ein"}

  """
  @spec type_value_name(boolean() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def type_value_name(value, options \\ [])

  def type_value_name(true, options) do
    type_value_name("yes", options)
  end

  def type_value_name(false, options) do
    type_value_name("no", options)
  end

  def type_value_name(value, options) when value in ["yes", "no"] and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    keys = [:locale_display_names, :type_values, value]

    with {:ok, language_tag} <- Localize.Locale.display_locale(locale),
         {:ok, display_names} <- Localize.Locale.get(language_tag, [:locale_display_names]),
         {:ok, type_values} <- found_map(Map.get(display_names, :type_values), locale, keys) do
      found_name(Map.get(type_values, value), locale, keys)
    end
  end

  def type_value_name(_value, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def type_value_name(value, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: value,
       expected: :keyword_value,
       allowed_values: [true, false, "yes", "no"]
     )}
  end

  @doc """
  Returns the localized name of a BCP 47 locale key.

  TR35 uses the key name as the title of a menu whose choices are the
  key's type names — "Calendar", above a list of calendars.

  ### Arguments

  * `key` is a BCP 47 key as an atom or string, in either its short
    form (`:ca`) or CLDR's long form (`:calendar`).

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, name}`.

  * `{:error, exception}` if the locale is unknown or ships no name for
    the key.

  ### Examples

      iex> Localize.Locale.LocaleDisplay.key_name(:ca, locale: :en)
      {:ok, "Calendar"}

      iex> Localize.Locale.LocaleDisplay.key_name(:ms, locale: :de)
      {:ok, "Maßsystem"}

  """
  @spec key_name(atom() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def key_name(key, options \\ [])

  def key_name(key, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    keys = [:locale_display_names, :keys, key]

    with {:ok, language_tag} <- Localize.Locale.display_locale(locale),
         {:ok, display_names} <- Localize.Locale.get(language_tag, [:locale_display_names]),
         {:ok, display_key} <- found_key(key, locale, keys) do
      found_name(get_in(display_names, [:keys, display_key]), locale, keys)
    end
  end

  def key_name(_key, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  @doc """
  Returns the localized name of one of a BCP 47 key's type values.

  ### Arguments

  * `key` is a BCP 47 key as an atom or string, in either its short
    form (`:ca`) or CLDR's long form (`:calendar`).

  * `value` is a type value for that key, in its BCP 47 form (`:gregory`)
    or CLDR's long form (`:gregorian`).

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `:prefer` is `:standard` (the default) for the full name, or `:menu`
    for the short name TR35 pairs with the key name in a menu, the one
    CLDR marks `scope="core"`: "Buddhist" where the full name is
    "Buddhist Calendar".

  ### Returns

  * `{:ok, name}`.

  * `{:error, exception}` if the locale is unknown, or no name exists for
    the key and value at the requested preference.

  ### Examples

      iex> Localize.Locale.LocaleDisplay.type_name(:ca, :buddhist, locale: :en)
      {:ok, "Buddhist Calendar"}

      iex> Localize.Locale.LocaleDisplay.type_name(:ca, :buddhist, locale: :en, prefer: :menu)
      {:ok, "Buddhist"}

      iex> Localize.Locale.LocaleDisplay.type_name(:co, :phonebook, locale: :en)
      {:ok, "Phonebook Sort Order"}

      iex> Localize.Locale.LocaleDisplay.type_name(:ks, :level1, locale: :en, prefer: :menu)
      {:ok, "Base Letters Only"}

  """
  @spec type_name(atom() | String.t(), atom() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def type_name(key, value, options \\ [])

  def type_name(key, value, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    keys = [:locale_display_names, :types, key, value]

    with {:ok, prefer} <- preference_from_options(options, [:standard, :menu]),
         {:ok, language_tag} <- Localize.Locale.display_locale(locale),
         {:ok, display_names} <- Localize.Locale.get(language_tag, [:locale_display_names]),
         {:ok, display_key} <- found_key(key, locale, keys),
         {:ok, type_value} <- found_value(display_key, value, locale, keys) do
      prefer
      |> type_name_for(display_names, display_key, type_value)
      |> found_name(locale, keys)
    end
  end

  def type_name(_key, _value, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp found_name(name, _locale, _keys) when is_binary(name) do
    {:ok, name}
  end

  defp found_name(_absent, locale, keys) do
    {:error, Localize.ItemNotFoundError.exception(locale: locale, keys: keys)}
  end

  # A key or value that is no known atom names nothing in any locale, which is
  # the same answer as a locale that does not carry the name.
  defp found_key(key, locale, keys) do
    case display_key(key) do
      {:ok, display_key} -> {:ok, display_key}
      :error -> {:error, Localize.ItemNotFoundError.exception(locale: locale, keys: keys)}
    end
  end

  # A value is named under its CLDR name, so a BCP 47 value such as
  # `:gregory` or `:level1` names the same type as `:gregorian` or `:primary`.
  defp found_value(display_key, value, locale, keys) do
    case Localize.Locale.LocaleDisplay.U.type_value(display_key, value) do
      {:ok, type_value} -> {:ok, type_value}
      :error -> {:error, Localize.ItemNotFoundError.exception(locale: locale, keys: keys)}
    end
  end

  defp found_map(%{} = map, _locale, _keys) do
    {:ok, map}
  end

  defp found_map(_absent, locale, keys) do
    {:error, Localize.ItemNotFoundError.exception(locale: locale, keys: keys)}
  end

  # The menu name is CLDR's `scope="core"` name for the value. There is no
  # fallback to the full name: a caller asking for this one name is told
  # the locale has none.
  defp type_name_for(:menu, display_names, display_key, value) do
    get_in(display_names, [:core_types, display_key, value])
  end

  defp type_name_for(:standard, display_names, display_key, value) do
    get_in(display_names, [:types, display_key, value])
  end

  # Keys and values arrive from callers, so they are never interned.
  defp display_key(key) when is_atom(key) and not is_nil(key) do
    {:ok, Localize.Locale.LocaleDisplay.U.display_key(key)}
  end

  defp display_key(key) when is_binary(key) do
    case Localize.Utils.Helpers.existing_atom(key) do
      nil -> :error
      atom -> display_key(atom)
    end
  end

  defp display_key(_key) do
    :error
  end

  # ── Language Name Resolution ─────────────────────────────────

  defp language_name(parts, language_tag, display_names, prefer, standard_or_dialect) do
    match_fun = &language_match_fun(&1, &2, :language_by_subtags, prefer, display_names)

    case first_match(parts, match_fun, standard_or_dialect) do
      {matched_tags, name} ->
        {:ok, matched_tags, name}

      nil ->
        code_fallback(parts, language_tag)
    end
  end

  # TR35's code fallback: where no display name exists, the subtag itself
  # stands in for it. Script, territory and variant subtags have always done
  # this (`get_subtag_display/4` ends in `|| value`); the language subtag
  # raised instead, which made a whole class of locale unrenderable rather
  # than rendered plainly.
  #
  # It shows up most starkly in `root`, which by design carries no
  # `localeDisplayNames` at all: CLDR 49 added conformance cases asserting
  # that `nl-BE` displays there as "nl (BE)". Only `:language` is reported as
  # matched, so every other subtag falls through to be rendered separately —
  # which is what puts `(BE)` in the parentheses rather than losing it.
  defp code_fallback(%{language: language}, _language_tag) when not is_nil(language) do
    {:ok, [:language], to_string(language)}
  end

  defp code_fallback(_parts, language_tag) do
    {:error, Localize.LocaleDisplayError.exception(locale: language_tag)}
  end

  defp language_match_fun(key, matched_tags, field, prefer, display_names) do
    cond do
      display_name = get_in(display_names, [field, key, prefer]) ->
        {matched_tags, display_name}

      display_name = get_in(display_names, [field, key, :standard]) ->
        {matched_tags, display_name}

      true ->
        nil
    end
  end

  # ── First Match (locale name specificity cascade) ────────────

  # Tries locale name combinations from most specific to least:
  # lang-script-territory → lang-script → lang-territory → lang
  # Per TR35 the two-subtag tie is broken toward the subtag matching
  # earlier in the identifier, so lang-script precedes lang-territory.

  # `parts` is the plain map `display_parts/1` builds, never a tag.
  defp first_match(parts, match_fun, :dialect) do
    do_first_match(parts, match_fun)
  end

  defp first_match(parts, match_fun, :standard) do
    # Standard mode: temporarily remove territory and script so
    # they're not consumed in the language name and instead appear
    # as subtags (e.g., "English (United States)" not "American English")
    stripped_parts =
      Enum.reduce(@reinstate_subtags, parts, fn key, stripped ->
        Map.put(stripped, key, nil)
      end)

    case do_first_match(stripped_parts, match_fun) do
      {matched_tags, name} ->
        {matched_tags -- @reinstate_subtags, name}

      nil ->
        nil
    end
  end

  defp do_first_match(parts, match_fun) do
    %{language: language, script: script, territory: territory} = parts
    variants = Map.get(parts, :language_variants, [])

    # Try with variants first if present
    if variants != [] do
      try_matches_with_variants(language, script, territory, variants, match_fun) ||
        try_matches(language, script, territory, match_fun)
    else
      try_matches(language, script, territory, match_fun)
    end
  end

  # Each candidate is the subtags its display name is keyed by.
  defp try_matches(language, script, territory, fun) do
    fun.(name_key(language, script, territory), [:language, :script, :territory]) ||
      fun.(name_key(language, script, nil), [:language, :script]) ||
      fun.(name_key(language, nil, territory), [:language, :territory]) ||
      fun.(name_key(language, nil, nil), [:language])
  end

  defp try_matches_with_variants(language, script, territory, variants, fun) do
    fun.(name_key(language, script, territory, variants), [
      :language,
      :script,
      :territory,
      :language_variants
    ]) ||
      fun.(name_key(language, script, nil, variants), [:language, :script, :language_variants]) ||
      fun.(name_key(language, nil, territory, variants), [
        :language,
        :territory,
        :language_variants
      ]) ||
      fun.(name_key(language, nil, nil, variants), [:language, :language_variants])
  end

  defp name_key(language, script, territory, variants \\ []) do
    Localize.Language.display_key(language, script, territory, variants)
  end

  # ── Subtag Display Names ─────────────────────────────────────

  defp subtag_names(_locale, [], _prefer, _display_names) do
    []
  end

  defp subtag_names(locale, subtags, prefer, display_names) do
    subtags
    |> Enum.map(&get_subtag_display(locale, display_names, &1, prefer))
    |> Enum.reject(&empty?/1)
  end

  defp get_subtag_display(locale, display_names, subtag, prefer) do
    case Map.get(locale, subtag) do
      [_ | _] = values ->
        values
        |> Enum.map(&subtag_value_display(display_names, subtag, &1))
        |> Enum.sort()

      nil ->
        nil

      value ->
        get_in(display_names, [subtag, value]) || value
    end
    |> get_display_preference(prefer)
  end

  defp subtag_value_display(display_names, subtag, value) do
    display = get_in(display_names, [subtag, value]) || value

    if display == "FONIPA" do
      "fonipa"
    else
      display
    end
  end

  # ── Extension Display Names ──────────────────────────────────

  defp extension_display_names(parts, locale_id, display_names, options) do
    results = []

    # U extension (locale) — CLDR 48.2: -u- items appear before -t- items
    locale_ext = Map.get(parts, :locale, %{})

    results =
      if locale_ext != %{} and not is_nil(locale_ext) do
        name =
          Localize.Locale.LocaleDisplay.U.display_name(
            locale_ext,
            locale_id,
            display_names,
            options
          )

        if empty?(name) do
          results
        else
          results ++ [name]
        end
      else
        results
      end

    # T extension (transform)
    transform = Map.get(parts, :transform, %{})

    results =
      if transform != %{} and not is_nil(transform) do
        name =
          Localize.Locale.LocaleDisplay.T.display_name(
            transform,
            locale_id,
            display_names,
            options
          )

        if empty?(name) do
          results
        else
          results ++ [name]
        end
      else
        results
      end

    # Other extensions
    extensions = Map.get(parts, :extensions, %{})

    results =
      if extensions != %{} do
        name =
          Localize.Locale.LocaleDisplay.Extension.display_name(
            extensions,
            locale_id,
            display_names
          )

        if empty?(name) do
          results
        else
          results ++ [name]
        end
      else
        results
      end

    results
  end

  # ── Format Assembly ──────────────────────────────────────────

  defp format_display_name(
         %{core: core, extension: extension},
         subtag_names,
         extension_names,
         display_names
       ) do
    format_display_name(core, [extension | subtag_names], extension_names, display_names)
  end

  defp format_display_name(%{alt: alt}, subtag_names, extension_names, display_names) do
    format_display_name(alt, subtag_names, extension_names, display_names)
  end

  defp format_display_name(language_name, [], [], display_names) do
    replace_nested_brackets(language_name, display_names)
  end

  defp format_display_name(language_name, subtag_names, extension_names, display_names) do
    language_name = replace_nested_brackets(language_name, display_names)
    locale_pattern = get_in(display_names, [:locale_display_pattern, :locale_pattern])

    subtags =
      [subtag_names, extension_names]
      |> Enum.reject(&empty?/1)
      |> join_subtags(display_names)

    [language_name, subtags]
    |> Localize.Substitution.substitute(locale_pattern)
    |> List.to_string()
  end

  # ── Helpers ──────────────────────────────────────────────────

  @doc false
  def known_preferences do
    @known_preferences
  end

  # `:style` is the older spelling, kept working in the modules that shipped
  # with it. `:prefer` wins when both are given.
  @doc false
  def preference_option(options) do
    Keyword.get(options, :prefer, Keyword.get(options, :style, :standard))
  end

  # Modules carrying their own error type resolve with `preference_option/1`
  # and validate themselves; this is for the rest.
  @doc false
  def preference_from_options(options, supported) do
    options |> preference_option() |> validate_preference(supported)
  end

  @doc false
  def validate_preference(preference, supported) do
    if preference in supported do
      {:ok, preference}
    else
      {:error,
       Localize.InvalidValueError.exception(
         value: preference,
         expected: :display_preference,
         allowed_values: supported
       )}
    end
  end

  @doc false
  def get_display_preference(nil, _preference) do
    nil
  end

  def get_display_preference(value, _preference) when is_binary(value) do
    value
  end

  def get_display_preference(value, _preference) when is_atom(value) do
    to_string(value)
  end

  def get_display_preference(values, preference) when is_list(values) do
    Enum.map(values, &get_display_preference(&1, preference))
  end

  def get_display_preference(values, preference) when is_map(values) do
    # The last resort has no preference to honour, so any key will do — but it
    # has to be the *same* key every time. `hd(Map.keys(values))` is not:
    # Erlang hashes atom keys by internal reference, so the order a map yields
    # them in depends on when those atoms were created in the VM, and the same
    # locale could display a different name between runs. Sorting first makes
    # the choice arbitrary but stable.
    Map.get(values, preference) || Map.get(values, :standard) ||
      Map.get(values, values |> Map.keys() |> Enum.sort() |> List.first())
  end

  @doc false
  def replace_nested_brackets(value, display_names)

  def replace_nested_brackets(value, display_names) when is_binary(value) do
    replacements = Map.get(display_names, :nested_bracket_replacement, %{})

    if replacements == %{} do
      value
    else
      Enum.reduce(replacements, value, fn {from, to}, acc ->
        String.replace(acc, from, to)
      end)
    end
  end

  def replace_nested_brackets(value, _display_names) do
    value
  end

  @doc false
  def join_field_values([], _display_names) do
    []
  end

  def join_field_values(fields, display_names) do
    join_pattern = get_in(display_names, [:locale_display_pattern, :locale_separator])
    Enum.reduce(fields, &Localize.Substitution.substitute([&2, &1], join_pattern))
  end

  defp join_subtags([], _display_names) do
    []
  end

  defp join_subtags([field], _display_names) do
    [field]
  end

  defp join_subtags(fields, display_names) do
    join_pattern = get_in(display_names, [:locale_display_pattern, :locale_separator])
    Enum.reduce(fields, &Localize.Substitution.substitute([&2, &1], join_pattern))
  end

  defp validate_language_display(style) when style in [:standard, :dialect] do
    :ok
  end

  defp validate_language_display(invalid) do
    {:error,
     Localize.InvalidValueError.exception(
       value: invalid,
       expected: ":standard or :dialect"
     )}
  end

  defp validate_key_value_display(style) when style in [:whole, :separate] do
    :ok
  end

  defp validate_key_value_display(invalid) do
    {:error,
     Localize.InvalidValueError.exception(
       value: invalid,
       expected: ":whole or :separate"
     )}
  end

  # The display locale as a tag, so every display-name read below costs no
  # further locale resolution, falling back to `:en` if the locale is
  # unresolvable so that display formatting itself never raises on bad
  # input. The fallback is the bare id: the reads take a locale in any form,
  # and an input that did not resolve is not worth a second resolution.
  defp resolve_display_locale(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    case Localize.Locale.display_locale(locale) do
      {:ok, language_tag} -> language_tag
      {:error, _unresolvable} -> :en
    end
  end

  defp empty?(nil) do
    true
  end

  defp empty?([]) do
    true
  end

  defp empty?("") do
    true
  end

  defp empty?(%{} = map) when map == %{} do
    true
  end

  defp empty?(_) do
    false
  end
end
