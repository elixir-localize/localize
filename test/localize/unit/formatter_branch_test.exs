defmodule Localize.Unit.FormatterBranchTest do
  use ExUnit.Case, async: true

  alias Localize.Unit

  defp unit!(value, name) do
    Unit.new!(value, name)
  end

  describe "token-list unit patterns" do
    test "Japanese fahrenheit uses a prefix-and-suffix token pattern" do
      assert Unit.to_string(unit!(30, "fahrenheit"), locale: "ja") == {:ok, "華氏 30 度"}
    end

    test "Decimal values resolve a plural form" do
      assert Unit.to_string(unit!(Decimal.new("2.5"), "meter")) == {:ok, "2.5 meters"}
    end
  end

  describe "currency-per-unit pattern shapes" do
    test "a prefix-position per-unit pattern places the currency after the unit" do
      assert Unit.to_string(unit!(5, "curr-usd-per-meter"), locale: "ko") ==
               {:ok, "미터당 US$5.00"}
    end

    test "a denominator without a CLDR per-unit pattern falls back to a plain join" do
      assert Unit.to_string(unit!(5, "curr-usd-per-century")) == {:ok, "$5.00 per century"}
    end
  end

  describe "NIF backend" do
    @describetag :nif

    test "formats through the NIF when requested" do
      if Localize.Nif.available?() do
        assert Localize.Unit.Formatter.to_string(unit!(5, "meter"), backend: :nif) ==
                 {:ok, "5 meters"}
      end
    end

    test "returns an error for an invalid locale" do
      if Localize.Nif.available?() do
        assert {:error, %Localize.InvalidLocaleError{}} =
                 Localize.Unit.Formatter.to_string(unit!(5, "meter"),
                   backend: :nif,
                   locale: "zz-bogus"
                 )
      end
    end

    test "a unit or number ICU cannot format is written in Elixir" do
      for {number, unit, locale} <- [
            {Integer.pow(10, 1100), "meter", :en},
            {3, "pow4-meter", :en},
            {2, "curr-usd-per-gallon", :en},
            {5, "per-100-gram", :de}
          ] do
        unit = unit!(number, unit)

        assert Unit.to_string(unit, locale: locale, backend: :nif) ==
                 Unit.to_string(unit, locale: locale)
      end
    end

    test "never loses the number or its sign" do
      # ICU writes each of these without its number.
      for {number, unit, locale, expected} <- [
            {-1, "horsepower", :"es-MX", "-1 caballo de fuerza"},
            {-2, "second", :he, "\u200E-2 שניות"},
            {21, "pascal-second", :sk, "21 pascal⋅sekúnd"},
            {101, "square-meter-kelvin", :ar, "101 متر مربع⋅درجة كلفن"},
            {-2, "liter-per-100-kilometer", :ar, "\u200E-2 لتر لكل ١٠٠ كيلومتر"}
          ] do
        assert Unit.to_string(unit!(number, unit), locale: locale, backend: :nif) ==
                 {:ok, expected}
      end

      assert Unit.to_string(unit!(2, "second"), locale: :he, backend: :nif) == {:ok, "שתי שניות"}
    end

    test "returns an error for an invalid format, as the Elixir backend does" do
      for format <- [:bogus, {1}], backend <- [:nif, :elixir] do
        assert {:error, %Localize.InvalidValueError{value: ^format}} =
                 Unit.to_string(unit!(1, "meter"), format: format, backend: backend)
      end
    end

    test "writes the fraction digits of the locale's pattern" do
      unit = unit!(1.23456, "meter")

      assert Unit.to_string(unit, locale: :en, backend: :nif) == {:ok, "1.235 meters"}

      assert Unit.to_string(unit, locale: :de, format: :short, backend: :nif) ==
               Unit.to_string(unit, locale: :de, format: :short)
    end

    test "a number system with rules is written in Elixir" do
      unit = unit!(5, "meter")

      assert Unit.to_string(unit, locale: "zh-u-nu-hans", backend: :nif) == {:ok, "五米"}
      assert Unit.to_string(unit, locale: "en-u-nu-roman", backend: :nif) == {:ok, "V meters"}
    end

    test "an option ICU is not given is formatted in Elixir" do
      unit = unit!(5, "meter")

      for {locale, options, expected} <- [
            {:pl, [grammatical_case: :dative], "5 metrom"},
            {:en, [fractional_digits: 2], "5.00 meters"},
            {:en, [number_system: :arab], "٥ meters"},
            {:en, [sign_display: :always, format: :short], "+5 m"}
          ] do
        assert Unit.to_string(unit, [locale: locale, backend: :nif] ++ options) ==
                 {:ok, expected}
      end

      height = unit!(1.83, "meter")
      options = [usage: :person_height, locale: "en-US", max_fractional_digits: 1]

      assert Unit.to_string(height, [backend: :nif] ++ options) == Unit.to_string(height, options)
    end

    test "writes the display name of a unit without a value" do
      assert Unit.to_string(Unit.new!("meter"), locale: :en, backend: :nif) == {:ok, "meters"}
      assert Unit.display_name("meter", locale: :en, backend: :nif) == {:ok, "meters"}
    end
  end
end
