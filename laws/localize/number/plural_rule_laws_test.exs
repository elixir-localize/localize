defmodule Localize.Number.PluralRuleLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Number.PluralRule.Cardinal
  alias Localize.Number.PluralRule.Operands

  # O1 and O2 of plans/formal-verification.md: the operands of the absolute
  # value coef × 10^exp. A compact number shifts the exponent first, so
  # these cover "1.2c6" too.
  laws "operands" do
    postlude ["plural_lemmas/operands"]

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Operands.power_of_10/1, ~LEAN"partial_fixpoint"
    termination_suffix &Operands.without_trailing_zeros/2, ~LEAN"partial_fixpoint"

    law decomposition(coef, exp),
      requires: is_integer(coef) and coef >= 0 and is_integer(exp),
      ensures: decomposes?(coef, exp, Operands.from_coefficient(coef, exp)),
      proof: ~LEAN"exact decomposition_holds coef exp requires"

    law trailing_zeros(coef, exp),
      requires: is_integer(coef) and coef >= 0 and is_integer(exp),
      ensures: trailing_zeros_removed?(Operands.from_coefficient(coef, exp)),
      proof: ~LEAN"exact trailing_zeros_hold coef exp requires"
  end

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

  # TR35's i, v and f: i × 10^v + f is the number's digits, with v the
  # count of fraction digits and f those digits.
  def decomposes?(coef, exp, {i, v, _w, f, _t}) do
    v == max(0, -exp) and f >= 0 and f < ten_to(v) and
      i * ten_to(v) + f == coef * ten_to(max(0, exp))
  end

  # TR35's w and t: f is t followed by v − w zeros, and t has no trailing
  # zero of its own unless the fraction is zero.
  def trailing_zeros_removed?({_i, v, w, f, t}) do
    w >= 0 and w <= v and t * ten_to(v - w) == f and ((t == 0 and w == 0) or rem(t, 10) != 0)
  end

  def ten_to(0) do
    1
  end

  def ten_to(exponent) when exponent > 0 do
    10 * ten_to(exponent - 1)
  end

  def operands?(i, v, w, f, t, e) do
    non_neg_integer?(i) and non_neg_integer?(v) and non_neg_integer?(w) and
      non_neg_integer?(f) and non_neg_integer?(t) and non_neg_integer?(e)
  end

  defp non_neg_integer?(value) do
    is_integer(value) and value >= 0
  end
end
