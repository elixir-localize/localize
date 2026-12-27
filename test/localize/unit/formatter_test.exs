defmodule Localize.Unit.FormatterTest do
  use ExUnit.Case, async: true

  doctest Localize.Unit

  alias Localize.Unit

  describe "to_string/2 with simple units" do
    test "formats meter in long style" do
      {:ok, unit} = Unit.new(42, "meter")
      assert {:ok, "42 meters"} = Unit.to_string(unit)
    end

    test "formats singular meter" do
      {:ok, unit} = Unit.new(1, "meter")
      assert {:ok, "1 meter"} = Unit.to_string(unit)
    end

    test "formats in short style" do
      {:ok, unit} = Unit.new(42, "meter")
      assert {:ok, "42 m"} = Unit.to_string(unit, format: :short)
    end

    test "formats in narrow style" do
      {:ok, unit} = Unit.new(42, "meter")
      {:ok, result} = Unit.to_string(unit, format: :narrow)
      assert String.contains?(result, "42")
      assert String.contains?(result, "m")
    end

    test "formats kilogram" do
      {:ok, unit} = Unit.new(2.5, "kilogram")
      {:ok, result} = Unit.to_string(unit)
      assert String.contains?(result, "kilogram")
    end

    test "formats celsius" do
      {:ok, unit} = Unit.new(100, "celsius")
      {:ok, result} = Unit.to_string(unit, format: :short)
      assert String.contains?(result, "°C")
    end
  end

  describe "to_string/2 with compound units" do
    test "formats mile-per-hour in long style" do
      {:ok, unit} = Unit.new(60, "mile-per-hour")
      assert {:ok, "60 miles per hour"} = Unit.to_string(unit)
    end

    test "formats mile-per-hour in short style" do
      {:ok, unit} = Unit.new(60, "mile-per-hour")
      assert {:ok, "60 mph"} = Unit.to_string(unit, format: :short)
    end
  end

  describe "to_string/2 with per-compounds that have no direct CLDR pattern" do
    test "composes foot-per-second from the numerator and per-pattern" do
      {:ok, unit} = Unit.new(2, "foot-per-second")
      assert {:ok, "2 feet per second"} = Unit.to_string(unit)
    end

    test "composes a singular pattern-less per-compound" do
      {:ok, unit} = Unit.new(1, "foot-per-second")
      assert {:ok, "1 foot per second"} = Unit.to_string(unit)
    end

    test "composes gram-per-hour" do
      {:ok, unit} = Unit.new(2, "gram-per-hour")
      assert {:ok, "2 grams per hour"} = Unit.to_string(unit)
    end

    test "composes a pattern-less per-compound in short style" do
      {:ok, unit} = Unit.new(2, "foot-per-second")
      assert {:ok, "2 ft/s"} = Unit.to_string(unit, format: :short)
    end

    test "keeps every unit of a denominator that is a product of units" do
      {:ok, unit} = Unit.new(2, "joule-per-kilogram-kelvin")
      assert {:ok, "2 joules per kilogram-kelvin"} = Unit.to_string(unit)
      assert {:ok, "2 J/kg⋅K"} = Unit.to_string(unit, format: :short)
      assert {:ok, "2\u00A0Joule pro Kilogramm⋅Kelvin"} = Unit.to_string(unit, locale: :de)

      {:ok, unit} = Unit.new(1, "watt-per-square-meter-kelvin")
      assert {:ok, "1 watt per square meter-kelvin"} = Unit.to_string(unit)
    end

    test "composes with a powered denominator" do
      {:ok, unit} = Unit.new(2, "pound-per-square-inch")
      assert {:ok, "2 pounds per square inch"} = Unit.to_string(unit)
    end

    test "composes in German using the locale per-pattern" do
      {:ok, unit} = Unit.new(2, "foot-per-second")
      assert {:ok, "2 Fuß pro Sekunde"} = Unit.to_string(unit, locale: :de)
    end

    test "still prefers a direct CLDR pattern when one exists" do
      {:ok, unit} = Unit.new(3, "meter-per-second")
      assert {:ok, "3 meters per second"} = Unit.to_string(unit)
    end
  end

  describe "to_string/2 with times-compounds that have no direct CLDR pattern (issue #43)" do
    test "composes tonne-kilometer from the component nouns and times pattern" do
      {:ok, unit} = Unit.new(5, "tonne-kilometer")
      assert {:ok, "5 metric ton-kilometers"} = Unit.to_string(unit)
    end

    test "keeps the leading component singular and pluralizes the trailing one" do
      {:ok, unit} = Unit.new(1, "tonne-kilometer")
      assert {:ok, "1 metric ton-kilometer"} = Unit.to_string(unit)
    end

    test "composes a times-compound in short style with the ⋅ pattern" do
      {:ok, unit} = Unit.new(5, "tonne-kilometer")
      # U+22C5 DOT OPERATOR joins the short unit symbols.
      assert {:ok, "5 t⋅km"} = Unit.to_string(unit, format: :short)
    end

    test "pluralizes every component in French per its CLDR times derivation" do
      {:ok, unit} = Unit.new(5, "tonne-kilometer")
      # French's grammaticalFeatures derivation sets times value0="compound",
      # so both components are plural (unlike the root default's leading
      # singular), and the number is separated by a non-breaking space
      # (U+00A0). This matches ICU exactly.
      assert {:ok, "5 tonnes-kilomètres"} = Unit.to_string(unit, locale: :fr)
    end

    test "still prefers a direct CLDR pattern for a precomposed times-compound" do
      {:ok, unit} = Unit.new(5, "newton-meter")
      assert {:ok, "5 newton-meters"} = Unit.to_string(unit)
    end
  end

  # Composed as TR35 "Compound Units" does, from CLDR's `power2`, `power3`,
  # prefix, `times` and `per` patterns.
  describe "a unit with a power CLDR has no name for" do
    test "is composed from the locale's power pattern, in its plural and gender" do
      for {locale, value, name, expected} <- [
            {:en, 1, "cubic-second", "1 cubic second"},
            {:en, 5, "square-kelvin", "5 square kelvins"},
            {:de, 5, "cubic-second", "5 Kubiksekunden"},
            {:fr, 5, "square-newton", "5 newtons carrés"},
            {:es, 5, "cubic-second", "5 segundos cúbicos"},
            {:es, 5, "square-hour", "5 horas cuadradas"},
            {:pl, 1, "cubic-second", "1 sekunda sześcienna"},
            {:pl, 5, "cubic-second", "5 sekund sześciennych"},
            {:ja, 5, "cubic-second", "5 立方秒"}
          ] do
        assert {:ok, written} = Unit.to_string(Unit.new!(value, name), locale: locale)
        assert plain_spaces(written) == expected
      end
    end

    test "takes the grammatical case" do
      unit = Unit.new!(5, "cubic-second")

      assert {:ok, "5 sekundom sześciennych"} =
               Unit.to_string(unit, locale: :pl, grammatical_case: :dative)
    end

    test "is written with its symbol in the short and narrow formats" do
      unit = Unit.new!(1, "meter-per-cubic-second")

      assert {:ok, "1 m/sec³"} = Unit.to_string(unit, locale: :en, format: :short)
      assert {:ok, "1 m/s³"} = Unit.to_string(unit, locale: :es, format: :short)
      assert {:ok, "1m/s³"} = Unit.to_string(unit, locale: :en, format: :narrow)
    end

    test "is named below the per, above it, and in a product" do
      for {name, expected} <- [
            {"meter-per-cubic-second", "5 Meter pro Kubiksekunde"},
            {"cubic-hour-per-meter", "5 Kubikstunden pro Meter"},
            {"watt-per-square-meter-square-kelvin", "5 Watt pro Quadratmeter⋅Quadratkelvin"},
            {"meter-square-second", "5 Meter⋅Quadratsekunden"},
            {"kilogram-square-meter-per-cubic-second",
             "5 Kilogramm⋅Quadratmeter pro Kubiksekunde"},
            {"curr-usd-per-cubic-second", "5,00 $ pro Kubiksekunde"}
          ] do
        assert {:ok, written} = Unit.to_string(Unit.new!(5, name), locale: :de)
        assert plain_spaces(written) == expected
      end
    end

    test "keeps the case of a symbol in a locale without long names" do
      # Lowercased, a square megameter would read as a square millimeter.
      assert {:ok, "1 Mm²"} = Unit.to_string(Unit.new!(1, "square-megameter"), locale: :agq)
    end

    test "has a display name" do
      assert {:ok, "cubic seconds"} = Unit.display_name("cubic-second", locale: :en)
      assert {:ok, "segundos cúbicos"} = Unit.display_name("cubic-second", locale: :es)
      assert {:ok, "sekundy sześcienne"} = Unit.display_name("cubic-second", locale: :pl)
      assert {:ok, "metric ton-kilometers"} = Unit.display_name("tonne-kilometer", locale: :en)
    end

    test "agrees with CLDR's own name where CLDR has one" do
      # `square-meter` is CLDR's and `square-dekameter` is composed.
      for {name, expected} <- [
            {"square-meter", "5 mètres carrés"},
            {"square-dekameter", "5 décamètres carrés"}
          ] do
        assert {:ok, written} = Unit.to_string(Unit.new!(5, name), locale: :fr)
        assert plain_spaces(written) == expected
      end
    end
  end

  describe "a compound with a prefixed unit, or with nothing before the per" do
    test "names a unit with an SI or a binary prefix" do
      for {name, expected} <- [
            {"megajoule-per-second", "5 megajoules per second"},
            {"cubic-megameter", "5 cubic megameters"},
            {"meter-per-kibisecond", "5 meters per kibisecond"}
          ] do
        assert {:ok, ^expected} = Unit.to_string(Unit.new!(5, name), locale: :en)
      end

      assert {:ok, "5 Meter pro Kibisekunde"} =
               Unit.to_string(Unit.new!(5, "meter-per-kibisecond"), locale: :de)
    end

    test "writes the number alone before the per" do
      assert {:ok, "5 per second"} = Unit.to_string(Unit.new!(5, "per-second"), locale: :en)

      assert {:ok, "5/s"} =
               Unit.to_string(Unit.new!(5, "per-second"), locale: :de, format: :short)

      assert {:ok, "5 per cubic second"} =
               Unit.to_string(Unit.new!(5, "per-cubic-second"), locale: :en)
    end
  end

  describe "a denominator with a constant" do
    test "formats the constant as a number and takes its plural" do
      for {locale, name, expected} <- [
            {:en, "liter-per-1000-square-hour", "3 liters per 1,000 square hours"},
            {:de, "liter-per-1000-square-hour", "3 Liter pro 1.000 Quadratstunden"},
            {:pl, "liter-per-100-square-hour", "3 litry na 100 godzin kwadratowych"},
            {:en, "meter-per-1e6-second", "3 meters per 1,000,000 seconds"},
            {:en, "meter-per-100", "3 meters per 100"},
            {:en, "curr-usd-per-100", "$3.00 per 100"}
          ] do
        assert {:ok, written} = Unit.to_string(Unit.new!(3, name), locale: locale)
        assert plain_spaces(written) == expected
      end
    end

    test "uses the caller's number system" do
      unit = Unit.new!(5, "meter-per-1000-second")

      assert {:ok, written} = Unit.to_string(unit, locale: :ar, number_system: :arab)
      assert written =~ "٥"
      assert written =~ "١٬٠٠٠"
    end

    test "writes a constant too large for a number as it is named" do
      assert {:ok, "3 meters per 1e99999 second"} =
               Unit.to_string(Unit.new!(3, "meter-per-1e99999-second"), locale: :en)
    end
  end

  describe "a compound with a fourth or higher power" do
    test "is written on either side of the per, and in a product" do
      for {name, expected} <- [
            {"pow4-meter", "3 meters⁴"},
            {"pow12-kilometer", "3 kilometers¹²"},
            {"meter-per-pow4-second", "3 meters per second⁴"},
            {"meter-per-pow15-second", "3 meters per second¹⁵"},
            {"meter-per-pow4-millisecond", "3 meters per millisecond⁴"},
            {"kilogram-per-pow4-meter", "3 kilograms per meter⁴"},
            {"watt-per-square-meter-pow4-kelvin", "3 watts per square meter-kelvin⁴"},
            {"liter-per-100-pow4-kilometer", "3 liters per 100 kilometers⁴"},
            {"curr-usd-per-pow4-meter", "$3.00 per meter⁴"},
            {"pow4-meter-per-second", "3 meters⁴ per second"},
            {"meter-pow4-second", "3 meter-seconds⁴"}
          ] do
        assert {:ok, ^expected} = Unit.to_string(Unit.new!(3, name), locale: :en)
      end
    end

    test "is written in every format, locale and function that names the unit" do
      unit = Unit.new!(1, "meter-per-pow4-second")

      assert {:ok, "1 m/sec⁴"} = Unit.to_string(unit, locale: :en, format: :short)
      assert {:ok, "1m/s⁴"} = Unit.to_string(unit, locale: :en, format: :narrow)
      assert {:ok, "1 Meter pro Sekunde⁴"} = Unit.to_string(unit, locale: :de)
      assert {:ok, "meters per second⁴"} = Unit.display_name(unit, locale: :en)

      assert {:ok, "1 Meter pro Sekunde⁴"} =
               Unit.to_string(unit, locale: :de, grammatical_case: :accusative)

      assert {:ok, iolist} = Unit.to_iolist(unit, locale: :en)
      assert IO.iodata_to_binary(iolist) == "1 meter per second⁴"
    end

    test "is written as squares and cubes are in the short and narrow formats" do
      for locale <- [:en, :de, :fr, :ja, :ar, :pl, :he, :hi], format <- [:short, :narrow] do
        written = fn name ->
          {:ok, string} = Unit.to_string(Unit.new!(3, name), locale: locale, format: format)
          string
        end

        assert written.("pow4-kelvin") ==
                 String.replace(written.("square-kelvin"), "²", "⁴")

        assert written.("meter-per-pow4-kelvin") ==
                 String.replace(written.("meter-per-square-kelvin"), "²", "⁴")
      end
    end

    test "is inflected before its exponent, and not at all where it is a symbol" do
      for {locale, unit_case, name, format, expected} <- [
            {:tr, :genitive, "pow4-meter", :long, "3 metrenin⁴"},
            {:tr, :genitive, "pow4-meter", :short, "3 m⁴"},
            {:tr, :genitive, "square-meter", :short, "3 m²"},
            {:tr, :genitive, "square-meter", :long, "3 metrekarenin"},
            {:fi, :genitive, "square-meter", :short, "3 m²"},
            {:he, :genitive, "pow4-meter", :long, "3 מטרים⁴"},
            {:fr, :accusative, "pow4-meter", :long, "3\u00A0mètres⁴"},
            {:fi, :genitive, "pow4-meter", :long, "3 metrin⁴"}
          ],
          inflect <- [:safe, :always] do
        options = [locale: locale, grammatical_case: unit_case, format: format, inflect: inflect]
        assert Unit.to_string(Unit.new!(3, name), options) == {:ok, expected}
      end
    end

    test "is written in parts and in a range" do
      unit = Unit.new!(3, "meter-per-pow4-second")

      assert {:ok, parts} = Unit.to_parts(unit, locale: :en)
      assert List.last(parts) == %{type: :unit, value: "meters per second⁴"}

      assert Unit.to_range_string(unit, Unit.new!(5, "meter-per-pow4-second"), locale: :en) ==
               {:ok, "3–5 meters per second⁴"}
    end
  end

  describe "a product whose first unit is written without a number" do
    # The singular has no number in Arabic and Syriac, nor for some units in
    # Slovak, and the first unit of a product is in the singular.
    test "has the number of the first unit that is written with one" do
      for {locale, format, name, expected} <- [
            {:ar, :long, "meter-second", "3 متر⋅ثوان"},
            {:ar, :short, "meter-second", "3 متر⋅ث"},
            {:ar, :long, "gram-meter-second", "3 غرام⋅متر⋅ثوان"},
            {:ar, :long, "ampere-hour", "3 ساعة⋅أمبير"},
            {:sk, :long, "pascal-second", "3 pascal⋅sekundy"}
          ] do
        unit = Unit.new!(3, name)
        assert Unit.to_string(unit, locale: locale, format: format) == {:ok, expected}
        assert {:ok, parts} = Unit.to_parts(unit, locale: locale, format: format)
        assert Enum.map_join(parts, & &1.value) == expected
      end
    end

    test "says one and two as the forms of its units do" do
      for {locale, number, name, expected} <- [
            {:ar, 1, "meter-second", "متر⋅ثانية"},
            {:ar, 2, "meter-second", "متر⋅ثانيتان"},
            {:ar, 2, "gram-volt-hour", "2 غرام⋅فولت⋅ساعتان"},
            {:he, 2, "meter-second", "2 מטר⋅שתי שניות"}
          ] do
        assert Unit.to_string(Unit.new!(number, name), locale: locale) == {:ok, expected}
      end
    end

    test "has the number in every language" do
      for locale <- [:ar, :syr, :he, :sw, :mt, :ga, :cy, :sl, :br, :gd],
          number <- [3, 5, 11, 100] do
        {:ok, string} = Unit.to_string(Unit.new!(number, "meter-second"), locale: locale)
        assert string =~ Integer.to_string(number), "#{locale}: #{string}"
      end
    end
  end

  describe "a plural form with no place for a number" do
    test "is written for the number it says" do
      for {locale, number, name, expected} <- [
            {:ar, 1, "second", "ثانية"},
            {:ar, 2, "second", "ثانيتان"},
            {:ar, Decimal.new("1.0"), "second", "ثانية"},
            {:he, 2, "degree", "שתי מעלות"},
            {:sk, 1, "joule", "joule"}
          ] do
        assert Unit.to_string(Unit.new!(number, name), locale: locale) == {:ok, expected}
      end

      assert Unit.to_string(Unit.new!(-1, "second"), locale: :ar, sign_display: :never) ==
               {:ok, "ثانية"}
    end

    test "is not written for a number with a sign, another number, or a range" do
      for {locale, number, name, options, expected} <- [
            {:ar, -1, "second", [], "\u200E-1 ثانية"},
            {:ar, -2, "second", [], "\u200E-2 ثانية"},
            {:ar, 1, "second", [sign_display: :always], "\u200E+1 ثانية"},
            {:ar, -2, "meter-second", [], "\u200E-2 متر⋅ثانية"},
            {:he, -2, "second", [], "\u200E-2 שניות"},
            {:he, 0.5, "degree", [], "0.5 מעלות"},
            {:da, 1.5, "mile-per-gallon", [], "1,5 mil pr. gallon"},
            {:cy, 5, "light-speed", [], "5 golau"}
          ] do
        unit = Unit.new!(number, name)
        options = [locale: locale] ++ options
        assert Unit.to_string(unit, options) == {:ok, expected}
        assert {:ok, parts} = Unit.to_parts(unit, options)
        assert Enum.map_join(parts, & &1.value) == expected
      end

      zero = Unit.new!(0, "joule")
      one = Unit.new!(1, "joule")
      assert {:ok, "0 – 1 joulov"} = Unit.to_range_string(zero, one, locale: :sk)
      assert {:ok, parts} = Unit.to_range_parts(zero, one, locale: :sk)
      assert Enum.map_join(parts, & &1.value) == "0 – 1 joulov"
    end

    test "is not written for a unit of a custom definition either" do
      Unit.define_unit("one-word-test", %{
        base_unit: "meter",
        factor: 2.0,
        category: "length",
        display: %{en: %{long: %{one: "a word", other: "{0} words", display_name: "words"}}}
      })

      assert {:ok, "a word"} = Unit.to_string(Unit.new!(1, "one-word-test"), locale: :en)
      assert {:ok, "-1 words"} = Unit.to_string(Unit.new!(-1, "one-word-test"), locale: :en)
    end
  end

  describe "a power of two or three written pow2 or pow3" do
    test "is the square or cubic unit" do
      assert %Unit{name: "square-meter"} = square = Unit.new!(3, "pow2-meter")
      assert %Unit{name: "cubic-meter"} = Unit.new!(3, "pow3-meter")
      assert {:ok, "3 square meters"} = Unit.to_string(square, locale: :en)

      assert {:ok, "3 meters per second squared"} =
               Unit.to_string(Unit.new!(3, "meter-per-pow2-second"), locale: :en)
    end
  end

  describe "to_string/2 with locales" do
    test "formats in German" do
      {:ok, unit} = Unit.new(2.5, "kilogram")
      {:ok, result} = Unit.to_string(unit, locale: :de)
      assert String.contains?(result, "Kilogramm")
    end

    test "formats in French" do
      {:ok, unit} = Unit.new(42, "meter")
      {:ok, result} = Unit.to_string(unit, locale: :fr)
      assert String.contains?(result, "mètre")
    end
  end

  describe "to_string/2 with zero and fractional values" do
    test "formats zero" do
      {:ok, unit} = Unit.new(0, "meter")
      {:ok, result} = Unit.to_string(unit)
      assert String.contains?(result, "0")
      assert String.contains?(result, "meter")
    end

    test "formats fractional value" do
      {:ok, unit} = Unit.new(1.5, "meter")
      {:ok, result} = Unit.to_string(unit)
      assert String.contains?(result, "1.5")
    end
  end

  describe "to_string/2 with Decimal values" do
    test "an integer-valued Decimal selects the :one plural form" do
      # Decimal "1" renders as "1" — v=0, so :one in en.
      assert Unit.to_string(Unit.new!(Decimal.new("1"), "meter")) == {:ok, "1 meter"}
    end

    test "a fraction the default pattern does not render does not reach the plural" do
      # Decimal "1.0" carries one decimal place, but the default pattern
      # (`#,##0.###`, minimum 0 fraction digits) renders it as "1". TR35
      # defines the operands over the source number — "the visual appearance
      # of the digits of the result" — so v=0 and the noun is singular. The
      # digits the reader sees decide, not the digits that went in.
      assert Unit.to_string(Unit.new!(Decimal.new("1.0"), "meter")) == {:ok, "1 meter"}
    end

    test "a fraction the pattern does render selects the :other plural form" do
      # The same Decimal, asked to show its decimal place: "1.0" is v=1, and
      # every visible fraction is :other in en.
      assert Unit.to_string(Unit.new!(Decimal.new("1.0"), "meter"), fractional_digits: 1) ==
               {:ok, "1.0 meters"}
    end

    test "a Decimal greater than one selects the :other plural form" do
      assert Unit.to_string(Unit.new!(Decimal.new("2"), "meter")) == {:ok, "2 meters"}
    end
  end

  # TR35 defines the plural operands over the source number, "the visual
  # appearance of the digits of the result", so the category has to follow the
  # formatted output. Selecting on the input value is wrong in both directions:
  # a fraction can be rendered away, and one can be added that was never there.
  describe "to_string/2 plural selection follows the rendered digits" do
    test "a float whose fraction is not rendered is singular" do
      assert Unit.to_string(Unit.new!(1.0, "hectare"), locale: "en") == {:ok, "1 hectare"}
      assert Unit.to_string(Unit.new!(1, "hectare"), locale: "en") == {:ok, "1 hectare"}
    end

    test "digits the options add are plural, whatever the input was" do
      # The converse case: nothing about the input 1 suggests a fraction, but
      # it renders as "1.00" and v=2 is :other in en.
      for value <- [1, 1.0, Decimal.new("1")] do
        assert Unit.to_string(Unit.new!(value, "hectare"), locale: "en", fractional_digits: 2) ==
                 {:ok, "1.00 hectares"},
               "#{inspect(value)} with two fraction digits should be plural"
      end
    end

    test "an integer and the float that renders identically agree" do
      # The whole class of bug in one assertion: if two values render the same
      # number, they must render the same noun.
      for {integer, float} <- [{1, 1.0}, {2, 2.0}, {0, 0.0}, {21, 21.0}],
          unit <- ~w(hectare meter second) do
        assert Unit.to_string(Unit.new!(integer, unit), locale: "en") ==
                 Unit.to_string(Unit.new!(float, unit), locale: "en"),
               "#{integer} and #{float} #{unit} rendered differently"
      end
    end

    test "across locales with richer plural systems" do
      # English only distinguishes one/other, so it hides most of this. Russian
      # and Czech separate few and many on the same v=0 operand.
      for locale <- ~w(ru cs pl ar he) do
        for {integer, float} <- [{1, 1.0}, {2, 2.0}, {5, 5.0}, {21, 21.0}] do
          assert Unit.to_string(Unit.new!(integer, "meter"), locale: locale) ==
                   Unit.to_string(Unit.new!(float, "meter"), locale: locale),
                 "#{locale}: #{integer} and #{float} meters rendered differently"
        end
      end
    end

    test "a genuinely visible fraction is still plural" do
      assert Unit.to_string(Unit.new!(1.5, "hectare"), locale: "en") == {:ok, "1.5 hectares"}
      assert Unit.to_string(Unit.new!(0.5, "hectare"), locale: "en") == {:ok, "0.5 hectares"}
    end

    test "the count comes from the rendered digits, not the localized glyphs" do
      # `hi-u-nu-deva` renders in Devanagari, so a plural derived by reading
      # the formatted string back would have to transliterate first.
      assert {:ok, formatted} = Unit.to_string(Unit.new!(1.0, "meter"), locale: "hi-u-nu-deva")
      assert {:ok, ^formatted} = Unit.to_string(Unit.new!(1, "meter"), locale: "hi-u-nu-deva")
    end
  end

  describe "to_string/2 with a mixed unit's value" do
    test "writes the value convert/2 gives a mixed unit as TR35 writes a mixed unit" do
      {:ok, height} = Unit.convert(Unit.new!(70, "inch"), "foot-and-inch")
      assert height.value == [5, 10.0]
      assert {:ok, "5 feet, 10 inches"} = Unit.to_string(height)
      assert {:ok, "5 Fuß, 10 Zoll"} = Unit.to_string(height, locale: :de)
    end

    test "is joined with the list for units, in the width of the units" do
      {:ok, height} = Unit.convert(Unit.new!(70, "inch"), "foot-and-inch")

      for {options, expected} <- [
            {[locale: :en], "5 feet, 10 inches"},
            {[locale: :en, format: :short], "5 ft, 10 in"},
            {[locale: :en, format: :narrow], "5′ 10″"},
            {[locale: :en, list_options: [list_style: :standard]], "5 feet and 10 inches"}
          ] do
        assert {options, Unit.to_string(height, options)} == {options, {:ok, expected}}
      end
    end

    test "writes the minus sign once, carries the last unit and keeps a Decimal's digits" do
      {:ok, negative} = Unit.convert(Unit.new!(-70, "inch"), "foot-and-inch")
      assert {:ok, "-5 feet, 10 inches"} = Unit.to_string(negative)

      {:ok, carried} = Unit.convert(Unit.new!(71.99999, "inch"), "foot-and-inch")
      assert {:ok, "6 feet"} = Unit.to_string(carried)

      {:ok, exact} = Unit.convert(Unit.new!(Decimal.new("70.5"), "inch"), "foot-and-inch")
      assert {:ok, "5 feet, 10.5 inches"} = Unit.to_string(exact)
    end

    test "splits a single number, which is of the first unit, over the units" do
      assert {:ok, "1 foot, 3 inches"} = Unit.to_string(Unit.new!(1.25, "foot-and-inch"))

      assert {:ok, "5 Fuß, 6 Zoll"} =
               Unit.to_string(Unit.new!(5.5, "foot-and-inch"), locale: :de)

      assert {:ok, "6 feet"} = Unit.to_string(Unit.new!(6, "foot-and-inch"))
      assert {:ok, "-5 feet, 6 inches"} = Unit.to_string(Unit.new!(-5.5, "foot-and-inch"))

      assert {:ok, "1 hour, 30 minutes"} =
               Unit.to_string(Unit.new!(Decimal.new("1.5"), "hour-and-minute"))

      assert {:ok, parts} = Unit.to_parts(Unit.new!(1.25, "foot-and-inch"))
      assert Enum.map_join(parts, & &1.value) == "1 foot, 3 inches"
    end

    test "is an error when the value does not have one number for each unit" do
      {:ok, time} = Unit.convert(Unit.new!(1.5, "hour"), "hour-and-minute")

      assert {:error, %Localize.InvalidValueError{value: [1]}} =
               Unit.to_string(%{time | value: [1]})
    end
  end

  describe "to_string!/2" do
    test "returns string directly" do
      {:ok, unit} = Unit.new(42, "meter")
      assert "42 meters" = Unit.to_string!(unit)
    end
  end

  describe "to_string/2 without value" do
    test "returns display name when no value" do
      {:ok, unit} = Unit.new("meter")
      {:ok, result} = Unit.to_string(unit)
      assert result == "meters"
    end
  end

  defp plain_spaces(string) do
    String.replace(string, ["\u00A0", "\u202F"], " ")
  end

  describe "a product with a unit whose own pattern has the number inside it" do
    test "is composed from the words of the unit's parts" do
      # Swahili writes square meters as "mita {0} za mraba", which leaves no
      # one noun to join: "2 watt-square-meter" was written by its identifier.
      for {unit, expected} <- [
            {"watt-square-meter", "wati⋅mita mraba 2"},
            {"square-meter-kelvin", "mita mraba⋅kelvini 2"},
            {"kilogram-square-meter-per-cubic-second",
             "kilogramu⋅mita mraba 2 kwa kila sekunde mchemraba"}
          ] do
        assert Unit.to_string(Unit.new!(2, unit), locale: :sw) == {:ok, expected}
      end

      assert Unit.to_string(Unit.new!(2, "square-meter"), locale: :sw) ==
               {:ok, "mita 2 za mraba"}
    end
  end

  describe "a compound with a unit whose pattern has words around the number" do
    test "is written in single spaces" do
      for {unit, locale, expected} <- [
            {Unit.new!(2, "watt-per-megajoule-second"), :ee, "2 W/Mj⋅sekend wo"},
            {Unit.new!(2, "watt-per-square-meter-square-kelvin"), :sw,
             "wati 2 kwa kila mita mraba⋅kelvini mraba"},
            {Unit.new!("per-second"), :eo, "po en sekundo"},
            {Unit.new!("per-second"), :as, "প্ৰতি ছেকেণ্ড"}
          ] do
        assert Unit.to_string(unit, locale: locale) == {:ok, expected}
      end
    end

    test "is composed where only a direction mark stands before the number" do
      unit = Unit.new!(2, "cubic-kelvin")
      assert Unit.to_string(unit, locale: :fa, format: :short) == {:ok, "\u200E۲ Kمکعب"}
    end
  end
end
