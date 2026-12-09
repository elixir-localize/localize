defmodule Localize.Unit.Conversion do
  @moduledoc """
  Converts numeric values between CLDR units of measure.

  Two units are convertible if they reduce to the same base unit.
  The conversion goes through the base unit:
  `source_value → base_value → target_value`.

  For simple units: `base_value = source_value * factor + offset`.
  For compound units (products and per-expressions), the total factor
  is the product of all component factors raised to their respective
  powers.

  """

  alias Localize.Unit.{BaseUnit, Parser}

  # The largest float, and the largest integer a float can hold. A float
  # operation whose result would pass it raises, so each float step of a
  # conversion is checked against it first.
  @max_float 1.797_693_134_862_315_7e308
  @max_float_integer trunc(@max_float)

  # The smallest normal float. A unit factor kept as a float stays between
  # it and the largest float, and as a Decimal outside them.
  @min_normal_float 2.225_073_858_507_201_4e-308
  @max_normal_decimal Decimal.from_float(@max_float)
  @min_normal_decimal Decimal.from_float(@min_normal_float)

  # Built-in special conversions compiled from CLDR data. These are
  # always available without requiring CustomRegistry registration.
  @built_in_special %{
    "beaufort" => {
      {Localize.Unit.Conversion.Beaufort, :forward},
      {Localize.Unit.Conversion.Beaufort, :inverse}
    }
  }

  @doc """
  Checks whether two units are convertible (same dimensional base unit).

  ### Arguments

  * `unit_1` is a unit identifier string or parsed AST.

  * `unit_2` is a unit identifier string or parsed AST.

  ### Returns

  * `true` if the units are convertible, `false` otherwise.

  ### Examples

      iex> Localize.Unit.Conversion.convertible?("foot", "meter")
      true

      iex> Localize.Unit.Conversion.convertible?("foot", "kilogram")
      false

  """
  @spec convertible?(String.t() | tuple(), String.t() | tuple()) :: boolean()

  def convertible?(unit_1, unit_2) do
    case {BaseUnit.base_unit(unit_1), BaseUnit.base_unit(unit_2)} do
      {{:ok, base}, {:ok, base}} -> true
      _no_shared_base -> false
    end
  end

  @doc """
  Converts a numeric value from one unit to another.

  Both units must be of the same category (convertible). Accepts
  integers, floats, and Decimal values.

  ### Arguments

  * `value` is the numeric value to convert (integer, float, or Decimal).

  * `from` is the source unit identifier string.

  * `to` is the target unit identifier string.

  ### Returns

  * `{:ok, converted_value}` where the result is a float, or a
    `Decimal` when the value is a `Decimal` and neither unit is a
    special conversion such as Beaufort, or when the result lies outside
    the float range, computed then to Decimal's 34 significant digits, or

  * `{:error, reason}` if the units cannot be parsed or are not
    convertible, or if the result lies past Decimal's exponent range.

  ### Examples

      iex> Localize.Unit.Conversion.convert(1, "kilometer", "meter")
      {:ok, 1000.0}

      iex> Localize.Unit.Conversion.convert(32, "fahrenheit", "celsius")
      {:ok, 0.0}

  """
  @spec convert(number() | Decimal.t(), String.t(), String.t()) ::
          {:ok, float() | Decimal.t()} | {:error, Exception.t() | String.t()}
  @dialyzer {:nowarn_function, convert: 3}

  def convert(value, from, to) when is_number(value) or is_struct(value, Decimal) do
    with {:ok, parsed_from} <- Parser.parse(from),
         {:ok, parsed_to} <- Parser.parse(to),
         :ok <- convertible(from, to, parsed_from, parsed_to) do
      converted(value, parsed_from, parsed_to)
    end
  end

  def convert(value, _from, _to) do
    {:error, Localize.Utils.Helpers.invalid_value(value, "a number or a Decimal")}
  end

  # The error names the units as they were given, not as they parsed.
  defp convertible(from, to, parsed_from, parsed_to) do
    if convertible?(parsed_from, parsed_to) do
      :ok
    else
      {:error,
       Localize.UnitConversionError.exception(from: from, to: to, reason: :not_convertible)}
    end
  end

  defp converted(value, parsed_from, parsed_to) when is_struct(value, Decimal) do
    do_convert_decimal(value, parsed_from, parsed_to)
  end

  # An integer past the float range converts in Decimal.
  defp converted(value, parsed_from, parsed_to)
       when is_integer(value) and abs(value) > @max_float_integer do
    do_convert_decimal(Decimal.new(value), parsed_from, parsed_to)
  end

  defp converted(value, parsed_from, parsed_to) do
    do_convert(to_float(value), parsed_from, parsed_to)
  end

  @doc """
  Converts a numeric value from one unit to another, raising on error.

  Same as `convert/3` but returns the value directly or raises
  `ArgumentError`.

  ### Arguments

  * `value` is the numeric value to convert.

  * `from` is the source unit identifier string.

  * `to` is the target unit identifier string.

  ### Returns

  * The converted value: a float, or a `Decimal` as `convert/3`
    describes.

  * Raises an exception if `convert/3` returns an error.

  ### Examples

      iex> Localize.Unit.Conversion.convert!(1000, "meter", "kilometer")
      1.0

  """
  @spec convert!(number() | Decimal.t(), String.t(), String.t()) ::
          float() | Decimal.t() | no_return()

  def convert!(value, from, to) do
    case convert(value, from, to) do
      {:ok, result} -> result
      {:error, exception} -> raise exception
    end
  end

  # ── Private ─────────────────────────────────────────────────────────

  # Decimal-typed conversion path. Conversion factors and offsets are
  # stored as floats (CLDR ships them as exact rationals but our pipeline
  # collapses them to floats during ingestion); we coerce them to Decimal
  # at the boundary via `Decimal.from_float/1`. Intermediate arithmetic
  # then runs in Decimal so we don't accumulate float-rounding error
  # across the multiply/divide chain. Special (nonlinear) conversions
  # like Beaufort fall back to the float path because their forward/
  # inverse functions aren't Decimal-aware.
  defp do_convert_decimal(value, from_ast, to_ast) do
    case {special_unit(from_ast), special_unit(to_ast)} do
      {nil, nil} ->
        with {:ok, from_params} <- conversion_params(from_ast),
             {:ok, to_params} <- conversion_params(to_ast) do
          base_value =
            value
            |> Decimal.mult(factor_decimal(from_params.factor))
            |> add_offset(from_params.offset)

          result =
            base_value
            |> sub_offset(to_params.offset)
            |> Decimal.div(factor_decimal(to_params.factor))

          finite_result(result, value)
        end

      _special ->
        special_decimal(value, from_ast, to_ast)
    end
  end

  # A special conversion takes a float, which has no NaN, so NaN is kept
  # as it is rather than read as zero.
  defp special_decimal(%Decimal{coef: :NaN} = nan, _from_ast, _to_ast) do
    {:ok, nan}
  end

  defp special_decimal(value, from_ast, to_ast) do
    do_convert(Localize.Utils.Decimal.to_float(value), from_ast, to_ast)
  end

  # Decimal turns a result past its exponent range, ±6144, into infinity.
  # A finite value is never converted to an infinity: that is an error.
  defp finite_result(%Decimal{coef: :inf}, %Decimal{coef: coef} = value) when is_integer(coef) do
    {:error,
     Localize.Utils.Helpers.invalid_value(
       value,
       "a value whose conversion lies within the Decimal exponent range"
     )}
  end

  defp finite_result(result, _value) do
    {:ok, result}
  end

  defp add_offset(value, +0.0) do
    value
  end

  defp add_offset(value, offset) do
    Decimal.add(value, Decimal.from_float(offset))
  end

  defp sub_offset(value, +0.0) do
    value
  end

  defp sub_offset(value, offset) do
    Decimal.sub(value, Decimal.from_float(offset))
  end

  defp do_convert(value, from_ast, to_ast) do
    case {special_unit(from_ast), special_unit(to_ast)} do
      {{:special, fwd, _inv}, nil} ->
        base_value = apply(elem(fwd, 0), elem(fwd, 1), [value])
        convert_from_base(base_value, to_ast)

      {nil, {:special, _fwd, inv}} ->
        with {:ok, from_params} <- conversion_params(from_ast) do
          {:ok, apply(elem(inv, 0), elem(inv, 1), [clamped_base(value, from_params)])}
        end

      {{:special, fwd, _}, {:special, _, inv}} ->
        base_value = apply(elem(fwd, 0), elem(fwd, 1), [value])
        {:ok, apply(elem(inv, 0), elem(inv, 1), [base_value])}

      {nil, nil} ->
        with {:ok, from_params} <- conversion_params(from_ast),
             {:ok, to_params} <- conversion_params(to_ast) do
          linear(value, from_params, to_params, from_ast, to_ast)
        end
    end
  end

  # A result past the float range is computed in Decimal, to its 34
  # significant digits, and returned as a Decimal.
  defp linear(value, from_params, to_params, from_ast, to_ast) do
    case float_steps(value, from_params, to_params) do
      {:ok, result} -> {:ok, result}
      :overflow -> float_in_range(do_convert_decimal(decimal_of(value), from_ast, to_ast))
    end
  end

  # A number converted in Decimal, because a step or a factor lay outside
  # the float range, is a float again when its result lies inside it.
  defp float_in_range({:ok, %Decimal{coef: coef} = result}) when is_integer(coef) do
    magnitude = %{result | sign: 1}

    if coef == 0 or
         (Decimal.compare(magnitude, @max_normal_decimal) != :gt and
            Decimal.compare(magnitude, @min_normal_decimal) != :lt) do
      {:ok, Decimal.to_float(result)}
    else
      {:ok, result}
    end
  end

  defp float_in_range(result) do
    result
  end

  defp float_steps(value, from_params, to_params) do
    with {:ok, base_value} <- to_base(value, from_params) do
      from_base(base_value, to_params)
    end
  end

  defp convert_from_base(base_value, to_ast) do
    with {:ok, to_params} <- conversion_params(to_ast) do
      case from_base(base_value, to_params) do
        {:ok, result} ->
          {:ok, result}

        :overflow ->
          base_value
          |> decimal_of()
          |> decimal_from_base(to_params)
          |> finite_result(decimal_of(base_value))
          |> float_in_range()
      end
    end
  end

  # A special conversion takes a float, so a base past the float range
  # reaches it as the largest float, which the conversion clamps as it
  # clamps any value beyond its scale.
  defp clamped_base(value, from_params) do
    case to_base(value, from_params) do
      {:ok, base_value} ->
        base_value

      :overflow ->
        value
        |> decimal_of()
        |> Decimal.mult(factor_decimal(from_params.factor))
        |> add_offset(from_params.offset)
        |> Localize.Utils.Decimal.to_float()
    end
  end

  defp decimal_from_base(base_value, to_params) do
    base_value
    |> sub_offset(to_params.offset)
    |> Decimal.div(factor_decimal(to_params.factor))
  end

  defp factor_decimal(%Decimal{} = factor) do
    factor
  end

  defp factor_decimal(factor) do
    Decimal.from_float(factor)
  end

  # A factor outside the float range is a Decimal, and the conversion is
  # done in Decimal.
  defp to_base(_value, %{factor: %Decimal{}}) do
    :overflow
  end

  defp to_base(value, %{factor: factor, offset: offset}) do
    with {:ok, scaled} <- float_mult(value, factor) do
      float_add(scaled, offset)
    end
  end

  defp from_base(_base_value, %{factor: %Decimal{}}) do
    :overflow
  end

  defp from_base(base_value, %{factor: factor, offset: offset}) do
    with {:ok, shifted} <- float_add(base_value, -offset) do
      float_div(shifted, factor)
    end
  end

  # Factors are positive, so each test is a comparison that cannot itself
  # overflow. `float_add/2` is cautious with opposite signs, which only
  # sends a value near the limit to Decimal.
  defp float_mult(value, factor) do
    if factor > 1.0 and abs(value) > @max_float / factor do
      :overflow
    else
      {:ok, value * factor}
    end
  end

  defp float_add(value, offset) do
    if abs(value) > @max_float - abs(offset) do
      :overflow
    else
      {:ok, value + offset}
    end
  end

  defp float_div(value, factor) do
    if factor < 1.0 and abs(value) > @max_float * factor do
      :overflow
    else
      {:ok, value / factor}
    end
  end

  defp decimal_of(value) when is_integer(value) do
    Decimal.new(value)
  end

  defp decimal_of(value) when is_float(value) do
    Decimal.from_float(value)
  end

  # Compute the total factor and offset for a parsed unit AST.
  # For compound units, offset is always 0 (offsets only apply to
  # simple temperature-like units).
  defp conversion_params({:unit, keyword}) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    with {:ok, num_factor} <- product_factor(numerator),
         {:ok, den_factor} <- product_factor(denominator) do
      total_factor = factor_div(num_factor, den_factor)

      # Offset only applies to single simple units (temperature conversions)
      offset = single_unit_offset(numerator, denominator)

      {:ok, %{factor: total_factor, offset: offset}}
    end
  end

  defp conversion_params({:mixed_unit, _units}) do
    {:error, Localize.UnitConversionError.exception(reason: :mixed_units)}
  end

  defp product_factor([]) do
    {:ok, 1.0}
  end

  defp product_factor(units) do
    Enum.reduce_while(units, {:ok, 1.0}, fn unit, {:ok, acc} ->
      case single_factor(unit) do
        {:ok, factor} -> {:cont, {:ok, factor_mult(acc, factor)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp single_factor({:single_unit, keyword}) do
    case Keyword.fetch!(keyword, :base) do
      "curr-" <> _code ->
        {:ok, 1.0}

      base ->
        prefix = Keyword.get(keyword, :prefix)
        power = Keyword.get(keyword, :power)
        factor_for_base(base, Localize.Unit.Data.Overlay.conversion_factor(base), prefix, power)
    end
  end

  # A constant such as "1e9" or "100" is read in Decimal, so one past the
  # float range is a Decimal factor rather than a raise or a zero.
  defp single_factor({:constant, value_string}) do
    case Decimal.parse(value_string, max_digits: :infinity) do
      {%Decimal{coef: coef} = constant, ""} when is_integer(coef) and coef > 0 ->
        {:ok, normal_factor(constant)}

      _other ->
        {:error, Localize.Utils.Helpers.invalid_value(value_string, "a positive constant")}
    end
  end

  defp factor_for_base(base, nil, _prefix, _power) do
    {:error, Localize.UnknownUnitError.exception(unit: base)}
  end

  defp factor_for_base(base, %{factor: :special}, _prefix, _power) do
    {:error,
     Localize.UnitConversionError.exception(
       from: base,
       reason: :special_conversion
     )}
  end

  defp factor_for_base(_base, %{factor: base_factor}, prefix, power) do
    total = factor_mult(base_factor, prefix_multiplier(prefix))
    {:ok, apply_power_to_factor(total, power)}
  end

  defp prefix_multiplier(nil) do
    1.0
  end

  defp prefix_multiplier(prefix) do
    Map.get(Localize.Unit.Data.si_prefix_multipliers(), Atom.to_string(prefix), 1.0)
  end

  # Offset only applies when there is exactly one simple unit in the
  # numerator and nothing in the denominator — i.e., a non-compound unit
  # like "fahrenheit" or "celsius".
  defp single_unit_offset([{:single_unit, keyword}], []) do
    base = Keyword.fetch!(keyword, :base)
    prefix = Keyword.get(keyword, :prefix)

    if prefix == nil do
      case Localize.Unit.Data.Overlay.conversion_factor(base) do
        %{offset: offset} when offset != 0.0 -> offset
        _ -> 0.0
      end
    else
      0.0
    end
  end

  defp single_unit_offset(_numerator, _denominator) do
    0.0
  end

  defp apply_power_to_factor(factor, nil) do
    factor
  end

  defp apply_power_to_factor(factor, :square) do
    factor_pow(factor, 2)
  end

  defp apply_power_to_factor(factor, :cubic) do
    factor_pow(factor, 3)
  end

  defp apply_power_to_factor(factor, {:pow, n}) do
    factor_pow(factor, n)
  end

  # Unit factors are positive. Each is a float while it stays in the normal
  # float range, where a float operation neither overflows, which raises,
  # nor underflows to a zero or a subnormal, which loses the value, and a
  # Decimal outside it. A Decimal factor back in the range is a float again.
  defp factor_mult(factor_1, factor_2) when is_float(factor_1) and is_float(factor_2) do
    if factor_2 > 1.0 and factor_1 > @max_float / factor_2 do
      decimal_factor_mult(factor_1, factor_2)
    else
      float_or_decimal(factor_1 * factor_2, fn -> decimal_factor_mult(factor_1, factor_2) end)
    end
  end

  defp factor_mult(factor_1, factor_2) do
    decimal_factor_mult(factor_1, factor_2)
  end

  defp factor_div(factor_1, factor_2) when is_float(factor_1) and is_float(factor_2) do
    if factor_2 < 1.0 and factor_1 > @max_float * factor_2 do
      decimal_factor_div(factor_1, factor_2)
    else
      float_or_decimal(factor_1 / factor_2, fn -> decimal_factor_div(factor_1, factor_2) end)
    end
  end

  defp factor_div(factor_1, factor_2) do
    decimal_factor_div(factor_1, factor_2)
  end

  defp factor_pow(factor, power) do
    if is_float(factor) and abs(power * :math.log10(factor)) < 307 do
      :math.pow(factor, power)
    else
      decimal_pow(factor, power)
    end
  end

  defp decimal_pow(factor, power) when power < 0 do
    factor_div(1.0, decimal_pow(factor, -power))
  end

  defp decimal_pow(factor, power) do
    Enum.reduce(1..power//1, 1.0, fn _step, product -> factor_mult(product, factor) end)
  end

  defp float_or_decimal(result, decimal) do
    if result >= @min_normal_float do
      result
    else
      decimal.()
    end
  end

  defp decimal_factor_mult(factor_1, factor_2) do
    normal_factor(Decimal.mult(factor_decimal(factor_1), factor_decimal(factor_2)))
  end

  defp decimal_factor_div(factor_1, factor_2) do
    normal_factor(Decimal.div(factor_decimal(factor_1), factor_decimal(factor_2)))
  end

  defp normal_factor(%Decimal{} = factor) do
    if Decimal.compare(factor, @max_normal_decimal) != :gt and
         Decimal.compare(factor, @min_normal_decimal) != :lt do
      Decimal.to_float(factor)
    else
      factor
    end
  end

  # ── Special (nonlinear) conversion detection ─────────────────────

  # Detect if a parsed AST represents a unit with a registered special
  # conversion (forward/inverse functions). Only simple units without
  # SI prefixes or power prefixes qualify — compound units cannot be special.
  defp special_unit({:unit, keyword}) do
    case {Keyword.get(keyword, :numerator, []), Keyword.get(keyword, :denominator, [])} do
      {[{:single_unit, options}], []} -> special_base(options)
      _not_one_simple_unit -> nil
    end
  end

  defp special_unit({:mixed_unit, _}) do
    nil
  end

  defp special_base(options) do
    case {Keyword.get(options, :prefix), Keyword.get(options, :power),
          Keyword.get(options, :base)} do
      {nil, nil, base} when is_binary(base) -> special_factor(base)
      _not_a_bare_base -> nil
    end
  end

  defp special_factor(base) do
    case Localize.Unit.Data.Overlay.conversion_factor(base) do
      %{factor: :special} -> lookup_special(base)
      _no_special_factor -> nil
    end
  end

  defp lookup_special(name) do
    case Localize.Unit.CustomRegistry.get(name) do
      %{forward: fwd, inverse: inv} ->
        {:special, fwd, inv}

      _ ->
        case Map.get(@built_in_special, name) do
          {fwd, inv} -> {:special, fwd, inv}
          nil -> nil
        end
    end
  end

  # ── Helpers ─────────────────────────────────────────────────────────

  defp to_float(value) when is_integer(value) do
    value * 1.0
  end

  defp to_float(value) when is_float(value) do
    value
  end
end
