defmodule Localize.Unit.Arithmetic do
  @moduledoc false

  # Arithmetic on unit values, each an integer, a float or a Decimal, that
  # returns `{:ok, value}` or `{:error, exception}` and never raises.
  #
  # A float operation whose result would pass the float range raises, and
  # so does turning an integer past that range into a float, so each float
  # operation is checked against the range first. Where it would pass it,
  # the operation is done in Decimal, to Decimal's 34 significant digits,
  # and the result is a Decimal. Two integers add, subtract and multiply
  # exactly as integers.
  #
  # Decimal turns a result past its own exponent range, ±6144, into
  # infinity. A finite result from finite operands that comes back infinite
  # is an error here, never an infinity the operands did not hold.
  #
  # Decimal raises where IEEE 754 gives NaN: infinity minus infinity,
  # infinity times zero, zero over zero and infinity over infinity, and for
  # a nonzero number over zero. Those, and division by zero for every
  # type, are errors here. NaN passes through every operation, as Decimal
  # passes it.

  @max_float 1.797_693_134_862_315_7e308
  @max_float_integer trunc(@max_float)
  @max_float_decimal Decimal.from_float(@max_float)
  @min_float_decimal Decimal.from_float(2.225_073_858_507_201_4e-308)

  @type value :: integer() | float() | Decimal.t()

  @spec add(value(), value()) :: {:ok, value()} | {:error, Exception.t()}
  def add(number_1, number_2) when is_integer(number_1) and is_integer(number_2) do
    {:ok, number_1 + number_2}
  end

  def add(number_1, number_2) do
    if floats?(number_1, number_2) and sum_fits?(number_1, number_2) do
      {:ok, number_1 + number_2}
    else
      decimal_add(to_decimal(number_1), to_decimal(number_2))
    end
  end

  @spec sub(value(), value()) :: {:ok, value()} | {:error, Exception.t()}
  def sub(number_1, number_2) when is_integer(number_1) and is_integer(number_2) do
    {:ok, number_1 - number_2}
  end

  def sub(number_1, number_2) do
    if floats?(number_1, number_2) and sum_fits?(number_1, -number_2) do
      {:ok, number_1 - number_2}
    else
      decimal_sub(to_decimal(number_1), to_decimal(number_2))
    end
  end

  @spec mult(value(), value()) :: {:ok, value()} | {:error, Exception.t()}
  def mult(number_1, number_2) when is_integer(number_1) and is_integer(number_2) do
    {:ok, number_1 * number_2}
  end

  def mult(number_1, number_2) do
    if floats?(number_1, number_2) and
         (abs(number_2) <= 1.0 or abs(number_1) <= @max_float / abs(number_2)) do
      {:ok, number_1 * number_2}
    else
      decimal_mult(to_decimal(number_1), to_decimal(number_2))
    end
  end

  @spec divide(value(), value()) :: {:ok, value()} | {:error, Exception.t()}
  def divide(_number_1, number_2) when is_number(number_2) and number_2 == 0 do
    {:error, division_by_zero(number_2)}
  end

  def divide(_number_1, %Decimal{coef: 0} = number_2) do
    {:error, division_by_zero(number_2)}
  end

  def divide(number_1, number_2) do
    if floats?(number_1, number_2) and
         (abs(number_2) >= 1.0 or abs(number_1) <= @max_float * abs(number_2)) do
      {:ok, number_1 / number_2}
    else
      decimal_divide(to_decimal(number_1), to_decimal(number_2))
    end
  end

  @spec invert(value()) :: {:ok, value()} | {:error, Exception.t()}
  def invert(number) do
    divide(1, number)
  end

  # A whole power by repeated squaring, exact for integers and a Decimal
  # past the float range. A number below 1 is inverted before it is raised
  # to a negative power and any other after, so that no power on the way
  # falls below the smallest float and becomes zero.
  @spec pow(value(), integer()) :: {:ok, value()} | {:error, Exception.t()}
  def pow(_number, 0) do
    {:ok, 1}
  end

  def pow(number, exponent) when exponent > 0 do
    raise_to(number, exponent)
  end

  def pow(number, exponent) do
    if below_one?(number) do
      with {:ok, inverse} <- invert(number) do
        raise_to(inverse, -exponent)
      end
    else
      with {:ok, power} <- raise_to(number, -exponent) do
        invert(power)
      end
    end
  end

  defp raise_to(number, 1) do
    {:ok, number}
  end

  defp raise_to(number, exponent) do
    with {:ok, root} <- raise_to(number, div(exponent, 2)),
         {:ok, square} <- mult(root, root) do
      if rem(exponent, 2) == 0 do
        {:ok, square}
      else
        mult(square, number)
      end
    end
  end

  defp below_one?(%Decimal{coef: coef}) when not is_integer(coef) do
    false
  end

  defp below_one?(%Decimal{} = decimal) do
    Decimal.compare(magnitude(decimal), 1) == :lt
  end

  defp below_one?(number) do
    abs(number) < 1
  end

  # The root of NaN is NaN and of infinity is infinity; an odd root keeps
  # the sign, and an even root of a negative number has no value. A number
  # a float holds takes its root as a float. One past the float range, or
  # too small for a normal float, takes it from its digits and exponent,
  # and the root is a float where it fits and a Decimal otherwise.
  @spec root(value(), pos_integer()) :: {:ok, value()} | {:error, Exception.t()}
  def root(%Decimal{coef: :NaN} = nan, _degree) do
    {:ok, nan}
  end

  def root(%Decimal{coef: :inf, sign: 1} = infinity, _degree) do
    {:ok, infinity}
  end

  def root(%Decimal{coef: :inf} = infinity, degree) when rem(degree, 2) == 1 do
    {:ok, infinity}
  end

  def root(number, degree) do
    if rem(degree, 2) == 0 and negative?(number) do
      {:error, Localize.Utils.Helpers.invalid_value(number, "a number that is not negative")}
    else
      {:ok, signed_root(number, degree)}
    end
  end

  defp negative?(%Decimal{sign: sign, coef: coef}) do
    sign == -1 and coef != 0
  end

  defp negative?(number) do
    number < 0
  end

  defp signed_root(number, degree) do
    magnitude = magnitude_root(number, degree)

    if negative?(number) do
      negate(magnitude)
    else
      magnitude
    end
  end

  defp magnitude_root(number, degree) do
    if float_root?(number) do
      :math.pow(abs(to_float(number)), 1.0 / degree)
    else
      decimal_root(magnitude(to_decimal(number)), degree)
    end
  end

  defp float_root?(%Decimal{coef: 0}) do
    true
  end

  defp float_root?(%Decimal{} = decimal) do
    magnitude = magnitude(decimal)

    Decimal.compare(magnitude, @max_float_decimal) != :gt and
      Decimal.compare(magnitude, @min_float_decimal) != :lt
  end

  defp float_root?(number) do
    float_range?(number)
  end

  # `Decimal.abs/1` rounds to the context, which turns a value past its
  # exponent range into infinity, so the sign is cleared on the struct.
  defp magnitude(%Decimal{} = decimal) do
    %{decimal | sign: 1}
  end

  # `decimal` is m × 10^(k × degree) with 1 ≤ m < 10^degree, so its root is
  # the float root of m times 10^k.
  defp decimal_root(%Decimal{coef: coef, exp: exp}, degree) do
    leading_exponent = exp + Localize.Utils.Digits.number_of_digits(coef) - 1
    k = Integer.floor_div(leading_exponent, degree)
    mantissa = Decimal.to_float(Decimal.new(1, coef, exp - k * degree))

    # The root's digits times 10^k, built on the struct, since
    # `Decimal.mult/2` would round a k past the context's range to infinity.
    %Decimal{coef: root_coef, exp: root_exp} =
      Localize.Utils.Float.to_decimal(:math.pow(mantissa, 1.0 / degree))

    root = Decimal.new(1, root_coef, root_exp + k)

    if float_root?(root) do
      Decimal.to_float(root)
    else
      root
    end
  end

  defp negate(%Decimal{} = decimal) do
    Decimal.negate(decimal)
  end

  defp negate(number) do
    -number
  end

  defp to_float(%Decimal{} = decimal) do
    Decimal.to_float(decimal)
  end

  defp to_float(number) do
    number / 1
  end

  # Numbers of opposite sign never sum past the float range.
  defp sum_fits?(number_1, number_2) do
    number_1 < 0 != number_2 < 0 or abs(number_1) <= @max_float - abs(number_2)
  end

  defp floats?(number_1, number_2) do
    float_range?(number_1) and float_range?(number_2)
  end

  defp float_range?(number) when is_float(number) do
    true
  end

  defp float_range?(number) when is_integer(number) do
    abs(number) <= @max_float_integer
  end

  defp float_range?(%Decimal{}) do
    false
  end

  defp decimal_add(
         %Decimal{coef: :inf, sign: sign_1},
         %Decimal{coef: :inf, sign: sign_2} = infinity
       )
       when sign_1 != sign_2 do
    {:error, undefined(infinity, "sum", "infinity")}
  end

  defp decimal_add(decimal_1, decimal_2) do
    within_range(Decimal.add(decimal_1, decimal_2), decimal_1, decimal_2)
  end

  defp decimal_sub(%Decimal{coef: :inf, sign: sign}, %Decimal{coef: :inf, sign: sign} = infinity) do
    {:error, undefined(infinity, "difference", "infinity")}
  end

  defp decimal_sub(decimal_1, decimal_2) do
    within_range(Decimal.sub(decimal_1, decimal_2), decimal_1, decimal_2)
  end

  defp decimal_mult(%Decimal{coef: :inf}, %Decimal{coef: 0} = zero) do
    {:error, undefined(zero, "product", "infinity")}
  end

  defp decimal_mult(%Decimal{coef: 0}, %Decimal{coef: :inf} = infinity) do
    {:error, undefined(infinity, "product", "zero")}
  end

  defp decimal_mult(decimal_1, decimal_2) do
    within_range(Decimal.mult(decimal_1, decimal_2), decimal_1, decimal_2)
  end

  defp decimal_divide(%Decimal{coef: :inf}, %Decimal{coef: :inf} = infinity) do
    {:error, undefined(infinity, "quotient", "infinity")}
  end

  defp decimal_divide(decimal_1, decimal_2) do
    within_range(Decimal.div(decimal_1, decimal_2), decimal_1, decimal_2)
  end

  # An infinite result from two finite operands passed Decimal's exponent
  # range, which is an error rather than the infinity Decimal gives.
  @spec within_range(Decimal.t(), Decimal.t(), Decimal.t()) ::
          {:ok, Decimal.t()} | {:error, Exception.t()}
  defp within_range(%Decimal{coef: :inf}, %Decimal{coef: coef_1} = decimal_1, %Decimal{
         coef: coef_2
       })
       when is_integer(coef_1) and is_integer(coef_2) do
    {:error,
     Localize.Utils.Helpers.invalid_value(
       decimal_1,
       "an operand whose result lies within the Decimal exponent range"
     )}
  end

  defp within_range(result, _decimal_1, _decimal_2) do
    {:ok, result}
  end

  defp to_decimal(%Decimal{} = decimal) do
    decimal
  end

  defp to_decimal(number) when is_integer(number) do
    Decimal.new(number)
  end

  defp to_decimal(number) when is_float(number) do
    Localize.Utils.Float.to_decimal(number)
  end

  defp division_by_zero(divisor) do
    Localize.Utils.Helpers.invalid_value(divisor, "a divisor that is not zero")
  end

  defp undefined(operand, operation, other) do
    Localize.Utils.Helpers.invalid_value(
      operand,
      "an operand whose #{operation} with #{other} is defined"
    )
  end
end
