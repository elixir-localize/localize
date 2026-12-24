defmodule Localize.DateTime.RelativeLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.DateTime.Relative

  # `Localize.DateTime.Relative.to_string/2` with no unit counts a number of
  # seconds in the largest unit of a fixed length it reaches, or in seconds,
  # rounded to the nearest count with a half away from zero. A float is read
  # as the `Decimal` of its shortest digits, so the laws take that `Decimal`
  # and an integer.
  laws "seconds" do
    postlude ["relative_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

    # A float is read by its shortest digits, which another law proves.
    cutoff &Decimal.from_float/1

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law decimal_seconds_counted(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        counted?(
          Relative.seconds_count(Decimal.new(sign, coef, exp)),
          sign,
          numerator(coef, exp),
          denominator(exp)
        ),
      proof: ~LEAN"""
      simp only [«decimal_seconds_counted:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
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
      exact decimal_holds s c e unit' hc
      """

    law integer_seconds_counted(seconds),
      requires: is_integer(seconds),
      ensures: counted?(Relative.seconds_count(seconds), sign_of(seconds), abs(seconds), 1),
      proof: ~LEAN"""
      simp only [«integer_seconds_counted:requires/1»] at requires
      obtain ⟨n, rfl⟩ : ∃ n, seconds = .integer n := by
        cases seconds <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false, Lynx.Term.true] at requires ⊢
      exact integer_holds n
      """
  end

  # A count of `numerator / denominator` seconds with the sign: the unit is
  # the largest the magnitude reaches, or seconds, and the count's magnitude
  # `k` is the nearest to the magnitude in that unit, a half rounded up:
  # `k - 1/2 <= magnitude / length < k + 1/2`.
  def counted?({count, unit}, sign, numerator, denominator) do
    length = unit_length(unit)
    magnitude = sign * count

    magnitude >= 0 and largest?(unit, numerator, denominator) and
      2 * length * magnitude * denominator <= 2 * numerator + length * denominator and
      2 * numerator + length * denominator < 2 * length * (magnitude + 1) * denominator
  end

  def counted?(_count, _sign, _numerator, _denominator) do
    false
  end

  def unit_length(:week) do
    604_800
  end

  def unit_length(:day) do
    86_400
  end

  def unit_length(:hour) do
    3600
  end

  def unit_length(:minute) do
    60
  end

  def unit_length(_unit) do
    1
  end

  def largest?(:week, numerator, denominator) do
    numerator >= 604_800 * denominator
  end

  def largest?(:day, numerator, denominator) do
    numerator >= 86_400 * denominator and numerator < 604_800 * denominator
  end

  def largest?(:hour, numerator, denominator) do
    numerator >= 3600 * denominator and numerator < 86_400 * denominator
  end

  def largest?(:minute, numerator, denominator) do
    numerator >= 60 * denominator and numerator < 3600 * denominator
  end

  def largest?(:second, numerator, denominator) do
    numerator < 60 * denominator
  end

  def largest?(_unit, _numerator, _denominator) do
    false
  end

  def numerator(coef, exp) when exp >= 0 do
    coef * ten_to(exp)
  end

  def numerator(coef, _exp) do
    coef
  end

  def denominator(exp) when exp >= 0 do
    1
  end

  def denominator(exp) do
    ten_to(-exp)
  end

  def sign_of(seconds) when seconds < 0 do
    -1
  end

  def sign_of(_seconds) do
    1
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end
end
