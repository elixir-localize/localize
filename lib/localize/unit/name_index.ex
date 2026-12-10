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

  # White space of every kind, Unicode's `White_Space`, including the
  # no-break, narrow no-break and figure spaces CLDR writes in unit names.
  @spaces Enum.map(
            [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680] ++
              Enum.to_list(0x2000..0x200A) ++ [0x2028, 0x2029, 0x202F, 0x205F, 0x3000],
            &<<&1::utf8>>
          )

  # The bidi controls CLDR and right-to-left text put around names and
  # numbers, which carry no meaning of their own: the Arabic letter mark,
  # the left-to-right and right-to-left marks, embeddings, overrides and
  # isolates.
  @bidi_controls Enum.map(
                   [0x061C, 0x200E, 0x200F] ++
                     Enum.to_list(0x202A..0x202E) ++ Enum.to_list(0x2066..0x2069),
                   &<<&1::utf8>>
                 )

  # The system of `Localize.Unit.Data.unit_systems/0` that marks a unit
  # of the SI, ranked first among units of different categories that
  # share a name, so "5 m" is meters where months have the same name.
  @si_system "si"

  # Systems a locale measures some of its own units in beside its main
  # one: Japan's `jpsystem` decides the Japanese cup over the US one, a
  # unit of one category, but not minutes against the Japanese `fun`,
  # which only share the name "分".
  @supplementary_systems ["jpsystem"]

  @doc false
  # Returns the candidate units for a localized unit name: a list of
  # `%{unit: String.t(), category: String.t(), type: String.t() | nil,
  # value: integer() | nil}`, empty when nothing matches. `:category` is
  # the unit's category, `voltage`, and `:type` the unit type CLDR files
  # it under, `electric`. `:value` is the count the name implies when it
  # comes from a pattern with no placeholder, and `nil` when the unit's
  # patterns give that text more than one count.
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
  # * Of units of one category, one in a system the locale measures in
  #   (`measurement_systems`, such as `["metric", "si"]`), so "5 gallons"
  #   is imperial in `en-GB`, Turkish "5 ton" is tonnes and Japanese
  #   "5 カップ" the Japanese cup.
  #
  # * A unit before its variants, the units CLDR names by adding a part
  #   to its identifier, so Japanese "5 秒" and Armenian "5 վայրկյան" are
  #   seconds where `arc-second` has the same name.
  #
  # * A unit of the SI, so "5 m" is meters, not minutes or months, and
  #   German "5 J" joules, not years.
  #
  # * A unit that has the text as a name in more of its forms (styles,
  #   plural forms and cases), so Irish "5 c" is cups, which write "c" in
  #   more forms than centuries do.
  #
  # * A unit of the locale's main measurement system, so Ukrainian "5 т"
  #   is tonnes, a metric unit, where weeks have the name in as many
  #   forms.
  #
  # * A unit CLDR lists in more systems, so Japanese "5 分" is minutes
  #   rather than the Japanese mass unit `fun` (`jpsystem` alone).
  #
  # * The unit identifier.
  def candidates(text, locale_id, measurement_systems \\ [], placement \\ nil) do
    written = fold(text)
    normalized = String.downcase(written)

    {index, _longest} = cldr_index(locale_id)
    cldr = Map.get(index, normalized, [])
    custom = Map.get(custom_index(), normalized, [])

    candidates =
      (cldr ++ custom)
      |> Enum.group_by(& &1.unit)
      |> Enum.map(&merge_entries(&1, written))

    units = Enum.map(candidates, & &1.unit)
    out_of_system = out_of_system(candidates, measurement_systems)
    main_systems = measurement_systems -- @supplementary_systems

    candidates
    |> Enum.sort_by(&rank(&1, units, out_of_system, placement, main_systems))
    |> Enum.map(
      &Map.drop(&1, [:exact, :name, :forms, :placements, :locale_name, :placement, :canonical])
    )
  end

  @doc false
  # The length in bytes of the longest name a unit has in the locale, or
  # in the custom units: text longer than that names no unit.
  @spec longest_name(atom()) :: non_neg_integer()
  def longest_name(locale_id) do
    {_index, longest} = cldr_index(locale_id)

    custom_index()
    |> Map.keys()
    |> Enum.map(&byte_size/1)
    |> Enum.max(fn -> 0 end)
    |> max(longest)
  end

  defp rank(candidate, units, out_of_system, placement, main_systems) do
    systems = unit_systems(candidate.unit)

    {not candidate.exact, not placed?(candidate.placements, placement), not candidate.locale_name,
     candidate.unit in out_of_system, variant?(candidate.unit, units), @si_system not in systems,
     -candidate.forms, not in_system?(systems, main_systems), -length(systems), candidate.unit}
  end

  # The candidates outside the locale's measurement system that share a
  # category with one inside it: `gallon` in `en-GB`, where
  # `gallon-imperial` is in the system. This rule ranks units of one
  # category ahead of the rest; units of different categories are ranked
  # by system only after the SI and their forms, so "5 m" is not months
  # for being in the US system where meters are not.
  defp out_of_system(candidates, measurement_systems) do
    in_system =
      for candidate <- candidates,
          in_system?(unit_systems(candidate.unit), measurement_systems),
          into: MapSet.new(),
          do: candidate.category

    for candidate <- candidates,
        MapSet.member?(in_system, candidate.category),
        not in_system?(unit_systems(candidate.unit), measurement_systems),
        do: candidate.unit
  end

  defp unit_systems(unit) do
    Map.get(Localize.Unit.Data.unit_systems(), unit, [])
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

  defp in_system?(systems, measurement_systems) do
    Enum.any?(systems, &(&1 in measurement_systems))
  end

  # A variant's identifier is another candidate's with a qualifier added
  # before or after it: `arc-second`, `cup-jp`, `gallon-imperial`. A part
  # that is a unit itself makes a compound, as `millimeter-ofhg` is, not
  # a variant.
  defp variant?(unit, units) do
    Enum.any?(units, &variant_of?(unit, &1))
  end

  defp variant_of?(unit, unit) do
    false
  end

  defp variant_of?(unit, other) do
    cond do
      String.starts_with?(unit, other <> "-") ->
        qualifier?(String.replace_prefix(unit, other <> "-", ""))

      String.ends_with?(unit, "-" <> other) ->
        qualifier?(String.replace_suffix(unit, "-" <> other, ""))

      true ->
        false
    end
  end

  defp qualifier?(part) do
    match?({:error, _exception}, Localize.Unit.new(part))
  end

  # A name as it is compared: its spaces of any kind one space, trimmed,
  # and its decimal digits Latin, so Arabic "لتر لكل ١٠٠ كيلومتر" and the
  # same name typed with "100" are one name. Its case is kept, to rank a
  # name written as the text is first.
  @doc false
  # The text without its bidi controls.
  @spec without_bidi_controls(String.t()) :: String.t()
  def without_bidi_controls(text) do
    drop_bidi_controls(text, <<>>)
  end

  for control <- @bidi_controls do
    defp drop_bidi_controls(<<unquote(control), rest::binary>>, acc) do
      drop_bidi_controls(rest, acc)
    end
  end

  defp drop_bidi_controls(<<byte, rest::binary>>, acc) do
    drop_bidi_controls(rest, <<acc::binary, byte>>)
  end

  defp drop_bidi_controls(<<>>, acc) do
    acc
  end

  defp fold(text) do
    text
    |> drop_bidi_controls(<<>>)
    |> spaces(<<>>)
    |> String.trim()
    |> Localize.Number.LatinDigits.latin_decimal_digits()
  end

  defp normalize(text) do
    text
    |> fold()
    |> String.downcase()
  end

  # The text with each run of white space one space, one clause for each
  # kind, matching its bytes where a character begins.
  for space <- @spaces do
    defp spaces(<<unquote(space), rest::binary>>, acc) do
      if String.ends_with?(acc, " ") do
        spaces(rest, acc)
      else
        spaces(rest, <<acc::binary, " ">>)
      end
    end
  end

  defp spaces(<<byte, rest::binary>>, acc) do
    spaces(rest, <<acc::binary, byte>>)
  end

  defp spaces(<<>>, acc) do
    acc
  end

  # ── CLDR index ─────────────────────────────────────────────

  defp cldr_index(locale_id) do
    key = {__MODULE__, :names, locale_id}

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
    index =
      (locale_entries(locale_id) ++ canonical_entries())
      |> Enum.reduce(%{}, fn {name, candidate}, index ->
        Map.update(index, name, [candidate], &[candidate | &1])
      end)

    longest =
      index
      |> Map.keys()
      |> Enum.map(&byte_size/1)
      |> Enum.max(fn -> 0 end)

    {index, longest}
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
               locale_entry(unit_identifier(unit), to_string(category), %{
                 value: Map.get(implied_values, plural),
                 name: fold(name),
                 placement: placement
               })}

      {:error, _} ->
        []
    end
  end

  # An entry's category is the unit's category, `voltage` for `volt`,
  # and its type the unit type the locale files it under, `electric`;
  # `:only` and `:except` accept either.
  defp locale_entry(unit, unit_type, fields) do
    category = Localize.Unit.Category.category(unit) || unit_type
    Map.merge(%{unit: unit, category: category, type: unit_type, canonical: false}, fields)
  end

  # The plural categories that hold one integer alone in the locale,
  # mapped to that integer. A category may hold fractions too, as Hebrew
  # `one` holds 0.5 and Danish `one` 1.5, so "מעלה אחת" (one degree) is
  # written for both; the formatter has lost the fraction, and the
  # integer is the reading.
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
             type: Localize.Unit.Category.unit_type(unit),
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
      candidate = %{unit: to_string(name), category: category, type: category, value: nil}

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
