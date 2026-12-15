defmodule Localize.Number.PluralRule.OperandsTest do
  use ExUnit.Case, async: true

  alias Localize.Number.PluralRule.Operands

  # The operand table in TR35 Part 3, "Operands", without n: {i, v, w, f, t}.
  @table [
    {"1", {1, 0, 0, 0, 0}},
    {"1.0", {1, 1, 0, 0, 0}},
    {"1.00", {1, 2, 0, 0, 0}},
    {"1.3", {1, 1, 1, 3, 3}},
    {"1.30", {1, 2, 1, 30, 3}},
    {"1.03", {1, 2, 2, 3, 3}},
    {"1.230", {1, 3, 2, 230, 23}},
    {"1.1203", {1, 4, 4, 1203, 1203}},
    {"0.10203", {0, 5, 5, 10_203, 10_203}},
    {"1.020300", {1, 6, 4, 20_300, 203}},
    {"1200000", {1_200_000, 0, 0, 0, 0}},
    {"12e5", {1_200_000, 0, 0, 0, 0}}
  ]

  test "a Decimal has the operands TR35 gives its digits" do
    for {digits, operands} <- @table do
      assert Operands.from_decimal(Decimal.new(digits)) == operands, digits
    end
  end

  test "the operands are exact at any size" do
    assert Operands.from_decimal(Decimal.new("12345678901234567891")) ==
             {12_345_678_901_234_567_891, 0, 0, 0, 0}

    assert Operands.from_decimal(Decimal.new("-12345678901234567891.50")) ==
             {12_345_678_901_234_567_891, 2, 1, 50, 5}
  end

  test "an integer has no fraction digits" do
    assert Operands.from_integer(-42) == {42, 0, 0, 0, 0}
  end

  test "a coefficient and exponent are read after the shift" do
    # 1.2c6 is the coefficient 12 with the exponent -1 + 6.
    assert Operands.from_coefficient(12, 5) == {1_200_000, 0, 0, 0, 0}
    assert Operands.from_coefficient(123, -2) == Operands.from_decimal(Decimal.new("1.23"))
  end

  test "a float is read by its shortest digits once rounded" do
    assert Operands.from_float(1.0, 3) == {1, 0, 0, 0, 0}
    assert Operands.from_float(-1.5, 3) == {1, 1, 1, 5, 5}
    assert Operands.from_float(1.001, 3) == {1, 3, 3, 1, 1}
    assert Operands.from_float(1.0001, 3) == {1, 0, 0, 0, 0}
    assert Operands.from_float(1.26, 1) == {1, 1, 1, 3, 3}
  end
end
