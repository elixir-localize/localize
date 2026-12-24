defmodule Localize.DurationLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Duration

  # `Localize.Duration.new_from_seconds/1` rounds a number of seconds to the
  # nearest microsecond, a tie away from zero, and splits the microseconds
  # into hours, minutes, seconds and microseconds. A float is read as the
  # `Decimal` of its shortest digits first, so the laws take that `Decimal`.
  laws "seconds" do
    postlude ["duration_lemmas"]

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law decimal_microseconds_nearest(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        nearest?(Duration.decimal_microseconds(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_microseconds_nearest:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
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
      exact nearest_holds s c e unit' hc
      """

    law microseconds_split(microseconds),
      requires: is_integer(microseconds),
      ensures: split?(Duration.split_microseconds(microseconds), microseconds),
      proof: ~LEAN"""
      simp only [«microseconds_split:requires/1»] at requires
      obtain ⟨n, rfl⟩ : ∃ n, microseconds = .integer n := by
        cases microseconds <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false, Lynx.Term.true] at requires ⊢
      exact split_holds n
      """
  end

  # The value of `coef * 10^exp` seconds in microseconds, when it is whole,
  # and otherwise the whole number of microseconds nearest its magnitude, a
  # tie away from zero, with its sign.
  def nearest?(microseconds, sign, coef, exp) when exp >= -6 do
    microseconds == sign * coef * ten_to(exp + 6)
  end

  def nearest?(microseconds, sign, coef, exp) do
    scale = ten_to(-6 - exp)
    magnitude = sign * microseconds

    magnitude >= 0 and (2 * magnitude - 1) * scale <= 2 * coef and
      2 * coef < (2 * magnitude + 1) * scale
  end

  # The fields add up to the total, each has its sign, and each but the
  # hours is less than one of the field above it.
  def split?({hours, minutes, seconds, microseconds}, total) do
    hours * 3_600_000_000 + minutes * 60_000_000 + seconds * 1_000_000 + microseconds == total and
      signed?(hours, total) and signed?(minutes, total) and signed?(seconds, total) and
      signed?(microseconds, total) and bounded?(minutes, seconds, microseconds)
  end

  def bounded?(minutes, seconds, microseconds) do
    minutes > -60 and minutes < 60 and seconds > -60 and seconds < 60 and
      microseconds > -1_000_000 and microseconds < 1_000_000
  end

  def signed?(part, total) when total >= 0 do
    part >= 0
  end

  def signed?(part, _total) do
    part <= 0
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end
end
