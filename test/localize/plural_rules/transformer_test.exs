defmodule Localize.Number.PluralRule.TransformerTest do
  use ExUnit.Case, async: true

  alias Localize.Number.PluralRule.Compiler
  alias Localize.Number.PluralRule.Transformer

  # TR35's own example (CLDR-19012): `one` and `few` both hold for 1, so the
  # rules run in semantic order whatever order they arrive in, or 1 would be
  # `few`. `other`, which has no condition, runs last.
  test "rules compile in semantic order" do
    {:ok, one} = Compiler.parse("i = 1")
    {:ok, few} = Compiler.parse("i = 0..3")
    other = [integer: [4]]

    {:cond, [], [[do: branches]]} =
      Transformer.rules_to_condition_statement([few: few, other: other, one: one], __MODULE__)

    assert Enum.map(branches, fn {:->, _meta, [_condition, category]} -> category end) ==
             [:one, :few, :other]
  end

  # TR35, "Relations": `n % 10 = 1` "is equivalent to `i % 10 = 1 and f = 0`".
  test "a relation on n reads i and f, and n is no operand" do
    for definition <- ["n = 1", "n != 1", "n % 10 = 1", "n % 100 = 11..19", "n % 10 != 2..4"] do
      assert operands_read(definition) -- [:f, :i] == [], definition
    end
  end

  test "a rule compiles to integer remainders and comparisons alone" do
    {:ok, rule} = Compiler.parse("i % 10 = 2..4 and i % 100 != 12..14")

    {_ast, calls} =
      [few: rule, other: [integer: [0]]]
      |> Transformer.rules_to_condition_statement(__MODULE__)
      |> Macro.prewalk([], fn
        {name, _meta, arguments} = call, acc when is_atom(name) and is_list(arguments) ->
          {call, [name | acc]}

        expression, acc ->
          {expression, acc}
      end)

    assert calls |> Enum.uniq() |> Enum.sort() == [:!, :->, :<=, :>=, :and, :cond, :rem]
  end

  test "a relation on n holds only for a number without fraction digits" do
    # The operands {i, f} of 1, 1.5, 21, 21.5, 15 and 15.5.
    one = fn i, f -> select("n % 10 = 1 and n % 100 != 11..19", i: i, f: f) end

    assert one.(1, 0) == :one
    assert one.(1, 5) == :other
    assert one.(21, 0) == :one
    assert one.(21, 5) == :other
    assert one.(11, 0) == :other

    few = fn i, f -> select("n = 3..10", i: i, f: f) end

    assert few.(3, 0) == :one
    assert few.(3, 5) == :other
    assert few.(10, 0) == :one
    assert few.(11, 0) == :other
  end

  test "a rule comparing an operand with a decimal value is refused" do
    {:ok, rule} = Compiler.parse("n = 1.5")

    assert_raise ArgumentError, ~r/not an integer/, fn ->
      Transformer.rules_to_condition_statement([one: rule], __MODULE__)
    end
  end

  # TR35: "in only includes integers in the specified range, while within
  # includes all values", so `within` cannot compile as `in` does.
  test "a rule using the within relation is refused" do
    {:ok, rule} = Compiler.parse("n within 0..2")

    assert_raise ArgumentError, ~r/within relation/, fn ->
      Transformer.rules_to_condition_statement([one: rule], __MODULE__)
    end
  end

  test "locales with the same rules share one rule set, named for the first" do
    {:ok, i_is_one} = Compiler.parse("i = 1 and v = 0")
    {:ok, n_is_one} = Compiler.parse("n = 1")
    english = [one: i_is_one, other: [integer: [0]]]
    french = [one: n_is_one, other: [integer: [0]]]

    assert [{:de, [:de, :en, :"pt-PT"], ^english}, {:fr, [:fr], ^french}] =
             Transformer.rule_sets(%{en: english, de: english, "pt-PT": english, fr: french})
  end

  defp operands_read(definition) do
    {:ok, rule} = Compiler.parse(definition)

    {_ast, operands} =
      [one: rule, other: [integer: [0]]]
      |> Transformer.rules_to_condition_statement(__MODULE__)
      |> Macro.prewalk([], fn
        {name, [], nil} = variable, acc when is_atom(name) -> {variable, [name | acc]}
        expression, acc -> {expression, acc}
      end)

    Enum.uniq(operands)
  end

  defp select(definition, operands) do
    {:ok, rule} = Compiler.parse(definition)

    condition =
      Transformer.rules_to_condition_statement([one: rule, other: [integer: [0]]], __MODULE__)

    {category, _binding} = Code.eval_quoted(condition, operands)

    category
  end
end
