defmodule Localize.Number.Formatter.RatioLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Number.Formatter.Ratio

  # `Localize.Number.to_ratio_string/2` splits a `Decimal` into its integer
  # and its fraction exactly, and writes the number as a whole number when
  # the nearest ratio to the fraction is 0⁄n or n⁄n. The ratio itself is
  # found from the fraction as a float by `Localize.Utils.Math.float_to_ratio/2`.
  laws "ratio" do
    postlude ["ratio_formatter_lemmas"]

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"

    law decimal_parts_split(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and exp < 0,
      ensures: split?(Ratio.decimal_parts(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_parts_split:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩, negative⟩ := requires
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
      have he : e < 0 := by
        by_cases ge : 0 ≤ e
        · have : compare e 0 ≠ .lt := by rw [Ne, Int.compare_eq_lt]; omega
          simp [Erlang.erlang.«</2», this] at negative
        · omega
      exact parts_holds s c e unit' hc he
      """

    law ratio_whole_value(integer, negative, numerator, denominator),
      requires:
        is_integer(integer) and is_boolean(negative) and is_integer(numerator) and
          is_integer(denominator) and denominator > 0 and numerator >= 0 and
          numerator <= denominator,
      ensures:
        whole?(
          Ratio.ratio_whole(integer, negative, {numerator, denominator}),
          integer,
          negative,
          numerator,
          denominator
        ),
      proof: ~LEAN"""
      simp only [«ratio_whole_value:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨integral, boolean⟩, counted⟩, denominated⟩, positive⟩, nonneg⟩, bounded⟩ := requires
      obtain ⟨i, rfl⟩ : ∃ n, integer = .integer n := by
        cases integer <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨n, rfl⟩ : ∃ n, numerator = .integer n := by
        cases numerator <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at counted ⊢
      obtain ⟨d, rfl⟩ : ∃ n, denominator = .integer n := by
        cases denominator <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at denominated ⊢
      obtain ⟨b, rfl, hb⟩ : ∃ b, negative = .atom b ∧ (b = "true" ∨ b = "false") := by
        cases negative
        all_goals try (simp [Erlang.erlang.«is_boolean/1», Lynx.Term.false] at boolean; done)
        rename_i b
        refine ⟨b, rfl, ?_⟩
        by_cases t : b = "true"
        · exact Or.inl t
        · by_cases f : b = "false"
          · exact Or.inr f
          · unfold Erlang.erlang.«is_boolean/1» at boolean
            split at boolean <;> simp_all [Lynx.Term.false]
      have hd : 0 < d := by
        by_cases le : d ≤ 0
        · have : compare d 0 ≠ .gt := by rw [Ne, Int.compare_eq_gt]; omega
          simp [Erlang.erlang.«>/2», this] at positive
        · omega
      have hn0 : 0 ≤ n := by
        by_cases lt : n < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      have hnd : n ≤ d := by
        by_cases gt : d < n
        · simp [Erlang.erlang.«=</2», Int.compare_eq_gt.mpr gt] at bounded
        · omega
      exact ratio_holds i n d b hb hd hn0 hnd
      """
  end

  # The integer toward zero and the fraction with the number's sign and
  # exponent, which add up to the number.
  def split?(
        {integer, %Decimal{sign: fraction_sign, coef: fraction, exp: fraction_exp}},
        sign,
        coef,
        exp
      ) do
    scale = ten_to(-exp)

    fraction_sign == sign and fraction_exp == exp and fraction >= 0 and fraction < scale and
      sign * integer >= 0 and integer * scale + sign * fraction == sign * coef
  end

  def split?(_parts, _sign, _coef, _exp) do
    false
  end

  # A ratio of 0⁄n or n⁄n makes a whole number, integer ± numerator ⁄
  # denominator, which is a negative zero when it is zero and the fraction
  # was negative. Any other ratio is a fraction.
  def whole?({:whole, %Decimal{sign: -1, coef: 0}}, 0, true, 0, _denominator) do
    true
  end

  def whole?({:whole, whole}, integer, negative, numerator, denominator)
      when is_integer(whole) and (numerator == 0 or numerator == denominator) do
    not (integer == 0 and negative and numerator == 0) and
      whole * denominator == integer * denominator + signed(negative, numerator)
  end

  def whole?(:fraction, _integer, _negative, numerator, denominator) do
    numerator > 0 and numerator < denominator
  end

  def whole?(_result, _integer, _negative, _numerator, _denominator) do
    false
  end

  def signed(true, numerator) do
    -numerator
  end

  def signed(false, numerator) do
    numerator
  end

  def ten_to(0) do
    1
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end
end
