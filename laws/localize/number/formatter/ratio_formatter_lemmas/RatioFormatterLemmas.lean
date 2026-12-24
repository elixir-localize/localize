module

public import Elixir.Localize.Number.Formatter.RatioLawsTest

@[expose] public section

/-!
Lemmas for the group "ratio" of `Localize.Number.Formatter.RatioLawsTest`:
`decimal_parts/1` is Euclidean division of the coefficient by ten to the
number of fraction digits, and `ratio_whole/3` is evaluated for a ratio of
0⁄n, of n⁄n and of anything between.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.Number.Formatter.Ratio

namespace Elixir.Localize.Number.Formatter.RatioLawsTest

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


theorem keys_eval (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "exp", .atom "sign"] (dec s c e) =
      [.atom "Elixir.Decimal", .integer c, .integer e, .integer s] := by
  simp [dec, Term.getMapKeys]

theorem parts_holds (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) (he : e < 0) :
    «decimal_parts_split:ensures/3» (.integer s) (.integer c) (.integer e) = .ok Term.true := by
  have hp := integer_pow_any 10 (-e).toNat
  have ht := ten_to_power (-e).toNat
  rw [show (((-e).toNat : Nat) : Int) = -e by omega] at hp ht
  have hS : (0 : Int) < 10 ^ (-e).toNat := Int.pow_pos (by decide)
  have nz : ¬ (10 : Int) ^ (-e).toNat = 0 := by omega
  have r0 := Int.emod_nonneg c nz
  have r1 := Int.emod_lt_of_pos c hS
  have r2 := Int.mul_ediv_add_emod c (10 ^ (-e).toNat)
  have q0 := Int.ediv_nonneg hc (Int.le_of_lt hS)
  have hnew := new3_eval s (c % 10 ^ (-e).toNat) e hs r0
  simp only [«decimal_parts_split:ensures/3», new3_eval s c e hs hc, bind, Except.bind]
  simp [«decimal_parts/1», keys_eval, hp, Erlang.erlang.«-/1», Erlang.erlang.«div/2»,
    Erlang.erlang.«rem/2», nz, Int.tdiv_eq_ediv_of_nonneg hc, Int.tmod_eq_emod_of_nonneg hc,
    Erlang.erlang.«*/2», hnew]
  generalize c / 10 ^ (-e).toNat = q at *
  generalize c % 10 ^ (-e).toNat = r at *
  generalize (10 : Int) ^ (-e).toNat = S at *
  have key : s * q * S + s * r = s * c := by rw [← r2, Int.mul_add, Int.mul_comm S q, Int.mul_assoc]
  have sq : 0 ≤ s * (s * q) := by rcases hs with rfl | rfl <;> omega
  simp [«split?/4», keys_eval, Erlang.erlang.«==/2_self», Erlang.erlang.«-/1», ht, Lynx.Except.andAlso,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», Erlang.erlang.«*/2», Erlang.erlang.«+/2», isGE_decide,
    Int.compare_eq_lt.mpr r1, r0, sq, key,
    Lynx.Except.guard]

theorem whole_simp_ok (i d : Int) (b : String) (hb : b = "true" ∨ b = "false") (n : Int) (hn : n = 0 ∨ n = d)
    (h : ¬ (i = 0 ∧ b = "true" ∧ n = 0)) (w : Int) (hw : w * d = i * d + (if b = "true" then -n else n)) :
    «whole?/5» (.tuple #[.atom "whole", .integer w]) (.integer i) (.atom b) (.integer n) (.integer d) =
      .ok Term.true := by
  rcases hb with rfl | rfl <;> rcases hn with rfl | rfl <;>
    simp_all [«whole?/5», «signed/2», Erlang.erlang.«is_integer/1», Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«==/2_self», Erlang.erlang.«==/2», Erlang.erlang.«+/2», Erlang.erlang.«*/2»,
      Erlang.erlang.«-/1», Erlang.erlang.«not/1», Lynx.Except.guard]
  all_goals (repeat' split) <;> simp_all [Except.tryWith]

theorem keys3_eval (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "sign"] (dec s c e) =
      [.atom "Elixir.Decimal", .integer c, .integer s] := by
  simp [dec, Term.getMapKeys]

theorem rw_zero (i d : Int) (b : String) (h : ¬ (i = 0 ∧ b = "true")) :
    «ratio_whole/3» (.integer i) (.atom b) (.tuple #[.integer 0, .integer d]) =
      .ok (.tuple #[.atom "whole", .integer i]) := by
  unfold «ratio_whole/3»
  split <;> simp_all

theorem rw_full (i d : Int) (b : String) (hb : b = "true" ∨ b = "false") (hd : d ≠ 0) :
    «ratio_whole/3» (.integer i) (.atom b) (.tuple #[.integer d, .integer d]) =
      .ok (.tuple #[.atom "whole", .integer (if b = "true" then i - 1 else i + 1)]) := by
  unfold «ratio_whole/3»
  rcases hb with rfl | rfl <;> split <;> simp_all [Erlang.erlang.«=:=/2_self», Lynx.Except.guard, Erlang.erlang.«-/2»,
    Erlang.erlang.«+/2»]

theorem rw_frac (i n d : Int) (b : String) (hb : b = "true" ∨ b = "false") (h0 : n ≠ 0) (hd : n ≠ d) :
    «ratio_whole/3» (.integer i) (.atom b) (.tuple #[.integer n, .integer d]) = .ok (.atom "fraction") := by
  unfold «ratio_whole/3»
  have hd' : ¬ d = n := fun e => hd e.symm
  rcases hb with rfl | rfl <;> split <;> simp_all [Erlang.erlang.«=:=/2», Lynx.Except.guard]

theorem ratio_holds (i n d : Int) (b : String) (hb : b = "true" ∨ b = "false") (hd : 0 < d) (hn0 : 0 ≤ n)
    (hnd : n ≤ d) :
    «ratio_whole_value:ensures/4» (.integer i) (.atom b) (.integer n) (.integer d) = .ok Term.true := by
  by_cases z : i = 0 ∧ b = "true" ∧ n = 0
  · obtain ⟨rfl, rfl, rfl⟩ := z
    have hnew := new3_eval (-1) 0 0 (by omega) (by omega)
    simp [«ratio_whole_value:ensures/4», «ratio_whole/3», hnew, «whole?/5», keys3_eval]
  · by_cases n0 : n = 0
    · subst n0
      have h : ¬ (i = 0 ∧ b = "true") := fun ⟨a, c⟩ => z ⟨a, c, rfl⟩
      simp only [«ratio_whole_value:ensures/4», rw_zero i d b h, bind, Except.bind]
      exact whole_simp_ok i d b hb 0 (Or.inl rfl) z i (by rcases hb with rfl | rfl <;> simp)
    · by_cases nd : n = d
      · subst nd
        simp only [«ratio_whole_value:ensures/4», rw_full i n b hb n0, bind, Except.bind]
        exact whole_simp_ok i n b hb n (Or.inr rfl) z _
          (by rcases hb with rfl | rfl <;> simp [Int.sub_mul, Int.add_mul] <;> omega)
      · simp only [«ratio_whole_value:ensures/4», rw_frac i n d b hb n0 nd, bind, Except.bind]
        have lt : n < d := by omega
        have gt : compare n 0 = .gt := Int.compare_eq_gt.mpr (by omega)
        simp [«whole?/5», Erlang.erlang.«>/2», Erlang.erlang.«</2», Int.compare_eq_lt.mpr lt, gt,
          Lynx.Except.andAlso]

end Elixir.Localize.Number.Formatter.RatioLawsTest
