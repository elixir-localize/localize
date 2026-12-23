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
  def fraction_bounds(digits, value, increment, false) do
    places_written(digits, value, increment)
  end

  def fraction_bounds({_kind, _bounds, given} = digits, value, increment, true) do
    {minimum, _maximum} = places_written(digits, value, increment)
    {_minimum, maximum, both} = given
    {minimum, maximum || both}
  end

  defp places_written({:fraction, bounds, _given}, _value, _increment) do
    bounds
  end

  defp places_written({:significant, significant, given}, value, increment) do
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

  defp increment_places(0) do
    0
  end

  defp increment_places(%Decimal{exp: exp}) do
    -exp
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

  # The rounding of the magnitude of `number`: its increment exact, and its
  # mode for a magnitude. The steps after this take it, never the resolved one.
  def magnitude_rounding({digits, increment, mode}, number) do
    {digits, exact_increment(increment), magnitude_mode(mode, negative?(number))}
  end

  # Zero, for none, or a positive `Decimal`. A pattern's increment is a float,
  # 0.0 for "#,##0.00", and is read as its shortest decimal.
  defp exact_increment(increment) when increment == 0 do
    0
  end

  defp exact_increment(%Decimal{coef: 0}) do
    0
  end

  defp exact_increment(increment) do
    %{to_decimal(increment) | sign: 1}
  end

  defp negative?(%Decimal{sign: sign}) do
    sign < 0
  end

  defp negative?(number) do
    number < 0
  end

  # The digits a pattern with no exponent writes for a finite number:
  # `{1, integer, fraction, 1, ~c"0"}`, the integer and the fraction as
  # characters. The magnitude, times the pattern's `multiplier`, is rounded to
  # its significant digits, then to its increment, then to its fraction digits.
  # `integer_digits` is the `{minimum, maximum}` integer digits, a maximum of
  # zero being none. A float is read as its shortest decimal: 9.995 times 100
  # as a float is 999.4999999999999, which would write "999%", not "1,000%".
  def written(number, multiplier, rounding, strip_if_integer?, integer_digits) do
    number = exact(number)
    rounding = magnitude_rounding(rounding, number)

    value =
      number
      |> scaled_magnitude(multiplier)
      |> rounded(rounding)

    digit_tuple({value, 0}, rounding, false, strip_if_integer?, integer_digits)
  end

  defp exact(number) when is_float(number) do
    Decimal.from_float(number)
  end

  defp exact(number) do
    number
  end

  # The magnitude of a finite number times `multiplier`: an integer, or a
  # `Decimal`, which a float is read as.
  def scaled_magnitude(number, multiplier) when is_integer(number) do
    abs(number) * multiplier
  end

  def scaled_magnitude(number, multiplier) do
    magnitude = %{to_decimal(number) | sign: 1}
    multiply(magnitude, multiplier)
  end

  # `Decimal.mult/2` rounds to the context's 34 digits, so a `Decimal` with
  # more is multiplied on the struct, exactly. NaN and infinity stay as they
  # are.
  def multiply(number, 1) do
    number
  end

  def multiply(%Decimal{coef: coef} = number, multiplier) when is_integer(coef) do
    %{number | coef: coef * multiplier}
  end

  def multiply(%Decimal{} = number, _multiplier) do
    number
  end

  def multiply(number, multiplier) when is_integer(number) do
    number * multiplier
  end

  def multiply(number, multiplier) do
    %Decimal{coef: coef} = decimal = Decimal.from_float(number)
    %{decimal | coef: coef * multiplier}
  end

  def to_decimal(%Decimal{} = number) do
    number
  end

  def to_decimal(number) when is_integer(number) and number < 0 do
    Decimal.new(-1, -number, 0)
  end

  def to_decimal(number) when is_integer(number) do
    Decimal.new(1, number, 0)
  end

  def to_decimal(number) do
    Decimal.from_float(number)
  end

  # `value` rounded to its significant digits and then to its increment, each
  # exactly, as `Localize.Currency.round/3` rounds.
  def rounded(value, {digits, increment, mode}) do
    value
    |> round_to_significant(digits, mode)
    |> round_to_increment(increment, mode)
  end

  defp round_to_significant(value, {:significant, {_minimum, maximum}, _given}, mode) do
    Math.round_significant(value, maximum, mode)
  end

  defp round_to_significant(value, _digits, _mode) do
    value
  end

  defp round_to_increment(value, 0, _mode) do
    value
  end

  defp round_to_increment(value, increment, mode) do
    value
    |> to_decimal()
    |> Localize.Utils.Decimal.round_to_increment(increment, mode)
  end

  # The digits of a `value` already rounded to its significant digits and its
  # increment, rounded to its fraction digits, with its exponent's.
  def digit_tuple(
        {value, exponent},
        {digits, increment, mode},
        mantissa?,
        strip_if_integer?,
        {integer_minimum, integer_maximum}
      ) do
    {minimum, maximum} = fraction_bounds(digits, value, increment, mantissa?)

    {Math.fraction_digits(value, maximum, minimum, mode, strip_if_integer?), exponent}
    |> Digits.output_tuple()
    |> Digits.pad_integer(integer_minimum)
    |> Digits.truncate_integer(integer_maximum)
  end

  # True when every digit written is zero, whatever the exponent.
  def zero?({_sign, integer, fraction, _exponent_sign, _exponent}) do
    zeros?(integer) and zeros?(fraction)
  end

  defp zeros?([]) do
    true
  end

  defp zeros?([?0 | digits]) do
    zeros?(digits)
  end

  defp zeros?(_digits) do
    false
  end

  # The sign ECMA-402's `signDisplay` shows. `:auto` signs a negative number
  # that rounds to zero ("-0"); `:negative` and `:except_zero` do not.
  def sign_pattern(:never, _negative?, _zero?) do
    :positive
  end

  def sign_pattern(:always, true, _zero?) do
    :negative
  end

  def sign_pattern(:always, false, _zero?) do
    :positive_plus
  end

  def sign_pattern(:except_zero, _negative?, true) do
    :positive
  end

  def sign_pattern(:except_zero, true, false) do
    :negative
  end

  def sign_pattern(:except_zero, false, false) do
    :positive_plus
  end

  def sign_pattern(:negative, _negative?, true) do
    :positive
  end

  def sign_pattern(:negative, true, false) do
    :negative
  end

  def sign_pattern(:negative, false, false) do
    :positive
  end

  def sign_pattern(auto, true, _zero?) when auto in [nil, :auto] do
    :negative
  end

  def sign_pattern(auto, false, _zero?) when auto in [nil, :auto] do
    :positive
  end
end
