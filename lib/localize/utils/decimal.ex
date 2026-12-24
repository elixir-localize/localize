defmodule Localize.Utils.Decimal do
  # Compatibility layer for `Decimal` library operations.
  #
  # Provides normalized function signatures for common `Decimal`
  # operations used throughout Localize.
  #
  @moduledoc false

  # The largest float, and the smallest normal one. `Decimal.to_float/1`
  # raises `Decimal.Error` for a value outside them.
  @max_float 1.797_693_134_862_315_7e308
  @max_float_decimal Decimal.from_float(1.797_693_134_862_315_7e308)
  @min_float_decimal Decimal.from_float(2.225_073_858_507_201_4e-308)

  # Rounding pads a coefficient with zeros when it has fewer fraction
  # digits than asked for. Past the width of any decimal128 value
  # (precision 34 plus emax 6144) the value is returned unpadded, since the
  # padding would only build an enormous integer.
  @max_padding 6_178

  @doc """
  Normalizes a `Decimal` value by removing trailing zeros from the coefficient.

  Unlike `Decimal.normalize/1`, which rounds to the context's precision of
  34 digits, this keeps every significant digit.

  ### Arguments

  * `decimal` — a `Decimal.t()` value to normalize.

  ### Returns

  * A normalized `Decimal.t()`.

  ### Examples

      iex> Localize.Utils.Decimal.reduce(Decimal.new("1.20"))
      Decimal.new("1.2")

  """
  @spec reduce(Decimal.t()) :: Decimal.t()
  def reduce(%Decimal{coef: coef} = decimal) when coef in [:NaN, :inf] do
    decimal
  end

  def reduce(%Decimal{coef: 0} = decimal) do
    %{decimal | exp: 0}
  end

  def reduce(%Decimal{coef: coef, exp: exp} = decimal) do
    {coef, exp} = strip_trailing_zeros(coef, exp)
    %{decimal | coef: coef, exp: exp}
  end

  # Moves each trailing zero of a non-zero coefficient into the exponent.
  defp strip_trailing_zeros(coef, exp) when rem(coef, 10) == 0 do
    strip_trailing_zeros(div(coef, 10), exp + 1)
  end

  defp strip_trailing_zeros(coef, exp) do
    {coef, exp}
  end

  @doc """
  Rounds a `Decimal` to a number of decimal places, exactly.

  Unlike `Decimal.round/3`, the result is not limited to the context
  precision: the coefficient is rounded with integer arithmetic, so a
  value wider than the precision (a percent of `1.0e305`) keeps every
  digit. NaN and ±Infinity are returned unchanged. From `decimal` 3.2.0,
  `Decimal.round/3` raises `Decimal.Error` in both of those cases.

  ### Arguments

  * `number` — a `Decimal.t()`, an integer or a string a `Decimal` can
    be made from.

  * `places` — the number of decimal places to keep. A negative number
    rounds to tens, hundreds and so on. The default is `0`.

  * `mode` — one of `:down`, `:up`, `:ceiling`, `:floor`, `:half_up`,
    `:half_down` or `:half_even`. The default is `:half_up`.

  ### Returns

  * A `Decimal.t()` with exponent `-places`, or

  * `number` unchanged when it is NaN or ±Infinity, or when reaching
    exponent `-places` would pad it with more than 6178 zeros.

  ### Examples

      iex> Localize.Utils.Decimal.round(Decimal.new("1.25"), 1, :half_even)
      Decimal.new("1.2")

      iex> rounded = Localize.Utils.Decimal.round(Decimal.new("1e40"), 2)
      iex> {rounded.coef, rounded.exp}
      {Integer.pow(10, 42), -2}

      iex> Localize.Utils.Decimal.round(Decimal.new("-Inf"), 2)
      Decimal.new("-Infinity")

  """
  @spec round(Decimal.t() | integer() | String.t(), integer(), atom()) :: Decimal.t()
  def round(number, places \\ 0, mode \\ :half_up)

  def round(%Decimal{coef: coef} = number, _places, _mode) when coef in [:NaN, :inf] do
    number
  end

  def round(%Decimal{} = number, places, _mode) when number.exp + places > @max_padding do
    number
  end

  def round(%Decimal{sign: sign, coef: coef, exp: exp}, places, _mode) when exp >= -places do
    Decimal.new(sign, coef * Integer.pow(10, exp + places), -places)
  end

  def round(%Decimal{sign: sign, coef: coef, exp: exp}, places, mode) do
    shift = -places - exp

    if shift > digit_count(coef, 1) do
      # Every digit is discarded: the quotient is zero, the remainder is the
      # whole coefficient and it is below half the divisor, so only the
      # direction of the mode decides, and no power of ten is built.
      Decimal.new(sign, increment(mode, sign, 0, 2 * coef, 4 * coef + 1), -places)
    else
      divisor = Integer.pow(10, shift)
      quotient = div(coef, divisor)
      remainder = rem(coef, divisor)
      increment = increment(mode, sign, quotient, 2 * remainder, divisor)

      Decimal.new(sign, quotient + increment, -places)
    end
  end

  def round(number, places, mode) when is_integer(number) or is_binary(number) do
    number
    |> Decimal.new()
    |> round(places, mode)
  end

  # The number of decimal digits in a non-negative integer, by division:
  # as cheap as `Integer.digits/1` without building the list.
  @doc false
  def coefficient_digits(coef) when is_integer(coef) and coef >= 0 do
    digit_count(coef, 1)
  end

  defp digit_count(coef, count) when coef < 10 do
    count
  end

  defp digit_count(coef, count) do
    digit_count(div(coef, 10), count + 1)
  end

  # How much to add to the truncated coefficient. `twice` is twice the
  # discarded remainder, compared with the divisor to find a tie.
  defp increment(_mode, _sign, _quotient, 0, _divisor) do
    0
  end

  defp increment(:down, _sign, _quotient, _twice, _divisor) do
    0
  end

  defp increment(:up, _sign, _quotient, _twice, _divisor) do
    1
  end

  defp increment(:ceiling, 1, _quotient, _twice, _divisor) do
    1
  end

  defp increment(:floor, -1, _quotient, _twice, _divisor) do
    1
  end

  defp increment(:half_up, _sign, _quotient, twice, divisor) when twice >= divisor do
    1
  end

  defp increment(:half_down, _sign, _quotient, twice, divisor) when twice > divisor do
    1
  end

  defp increment(:half_even, _sign, _quotient, twice, divisor) when twice > divisor do
    1
  end

  defp increment(:half_even, _sign, quotient, twice, divisor)
       when twice == divisor and rem(quotient, 2) == 1 do
    1
  end

  defp increment(_mode, _sign, _quotient, _twice, _divisor) do
    0
  end

  @doc """
  Rounds a `Decimal` to a multiple of an increment, exactly.

  The value and the increment are brought to the smaller of their two
  exponents, so both are integers and the multiple is found by integer
  division. A currency rounded to 0.05 or a measure rounded to 25 is
  rounded this way.

  ### Arguments

  * `number` — a `Decimal.t()`. NaN and ±Infinity are returned
    unchanged.

  * `increment` — a positive `Decimal.t()`, the step the result is a
    multiple of. Its sign is ignored; a zero increment returns `number`
    unchanged.

  * `mode` — one of `:down`, `:up`, `:ceiling`, `:floor`, `:half_up`,
    `:half_down` or `:half_even`.

  ### Returns

  * A `Decimal.t()` that is a multiple of `increment`, with the exponent
    of whichever of `number` and `increment` has the smaller one, or the
    increment's when `number` is below a tenth of the increment's place
    and so rounds to zero or to one increment.

  ### Examples

      iex> Localize.Utils.Decimal.round_to_increment(Decimal.new("1.23"), Decimal.new("0.05"), :half_even)
      Decimal.new("1.25")

      iex> Localize.Utils.Decimal.round_to_increment(Decimal.new("-1.23"), Decimal.new("0.05"), :floor)
      Decimal.new("-1.25")

  """
  @spec round_to_increment(Decimal.t(), Decimal.t(), atom()) :: Decimal.t()
  def round_to_increment(
        %Decimal{sign: sign, coef: coef, exp: exp} = number,
        %Decimal{coef: step_coef, exp: step_exp},
        mode
      )
      when is_integer(coef) and is_integer(step_coef) and step_coef > 0 do
    if coefficient_digits(coef) + exp < step_exp do
      below_step(number, step_coef, step_exp, magnitude_mode(mode, sign))
    else
      at_common_exponent(number, step_coef, step_exp, mode)
    end
  end

  def round_to_increment(number, _increment, _mode) do
    number
  end

  # A magnitude below a tenth of the step's place is below half the step, so
  # its quotient is zero and only a mode that rounds away from zero makes it
  # one step. The multiple is written at the step's exponent: at the
  # number's, one step would be a coefficient as long as the gap between
  # them.
  defp below_step(%Decimal{coef: coef} = number, step_coef, step_exp, mode) do
    multiple = rounded_quotient(0, coef, 2 * coef + 1, mode)
    %{number | coef: multiple * step_coef, exp: step_exp}
  end

  defp at_common_exponent(
         %Decimal{sign: sign, coef: coef, exp: exp} = number,
         step_coef,
         step_exp,
         mode
       ) do
    common = min(exp, step_exp)
    value = coef * Integer.pow(10, exp - common)
    step = step_coef * Integer.pow(10, step_exp - common)
    quotient = div(value, step)
    remainder = rem(value, step)
    multiple = rounded_quotient(quotient, remainder, step, magnitude_mode(mode, sign))

    %{number | coef: multiple * step, exp: common}
  end

  # The quotient of a magnitude, rounded by a mode that applies to
  # magnitudes: `:down` toward zero, `:up` away from it.
  defp rounded_quotient(quotient, 0, _step, _mode) do
    quotient
  end

  defp rounded_quotient(quotient, _remainder, _step, :down) do
    quotient
  end

  defp rounded_quotient(quotient, _remainder, _step, :up) do
    quotient + 1
  end

  defp rounded_quotient(quotient, remainder, step, :half_even) when 2 * remainder == step do
    quotient + rem(quotient, 2)
  end

  defp rounded_quotient(quotient, remainder, step, :half_up) when 2 * remainder == step do
    quotient + 1
  end

  defp rounded_quotient(quotient, remainder, step, _half) when 2 * remainder > step do
    quotient + 1
  end

  defp rounded_quotient(quotient, _remainder, _step, _half) do
    quotient
  end

  # `:floor` and `:ceiling` round toward an infinity, so on a magnitude
  # they are `:down` or `:up` according to the sign.
  defp magnitude_mode(:floor, -1) do
    :up
  end

  defp magnitude_mode(:floor, _sign) do
    :down
  end

  defp magnitude_mode(:ceiling, -1) do
    :down
  end

  defp magnitude_mode(:ceiling, _sign) do
    :up
  end

  defp magnitude_mode(mode, _sign) do
    mode
  end

  @doc """
  Converts a `Decimal` to a float without raising for a value outside the
  float range.

  ### Arguments

  * `decimal` — a `Decimal.t()`.

  ### Returns

  * The nearest float, as `Decimal.to_float/1` gives it, for a value
    within the float range.

  * The largest float with the value's sign for a value above it,
    ±Infinity included.

  * `0.0` with the value's sign for a nonzero value below the smallest
    normal float.

  * `0.0` for NaN.

  ### Examples

      iex> Localize.Utils.Decimal.to_float(Decimal.new("1.5"))
      1.5

      iex> Localize.Utils.Decimal.to_float(Decimal.new("1e400"))
      1.797_693_134_862_315_7e308

      iex> Localize.Utils.Decimal.to_float(Decimal.new("1e-400"))
      0.0

  """
  @spec to_float(Decimal.t()) :: float()
  def to_float(%Decimal{coef: :NaN}) do
    0.0
  end

  def to_float(%Decimal{sign: sign, coef: :inf}) do
    sign * @max_float
  end

  def to_float(%Decimal{coef: 0, sign: sign}) do
    sign * 0.0
  end

  def to_float(%Decimal{sign: sign} = decimal) do
    magnitude = Decimal.abs(decimal)

    cond do
      Decimal.compare(magnitude, @max_float_decimal) == :gt -> sign * @max_float
      Decimal.compare(magnitude, @min_float_decimal) == :lt -> sign * 0.0
      true -> Decimal.to_float(decimal)
    end
  end

  @doc """
  Compares two `Decimal` values.

  ### Arguments

  * `decimal_1` — a `Decimal.t()` value.

  * `decimal_2` — a `Decimal.t()` value.

  ### Returns

  * `:lt` if `decimal_1` is less than `decimal_2`.

  * `:eq` if they are equal.

  * `:gt` if `decimal_1` is greater than `decimal_2`.

  ### Examples

      iex> Localize.Utils.Decimal.compare(Decimal.new("1.0"), Decimal.new("2.0"))
      :lt

  """
  @spec compare(Decimal.t(), Decimal.t()) :: :eq | :lt | :gt
  def compare(decimal_1, decimal_2) do
    Decimal.compare(decimal_1, decimal_2)
  end

  @doc """
  Parses a string into a `Decimal` value.

  ### Arguments

  * `string` — a string representation of a number.

  ### Returns

  * `{decimal, ""}` if the string was successfully parsed.

  * `{:error, string}` if the string could not be parsed.

  ### Examples

      iex> Localize.Utils.Decimal.parse("3.14")
      {Decimal.new("3.14"), ""}

      iex> Localize.Utils.Decimal.parse("not_a_number")
      {:error, "not_a_number"}

  """
  @spec parse(String.t()) :: {Decimal.t(), String.t()} | {:error, String.t()}
  # `Decimal.parse/1` refuses more than 34 significant digits, which
  # `Integer.parse/1` reads, so the limit is lifted to keep every number
  # type in agreement. Callers bound the input's size and exponent.
  def parse(string) do
    case Decimal.parse(string, max_digits: :infinity) do
      {decimal, ""} -> {decimal, ""}
      _other -> {:error, string}
    end
  end
end
