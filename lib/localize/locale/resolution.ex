defmodule Localize.Locale.Resolution do
  @moduledoc false

  # TR35's locale resolution as pure functions over the tables they read:
  # Add and Remove Likely Subtags, a locale's parent, and the
  # resource-bundle lookup. `Localize.LanguageTag` and
  # `Localize.Locale.Inheritance` read the tables and call these, so the
  # algorithms can be stated and proven for every table that meets an
  # invariant, not only for the data CLDR ships (plans/formal-verification.md).
  #
  # Nothing here reads data, caches or calls back into `LanguageTag` or
  # `Inheritance`. The short candidate lists are walked by explicit
  # recursion rather than `Enum`, so a law over these functions never
  # reaches the `Enumerable` protocol.
  #
  # The likely subtags table is CLDR's, as `Localize.SupplementalData`
  # loads it: keyed by `{language, script, region}` subtag text, `nil` for
  # an absent part, with values `%{language: text, script: atom,
  # territory: atom}`.

  @root {:und, nil, nil, []}

  @typedoc "A language, script and territory, each `nil` when absent."
  @type triple :: {atom() | nil, atom() | nil, atom() | nil}

  @typedoc "A locale's subtags, as `Localize.LanguageTag.subtags_key/1` gives them."
  @type subtags :: {atom(), atom() | nil, atom() | nil, [String.t()]}

  @typedoc "CLDR's likely subtags, keyed by subtag text."
  @type likely_subtags :: %{
          {String.t(), String.t() | nil, String.t() | nil} => %{
            language: String.t(),
            script: atom(),
            territory: atom()
          }
        }

  @typedoc "A component's `parentLocales`, child and parent as subtags."
  @type parent_locales :: %{subtags() => subtags()}

  @typedoc "Each CLDR locale's subtags mapped to its locale id."
  @type index :: %{subtags() => atom()}

  @doc false
  # The root's subtags.
  @spec root() :: {:und, nil, nil, []}
  def root do
    @root
  end

  @doc false
  # TR35's Add Likely Subtags on a language, script and territory: the
  # subtags given are kept and the missing ones filled in from the likely
  # subtags. `:no_data` for a language with no likely subtags, which keeps
  # what it has, and `:error` for `und` with none.
  @spec maximize(triple(), likely_subtags()) :: {:ok, triple()} | :no_data | :error
  def maximize({language, script, territory}, likely_subtags) do
    language = language || :und
    script = strip_sentinel(script, :Zzzz)
    territory = strip_sentinel(territory, :ZZ)

    if language != :und and not is_nil(script) and not is_nil(territory) do
      {:ok, {language, script, territory}}
    else
      likely_subtags_for(language, script, territory, likely_subtags)
    end
  end

  defp likely_subtags_for(language, script, territory, likely_subtags) do
    candidates = candidates(Atom.to_string(language), subtag_text(script), subtag_text(territory))

    case first_match(candidates, likely_subtags) do
      {:ok, matched} ->
        {:ok,
         {likely_language(language, matched.language), script || to_atom(matched.script),
          territory || to_atom(matched.territory)}}

      :error when language != :und ->
        :no_data

      :error ->
        :error
    end
  end

  # Per TR35 (Likely Subtags, Lookup) the candidates for a language other
  # than `und` are that language's only: falling back to the `und` entries
  # for an unmatched language would fabricate subtags. CLDR's test data
  # marks `qaa-Cyrl` as FAIL, not `qaa-Cyrl-RU` by way of `und-Cyrl`.
  defp candidates(language, script, region) do
    [
      {language, script, region},
      {language, script, nil},
      {language, nil, region},
      {language, nil, nil}
    ]
  end

  defp first_match([], _likely_subtags) do
    :error
  end

  defp first_match([key | keys], likely_subtags) do
    case Map.fetch(likely_subtags, key) do
      {:ok, matched} -> {:ok, matched}
      :error -> first_match(keys, likely_subtags)
    end
  end

  defp likely_language(:und, matched_language) do
    to_atom(matched_language)
  end

  defp likely_language(language, _matched_language) do
    language
  end

  @doc false
  # TR35's Remove Likely Subtags on a language, script and territory: of
  # the language alone, then the language with its script or with its
  # territory in the order `favor` gives, the first that adds back to the
  # same maximized subtags, else the maximized subtags themselves.
  @spec minimize(triple(), :script | :region, likely_subtags()) ::
          {:ok, triple()} | :no_data | :error
  def minimize(subtags, favor, likely_subtags) do
    with {:ok, {language, script, territory} = maximized} <- maximize(subtags, likely_subtags) do
      trials = [{language, nil, nil} | favored_trials(language, script, territory, favor)]
      {:ok, first_round_trip(trials, maximized, likely_subtags)}
    end
  end

  defp favored_trials(language, script, territory, :script) do
    [{language, script, nil}, {language, nil, territory}]
  end

  defp favored_trials(language, script, territory, :region) do
    [{language, nil, territory}, {language, script, nil}]
  end

  defp first_round_trip([], maximized, _likely_subtags) do
    maximized
  end

  defp first_round_trip([trial | trials], maximized, likely_subtags) do
    if maximize(trial, likely_subtags) == {:ok, maximized} do
      trial
    else
      first_round_trip(trials, maximized, likely_subtags)
    end
  end

  @doc false
  # The script likely subtags give a language, in a territory where one is
  # given (`sr` in `RO` is `Latn`), or `nil` where they give none.
  @spec likely_script(atom(), atom() | nil, likely_subtags()) :: atom() | nil
  def likely_script(language, territory, likely_subtags) do
    keys = likely_script_keys(Atom.to_string(language), territory)

    case first_match(keys, likely_subtags) do
      {:ok, %{script: script}} -> script
      :error -> nil
    end
  end

  defp likely_script_keys(language, nil) do
    [{language, nil, nil}]
  end

  defp likely_script_keys(language, territory) do
    [{language, nil, Atom.to_string(territory)}, {language, nil, nil}]
  end

  @doc false
  # The language likely subtags give `und` in a territory (`und-LT` is
  # `lt`), or `nil` where they give none.
  @spec territory_language(atom(), likely_subtags()) :: atom() | nil
  def territory_language(territory, likely_subtags) do
    case Map.fetch(likely_subtags, {"und", nil, Atom.to_string(territory)}) do
      {:ok, %{language: language}} -> to_atom(language)
      :error -> nil
    end
  end

  @doc false
  # TR35's parent of a locale's subtags: the component's `parentLocales`,
  # then for the main component the non-likely-script rule, then
  # truncation. The root's parent is the root; callers stop there.
  @spec parent(subtags(), atom(), parent_locales(), likely_subtags()) :: subtags()
  def parent(subtags, component, parent_locales, likely_subtags) do
    case listed_parent(subtags, parent_locales, likely_subtags) do
      {:ok, parent} -> parent
      :error -> unlisted_parent(subtags, component, likely_subtags)
    end
  end

  # The parent `parentLocales` names for the locale, under its own subtags
  # or under its subtags without a script likely subtags imply, since TR35
  # treats the two as one locale: `en-Latn-RO` is `en-RO`, whose parent is
  # `en-150`.
  defp listed_parent(
         {language, _script, territory, variants} = subtags,
         parent_locales,
         likely_subtags
       ) do
    case Map.fetch(parent_locales, subtags) do
      {:ok, parent} ->
        {:ok, parent}

      :error ->
        if implied_script?(subtags, likely_subtags) do
          Map.fetch(parent_locales, {language, nil, territory, variants})
        else
          :error
        end
    end
  end

  defp implied_script?({language, script, territory, _variants}, likely_subtags)
       when not is_nil(script) and not is_nil(territory) do
    script == likely_script(language, territory, likely_subtags)
  end

  defp implied_script?(_subtags, _likely_subtags) do
    false
  end

  # TR35 applies the non-likely-script rule to the main component only:
  # collation and plural data do not mix scripts in text.
  defp unlisted_parent(subtags, :main, likely_subtags) do
    if nonlikely_script?(subtags, likely_subtags) do
      @root
    else
      truncated(subtags)
    end
  end

  defp unlisted_parent(subtags, _component, _likely_subtags) do
    truncated(subtags)
  end

  # TR35's `localeRules="nonlikelyScript"`: a language and script, with no
  # territory or variant, whose script is not the one likely subtags give
  # the language. CLDR lists some of these locales for migration; the rule
  # covers every one, `ru-Latn` included.
  defp nonlikely_script?({language, script, nil, []}, likely_subtags) when not is_nil(script) do
    script != likely_script(language, nil, likely_subtags)
  end

  defp nonlikely_script?(_subtags, _likely_subtags) do
    false
  end

  # Truncation removes the last subtag: a variant, then the territory, then
  # the script; a language alone has the root as its parent.
  defp truncated({language, script, territory, [_ | _] = variants}) do
    {language, script, territory, without_last(variants)}
  end

  defp truncated({language, script, territory, []}) when not is_nil(territory) do
    {language, script, nil, []}
  end

  defp truncated({language, script, nil, []}) when not is_nil(script) do
    {language, nil, nil, []}
  end

  defp truncated(_subtags) do
    @root
  end

  defp without_last([_last]) do
    []
  end

  defp without_last([variant | variants]) do
    [variant | without_last(variants)]
  end

  @doc false
  # The CLDR locale whose data a locale gets, by TR35's resource-bundle
  # lookup, or `:und` for the root. `index` maps each CLDR locale's
  # subtags to its id and `parent_locales` is the main component's.
  #
  # A locale that is a CLDR locale as asked for is that locale: `zh-Hans`
  # and `sr-Cyrl` have data of their own. Otherwise the lookup starts from
  # the locale without a script likely subtags imply (`de-Latn-LI` starts
  # at `de-LI`, `ar-Arab-EG` at `ar-EG`), as TR35's Lookup section says,
  # and takes the first CLDR locale on the way up. A `lang-Region` is read
  # once as its likely `lang-Script-Region` ("lang_region aliases to
  # lang_script_region"), unless `parentLocales` names its parent: `zh-TW`
  # is `zh-Hant-TW`, whose parent is `zh-Hant`. A locale with a variant
  # that is no CLDR locale is tried once more without the subtags likely
  # subtags imply, since a variant names data of its own:
  # `be-Cyrl-BY-tarask` is `be-tarask`.
  @spec bundle_locale_id(subtags(), index(), parent_locales(), likely_subtags()) :: atom()
  def bundle_locale_id({:und, nil, nil, _variants}, _index, _parent_locales, _likely_subtags) do
    :und
  end

  # TR35's Lookup canonicalizes the locale by likely subtags first, and
  # they give `und` with a script or territory a language: `und-TW` is
  # Chinese. ICU's resource lookup reads it as the root instead; Localize
  # keeps the language likely subtags give.
  def bundle_locale_id({:und, script, territory, variants}, index, parent_locales, likely_subtags) do
    case maximize({:und, script, territory}, likely_subtags) do
      {:ok, {:und, _script, _territory}} ->
        :und

      {:ok, {language, _script, _territory}} ->
        bundle_locale_id(
          {language, script, territory, variants},
          index,
          parent_locales,
          likely_subtags
        )

      _no_language ->
        :und
    end
  end

  def bundle_locale_id(subtags, index, parent_locales, likely_subtags) do
    case Map.fetch(index, subtags) do
      {:ok, locale_id} ->
        locale_id

      :error ->
        tables = {index, parent_locales, likely_subtags}
        start = without_implied_script(subtags, likely_subtags)

        case start_locale_id(start, tables) do
          nil -> walk(start, tables, false)
          locale_id -> locale_id
        end
    end
  end

  defp without_implied_script({language, _script, territory, variants} = subtags, likely_subtags) do
    if implied_script?(subtags, likely_subtags) or
         implied_language_script?(subtags, likely_subtags) do
      {language, nil, territory, variants}
    else
      subtags
    end
  end

  # A script with no territory, which likely subtags give the language
  # alone: `zh-Hans` starts at `zh`.
  defp implied_language_script?({language, script, nil, _variants}, likely_subtags)
       when not is_nil(script) do
    script == likely_script(language, nil, likely_subtags)
  end

  defp implied_language_script?(_subtags, _likely_subtags) do
    false
  end

  defp start_locale_id(start, {index, _parent_locales, _likely_subtags} = tables) do
    case Map.fetch(index, start) do
      {:ok, locale_id} -> locale_id
      :error -> variant_locale_id(start, tables)
    end
  end

  # A variant names data of its own, so the locale is looked up once more
  # with the subtags likely subtags imply removed, favouring the region.
  defp variant_locale_id(
         {language, script, territory, [_ | _] = variants},
         {index, _parent_locales, likely_subtags}
       ) do
    case minimize({language, script, territory}, :region, likely_subtags) do
      {:ok, {minimal_language, minimal_script, minimal_territory}} ->
        Map.get(index, {minimal_language, minimal_script, minimal_territory, variants})

      _no_likely_subtags ->
        nil
    end
  end

  defp variant_locale_id(_start, _tables) do
    nil
  end

  defp walk({:und, nil, nil, _variants}, _tables, _aliased) do
    :und
  end

  defp walk(subtags, {index, _parent_locales, _likely_subtags} = tables, aliased) do
    case Map.fetch(index, subtags) do
      {:ok, locale_id} -> locale_id
      :error -> walk_up(subtags, tables, aliased)
    end
  end

  defp walk_up({language, nil, territory, variants} = subtags, tables, false) do
    {_index, _parent_locales, likely_subtags} = tables

    if aliases_to_script?(subtags, tables) do
      script = likely_script(language, territory, likely_subtags)
      walk({language, script, territory, variants}, tables, true)
    else
      walk(main_parent(subtags, tables), tables, false)
    end
  end

  defp walk_up(subtags, tables, aliased) do
    walk(main_parent(subtags, tables), tables, aliased)
  end

  defp main_parent(subtags, {_index, parent_locales, likely_subtags}) do
    parent(subtags, :main, parent_locales, likely_subtags)
  end

  # A `lang-Region` with no parent of its own in `parentLocales`, whose
  # likely script is known.
  defp aliases_to_script?(
         {language, nil, territory, _variants} = subtags,
         {_index, parent_locales, likely_subtags}
       )
       when not is_nil(territory) do
    listed_parent(subtags, parent_locales, likely_subtags) == :error and
      not is_nil(likely_script(language, territory, likely_subtags))
  end

  defp aliases_to_script?(_subtags, _tables) do
    false
  end

  # The likely subtags table is keyed by subtag text.
  defp subtag_text(nil) do
    nil
  end

  defp subtag_text(subtag) do
    Atom.to_string(subtag)
  end

  # `Zzzz` and `ZZ` mean an unknown script and region, so they are filled
  # in as an absent one is.
  defp strip_sentinel(nil, _sentinel) do
    nil
  end

  defp strip_sentinel(value, sentinel) when value == sentinel do
    nil
  end

  defp strip_sentinel(value, _sentinel) do
    value
  end

  # The likely subtags are CLDR's own data, so their text is a valid
  # subtag whose atom the generated data already holds.
  defp to_atom(nil) do
    nil
  end

  defp to_atom(value) when is_atom(value) do
    value
  end

  defp to_atom(value) when is_binary(value) do
    String.to_atom(value)
  end
end
