defmodule Localize.Unit.PreferenceTest do
  use ExUnit.Case, async: true

  alias Localize.Test.PreferenceData
  alias Localize.Unit.Preference

  doctest Localize.Unit.Preference

  describe "usage option hardening" do
    test "an unknown usage string falls back to default preferences" do
      unit = Localize.Unit.new!(100, "meter")

      assert Localize.Unit.Preference.preferred_units(unit, usage: "no-such-usage-exists") ==
               Localize.Unit.Preference.preferred_units(unit, usage: :default)
    end

    test "an unknown usage string does not create a new atom" do
      unit = Localize.Unit.new!(100, "meter")
      unique = "usage_atom_probe_#{System.unique_integer([:positive])}"

      {:ok, _units, _options} =
        Localize.Unit.Preference.preferred_units(unit, usage: unique)

      assert_raise ArgumentError, fn ->
        String.to_existing_atom(unique)
      end
    end
  end

  describe "values of any size and kind" do
    test "NaN and the infinities take the largest unit, as TR35 says" do
      for value <- ["NaN", "Infinity", "-Infinity"] do
        unit = Localize.Unit.new!(Decimal.new(value), "meter")

        assert {:ok, [:mile], []} =
                 Preference.preferred_units(unit, usage: :road, territory: :US)
      end
    end

    test "a value past the float range takes the largest unit" do
      for value <- [Integer.pow(10, 400), -Integer.pow(10, 400), Decimal.new("1E+400")],
          {name, territory, expected} <- [
            {"meter", :US, [:mile]},
            {"quettameter", :DE, [:kilometer]},
            {"quectometer", :DE, [:kilometer]}
          ] do
        unit = Localize.Unit.new!(value, name)

        assert {:ok, ^expected, []} =
                 Preference.preferred_units(unit, usage: :road, territory: territory)
      end
    end

    test "a mixed unit is judged by its whole quantity" do
      {:ok, adult} = Localize.Unit.convert(Localize.Unit.new!(66, "inch"), "foot-and-inch")
      {:ok, infant} = Localize.Unit.convert(Localize.Unit.new!(35, "inch"), "foot-and-inch")
      options = [usage: :person_height, territory: :US]

      assert Preference.preferred_units(adult, options) == {:ok, [:foot, :inch], []}
      assert Preference.preferred_units(infant, options) == {:ok, [:inch], []}
    end
  end

  describe "thresholds are compared exactly" do
    test "a value just below a threshold does not meet it" do
      options = [usage: :road, territory: :US]

      for value <- [0.4999999999999, Decimal.new("0.4999999999999")] do
        unit = Localize.Unit.new!(value, "mile")
        assert {:ok, [:foot], _skeleton} = Preference.preferred_units(unit, options)
      end

      for unit <- [Localize.Unit.new!(0.5, "mile"), Localize.Unit.new!(2640, "foot")] do
        assert {:ok, [:mile], _skeleton} = Preference.preferred_units(unit, options)
      end
    end

    test "a threshold in another unit is met exactly at its conversion" do
      options = [usage: :person_height, territory: :US]

      for unit <- [Localize.Unit.new!(36, "inch"), Localize.Unit.new!(0.9144, "meter")] do
        assert Preference.preferred_units(unit, options) == {:ok, [:foot, :inch], []}
      end

      below = Localize.Unit.new!(Decimal.new("0.914399999999"), "meter")
      assert Preference.preferred_units(below, options) == {:ok, [:inch], []}
    end

    test "a value just below one of a unit does not take that unit" do
      options = [usage: :default, territory: :"001"]
      below = Localize.Unit.new!(Decimal.new("0.99999999999"), "square-kilometer")
      exactly = Localize.Unit.new!(1_000_000, "square-meter")

      assert Preference.preferred_units(below, options) == {:ok, [:hectare], []}
      assert Preference.preferred_units(exactly, options) == {:ok, [:square_kilometer], []}
    end
  end

  # CLDR lists the preferences of `consumption` and none of its inverse, which
  # is what `mile-per-gallon` measures.
  describe "a unit whose reciprocal has preferences" do
    test "takes them, from either side" do
      for {value, name, locale, expected} <- [
            {30, "mile-per-gallon", "en-US", "30 miles per gallon"},
            {30, "mile-per-gallon", "de", "7,8 Liter pro 100 Kilometer"},
            {30, "mile-per-gallon", "en-GB", "36 miles per gallon"},
            {7, "liter-per-100-kilometer", "en-US", "34 miles per gallon"},
            {7, "liter-per-100-kilometer", "de", "7 Liter pro 100 Kilometer"}
          ] do
        unit = Localize.Unit.new!(value, name)

        assert {locale, Localize.Unit.to_string(unit, usage: :vehicle_fuel, locale: locale)} ==
                 {locale, {:ok, expected}}
      end
    end
  end

  # TR35 "Compute the preferred output unit", step 4: the units are those of
  # the system's region where "any of the ranked units don't match" it.
  describe "the -u-ms measurement system" do
    test "leaves a region its own units where all of them are of the system" do
      for {locale, usage, expected} <- [
            {"en-SE", :person_height, [:meter, :centimeter]},
            {"en-SE-u-ms-metric", :person_height, [:meter, :centimeter]},
            {"en-SE-u-ms-metric", :road, [:mile_scandinavian]},
            {"en-SE-u-ms-ussystem", :road, [:mile]},
            {"en-US-u-ms-metric", :road, [:kilometer]},
            {"en-US-u-ms-uksystem", :road, [:mile]}
          ] do
        unit = Localize.Unit.new!(20, "kilometer")

        assert {locale, usage, elem(preferred(unit, usage, locale), 1)} ==
                 {locale, usage, expected}
      end
    end

    test "takes the units of the system's region where one is not" do
      beer = Localize.Unit.new!(2, "kilocalorie")
      assert {:ok, [:foodcalorie], []} = preferred(beer, :food, "en-DE-u-ms-ussystem")
      assert {:ok, [:kilocalorie], []} = preferred(beer, :food, "en-DE-u-ms-metric")
      assert {:ok, [:kilocalorie], []} = preferred(beer, :food, "en-US-u-ms-metric")

      petrol = Localize.Unit.new!(20, "liter")
      assert {:ok, [:gallon], []} = preferred(petrol, :fluid, "en-DE-u-ms-ussystem")
      assert {:ok, [:gallon_imperial], []} = preferred(petrol, :fluid, "en-DE-u-ms-uksystem")
      assert {:ok, [:gallon_imperial], []} = preferred(petrol, :fluid, "en-US-u-ms-uksystem")
    end

    test "is not asked where a territory is given" do
      unit = Localize.Unit.new!(20, "kilometer")
      options = [usage: :road, locale: "en-US-u-ms-metric", territory: :US]
      assert {:ok, [:mile], []} = Preference.preferred_units(unit, options)
    end

    defp preferred(unit, usage, locale) do
      Preference.preferred_units(unit, usage: usage, locale: locale)
    end
  end

  describe "the -u-mu measurement unit override" do
    # BCP-47 caps a key's value at eight characters, so CLDR spells the
    # Fahrenheit override `fahrenhe` (`common/bcp47/measure.xml`, key `mu`).
    # Read as a unit identifier it names no unit, so the override used to be
    # dropped as not convertible and the locale's own preference stood.
    # CLDR's own `unitLocalePreferencesTest.txt` carries only `mu-celsius`
    # cases, where the value and the unit happen to be spelled alike, so the
    # fixture never caught it.
    test "fahrenhe names Fahrenheit" do
      unit = Localize.Unit.new!(20, "celsius")

      assert {:ok, [:fahrenheit], []} =
               Localize.Unit.Preference.preferred_units(unit, locale: "de-u-mu-fahrenhe")
    end

    test "celsius and kelvin name themselves" do
      unit = Localize.Unit.new!(20, "fahrenheit")

      assert {:ok, [:celsius], []} =
               Localize.Unit.Preference.preferred_units(unit, locale: "de-u-mu-celsius")

      assert {:ok, [:kelvin], []} =
               Localize.Unit.Preference.preferred_units(unit, locale: "de-u-mu-kelvin")
    end

    test "an override not convertible from the input unit is ignored" do
      # TR35: "mu > ms > rg > (likely) region", but only where the override
      # is convertible — a length asked for in Fahrenheit stays a length.
      assert {:ok, [:meter], []} =
               Localize.Unit.Preference.preferred_units(
                 Localize.Unit.new!(1, "meter"),
                 locale: "de-u-mu-fahrenhe"
               )

      assert {:ok, [:centimeter], []} =
               Localize.Unit.Preference.preferred_units(
                 Localize.Unit.new!(1, "foot"),
                 locale: "de-u-mu-celsius"
               )
    end

    test "a locale carrying no -u- extension keeps its own preference" do
      unit = Localize.Unit.new!(20, "celsius")

      assert {:ok, [:celsius], []} =
               Localize.Unit.Preference.preferred_units(unit, locale: :de)

      assert {:ok, [:fahrenheit], []} =
               Localize.Unit.Preference.preferred_units(unit, locale: :en)
    end

    test "the override reaches the localized unit" do
      assert {:ok, [%Localize.Unit{name: "fahrenheit", value: value}]} =
               Localize.Unit.localize(Localize.Unit.new!(20, "celsius"),
                 locale: "de-u-mu-fahrenhe"
               )

      assert_in_delta value, 68.0, 0.0001
    end
  end

  for t <- PreferenceData.preferences() do
    test_name =
      "##{t.line}: preference for #{inspect(t.input_unit)} with usage #{inspect(t.usage)} " <>
        "in region #{inspect(t.region)} for #{inspect(t.input_double)} " <>
        "is #{inspect(t.output_units)}"

    test test_name do
      assert {:ok, units, _skeleton} =
               Localize.Unit.Preference.preferred_units(
                 Localize.Unit.new!(unquote(t.input_double), unquote(t.input_unit)),
                 usage: unquote(t.usage),
                 territory: unquote(t.region)
               )

      assert Enum.map(units, &to_string/1) == unquote(t.output_units)
    end
  end
end
