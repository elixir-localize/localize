defmodule Localize.Unit.Conversion do
  @moduledoc """
  Converts numeric values between CLDR units of measure.

  Two units are convertible if they reduce to the same base unit.
  The conversion goes through the base unit:
  `source_value → base_value → target_value`.

  A unit is also converted to one that measures its reciprocal, as TR35
  describes: `mile-per-gallon` to `liter-per-100-kilometer` takes one over
  the base value.

  For simple units: `base_value = source_value * factor + offset`.
  For compound units (products and per-expressions), the total factor
  is the product of all component factors raised to their respective
  powers.

  CLDR's factors are ratios of integers and the arithmetic is exact: the
  result is rounded once, to the nearest float or to a `Decimal`. A float
  is read as the shortest decimal that names it, so `0.1` is one tenth.

  """

  alias Localize.Unit.{BaseUnit, Parser}
  alias Localize.Unit.Conversion.Exact

  @type value :: number() | Decimal.t()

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

  # How a quantity of one unit is one of the other: the same quantity, its
  # reciprocal as `mile-per-gallon` is of `liter-per-100-kilometer`, or
  # neither. Only a conversion takes a reciprocal: the two are not added or
  # compared.
  @doc false
  @spec relation(tuple(), tuple()) :: :same | :reciprocal | :none
  def relation(ast_1, ast_2) do
    cond do
      convertible?(ast_1, ast_2) -> :same
      reciprocal?(ast_1, ast_2) -> :reciprocal
      true -> :none
    end
  end

  defp reciprocal?({:unit, _parts_1} = ast_1, {:unit, _parts_2} = ast_2) do
    case {BaseUnit.decompose(ast_1), BaseUnit.decompose(ast_2)} do
      {{:ok, powers_1}, {:ok, powers_2}} ->
        inverted = Map.new(powers_2, fn {unit, power} -> {unit, -power} end)
        BaseUnit.recompose(powers_1) == BaseUnit.recompose(inverted)

      _not_resolved ->
        false
    end
  end

  defp reciprocal?(_ast_1, _ast_2) do
    false
  end

  @doc """
  Converts a numeric value from one unit to another.

  Both units must be of the same category, or of a category and its
  inverse, as `mile-per-gallon` and `liter-per-100-kilometer` are. Accepts
  integers, floats, and Decimal values.

  ### Arguments

  * `value` is the numeric value to convert (integer, float, or Decimal).

  * `from` is the source unit identifier string.

  * `to` is the target unit identifier string.

  ### Returns

  * `{:ok, converted_value}` where the result is a float, or a
    `Decimal` when the value is a `Decimal` and neither unit is a
    special conversion such as Beaufort, or when the result lies outside
    the float range. A float is the one nearest the exact result. A
    `Decimal` is the exact result when that has a finite number of
    digits, and is otherwise rounded to 34 significant digits, or

  * `{:error, reason}` if the units cannot be parsed or are not
    convertible, or if the value or the result lies past Decimal's
    exponent range.

  ### Examples

      iex> Localize.Unit.Conversion.convert(1, "kilometer", "meter")
      {:ok, 1000.0}

      iex> Localize.Unit.Conversion.convert(32, "fahrenheit", "celsius")
      {:ok, 0.0}

      iex> Localize.Unit.Conversion.convert(50, "foot-per-minute", "hour-per-mile")
      {:ok, 1.76}

  """
  @spec convert(number() | Decimal.t(), String.t(), String.t()) ::
          {:ok, float() | Decimal.t()} | {:error, Exception.t() | String.t()}
  @dialyzer {:nowarn_function, convert: 3}

  def convert(value, from, to) when is_number(value) or is_struct(value, Decimal) do
    with {:ok, parsed_from} <- Parser.parse(from),
         {:ok, parsed_to} <- Parser.parse(to) do
      case relation(parsed_from, parsed_to) do
        :none -> {:error, not_convertible(from, to)}
        relation -> convert_parsed(value, parsed_from, parsed_to, relation)
      end
    end
  end

  def convert(value, _from, _to) do
    {:error, Localize.Utils.Helpers.invalid_value(value, "a number or a Decimal")}
  end

  # The error names the units as they were given, not as they parsed.
  @doc false
  @spec not_convertible(term(), term()) :: Exception.t()
  def not_convertible(from, to) do
    Localize.UnitConversionError.exception(from: from, to: to, reason: :not_convertible)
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

  ### Example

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

  # Converts between parsed units of the `relation/2` given. The value of a
  # mixed unit is a list, one number for each of its units, or a single
  # number of its first unit.
  @doc false
  @spec convert_parsed(value() | [value()], tuple(), tuple(), :same | :reciprocal) ::
          {:ok, float() | Decimal.t()} | {:error, Exception.t()}
  def convert_parsed(value, from_ast, to_ast, :reciprocal) do
    with {:ok, quantity} <- quantity(value, from_ast) do
      quantity
      |> reciprocal()
      |> from_quantity(to_ast, result_type(value))
    end
  end

  def convert_parsed(%Decimal{} = value, ast, ast, :same) do
    # The same unit, so the same digits, unless its scale is clamped.
    if is_nil(special_unit(ast)) do
      {:ok, value}
    else
      converted(value, ast, ast)
    end
  end

  def convert_parsed(value, from_ast, to_ast, :same) do
    converted(value, from_ast, to_ast)
  end

  # One over a quantity: 0 miles per gallon is an infinite consumption, and
  # an infinite one no distance at all.
  @doc false
  @spec reciprocal(Exact.ratio() | Exact.non_finite()) :: Exact.ratio() | Exact.non_finite()
  def reciprocal(:nan) do
    :nan
  end

  def reciprocal(non_finite) when is_atom(non_finite) do
    {0, 1}
  end

  def reciprocal({0, _denominator}) do
    :infinity
  end

  def reciprocal({numerator, denominator}) when numerator < 0 do
    {-denominator, -numerator}
  end

  def reciprocal({numerator, denominator}) do
    {denominator, numerator}
  end

  defp converted(value, from_ast, to_ast) do
    with {:ok, quantity} <- quantity(value, from_ast),
         {:ok, converted} <- from_quantity(quantity, to_ast, result_type(value)) do
      {:ok, signed_zero(converted, value, from_ast, to_ast)}
    end
  end

  # The type a converted value takes: a `Decimal` for a `Decimal`, and a
  # float otherwise.
  @doc false
  @spec result_type(value() | [value()]) :: :decimal | :float
  def result_type(values) when is_list(values) do
    if Enum.any?(values, &is_struct(&1, Decimal)) do
      :decimal
    else
      :float
    end
  end

  def result_type(%Decimal{}) do
    :decimal
  end

  def result_type(_value) do
    :float
  end

  # A quantity in its base unit, exactly. Every comparison, conversion and
  # split of a unit starts here.
  #
  # The lower units of a mixed unit hold differences, not readings of a
  # scale, so a unit with an offset contributes it only as the first unit.
  @doc false
  @spec quantity(value() | [value()], tuple()) ::
          {:ok, Exact.ratio() | Exact.non_finite()} | {:error, Exception.t()}
  def quantity(values, {:mixed_unit, units} = ast) when is_list(values) do
    with :ok <- one_kind(ast) do
      [first | rest] = Enum.zip(values, units)
      add_parts(mixed_part(first, :offset), rest)
    end
  end

  def quantity(value, {:mixed_unit, [first | _rest]} = ast) do
    with :ok <- one_kind(ast) do
      quantity(value, single_unit_ast(first))
    end
  end

  def quantity(value, ast) do
    case special_unit(ast) do
      {:special, forward, _inverse} -> special_quantity(value, forward)
      nil -> linear_quantity(value, ast, :offset)
    end
  end

  # Nothing in the syntax of a mixed unit stops it mixing kinds, as
  # "foot-and-pound" does, and such a value is no quantity.
  defp one_kind({:mixed_unit, units}) do
    [first | rest] = Enum.map(units, &single_unit_ast/1)

    case Enum.find(rest, &(not convertible?(first, &1))) do
      nil -> :ok
      other -> {:error, not_convertible(unit_name(first), unit_name(other))}
    end
  end

  # Whether a unit converts by a factor alone, so that a rate per that unit
  # is one per any other of its kind: not a temperature with an offset, nor
  # the Beaufort scale.
  @doc false
  @spec factor_only?({:unit, keyword()} | {:mixed_unit, list()}) :: boolean()
  def factor_only?(ast) do
    is_nil(special_unit(ast)) and not offset?(ast)
  end

  # The name of one unit of a mixed unit, as `single_unit_ast/1` gives it.
  @doc false
  @spec unit_name({:unit, keyword()}) :: String.t()
  def unit_name({:unit, units}) do
    units
    |> Keyword.fetch!(:numerator)
    |> Localize.Unit.Canonical.format_name([])
  end

  # The AST of one unit of a mixed unit, as a unit of its own.
  @doc false
  @spec single_unit_ast(tuple()) :: tuple()
  def single_unit_ast(single_unit) do
    {:unit, type: nil, numerator: [single_unit], denominator: []}
  end

  defp mixed_part({value, unit}, offset) do
    linear_quantity(value, single_unit_ast(unit), offset)
  end

  defp add_parts({:ok, _quantity} = total, [part | parts]) do
    total
    |> added(mixed_part(part, :no_offset))
    |> add_parts(parts)
  end

  defp add_parts(total_or_error, _parts) do
    total_or_error
  end

  defp added({:ok, quantity_1}, {:ok, quantity_2}) do
    {:ok, sum(quantity_1, quantity_2)}
  end

  defp added({:ok, _quantity}, error) do
    error
  end

  defp sum({_numerator_1, _denominator_1} = ratio_1, {_numerator_2, _denominator_2} = ratio_2) do
    Exact.add(ratio_1, ratio_2)
  end

  defp sum({_numerator, _denominator}, non_finite) do
    non_finite
  end

  defp sum(non_finite, {_numerator, _denominator}) do
    non_finite
  end

  defp sum(infinity, infinity) do
    infinity
  end

  # NaN with anything, and infinities of opposite sign.
  defp sum(_non_finite_1, _non_finite_2) do
    :nan
  end

  defp linear_quantity(value, ast, offset) do
    with {:ok, linear} <- Exact.linear(ast),
         {:ok, exact} <- Exact.from_number(value) do
      {:ok, to_base(exact, linear, offset)}
    end
  end

  # A number of a unit as a quantity of the base unit: multiplied by the
  # unit's factor, with its offset added unless it is a lower unit of a mixed
  # unit. Factors are positive, so NaN and the infinities stay as they are.
  @doc false
  @spec to_base(Exact.ratio() | Exact.non_finite(), Exact.linear(), :offset | :no_offset) ::
          Exact.ratio() | Exact.non_finite()
  def to_base(non_finite, _linear, _offset) when is_atom(non_finite) do
    non_finite
  end

  def to_base(exact, %{factor: factor, offset: offset}, :offset) do
    exact
    |> Exact.multiply(factor)
    |> Exact.add(offset)
  end

  def to_base(exact, %{factor: factor}, :no_offset) do
    Exact.multiply(exact, factor)
  end

  # A special conversion is a function from a float to a float, which has no
  # NaN. An infinity reaches it as the largest float, which Beaufort clamps
  # as it clamps any value beyond its scale.
  defp special_quantity(value, {module, function}) do
    case Exact.from_number(value) do
      {:ok, :nan} -> {:ok, :nan}
      {:ok, exact} -> Exact.from_number(apply(module, function, [Exact.to_float(exact)]))
      {:error, _exception} = error -> error
    end
  end

  # A base quantity as a number of the unit.
  @doc false
  @spec from_quantity(Exact.ratio() | Exact.non_finite(), tuple(), :decimal | :float) ::
          {:ok, float() | Decimal.t()} | {:error, Exception.t()}
  def from_quantity(quantity, ast, type) do
    case special_unit(ast) do
      {:special, _forward, inverse} -> from_special(quantity, inverse)
      nil -> from_linear(quantity, ast, type)
    end
  end

  defp from_special(:nan, _inverse) do
    {:ok, Decimal.new("NaN")}
  end

  defp from_special(quantity, {module, function}) do
    {:ok, apply(module, function, [Exact.to_float(quantity)])}
  end

  defp from_linear(quantity, ast, type) do
    with {:ok, %{factor: factor, offset: offset}} <- Exact.linear(ast) do
      quantity
      |> scaled(factor, offset)
      |> to_number(type)
    end
  end

  # A base quantity as a number of a unit with the factor and offset: the
  # inverse of `to_base/3`.
  @doc false
  @spec scaled(Exact.ratio() | Exact.non_finite(), Exact.ratio(), Exact.ratio()) ::
          Exact.ratio() | Exact.non_finite()
  def scaled(non_finite, _factor, _offset) when is_atom(non_finite) do
    non_finite
  end

  def scaled(quantity, factor, offset) do
    quantity
    |> Exact.subtract(offset)
    |> Exact.divide(factor)
  end

  # A ratio, or NaN or an infinity, as a number of the type. A float result
  # outside the float range is a `Decimal`.
  @doc false
  @spec to_number(Exact.ratio() | Exact.non_finite(), :decimal | :float) ::
          {:ok, float() | Decimal.t()} | {:error, Exception.t()}
  def to_number(:nan, _type) do
    {:ok, Decimal.new("NaN")}
  end

  def to_number(:infinity, _type) do
    {:ok, Decimal.new("Infinity")}
  end

  def to_number(:negative_infinity, _type) do
    {:ok, Decimal.new("-Infinity")}
  end

  def to_number(ratio, :decimal) do
    Exact.to_decimal(ratio)
  end

  def to_number(ratio, :float) do
    case Exact.nearest_float(ratio) do
      {:ok, float} -> {:ok, float}
      :outside -> Exact.to_decimal(ratio)
    end
  end

  # Two values of convertible units as exact numbers of the first's unit,
  # which is not a mixed unit.
  @doc false
  @spec exact_numbers(value(), tuple(), value() | [value()], tuple()) ::
          {:ok, {Exact.ratio() | Exact.non_finite(), Exact.ratio() | Exact.non_finite()}}
          | {:error, Exception.t()}
  def exact_numbers(value_1, ast_1, value_2, ast_2) do
    with {:ok, number_1} <- Exact.from_number(value_1),
         {:ok, number_2} <- exact_number(value_2, ast_2, ast_1) do
      {:ok, {number_1, number_2}}
    end
  end

  defp exact_number(value, ast, target_ast) do
    if ast == target_ast or not is_nil(special_unit(target_ast)) do
      on_scale(value, ast, target_ast)
    else
      with {:ok, quantity} <- quantity(value, ast),
           {:ok, %{factor: factor, offset: offset}} <- Exact.linear(target_ast) do
        {:ok, scaled(quantity, factor, offset)}
      end
    end
  end

  # Orders two values of convertible units by their exact quantities.
  #
  # A special conversion such as Beaufort's gives each number of its scale
  # one speed out of a band of them, so a value is compared with one of its
  # own scale, and any other is converted to that scale first.
  @doc false
  @spec compare(value() | [value()], tuple(), value() | [value()], tuple()) ::
          :lt | :eq | :gt | {:error, Exception.t()}
  def compare(value_1, ast_1, value_2, ast_2) do
    if is_nil(special_unit(ast_1)) do
      compare_quantities(value_1, ast_1, value_2, ast_2)
    else
      compare_on_scale(value_1, value_2, ast_2, ast_1)
    end
  end

  defp compare_quantities(value_1, ast_1, value_2, ast_2) do
    with {:ok, quantity_1} <- quantity(value_1, ast_1),
         {:ok, quantity_2} <- quantity(value_2, ast_2) do
      if rounded_from?(value_1, ast_1, quantity_2) or rounded_from?(value_2, ast_2, quantity_1) do
        :eq
      else
        order(quantity_1, quantity_2)
      end
    end
  end

  defp compare_on_scale(value_1, value_2, ast_2, scale_ast) do
    with {:ok, number_1} <- Exact.from_number(value_1),
         {:ok, number_2} <- on_scale(value_2, ast_2, scale_ast) do
      order(number_1, number_2)
    end
  end

  defp on_scale(value, scale_ast, scale_ast) do
    Exact.from_number(value)
  end

  defp on_scale(value, ast, scale_ast) do
    with {:ok, converted} <- convert_parsed(value, ast, scale_ast, :same) do
      Exact.from_number(converted)
    end
  end

  # Whether a value is what the quantity converts to in the value's unit. One
  # foot in yards is a third, which neither a float nor a `Decimal` holds, and
  # a unit has to equal its own conversion.
  defp rounded_from?(_value, _ast, non_finite) when is_atom(non_finite) do
    false
  end

  defp rounded_from?(values, {:mixed_unit, units}, quantity) when is_list(values) do
    {whole_numbers, [last]} = Enum.split(values, -1)

    case quantity(whole_numbers ++ [0], {:mixed_unit, units}) do
      {:ok, {_numerator, _denominator} = whole} ->
        quantity
        |> Exact.subtract(whole)
        |> rounded_remainder?(last, Exact.linear(single_unit_ast(List.last(units))))

      _not_a_finite_quantity ->
        false
    end
  end

  defp rounded_from?(value, {:mixed_unit, [first | _rest]}, quantity) do
    rounded_from?(value, single_unit_ast(first), quantity)
  end

  defp rounded_from?(value, ast, quantity) do
    case Exact.linear(ast) do
      {:ok, %{factor: factor, offset: offset}} ->
        quantity
        |> scaled(factor, offset)
        |> same_number?(value)

      {:error, _special} ->
        false
    end
  end

  defp rounded_remainder?(remainder, last, {:ok, %{factor: factor}}) do
    remainder
    |> Exact.divide(factor)
    |> same_number?(last)
  end

  defp rounded_remainder?(_remainder, _last, _error) do
    false
  end

  # An integer is never rounded.
  defp same_number?(_ratio, value) when is_integer(value) do
    false
  end

  defp same_number?(ratio, value) do
    case to_number(ratio, result_type(value)) do
      {:ok, number} -> equal_numbers?(number, value)
      {:error, _out_of_range} -> false
    end
  end

  defp equal_numbers?(%Decimal{} = number, %Decimal{} = value) do
    Decimal.equal?(number, value)
  end

  defp equal_numbers?(number, value) do
    number == value
  end

  # NaN has no order.
  defp order(quantity_1, quantity_2) when quantity_1 == :nan or quantity_2 == :nan do
    {:error,
     Localize.Utils.Helpers.invalid_value(Decimal.new("NaN"), "a value that has an order")}
  end

  defp order(quantity, quantity) do
    :eq
  end

  defp order(quantity_1, quantity_2)
       when quantity_1 == :infinity or quantity_2 == :negative_infinity do
    :gt
  end

  defp order(quantity_1, quantity_2)
       when quantity_1 == :negative_infinity or quantity_2 == :infinity do
    :lt
  end

  defp order(quantity_1, quantity_2) do
    Exact.compare(quantity_1, quantity_2)
  end

  # A ratio has no negative zero, so a zero that stayed zero takes the sign
  # it came with.
  defp signed_zero(converted, value, from_ast, to_ast) when converted == 0.0 do
    if negative_zero?(value) and not offset?(from_ast) and not offset?(to_ast) do
      -0.0
    else
      converted
    end
  end

  defp signed_zero(%Decimal{coef: 0} = converted, value, from_ast, to_ast) do
    if negative_zero?(value) and not offset?(from_ast) and not offset?(to_ast) do
      %{converted | sign: -1}
    else
      converted
    end
  end

  defp signed_zero(converted, _value, _from_ast, _to_ast) do
    converted
  end

  @doc false
  @spec negative_zero?(term()) :: boolean()
  # The sign bit is read because `==` and the guards take 0.0 and -0.0 as equal.
  def negative_zero?(value) when is_float(value) do
    match?(<<1::1, 0::63>>, <<value::float>>)
  end

  def negative_zero?(%Decimal{sign: -1, coef: 0}) do
    true
  end

  def negative_zero?(_value) do
    false
  end

  # A special conversion decides its own zero.
  defp offset?(ast) do
    case Exact.linear(ast) do
      {:ok, %{offset: {0, _denominator}}} -> false
      _offset_or_special -> true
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
end
