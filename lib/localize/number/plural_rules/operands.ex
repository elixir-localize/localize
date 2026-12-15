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
  # rounded to `rounding` fraction digits, as ICU and ECMA-402 read a
  # floating-point number: 1.0 has the operands of "1" and 1.5 those of
  # "1.5". A float shows no trailing zeros, so v = w and f = t.
  @spec from_float(float(), pos_integer()) :: t()
  def from_float(number, rounding) when is_float(number) do
    {i, _v, w, _f, t} =
      number
      |> abs()
      |> Float.round(rounding)
      |> Decimal.from_float()
      |> from_decimal()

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
