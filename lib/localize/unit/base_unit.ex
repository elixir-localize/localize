defmodule Localize.Unit.BaseUnit do
  @moduledoc """
  Converts parsed unit ASTs into their CLDR base unit equivalents.

  Each unit in CLDR maps to a base unit string expressed in terms of
  fundamental units (meter, kilogram, second, ampere, kelvin, candela,
  revolution, item, part, bit, pixel, em, year, night). This module
  decomposes any parsed unit AST into those fundamentals and reconstructs
  the canonical base unit string.

  Powers are fully simplified across the expression. For example,
  `liter-per-kilometer` (volume/length) simplifies to `square-meter`
  and `kilowatt-hour` (power × time) simplifies to
  `kilogram-square-meter-per-square-second` (energy).

  """

  defp simple_base_units do
    cached(:simple_base_units_sorted, fn ->
      Localize.Unit.Data.simple_base_units()
      |> Enum.sort_by(&(-String.length(&1)))
    end)
  end

  defp simple_unit_order do
    cached(:simple_unit_order, fn ->
      Localize.Unit.Data.simple_base_units()
      |> Enum.with_index()
      |> Map.new()
    end)
  end

  @compile {:inline, cached: 2}
  defp cached(key, build_fn) do
    pt_key = {__MODULE__, key}

    case :persistent_term.get(pt_key, :__not_loaded__) do
      :__not_loaded__ ->
        value = build_fn.()
        :persistent_term.put(pt_key, value)
        value

      value ->
        value
    end
  end

  @doc """
  Returns the base unit string for a parsed unit AST or a unit identifier string.

  ### Arguments

  * `input` is either a parsed unit AST tuple or a unit identifier string.

  ### Returns

  * `{:ok, base_unit_string}` where `base_unit_string` is the canonical
    CLDR base unit identifier, or

  * `{:error, reason}` if the unit cannot be resolved.

  ### Examples

      iex> Localize.Unit.BaseUnit.base_unit("foot")
      {:ok, "meter"}

      iex> Localize.Unit.BaseUnit.base_unit("newton")
      {:ok, "kilogram-meter-per-square-second"}

      iex> Localize.Unit.BaseUnit.base_unit("mile-per-hour")
      {:ok, "meter-per-second"}

  """
  @spec base_unit(String.t() | tuple()) ::
          {:ok, String.t()} | {:error, Exception.t() | String.t()}
  @dialyzer {:nowarn_function, base_unit: 1}

  def base_unit(input) when is_binary(input) do
    case Localize.Unit.Parser.parse(input) do
      {:ok, ast} -> base_unit(ast)
      {:error, _} = error -> error
    end
  end

  def base_unit(ast) when is_tuple(ast) do
    case decompose(ast) do
      {:ok, powers} -> {:ok, recompose(powers)}
      {:error, _} = error -> error
    end
  end

  def base_unit(input) do
    {:error,
     Localize.Utils.Helpers.invalid_value(input, "a unit identifier string or a parsed unit")}
  end

  @doc """
  Returns the base unit string for a parsed unit AST or a unit identifier
  string, raising on error.

  Same as `base_unit/1` but returns the string directly or raises
  `ArgumentError`.

  ### Arguments

  * `input` is either a parsed unit AST tuple or a unit identifier string.

  ### Returns

  * A canonical CLDR base unit string.

  ### Example

      iex> Localize.Unit.BaseUnit.base_unit!("foot")
      "meter"

  """
  @spec base_unit!(String.t() | tuple()) :: String.t() | no_return()
  @dialyzer {:nowarn_function, base_unit!: 1}

  def base_unit!(input) do
    case base_unit(input) do
      {:ok, result} -> result
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Decomposes a parsed unit AST into a map of fundamental unit powers.

  Positive powers represent numerator units and negative powers represent
  denominator units. Powers are fully simplified across the expression.

  ### Arguments

  * `ast` is a parsed unit AST tuple.

  ### Returns

  * `{:ok, powers}` where `powers` is a map like `%{"meter" => 1, "second" => -2}`, or

  * `{:error, reason}` if the unit cannot be resolved.

  ### Examples

      iex> {:ok, ast} = Localize.Unit.Parser.parse("newton")
      iex> Localize.Unit.BaseUnit.decompose(ast)
      {:ok, %{"kilogram" => 1, "meter" => 1, "second" => -2}}

  """
  @spec decompose(tuple()) ::
          {:ok, %{String.t() => integer()}} | {:error, Exception.t() | String.t()}

  def decompose({:unit, keyword}) when is_list(keyword) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    with {:ok, num_powers} <- decompose_list(numerator),
         {:ok, den_powers} <- decompose_list(denominator) do
      negated = Map.new(den_powers, fn {unit, power} -> {unit, -power} end)
      {:ok, merge_powers(num_powers, negated)}
    end
  end

  def decompose({:mixed_unit, [first | _rest]}) do
    decompose_single(first)
  end

  def decompose({:single_unit, keyword} = single) when is_list(keyword) do
    decompose_single(single)
  end

  def decompose(ast) do
    {:error, Localize.Utils.Helpers.invalid_value(ast, "a parsed unit")}
  end

  @doc """
  Reconstructs a canonical base unit string from a powers map.

  ### Arguments

  * `powers` is a map of fundamental unit name to integer power where
    positive values are in the numerator and negative in the denominator.

  ### Returns

  * A canonical CLDR base unit string.

  ### Example

      iex> Localize.Unit.BaseUnit.recompose(%{"kilogram" => 1, "meter" => 1, "second" => -2})
      "kilogram-meter-per-square-second"

  """
  @spec recompose(%{String.t() => integer()}) :: String.t() | {:error, Exception.t()}

  def recompose(powers) when powers == %{} do
    ""
  end

  def recompose(powers) when is_map(powers) do
    {numerator, denominator} =
      powers
      |> Enum.filter(fn {_unit, power} -> is_integer(power) and power != 0 end)
      |> Enum.split_with(fn {_unit, power} -> power > 0 end)

    num_sorted = sort_by_canonical_order(numerator)
    den_sorted = sort_by_canonical_order(denominator)

    num_string = format_product(num_sorted)

    den_string =
      den_sorted
      |> Enum.map(fn {unit, power} -> {unit, abs(power)} end)
      |> format_product()

    case {num_string, den_string} do
      {"", ""} -> ""
      {num, ""} -> num
      {"", den} -> "per-" <> den
      {num, den} -> num <> "-per-" <> den
    end
  end

  def recompose(powers) do
    {:error, Localize.Utils.Helpers.invalid_value(powers, "a map of unit names to powers")}
  end

  @doc false
  # Whether base unit powers are of angles and ratios alone, or of nothing,
  # as the powers of `meter-per-kilometer` are.
  @spec dimensionless?(%{String.t() => integer()}) :: boolean()
  def dimensionless?(powers) do
    Enum.all?(powers, fn {base, _power} -> base in ["revolution", "part"] end)
  end

  @doc false
  # The base unit as CLDR's category lookup reads it first: each unit's
  # base factors stay on the side of the identifier they fall on, and
  # like units combine only within a side, so `liter-per-kilometer` is
  # `cubic-meter-per-meter` (consumption) where `base_unit/1` reduces it
  # to `square-meter` (area). `Localize.Unit.unit_category/1` tries this
  # form before the reduced one, as CLDR's own unit test data does.
  @spec unreduced_base_unit(tuple()) :: {:ok, String.t()} | {:error, Exception.t()}
  def unreduced_base_unit({:unit, keyword}) when is_list(keyword) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    with {:ok, sides} <- side_powers(numerator, 1, {%{}, %{}}),
         {:ok, {above, below}} <- side_powers(denominator, -1, sides) do
      {:ok, recompose_sides(above, below)}
    end
  end

  def unreduced_base_unit({:mixed_unit, [first | _rest]}) do
    unreduced_base_unit(first)
  end

  def unreduced_base_unit({:single_unit, keyword} = single) when is_list(keyword) do
    with {:ok, {above, below}} <- side_powers([single], 1, {%{}, %{}}) do
      {:ok, recompose_sides(above, below)}
    end
  end

  def unreduced_base_unit(ast) do
    {:error, Localize.Utils.Helpers.invalid_value(ast, "a parsed unit")}
  end

  # ── Private helpers ─────────────────────────────────────────────────

  defp decompose_list(units) when is_list(units) do
    Enum.reduce_while(units, {:ok, %{}}, fn unit, {:ok, acc} ->
      case decompose_single(unit) do
        {:ok, powers} -> {:cont, {:ok, merge_powers(acc, powers)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp decompose_list(units) do
    {:error, Localize.Utils.Helpers.invalid_value(units, "a list of parsed unit components")}
  end

  defp decompose_single({:single_unit, keyword} = component) when is_list(keyword) do
    case Keyword.get(keyword, :base) do
      base when is_binary(base) -> decompose_base(base, keyword)
      _no_base -> {:error, invalid_component(component)}
    end
  end

  defp decompose_single({:constant, _value}) do
    {:ok, %{}}
  end

  defp decompose_single(component) do
    {:error, invalid_component(component)}
  end

  defp decompose_base(base, keyword) do
    with {:ok, base_powers} <- resolve_base_unit(base) do
      {:ok, apply_power(base_powers, Keyword.get(keyword, :power))}
    end
  end

  defp invalid_component(component) do
    Localize.Utils.Helpers.invalid_value(component, "a parsed unit component")
  end

  defp side_powers(components, sign, sides) when is_list(components) do
    Enum.reduce_while(components, {:ok, sides}, fn component, {:ok, {above, below}} ->
      case component_sides(component) do
        {:ok, component_sides} -> {:cont, {:ok, add_sides(above, below, component_sides, sign)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp side_powers(components, _sign, _sides) do
    {:error, Localize.Utils.Helpers.invalid_value(components, "a list of parsed unit components")}
  end

  defp add_sides(above, below, {upper, lower}, 1) do
    {merge_powers(above, upper), merge_powers(below, lower)}
  end

  defp add_sides(above, below, {upper, lower}, -1) do
    {merge_powers(above, lower), merge_powers(below, upper)}
  end

  defp component_sides({:single_unit, keyword} = component) when is_list(keyword) do
    with {:ok, base} <- base_unit_string(Keyword.get(keyword, :base), component) do
      power = Keyword.get(keyword, :power)
      {upper, lower} = split_base_unit_string(base)
      {:ok, {apply_power(upper, power), apply_power(lower, power)}}
    end
  end

  defp component_sides({:constant, _value}) do
    {:ok, {%{}, %{}}}
  end

  defp component_sides(component) do
    {:error, invalid_component(component)}
  end

  defp base_unit_string("curr-" <> _code = currency_base, _component) do
    {:ok, currency_base}
  end

  defp base_unit_string(name, _component) when is_binary(name) do
    case Localize.Unit.Data.Overlay.conversion(name) do
      nil -> {:error, Localize.UnknownUnitError.exception(unit: name)}
      base_unit_string -> {:ok, base_unit_string}
    end
  end

  defp base_unit_string(_name, component) do
    {:error, invalid_component(component)}
  end

  defp split_base_unit_string("per-" <> lower) do
    {%{}, parse_product_string(lower, 1)}
  end

  defp split_base_unit_string(string) do
    case String.split(string, "-per-", parts: 2) do
      [upper] -> {parse_product_string(upper, 1), %{}}
      [upper, lower] -> {parse_product_string(upper, 1), parse_product_string(lower, 1)}
    end
  end

  defp recompose_sides(above, below) do
    upper = format_product(sort_by_canonical_order(Map.to_list(above)))
    lower = format_product(sort_by_canonical_order(Map.to_list(below)))

    case {upper, lower} do
      {"", ""} -> ""
      {upper, ""} -> upper
      {"", lower} -> "per-" <> lower
      {upper, lower} -> upper <> "-per-" <> lower
    end
  end

  defp resolve_base_unit("curr-" <> _code = currency_base) do
    {:ok, %{currency_base => 1}}
  end

  defp resolve_base_unit(name) do
    case Localize.Unit.Data.Overlay.conversion(name) do
      nil ->
        {:error, Localize.UnknownUnitError.exception(unit: name)}

      base_unit_string ->
        {:ok, parse_base_unit_string(base_unit_string)}
    end
  end

  defp parse_base_unit_string("per-" <> den_str) do
    parse_product_string(den_str, -1)
  end

  defp parse_base_unit_string(string) do
    case String.split(string, "-per-", parts: 2) do
      [num_str] ->
        parse_product_string(num_str, 1)

      [num_str, den_str] ->
        num_powers = parse_product_string(num_str, 1)
        den_powers = parse_product_string(den_str, -1)
        merge_powers(num_powers, den_powers)
    end
  end

  defp parse_product_string("", _sign) do
    %{}
  end

  defp parse_product_string(string, sign) do
    parse_product_tokens(string, sign, %{})
  end

  defp parse_product_tokens("", _sign, acc) do
    acc
  end

  defp parse_product_tokens(string, sign, acc) do
    {power_mult, rest} = consume_power_prefix(string)
    {unit_name, remainder} = consume_simple_unit(rest)

    new_acc = Map.update(acc, unit_name, sign * power_mult, &(&1 + sign * power_mult))

    case remainder do
      "" -> new_acc
      "-" <> tail -> parse_product_tokens(tail, sign, new_acc)
      _ -> new_acc
    end
  end

  defp consume_power_prefix("square-" <> rest) do
    {2, rest}
  end

  defp consume_power_prefix("cubic-" <> rest) do
    {3, rest}
  end

  defp consume_power_prefix("pow" <> rest) do
    case Integer.parse(rest) do
      {n, "-" <> tail} -> {n, tail}
      _ -> {1, "pow" <> rest}
    end
  end

  defp consume_power_prefix(string) do
    {1, string}
  end

  defp consume_simple_unit(string) do
    match =
      simple_base_units()
      |> Enum.find(fn unit -> String.starts_with?(string, unit) end)

    case match do
      nil ->
        case String.split(string, "-", parts: 2) do
          [token, rest] -> {token, "-" <> rest}
          [token] -> {token, ""}
        end

      unit ->
        rest = String.slice(string, String.length(unit)..-1//1)
        {unit, rest}
    end
  end

  defp apply_power(powers, nil) do
    powers
  end

  defp apply_power(powers, :square) do
    Map.new(powers, fn {u, p} -> {u, p * 2} end)
  end

  defp apply_power(powers, :cubic) do
    Map.new(powers, fn {u, p} -> {u, p * 3} end)
  end

  defp apply_power(powers, {:pow, n}) do
    Map.new(powers, fn {u, p} -> {u, p * n} end)
  end

  defp merge_powers(map1, map2) do
    Map.merge(map1, map2, fn _key, v1, v2 -> v1 + v2 end)
    |> Enum.reject(fn {_key, value} -> value == 0 end)
    |> Map.new()
  end

  defp sort_by_canonical_order(units) do
    order = simple_unit_order()

    Enum.sort_by(units, fn {unit, _power} ->
      Map.get(order, unit, 999)
    end)
  end

  defp format_product([]) do
    ""
  end

  defp format_product(units) do
    units
    |> Enum.map_join("-", fn {unit, power} -> format_powered_unit(unit, power) end)
  end

  defp format_powered_unit(unit, 1) do
    unit
  end

  defp format_powered_unit(unit, 2) do
    "square-#{unit}"
  end

  defp format_powered_unit(unit, 3) do
    "cubic-#{unit}"
  end

  defp format_powered_unit(unit, n) do
    "pow#{n}-#{unit}"
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = simple_base_units()
    _ = simple_unit_order()
    :ok
  end
end
