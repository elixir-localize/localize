defmodule Localize.Unit.EveryUnitTest do
  @moduledoc """
  What must be true of every unit in every locale, whatever CLDR's data says
  and without ICU to compare with: `Localize.Unit.to_string/2` writes the
  number and its sign, single spaces, and the text that
  `Localize.Unit.to_parts/2` joins to, and `Localize.Unit.parse/2` reads the
  text back as the same number of the same unit.

  The locales are those the suite installs, or every locale with
  `LOCALIZE_CONFORMANCE=all` (see `Localize.Test.ConformanceLocales`).
  """

  use ExUnit.Case, async: true

  alias Localize.Number.LatinDigits
  alias Localize.Test.ConformanceLocales
  alias Localize.Test.UnitIcuComparison
  alias Localize.Unit

  @moduletag :conformance
  @moduletag timeout: 1_800_000

  @styles [:long, :short, :narrow]

  @numbers [0, 1, 2, 5, -1, -2, 0.5, 1.5, 1234]

  # CLDR's patterns for these cannot be read back. Traditional Chinese writes
  # a decade as its number and a "0", so one and a half is "1.50 年". Dutch has
  # no words for Beaufort's scale, only the number. Welsh writes the speed of
  # light, and Arabic milligrams of glucose per deciliter, without a number
  # and alike for several numbers.
  @unreadable [
    {:zh, "decade"},
    {:nl, "beaufort"},
    {:cy, "light-speed"},
    {:ar, "milligram-ofglucose-per-deciliter"}
  ]

  test "a unit is written with its number, in single spaces, as its parts are" do
    units =
      Enum.reject(UnitIcuComparison.units(), &String.contains?(&1, "-and-"))

    defects =
      each_locale(fn language_tag ->
        numbers = Map.new(@numbers, &{&1, Localize.Number.to_string!(&1, locale: language_tag)})

        for {unit, style, number} <- cases(units),
            options = [locale: language_tag, format: style],
            defect = written_defect(Unit.new!(number, unit), options, numbers[number]),
            defect != :none do
          {language_tag.matched_locale_id, unit, style, number, defect}
        end
      end)

    assert [] = Enum.take(defects, 40)
  end

  test "a unit is read back as the number and unit it was written from" do
    units =
      Unit.known_units_by_category()
      |> Enum.flat_map(fn {_category, units} -> units end)
      |> Enum.map(&to_string/1)

    defects =
      each_locale(fn language_tag ->
        for {unit, style, number} <- cases(units),
            {language_tag.language, unit} not in @unreadable,
            options = [locale: language_tag, format: style],
            {:ok, written} = Unit.to_string(Unit.new!(number, unit), options),
            not read_back?(written, number, unit, options) do
          {language_tag.matched_locale_id, unit, style, number, written}
        end
      end)

    assert [] = Enum.take(defects, 40)
  end

  defp each_locale(function) do
    ConformanceLocales.all()
    |> Task.async_stream(function, timeout: :infinity, ordered: false)
    |> Enum.flat_map(fn {:ok, defects} -> defects end)
  end

  defp cases(units) do
    for unit <- units, style <- @styles, number <- @numbers do
      {unit, style, number}
    end
  end

  defp written_defect(unit, options, number) do
    {:ok, written} = Unit.to_string(unit, options)
    {:ok, parts} = Unit.to_parts(unit, options)

    cond do
      not number_written?(written, number, unit.value) -> {:number, written}
      written =~ ~r/^\s|\s\s|\s$/u -> {:spaces, written}
      Enum.map_join(parts, & &1.value) != written -> {:parts, written}
      true -> :none
    end
  end

  # Zero, one and two may be written by the unit's own form, as the Arabic
  # dual is. The form holds no number but one of the unit's name, the 100 of
  # liters per 100 kilometers.
  defp number_written?(written, number, value) do
    String.contains?(written, number) or
      (value in [0, 1, 2] and not String.starts_with?(latin(written), latin(number)))
  end

  defp latin(text) do
    LatinDigits.latin_decimal_digits(text)
  end

  # Two units may have one name in a locale, "°" for an angle and a
  # temperature. The text is then read as either: as this one when asked for
  # it, or as one that is written with the same text, as pixels and dots are.
  # A unit of a person's age, "day-person", is read as the unit without it.
  defp read_back?(written, number, unit, options) do
    case Unit.parse(written, options) do
      {:ok, %Unit{value: ^number, name: ^unit}} -> true
      {:ok, %Unit{value: ^number} = other} -> same_name?(written, other, unit, options)
      _another_number_or_unread -> false
    end
  end

  defp same_name?(written, other, unit, options) do
    read_as = String.replace_suffix(unit, "-person", "")

    Unit.to_string(other, options) == {:ok, written} or
      Unit.parse(written, [only: read_as] ++ options) == Unit.new(other.value, read_as)
  end
end
