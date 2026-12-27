defmodule Localize.Unit.RangeAndPartsTest do
  use ExUnit.Case, async: true

  alias Localize.Unit

  doctest Localize.Number.PluralRule.Range

  describe "Unit.to_range_string/3" do
    test "applies the unit pattern once to the numeric range" do
      assert {:ok, "2–5 kilometers"} =
               Localize.Unit.to_range_string(
                 Localize.Unit.new!(2, "kilometer"),
                 Localize.Unit.new!(5, "kilometer"),
                 locale: :en
               )
    end

    test "short format" do
      assert {:ok, "2–5 km"} =
               Localize.Unit.to_range_string(
                 Localize.Unit.new!(2, "kilometer"),
                 Localize.Unit.new!(5, "kilometer"),
                 locale: :en,
                 format: :short
               )
    end

    test "plural-range rules select the pattern category" do
      assert {:ok, "0–1 jour"} =
               Localize.Unit.to_range_string(
                 Localize.Unit.new!(0, "day"),
                 Localize.Unit.new!(1, "day"),
                 locale: :fr
               )

      assert {:ok, "1–2 jours"} =
               Localize.Unit.to_range_string(
                 Localize.Unit.new!(1, "day"),
                 Localize.Unit.new!(2, "day"),
                 locale: :fr
               )
    end

    test "the category is that of the numbers as they are displayed" do
      range = fn first, last, name, options ->
        Localize.Unit.to_range_string(
          Localize.Unit.new!(first, name),
          Localize.Unit.new!(last, name),
          options
        )
      end

      # 1.4 and 1.9 are both singular in French, and 1 and 2 are not.
      whole = [locale: :fr, fractional_digits: 0]
      assert range.(1.4, 1.9, "day", whole) == {:ok, "1–2\u00A0jours"}
      assert range.(1.4, 1.9, "day", whole) == range.(1, 2, "day", locale: :fr)

      # The digits of a `Decimal` that are not displayed do not count.
      for {first, last} <- [{"0", "1.0"}, {"0.0", "1.00"}, {"0", "1"}] do
        assert range.(Decimal.new(first), Decimal.new(last), "day", locale: :fr) ==
                 {:ok, "0–1\u00A0jour"}
      end

      assert range.(0.6, 0.9, "day", locale: :fr, fractional_digits: 1) ==
               {:ok, "0,6–0,9\u00A0jour"}
    end

    test "mismatched units are an error" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Unit.to_range_string(
                 Localize.Unit.new!(2, "kilometer"),
                 Localize.Unit.new!(5, "mile"),
                 locale: :en
               )
    end
  end

  describe "Unit.to_parts/2" do
    test "number parts plus unit and literal segments" do
      assert {:ok,
              [
                %{type: :integer, value: "42"},
                %{type: :literal, value: " "},
                %{type: :unit, value: "meters"}
              ]} = Localize.Unit.to_parts(Localize.Unit.new!(42, "meter"), locale: :en)
    end

    test "narrow format has no literal spacing" do
      {:ok, parts} =
        Localize.Unit.to_parts(Localize.Unit.new!(42, "meter"), locale: :en, format: :narrow)

      assert Enum.map_join(parts, & &1.value) ==
               Localize.Unit.to_string!(Localize.Unit.new!(42, "meter"),
                 locale: :en,
                 format: :narrow
               )
    end

    test "parts concatenate to the formatted string" do
      unit = Localize.Unit.new!(1234.5, "kilometer")
      {:ok, parts} = Localize.Unit.to_parts(unit, locale: :de)
      {:ok, string} = Localize.Unit.to_string(unit, locale: :de)

      assert Enum.map_join(parts, & &1.value) == string
    end

    test "the text of a composed unit is one part" do
      assert Unit.to_parts(Unit.new!(2, "foot-per-second"), locale: :en) ==
               {:ok,
                [
                  %{type: :integer, value: "2"},
                  %{type: :literal, value: " "},
                  %{type: :unit, value: "feet per second"}
                ]}

      assert {:ok, parts} = Unit.to_parts(Unit.new!(5, "curr-usd-per-meter"), locale: :en)

      assert Enum.map(parts, & &1.type) ==
               [:currency, :integer, :decimal, :fraction, :literal, :unit]
    end

    test "a unit without a value is its name" do
      assert Unit.to_parts(Unit.new!("megabyte-per-fortnight"), locale: :en) ==
               {:ok, [%{type: :unit, value: "megabytes per fortnight"}]}

      assert {:error, %Localize.InvalidValueError{}} =
               Unit.to_parts(Unit.new!("curr-usd-per-meter"), locale: :en)
    end
  end

  describe "composed units" do
    @composed ~w(kilogram-meter kilogram-square-meter-per-cubic-second megabyte-per-fortnight
      per-second per-100-kilometer tonne-kilometer-per-hour square-kelvin megameter pow4-meter
      meter-per-pow4-second curr-usd curr-usd-per-meter curr-jpy-per-kilogram-meter)

    test "parts join to the string, for one unit and for a range" do
      for name <- @composed,
          locale <- [:en, :de, :fr, :pl, :ar, :ja, :he],
          format <- [:long, :short, :narrow] do
        options = [locale: locale, format: format]
        [first, last] = for value <- [2, 5.5], do: Unit.new!(value, name)

        {:ok, string} = Unit.to_string(last, options)
        {:ok, parts} = Unit.to_parts(last, options)
        assert {name, options, joined(parts)} == {name, options, string}

        {:ok, range} = Unit.to_range_string(first, last, options)
        {:ok, range_parts} = Unit.to_range_parts(first, last, options)
        assert {name, options, joined(range_parts)} == {name, options, range}
        assert Enum.all?(range_parts, &is_map_key(&1, :source))
      end
    end

    test "a range is written once in the composed pattern" do
      for {name, locale, expected} <- [
            {"megabyte-per-fortnight", :en, "2–5 megabytes per fortnight"},
            {"kilogram-meter", :de, "2–5 Kilogramm⋅Meter"},
            {"per-second", :en, "2–5 per second"},
            {"curr-usd-per-meter", :en, "$2.00\u00A0–\u00A0$5.00 per meter"}
          ] do
        assert Unit.to_range_string(Unit.new!(2, name), Unit.new!(5, name), locale: locale) ==
                 {:ok, expected}
      end
    end

    test "a range of a mixed unit is an error" do
      height = Unit.new!(5, "foot-and-inch")

      assert {:error, %Localize.InvalidValueError{}} =
               Unit.to_range_string(height, height, locale: :en)

      assert {:error, %Localize.InvalidValueError{}} =
               Unit.to_range_parts(height, height, locale: :en)
    end

    test "a unit the locale has no word for is written by its identifier" do
      unit = Unit.new!(5, "cubic-second")
      assert Unit.to_string(unit, locale: :ee) == {:ok, "5 cubic-second"}
      assert Unit.to_string(unit, locale: :en) == {:ok, "5 cubic seconds"}
    end
  end

  defp joined(parts) do
    Enum.map_join(parts, & &1.value)
  end

  describe "PluralRule.Range" do
    test "language without plural-ranges data falls back to the end category" do
      assert {:ok, :other} = Localize.Number.PluralRule.Range.plural_rule(:one, :other, "tlh")
    end
  end

  describe "Localize.Unit.to_parts/2 for several units" do
    test "joins to what to_string/2 writes, for usages, mixed units and lists" do
      {:ok, mixed} = Unit.convert(Unit.new!(70, "inch"), "foot-and-inch")

      units = [
        mixed,
        Unit.new!(-1.83, "meter"),
        Unit.new!(0, "meter"),
        Unit.new!(1.83, "meter", usage: "person-height"),
        Unit.new!(1500, "byte"),
        [Unit.new!(5, "foot"), Unit.new!(6, "inch")],
        [Unit.new!(1, "meter"), Unit.new!(3, "kilogram"), Unit.new!(2, "liter")]
      ]

      for unit <- units,
          usage <- [[], [usage: :person_height], [humanize: true]],
          number <- [[], [max_fractional_digits: 0], [sign_display: :always]],
          locale <- ["en-US", "de", "ar"] do
        options = usage ++ number ++ [locale: locale]
        {:ok, string} = Unit.to_string(unit, options)
        {:ok, parts} = Unit.to_parts(unit, options)
        assert {options, Enum.map_join(parts, & &1.value)} == {options, string}
      end
    end

    test "is an error for a list holding anything but units, as is to_string/2" do
      for units <- [[], [1], [Unit.new!(1, "meter"), 3]] do
        assert {:error, %Localize.InvalidValueError{}} = Unit.to_parts(units)
        assert {:error, %Localize.InvalidValueError{}} = Unit.to_string(units)
      end
    end
  end
end
