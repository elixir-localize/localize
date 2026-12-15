defmodule Localize.Number.PluralRule.Transformer do
  # TR35 evaluates plural rules "in semantic order: first `zero`, then
  # `one`, `two`, `few`, and `many`", because two rules may both hold for a
  # number and the earlier category must win; `other` takes what is left.
  # The order is set here rather than taken from the data, and the `true`
  # branch goes last because it always matches.
  @semantic_order [:zero, :one, :two, :few, :many, :other]

  @kernel_context [context: Elixir, import: Kernel]

  @moduledoc false

  # Transforms the parse tree returned from parsing plural rules
  # into an AST representing a `cond` statement that implements
  # the rule.

  @doc """
  Converts a map representing a set of plural rules into a
  `cond` statement AST.

  `rules` is a keyword list of `{category, definition}` pairs
  where the definition is the parsed AST of the CLDR plural
  rule for that category.

  A relation on `n` is compiled to TR35's equivalent on `i` and `f`:
  `n % 10 = 1` "uses the decimal remainder" and is "equivalent to
  `i % 10 = 1 and f = 0`", since every value a rule compares with is an
  integer. So the compiled rules read integer operands only, and `n` is
  not one of them.

  """
  def rules_to_condition_statement(rules, module) do
    branches =
      Enum.map(rules, fn {category, definition} ->
        {new_ast, _} =
          definition[:rule]
          |> exact_n()
          |> set_operand_module(module)

        rule_to_cond_branch(new_ast, category)
      end)

    {:cond, [], [[do: in_semantic_order(branches)]]}
  end

  @doc """
  Groups locales by their rule set.

  `rules_by_locale` is a map of locale ids to the parsed rules of each.
  Locales whose rules are the same, samples aside, share one rule set,
  named for the first of them in sorted order: `:ast` for the set that
  `:en` and `:de` also have. The name is the locale id itself, so the
  function that implements a rule set is `ast/6`, and no name is made
  from a locale's text.

  Returns a list of `{function_name, locales, rules}` tuples sorted by
  name, with `locales` sorted.

  """
  def rule_sets(rules_by_locale) do
    rules_by_locale
    |> Enum.sort()
    |> Enum.group_by(fn {_locale, rules} -> rule_set_key(rules) end)
    |> Enum.map(fn {_key, [{locale, rules} | _] = members} ->
      {locale, Enum.map(members, &elem(&1, 0)), rules}
    end)
    |> Enum.sort()
  end

  defp rule_set_key(rules) do
    rules
    |> Enum.map(fn {category, definition} -> {category, definition[:rule]} end)
    |> Enum.sort()
  end

  defp in_semantic_order(branches) do
    Enum.sort_by(branches, fn {:->, [], [[ast], category]} ->
      {ast == true,
       Enum.find_index(@semantic_order, &(&1 == category)) || length(@semantic_order)}
    end)
  end

  # Rewrites each relation on `n` (`n = 1`, `n % 10 = 1`, `n % 100 in
  # 11..19`) as `f == 0` and the same relation on `i`. The parser gives a
  # relation as `==` with a value or `within` with a range, each on `n` or
  # `n mod m`; `!=`, `not in` and the alternatives of a range list are built
  # from those, so rewriting them rewrites every relation on `n`.
  defp exact_n(nil) do
    nil
  end

  defp exact_n(ast) do
    Macro.prewalk(ast, fn
      {:within_relation, _context, [_relation]} ->
        raise ArgumentError,
              "a plural rule uses the within relation, which TR35 keeps for backwards " <>
                "compatibility and which is not supported"

      {:==, _context, [_operand, value]} = relation when is_integer(value) ->
        on_integer_digits(relation)

      {:within, _context, [_operand, {:.., _, [first, last]}]} = relation
      when is_integer(first) and is_integer(last) ->
        on_integer_digits(relation)

      {relation, _context, [_operand, value]} when relation in [:==, :within] ->
        raise ArgumentError,
              "a plural rule compares an operand with #{inspect(value)}, not an integer"

      expression ->
        expression
    end)
  end

  defp on_integer_digits({relation, context, [operand, value]} = original) do
    case n_to_i(operand) do
      {:ok, on_i} ->
        fraction_is_zero = {:==, @kernel_context, [{:f, [], Elixir}, 0]}
        {:and, @kernel_context, [fraction_is_zero, {relation, context, [on_i, value]}]}

      :error ->
        original
    end
  end

  defp n_to_i({:n, meta, context}) do
    {:ok, {:i, meta, context}}
  end

  defp n_to_i({:mod, mod_context, [{:n, meta, context}, modulus]}) do
    {:ok, {:mod, mod_context, [{:i, meta, context}, modulus]}}
  end

  defp n_to_i(_operand) do
    :error
  end

  # Walk the AST and replace the variable context to that of the calling
  # module. Every operand is a non-negative integer, so TR35's remainder
  # `x % m` is `rem(x, m)` and `x = a..b` is `x >= a and x <= b`: the
  # compiled rules are integer arithmetic and comparison alone.
  defp set_operand_module(ast, _module) do
    Macro.prewalk(ast, [], fn expr, acc ->
      new_expr =
        case expr do
          {var, [], Elixir} ->
            {var, [], nil}

          {:mod, _context, [operand, value]} ->
            {:rem, @kernel_context, [operand, value]}

          {:within, _context, [operand, {:.., _range_context, [first, last]}]} ->
            {:and, @kernel_context,
             [{:>=, @kernel_context, [operand, first]}, {:<=, @kernel_context, [operand, last]}]}

          _ ->
            expr
        end

      {new_expr, acc}
    end)
  end

  # Transform the rule AST into a branch of a `cond` statement.
  defp rule_to_cond_branch(nil, category) do
    {:->, [], [[true], category]}
  end

  defp rule_to_cond_branch(rule_ast, category) do
    {:->, [], [[rule_ast], category]}
  end
end
