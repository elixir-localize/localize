defmodule Localize.Number.PluralRuleLawsTest.Specification do
  @moduledoc false

  # The CLDR plural rules as plain data for the TR35 evaluator in
  # `Localize.Number.PluralRuleLawsTest`: the parser's AST with its
  # metadata taken off, one condition per category in TR35's semantic
  # order, and `false` for a category the locale does not have. Any other
  # shape is a compile error, so no rule is left out.
  @categories [:zero, :one, :two, :few, :many]

  def rules(plural_rules) do
    Enum.map(@categories, fn category ->
      definition = Keyword.get(plural_rules, category, [])
      rule = Keyword.get(definition, :rule)

      if is_nil(rule) do
        false
      else
        condition(rule)
      end
    end)
  end

  defp condition({:and, _context, [left, right]}) do
    [:and, condition(left), condition(right)]
  end

  defp condition({:or, _context, [left, right]}) do
    [:or, condition(left), condition(right)]
  end

  defp condition({:!, _context, [negated]}) do
    [:not, condition(negated)]
  end

  defp condition({:==, _context, [operand, value]}) when is_integer(value) do
    [:equals, expression(operand), value]
  end

  defp condition({:within, _context, [operand, {:.., _range_context, [first, last]}]})
       when is_integer(first) and is_integer(last) do
    [:in, expression(operand), first, last]
  end

  defp expression({:mod, _context, [operand, modulus]}) when is_integer(modulus) do
    [:mod, expression(operand), modulus]
  end

  defp expression({operand, _meta, context})
       when operand in [:n, :i, :v, :w, :f, :t, :e] and is_atom(context) do
    operand
  end
end

defmodule Localize.Number.PluralRuleLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # Proving every CLDR rule set total and equal to its TR35 specification
  # takes Lean about a minute, past ExUnit's default timeout.
  @moduletag timeout: :timer.minutes(10)

  alias Localize.Number.PluralRule.Cardinal
  alias Localize.Number.PluralRule.Operands
  alias Localize.Number.PluralRule.Ordinal
  alias Localize.Number.PluralRuleLawsTest.Specification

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

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law cardinal_total(rule_set, i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e),
      ensures: cardinal_total?(rule_set, i, v, w, f, t, e),
      proof: ~LEAN"exact cardinal_total_holds rule_set i v w f t e requires"

    law ordinal_total(rule_set, i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e),
      ensures: ordinal_total?(rule_set, i, v, w, f, t, e),
      proof: ~LEAN"exact ordinal_total_holds rule_set i v w f t e requires"

    # O7, with O5 inside it: every compiled rule set selects the category
    # that TR35's own reading of its parsed rules selects, for every
    # operand tuple that meets O1.
    law cardinal_specified(rule_set, i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e) and f < ten_to(v),
      ensures: cardinal_specified?(rule_set, i, v, w, f, t, e),
      proof: ~LEAN"exact cardinal_specified_holds rule_set i v w f t e requires"

    law ordinal_specified(rule_set, i, v, w, f, t, e),
      requires: operands?(i, v, w, f, t, e) and f < ten_to(v),
      ensures: ordinal_specified?(rule_set, i, v, w, f, t, e),
      proof: ~LEAN"exact ordinal_specified_holds rule_set i v w f t e requires"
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

  # Whether the cardinal rule set named `rule_set` selects the category
  # the TR35 evaluator selects; true for a name that is no rule set.
  for {rule_set, [locale | _locales]} <- Cardinal.rule_sets() do
    specified = Specification.rules(Cardinal.plural_rules()[locale])

    def cardinal_specified?(unquote(rule_set), i, v, w, f, t, e) do
      Cardinal.unquote(rule_set)(i, v, w, f, t, e) ===
        specified_category(unquote(specified), {i, v, w, f, t, e})
    end
  end

  def cardinal_specified?(_rule_set, _i, _v, _w, _f, _t, _e) do
    true
  end

  # The same for the ordinal rule set named `rule_set`.
  for {rule_set, [locale | _locales]} <- Ordinal.rule_sets() do
    specified = Specification.rules(Ordinal.plural_rules()[locale])

    def ordinal_specified?(unquote(rule_set), i, v, w, f, t, e) do
      Ordinal.unquote(rule_set)(i, v, w, f, t, e) ===
        specified_category(unquote(specified), {i, v, w, f, t, e})
    end
  end

  def ordinal_specified?(_rule_set, _i, _v, _w, _f, _t, _e) do
    true
  end

  # TR35's selection: the first category in semantic order whose rule
  # holds, and `other` when none does.
  def specified_category([zero, one, two, few, many], operands) do
    cond do
      holds?(zero, operands) -> :zero
      holds?(one, operands) -> :one
      holds?(two, operands) -> :two
      holds?(few, operands) -> :few
      holds?(many, operands) -> :many
      true -> :other
    end
  end

  # A TR35 condition. A value is `{numerator, scale}`, the decimal
  # numerator / scale, so `n` is the number itself and not its integer
  # digits: TR35's `=` with a value, and `in` with a range, hold only for
  # an integral value.
  def holds?(false, _operands) do
    false
  end

  def holds?([:and, left, right], operands) do
    holds?(left, operands) and holds?(right, operands)
  end

  def holds?([:or, left, right], operands) do
    holds?(left, operands) or holds?(right, operands)
  end

  def holds?([:not, negated], operands) do
    not holds?(negated, operands)
  end

  def holds?([:equals, expression, value], operands) do
    {numerator, scale} = value_of(expression, operands)
    numerator == value * scale
  end

  def holds?([:in, expression, first, last], operands) do
    {numerator, scale} = value_of(expression, operands)
    rem(numerator, scale) == 0 and numerator >= first * scale and numerator <= last * scale
  end

  # TR35's operands: n is the absolute value, i × 10^v + f over 10^v, and
  # `x % m` is the remainder of the decimal x, which for x = a / s is
  # rem(a, m × s) / s.
  def value_of(:n, {i, v, _w, f, _t, _e}) do
    scale = ten_to(v)
    {i * scale + f, scale}
  end

  def value_of(:i, {i, _v, _w, _f, _t, _e}) do
    {i, 1}
  end

  def value_of(:v, {_i, v, _w, _f, _t, _e}) do
    {v, 1}
  end

  def value_of(:w, {_i, _v, w, _f, _t, _e}) do
    {w, 1}
  end

  def value_of(:f, {_i, _v, _w, f, _t, _e}) do
    {f, 1}
  end

  def value_of(:t, {_i, _v, _w, _f, t, _e}) do
    {t, 1}
  end

  def value_of(:e, {_i, _v, _w, _f, _t, e}) do
    {e, 1}
  end

  def value_of([:mod, expression, modulus], operands) do
    {numerator, scale} = value_of(expression, operands)
    {rem(numerator, modulus * scale), scale}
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
