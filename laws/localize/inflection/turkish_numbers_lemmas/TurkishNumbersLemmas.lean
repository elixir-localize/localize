module

public import Elixir.Localize.Inflection.TurkishNumbersLawsTest

@[expose] public section

/-!
Lemmas for the group "fraction digits" of
`Localize.Inflection.TurkishNumbersLawsTest`: `place_digits/3` builds `dl n f`,
the last `n` decimal digits of `f`, whose value read back is `f mod 10^n`.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.Inflection.TurkishNumbers

namespace Elixir.Localize.Inflection.TurkishNumbersLawsTest

theorem compare_gt_of_pos {a : Int} (h : 0 < a) : compare a 0 = Ordering.gt :=
  Int.compare_eq_gt.mpr h

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [show ((0 : Nat) : Int) = 0 from rfl, «ten_to/1».eq_1]; rfl
  | succ k ih =>
    have hgt := compare_gt_of_pos (a := (k : Int) + 1) (by omega)
    rw [«ten_to/1».eq_2 _ (by simp; omega)]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']


/-- The last `n` decimal digits of `f`, most significant first. -/
def dl : Nat → Int → List Int
  | 0, _ => []
  | n + 1, f => dl n (f / 10) ++ [f % 10]

theorem place_eval (n : Nat) : ∀ (f : Int) (acc : List Term), 0 ≤ f →
    «place_digits/3» (.integer f) (.integer n) (Term.list acc) =
      .ok (Term.list ((dl n f).map Term.integer ++ acc)) := by
  induction n with
  | zero => intro f acc _; simp [«place_digits/3», dl]
  | succ k ih =>
    intro f acc hf
    have gt : compare ((k : Int) + 1) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    have hq : 0 ≤ f / 10 := Int.ediv_nonneg hf (by decide)
    have step := ih (f / 10) (Term.integer (f % 10) :: acc) hq
    rw [«place_digits/3»]
    try simp only [Term.list_cons] at step
    simp [Erlang.erlang.«>/2», gt, Lynx.Except.guard, Erlang.erlang.«div/2», Erlang.erlang.«rem/2»,
      Erlang.erlang.«-/2», Int.tdiv_eq_ediv_of_nonneg hf, Int.tmod_eq_emod_of_nonneg hf, step, dl]
    intro h
    injection h with h
    omega

theorem length_eval (l : List Int) :
    Erlang.erlang.«length/1» (Term.list (l.map Term.integer)) = .ok (.integer l.length) := by
  simp

theorem dl_length (n : Nat) : ∀ f, (dl n f).length = n := by
  induction n with
  | zero => intro f; simp [dl]
  | succ k ih => intro f; simp [dl, ih]

theorem all_digits_eval (l : List Int) (h : ∀ x ∈ l, 0 ≤ x ∧ x ≤ 9) :
    «all_digits?/1» (Term.list (l.map Term.integer)) = .ok Term.true := by
  induction l with
  | nil => simp [«all_digits?/1», Lynx.Term.true]
  | cons x xs ih =>
    have hx := h x (by simp)
    have rest := ih (fun y hy => h y (by simp [hy]))
    have g1 : (compare x 0).isGE = true := by
      rcases Int.lt_or_lt_of_ne (show x ≠ -1 by omega) with a | a <;>
        first | (exfalso; omega) | skip
      by_cases e : x = 0
      · subst e; decide
      · rw [Int.compare_eq_gt.mpr (by omega)]; rfl
    have g2 : (compare x 9).isLE = true := by
      by_cases e : x = 9
      · subst e; decide
      · rw [Int.compare_eq_lt.mpr (by omega)]; rfl
    simp only [Term.list_cons, List.map_cons] at rest ⊢
    simp [«all_digits?/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», g1, g2, rest,
      Lynx.Except.andAlso, Lynx.Term.true]

theorem dl_digits (n : Nat) : ∀ f, ∀ x ∈ dl n f, 0 ≤ x ∧ x ≤ 9 := by
  induction n with
  | zero => intro f x hx; simp [dl] at hx
  | succ k ih =>
    intro f x hx
    simp only [dl, List.mem_append, List.mem_singleton] at hx
    rcases hx with hx | rfl
    · exact ih _ x hx
    · constructor
      · exact Int.emod_nonneg f (by decide)
      · have := Int.emod_lt_of_pos f (show (0 : Int) < 10 by decide); omega

theorem value_eval (l : List Int) : ∀ t : Int,
    «value/2» (Term.list (l.map Term.integer)) (.integer t) = .ok (.integer (l.foldl (fun a d => a * 10 + d) t)) := by
  induction l with
  | nil => intro t; simp [«value/2»]
  | cons x xs ih =>
    intro t
    simp [«value/2», Erlang.erlang.«*/2», Erlang.erlang.«+/2», ih]

theorem dl_value (n : Nat) : ∀ f t, 0 ≤ f →
    (dl n f).foldl (fun a d => a * 10 + d) t = t * 10 ^ n + f % 10 ^ n := by
  induction n with
  | zero => intro f t _; simp [dl]
  | succ k ih =>
    intro f t hf
    have hq : 0 ≤ f / 10 := Int.ediv_nonneg hf (by decide)
    simp only [dl, List.foldl_append, List.foldl_cons, List.foldl_nil, ih (f / 10) t hq]
    have hP : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
    have r1 := Int.mul_ediv_add_emod f 10
    have r2 := Int.mul_ediv_add_emod (f / 10) (10 ^ k)
    have b0 := Int.emod_nonneg (f / 10) (show (10 : Int) ^ k ≠ 0 by omega)
    have b1 := Int.emod_lt_of_pos (f / 10) hP
    have c0 := Int.emod_nonneg f (show (10 : Int) ≠ 0 by decide)
    have c1 := Int.emod_lt_of_pos f (show (0 : Int) < 10 by decide)
    rw [Int.pow_succ]
    generalize (f / 10) % 10 ^ k = b at *
    generalize f % 10 = r at *
    generalize (f / 10) / 10 ^ k = a at *
    generalize f / 10 = q at *
    generalize (10 : Int) ^ k = P at *
    have hf' : f = (10 * b + r) + P * 10 * a := by
      rw [← r1, ← r2]; rw [Int.mul_add, Int.mul_comm P 10, Int.mul_assoc]; omega
    have lo : 0 ≤ 10 * b + r := by omega
    have hi : 10 * b + r < P * 10 := by
      have : b + 1 ≤ P := by omega
      have : 10 * (b + 1) ≤ 10 * P := Int.mul_le_mul_of_nonneg_left this (by decide)
      rw [Int.mul_comm P 10]; omega
    rw [hf', Int.add_mul_emod_self_left, Int.emod_eq_of_lt lo hi, Int.add_mul, Int.mul_assoc]
    omega

theorem spelled_holds (f n : Int) (hf : 0 ≤ f) (hn : 0 ≤ n) (lt : f < 10 ^ n.toNat) :
    «fraction_digits_spelled:ensures/2» (.integer f) (.integer n) = .ok Term.true := by
  have hp := place_eval n.toNat f [] hf
  rw [show ((n.toNat : Nat) : Int) = n by omega] at hp
  simp only [List.append_nil, Term.list_nil] at hp
  have hv := value_eval (dl n.toNat f) 0
  rw [dl_value n.toNat f 0 hf, Int.emod_eq_of_lt hf lt] at hv
  have hl := length_eval (dl n.toNat f)
  rw [dl_length] at hl
  simp [«fraction_digits_spelled:ensures/2», «fraction_digits/2», hp, «spelled?/3», hl,
    all_digits_eval _ (dl_digits n.toNat f), hv, show ((n.toNat : Nat) : Int) = n by omega,
    Erlang.erlang.«==/2_self», Lynx.Except.andAlso]

end Elixir.Localize.Inflection.TurkishNumbersLawsTest
