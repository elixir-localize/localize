defmodule Localize.Number.PluralRule.OperandsTest do
  use ExUnit.Case, async: true

  alias Localize.Number.PluralRule.Operands

  # The operand table in TR35 Part 3, "Operands": {n, i, v, w, f, t}.
  @table [
    {"1", {1, 1, 0, 0, 0, 0}},
    {"1.0", {1, 1, 1, 0, 0, 0}},
    {"1.00", {1, 1, 2, 0, 0, 0}},
    {"1.3", {"1.3", 1, 1, 1, 3, 3}},
    {"1.30", {"1.30", 1, 2, 1, 30, 3}},
    {"1.03", {"1.03", 1, 2, 2, 3, 3}},
    {"1.230", {"1.230", 1, 3, 2, 230, 23}},
    {"1200000", {1_200_000, 1_200_000, 0, 0, 0, 0}},
    {"12e5", {1_200_000, 1_200_000, 0, 0, 0, 0}}
  ]

  test "a Decimal has the operands TR35 gives its digits" do
    for {digits, {n, i, v, w, f, t}} <- @table do
      assert Operands.from_decimal(Decimal.new(digits)) == {source(n), i, v, w, f, t}, digits
    end
  end

  defp source(n) when is_binary(n) do
    Decimal.new(n)
  end

  defp source(n) do
    n
  end

  test "n is exact at any size: an integer without a fraction, else the Decimal" do
    assert Operands.from_decimal(Decimal.new("12345678901234567891")) ==
             {12_345_678_901_234_567_891, 12_345_678_901_234_567_891, 0, 0, 0, 0}

    assert Operands.from_decimal(Decimal.new("-12345678901234567891.50")) ==
             {Decimal.new("12345678901234567891.50"), 12_345_678_901_234_567_891, 2, 1, 50, 5}
  end

  test "a float is read by its shortest digits once rounded" do
    assert Operands.from_float(1.0, 3) == {1, 1, 0, 0, 0, 0}
    assert Operands.from_float(-1.5, 3) == {Decimal.new("1.5"), 1, 1, 1, 5, 5}
    assert Operands.from_float(1.001, 3) == {Decimal.new("1.001"), 1, 3, 3, 1, 1}
    assert Operands.from_float(1.0001, 3) == {1, 1, 0, 0, 0, 0}
    assert Operands.from_float(1.26, 1) == {Decimal.new("1.3"), 1, 1, 1, 3, 3}
  end
end
