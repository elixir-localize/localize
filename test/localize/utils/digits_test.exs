defmodule Localize.Utils.DigitsTest do
  use ExUnit.Case, async: true

  alias Localize.Utils.Digits

  doctest Localize.Utils.Digits

  test "to_integer/1 reverses to_digits/1 for integers and Decimals with no fraction" do
    for integer <- [0, 1, -1, 7, 10, -100, 1200, 120_034, -9_000_000, 12_345_678_901_234_567_890] do
      assert integer
             |> Digits.to_digits()
             |> Digits.to_integer() == integer

      assert integer
             |> Decimal.new()
             |> Digits.to_digits()
             |> Digits.to_integer() == integer
    end
  end

  test "to_integer/1 reads a compact tuple's trailing zeros and truncates a fraction" do
    assert Digits.to_integer({[1, 2], 4, 1}) == 1200
    assert Digits.to_integer({[1, 2], 4, -1}) == -1200
    assert Digits.to_integer({[1, 2, 5], 2, 1}) == 12
    assert Digits.to_integer({[1, 2, 5], 2, -1}) == -12
    assert Digits.to_integer({[1, 2, 3], 0, 1}) == 0
    assert Digits.to_integer({[1, 2, 3], -1, 1}) == 0
    assert Digits.to_number(Digits.to_digits(Decimal.new("1.2E+3")), :integer) == 1200
    assert Digits.to_number(Digits.to_digits(1.0e20), 1) == 100_000_000_000_000_000_000
  end

  test "test to_digits(zero)" do
    assert {[0], 1, 1} == Digits.to_digits(0.0)
  end

  test "test to_digits(one)" do
    assert {[1], 1, 1} == Digits.to_digits(1.0)
  end

  test "test to_digits(negative one)" do
    assert {[1], 1, -1} == Digits.to_digits(-1.0)
  end

  test "test to_digits(small denormalized number)" do
    # 4.94065645841246544177e-324
    <<small_denorm::float>> = <<0, 0, 0, 0, 0, 0, 0, 1>>

    # The shortest digits that read back as it, as Erlang prints 5.0e-324.
    assert {[5], -323, 1} == Digits.to_digits(small_denorm)
  end

  test "to_digits/1 gives the shortest digits, the even ones on a tie" do
    # 1000000000000000.2 is ...0.25 exactly, a tie between .2 and .3.
    assert {[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2], 16, 1} ==
             Digits.to_digits(1_000_000_000_000_000.2)

    assert {[1, 2, 3, 4, 5, 6, 7, 8, 9, 1, 2, 3, 4, 5, 6, 7, 9], 9, 1} ==
             Digits.to_digits(123_456_789.123_456_79)
  end

  test "to_float/1 reads every digit of a value past 2^53" do
    assert 123_456_789.123_456_79 ==
             Digits.to_float({[1, 2, 3, 4, 5, 6, 7, 8, 9, 1, 2, 3, 4, 5, 6, 7, 9], 9, 1})
  end

  test "test to_digits(large denormalized number)" do
    # 2.22507385850720088902e-308
    <<large_denorm::float>> = <<0, 15, 255, 255, 255, 255, 255, 255>>

    assert {[2, 2, 2, 5, 0, 7, 3, 8, 5, 8, 5, 0, 7, 2, 0, 1], -307, 1} ==
             Digits.to_digits(large_denorm)
  end

  test "test to_digits(small normalized number)" do
    # 2.22507385850720138309e-308
    <<small_norm::float>> = <<0, 16, 0, 0, 0, 0, 0, 0>>

    assert {[2, 2, 2, 5, 0, 7, 3, 8, 5, 8, 5, 0, 7, 2, 0, 1, 4], -307, 1} ==
             Digits.to_digits(small_norm)
  end

  test "test to_digits(large normalized number)" do
    # 1.79769313486231570815e+308
    <<large_norm::float>> = <<127, 239, 255, 255, 255, 255, 255, 255>>

    assert {[1, 7, 9, 7, 6, 9, 3, 1, 3, 4, 8, 6, 2, 3, 1, 5, 7], 309, 1} ==
             Digits.to_digits(large_norm)
  end

  test "test frexp(zero)" do
    assert {0.0, 0} == Digits.frexp(0.0)
  end

  test "test frexp(one)" do
    assert {0.5, 1} == Digits.frexp(1.0)
  end

  test "test frexp(negative one)" do
    assert {-0.5, 1} == Digits.frexp(-1.0)
  end

  test "test frexp(small denormalized number)" do
    # 4.94065645841246544177e-324
    <<small_denorm::float>> = <<0, 0, 0, 0, 0, 0, 0, 1>>
    assert {0.5, -1073} == Digits.frexp(small_denorm)
  end

  test "test frexp(large denormalized number)" do
    # 2.22507385850720088902e-308
    <<large_denorm::float>> = <<0, 15, 255, 255, 255, 255, 255, 255>>
    assert {0.99999999999999978, -1022} == Digits.frexp(large_denorm)
  end

  test "test frexp(small normalized number)" do
    # 2.22507385850720138309e-308
    <<small_norm::float>> = <<0, 16, 0, 0, 0, 0, 0, 0>>
    assert {0.5, -1021} == Digits.frexp(small_norm)
  end

  test "test frexp(large normalized number)" do
    # 1.79769313486231570815e+308
    <<large_norm::float>> = <<127, 239, 255, 255, 255, 255, 255, 255>>
    assert {0.99999999999999989, 1024} == Digits.frexp(large_norm)
  end

  test "to_float/1 reads short and long digit lists alike" do
    assert 1.23 == Digits.to_float({[1, 2, 3], 1, 1})
    assert -1.0e22 == Digits.to_float({[1], 23, -1})
    assert 1.0e23 == Digits.to_float({[1], 24, 1})
    assert 0.1 == Digits.to_float({[1], 0, 1})
  end

  test "number_of_trailing_zeros/1 counts small and large integers" do
    assert 3 == Digits.number_of_trailing_zeros(1000)
    assert 0 == Digits.number_of_trailing_zeros(-7)
    assert 200 == Digits.number_of_trailing_zeros(3 * Integer.pow(10, 200))
    assert 64 == Digits.number_of_trailing_zeros(-Integer.pow(10, 64))
  end

  test "number_of_trailing_zeros/1 and number_of_leading_zeros/1 count list zeros" do
    assert 2 == Digits.number_of_trailing_zeros([1, 0, 2, 0, 0])
    assert 2 == Digits.number_of_trailing_zeros(~c"1200")
    assert 3 == Digits.number_of_trailing_zeros([0, 0, 0])
    assert 0 == Digits.number_of_trailing_zeros([])
    assert 2 == Digits.number_of_leading_zeros([0, 0, 1, 0])
    assert 1 == Digits.number_of_leading_zeros(~c"012")
    assert 0 == Digits.number_of_leading_zeros([])
  end

  describe "remove_trailing_zeros/1" do
    test "keeps a zero before the last non-zero digit" do
      assert Digits.remove_trailing_zeros(1203) == 1203
      assert Digits.remove_trailing_zeros(120_300) == 1203
      assert Digits.remove_trailing_zeros(1023) == 1023
      assert Digits.remove_trailing_zeros(100) == 1
      assert Digits.remove_trailing_zeros(-12_000) == -12
      assert Digits.remove_trailing_zeros(1200.0) == 12
    end

    test "drops only the trailing zeros of a list of digits or a charlist" do
      assert Digits.remove_trailing_zeros([1, 2, 0, 3, 0]) == [1, 2, 0, 3]
      assert Digits.remove_trailing_zeros(~c"10200") == ~c"102"
    end
  end
end
