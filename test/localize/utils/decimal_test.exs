defmodule Localize.Utils.DecimalTest do
  use ExUnit.Case, async: true

  doctest Localize.Utils.Decimal

  describe "reduce/1" do
    test "moves trailing zeros into the exponent, below and above 10^64" do
      for {coef, exp, reduced_coef, reduced_exp} <- [
            {1200, -2, 12, 0},
            {7, 3, 7, 3},
            {Integer.pow(10, 70), -5, 1, 65},
            {123 * Integer.pow(10, 80), 0, 123, 80},
            {Integer.pow(10, 70) + 1, 0, Integer.pow(10, 70) + 1, 0}
          ] do
        reduced = Localize.Utils.Decimal.reduce(Decimal.new(-1, coef, exp))
        assert {reduced.sign, reduced.coef, reduced.exp} == {-1, reduced_coef, reduced_exp}
      end
    end

    test "sets the exponent of zero to zero and keeps NaN and infinity" do
      assert Localize.Utils.Decimal.reduce(Decimal.new(1, 0, 7)).exp == 0
      assert Localize.Utils.Decimal.reduce(Decimal.new("NaN")).coef == :NaN
      assert Localize.Utils.Decimal.reduce(Decimal.new("-Inf")).coef == :inf
    end
  end
end
