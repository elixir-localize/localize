defmodule Localize.Unit.ParseTest do
  use ExUnit.Case, async: true

  # `Localize.Unit.parse/2` and `parse_unit_name/2` — localized
  # unit-string parsing, mirroring ex_cldr_units' `Cldr.Unit.parse/2`
  # including the :only/:except disambiguation and the ranking of
  # ambiguous names.

  describe "parse/2" do
    test "parses number and unit with or without whitespace" do
      assert {:ok, unit} = Localize.Unit.parse("1kg")
      assert unit.value == 1
      assert unit.name == "kilogram"

      assert {:ok, unit} = Localize.Unit.parse("1 kilogram")
      assert unit.name == "kilogram"

      assert {:ok, unit} = Localize.Unit.parse("23 km")
      assert {unit.value, unit.name} == {23, "kilometer"}
    end

    test "an ambiguous name takes the unit whose name matches its case" do
      # "w" matches watt (narrow "W") and week (narrow "w")
      # case-insensitively; the case written picks one.
      assert {:ok, %{name: "week"}} = Localize.Unit.parse("2w")
      assert {:ok, %{name: "watt"}} = Localize.Unit.parse("2W")
      assert {:ok, %{name: "gigabyte"}} = Localize.Unit.parse("5 GB")
      assert {:ok, %{name: "gigabit"}} = Localize.Unit.parse("5 Gb")
      assert {:ok, %{name: "milliwatt"}} = Localize.Unit.parse("5 mW")
      assert {:ok, %{name: "megawatt"}} = Localize.Unit.parse("5 MW")
      assert {:ok, %{name: "kilogram"}} = Localize.Unit.parse("5 KG")
    end

    test "a name units share takes the unit in more measurement systems, then the base unit" do
      assert {:ok, %{name: "minute"}} = Localize.Unit.parse("5 分", locale: :ja)
      assert {:ok, %{name: "second"}} = Localize.Unit.parse("5 秒", locale: :ja)
      assert {:ok, %{name: "second"}} = Localize.Unit.parse("5 giây", locale: :vi)
      assert {:ok, %{name: "day"}} = Localize.Unit.parse("5 days")
      assert {:ok, %{name: "tonne"}} = Localize.Unit.parse("5 ton", locale: :tr)
      assert {:ok, %{name: "pixel"}} = Localize.Unit.parse("5 px", locale: :"zh-Hant")
      assert {:ok, %{name: "arc-second"}} = Localize.Unit.parse("5 秒", locale: :ja, only: :angle)
    end

    test "a name units share takes the unit with more forms of it, then one in the locale's system" do
      assert {:ok, %{name: "meter"}} = Localize.Unit.parse("5 m")
      assert {:ok, %{name: "meter"}} = Localize.Unit.parse("5m")
      assert {:ok, %{name: "gallon"}} = Localize.Unit.parse("5 gallons")

      assert {:ok, %{name: "gallon-imperial"}} =
               Localize.Unit.parse("5 gallons", locale: :"en-GB")
    end

    test "a name units share takes the unit that puts the number where the text has it" do
      assert {:ok, %{name: "beaufort"}} = Localize.Unit.parse("B 5", locale: :ak)
      assert {:ok, %{name: "byte"}} = Localize.Unit.parse("5 B", locale: :ak)
    end

    test "a name the locale gives a unit comes before another unit's identifier" do
      assert {:ok, %{name: "gallon-imperial"}} =
               Localize.Unit.parse("1 gallon", locale: :"en-001")

      assert {:ok, %{name: "gallon"}} = Localize.Unit.parse("1 gallon")
    end

    test "a name that writes its count in words" do
      assert {:ok, %{value: 2, name: "second"}} = Localize.Unit.parse("ثانيتان", locale: :ar)
      assert {:ok, %{value: 1, name: "second"}} = Localize.Unit.parse("ثانية", locale: :ar)
      assert {:ok, %{value: 2, name: "radian"}} = Localize.Unit.parse("שני רדיאנים", locale: :he)

      assert {:ok, %{value: 2, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("لتران لكل ١٠٠ كيلومتر", locale: :ar)

      assert {:error, %Localize.InvalidValueError{}} = Localize.Unit.parse("days")
    end

    test ":only and :except disambiguate by category or unit name" do
      assert {:ok, unit} = Localize.Unit.parse("2w", only: :duration)
      assert unit.name == "week"

      assert {:ok, unit} = Localize.Unit.parse("2w", except: :duration)
      assert unit.name == "watt"

      assert {:ok, unit} = Localize.Unit.parse("2w", only: ["week"])
      assert unit.name == "week"

      assert {:error, %Localize.UnknownUnitError{}} =
               Localize.Unit.parse("2w", only: :mass)
    end

    test "parses localized unit names and numbers" do
      assert {:ok, unit} = Localize.Unit.parse("2 Tage", locale: :de)
      assert unit.name == "day"

      assert {:ok, unit} = Localize.Unit.parse("2,5 kg", locale: :de)
      assert {unit.value, unit.name} == {2.5, "kilogram"}
    end

    test "canonical compound identifiers parse via the unit grammar" do
      assert {:ok, unit} = Localize.Unit.parse("100 kilometer-per-hour")
      assert unit.name == "kilometer-per-hour"
    end

    test "unit symbols resolving to compound names parse (issue #42)" do
      # The locale name index keys compound units with underscores
      # (:meter_per_second); resolving a symbol must yield the canonical
      # hyphenated identifier the grammar accepts, not the raw key.
      assert {:ok, %{name: "meter-per-second"}} = Localize.Unit.parse("1 m/s")
      assert {:ok, %{name: "kilowatt-hour"}} = Localize.Unit.parse("3 kWh")
      assert {:ok, %{name: "kilometer-per-hour"}} = Localize.Unit.parse("5 km/h")
      assert {:ok, %{name: "mile-per-hour"}} = Localize.Unit.parse("2 mph")
    end

    test "parses units registered at runtime" do
      :ok =
        Localize.Unit.define_unit("cubit", %{
          base_unit: "meter",
          factor: 0.4572,
          category: "length",
          display: %{en: %{long: %{one: "{0} cubit", other: "{0} cubits"}}}
        })

      assert {:ok, unit} = Localize.Unit.parse("5 cubits")
      assert unit.name == "cubit"
    end

    test "unknown names and numberless strings are errors" do
      assert {:error, %Localize.UnknownUnitError{unit: "blorb"}} =
               Localize.Unit.parse("1 blorb")

      assert {:error, %Localize.InvalidValueError{}} = Localize.Unit.parse("no number here")
      assert {:error, %Localize.InvalidValueError{}} = Localize.Unit.parse("42")
      assert {:error, %Localize.InvalidValueError{}} = Localize.Unit.parse("1 2")
    end

    test "a unit name holding a number of its own" do
      assert {:ok, %{value: 2, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("2 liters per 100 kilometers")

      assert {:ok, %{value: 2, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("2 Liter pro 100 Kilometer", locale: :de)

      assert {:ok, %{value: 2, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("2 litres aux 100 km", locale: :fr)

      assert {:ok, %{value: 2, name: "kilowatt-hour-per-100-kilometer"}} =
               Localize.Unit.parse("2 kilowatt-hours per 100 kilometers")
    end

    test "the decimal digits of any system and spaces of any kind read alike in a name" do
      assert {:ok, %{value: 1.5, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("1.5 لتر لكل ١٠٠ كيلومتر", locale: :ar)

      assert {:ok, %{value: 1.5, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("1.5 لتر لكل 100 كيلومتر", locale: :ar)

      assert {:ok, %{value: 2, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("２ liters per １００ kilometers")

      assert {:ok, %{value: 2, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("2\u00A0liters  per\u2009100\u202Fkilometers")
    end

    test "every string Localize writes for a unit with a number in its name parses back" do
      for locale <- [:ar, :en, :de, :fr, :ja, :hi, :fa] do
        {:ok, written} =
          Localize.Unit.to_string(Localize.Unit.new!(1.5, "liter-per-100-kilometer"),
            locale: locale
          )

        assert {:ok, %{name: "liter-per-100-kilometer"}} =
                 Localize.Unit.parse(written, locale: locale),
               "#{locale}: #{written}"
      end
    end

    test "text with many numbers is read in linear time" do
      text = Enum.join(1..20_000, " ") <> " meters"
      {microseconds, result} = :timer.tc(fn -> Localize.Unit.parse(text) end)

      assert {:error, _exception} = result
      assert microseconds < 2_000_000
    end

    test "a name a plural form writes for one integer reads as that integer" do
      assert {:ok, %{value: 1, name: "degree"}} = Localize.Unit.parse("מעלה אחת", locale: :he)

      assert {:ok, %{value: 1, name: "liter-per-100-kilometer"}} =
               Localize.Unit.parse("ליטר/100 ק״מ", locale: :he)

      assert {:ok, %{value: 1, name: "mile-per-gallon"}} =
               Localize.Unit.parse("mil pr. gallon", locale: :da)
    end

    test "a unit's own measurement system ranks units of one category" do
      assert {:ok, %{name: "cup-jp"}} = Localize.Unit.parse("5 カップ", locale: :ja)
      assert {:ok, %{name: "cup"}} = Localize.Unit.parse("5 カップ", locale: :"ja-US")

      assert {:ok, %{name: "gallon-imperial"}} =
               Localize.Unit.parse("5 gallons", locale: :"en-GB")

      assert {:ok, %{name: "tonne"}} = Localize.Unit.parse("5 ton", locale: :tr)
    end

    test "a unit with another unit added is a compound, not a variant" do
      assert {:ok, %{name: "millimeter-ofhg"}} =
               Localize.Unit.parse("1 χιλιοστόμετρο στήλης υδραργύρου", locale: :el)
    end

    test "a name units of different categories share takes the unit of the SI" do
      for locale <- [:und, :kw, :vai, :"ff-Latn-LR", :en] do
        assert {:ok, %{name: "meter"}} = Localize.Unit.parse("5 m", locale: locale),
               "#{locale}"
      end
    end

    test "a unit comes before its variants" do
      assert {:ok, %{name: "second"}} = Localize.Unit.parse("5 վայրկյան", locale: :hy)
      assert {:ok, %{name: "second"}} = Localize.Unit.parse("5 ሰከንድ", locale: :am)
      assert {:ok, %{name: "second"}} = Localize.Unit.parse("5 秒", locale: :ja)
    end

    test ":only and :except accept a category or a CLDR unit type" do
      assert {:ok, %{name: "volt"}} = Localize.Unit.parse("5 V", only: :voltage)
      assert {:ok, %{name: "volt"}} = Localize.Unit.parse("5 V", only: :electric)
      assert {:ok, %{name: "year"}} = Localize.Unit.parse("2 years", only: "year-duration")
      assert {:ok, %{name: "year"}} = Localize.Unit.parse("2 years", only: :duration)

      assert {:error, %Localize.UnknownUnitError{}} =
               Localize.Unit.parse("5 meter", except: :length)

      assert {:ok, %{name: "kilometer-per-hour"}} =
               Localize.Unit.parse("5 kilometer-per-hour", only: :speed)

      assert {:error, %Localize.UnknownUnitError{}} =
               Localize.Unit.parse("5 kilometer-per-hour", except: :speed)
    end

    test "an invalid locale is an error" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Unit.parse("1kg", locale: "zz-invalid!")
    end

    test "parse!/2 returns the unit or raises" do
      assert Localize.Unit.parse!("1kg").name == "kilogram"

      assert_raise Localize.UnknownUnitError, fn ->
        Localize.Unit.parse!("1 blorb")
      end
    end
  end

  describe "parse/2 with native digits, grouping and bidi controls" do
    test "reads a number in the locale's native digits with its native decimal mark" do
      assert {:ok, %{name: "kilogram", value: 1.5}} = Localize.Unit.parse("١٫٥ كغ", locale: :ar)

      assert {:ok, %{name: "kilogram", value: 1234.5}} =
               Localize.Unit.parse("١٬٢٣٤٫٥ كغ", locale: :ar)

      assert {:ok, %{name: "kilogram", value: 1.5}} =
               Localize.Unit.parse("۱٫۵ کلو گرام", locale: :ur)

      assert {:ok, %{name: "liter-per-100-kilometer", value: 1.5}} =
               Localize.Unit.parse("1.5 لتر لكل ١٠٠ كيلومتر", locale: :ar)
    end

    test "requires the locale's group size, so a name may begin with a number" do
      assert {:ok, %{name: "decade", value: 5}} = Localize.Unit.parse("5 10-летий", locale: :ru)
      assert {:ok, %{name: "decade", value: 5}} = Localize.Unit.parse("5 10-літь", locale: :uk)

      assert {:ok, %{name: "kilogram", value: 1234}} =
               Localize.Unit.parse("1 234 кг", locale: :ru)

      assert {:error, _exception} = Localize.Unit.parse("1,23 kg", locale: :en)
    end

    test "ignores bidi controls in the text" do
      lrm = <<0x200E::utf8>>
      rlm = <<0x200F::utf8>>
      isolate = <<0x2067::utf8>>
      pop = <<0x2069::utf8>>

      assert {:ok, %{name: "dot-per-centimeter", value: 5}} =
               Localize.Unit.parse(lrm <> "dpcm" <> rlm <> "5", locale: :he)

      assert {:ok, %{name: "kilogram", value: 5}} = Localize.Unit.parse("5" <> lrm <> "kg")
      assert {:ok, %{name: "kilogram", value: 5}} = Localize.Unit.parse(rlm <> "5 kg")

      assert {:ok, %{name: "kilogram", value: 5}} =
               Localize.Unit.parse(isolate <> "٥ كغ" <> pop, locale: :ar)
    end
  end

  describe "parse_unit_name/2" do
    test "resolves localized names to canonical identifiers" do
      assert Localize.Unit.parse_unit_name("kg") == {:ok, "kilogram"}
      assert Localize.Unit.parse_unit_name("kilograms") == {:ok, "kilogram"}
      assert Localize.Unit.parse_unit_name("Tage", locale: :de) == {:ok, "day"}
    end

    test "applies the same disambiguation options" do
      assert Localize.Unit.parse_unit_name("W") == {:ok, "watt"}
      assert Localize.Unit.parse_unit_name("w", except: :duration) == {:ok, "watt"}
      assert Localize.Unit.parse_unit_name("w", only: :duration) == {:ok, "week"}
    end

    test "unknown names are errors" do
      assert {:error, %Localize.UnknownUnitError{}} = Localize.Unit.parse_unit_name("blorb")
    end

    test "parse_unit_name!/2 returns the name or raises" do
      assert Localize.Unit.parse_unit_name!("kg") == "kilogram"

      assert_raise Localize.UnknownUnitError, fn ->
        Localize.Unit.parse_unit_name!("blorb")
      end
    end
  end

  describe "the number of a unit whose name holds a number or a full stop" do
    test "is read with Latin separators beside a name with native digits" do
      # "1,234" was read as 1.234: the digits of the name chose the separators.
      for {text, locale, value, name} <- [
            {"1,234 لتر/١٠٠ كم", :ar, 1234, "liter-per-100-kilometer"},
            {"1.5 لتر/١٠٠ كم", :ar, 1.5, "liter-per-100-kilometer"},
            {"١٬٢٣٤ لتر/١٠٠ كم", :ar, 1234, "liter-per-100-kilometer"},
            {"١٫٥ لتر/١٠٠ كم", :ar, 1.5, "liter-per-100-kilometer"},
            {"1.234 ចំណុចក្នុង១អ៊ីញ", :km, 1.234, "dot-per-inch"},
            {"1,234 ចំណុចក្នុង១អ៊ីញ", :km, 1234, "dot-per-inch"}
          ] do
        assert Localize.Unit.parse(text, locale: locale) == Localize.Unit.new(value, name)
      end
    end

    test "is read whole before the full stop that ends the name" do
      for {text, value} <- [
            {"kimar awon ruwa 5.", 5},
            {"kimar awon ruwa 1.5.", 1.5},
            {"kimar awon ruwa 1,234.5.", 1234.5}
          ] do
        assert Localize.Unit.parse(text, locale: :ha) ==
                 Localize.Unit.new(value, "fluid-ounce-metric")
      end
    end
  end

  describe "parse/2 of two numbers side by side" do
    test "is an error, not a raise" do
      for text <- [
            "1+1m",
            "1-1 m",
            "-1-1m",
            "m 1+2",
            "m 3-2",
            "12-1.",
            "1+1'",
            "٣+1\"",
            "1-1\u0301"
          ],
          locale <- [:en, :de, :ar, :es] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Localize.Unit.parse(text, locale: locale)
      end
    end
  end
end
