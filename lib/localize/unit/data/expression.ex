defmodule Localize.Unit.Data.Expression do
  @moduledoc false

  # Compile-time helpers for evaluating CLDR unit constant expressions.
  # This module is compiled before Localize.Unit.Data so its functions
  # are available during Data's module body evaluation.

  @doc false
  def parse_number(string) do
    cleaned = String.replace(string, " ", "")

    cond do
      String.contains?(cleaned, "/") ->
        [num, den] = String.split(cleaned, "/", parts: 2)
        parse_number(num) / parse_number(den)

      String.contains?(cleaned, ".") or String.contains?(String.upcase(cleaned), "E") ->
        {value, ""} = Float.parse(cleaned)
        value

      true ->
        String.to_integer(cleaned) * 1.0
    end
  end

  @doc false
  def evaluate_expression(expression, constants) do
    # CLDR expressions use the form: A*B*C/D*E*F
    # where "/" splits numerator from denominator.
    # Everything before the first "/" is the numerator product,
    # everything after is the denominator product.
    cleaned = String.replace(expression, " ", "")

    {numerator_str, denominator_str} =
      case String.split(cleaned, "/", parts: 2) do
        [num] -> {num, nil}
        [num, den] -> {num, den}
      end

    numerator = evaluate_product(numerator_str, constants)

    if denominator_str do
      denominator = evaluate_product(denominator_str, constants)
      numerator / denominator
    else
      numerator
    end
  end

  defp evaluate_product(string, constants) do
    string
    |> String.split("*")
    |> Enum.map(&resolve_token(&1, constants))
    |> Enum.reduce(&(&2 * &1))
  end

  defp resolve_token(token, constants) do
    case Map.get(constants, token) do
      nil -> parse_number(token)
      value -> value
    end
  end

  @doc false
  def resolve_all(all_raw, resolved) when map_size(all_raw) == map_size(resolved) do
    resolved
  end

  def resolve_all(all_raw, resolved) do
    newly_resolved =
      all_raw
      |> Enum.reject(fn {c, _} -> Map.has_key?(resolved, c) end)
      |> Enum.filter(fn {_c, expr} ->
        refs =
          Regex.scan(~r/[a-zA-Z_][a-zA-Z_0-9]*/, expr)
          |> List.flatten()
          |> Enum.reject(fn token -> String.match?(token, ~r/^\d/) end)

        Enum.all?(refs, &Map.has_key?(resolved, &1))
      end)
      |> Map.new(fn {c, expr} -> {c, evaluate_expression(expr, resolved)} end)

    if map_size(newly_resolved) == 0 do
      resolved
    else
      resolve_all(all_raw, Map.merge(resolved, newly_resolved))
    end
  end

  # The same evaluation as `parse_number/1`, `evaluate_expression/2` and
  # `resolve_all/2` in exact arithmetic. CLDR writes its factors as products
  # and quotients of decimal numbers, which a float rounds at every step: the
  # inch, `ft_to_m/12`, is 0.0254 meters and evaluates to
  # 0.025400000000000002. A value here is `{numerator, denominator}`, in
  # lowest terms with a positive denominator.

  @doc false
  def parse_exact(string) do
    {%Decimal{sign: sign, coef: coef, exp: exp}, ""} = Decimal.parse(string)

    if exp < 0 do
      reduce_exact(sign * coef, Integer.pow(10, -exp))
    else
      {sign * coef * Integer.pow(10, exp), 1}
    end
  end

  @doc false
  def evaluate_exact(expression, constants) do
    cleaned = String.replace(expression, " ", "")

    case String.split(cleaned, "/", parts: 2) do
      [numerator] ->
        exact_product(numerator, constants)

      [numerator, denominator] ->
        {numerator_1, denominator_1} = exact_product(numerator, constants)
        {numerator_2, denominator_2} = exact_product(denominator, constants)
        reduce_exact(numerator_1 * denominator_2, denominator_1 * numerator_2)
    end
  end

  @doc false
  def resolve_exact(all_raw) do
    resolve_exact(Map.to_list(all_raw), %{})
  end

  # Each pass evaluates the constants whose references are all known.
  defp resolve_exact([], resolved) do
    resolved
  end

  defp resolve_exact(unresolved, resolved) do
    {ready, waiting} =
      Enum.split_with(unresolved, fn {_constant, expression} ->
        expression
        |> references()
        |> Enum.all?(&Map.has_key?(resolved, &1))
      end)

    evaluated =
      Map.new(ready, fn {constant, expression} ->
        {constant, evaluate_exact(expression, resolved)}
      end)

    resolve_exact(waiting, Map.merge(resolved, evaluated))
  end

  # The names in an expression; the exponent of `6.02E+23` is not one.
  defp references(expression) do
    ~r/(?<![0-9.])[a-zA-Z_][a-zA-Z_0-9]*/
    |> Regex.scan(expression)
    |> List.flatten()
  end

  defp exact_product(string, constants) do
    {numerator, denominator} =
      string
      |> String.split("*")
      |> Enum.map(&exact_token(&1, constants))
      |> Enum.reduce({1, 1}, fn {numerator, denominator}, {numerators, denominators} ->
        {numerators * numerator, denominators * denominator}
      end)

    reduce_exact(numerator, denominator)
  end

  defp exact_token(token, constants) do
    Map.get_lazy(constants, token, fn -> parse_exact(token) end)
  end

  defp reduce_exact(numerator, denominator) do
    divisor = Integer.gcd(numerator, denominator)
    {div(numerator, divisor), div(denominator, divisor)}
  end
end
