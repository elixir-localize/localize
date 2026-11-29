defmodule Localize.Locale.Inheritance do
  @moduledoc false

  # TR35 locale inheritance over a locale's subtags: one step up, and the
  # resource-bundle lookup that finds the CLDR locale whose data a locale
  # gets. `Localize.Locale.parent/2`, `Localize.Locale.fallback_chain/2` and
  # `Localize.LanguageTag.new/1` all go through here, so a parent, a chain
  # and a resolution never disagree.
  #
  # A locale here is its subtags, `{language, script, territory, variants}`
  # as `Localize.LanguageTag.subtags_key/1` shapes them: no tag is made or
  # rewritten, and the root is `{:und, nil, nil, []}`. Every lookup is keyed
  # by subtags or by text CLDR's data is keyed by, so no atom is made.

  alias Localize.LanguageTag
  alias Localize.SupplementalData

  @root {:und, nil, nil, []}

  @typedoc "A locale's subtags, as `Localize.LanguageTag.subtags_key/1` gives them."
  @type subtags :: {atom(), atom() | nil, atom() | nil, [String.t()]}

  @doc false
  # The root's subtags.
  @spec root() :: {:und, nil, nil, []}
  def root do
    @root
  end

  @doc false
  # TR35's parent of a locale's subtags: the component's `parentLocales`,
  # then for the main component the non-likely-script rule, then
  # truncation. The root's parent is the root; callers stop there.
  @spec parent(subtags(), Localize.Locale.inheritance_component()) :: subtags()
  def parent(subtags, component) do
    case listed_parent(subtags, component) do
      {:ok, parent} -> parent
      :error -> unlisted_parent(subtags, component)
    end
  end

  @doc false
  # The CLDR locale whose data a locale gets, by TR35's resource-bundle
  # lookup, or `:und` for the root. `index` maps each CLDR locale's
  # subtags to its atom.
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
  @spec bundle_locale_id(subtags(), %{subtags() => atom()}) :: atom()
  def bundle_locale_id({:und, nil, nil, _variants}, _index) do
    :und
  end

  # TR35's Lookup canonicalizes the locale by likely subtags first, and
  # they give `und` with a script or territory a language: `und-TW` is
  # Chinese. ICU's resource lookup reads it as the root instead; Localize
  # keeps the language likely subtags give.
  def bundle_locale_id({:und, script, territory, variants}, index) do
    case LanguageTag.maximized_subtags({:und, script, territory}) do
      {:ok, {:und, _script, _territory}} ->
        :und

      {:ok, {language, _script, _territory}} ->
        bundle_locale_id({language, script, territory, variants}, index)

      _no_language ->
        :und
    end
  end

  def bundle_locale_id(subtags, index) do
    case Map.fetch(index, subtags) do
      {:ok, locale_id} -> locale_id
      :error -> lookup(without_implied_script(subtags), index)
    end
  end

  defp lookup(start, index) do
    case start_locale_id(start, index) do
      nil -> walk(start, index, false)
      locale_id -> locale_id
    end
  end

  @doc false
  # The script likely subtags give a language, in a territory where one is
  # given (`sr` in `RO` is `Latn`), or `nil` where they give none.
  @spec likely_script(atom(), atom() | nil) :: atom() | nil
  def likely_script(language, territory) do
    likely_subtags = SupplementalData.likely_subtags()

    language
    |> Atom.to_string()
    |> likely_keys(territory)
    |> Enum.find_value(&likely_script_for(likely_subtags, &1))
  end

  defp start_locale_id(start, index) do
    case Map.fetch(index, start) do
      {:ok, locale_id} -> locale_id
      :error -> variant_locale_id(start, index)
    end
  end

  # A variant names data of its own, so the locale is looked up once more
  # with the subtags likely subtags imply removed, favouring the region.
  defp variant_locale_id({language, script, territory, [_ | _] = variants}, index) do
    case LanguageTag.minimized_subtags({language, script, territory}, :region) do
      {:ok, {minimal_language, minimal_script, minimal_territory}} ->
        Map.get(index, {minimal_language, minimal_script, minimal_territory, variants})

      _no_likely_subtags ->
        nil
    end
  end

  defp variant_locale_id(_start, _index) do
    nil
  end

  defp walk({:und, nil, nil, _variants}, _index, _aliased) do
    :und
  end

  defp walk(subtags, index, aliased) do
    case Map.fetch(index, subtags) do
      {:ok, locale_id} -> locale_id
      :error -> walk_up(subtags, index, aliased)
    end
  end

  defp walk_up({language, nil, territory, variants} = subtags, index, false) do
    if aliases_to_script?(subtags) do
      walk({language, likely_script(language, territory), territory, variants}, index, true)
    else
      walk(parent(subtags, :main), index, false)
    end
  end

  defp walk_up(subtags, index, aliased) do
    walk(parent(subtags, :main), index, aliased)
  end

  # A `lang-Region` with no parent of its own in `parentLocales`, whose
  # likely script is known.
  defp aliases_to_script?({language, nil, territory, _variants} = subtags)
       when not is_nil(territory) do
    listed_parent(subtags, :main) == :error and
      not is_nil(likely_script(language, territory))
  end

  defp aliases_to_script?(_subtags) do
    false
  end

  defp without_implied_script({language, _script, territory, variants} = subtags) do
    if implied_script?(subtags) or implied_language_script?(subtags) do
      {language, nil, territory, variants}
    else
      subtags
    end
  end

  # A script with no territory, which likely subtags give the language
  # alone: `zh-Hans` starts at `zh`.
  defp implied_language_script?({language, script, nil, _variants}) when not is_nil(script) do
    script == likely_script(language, nil)
  end

  defp implied_language_script?(_subtags) do
    false
  end

  # The parent `parentLocales` names for the locale, under its own subtags
  # or under its subtags without a script likely subtags imply, since TR35
  # treats the two as one locale: `en-Latn-RO` is `en-RO`, whose parent is
  # `en-150`.
  defp listed_parent(subtags, component) do
    parent_locales = parent_locales_by_subtags(component)

    subtags
    |> identical_subtags()
    |> Enum.find_value(:error, &fetch_listed(parent_locales, &1))
  end

  defp identical_subtags({language, _script, territory, variants} = subtags) do
    if implied_script?(subtags) do
      [subtags, {language, nil, territory, variants}]
    else
      [subtags]
    end
  end

  defp implied_script?({language, script, territory, _variants})
       when not is_nil(script) and not is_nil(territory) do
    script == likely_script(language, territory)
  end

  defp implied_script?(_subtags) do
    false
  end

  # CLDR's `parentLocales`, child and parent each as subtags rather than
  # text, built once per component.
  defp parent_locales_by_subtags(component) do
    key = {__MODULE__, :parent_locales, component}

    case :persistent_term.get(key, nil) do
      nil -> store_parent_locales(key, component)
      parent_locales -> parent_locales
    end
  end

  # The names are CLDR's own data, always valid locale names. They are read
  # with the parser and canonicalizer alone: `Localize.LanguageTag.new/1`
  # resolves through this module, so it cannot be used to read them.
  defp store_parent_locales(key, component) do
    parent_locales =
      Map.new(SupplementalData.parent_locales(component), fn {child, parent} ->
        {data_subtags(child), data_subtags(parent)}
      end)

    :persistent_term.put(key, parent_locales)
    parent_locales
  end

  defp data_subtags(locale_name) do
    locale_name
    |> LanguageTag.parse!()
    |> LanguageTag.canonicalize!()
    |> LanguageTag.subtags_key()
  end

  defp fetch_listed(parent_locales, subtags) do
    case Map.fetch(parent_locales, subtags) do
      {:ok, parent} -> {:ok, parent}
      :error -> nil
    end
  end

  # TR35 applies the non-likely-script rule to the main component only:
  # collation and plural data do not mix scripts in text.
  defp unlisted_parent(subtags, :main) do
    if nonlikely_script?(subtags) do
      @root
    else
      truncated(subtags)
    end
  end

  defp unlisted_parent(subtags, _component) do
    truncated(subtags)
  end

  # TR35's `localeRules="nonlikelyScript"`: a language and script, with no
  # territory or variant, whose script is not the one likely subtags give
  # the language. CLDR lists some of these locales for migration; the rule
  # covers every one, `ru-Latn` included.
  defp nonlikely_script?({language, script, nil, []}) when not is_nil(script) do
    script != likely_script(language, nil)
  end

  defp nonlikely_script?(_subtags) do
    false
  end

  defp likely_keys(language, nil) do
    [{language, nil, nil}]
  end

  defp likely_keys(language, territory) do
    [{language, nil, Atom.to_string(territory)}, {language, nil, nil}]
  end

  defp likely_script_for(likely_subtags, key) do
    case Map.fetch(likely_subtags, key) do
      {:ok, %{script: script}} -> script
      :error -> nil
    end
  end

  # Truncation removes the last subtag: a variant, then the territory, then
  # the script; a language alone has the root as its parent.
  defp truncated({language, script, territory, [_ | _] = variants}) do
    {language, script, territory, List.delete_at(variants, -1)}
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

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    for component <- [:main, :collations, :grammatical_features, :plurals, :segmentations] do
      parent_locales_by_subtags(component)
    end

    :ok
  end
end
