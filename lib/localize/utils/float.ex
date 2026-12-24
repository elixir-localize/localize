defmodule Localize.Utils.Float do
  @moduledoc """
  The shortest decimal of a float, which every rounding of a float starts
  from.

  A float is the exact binary value `significand * 2^exponent`. Reading a
  decimal back as a float rounds it to the nearest float, ties to the float
  with the even significand, so every decimal strictly between a float's two
  half-way points to its neighbours reads back as that float, and a half-way
  point does when the float's significand is even. `to_decimal/1` returns the
  decimal in that interval with the fewest significant digits and, among
  those, the one nearest the float's exact value, ties to an even last digit.
  This is the decimal ECMA-402 and ICU format a double from, and the one
  `:erlang.float_to_binary/2` with `[:short]` writes.

  The digits are taken from `:erlang.float_to_binary/2` and checked against
  that specification with integer arithmetic. Digits that fail the check are
  replaced by an exact search, so the result does not depend on the digits
  the runtime writes. The Lynx law `shortest_decimal/2` in
  `laws/localize/utils/float_laws_test.exs` proves `shortest/2` meets the
  specification for every float and every candidate, and `presented_value/3`
  that `present/3` keeps its value.

  The `Decimal` returned is laid out as `Decimal.from_float/1` lays out the
  same float, so `100.0` has the coefficient 1000 and the exponent -1, and
  `1.0e3` the coefficient 1 and the exponent 3.

  """

  # The implicit leading bit of a normal float's significand, 2^52.
  @hidden_bit 4_503_599_627_370_496

  # 2^53, below which `:erlang.float_to_binary/2` writes an integer-valued
  # float in plain notation when that is no longer than exponent notation.
  @plain_limit 9_007_199_254_740_992

  @doc """
  Returns the shortest decimal that reads back as a float.

  ### Arguments

  * `float` is any float.

  ### Returns

  * A `Decimal` with the float's sign, holding the decimal with the fewest
    significant digits that reads back as `float`, and among those the
    nearest to its exact value.

  ### Examples

      iex> Localize.Utils.Float.to_decimal(0.1)
      Decimal.new("0.1")

      iex> Localize.Utils.Float.to_decimal(-1.0e23)
      Decimal.new("-1E+23")

  """
  @spec to_decimal(float()) :: Decimal.t()
  def to_decimal(float) when is_float(float) do
    {sign, coefficient, place} = shortest(float, candidate(float))
    present(sign, coefficient, place)
  end

  @doc false
  # The float's sign, and the coefficient and place of its shortest decimal,
  # the coefficient with no trailing zero. `candidate` is checked and used
  # when it is that decimal, whatever it is.
  @spec shortest(float(), term()) :: {1 | -1, non_neg_integer(), integer()}
  def shortest(float, candidate) when is_float(float) do
    <<sign_bit::1, exponent::11, fraction::52>> = <<float::float>>
    {coefficient, place} = digits(interval(exponent, fraction), candidate)
    {sign_of(sign_bit), coefficient, place}
  end

  @doc false
  # The `Decimal` of a sign, a coefficient and a place, with the layout
  # `Decimal.from_float/1` gives the same float: an integer-valued float that
  # `:erlang.float_to_binary/2` writes in plain notation, such as "100.0",
  # has one fraction digit.
  @spec present(1 | -1, non_neg_integer(), integer()) :: Decimal.t()
  def present(sign, 0, _place) do
    Decimal.new(sign, 0, -1)
  end

  def present(sign, coefficient, place) do
    if place >= 0 and plain?(coefficient, place) do
      Decimal.new(sign, coefficient * Integer.pow(10, place + 1), -1)
    else
      Decimal.new(sign, coefficient, place)
    end
  end

  defp sign_of(1) do
    -1
  end

  defp sign_of(_sign_bit) do
    1
  end

  # The float's significand, the power of two a quarter of its last place
  # is, and the interval of values that read back as it, in quarters of its
  # last place: `{significand, shift, lower, upper, inclusive}`. The value is
  # `4 * significand` quarters. The lower half-way point is a quarter of the
  # last place away for a power of two above the smallest normal float,
  # whose lower neighbour is half as far below it.
  defp interval(0, fraction) do
    {fraction, -1076, 4 * fraction - 2, 4 * fraction + 2, rem(fraction, 2) == 0}
  end

  defp interval(exponent, fraction) do
    significand = @hidden_bit + fraction

    {significand, exponent - 1077, 4 * significand - lower_gap(exponent, fraction),
     4 * significand + 2, rem(fraction, 2) == 0}
  end

  defp lower_gap(exponent, 0) when exponent > 1 do
    1
  end

  defp lower_gap(_exponent, _fraction) do
    2
  end

  defp digits({0, _shift, _lower, _upper, _inclusive}, _candidate) do
    {0, 0}
  end

  defp digits(interval, candidate) do
    if valid?(interval, candidate) do
      candidate
    else
      search(interval, top(interval) - 1)
    end
  end

  # Whether `{coefficient, place}` is the shortest decimal: it reads back as
  # the float, neither multiple of the next power of ten around it does (so
  # none does, the interval being unbroken), and no neighbouring coefficient
  # that reads back as the float is nearer its value.
  defp valid?({_significand, shift, _lower, _upper, _inclusive} = interval, {coefficient, place})
       when is_integer(coefficient) and is_integer(place) and coefficient > 0 do
    scale = scale(shift, place)
    wider = scale(shift, place + 1)
    shorter = div(coefficient, 10)

    inside?(interval, coefficient, scale) and not inside?(interval, shorter, wider) and
      not inside?(interval, shorter + 1, wider) and
      nearest_above?(interval, coefficient, scale) and
      nearest_below?(interval, coefficient, scale)
  end

  defp valid?(_interval, _candidate) do
    false
  end

  defp inside?({_significand, _shift, lower, upper, inclusive}, coefficient, scale) do
    above?(compare(coefficient, lower, scale), inclusive) and
      below?(compare(coefficient, upper, scale), inclusive)
  end

  defp above?(:gt, _inclusive) do
    true
  end

  defp above?(:eq, inclusive) do
    inclusive
  end

  defp above?(:lt, _inclusive) do
    false
  end

  defp below?(:lt, _inclusive) do
    true
  end

  defp below?(:eq, inclusive) do
    inclusive
  end

  defp below?(:gt, _inclusive) do
    false
  end

  # The coefficient above is nearer the float's value when the value is
  # above their midpoint, `(2 * coefficient + 1) * 10^place`, which is
  # compared with twice the value, `8 * significand` quarters.
  defp nearest_above?(
         {significand, _shift, _lower, _upper, _inclusive} = interval,
         coefficient,
         scale
       ) do
    if inside?(interval, coefficient + 1, scale) do
      preferred?(compare(2 * coefficient + 1, 8 * significand, scale), :gt, coefficient)
    else
      true
    end
  end

  defp nearest_below?(
         {significand, _shift, _lower, _upper, _inclusive} = interval,
         coefficient,
         scale
       ) do
    if inside?(interval, coefficient - 1, scale) do
      preferred?(compare(2 * coefficient - 1, 8 * significand, scale), :lt, coefficient)
    else
      true
    end
  end

  defp preferred?(order, order, _coefficient) do
    true
  end

  defp preferred?(:eq, _order, coefficient) do
    rem(coefficient, 2) == 0
  end

  defp preferred?(_given, _order, _coefficient) do
    false
  end

  # `number * 10^place` and `quarters * 2^shift` multiplied by
  # `10^-place * 2^-shift` and by whichever powers make both integers:
  # `{numerator, denominator}` with `number * numerator` compared with
  # `quarters * denominator`.
  defp scale(shift, place) do
    {power(10, place) * power(2, -shift), power(2, shift) * power(10, -place)}
  end

  defp compare(number, quarters, {numerator, denominator}) do
    left = number * numerator
    right = quarters * denominator

    cond do
      left > right -> :gt
      left < right -> :lt
      true -> :eq
    end
  end

  defp power(base, exponent) when exponent > 0 do
    Integer.pow(base, exponent)
  end

  defp power(_base, _exponent) do
    1
  end

  # A place whose power of ten is above every value that reads back as the
  # float: below 2^(shift + 57) quarters it is at least 8^place.
  defp top({_significand, shift, _lower, _upper, _inclusive}) when shift >= 0 do
    div(shift + 57, 3)
  end

  defp top(_interval) do
    19
  end

  # From a place no multiple of whose power of ten reads back as the float,
  # the first place below at which the multiple nearest the value among those
  # that do is the shortest decimal.
  defp search(interval, place) do
    coefficient = closest(interval, place)

    if valid?(interval, {coefficient, place}) do
      {coefficient, place}
    else
      search(interval, place - 1)
    end
  end

  # The multiple of `10^place` nearest the float's value, ties to even,
  # moved into the interval when it is outside. In units of
  # `10^place / numerator * denominator` quarters every bound is an integer.
  defp closest({significand, shift, lower, upper, inclusive}, place) do
    {numerator, denominator} = scale(shift, place)
    lowest = lowest(lower * denominator, numerator, inclusive)
    highest = highest(upper * denominator, numerator, inclusive)
    nearest = rounded(4 * significand * denominator, numerator)

    cond do
      nearest < lowest -> lowest
      nearest > highest -> highest
      true -> nearest
    end
  end

  defp lowest(bound, numerator, true) do
    div(bound + numerator - 1, numerator)
  end

  defp lowest(bound, numerator, false) do
    div(bound, numerator) + 1
  end

  defp highest(bound, numerator, true) do
    div(bound, numerator)
  end

  defp highest(bound, numerator, false) do
    div(bound - 1, numerator)
  end

  defp rounded(value, numerator) do
    quotient = div(value, numerator)
    twice_remainder = 2 * rem(value, numerator)

    cond do
      twice_remainder < numerator -> quotient
      twice_remainder > numerator -> quotient + 1
      rem(quotient, 2) == 0 -> quotient
      true -> quotient + 1
    end
  end

  # Whether `:erlang.float_to_binary/2` writes an integer-valued decimal in
  # plain notation: when it is below 2^53 and no longer than exponent
  # notation, whose mantissa is "d.0" for one digit.
  defp plain?(coefficient, place) do
    count = digit_count(coefficient, 0)
    exponent_length = mantissa_length(count) + 1 + digit_count(place + count - 1, 0)

    count + place + 2 <= exponent_length and
      coefficient * Integer.pow(10, place) < @plain_limit
  end

  defp mantissa_length(1) do
    3
  end

  defp mantissa_length(count) do
    count + 1
  end

  defp digit_count(number, count) when number >= 10 do
    digit_count(div(number, 10), count + 1)
  end

  defp digit_count(_number, count) do
    count + 1
  end

  # The digits `:erlang.float_to_binary/2` writes, as a coefficient with no
  # trailing zero and its place, or `nil` when they cannot be read.
  defp candidate(float) do
    float
    |> :erlang.float_to_binary([:short])
    |> read_digits()
  end

  defp read_digits(<<?-, rest::binary>>) do
    read_digits(rest)
  end

  defp read_digits(binary) do
    integer_part(binary, 0)
  end

  defp integer_part(<<?., rest::binary>>, coefficient) do
    fraction_part(rest, coefficient, 0)
  end

  defp integer_part(<<digit, rest::binary>>, coefficient) when digit in ?0..?9 do
    integer_part(rest, coefficient * 10 + digit - ?0)
  end

  defp integer_part(_binary, _coefficient) do
    nil
  end

  defp fraction_part(<<?e, ?-, rest::binary>>, coefficient, places) do
    exponent_part(rest, coefficient, places, -1, 0)
  end

  defp fraction_part(<<?e, rest::binary>>, coefficient, places) do
    exponent_part(rest, coefficient, places, 1, 0)
  end

  defp fraction_part(<<digit, rest::binary>>, coefficient, places) when digit in ?0..?9 do
    fraction_part(rest, coefficient * 10 + digit - ?0, places + 1)
  end

  defp fraction_part(<<>>, coefficient, places) do
    without_zeros(coefficient, -places)
  end

  defp fraction_part(_binary, _coefficient, _places) do
    nil
  end

  defp exponent_part(<<digit, rest::binary>>, coefficient, places, sign, exponent)
       when digit in ?0..?9 do
    exponent_part(rest, coefficient, places, sign, exponent * 10 + digit - ?0)
  end

  defp exponent_part(<<>>, coefficient, places, sign, exponent) do
    without_zeros(coefficient, sign * exponent - places)
  end

  defp exponent_part(_binary, _coefficient, _places, _sign, _exponent) do
    nil
  end

  defp without_zeros(coefficient, place) when coefficient > 0 and rem(coefficient, 10) == 0 do
    without_zeros(div(coefficient, 10), place + 1)
  end

  defp without_zeros(coefficient, place) do
    {coefficient, place}
  end
end
