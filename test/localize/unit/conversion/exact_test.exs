defmodule Localize.Unit.Conversion.ExactTest do
  use ExUnit.Case, async: true

  alias Localize.Unit.Conversion.Exact
  alias Localize.Unit.Data
  alias Localize.Unit.Parser

  # How far a float is from a ratio, as a ratio, from the integers the
  # float is made of.
  defp distance(float, {numerator, denominator}) do
    {float_numerator, float_denominator} = Float.ratio(float)

    {abs(float_numerator * denominator - numerator * float_denominator),
     float_denominator * denominator}
  end

  defp nearer?({numerator_1, denominator_1}, {numerator_2, denominator_2}) do
    numerator_1 * denominator_2 < numerator_2 * denominator_1
  end

  defp neighbours(float) do
    <<bits::64>> = <<float::float>>
    <<below::float>> = <<bits - 1::64>>
    <<above::float>> = <<bits + 1::64>>
    [below, above]
  end

  describe "nearest_float/1" do
    test "no float is nearer the ratio than the result" do
      :rand.seed(:exsss, {1, 2, 3})

      for _count <- 1..2_000 do
        numerator = :rand.uniform(Integer.pow(10, :rand.uniform(60)))
        denominator = :rand.uniform(Integer.pow(10, :rand.uniform(60)))
        ratio = {numerator, denominator}

        assert {:ok, float} = Exact.nearest_float(ratio)
        assert {:ok, negated} = Exact.nearest_float({-numerator, denominator})
        assert negated == -float

        for neighbour <- neighbours(float) do
          refute nearer?(distance(neighbour, ratio), distance(float, ratio)),
                 "#{inspect(ratio)} gave #{float}, and #{neighbour} is nearer"
        end
      end
    end

    test "a ratio halfway between two floats takes the even one" do
      two_to_60 = Integer.pow(2, 60)

      assert Exact.nearest_float({two_to_60 + 128, 1}) == {:ok, two_to_60 * 1.0}
      assert Exact.nearest_float({two_to_60 + 384, 1}) == {:ok, two_to_60 + 512.0}
      assert Exact.nearest_float({two_to_60 + 129, 1}) == {:ok, two_to_60 + 256.0}
    end

    test "every float reads back as itself" do
      largest = 1.797_693_134_862_315_7e308
      smallest_normal = 2.225_073_858_507_201_4e-308

      for float <- [largest, -largest, smallest_normal, 0.1, 1.0e22, 1.0e23, -4.35, 0.0] do
        {:ok, ratio} = Exact.from_number(float)
        assert Exact.nearest_float(ratio) == {:ok, float}
      end
    end

    test "a ratio past the float range, on either side, has no float" do
      assert Exact.nearest_float({Integer.pow(10, 309), 1}) == :outside
      assert Exact.nearest_float({Integer.pow(2, 1024), 1}) == :outside
      assert Exact.nearest_float({1, Integer.pow(10, 308)}) == :outside
      assert Exact.nearest_float({-1, Integer.pow(10, 5_000)}) == :outside
    end

    test "a significand that rounds up to 2^53 carries into the next exponent" do
      two_to_53 = Integer.pow(2, 53)

      assert Exact.float_fields({2 * two_to_53 - 1, 1}) == {:ok, Integer.pow(2, 52), 2}
      assert Exact.nearest_float({2 * two_to_53 - 1, 1}) == {:ok, 2.0 * two_to_53}
    end

    test "the edges of the range are where the nearest float stops being normal" do
      largest = Integer.pow(2, 1024) - Integer.pow(2, 970)
      smallest_normal = {1, Integer.pow(2, 1022)}

      assert Exact.nearest_float({largest - 1, 1}) == {:ok, 1.797_693_134_862_315_7e308}
      assert Exact.nearest_float({largest, 1}) == :outside
      assert Exact.nearest_float(smallest_normal) == {:ok, 2.225_073_858_507_201_4e-308}

      assert Exact.nearest_float({Integer.pow(2, 54) - 1, Integer.pow(2, 1076)}) ==
               {:ok, 2.225_073_858_507_201_4e-308}

      assert Exact.nearest_float({Integer.pow(2, 54) - 2, Integer.pow(2, 1076)}) == :outside
    end
  end

  describe "to_decimal/1" do
    test "a finite expansion is given in full and any other to 34 digits" do
      assert Exact.to_decimal({1, 1_024}) == {:ok, Decimal.new("0.0009765625")}
      assert Exact.to_decimal({-381, 1_250}) == {:ok, Decimal.new("-0.3048")}

      assert Exact.to_decimal({1, 3}) ==
               {:ok, Decimal.new("0.3333333333333333333333333333333333")}
    end

    test "the caller's Decimal context does not change the digits" do
      context = struct!(Decimal.Context, precision: 5, rounding: :down)

      assert Decimal.Context.with(context, fn -> Exact.to_decimal({2, 3}) end) ==
               {:ok, Decimal.new("0.6666666666666666666666666666666667")}

      assert Decimal.Context.with(context, fn ->
               Localize.Unit.Conversion.convert(Decimal.new(2), "foot", "yard")
             end) == {:ok, Decimal.new("0.6666666666666666666666666666666667")}
    end

    test "a quotient that rounds up to a power of ten has 34 digits" do
      assert Exact.to_decimal({Integer.pow(10, 40) - 1, Integer.pow(10, 40) + 1}) ==
               {:ok, Decimal.new("1.000000000000000000000000000000000")}

      assert {:error, %Localize.InvalidValueError{}} =
               Exact.to_decimal({1, 3 * Integer.pow(10, 6_200)})
    end

    test "a value past Decimal's exponent range is an error" do
      assert {:error, %Localize.InvalidValueError{}} =
               Exact.to_decimal({Integer.pow(10, 6_145), 1})

      assert {:error, %Localize.InvalidValueError{}} =
               Exact.to_decimal({1, Integer.pow(10, 6_145)})
    end
  end

  describe "from_number/1" do
    test "a float stands for the shortest decimal that names it" do
      assert {:ok, ratio} = Exact.from_number(0.1)
      assert Exact.compare(ratio, {1, 10}) == :eq
    end

    test "an exponent no conversion could bring into range is refused" do
      assert {:error, %Localize.InvalidValueError{}} =
               Exact.from_number(Decimal.new(1, 1, 999_999_999))
    end

    test "NaN and the infinities have no ratio" do
      assert Exact.from_number(Decimal.new("NaN")) == {:ok, :nan}
      assert Exact.from_number(Decimal.new("Infinity")) == {:ok, :infinity}
      assert Exact.from_number(Decimal.new("-Infinity")) == {:ok, :negative_infinity}
    end
  end

  describe "linear/1" do
    test "each unit's exact factor and offset agree with its float ones" do
      for {name, %{factor: factor, offset: offset}} <- Data.conversion_factors(),
          is_number(factor) do
        exact = Data.exact_conversion_factor_raw(name)

        assert_in_delta Exact.to_float(exact.factor) / factor, 1.0, 1.0e-15
        assert_in_delta Exact.to_float(exact.offset), offset, 1.0e-12
      end
    end

    test "prefixes, powers and constants multiply exactly" do
      expected = %{
        "square-inch" => {16_129, 25_000_000},
        "cubic-centimeter" => {1, 1_000_000},
        "kibibyte" => {8_192, 1},
        "mile-per-hour" => {1_397, 3_125},
        "liter-per-100-kilometer" => {1, 100_000_000}
      }

      for {name, ratio} <- expected do
        {:ok, parsed} = Parser.parse(name)
        assert {:ok, %{factor: factor}} = Exact.linear(parsed)
        assert Exact.compare(factor, ratio) == :eq, name
      end
    end
  end
end
