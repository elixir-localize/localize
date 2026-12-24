defmodule Localize.Inflection.TurkishNumbersLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Inflection.TurkishNumbers

  # `Localize.Inflection.TurkishNumbers.cardinal/1` spells a `Decimal`'s
  # fraction digit by digit. The fraction and its count of digits come from
  # `Localize.Number.PluralRule.Operands.integer_and_fraction/2` on the
  # reduced coefficient; the digits spoken are exactly the fraction's, with
  # the zeros before its first digit.
  laws "fraction digits" do
    postlude ["turkish_numbers_lemmas"]

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &TurkishNumbers.place_digits/3, ~LEAN"partial_fixpoint"

    law fraction_digits_spelled(fraction, count),
      requires:
        is_integer(fraction) and is_integer(count) and fraction >= 0 and count >= 0 and
          fraction < ten_to(count),
      ensures: spelled?(TurkishNumbers.fraction_digits(fraction, count), fraction, count),
      proof: ~LEAN"""
      simp only [«fraction_digits_spelled:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨integral, counted⟩, nonneg⟩, positive⟩, below⟩ := requires
      obtain ⟨f, rfl⟩ : ∃ n, fraction = .integer n := by
        cases fraction <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨n, rfl⟩ : ∃ n, count = .integer n := by
        cases count <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at counted ⊢
      have hf : 0 ≤ f := by
        by_cases lt : f < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at nonneg
        · omega
      have hn : 0 ≤ n := by
        by_cases lt : n < 0
        · simp [Erlang.erlang.«>=/2», Int.compare_eq_lt.mpr lt] at positive
        · omega
      have ht := ten_to_power n.toNat
      rw [show ((n.toNat : Nat) : Int) = n by omega] at ht
      have lt : f < 10 ^ n.toNat := by
        by_cases ge : 10 ^ n.toNat ≤ f
        · have : compare f (10 ^ n.toNat) ≠ .lt := by rw [Ne, Int.compare_eq_lt]; omega
          simp [ht, Erlang.erlang.«</2», this] at below
        · omega
      exact spelled_holds f n hf hn lt
      """
  end

  # `count` decimal digits that are the fraction read as an integer.
  def spelled?(digits, fraction, count) do
    length(digits) == count and all_digits?(digits) and value(digits, 0) == fraction
  end

  def all_digits?([]) do
    true
  end

  def all_digits?([digit | rest]) do
    is_integer(digit) and digit >= 0 and digit <= 9 and all_digits?(rest)
  end

  def value([], total) do
    total
  end

  def value([digit | rest], total) do
    value(rest, total * 10 + digit)
  end

  def ten_to(0) do
    1
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end
end
