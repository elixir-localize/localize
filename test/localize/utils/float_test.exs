defmodule Localize.Utils.FloatTest do
  use ExUnit.Case, async: true
  import Bitwise

  doctest Localize.Utils.Float

  alias Localize.Utils.Float, as: ShortestFloat

  @edge_cases [
    0.0,
    -0.0,
    1.0,
    -1.0,
    0.1,
    0.2,
    0.3,
    1.5,
    2.5,
    100.0,
    1000.0,
    123_456.789,
    1.0e15,
    1.0e16,
    1.0e21,
    1.0e22,
    1.0e23,
    9_007_199_254_740_992.0,
    9_007_199_254_740_993.0,
    1.797_693_134_862_315_7e308,
    -1.797_693_134_862_315_7e308,
    2.2250738585072014e-308,
    2.225073858507201e-308,
    5.0e-324,
    -5.0e-324,
    1.0e-7,
    5.0e-5,
    0.001,
    1.2345678901234567,
    4.35,
    0.035,
    2.675
  ]

  describe "to_decimal/1" do
    test "agrees with Decimal.from_float/1 on edge cases" do
      for float <- @edge_cases do
        assert ShortestFloat.to_decimal(float) == Decimal.from_float(float), inspect(float)
      end
    end

    test "agrees with Decimal.from_float/1 on every power of two" do
      for exponent <- 0..2046, fraction <- [0, 1, (1 <<< 52) - 1] do
        float = float_of(0, exponent, fraction)
        assert ShortestFloat.to_decimal(float) == Decimal.from_float(float), inspect(float)
      end
    end

    test "agrees with Decimal.from_float/1 on random floats" do
      :rand.seed(:exsss, {1, 2, 3})

      for _ <- 1..20_000 do
        float = random_float()
        assert ShortestFloat.to_decimal(float) == Decimal.from_float(float), inspect(float)
      end
    end

    test "agrees with Decimal.from_float/1 on decimal fractions" do
      for cents <- -2_000..2_000 do
        float = cents / 100
        assert ShortestFloat.to_decimal(float) == Decimal.from_float(float), inspect(float)
      end
    end
  end

  describe "shortest/2" do
    test "finds the same digits without a candidate" do
      :rand.seed(:exsss, {4, 5, 6})

      for float <- @edge_cases ++ Enum.map(1..5_000, fn _ -> random_float() end) do
        assert ShortestFloat.shortest(float, nil) ==
                 ShortestFloat.shortest(float, candidate_of(float)),
               inspect(float)
      end
    end

    test "refuses wrong candidates" do
      for float <- [0.1, 1.0e23, 5.0e-324, 123.456],
          candidate <- [
            {1, 0},
            {0, 0},
            {-1, 0},
            {10, -2},
            {:x, 1},
            {1, :y},
            "0.1",
            nil,
            {1, 2, 3}
          ] do
        assert ShortestFloat.shortest(float, candidate) == ShortestFloat.shortest(float, nil),
               inspect({float, candidate})
      end
    end

    test "refuses a candidate longer than the shortest" do
      # 1.0e23 is the nearest float to 10^23, so the one digit 1 at place 23
      # reads back as it and the sixteen digits given here are refused.
      assert ShortestFloat.shortest(1.0e23, {9_999_999_999_999_999, 7}) == {1, 1, 23}
    end

    test "returns the sign, coefficient and place" do
      assert ShortestFloat.shortest(-0.0, nil) == {-1, 0, 0}
      assert ShortestFloat.shortest(0.0, nil) == {1, 0, 0}
      assert ShortestFloat.shortest(-2.5, nil) == {-1, 25, -1}
      assert ShortestFloat.shortest(5.0e-324, nil) == {1, 5, -324}
    end
  end

  describe "present/3" do
    test "keeps the value" do
      assert ShortestFloat.present(1, 0, 5) == Decimal.new(1, 0, -1)
      assert ShortestFloat.present(-1, 25, -1) == Decimal.new(-1, 25, -1)
      assert ShortestFloat.present(1, 1, 2) == Decimal.new(1, 1000, -1)
      assert ShortestFloat.present(1, 1, 23) == Decimal.new(1, 1, 23)
    end
  end

  defp float_of(sign, exponent, fraction) do
    <<float::float>> = <<sign::1, exponent::11, fraction::52>>
    float
  end

  defp random_float do
    exponent = :rand.uniform(2047) - 1
    fraction = :rand.uniform(1 <<< 52) - 1
    float_of(:rand.uniform(2) - 1, exponent, fraction)
  end

  # The coefficient and place `Decimal.from_float/1` gives, reduced to no
  # trailing zero.
  defp candidate_of(float) do
    %Decimal{coef: coefficient, exp: place} = Decimal.normalize(Decimal.from_float(float))
    {coefficient, place}
  end
end
