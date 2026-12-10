defmodule Localize.Data.Supplemental do
  @moduledoc """
  Generates supplemental data ETF files from raw CLDR JSON source data.

  Each `generate_*` function reads raw CLDR JSON from the production
  data directory, transforms it into the runtime format the supplemental
  data accessors expect, and returns the data structure. The caller is
  responsible for writing the result as an ETF file.

  """

  alias Localize.Utils.Map, as: LMap

  @replacement "replacement"

  @language_population_key "language_population"

  # The components `parentLocales.json` gives parents of their own, and
  # the key each is kept under. A component CLDR adds that is not here
  # fails the data pass, so it is seen rather than dropped.
  @parent_locale_components %{
    "collations" => :collations,
    "grammaticalFeatures" => :grammatical_features,
    "plurals" => :plurals,
    "segmentations" => :segmentations
  }

  # CORRECTION OF A CLDR DATA GAP, to delete once CLDR lists these itself.
  # CLDR-14493 made `nb` and `nn` children of `no`, whose collation file
  # holds the Norwegian rules, and ships them empty collation files to
  # inherit it. CLDR-16253 then made component parents stand-alone but did
  # not list `nb` and `nn` under `collations`, so read literally they take
  # the root's collation. ICU 79 collates them as `no`. The data pass fails
  # once CLDR lists either, so the correction is removed rather than kept.
  # Reported as CLDR-19935.
  @collation_parent_corrections %{"nb" => "no", "nn" => "no"}

  # The locale rules `Localize.Locale.parent/2` implements. A rule CLDR
  # adds fails the data pass for the same reason.
  @parent_locale_rules %{"parentLocale" => %{"nonlikelyScript" => "root"}}

  # ── Simple generators ───────────────────────────────────────────

  @doc """
  Generates parent locale data from `parentLocales.json`.

  Returns a map with the main component's parents under `:main` and
  each component's own under `:collations`, `:grammatical_features`,
  `:plurals` and `:segmentations`, every one a map of locale strings to
  their parent locale strings. TR35 reads a component's parents on
  their own, not merged with the main ones. The `:collations` map also
  carries `nb` and `nn` → `no`, a marked correction of a CLDR data gap.
  Raises when CLDR adds a component or a locale rule this does not know,
  or lists a parent the correction supplies.

  """
  def generate_parent_locales do
    parent_locales =
      "parentLocales.json"
      |> Localize.Data.read_json()
      |> get_in(["supplemental", "parentLocales"])

    known = ["parentLocale", "_localeRules" | Map.keys(@parent_locale_components)]

    case Map.keys(parent_locales) -- known do
      [] -> :ok
      unknown -> raise "parentLocales.json has components not read: #{inspect(unknown)}"
    end

    if Map.get(parent_locales, "_localeRules") != @parent_locale_rules do
      raise "parentLocales.json has locale rules not implemented: " <>
              inspect(Map.get(parent_locales, "_localeRules"))
    end

    @parent_locale_components
    |> Map.new(fn {name, key} -> {key, Map.fetch!(parent_locales, name)} end)
    |> Map.put(:main, Map.fetch!(parent_locales, "parentLocale"))
    |> Map.update!(:collations, &correct_collation_parents/1)
  end

  defp correct_collation_parents(collations) do
    listed = Map.take(collations, Map.keys(@collation_parent_corrections))

    if map_size(listed) > 0 do
      raise "CLDR now lists collation parents for #{inspect(listed)}: " <>
              "remove @collation_parent_corrections from #{__ENV__.file}"
    end

    Map.merge(collations, @collation_parent_corrections)
  end

  @doc """
  Generates the list of CLDR locales that have RBNF rules of their own,
  from the `<locale>.json` files in the JSON's `cldr-rbnf/rbnf/` directory.

  Returns a sorted list of locale name atoms, `und` among them. A locale
  absent from it, such as `nb`, takes its rules from a parent that is in
  it, `no`.

  """
  def generate_rbnf_locales do
    Localize.Data.rbnf_source_dir()
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.map(&String.to_atom(Path.basename(&1, ".json")))
    |> Enum.sort()
  end

  @doc """
  Generates the list of scripts written right to left from
  `scriptMetadata.json`.

  Returns the script subtags whose metadata has `"rtl": "YES"`, as a
  sorted list of atoms such as `:Arab` and `:Hebr`.

  """
  def generate_rtl_scripts do
    "scriptMetadata.json"
    |> Localize.Data.read_json()
    |> Map.fetch!("scriptMetadata")
    |> Enum.filter(fn {_script, metadata} -> metadata["rtl"] == "YES" end)
    |> Enum.map(fn {script, _metadata} -> String.to_atom(script) end)
    |> Enum.sort()
  end

  @doc """
  Generates every locale's context transforms from `contextTransforms.json`
  in the JSON's `cldr-misc-full` package.

  A context transform says how a name is cased where it stands in a given
  context: French language names, "français" in a sentence, are
  "Français" in a menu. The JSON is resolved, so a locale's transforms are
  complete in its own file, and a locale without one has none.

  Returns a map of locale name atom to a map of usage atom, such as
  `:languages` or `:month_standalone_except_narrow`, to a map of context
  atom, `:ui_list_or_menu` or `:stand_alone`, to the transform,
  `:titlecase_firstword` or `:no_change`. A locale with no transforms is
  left out.

  """
  def generate_context_transforms do
    for locale <- Localize.Data.source_locale_names(),
        path =
          Localize.Data.locale_source_path(locale, "cldr-misc-full", "contextTransforms.json"),
        File.exists?(path),
        transforms = context_transforms(path, locale),
        map_size(transforms) > 0,
        into: %{} do
      # CLDR's locale names, usages, contexts and transforms are closed sets.
      {String.to_atom(locale), transforms}
    end
  end

  defp context_transforms(path, locale) do
    path
    |> File.read!()
    |> :json.decode()
    |> get_in(["main", locale, "contextTransforms"])
    |> Map.new(fn {usage, contexts} ->
      {cldr_key_atom(usage),
       Map.new(contexts, fn {context, transform} ->
         {cldr_key_atom(context), cldr_key_atom(transform)}
       end)}
    end)
  end

  # "month-format-except-narrow" → :month_format_except_narrow,
  # "uiListOrMenu" → :ui_list_or_menu, "titlecase-firstword" →
  # :titlecase_firstword.
  defp cldr_key_atom(key) do
    key
    |> Macro.underscore()
    |> String.replace("-", "_")
    |> String.to_atom()
  end

  @doc """
  Generates day period rules from `dayPeriods.json`.

  Returns a map with `:format` and `:selection` keys, each mapping a
  language code string to its day-period rules. A rule maps a period
  key atom (`:morning1`, `:noon`, …) to a map with `:at`, or `:from`
  and `:before`, times expressed as minutes since midnight.

  """
  def generate_day_periods do
    data = Localize.Data.read_json("dayPeriods.json")

    %{
      format: day_period_rule_set(get_in(data, ["supplemental", "dayPeriodRuleSet"])),
      selection:
        day_period_rule_set(get_in(data, ["supplemental", "dayPeriodRuleSet-type-selection"]))
    }
  end

  defp day_period_rule_set(rule_set) do
    Map.new(rule_set, fn {locale, rules} ->
      parsed =
        Map.new(rules, fn {period, spec} ->
          {String.to_atom(period), day_period_spec(spec)}
        end)

      {locale, parsed}
    end)
  end

  defp day_period_spec(spec) do
    Map.new(spec, fn
      {"_at", time} -> {:at, day_period_minutes(time)}
      {"_from", time} -> {:from, day_period_minutes(time)}
      {"_before", time} -> {:before, day_period_minutes(time)}
    end)
  end

  # "13:00" → 780 minutes since midnight; "24:00" → 1440.
  defp day_period_minutes(time) do
    [hours, minutes] = String.split(time, ":")
    String.to_integer(hours) * 60 + String.to_integer(minutes)
  end

  @doc """
  Generates territory code mappings from `codeMappings.json`.

  Returns a map of territory atoms to maps with `:alpha3`, `:numeric`,
  and `:fips10` string values.

  """
  def generate_territory_codes do
    Localize.Data.read_json("codeMappings.json")
    |> get_in(["supplemental", "codeMappings"])
    |> LMap.rename_keys("_numeric", "numeric")
    |> LMap.rename_keys("_alpha3", "alpha3")
    |> LMap.rename_keys("_fips10", "fips10")
    |> Enum.reject(fn {code, _value} -> String.length(code) > 2 end)
    |> Map.new()
    |> LMap.atomize_keys()
  end

  @doc """
  Generates number system definitions from `numberingSystems.json`.

  Returns a map of number system atoms to maps with `:type` (atom),
  `:digits` (string), and/or `:rules` (string).

  """
  def generate_number_systems do
    Localize.Data.read_json("numberingSystems.json")
    |> get_in(["supplemental", "numberingSystems"])
    |> LMap.remove_leading_underscores()
    |> LMap.atomize_keys()
    |> Enum.map(fn {k, v} -> {k, %{v | type: String.to_atom(v.type)}} end)
    |> Map.new()
  end

  @doc """
  Generates calendar preferences from `calendarPreferenceData.json`.

  Returns a map of territory atoms to lists of calendar type atoms.

  """
  def generate_calendar_preferences do
    Localize.Data.read_json("calendarPreferenceData.json")
    |> get_in(["supplemental", "calendarPreferenceData"])
    |> LMap.remove_leading_underscores()
    |> Enum.map(fn {k, v} ->
      {k, Enum.map(v, &Localize.Utils.String.to_underscore(&1))}
    end)
    |> Map.new()
    |> LMap.atomize_keys()
    |> LMap.atomize_values()
  end

  @doc """
  Generates territory container mappings from `territoryContainment.json`.

  Returns a map of container territory atoms to lists of contained
  territory atoms.

  """
  def generate_territory_containers do
    Localize.Data.read_json("territoryContainment.json")
    |> get_in(["supplemental", "territoryContainment"])
    |> normalize_territory_containers()
    |> LMap.atomize_keys()
    |> LMap.atomize_values()
  end

  @doc """
  Generates territory containment chains derived from territory containers.

  Returns a map of territory atoms to their ancestor chain as a
  list of territory atoms.

  """
  def generate_territory_containment do
    containers =
      Localize.Data.read_json("territoryContainment.json")
      |> get_in(["supplemental", "territoryContainment"])
      |> normalize_territory_containers()

    containers
    |> build_tree()
    |> Enum.map(&Enum.reverse/1)
    |> Enum.map(fn [head | rest] -> {head, rest} end)
    |> Map.new()
    |> LMap.atomize_keys()
    |> LMap.atomize_values()
  end

  # ── Medium complexity generators ────────────────────────────────

  @doc """
  Generates alias data from `aliases.json`.

  Returns a map with atom keys `:language`, `:script`, `:region`,
  `:variant`, `:subdivision`, and `:zone`, each containing alias
  mappings.

  """
  def generate_aliases do
    Localize.Data.read_json("aliases.json")
    |> get_in(["supplemental", "metadata", "alias"])
    |> LMap.remove_leading_underscores()
    |> LMap.rename_keys("variantAlias", "variant")
    |> LMap.rename_keys("scriptAlias", "script")
    |> LMap.rename_keys("zoneAlias", "zone")
    |> LMap.rename_keys("territoryAlias", "region")
    |> LMap.rename_keys("languageAlias", "language")
    |> LMap.rename_keys("subdivisionAlias", "subdivision")
    |> LMap.deep_map(&split_alternates/1)
    |> Enum.map(&simplify_replacements/1)
    |> Map.new()
    |> parse_language_aliases()
    |> LMap.atomize_keys(level: 1..1)
    |> LMap.deep_map(
      fn
        {k, v} when is_binary(v) ->
          if String.length(v) == 2 do
            {k, String.to_atom(v)}
          else
            {k, v}
          end

        other ->
          other
      end,
      filter: :subdivision
    )
  end

  @doc """
  Generates likely subtags data from `likelySubtags.json`.

  Returns a map keyed by the `{language, script, region}` tuple of CLDR's
  `language[-Script][-REGION]` keys — strings, `nil` where the key has no
  such part, so `"und-Arab-AF"` is `{"und", "Arab", "AF"}` and `"aa"` is
  `{"aa", nil, nil}` — to maps with `:language` (string), `:script` (atom)
  and `:territory` (atom). A lookup then gives the parts it holds and
  builds no identifier from them.

  """
  def generate_likely_subtags do
    Localize.Data.read_json("likelySubtags.json")
    |> get_in(["supplemental", "likelySubtags"])
    |> Enum.map(fn {key, value} ->
      {likely_subtags_key(key), parse_locale_to_subtag_map(value)}
    end)
    |> Map.new()
  end

  defp likely_subtags_key(key) do
    case String.split(key, "-") do
      [language] -> {language, nil, nil}
      [language, second] -> likely_subtags_key(language, second)
      [language, script, region] -> {language, script, region}
    end
  end

  # A two-part key's second part is a script or a region.
  defp likely_subtags_key(language, second) do
    if script_subtag?(second) do
      {language, second, nil}
    else
      {language, nil, second}
    end
  end

  # A script subtag is four letters, the first upper case; a region is two
  # upper-case letters or three digits.
  defp script_subtag?(subtag) do
    String.length(subtag) == 4 and String.match?(subtag, ~r/^[A-Z]/)
  end

  @doc """
  Generates time preference data from `timeData.json`.

  Returns a map keyed as CLDR's time data is keyed: by a territory atom
  such as `:CA`, by the world `:"001"`, and — for the language-region
  entries whose preferences differ from their region's, `fr_CA` and
  `hi_IN` — by a `{language, territory}` tuple such as `{:fr, :CA}`. Each
  maps to `:preferred` (string) and `:allowed` (list of strings). The tuple
  lets a lookup use a validated tag's parts as they are, with no locale
  identifier built from them; the generator once left those entries as
  `"fr-CA"` strings beside the territory atoms, which no lookup by atom
  could find (#70).

  """
  def generate_time_preferences do
    Localize.Data.read_json("timeData.json")
    |> get_in(["supplemental", "timeData"])
    |> LMap.remove_leading_underscores()
    |> LMap.deep_map(fn {k, v} -> {k, String.split(v)} end, only: "allowed")
    |> LMap.atomize_keys()
    |> Map.new(fn {key, preferences} -> {time_data_key(key), preferences} end)
  end

  # A region's key stays its atom; a language-region key becomes the tuple
  # of its two parts' atoms. CLDR's keys are a closed set, so the atoms are
  # made here, at build time, and nowhere else.
  defp time_data_key(key) do
    case key |> Atom.to_string() |> String.split("-") do
      [_territory] -> key
      [language, territory] -> {String.to_atom(language), String.to_atom(territory)}
    end
  end

  @doc """
  Generates week data from `weekData.json`.

  Returns a map with atom keys `:first_day`, `:min_days`,
  `:weekend_start`, and `:weekend_end`, each mapping territory
  atoms to integer day-of-week values.

  """
  def generate_weeks do
    Localize.Data.read_json("weekData.json")
    |> get_in(["supplemental", "weekData"])
    |> adjust_day_names()
    |> LMap.integerize_values()
    |> LMap.underscore_keys(only: ["weekendStart", "weekendEnd", "minDays", "firstDay"])
    |> Map.take(["weekend_start", "min_days", "first_day", "weekend_end"])
    |> LMap.atomize_keys()
  end

  @doc """
  Generates metazone data from `metaZones.json`.

  Returns a map with two keys. `:mapzones` maps each metazone atom
  (underscored to match the locale `time_zone_names.metazone` keys)
  to a map of territory atoms to IANA zone names, where territory
  `:"001"` is the metazone's golden zone. `:metazone_info` maps each
  IANA zone name to its chronological list of metazone usage periods,
  each a map with `:metazone`, `:from` and `:to` (`NaiveDateTime` UTC
  instants, `nil` for an open boundary).

  """
  def generate_metazones do
    meta_zones =
      Localize.Data.read_json("metaZones.json")
      |> get_in(["supplemental", "metaZones"])

    %{
      mapzones: metazone_mapzones(meta_zones),
      metazone_info: metazone_info(meta_zones)
    }
  end

  defp metazone_mapzones(meta_zones) do
    meta_zones
    |> Map.fetch!("metazones")
    |> Enum.reduce(%{}, fn %{"mapZone" => map_zone}, acc ->
      metazone = metazone_atom(map_zone["_other"])
      territory = String.to_atom(map_zone["_territory"])

      Map.update(acc, metazone, %{territory => map_zone["_type"]}, fn territories ->
        Map.put(territories, territory, map_zone["_type"])
      end)
    end)
  end

  defp metazone_info(meta_zones) do
    meta_zones
    |> get_in(["metazoneInfo", "timezone"])
    |> collect_zone_periods([])
    |> Map.new()
  end

  # The metazoneInfo hierarchy nests zone-name segments to varying
  # depth ("America" → "Indiana" → "Knox"); a list marks a leaf
  # holding that zone's usage periods.
  defp collect_zone_periods(node, path) when is_map(node) do
    Enum.flat_map(node, fn {segment, child} ->
      collect_zone_periods(child, [segment | path])
    end)
  end

  defp collect_zone_periods(periods, path) when is_list(periods) do
    zone_name = path |> Enum.reverse() |> Enum.join("/")

    usage =
      Enum.map(periods, fn %{"usesMetazone" => uses} ->
        %{
          metazone: metazone_atom(uses["_mzone"]),
          from: metazone_instant(uses["_from"]),
          to: metazone_instant(uses["_to"]),
          std_offset: metazone_offset(uses["_stdOffset"]),
          dst_offset: metazone_offset(uses["_dstOffset"])
        }
      end)

    [{zone_name, usage}]
  end

  # TR35's `stdOffset` and `dstOffset` name which offset is standard time
  # and which daylight in a period where the time zone database's flag is
  # unreliable (`Europe/Dublin`): "+01", "-08" or "+05:30", as seconds east
  # of UTC, or `nil` where the period names none.
  defp metazone_offset(nil) do
    nil
  end

  defp metazone_offset(<<sign, hours::binary-size(2)>>) do
    metazone_offset(sign, hours, "00")
  end

  defp metazone_offset(<<sign, hours::binary-size(2), ":", minutes::binary-size(2)>>) do
    metazone_offset(sign, hours, minutes)
  end

  defp metazone_offset(sign, hours, minutes) do
    seconds = String.to_integer(hours) * 3600 + String.to_integer(minutes) * 60

    if sign == ?- do
      -seconds
    else
      seconds
    end
  end

  defp metazone_atom(name) do
    name
    |> Localize.Utils.String.underscore()
    |> String.to_atom()
  end

  defp metazone_instant(nil) do
    nil
  end

  # CLDR writes these as "YYYY-MM-DD HH:MM" and this appended the seconds. From
  # CLDR 49 one entry carries them already: Africa/Monrovia moves to GMT at
  # "1972-01-07 00:44:30", Liberia having run on UTC-00:44:30 until it became
  # the last country to adopt a whole-hour offset. Appending unconditionally
  # produced "…00:44:30:00", which is not a datetime in any format.
  defp metazone_instant(string) do
    string
    |> pad_seconds()
    |> NaiveDateTime.from_iso8601!()
  end

  defp pad_seconds(string) do
    case String.split(string, ":") do
      [_date_and_hour, _minute] -> string <> ":00"
      _already_has_seconds -> string
    end
  end

  @doc """
  Generates sorted list of currency code atoms from `currencyData.json`.

  """
  def generate_currency_codes do
    "en"
    |> Localize.Data.locale_source_path("cldr-numbers-full", "currencies.json")
    |> File.read!()
    |> :json.decode()
    |> get_in(["main", "en", "numbers", "currencies"])
    |> Map.keys()
    |> Enum.sort()
    |> Enum.map(&String.to_atom/1)
  end

  @doc """
  Generates territory currency data from `currencyData.json`.

  Returns a map of territory atoms to maps of currency atoms
  to maps with `:from` and `:to` Date values, an optional
  `:tender` boolean, and `:order`, the currency's position in
  CLDR's list for the territory.

  """
  def generate_territory_currencies do
    Localize.Data.read_json("currencyData.json")
    |> get_in(["supplemental", "currencyData", "region"])
    |> Enum.map(fn {territory, currency_list} ->
      {String.to_atom(territory), ordered_currency_entries(currency_list)}
    end)
    |> Map.new()
  end

  # CLDR lists a territory's currencies most recent period first, and TR35
  # makes that order say which currency is primary, so each entry keeps its
  # position. A currency listed for two periods (XOF in ML, JOD in PS) keeps
  # its first entry: building the map directly kept the last, oldest one.
  defp ordered_currency_entries(currency_list) do
    currency_list
    |> Enum.flat_map(&currency_code_entries/1)
    |> Enum.with_index(fn {code, attrs}, order -> {code, Map.put(attrs, :order, order)} end)
    |> Enum.uniq_by(fn {code, _attrs} -> code end)
    |> Map.new()
  end

  defp currency_code_entries(currency_map) do
    Enum.map(currency_map, fn {currency_code, attrs} ->
      parsed = parse_currency_attrs(attrs)
      {String.to_atom(currency_code), parsed}
    end)
  end

  # ── Complex generators ────────────────────────────────────────────

  @doc """
  Generates territory metadata from `territoryInfo.json`,
  `currencyData.json`, and `measurementData.json`.

  Returns a map of territory atoms to maps containing GDP,
  population, literacy, currency history, measurement system,
  and language population data.

  """
  def generate_territories do
    territory_currencies = generate_territory_currencies_raw()
    measurement_systems = get_measurement_data()

    Localize.Data.read_json("territoryInfo.json")
    |> get_in(["supplemental", "territoryInfo"])
    |> LMap.remove_leading_underscores()
    |> LMap.underscore_keys()
    |> LMap.integerize_values()
    |> LMap.floatize_values()
    |> Enum.map(fn {code, rest} -> {String.upcase(code), rest} end)
    |> Enum.map(&normalize_language_codes/1)
    |> Map.new()
    |> add_currency_for_territories(territory_currencies)
    |> add_measurement_system(measurement_systems)
  end

  @doc """
  Generates language matching data from `languageMatching.json`.

  Returns a map with atom keys `:language_match`, `:match_variables`,
  and `:paradigm_locales`.

  """
  def generate_language_matching do
    Localize.Data.read_json("languageMatching.json")
    |> get_in(["supplemental", "languageMatching"])
    |> LMap.underscore_keys()
    |> LMap.rename_keys("_desired", "desired")
    |> LMap.rename_keys("_distance", "distance")
    |> LMap.rename_keys("_supported", "supported")
    |> LMap.rename_keys("_value", "value")
    |> LMap.rename_keys("_locales", "locales")
    |> LMap.rename_keys("_oneway", "one_way")
    |> LMap.deep_map(
      fn {"value", v} -> {"value", String.split(v, "+")} end,
      filter: "match_variables",
      only: "value"
    )
    |> parse_language_matches()
    |> expand_match_variables()
    |> level_up_paradigm_locales()
    |> LMap.atomize_keys()
    |> Map.fetch!(:written_new)
  end

  # ── Private helpers ─────────────────────────────────────────────

  defp normalize_territory_containers(content) do
    content
    |> Enum.map(fn
      {<<container::binary-size(3)>>, v} ->
        {container, Map.get(v, "_contains")}

      {<<container::binary-size(2)>>, v} ->
        {container, Map.get(v, "_contains")}

      {<<container::binary-size(3), "-status-grouping">>, v} ->
        {container, Map.get(v, "_contains")}

      _other ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.sort()
    |> merge_containers()
    |> Map.new()
  end

  defp merge_containers([]) do
    []
  end

  defp merge_containers([{container, values_1}, {container, values_2} | rest]) do
    values = Enum.uniq(values_1 ++ values_2)
    merge_containers([{container, values} | rest])
  end

  defp merge_containers([container | rest]) do
    [container | merge_containers(rest)]
  end

  defp build_tree(tree, leaf \\ "001", _level \\ 0) do
    if leaves = Map.get(tree, leaf) do
      Enum.map(leaves, &build_tree(tree, &1, 0))
    else
      leaf
    end
    |> merge_leaf(leaf)
  end

  defp merge_leaf([first | _rest] = subtree, leaf) when is_binary(first) do
    Enum.map(subtree, &[leaf, &1])
  end

  defp merge_leaf([[first | _] | _rest] = subtree, leaf) when is_binary(first) do
    Enum.map(subtree, &[leaf | &1])
  end

  defp merge_leaf(subtree, leaf) when is_list(subtree) do
    Enum.map(subtree, &merge_leaf(&1, leaf))
    |> combine_lists()
  end

  defp merge_leaf(leaf, leaf) do
    leaf
  end

  defp combine_lists([a]) when is_list(a) do
    combine_lists(a)
  end

  defp combine_lists([[a | _] | _rest] = list) when is_binary(a) do
    list
  end

  defp combine_lists([a, b | rest]) when is_list(a) and is_list(b) do
    combine_lists([a ++ b | rest])
  end

  defp combine_lists(a) do
    a
  end

  defp split_alternates({k, v}) when is_binary(v) do
    if String.contains?(v, " ") do
      {k, String.split(v, " ")}
    else
      {k, v}
    end
  end

  defp split_alternates(other) do
    other
  end

  defp simplify_replacements({k, %{} = v}) do
    if Map.get(v, @replacement) do
      {k, Map.get(v, @replacement)}
    else
      replacements = Enum.map(v, &simplify_replacements/1) |> Map.new()
      {k, replacements}
    end
  end

  defp simplify_replacements({k, v}) when is_list(v) do
    {k, Enum.map(v, &simplify_replacements/1)}
  end

  defp simplify_replacements({k, v}) do
    {k, v}
  end

  # A language alias is keyed by the parts of CLDR's `type` identifier, the
  # `{language, extlangs, script, territory, variants}` tuple — strings, with
  # `nil` or `[]` where the identifier has no such part — so a lookup gives
  # the parts it holds and builds no identifier from them: `sgn_US` is
  # `{"sgn", [], nil, "US", []}` and `und_hepburn_heploc` is
  # `{"und", [], nil, nil, ["hepburn", "heploc"]}`.
  #
  # The grandfathered tags of RFC 5646 are also keyed whole, as strings under
  # `"grandfathered"`, because the grammar matches them whole. A regular one,
  # `zh-hakka`, is keyed by its parts as well, since `zh` with the variant
  # `hakka` reaches it once other subtags are present; an irregular one —
  # `i-ami`, `en-GB-oed`, `sgn-BE-FR` — has no well-formed parts and is keyed
  # whole only.
  defp parse_language_aliases(map) do
    aliases =
      map
      |> Map.get("language")
      |> Enum.map(fn {key, value} ->
        [language | _rest] = String.split(value, " ")
        {key, parse_language_tag_to_alias(language)}
      end)

    grandfathered = Enum.filter(aliases, fn {key, _alias} -> grandfathered?(key) end)

    map
    |> Map.put("language", Map.new(aliases_by_parts(aliases)))
    |> Map.put("grandfathered", Map.new(grandfathered))
  end

  defp grandfathered?(key) do
    key in Localize.LanguageTag.grandfathered_tags()
  end

  defp aliases_by_parts(aliases) do
    Enum.flat_map(aliases, fn {key, alias} ->
      case language_alias_key(key) do
        {:ok, parts} -> [{parts, alias}]
        :error -> irregular_alias(key)
      end
    end)
  end

  # Only a grandfathered tag may have no parts to key it by; any other alias
  # without them is a data error to see at build time.
  defp irregular_alias(key) do
    if grandfathered?(key) do
      []
    else
      raise "the language alias #{inspect(key)} has no well-formed parts to key it by"
    end
  end

  defp language_alias_key(key) do
    case String.split(key, "-") do
      [language | parts] when byte_size(language) in 2..3 ->
        place_subtags(parts, {language, [], nil, nil, []})

      _irregular ->
        :error
    end
  end

  defp place_subtags([], parts) do
    {:ok, parts}
  end

  defp place_subtags([part | rest], parts) do
    case place_subtag(part, parts) do
      {:ok, placed} -> place_subtags(rest, placed)
      :error -> :error
    end
  end

  # Each part after the language is placed by its shape, in BCP 47's order.
  defp place_subtag(part, parts) do
    place(subtag_shape(part), part, parts)
  end

  # What a part is, from its spelling: three lower-case letters are an
  # extended language, four letters a script, two upper-case letters or
  # three digits a region, and five to eight letters and digits, or a digit
  # and three more, a variant.
  defp subtag_shape(part) do
    cond do
      Regex.match?(~r/^[a-z]{3}$/, part) -> :extlang
      Regex.match?(~r/^[A-Z][a-z]{3}$/, part) -> :script
      Regex.match?(~r/^([A-Z]{2}|\d{3})$/, part) -> :territory
      Regex.match?(~r/^([a-z0-9]{5,8}|\d[a-z0-9]{3})$/, part) -> :variant
      true -> :unknown
    end
  end

  # Where a part may go: an extended language only after the language, a
  # script before the one region, the region before any variant. A part out
  # of that order, or a second region, is no well-formed identifier.
  defp place(:extlang, part, {language, extlangs, nil, nil, []}) do
    {:ok, {language, extlangs ++ [part], nil, nil, []}}
  end

  defp place(:script, part, {language, extlangs, nil, nil, []}) do
    {:ok, {language, extlangs, part, nil, []}}
  end

  defp place(:territory, part, {language, extlangs, script, nil, []}) do
    {:ok, {language, extlangs, script, part, []}}
  end

  defp place(:variant, part, {language, extlangs, script, territory, variants}) do
    {:ok, {language, extlangs, script, territory, variants ++ [part]}}
  end

  defp place(_shape, _part, _parts) do
    :error
  end

  defp parse_language_tag_to_alias(locale_string) do
    tag = Localize.LanguageTag.parse!(locale_string)

    %{
      language: to_string(tag.language),
      script: tag.script,
      territory: tag.territory,
      language_variants: tag.language_variants
    }
  end

  defp parse_locale_to_subtag_map(locale_string) do
    parts = String.split(locale_string, "-")

    case parts do
      [language, script, territory] ->
        %{
          language: language,
          script: String.to_atom(script),
          territory: String.to_atom(territory)
        }

      [language, second] ->
        if script_subtag?(second) do
          %{language: language, script: String.to_atom(second), territory: nil}
        else
          %{language: language, script: nil, territory: String.to_atom(second)}
        end

      [language] ->
        %{language: language, script: nil, territory: nil}
    end
  end

  defp adjust_day_names(content) do
    LMap.deep_map(content, fn
      {key, "sun"} -> {key, 7}
      {key, "mon"} -> {key, 1}
      {key, "tue"} -> {key, 2}
      {key, "wed"} -> {key, 3}
      {key, "thu"} -> {key, 4}
      {key, "fri"} -> {key, 5}
      {key, "sat"} -> {key, 6}
      other -> other
    end)
  end

  defp parse_currency_attrs(attrs) when is_map(attrs) do
    Enum.reduce(attrs, %{}, fn
      {"_from", from}, acc -> Map.put(acc, :from, Date.from_iso8601!(from))
      {"_to", to}, acc -> Map.put(acc, :to, Date.from_iso8601!(to))
      {"_tender", "false"}, acc -> Map.put(acc, :tender, false)
      {"_tender", "true"}, acc -> acc
      {"_" <> _key, _value}, acc -> acc
      _other, acc -> acc
    end)
  end

  # Raw territory currencies for use in territories generation
  # Returns the intermediate format (with string keys) needed by add_currency_for_territories
  defp generate_territory_currencies_raw do
    Localize.Data.read_json("currencyData.json")
    |> get_in(["supplemental", "currencyData", "region"])
    |> LMap.rename_keys("_from", "from")
    |> LMap.rename_keys("_to", "to")
    |> LMap.rename_keys("_tender", "tender")
  end

  defp normalize_language_codes({k, v}) do
    if language_population = Map.get(v, @language_population_key) do
      language_population =
        language_population
        |> Enum.map(fn {k1, v1} ->
          {canonical_locale_name(k1), LMap.atomize_keys(v1)}
        end)
        |> Map.new()

      {k, Map.put(v, @language_population_key, language_population)}
    else
      {k, v}
    end
  end

  defp canonical_locale_name(name) do
    name
    |> Localize.LanguageTag.parse!()
    |> Localize.LanguageTag.to_string()
  end

  defp add_currency_for_territories(territories, currencies) do
    territories
    |> Enum.map(fn {territory, map} ->
      {territory, Map.put(map, "currency", Map.get(currencies, territory))}
    end)
    |> Map.new()
  end

  defp add_measurement_system(territories, systems) do
    territories
    |> Enum.map(fn {territory, map} ->
      territory_atom = String.to_atom(territory)

      measurement_system =
        %{}
        |> Map.put(
          :default,
          (get_in(systems, [:measurement_system, territory_atom]) ||
             get_in(systems, [:measurement_system, :"001"]))
          |> canonicalize_measurement_system()
        )
        |> Map.put(
          :paper_size,
          (get_in(systems, [:paper_size, territory_atom]) ||
             get_in(systems, [:paper_size, :"001"]))
          |> canonicalize_measurement_system()
        )
        |> Map.put(
          :temperature,
          (get_in(systems, [:measurement_system_category_temperature, territory_atom]) ||
             get_in(systems, [:measurement_system, territory_atom]) ||
             get_in(systems, [:measurement_system, :"001"]))
          |> canonicalize_measurement_system()
        )

      {territory_atom, Map.put(map, :measurement_system, measurement_system)}
    end)
    |> Map.new()
    |> atomize_territory_data()
  end

  defp atomize_territory_data(territories) do
    Enum.map(territories, fn {territory, data} ->
      data = atomize_territory_values(data)
      {territory, data}
    end)
    |> Map.new()
  end

  defp atomize_territory_values(data) when is_map(data) do
    data
    |> Map.put_new("language_population", %{})
    |> Enum.map(fn
      {"currency", nil} ->
        {:currency, []}

      {"currency", currency_list} when is_list(currency_list) ->
        {:currency, Enum.flat_map(currency_list, &territory_currency_entries/1)}

      {"language_population", nil} ->
        {:language_population, %{}}

      {key, value} when is_binary(key) ->
        {String.to_atom(key), value}

      {key, value} ->
        {key, value}
    end)
    |> Map.new()
  end

  defp territory_currency_entries(currency_map) do
    Enum.map(currency_map, fn {currency_code, attrs} ->
      parsed_attrs = parse_territory_currency_attrs(attrs)
      {String.to_atom(currency_code), parsed_attrs}
    end)
  end

  defp parse_territory_currency_attrs(attrs) when is_map(attrs) do
    attrs
    |> Enum.reduce(%{}, fn
      {"from", from}, acc -> Map.put(acc, :from, Date.from_iso8601!(from))
      {"to", to}, acc -> Map.put(acc, :to, Date.from_iso8601!(to))
      {"tender", "false"}, acc -> Map.put(acc, :tender, false)
      {_key, _value}, acc -> acc
    end)
  end

  defp get_measurement_data do
    Localize.Data.read_json("measurementData.json")
    |> get_in(["supplemental", "measurementData"])
    |> Enum.map(fn {k, v} ->
      key =
        k
        |> Localize.Utils.String.underscore()
        |> Localize.Utils.String.to_underscore()

      {key, v}
    end)
    |> Map.new()
    |> LMap.atomize_keys()
  end

  defp canonicalize_measurement_system(data) when is_map(data) do
    Enum.map(data, fn
      {k, "US"} -> {k, "ussystem"}
      {k, "UK"} -> {k, "uksystem"}
      {k, "A4"} -> {k, "a4"}
      {k, "US-Letter"} -> {k, "us_letter"}
      other -> other
    end)
    |> Map.new()
  end

  defp canonicalize_measurement_system(data) when is_binary(data) do
    case data do
      "US" -> :ussystem
      "UK" -> :uksystem
      "A4" -> :a4
      "US-Letter" -> :us_letter
      "metric" -> :metric
      other -> String.to_atom(other)
    end
  end

  defp canonicalize_measurement_system(nil) do
    nil
  end

  # ── Language matching helpers ───────────────────────────────────

  defp parse_language_matches(matching) do
    language_match =
      matching
      |> get_in(["written_new", "language_match"])
      |> Enum.map(&parse_match/1)

    put_in(matching, ["written_new", "language_match"], language_match)
  end

  defp parse_match(match) do
    supported = parse_match_skeleton(match["supported"])
    desired = parse_match_skeleton(match["desired"])

    match
    |> Map.put("supported", supported)
    |> Map.put("desired", desired)
  end

  defp parse_match_skeleton(skeleton) do
    parts =
      case String.split(skeleton, "-") do
        [language] ->
          [language]

        [language, script] ->
          [language, String.to_atom(script)]

        [language, script, territory] ->
          [language, String.to_atom(script), parse_territory_match(territory)]
      end

    case parts do
      ["*" | rest] -> [:* | rest]
      other -> other
    end
  end

  defp parse_territory_match("$!" <> match_variable) do
    {:not_in, String.to_atom("$" <> match_variable)}
  end

  defp parse_territory_match("$" <> _rest = variable) do
    {:in, String.to_atom(variable)}
  end

  defp parse_territory_match(territory) do
    String.to_atom(territory)
  end

  defp expand_match_variables(matching) do
    # Use Localize.SupplementalData to get territory containers
    # for expanding match variables
    containers = Localize.SupplementalData.territory_containers()

    variables =
      matching
      |> get_in(["written_new", "match_variables"])
      |> Enum.map(fn var -> expand_variable(var, containers) end)
      |> Map.new()

    put_in(matching, ["written_new", "match_variables"], variables)
  end

  defp expand_variable({"$en_us", value}, containers) do
    expand_variable({"$enUS", value}, containers)
  end

  defp expand_variable({variable, %{"value" => value}}, containers) do
    expanded =
      Enum.map(value, fn territory ->
        territory
        |> String.to_atom()
        |> expand_territory(containers)
      end)
      |> List.flatten()

    {variable, expanded}
  end

  defp expand_territory(territory, containers) do
    if contained = Map.get(containers, territory) do
      [territory | Enum.map(contained, &expand_territory(&1, containers))]
    else
      territory
    end
  end

  @doc """
  Generates locale coverage level data from `coverageLevels.json`.

  Returns a map with three keys — `:basic`, `:moderate`, and
  `:modern` — each containing a sorted list of locale ID atoms
  at that coverage level or above.

  A locale at the `:modern` level is also included in `:moderate`
  and `:basic`. A locale at `:moderate` is also included in
  `:basic`.

  """
  def generate_coverage_levels do
    # CLDR provides effectiveCoverageLevels which includes regional
    # variants pre-expanded via the locale inheritance chain.
    raw =
      Localize.Data.read_json("coverageLevels.json")
      |> Map.fetch!("effectiveCoverageLevels")

    grouped =
      Enum.group_by(raw, fn {_locale, level} -> level end, fn {locale, _level} -> locale end)

    modern = Map.get(grouped, "modern", [])
    moderate = Map.get(grouped, "moderate", [])
    basic = Map.get(grouped, "basic", [])

    to_atoms = fn locales ->
      locales
      |> Enum.map(&String.to_atom/1)
      |> Enum.sort()
    end

    %{
      modern: to_atoms.(modern),
      moderate: to_atoms.(modern ++ moderate),
      basic: to_atoms.(modern ++ moderate ++ basic)
    }
  end

  defp level_up_paradigm_locales(matching) do
    paradigm_locales =
      matching
      |> get_in(["written_new", "paradigm_locales", "locales"])

    matching
    |> Map.delete("paradigm_locales")
    |> put_in(["written_new", "paradigm_locales"], paradigm_locales)
  end
end
