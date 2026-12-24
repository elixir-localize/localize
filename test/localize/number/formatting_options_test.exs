defmodule Localize.Number.FormattingOptionsTest do
  use ExUnit.Case, async: true

  doctest Localize.Number.Format.Options

  alias Localize.Number

  describe "the options struct" do
    # A map of more than 32 keys is a hash map, which costs about a
    # microsecond to build or update; a flat map costs tens of nanoseconds,
    # and every validation builds the struct and every format updates it.
    test "is a flat map, of at most 32 keys" do
      {:ok, options} = Localize.Number.Format.Options.validate_options(0, locale: :en)

      assert map_size(options) <= 32
    end

    test "holds the first value of an option given twice, the one validated" do
      {:ok, options} =
        Localize.Number.Format.Options.validate_options(0,
          locale: :en,
          use_grouping: :never,
          use_grouping: :not_a_grouping
        )

      assert options.use_grouping == :never
      assert Number.to_string(1234, options) == {:ok, "1234"}
    end

    test "names the significant-digit options by their current names only" do
      {:ok, options} = Localize.Number.Format.Options.validate_options(0, locale: :en)

      refute Map.has_key?(options, :minimum_significant_digits)
      refute Map.has_key?(options, :maximum_significant_digits)
    end
  end

  describe "permille patterns" do
    test "permille multiplies by 1000 and appends the permille sign" do
      assert Number.to_string(0.125, format: "#0‰") == {:ok, "125‰"}
    end

    test "permille in German uses the same sign" do
      assert Number.to_string(0.125, format: "#0‰", locale: "de") == {:ok, "125‰"}
    end
  end

  describe "percent pattern multiplier" do
    test "multiplies a float exactly" do
      assert Number.to_string(9.995, locale: :en, format: :percent) == {:ok, "1,000%"}
      assert Number.to_string(1.005, locale: :en, format: "0.###%") == {:ok, "100.5%"}
    end

    test "explicit percent pattern multiplies by 100" do
      assert Number.to_string(0.25, format: "#0%") == {:ok, "25%"}
    end
  end

  describe "explicit negative subpatterns" do
    test "negative values use the parenthesised subpattern" do
      assert Number.to_string(-1234.567, format: "#,##0.00;(#,##0.00)") ==
               {:ok, "(1,234.57)"}
    end

    test "positive values use the positive subpattern" do
      assert Number.to_string(1234.567, format: "#,##0.00;(#,##0.00)") ==
               {:ok, "1,234.57"}
    end

    test "negative subpattern respects the locale separators" do
      assert Number.to_string(-1234.567, format: "#,##0.00;(#,##0.00)", locale: "de") ==
               {:ok, "(1.234,57)"}
    end
  end

  describe "rounding modes" do
    test ":half_even rounds ties to the even neighbour" do
      assert Number.to_string(2.5, fractional_digits: 0, rounding_mode: :half_even) ==
               {:ok, "2"}

      assert Number.to_string(3.5, fractional_digits: 0, rounding_mode: :half_even) ==
               {:ok, "4"}
    end

    test ":half_up rounds ties away from zero" do
      assert Number.to_string(2.5, fractional_digits: 0, rounding_mode: :half_up) == {:ok, "3"}
    end

    test ":floor rounds toward negative infinity" do
      assert Number.to_string(2.9, fractional_digits: 0, rounding_mode: :floor) == {:ok, "2"}
    end

    test ":ceiling rounds toward positive infinity" do
      assert Number.to_string(2.1, fractional_digits: 0, rounding_mode: :ceiling) == {:ok, "3"}
    end

    test ":down truncates toward zero" do
      assert Number.to_string(-2.9, fractional_digits: 0, rounding_mode: :down) == {:ok, "-2"}
    end

    test ":up rounds away from zero" do
      assert Number.to_string(2.1, fractional_digits: 0, rounding_mode: :up) == {:ok, "3"}
    end

    test "invalid rounding mode returns an error listing the valid modes" do
      assert {:error, %Localize.InvalidValueError{expected: :rounding_mode}} =
               Number.to_string(2.1, rounding_mode: :bogus)
    end
  end

  describe "fractional_digits with a zero integer part" do
    test "sub-one floats round at the requested fraction size" do
      assert Number.to_string(0.4, fractional_digits: 0) == {:ok, "0"}
      assert Number.to_string(-0.4, fractional_digits: 0) == {:ok, "-0"}
      assert Number.to_string(0.5, fractional_digits: 0) == {:ok, "0"}
      assert Number.to_string(0.6, fractional_digits: 0) == {:ok, "1"}
      assert Number.to_string(0.06, fractional_digits: 1) == {:ok, "0.1"}
      assert Number.to_string(0.04, fractional_digits: 1) == {:ok, "0.0"}
    end

    test "sub-one floats agree with the Decimal path" do
      for {number, digits} <- [{0.4, 0}, {0.5, 0}, {0.6, 0}, {0.06, 1}, {0.04, 1}] do
        assert Number.to_string(number, fractional_digits: digits) ==
                 Number.to_string(Decimal.from_float(number), fractional_digits: digits)
      end
    end
  end

  describe "round_nearest option" do
    test "rounds to the nearest 25" do
      assert Number.to_string(1234, round_nearest: 25) == {:ok, "1,225"}
    end

    test "leaves a float that is a multiple as it is in every rounding mode" do
      for units <- 1..200, mode <- [:down, :up, :floor, :ceiling, :half_even] do
        number = units * 5 / 100
        plain = Number.to_string(number, locale: :en, fractional_digits: 3)
        options = [locale: :en, fractional_digits: 3, round_nearest: 0.05, rounding_mode: mode]
        assert Number.to_string(number, options) == plain
      end
    end

    test "takes a Decimal, and refuses what is not a finite number" do
      assert Number.to_string(1.23, locale: :en, round_nearest: Decimal.new("0.05")) ==
               {:ok, "1.25"}

      for increment <- ["5", :five, Decimal.new("NaN"), Decimal.new("Infinity")] do
        assert {:error, %Localize.InvalidValueError{value: ^increment}} =
                 Number.to_string(1.23, locale: :en, round_nearest: increment)
      end
    end

    test "zero in any form is no increment" do
      for zero <- [0, 0.0, Decimal.new("0"), Decimal.new("0.00"), Decimal.new("-0")],
          number <- [1234.567, Decimal.new("1234.567")] do
        assert Localize.Number.to_string(number, locale: :en, round_nearest: zero) ==
                 {:ok, "1,234.567"}
      end
    end

    test "an integer, a float and a Decimal increment round alike" do
      for increment <- [5, 5.0, Decimal.new(5), Decimal.new("5.0")],
          number <- [1233, 1233.0, Decimal.new("1233")] do
        assert Localize.Number.to_string(number, locale: :en, round_nearest: increment) ==
                 {:ok, "1,235"}
      end
    end
  end

  describe "round_nearest that is not a finite number of zero or more" do
    test "is refused" do
      for increment <- [
            -5,
            -0.05,
            Decimal.new("-0.05"),
            Decimal.new("NaN"),
            Decimal.new("Infinity"),
            Decimal.new(1, 1, 7000),
            Map.put(Decimal.new(5), :coef, -5),
            Map.put(Decimal.new(5), :coef, 0.5),
            Map.put(Decimal.new(5), :sign, 7),
            Map.put(Decimal.new(5), :exp, nil),
            "5",
            :five
          ] do
        assert {:error, %Localize.InvalidValueError{value: ^increment}} =
                 Number.to_string(1234.5, round_nearest: increment)
      end
    end
  end

  describe "fraction digits past the last place a Decimal rounds to" do
    test "are refused by every option that sets them" do
      for option <- [:fractional_digits, :min_fractional_digits, :max_fractional_digits] do
        assert {:ok, _digits} = Number.to_string(1.5, [{option, 6176}])

        assert {:error, %Localize.InvalidValueError{value: 6177}} =
                 Number.to_string(1.5, [{option, 6177}])
      end
    end
  end

  describe "a pattern with an exponent" do
    test "rounds once, at the digits asked for in place of the pattern's" do
      options = [locale: :en, format: "0.00E0", rounding_mode: :half_up]

      assert Number.to_string(1.2451, options) == {:ok, "1.25E0"}
      assert Number.to_string(1.2451, options ++ [max_fractional_digits: 1]) == {:ok, "1.2E0"}
      assert Number.to_string(1.2451, options ++ [fractional_digits: 3]) == {:ok, "1.245E0"}
      assert Number.to_string(1.2451, options ++ [min_significant_digits: 5]) == {:ok, "1.2451E0"}
    end

    test "writes a zero with the pattern's digits" do
      assert Number.to_string(0, locale: :en, format: "@@#E0") == {:ok, "0.0E0"}
    end

    test "keeps the digits of an engineering mantissa" do
      options = [locale: :en, format: "##0.##E0"]

      assert Number.to_string(12_345.6789, options ++ [min_significant_digits: 5]) ==
               {:ok, "12.3456789E3"}

      assert Number.to_string(99_995, options ++ [max_fractional_digits: 1]) == {:ok, "100E3"}
    end

    test "has the pattern's integer digits in its mantissa, a zero included" do
      for {number, format, expected} <- [
            {0, "00.0E0", "00.0E0"},
            {5, "00.0E0", "50.0E-1"},
            {0.00123, "00.###E0", "12.3E-4"},
            {99.95, "00.0E0", "10.0E1"},
            {12_345, "##0.##E0", "12.3E3"},
            {5, "##00.0E0", "5.0E0"}
          ] do
        assert {number, format, Number.to_string(number, locale: :en, format: format)} ==
                 {number, format, {:ok, expected}}
      end
    end

    test "groups its exponent by the maximum integer digits given" do
      for {maximum, format, expected} <- [
            {1, "##0.##E0", "1.23E4"},
            {3, "0.00E0", "12.30E3"},
            {3, "##0.##E0", "12.3E3"}
          ] do
        options = [locale: :en, format: format, maximum_integer_digits: maximum]

        assert {maximum, format, Number.to_string(12_345, options)} ==
                 {maximum, format, {:ok, expected}}
      end
    end

    test "keeps the fraction digits asked for in an engineering mantissa" do
      options = [locale: :en, format: "##0.##E0", min_fractional_digits: 4]
      assert Number.to_string(12_345.678, options) == {:ok, "12.3457E3"}
    end
  end

  describe "minimum_grouping_digits option" do
    test "suppresses grouping when the leading group is too small" do
      assert Number.to_string(1234, minimum_grouping_digits: 2) == {:ok, "1234"}
      assert Number.to_string(12_345, minimum_grouping_digits: 2) == {:ok, "12,345"}
    end

    test "Polish locale data uses minimum grouping digits of 2" do
      assert Number.to_string(1234, locale: "pl") == {:ok, "1234"}
      assert Number.to_string(12_345, locale: "pl") == {:ok, "12 345"}
    end
  end

  describe "pattern padding" do
    test "pads with the declared character to the pattern width" do
      assert Number.to_string(42, format: "*x#####0") == {:ok, "xxxx42"}
    end

    test "padding counts literal characters in the pattern" do
      assert Number.to_string(42, format: "*x #,##0") == {:ok, "xxx 42"}
    end

    # ICU pads one character fewer here ("xxx-2"), as it counts the sign
    # in the width; the position is what this pins.
    test "a leading pad stays before the implicit minus sign" do
      assert Number.to_string(-2, format: "*x#,##0") == {:ok, "xxxx-2"}
      assert Number.to_string(2, format: "*x#,##0") == {:ok, "xxxx2"}

      assert Number.to_string(-2, format: "*x¤#,##0.00", currency: :USD, locale: :en) ==
               {:ok, "xxxx-$2.00"}
    end

    test "a pad after the prefix or after the number follows the implicit minus sign" do
      assert Number.to_string(-2, format: "¤*x#,##0.00", currency: :USD, locale: :en) ==
               {:ok, "-$xxxx2.00"}

      assert Number.to_string(-2, format: "#,##0*x") == {:ok, "-2xxxx"}
    end

    test "an explicit negative subpattern keeps its own pad position" do
      assert Number.to_string(-2, format: "*x#,##0;-*x#,##0") == {:ok, "-xxxx2"}
      assert Number.to_string(-2, format: "*x#,##0;(*x#,##0)") == {:ok, "(xxxx2)"}
    end
  end

  describe "locale-specific grouping" do
    test "Indian grouping uses 3 then 2" do
      assert Number.to_string(12_345_678, locale: "en-IN") == {:ok, "1,23,45,678"}
    end
  end

  describe "number systems" do
    test "arab number system transliterates the digits" do
      assert Number.to_string(123, locale: "ar", number_system: :arab) == {:ok, "١٢٣"}
    end
  end

  describe "fraction digit bounds" do
    test "a negative digit count is refused for every kind of number" do
      for option <- [
            :fractional_digits,
            :min_fractional_digits,
            :max_fractional_digits,
            :maximum_integer_digits
          ],
          number <- [1234, 1234.5678, Decimal.new("1234.5678")] do
        assert {:error, %Localize.InvalidValueError{value: -2}} =
                 Localize.Number.to_string(number, [{option, -2}, locale: :en])
      end
    end

    test "a minimum above the maximum is refused, whichever option gives each" do
      for options <- [
            [min_fractional_digits: 5, max_fractional_digits: 2],
            [min_fractional_digits: 5, fractional_digits: 2],
            [fractional_digits: 5, max_fractional_digits: 2],
            [
              min_fractional_digits: 5,
              max_fractional_digits: 2,
              max_significant_digits: 3,
              rounding_priority: :more_precision
            ]
          ] do
        assert {:error, %Localize.InvalidValueError{value: {5, 2}}} =
                 Localize.Number.to_string(1234.57, [locale: :en] ++ options)
      end
    end

    test "bounds that significant digits override are not compared" do
      options = [min_fractional_digits: 5, max_fractional_digits: 2, max_significant_digits: 3]

      assert {:ok, _string} = Localize.Number.to_string(1234.57, [locale: :en] ++ options)
    end

    test "equal bounds, and a minimum above the pattern's maximum, are accepted" do
      assert Localize.Number.to_string(1.5,
               locale: :en,
               min_fractional_digits: 2,
               max_fractional_digits: 2
             ) == {:ok, "1.50"}

      assert Localize.Number.to_string(1.5, locale: :en, min_fractional_digits: 5) ==
               {:ok, "1.50000"}
    end
  end

  describe "invalid input" do
    test "unparseable format pattern returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{expected: "a valid number format"}} =
               Number.to_string(123, format: "0.0.0.0")
    end

    test "non-string non-atom format returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} = Number.to_string(123, format: 42)
    end

    test "a malformed Decimal returns an InvalidValueError" do
      for {field, value} <- [coef: -1, coef: 0.5, coef: nil, sign: 7, exp: nil, exp: 1.5] do
        number = Map.put(Decimal.new(1), field, value)

        assert {:error, %Localize.InvalidValueError{}} = Number.to_string(number)
        assert {:error, %Localize.InvalidValueError{}} = Number.to_parts(number)
      end
    end

    test "string number input returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} = Number.to_string("123")
    end
  end

  describe "Localize.Number.to_string/2 :use_grouping" do
    test "groups as the locale does, always, from two digits, or never" do
      for {locale, value, expected} <- [
            {:en, 1234, ["1,234", "1,234", "1234", "1234"]},
            {:es, 1234, ["1234", "1.234", "1234", "1234"]},
            {:en, 12_345.6, ["12,345.6", "12,345.6", "12,345.6", "12345.6"]},
            {:hi, 1_234_567, ["12,34,567", "12,34,567", "12,34,567", "1234567"]}
          ],
          {use_grouping, string} <- Enum.zip([:auto, :always, :min2, :never], expected) do
        options = [locale: locale, use_grouping: use_grouping]
        assert {options, Localize.Number.to_string(value, options)} == {options, {:ok, string}}

        {:ok, parts} = Localize.Number.to_parts(value, options)
        assert Enum.map_join(parts, & &1.value) == string
      end
    end

    test "applies to currency, percent and compact formats" do
      assert Localize.Number.to_string(1234.5, currency: :USD, use_grouping: :never) ==
               {:ok, "$1234.50"}

      assert Localize.Number.to_string(12.345, format: :percent, use_grouping: :never) ==
               {:ok, "1234%"}

      compact = [locale: :de, format: :short]
      assert Localize.Number.to_string(5000, compact) == {:ok, "5000"}
      assert Localize.Number.to_string(5000, [use_grouping: :always] ++ compact) == {:ok, "5.000"}
    end

    test "is an error for another value, as is an invalid :minimum_grouping_digits" do
      for options <- [
            [use_grouping: false],
            [use_grouping: "never"],
            [minimum_grouping_digits: :two],
            [minimum_grouping_digits: -1]
          ] do
        assert {:error, %Localize.InvalidValueError{}} = Localize.Number.to_string(1234, options)
      end
    end
  end
end
