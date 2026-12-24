defmodule Localize.Number.PluralRule.OperandsLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Number.PluralRule.Operands

  # The plural operands of a float are read from its shortest digits rounded
  # half-even to the fraction digits the formatter writes
  # (`Operands.from_float/2`). A float is the `Decimal` of its shortest
  # digits, which another law proves, so these laws take that `Decimal`.
  # `Operands.exact_key/1` is how a substitution map keyed by exact values is
  # read: a whole number as an integer.
  laws "float rounding" do
    postlude ["operands_lemmas"]

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Operands.power_of_10/1, ~LEAN"partial_fixpoint"
    termination_suffix &Operands.without_trailing_zeros/2, ~LEAN"partial_fixpoint"

    law half_even_nearest(coef, scale),
      requires: is_integer(coef) and coef >= 0 and is_integer(scale) and scale > 0,
      ensures: nearest_even?(Operands.half_even(coef, scale), coef, scale),
      proof: ~LEAN"""
      simp only [«half_even_nearest:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨integral, nonneg⟩, scaled⟩, positive⟩ := requires
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨s, rfl⟩ : ∃ n, scale = .integer n := by
        cases scale <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at scaled ⊢
      have hc : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      have hs : 0 < s := by
        by_cases le : s ≤ 0
        · have : compare s 0 ≠ .gt := by rw [Ne, Int.compare_eq_gt]; omega
          simp [Erlang.erlang.«>/2», this] at positive
        · omega
      exact half_even_holds c s hc hs
      """

    law rounded_operands_read(sign, coef, exp, rounding),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(rounding) and rounding >= 0,
      ensures:
        Operands.rounded_operands(Decimal.new(sign, coef, exp), rounding) ===
          shown(coef, exp, rounding),
      proof: ~LEAN"""
      simp only [«rounded_operands_read:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩, rounded⟩, -⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      obtain ⟨r, rfl⟩ : ∃ n, rounding = .integer n := by
        cases rounding <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at rounded ⊢
      have unit' : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at unit
          exact Or.inr unit
      have hc : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      exact rounded_operands_holds s c e r unit' hc
      """

    law exact_key_of_decimal(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures: exact_key?(Operands.exact_key(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«exact_key_of_decimal:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      have unit' : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at unit
          exact Or.inr unit
      have hc : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      exact exact_key_decimal_holds s c e unit' hc
      """

    law exact_key_of_integer(integer),
      requires: is_integer(integer),
      ensures: Operands.exact_key(integer) === integer,
      proof: ~LEAN"""
      simp only [«exact_key_of_integer:requires/1»] at requires
      obtain ⟨n, rfl⟩ : ∃ n, integer = .integer n := by
        cases integer <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false, Lynx.Term.true] at requires ⊢
      exact exact_key_integer_holds n
      """
  end

  # `quotient` is the nearest integer to `coef / scale`, and of two as near
  # the even one.
  def nearest_even?(quotient, coef, scale) do
    distance = 2 * coef - 2 * quotient * scale

    quotient >= 0 and distance <= scale and distance >= -scale and
      ((distance != scale and distance != -scale) or rem(quotient, 2) == 0)
  end

  # The operands of the magnitude rounded to `rounding` fraction digits,
  # without trailing zeros: the digits as they are when there are no more of
  # them, else the half-even nearest count of 10^-rounding.
  def shown(coef, exp, rounding) when exp >= -rounding do
    shown_operands(Operands.from_coefficient(coef, exp))
  end

  def shown(coef, exp, rounding) do
    rounded = Operands.half_even(coef, ten_to(-exp - rounding))
    shown_operands(Operands.from_coefficient(rounded, -rounding))
  end

  def shown_operands({i, _v, w, _f, t}) do
    {i, w, w, t, t}
  end

  # A whole value is its integer, any other the `Decimal` itself.
  def exact_key?(key, sign, coef, exp) when exp >= 0 do
    key === sign * coef * ten_to(exp)
  end

  def exact_key?(key, sign, coef, exp) do
    scale = ten_to(-exp)

    if rem(coef, scale) == 0 do
      key === sign * div(coef, scale)
    else
      key === Decimal.new(sign, coef, exp)
    end
  end

  def ten_to(0) do
    1
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end
end
