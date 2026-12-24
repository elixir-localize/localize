defmodule Localize.Unit.Conversion.Exact do
  @moduledoc false

  # Exact rational arithmetic for unit conversion.
  #
  # CLDR defines each conversion factor as an expression over decimal
  # numbers, so every factor is a ratio of two integers: the inch is
  # 127/5000 meters, the arc-second 1/1296000 of a revolution. Neither has
  # an exact float, and the second has no finite decimal expansion, so a
  # float or a `Decimal` of it carries an error into every quantity it
  # scales: 210 pounds came to 14.999999999999998 stone, and so to
  # "14 stone and 14 pounds".
  #
  # A ratio here is `{numerator, denominator}` with a positive denominator,
  # not always in lowest terms. A quantity is converted, compared and split
  # as a ratio, and rounded once, when it becomes a number again.
  #
  # A float stands for the shortest decimal that reads back as it, the
  # digits it is written with, so 1.1 is 11/10. Pi is the ratio CLDR gives
  # for it, 411557987/131002976, so an angle in radians is exact in terms
  # of CLDR's data.

  alias Localize.Unit.Data
  alias Localize.Unit.Data.Overlay
  alias Localize.Utils.Helpers

  # Decimal's exponent range. A result past it is an error.
  @max_decimal_exponent 6144
  @long_coefficient Integer.pow(10, 100)

  # A quotient with no finite decimal expansion has the significant digits
  # of decimal128, the precision of Decimal's default context.
  @significant_digits 34
  @coefficient_limit Integer.pow(10, 34)
  @digit_block Integer.pow(10, 16)

  # A number whose exponent is past this has no unit whose conversion would
  # bring it back within Decimal's range, and is refused rather than written
  # out as an integer of that many digits.
  @max_exponent 20_000

  # Integers up to 2^53 are exact floats, so the quotient of two of them is
  # rounded once, by the division.
  @max_exact_integer 9_007_199_254_740_992

  # A normal float's significand, with its leading bit, is from 2^52 to
  # 2^53 - 1.
  @significand_limit Integer.pow(2, 53)
  @significand_floor Integer.pow(2, 52)

  @prefix_multipliers Map.new(Data.si_prefix_data(), fn
                        %{type: type, power10: "-" <> power} ->
                          {type, {1, Integer.pow(10, String.to_integer(power))}}

                        %{type: type, power10: power} when power != "" ->
                          {type, {Integer.pow(10, String.to_integer(power)), 1}}

                        %{type: type, power2: power} ->
                          {type, {Integer.pow(2, String.to_integer(power)), 1}}
                      end)

  @type ratio :: {integer(), pos_integer()}

  @type linear :: %{factor: ratio(), offset: ratio()}

  @type non_finite :: :nan | :infinity | :negative_infinity

  # ── Conversion parameters ───────────────────────────────────────────

  # The factor and offset that convert a parsed unit to its base unit:
  # `base_value = value * factor + offset`. A compound unit's factor is the
  # product of its components' factors, each to its power, and its offset
  # is zero: an offset applies to a unit such as Fahrenheit on its own. A
  # power keeps the offset and a prefix drops it.
  @spec linear(tuple()) :: {:ok, linear()} | {:error, Exception.t()}
  def linear({:unit, keyword}) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    with {:ok, numerator_factor} <- product_factor(numerator),
         {:ok, denominator_factor} <- product_factor(denominator) do
      {:ok,
       %{
         factor: divide(numerator_factor, denominator_factor),
         offset: simple_unit_offset(numerator, denominator)
       }}
    end
  end

  def linear({:mixed_unit, _units}) do
    {:error, Localize.UnitConversionError.exception(reason: :mixed_units)}
  end

  defp product_factor(units) do
    Enum.reduce_while(units, {:ok, {1, 1}}, fn unit, {:ok, product} ->
      case single_factor(unit) do
        {:ok, factor} -> {:cont, {:ok, multiply(product, factor)}}
        {:error, _exception} = error -> {:halt, error}
      end
    end)
  end

  defp single_factor({:single_unit, keyword}) do
    case Keyword.fetch!(keyword, :base) do
      "curr-" <> _code ->
        {:ok, {1, 1}}

      base ->
        base
        |> Overlay.exact_conversion_factor()
        |> prefixed_factor(base, Keyword.get(keyword, :prefix), Keyword.get(keyword, :power))
    end
  end

  # A constant such as "1e9" or "100", as in `liter-per-100-kilometer`.
  defp single_factor({:constant, value_string}) do
    case Decimal.parse(value_string, max_digits: :infinity) do
      {%Decimal{coef: coef} = constant, ""} when is_integer(coef) and coef > 0 ->
        from_number(constant)

      _not_a_positive_constant ->
        {:error, Helpers.invalid_value(value_string, "a positive constant")}
    end
  end

  defp prefixed_factor(nil, base, _prefix, _power) do
    {:error, Localize.UnknownUnitError.exception(unit: base)}
  end

  defp prefixed_factor(%{factor: :special}, base, _prefix, _power) do
    {:error, Localize.UnitConversionError.exception(from: base, reason: :special_conversion)}
  end

  defp prefixed_factor(%{factor: factor}, _base, nil, power) do
    {:ok, raise_to(factor, power)}
  end

  defp prefixed_factor(%{factor: factor}, _base, prefix, power) do
    multiplier = Map.get(@prefix_multipliers, Atom.to_string(prefix), {1, 1})

    {:ok,
     factor
     |> multiply(multiplier)
     |> raise_to(power)}
  end

  defp raise_to(factor, nil) do
    factor
  end

  defp raise_to(factor, :square) do
    raise_to(factor, {:pow, 2})
  end

  defp raise_to(factor, :cubic) do
    raise_to(factor, {:pow, 3})
  end

  defp raise_to({numerator, denominator}, {:pow, power}) do
    {Integer.pow(numerator, power), Integer.pow(denominator, power)}
  end

  defp simple_unit_offset([{:single_unit, keyword}], []) do
    if is_nil(Keyword.get(keyword, :prefix)) do
      base_offset(Keyword.fetch!(keyword, :base))
    else
      {0, 1}
    end
  end

  defp simple_unit_offset(_numerator, _denominator) do
    {0, 1}
  end

  defp base_offset(base) do
    case Overlay.exact_conversion_factor(base) do
      %{offset: offset} -> offset
      nil -> {0, 1}
    end
  end

  # ── Numbers to ratios ───────────────────────────────────────────────

  # NaN and the infinities are `Decimal`s with no ratio, and come back as
  # atoms.
  @spec from_number(term()) :: {:ok, ratio() | non_finite()} | {:error, Exception.t()}
  def from_number(value) when is_integer(value) do
    {:ok, {value, 1}}
  end

  def from_number(value) when is_float(value) do
    from_number(Localize.Utils.Float.to_decimal(value))
  end

  def from_number(%Decimal{coef: :NaN}) do
    {:ok, :nan}
  end

  def from_number(%Decimal{coef: :inf, sign: 1}) do
    {:ok, :infinity}
  end

  def from_number(%Decimal{coef: :inf}) do
    {:ok, :negative_infinity}
  end

  def from_number(%Decimal{coef: 0}) do
    {:ok, {0, 1}}
  end

  def from_number(%Decimal{exp: exp} = value) when abs(exp) > @max_exponent do
    {:error, out_of_range(value)}
  end

  def from_number(%Decimal{sign: sign, coef: coef, exp: exp}) when exp < 0 do
    {:ok, {sign * coef, Integer.pow(10, -exp)}}
  end

  def from_number(%Decimal{sign: sign, coef: coef, exp: exp}) do
    {:ok, {sign * coef * Integer.pow(10, exp), 1}}
  end

  def from_number(value) do
    {:error, Helpers.invalid_value(value, "a number or a Decimal")}
  end

  # ── Arithmetic ──────────────────────────────────────────────────────

  @spec multiply(ratio(), ratio()) :: ratio()
  def multiply({numerator_1, denominator_1}, {numerator_2, denominator_2}) do
    {numerator_1 * numerator_2, denominator_1 * denominator_2}
  end

  # The divisor is always a factor, which is positive.
  @spec divide(ratio(), ratio()) :: ratio()
  def divide({numerator_1, denominator_1}, {numerator_2, denominator_2}) do
    {numerator_1 * denominator_2, denominator_1 * numerator_2}
  end

  @spec add(ratio(), ratio()) :: ratio()
  def add(ratio, {0, _denominator}) do
    ratio
  end

  def add({numerator_1, denominator_1}, {numerator_2, denominator_2}) do
    lowest_terms(
      {numerator_1 * denominator_2 + numerator_2 * denominator_1, denominator_1 * denominator_2}
    )
  end

  @spec subtract(ratio(), ratio()) :: ratio()
  def subtract(ratio, {numerator, denominator}) do
    add(ratio, {-numerator, denominator})
  end

  @spec compare(ratio(), ratio()) :: :lt | :eq | :gt
  def compare({numerator_1, denominator_1}, {numerator_2, denominator_2}) do
    left = numerator_1 * denominator_2
    right = numerator_2 * denominator_1

    cond do
      left < right -> :lt
      left > right -> :gt
      true -> :eq
    end
  end

  defp lowest_terms({numerator, denominator}) do
    divisor = Integer.gcd(numerator, denominator)
    {div(numerator, divisor), div(denominator, divisor)}
  end

  # ── Ratios to numbers ───────────────────────────────────────────────

  # The nearest float. A ratio past the largest float is the largest float
  # with its sign, and one below the smallest normal float is zero.
  @spec to_float(ratio() | :infinity | :negative_infinity) :: float()
  def to_float(:infinity) do
    :math.pow(2.0, 1023) * (2.0 - :math.pow(2.0, -52))
  end

  def to_float(:negative_infinity) do
    -to_float(:infinity)
  end

  def to_float({numerator, denominator} = ratio) do
    case nearest_float(ratio) do
      {:ok, float} -> float
      :outside when abs(numerator) < denominator -> 0.0
      :outside when numerator < 0 -> to_float(:negative_infinity)
      :outside -> to_float(:infinity)
    end
  end

  # The float nearest the ratio, or `:outside` for one other than zero that
  # is past the largest float or below the smallest normal one.
  @spec nearest_float(ratio()) :: {:ok, float()} | :outside
  def nearest_float({0, _denominator}) do
    {:ok, 0.0}
  end

  def nearest_float({numerator, denominator})
      when abs(numerator) <= @max_exact_integer and denominator <= @max_exact_integer do
    {:ok, numerator / denominator}
  end

  def nearest_float({numerator, denominator}) when numerator < 0 do
    case nearest_float({-numerator, denominator}) do
      {:ok, float} -> {:ok, -float}
      :outside -> :outside
    end
  end

  def nearest_float(ratio) do
    case float_fields(ratio) do
      {:ok, significand, exponent} -> {:ok, float_of(significand, exponent)}
      :outside -> :outside
    end
  end

  # The fields of the float nearest a positive ratio: a significand from
  # 2^52 to 2^53 - 1 and an exponent from -1074 to 971, the float being
  # `significand * 2^exponent`, or `:outside` when the ratio rounds below the
  # smallest normal float or to 2^1024 or more. The quotient is rounded half
  # to even, once, in integer arithmetic.
  @doc false
  @spec float_fields(ratio()) :: {:ok, pos_integer(), integer()} | :outside
  def float_fields({numerator, denominator}) do
    exponent = bit_length(numerator) - bit_length(denominator) - 53
    {dividend, divisor} = binary_scaled(numerator, denominator, exponent)
    quotient = div(dividend, divisor)
    remainder = rem(dividend, divisor)

    {significand, exponent} = rounded_significand(quotient, remainder, divisor, exponent)
    normal_fields(significand, exponent)
  end

  # The quotient scaled by `2^-exponent` lies from 2^52 to 2^54. One of 2^53
  # or more is halved, and rounds up when the bit it drops is set and either
  # something else was left over or the halved quotient is odd.
  defp rounded_significand(quotient, remainder, _divisor, exponent)
       when quotient >= @significand_limit do
    half = div(quotient, 2)

    if rem(quotient, 2) == 1 and (remainder > 0 or rem(half, 2) == 1) do
      carried(half + 1, exponent + 1)
    else
      {half, exponent + 1}
    end
  end

  defp rounded_significand(quotient, remainder, divisor, exponent) do
    carried(quotient + round_up(remainder, divisor, quotient), exponent)
  end

  # A significand that rounded up to 2^53 is 2^52 of the next exponent.
  defp carried(@significand_limit, exponent) do
    {@significand_floor, exponent + 1}
  end

  defp carried(significand, exponent) do
    {significand, exponent}
  end

  defp binary_scaled(numerator, denominator, exponent) when exponent >= 0 do
    {numerator, Bitwise.bsl(denominator, exponent)}
  end

  defp binary_scaled(numerator, denominator, exponent) do
    {Bitwise.bsl(numerator, -exponent), denominator}
  end

  # Half to even: up past half the divisor, and at exactly half when the
  # quotient is odd.
  defp round_up(remainder, divisor, _quotient) when 2 * remainder > divisor do
    1
  end

  defp round_up(remainder, divisor, quotient) when 2 * remainder == divisor do
    rem(quotient, 2)
  end

  defp round_up(_remainder, _divisor, _quotient) do
    0
  end

  defp normal_fields(significand, exponent) when exponent >= -1074 and exponent <= 971 do
    {:ok, significand, exponent}
  end

  defp normal_fields(_significand, _exponent) do
    :outside
  end

  # The binary64 float with the fields, whose biased exponent is from 1 to
  # 2046 and whose stored fraction omits the leading bit.
  defp float_of(significand, exponent) do
    <<float::float>> = <<0::1, exponent + 1075::11, significand - @significand_floor::52>>
    float
  end

  # The number of bits of a positive integer: eight for each byte below its
  # first, which is not zero, and the bits of that one.
  defp bit_length(integer) do
    <<first, rest::binary>> = :binary.encode_unsigned(integer)
    8 * byte_size(rest) + byte_bits(first)
  end

  defp byte_bits(byte) when byte >= 128 do
    8
  end

  defp byte_bits(byte) when byte >= 64 do
    7
  end

  defp byte_bits(byte) when byte >= 32 do
    6
  end

  defp byte_bits(byte) when byte >= 16 do
    5
  end

  defp byte_bits(byte) when byte >= 8 do
    4
  end

  defp byte_bits(byte) when byte >= 4 do
    3
  end

  defp byte_bits(byte) when byte >= 2 do
    2
  end

  defp byte_bits(_byte) do
    1
  end

  # The ratio as a `Decimal`: every digit of one with a finite decimal
  # expansion, and Decimal's 34 significant digits of any other.
  @spec to_decimal(ratio()) :: {:ok, Decimal.t()} | {:error, Exception.t()}
  def to_decimal({0, _denominator} = ratio) do
    {:ok, rounded_decimal(ratio)}
  end

  def to_decimal(ratio) do
    ratio
    |> rounded_decimal()
    |> within_exponent_range()
  end

  # The ratio as a `Decimal`, before its exponent is checked against
  # Decimal's range.
  @doc false
  @spec rounded_decimal(ratio()) :: Decimal.t()
  def rounded_decimal({0, _denominator}) do
    Decimal.new(1, 0, 0)
  end

  def rounded_decimal(ratio) do
    {numerator, denominator} = lowest_terms(ratio)
    {odd_part, twos} = strip_factor(denominator, 2, 0)
    {rest, fives} = strip_factor(odd_part, 5, 0)

    if rest == 1 do
      finite_decimal(numerator, twos, fives)
    else
      nearest_decimal(numerator, denominator)
    end
  end

  # A quotient with no finite decimal expansion as the nearest decimal of
  # 34 significant digits, by integer arithmetic, so the caller's
  # `Decimal.Context` does not change it. It is never halfway between two
  # such decimals, so no rounding mode is needed.
  defp nearest_decimal(numerator, denominator) do
    magnitude = abs(numerator)

    exponent = digits(magnitude, 1) - digits(denominator, 1) - @significant_digits

    exponent = leading_exponent(magnitude, denominator, exponent)
    {dividend, divisor} = scaled_quotient(magnitude, denominator, exponent)
    coefficient = div(2 * dividend + divisor, 2 * divisor)

    if coefficient == @coefficient_limit do
      Decimal.new(sign(numerator), div(coefficient, 10), exponent + 1)
    else
      Decimal.new(sign(numerator), coefficient, exponent)
    end
  end

  # The quotient scaled by `10^-exponent` lies from 10^33 to 10^35; the
  # exponent that puts its integer part below 10^34.
  defp leading_exponent(magnitude, denominator, exponent) do
    {dividend, divisor} = scaled_quotient(magnitude, denominator, exponent)

    if div(dividend, divisor) >= @coefficient_limit do
      exponent + 1
    else
      exponent
    end
  end

  # The number of decimal digits of a positive integer, sixteen at a time
  # while there are more.
  defp digits(integer, count) when integer >= @digit_block do
    digits(div(integer, @digit_block), count + 16)
  end

  defp digits(integer, count) when integer >= 10 do
    digits(div(integer, 10), count + 1)
  end

  defp digits(_integer, count) do
    count
  end

  defp scaled_quotient(magnitude, denominator, exponent) when exponent >= 0 do
    {magnitude, denominator * Integer.pow(10, exponent)}
  end

  defp scaled_quotient(magnitude, denominator, exponent) do
    {magnitude * Integer.pow(10, -exponent), denominator}
  end

  # numerator / (2^twos * 5^fives), brought to a power of ten.
  defp finite_decimal(numerator, twos, fives) do
    places = max(twos, fives)
    coefficient = abs(numerator) * Integer.pow(2, places - twos) * Integer.pow(5, places - fives)

    Decimal.new(sign(numerator), coefficient, -places)
  end

  defp sign(numerator) when numerator < 0 do
    -1
  end

  defp sign(_numerator) do
    1
  end

  defp strip_factor(number, factor, count) when rem(number, factor) == 0 do
    strip_factor(div(number, factor), factor, count + 1)
  end

  defp strip_factor(number, _factor, count) do
    {number, count}
  end

  # Counting the digits of a coefficient is needed only for a long one.
  defp within_exponent_range(%Decimal{coef: coef, exp: exp} = decimal)
       when is_integer(coef) and coef > 0 and coef < @long_coefficient and abs(exp) < 6000 do
    {:ok, decimal}
  end

  defp within_exponent_range(%Decimal{coef: coef, exp: exp} = decimal)
       when is_integer(coef) and coef > 0 do
    exponent = exp + digits(coef, 1) - 1

    if abs(exponent) > @max_decimal_exponent do
      {:error, out_of_range(decimal)}
    else
      {:ok, decimal}
    end
  end

  # Decimal's own arithmetic turned the quotient into infinity or zero.
  defp within_exponent_range(decimal) do
    {:error, out_of_range(decimal)}
  end

  defp out_of_range(value) do
    Helpers.invalid_value(
      value,
      "a value whose conversion lies within the Decimal exponent range"
    )
  end
end
