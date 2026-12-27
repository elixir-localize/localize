defmodule Localize.Unit.Math do
  @moduledoc """
  Arithmetic operations on `Localize.Unit` structs.

  All functions operate on unit structs that have a value.

  `add` and `sub` require convertible units (same dimensional base unit)
  and return a result in the first argument's unit type.

  `mult` and `div` with two units produce a new compound unit by
  combining their dimensions. For example, `meter * second` produces
  `meter-second`, and `meter / second` produces `meter-per-second`.
  Units of one kind cancel across a rate: 60 `mile-per-hour` for
  30 `minute` is 30 `mile`. Either operand can be a number, so that
  12 divided by 6 `meter` is 2 `per-meter`.

  `pow` raises a unit and its value to a whole power, and `sqrt` and
  `cbrt` take the root of both.

  `simplify` writes a product or quotient of units as a single unit where
  one names it: 3 `joule-per-newton` is 3 `meter`.

  `min`, `max`, `mod`, `hypot` and `atan2` take two units of one
  quantity, which need not be the same unit.

  """

  alias Localize.Unit
  alias Localize.Unit.Arithmetic
  alias Localize.Unit.BaseUnit
  alias Localize.Unit.Canonical
  alias Localize.Unit.Conversion
  alias Localize.Unit.Conversion.Exact

  # What is left where every unit cancels.
  @no_units {:unit, type: nil, numerator: [], denominator: []}

  # The SI units a product or quotient of base units is written as, each of
  # them exactly one of its base unit. Those that share one with another
  # quantity are left out: `gray` and `sievert`, `lux` and a luminance,
  # `becquerel` and `hertz` and any other rate.
  @named_units %{
    %{"kilogram" => 1, "meter" => 1, "second" => -2} => "newton",
    %{"kilogram" => 1, "meter" => -1, "second" => -2} => "pascal",
    %{"kilogram" => 1, "meter" => 2, "second" => -2} => "joule",
    %{"kilogram" => 1, "meter" => 2, "second" => -3} => "watt",
    %{"ampere" => 1, "second" => 1} => "coulomb",
    %{"kilogram" => 1, "meter" => 2, "second" => -3, "ampere" => -1} => "volt",
    %{"kilogram" => 1, "meter" => 2, "second" => -3, "ampere" => -2} => "ohm",
    %{"kilogram" => -1, "meter" => -2, "second" => 3, "ampere" => 2} => "siemens",
    %{"kilogram" => -1, "meter" => -2, "second" => 4, "ampere" => 2} => "farad",
    %{"kilogram" => 1, "meter" => 2, "second" => -2, "ampere" => -1} => "weber",
    %{"kilogram" => 1, "meter" => 2, "second" => -2, "ampere" => -2} => "henry",
    %{"kilogram" => 1, "second" => -2, "ampere" => -1} => "tesla"
  }

  # No `Decimal` above it is a float.
  @max_float Decimal.from_float(1.797_693_134_862_315_7e308)

  # The digits a root is found to where the result is a float.
  @root_digits 34

  # The highest power a unit identifier is read with: `pow99-meter`.
  @max_power 99

  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  @dimensionless_fns ~w(sin cos tan asin acos atan exp sinh cosh tanh asinh acosh atanh)a

  @log_fns ~w(ln log log2)a

  @all_dimensionless_fns @dimensionless_fns ++ @log_fns

  @doc """
  Negates the value of a unit.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the negated value.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(5, "meter")
      iex> {:ok, neg} = Localize.Unit.Math.negate(u)
      iex> neg.value
      -5

  """
  @spec negate(Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def negate(%Unit{parsed: {:mixed_unit, _units}} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def negate(%Unit{value: value} = unit) when not is_nil(value) do
    {:ok, %{unit | value: negate_value(value)}}
  end

  def negate(%Unit{value: nil}) do
    {:error, Localize.UnitNoValueError.exception(operation: :negate)}
  end

  def negate(unit) do
    {:error, Localize.Utils.Helpers.invalid_value(unit, "a Localize.Unit")}
  end

  @doc """
  Adds two convertible units together.

  The value of `unit_2` is converted to the unit type of `unit_1`
  before addition. The result has the same unit type as `unit_1`.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value, convertible with `unit_1`.

  ### Returns

  * `{:ok, unit}` with the summed value in `unit_1`'s unit type, a
    `Decimal` when the sum lies past the float range, or

  * `{:error, reason}` if the units are not convertible, or the values
    are infinities of opposite sign, or the sum lies past Decimal's
    exponent range.

  ### Examples

      iex> {:ok, a} = Localize.Unit.new(1, "kilometer")
      iex> {:ok, b} = Localize.Unit.new(500, "meter")
      iex> {:ok, result} = Localize.Unit.Math.add(a, b)
      iex> result.value
      1.5
      iex> result.name
      "kilometer"

  """
  @spec add(Unit.t(), Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t() | String.t()}

  def add(%Unit{value: value_1} = unit_1, %Unit{value: value_2} = unit_2)
      when not is_nil(value_1) and not is_nil(value_2) do
    with :ok <- same_quantity(unit_2, unit_1),
         {:ok, converted} <- Conversion.convert(value_2, unit_2.name, unit_1.name),
         {:ok, sum} <- Arithmetic.add(value_1, converted) do
      {:ok, %{unit_1 | value: sum}}
    end
  end

  def add(%Unit{}, %Unit{}) do
    {:error, Localize.UnitNoValueError.exception(operation: :add)}
  end

  def add(%Unit{}, unit_2) do
    {:error, invalid_unit(unit_2)}
  end

  def add(unit_1, _unit_2) do
    {:error, invalid_unit(unit_1)}
  end

  defp invalid_unit(value) do
    Localize.Utils.Helpers.invalid_value(value, "a Localize.Unit")
  end

  @doc """
  Subtracts `unit_2` from `unit_1`.

  The value of `unit_2` is converted to the unit type of `unit_1`
  before subtraction. The result has the same unit type as `unit_1`.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value, convertible with `unit_1`.

  ### Returns

  * `{:ok, unit}` with the difference in `unit_1`'s unit type, a
    `Decimal` when it lies past the float range, or

  * `{:error, reason}` if the units are not convertible, or the values
    are infinities of the same sign, or the difference lies past
    Decimal's exponent range.

  ### Examples

      iex> {:ok, a} = Localize.Unit.new(1, "kilometer")
      iex> {:ok, b} = Localize.Unit.new(200, "meter")
      iex> {:ok, result} = Localize.Unit.Math.sub(a, b)
      iex> result.value
      0.8
      iex> result.name
      "kilometer"

  """
  @spec sub(Unit.t(), Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t() | String.t()}

  def sub(%Unit{value: value_1} = unit_1, %Unit{value: value_2} = unit_2)
      when not is_nil(value_1) and not is_nil(value_2) do
    with :ok <- same_quantity(unit_2, unit_1),
         {:ok, converted} <- Conversion.convert(value_2, unit_2.name, unit_1.name),
         {:ok, difference} <- Arithmetic.sub(value_1, converted) do
      {:ok, %{unit_1 | value: difference}}
    end
  end

  def sub(%Unit{}, %Unit{}) do
    {:error, Localize.UnitNoValueError.exception(operation: :subtract)}
  end

  def sub(%Unit{}, unit_2) do
    {:error, invalid_unit(unit_2)}
  end

  def sub(unit_1, _unit_2) do
    {:error, invalid_unit(unit_1)}
  end

  @doc """
  Inverts a unit.

  For a simple unit like `meter`, the result is `per-meter` with
  value `1 / original_value`. For a per-unit like `meter-per-second`,
  the numerator and denominator are swapped to produce
  `second-per-meter`.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the inverted unit and value, a `Decimal` when
    the inverse lies past the float range, or

  * `{:error, reason}` if the unit cannot be inverted, its value is
    zero, or the inverse lies past Decimal's exponent range.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(4, "meter-per-second")
      iex> {:ok, inv} = Localize.Unit.Math.invert(u)
      iex> inv.name
      "second-per-meter"
      iex> inv.value
      0.25

  """
  @spec invert(Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def invert(%Unit{value: value, parsed: {:unit, keyword}} = _unit) when not is_nil(value) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    with {:ok, inverted_value} <- Arithmetic.invert(value) do
      # Swap numerator and denominator; no consolidation or cancellation needed
      inverted_name = Canonical.format_name(denominator, numerator)
      inverted_ast = {:unit, type: nil, numerator: denominator, denominator: numerator}
      {:ok, Unit.from_ast(inverted_value, inverted_name, inverted_ast)}
    end
  end

  def invert(%Unit{value: nil}) do
    {:error, Localize.UnitNoValueError.exception(operation: :invert)}
  end

  def invert(%Unit{} = unit) do
    {:error, Localize.Utils.Helpers.invalid_value(unit, "a unit that is not a mixed unit")}
  end

  def invert(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Multiplies a unit by a scalar number or another unit, or a scalar
  number by a unit.

  When either argument is a number, the unit's value is scaled.
  When both are units, the values are multiplied and a new compound
  unit is produced by combining the dimensions. For example,
  `meter * second` produces `meter-second`.

  When both operands share the same base dimension (e.g. both are
  lengths), the second operand is first converted to the first
  operand's unit, then the result is consolidated into a squared
  (or higher-power) form. So `millimeter * meter` produces
  `square-millimeter`, not `millimeter-meter`.

  A unit of one operand cancels a unit of the same kind on the other
  side of the other's rate, in the first operand's unit where any of it
  is left. So `mile-per-hour * minute` produces `mile`, and
  `kilometer * liter-per-100-kilometer` produces `liter`.

  ### Arguments

  * `multiplicand` and `multiplier` are each a `%Localize.Unit{}`
    struct with a value or a numeric scalar (integer, float, or
    Decimal). At least one of them is a unit.

  ### Returns

  * `{:ok, unit}` with the product value and combined unit type, the
    value a `Decimal` when the product lies past the float range, or

  * `{:ok, number}` where every unit cancels, or

  * `{:error, exception}` if neither argument is a unit, a unit has no
    value or is a mixed unit, or the product is infinity times zero or
    lies past Decimal's exponent range.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(5, "meter")
      iex> {:ok, result} = Localize.Unit.Math.mult(u, 3)
      iex> result.value
      15
      iex> Localize.Unit.Math.mult(3, u) == {:ok, result}
      true

      iex> {:ok, a} = Localize.Unit.new(10, "meter")
      iex> {:ok, b} = Localize.Unit.new(5, "second")
      iex> {:ok, result} = Localize.Unit.Math.mult(a, b)
      iex> result.value
      50
      iex> result.name
      "meter-second"

      iex> {:ok, speed} = Localize.Unit.new(60, "mile-per-hour")
      iex> {:ok, time} = Localize.Unit.new(30, "minute")
      iex> {:ok, distance} = Localize.Unit.Math.mult(speed, time)
      iex> {distance.value, distance.name}
      {30.0, "mile"}

  """
  @spec mult(Unit.t() | number() | Decimal.t(), Unit.t() | number() | Decimal.t()) ::
          {:ok, Unit.t() | number() | Decimal.t()} | {:error, Exception.t()}
  def mult(multiplicand, multiplier)

  def mult(number, %Unit{} = unit) when is_number(number) or is_struct(number, Decimal) do
    mult(unit, number)
  end

  def mult(%Unit{parsed: {:mixed_unit, _units}} = unit, _multiplier) do
    {:error, mixed_unit_error(unit)}
  end

  def mult(%Unit{value: value} = unit, number)
      when not is_nil(value) and (is_number(number) or is_struct(number, Decimal)) do
    with {:ok, product} <- Arithmetic.mult(value, number) do
      {:ok, %{unit | value: product}}
    end
  end

  def mult(
        %Unit{value: value_1, parsed: {:unit, kw_1}} = unit_1,
        %Unit{value: value_2} = unit_2
      )
      when not is_nil(value_1) and not is_nil(value_2) do
    with {:ok, %Unit{parsed: {:unit, _keyword}} = aligned_unit_2} <-
           single_dimension_list(maybe_align_units(unit_2, unit_1)),
         {:ok, value_2, {:unit, kw_2}} <- cancelling(aligned_unit_2, denominator: kw_1),
         {:ok, result_value} <- Arithmetic.mult(value_1, value_2) do
      # (a/b) * (c/d) = (a*c) / (b*d)
      new_num = Keyword.get(kw_1, :numerator, []) ++ Keyword.get(kw_2, :numerator, [])
      new_den = Keyword.get(kw_1, :denominator, []) ++ Keyword.get(kw_2, :denominator, [])

      build_compound_result(result_value, new_num, new_den)
    end
  end

  def mult(%Unit{value: nil}, _multiplier) do
    {:error, Localize.UnitNoValueError.exception(operation: :multiply)}
  end

  def mult(%Unit{}, %Unit{value: nil}) do
    {:error, Localize.UnitNoValueError.exception(operation: :multiply)}
  end

  def mult(%Unit{} = unit, %Unit{}) do
    {:error, mixed_unit_error(unit)}
  end

  def mult(%Unit{}, multiplier) do
    {:error, invalid_operand(multiplier)}
  end

  def mult(multiplicand, %Unit{}) do
    {:error, invalid_operand(multiplicand)}
  end

  def mult(unit, _multiplier) do
    {:error, invalid_unit(unit)}
  end

  # A unit aligned to another for multiplication or division must have
  # numerator and denominator lists; a mixed unit that did not convert has
  # neither.
  defp single_dimension_list({:ok, %Unit{parsed: {:unit, _keyword}}} = aligned) do
    aligned
  end

  defp single_dimension_list({:ok, %Unit{} = unit}) do
    {:error, mixed_unit_error(unit)}
  end

  defp single_dimension_list(error) do
    error
  end

  defp mixed_unit_error(unit) do
    Localize.Utils.Helpers.invalid_value(unit, "a unit that is not a mixed unit")
  end

  defp invalid_operand(value) do
    Localize.Utils.Helpers.invalid_value(value, "a number, a Decimal or a Localize.Unit")
  end

  @doc """
  Divides a unit by a scalar number or another unit, or a scalar
  number by a unit.

  When the second argument is a number, the unit's value is divided
  by that number. When both are units, the values are divided and a
  new compound unit is produced by combining the dimensions. For
  example, `meter / second` produces `meter-per-second`.

  A number divided by a unit is of the inverse unit: `12 / meter`
  produces `per-meter`, and `12 / meter-per-second` produces
  `second-per-meter`.

  When both operands share the same base dimension, the second
  operand is first converted to the first operand's unit, then the
  dimensions cancel and the result is returned as a bare
  dimensionless scalar. So `kilometer / meter` yields a number, not
  a compound unit.

  Units of one kind also cancel across a rate, as they do in `mult/2`:
  `kilometer / mile-per-hour` produces `hour`.

  ### Arguments

  * `dividend` and `divisor` are each a `%Localize.Unit{}` struct
    with a value or a numeric scalar (integer, float, or Decimal).
    At least one of them is a unit.

  ### Returns

  * `{:ok, unit}` with the quotient value and combined unit type, the
    value a `Decimal` when the quotient lies past the float range, or

  * `{:ok, number}` where every unit cancels, or

  * `{:error, exception}` if neither argument is a unit, a unit has no
    value or is a mixed unit, the divisor is zero, both values are
    infinite, or the quotient lies past Decimal's exponent range.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(10, "meter")
      iex> {:ok, result} = Localize.Unit.Math.div(u, 2)
      iex> result.value
      5.0

      iex> {:ok, a} = Localize.Unit.new(100, "meter")
      iex> {:ok, b} = Localize.Unit.new(10, "second")
      iex> {:ok, result} = Localize.Unit.Math.div(a, b)
      iex> result.value
      10.0
      iex> result.name
      "meter-per-second"

      iex> {:ok, spacing} = Localize.Unit.new(6, "meter")
      iex> {:ok, result} = Localize.Unit.Math.div(12, spacing)
      iex> {result.value, result.name}
      {2.0, "per-meter"}

  """
  @spec div(Unit.t() | number() | Decimal.t(), Unit.t() | number() | Decimal.t()) ::
          {:ok, Unit.t() | number() | Decimal.t()} | {:error, Exception.t()}
  def div(dividend, divisor)

  def div(%Unit{parsed: {:mixed_unit, _units}} = unit, _divisor) do
    {:error, mixed_unit_error(unit)}
  end

  # The number is divided by the value, and not multiplied by its inverse,
  # so that the quotient is rounded once.
  def div(number, %Unit{value: value, parsed: {:unit, keyword}})
      when not is_nil(value) and (is_number(number) or is_struct(number, Decimal)) do
    with {:ok, quotient} <- Arithmetic.divide(number, value) do
      numerator = Keyword.get(keyword, :numerator, [])
      denominator = Keyword.get(keyword, :denominator, [])

      build_compound_result(quotient, denominator, numerator)
    end
  end

  def div(%Unit{value: value} = unit, number)
      when not is_nil(value) and (is_number(number) or is_struct(number, Decimal)) do
    with {:ok, quotient} <- Arithmetic.divide(value, number) do
      {:ok, %{unit | value: quotient}}
    end
  end

  def div(
        %Unit{value: value_1, parsed: {:unit, kw_1}} = unit_1,
        %Unit{value: value_2} = unit_2
      )
      when not is_nil(value_1) and not is_nil(value_2) do
    with {:ok, %Unit{parsed: {:unit, _keyword}} = aligned_unit_2} <-
           single_dimension_list(maybe_align_units(unit_2, unit_1)),
         {:ok, value_2, {:unit, kw_2}} <- cancelling(aligned_unit_2, numerator: kw_1),
         {:ok, result_value} <- Arithmetic.divide(value_1, value_2) do
      # (a/b) / (c/d) = (a*d) / (b*c)
      new_num = Keyword.get(kw_1, :numerator, []) ++ Keyword.get(kw_2, :denominator, [])
      new_den = Keyword.get(kw_1, :denominator, []) ++ Keyword.get(kw_2, :numerator, [])

      build_compound_result(result_value, new_num, new_den)
    end
  end

  def div(%Unit{value: nil}, _divisor) do
    {:error, Localize.UnitNoValueError.exception(operation: :divide)}
  end

  def div(%Unit{}, %Unit{value: nil}) do
    {:error, Localize.UnitNoValueError.exception(operation: :divide)}
  end

  def div(%Unit{} = unit, %Unit{}) do
    {:error, mixed_unit_error(unit)}
  end

  def div(%Unit{}, divisor) do
    {:error, invalid_operand(divisor)}
  end

  def div(number, %Unit{parsed: {:mixed_unit, _units}} = unit)
      when is_number(number) or is_struct(number, Decimal) do
    {:error, mixed_unit_error(unit)}
  end

  def div(number, %Unit{}) when is_number(number) or is_struct(number, Decimal) do
    {:error, Localize.UnitNoValueError.exception(operation: :divide)}
  end

  def div(dividend, %Unit{}) do
    {:error, invalid_operand(dividend)}
  end

  def div(unit, _divisor) do
    {:error, invalid_unit(unit)}
  end

  # A unit converts to one of its reciprocal, but the two do not add: there
  # is no sum of 30 miles per gallon and 7 liters per 100 kilometers.
  defp same_quantity(unit_2, unit_1) do
    if Conversion.convertible?(unit_2.parsed, unit_1.parsed) do
      :ok
    else
      {:error, Conversion.not_convertible(unit_2.name, unit_1.name)}
    end
  end

  # When two operands share the same base dimension, align the second
  # operand's unit to the first's before combining. This lets the
  # canonical consolidation/cancellation correctly merge same-dimension
  # units (e.g. mm * m -> square-millimeter, mm / m -> dimensionless).
  # Operands with different base dimensions pass through unchanged.
  defp maybe_align_units(unit_2, unit_1) do
    if Localize.Unit.Conversion.convertible?(unit_1.parsed, unit_2.parsed) do
      Unit.convert(unit_2, unit_1.name)
    else
      {:ok, unit_2}
    end
  end

  # The second operand with each of its units that stands opposite one of the
  # same kind in the first written as that one, so that the two cancel. Its
  # numerator is set against the first's denominator in a product, and its
  # numerator in a quotient.
  defp cancelling(%Unit{value: value, parsed: {:unit, kw_2} = parsed}, [{against, kw_1}]) do
    numerator = units_against(kw_2, :numerator, Keyword.get(kw_1, against, []))
    denominator = units_against(kw_2, :denominator, Keyword.get(kw_1, opposite(against), []))
    written = {:unit, Keyword.merge(kw_2, numerator: numerator, denominator: denominator)}

    if written == parsed do
      {:ok, value, parsed}
    else
      with {:ok, converted} <- Conversion.convert_parsed(value, parsed, written, :same) do
        {:ok, converted, written}
      end
    end
  end

  defp opposite(:numerator) do
    :denominator
  end

  defp opposite(:denominator) do
    :numerator
  end

  defp units_against(keyword, side, others) do
    keyword
    |> Keyword.get(side, [])
    |> Enum.map(&unit_against(&1, others))
  end

  defp unit_against({:single_unit, _options} = unit, others) do
    if Enum.any?(others, &same_unit?(unit, &1)) do
      unit
    else
      Enum.find_value(others, unit, &written_as(unit, &1))
    end
  end

  defp unit_against(constant, _others) do
    constant
  end

  defp same_unit?({:single_unit, options_1}, {:single_unit, options_2}) do
    options_1[:prefix] == options_2[:prefix] and options_1[:base] == options_2[:base]
  end

  defp same_unit?(_unit, _constant) do
    false
  end

  # A `square-foot` against a `meter` is a `square-meter`, and a `liter`
  # against a `cubic-meter` is a `cubic-meter`. A gallon against a mile is
  # neither, though a gallon is a cubic length.
  defp written_as({:single_unit, options} = unit, {:single_unit, _options} = other) do
    first_powers = [first_power(unit), first_power(other)]

    cond do
      not Enum.all?(first_powers, &Conversion.factor_only?/1) -> nil
      one_kind?(first_powers) -> with_power(other, options[:power])
      one_kind?(Enum.map([unit, other], &Conversion.single_unit_ast/1)) -> other
      true -> nil
    end
  end

  defp written_as(_unit, _constant) do
    nil
  end

  defp one_kind?([ast_1, ast_2]) do
    Conversion.convertible?(ast_1, ast_2)
  end

  defp first_power(unit) do
    unit
    |> with_power(nil)
    |> Conversion.single_unit_ast()
  end

  defp with_power({:single_unit, options}, power) do
    {:single_unit, Keyword.put(options, :power, power)}
  end

  # The result of a compound unit operation: the bare scalar where all units
  # cancel, and otherwise a unit built from the canonical AST.
  #
  # A constant such as the 100 of `liter-per-100-kilometer` counts the units
  # below it, so it stays in the name only while they are the same ones.
  # Otherwise it is taken into the value: 400 `kilometer` at 7
  # `liter-per-100-kilometer` is 28 `liter`.
  defp build_compound_result(value, numerator, denominator) do
    {above, numerator_units} = Enum.split_with(numerator, &constant?/1)
    {below, denominator_units} = Enum.split_with(denominator, &constant?/1)
    result = Canonical.from_components(numerator_units, denominator_units)

    if counted_units?(above, below, denominator_units, result) do
      {:ok, compound_unit(value, Canonical.from_components(numerator, denominator))}
    else
      with {:ok, value} <- without_constants(value, above, below) do
        {:ok, compound_unit(value, result)}
      end
    end
  end

  defp constant?({:constant, _digits}) do
    true
  end

  defp constant?(_unit) do
    false
  end

  # Whether the units a single constant below the "per" counts are all left.
  defp counted_units?([], [_constant], denominator_units, {_name, {:unit, keyword}}) do
    {_denominator_name, denominator} = Canonical.from_components(denominator_units, [])
    match?({:unit, [_ | _]}, denominator) and units_above(denominator) == keyword[:denominator]
  end

  defp counted_units?(_above, _below, _denominator_units, _result) do
    false
  end

  defp units_above({:unit, keyword}) do
    keyword[:numerator]
  end

  defp without_constants(value, [], []) do
    {:ok, value}
  end

  defp without_constants(value, above, below) do
    counted = {:unit, type: nil, numerator: above, denominator: below}
    Conversion.convert_parsed(value, counted, @no_units, :same)
  end

  defp compound_unit(value, {:dimensionless, nil}) do
    value
  end

  defp compound_unit(value, {name, ast}) do
    Unit.from_ast(value, name, ast)
  end

  @doc """
  Simplifies a product or quotient of units to a unit of fewer parts.

  `mult/2` and `div/2` cancel only units that are written alike or
  measure the same quantity, so 6 `joule` divided by 2 `newton` is 3
  `joule-per-newton`. This function reduces the parts to SI base units,
  which gives 3 `meter`, and writes a quantity that has an SI unit of its
  own in that unit: `newton`, `pascal`, `joule`, `watt`, `coulomb`,
  `volt`, `ohm`, `siemens`, `farad`, `weber`, `henry` or `tesla`.

  A unit is returned as it is where the result would have as many parts,
  as for `kilometer-per-minute`, and where it is a single unit, a mixed
  unit, a rate of consumption, a product or quotient of `lumen` or `lux`,
  or a compound CLDR lists as a unit, such as `kilowatt-hour`. The exception
  is `newton-meter`, which is a `joule`. A torque, which is not an energy,
  should not be simplified.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value, or a number, as
    `div/2` returns where every unit cancels.

  ### Returns

  * `{:ok, unit}` with the simplified unit, or `unit` where there is none,
    or

  * `{:ok, number}` if every unit cancels or `unit` is a number, or

  * `{:error, reason}` if the unit has no value, or a part of it cannot be
    converted.

  ### Examples

      iex> energy = Localize.Unit.new!(6, "joule")
      iex> force = Localize.Unit.new!(2, "newton")
      iex> {:ok, quotient} = Localize.Unit.Math.div(energy, force)
      iex> {:ok, distance} = Localize.Unit.Math.simplify(quotient)
      iex> {distance.value, distance.name}
      {3.0, "meter"}

      iex> force = Localize.Unit.new!(5, "kilogram-meter-per-square-second")
      iex> {:ok, force} = Localize.Unit.Math.simplify(force)
      iex> {force.value, force.name}
      {5.0, "newton"}

  """
  @spec simplify(Unit.t() | number() | Decimal.t()) ::
          {:ok, Unit.t() | number() | Decimal.t()} | {:error, Exception.t()}
  def simplify(%Unit{value: nil}) do
    {:error, no_value_error("simplify")}
  end

  def simplify(%Unit{parsed: {:mixed_unit, _units}} = unit) do
    {:ok, unit}
  end

  def simplify(%Unit{parsed: parsed} = unit) do
    if simplifiable?(unit) do
      with {:ok, powers} <- BaseUnit.decompose(parsed) do
        simplify_to(unit, dimensions(powers))
      end
    else
      {:ok, unit}
    end
  end

  def simplify(number) when is_number(number) or is_struct(number, Decimal) do
    {:ok, number}
  end

  def simplify(unit) do
    {:error, invalid_unit(unit)}
  end

  defp simplifiable?(%Unit{name: "newton-meter"}) do
    true
  end

  defp simplifiable?(%Unit{name: name, parsed: parsed}) do
    count_parts(parsed) > 1 and not listed?(name) and not consumption?(name)
  end

  # Whether CLDR lists the compound as a unit, which it does by the name the
  # unit formatter reads, `kilowatt_hour`.
  defp listed?(name) do
    key = String.replace(name, "-", "_")
    not is_nil(Localize.Unit.Data.unit_category(key))
  end

  # CLDR keeps `liter-per-kilometer` apart from the area it reduces to.
  defp consumption?(name) do
    case Unit.unit_category(name) do
      {:ok, category} -> category in ["consumption", "consumption-inverse"]
      {:error, _no_category} -> false
    end
  end

  defp count_parts({:unit, keyword}) do
    parts = Keyword.get(keyword, :numerator, []) ++ Keyword.get(keyword, :denominator, [])
    Enum.count(parts, &(not constant?(&1)))
  end

  # The base unit of a ratio is one part, which is the number 1.
  defp dimensions(powers) do
    powers
    |> Enum.reject(fn {base, power} -> base == "part" or power == 0 end)
    |> Map.new()
  end

  defp simplify_to(%Unit{value: value, parsed: parsed}, powers) when powers == %{} do
    Conversion.convert_parsed(value, parsed, @no_units, :same)
  end

  defp simplify_to(%Unit{} = unit, powers) do
    name = Map.get(@named_units, powers)

    cond do
      is_binary(name) -> rewrite(unit, name)
      luminous_flux?(powers, unit.parsed) -> {:ok, unit}
      map_size(powers) < count_parts(unit.parsed) -> rewrite(unit, BaseUnit.recompose(powers))
      true -> {:ok, unit}
    end
  end

  # CLDR reduces a lumen to a candela, as the steradian between them has no
  # dimension, so a flux of 5 `lux-square-meter` would be written as an
  # intensity of 5 `candela`.
  defp luminous_flux?(%{"candela" => _power}, {:unit, keyword}) do
    parts = Keyword.get(keyword, :numerator, []) ++ Keyword.get(keyword, :denominator, [])
    Enum.any?(parts, &flux_unit?/1)
  end

  defp luminous_flux?(_powers, _parsed) do
    false
  end

  defp flux_unit?({:single_unit, single_unit}) do
    single_unit[:base] in ["lumen", "lux"]
  end

  defp flux_unit?(_constant) do
    false
  end

  defp rewrite(%Unit{value: value, parsed: parsed}, name) do
    with {:ok, target} <- Localize.Unit.Parser.parse(name),
         {:ok, value} <- Conversion.convert_parsed(value, parsed, target, :same) do
      Unit.new(value, name)
    end
  end

  # ── Value-preserving functions ───────────────────────────────────────
  #
  # These apply a scalar function to the unit's value while keeping
  # the unit type unchanged.

  @doc """
  Returns the absolute value of a unit.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the absolute value.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(-5, "meter")
      iex> {:ok, result} = Localize.Unit.Math.abs(u)
      iex> result.value
      5

  """
  @spec abs(Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def abs(%Unit{parsed: {:mixed_unit, _units}} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def abs(%Unit{value: value} = unit) when not is_nil(value) do
    {:ok, %{unit | value: abs_value(value)}}
  end

  def abs(%Unit{value: nil}) do
    {:error, no_value_error("abs")}
  end

  def abs(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Rounds the value of a unit to the nearest integer or to the
  specified number of decimal places using the given rounding mode.

  Float inputs are routed through `Decimal` so every mode produces
  consistent results; the return value preserves the input value's
  numeric type (float in / float out, Decimal in / Decimal out,
  integer in / integer out).

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  * `places` is the number of decimal places to round to. Defaults to 0.
    A negative number rounds to tens, hundreds and so on, whatever the
    value's type.

  * `mode` is the rounding mode. One of `:half_up` (default),
    `:half_even`, `:half_down`, `:up`, `:down`, `:ceiling`, or `:floor`.

  ### Returns

  * `{:ok, unit}` with the rounded value.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(3.7, "kilogram")
      iex> {:ok, result} = Localize.Unit.Math.round(u)
      iex> result.value
      4.0

      iex> {:ok, u} = Localize.Unit.new(2.5, "kilogram")
      iex> {:ok, result} = Localize.Unit.Math.round(u, 0, :half_even)
      iex> result.value
      2.0

  """
  @spec round(Unit.t(), integer(), atom()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def round(unit, places \\ 0, mode \\ :half_up)

  def round(%Unit{parsed: {:mixed_unit, _units}} = unit, _places, _mode) do
    {:error, mixed_unit_error(unit)}
  end

  def round(%Unit{value: value} = unit, places, mode)
      when not is_nil(value) and is_integer(places) and mode in @rounding_modes do
    {:ok, %{unit | value: round_value(value, places, mode)}}
  end

  def round(%Unit{value: nil}, _places, _mode) do
    {:error, no_value_error("round")}
  end

  def round(%Unit{}, places, _mode) when not is_integer(places) do
    {:error, Localize.Utils.Helpers.invalid_value(places, "an integer number of places")}
  end

  def round(%Unit{}, _places, mode) do
    {:error,
     Localize.InvalidValueError.exception(
       value: mode,
       expected: :rounding_mode,
       allowed_values: @rounding_modes
     )}
  end

  def round(unit, _places, _mode) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Rounds the value of a unit up to the nearest integer.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the ceiling value.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(3.2, "meter")
      iex> {:ok, result} = Localize.Unit.Math.ceil(u)
      iex> result.value
      4

  """
  @spec ceil(Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def ceil(%Unit{parsed: {:mixed_unit, _units}} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def ceil(%Unit{value: value} = unit) when not is_nil(value) do
    {:ok, %{unit | value: ceil_value(value)}}
  end

  def ceil(%Unit{value: nil}) do
    {:error, no_value_error("ceil")}
  end

  def ceil(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Rounds the value of a unit down to the nearest integer.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the floor value.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(3.7, "meter")
      iex> {:ok, result} = Localize.Unit.Math.floor(u)
      iex> result.value
      3

  """
  @spec floor(Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def floor(%Unit{parsed: {:mixed_unit, _units}} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def floor(%Unit{value: value} = unit) when not is_nil(value) do
    {:ok, %{unit | value: floor_value(value)}}
  end

  def floor(%Unit{value: nil}) do
    {:error, no_value_error("floor")}
  end

  def floor(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Truncates the value of a unit toward zero.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the truncated value.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(3.7, "meter")
      iex> {:ok, result} = Localize.Unit.Math.trunc(u)
      iex> result.value
      3

      iex> {:ok, u} = Localize.Unit.new(-3.7, "meter")
      iex> {:ok, result} = Localize.Unit.Math.trunc(u)
      iex> result.value
      -3

  """
  @spec trunc(Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}

  def trunc(%Unit{parsed: {:mixed_unit, _units}} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def trunc(%Unit{value: value} = unit) when not is_nil(value) do
    {:ok, %{unit | value: trunc_value(value)}}
  end

  def trunc(%Unit{value: nil}) do
    {:error, no_value_error("trunc")}
  end

  def trunc(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Raises a unit to a whole power.

  Both the value and the unit are raised, so 3 `meter` to the power of 2
  is 9 `square-meter`, as multiplying the unit by itself gives. A
  negative exponent gives the inverse of the power.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  * `exponent` is an integer.

  ### Returns

  * `{:ok, unit}` with the value and the unit raised to `exponent`, the
    value a `Decimal` when it lies past the float range, or

  * `{:ok, number}` when no unit is left, as where `exponent` is 0, or

  * `{:error, reason}` if `exponent` is not an integer or gives a unit
    a power above #{@max_power}, the value is zero and `exponent` is
    negative, or the result lies past Decimal's exponent range.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(3, "meter")
      iex> {:ok, area} = Localize.Unit.Math.pow(u, 2)
      iex> {area.value, area.name}
      {9, "square-meter"}

      iex> {:ok, u} = Localize.Unit.new(10, "meter-per-second")
      iex> {:ok, result} = Localize.Unit.Math.pow(u, -2)
      iex> {result.value, result.name}
      {0.01, "square-second-per-square-meter"}

  """
  @spec pow(Unit.t(), integer()) ::
          {:ok, Unit.t() | number() | Decimal.t()} | {:error, Exception.t()}

  def pow(%Unit{parsed: {:mixed_unit, _units}} = unit, _exponent) do
    {:error, mixed_unit_error(unit)}
  end

  def pow(%Unit{value: nil}, _exponent) do
    {:error, no_value_error(:pow)}
  end

  def pow(%Unit{}, exponent) when not is_integer(exponent) do
    {:error, Localize.Utils.Helpers.invalid_value(exponent, "an integer")}
  end

  def pow(%Unit{}, 0) do
    {:ok, 1}
  end

  def pow(%Unit{} = unit, 1) do
    {:ok, unit}
  end

  def pow(%Unit{} = unit, -1) do
    invert(unit)
  end

  def pow(%Unit{value: value, parsed: {:unit, keyword}}, exponent) do
    degree = Kernel.abs(exponent)
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    with :ok <- power_in_range(numerator ++ denominator, degree, exponent),
         {:ok, raised_value} <- Arithmetic.pow(value, exponent),
         above = raise_components(numerator, degree),
         below = raise_components(denominator, degree),
         {:ok, result} <- raised_unit(raised_value, above, below, exponent),
         :ok <- power_in_range(components(result), 1, exponent) do
      {:ok, result}
    end
  end

  def pow(unit, _exponent) do
    {:error, invalid_unit(unit)}
  end

  # ── Functions of two units ─────────────────────────────────────────

  @doc """
  Returns the smaller of two units.

  The quantities are compared as `Localize.Unit.compare/2` compares them,
  and the smaller is returned as it was given, in its own unit.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value, of the same
    quantity as `unit_1`.

  ### Returns

  * `{:ok, unit}` with the smaller unit, or `unit_1` if the two are
    equal, or

  * `{:error, reason}` if the units are not of the same quantity, either
    has no value, or either value is NaN.

  ### Examples

      iex> mile = Localize.Unit.new!(1, "mile")
      iex> kilometer = Localize.Unit.new!(1, "kilometer")
      iex> {:ok, shorter} = Localize.Unit.Math.min(mile, kilometer)
      iex> shorter.name
      "kilometer"

  """
  @spec min(Unit.t(), Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}
  def min(unit_1, unit_2) do
    case Unit.compare(unit_1, unit_2) do
      {:error, _exception} = error -> error
      :gt -> {:ok, unit_2}
      _less_or_equal -> {:ok, unit_1}
    end
  end

  @doc """
  Returns the larger of two units.

  The quantities are compared as `Localize.Unit.compare/2` compares them,
  and the larger is returned as it was given, in its own unit.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value, of the same
    quantity as `unit_1`.

  ### Returns

  * `{:ok, unit}` with the larger unit, or `unit_1` if the two are
    equal, or

  * `{:error, reason}` if the units are not of the same quantity, either
    has no value, or either value is NaN.

  ### Examples

      iex> mile = Localize.Unit.new!(1, "mile")
      iex> kilometer = Localize.Unit.new!(1, "kilometer")
      iex> {:ok, longer} = Localize.Unit.Math.max(mile, kilometer)
      iex> longer.name
      "mile"

  """
  @spec max(Unit.t(), Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}
  def max(unit_1, unit_2) do
    case Unit.compare(unit_1, unit_2) do
      {:error, _exception} = error -> error
      :lt -> {:ok, unit_2}
      _greater_or_equal -> {:ok, unit_1}
    end
  end

  @doc """
  Computes what is left of a unit after taking another from it a whole
  number of times.

  The remainder is exact until it is written as a number, so 1 `meter`
  is a whole number of 10 `centimeter`. It has the sign of `unit_2`, as
  that of `Integer.mod/2` has the sign of the divisor.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value, of the same
    quantity as `unit_1`.

  ### Returns

  * `{:ok, unit}` with the remainder in the unit of `unit_1`, or

  * `{:error, reason}` if the units are not of the same quantity, either
    has no value, `unit_1` is a mixed unit, `unit_2` is zero, or either
    value is infinite.

  ### Examples

      iex> film = Localize.Unit.new!(135, "minute")
      iex> hour = Localize.Unit.new!(1, "hour")
      iex> {:ok, left} = Localize.Unit.Math.mod(film, hour)
      iex> {left.value, left.name}
      {15.0, "minute"}

  """
  @spec mod(Unit.t(), Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}
  def mod(unit_1, unit_2) do
    with {:ok, numbers} <- exact_operands("mod", unit_1, unit_2),
         {:ok, remainder} <- remainder(numbers, unit_1, unit_2),
         {:ok, value} <- Conversion.to_number(remainder, result_type(unit_1, unit_2)) do
      {:ok, %{unit_1 | value: value}}
    end
  end

  @doc """
  Computes the length of the hypotenuse of a right triangle from its
  other two sides: the square root of the sum of the squares.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value, of the same
    quantity as `unit_1`.

  ### Returns

  * `{:ok, unit}` with the result in the unit of `unit_1`, a `Decimal`
    where either value is one or no float holds the result, or

  * `{:error, reason}` if the units are not of the same quantity, either
    has no value, or `unit_1` is a mixed unit.

  ### Examples

      iex> east = Localize.Unit.new!(3, "kilometer")
      iex> north = Localize.Unit.new!(4000, "meter")
      iex> {:ok, distance} = Localize.Unit.Math.hypot(east, north)
      iex> {distance.value, distance.name}
      {5.0, "kilometer"}

  """
  @spec hypot(Unit.t(), Unit.t()) :: {:ok, Unit.t()} | {:error, Exception.t()}
  def hypot(unit_1, unit_2) do
    with {:ok, numbers} <- exact_operands("hypot", unit_1, unit_2),
         {:ok, value} <- hypotenuse(numbers, result_type(unit_1, unit_2)) do
      {:ok, %{unit_1 | value: value}}
    end
  end

  @doc """
  Computes the angle to the point `x`, `y` from the positive x axis.

  The signs of both decide the quadrant, which the arc tangent of their
  quotient does not tell.

  ### Arguments

  * `y` is a `%Localize.Unit{}` struct with a value, or a number.

  * `x` is a `%Localize.Unit{}` struct with a value, of the same quantity
    as `y`, or a number where `y` is one.

  ### Returns

  * `{:ok, number}` with the angle in radians, above -π and up to π, and
    0.0 where both are zero, or

  * `{:error, reason}` if the units are not of the same quantity, either
    has no value, `y` is a mixed unit, or either value is NaN or
    infinite.

  ### Examples

      iex> north = Localize.Unit.new!(1, "kilometer")
      iex> west = Localize.Unit.new!(-1000, "meter")
      iex> Localize.Unit.Math.atan2(north, west)
      {:ok, 2.356194490192345}

      iex> Localize.Unit.Math.atan2(1, 0)
      {:ok, 1.5707963267948966}

  """
  @spec atan2(Unit.t() | number() | Decimal.t(), Unit.t() | number() | Decimal.t()) ::
          {:ok, float()} | {:error, Exception.t()}
  def atan2(y, x) when is_float(y) and is_float(x) and y != 0 and x != 0 do
    {:ok, :math.atan2(y, x)}
  end

  def atan2(y, x)
      when (is_number(y) or is_struct(y, Decimal)) and (is_number(x) or is_struct(x, Decimal)) do
    with {:ok, numbers} <- Conversion.exact_numbers(y, @no_units, x, @no_units) do
      angle(numbers, y, x)
    end
  end

  def atan2(y, x) do
    with {:ok, numbers} <- exact_operands("atan2", y, x) do
      angle(numbers, y.value, x.value)
    end
  end

  # ── Root functions ─────────────────────────────────────────────────
  #
  # sqrt and cbrt reduce the powers of each dimension component.
  # For example sqrt(square-meter) → meter, sqrt(meter^4) → meter^2.
  # All powers must be evenly divisible by the root degree.

  @doc """
  Computes the square root of a unit.

  The unit must have even powers on all dimension components.
  For example, `sqrt(9 square-meter)` produces `3 meter`, but
  `sqrt(9 cubic-meter)` returns an error.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the square root of the value and halved unit
    powers. The root of a `Decimal` is a `Decimal`, and that of any
    other number a float where one holds it, or

  * `{:ok, number}` when no unit is left, as for
    `square-meter-per-square-meter`, or

  * `{:error, reason}` if any dimension has an odd power, or the value
    is negative.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(9, "square-meter")
      iex> {:ok, result} = Localize.Unit.Math.sqrt(u)
      iex> result.value
      3.0
      iex> result.name
      "meter"

  """
  @spec sqrt(Unit.t()) :: {:ok, Unit.t() | number() | Decimal.t()} | {:error, Exception.t()}

  def sqrt(%Unit{value: value, parsed: {:unit, kw}} = _unit) when not is_nil(value) do
    root_unit(value, kw, 2, "square root")
  end

  def sqrt(%Unit{value: nil}) do
    {:error, no_value_error("sqrt")}
  end

  def sqrt(%Unit{} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def sqrt(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Computes the cube root of a unit.

  The unit must have powers divisible by 3 on all dimension components.
  For example, `cbrt(27 cubic-meter)` produces `3 meter`.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` with the cube root of the value, negative for a
    negative value, and divided unit powers. The root of a `Decimal` is
    a `Decimal`, and that of any other number a float where one holds
    it, or

  * `{:ok, number}` when no unit is left, as for
    `cubic-meter-per-cubic-meter`, or

  * `{:error, reason}` if any dimension has a power not divisible by 3.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(27, "cubic-meter")
      iex> {:ok, result} = Localize.Unit.Math.cbrt(u)
      iex> result.value
      3.0
      iex> result.name
      "meter"

  """
  @spec cbrt(Unit.t()) :: {:ok, Unit.t() | number() | Decimal.t()} | {:error, Exception.t()}

  def cbrt(%Unit{value: value, parsed: {:unit, kw}} = _unit) when not is_nil(value) do
    root_unit(value, kw, 3, "cube root")
  end

  def cbrt(%Unit{value: nil}) do
    {:error, no_value_error("cbrt")}
  end

  def cbrt(%Unit{} = unit) do
    {:error, mixed_unit_error(unit)}
  end

  def cbrt(unit) do
    {:error, invalid_unit(unit)}
  end

  # ── Dimensionless functions ────────────────────────────────────────
  #
  # Trig and logarithmic functions require a dimensionless (bare number)
  # or a unit whose dimensions have all cancelled. They return a bare
  # number, not a unit.

  # ── Public dimensionless function wrappers ──

  @doc """
  Computes the sine of a dimensionless unit value (angle or ratio).

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the sine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> {:ok, result} = Localize.Unit.Math.sin(u)
      iex> result
      0.0

      iex> {:ok, u} = Localize.Unit.new(90, "degree")
      iex> Localize.Unit.Math.sin(u)
      {:ok, 1.0}

  """
  @spec sin(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def sin(unit_or_number) do
    apply_dimensionless(:sin, unit_or_number)
  end

  @doc """
  Computes the cosine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the cosine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.cos(u)
      {:ok, 1.0}

      iex> {:ok, u} = Localize.Unit.new(0.5, "revolution")
      iex> Localize.Unit.Math.cos(u)
      {:ok, -1.0}

  """
  @spec cos(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def cos(unit_or_number) do
    apply_dimensionless(:cos, unit_or_number)
  end

  @doc """
  Computes the tangent of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the tangent of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.tan(u)
      {:ok, 0.0}

  """
  @spec tan(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def tan(unit_or_number) do
    apply_dimensionless(:tan, unit_or_number)
  end

  @doc """
  Computes the arc sine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the arc sine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.asin(u)
      {:ok, 0.0}

  """
  @spec asin(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def asin(unit_or_number) do
    apply_dimensionless(:asin, unit_or_number)
  end

  @doc """
  Computes the arc cosine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the arc cosine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(1, "radian")
      iex> Localize.Unit.Math.acos(u)
      {:ok, 0.0}

  """
  @spec acos(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def acos(unit_or_number) do
    apply_dimensionless(:acos, unit_or_number)
  end

  @doc """
  Computes the arc tangent of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the arc tangent of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.atan(u)
      {:ok, 0.0}

  """
  @spec atan(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def atan(unit_or_number) do
    apply_dimensionless(:atan, unit_or_number)
  end

  @doc """
  Computes the hyperbolic sine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the hyperbolic sine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.sinh(u)
      {:ok, 0.0}

  """
  @spec sinh(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def sinh(unit_or_number) do
    apply_dimensionless(:sinh, unit_or_number)
  end

  @doc """
  Computes the hyperbolic cosine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the hyperbolic cosine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.cosh(u)
      {:ok, 1.0}

  """
  @spec cosh(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def cosh(unit_or_number) do
    apply_dimensionless(:cosh, unit_or_number)
  end

  @doc """
  Computes the hyperbolic tangent of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the hyperbolic tangent of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.tanh(u)
      {:ok, 0.0}

  """
  @spec tanh(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def tanh(unit_or_number) do
    apply_dimensionless(:tanh, unit_or_number)
  end

  @doc """
  Computes the inverse hyperbolic sine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the inverse hyperbolic sine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.asinh(u)
      {:ok, 0.0}

  """
  @spec asinh(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def asinh(unit_or_number) do
    apply_dimensionless(:asinh, unit_or_number)
  end

  @doc """
  Computes the inverse hyperbolic cosine of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the inverse hyperbolic cosine of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(1, "radian")
      iex> Localize.Unit.Math.acosh(u)
      {:ok, 0.0}

  """
  @spec acosh(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def acosh(unit_or_number) do
    apply_dimensionless(:acosh, unit_or_number)
  end

  @doc """
  Computes the inverse hyperbolic tangent of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the inverse hyperbolic tangent of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.atanh(u)
      {:ok, 0.0}

  """
  @spec atanh(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def atanh(unit_or_number) do
    apply_dimensionless(:atanh, unit_or_number)
  end

  @doc """
  Computes e^x for a dimensionless unit value.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with e raised to the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> Localize.Unit.Math.exp(u)
      {:ok, 1.0}

  """
  @spec exp(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def exp(unit_or_number) do
    apply_dimensionless(:exp, unit_or_number)
  end

  @doc """
  Computes the natural logarithm of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the natural logarithm of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(1, "radian")
      iex> Localize.Unit.Math.ln(u)
      {:ok, 0.0}

      iex> {:ok, u} = Localize.Unit.new(100, "percent")
      iex> Localize.Unit.Math.ln(u)
      {:ok, 0.0}

  """
  @spec ln(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def ln(unit_or_number) do
    apply_dimensionless(:ln, unit_or_number)
  end

  @doc """
  Computes the base-10 logarithm of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the base-10 logarithm of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(100, "radian")
      iex> Localize.Unit.Math.log(u)
      {:ok, 2.0}

  """
  @spec log(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def log(unit_or_number) do
    apply_dimensionless(:log, unit_or_number)
  end

  @doc """
  Computes the base-2 logarithm of a dimensionless unit or a number.

  ### Arguments

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the base-2 logarithm of the value.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(8, "radian")
      iex> Localize.Unit.Math.log2(u)
      {:ok, 3.0}

  """
  @spec log2(Unit.t() | number() | Decimal.t()) :: {:ok, number()} | {:error, Exception.t()}
  def log2(unit_or_number) do
    apply_dimensionless(:log2, unit_or_number)
  end

  # ── apply_dimensionless/2 ──

  @doc """
  Applies a trigonometric, hyperbolic, or transcendental function to
  a dimensionless unit or a number.

  A unit must be dimensionless, as `Localize.Unit.dimensionless?/1`
  tells: an angle, a ratio, a unit whose parts cancel, or a product or
  quotient of these. Units with physical dimensions (length, mass, etc.)
  are rejected.

  An angle is taken in radians and a ratio as the plain ratio, whatever
  unit either is written in, so `sin` of `90 degree` is 1, `ln` of
  `100 percent` is 0 and `log` of `1 meter-per-kilometer` is -3. A
  number is taken as it is, so an angle given as one is in radians. The
  functions are of floats, so NaN, an infinity and a number beyond the
  range of a float are outside the domain of each.

  Supported function names: #{Enum.map_join(@all_dimensionless_fns, ", ", &"`:#{&1}`")}.

  ### Arguments

  * `name` is an atom naming the function.

  * `unit_or_number` is a `%Localize.Unit{}` struct with a value, or a
    number.

  ### Returns

  * `{:ok, number}` with the function result.

  * `{:error, reason}` if the unit is not dimensionless or has no value, or its value is outside the domain of the function.

  ### Examples

      iex> {:ok, u} = Localize.Unit.new(0, "radian")
      iex> {:ok, result} = Localize.Unit.Math.apply_dimensionless(:sin, u)
      iex> result
      0.0

      iex> {:ok, u} = Localize.Unit.new(90, "degree")
      iex> Localize.Unit.Math.apply_dimensionless(:sin, u)
      {:ok, 1.0}

      iex> {:ok, u} = Localize.Unit.new(100, "percent")
      iex> Localize.Unit.Math.apply_dimensionless(:ln, u)
      {:ok, 0.0}

      iex> Localize.Unit.Math.apply_dimensionless(:exp, 0)
      {:ok, 1.0}

  """
  @spec apply_dimensionless(atom(), Unit.t() | number() | Decimal.t()) ::
          {:ok, number()} | {:error, Exception.t()}

  def apply_dimensionless(name, number)
      when name in @all_dimensionless_fns and is_float(number) do
    apply_math_fn(name, number)
  end

  def apply_dimensionless(name, number)
      when name in @all_dimensionless_fns and (is_number(number) or is_struct(number, Decimal)) do
    with {:ok, float} <- plain_float(name, number, @no_units, @no_units) do
      apply_math_fn(name, float)
    end
  end

  def apply_dimensionless(name, %Unit{value: value} = unit)
      when name in @all_dimensionless_fns and not is_nil(value) do
    with {:ok, ratio} <- dimensionless_value(name, unit) do
      apply_math_fn(name, ratio)
    end
  end

  def apply_dimensionless(name, %Unit{value: nil}) do
    {:error, no_value_error(name)}
  end

  def apply_dimensionless(name, unit) when name in @dimensionless_fns or name in @log_fns do
    {:error, invalid_unit(unit)}
  end

  def apply_dimensionless(name, _unit) do
    {:error, unknown_function(name)}
  end

  # `:math` raises `ArithmeticError` for a number outside a function's
  # domain, `ln` of 0 or `asin` of 2, or for a result too large for a
  # float, and has no other API, so it runs isolated and the error is
  # returned.
  defp apply_math_fn(name, x) do
    case Localize.Utils.Helpers.run_isolated(fn -> math_fn(name, x) end) do
      {:ok, result} -> {:ok, result}
      {:error, _exception} -> {:error, outside_domain(name, x)}
    end
  end

  defp math_fn(:sin, x) do
    :math.sin(x)
  end

  defp math_fn(:cos, x) do
    :math.cos(x)
  end

  defp math_fn(:tan, x) do
    :math.tan(x)
  end

  defp math_fn(:asin, x) do
    :math.asin(x)
  end

  defp math_fn(:acos, x) do
    :math.acos(x)
  end

  defp math_fn(:atan, x) do
    :math.atan(x)
  end

  defp math_fn(:exp, x) do
    :math.exp(x)
  end

  defp math_fn(:sinh, x) do
    :math.sinh(x)
  end

  defp math_fn(:cosh, x) do
    :math.cosh(x)
  end

  defp math_fn(:tanh, x) do
    :math.tanh(x)
  end

  defp math_fn(:asinh, x) do
    :math.asinh(x)
  end

  defp math_fn(:acosh, x) do
    :math.acosh(x)
  end

  defp math_fn(:atanh, x) do
    :math.atanh(x)
  end

  defp math_fn(:ln, x) do
    :math.log(x)
  end

  defp math_fn(:log, x) do
    :math.log10(x)
  end

  defp math_fn(:log2, x) do
    :math.log2(x)
  end

  # The number a function is applied to: an angle's measure in radians and
  # a ratio's plain value, whatever unit either is written in. A unit whose
  # base cannot be found is taken as the bare number it was given as.
  defp dimensionless_value(name, %Unit{value: value, parsed: parsed} = unit) do
    case BaseUnit.decompose(parsed) do
      {:ok, powers} -> plain_value(name, unit, powers)
      {:error, _exception} -> {:ok, to_float(value)}
    end
  end

  defp plain_value(name, %Unit{value: value, parsed: parsed}, powers) do
    if BaseUnit.dimensionless?(powers) do
      with {:ok, radians_and_parts} <- radians_and_parts(powers) do
        plain_float(name, value, parsed, radians_and_parts)
      end
    else
      {:error, not_dimensionless(name, BaseUnit.recompose(powers))}
    end
  end

  defp plain_float(name, value, from, to) do
    with {:ok, number} <- Conversion.convert_parsed(value, from, to, :same) do
      if float_range?(number) do
        {:ok, to_float(number)}
      else
        {:error, outside_domain(name, number)}
      end
    end
  end

  defp float_range?(%Decimal{coef: coef}) when coef in [:NaN, :inf] do
    false
  end

  defp float_range?(%Decimal{} = number) do
    magnitude = Decimal.abs(number)
    Decimal.compare(magnitude, @max_float) != :gt
  end

  defp float_range?(_float) do
    true
  end

  # The unit of the powers with radians for revolutions. A unit whose parts
  # cancel is a number of no unit at all, which has no name to parse.
  defp radians_and_parts(powers) when powers == %{} do
    {:ok, @no_units}
  end

  defp radians_and_parts(powers) do
    powers
    |> Map.new(&radians/1)
    |> BaseUnit.recompose()
    |> Localize.Unit.Parser.parse()
  end

  defp radians({"revolution", power}) do
    {"radian", power}
  end

  defp radians(part) do
    part
  end

  # ── Private arithmetic ──────────────────────────────────────────────

  # All arithmetic helpers handle Decimal transparently: if either operand
  # is a Decimal the result is a Decimal, otherwise plain number arithmetic.

  defp negate_value(%Decimal{} = value) do
    Decimal.negate(value)
  end

  defp negate_value(value) do
    -value
  end

  defp abs_value(%Decimal{} = value) do
    Decimal.abs(value)
  end

  defp abs_value(value) do
    Kernel.abs(value)
  end

  # Decimal supports every rounding mode natively. Floats are routed
  # through Decimal so we get consistent semantics for `:half_even`,
  # `:ceiling`, `:floor`, and `:down` — Erlang/Elixir's built-in float
  # round only handles `:half_up`.
  defp round_value(%Decimal{} = value, places, mode) do
    Localize.Utils.Decimal.round(value, places, mode)
  end

  defp round_value(value, places, mode) when is_integer(value) do
    Localize.Utils.Math.round(value, places, mode)
  end

  defp round_value(value, places, mode) when is_float(value) do
    value
    |> Localize.Utils.Float.to_decimal()
    |> Localize.Utils.Decimal.round(places, mode)
    |> Localize.Utils.Decimal.to_float()
  end

  # NaN and ±Infinity have no integer part; the value is kept as it is.
  defp ceil_value(%Decimal{coef: coef} = value) when coef in [:NaN, :inf] do
    value
  end

  defp ceil_value(%Decimal{} = value) do
    integer_part(value, :ceiling)
  end

  defp ceil_value(value) when is_float(value) do
    Kernel.ceil(value)
  end

  defp ceil_value(value) when is_integer(value) do
    value
  end

  # NaN and ±Infinity have no integer part; the value is kept as it is.
  defp floor_value(%Decimal{coef: coef} = value) when coef in [:NaN, :inf] do
    value
  end

  defp floor_value(%Decimal{} = value) do
    integer_part(value, :floor)
  end

  defp floor_value(value) when is_float(value) do
    Kernel.floor(value)
  end

  defp floor_value(value) when is_integer(value) do
    value
  end

  # NaN and ±Infinity have no integer part; the value is kept as it is.
  defp trunc_value(%Decimal{coef: coef} = value) when coef in [:NaN, :inf] do
    value
  end

  defp trunc_value(%Decimal{} = value) do
    integer_part(value, :down)
  end

  defp trunc_value(value) when is_float(value) do
    Kernel.trunc(value)
  end

  defp trunc_value(value) when is_integer(value) do
    value
  end

  # The integer a finite `Decimal` rounds to with `mode`. The rounded
  # `Decimal` has exponent 0, or is the number itself when it has no
  # fraction, past the places `Localize.Utils.Decimal.round/3` pads to.
  defp integer_part(value, mode) do
    %Decimal{sign: sign, coef: coef, exp: exp} = Localize.Utils.Decimal.round(value, 0, mode)
    sign * coef * Integer.pow(10, exp)
  end

  defp to_float(%Decimal{} = d) do
    Localize.Utils.Decimal.to_float(d)
  end

  defp to_float(value) when is_integer(value) do
    value / 1
  end

  defp to_float(value) when is_float(value) do
    value
  end

  # ── Helpers of two units ───────────────────────────────────────────

  # The values of two units as exact numbers of the first's unit.
  defp exact_operands(name, %Unit{value: value_1}, %Unit{value: value_2})
       when is_nil(value_1) or is_nil(value_2) do
    {:error, no_value_error(name)}
  end

  defp exact_operands(_name, %Unit{parsed: {:mixed_unit, _units}} = unit_1, %Unit{}) do
    {:error, mixed_unit_error(unit_1)}
  end

  defp exact_operands(_name, %Unit{} = unit_1, %Unit{} = unit_2) do
    with :ok <- same_quantity(unit_2, unit_1) do
      Conversion.exact_numbers(unit_1.value, unit_1.parsed, unit_2.value, unit_2.parsed)
    end
  end

  defp exact_operands(_name, %Unit{}, unit_2) do
    {:error, invalid_unit(unit_2)}
  end

  defp exact_operands(_name, unit_1, _unit_2) do
    {:error, invalid_unit(unit_1)}
  end

  defp result_type(%Unit{value: value_1}, %Unit{value: value_2}) do
    Conversion.result_type([value_1 | List.wrap(value_2)])
  end

  defp remainder({number_1, number_2}, _unit_1, _unit_2)
       when number_1 == :nan or number_2 == :nan do
    {:ok, :nan}
  end

  defp remainder({number_1, _number_2}, unit_1, _unit_2) when is_atom(number_1) do
    {:error, not_finite(unit_1.value)}
  end

  defp remainder({_number_1, number_2}, _unit_1, unit_2) when is_atom(number_2) do
    {:error, not_finite(unit_2.value)}
  end

  defp remainder({_number_1, {0, _denominator}}, _unit_1, unit_2) do
    {:error, Localize.Utils.Helpers.invalid_value(unit_2.value, "a divisor that is not zero")}
  end

  defp remainder({number_1, number_2}, _unit_1, _unit_2) do
    {numerator, denominator} = Exact.divide(number_1, number_2)
    times = Integer.floor_div(numerator, denominator)
    {:ok, Exact.subtract(number_1, Exact.multiply(number_2, {times, 1}))}
  end

  defp not_finite(value) do
    Localize.Utils.Helpers.invalid_value(value, "a finite number")
  end

  defp hypotenuse({number_1, number_2}, _type) when number_1 == :nan or number_2 == :nan do
    {:ok, Decimal.new("NaN")}
  end

  defp hypotenuse({number_1, number_2}, _type) when is_atom(number_1) or is_atom(number_2) do
    {:ok, Decimal.new("Infinity")}
  end

  defp hypotenuse({number_1, number_2}, type) do
    sum = Exact.add(Exact.multiply(number_1, number_1), Exact.multiply(number_2, number_2))

    with {:ok, exact_root} <- Exact.from_number(square_root(Exact.rounded_decimal(sum), type)) do
      Conversion.to_number(exact_root, type)
    end
  end

  # A `Decimal` has the precision of the context, as every `Decimal` result
  # has. A float is found from more digits than it has, whatever the context.
  defp square_root(%Decimal{coef: 0} = zero, _type) do
    zero
  end

  defp square_root(number, :decimal) do
    Localize.Utils.Math.root(number, 2)
  end

  defp square_root(number, :float) do
    Localize.Utils.Math.root_to_precision(number, 2, @root_digits)
  end

  defp angle({number_y, _number_x}, y, _x) when is_atom(number_y) do
    {:error, outside_domain(:atan2, y)}
  end

  defp angle({_number_y, number_x}, _y, x) when is_atom(number_x) do
    {:error, outside_domain(:atan2, x)}
  end

  defp angle({{0, _denominator_y}, {0, _denominator_x}}, _y, _x) do
    {:ok, 0.0}
  end

  # Only the proportion of the two matters, so each is taken against their
  # sum, which brings both within the float range.
  defp angle({number_y, number_x}, _y, _x) do
    sum = Exact.add(magnitude(number_y), magnitude(number_x))
    {:ok, :math.atan2(proportion(number_y, sum), proportion(number_x, sum))}
  end

  defp proportion(number, sum) do
    number
    |> Exact.divide(sum)
    |> Exact.rounded_decimal()
    |> to_float()
  end

  defp magnitude({numerator, denominator}) do
    {Kernel.abs(numerator), denominator}
  end

  # ── Power helpers ──────────────────────────────────────────────────

  defp raised_unit(value, above, below, exponent) do
    if exponent > 0 do
      build_compound_result(value, above, below)
    else
      build_compound_result(value, below, above)
    end
  end

  defp components(%Unit{parsed: {:unit, keyword}}) do
    Keyword.get(keyword, :numerator, []) ++ Keyword.get(keyword, :denominator, [])
  end

  defp components(_number) do
    []
  end

  # Checked before anything is raised, so the exponent is small by the time
  # the value is raised to it, and on the result, where a unit written twice,
  # as in `meter-meter`, has become one of a higher power.
  defp power_in_range(components, degree, exponent) do
    highest =
      components
      |> Enum.map(&component_power/1)
      |> Enum.max(fn -> 1 end)

    if highest * degree <= @max_power do
      :ok
    else
      {:error,
       Localize.Utils.Helpers.invalid_value(
         exponent,
         "an exponent that gives no unit a power above #{@max_power}"
       )}
    end
  end

  defp component_power({:single_unit, options}) do
    power_to_integer(options[:power])
  end

  defp component_power(_constant) do
    1
  end

  # A constant has no power to multiply, so it is written as often as the
  # exponent says.
  defp raise_components(components, degree) do
    Enum.flat_map(components, &raise_component(&1, degree))
  end

  defp raise_component({:single_unit, options} = unit, degree) do
    [with_power(unit, integer_to_power(power_to_integer(options[:power]) * degree))]
  end

  defp raise_component(constant, degree) do
    List.duplicate(constant, degree)
  end

  # ── Root helpers ───────────────────────────────────────────────────

  # Takes the nth root of a unit by dividing all dimension powers by n.
  # Returns {:ok, result} where result is a Unit or bare number (if
  # all dimensions cancel), or {:error, reason}.
  defp root_unit(value, kw, degree, label) do
    {above, numerator} = Enum.split_with(Keyword.get(kw, :numerator, []), &constant?/1)
    {below, denominator} = Enum.split_with(Keyword.get(kw, :denominator, []), &constant?/1)

    # A constant, the 100 of `square-meter-per-100-square-kilometer`, is
    # part of the number the root is taken of.
    with {:ok, rooted_num} <- root_components(numerator, degree, label),
         {:ok, rooted_den} <- root_components(denominator, degree, label),
         {:ok, value} <- without_constants(value, above, below),
         {:ok, rooted_value} <- Arithmetic.root(value, degree) do
      build_compound_result(rooted_value, rooted_num, rooted_den)
    end
  end

  defp root_components(components, degree, label) do
    Enum.reduce_while(components, {:ok, []}, fn {:single_unit, opts}, {:ok, acc} ->
      power = power_to_integer(Keyword.get(opts, :power))

      if rem(power, degree) == 0 do
        new_power = Kernel.div(power, degree)
        new_opts = Keyword.put(opts, :power, integer_to_power(new_power))
        {:cont, {:ok, acc ++ [{:single_unit, new_opts}]}}
      else
        base = Keyword.get(opts, :base, "unknown")
        {:halt, {:error, indivisible_power(label, base, degree)}}
      end
    end)
  end

  defp power_to_integer(nil) do
    1
  end

  defp power_to_integer(:square) do
    2
  end

  defp power_to_integer(:cubic) do
    3
  end

  defp power_to_integer({:pow, n}) do
    n
  end

  defp integer_to_power(1) do
    nil
  end

  defp integer_to_power(2) do
    :square
  end

  defp integer_to_power(3) do
    :cubic
  end

  defp integer_to_power(n) do
    {:pow, n}
  end

  defp no_value_error(operation) do
    Localize.UnitNoValueError.exception(operation: operation)
  end

  defp unknown_function(name) do
    Localize.InvalidValueError.exception(
      value: name,
      expected: :dimensionless_function,
      allowed_values: @all_dimensionless_fns
    )
  end

  defp not_dimensionless(name, base) do
    Localize.InvalidValueError.exception(
      value: base,
      expected: "a dimensionless unit",
      context: name
    )
  end

  defp outside_domain(name, value) do
    Localize.InvalidValueError.exception(
      value: value,
      expected: "a number in the domain of #{name}",
      context: name
    )
  end

  defp indivisible_power(label, base, degree) do
    Localize.InvalidValueError.exception(
      value: base,
      expected: "a unit with a power divisible by #{degree}",
      context: label
    )
  end
end
