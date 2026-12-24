defmodule Localize.Number.RoundingPriorityTest do
  use ExUnit.Case, async: true

  # ECMA-402 `roundingPriority`. Expected values verified against
  # `Intl.NumberFormat`, including the MDN reference example
  # (1.23456 with maximumFractionDigits 3 and
  # maximumSignificantDigits 2).

  @bounds [max_fractional_digits: 3, max_significant_digits: 2]

  describe ":rounding_priority" do
    test "the default lets significant digits win" do
      assert {:ok, "1.2"} = Localize.Number.to_string(1.23456, @bounds)

      assert {:ok, "1.2"} =
               Localize.Number.to_string(1.23456, @bounds ++ [rounding_priority: :auto])
    end

    test "the default ignores a binding fraction bound when significant digits are set" do
      bounds = [max_fractional_digits: 1, max_significant_digits: 3]

      assert {:ok, "4.32"} = Localize.Number.to_string(4.321, bounds)

      assert {:ok, "4.32"} =
               Localize.Number.to_string(4.321, bounds ++ [rounding_priority: :auto])

      assert {:ok, "1.00"} =
               Localize.Number.to_string(1,
                 max_fractional_digits: 1,
                 min_significant_digits: 3
               )
    end

    test ":more_precision picks the bound yielding more digits" do
      assert {:ok, "1.235"} =
               Localize.Number.to_string(1.23456, @bounds ++ [rounding_priority: :more_precision])
    end

    test ":less_precision picks the bound yielding fewer digits" do
      assert {:ok, "1.2"} =
               Localize.Number.to_string(1.23456, @bounds ++ [rounding_priority: :less_precision])
    end

    test "the winner depends on the value's magnitude" do
      bounds = [max_fractional_digits: 2, max_significant_digits: 3]

      assert {:ok, "12,345.68"} =
               Localize.Number.to_string(
                 12_345.678,
                 bounds ++ [rounding_priority: :more_precision]
               )

      assert {:ok, "12,300"} =
               Localize.Number.to_string(
                 12_345.678,
                 bounds ++ [rounding_priority: :less_precision]
               )
    end

    test "no-op unless both bound groups are present" do
      assert {:ok, "1"} = Localize.Number.to_string(1, rounding_priority: :more_precision)

      assert {:ok, "1.23"} =
               Localize.Number.to_string(1.23456,
                 max_fractional_digits: 2,
                 rounding_priority: :less_precision
               )
    end

    test "works with Decimal input" do
      assert {:ok, "1.235"} =
               Localize.Number.to_string(
                 Decimal.new("1.23456"),
                 @bounds ++ [rounding_priority: :more_precision]
               )
    end

    test "an invalid value is an error" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Number.to_string(1, rounding_priority: :sometimes)
    end
  end

  # The expected strings are what JavaScript's `Intl.NumberFormat` writes,
  # which compares the digits of the mantissa.
  describe "a subnormal float" do
    test "is compared by its own digits, as its Decimal is" do
      for number <- [2.2250738585072014e-308, 1.5e-310, 5.0e-324],
          priority <- [:more_precision, :less_precision],
          mode <- [:half_even, :down, :up] do
        options = [
          rounding_priority: priority,
          rounding_mode: mode,
          max_significant_digits: 1,
          max_fractional_digits: 330
        ]

        assert Localize.Number.to_string(number, options) ==
                 Localize.Number.to_string(Decimal.from_float(number), options),
               inspect({number, options})
      end
    end

    test "keeps the significant digits when they are the coarser" do
      options = [
        rounding_priority: :less_precision,
        max_significant_digits: 1,
        max_fractional_digits: 330
      ]

      assert {:ok, digits} = Localize.Number.to_string(1.6e-310, options)
      assert digits == "0." <> String.duplicate("0", 309) <> "2"
    end
  end

  describe "in scientific notation" do
    test "is chosen again for the exponent a mantissa carries into" do
      options = [
        locale: :en,
        rounding_mode: :up,
        max_significant_digits: 2,
        min_fractional_digits: 1,
        max_fractional_digits: 1
      ]

      # `Intl.NumberFormat`, `roundingMode: "expand"`.
      for {format, priority, expected} <- [
            {:scientific, :more_precision, "1E3"},
            {:scientific, :less_precision, "1.0E3"},
            {:engineering, :more_precision, "999.0E0"},
            {:engineering, :less_precision, "1.0E3"}
          ] do
        assert Localize.Number.to_string(
                 999,
                 options ++ [format: format, rounding_priority: priority]
               ) == {:ok, expected}
      end
    end

    test "the mantissa's digits are compared" do
      options = [
        locale: :en,
        format: :scientific,
        max_significant_digits: 6,
        max_fractional_digits: 4
      ]

      assert Localize.Number.to_string(
               12_345.678,
               [rounding_priority: :more_precision] ++ options
             ) ==
               {:ok, "1.23457E4"}

      assert Localize.Number.to_string(
               12_345.678,
               [rounding_priority: :less_precision] ++ options
             ) ==
               {:ok, "1.2346E4"}

      options = [locale: :en, format: :scientific, max_significant_digits: 2]

      assert Localize.Number.to_string(12_345, [rounding_priority: :less_precision] ++ options) ==
               {:ok, "1.2E4"}

      assert Localize.Number.to_string(12_345, [rounding_priority: :more_precision] ++ options) ==
               {:ok, "1.234E4"}

      assert Localize.Number.to_string(
               Decimal.new("NaN"),
               [rounding_priority: :more_precision] ++ options
             ) == {:ok, "NaN"}
    end
  end

  describe "with a pattern's significant digits" do
    test "the bound that is not chosen is discarded" do
      options = [locale: :en, format: "@@##", max_fractional_digits: 5]

      assert Localize.Number.to_string(1234.5678, [rounding_priority: :more_precision] ++ options) ==
               {:ok, "1234.5678"}
    end
  end

  describe "an integer" do
    test "chooses the digits its Decimal does" do
      modes = [:down, :up, :ceiling, :floor, :half_up, :half_down, :half_even]
      significant = [{nil, nil}, {nil, 1}, {nil, 2}, {1, 3}, {3, 5}, {3, nil}, {nil, 21}]
      fraction = [{nil, nil}, {nil, 0}, {0, 2}, {2, 5}, {2, nil}]

      for magnitude <- [0, 1, 9, 10, 95, 99, 100, 949, 950, 995, 999, 1234, 9995, 99_999, 100_000],
          number <- [magnitude, -magnitude],
          priority <- [:more_precision, :less_precision],
          mode <- modes,
          {min_significant, max_significant} <- significant,
          {min_fraction, max_fraction} <- fraction do
        options = [
          locale: :en,
          rounding_priority: priority,
          rounding_mode: mode,
          min_significant_digits: min_significant,
          max_significant_digits: max_significant,
          min_fractional_digits: min_fraction,
          max_fractional_digits: max_fraction
        ]

        assert Localize.Number.to_string(number, options) ==
                 Localize.Number.to_string(Decimal.new(number), options),
               inspect({number, options})
      end
    end
  end
end
