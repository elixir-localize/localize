defmodule Localize.Utils.MathLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Utils.Math

  # The compiled plural rules test `i % m` and `n % m` with
  # `Math.mod/2`, and TR35 reads `%` as the floored remainder. The laws
  # cover the integer clause, which the operands reach for every integer
  # and every `Decimal` without a fraction; the float and `Decimal`
  # clauses are cut off, so a proof must show the integer inputs never
  # reach them.
  laws "integer modulo" do
    postlude ["math_lemmas"]

    cutoff Decimal
    cutoff Localize.Utils.Decimal
    cutoff Float
    cutoff &Integer.pow/2
    cutoff &Math.power_of_10/1

    # `mod/2` calls itself only from its `Decimal` clauses, through the
    # cut-off `Decimal.new/1` and `Decimal.from_float/1`.
    termination_suffix &Math.mod/2, ~LEAN"partial_fixpoint"

    law integer_remainder_in_range(number, modulus),
      requires: is_integer(number) and is_integer(modulus) and modulus > 0,
      ensures: in_range?(Math.mod(number, modulus), modulus),
      proof: ~LEAN"""
      cases number <;> cases modulus <;>
        simp [«integer_remainder_in_range:requires/2»] at requires
      rename_i a m
      have pos : 0 < m := by simpa using requires
      have nz : m ≠ 0 := by omega
      have notneg : ¬ m < 0 := by omega
      -- `Integer.floor_div/2` is Erlang's truncating `div/2`, less one
      -- when the signs differ and `rem/2` is not zero: Lean's `/`.
      have floorDiv :
          Elixir.Integer.«floor_div/2» (.integer a) (.integer m) =
            .ok (.integer (a / m)) := by
        by_cases neg : a < 0
        · have nonneg : ¬ 0 ≤ a := by omega
          by_cases divides : a % m = 0
          · have dvd : m ∣ a := Int.dvd_iff_emod_eq_zero.mpr divides
            have tmod0 : a.tmod m = 0 := by
              rw [Int.tmod_eq_emod]; simp [dvd, divides]
            simp [Elixir.Integer.«floor_div/2», neg, notneg, nz, Lynx.Except.andAlso,
              Erlang.erlang.«xor/2», tmod0, Int.tdiv_eq_ediv, dvd]
          · have ndvd : ¬ m ∣ a := fun h => divides (Int.dvd_iff_emod_eq_zero.mp h)
            have tmodNz : a.tmod m ≠ 0 := by
              rw [Int.tmod_eq_emod]; simp [ndvd, nonneg]
              have := Int.emod_lt_of_pos a pos
              omega
            simp [Elixir.Integer.«floor_div/2», neg, notneg, nz, Lynx.Except.andAlso,
              Erlang.erlang.«xor/2», tmodNz, Int.tdiv_eq_ediv, ndvd, nonneg,
              Int.sign_eq_one_of_pos pos]
        · simp [Elixir.Integer.«floor_div/2», neg, notneg, nz, Lynx.Except.andAlso,
            Erlang.erlang.«xor/2»]
          have : 0 ≤ a := by omega
          simp [Int.tdiv_eq_ediv, this]
      have lower := Int.emod_nonneg a nz
      have upper := Int.emod_lt_of_pos a pos
      have remainder : a - a / m * m = a % m := by rw [Int.emod_def, Int.mul_comm]
      rw [«integer_remainder_in_range:ensures/2», Elixir.Localize.Utils.Math.«mod/2».eq_def]
      simp [floorDiv, «in_range?/2», remainder, lower, upper, Lynx.Except.andAlso]
      """

    law mod_floors(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: floored_remainder?(Math.mod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«mod_floors:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := mod_floored a m h
      simp [«mod_floors:ensures/2», divided, checked]
      """

    law amod_adjusts(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: adjusted_remainder?(Math.amod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«amod_adjusts:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := amod_adjusted a m h
      simp [«amod_adjusts:ensures/2», divided, checked]
      """

    law div_mod_floors(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: floored?(Math.div_mod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«div_mod_floors:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := div_mod_floored a m h
      simp [«div_mod_floors:ensures/2», divided, checked]
      """

    law div_amod_adjusts(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: adjusted?(Math.div_amod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«div_amod_adjusts:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := div_amod_adjusted a m h
      simp [«div_amod_adjusts:ensures/2», divided, checked]
      """
  end

  # `div_mod/2` divides with floor: the quotient and remainder rebuild the
  # dividend, and the remainder is `mod/2`'s, so it takes the sign of the
  # divisor.
  def floored?({quotient, remainder}, dividend, divisor) do
    quotient * divisor + remainder == dividend and remainder == Math.mod(dividend, divisor) and
      floored_range?(remainder, divisor)
  end

  def floored_range?(remainder, divisor) when divisor > 0 do
    remainder >= 0 and remainder < divisor
  end

  def floored_range?(remainder, divisor) do
    remainder <= 0 and remainder > divisor
  end

  # A remainder congruent to the dividend in the floored range is the
  # floored remainder: no other value in that range is congruent.
  def floored_remainder?(remainder, dividend, divisor) do
    rem(dividend - remainder, divisor) == 0 and floored_range?(remainder, divisor)
  end

  # The same, in the range `amod/2` uses, where the divisor stands for zero.
  def adjusted_remainder?(remainder, dividend, divisor) do
    rem(dividend - remainder, divisor) == 0 and adjusted_range?(remainder, divisor)
  end

  # `div_amod/2` gives the divisor in place of a zero remainder, and one
  # less in the quotient, so the remainder is `amod/2`'s.
  def adjusted?({quotient, remainder}, dividend, divisor) do
    quotient * divisor + remainder == dividend and remainder == Math.amod(dividend, divisor) and
      adjusted_range?(remainder, divisor)
  end

  def adjusted_range?(remainder, divisor) when divisor > 0 do
    remainder > 0 and remainder <= divisor
  end

  def adjusted_range?(remainder, divisor) do
    remainder < 0 and remainder >= divisor
  end

  def in_range?(remainder, modulus) do
    is_integer(remainder) and remainder >= 0 and remainder < modulus
  end
end
