defmodule Localize.Utils.FloatLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # Every rounding of a float starts from `Localize.Utils.Float.to_decimal/1`,
  # which is `present/3` of `shortest/2` of the float and the digits
  # `:erlang.float_to_binary/2` writes. The laws hold for any candidate
  # digits, so they do not rest on the runtime's.
  #
  # A finite float is the exact value `significand * 2^exponent`. Reading a
  # decimal rounds it to the nearest float, ties to the even significand, so
  # the decimals that read back as a float are those between the half-way
  # points to its two neighbours, and the half-way points themselves when its
  # significand is even. The neighbour above is one last place away. So is
  # the one below, except for a power of two above the smallest normal float,
  # whose neighbour below is half a last place away. In quarters of the last
  # place, `2^(exponent - 2)`, the value is `4 * significand`, the upper
  # half-way point `4 * significand + 2` and the lower one
  # `4 * significand - 2`, or `- 1` for such a power of two.

  # The float's sign, `1` or `-1`, its significand and the power of two its
  # last place is.
  def exact(float) do
    <<sign::1, biased::11, fraction::52>> = <<float::float>>
    {1 - 2 * sign, significand(biased, fraction), last_place(biased)}
  end

  def significand(0, fraction) do
    fraction
  end

  def significand(_biased, fraction) do
    4_503_599_627_370_496 + fraction
  end

  def last_place(0) do
    -1074
  end

  def last_place(biased) do
    biased - 1075
  end

  # Quarters of the last place from the float's value down to its lower
  # half-way point.
  def lower_gap(float) do
    <<_sign::1, biased::11, fraction::52>> = <<float::float>>

    if fraction == 0 and biased > 1 do
      1
    else
      2
    end
  end

  # The order of `coefficient * 10^place` and `quarters * 2^power`, each side
  # multiplied by the powers of 10 and 2 that make both integers.
  def order(coefficient, place, quarters, power) do
    left = coefficient * ten_to(place) * two_to(-power)
    right = quarters * two_to(power) * ten_to(-place)

    cond do
      left > right -> :gt
      left < right -> :lt
      true -> :eq
    end
  end

  def ten_to(power) when power > 0 do
    Integer.pow(10, power)
  end

  def ten_to(_power) do
    1
  end

  def two_to(power) when power > 0 do
    Integer.pow(2, power)
  end

  def two_to(_power) do
    1
  end

  # Whether `coefficient * 10^place` reads back as the float.
  def reads_back?(float, coefficient, place) do
    {_sign, significand, last} = exact(float)
    even = rem(significand, 2) == 0
    lower = order(coefficient, place, 4 * significand - lower_gap(float), last - 2)
    upper = order(coefficient, place, 4 * significand + 2, last - 2)

    (lower == :gt or (lower == :eq and even)) and (upper == :lt or (upper == :eq and even))
  end

  # Whether no coefficient beside `coefficient` that reads back as the float
  # is nearer its value: the one above is nearer when the value is above
  # their midpoint `(2 * coefficient + 1) * 10^place`, compared with twice
  # the value, `8 * significand` quarters. A tie goes to an even coefficient.
  def nearest?(float, coefficient, place) do
    {_sign, significand, last} = exact(float)
    above = order(2 * coefficient + 1, place, 8 * significand, last - 2)
    below = order(2 * coefficient - 1, place, 8 * significand, last - 2)
    even = rem(coefficient, 2) == 0

    (not reads_back?(float, coefficient + 1, place) or above == :gt or (above == :eq and even)) and
      (not reads_back?(float, coefficient - 1, place) or below == :lt or (below == :eq and even))
  end

  # Zero is written as zero. Any other float is written as the coefficient
  # and place of a decimal that reads back as it, with no multiple of the
  # next power of ten reading back as it: neither multiple beside the
  # decimal does, and so, the decimals that read back as the float being
  # unbroken, none does. So the coefficient has no trailing zero, which
  # would make it such a multiple, and no decimal with fewer significant
  # digits reads back. Among the multiples of its own power of ten that read
  # back, it is the nearest.
  def shortest?(float, {sign, coefficient, place}) do
    {float_sign, significand, _last} = exact(float)

    sign == float_sign and is_integer(coefficient) and is_integer(place) and
      written?(float, significand, coefficient, place)
  end

  def shortest?(_float, _result) do
    false
  end

  def written?(_float, 0, coefficient, _place) do
    coefficient == 0
  end

  def written?(float, _significand, coefficient, place) do
    shorter = div(coefficient, 10)

    coefficient > 0 and reads_back?(float, coefficient, place) and
      not reads_back?(float, shorter, place + 1) and
      not reads_back?(float, shorter + 1, place + 1) and
      nearest?(float, coefficient, place)
  end

  # The `Decimal` has the sign and the value `coefficient * 10^place`.
  def same_value?(%Decimal{sign: sign, coef: coef, exp: exp}, sign, coefficient, place)
      when is_integer(coef) and is_integer(exp) do
    if exp <= place do
      coef == coefficient * Integer.pow(10, place - exp)
    else
      coef * Integer.pow(10, exp - place) == coefficient
    end
  end

  def same_value?(_decimal, _sign, _coefficient, _place) do
    false
  end

  laws "shortest decimal" do
    postlude ["float_lemmas"]

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Float.search/2, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Float.digit_count/2, ~LEAN"partial_fixpoint"

    law shortest_decimal(float, candidate),
      requires: is_float(float),
      ensures: shortest?(float, Localize.Utils.Float.shortest(float, candidate)),
      proof: ~LEAN"""
      exact shortest_holds float candidate requires
      """

    law presented_value(sign, coefficient, place),
      requires:
        (sign === 1 or sign === -1) and is_integer(coefficient) and coefficient >= 0 and
          is_integer(place),
      ensures:
        same_value?(
          Localize.Utils.Float.present(sign, coefficient, place),
          sign,
          coefficient,
          place
        ),
      proof: ~LEAN"""
      exact presented_holds sign coefficient place requires
      """
  end
end
