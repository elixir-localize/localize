defmodule Localize.Number.Format.Rounding do
  @moduledoc false

  # How a number is rounded, resolved from a currency's rounding terms, the
  # caller's options and the format pattern.
  #
  # `Localize.Number.Format.Options` fills the fraction bounds a currency
  # implies with `currency_fraction/2`; the decimal formatter resolves the
  # rest once for each number with `parameters/4`, rounds to the significant
  # digits and the increment, and then reads how many fraction digits to
  # write with `fraction_bounds/4`. Everything here is a function of its
  # arguments alone, so `laws/` proves it against its specification.
  #
  # * A pair of digits is `{minimum, maximum}`.
  #
  # * The fraction digits a caller gives are `{minimum, maximum, both}`, for
  #   `:min_fractional_digits`, `:max_fractional_digits` and
  #   `:fractional_digits`, each `nil` when not given.
  #
  # * A currency's terms are the `{digits, increment}` of
  #   `Localize.Currency.rounding_terms/2`, or `nil` with no currency.

  alias Localize.Utils.{Digits, Math}

  # ECMA-402's range of significant digits, for a bound that is not given.
  @minimum_significant 1
  @maximum_significant 21

  # The most fraction digits significant digits ask for, which is decimal128's
  # smallest exponent. A hand-built `Decimal` far below it would otherwise ask
  # for as many zeros as its exponent says.
  @maximum_places 6_176

  @type pair :: {non_neg_integer(), non_neg_integer()}

  @type given :: {integer() | nil, integer() | nil, integer() | nil}

  # `{:fraction, pair, given}` rounds to the pair's maximum fraction digits.
  # `{:significant, pair, given}` rounds to the pair's maximum significant
  # digits; `given` holds the fraction digits that still apply to the result.
  @type digits :: {:fraction, {integer(), integer()}, given()} | {:significant, pair(), given()}

  @type t :: {digits(), number() | Decimal.t(), Decimal.rounding()}

  # The fraction digits once the currency's own fill the ones the caller did
  # not give. With none given they set both, as `:fractional_digits`; with
  # only a maximum the currency's minimum is capped at it, and with only a
  # minimum the currency's maximum is raised to it (ECMA-402: mnfd =
  # min(mnfdDefault, mxfd), mxfd = max(mxfdDefault, mnfd)), so
  # `max_fractional_digits: 0` writes "$1,235", not "$1,235.00".
  @spec currency_fraction(given(), non_neg_integer() | nil) :: given()
  def currency_fraction(given, nil) do
    given
  end

  def currency_fraction({nil, nil, nil}, digits) do
    {nil, nil, digits}
  end

  def currency_fraction({nil, maximum, nil}, digits) do
    {min(digits, maximum), maximum, nil}
  end

  def currency_fraction({minimum, nil, nil}, digits) do
    {minimum, max(digits, minimum), nil}
  end

  def currency_fraction(given, _digits) do
    given
  end

  # What rounds `number`: its digits, its increment (zero for none) and the
  # rounding mode. `options` holds the rounding options, `pattern` is the
  # format pattern's `{significant, fraction, increment}` and `terms` the
  # currency's. `number` is the value as it is written, after a percent
  # pattern's multiplier, and is read only for `:more_precision` and
  # `:less_precision`.
  @spec parameters(
          map(),
          {pair(), pair(), number()},
          {non_neg_integer(), pos_integer()} | nil,
          term()
        ) :: t()
  def parameters(options, {significant, fraction, increment}, terms, number) do
    {
      digits(options, significant, fraction, number),
      increment(options.round_nearest, terms, increment),
      mode(options.rounding_mode)
    }
  end

  # The digits that apply. By default a significant-digit bound the caller
  # gives causes the fraction digits to be ignored (ECMA-402's
  # `SetNumberFormatDigitOptions`); a pattern's own ("@@#") round too, but the
  # caller's fraction digits still apply to the result. A bound a rounding
  # priority chooses applies as one the caller gives, to a mantissa as well.
  @spec digits(map(), pair(), pair(), term()) :: digits()
  def digits(%{rounding_priority: priority} = options, significant, fraction, number)
      when priority in [:more_precision, :less_precision] do
    given = given_fraction(options)
    bounds = given_significant(options, significant)
    mode = mode(options.rounding_mode)

    case priority_digits(priority, bounds, given, fraction, number, mode) do
      {:significant, minimum, maximum} -> {:significant, {minimum, maximum}, {nil, nil, nil}}
      {:fraction, minimum, maximum} -> {:fraction, {minimum, maximum}, {minimum, maximum, nil}}
    end
  end

  def digits(
        %{min_significant_digits: nil, max_significant_digits: nil} = options,
        {0, 0},
        fraction,
        _number
      ) do
    given = given_fraction(options)
    {:fraction, fraction_pair(given, fraction), given}
  end

  def digits(
        %{min_significant_digits: nil, max_significant_digits: nil} = options,
        significant,
        _fraction,
        _number
      ) do
    {:significant, significant, given_fraction(options)}
  end

  def digits(options, _significant, _fraction, _number) do
    minimum = options.min_significant_digits || @minimum_significant
    maximum = options.max_significant_digits || @maximum_significant
    {:significant, {minimum, maximum}, {nil, nil, nil}}
  end

  defp given_fraction(options) do
    {options.min_fractional_digits, options.max_fractional_digits, options.fractional_digits}
  end

  # The significant digits given: the caller's, or else the pattern's.
  defp given_significant(%{min_significant_digits: nil, max_significant_digits: nil}, {0, 0}) do
    {nil, nil}
  end

  defp given_significant(
         %{min_significant_digits: nil, max_significant_digits: nil},
         significant
       ) do
    significant
  end

  defp given_significant(options, _significant) do
    {options.min_significant_digits, options.max_significant_digits}
  end

  # ECMA-402 raises a defaulted maximum to the minimum given and caps a
  # defaulted minimum at the maximum given (`mxfd` defaults to
  # max(mxfdDefault, mnfd), `mnfd` to min(mnfdDefault, mxfd)): a percent at
  # `min_fractional_digits: 1` keeps that digit, and a currency at
  # `max_fractional_digits: 0` writes "$1", not "$1.00".
  defp fraction_pair({nil, nil, nil}, defaults) do
    defaults
  end

  defp fraction_pair({nil, nil, both}, _defaults) do
    {both, both}
  end

  defp fraction_pair({minimum, maximum, both}, {default_minimum, default_maximum}) do
    maximum = maximum || both || max(default_maximum, minimum || 0)
    {minimum || both || min(default_minimum, maximum), maximum}
  end

  # The increment the caller gives, or else the currency's, or else the
  # pattern's ("#,##0.05"). A currency's increment of one rounds to its last
  # digit, which the fraction digits already do; a larger one is in units of
  # that digit.
  defp increment(nil, nil, increment) do
    increment
  end

  defp increment(nil, {_digits, 1}, _increment) do
    0
  end

  defp increment(nil, {digits, units}, _increment) do
    Decimal.new(1, units, -digits)
  end

  defp increment(increment, _terms, _pattern_increment) do
    increment
  end

  # TR35 rounds half-even unless another rounding mode is asked for.
  defp mode(nil) do
    :half_even
  end

  defp mode(mode) do
    mode
  end

  # The bounds `:more_precision` or `:less_precision` choose for `number`:
  # `{:significant, minimum, maximum}` or `{:fraction, minimum, maximum}`.
  # `significant` is the `{minimum, maximum}` significant digits given,
  # `fraction` the `{minimum, maximum, both}` fraction digits given (`both`
  # being `:fractional_digits`), each `nil` when not given, and `defaults`
  # the pattern's `{minimum, maximum}` fraction digits.
  def priority_digits(priority, significant, fraction, defaults, number, mode) do
    {min_significant, max_significant} = significant
    min_sd = min_significant || @minimum_significant
    max_sd = max_significant || @maximum_significant
    {min_fd, max_fd} = fraction_pair(fraction, defaults)
    significant_magnitude = significant_rounding_magnitude(number, max_sd, mode)

    if significant_wins?(priority, significant_magnitude, -max_fd) do
      {:significant, min_sd, max_sd}
    else
      {:fraction, min_fd, max_fd}
    end
  end

  defp significant_wins?(:more_precision, significant_magnitude, fraction_magnitude) do
    significant_magnitude <= fraction_magnitude
  end

  defp significant_wins?(:less_precision, significant_magnitude, fraction_magnitude) do
    significant_magnitude > fraction_magnitude
  end

  # ECMA-402's `RoundingMagnitude` of `ToRawPrecision`: the place of the last
  # significant digit kept, taken from the value once rounded, so 999.5 at
  # three significant digits (1000) rounds at the tens.
  defp significant_rounding_magnitude(number, max_sd, rounding_mode) do
    rounded = Math.round_significant(number, max_sd, rounding_mode)
    magnitude(rounded) - (max_sd - 1)
  end

  # The exponent of the most significant digit: floor(log10(|x|)),
  # with 0 for zero and non-finite values (rounding does not apply
  # to them).
  def magnitude(%Decimal{coef: coef}) when coef in [:NaN, :inf] do
    0
  end

  def magnitude(%Decimal{coef: 0}) do
    0
  end

  def magnitude(%Decimal{coef: coef, exp: exp}) when is_integer(coef) do
    Localize.Utils.Decimal.coefficient_digits(coef) + exp - 1
  end

  def magnitude(number) when is_integer(number) do
    Localize.Utils.Decimal.coefficient_digits(abs(number)) - 1
  end

  # `:math.log10/1` rounds a float just below a power of ten up to it, so the
  # place of the first digit is read from the float's shortest digits.
  def magnitude(number) when is_float(number) do
    {_digits, place, _sign} = Digits.to_digits(number)
    place - 1
  end

  # The `{minimum, maximum}` fraction digits to write for `value`, once it is
  # rounded to its significant digits and increment. A `nil` maximum writes
  # every digit left.
  #
  # `mantissa?` is true for the mantissa of scientific notation. TR35: "#E0
  # means infinite precision", so a pattern's own maximum is not applied to
  # it, only one the caller gave; its significant digits have rounded it
  # already.
  @spec fraction_bounds(digits(), number() | Decimal.t(), number() | Decimal.t(), boolean()) ::
          {integer(), integer() | nil}
  def fraction_bounds({_kind, _bounds, given} = digits, value, increment, true) do
    {minimum, _maximum} = fraction_bounds(digits, value, increment, false)
    {_minimum, maximum, both} = given
    {minimum, maximum || both}
  end

  def fraction_bounds({:fraction, bounds, _given}, _value, _increment, false) do
    bounds
  end

  def fraction_bounds({:significant, significant, given}, value, increment, false) do
    fraction_pair(given, significant_places(significant, magnitude(value), increment))
  end

  # The fraction digits that hold a value's significant digits, by the place
  # of its first digit: TR35 uses "however many integer and fraction digits
  # are required". Two significant digits of 0.05 are 0.050, three decimal
  # places, and of 1200 none. The value is a multiple of its increment, so
  # the places the increment has are kept too.
  defp significant_places({minimum, maximum}, magnitude, increment) do
    maximum = max(maximum - 1 - magnitude, increment_places(increment))
    {places(minimum - 1 - magnitude), places(maximum)}
  end

  defp places(places) do
    places
    |> max(0)
    |> min(@maximum_places)
  end

  defp increment_places(%Decimal{exp: exp}) do
    -exp
  end

  defp increment_places(increment) when is_integer(increment) do
    0
  end

  defp increment_places(increment) when is_float(increment) do
    increment_places(Decimal.from_float(increment))
  end

  # The digits are rounded as a magnitude, so `:floor` and `:ceiling`, which
  # round toward an infinity, swap for a negative number: -1.25 floored to
  # one place is -1.3, the magnitude rounded up.
  @spec magnitude_mode(Decimal.rounding(), boolean()) :: Decimal.rounding()
  def magnitude_mode(:floor, true) do
    :ceiling
  end

  def magnitude_mode(:ceiling, true) do
    :floor
  end

  def magnitude_mode(mode, _negative?) do
    mode
  end
end
