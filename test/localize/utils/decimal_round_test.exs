defmodule Localize.Utils.DecimalRoundTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Localize.Utils.Decimal, as: LocalizeDecimal

  doctest Localize.Utils.Decimal

  @modes [:down, :up, :ceiling, :floor, :half_up, :half_down, :half_even]

  @cases [
    "0",
    "-0",
    "1.25",
    "-1.25",
    "1.35",
    "-1.35",
    "2.5",
    "-2.5",
    "0.004999",
    "-0.005",
    "123.456",
    "-987.654321",
    "1E+3",
    "1.5E-7",
    "99.995"
  ]

  describe "round/3 agrees with Decimal.round/3 where the result fits the precision" do
    for mode <- @modes, places <- [-2, 0, 1, 2, 5] do
      test "#{mode} to #{places} places" do
        for value <- @cases do
          decimal = Decimal.new(value)
          places = unquote(places)
          mode = unquote(mode)

          assert LocalizeDecimal.round(decimal, places, mode) ==
                   reference_round(decimal, places, mode),
                 "#{value} #{mode} #{places}"
        end
      end
    end
  end

  property "round/3 agrees with Decimal.round/3 on random values that fit" do
    check all(
            coef <- StreamData.integer(0..999_999_999_999),
            exp <- StreamData.integer(-12..6),
            sign <- StreamData.member_of([1, -1]),
            places <- StreamData.integer(-3..8),
            mode <- StreamData.member_of(@modes),
            max_runs: 2_000
          ) do
      decimal = Decimal.new(sign, coef, exp)

      assert LocalizeDecimal.round(decimal, places, mode) ==
               reference_round(decimal, places, mode)
    end
  end

  test "a value wider than the precision keeps every digit" do
    wide = Decimal.from_float(1.0e305)
    rounded = LocalizeDecimal.round(wide, 2, :half_even)

    assert rounded.exp == -2
    assert Decimal.equal?(rounded, wide)
  end

  test "a wide value rounds its discarded digits exactly" do
    wide = Decimal.new("123456789012345678901234567890.125")

    assert LocalizeDecimal.round(wide, 2, :half_even) ==
             Decimal.new("123456789012345678901234567890.12")

    assert LocalizeDecimal.round(wide, 2, :half_up) ==
             Decimal.new("123456789012345678901234567890.13")
  end

  test "NaN and infinity are returned unchanged" do
    for value <- ["NaN", "Inf", "-Inf"], mode <- @modes do
      decimal = Decimal.new(value)
      assert LocalizeDecimal.round(decimal, 2, mode) == decimal
    end
  end

  test "an integer or a string is rounded as a Decimal" do
    assert LocalizeDecimal.round(1234, -2) == Decimal.new("1.2E+3")
    assert LocalizeDecimal.round("1.005", 2, :half_up) == Decimal.new("1.01")
  end

  # Decimal 3.1 rounds an exact zero away from zero under `:up`
  # (`Decimal.round(0, -1, :up)` is `1E+1`), which Decimal 3.2.0 fixed, so
  # the reference for a zero under `:up` is the zero itself.
  defp reference_round(%Decimal{sign: sign, coef: 0}, places, :up) do
    Decimal.new(sign, 0, -places)
  end

  defp reference_round(decimal, places, mode) do
    Decimal.round(decimal, places, mode)
  end
end
