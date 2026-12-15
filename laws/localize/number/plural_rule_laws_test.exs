defmodule Localize.Number.PluralRuleLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Number.PluralRule.Cardinal

  # Each CLDR rule set is a public function of the integer operands i, v,
  # w, f, t and e (`Localize.Number.PluralRule.Operands`), named for the
  # first locale that has it, so a law reaches one rule set at a time.
  # `ast/6` is the cardinal rule set of `en`, `de`, `nl`, `sv` and 12
  # other locales: "one" when i = 1 and v = 0.
  laws "rule sets" do
    law english_cardinal_total(i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e),
      ensures: Cardinal.ast(i, v, w, f, t, e) in [:one, :other],
      proof: ~LEAN"""
      rw [«english_cardinal_total:ensures/6»]
      simp [Elixir.Localize.Number.PluralRule.Cardinal.«ast/6», Erlang.erlang.«==/2»,
        Lynx.Except.andAlso]
      by_cases h1 :
          Lynx.Term.compare (i.fuel (Lynx.Term.integer 1)) i (Lynx.Term.integer 1) = Ordering.eq <;>
        by_cases h2 :
          Lynx.Term.compare (v.fuel (Lynx.Term.integer 0)) v (Lynx.Term.integer 0) = Ordering.eq <;>
        simp [h1, h2, Lynx.Term.compareExact_self]
      """
  end

  def operands?(i, v, w, f, t, e) do
    non_neg_integer?(i) and non_neg_integer?(v) and non_neg_integer?(w) and
      non_neg_integer?(f) and non_neg_integer?(t) and non_neg_integer?(e)
  end

  defp non_neg_integer?(value) do
    is_integer(value) and value >= 0
  end
end
