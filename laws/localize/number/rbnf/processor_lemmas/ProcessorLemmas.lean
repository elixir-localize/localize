module

public import Elixir.Localize.Number.Rbnf.ProcessorLawsTest

@[expose] public section

/-!
Lemmas for the group "decimal arithmetic" of
`Localize.Number.Rbnf.ProcessorLawsTest`: `Integer.pow/2` and the law's
`ten_to/1` are both ten to the power, and division of non-negative integers
is Euclidean, so the quotient a half up is bounded by its remainder.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.Number.Rbnf.Processor

namespace Elixir.Localize.Number.Rbnf.ProcessorLawsTest

/-- The map `Decimal.new/3` builds. -/
def dec (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s), (.atom "coef", .integer c),
    (.atom "exp", .integer e)]

theorem new3_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) = .ok (dec s c e) := by
  have hge : (compare c 0).isGE = true := by
    by_cases lt : 0 < c
    · rw [Int.compare_eq_gt.mpr lt]; rfl
    · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», dec, Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge, Term.isMember]

theorem sq_pow (b : Int) (n : Nat) : (b * b) ^ n = b ^ (2 * n) := by
  induction n with
  | zero => simp
  | succ n ih => rw [Int.pow_succ, ih, show 2 * (n + 1) = 2 * n + 1 + 1 by omega, Int.pow_succ, Int.pow_succ, Int.mul_assoc]

theorem integer_pow_eval (e : Nat) : ∀ b a : Int,
    Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer e) =
      .ok (.integer (if e = 0 then 1 else a * b ^ e)) := by
  induction e using Nat.strongRecOn with
  | _ e ih =>
    intro b a
    rw [Elixir.Kernel.«integer_pow/3».eq_def]
    rcases Nat.lt_or_ge e 2 with small | big
    · rcases (by omega : e = 0 ∨ e = 1) with rfl | rfl
      · simp
      · simp only [Erlang.erlang.«*/2», Int.pow_one, Int.mul_comm]; simp
    · generalize hn : (e : Int) = n
      split
      · rename_i heq; simp at heq; omega
      · rename_i heq; simp at heq; omega
      · have ih2 := ih (e / 2) (by omega)
        have hhalf : (e : Int) >>> 1 = ((e / 2 : Nat) : Int) := by
          rw [Int.shiftRight_eq_div_pow]; omega
        subst hn
        have band_eval : Erlang.erlang.«band/2» (.integer (e : Int)) (.integer 1) = .ok (.integer ((e % 2 : Nat) : Int)) := by
          simp [Erlang.erlang.«band/2», Nat.and_one_is_mod]
        have bsr_eval : Erlang.erlang.«bsr/2» (.integer (e : Int)) (.integer 1) = .ok (.integer ((e / 2 : Nat) : Int)) := by
          simp only [Erlang.erlang.«bsr/2»]; rw [hhalf]
        have ih3 : ∀ b a : Int, Elixir.Kernel.«integer_pow/3» (.integer b) (.integer a) (.integer ((e : Int) / 2)) =
            .ok (.integer (a * b ^ (e / 2))) := by
          intro b a
          have := ih2 b a
          have nz : ¬ e / 2 = 0 := by omega
          simp only [nz, ↓reduceIte] at this
          simpa using this
        have ne : e ≠ 0 := by omega
        rcases Nat.mod_two_eq_zero_or_one e with ev | od
        · have hm : (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          congr 2; omega
        · have hm : ¬ (e : Int) % 2 = 0 := by omega
          simp [band_eval, bsr_eval, Erlang.erlang.«==/2», hm, ih3, ne, sq_pow]
          rw [Int.mul_assoc, ← Int.pow_succ', show 2 * (e / 2) + 1 = e by omega]

/-- `Integer.pow/2` raises any integer to a non-negative power. -/
theorem integer_pow_any (b : Int) (k : Nat) :
    Elixir.Integer.«pow/2» (.integer b) (.integer k) = .ok (.integer (b ^ k)) := by
  have hpow := integer_pow_eval k b 1
  by_cases nz : k = 0
  · subst nz
    simp at hpow
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», hpow]
  · simp only [nz, ↓reduceIte, Int.one_mul] at hpow
    have hge : compare (k : Int) 0 = .gt := Int.compare_eq_gt.mpr (by omega)
    simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hpow]

theorem compare_gt_of_pos {a : Int} (h : 0 < a) : compare a 0 = Ordering.gt :=
  Int.compare_eq_gt.mpr h

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [show ((0 : Nat) : Int) = 0 from rfl, «ten_to/1».eq_1]; rfl
  | succ k ih =>
    have hgt := compare_gt_of_pos (a := (k : Int) + 1) (by omega)
    rw [«ten_to/1».eq_2 _ (by simp; omega)]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem whole_holds (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «decimal_whole_truncates:ensures/3» (.integer s) (.integer c) (.integer e) = .ok Term.true := by
  simp only [«decimal_whole_truncates:ensures/3», new3_eval s c e hs hc, bind, Except.bind]
  by_cases he : 0 ≤ e
  · have hp := integer_pow_any 10 e.toNat
    have ht := ten_to_power e.toNat
    rw [show ((e.toNat : Nat) : Int) = e by omega] at hp ht
    simp [«decimal_whole/1», «truncated?/4», dec, Term.getMapKeys, Erlang.erlang.«>=/2», isGE_decide, he, hp, ht,
      Erlang.erlang.«*/2», Lynx.Except.guard]
  · have hp := integer_pow_any 10 (-e).toNat
    have ht := ten_to_power (-e).toNat
    rw [show (((-e).toNat : Nat) : Int) = -e by omega] at hp ht
    have nz : ¬ (10 : Int) ^ (-e).toNat = 0 := by have : (0 : Int) < 10 ^ (-e).toNat := Int.pow_pos (by decide); omega
    simp [«decimal_whole/1», «truncated?/4», dec, Term.getMapKeys, Erlang.erlang.«>=/2», isGE_decide, he, hp, ht,
      Erlang.erlang.«*/2», Erlang.erlang.«-/1», Erlang.erlang.«div/2», nz, Lynx.Except.guard]

theorem multiple_holds (s c e d : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) (hd : 0 < d) :
    «decimal_multiple_nearest:ensures/4» (.integer s) (.integer c) (.integer e) (.integer d) = .ok Term.true := by
  simp only [«decimal_multiple_nearest:ensures/4», new3_eval s c e hs hc, bind, Except.bind]
  by_cases he : 0 ≤ e
  · have hp := integer_pow_any 10 e.toNat
    have ht := ten_to_power e.toNat
    rw [show ((e.toNat : Nat) : Int) = e by omega] at hp ht
    simp [«decimal_multiple/2», «nearest?/3», dec, Term.getMapKeys, Erlang.erlang.«>=/2», isGE_decide, he, hp, ht,
      Erlang.erlang.«*/2», Lynx.Except.guard]
  · have hp := integer_pow_any 10 (-e).toNat
    have ht := ten_to_power (-e).toNat
    rw [show (((-e).toNat : Nat) : Int) = -e by omega] at hp ht
    have hS : (0 : Int) < 10 ^ (-e).toNat := Int.pow_pos (by decide)
    have nz : ¬ 2 * (10 : Int) ^ (-e).toNat = 0 := by omega
    have hcd : 0 ≤ c * d := Int.mul_nonneg hc (Int.le_of_lt hd)
    have hn : 0 ≤ 2 * c * d + 10 ^ (-e).toNat := by rw [Int.mul_assoc]; omega
    simp [«decimal_multiple/2», «nearest?/3», dec, Term.getMapKeys, Erlang.erlang.«>=/2», isGE_decide, he, hp, ht,
      Erlang.erlang.«*/2», Erlang.erlang.«-/1», Erlang.erlang.«div/2», Erlang.erlang.«+/2», nz, Lynx.Except.guard,
      Lynx.Except.andAlso, Erlang.erlang.«=</2», Erlang.erlang.«</2», isLE_decide, Int.tdiv_eq_ediv_of_nonneg hn]
    have r1 := Int.emod_nonneg (2 * c * d + 10 ^ (-e).toNat) (show 2 * (10 : Int) ^ (-e).toNat ≠ 0 by omega)
    have r2 := Int.emod_lt_of_pos (2 * c * d + 10 ^ (-e).toNat) (show 0 < 2 * (10 : Int) ^ (-e).toNat by omega)
    have r3 := Int.mul_ediv_add_emod (2 * c * d + 10 ^ (-e).toNat) (2 * 10 ^ (-e).toNat)
    have q0 := Int.ediv_nonneg hn (show 0 ≤ 2 * (10 : Int) ^ (-e).toNat by omega)
    rw [Int.mul_assoc 2 c d] at r1 r2 r3 q0 ⊢
    generalize (2 * (c * d) + 10 ^ (-e).toNat) / (2 * 10 ^ (-e).toNat) = q at *
    generalize (2 * (c * d) + 10 ^ (-e).toNat) % (2 * 10 ^ (-e).toNat) = r at *
    generalize (10 : Int) ^ (-e).toNat = S at *
    rw [Int.mul_assoc 2 S q] at r3
    have l1 : 2 * q * S ≤ 2 * (c * d) + S := by rw [Int.mul_assoc, Int.mul_comm q S]; omega
    have l2 : 2 * (c * d) + S < 2 * (q + 1) * S := by
      rw [Int.mul_assoc, Int.add_mul, Int.one_mul, Int.mul_comm q S]; omega
    simp [q0, l1, Int.compare_eq_lt.mpr l2]

end Elixir.Localize.Number.Rbnf.ProcessorLawsTest
