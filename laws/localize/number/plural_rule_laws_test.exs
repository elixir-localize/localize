defmodule Localize.Number.PluralRuleLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Number.PluralRule.Cardinal
  alias Localize.Number.PluralRule.Operands
  alias Localize.Number.PluralRule.Ordinal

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

    # O4: an integer and the Decimal of its digits, which a compact number
    # with no exponent also becomes, have the same operands, so every rule
    # set selects the same category for them.
    law integer_and_decimal_agree(integer),
      requires: is_integer(integer),
      ensures:
        Operands.from_integer(integer) ===
          Operands.from_decimal(Decimal.new(sign(integer), abs(integer), 0)),
      proof: ~LEAN"exact integer_and_decimal_agree_holds integer requires"
  end

  # O6: each CLDR rule set is a public function of the integer operands
  # i, v, w, f, t and e (`Localize.Number.PluralRule.Operands`), named for
  # the first locale that has it, and for every operand tuple it returns
  # one of its own categories, never an error.
  laws "rule sets" do
    postlude ["plural_lemmas/rule_sets"]

    law cardinal_total(rule_set, i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e),
      ensures: cardinal_total?(rule_set, i, v, w, f, t, e),
      proof: ~LEAN"exact cardinal_total_holds rule_set i v w f t e requires"

    law ordinal_total(rule_set, i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e),
      ensures: ordinal_total?(rule_set, i, v, w, f, t, e),
      proof: ~LEAN"exact ordinal_total_holds rule_set i v w f t e requires"
  end

  # Whether the cardinal rule set named `rule_set` returns one of its
  # categories for the operands; true for a name that is no rule set.
  for {rule_set, [locale | _locales]} <- Cardinal.rule_sets() do
    categories = Keyword.keys(Cardinal.plural_rules()[locale])

    def cardinal_total?(unquote(rule_set), i, v, w, f, t, e) do
      :lists.member(Cardinal.unquote(rule_set)(i, v, w, f, t, e), unquote(categories))
    end
  end

  def cardinal_total?(_rule_set, _i, _v, _w, _f, _t, _e) do
    true
  end

  # The same for the ordinal rule set named `rule_set`.
  for {rule_set, [locale | _locales]} <- Ordinal.rule_sets() do
    categories = Keyword.keys(Ordinal.plural_rules()[locale])

    def ordinal_total?(unquote(rule_set), i, v, w, f, t, e) do
      :lists.member(Ordinal.unquote(rule_set)(i, v, w, f, t, e), unquote(categories))
    end
  end

  def ordinal_total?(_rule_set, _i, _v, _w, _f, _t, _e) do
    true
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

  def sign(integer) when integer < 0 do
    -1
  end

  def sign(_integer) do
    1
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
