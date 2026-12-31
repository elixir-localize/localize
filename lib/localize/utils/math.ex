defmodule Localize.Utils.Math do
  # Mathematical helper functions for number formatting and
  # Localize subsystems.
  #
  # Provides arithmetic operations (add, subtract, multiply, divide),
  # modulo, rounding (to arbitrary precision with selectable rounding
  # modes), logarithms, powers, roots, square roots, significant-digit
  # rounding, coefficient/exponent decomposition, and float-to-rational
  # conversion.
  #
  # All arithmetic operations accept integers, floats, and Decimals and
  # return the most appropriate type.
  #
  @moduledoc false

  import Kernel, except: [div: 2]
  alias Localize.Utils.Digits

  @type rounding ::
          :down
          | :half_up
          | :half_even
          | :ceiling
          | :floor
          | :half_down
          | :up

  @type number_or_decimal :: number | Decimal.t()
  @type normalised_decimal :: {%Decimal{}, integer}

  @default_rounding 3
  @default_rounding_mode :half_even
  @zero Decimal.new(0)
  @one Decimal.new(1)
  @two Decimal.new(2)
  @ten Decimal.new(10)

  # The largest float, as a Decimal, exactly.
  @max_float_decimal Decimal.from_float(1.797_693_134_862_315_7e308)

  # The smallest normal float.
  @min_float_decimal Decimal.from_float(2.225_073_858_507_201_4e-308)

  @ln10 Decimal.from_float(2.30258509299)

  # A coefficient below this, scaled by a power of ten no larger than
  # 10^300 either way, converts to a float by plain float arithmetic;
  # anything wider is converted by `Localize.Utils.Decimal.to_float/1`,
  # which does not overflow.
  @float_safe_limit Integer.pow(10, 300)

  # The digits of a root taken from a float logarithm that are surely
  # correct, and ten to that power.
  @estimate_digits 14
  @estimate_scale 1.0e14

  # Above this the float power gives a root to its last digit or the next.
  @max_refined_root 1000

  @rounding_modes [:down, :up, :ceiling, :floor, :half_even, :half_up, :half_down]

  # Powers of ten 0 to 326 for `power_of_10/1`, read with `elem/2`: as
  # fast as a clause per power, and one array that Lean can elaborate.
  @powers_of_10 0..326
                |> Enum.map(&Integer.pow(10, &1))
                |> List.to_tuple()

  # A double carries at most 17 significant decimal digits and its smallest
  # subnormal is about 5e-324, so no finite double changes when rounded beyond
  # roughly 325 decimal places — returning it unchanged is exact, not an
  # approximation. The guard matters because the digit pipeline reconstructs
  # through `10^n`, which overflows on the way back to a float: without it,
  # `Localize.Number.to_string(1.0e-308, max_fractional_digits: 400)` raised
  # ArithmeticError out of a public, non-bang function.
  @max_meaningful_decimal_places 325

  @doc """
  Adds two numbers together.

  The numbers can be integers, floats, or Decimals.
  If either argument is a Decimal the result will be a Decimal.
  If both arguments are integers the result is an integer;
  if either is a float the result is a float.

  ### Arguments

  * `number_1` is an integer, float, or Decimal.

  * `number_2` is an integer, float, or Decimal.

  ### Returns

  * The sum of the two numbers.

  ### Examples

      iex> Localize.Utils.Math.add(1, 2)
      3

      iex> Localize.Utils.Math.add(Decimal.new("1.5"), 2)
      Decimal.new("3.5")

  """
  @spec add(number_or_decimal, number_or_decimal) :: number_or_decimal
  def add(%Decimal{} = number_1, %Decimal{} = number_2) do
    Decimal.add(number_1, number_2)
  end

  def add(%Decimal{} = number_1, number_2) when is_integer(number_2) do
    Decimal.add(number_1, number_2)
  end

  def add(%Decimal{} = number_1, number_2) when is_float(number_2) do
    Decimal.add(number_1, Localize.Utils.Float.to_decimal(number_2))
  end

  def add(number_1, %Decimal{} = number_2) when is_integer(number_1) do
    Decimal.add(number_1, number_2)
  end

  def add(number_1, %Decimal{} = number_2) when is_float(number_1) do
    Decimal.add(Localize.Utils.Float.to_decimal(number_1), number_2)
  end

  def add(number_1, number_2) when is_number(number_1) and is_number(number_2) do
    number_1 + number_2
  end

  @doc """
  Subtracts one number from another.

  The numbers can be integers, floats, or Decimals.
  If either argument is a Decimal the result will be a Decimal.
  If both arguments are integers the result is an integer;
  if either is a float the result is a float.

  ### Arguments

  * `number_1` is an integer, float, or Decimal.

  * `number_2` is an integer, float, or Decimal.

  ### Returns

  * The difference of the two numbers.

  ### Examples

      iex> Localize.Utils.Math.sub(5, 3)
      2

      iex> Localize.Utils.Math.sub(Decimal.new("5.5"), 3)
      Decimal.new("2.5")

  """
  @spec sub(number_or_decimal, number_or_decimal) :: number_or_decimal
  def sub(%Decimal{} = number_1, %Decimal{} = number_2) do
    Decimal.sub(number_1, number_2)
  end

  def sub(%Decimal{} = number_1, number_2) when is_integer(number_2) do
    Decimal.sub(number_1, number_2)
  end

  def sub(%Decimal{} = number_1, number_2) when is_float(number_2) do
    Decimal.sub(number_1, Localize.Utils.Float.to_decimal(number_2))
  end

  def sub(number_1, %Decimal{} = number_2) when is_integer(number_1) do
    Decimal.sub(number_1, number_2)
  end

  def sub(number_1, %Decimal{} = number_2) when is_float(number_1) do
    Decimal.sub(Localize.Utils.Float.to_decimal(number_1), number_2)
  end

  def sub(number_1, number_2) when is_number(number_1) and is_number(number_2) do
    number_1 - number_2
  end

  @doc """
  Multiplies two numbers together.

  The numbers can be integers, floats, or Decimals.
  If either argument is a Decimal the result will be a Decimal.
  If both arguments are integers the result is an integer;
  if either is a float the result is a float.

  ### Arguments

  * `number_1` is an integer, float, or Decimal.

  * `number_2` is an integer, float, or Decimal.

  ### Returns

  * The product of the two numbers.

  ### Examples

      iex> Localize.Utils.Math.mult(3, 4)
      12

      iex> Localize.Utils.Math.mult(Decimal.new("1.5"), 2)
      Decimal.new("3.0")

  """
  @spec mult(number_or_decimal, number_or_decimal) :: number_or_decimal
  def mult(%Decimal{} = number_1, %Decimal{} = number_2) do
    Decimal.mult(number_1, number_2)
  end

  def mult(%Decimal{} = number_1, number_2) when is_integer(number_2) do
    Decimal.mult(number_1, number_2)
  end

  def mult(%Decimal{} = number_1, number_2) when is_float(number_2) do
    Decimal.mult(number_1, Localize.Utils.Float.to_decimal(number_2))
  end

  def mult(number_1, %Decimal{} = number_2) when is_integer(number_1) do
    Decimal.mult(number_1, number_2)
  end

  def mult(number_1, %Decimal{} = number_2) when is_float(number_1) do
    Decimal.mult(Localize.Utils.Float.to_decimal(number_1), number_2)
  end

  def mult(number_1, number_2) when is_number(number_1) and is_number(number_2) do
    number_1 * number_2
  end

  @doc """
  Divides one number by another.

  The numbers can be integers, floats, or Decimals.
  If either argument is a Decimal the result will be a Decimal.
  If both arguments are plain numbers the result will be a Decimal.

  ### Arguments

  * `number_1` is an integer, float, or Decimal.

  * `number_2` is an integer, float, or Decimal.

  ### Returns

  * The quotient of the two numbers as a Decimal.

  ### Example

      iex> Localize.Utils.Math.div(Decimal.new(10), 2)
      Decimal.new("5")

  """
  @spec div(number_or_decimal, number_or_decimal) :: Decimal.t()
  def div(%Decimal{} = number_1, %Decimal{} = number_2) do
    Decimal.div(number_1, number_2)
  end

  def div(%Decimal{} = number_1, number_2) when is_integer(number_2) do
    Decimal.div(number_1, number_2)
  end

  def div(%Decimal{} = number_1, number_2) when is_float(number_2) do
    Decimal.div(number_1, Localize.Utils.Float.to_decimal(number_2))
  end

  def div(number_1, %Decimal{} = number_2) when is_integer(number_1) do
    Decimal.div(number_1, number_2)
  end

  def div(number_1, %Decimal{} = number_2) when is_float(number_1) do
    Decimal.div(Localize.Utils.Float.to_decimal(number_1), number_2)
  end

  def div(number_1, number_2) when is_number(number_1) and is_number(number_2) do
    Localize.Utils.Float.to_decimal(number_1 / number_2)
  end

  @doc """
  Converts a Decimal to an integer if possible, otherwise returns
  the value unchanged.

  ### Arguments

  * `number` is a Decimal, float, or integer.

  ### Returns

  * An integer if the number has no fractional part.

  * The original value otherwise.

  ### Examples

      iex> Localize.Utils.Math.maybe_integer(Decimal.new("3.0"))
      3

      iex> Localize.Utils.Math.maybe_integer(2.0)
      2

      iex> Localize.Utils.Math.maybe_integer(5)
      5

  """
  @spec maybe_integer(number_or_decimal) :: number_or_decimal
  def maybe_integer(%Decimal{} = number) do
    number
    |> Localize.Utils.Decimal.reduce()
    |> integral_or(number)
  end

  def maybe_integer(number) when is_float(number) do
    case trunc(number) do
      truncated when number == truncated -> truncated
      _truncated -> number
    end
  end

  def maybe_integer(number) when is_integer(number) do
    number
  end

  # A reduced `Decimal` has no trailing zero, so it is an integer exactly
  # when its exponent is not negative. NaN and ±Infinity are not.
  defp integral_or(%Decimal{coef: coef, exp: exp} = reduced, _number)
       when is_integer(coef) and exp >= 0 do
    whole_number(reduced)
  end

  defp integral_or(_reduced, number) do
    number
  end

  @doc """
  Returns the default number of rounding digits.

  ### Returns

  * An integer (`#{@default_rounding}`).

  ### Example

      iex> Localize.Utils.Math.default_rounding()
      3

  """
  @spec default_rounding :: 3
  def default_rounding do
    @default_rounding
  end

  @doc """
  Returns the default rounding mode for rounding operations.

  ### Returns

  * The atom `:half_even`.

  ### Example

      iex> Localize.Utils.Math.default_rounding_mode()
      :half_even

  """
  @spec default_rounding_mode :: :half_even
  def default_rounding_mode do
    @default_rounding_mode
  end

  @doc """
  Check if a `number` is within a `range`.

  An integer is within a range as it is for the `in` operator,
  respecting the range's step and direction. A float or a `Decimal`
  is within a range when it has no fractional part and the integer
  it names is within the range.

  ### Arguments

  * `number` is an integer, float or Decimal.

  * `range` is an Elixir `Range`.

  ### Returns

  * `true` if the number is within the range.

  * `false` otherwise.

  ### Examples

      iex> Localize.Utils.Math.within(2, 1..3)
      true

      iex> Localize.Utils.Math.within(2.0, 1..3)
      true

      iex> Localize.Utils.Math.within(2.1, 1..3)
      false

      iex> Localize.Utils.Math.within(Decimal.new("2.0"), 1..3)
      true

      iex> Localize.Utils.Math.within(Decimal.new("2.1"), 1..3)
      false

  """
  @spec within(number() | Decimal.t(), Range.t()) :: boolean()
  def within(number, range) when is_integer(number) do
    member?(number, range)
  end

  def within(number, range) when is_float(number) do
    number == trunc(number) and member?(trunc(number), range)
  end

  # Exact at any size: a Decimal is within an integer range only when its
  # fraction digits are all zero, compared by its coefficient and exponent.
  def within(%Decimal{sign: sign, coef: coef, exp: exp}, range) when is_integer(coef) do
    case decimal_integer(sign, coef, exp) do
      {:ok, integer} -> member?(integer, range)
      :error -> false
    end
  end

  def within(%Decimal{}, _range) do
    false
  end

  # The arithmetic `Enum.member?/2` does for a range, written out so a
  # law can read it.
  defp member?(integer, %Range{first: first, last: last, step: step}) when step > 0 do
    first <= integer and integer <= last and rem(integer - first, step) == 0
  end

  defp member?(integer, %Range{first: first, last: last, step: step}) do
    last <= integer and integer <= first and rem(integer - first, step) == 0
  end

  defp member?(integer, enumerable) do
    Enum.member?(enumerable, integer)
  end

  @doc """
  Calculates the modulo of a number (integer, float, or Decimal).

  Uses floored division rather than truncated division. This
  matches the semantics required by the CLDR plural rules
  specification.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `modulus` is an integer, float, or Decimal.

  ### Returns

  * An integer when both arguments are integers.

  * A float when either argument is a float.

  * A `t:Decimal.t/0` when `number` is a Decimal.

  ### Examples

      iex> Localize.Utils.Math.mod(1234.0, 5)
      4.0

      iex> Localize.Utils.Math.mod(7, 3)
      1

  """
  @spec mod(integer, integer) :: integer
  @spec mod(float, number) :: float
  @spec mod(integer, float) :: float
  @spec mod(Decimal.t(), number_or_decimal) :: Decimal.t()
  def mod(number, modulus) when is_float(number) and is_number(modulus) do
    number - Float.floor(number / modulus) * modulus
  end

  def mod(number, modulus) when is_integer(number) and is_integer(modulus) do
    modulo =
      number
      |> Integer.floor_div(modulus)
      |> Kernel.*(modulus)

    number - modulo
  end

  def mod(number, modulus) when is_integer(number) and is_number(modulus) do
    modulo =
      number
      |> Kernel./(modulus)
      |> Float.floor()
      |> Kernel.*(modulus)

    number - modulo
  end

  # Exact at any size, at the smaller of the two exponents, for the same
  # reason as the clause below.
  def mod(%Decimal{sign: sign, coef: coef, exp: exp}, %Decimal{
        sign: modulus_sign,
        coef: modulus_coef,
        exp: modulus_exp
      })
      when is_integer(coef) and is_integer(modulus_coef) and modulus_coef != 0 do
    scale = min(exp, modulus_exp)
    divisor = modulus_sign * modulus_coef * Integer.pow(10, modulus_exp - scale)
    remainder = Integer.mod(sign * coef * Integer.pow(10, exp - scale), divisor)
    Decimal.new(decimal_sign(remainder), abs(remainder), scale)
  end

  def mod(%Decimal{} = number, %Decimal{} = modulus) do
    modulo =
      number
      |> Decimal.div(modulus)
      |> Localize.Utils.Decimal.round(0, :floor)
      |> Decimal.mult(modulus)

    Decimal.sub(number, modulo)
  end

  # Exact at any size, by integer arithmetic on the coefficient and
  # exponent: `Decimal.div/2` rounds to the context precision, so a number
  # wider than it lost the digits `n % 10` reads.
  def mod(%Decimal{sign: sign, coef: coef, exp: exp}, modulus)
      when is_integer(coef) and is_integer(modulus) and modulus != 0 do
    scale = power_of_10(max(-exp, 0))
    remainder = Integer.mod(sign * coef * power_of_10(max(exp, 0)), modulus * scale)
    Decimal.new(decimal_sign(remainder), abs(remainder), min(exp, 0))
  end

  def mod(%Decimal{} = number, modulus) when is_integer(modulus) do
    mod(number, Decimal.new(modulus))
  end

  def mod(%Decimal{} = number, modulus) when is_float(modulus) do
    mod(number, Localize.Utils.Float.to_decimal(modulus))
  end

  @doc """
  Returns the adjusted modulus of `x` and `y`.

  If the modulo result is zero, returns `y` instead.

  ### Arguments

  * `x` is an integer, float, or Decimal.

  * `y` is an integer, float, or Decimal.

  ### Returns

  * The modulo of `x` and `y`, typed as `mod/2` returns it, except when
    that modulo is zero.

  * `y` itself when the modulo is zero, so a float `x` with an integer `y`
    returns an integer in that case.

  ### Examples

      iex> Localize.Utils.Math.amod(10, 5)
      5

      iex> Localize.Utils.Math.amod(7, 3)
      1

  """
  # Unlike mod/2, a zero modulo returns `y` itself, so the result
  # type unions the modulo type with the type of `y`.
  @spec amod(integer, integer) :: integer
  @spec amod(number, float) :: float
  @spec amod(float, integer) :: number
  @spec amod(Decimal.t(), number_or_decimal) :: number_or_decimal
  def amod(x, y) do
    case modulo = mod(x, y) do
      %Decimal{} = decimal_mod ->
        if Localize.Utils.Decimal.compare(decimal_mod, @zero) == :eq do
          y
        else
          modulo
        end

      _ ->
        if modulo == 0 do
          y
        else
          modulo
        end
    end
  end

  @doc """
  Returns the floored quotient and remainder of two integers.

  The quotient is rounded towards negative infinity, so the remainder
  takes the sign of `integer_2` and equals `mod(integer_1, integer_2)`,
  as calendar arithmetic needs.

  ### Arguments

  * `integer_1` is an integer.

  * `integer_2` is a non-zero integer.

  ### Returns

  * A tuple `{quotient, remainder}` with
    `quotient * integer_2 + remainder == integer_1`.

  ### Examples

      iex> Localize.Utils.Math.div_mod(7, 3)
      {2, 1}

      iex> Localize.Utils.Math.div_mod(-7, 3)
      {-3, 2}

  """
  @spec div_mod(integer, integer) :: {integer, integer}
  def div_mod(integer_1, integer_2) when is_integer(integer_1) and is_integer(integer_2) do
    quotient = Integer.floor_div(integer_1, integer_2)
    remainder = integer_1 - quotient * integer_2
    {quotient, remainder}
  end

  @doc """
  Returns the adjusted quotient and remainder of two integers.

  This version returns the divisor if the remainder would
  otherwise be zero, and decrements the quotient by one.

  ### Arguments

  * `integer_1` is an integer.

  * `integer_2` is an integer.

  ### Returns

  * A tuple `{quotient, adjusted_remainder}`.

  ### Examples

      iex> Localize.Utils.Math.div_amod(10, 5)
      {1, 5}

      iex> Localize.Utils.Math.div_amod(7, 3)
      {2, 1}

      iex> Localize.Utils.Math.div_amod(-6, 3)
      {-3, 3}

  """
  @spec div_amod(integer, integer) :: {integer, integer}
  def div_amod(integer_1, integer_2) when is_integer(integer_1) and is_integer(integer_2) do
    {quotient, remainder} = div_mod(integer_1, integer_2)

    if remainder == 0 do
      {quotient - 1, integer_2}
    else
      {quotient, remainder}
    end
  end

  @doc """
  Convert a Decimal to a float.

  Note that this conversion may lose precision for numbers
  that cannot be exactly represented as IEEE 754 floats.

  ### Arguments

  * `decimal` is a `%Decimal{}` struct.

  ### Returns

  * A float value.

  ### Example

      iex> Localize.Utils.Math.to_float(Decimal.new("1.5"))
      1.5

  """
  @spec to_float(Decimal.t()) :: float()
  def to_float(%Decimal{sign: sign, coef: coef, exp: exp})
      when is_integer(coef) and coef < @float_safe_limit and exp <= 0 and exp >= -300 do
    sign * coef * 1.0 * power_of_10(exp)
  end

  def to_float(%Decimal{sign: sign, coef: coef, exp: exp} = decimal)
      when is_integer(coef) and exp > 0 and exp <= 300 do
    integer = coef * power_of_10(exp)

    if integer < @float_safe_limit do
      sign * integer * 1.0
    else
      Localize.Utils.Decimal.to_float(decimal)
    end
  end

  def to_float(%Decimal{} = decimal) do
    Localize.Utils.Decimal.to_float(decimal)
  end

  @doc """
  Rounds a number to a specified number of significant digits.

  This is not the same as rounding fractional digits which is performed
  by `Decimal.round/2` and `Float.round/2`.

  ### Arguments

  * `number` is a float, integer, or Decimal.

  * `n` is the number of significant digits to which the `number`
    should be rounded.

  ### Returns

  * The number rounded to `n` significant digits.

  ### Examples

      iex> Localize.Utils.Math.round_significant(3.14159, 3)
      3.14

      iex> Localize.Utils.Math.round_significant(10.3554, 1)
      10.0

      iex> Localize.Utils.Math.round_significant(0.00035, 1)
      0.0004

  """
  @spec round_significant(number_or_decimal, integer) :: number_or_decimal
  def round_significant(number, n) when is_number(number) and n <= 0 do
    number
  end

  # Decimal counterpart of the `n <= 0` fast return above. Without this
  # clause, formatting a Decimal with a scientific pattern that has no
  # explicit mantissa precision (e.g. CLDR's default `#E0`) crashes
  # because `Localize.Number.Formatter.Decimal.set_exponent/2` calls
  # `round_significant(coef, 0)` and only the `is_number/1` n=0 clause
  # exists.
  def round_significant(%Decimal{} = number, n) when n <= 0 do
    number
  end

  # Decimal zero (any sign): every significant-digit rounding of zero is
  # zero. Without this guard the n > 0 clauses below fall into
  # `log10(0)`, which raises `:invalid_operation` deep inside the
  # Decimal square-root path. Matches the `number == 0` shortcut for
  # native numbers at the top of this function.
  def round_significant(%Decimal{coef: 0} = number, _n) do
    number
  end

  # Zero is special-cased: `:math.log10(0)` raises `ArithmeticError`
  # but zero is its own significant-digit-rounded form regardless
  # of `n`. Without this guard, formatting `0` (or `0.0`) with any
  # significant-digit setting crashes.
  #
  # The single `number == 0` guard matches `0`, `+0.0`, and `-0.0`
  # uniformly across Elixir versions. Pattern matching on
  # `+0.0`/`-0.0` is strict in Elixir 1.20+ but equivalent on
  # 1.17–1.19, where the distinct clauses produce a redundant-
  # clause warning that fails CI's `--warnings-as-errors`.
  def round_significant(number, _n) when is_number(number) and number == 0 do
    number
  end

  # NaN and ±Infinity have no significant digits to round.
  def round_significant(%Decimal{coef: coef} = number, _n) when coef in [:NaN, :inf] do
    number
  end

  # An integer is rounded exactly, half away from zero as `Float.round/1`
  # rounds a float: through a float it would lose digits past 2^53.
  def round_significant(number, n) when is_integer(number) and n > 0 do
    round_significant(number, n, :half_up)
  end

  # A float is rounded as the shortest decimal that reads back as it,
  # exactly, half away from zero: in float arithmetic 0.00035 times 10^4 is
  # 3.4999999999999996, which rounds to 3 and not 4.
  def round_significant(number, n) when is_float(number) and n > 0 do
    round_significant(number, n, :half_up)
  end

  # Rounded on the coefficient, exactly, half away from zero.
  def round_significant(%Decimal{} = number, n) when n > 0 do
    round_significant(number, n, :half_up)
  end

  @doc """
  Rounds a number to a number of significant digits with a rounding mode.

  ### Arguments

  * `number` is a float, integer, or Decimal.

  * `n` is the number of significant digits to which the `number`
    should be rounded. A value of zero or less leaves the number
    unrounded.

  * `rounding_mode` is one of `:down`, `:half_up`, `:half_even`,
    `:ceiling`, `:floor`, `:half_down` or `:up`.

  ### Returns

  * The number rounded to `n` significant digits, of the same type as
    `number`. A float that rounds past the largest float, or below the
    smallest normal one, is returned as a `Decimal`.

  ### Examples

      iex> Localize.Utils.Math.round_significant(12250, 3, :half_even)
      12200

      iex> Localize.Utils.Math.round_significant(12250, 3, :half_up)
      12300

      iex> Localize.Utils.Math.round_significant(Decimal.new("1.245"), 3, :half_even)
      Decimal.new("1.24")

  """
  @spec round_significant(number_or_decimal, integer, atom()) :: number_or_decimal
  def round_significant(number, n, _rounding_mode) when n <= 0 do
    number
  end

  def round_significant(%Decimal{coef: coef} = number, _n, _rounding_mode)
      when coef in [0, :NaN, :inf] do
    number
  end

  def round_significant(%Decimal{} = number, n, rounding_mode) do
    # A Decimal is `coef * 10^exp`; rounding at `digits - n` places from the
    # right of the coefficient keeps `n` significant digits exactly. Rounding
    # pads the coefficient to those places, so the trailing zeros it adds are
    # dropped again: 1.2345 to seven digits is 1.2345, not 1.234500.
    digits = Localize.Utils.Decimal.coefficient_digits(number.coef)
    places = -(number.exp + digits - n)

    number
    |> Localize.Utils.Decimal.round(places, rounding_mode)
    |> Localize.Utils.Decimal.reduce()
  end

  def round_significant(number, _n, _rounding_mode) when is_number(number) and number == 0 do
    number
  end

  # Keeping `n` digits of an integer is rounding it at the place `n` digits
  # from its left: tens, hundreds and so on when it has more.
  def round_significant(number, n, rounding_mode) when is_integer(number) do
    width = Localize.Utils.Decimal.coefficient_digits(abs(number))
    round(number, n - width, rounding_mode)
  end

  def round_significant(number, n, rounding_mode) when is_float(number) do
    rounded =
      number
      |> Localize.Utils.Float.to_decimal()
      |> round_significant(n, rounding_mode)

    float_if_in_range(rounded)
  end

  # A float rounded up past the largest float has no float to be, and one
  # below the smallest normal float loses its digits as one, so the rounded
  # Decimal is returned rather than a float with other digits.
  defp float_if_in_range(%Decimal{} = rounded) do
    magnitude = %{rounded | sign: 1}

    if Decimal.compare(magnitude, @max_float_decimal) == :gt or
         Decimal.compare(magnitude, @min_float_decimal) == :lt do
      rounded
    else
      Localize.Utils.Decimal.to_float(rounded)
    end
  end

  @doc """
  Returns the natural log of a number.

  For integers and floats it calls the BIF `:math.log/1` function.
  For Decimals the log is computed using a series expansion.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  ### Returns

  * The natural logarithm of the number.

  ### Examples

      iex> Localize.Utils.Math.log(123)
      4.812184355372417

      iex> Localize.Utils.Math.log(Decimal.new(9000))
      Decimal.new("9.103886231350952380952380952380952")

  """
  def log(number) when is_number(number) do
    :math.log(number)
  end

  def log(%Decimal{} = number) do
    {mantissa, exp} = coef_exponent(number)
    exp = Decimal.new(exp)
    ln1 = Decimal.mult(exp, @ln10)

    sqrt_mantissa = sqrt(mantissa)
    y = Decimal.div(Decimal.sub(sqrt_mantissa, @one), Decimal.add(sqrt_mantissa, @one))

    ln2 =
      y
      |> log_polynomial([3, 5, 7])
      |> Decimal.add(y)
      |> Decimal.mult(@two)

    Decimal.add(Decimal.mult(@two, ln2), ln1)
  end

  defp log_polynomial(%Decimal{} = value, iterations) do
    Enum.reduce(iterations, @zero, fn i, acc ->
      i = Decimal.new(i)

      value
      |> power(i)
      |> Decimal.div(i)
      |> Decimal.add(acc)
    end)
  end

  @doc """
  Returns the log base 10 of a number.

  For integers and floats it calls the BIF `:math.log10/1` function.
  For Decimals the identity `log10(x) = ln(x) / ln(10)` is used.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  ### Returns

  * The base-10 logarithm of the number.

  ### Examples

      iex> Localize.Utils.Math.log10(100)
      2.0

      iex> Localize.Utils.Math.log10(123)
      2.089905111439398

      iex> Localize.Utils.Math.log10(Decimal.new(9000))
      Decimal.new("3.953767554157656512064441441036289")

  """
  @spec log10(number_or_decimal) :: float() | Decimal.t()
  def log10(number) when is_number(number) do
    :math.log10(number)
  end

  def log10(%Decimal{} = number) do
    Decimal.div(log(number), @ln10)
  end

  @doc """
  Raises a number to a power.

  A whole power uses the binary exponentiation method, whether it is
  given as an integer, a float or a Decimal. An integer raised to a
  non-negative integer power is the exact integer; to a negative
  integer power it is the float reciprocal.

  The fraction of a power is computed as a float, so a Decimal raised
  to a power that is not whole has the precision of a float.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `n` is an integer, float, or Decimal exponent.

  ### Returns

  * The number raised to the given power, a Decimal when `number` is a
    Decimal. A NaN exponent gives NaN.

  A power with no real value raises an exception: zero to a negative
  power, a negative number to a power that is not whole, and any number
  to an infinite power.

  ### Examples

      iex> Localize.Utils.Math.power(10, 2)
      100

      iex> Localize.Utils.Math.power(10, 3)
      1000

      iex> Localize.Utils.Math.power(2, 10)
      1024

      iex> Localize.Utils.Math.power(10, -2)
      0.01

      iex> Localize.Utils.Math.power(Decimal.new("1.05"), Decimal.new(2))
      Decimal.new("1.1025")

      iex> Localize.Utils.Math.power(4, Decimal.new("0.5"))
      2.0

  """
  # A Decimal exponent is taken as the integer it equals, whatever its
  # coefficient and exponent (`1E+1` is 10), or as a float when it has a
  # fraction.
  @spec power(number_or_decimal, number_or_decimal) :: number_or_decimal
  def power(_number, %Decimal{coef: :NaN} = n) do
    n
  end

  def power(_number, %Decimal{coef: :inf}) do
    raise ArgumentError, "the exponent of a power must be finite"
  end

  def power(number, %Decimal{} = n) do
    if Decimal.integer?(n) do
      power(number, Decimal.to_integer(n))
    else
      power(number, Localize.Utils.Decimal.to_float(n))
    end
  end

  # Decimal number and integer/float n
  def power(%Decimal{} = number, n) when is_float(n) and trunc(n) == n do
    power(number, trunc(n))
  end

  def power(%Decimal{} = _number, n) when n == 0 do
    @one
  end

  def power(%Decimal{} = number, n) when n == 1 do
    number
  end

  def power(%Decimal{} = number, n) when n < 0 do
    Decimal.div(@one, power(number, abs(n)))
  end

  def power(%Decimal{} = number, n) when is_integer(n) do
    do_power(number, n, mod(n, 2))
  end

  # n is between 0 and 1
  def power(%Decimal{} = number, n) when n < 1 do
    fractional_power(number, n)
  end

  def power(%Decimal{} = number, n) do
    whole = trunc(n)
    Decimal.mult(power(number, whole), fractional_power(number, n - whole))
  end

  # An integer to an integer power is exact. A negative power is the
  # reciprocal of the positive one, a float as `/` gives.
  def power(number, n) when is_integer(number) and is_integer(n) and n >= 0 do
    Integer.pow(number, n)
  end

  def power(number, n) when is_integer(number) and is_integer(n) do
    1 / Integer.pow(number, -n)
  end

  # For integers and floats
  def power(number, n) when n == 0 do
    if is_integer(number) do
      1
    else
      1.0
    end
  end

  def power(number, n) when n == 1 do
    number
  end

  def power(number, n) when n > 1 do
    do_power(number, n, mod(n, 2))
  end

  def power(number, n) when n < 0 do
    1 / do_power(number, abs(n), mod(abs(n), 2))
  end

  # n is between 0 and 1
  def power(number, n) do
    :math.pow(number, n)
  end

  # Decimal number and integer n
  defp do_power(%Decimal{} = number, 2, _modulo) do
    Decimal.mult(number, number)
  end

  defp do_power(%Decimal{} = number, n, 0) do
    power(power(number, div(n, 2)), 2)
  end

  defp do_power(%Decimal{} = number, n, _modulo) do
    Decimal.mult(number, power(number, n - 1))
  end

  # integer/float number and integer/float n
  defp do_power(number, n, modulo)
       when is_number(n) and modulo == 0 and n == 2 do
    number * number
  end

  defp do_power(number, n, modulo)
       when is_number(n) and modulo == 0 and n != 2 do
    power(power(number, n / 2), 2)
  end

  defp do_power(number, n, _mod) when is_number(number) and is_number(n) do
    if Kernel.round(n) != n do
      :math.pow(number, n)
    else
      number * power(number, n - 1)
    end
  end

  # A Decimal to a power between 0 and 1, computed as a float and
  # converted back so that a Decimal base always returns a Decimal.
  defp fractional_power(%Decimal{coef: :NaN} = number, _n) do
    number
  end

  defp fractional_power(%Decimal{sign: 1, coef: :inf} = number, _n) do
    number
  end

  # Raises, as any negative number does.
  defp fractional_power(%Decimal{coef: :inf} = number, n) do
    float_power(number, n)
  end

  defp fractional_power(%Decimal{} = number, n) do
    magnitude = Decimal.abs(number)

    if Decimal.positive?(magnitude) and
         (Decimal.compare(magnitude, @max_float_decimal) == :gt or
            Decimal.compare(magnitude, @min_float_decimal) == :lt) do
      scaled_power(number, n)
    else
      float_power(number, n)
    end
  end

  # A number no float holds is `mantissa * 10^exponent`, so its power is
  # `mantissa^n * 10^(exponent * n)`. The whole part of `exponent * n`
  # goes into the exponent of the result.
  defp scaled_power(number, n) do
    {mantissa, exponent} = coef_exponent(number)
    shift = Decimal.mult(exponent, Localize.Utils.Float.to_decimal(n))
    whole = Localize.Utils.Decimal.round(shift, 0, :floor)

    fraction =
      shift
      |> Decimal.sub(whole)
      |> Localize.Utils.Decimal.to_float()

    mantissa
    |> float_power(n)
    |> Decimal.mult(float_power(@ten, fraction))
    |> Decimal.mult(Decimal.new(1, 1, Decimal.to_integer(whole)))
  end

  defp float_power(%Decimal{} = number, n) do
    number
    |> Localize.Utils.Decimal.to_float()
    |> :math.pow(n)
    |> Localize.Utils.Float.to_decimal()
  end

  @doc """
  Returns 10 raised to the given power.

  Powers 0 through 326 are precomputed for efficiency.
  Negative powers return the reciprocal.

  ### Arguments

  * `n` is an integer exponent.

  ### Returns

  * An integer for non-negative exponents.

  * A float for negative exponents.

  ### Examples

      iex> Localize.Utils.Math.power_of_10(0)
      1

      iex> Localize.Utils.Math.power_of_10(3)
      1000

      iex> Localize.Utils.Math.power_of_10(-1)
      0.1

  """
  @spec power_of_10(integer()) :: number()
  def power_of_10(n) when is_integer(n) and n >= 0 and n <= 326 do
    elem(@powers_of_10, n)
  end

  def power_of_10(n) when n > 326 do
    Integer.pow(10, n)
  end

  def power_of_10(n) when n < -308 do
    :math.pow(10.0, n)
  end

  def power_of_10(n) when n < 0 do
    1 / power_of_10(abs(n))
  end

  @doc """
  Raises one number to an exponent.

  Delegates to `power/2`.

  ### Arguments

  * `n` is the base number.

  * `m` is the exponent.

  ### Returns

  * The result of `n` raised to the power `m`.

  """
  defdelegate pow(n, m), to: __MODULE__, as: :power

  @doc """
  Returns a tuple representing a number in normalized form with
  the mantissa in the range `1 <= |m| < 10` and a base 10 exponent.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  ### Returns

  * A tuple `{mantissa, exponent}` where the mantissa has the
    number's sign, lies in the range `1 <= |m| < 10` and, times
    ten to the exponent, is the number. Zero is a zero mantissa
    at exponent zero. The mantissa of an integer is a float; that
    of a float or a `Decimal` is the same type as the number.

  ### Examples

      iex> Localize.Utils.Math.coef_exponent(Decimal.new(465))
      {Decimal.new("4.65"), 2}

      iex> Localize.Utils.Math.coef_exponent(Decimal.new("-0.00123"))
      {Decimal.new("-1.23"), -3}

  """
  # An integer should be returned as a float mantissa
  @spec coef_exponent(number_or_decimal) :: {number_or_decimal, integer}
  def coef_exponent(number) when is_integer(number) do
    {mantissa_digits, exponent} = coef_exponent_digits(number)
    {Digits.to_float(mantissa_digits), exponent}
  end

  # All other numbers are returned as the same type as the parameter
  def coef_exponent(number) do
    {mantissa_digits, exponent} = coef_exponent_digits(number)
    {Digits.to_number(mantissa_digits, number), exponent}
  end

  @doc """
  Returns a tuple representing a number in normalized form with
  the mantissa as a `Digits.t` tuple and a base 10 exponent.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  ### Returns

  * A tuple `{digits_tuple, exponent}` where `digits_tuple` is of
    the form `{digit_list, place, sign}`.

  """
  @spec coef_exponent_digits(number_or_decimal) :: {Digits.t(), integer()}
  def coef_exponent_digits(number) do
    {digits, place, sign} = Digits.to_digits(number)
    {{digits, 1, sign}, place - 1}
  end

  @doc """
  Calculates the square root of a number.

  For `Decimal` input the result is the nearest number of the precision of
  the current process' `Decimal.Context` (see `Decimal.Context.get/0`). The
  Decimal 2.x default is 28 digits; the IEEE 754 decimal128 default in
  Decimal 3.0 is 34. Set a different precision with `Decimal.Context.set/1`
  or `Decimal.Context.with/2` to change the result's precision.

  Integer and float inputs are delegated to `:math.sqrt/1`.

  ### Arguments

  * `number` is the number whose square root is to be calculated. May be an
    integer, a float, or a `t:Decimal.t/0`.

  * `precision` was the convergence threshold of an earlier method and has
    no effect: the result always has the precision of the context.

  ### Returns

  * A `t:Decimal.t/0` rounded to the current `Decimal.Context` precision when
    `number` is a `t:Decimal.t/0`. The root of NaN is NaN and of infinity is
    infinity.

  * A float when `number` is an integer or float.

  A negative number raises an exception.

  ### Examples

      iex> Localize.Utils.Math.sqrt(Decimal.new(9))
      Decimal.new("3")

      iex> Decimal.Context.with(%{Decimal.Context.get() | precision: 28}, fn ->
      ...>   Localize.Utils.Math.sqrt(Decimal.new("9.869"))
      ...> end)
      Decimal.new("3.141496458696078173887197038")

  """
  @spec sqrt(number_or_decimal(), number_or_decimal() | nil) :: float() | Decimal.t()
  def sqrt(number, precision \\ nil)

  def sqrt(%Decimal{} = number, _precision) do
    root(number, 2)
  end

  def sqrt(number, _precision) do
    :math.sqrt(number)
  end

  @doc """
  Calculates the nth root of a number.

  ### Arguments

  * `number` is an integer, a float or a `t:Decimal.t/0`.

  * `nth` is a positive integer.

  ### Returns

  * A `t:Decimal.t/0` rounded to the current `Decimal.Context` precision when
    `number` is a `t:Decimal.t/0`. The root of NaN is NaN and of infinity is
    infinity.

  * A float when `number` is an integer or float.

  An odd root has the sign of the number, and an even root of a negative
  number raises an exception.

  ### Examples

      iex> Localize.Utils.Math.root(Decimal.new(8), 3)
      Decimal.new("2")

      iex> Localize.Utils.Math.root(64, 3)
      4.0

  """
  @spec root(number_or_decimal(), pos_integer()) :: float() | Decimal.t()
  def root(%Decimal{coef: :NaN} = number, nth) when is_integer(nth) and nth > 0 do
    number
  end

  def root(%Decimal{coef: 0}, nth) when is_integer(nth) and nth > 0 do
    Decimal.new(0)
  end

  def root(%Decimal{sign: -1} = number, nth)
      when is_integer(nth) and nth > 0 and rem(nth, 2) == 0 do
    raise ArgumentError, "bad argument in arithmetic expression #{inspect(number)}"
  end

  def root(%Decimal{coef: :inf} = number, nth) when is_integer(nth) and nth > 0 do
    number
  end

  def root(%Decimal{} = number, nth) when is_integer(nth) and nth > 0 do
    root_to_precision(number, nth, Decimal.Context.get().precision)
  end

  def root(number, 2) when is_number(number) do
    :math.sqrt(number)
  end

  def root(number, nth)
      when is_number(number) and number < 0 and is_integer(nth) and rem(nth, 2) == 1 do
    -root(-number, nth)
  end

  # The root of zero is zero with its sign, as `:math.sqrt/1` has it.
  def root(number, nth) when is_float(number) and number == 0 and is_integer(nth) and nth > 0 do
    number
  end

  def root(number, nth) when is_number(number) and is_integer(nth) and nth > 0 do
    number
    |> :math.pow(1 / nth)
    |> refine_root(number, nth)
  end

  # The root of a finite `Decimal` that is not zero, and is positive where
  # `nth` is even, to a precision that is not the caller's `Decimal.Context`.
  @doc false
  @spec root_to_precision(Decimal.t(), pos_integer(), pos_integer()) :: Decimal.t()
  def root_to_precision(%Decimal{sign: sign, coef: coef, exp: exp}, nth, precision) do
    {root_coef, root_exp} = decimal_root(coef, exp, nth, precision)
    Decimal.new(sign, root_coef, root_exp)
  end

  # `1 / nth` is not a float, so the power gives 3.9999999999999996 for the
  # cube root of 64, and a step of Newton's method corrects its last digit.
  # The error grows smaller with `nth`, and a high root needs no step.
  defp refine_root(root, number, nth) when number > 0 and nth <= @max_refined_root do
    root - (root - number / :math.pow(root, nth - 1)) / nth
  end

  defp refine_root(root, _number, _nth) do
    root
  end

  # The root of `coef * 10^exp`, by Newton's method on integers of a few
  # digits more than the precision, so that neither the float range nor the
  # exponent range of the context limits it. The digits lost in the power
  # grow with `nth`, and so do the digits added.
  defp decimal_root(coef, exp, nth, precision) do
    lost_digits = Digits.number_of_digits(nth)
    working_digits = precision + lost_digits + 6
    number = leading_digits({coef, exp}, working_digits)

    number
    |> estimated_root(nth)
    |> newton_root(number, nth, @estimate_digits, lost_digits, working_digits)
    |> nearest_digits(precision)
    |> strip_zeros(Integer.floor_div(exp, nth))
  end

  # The root to about the 15 digits of a float, from the logarithm.
  defp estimated_root({coef, exp} = number, nth) do
    {significand, _exp} = leading_digits(number, @estimate_digits + 1)
    leading_exponent = exp + Digits.number_of_digits(coef) - 1
    root_exponent = Integer.floor_div(leading_exponent, nth)
    remainder = leading_exponent - root_exponent * nth

    fraction = :math.log10(significand) - Digits.number_of_digits(significand) + 1
    root = :math.pow(10.0, (remainder + fraction) / nth)

    {Kernel.round(root * @estimate_scale), root_exponent - @estimate_digits}
  end

  # Each step gives twice the correct digits, less those lost in the power.
  defp newton_root(root, _number, _nth, correct_digits, _lost_digits, working_digits)
       when correct_digits >= working_digits do
    root
  end

  defp newton_root({coef, exp} = root, number, nth, correct_digits, lost_digits, working_digits) do
    scale = Integer.pow(10, working_digits)
    ratio = scaled_ratio(number, digits_power(root, nth, working_digits), working_digits)
    correction = Kernel.div(coef * scale * (ratio - scale), nth * scale)
    next_root = leading_digits({coef * scale + correction, exp - working_digits}, working_digits)
    next_digits = Kernel.max(2 * correct_digits - lost_digits, correct_digits + 1)

    newton_root(next_root, number, nth, next_digits, lost_digits, working_digits)
  end

  # number_1 / number_2, which is close to one, times 10^digits.
  defp scaled_ratio({coef_1, exp_1}, {coef_2, exp_2}, digits) do
    shift = exp_1 - exp_2 + digits

    if shift < 0 do
      Kernel.div(coef_1, coef_2 * Integer.pow(10, -shift))
    else
      Kernel.div(coef_1 * Integer.pow(10, shift), coef_2)
    end
  end

  defp digits_power(number, 1, _digits) do
    number
  end

  defp digits_power(number, n, digits) when rem(n, 2) == 0 do
    number
    |> digits_product(number, digits)
    |> digits_power(Kernel.div(n, 2), digits)
  end

  defp digits_power(number, n, digits) do
    number
    |> digits_power(n - 1, digits)
    |> digits_product(number, digits)
  end

  defp digits_product({coef_1, exp_1}, {coef_2, exp_2}, digits) do
    leading_digits({coef_1 * coef_2, exp_1 + exp_2}, digits)
  end

  defp leading_digits({coef, exp} = number, digits) do
    surplus = Digits.number_of_digits(coef) - digits

    if surplus > 0 do
      {Kernel.div(coef, Integer.pow(10, surplus)), exp + surplus}
    else
      number
    end
  end

  defp nearest_digits({coef, exp} = number, digits) do
    surplus = Digits.number_of_digits(coef) - digits

    if surplus > 0 do
      divisor = Integer.pow(10, surplus)
      {Kernel.div(coef + Kernel.div(divisor, 2), divisor), exp + surplus}
    else
      number
    end
  end

  # A root that ends in zeros is written without them, down to the exponent
  # of the number divided by `nth`: 3 for 9, 10 for 100 and 1E+2 for 1E+4.
  defp strip_zeros({coef, exp}, exponent) when exp < exponent and rem(coef, 10) == 0 do
    strip_zeros({Kernel.div(coef, 10), exp + 1}, exponent)
  end

  defp strip_zeros(number, _exponent) do
    number
  end

  @doc """
  Returns the list of valid rounding modes.

  ### Returns

  * A list of rounding mode atoms.

  """
  def rounding_modes do
    @rounding_modes
  end

  @doc """
  Rounds a number to an arbitrary precision using one of several
  rounding algorithms.

  Rounding algorithms are based on the definitions given in IEEE 754,
  but also include two additional options.

  ### Arguments

  * `number` is a float, integer, or Decimal.

  * `places` is an integer number of decimal places to round to.
    Default is `0`.

  * `mode` is the rounding mode to be applied. Default is `:half_even`.

  ### Rounding modes

  Directed roundings:

  * `:down` - Round towards 0 (truncate).

  * `:up` - Round away from 0.

  * `:ceiling` - Round toward positive infinity.

  * `:floor` - Round toward negative infinity.

  Round to nearest:

  * `:half_even` - Round to nearest value; tiebreak rounds towards
    the nearest even value. This is the default for IEEE binary
    floating-point.

  * `:half_up` - Round to nearest value; tiebreak rounds away from 0.

  * `:half_down` - Round to nearest value; tiebreak rounds towards 0.

  ### Returns

  * The rounded number.

  ### Example

      iex> Localize.Utils.Math.round(1.5, 0, :half_even)
      2.0

  """
  def round(number, places \\ 0, mode \\ :half_even)

  def round(%Decimal{} = number, places, mode) do
    Localize.Utils.Decimal.round(number, places, mode)
  end

  # An integer is already whole at zero or more places.
  def round(number, places, _mode)
      when is_integer(number) and is_integer(places) and places >= 0 do
    number
  end

  def round(number, places, mode) when is_integer(number) do
    number
    |> Decimal.new()
    |> Localize.Utils.Decimal.round(places, mode)
    |> whole_number()
  end

  def round(number, places, _mode)
      when is_float(number) and is_integer(places) and places > @max_meaningful_decimal_places do
    number
  end

  def round(number, places, mode) when is_float(number) do
    number
    |> Digits.to_digits()
    |> round_digits(%{decimals: places, rounding: mode})
    |> Digits.to_number(number)
  end

  # A Decimal rounded to fewer than zero places has a positive exponent.
  defp whole_number(%Decimal{sign: sign, coef: coef, exp: exp}) when exp >= 0 do
    sign * coef * Integer.pow(10, exp)
  end

  @doc false
  # The fraction digit step of number formatting. `number` is rounded to
  # `maximum` fraction digits with `mode` (an integer, or any number when
  # `maximum` is `nil`, is left as it is), a `Decimal` loses the trailing
  # zeros rounding leaves, and the digits are split at the point by
  # `Digits.to_tuple/1`. The fraction is padded with zeros up to `minimum`
  # digits, except that an empty fraction stays empty when
  # `strip_if_integer?` is true (ECMA-402 `trailingZeroDisplay:
  # "stripIfInteger"`).
  def fraction_digits(number, maximum, minimum, mode, strip_if_integer?) do
    {integer, fraction, sign} =
      number
      |> round_fraction(maximum, mode)
      |> Digits.to_tuple()

    {integer, pad_fraction(fraction, minimum, strip_if_integer?), sign}
  end

  defp round_fraction(number, _maximum, _mode) when is_integer(number) do
    number
  end

  defp round_fraction(number, nil, _mode) do
    number
  end

  defp round_fraction(%Decimal{} = number, maximum, mode) do
    number
    |> round(maximum, mode)
    |> Localize.Utils.Decimal.reduce()
  end

  defp round_fraction(number, maximum, mode) do
    round(number, maximum, mode)
  end

  defp pad_fraction([], _minimum, true) do
    []
  end

  defp pad_fraction(fraction, minimum, _strip_if_integer?) do
    Digits.pad_fraction(fraction, minimum, 0)
  end

  @doc false
  def round_scientific(number, places, mode) when is_float(number) do
    number
    |> Digits.to_digits()
    |> round_digits(%{scientific: places, rounding: mode})
    |> Digits.to_number(number)
  end

  # The next function heads operate on decomposed numbers returned
  # by Digits.to_digits.

  # scientific/decimal rounding are the same, we are just varying which
  # digit we start counting from to find our rounding point
  defp round_digits(digits_t, options)

  # Passing true for decimal places avoids rounding and uses whatever is necessary
  defp round_digits(digits_t, %{scientific: true}) do
    digits_t
  end

  defp round_digits(digits_t, %{decimals: true}) do
    digits_t
  end

  # The rounding point falls at or before the first significant digit
  # (`dp + place <= 0`, e.g. 0.4 rounded to 0 places, or 0.06 rounded
  # to 1 place). Pad the digit list with leading zeros so the general
  # rounding path sees a kept digit at the rounding point and the first
  # significant digit as the tie-decider. The result is either zero or
  # a carry up to 10^-dp (0.6 rounded to 0 places is 1; 0.06 rounded
  # to 1 place is 0.1).
  defp round_digits({digits, place, sign}, %{decimals: dp} = options) when dp + place <= 0 do
    pad = 1 - dp - place
    padded_digits_t = {List.duplicate(0, pad) ++ digits, place + pad, sign}
    do_round(padded_digits_t, 0, options)
  end

  defp round_digits({_, place, _} = digits_t, %{decimals: dp} = options) do
    do_round(digits_t, dp + place - 1, options)
  end

  defp round_digits(digits_t, %{scientific: dp} = options) do
    do_round(digits_t, dp, options)
  end

  defp do_round({digits, place, sign}, round_at, %{rounding: rounding}) do
    case round_digit_list(digits, round_at, sign == 1, rounding) do
      {rounded, true} -> {rounded, place + 1, sign}
      {rounded, false} -> {rounded, place, sign}
    end
  end

  @doc false
  # Keeps the digits up to and including the one at index `round_at`, and
  # adds one in the last kept place when the mode chooses the neighbour
  # away from zero. Returns the kept digits and whether a carry added a
  # new leading digit.
  @spec round_digit_list([0..9], integer(), boolean(), atom()) :: {[0..9], boolean()}
  def round_digit_list(digits, round_at, positive, mode) do
    {reversed_kept, discarded} = split_digits(digits, round_at + 1, [])
    round_kept(reversed_kept, discarded, positive, mode)
  end

  # Takes `count` digits off the front, kept in reverse.
  defp split_digits(digits, count, reversed) when count <= 0 do
    {reversed, digits}
  end

  defp split_digits([], _count, reversed) do
    {reversed, []}
  end

  defp split_digits([digit | digits], count, reversed) do
    split_digits(digits, count - 1, [digit | reversed])
  end

  defp round_kept([least_sig | _kept] = reversed_kept, [tie | rest], positive, mode) do
    if increment?(positive, least_sig, tie, rest, mode) do
      {incremented, carried} = increment_reversed(reversed_kept)
      {reverse_digits(incremented, []), carried}
    else
      {reverse_digits(reversed_kept, []), false}
    end
  end

  defp round_kept(reversed_kept, _discarded, _positive, _mode) do
    {reverse_digits(reversed_kept, []), false}
  end

  # Adds one to digits held least significant first, carrying through
  # nines; a carry past the last digit adds a new leading 1.
  defp increment_reversed([9 | digits]) do
    {incremented, carried} = increment_reversed(digits)
    {[0 | incremented], carried}
  end

  defp increment_reversed([digit | digits]) do
    {[digit + 1 | digits], false}
  end

  defp increment_reversed([]) do
    {[1], true}
  end

  defp reverse_digits([], reversed) do
    reversed
  end

  defp reverse_digits([digit | digits], reversed) do
    reverse_digits(digits, [digit | reversed])
  end

  @doc """
  Converts a float to a rational number `{numerator, denominator}`.

  The float is read as the decimal `Localize.Utils.Float.to_decimal/1` gives for it,
  and that value is expanded as a continued fraction in exact integer
  arithmetic. When `:max_iterations` stops the expansion, the result is
  the nearer of the last convergent p⁄q and the ratio (p + p0)⁄(q + q0)
  it makes with the convergent before it; when `:max_denominator` stops
  it, the nearest of the ratios between the last two convergents whose
  denominator the limit allows. Either way the result is never farther
  from the value than the last convergent the limits reach.

  ### Arguments

  * `x` is any float or integer.

  * `options` is a keyword list of options.

  ### Options

  * `:max_iterations` is the maximum number of continued fraction terms.
    The default is 20.

  * `:epsilon` is the tolerance: the expansion stops once the fraction
    left over is smaller than it, and a number nearer zero than it is
    `{0, 1}`. The default is `1.0e-10`.

  * `:max_denominator` is the largest denominator allowed. The default is
    `nil`, meaning no limit.

  ### Returns

  * A tuple `{numerator, denominator}` with no common factor and a
    positive denominator.

  ### Examples

      iex> Localize.Utils.Math.float_to_ratio(0.75)
      {3, 4}

      iex> Localize.Utils.Math.float_to_ratio(3.14159, max_iterations: 5)
      {9563, 3044}

      iex> Localize.Utils.Math.float_to_ratio(3.14159, max_denominator: 10)
      {22, 7}

  """
  def float_to_ratio(x, options \\ []) do
    max_iterations = Keyword.get(options, :max_iterations, 20)
    epsilon = Keyword.get(options, :epsilon, 1.0e-10)
    max_denominator = Keyword.get(options, :max_denominator)

    {numerator, denominator} = exact_fraction(x)
    {epsilon_numerator, epsilon_denominator} = exact_fraction(epsilon)

    rational_ratio(
      {numerator, denominator},
      max_iterations,
      {epsilon_numerator, epsilon_denominator},
      max_denominator
    )
  end

  # A float as the fraction its shortest decimal is, and an integer as
  # itself over one.
  defp exact_fraction(number) when is_integer(number) do
    {number, 1}
  end

  defp exact_fraction(number) when is_float(number) do
    %Decimal{sign: sign, coef: coef, exp: exp} = Localize.Utils.Float.to_decimal(number)

    if exp >= 0 do
      {sign * coef * Integer.pow(10, exp), 1}
    else
      {sign * coef, Integer.pow(10, -exp)}
    end
  end

  @doc false
  # The ratio `float_to_ratio/2` chooses for the fraction
  # numerator ⁄ denominator, with a positive denominator, the most terms
  # of its continued fraction, the tolerance as a fraction and the largest
  # denominator or `nil`. A number within the tolerance of zero, or one
  # allowed no term, is 0⁄1.
  @spec rational_ratio(
          {integer(), pos_integer()},
          integer(),
          {integer(), pos_integer()},
          pos_integer() | nil
        ) :: {integer(), pos_integer()}
  def rational_ratio(
        {numerator, denominator},
        iterations,
        {epsilon_numerator, epsilon_denominator},
        limit
      ) do
    if iterations < 1 or abs(numerator) * epsilon_denominator < epsilon_numerator * denominator do
      {0, 1}
    else
      expansion =
        expansion(
          {numerator, denominator},
          iterations,
          {epsilon_numerator, epsilon_denominator},
          limit
        )

      chosen_ratio(expansion, {numerator, denominator}, limit)
    end
  end

  @doc false
  # The continued fraction of numerator ⁄ denominator, followed term by
  # term in integers until the fraction left over is below the tolerance,
  # no term is left, or the next convergent's denominator would exceed the
  # limit. Returns the last convergent `{p, q}`, the one before it
  # `{p0, q0}`, the fraction left `{rest, whole}` and the terms not used:
  # `{:done, p, q, p0, q0, rest, whole, left}`, or
  # `{:limited, p, q, p0, q0, next_term, rest, whole}` when the limit
  # stopped it.
  @spec expansion(
          {integer(), pos_integer()},
          pos_integer(),
          {integer(), pos_integer()},
          pos_integer() | nil
        ) ::
          tuple()
  def expansion({numerator, denominator}, iterations, epsilon, limit) do
    {term, rest} = floor_parts(numerator, denominator)
    expand(rest, denominator, {term, 1, 1, 0}, iterations - 1, epsilon, limit)
  end

  defp expand(
         rest,
         whole,
         {p, q, p0, q0},
         left,
         {epsilon_numerator, epsilon_denominator} = epsilon,
         limit
       ) do
    if rest == 0 or left < 1 or rest * epsilon_denominator < epsilon_numerator * whole do
      {:done, p, q, p0, q0, rest, whole, left}
    else
      term = Kernel.div(whole, rest)
      next_q = term * q + q0

      if not is_nil(limit) and next_q > limit do
        {:limited, p, q, p0, q0, term, rest, whole}
      else
        expand(rem(whole, rest), rest, {term * p + p0, next_q, p, q}, left - 1, epsilon, limit)
      end
    end
  end

  # The floor of numerator ⁄ denominator and what is left, from zero up to
  # the denominator.
  defp floor_parts(numerator, denominator) do
    quotient = Kernel.div(numerator, denominator)
    remainder = rem(numerator, denominator)

    if remainder < 0 do
      {quotient - 1, remainder + denominator}
    else
      {quotient, remainder}
    end
  end

  @doc false
  # The ratio chosen from where the expansion stopped. When the terms ran
  # out with a fraction left, the number lies between the last convergent
  # p ⁄ q and (p + p0) ⁄ (q + q0), and the nearer of the two is chosen, the
  # convergent when they are as near and the other when its denominator is
  # over the limit. When the limit stopped it, the nearest of the last
  # convergent and the semi-convergents k·p + p0 over k·q + q0, for k from
  # 1 to the most the limit allows below the next term, is chosen; of
  # equally near ratios the one with the larger k. Otherwise the last
  # convergent is chosen.
  @spec chosen_ratio(tuple(), {integer(), pos_integer()}, pos_integer() | nil) ::
          {integer(), pos_integer()}
  def chosen_ratio({:done, p, q, p0, q0, rest, _whole, left}, fraction, limit)
      when rest > 0 and left < 1 do
    if within_limit?(q + q0, limit) and nearer?({p + p0, q + q0}, {p, q}, fraction) do
      {p + p0, q + q0}
    else
      {p, q}
    end
  end

  def chosen_ratio({:done, p, q, _p0, _q0, _rest, _whole, _left}, _fraction, _limit) do
    {p, q}
  end

  def chosen_ratio({:limited, p, q, p0, q0, term, _rest, _whole}, fraction, limit) do
    most = min(Kernel.div(limit - q0, q), term - 1)
    nearest_semi_convergent(1, most, {p, q, p0, q0}, fraction, {p, q})
  end

  defp nearest_semi_convergent(k, most, {p, q, p0, q0} = convergents, fraction, best)
       when k <= most do
    candidate = {k * p + p0, k * q + q0}

    if no_farther?(candidate, best, fraction) do
      nearest_semi_convergent(k + 1, most, convergents, fraction, candidate)
    else
      nearest_semi_convergent(k + 1, most, convergents, fraction, best)
    end
  end

  defp nearest_semi_convergent(_k, _most, _convergents, _fraction, best) do
    best
  end

  defp within_limit?(_denominator, nil) do
    true
  end

  defp within_limit?(denominator, limit) do
    denominator <= limit
  end

  defp nearer?(ratio, best, fraction) do
    not no_farther?(best, ratio, fraction)
  end

  # Whether p ⁄ q is no farther from numerator ⁄ denominator than
  # best_p ⁄ best_q, compared exactly.
  defp no_farther?({p, q}, {best_p, best_q}, {numerator, denominator}) do
    abs(numerator * q - p * denominator) * best_q <=
      abs(numerator * best_q - best_p * denominator) * q
  end

  @doc """
  Calculates convergents (rational approximations) from continued
  fraction coefficients.

  ### Arguments

  * `coefficients` is a list of continued fraction coefficients.

  ### Returns

  * A list of `{numerator, denominator}` tuples.

  ### Example

      iex> Localize.Utils.Math.convergents([3, 7, 15, 1])
      [{333, 106}, {355, 113}, {22, 7}, {333, 106}, {3, 1}, {22, 7}]

  """
  def convergents([]) do
    []
  end

  def convergents([a0]) do
    [{a0, 1}]
  end

  def convergents([a0, a1 | rest]) do
    initial = [{a0, 1}, {a0 * a1 + 1, a1}]

    rest
    |> Enum.with_index(2)
    |> Enum.reduce(initial, fn {a, _idx}, [prev, curr | _] = acc ->
      {p_prev, q_prev} = prev
      {p_curr, q_curr} = curr

      p_next = a * p_curr + p_prev
      q_next = a * q_curr + q_prev

      [{p_curr, q_curr}, {p_next, q_next} | acc]
    end)
  end

  @doc """
  Calculates the error between a float and a rational approximation.

  ### Arguments

  * `original` is the original float.

  * `{numerator, denominator}` is the approximate ratio.

  ### Returns

  * The absolute error as a float.

  ### Example

      iex> Localize.Utils.Math.approximation_error(0.75, {3, 4})
      0.0

  """
  def approximation_error(original, {numerator, denominator}) do
    abs(original - numerator / denominator)
  end

  #
  # Helper functions for round/2-3
  #
  @doc false
  # Whether rounding increments the least significant kept digit: the
  # mode's choice between the two neighbours of the value, decided by how
  # the discarded digits, `tie` and then `rest`, compare with half a unit
  # in the kept place.
  @spec increment?(boolean(), 0..9, 0..9, [0..9], atom()) :: boolean()
  def increment?(positive, least_sig, tie, rest, mode) do
    rounds_away?(mode, positive, least_sig, discarded(tie, rest))
  end

  defp discarded(0, rest) do
    if zero_digits?(rest) do
      :exact
    else
      :below_half
    end
  end

  defp discarded(5, rest) do
    if zero_digits?(rest) do
      :half
    else
      :above_half
    end
  end

  defp discarded(tie, _rest) when tie < 5 do
    :below_half
  end

  defp discarded(_tie, _rest) do
    :above_half
  end

  defp zero_digits?([]) do
    true
  end

  defp zero_digits?([0 | rest]) do
    zero_digits?(rest)
  end

  defp zero_digits?([_digit | _rest]) do
    false
  end

  # Directed rounding towards zero, and an exact value, never increment.
  defp rounds_away?(:down, _positive, _least_sig, _discarded) do
    false
  end

  defp rounds_away?(_mode, _positive, _least_sig, :exact) do
    false
  end

  # Directed rounding away from zero, towards +infinity and towards -infinity.
  defp rounds_away?(:up, _positive, _least_sig, _discarded) do
    true
  end

  defp rounds_away?(:ceiling, positive, _least_sig, _discarded) do
    positive
  end

  defp rounds_away?(:floor, positive, _least_sig, _discarded) do
    not positive
  end

  # Round to nearest, a tie away from zero, towards zero, or to even.
  defp rounds_away?(:half_up, _positive, _least_sig, discarded) do
    discarded == :half or discarded == :above_half
  end

  defp rounds_away?(:half_down, _positive, _least_sig, discarded) do
    discarded == :above_half
  end

  defp rounds_away?(:half_even, _positive, least_sig, :half) do
    rem(least_sig, 2) == 1
  end

  defp rounds_away?(:half_even, _positive, _least_sig, discarded) do
    discarded == :above_half
  end

  # The integer a Decimal's coefficient and exponent name, when its fraction
  # digits are all zero.
  defp decimal_integer(sign, coef, exp) when exp >= 0 do
    {:ok, sign * coef * ten_to_the(exp)}
  end

  defp decimal_integer(sign, coef, exp) do
    scale = ten_to_the(-exp)

    if rem(coef, scale) == 0 do
      {:ok, sign * Kernel.div(coef, scale)}
    else
      :error
    end
  end

  # Ten to a non-negative power, by squaring, for `decimal_integer/3`.
  # The proofs of `within/2` unfold it for every exponent.
  defp ten_to_the(0) do
    1
  end

  defp ten_to_the(exponent) when rem(exponent, 2) == 0 do
    half = ten_to_the(Kernel.div(exponent, 2))
    half * half
  end

  defp ten_to_the(exponent) do
    10 * ten_to_the(exponent - 1)
  end

  defp decimal_sign(number) when number < 0 do
    -1
  end

  defp decimal_sign(_number) do
    1
  end
end
