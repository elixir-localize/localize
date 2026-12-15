module

public import Elixir.Localize.Utils.MathLawsTest

@[expose] public section

/-!
Lemmas for the group "within" of `Localize.Utils.MathLawsTest`. `within/2`
on a `Decimal` asks `decimal_integer/3` for the integer the `Decimal`
names, and on an integer asks `member?/2` directly, so with
`ten_to_the/1` read as a power of ten both sides of the law come down to
`member?/2` on the same integer, or to `false` when a fraction digit is not
zero.
-/

open Lynx
open Elixir.Localize.Utils.Math

namespace Elixir.Localize.Utils.MathLawsTest

/-- The map `Range.new/3` builds. -/
def rangeMap (first last step : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Range"), (.atom "first", .integer first),
    (.atom "last", .integer last), (.atom "step", .integer step)]

theorem range_new (first last step : Int) (h : step ≠ 0) :
    Elixir.Range.«new/3» (.integer first) (.integer last) (.integer step) = .ok (rangeMap first last step) := by
  simp [Elixir.Range.«new/3», rangeMap, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«/=/2», h]

def isBool (t : Term) : Prop := t = .atom "true" ∨ t = .atom "false"

/-- `member?/2` answers with a boolean for any integer and any range. -/
theorem member_bool (n first last step : Int) (h : step ≠ 0) :
    ∃ t, «member?/2» (.integer n) (rangeMap first last step) = .ok t ∧ isBool t := by
  by_cases pos : 0 < step
  · simp [«member?/2», rangeMap, Term.getMapKeys, Erlang.erlang.«>/2», Int.compare_eq_gt.mpr pos,
      Erlang.erlang.«rem/2», Erlang.erlang.«==/2», h]
    repeat' split
    all_goals simp [isBool]
  · have ng : compare step 0 ≠ Ordering.gt := by rw [Ne, Int.compare_eq_gt]; omega
    simp [«member?/2», rangeMap, Term.getMapKeys, Erlang.erlang.«>/2», ng,
      Erlang.erlang.«rem/2», Erlang.erlang.«==/2», h]
    repeat' split
    all_goals simp [isBool]

/-- `ten_to_the/1`, by squaring, is ten to any natural power. -/
theorem ten_power (k : Nat) : «ten_to_the/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k using Nat.strongRecOn with
  | ind k ih =>
    rcases Nat.eq_zero_or_pos k with rfl | hk
    · rw [«ten_to_the/1».eq_def]; simp
    · have nz : (k : Int) ≠ 0 := by omega
      rcases Nat.mod_two_eq_zero_or_one k with he | ho
      · have htm : (k : Int).tmod 2 = 0 := by rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
        have hh : (k : Int).tdiv 2 = ((k / 2 : Nat) : Int) := by rw [Int.tdiv_eq_ediv_of_nonneg (by omega)]; omega
        have half := ih (k / 2) (by omega)
        have hd : (k : Int) / 2 = ((k / 2 : Nat) : Int) := by omega
        rw [«ten_to_the/1».eq_def]
        generalize hn : (k : Int) = n at nz htm hh
        split
        · rename_i heq; simp at heq; omega
        · simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», htm, Erlang.erlang.«div/2», hh]
          rw [hd, half]
          simp
          rw [← Int.pow_add]; congr 1; omega
      · have htm : (k : Int).tmod 2 ≠ 0 := by rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
        have hh : (k : Int) - 1 = ((k - 1 : Nat) : Int) := by omega
        have less := ih (k - 1) (by omega)
        rw [«ten_to_the/1».eq_def]
        generalize hn : (k : Int) = n at nz htm hh
        split
        · rename_i heq; simp at heq; omega
        · simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», htm, hh, less]
          rw [← Int.pow_succ']; congr 1; omega

/-- The map `Decimal.new/3` builds. -/
def decimalMap (sign coef exp : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer sign),
    (.atom "coef", .integer coef), (.atom "exp", .integer exp)]

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem decimal_new_integer (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    Elixir.Decimal.«new/3» (.integer sign) (.integer coef) (.integer exp) = .ok (decimalMap sign coef exp) := by
  have hge : (compare (coef : Int) 0).isGE = true := by
    rw [isGE_decide]; simp
  rcases hs with rfl | rfl <;>
    simp [decimalMap, Elixir.Decimal.«new/3», Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge]

/-- A `Decimal` with a non-negative exponent names `sign * coef * 10^exp`. -/
theorem decimal_integer_whole (s c : Int) (e : Nat) :
    «decimal_integer/3» (.integer s) (.integer c) (.integer e) =
      .ok (.tuple #[.atom "ok", .integer (s * c * 10 ^ e)]) := by
  simp [«decimal_integer/3», Erlang.erlang.«>=/2», isGE_decide, ten_power]

/-- A `Decimal` with a negative exponent names an integer only when its fraction digits are zero. -/
theorem decimal_integer_fraction (s c : Int) (m : Nat) (hm : 0 < m) :
    «decimal_integer/3» (.integer s) (.integer c) (.integer (-(m : Int))) =
      .ok (if c.tmod (10 ^ m) = 0 then .tuple #[.atom "ok", .integer (s * c.tdiv (10 ^ m))] else .atom "error") := by
  have hp : (10 : Int) ^ m ≠ 0 := Int.pow_ne_zero (by decide)
  have neg : m ≠ 0 := by omega
  by_cases t : c.tmod (10 ^ m) = 0
  · simp [«decimal_integer/3», Erlang.erlang.«>=/2», isGE_decide, neg, ten_power, Erlang.erlang.«rem/2», hp,
      Erlang.erlang.«==/2», t, Erlang.erlang.«div/2»]
  · simp [«decimal_integer/3», Erlang.erlang.«>=/2», isGE_decide, neg, ten_power, Erlang.erlang.«rem/2», hp,
      Erlang.erlang.«==/2», t]

theorem within_decimal_whole (s c : Int) (e : Nat) (range : Term) :
    «within/2» (decimalMap s c e) range = «member?/2» (.integer (s * c * 10 ^ e)) range := by
  simp [«within/2», decimalMap, Term.getMapKeys, decimal_integer_whole]

theorem within_decimal_fraction (s c : Int) (m : Nat) (hm : 0 < m) (range : Term) :
    «within/2» (decimalMap s c (-(m : Int))) range =
      if c.tmod (10 ^ m) = 0 then «member?/2» (.integer (s * c.tdiv (10 ^ m))) range else .ok (.atom "false") := by
  by_cases t : c.tmod (10 ^ m) = 0 <;>
    simp [«within/2», decimalMap, Term.getMapKeys, decimal_integer_fraction s c m hm, t]

theorem ten_to_nat (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem within_integer (n : Int) (range : Term) : «within/2» (.integer n) range = «member?/2» (.integer n) range := by
  simp [«within/2»]

-- The cases share one simp set, and each case uses only part of it.
set_option linter.unusedSimpArgs false in
theorem decimal_within_holds (s : Int) (hs : s = 1 ∨ s = -1) (c : Nat) (e first last step : Int) (h : step ≠ 0) :
    «decimal_within:ensures/6» (.integer s) (.integer c) (.integer e) (.integer first) (.integer last) (.integer step) =
      .ok (.atom "true") := by
  by_cases whole : 0 ≤ e
  · obtain ⟨k, rfl⟩ : ∃ k : Nat, e = k := ⟨e.toNat, by omega⟩
    obtain ⟨t, member, bool⟩ := member_bool (s * c * 10 ^ k) first last step h
    rcases bool with rfl | rfl <;>
      simp [«decimal_within:ensures/6», decimal_new_integer s hs, range_new _ _ _ h, within_decimal_whole,
        within_integer, «whole?/2», «named/3», Erlang.erlang.«>=/2», isGE_decide, ten_to_nat, member,
        Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«==/2», Term.compare]
  · obtain ⟨m, rfl, hm⟩ : ∃ m : Nat, e = -(m : Int) ∧ 0 < m := ⟨(-e).toNat, by omega, by omega⟩
    have hp : (10 : Int) ^ m ≠ 0 := Int.pow_ne_zero (by decide)
    have neg : ¬ (0 ≤ -(m : Int)) := by omega
    have hm0 : m ≠ 0 := by omega
    have power := ten_to_nat m
    have hd : (c : Int).tdiv (10 ^ m) = (c : Int) / 10 ^ m := Int.tdiv_eq_ediv_of_nonneg (by omega)
    have hr : (c : Int).tmod (10 ^ m) = (c : Int) % 10 ^ m := Int.tmod_eq_emod_of_nonneg (by omega)
    by_cases t : (c : Int).tmod (10 ^ m) = 0
    · have t' : (c : Int) % 10 ^ m = 0 := by rw [← hr]; exact t
      obtain ⟨b, member, bool⟩ := member_bool (s * ((c : Int) / 10 ^ m)) first last step h
      rcases bool with rfl | rfl <;>
        simp [«decimal_within:ensures/6», decimal_new_integer s hs, range_new _ _ _ h,
          within_decimal_fraction s c m hm, t, within_integer, «whole?/2», «named/3», Erlang.erlang.«>=/2»,
          isGE_decide, neg, hm0, power, Erlang.erlang.«-/1», Erlang.erlang.«rem/2», hp, Erlang.erlang.«div/2»,
          member, hd, hr, t', Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«==/2», Term.compare]
    · have t' : ¬ (c : Int) % 10 ^ m = 0 := by rw [← hr]; exact t
      simp [«decimal_within:ensures/6», decimal_new_integer s hs, range_new _ _ _ h,
        within_decimal_fraction s c m hm, t, «whole?/2», «named/3», Erlang.erlang.«>=/2», isGE_decide, neg, hm0,
        power, hr, t', Erlang.erlang.«-/1», Erlang.erlang.«rem/2», hp, Lynx.Except.andAlso, Lynx.Except.orElse,
        Erlang.erlang.«==/2», Term.compare]

end Elixir.Localize.Utils.MathLawsTest
