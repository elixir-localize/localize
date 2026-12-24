defmodule Localize.Unit.Conversion.Mixed do
  @moduledoc false

  # Splits a quantity over a list of units, largest first, as TR35 defines
  # a mixed unit: every unit but the last takes a whole number and the last
  # takes the rest.
  #
  # The split is made from the exact quantity, and the last value is rounded
  # once. TR35: "If the lowest unit would round to zero, or round up to the
  # size of the next higher unit, then the next higher unit is rounded
  # instead, recursively". So 5.99999 feet to the nearest inch is 6 feet,
  # never 5 feet and 12 inches.

  alias Localize.Unit.Conversion
  alias Localize.Unit.Conversion.Exact

  @typedoc """
  The values of a split: a whole number for each unit but the last, the
  last unit's value, and the number that value is written as. The first
  whole number is a `Decimal` only when it is NaN or an infinity.
  """
  @type split ::
          {[integer() | Decimal.t()], last :: number() | Decimal.t(),
           written :: number() | Decimal.t()}

  # `as_written` gives the number a value is displayed as, or is the
  # identity where the split is not for display.
  @spec split(
          Exact.ratio() | Exact.non_finite(),
          [Exact.linear(), ...],
          :decimal | :float,
          (number() | Decimal.t() -> number() | Decimal.t())
        ) :: {:ok, split()} | {:error, Exception.t()}
  # NaN and the infinities have no whole part, so the largest unit takes the
  # whole value: TR35 writes -∞ meters as "-∞ miles".
  def split(non_finite, units, type, as_written) when is_atom(non_finite) do
    with {:ok, value} <- Conversion.to_number(non_finite, type) do
      zeros = List.duplicate(0, length(units) - 1)
      {whole_numbers, [last]} = Enum.split([value | zeros], -1)
      {:ok, {whole_numbers, last, as_written.(last)}}
    end
  end

  def split({_numerator, _denominator} = quantity, units, type, as_written) do
    {whole_numbers, remainder} = parts(quantity, units)
    last_unit = List.last(units)

    with {:ok, last} <- Conversion.to_number(Exact.divide(remainder, last_unit.factor), type) do
      {:ok, carry(whole_numbers, last, units, as_written)}
    end
  end

  # The exact split: a whole number for each unit but the last, each the
  # number of its unit that fits in what the units above it leave, with the
  # sign of the quantity, and the rest of the quantity as a ratio in the
  # base unit. Only the first unit's offset applies.
  @doc false
  @spec parts(Exact.ratio(), [Exact.linear(), ...]) :: {[integer()], Exact.ratio()}
  def parts(quantity, [first | _rest] = units) do
    quantity
    |> Exact.subtract(first.offset)
    |> whole_numbers(units)
  end

  # The same carry for values already split, `whole_numbers` for each unit
  # but the last.
  @spec carry(
          [integer()],
          number() | Decimal.t(),
          [Exact.linear(), ...],
          (number() | Decimal.t() -> number() | Decimal.t())
        ) :: split()
  def carry(whole_numbers, last, units, as_written) do
    carry_written(whole_numbers, last, as_written.(last), units)
  end

  # The carry once the last value is written: when the written value fills
  # one of the unit above it, the last value is zero and one is added to the
  # whole number above it, carried up through every whole number that then
  # fills one of its own unit above.
  @doc false
  @spec carry_written(
          [integer()],
          number() | Decimal.t(),
          number() | Decimal.t(),
          [Exact.linear(), ...]
        ) :: split()
  def carry_written([], last, written, [_unit]) do
    {[], last, written}
  end

  def carry_written(whole_numbers, last, written, units) do
    {next_factor, last_factor} = last_factors(units)

    if fills?(written, last_factor, next_factor) do
      {carried, _carry} = carry_one(whole_numbers, units, nil, direction(last))
      zero = zero_like(last)
      {carried, zero, zero}
    else
      {whole_numbers, last, written}
    end
  end

  # Whether a list of values is one quantity in a mixed unit rather than
  # several quantities: units of one kind from largest to smallest, whole
  # numbers above the last, no value as large as the unit above it, and one
  # sign.
  @spec mixed?([Exact.ratio()], [Exact.linear()]) :: boolean()
  def mixed?(values, units) do
    one_sign?(values) and whole?(Enum.drop(values, -1)) and
      Enum.all?(units, &match?(%{offset: {0, _denominator}}, &1)) and
      each_smaller?(tl(values), units)
  end

  defp whole_numbers(remainder, [_last_unit]) do
    {[], remainder}
  end

  defp whole_numbers(quantity, [%{factor: factor} | units]) do
    {numerator, denominator} = Exact.divide(quantity, factor)
    whole_number = div(numerator, denominator)
    remainder = Exact.subtract(quantity, Exact.multiply({whole_number, 1}, factor))
    {whole_numbers, last} = whole_numbers(remainder, units)

    {[whole_number | whole_numbers], last}
  end

  # The factors of the last two units.
  defp last_factors([%{factor: next_factor}, %{factor: last_factor}]) do
    {next_factor, last_factor}
  end

  defp last_factors([_unit | units]) do
    last_factors(units)
  end

  # Adds `one` to the last whole number and carries up: each whole number
  # that then fills one of the unit above it is zero, and the one above it
  # takes the one. Each whole number is in the unit beside it, and `above`
  # is the factor of the unit above the first whole number, `nil` for the
  # largest unit, which nothing fills. Returns the whole numbers and what
  # carries out of the first.
  defp carry_one([whole_number], [%{factor: factor} | _last_unit], above, one) do
    {number, carry} = add_carry(whole_number, one, factor, above)
    {[number], carry}
  end

  defp carry_one([whole_number | whole_numbers], [%{factor: factor} | units], above, one) do
    {carried, carry} = carry_one(whole_numbers, units, factor, one)
    {number, carry_out} = add_carry(whole_number, carry, factor, above)
    {[number | carried], carry_out}
  end

  defp add_carry(whole_number, 0, _factor, _above) do
    {whole_number, 0}
  end

  defp add_carry(whole_number, one, _factor, nil) do
    {whole_number + one, 0}
  end

  defp add_carry(whole_number, one, factor, above) do
    if fills?(whole_number + one, factor, above) do
      {0, one}
    else
      {whole_number + one, 0}
    end
  end

  defp fills?(number, factor, next_factor) do
    case Exact.from_number(number) do
      {:ok, {numerator, denominator}} ->
        size = Exact.multiply({abs(numerator), denominator}, factor)
        Exact.compare(size, next_factor) != :lt

      _no_size ->
        false
    end
  end

  defp direction(%Decimal{sign: sign}) do
    sign
  end

  defp direction(number) when number < 0 do
    -1
  end

  defp direction(_number) do
    1
  end

  defp zero_like(%Decimal{}) do
    Decimal.new(1, 0, 0)
  end

  defp zero_like(_number) do
    0.0
  end

  defp one_sign?(values) do
    Enum.all?(values, fn {numerator, _denominator} -> numerator >= 0 end) or
      Enum.all?(values, fn {numerator, _denominator} -> numerator <= 0 end)
  end

  defp whole?(values) do
    Enum.all?(values, fn {numerator, denominator} -> rem(numerator, denominator) == 0 end)
  end

  # Each value after the first is compared with one of the unit above it.
  defp each_smaller?([], [_unit]) do
    true
  end

  defp each_smaller?([{numerator, denominator} | values], [higher, unit | units]) do
    size = Exact.multiply({abs(numerator), denominator}, unit.factor)

    Exact.compare(unit.factor, higher.factor) == :lt and
      Exact.compare(size, higher.factor) == :lt and
      each_smaller?(values, [unit | units])
  end
end
