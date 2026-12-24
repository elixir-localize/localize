defmodule Localize.Unit.DataTest do
  use ExUnit.Case, async: true

  doctest Localize.Unit.Data

  alias Localize.Unit.Data

  describe "unit_category/1" do
    test "gives the category and key of a CLDR unit" do
      assert Data.unit_category("kilowatt_hour") == {:energy, :kilowatt_hour}
      assert Data.unit_category("microgram") == {:mass, :microgram}
    end

    test "gives nil for a name that is not a CLDR unit" do
      assert is_nil(Data.unit_category("megajoule"))
      assert is_nil(Data.unit_category("foot_per_second"))
      assert is_nil(Data.unit_category("kilowatt-hour"))
      assert is_nil(Data.unit_category(""))
    end

    # The formatter reads a unit at `[:units, style, category, unit]` with
    # the category this map gives, so a unit any locale files elsewhere
    # would never be found. `:compound` holds the compound patterns and
    # `:coordinate` the compass directions, neither of them units.
    test "agrees with the category every available locale files each unit under" do
      for path <- Path.wildcard(Path.join(Localize.Locale.Provider.locale_cache_dir(), "*.etf")),
          %{units: units} = path |> File.read!() |> :erlang.binary_to_term(),
          {style, categories} <- units,
          {category, members} <- categories,
          category not in [:compound, :coordinate],
          {unit, _formats} <- members do
        assert Data.unit_category(Atom.to_string(unit)) == {category, unit},
               "#{Path.basename(path)} files #{inspect(unit)} under #{inspect([style, category])}"
      end
    end
  end

  describe "prefix_components/0" do
    test "returns a non-empty list" do
      refute Enum.empty?(Data.prefix_components())
    end

    test "includes known prefix components" do
      prefixes = Data.prefix_components()
      assert "arc" in prefixes
      assert "british" in prefixes
      assert "fluid" in prefixes
      assert "nautical" in prefixes
      assert "light" in prefixes
    end
  end

  describe "suffix_components/0" do
    test "returns a non-empty list" do
      refute Enum.empty?(Data.suffix_components())
    end

    test "includes known suffix components" do
      suffixes = Data.suffix_components()
      assert "force" in suffixes
      assert "imperial" in suffixes
      assert "metric" in suffixes
      assert "person" in suffixes
      assert "troy" in suffixes
    end
  end

  describe "power_components/0" do
    test "includes square and cubic" do
      powers = Data.power_components()
      assert "square" in powers
      assert "cubic" in powers
    end

    test "includes pow2 through pow15" do
      powers = Data.power_components()

      for n <- 2..15 do
        assert "pow#{n}" in powers
      end
    end
  end

  describe "si_prefix_names/0" do
    test "returns 32 prefixes (24 decimal + 8 binary)" do
      assert Enum.count(Data.si_prefix_names()) == 32
    end

    test "includes common SI prefixes" do
      prefixes = Data.si_prefix_names()
      assert "kilo" in prefixes
      assert "milli" in prefixes
      assert "mega" in prefixes
      assert "nano" in prefixes
      assert "micro" in prefixes
    end

    test "includes binary prefixes" do
      prefixes = Data.si_prefix_names()
      assert "kibi" in prefixes
      assert "mebi" in prefixes
      assert "gibi" in prefixes
    end
  end

  describe "si_prefix_data/0" do
    test "returns maps with type, symbol, and power fields" do
      kilo = Enum.find(Data.si_prefix_data(), &(&1.type == "kilo"))
      assert kilo.symbol == "k"
      assert kilo.power10 == "3"
    end

    test "binary prefix has power2 field" do
      kibi = Enum.find(Data.si_prefix_data(), &(&1.type == "kibi"))
      assert kibi.symbol == "Ki"
      assert kibi.power2 == "10"
    end
  end

  describe "base_units/0" do
    test "returns a non-empty list" do
      assert Enum.count(Data.base_units()) > 100
    end

    test "includes common base units" do
      units = Data.base_units()
      assert "meter" in units
      assert "kilogram" in units
      assert "second" in units
      assert "ampere" in units
      assert "kelvin" in units
    end

    test "includes compound base units" do
      units = Data.base_units()
      assert "nautical-mile" in units
      assert "british-thermal-unit" in units
      assert "light-year" in units
      assert "arc-second" in units
    end

    test "includes generic (added manually)" do
      assert "generic" in Data.base_units()
    end
  end

  describe "categories/0" do
    test "includes common categories" do
      categories = Data.categories()
      assert "length" in categories
      assert "mass" in categories
      assert "speed" in categories
      assert "temperature" in categories
      assert "volume" in categories
    end
  end

  describe "valid_unit_identifiers/0" do
    test "returns a large list" do
      assert Enum.count(Data.valid_unit_identifiers()) > 200
    end

    test "includes known identifiers" do
      ids = Data.valid_unit_identifiers()
      assert "length-kilometer" in ids
      assert "mass-kilogram" in ids
      assert "speed-meter-per-second" in ids
    end
  end
end
