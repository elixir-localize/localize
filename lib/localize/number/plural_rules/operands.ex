defmodule Localize.Number.PluralRule.Operands do
  @moduledoc false

  # The TR35 plural operands of a number, shared by the cardinal and ordinal
  # rules so that both read a number the same way. They are computed by
  # integer arithmetic on a Decimal's coefficient and exponent, which is
  # exact at any size: the Decimal library's own arithmetic rounds to its
  # context precision, and read its context on each of seven calls, which
  # cost a compact number most of its formatting (#67).
  #
  # TR35's n, the absolute value of the source, is not among them: every
  # rule compares n with integers, so a relation on n is compiled to its
  # equivalent on i and f (`Localize.Number.PluralRule.Transformer`), which
  # is exact at any size.
  #
  # * i — the integer digits of the absolute value.
  # * v — the count of visible fraction digits, with trailing zeros. Only a
  #   negative Decimal exponent contributes fraction digits; a positive
  #   exponent (e.g. `12e5`) is an integer with v = 0.
  # * w — the count of visible fraction digits, without trailing zeros:
  #   "1.03" has w = 2, "1.30" has w = 1.
  # * f — the visible fraction digits as an integer, with trailing zeros.
  # * t — the visible fraction digits as an integer, without trailing zeros.

  @typedoc "The i, v, w, f and t operands, in that order."
  @type t :: {
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer()
        }

  @doc false
  # The operands of an integer, which has no fraction digits.
  @spec from_integer(integer()) :: {non_neg_integer(), 0, 0, 0, 0}
  def from_integer(integer) when is_integer(integer) do
    {abs(integer), 0, 0, 0, 0}
  end

  @doc false
  # The operands of a Decimal, which keeps its visible fraction digits:
  # "1.0" has v = 1 and "1.50" has f = 50.
  @spec from_decimal(Decimal.t()) :: t()
  def from_decimal(%Decimal{coef: coef, exp: exp}) when is_integer(coef) do
    from_coefficient(coef, exp)
  end

  @doc false
  # The operands of the absolute value coef × 10^exp, given its coefficient
  # and exponent. A compact number "1.2c6" is the coefficient 12 with the
  # exponent −1 + 6, since TR35 shifts the decimal point before it reads
  # the operands.
  @spec from_coefficient(non_neg_integer(), integer()) :: t()
  def from_coefficient(coef, exp) do
    {i, v, f} = integer_and_fraction(coef, exp)
    {t, w} = without_trailing_zeros(f, v)

    {i, v, w, f, t}
  end

  @doc false
  # The operands of a float, read by its shortest round-trip digits once
  # those are rounded half-even to `rounding` fraction digits, as ICU and
  # ECMA-402 read a floating-point number: 1.0 has the operands of "1" and
  # 1.5 those of "1.5". The digits are rounded, not the binary value, which
  # lies to one side of most ties: 0.0095 is "0.01" to two digits, as the
  # number formatter writes it. A float shows no trailing zeros, so v = w
  # and f = t.
  @spec from_float(float(), pos_integer()) :: t()
  def from_float(number, rounding) when is_float(number) do
    number
    |> Localize.Utils.Float.to_decimal()
    |> rounded_operands(rounding)
  end

  @doc false
  # The operands of a finite `Decimal`'s magnitude rounded half-even to
  # `rounding` fraction digits, without the trailing zeros, as `from_float/2`
  # reads a float's shortest digits. Fewer fraction digits need no rounding.
  @spec rounded_operands(Decimal.t(), non_neg_integer()) :: t()
  def rounded_operands(%Decimal{coef: coef, exp: exp}, rounding) when exp >= -rounding do
    {i, _v, w, _f, t} = from_coefficient(coef, exp)
    {i, w, w, t, t}
  end

  def rounded_operands(%Decimal{coef: coef, exp: exp}, rounding) do
    {i, _v, w, _f, t} = from_coefficient(half_even(coef, power_of_10(-exp - rounding)), -rounding)
    {i, w, w, t, t}
  end

  @doc false
  # The integer digits of a Decimal's coefficient and exponent, its count of
  # fraction digits, and its fraction digits with their trailing zeros. A
  # positive exponent is an integer with no fraction digits.
  @spec integer_and_fraction(non_neg_integer(), integer()) ::
          {non_neg_integer(), non_neg_integer(), non_neg_integer()}
  def integer_and_fraction(coef, exp) when exp >= 0 do
    {coef * power_of_10(exp), 0, 0}
  end

  def integer_and_fraction(coef, exp) do
    scale = power_of_10(-exp)
    {div(coef, scale), -exp, rem(coef, scale)}
  end

  @doc false
  # A float as the Decimal of its shortest round-trip digits, with no
  # trailing zero: `Decimal.from_float/1` reads 1.0 as "1.0", whose visible
  # zero is not the float's.
  @spec shortest_decimal(float()) :: Decimal.t()
  def shortest_decimal(number) when is_float(number) do
    number
    |> Localize.Utils.Float.to_decimal()
    |> Localize.Utils.Decimal.reduce()
  end

  @doc false
  # The key of a number in a substitution map, which may carry exact values
  # (`%{0 => ..., 1 => ...}`) beside the plural categories: a whole value is
  # looked up as an integer, and any other as itself. NaN and ±Infinity are
  # no integer.
  @spec exact_key(number() | Decimal.t()) :: number() | Decimal.t()
  def exact_key(%Decimal{coef: coef} = number) when coef in [:NaN, :inf] do
    number
  end

  # A Decimal whose fraction digits are all zero is an integer: its integer
  # digits with its sign.
  def exact_key(%Decimal{sign: sign, coef: coef, exp: exp} = number) do
    case integer_and_fraction(coef, exp) do
      {integer, _fraction_digits, 0} -> sign * integer
      _fraction -> number
    end
  end

  def exact_key(number) do
    truncated = trunc(number)

    if truncated == number do
      truncated
    else
      number
    end
  end

  @doc false
  # The nearest integer to `coef / scale`, a tie to the even one.
  @spec half_even(non_neg_integer(), pos_integer()) :: non_neg_integer()
  def half_even(coef, scale) do
    quotient = div(coef, scale)
    remainder = rem(coef, scale)

    if 2 * remainder > scale or (2 * remainder == scale and rem(quotient, 2) == 1) do
      quotient + 1
    else
      quotient
    end
  end

  # t is f without its trailing zeros, and w is v less their count: "1.230"
  # has f = 230 and v = 3, so t = 23 and w = 2, and "1.1203" keeps the zero
  # inside its fraction, t = 1203 and w = 4. A zero fraction has neither.
  defp without_trailing_zeros(0, _v) do
    {0, 0}
  end

  defp without_trailing_zeros(f, v) when rem(f, 10) == 0 do
    without_trailing_zeros(div(f, 10), v - 1)
  end

  defp without_trailing_zeros(f, v) do
    {f, v}
  end

  # 10^exponent for a non-negative exponent, by squaring as `Integer.pow/2`
  # does but with `div/2` and `rem/2`, so that a law can unfold it.
  defp power_of_10(0) do
    1
  end

  defp power_of_10(exponent) when exponent > 0 and rem(exponent, 2) == 0 do
    half = power_of_10(div(exponent, 2))
    half * half
  end

  defp power_of_10(exponent) when exponent > 0 do
    10 * power_of_10(exponent - 1)
  end
end
