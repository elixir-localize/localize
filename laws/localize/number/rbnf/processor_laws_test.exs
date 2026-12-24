defmodule Localize.Number.Rbnf.ProcessorLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Number.Rbnf.Processor

  # The rule-based number formatter spells a `Decimal` with every digit it
  # has. Its integer rules take the whole part, truncated toward zero, and a
  # fraction rule's plural operand is the nearest whole number of the
  # rule's divisor, a half up, as `trunc/1` and `round/1` take a float's.
  laws "decimal arithmetic" do
    postlude ["processor_lemmas"]

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"

    law decimal_whole_truncates(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures: truncated?(Processor.decimal_whole(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_whole_truncates:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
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
      exact whole_holds s c e unit' hc
      """

    law decimal_multiple_nearest(sign, coef, exp, divisor),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(divisor) and divisor > 0,
      ensures:
        nearest?(
          Processor.decimal_multiple(Decimal.new(sign, coef, exp), divisor),
          coef * divisor,
          exp
        ),
      proof: ~LEAN"""
      simp only [«decimal_multiple_nearest:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩, divided⟩, positive⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      obtain ⟨d, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divided ⊢
      have unit' : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at unit
          exact Or.inr unit
      have hc : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      have hd : 0 < d := by
        by_cases le : d ≤ 0
        · have : compare d 0 ≠ .gt := by rw [Ne, Int.compare_eq_gt]; omega
          simp [Erlang.erlang.«>/2», this] at positive
        · omega
      exact multiple_holds s c e d unit' hc hd
      """
  end

  # The whole part toward zero of sign × coef × 10^exp.
  def truncated?(whole, sign, coef, exp) when exp >= 0 do
    whole == sign * coef * ten_to(exp)
  end

  def truncated?(whole, sign, coef, exp) do
    whole == sign * div(coef, ten_to(-exp))
  end

  # The nearest integer to product × 10^exp, a half up.
  def nearest?(nearest, product, exp) when exp >= 0 do
    nearest == product * ten_to(exp)
  end

  def nearest?(nearest, product, exp) do
    scale = ten_to(-exp)

    nearest >= 0 and 2 * nearest * scale <= 2 * product + scale and
      2 * product + scale < 2 * (nearest + 1) * scale
  end

  def ten_to(0) do
    1
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end
end
