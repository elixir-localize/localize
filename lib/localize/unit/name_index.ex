defmodule Localize.Unit.NameIndex do
  @moduledoc false

  # An inverted index from localized unit names to unit identifiers,
  # backing `Localize.Unit.parse/2` and `parse_unit_name/2`.
  #
  # For a locale, every unit contributes its `display_name` and the
  # literal text of each plural/grammatical-case pattern across the
  # long, short and narrow styles: the pattern `[0, " kilograms"]`
  # contributes "kilograms", `[0, "W"]` contributes "W". Lookup is
  # case-insensitive — CLDR distinguishes narrow week "w" from watt
  # "W" only by case, and requiring exact case would make ordinary
  # user input ("1KG") fail — so such collisions surface as multiple
  # candidates for the caller to disambiguate with :only/:except.
  #
  # A pattern with no placeholder names its count in words: Arabic
  # "ثانيتان" is two seconds and Hebrew "שני רדיאנים" two radians. Its
  # name carries that count as `:value`, the one integer its plural
  # category holds in the locale (`:two` is 2 in Arabic, `:few` is 3 in
  # Welsh), so the text parses back to the number it was formatted
  # from. A category holding more than one integer implies none.
  #
  # The CLDR-derived index is cached per locale in :persistent_term
  # (locale data is immutable for the life of the release). Custom
  # units from `Localize.Unit.CustomRegistry` are merged at query
  # time so `define_unit/2` needs no cache invalidation.

  @styles [:long, :short, :narrow]

  # Groups of the locale's unit data that hold patterns, not units:
  # `compound` the prefix, power and per patterns (`10p3`, `power2`,
  # `times`), `coordinate` the compass directions keyed by `unit`.
  @pattern_groups [:compound, :coordinate]

  # The integers whose plural categories are surveyed for a category
  # holding one integer alone. CLDR's cardinal rules repeat within
  # every hundred or thousand, so a category that holds one integer
  # here holds no other.
  @implied_value_range 0..1000

  @doc false
  # Returns the candidate units for a localized unit name: a list of
  # `%{unit: String.t(), category: String.t(), value: integer() | nil}`,
  # empty when nothing matches. `:value` is the count the name implies
  # when it comes from a pattern with no placeholder, and `nil` when
  # the unit's patterns give that text more than one count.
  #
  # The list is ranked, each rule breaking the ties of the one before:
  #
  # * A unit whose name matches the text as written, so "5 GB" is
  #   gigabytes and "5 Gb" gigabits while "5 KG" still finds kilograms.
  #
  # * A unit with a pattern that puts the number where the text has it
  #   (`placement`, `:before`, `:after` or `:inside` the name), so Akan
  #   "B 5" is Beaufort ("B {0}") and "5 B" bytes ("{0} B").
  #
  # * A unit the locale itself gives the name, before one that has it
  #   only as its identifier, so "1 gallon" in `en-001` is the imperial
  #   gallon the locale calls "gallon", not the identifier `gallon`.
  #
  # * A unit that has the text as a name in more of its forms (styles,
  #   plural forms and cases), so English "5 m" is meters, which write
  #   "m" in the short and narrow styles, not minutes or months, which
  #   write it only in the narrow.
  #
  # * A unit in the locale's measurement system (`measurement_system`,
  #   `:metric`, `:us` or `:uk`), so Turkish "5 ton" is tonnes.
  #
  # * A unit CLDR lists in more measurement systems, so Japanese "5 分"
  #   is minutes rather than the Japanese mass unit `fun` (`jpsystem`
  #   alone).
  #
  # * A unit before its variants, the units CLDR names by adding a part
  #   to its identifier, so Japanese "5 秒" is seconds where `arc-second`
  #   has the same name, forms and systems.
  #
  # * The unit identifier.
  def candidates(text, locale_id, measurement_system \\ nil, placement \\ nil) do
    written = String.trim(text)
    normalized = normalize(text)

    cldr = Map.get(cldr_index(locale_id), normalized, [])
    custom = Map.get(custom_index(), normalized, [])

    candidates =
      (cldr ++ custom)
      |> Enum.group_by(& &1.unit)
      |> Enum.map(&merge_entries(&1, written))

    units = Enum.map(candidates, & &1.unit)

    candidates
    |> Enum.sort_by(&rank(&1, units, measurement_system, placement))
    |> Enum.map(
      &Map.drop(&1, [:exact, :name, :forms, :placements, :locale_name, :placement, :canonical])
    )
  end

  defp rank(candidate, units, measurement_system, placement) do
    systems = Map.get(Localize.Unit.Data.unit_systems(), candidate.unit, [])

    {not candidate.exact, not placed?(candidate.placements, placement), not candidate.locale_name,
     -candidate.forms, not in_system?(systems, measurement_system), -length(systems),
     variant?(candidate.unit, units), candidate.unit}
  end

  # A unit known only by names that carry no placement (a display name,
  # an identifier) is placed wherever the number is.
  defp placed?([], _placement) do
    true
  end

  defp placed?(_placements, nil) do
    true
  end

  defp placed?(placements, placement) do
    placement in placements
  end

  defp merge_entries({_unit, [candidate | _rest] = entries}, written) do
    values =
      entries
      |> Enum.map(& &1.value)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    placements =
      entries
      |> Enum.map(& &1.placement)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    Map.merge(candidate, %{
      value: implied_value(values),
      exact: Enum.any?(entries, &(&1.name == written)),
      forms: length(entries),
      placements: placements,
      locale_name: Enum.any?(entries, &(not &1.canonical))
    })
  end

  defp implied_value([value]) do
    value
  end

  defp implied_value(_values) do
    nil
  end

  defp in_system?(systems, :metric) do
    "metric" in systems or "si" in systems
  end

  defp in_system?(systems, :us) do
    "ussystem" in systems
  end

  defp in_system?(systems, :uk) do
    "uksystem" in systems
  end

  defp in_system?(_systems, _measurement_system) do
    false
  end

  # A variant's identifier is another candidate's with a part added
  # before or after it.
  defp variant?(unit, units) do
    Enum.any?(units, fn other ->
      other != unit and
        (String.starts_with?(unit, other <> "-") or String.ends_with?(unit, "-" <> other))
    end)
  end

  defp normalize(text) do
    text
    |> String.trim()
    |> String.downcase()
  end

  # ── CLDR index ─────────────────────────────────────────────

  defp cldr_index(locale_id) do
    key = {__MODULE__, locale_id}

    case :persistent_term.get(key, nil) do
      nil ->
        index = build_cldr_index(locale_id)
        Localize.LiteralMemory.cache(key, index)
        index

      index ->
        index
    end
  end

  defp build_cldr_index(locale_id) do
    (locale_entries(locale_id) ++ canonical_entries())
    |> Enum.reduce(%{}, fn {name, candidate}, index ->
      Map.update(index, name, [candidate], &[candidate | &1])
    end)
  end

  defp locale_entries(locale_id) do
    case Localize.Locale.get(locale_id, [:units]) do
      {:ok, units} ->
        implied_values = implied_values(locale_id)

        for style <- @styles,
            {category, category_units} <- Map.get(units, style, %{}),
            category not in @pattern_groups,
            {unit, unit_data} <- category_units,
            {name, plural, placement} <- unit_names(unit_data),
            do:
              {normalize(name),
               %{
                 unit: unit_identifier(unit),
                 category: to_string(category),
                 value: Map.get(implied_values, plural),
                 name: name,
                 placement: placement,
                 canonical: false
               }}

      {:error, _} ->
        []
    end
  end

  # The plural categories that hold one integer alone in the locale,
  # mapped to that integer.
  defp implied_values(locale_id) do
    @implied_value_range
    |> Enum.group_by(&Localize.Number.PluralRule.Cardinal.plural_rule(&1, locale_id))
    |> Enum.flat_map(fn
      {plural, [integer]} -> [{plural, integer}]
      {_plural, _integers} -> []
    end)
    |> Map.new()
  end

  # Locale unit data keys compound identifiers with underscores
  # (`:meter_per_second`, `:kilowatt_hour`), but the canonical CLDR
  # identifier that the parser and `new/1` accept uses hyphens
  # (`meter-per-second`, `kilowatt-hour`). Emit the canonical form so
  # a symbol like "m/s" or "kWh" resolves to a parseable identifier.
  # The transformation is the exact inverse of the identifier→key
  # mapping CLDR applies, so it round-trips every real unit; the only
  # underscore-free pseudo-units ("per", "times", "power2") are never
  # valid identifiers either way.
  defp unit_identifier(unit) do
    unit |> to_string() |> String.replace("_", "-")
  end

  # The canonical identifiers themselves always parse, in every
  # locale: "kilogram" resolves even when the locale's display data
  # calls it something else.
  defp canonical_entries do
    for {category, units} <- Localize.Unit.known_units_by_category(),
        unit <- units,
        do:
          {normalize(unit),
           %{
             unit: to_string(unit),
             category: to_string(category),
             value: nil,
             name: unit,
             placement: nil,
             canonical: true
           }}
  end

  # A unit's names are its display name plus the literal remainder
  # of each pattern once the numeric placeholder is removed, each with
  # the plural category of a pattern that has no placeholder (`nil`
  # otherwise) and where the pattern puts the number. Pattern values
  # are pre-parsed substitution lists such as [0, " kg"]; non-map
  # fields (per_unit_pattern is a bare list) and non-pattern values are
  # skipped.
  defp unit_names(%{} = unit_data) do
    display_name =
      case Map.get(unit_data, :display_name) do
        name when is_binary(name) -> [{name, nil, nil}]
        _other -> []
      end

    pattern_names =
      for {_case_or_field, %{} = plural_patterns} <- unit_data,
          {plural, pattern} <- plural_patterns,
          is_list(pattern),
          name = pattern_literal(pattern),
          name != "",
          do: {name, placeholder_free_plural(plural, pattern), placement(pattern)}

    display_name ++ pattern_names
  end

  defp unit_names(_other) do
    []
  end

  # Where a pattern puts the number: before the name ([0, " kg"]),
  # after it (["B ", 0]), inside it, or nowhere.
  defp placement(pattern) do
    case Enum.find_index(pattern, &is_integer/1) do
      nil -> :none
      0 -> :before
      index when index == length(pattern) - 1 -> :after
      _index -> :inside
    end
  end

  defp placeholder_free_plural(plural, pattern) do
    if Enum.any?(pattern, &is_integer/1) do
      nil
    else
      plural
    end
  end

  defp pattern_literal(pattern) do
    pattern
    |> Enum.filter(&is_binary/1)
    |> Enum.join()
    |> String.trim()
  end

  # ── Custom units ───────────────────────────────────────────

  defp custom_index do
    Localize.Unit.CustomRegistry.all()
    |> Enum.flat_map(fn {name, definition} ->
      category = to_string(Map.get(definition, :category, "custom"))
      candidate = %{unit: to_string(name), category: category, value: nil}

      display_names =
        for {_locale, styles} <- Map.get(definition, :display, %{}),
            {_style, plural_patterns} <- styles,
            {_plural, pattern} <- plural_patterns,
            is_binary(pattern),
            literal = pattern |> String.replace("{0}", "") |> String.trim(),
            literal != "",
            do: literal

      for unit_name <- [to_string(name) | display_names],
          do:
            {normalize(unit_name),
             Map.merge(candidate, %{name: unit_name, placement: nil, canonical: false})}
    end)
    |> Enum.reduce(%{}, fn {name, candidate}, index ->
      Map.update(index, name, [candidate], &[candidate | &1])
    end)
  end
end
