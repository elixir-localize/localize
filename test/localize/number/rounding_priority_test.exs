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
  describe "in scientific notation" do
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
end
