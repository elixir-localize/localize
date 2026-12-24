defmodule Localize.NumberTest do
  use ExUnit.Case, async: true

  doctest Localize.Number

  describe "to_string/2" do
    test "formats an integer with default locale" do
      assert {:ok, "1,234"} = Localize.Number.to_string(1234)
    end

    test "formats a float" do
      assert {:ok, "1,234.5"} = Localize.Number.to_string(1234.5)
    end

    test "formats a Decimal with the same output as the equivalent float" do
      assert {:ok, "1,234.5"} = Localize.Number.to_string(Decimal.new("1234.5"))

      assert Localize.Number.to_string(1234.5) ==
               Localize.Number.to_string(Decimal.new("1234.5"))
    end

    test "formats zero" do
      assert {:ok, "0"} = Localize.Number.to_string(0)
    end

    test "formats negative number" do
      {:ok, result} = Localize.Number.to_string(-1234)
      assert String.contains?(result, "1,234")
    end

    test "formats with percent" do
      assert {:ok, "56%"} = Localize.Number.to_string(0.56, format: :percent)
    end

    test "formats a Decimal with percent identically to the float" do
      assert {:ok, "56%"} = Localize.Number.to_string(Decimal.new("0.56"), format: :percent)

      assert Localize.Number.to_string(0.56, format: :percent) ==
               Localize.Number.to_string(Decimal.new("0.56"), format: :percent)
    end

    test "formats with scientific notation" do
      {:ok, result} = Localize.Number.to_string(1234, format: :scientific)
      assert String.contains?(result, "E")
    end

    test "formats a Decimal" do
      assert {:ok, "1,234.56"} = Localize.Number.to_string(Decimal.new("1234.56"))
    end

    test "formats with specific locale" do
      {:ok, result} = Localize.Number.to_string(1234.5, locale: :de)
      assert String.contains?(result, "1")
    end

    test "formats a Decimal in a specific locale identically to the float" do
      assert Localize.Number.to_string(1234.5, locale: :de) ==
               Localize.Number.to_string(Decimal.new("1234.5"), locale: :de)
    end
  end

  describe "to_string!/2" do
    test "returns formatted string" do
      assert "1,234" = Localize.Number.to_string!(1234)
    end
  end

  describe "to_string_with_source/2 and to_parts_with_source/2" do
    # A unit format writes its number and chooses its plural form from one
    # rounding, so the pair must agree with the two calls it replaces.
    @source_values [
      0,
      1,
      -1,
      1.0,
      1.5,
      0.95,
      2.5,
      -0.004,
      1234.5678,
      99.995,
      1.0e21,
      Decimal.new("1.00"),
      Decimal.new("-0"),
      Decimal.new("123.4500"),
      Decimal.new("NaN"),
      Decimal.new("-Infinity"),
      Decimal.new("1E+3")
    ]

    @source_options [
      [],
      [fractional_digits: 2],
      [max_fractional_digits: 0],
      [max_significant_digits: 2],
      [round_nearest: 5],
      [minimum_integer_digits: 3],
      [trailing_zero_display: :strip_if_integer, fractional_digits: 2],
      [rounding_priority: :more_precision, max_significant_digits: 2, max_fractional_digits: 1],
      [number_system: :arab],
      [number_system: :roman]
    ]

    test "agree with to_string/2, to_parts/2 and source_number/2" do
      for locale <- [:en, :fr, :ar, :pl], options <- @source_options, value <- @source_values do
        {:ok, validated} =
          Localize.Number.Format.Options.validate_options(0, [locale: locale] ++ options)

        source = Localize.Number.source_number(value, validated)

        case Localize.Number.to_string(value, validated) do
          {:ok, string} ->
            assert {:ok, ^string, ^source} =
                     Localize.Number.to_string_with_source(value, validated)

            {:ok, parts} = Localize.Number.to_parts(value, validated)

            assert {:ok, ^parts, ^source} =
                     Localize.Number.to_parts_with_source(value, validated)

          {:error, _exception} = error ->
            assert Localize.Number.to_string_with_source(value, validated) == error
        end
      end
    end
  end
end
