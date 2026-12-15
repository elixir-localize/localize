defmodule Localize.Utils.DecimalLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # `Localize.Utils.Decimal.round/3` keeps `places` decimal places of a
  # finite `Decimal` with integer arithmetic. The value `coef * 10^exp`,
  # scaled to the kept place, is `coef * 10^(exp + places)`; when that is
  # not whole, the rounded coefficient is its floor or its ceiling, and the
  # mode chooses between them by the discarded fraction, its sign and, for
  # `:half_even`, the parity of the floor. `away?/5` defines each mode on
  # the discarded amount and its scale, as the rounding table law in
  # `math_laws_test.exs` does for digit lists.
  laws "round" do
    postlude ["decimal_round_lemmas"]

    cutoff &Decimal.new/2
    cutoff Localize.Utils.Digits
    cutoff List

    termination_suffix &Localize.Utils.Decimal.round/3, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.digit_count/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law round_chooses_neighbour(sign, coef, exp, places, mode),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and
          is_integer(places) and exp + places <= 6178 and mode?(mode),
      ensures:
        rounded?(
          Localize.Utils.Decimal.round(Decimal.new(sign, coef, exp), places, mode),
          sign,
          coef,
          exp,
          places,
          mode
        ),
      proof: ~LEAN"""
      simp only [«round_chooses_neighbour:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_places⟩, padded⟩,
        moded⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
      obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
      obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
      obtain ⟨p, rfl⟩ : ∃ p, places = .integer p := by
        cases places <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_places ⊢
      have hs : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · by_cases minus : s = -1
          · exact Or.inr minus
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
      simp [Erlang.erlang.«>=/2»] at nonneg
      have positive_coef : 0 ≤ c := by
        rcases Int.lt_or_le c 0 with lt | le
        · exact absurd (Int.compare_eq_lt.mpr lt) nonneg
        · exact le
      obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le positive_coef
      simp [Erlang.erlang.«=</2»] at padded
      have bounded : e + p ≤ 6178 := by
        rcases Int.lt_or_le 6178 (e + p) with lt | le
        · exact absurd (Int.compare_eq_gt.mpr lt) padded
        · exact le
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact round_holds s n e p m named hs bounded
      """

    # `Math.round/3` on an integer: unchanged at zero or more places, and
    # otherwise a multiple of the scale with the number's sign whose
    # magnitude is the floor or ceiling `chosen?/5` allows.
    law integer_round_chooses_neighbour(number, places, mode),
      requires: is_integer(number) and is_integer(places) and mode?(mode),
      ensures:
        integer_rounded?(Localize.Utils.Math.round(number, places, mode), number, places, mode),
      proof: ~LEAN"""
      simp only [«integer_round_chooses_neighbour:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
        at requires
      obtain ⟨⟨integer_number, integer_places⟩, moded⟩ := requires
      obtain ⟨z, rfl⟩ : ∃ z, number = .integer z := by
        cases number <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_number ⊢
      obtain ⟨p, rfl⟩ : ∃ p, places = .integer p := by
        cases places <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_places ⊢
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact integer_round_holds z p m named
      """
  end

  def integer_rounded?(rounded, number, places, _mode) when places >= 0 do
    rounded == number
  end

  def integer_rounded?(rounded, number, places, mode) do
    scale = ten_to(-places)
    magnitude = abs(rounded)

    is_integer(rounded) and rem(magnitude, scale) == 0 and rounded == sign_of(number) * magnitude and
      chosen?(div(magnitude, scale), abs(number), places, number >= 0, mode)
  end

  def sign_of(number) when number < 0 do
    -1
  end

  def sign_of(_number) do
    1
  end

  def rounded?(
        %Decimal{sign: rounded_sign, coef: rounded, exp: rounded_exp},
        sign,
        coef,
        exp,
        places,
        mode
      ) do
    rounded_sign == sign and rounded_exp == -places and is_integer(rounded) and
      chosen?(rounded, coef, exp + places, sign == 1, mode)
  end

  def rounded?(_rounded, _sign, _coef, _exp, _places, _mode) do
    false
  end

  # A whole scaled value is kept exactly.
  def chosen?(rounded, coef, lift, _positive, _mode) when lift >= 0 do
    rounded == coef * ten_to(lift)
  end

  # Otherwise `rounded` is the floor, and the mode keeps it, or the
  # ceiling of a value that is not a multiple, and the mode moves to it.
  def chosen?(rounded, coef, lift, positive, mode) do
    scale = ten_to(-lift)

    (rounded * scale <= coef and coef < rounded * scale + scale and
       not away?(mode, positive, rounded, coef - rounded * scale, scale)) or
      (rounded >= 1 and (rounded - 1) * scale < coef and coef < rounded * scale and
         away?(mode, positive, rounded - 1, coef - (rounded - 1) * scale, scale))
  end

  def away?(:down, _positive, _floor, _discarded, _scale) do
    false
  end

  def away?(:up, _positive, _floor, discarded, _scale) do
    discarded > 0
  end

  def away?(:ceiling, positive, _floor, discarded, _scale) do
    positive and discarded > 0
  end

  def away?(:floor, positive, _floor, discarded, _scale) do
    not positive and discarded > 0
  end

  def away?(:half_up, _positive, _floor, discarded, scale) do
    2 * discarded >= scale
  end

  def away?(:half_down, _positive, _floor, discarded, scale) do
    2 * discarded > scale
  end

  def away?(:half_even, _positive, floor, discarded, scale) do
    2 * discarded > scale or (2 * discarded == scale and rem(floor, 2) == 1)
  end

  def mode?(mode) do
    mode == :down or mode == :up or mode == :ceiling or mode == :floor or mode == :half_up or
      mode == :half_down or mode == :half_even
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end
end
