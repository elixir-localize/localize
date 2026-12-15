defmodule Localize.Utils.DigitsLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Utils.Digits

  # A digit tuple `{digits, place, sign}` names `sign * N * 10^(place - k)`,
  # where `N` is the number the `k` digits spell. `to_integer/1` returns
  # its integer part, truncated towards zero. The sign is 1 or -1 in a
  # tuple `to_digits/1` returns; the law holds for any integer sign.
  #
  # `to_digits/1` reads a float's shortest digits through `Enum` and
  # `String`, which an integer and a `Decimal` never reach.
  laws "digit tuple to integer" do
    postlude ["digits_lemmas"]

    cutoff Enum
    cutoff String

    termination_suffix &Digits.integer_value/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    # The `Decimal` clause calls `to_digits/1` on the reduced coefficient.
    termination_suffix &Digits.to_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"

    law to_integer_is_integer_part(digits, place, sign),
      requires: digits?(digits) and is_integer(place) and is_integer(sign),
      ensures: Digits.to_integer({digits, place, sign}) == integer_part(digits, place, sign),
      proof: ~LEAN"""
      simp only [«to_integer_is_integer_part:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨listed, integral⟩, signed⟩ := requires
      obtain ⟨list, rfl, bounds⟩ := digits_of digits (by simpa [Lynx.Term.true] using listed)
      obtain ⟨p, rfl⟩ : ∃ n, place = .integer n := by
        cases place <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨r, implemented, specified⟩ := to_integer_integer_part list bounds p s
      simp [«to_integer_is_integer_part:ensures/3», implemented, specified, Erlang.erlang.«==/2»]
      """

    law integer_round_trip(integer),
      requires: is_integer(integer),
      ensures: Digits.to_integer(Digits.to_digits(integer)) == integer,
      proof: ~LEAN"""
      obtain ⟨n, rfl⟩ : ∃ n, integer = .integer n := by
        cases integer <;>
          simp [«integer_round_trip:requires/1», Erlang.erlang.«is_integer/1», Lynx.Term.false] at requires ⊢
      obtain ⟨r, digits, read⟩ := to_digits_round_trip n
      simp [«integer_round_trip:ensures/1», digits, read, Erlang.erlang.«==/2»]
      """

    law decimal_round_trip(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        Digits.to_integer(Digits.to_digits(Decimal.new(sign, coef, exp))) ==
          truncated(sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_round_trip:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      have unit' : s = 1 ∨ s = -1 := by
        simp [Lynx.Except.orElse, Erlang.erlang.«==/2»] at unit
        by_cases one : s = 1
        · exact Or.inl one
        · simp [one] at unit
          exact Or.inr unit
      obtain ⟨m, rfl⟩ : ∃ m : Nat, c = m := by
        simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
        exact ⟨c.toNat, by omega⟩
      obtain ⟨r, v, digits, read, truncation⟩ := decimal_round_trip_value s m e
      simp [«decimal_round_trip:ensures/3», decimal_new_integer s unit' m e, digits, read, truncation,
        Erlang.erlang.«==/2»]
      """
  end

  # The integer part of `sign * coef * 10^exp`, truncated towards zero.
  def truncated(sign, coef, exp) do
    if exp >= 0 do
      sign * coef * ten_to(exp)
    else
      sign * div(coef, ten_to(-exp))
    end
  end

  # The integer part of the number a digit tuple names.
  def integer_part(digits, place, sign) do
    number = digits_value(digits, 0)
    count = length(digits)

    if place >= count do
      sign * number * ten_to(place - count)
    else
      sign * div(number, ten_to(count - place))
    end
  end

  def digits?([]) do
    true
  end

  def digits?([digit | digits]) do
    is_integer(digit) and digit >= 0 and digit <= 9 and digits?(digits)
  end

  def digits_value([], value) do
    value
  end

  def digits_value([digit | digits], value) do
    digits_value(digits, value * 10 + digit)
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end
end
