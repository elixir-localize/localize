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

  # A float k/10⁴ has k as its shortest digits, so the thousandths it rounds
  # to are k div 10 and its remainder, worked out in integers.
  test "a float's digits are rounded half-even, whatever its binary value" do
    for k <- 0..20_005 do
      thousandths = half_even(div(k, 10), rem(k, 10))
      i = div(thousandths, 1000)
      {t, w} = strip_zeros(rem(thousandths, 1000), 3)

      assert {k, Operands.from_float(k / 10_000, 3)} == {k, {i, w, w, t, t}}
      assert {k, Operands.from_float(-k / 10_000, 3)} == {k, {i, w, w, t, t}}
    end
  end

  test "a float is rounded to any number of digits, at any size" do
    # `Float.round/2` takes at most fifteen.
    assert Operands.from_float(0.1234567890123456, 16) ==
             {0, 16, 16, 1_234_567_890_123_456, 1_234_567_890_123_456}

    assert Operands.from_float(1.0e22, 3) == {10_000_000_000_000_000_000_000, 0, 0, 0, 0}
    assert Operands.from_float(1.0e300, 3) == {Integer.pow(10, 300), 0, 0, 0, 0}
    assert Operands.from_float(5.0e-324, 3) == {0, 0, 0, 0, 0}
    assert Operands.from_float(-0.0, 3) == {0, 0, 0, 0, 0}
  end

  defp half_even(quotient, remainder) do
    if remainder > 5 or (remainder == 5 and rem(quotient, 2) == 1) do
      quotient + 1
    else
      quotient
    end
  end

  defp strip_zeros(0, _count) do
    {0, 0}
  end

  defp strip_zeros(digits, count) when rem(digits, 10) == 0 do
    strip_zeros(div(digits, 10), count - 1)
  end

  defp strip_zeros(digits, count) do
    {digits, count}
  end
end
