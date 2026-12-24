defmodule Localize.Data.XmlExtractors do
  @moduledoc """
  Generates supplemental data ETF files from the CLDR JSON and, where the
  JSON cannot give the same data, from the CLDR XML.

  Primary zones, subdivision containment, grammatical derivations, the
  BCP 47 timezones and the measurement systems are read from the JSON.
  Three readers stay on the XML, read with SweetXml:

  * **Plural ranges** — the JSON lists each locale on its own, and
    `Localize.SupplementalData.plural_ranges/0` returns the XML's groups
    of locales that share their ranges.

  * **Units** — the JSON sorts `unitQuantities`, `unitPrefixes` and
    `convertUnits` by name, where the XML's order is data: TR35 orders the
    units of a canonical unit identifier by the position of their
    quantity among the `unitQuantity` elements. Unit preferences also
    lose their grouping of regions. Unit validity has no JSON.

  * **Root's unit aliases** — the resolved JSON has no aliases left to
    read.

  """

  import SweetXml

  alias Localize.Utils.Map, as: LMap

  @zones_with_no_territory ["gmt", "unk"]

  # Maps short names to their directory and file in the CLDR repository.
  @xml_local_paths %{
    "plural_ranges.xml" => {:supplemental, "pluralRanges.xml"},
    "units.xml" => {:supplemental, "units.xml"},
    "validity/unit.xml" => {:validity, "unit.xml"},
    "main/root.xml" => {:main, "root.xml"}
  }

  @unit_alias_target ~r/unit\[@type='([^']+)'\]/

  # The key of a grammatical derivation row in `grammaticalFeatures.json`.
  @derivation_key ~r/^derive(Component|Compound)-feature-(.+)-structure-(.+)$/

  @doc """
  Generates plural range data from `plural_ranges.xml`.

  Returns a list of maps with `:locales` (list of strings) and
  `:ranges` (list of maps with `:start`, `:end`, `:result` atoms).

  """
  def generate_plural_ranges do
    read_xml("plural_ranges.xml")
    |> xpath(~x"//pluralRanges"l,
      locales: ~x"./@locales"s,
      ranges: [
        ~x"./pluralRange"l,
        start: ~x"./@start"s,
        end: ~x"./@end"s,
        result: ~x"./@result"s
      ]
    )
    |> Enum.map(fn %{locales: locales, ranges: ranges} ->
      %{
        locales: String.split(locales, " "),
        ranges:
          Enum.map(ranges, fn range ->
            LMap.atomize_keys(range) |> LMap.atomize_values()
          end)
      }
    end)
  end

  @doc """
  Generates primary zone data from `primaryZones.json`.

  A primary zone is the timezone that names its whole territory, even
  where the territory has several zones. TR35 uses the list to decide
  whether the generic location format names a country or a city, so
  `Europe/Berlin` renders as "Germany Time" rather than "Berlin Time".

  Returns a map of IANA zone name strings to territory atoms.

  ### Returns

  * A map of `%{String.t() => atom()}`.

  """
  @spec generate_primary_zones() :: %{String.t() => atom()}
  def generate_primary_zones do
    "primaryZones.json"
    |> Localize.Data.read_json()
    |> get_in(["supplemental", "primaryZones"])
    |> Map.new(fn {territory, zone} -> {zone, String.to_atom(territory)} end)
  end

  @doc """
  Generates timezone data from the BCP 47 `timezone.json`.

  Returns a map of BCP47 timezone name strings to maps with
  `:aliases` (list of strings), `:territory` (atom or nil),
  and `:preferred` (string or nil).

  """
  def generate_timezones do
    "timezone.json"
    |> bcp47_types("tz")
    |> Enum.map(fn {name, type} ->
      %{
        name: name,
        alias: Map.get(type, "_alias", ""),
        region: Map.get(type, "_region", ""),
        preferred: Map.get(type, "_preferred", "")
      }
    end)
    |> Enum.map(fn
      %{alias: aliases, name: "ut" <> _rest = name, preferred: preferred} ->
        preferred =
          if preferred == "" do
            nil
          else
            preferred
          end

        {name, %{aliases: String.split(aliases, " "), territory: nil, preferred: preferred}}

      %{alias: aliases, name: name, preferred: preferred}
      when name in @zones_with_no_territory ->
        preferred =
          if preferred == "" do
            nil
          else
            preferred
          end

        {name, %{aliases: String.split(aliases, " "), territory: nil, preferred: preferred}}

      %{alias: aliases, name: name, region: "", preferred: ""} ->
        {name,
         %{aliases: String.split(aliases, " "), territory: implied_region(name), preferred: nil}}

      %{alias: aliases, name: name, region: region, preferred: ""} ->
        region = String.to_atom(region)
        {name, %{aliases: String.split(aliases, " "), territory: region, preferred: nil}}

      %{name: name, preferred: preferred} ->
        {name, %{aliases: nil, territory: nil, preferred: preferred}}
    end)
    |> Map.new()
  end

  # TR35 §Time Zone Identifiers: "The first two letters of a length 5 short
  # identifier double as the time zone's associated region ... Short
  # identifiers of length not equal to 5 are not associated with a region,
  # unless the time zone has an explicit `region` attribute." CLDR 49 makes
  # `pst8pdt` a zone of its own again, and reading its first two letters
  # placed it in Palestine.
  defp implied_region(name) when byte_size(name) == 5 do
    name |> String.slice(0, 2) |> String.upcase() |> String.to_atom()
  end

  defp implied_region(_name) do
    nil
  end

  @doc """
  Generates territory subdivision data from `subdivisionContainment.json`.

  Returns a map of territory/subdivision atoms to lists of
  contained subdivision atoms.

  """
  def generate_territory_subdivisions do
    generate_territory_subdivisions_raw()
    |> Map.new(fn {type, contains} ->
      {String.to_atom(type), Enum.map(contains, &String.to_atom/1)}
    end)
  end

  @doc """
  Generates territory subdivision containment chains derived
  from subdivision data.

  Returns a map of subdivision atoms to their ancestor chain
  as a list of atoms.

  """
  def generate_territory_subdivision_containment do
    subdivisions = generate_territory_subdivisions_raw()

    territory_parents =
      subdivisions
      |> Enum.flat_map(fn {k, v} ->
        Enum.map(v, fn t -> {t, k} end)
      end)

    territory_parents
    |> Enum.map(fn {k, v} ->
      {String.to_atom(k), Enum.map(parents(territory_parents, v), &String.to_atom/1)}
    end)
    |> Map.new()
  end

  @doc """
  Generates unit data from `units.xml` and `validity/unit.xml`.

  Returns a map matching the format produced by the
  `scripts/extract_unit_data.exs` script in the localize library.

  """
  def generate_unit_data do
    alias Localize.Unit.Data.Expression

    units_xml = read_xml("units.xml") |> SweetXml.parse()
    validity_xml = read_xml("validity/unit.xml") |> SweetXml.parse()

    # Unit ID Components
    prefix_components =
      units_xml |> xpath(~x"//unitIdComponent[@type='prefix']/@values"s) |> String.split()

    suffix_components =
      units_xml |> xpath(~x"//unitIdComponent[@type='suffix']/@values"s) |> String.split()

    power_components =
      units_xml |> xpath(~x"//unitIdComponent[@type='power']/@values"s) |> String.split()

    # SI Prefixes
    si_prefix_data =
      units_xml
      |> xpath(~x"//unitPrefix"l,
        type: ~x"./@type"s,
        symbol: ~x"./@symbol"s,
        power10: ~x"./@power10"s,
        power2: ~x"./@power2"s
      )

    si_prefix_names = Enum.map(si_prefix_data, & &1.type)

    si_prefix_multipliers =
      Map.new(si_prefix_data, fn entry ->
        multiplier =
          cond do
            entry.power10 != "" -> :math.pow(10, String.to_integer(entry.power10))
            entry.power2 != "" -> :math.pow(2, String.to_integer(entry.power2))
            true -> 1.0
          end

        {entry.type, multiplier}
      end)

    # Base Units (from convertUnit source attributes)
    raw_convert_units =
      units_xml
      |> xpath(~x"//convertUnit"l,
        source: ~x"./@source"s,
        base_unit: ~x"./@baseUnit"s,
        factor: ~x"./@factor"s,
        offset: ~x"./@offset"s,
        special: ~x"./@special"s,
        systems: ~x"./@systems"s
      )

    base_units = (Enum.map(raw_convert_units, & &1.source) ++ ["generic"]) |> Enum.uniq()

    # The measurement systems CLDR lists each unit in (`si`, `metric`,
    # `ussystem`, `jpsystem`, `person_age`, ...).
    unit_systems =
      Map.new(raw_convert_units, fn %{source: source, systems: systems} ->
        {source, String.split(systems)}
      end)

    conversions =
      Map.new(raw_convert_units, fn %{source: source, base_unit: base_unit} ->
        {source, base_unit}
      end)

    # Unit Quantities
    unit_quantities =
      units_xml
      |> xpath(~x"//unitQuantity"l,
        base_unit: ~x"./@baseUnit"s,
        quantity: ~x"./@quantity"s,
        status: ~x"./@status"s
      )

    simple_base_units =
      unit_quantities
      |> Enum.filter(&(&1.status == "simple"))
      |> Enum.map(& &1.base_unit)

    base_unit_order = Enum.map(unit_quantities, & &1.base_unit)

    base_unit_to_quantity =
      Map.new(unit_quantities, fn %{base_unit: bu, quantity: q} -> {bu, q} end)

    # Unit Preferences
    unit_preferences =
      units_xml
      |> xpath(~x"//unitPreferences"l,
        category: ~x"./@category"s,
        usage: ~x"./@usage"s,
        preferences: [
          ~x"./unitPreference"l,
          regions: ~x"./@regions"s,
          unit: ~x"./text()"s,
          geq: ~x"./@geq"os,
          skeleton: ~x"./@skeleton"os
        ]
      )

    # Unit Constants
    raw_constants =
      units_xml
      |> xpath(~x"//unitConstant"l,
        constant: ~x"./@constant"s,
        value: ~x"./@value"s
      )

    unit_constants =
      (fn raw ->
         initial =
           raw
           |> Enum.filter(fn %{value: v} ->
             not String.contains?(v, ["*", "/", " "]) or String.contains?(v, "E")
           end)
           |> Map.new(fn %{constant: c, value: v} ->
             {c, Expression.parse_number(v)}
           end)

         all_raw = Map.new(raw, fn %{constant: c, value: v} -> {c, v} end)
         Expression.resolve_all(all_raw, initial)
       end).(raw_constants)

    # Conversion Factors and Offsets
    conversion_factors =
      Map.new(raw_convert_units, fn %{
                                      source: source,
                                      factor: factor,
                                      offset: offset,
                                      special: special
                                    } ->
        factor_value =
          cond do
            special != "" -> :special
            factor == "" -> 1.0
            true -> Expression.evaluate_expression(factor, unit_constants)
          end

        offset_value =
          if offset == "" do
            0.0
          else
            Expression.evaluate_expression(offset, unit_constants)
          end

        {source, %{factor: factor_value, offset: offset_value}}
      end)

    # The same factors and offsets as exact ratios, for the arithmetic that
    # must not round: comparing units and splitting one into mixed units.
    exact_constants =
      raw_constants
      |> Map.new(fn %{constant: constant, value: value} -> {constant, value} end)
      |> Expression.resolve_exact()

    exact_conversion_factors =
      Map.new(raw_convert_units, fn unit ->
        {unit.source,
         %{
           factor: exact_factor(unit, exact_constants),
           offset: exact_offset(unit, exact_constants)
         }}
      end)

    # Valid Unit Identifiers (from validity XML)
    valid_unit_identifiers =
      validity_xml
      |> xpath(~x"//id[@type='unit' and @idStatus='regular']/text()"s)
      |> String.split()

    deprecated_unit_identifiers =
      validity_xml
      |> xpath(~x"//id[@type='unit' and @idStatus='deprecated']/text()"s)
      |> String.split()

    # Categories (derived from valid identifiers)
    categories =
      valid_unit_identifiers
      |> Enum.map(fn identifier ->
        identifier |> String.split("-", parts: 2) |> hd()
      end)
      |> Enum.uniq()
      |> Enum.sort()

    %{
      prefix_components: prefix_components,
      suffix_components: suffix_components,
      power_components: power_components,
      si_prefix_data: si_prefix_data,
      si_prefix_names: si_prefix_names,
      si_prefix_multipliers: si_prefix_multipliers,
      base_units: base_units,
      conversions: conversions,
      unit_systems: unit_systems,
      unit_quantities: unit_quantities,
      simple_base_units: simple_base_units,
      base_unit_order: base_unit_order,
      base_unit_to_quantity: base_unit_to_quantity,
      unit_preferences: unit_preferences,
      unit_constants: unit_constants,
      conversion_factors: conversion_factors,
      exact_conversion_factors: exact_conversion_factors,
      valid_unit_identifiers: valid_unit_identifiers,
      deprecated_unit_identifiers: deprecated_unit_identifiers,
      categories: categories,
      display_aliases: unit_display_aliases()
    }
  end

  defp exact_factor(%{special: special}, _constants) when special != "" do
    :special
  end

  defp exact_factor(%{factor: ""}, _constants) do
    {1, 1}
  end

  defp exact_factor(%{factor: factor}, constants) do
    Localize.Unit.Data.Expression.evaluate_exact(factor, constants)
  end

  defp exact_offset(%{offset: ""}, _constants) do
    {0, 1}
  end

  defp exact_offset(%{offset: offset}, constants) do
    Localize.Unit.Data.Expression.evaluate_exact(offset, constants)
  end

  # Root names some units only by an alias to another unit of the same
  # locale (`energy-foodcalorie` is `../unit[@type='energy-kilocalorie']`),
  # so whatever a locale leaves out of the first, by `↑↑↑` or by having no
  # entry, it inherits from the second. Root's long and narrow lengths
  # alias the short one, so the short length's aliases are all of them.
  # Keyed as the unit formatter names units: without the category, with
  # `_` for `-` (`"foodcalorie" => "kilocalorie"`).
  defp unit_display_aliases do
    "main/root.xml"
    |> read_xml()
    |> SweetXml.parse()
    |> xpath(~x"//units/unitLength[@type='short']/unit[alias]"l,
      type: ~x"./@type"s,
      path: ~x"./alias/@path"s
    )
    |> Map.new(fn %{type: type, path: path} ->
      [_whole, target] = Regex.run(@unit_alias_target, path)
      {formatter_unit_name(type), formatter_unit_name(target)}
    end)
  end

  defp formatter_unit_name(type) do
    [_category, name] = String.split(type, "-", parts: 2)
    String.replace(name, "-", "_")
  end

  @doc """
  Generates the compound-unit grammatical-derivation table from
  `grammaticalFeatures.json`.

  CLDR derives the plural category, grammatical case, and gender of a
  compound unit's components from the compound as a whole (TR35
  "Compound Units"). For example the default "times" derivation makes
  the leading component singular and lets the trailing component carry
  the count (`newton-meters`), while French pluralizes every component
  (`tonnes-kilomètres`). The unit formatter reads this table to compose
  the localized name of a compound unit that has no precomposed pattern.

  Returns a map keyed by the base language subtag string (plus `"root"`
  for the default), each value a map of the form:

      %{
        plural: %{times: {:one, :compound}, per: {:compound, :one}, ...},
        case: %{times: {:nominative, :compound}, ...},
        gender: %{times: 1, per: 0, ...}
      }

  For `deriveComponent` features (`:plural`, `:case`) the value is a
  `{value0, value1}` tuple where `:compound` means "use the compound's
  own category" and any other atom is a fixed category. For the
  `deriveCompound` `:gender` feature the value is the `0`/`1` index of
  the component whose gender the compound inherits. Each locale's block
  is merged over `"root"` so per-feature fallbacks are already resolved.

  """
  def generate_unit_grammatical_derivations do
    raw =
      "grammaticalFeatures.json"
      |> Localize.Data.read_json()
      |> get_in(["supplemental", "grammaticalData"])
      |> Enum.flat_map(&derivation_block/1)
      |> Map.new()

    root = Map.get(raw, "root", %{})

    raw
    |> Enum.flat_map(fn {locales, derivations} ->
      merged = deep_merge_derivations(root, derivations)
      for locale <- String.split(locales), do: {locale, merged}
    end)
    |> Map.new()
  end

  # A `grammaticalData` entry holding a locale's `grammaticalDerivations`:
  # its keys name a row's element, feature and structure
  # (`deriveComponent-feature-case-structure-per`). The entries that hold
  # grammatical features instead (`de-targets-nominal`) have no such key.
  # The converter writes the XML's `root` block as `und`; the table keeps
  # `"root"`, the key `Localize.SupplementalData.unit_grammatical_derivations/0`
  # has always had.
  defp derivation_block({locales, entries}) do
    rows = Enum.flat_map(entries, &derivation_row/1)

    if match?([_ | _], rows) do
      components = for {:component, row} <- rows, do: row
      compounds = for {:compound, row} <- rows, do: row
      [{root_block(locales), build_derivation_map(components, compounds)}]
    else
      []
    end
  end

  defp root_block("und") do
    "root"
  end

  defp root_block(locales) do
    locales
  end

  defp derivation_row({key, value}) do
    case Regex.run(@derivation_key, key) do
      [_key, "Component", feature, structure] ->
        row = %{
          feature: feature,
          structure: structure,
          value0: Map.get(value, "_value0", ""),
          value1: Map.get(value, "_value1", "")
        }

        [{:component, row}]

      [_key, "Compound", feature, structure] ->
        [{:compound, %{feature: feature, structure: structure, value: value}}]

      nil ->
        []
    end
  end

  # Folds a block's `deriveComponent`/`deriveCompound` rows into the
  # nested `%{feature => %{structure => value}}` shape.
  defp build_derivation_map(components, compounds) do
    from_components =
      Enum.reduce(components, %{}, fn %{feature: feature, structure: structure} = row, acc ->
        value = {derivation_atom(row.value0), derivation_atom(row.value1)}
        put_derivation(acc, feature, structure, value)
      end)

    Enum.reduce(compounds, from_components, fn %{feature: feature, structure: structure} = row,
                                               acc ->
      put_derivation(acc, feature, structure, String.to_integer(row.value))
    end)
  end

  defp put_derivation(acc, feature, structure, value) do
    feature = String.to_atom(feature)
    structure = String.to_atom(structure)
    Map.update(acc, feature, %{structure => value}, &Map.put(&1, structure, value))
  end

  defp derivation_atom("") do
    nil
  end

  defp derivation_atom(value) do
    String.to_atom(value)
  end

  # Merges a locale block over `root` at the feature level, so a locale
  # that overrides only some features (French overrides plural but not
  # case) inherits the rest from root.
  defp deep_merge_derivations(root, override) do
    Map.merge(root, override, fn _feature, root_structures, override_structures ->
      Map.merge(root_structures, override_structures)
    end)
  end

  @doc """
  Generates measurement system data from the BCP 47 `measure.json`.

  Returns a map with two keys:

  * `:systems` — a map of canonical measurement system atoms to
    description strings. For example, `%{metric: "Metric System"}`.

  * `:aliases` — a map of alias atoms to their canonical
    measurement system atom. For example,
    `%{imperial: :uk, ussystem: :us, uksystem: :uk}`.

  The BCP 47 canonical names `ussystem` and `uksystem` are
  mapped to the short names `:us` and `:uk` respectively.

  """
  def generate_measurement_systems do
    types =
      "measure.json"
      |> bcp47_types("ms")
      |> Enum.map(fn {name, type} ->
        %{
          name: name,
          description: Map.get(type, "_description", ""),
          alias: Map.get(type, "_alias", "")
        }
      end)

    canonical_name_map = %{
      "metric" => :metric,
      "ussystem" => :us,
      "uksystem" => :uk
    }

    {systems, aliases} =
      Enum.reduce(types, {%{}, %{}}, fn type, {systems_acc, aliases_acc} ->
        bcp47_name = type.name
        canonical = Map.fetch!(canonical_name_map, bcp47_name)
        systems_acc = Map.put(systems_acc, canonical, type.description)

        aliases_acc =
          aliases_acc
          |> add_bcp47_name_alias(bcp47_name, canonical)
          |> add_explicit_aliases(type.alias, canonical)

        {systems_acc, aliases_acc}
      end)

    %{systems: systems, aliases: aliases}
  end

  # Adds the BCP 47 name as an alias if it differs from the canonical short name.
  defp add_bcp47_name_alias(aliases, bcp47_name, canonical) do
    if String.to_atom(bcp47_name) != canonical do
      Map.put(aliases, String.to_atom(bcp47_name), canonical)
    else
      aliases
    end
  end

  # Adds any explicit aliases the source gives.
  defp add_explicit_aliases(aliases, "", _canonical) do
    aliases
  end

  defp add_explicit_aliases(aliases, alias_string, canonical) do
    alias_string
    |> String.split(" ")
    |> Enum.reduce(aliases, fn alias_name, acc ->
      Map.put(acc, String.to_atom(alias_name), canonical)
    end)
  end

  @doc """
  Generates measurement data from `measurementData.json`.

  Returns a map with three keys:

  * `:measurement_system` — a map of territory atoms to
    measurement system atoms (`:metric`, `:us`, or `:uk`).

  * `:measurement_system_temperature` — a map of territory atoms
    to measurement system atoms for temperature overrides.

  * `:paper_size` — a map of territory atoms to paper size atoms
    (`:a4` or `:us_letter`).

  """
  def generate_measurement_data do
    raw =
      Localize.Data.read_json("measurementData.json")
      |> get_in(["supplemental", "measurementData"])

    system_map = %{"metric" => :metric, "US" => :us, "UK" => :uk}
    paper_map = %{"A4" => :a4, "US-Letter" => :us_letter}

    measurement_system =
      raw
      |> Map.get("measurementSystem", %{})
      |> Enum.map(fn {territory, system} ->
        {String.to_atom(territory), Map.fetch!(system_map, system)}
      end)
      |> Map.new()

    temperature =
      raw
      |> Map.get("measurementSystem-category-temperature", %{})
      |> Enum.map(fn {territory, system} ->
        {String.to_atom(territory), Map.fetch!(system_map, system)}
      end)
      |> Map.new()

    paper_size =
      raw
      |> Map.get("paperSize", %{})
      |> Enum.map(fn {territory, size} ->
        {String.to_atom(territory), Map.fetch!(paper_map, size)}
      end)
      |> Map.new()

    %{
      measurement_system: measurement_system,
      measurement_system_temperature: temperature,
      paper_size: paper_size
    }
  end

  # ── Private helpers ─────────────────────────────────────────────

  # The types of a `-u-` key in a BCP 47 JSON file, as `{name, attributes}`
  # pairs. The key's own attributes (`_description`, `_alias`, `_since`,
  # ...) sit beside its types and begin with `_`, which no type name does.
  defp bcp47_types(filename, key) do
    filename
    |> Localize.Data.read_bcp47_json()
    |> get_in(["keyword", "u", key])
    |> Enum.reject(fn {name, _attributes} -> String.starts_with?(name, "_") end)
  end

  defp read_xml(short_name) do
    {dir_type, filename} = Map.fetch!(@xml_local_paths, short_name)

    dir =
      case dir_type do
        :supplemental -> Localize.Data.supplemental_xml_dir()
        :validity -> Localize.Data.validity_source_dir()
        :main -> Path.join([Localize.Data.cldr_repo_dir(), "common", "main"])
      end

    dir
    |> Path.join(filename)
    |> File.read!()
    |> String.replace(~r/<!DOCTYPE.*>\n/, "")
  end

  defp generate_territory_subdivisions_raw do
    "subdivisionContainment.json"
    |> Localize.Data.read_json()
    |> get_in(["supplemental", "subdivisionContainment"])
    |> Map.new(fn {type, %{"_contains" => contains}} -> {type, contains} end)
  end

  defp parents(_territory_parents, nil) do
    []
  end

  defp parents(territory_parents, territory) do
    case :proplists.get_value(territory, territory_parents, nil) do
      nil -> parents_without_direct_parent(territory_parents, territory)
      parent -> [territory | parents(territory_parents, parent)]
    end
  end

  # Check if it's a top-level territory (2-char code)
  defp parents_without_direct_parent(territory_parents, territory) when is_atom(territory) do
    atom_string = Atom.to_string(territory)

    if String.length(atom_string) <= 3 and String.upcase(atom_string) == atom_string do
      [territory]
    else
      parents_by_matching_child(territory_parents, territory)
    end
  end

  defp parents_without_direct_parent(_territory_parents, territory) do
    [territory]
  end

  # Find parent by prefix matching
  defp parents_by_matching_child(territory_parents, territory) do
    parent_key = Enum.find_value(territory_parents, &matching_parent(&1, territory))

    if parent_key do
      [territory | parents(territory_parents, parent_key)]
    else
      [territory]
    end
  end

  defp matching_parent({child, parent}, territory) do
    child_string =
      if is_atom(child) do
        Atom.to_string(child)
      else
        child
      end

    territory_string = Atom.to_string(territory)

    if child_string == territory_string do
      parent
    end
  end
end
