defmodule Localize.Number.FormattingOptionsTest do
  use ExUnit.Case, async: true

  doctest Localize.Number.Format.Options

  alias Localize.Number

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

    test "string number input returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} = Number.to_string("123")
    end
  end
end
