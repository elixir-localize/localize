defmodule Localize.Number.Format.Rounding do
  @moduledoc false

  # How a number is rounded, resolved from a currency's rounding terms, the
  # caller's options and the format pattern.
  #
  # `Localize.Number.Format.Options` fills the fraction bounds a currency
  # implies with `currency_fraction/2`; the decimal formatter resolves the
  # rest once for each number with `parameters/4`, rounds to the significant
  # digits and the increment, and then reads how many fraction digits to
  # write with `fraction_bounds/3`. Everything here is a function of its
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

  # What a number whose significant digits would need more fraction digits
  # than are written is expected to be.
  @unwritable_expected "a number whose significant digits need at most #{@maximum_places} fraction digits"

  # ECMA-402's default fraction digits for compact notation, whose patterns
  # declare none of their own.
  @compact_fraction {0, 3}

  # ECMA-402's default `{minimum, maximum}` fraction digits, which a rounding
  # priority compares for "#E0", a pattern that declares no precision.
  @scientific_fraction {0, 3}

  # The largest adjusted exponent of Decimal's default decimal128 context.
  # Every Decimal operation overflows a larger value to ±Infinity.
  @decimal_emax 6_144

  # A `Decimal` with an exponent above this always has the places its
  # significant digits need, of which there are at most 21.
  @deep_exponent -6_150

  # The values the rounding options take.
  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]
  @sign_displays [:auto, :always, :except_zero, :negative, :never]
  @rounding_priorities [:auto, :more_precision, :less_precision]
  @trailing_zero_displays [:auto, :strip_if_integer]

  # The exponents a `Decimal` increment may have: those of a decimal128.
  @minimum_increment_exponent -6_176
  @maximum_increment_exponent 6_144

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
  # The rounding options a caller gives, validated, with the fraction digits a
  # currency's own fill: `{:ok, fields}` for the options to hold, or
  # `{:error, {option, value}}` for the first option that is not valid.
  # `given` holds each of `@validated_options`, `nil` when not given, as
  # `Localize.Number.Format.Options` reads them, with a float increment read
  # as its shortest decimal. `default` is the currency's digits for a currency
  # format, or `nil`.
  @doc false
  def validated_options(
        %{
          rounding_mode: mode,
          min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          minimum_integer_digits: min_int,
          maximum_integer_digits: max_int,
          sign_display: sign_display,
          trailing_zero_display: trailing,
          rounding_priority: priority,
          fractional_digits: both_fd,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd,
          round_nearest: nearest
        },
        default
      ) do
    with :ok <- valid(:rounding_mode, mode, is_nil(mode) or mode in @rounding_modes),
         :ok <- valid(:min_significant_digits, min_sd, in_range?(min_sd, 1, 21)),
         :ok <- valid(:max_significant_digits, max_sd, in_range?(max_sd, 1, 21)),
         :ok <- valid(:significant_order, {min_sd, max_sd}, in_order?(min_sd, max_sd)),
         :ok <- valid(:minimum_integer_digits, min_int, in_range?(min_int, 1, 21)),
         :ok <-
           valid(
             :sign_display,
             sign_display,
             is_nil(sign_display) or sign_display in @sign_displays
           ),
         :ok <-
           valid(
             :trailing_zero_display,
             trailing,
             is_nil(trailing) or trailing in @trailing_zero_displays
           ),
         :ok <-
           valid(
             :rounding_priority,
             priority,
             is_nil(priority) or priority in @rounding_priorities
           ),
         :ok <- valid(:fractional_digits, both_fd, in_range?(both_fd, 0, @maximum_places)),
         :ok <- valid(:min_fractional_digits, min_fd, in_range?(min_fd, 0, @maximum_places)),
         :ok <- valid(:max_fractional_digits, max_fd, in_range?(max_fd, 0, @maximum_places)),
         :ok <- valid(:maximum_integer_digits, max_int, digit_count?(max_int)),
         :ok <-
           valid(
             :fraction_order,
             {given_or(min_fd, both_fd), given_or(max_fd, both_fd)},
             fraction_order?({min_sd, max_sd, priority}, {min_fd, max_fd, both_fd})
           ),
         :ok <- valid(:round_nearest, nearest, valid_increment?(nearest)) do
      {minimum, maximum, both} = currency_fraction({min_fd, max_fd, both_fd}, default)

      {:ok,
       %{
         rounding_mode: default_mode(mode),
         min_significant_digits: min_sd,
         max_significant_digits: max_sd,
         minimum_integer_digits: min_int,
         maximum_integer_digits: max_int,
         sign_display: sign_display,
         trailing_zero_display: trailing,
         rounding_priority: priority,
         fractional_digits: both,
         min_fractional_digits: minimum,
         max_fractional_digits: maximum,
         round_nearest: nearest
       }}
    end
  end

  defp valid(_option, _value, true) do
    :ok
  end

  defp valid(option, value, false) do
    {:error, {option, value}}
  end

  # `nil`, or an integer from `low` to `high`.
  defp in_range?(value, low, high) do
    is_nil(value) or (is_integer(value) and low <= value and value <= high)
  end

  defp digit_count?(value) do
    is_nil(value) or (is_integer(value) and value >= 0)
  end

  # A minimum above the maximum has no digits to write.
  defp in_order?(minimum, maximum) do
    is_nil(minimum) or is_nil(maximum) or minimum <= maximum
  end

  # `:fractional_digits` is the fraction bound that is not given itself. As
  # ECMA-402 does, bounds that significant digits cause to be ignored are not
  # compared.
  defp fraction_order?({min_sd, max_sd, priority}, {min_fd, max_fd, both_fd}) do
    significant_ignores_fraction?(min_sd, max_sd, priority) or
      in_order?(given_or(min_fd, both_fd), given_or(max_fd, both_fd))
  end

  defp significant_ignores_fraction?(min_sd, max_sd, priority) do
    priority in [nil, :auto] and not (is_nil(min_sd) and is_nil(max_sd))
  end

  defp given_or(nil, both) do
    both
  end

  defp given_or(value, _both) do
    value
  end

  defp default_mode(nil) do
    :half_even
  end

  defp default_mode(mode) do
    mode
  end

  # `:round_nearest` is an integer or a `Decimal`, not negative; `nil` means
  # "not set". Zero is no increment, which is how a currency's own is turned
  # off. A `Decimal` is well formed and its exponent is one
  # `Localize.Currency.round/3` takes, so that no power of ten the size of a
  # larger one is built.
  defp valid_increment?(nil) do
    true
  end

  defp valid_increment?(increment) when is_integer(increment) do
    increment >= 0
  end

  defp valid_increment?(%Decimal{sign: sign, coef: 0, exp: exp}) do
    (sign == 1 or sign == -1) and is_integer(exp)
  end

  defp valid_increment?(%Decimal{sign: 1, coef: coef, exp: exp}) do
    is_integer(coef) and coef > 0 and is_integer(exp) and @minimum_increment_exponent <= exp and
      exp <= @maximum_increment_exponent
  end

  defp valid_increment?(_increment) do
    false
  end

  @doc false
  def rounding_modes do
    @rounding_modes
  end

  @doc false
  def sign_displays do
    @sign_displays
  end

  # The number a format writes and the digits written for it: the number as
  # a `Decimal` or an integer, a float read as its shortest decimal, and the
  # `{sign, integer, fraction, exponent_sign, exponent}` digit tuple, `nil`
  # for NaN, an infinity or a string, which are written as they are. `meta`
  # is the format pattern's metadata and `options` the validated options.
  # This is every step from the options and the pattern to the digits, so the
  # formatter's calls are this one. A number whose significant digits need
  # more places than are written is `{:unwritable, number}`, which the
  # formatter returns as the error `unwritable/1` builds.
  @doc false
  def digit_tuple(number, _meta, _options) when is_binary(number) do
    {:ok, number, nil}
  end

  def digit_tuple(number, meta, options) do
    number
    |> exact()
    |> within_decimal_range()
    |> finite_digits(meta, options)
  end

  defp finite_digits(%Decimal{coef: coef} = number, _meta, _options)
       when coef in [:NaN, :inf] do
    {:ok, number, nil}
  end

  defp finite_digits(number, meta, options) do
    rounding = resolved(meta, number, options)

    with {:ok, number} <- writable(number, meta, rounding) do
      {:ok, number, written_digits(number, meta, rounding, options)}
    end
  end

  # What rounds `number`, from the currency, the options and the pattern, and
  # for a pattern with an exponent the layout of its mantissa with the
  # exponent a rounding priority chose the digits for, or `nil`. A priority
  # otherwise compares the digits of the number after a percent pattern's
  # multiplier.
  defp resolved(meta, number, options) do
    %{significant_digits: significant} = meta
    increment = exact_step(meta.round_nearest)
    pattern = {{significant.min, significant.max}, pattern_fraction(meta), increment}
    terms = currency_terms(options.currency, options.currency_digits)
    options = %{options | round_nearest: exact_step(options.round_nearest)}
    prioritised_rounding(number, meta, options, pattern, terms)
  end

  # An increment as the value it is: a zero `Decimal` is no increment, and
  # any other is the `Decimal` its sign, coefficient and exponent make.
  defp exact_step(%Decimal{coef: 0}) do
    0
  end

  defp exact_step(%Decimal{sign: sign, coef: coef, exp: exp}) do
    Decimal.new(sign, coef, exp)
  end

  defp exact_step(increment) do
    increment
  end

  defp prioritised_rounding(number, %{exponent_digits: 0} = meta, options, pattern, terms) do
    {parameters(options, pattern, terms, multiply(number, meta.multiplier)), nil}
  end

  defp prioritised_rounding(
         number,
         meta,
         %{rounding_priority: priority} = options,
         pattern,
         terms
       )
       when priority in [:more_precision, :less_precision] do
    layout = mantissa_layout(meta, options)

    {rounding, exponent} =
      prioritised_scientific(options, pattern, terms, number, meta.multiplier, layout)

    {rounding, {layout, exponent}}
  end

  defp prioritised_rounding(number, meta, options, pattern, terms) do
    layout = mantissa_layout(meta, options)
    {parameters(options, pattern, terms, number), {layout, nil}}
  end

  # The mantissa's precision, its integer digits, what its exponent is a
  # multiple of and the digits its integer is padded to. TR35: "the maximum
  # number of integer digits, if present, specifies the exponent grouping",
  # and then "the minimum number of integer digits is fixed at one". ECMA-402's
  # `minimumIntegerDigits` pads a mantissa and does not move its exponent.
  defp mantissa_layout(%{integer_digits: integer_digits} = meta, options) do
    maximum = integer_maximum(options.maximum_integer_digits, integer_digits.max)
    minimum = min(integer_digits.min, maximum)
    padding = options.minimum_integer_digits

    if maximum > minimum do
      {meta.scientific_rounding, 1, maximum, padding || min(minimum, 1)}
    else
      {meta.scientific_rounding, max(minimum, 1), 0, padding || minimum}
    end
  end

  # A maximum of zero is none.
  defp integer_maximum(maximum, pattern_maximum) when maximum in [nil, 0] do
    pattern_maximum
  end

  defp integer_maximum(maximum, _pattern_maximum) do
    maximum
  end

  # The pattern's own fraction digits. "#E0" declares none because it sets no
  # precision (TR35: "infinite precision"), so a rounding priority compares
  # ECMA-402's default for it.
  defp pattern_fraction(%{
         exponent_digits: digits,
         scientific_rounding: 0,
         fractional_digits: %{min: 0, max: 0}
       })
       when digits > 0 do
    @scientific_fraction
  end

  defp pattern_fraction(%{fractional_digits: %{min: minimum, max: maximum}}) do
    {minimum, maximum}
  end

  # The terms `Localize.Currency.round/3` rounds with, so a rounded amount
  # formats as it was rounded. The options were validated with them, so a
  # currency's terms are valid; `nil` is no currency.
  @doc false
  def currency_terms(%Localize.Currency{} = currency, currency_digits) do
    case Localize.Currency.rounding_terms(currency, currency_digits: currency_digits) do
      {:ok, terms} -> terms
      {:error, _exception} -> nil
    end
  end

  def currency_terms(_currency, _currency_digits) do
    nil
  end

  # A Decimal whose adjusted exponent is beyond the default context's emax
  # overflows to ±Infinity in the first Decimal operation the pipeline
  # applies, so it is formatted as the infinity it becomes.
  @doc false
  def within_decimal_range(%Decimal{sign: sign, coef: coef, exp: exp} = number)
      when is_integer(coef) and coef > 0 do
    if Localize.Utils.Decimal.coefficient_digits(coef) + exp - 1 > @decimal_emax do
      Decimal.new(sign, :inf, 0)
    else
      number
    end
  end

  def within_decimal_range(number) do
    number
  end

  # A `Decimal` with an exponent below decimal128's can ask for more zeros
  # than are written. Significant digits past the last place written are an
  # error, as the amount `Localize.Currency.round/3` refuses is. Any other
  # rounding stops at a place that is written, and rounds a value below it
  # without building a power of ten the size of its exponent.
  defp writable(%Decimal{coef: coef, exp: exp} = number, meta, {rounding, _mantissa})
       when is_integer(coef) and coef > 0 and exp < @deep_exponent do
    deep_writable(magnitude_rounding(rounding, number), meta.exponent_digits, number, meta)
  end

  defp writable(number, _meta, _rounding) do
    {:ok, number}
  end

  defp deep_writable({{:significant, bounds, _given}, 0, _mode}, 0, number, meta) do
    significant_writable(number, bounds, meta)
  end

  defp deep_writable(_rounding, _exponent_digits, number, _meta) do
    {:ok, number}
  end

  defp significant_writable(number, bounds, meta) do
    if places_needed(bounds, multiply(number, meta.multiplier)) > @maximum_places do
      {:unwritable, number}
    else
      {:ok, number}
    end
  end

  # Whether the digits compact notation writes a mantissa with fit the
  # places that are written. Its default, two significant digits written as
  # fraction digits, and significant digits the caller gives can ask for more
  # places than that, which is the error any other format returns.
  @doc false
  @spec places_writable(digits(), Decimal.t(), term()) :: :ok | {:error, Exception.t()}
  def places_writable(digits, mantissa, number) do
    if places_asked(digits, mantissa) > @maximum_places do
      {:error, unwritable(number)}
    else
      :ok
    end
  end

  defp places_asked({:fraction, {_minimum, maximum}, _given}, _mantissa) do
    maximum
  end

  defp places_asked({:significant, bounds, _given}, %Decimal{coef: coef} = mantissa)
       when is_integer(coef) and coef > 0 do
    places_needed(bounds, mantissa)
  end

  defp places_asked(_digits, _mantissa) do
    0
  end

  # The error for a number whose significant digits need more places than
  # are written.
  @doc false
  @spec unwritable(term()) :: Exception.t()
  def unwritable(number) do
    Localize.InvalidValueError.exception(
      value: number,
      expected: @unwritable_expected,
      context: "Localize.Number.to_string/2"
    )
  end

  # The digits written for a finite number, as its magnitude rounds.
  defp written_digits(number, %{exponent_digits: 0} = meta, {rounding, nil}, options) do
    written(
      number,
      meta.multiplier,
      rounding,
      strip?(options.trailing_zero_display),
      integer_pair(meta.integer_digits, options)
    )
  end

  defp written_digits(number, meta, {rounding, {layout, exponent}}, options) do
    written_scientific(
      number,
      meta.multiplier,
      rounding,
      exponent,
      strip?(options.trailing_zero_display),
      layout
    )
  end

  defp strip?(trailing_zeros) do
    trailing_zeros == :strip_if_integer
  end

  # The `{minimum, maximum}` integer digits: the caller's, or else the
  # pattern's. A maximum of zero is none, and any other holds the minimum
  # below it.
  defp integer_pair(%{min: pattern_minimum, max: pattern_maximum}, options) do
    minimum = options.minimum_integer_digits || pattern_minimum
    maximum = options.maximum_integer_digits || pattern_maximum
    bounded_pair(minimum, maximum)
  end

  defp bounded_pair(minimum, 0) do
    {minimum, 0}
  end

  defp bounded_pair(minimum, maximum) do
    {min(minimum, maximum), maximum}
  end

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
  # three significant digits (1000) rounds at the tens. A float is read as its
  # shortest decimal, as `written/5` reads it, so a float too small for float
  # arithmetic to round keeps its place.
  defp significant_rounding_magnitude(number, max_sd, rounding_mode) do
    rounded =
      number
      |> exact()
      |> Math.round_significant(max_sd, rounding_mode)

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
  # rounded to its significant digits and increment.
  @spec fraction_bounds(digits(), number() | Decimal.t(), number() | Decimal.t()) ::
          {integer(), integer()}
  def fraction_bounds({:fraction, bounds, _given}, _value, _increment) do
    bounds
  end

  def fraction_bounds({:significant, significant, given}, value, increment) do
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

    digit_tuple(value, rounding, strip_if_integer?, integer_digits)
  end

  # The digits a pattern with an exponent writes for a finite number, with the
  # exponent. The magnitude, times the pattern's `multiplier`, is rounded to
  # its increment, and then once, as a mantissa, at the coarsest of the places
  # its digits ask for. Rounding can carry into a new digit, 9.9995 to 10.00,
  # which is 1.000 at the next exponent. Every digit left is written: TR35's
  # "#E0 means infinite precision".
  #
  # `layout` is the `{precision, leading, grouping, padding}` of the mantissa:
  # the significant digits the pattern rounds to, zero for "#E0"; its integer
  # digits, at least one; what the exponent is a multiple of instead, zero for
  # none; and the digits its integer is padded to. `exponent` is the one a
  # rounding priority chose the digits for, or `nil` to take the rounded
  # value's own.
  def written_scientific(number, multiplier, rounding, exponent, strip_if_integer?, layout) do
    {digits, _increment, mode} = rounding
    {_precision, _leading, _grouping, padding} = layout
    {mantissa, exponent} = rounded_mantissa(number, multiplier, rounding, exponent, layout)
    {minimum, _maximum} = fraction_bounds(digits, mantissa, 0)

    output({mantissa, exponent}, {minimum, nil}, mode, strip_if_integer?, {padding, 0})
  end

  # The digits, the increment and the mode of a number in scientific notation
  # under a rounding priority, and its exponent. The priority compares the
  # digits of the mantissa at the exponent that is written: 999 rounded up is
  # 1E3, so the digits compared are those of 0.999, as ECMA-402's
  # `FormatNumericToString` is given it after `ComputeExponent`.
  def prioritised_scientific(options, pattern, terms, number, multiplier, layout) do
    value =
      number
      |> multiply(multiplier)
      |> to_decimal()

    exponent = exponent(value, layout)
    rounding = parameters(options, pattern, terms, shift(value, -exponent))
    {_mantissa, carried} = rounded_mantissa(number, multiplier, rounding, nil, layout)

    if carried == exponent do
      {rounding, exponent}
    else
      {parameters(options, pattern, terms, shift(value, -carried)), carried}
    end
  end

  defp rounded_mantissa(number, multiplier, rounding, exponent, layout) do
    rounding = magnitude_rounding(rounding, number)

    rounded =
      number
      |> scaled_magnitude(multiplier)
      |> to_decimal()
      |> round_mantissa(rounding, exponent, layout)

    exponent = exponent || exponent(rounded, layout)

    mantissa =
      rounded
      |> shift(-exponent)
      |> Localize.Utils.Decimal.reduce()

    {mantissa, exponent}
  end

  defp round_mantissa(value, {digits, 0, mode}, exponent, layout) do
    round_at_mantissa(value, significant_limit(digits), {digits, mode}, exponent, layout)
  end

  # The value is rounded to its significant digits and then to its increment,
  # as `rounded/2` does, and its mantissa keeps the pattern's precision.
  defp round_mantissa(value, {digits, _increment, mode} = rounding, exponent, layout) do
    value
    |> rounded(rounding)
    |> round_at_mantissa(nil, {digits, mode}, exponent, layout)
  end

  # Rounds once, at the coarsest of the last significant digit, the last digit
  # of the pattern's precision and the last of the caller's fraction digits of
  # the mantissa.
  defp round_at_mantissa(value, significant, {digits, mode}, exponent, layout) do
    exponent = exponent || exponent(value, layout)
    magnitude = magnitude(value)
    precision = mantissa_precision(digits, magnitude - exponent, layout)

    places =
      coarser(
        limit_places(coarser(significant, precision), -1 - magnitude),
        limit_places(given_maximum(digits), -exponent)
      )

    round_at(value, places, mode)
  end

  # `nil` is no limit, and a place at or after the last digit rounds nothing.
  defp round_at(value, nil, _mode) do
    value
  end

  defp round_at(%Decimal{exp: exp} = value, places, _mode) when places >= -exp do
    value
  end

  defp round_at(value, places, mode) do
    Localize.Utils.Decimal.round(value, places, mode)
  end

  defp limit_places(nil, _offset) do
    nil
  end

  defp limit_places(limit, offset) do
    limit + offset
  end

  defp coarser(nil, other) do
    other
  end

  defp coarser(limit, nil) do
    limit
  end

  defp coarser(limit, other) do
    min(limit, other)
  end

  defp significant_limit({:significant, {_minimum, maximum}, _given}) do
    maximum
  end

  defp significant_limit(_digits) do
    nil
  end

  # The fraction digits the caller gives as a maximum, `nil` for none.
  defp given_maximum({_kind, _bounds, {_minimum, maximum, both}}) do
    maximum || both
  end

  # The significant digits the pattern's mantissa keeps, `nil` for no limit.
  # The digits a caller gives take its place; a minimum alone raises it, as it
  # raises any default maximum, to hold that many digits after the mantissa's
  # integer, whose first digit is at `first`.
  defp mantissa_precision(_digits, _first, {0, _leading, _grouping, _padding}) do
    nil
  end

  defp mantissa_precision({:fraction, _bounds, {nil, nil, nil}}, _first, layout) do
    {precision, _leading, _grouping, _padding} = layout
    precision
  end

  defp mantissa_precision({:fraction, _bounds, {minimum, nil, nil}}, first, layout) do
    {precision, _leading, _grouping, _padding} = layout
    max(precision, first + 1 + minimum)
  end

  defp mantissa_precision(_digits, _first, _layout) do
    nil
  end

  # A `Decimal` times a power of ten, exactly. NaN and infinity stay as they
  # are, and have the exponent zero.
  defp shift(%Decimal{coef: coef} = value, _places) when coef in [:NaN, :inf] do
    value
  end

  defp shift(%Decimal{exp: exp} = value, places) do
    %{value | exp: exp + places}
  end

  # Zero has no first digit to place, and its exponent is zero.
  defp exponent(%Decimal{coef: coef}, _layout) when coef in [0, :NaN, :inf] do
    0
  end

  defp exponent(value, layout) do
    magnitude = magnitude(value)
    magnitude - mantissa_shift(magnitude, layout)
  end

  # How many digits past the first are before the point. Engineering notation
  # keeps the exponent a multiple of its grouping ("##0.###E0"); otherwise the
  # mantissa has the pattern's integer digits ("00.###E0").
  defp mantissa_shift(_magnitude, {_precision, leading, 0, _padding}) do
    leading - 1
  end

  defp mantissa_shift(magnitude, {_precision, _leading, grouping, _padding}) do
    Integer.mod(magnitude, grouping)
  end

  defp exact(number) when is_float(number) do
    Localize.Utils.Float.to_decimal(number)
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
    %Decimal{coef: coef} = decimal = Localize.Utils.Float.to_decimal(number)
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
    Localize.Utils.Float.to_decimal(number)
  end

  # `value` rounded to its significant digits and then to its increment, each
  # exactly, as `Localize.Currency.round/3` rounds.
  def rounded(value, {digits, increment, mode}) do
    value
    |> round_to_significant(digits, mode)
    |> round_to_increment(increment, mode)
  end

  defp round_to_significant(value, {:significant, {_minimum, maximum}, given} = digits, mode) do
    if fraction_coarser?(given, maximum, value) do
      Math.round(value, given_maximum(digits), mode)
    else
      Math.round_significant(value, maximum, mode)
    end
  end

  defp round_to_significant(value, _digits, _mode) do
    value
  end

  # True when the fraction digits a caller gives with a significant digit
  # pattern stop at a place before its last significant digit. They then do
  # the rounding alone: 1.2451 rounded half up to "@@#" and then to one
  # fraction digit would be 1.3, not 1.2.
  defp fraction_coarser?({_minimum, nil, nil}, _significant, _value) do
    false
  end

  defp fraction_coarser?({_minimum, maximum, both}, significant, value) do
    (maximum || both) < significant - 1 - magnitude(value)
  end

  defp round_to_increment(value, 0, _mode) do
    value
  end

  defp round_to_increment(value, increment, mode) do
    value
    |> to_decimal()
    |> Localize.Utils.Decimal.round_to_increment(increment, mode)
  end

  # `number` rounded to the increment the options or the currency's terms
  # give, before compact notation divides it: 1234 to the nearest 25 is 1225,
  # written "1.2K". With no increment the number is returned as it is.
  @spec nearest(number() | Decimal.t(), map(), {non_neg_integer(), pos_integer()} | nil) ::
          number() | Decimal.t()
  def nearest(number, options, terms) do
    increment = exact_increment(increment(options.round_nearest, terms, 0))
    round_to_increment(number, increment, mode(options.rounding_mode))
  end

  # The mantissa of a `Decimal` in compact notation, rounded once, with the
  # plural patterns of the rule it is written by, `nil` for none, and the
  # digits to write it with, which leave nothing to round.
  #
  # `rules` are CLDR's, `[number, patterns]` in ascending order, and TR35
  # chooses "the pattern element with greatest type less than or equal to N".
  # The rounding can carry into the next rule, 999,999.9 to 1000K, so the rule
  # is chosen again for the rounded number, which CLDR's own test data
  # (`common/testData/decimal`) has as "1M" (user, 2026-10-06,
  # `plans/tr35-audit.md`). Choosing it again unconditionally needs no test of
  # how a rule divides: some locales' patterns are a bare "0" and do not. Where
  # the exponent changes, the digits are chosen for the new mantissa, as
  # ECMA-402's `ComputeExponent` has it. A mantissa that rounds to zero has not
  # carried.
  @spec compact(Decimal.t(), [[term()]], map()) :: {Decimal.t(), map() | nil, digits()}
  def compact(%Decimal{coef: coef} = number, _rules, options) when coef in [0, :NaN, :inf] do
    {number, nil, compact_digits(options, number)}
  end

  def compact(number, rules, options) do
    {exponent, patterns} = compact_rule(rules, magnitude(number), {0, nil})
    mantissa = shift(number, -exponent)
    digits = compact_digits(options, mantissa)

    mantissa
    |> round_to_digits(digits, mode(options.rounding_mode))
    |> carry({exponent, patterns}, digits, mantissa, rules, options)
  end

  defp carry(%Decimal{coef: 0}, {_exponent, patterns}, digits, mantissa, _rules, _options) do
    {mantissa, patterns, digits}
  end

  defp carry(rounded, {exponent, _patterns}, digits, _mantissa, rules, options) do
    case compact_rule(rules, magnitude(rounded) + exponent, {0, nil}) do
      {^exponent, patterns} ->
        {rounded, patterns, digits}

      {carried, patterns} ->
        mantissa =
          rounded
          |> shift(exponent - carried)
          |> Localize.Utils.Decimal.reduce()

        {mantissa, patterns, compact_digits(options, mantissa)}
    end
  end

  # The power of ten a rule divides by, and its patterns, for the last rule at
  # or below the number. A pattern of "0" divides by nothing and is no compact
  # form; otherwise the pattern has `zeros` integer digits.
  defp compact_rule([[number, %{other: [format, zeros]} = patterns] | rules], magnitude, found) do
    rule = magnitude(number)

    cond do
      rule > magnitude -> found
      format == "0" -> compact_rule(rules, magnitude, {0, nil})
      true -> compact_rule(rules, magnitude, {rule - (zeros - 1), patterns})
    end
  end

  defp compact_rule([], _magnitude, found) do
    found
  end

  # ECMA-402's compact rounding applies with no digits given and no rounding
  # priority: to an integer, but to no fewer than two significant digits,
  # "1.2M", "12M", "123M" and "1M", never "1.0M", and 0.00831765 is "0.0083"
  # as CLDR's test data has it. TR35's own examples show it ("1.2 K" for 1200,
  # "12 K" for 12345). Any digits given replace it, as ECMA-402's are, with a
  # fraction bound not given taking the default of no digits to three.
  defp compact_digits(
         %{
           rounding_priority: priority,
           fractional_digits: nil,
           min_fractional_digits: nil,
           max_fractional_digits: nil,
           min_significant_digits: nil,
           max_significant_digits: nil
         },
         mantissa
       )
       when priority not in [:more_precision, :less_precision] do
    {:fraction, {0, two_digit_places(mantissa)}, {nil, nil, nil}}
  end

  defp compact_digits(options, mantissa) do
    digits(options, {0, 0}, @compact_fraction, mantissa)
  end

  defp two_digit_places(%Decimal{coef: 0}) do
    0
  end

  defp two_digit_places(mantissa) do
    max(0, 1 - magnitude(mantissa))
  end

  defp round_to_digits(value, {:significant, {_minimum, maximum}, _given}, mode) do
    Math.round_significant(value, maximum, mode)
  end

  defp round_to_digits(value, {:fraction, {_minimum, maximum}, _given}, mode) do
    round_at(value, maximum, mode)
  end

  # The options that write a number with `digits` whatever its pattern asks
  # for.
  @spec put_digits(map(), digits()) :: map()
  def put_digits(options, {:significant, {minimum, maximum}, _given}) do
    %{
      options
      | rounding_priority: nil,
        min_significant_digits: minimum,
        max_significant_digits: maximum,
        min_fractional_digits: nil,
        max_fractional_digits: nil,
        fractional_digits: nil
    }
  end

  def put_digits(options, {:fraction, {minimum, maximum}, _given}) do
    %{
      options
      | rounding_priority: nil,
        min_significant_digits: nil,
        max_significant_digits: nil,
        min_fractional_digits: minimum,
        max_fractional_digits: maximum,
        fractional_digits: nil
    }
  end

  # The options that write a compact mantissa, already rounded by `digits`,
  # with the fraction digits those digits ask for at the mantissa, so that
  # writing it rounds nothing more.
  @doc false
  @spec put_places(Localize.Number.Format.Options.t(), digits(), Decimal.t()) ::
          Localize.Number.Format.Options.t()
  def put_places(options, digits, mantissa) do
    put_digits(options, {:fraction, compact_places(digits, mantissa), {nil, nil, nil}})
  end

  # The `{minimum, maximum}` fraction digits of a mantissa rounded by
  # `digits`. `compact/3` rounds by the significant digits alone, so the
  # fraction digits given with them are not read.
  @doc false
  @spec compact_places(digits(), Decimal.t()) :: {integer(), integer()}
  def compact_places({:fraction, bounds, _given}, _mantissa) do
    bounds
  end

  def compact_places({:significant, bounds, _given}, mantissa) do
    fraction_bounds({:significant, bounds, {nil, nil, nil}}, mantissa, 0)
  end

  # The fraction digits the significant digits of a finite, nonzero `value`
  # ask for, uncapped. The maximum asks for no more than the value has.
  def places_needed({minimum, maximum}, %Decimal{exp: exp} = value) do
    magnitude = magnitude(value)
    max(minimum - 1 - magnitude, min(maximum - 1 - magnitude, -exp))
  end

  # The most fraction digits any option or value writes.
  def maximum_places do
    @maximum_places
  end

  # The digits of a `value` already rounded to its significant digits and its
  # increment, rounded to its fraction digits.
  def digit_tuple(value, {digits, increment, mode}, strip_if_integer?, integer_digits) do
    bounds = fraction_bounds(digits, value, increment)
    output({value, 0}, bounds, mode, strip_if_integer?, integer_digits)
  end

  # A `nil` maximum writes every digit the value has.
  defp output({value, exponent}, {minimum, maximum}, mode, strip_if_integer?, integer_digits) do
    {integer_minimum, integer_maximum} = integer_digits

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
