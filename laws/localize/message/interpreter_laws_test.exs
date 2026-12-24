defmodule Localize.Message.InterpreterLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Message.Interpreter

  # The numbers MessageFormat 2 compares and computes. A number key matches
  # a value of the same number whatever digits and exponent each has; the
  # whole part `:integer` takes is truncated toward zero; `:offset` adds its
  # integer exactly. A float is the `Decimal` of its shortest digits, which
  # another law proves, so these laws take that `Decimal`.
  laws "numbers" do
    postlude ["interpreter_lemmas"]

    # An integer or a string made a `Decimal`, which these laws do not reach.
    cutoff &Decimal.new/1

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Interpreter.add_integer/2, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.round/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.digit_count/2, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"

    law same_value_compares_numbers(sign, coef, exp, other_sign, other_coef, other_exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(other_sign) and (other_sign == 1 or other_sign == -1) and
          is_integer(other_coef) and other_coef >= 0 and is_integer(other_exp),
      ensures:
        Interpreter.same_value?(
          Decimal.new(sign, coef, exp),
          Decimal.new(other_sign, other_coef, other_exp)
        ) ==
          equal_values?(sign * coef, exp, other_sign * other_coef, other_exp),
      proof: ~LEAN"""
      simp only [«same_value_compares_numbers:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩, osigned⟩, ounit⟩, ointegral⟩, ononneg⟩,
        oexponent⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      obtain ⟨s2, rfl⟩ : ∃ n, other_sign = .integer n := by
        cases other_sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at osigned ⊢
      obtain ⟨c2, rfl⟩ : ∃ n, other_coef = .integer n := by
        cases other_coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at ointegral ⊢
      obtain ⟨e2, rfl⟩ : ∃ n, other_exp = .integer n := by
        cases other_exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at oexponent ⊢
      have unit1 : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at unit
          exact Or.inr unit
      have hc1 : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      have unit2 : s2 = 1 ∨ s2 = -1 := by
        by_cases one : s2 = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at ounit
          exact Or.inr ounit
      have hc2 : 0 ≤ c2 := by
        by_cases lt : c2 < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at ononneg
        · omega
      exact same_holds s c e s2 c2 e2 unit1 unit2 hc1 hc2
      """

    law whole_part_truncates(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures: truncated?(Interpreter.whole_part(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«whole_part_truncates:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      have unit1 : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at unit
          exact Or.inr unit
      have hc1 : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      exact whole_holds s c e unit1 hc1
      """

    law offset_adds_exactly(sign, coef, exp, adjustment),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and exp >= -6144 and exp <= 6144 and is_integer(adjustment),
      ensures:
        scaled(Interpreter.offset_number(Decimal.new(sign, coef, exp), adjustment), min(exp, 0)) ==
          sign * coef * ten_to(exp - min(exp, 0)) + adjustment * ten_to(-min(exp, 0)),
      proof: ~LEAN"""
      simp only [«offset_adds_exactly:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩, low⟩, high⟩, adjusted⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      obtain ⟨k, rfl⟩ : ∃ n, adjustment = .integer n := by
        cases adjustment <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at adjusted ⊢
      have unit1 : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one] at unit
          exact Or.inr unit
      have hc1 : 0 ≤ c := by
        by_cases lt : c < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      have lo : -6144 ≤ e := by
        by_cases lt : e < -6144
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at low
        · omega
      have hi : e ≤ 6144 := by
        by_cases gt : 6144 < e
        · simp [Erlang.erlang.«=</2», Int.compare_eq_gt.mpr gt] at high
        · omega
      exact offset_holds s c e k unit1 hc1 lo hi
      """
  end

  # m × 10^e = n × 10^f, compared at the smaller exponent.
  def equal_values?(m, e, n, f) when e <= f do
    m == n * ten_to(f - e)
  end

  def equal_values?(m, e, n, f) do
    m * ten_to(e - f) == n
  end

  # The whole part toward zero of sign × coef × 10^exp, as an integer or as
  # a `Decimal` with no fraction digits.
  def truncated?(whole, sign, coef, exp) when exp >= 0 do
    scaled(whole, 0) == sign * coef * ten_to(exp)
  end

  def truncated?(whole, sign, coef, exp) do
    scaled(whole, 0) == sign * div(coef, ten_to(-exp))
  end

  # An integer or a `Decimal` with an exponent of at least `scale`, as a
  # count of 10^scale.
  def scaled(number, scale) when is_integer(number) do
    number * ten_to(-scale)
  end

  def scaled(%Decimal{sign: sign, coef: coef, exp: exp}, scale)
      when is_integer(coef) and exp >= scale do
    sign * coef * ten_to(exp - scale)
  end

  def scaled(_number, _scale) do
    nil
  end

  def ten_to(0) do
    1
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end
end
