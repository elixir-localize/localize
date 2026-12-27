if Localize.Nif.available?() do
  defmodule Localize.Unit.GrammarIcuTest do
    @moduledoc """
    The grammatical cases and genders of units against ICU's, for every unit
    CLDR lists and one of each kind TR35 composes.
    """

    use ExUnit.Case, async: true

    alias Localize.MinimalPairs
    alias Localize.Test.{ConformanceLocales, Icu, UnitIcuComparison}
    alias Localize.Unit

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    # A number of most plural forms, and a fraction.
    @numbers [1, 2, 5, 1.5]

    @composed ~w(megameter square-kilometer cubic-centimeter liter-per-kilometer
                 kilogram-per-cubic-meter meter-per-square-second newton-meter)

    test "a unit in each case of the locale is written as ICU writes it" do
      units = units()

      ConformanceLocales.icu_unit_locales()
      |> Icu.compare(&cases(&1, &2, units))
      |> Icu.assert_explained([&aliased?/1, &number_kept?/1])
    end

    test "a unit has the gender ICU gives it" do
      units = units()

      ConformanceLocales.icu_unit_locales()
      |> Icu.compare(&genders(&1, &2, units))
      |> Icu.assert_explained([&aliased_gender?/1, &from_the_dictionary?/1])
    end

    defp units do
      Unit.known_units_by_category()
      |> Enum.flat_map(fn {_category, units} -> units end)
      |> Enum.map(&to_string/1)
      |> Enum.concat(@composed)
      |> Enum.uniq()
    end

    defp cases(language_tag, id, units) do
      for unit_case <- grammatical_cases(language_tag), unit <- units, number <- @numbers do
        request = ["unit", id, unit, Atom.to_string(unit_case), to_string(number)]

        {{unit, unit_case, number}, request,
         fn -> string(unit, unit_case, number, language_tag) end}
      end
    end

    # Where a locale has one form of a unit there is no case to ask for.
    defp grammatical_cases(language_tag) do
      {:ok, pairs} = MinimalPairs.grammatical_case(language_tag)
      Map.keys(pairs)
    end

    defp string(unit, unit_case, number, language_tag) do
      number
      |> Unit.new!(unit)
      |> Unit.to_string(locale: language_tag, format: :long, grammatical_case: unit_case)
    end

    defp genders(language_tag, id, units) do
      for unit <- units do
        {unit, ["gender", id, unit], fn -> gender(unit, language_tag) end}
      end
    end

    # The empty string for none, as ICU's answer is.
    defp gender(unit, language_tag) do
      case Unit.grammatical_gender(Unit.new!(1, unit), locale: language_tag) do
        {:ok, gender} -> {:ok, Atom.to_string(gender)}
        {:error, %Localize.ItemNotFoundError{}} -> {:ok, ""}
        {:error, exception} -> {:error, exception}
      end
    end

    # CLDR's root has these units take another's data, all of it in a locale
    # with no name for them. ICU writes them with root's symbol.
    defp aliased?(%{locale: locale, label: {unit, unit_case, number}, ours: ours}) do
      target = UnitIcuComparison.alias_of(unit)

      not is_nil(target) and {:ok, ours} == string(target, unit_case, number, locale) and
        string(unit, :nominative, number, locale) == string(target, :nominative, number, locale)
    end

    defp aliased_gender?(%{locale: locale, label: unit, ours: ours}) do
      target = UnitIcuComparison.alias_of(unit)
      not is_nil(target) and {:ok, ours} == gender(target, locale)
    end

    # A pattern without a place for its number, which ICU writes for 1.5 too.
    defp number_kept?(%{ours: ours, icu: icu}) do
      ours =~ ~r/\p{Nd}/u and not (icu =~ ~r/\p{Nd}/u)
    end

    # CLDR has no gender for the unit, nor for one it derives from, and the
    # locale's inflection dictionary has: an addition ICU does not make.
    defp from_the_dictionary?(%{ours: ours, icu: icu}) do
      icu == "" and ours != ""
    end
  end
end
