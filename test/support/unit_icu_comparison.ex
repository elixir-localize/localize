defmodule Localize.Test.UnitIcuComparison do
  @moduledoc false

  # Compares a unit formatted by Localize with the same unit formatted by
  # ICU, and explains each difference.
  #
  # Localize follows TR35, and ICU departs from it in the ways below. A
  # difference is explained only where the two strings show the reason: each
  # clause of `explains?/4` tests for what TR35 or CLDR says should be there. A
  # difference no clause explains is a defect, here or in the clause, and
  # fails the test.

  alias Localize.Number.LatinDigits
  alias Localize.Unit

  @styles [:long, :short, :narrow]

  # Compounds that CLDR has no pattern for, or not in every locale: one or
  # more of each construction TR35 composes ("Compound Units").
  @compounds ~w(
    cubic-second square-kelvin square-second cubic-kelvin pow2-meter
    square-kilometer cubic-kilometer megameter kilosecond gigawatt microgram
    kibibyte nanosecond megajoule-per-second megabyte-per-second
    meter-per-square-second meter-per-cubic-second kilogram-per-cubic-meter
    joule-per-kelvin liter-per-hour gallon-per-minute meter-per-minute
    foot-per-second liter-per-100-kilometer liter-per-1000-hour
    per-second per-meter per-square-meter per-cubic-second
    newton-meter newton-second pascal-second watt-second volt-second
    second-meter ampere-hour ampere-second kilowatt-hour watt-hour
    tonne-kilometer square-meter-kelvin watt-square-meter
    kilogram-meter-per-second kilogram-square-meter-per-cubic-second
    joule-per-kilogram-kelvin watt-per-square-meter-square-kelvin
    foot-and-inch pound-and-ounce hour-and-minute-and-second
  )

  # Units whose data in CLDR's root is an alias of another unit's. ICU does
  # not follow the alias in the locale, and writes the root's own symbol.
  @aliases %{
    "dot" => "pixel",
    "dot-per-inch" => "pixel-per-inch",
    "dot-per-centimeter" => "pixel-per-centimeter",
    "foodcalorie" => "kilocalorie"
  }

  # ICU writes these in every style but the long one with its number formats
  # for percent and per mille, and not with the unit's own pattern.
  @number_formats ["percent", "permille"]

  # The units inside a compound that CLDR itself names, with a prefix or a
  # power. TR35 uses a precomposed name "at each point in the process"; ICU
  # composes these from "kilo" and "gram", or "square" and "meter".
  @named_parts [
    {"kilogram", [:mass, :kilogram]},
    {"kilometer", [:length, :kilometer]},
    {"square-meter", [:area, :square_meter]}
  ]

  @doc """
  The names of the units compared: every unit CLDR lists, and compounds.

  """
  @spec units() :: [String.t()]
  def units do
    simple =
      Unit.known_units_by_category()
      |> Enum.flat_map(fn {_category, units} -> units end)
      |> Enum.map(&to_string/1)

    Enum.uniq(simple ++ @compounds)
  end

  @doc """
  The unit whose data CLDR's root has a unit take, or `nil`.

  """
  @spec alias_of(String.t()) :: String.t() | nil
  def alias_of(unit) do
    Map.get(@aliases, unit)
  end

  @doc """
  Compares the units in a locale, for each number and each style.

  ### Arguments

  * `language_tag` is a validated `t:Localize.LanguageTag.t/0`.

  * `units` is a list of unit names.

  * `numbers` is a list of numbers.

  ### Returns

  * A list of `{result, case}`, one for each unit, style and number, where
    `result` is `:same`, `:not_formatted_by_icu`, `{:explained, reason}` or
    `:unexplained`, and `case` is `{unit, style, number, ours, icu}`.

  """
  @spec compare(Localize.LanguageTag.t(), [String.t()], [number()]) :: [{term(), tuple()}]
  def compare(language_tag, units, numbers) do
    locale = Localize.LanguageTag.to_string(language_tag)

    for unit <- units, style <- @styles, number <- numbers do
      ours = format(number, unit, language_tag, style)

      icu =
        Localize.Nif.unit_format(number, unit, locale, style: style, max_fraction_digits: 3)

      {result(ours, icu, {unit, style, number, language_tag}), {unit, style, number, ours, icu}}
    end
  end

  defp result(same, same, _context) do
    :same
  end

  defp result({:ok, _ours}, {:error, _exception}, _context) do
    :not_formatted_by_icu
  end

  defp result({:ok, ours}, {:ok, icu}, {unit, style, number, language_tag}) do
    case reason(unit, style, number, language_tag, ours, icu) do
      nil -> :unexplained
      reason -> explained(reason, ours)
    end
  end

  defp result(_ours, _icu, _context) do
    :unexplained
  end

  # No reason excuses a doubled space, or one at either end.
  defp explained(reason, ours) do
    if ours =~ ~r/^\s|\s\s|\s$/u do
      :unexplained
    else
      {:explained, reason}
    end
  end

  defp format(number, unit, language_tag, style) do
    with {:ok, unit} <- Unit.new(number, unit) do
      Unit.to_string(unit, locale: language_tag, format: style)
    end
  end

  defp reason(unit, style, number, language_tag, ours, icu) do
    context = {unit, style, number, language_tag}

    Enum.find(
      [
        :alias,
        :number_format,
        :constant,
        :number_kept,
        :zero_left_out,
        :number_place_or_capital,
        :named_part,
        :singular_power
      ],
      &explains?(&1, context, ours, icu)
    )
  end

  # Ours is what the unit it is an alias of is written as.
  defp explains?(:alias, {unit, style, number, language_tag}, ours, _icu) do
    case @aliases do
      %{^unit => target} -> {:ok, ours} == format(number, target, language_tag, style)
      _not_an_alias -> false
    end
  end

  defp explains?(:number_format, {unit, style, _number, _language_tag}, _ours, _icu) do
    unit in @number_formats and style != :long
  end

  # TR35: "The formatting for these uses the normal number formats for the
  # locale". ICU writes the digits as they are in the identifier, "1000-hour",
  # or in some locales leaves them out.
  defp explains?(:constant, {unit, _style, _number, language_tag}, ours, _icu) do
    case Regex.run(~r/-per-(\d+)-/, unit) do
      [_match, digits] -> constant_written?(String.to_integer(digits), language_tag, ours)
      nil -> false
    end
  end

  # A plural form without a place for its number stands for exactly one
  # number. TR35: "such plural cases are only used for the corresponding exact
  # numeric values, so there is no concern about loss of precision". ICU uses
  # it for -1, or for the first of several units, and the number is lost.
  defp explains?(:number_kept, _context, ours, icu) do
    ours =~ ~r/\p{Nd}/u and number_lost?(ours, icu)
  end

  # TR35 leaves the units of a mixed unit that are zero to the implementation.
  # Localize writes none of them and ICU all, so the numbers are the same but
  # for ICU's zeros. A number with no zero among its units is not explained,
  # and has to be the same text.
  defp explains?(:zero_left_out, {unit, _style, _number, _language_tag}, ours, icu) do
    {zeros, others} = Enum.split_with(numbers(icu), &(&1 =~ ~r/^0+$/))

    String.contains?(unit, "-and-") and match?([_ | _], zeros) and
      others in [numbers(ours), []]
  end

  # Two differences in a composed unit, neither in its words or its number.
  # TR35 takes the place of the number, and the space beside it, from the
  # first unit; ICU takes them from the last pattern it read. And a noun in
  # front of its power is not lowercased, "K²" and "Sekunde³" (decided
  # 2026-12-26).
  defp explains?(:number_place_or_capital, {unit, _style, _number, _language_tag}, ours, icu) do
    unit in @compounds and letters(ours) == letters(icu) and numbers(ours) == numbers(icu)
  end

  # Ours has the locale's own name of a part of the compound, in one of its
  # plural forms, which ICU put together from its pieces.
  defp explains?(:named_part, {unit, style, _number, language_tag}, ours, icu) do
    unit in @compounds and numbers(ours) == numbers(icu) and
      Enum.any?(@named_parts, fn {part, keys} ->
        String.contains?(unit, part) and unit != part and
          language_tag
          |> own_forms([style | keys] ++ [:nominative])
          |> Enum.any?(&written?(ours, &1))
      end)
  end

  # The locale's own singular for a power, "مربع {0}" in Pashto. ICU writes
  # the plural "{0}²" for one.
  defp explains?(:singular_power, {unit, style, _number, language_tag}, ours, icu) do
    unit in @compounds and numbers(ours) == numbers(icu) and
      Enum.any?([:power2, :power3], fn power ->
        language_tag
        |> own_forms([style, :compound, power, :compound_unit_pattern])
        |> Map.take([:one])
        |> Enum.any?(&written?(ours, &1))
      end)
  end

  # The patterns of a unit in the locale's data, by plural form.
  defp own_forms(language_tag, keys) do
    case Localize.Locale.get(language_tag, [:units | keys]) do
      {:ok, %{} = forms} -> forms
      _none -> %{}
    end
  end

  defp written?(ours, {_plural, tokens}) when is_list(tokens) do
    noun =
      tokens
      |> Enum.filter(&is_binary/1)
      |> Enum.join()
      |> letters()

    noun != "" and String.contains?(letters(ours), noun)
  end

  defp written?(_ours, _patterns_of_a_gender) do
    false
  end

  defp constant_written?(constant, language_tag, ours) do
    {:ok, written} = Localize.Number.to_string(constant, locale: language_tag)
    String.contains?(ours, written)
  end

  # The numbers ICU wrote are the last of ours: it left out the first.
  defp number_lost?(ours, icu) do
    [_first | rest] = numbers(ours)
    numbers(icu) == rest
  end

  # The digits of each number of a string, as Latin ones.
  defp numbers(string) do
    ~r/\d+(?:[.,'’٫٬\s\x{00A0}\x{202F}]\d+)*/u
    |> Regex.scan(LatinDigits.latin_decimal_digits(string))
    |> Enum.map(fn [number] -> String.replace(number, ~r/\D/u, "") end)
  end

  # The letters of a string, without numbers, spaces and punctuation.
  defp letters(string) do
    String.replace(plain(string), ~r/[^\p{L}\p{M}²³]/u, "")
  end

  # A string without its spaces and in lower case.
  defp plain(string) do
    string
    |> String.replace(~r/[\s\x{00A0}\x{202F}]/u, "")
    |> String.downcase()
  end
end
