defmodule Localize.Utils.Math.PowerTest do
  use ExUnit.Case, async: true

  alias Localize.Utils.Decimal, as: LDecimal
  alias Localize.Utils.Math

  @significance 15

  # On my machine, iterations over 12 bring bad karma
  @iterations 12

  Enum.each(-10..@iterations, fn n ->
    test "Confirm Math.power(5, n) for #{inspect(n)} returns the same result as :math.pow" do
      p =
        Math.power(5, unquote(n))
        |> Math.round_significant(@significance)

      q =
        :math.pow(5, unquote(n))
        |> Math.round_significant(@significance)

      assert p == q
    end

    # Decimal number, decimal power
    test "Confirm Decimal Math.power(5, n) for Decimal #{inspect(n)} returns the same result as :math.pow" do
      p =
        Math.power(Decimal.new(5), Decimal.new(unquote(n)))
        |> Math.round_significant(10)
        |> Decimal.to_float()

      q =
        :math.pow(5, unquote(n))
        |> Math.round_significant(10)

      assert p == q
    end
  end)

  test "Short cut decimal power of 10 for a positive number" do
    p = Math.power(Decimal.new(10), 2)
    assert LDecimal.compare(p, Decimal.new(100)) == :eq

    p = Math.power(Decimal.new(10), 3)
    assert LDecimal.compare(p, Decimal.new(1000)) == :eq

    p = Math.power(Decimal.new(10), 4)
    assert LDecimal.compare(p, Decimal.new(10_000)) == :eq
  end

  test "Short cut decimal power of 10 for a negative number" do
    p = Math.power(Decimal.new(10), -2)
    assert LDecimal.compare(p, Decimal.new("0.01")) == :eq

    p = Math.power(Decimal.new(10), -3)
    assert LDecimal.compare(p, Decimal.new("0.001")) == :eq

    p = Math.power(Decimal.new(10), -4)
    assert LDecimal.compare(p, Decimal.new("0.0001")) == :eq
  end

  test "A specific bug fix" do
    a = Decimal.new("0.00001232")
    b = Decimal.new("0.00001242")
    x = Decimal.sub(a, b)

    assert LDecimal.compare(Math.power(x, 2), Decimal.new("0.00000000000001")) == :eq
  end

  describe "a whole exponent" do
    @whole_exponents [0, 1, 2, 3, 7, 10, 20]

    test "gives a Decimal base the same result as an integer, a float or any Decimal of its value" do
      for base <- ["1.05", "-2", "4", "1E+3"], n <- @whole_exponents, signed <- [n, -n] do
        number = Decimal.new(base)
        expected = Math.power(number, signed)

        for exponent <- exponents_of(signed) do
          assert {base, exponent, Math.power(number, exponent)} == {base, exponent, expected}
        end
      end
    end

    test "given as a Decimal gives an integer or float base the result of the integer" do
      for number <- [2, -2, 1.05], n <- @whole_exponents, signed <- [n, -n] do
        expected = Math.power(number, signed)

        for %Decimal{} = exponent <- exponents_of(signed) do
          assert {number, exponent, Math.power(number, exponent)} === {number, exponent, expected}
        end
      end
    end

    test "is read from its value and not from its coefficient" do
      assert Math.power(Decimal.new(2), Decimal.new("1E+1")) == Decimal.new(1024)
      assert Math.power(Decimal.new(2), Decimal.new("2E+1")) == Decimal.new(1_048_576)
    end

    test "of minus one as a float is the reciprocal" do
      assert Math.power(Decimal.new("1.05"), -1.0) ==
               Decimal.new("0.9523809523809523809523809523809524")
    end
  end

  describe "an exponent with a fraction" do
    test "gives the same result as :math.pow for every kind of base and exponent" do
      for number <- [4, 1.05, Decimal.new("1.05"), Decimal.new(4)],
          n <- [0.1, 0.2, 0.5, 1.5, 2.5, 30.25],
          signed <- [n, -n],
          exponent <- [signed, Decimal.from_float(signed)] do
        result = Math.power(number, exponent)
        expected = :math.pow(as_float(number), signed)

        assert is_struct(result, Decimal) == is_struct(number, Decimal)
        assert_in_delta as_float(result), expected, abs(expected) * 1.0e-12
      end
    end

    test "is right for a Decimal no float holds" do
      assert LDecimal.compare(Math.power(Decimal.new("1E+400"), 0.5), Decimal.new("1E+200")) ==
               :eq

      assert LDecimal.compare(Math.power(Decimal.new("1E-400"), 0.5), Decimal.new("1E-200")) ==
               :eq

      assert LDecimal.compare(Math.power(Decimal.new("4E+400"), 1.5), Decimal.new("8E+600")) ==
               :eq
    end

    test "raises for a negative number, which has no real power" do
      for number <- [-2, -1.5, Decimal.new(-2), Decimal.new("-Infinity")],
          exponent <- [0.5, Decimal.new("0.5")] do
        assert_raise ArithmeticError, fn -> Math.power(number, exponent) end
      end
    end
  end

  describe "NaN and infinity" do
    test "a NaN exponent gives NaN" do
      for number <- [2, 1.5, Decimal.new(2)] do
        assert Math.power(number, Decimal.new("NaN")) == Decimal.new("NaN")
      end
    end

    test "an infinite exponent raises" do
      for number <- [2, 1.5, Decimal.new(2)], exponent <- ["Infinity", "-Infinity"] do
        assert_raise ArgumentError, fn -> Math.power(number, Decimal.new(exponent)) end
      end
    end

    test "the root of NaN is NaN and of infinity is infinity" do
      assert Math.power(Decimal.new("NaN"), 0.5) == Decimal.new("NaN")
      assert Math.power(Decimal.new("Infinity"), 0.5) == Decimal.new("Infinity")
    end
  end

  defp exponents_of(n) do
    [n, n * 1.0, Decimal.new(n), Decimal.new("#{n}.0"), Decimal.normalize(Decimal.new(n))]
  end

  defp as_float(%Decimal{} = number) do
    LDecimal.to_float(number)
  end

  defp as_float(number) do
    number * 1.0
  end
end
