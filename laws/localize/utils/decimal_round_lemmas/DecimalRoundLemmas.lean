module

public import Elixir.Localize.Utils.DecimalLawsTest

@[expose] public section

/-!
Lemmas for the group "round" of `Localize.Utils.DecimalLawsTest`.
`round/3` keeps a whole scaled value exactly (`round_whole`), and otherwise
returns the floor of the scaled value plus one exactly when `increment/5`
says so (`round_frac`). `inc_away` and `inc_away_zero` show that choice is
the law's `away?/5`, and `chosen_cond` that the result is then the floor or
the ceiling as `chosen?/5` requires. The `Kernel.integer_pow/3` lemmas are
the ones in `power_lemmas`, which a group of another test module cannot import.
`round_at_places` reads either result as a non-negative coefficient at
exponent `-p`, and `reduce_within` shows `reduce/1` then leaves a
coefficient with no trailing zero, or zero at exponent 0, within `p` places.
-/

open Lynx
open Elixir.Localize.Utils.Decimal

namespace Elixir.Localize.Utils.DecimalLawsTest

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

theorem keys_eval (s c e : Int) :
    Term.getMapKeys [.atom "__struct__", .atom "coef", .atom "exp", .atom "sign"] (dec s c e) =
      [.atom "Elixir.Decimal", .integer c, .integer e, .integer s] := by
  simp [dec, Term.getMapKeys]

/-- `increment/5` as a Bool: whether the code adds one to the truncated coefficient. -/
def incB (mode : String) (positive : Bool) (q t d : Int) : Bool :=
  if t = 0 then false
  else if mode = "down" then false
  else if mode = "up" then true
  else if mode = "ceiling" then positive
  else if mode = "floor" then !positive
  else if mode = "half_up" then decide (d ≤ t)
  else if mode = "half_down" then decide (d < t)
  else decide (d < t) || (decide (t = d) && decide (q.tmod 2 = 1))

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem gt_decide (a b : Int) : (compare a b = .gt) = (b < a) := by
  by_cases h : b < a
  · simp [Int.compare_eq_gt.mpr h, h]
  · simp [h]; intro hc; exact h (Int.compare_eq_gt.mp hc)

set_option linter.unusedSimpArgs false in
theorem increment_eval (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (s : Int) (hs : s = 1 ∨ s = -1) (q t d : Int) :
    «increment/5» (.atom mode) (.integer s) (.integer q) (.integer t) (.integer d) =
      .ok (.integer (if incB mode (s = 1) q t d then 1 else 0)) := by
  by_cases ht : t = 0
  · subst ht
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [«increment/5», incB]
  · rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;>
      simp [«increment/5», incB, ht, Erlang.erlang.«>=/2», Erlang.erlang.«>/2», Erlang.erlang.«==/2»,
        Erlang.erlang.«rem/2», Lynx.Except.andAlso, isGE_decide, gt_decide] <;>
      by_cases h1 : d ≤ t <;> by_cases h2 : d < t <;> by_cases h3 : t = d <;> by_cases h4 : q.tmod 2 = 1 <;>
      simp [h1, h2, h3, h4, Lynx.Except.tryWith]

/-- `digit_count/2` adds to its count one less than the digits of `c`, so `c` is below ten to that many digits. -/
theorem digit_count_eval (c : Nat) : ∀ n : Int, ∃ m : Nat,
    «digit_count/2» (.integer c) (.integer n) = .ok (.integer (n + m)) ∧ (c : Int) < 10 ^ (m + 1) := by
  induction c using Nat.strongRecOn with
  | _ c ih =>
    intro n
    rw [«digit_count/2».eq_def]
    by_cases small : c < 10
    · have hlt : compare (c : Int) 10 = .lt := Int.compare_eq_lt.mpr (by omega)
      exact ⟨0, by simp [Erlang.erlang.«</2», hlt], by simp; omega⟩
    · have hnlt : ¬ compare (c : Int) 10 = .lt := fun h => small (by have := Int.compare_eq_lt.mp h; omega)
      obtain ⟨m, hm, hb⟩ := ih (c / 10) (by omega) (n + 1)
      have hdiv : Int.tdiv (c : Int) 10 = (c : Int) / 10 := Int.tdiv_eq_ediv_of_nonneg (by omega)
      push_cast at hm
      refine ⟨m + 1, ?_, ?_⟩
      · simp [Erlang.erlang.«</2», hnlt, Erlang.erlang.«div/2», hdiv, hm]
        omega
      · rw [Int.pow_succ]; push_cast at hb; omega

theorem sq_pow (b : Int) (n : Nat) : (b * b) ^ n = b ^ (2 * n) := by
  induction n with
  | zero => simp
  | succ n ih => rw [Int.pow_succ, ih, show 2 * (n + 1) = 2 * n + 1 + 1 by omega, Int.pow_succ, Int.pow_succ, Int.mul_assoc]

/-- `Kernel.integer_pow/3` multiplies the accumulator by the base raised to the exponent, squaring the base and halving the exponent at each step. -/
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

theorem pow_ten (k : Nat) :
    Elixir.Integer.«pow/2» (.integer 10) (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  have hpow := integer_pow_eval k 10 1
  have hk : (if k = 0 then (1 : Int) else 1 * 10 ^ k) = 10 ^ k := by split <;> simp_all
  rw [hk] at hpow
  have hnlt : ¬ compare (k : Int) 0 = .lt := fun h => by have := Int.compare_eq_lt.mp h; omega
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Integer.«pow/2», Elixir.Kernel.«**/2», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>=/2», Erlang.erlang.«</2», hge, hnlt, hpow]


def boolAtom (b : Bool) : Term := if b then .atom "true" else .atom "false"

/-- The law's `away?/5` as a Bool. -/
def awayB (mode : String) (positive : Bool) (f d D : Int) : Bool :=
  if mode = "down" then false
  else if mode = "up" then decide (0 < d)
  else if mode = "ceiling" then positive && decide (0 < d)
  else if mode = "floor" then !positive && decide (0 < d)
  else if mode = "half_up" then decide (D ≤ 2 * d)
  else if mode = "half_down" then decide (D < 2 * d)
  else decide (D < 2 * d) || (decide (2 * d = D) && decide (f.tmod 2 = 1))

set_option linter.unusedSimpArgs false in
theorem away_eval (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (positive : Bool) (f d D : Int) :
    «away?/5» (.atom mode) (boolAtom positive) (.integer f) (.integer d) (.integer D) =
      .ok (boolAtom (awayB mode positive f d D)) := by
  rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> cases positive <;>
    simp [«away?/5», awayB, boolAtom, Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2»,
      Erlang.erlang.«*/2», Erlang.erlang.«rem/2», Erlang.erlang.«not/1», Lynx.Except.andAlso, Lynx.Except.orElse,
      isGE_decide, gt_decide] <;>
    by_cases h1 : D ≤ 2 * d <;> by_cases h2 : D < 2 * d <;> by_cases h3 : 2 * d = D <;>
      by_cases h4 : f.tmod 2 = 1 <;> by_cases h5 : 0 < d <;> simp [h1, h2, h3, h4, h5]

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem lt_decide (a b : Int) : (compare a b = .lt) = (a < b) := by
  by_cases h : a < b
  · simp [Int.compare_eq_lt.mpr h, h]
  · simp [h]; intro hc; exact h (Int.compare_eq_lt.mp hc)

set_option linter.unusedSimpArgs false in
theorem chosen_true (r c : Int) (k : Nat) (hk : 0 < k) (positive : Bool) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (h : (r * 10 ^ k ≤ c ∧ c < r * 10 ^ k + 10 ^ k ∧ awayB mode positive r (c - r * 10 ^ k) (10 ^ k) = false) ∨
      (1 ≤ r ∧ (r - 1) * 10 ^ k < c ∧ c < r * 10 ^ k ∧
        awayB mode positive (r - 1) (c - (r - 1) * 10 ^ k) (10 ^ k) = true)) :
    «chosen?/5» (.integer r) (.integer c) (.integer (-(k : Int))) (boolAtom positive) (.atom mode) =
      .ok (.atom "true") := by
  have hge : (compare (-(k : Int)) 0).isGE = false := by rw [isGE_decide]; simp; omega
  have aw := away_eval mode hm positive
  have bf : boolAtom false = .atom "false" := rfl
  have bt : boolAtom true = .atom "true" := rfl
  rw [«chosen?/5»]
  rcases h with ⟨h1, h2, h3⟩ | ⟨h1, h2, h3, h4⟩
  · simp [Erlang.erlang.«>=/2», hge, Erlang.erlang.«-/1», Erlang.erlang.«*/2», Erlang.erlang.«-/2»,
      Erlang.erlang.«+/2», Erlang.erlang.«=</2», Erlang.erlang.«</2», ten_to_power, aw, h3, bf,
      isLE_decide, lt_decide, h1, h2, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«not/1»]
  · have n1 : ¬ r * 10 ^ k ≤ c := by omega
    simp [Erlang.erlang.«>=/2», hge, Erlang.erlang.«-/1», Erlang.erlang.«*/2», Erlang.erlang.«-/2»,
      Erlang.erlang.«+/2», Erlang.erlang.«=</2», Erlang.erlang.«</2», ten_to_power, aw, h4, bt,
      isLE_decide, isGE_decide, lt_decide, h1, h2, h3, n1, Lynx.Except.andAlso, Lynx.Except.orElse]

/-- With the remainder below the divisor, the code's increment is the law's choice. -/
theorem inc_away (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (positive : Bool) (q rr D : Int) (hr : 0 ≤ rr) (hrD : rr < D) :
    incB mode positive q (2 * rr) D = awayB mode positive q rr D := by
  by_cases h0 : rr = 0
  · subst h0
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [incB, awayB] <;> omega
  · have h2 : ¬ 2 * rr = 0 := by omega
    have hp : 0 < rr := by omega
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [incB, awayB, h2, hp] <;> omega

/-- When every digit is discarded the code compares `2c` with `4c + 1`, which agrees with the law's comparison with the scale. -/
theorem inc_away_zero (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (positive : Bool) (c D : Int) (hc : 0 ≤ c) (hcD : 2 * c < D) :
    incB mode positive 0 (2 * c) (4 * c + 1) = awayB mode positive 0 c D := by
  by_cases h0 : c = 0
  · subst h0
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [incB, awayB] <;> omega
  · have h2 : ¬ 2 * c = 0 := by omega
    have hp : 0 < c := by omega
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [incB, awayB, h2, hp] <;> omega

/-- A value that is whole at the kept place is scaled exactly. -/
theorem round_whole (s c e p : Int) (mode : String) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c)
    (hp : e + p ≤ 6178) (hl : 0 ≤ e + p) :
    «round/3» (dec s c e) (.integer p) (.atom mode) = .ok (dec s (c * 10 ^ (e + p).toNat) (-p)) := by
  have hgt : ¬ compare (e + p) 6178 = .gt := by rw [gt_decide]; omega
  have hge : (compare e (-p)).isGE = true := by rw [isGE_decide]; simp; omega
  have hpow := pow_ten (e + p).toNat
  have hcast : (((e + p).toNat : Nat) : Int) = e + p := by omega
  rw [hcast] at hpow
  have hnew := new3_eval s (c * 10 ^ (e + p).toNat) (-p) hs (Int.mul_nonneg hc (Int.pow_nonneg (by decide)))
  simp only [dec] at hnew
  rw [«round/3».eq_def]
  simp [dec, Term.getMapKeys, Term.isMember, Term.mapLookup, Erlang.erlang.«map_get/2», Erlang.erlang.«>/2»,
    Erlang.erlang.«>=/2», Erlang.erlang.«-/1», hgt, hge, hpow, hnew]
  done

theorem away_pos (mode : String) (positive : Bool) (f d D : Int) (hD : 0 < D) (hd : 0 ≤ d)
    (h : awayB mode positive f d D = true) : 0 < d := by
  unfold awayB at h
  repeat' split at h
  all_goals simp at h
  all_goals omega

/-- The floor plus the mode's step is the floor or the ceiling, as `chosen?/5` requires. -/
theorem chosen_cond (mode : String) (positive : Bool) (c D q rr : Int) (hD : 0 < D) (hq : 0 ≤ q)
    (hr : 0 ≤ rr) (hrD : rr < D) (hc : c = q * D + rr) :
    let r := q + if awayB mode positive q rr D then 1 else 0
    (r * D ≤ c ∧ c < r * D + D ∧ awayB mode positive r (c - r * D) D = false) ∨
      (1 ≤ r ∧ (r - 1) * D < c ∧ c < r * D ∧ awayB mode positive (r - 1) (c - (r - 1) * D) D = true) := by
  intro r
  by_cases ha : awayB mode positive q rr D = true
  · have hpos := away_pos mode positive q rr D hD hr ha
    have hr1 : r = q + 1 := by simp [r, ha]
    right
    refine ⟨by omega, by rw [hr1, Int.add_sub_cancel, hc]; omega, by rw [hr1, Int.add_mul, hc]; omega, ?_⟩
    rw [hr1, Int.add_sub_cancel, hc, show q * D + rr - q * D = rr by omega]
    exact ha
  · have hr0 : r = q := by simp [r, ha]
    left
    refine ⟨by rw [hr0, hc]; omega, by rw [hr0, hc]; omega, ?_⟩
    rw [hr0, hc, show q * D + rr - q * D = rr by omega]
    simpa using ha

/-- The struct `Decimal.new/1` builds from an integer: the fields of `dec`, with the keys in
another order. -/
def dec0 (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "exp", .integer e), (.atom "sign", .integer s),
    (.atom "coef", .integer c)]

set_option linter.unusedSimpArgs false in
/-- Otherwise `round/3` returns the floor plus the mode's step, in both of its branches, whether
the struct was built by `Decimal.new/3` or by `Decimal.new/1`. -/
theorem round_frac (s : Int) (n : Nat) (e p : Int) (mode : String) (t : Term)
    (hform : t = dec s n e ∨ t = dec0 s n e)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hl : e + p < 0) :
    «round/3» t (.integer p) (.atom mode) =
      .ok (dec s ((n : Int) / 10 ^ (-(e + p)).toNat +
        if awayB mode (decide (s = 1)) ((n : Int) / 10 ^ (-(e + p)).toNat) ((n : Int) % 10 ^ (-(e + p)).toNat)
            (10 ^ (-(e + p)).toNat) then 1 else 0) (-p)) := by
  generalize hk : (-(e + p)).toNat = k
  have hkp : -p - e = (k : Int) := by omega
  have hk0 : 0 < k := by omega
  have hD : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
  have hgt : ¬ compare (e + p) 6178 = .gt := by rw [gt_decide]; omega
  have hge : (compare e (-p)).isGE = false := by rw [isGE_decide]; simp; omega
  obtain ⟨m, hdc, hb⟩ := digit_count_eval n 1
  have q_nonneg : 0 ≤ (n : Int) / 10 ^ k := Int.ediv_nonneg (by omega) (by omega)
  have r_nonneg : 0 ≤ (n : Int) % 10 ^ k := Int.emod_nonneg _ (by omega)
  have r_lt : (n : Int) % 10 ^ k < 10 ^ k := Int.emod_lt_of_pos _ hD
  rcases hform with rfl | rfl
  all_goals
    rw [«round/3».eq_def]
    by_cases big : (1 + m : Int) < k
    · have hcmp : compare (k : Int) (1 + m) = .gt := Int.compare_eq_gt.mpr big
      have mono : (10 : Int) ^ (m + 1) * 10 ≤ 10 ^ k := by
        rw [← Int.pow_succ]
        exact_mod_cast Nat.pow_le_pow_right (by decide) (by omega)
      have small : 2 * (n : Int) < 10 ^ k := by omega
      have hq : (n : Int) / 10 ^ k = 0 := Int.ediv_eq_zero_of_lt (by omega) (by omega)
      have hr : (n : Int) % 10 ^ k = n := Int.emod_eq_of_lt (by omega) (by omega)
      have hinc := increment_eval mode hm s hs 0 (2 * n) (4 * n + 1)
      rw [inc_away_zero mode hm _ n (10 ^ k) (by omega) small] at hinc
      have hnew := new3_eval s (if awayB mode (decide (s = 1)) 0 (n : Int) (10 ^ k) then 1 else 0) (-p) hs
        (by split <;> omega)
      simp only [dec] at hnew
      simp [dec, dec0, Term.getMapKeys, Term.isMember, Term.mapLookup, Term.compare, Erlang.erlang.«map_get/2»,
        Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«-/1»,
        Erlang.erlang.«*/2», Lynx.Except.tryWith, hgt, hge, hdc, hkp, hcmp, hinc, hnew, hq, hr]
    · have hcmp : ¬ compare (k : Int) (1 + m) = .gt := by rw [gt_decide]; omega
      have hpow := pow_ten k
      have hD0 : ¬ (10 : Int) ^ k = 0 := by omega
      have hdiv : Int.tdiv (n : Int) (10 ^ k) = (n : Int) / 10 ^ k := Int.tdiv_eq_ediv_of_nonneg (by omega)
      have hmod : Int.tmod (n : Int) (10 ^ k) = (n : Int) % 10 ^ k := Int.tmod_eq_emod_of_nonneg (by omega)
      have hinc := increment_eval mode hm s hs ((n : Int) / 10 ^ k) (2 * ((n : Int) % 10 ^ k)) (10 ^ k)
      rw [inc_away mode hm _ _ _ _ r_nonneg r_lt] at hinc
      have hnew := new3_eval s ((n : Int) / 10 ^ k +
        if awayB mode (decide (s = 1)) ((n : Int) / 10 ^ k) ((n : Int) % 10 ^ k) (10 ^ k) then 1 else 0) (-p) hs
        (by split <;> omega)
      simp only [dec] at hnew
      simp [dec, dec0, Term.getMapKeys, Term.isMember, Term.mapLookup, Term.compare, Erlang.erlang.«map_get/2»,
        Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«-/1»,
        Erlang.erlang.«*/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2», Lynx.Except.tryWith, hgt, hge, hdc, hkp,
        hcmp, hpow, hdiv, hmod, hinc, hnew, hD0]

theorem sign_eq (s : Int) (hs : s = 1 ∨ s = -1) :
    Erlang.erlang.«==/2» (.integer s) (.integer 1) = .ok (boolAtom (decide (s = 1))) := by
  rcases hs with rfl | rfl <;> simp [Erlang.erlang.«==/2», boolAtom]

set_option linter.unusedSimpArgs false in
/-- The law's `ensures` for every sign, coefficient, exponent, place count and mode. -/
theorem round_holds (s : Int) (n : Nat) (e p : Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + p ≤ 6178) :
    «round_chooses_neighbour:ensures/5» (.integer s) (.integer n) (.integer e) (.integer p) (.atom mode) =
      .ok (.atom "true") := by
  have hnew := new3_eval s n e hs (by omega)
  have hsg := sign_eq s hs
  by_cases hl : 0 ≤ e + p
  · have hr := round_whole s n e p mode hs (by omega) hp hl
    have hge : (compare (e + p) 0).isGE = true := by rw [isGE_decide]; simp; omega
    have hten := ten_to_power (e + p).toNat
    have hcast : (((e + p).toNat : Nat) : Int) = e + p := by omega
    rw [hcast] at hten
    simp only [dec] at hr hnew
    simp [«round_chooses_neighbour:ensures/5», «rounded?/6», «chosen?/5», hnew, hr, dec, Term.getMapKeys,
      Term.compare, Erlang.erlang.«==/2», Erlang.erlang.«-/1», Erlang.erlang.«+/2», Erlang.erlang.«>=/2»,
      Erlang.erlang.«*/2», Erlang.erlang.«is_integer/1», Lynx.Except.andAlso, hge, hten, hsg]
  · have hr := round_frac s n e p mode (dec s n e) (Or.inl rfl) hm hs (by omega)
    generalize hk : (-(e + p)).toNat = k at hr
    have hep : e + p = -(k : Int) := by omega
    have hD : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
    have cond := chosen_cond mode (decide (s = 1)) n (10 ^ k) ((n : Int) / 10 ^ k) ((n : Int) % 10 ^ k) hD
      (Int.ediv_nonneg (by omega) (by omega)) (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ hD)
      (by rw [Int.emod_def, Int.mul_comm (10 ^ k)]; omega)
    have hch := chosen_true _ n k (by omega) (decide (s = 1)) mode hm cond
    simp only [boolAtom, decide_eq_true_eq] at hch
    simp only [dec] at hr hnew
    simp [«round_chooses_neighbour:ensures/5», «rounded?/6», hnew, hr, dec, Term.getMapKeys,
      Term.compare, Erlang.erlang.«==/2», Erlang.erlang.«-/1», Erlang.erlang.«+/2», Erlang.erlang.«is_integer/1»,
      Lynx.Except.andAlso, hsg, hep, hch]

/-- A term `mode?/1` accepts is one of the seven mode atoms. -/
theorem mode_of (t : Term) (h : «mode?/1» t = .ok Term.true) : ∃ m, t = .atom m ∧
    (m = "down" ∨ m = "up" ∨ m = "ceiling" ∨ m = "floor" ∨ m = "half_up" ∨ m = "half_down" ∨ m = "half_even") := by
  cases t <;> simp [«mode?/1», Lynx.Except.orElse, Erlang.erlang.«==/2», Term.true] at h
  rename_i a
  refine ⟨a, rfl, ?_⟩
  by_cases h1 : a = "down" <;> by_cases h2 : a = "up" <;> by_cases h3 : a = "ceiling" <;>
    by_cases h4 : a = "floor" <;> by_cases h5 : a = "half_up" <;> by_cases h6 : a = "half_down" <;>
    simp_all

/-- `Decimal.new/1` on an integer. -/
theorem new1_eval (z : Int) :
    Elixir.Decimal.«new/1» (.integer z) = .ok (dec0 (if z < 0 then -1 else 1) z.natAbs 0) := by
  by_cases neg : z < 0
  · have hlt : compare z 0 = .lt := Int.compare_eq_lt.mpr neg
    simp [Elixir.Decimal.«new/1», dec0, Term.getMapKeys, Erlang.erlang.«</2», Erlang.erlang.«abs/1», hlt, neg]
  · have hnlt : ¬ compare z 0 = .lt := fun h => neg (Int.compare_eq_lt.mp h)
    simp [Elixir.Decimal.«new/1», dec0, Term.getMapKeys, Erlang.erlang.«</2», Erlang.erlang.«abs/1», hnlt, neg]

/-- `whole_number/1` multiplies the coefficient out. -/
theorem whole_eval (s r : Int) (k : Nat) :
    Elixir.Localize.Utils.Math.«whole_number/1» (dec s r k) = .ok (.integer (s * r * 10 ^ k)) := by
  have hge : (compare (k : Int) 0).isGE = true := by rw [isGE_decide]; simp
  simp [Elixir.Localize.Utils.Math.«whole_number/1», dec, Term.getMapKeys, Erlang.erlang.«>=/2»,
    hge, pow_ten]

set_option linter.unusedSimpArgs false in
/-- The integer law: `Math.round/3` leaves an integer unchanged at zero or more places, and
otherwise rounds its magnitude to the neighbour `chosen?/5` allows, keeping its sign. -/
theorem integer_round_holds (z p : Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") :
    «integer_round_chooses_neighbour:ensures/3» (.integer z) (.integer p) (.atom mode) = .ok (.atom "true") := by
  by_cases whole : 0 ≤ p
  · have hge : (compare p 0).isGE = true := by rw [isGE_decide]; simp; omega
    rw [«integer_round_chooses_neighbour:ensures/3», Elixir.Localize.Utils.Math.«round/3».eq_def]
    simp [Term.getMapKeys, «integer_rounded?/4», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
      Erlang.erlang.«==/2», Lynx.Except.andAlso, hge]
  · obtain ⟨k, hk⟩ : ∃ k : Nat, p = -(k : Int) := ⟨(-p).toNat, by omega⟩
    subst hk
    have hk0 : 0 < k := by omega
    have hD : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
    have hge : ¬ (compare (-(k : Int)) 0).isGE = true := by rw [isGE_decide]; simp; omega
    have hs : (if z < 0 then (-1 : Int) else 1) = 1 ∨ (if z < 0 then (-1 : Int) else 1) = -1 := by
      split <;> simp
    have hr := round_frac (if z < 0 then -1 else 1) z.natAbs 0 (-(k : Int)) mode
      (dec0 (if z < 0 then -1 else 1) z.natAbs 0) (Or.inr rfl) hm hs (by omega)
    have hkk : (-(0 + -(k : Int))).toNat = k := by omega
    rw [hkk, show -(-(k : Int)) = (k : Int) by omega] at hr
    have cond := chosen_cond mode (decide ((if z < 0 then (-1 : Int) else 1) = 1)) z.natAbs (10 ^ k)
      ((z.natAbs : Int) / 10 ^ k) ((z.natAbs : Int) % 10 ^ k) hD
      (Int.ediv_nonneg (by omega) (by omega)) (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ hD)
      (by rw [Int.emod_def, Int.mul_comm (10 ^ k)]; omega)
    generalize hrr : ((z.natAbs : Int) / 10 ^ k + if awayB mode (decide ((if z < 0 then (-1 : Int) else 1) = 1))
      ((z.natAbs : Int) / 10 ^ k) ((z.natAbs : Int) % 10 ^ k) (10 ^ k) then 1 else 0) = r at hr cond
    have r_nonneg : 0 ≤ r := by
      rw [← hrr]; have := Int.ediv_nonneg (a := (z.natAbs : Int)) (b := 10 ^ k) (by omega) (by omega); split <;> omega
    have hch := chosen_true r z.natAbs k hk0 _ mode hm cond
    have hw := whole_eval (if z < 0 then -1 else 1) r k
    rw [«integer_round_chooses_neighbour:ensures/3», Elixir.Localize.Utils.Math.«round/3».eq_def]
    simp [Term.getMapKeys, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, hge,
      new1_eval, hr, hw]
    have hpos : 0 ≤ r * 10 ^ k := Int.mul_nonneg r_nonneg (by omega)
    have hD0 : (10 : Int) ^ k ≠ 0 := by omega
    have hdiv : Int.tdiv (r * 10 ^ k) (10 ^ k) = r := by
      rw [Int.tdiv_eq_ediv_of_nonneg hpos]; exact Int.mul_ediv_cancel _ hD0
    have hmod : Int.tmod (r * 10 ^ k) (10 ^ k) = 0 := by
      rw [Int.tmod_eq_emod_of_nonneg hpos]; exact Int.mul_emod_left _ _
    have bf : boolAtom false = .atom "false" := rfl
    have bt : boolAtom true = .atom "true" := rfl
    have hneg_abs : ((-(r * 10 ^ k)).natAbs : Int) = r * 10 ^ k := by
      rw [Int.natAbs_neg]; exact Int.natAbs_of_nonneg hpos
    have habs : ((r * 10 ^ k).natAbs : Int) = r * 10 ^ k := Int.natAbs_of_nonneg hpos
    have hgek : ¬ (compare (-(k : Int)) 0).isGE = true := hge
    by_cases neg : z < 0
    · have hzlt : compare z 0 = .lt := Int.compare_eq_lt.mpr neg
      have hzge : ¬ (compare z 0).isGE = true := by rw [isGE_decide]; simp; omega
      have hz : ((z.natAbs : Nat) : Int) = -z := by omega
      have hna : ((-r * 10 ^ k).natAbs : Int) = r * 10 ^ k := by
        rw [Int.neg_mul, Int.natAbs_neg]; exact Int.natAbs_of_nonneg hpos
      have hq2 : r * 10 ^ k / 10 ^ k = r := Int.mul_ediv_cancel _ hD0
      have hsg : -r * 10 ^ k = -(r * 10 ^ k) := Int.neg_mul _ _
      simp [neg, bf] at hch
      simp [«integer_rounded?/4», «sign_of/1», Erlang.erlang.«>=/2», Erlang.erlang.«-/1», Erlang.erlang.«abs/1»,
        Erlang.erlang.«rem/2», Erlang.erlang.«div/2», Erlang.erlang.«*/2», Erlang.erlang.«==/2»,
        Erlang.erlang.«</2», Erlang.erlang.«is_integer/1», Lynx.Except.andAlso, ten_to_power, neg, hgek, hzlt,
        hzge, hneg_abs, hdiv, hmod, hD0, hch, Term.compare, hna, hq2, hsg, habs]
      done
    · have hzge : (compare z 0).isGE = true := by rw [isGE_decide]; simp; omega
      have hznlt : ¬ compare z 0 = .lt := fun h => neg (Int.compare_eq_lt.mp h)
      have hq2 : r * 10 ^ k / 10 ^ k = r := Int.mul_ediv_cancel _ hD0
      simp [neg, bt] at hch
      simp [«integer_rounded?/4», «sign_of/1», Erlang.erlang.«>=/2», Erlang.erlang.«-/1», Erlang.erlang.«abs/1»,
        Erlang.erlang.«rem/2», Erlang.erlang.«div/2», Erlang.erlang.«*/2», Erlang.erlang.«==/2»,
        Erlang.erlang.«</2», Erlang.erlang.«is_integer/1», Lynx.Except.andAlso, ten_to_power, neg, hgek, hznlt,
        hzge, hdiv, hmod, hD0, hch, Term.compare, hq2, habs]

/-- `strip_trailing_zeros/2` moves every trailing zero of a positive coefficient into the exponent. -/
theorem strip_eval (c : Nat) : 0 < c → ∀ e : Int, ∃ r : Int, ∃ j : Nat,
    «strip_trailing_zeros/2» (.integer c) (.integer e) = .ok (.tuple #[.integer r, .integer (e + j)]) ∧
      r * 10 ^ j = c ∧ r % 10 ≠ 0 ∧ 0 < r := by
  induction c using Nat.strongRecOn with
  | _ c ih =>
    intro hc e
    rw [«strip_trailing_zeros/2».eq_def]
    have hmod : Int.tmod (c : Int) 10 = (c : Int) % 10 := Int.tmod_eq_emod_of_nonneg (by omega)
    by_cases z : (c : Int) % 10 = 0
    · obtain ⟨r, j, hs, hr, hz, hp⟩ := ih (c / 10) (by omega) (by omega) (e + 1)
      have hdiv : Int.tdiv (c : Int) 10 = (c : Int) / 10 := Int.tdiv_eq_ediv_of_nonneg (by omega)
      push_cast at hs hr
      refine ⟨r, j + 1, ?_, ?_, hz, hp⟩
      · simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Erlang.erlang.«div/2», hmod, z, hdiv, hs]
        omega
      · rw [Int.pow_succ, ← Int.mul_assoc, hr]; omega
    · refine ⟨c, 0, ?_, by simp, z, by omega⟩
      simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», hmod, z]

/-- `reduce/1` on a positive coefficient leaves one with no trailing zero and the same value. -/
theorem reduce_eval (s : Int) (c : Nat) (e : Int) (hc : 0 < c) : ∃ r : Int, ∃ j : Nat,
    «reduce/1» (dec s c e) = .ok (dec s r (e + j)) ∧ r * 10 ^ j = c ∧ r % 10 ≠ 0 ∧ 0 < r := by
  obtain ⟨r, j, hs, hr, hz, hp⟩ := strip_eval c hc e
  refine ⟨r, j, ?_, hr, hz, hp⟩
  have hne : c ≠ 0 := by omega
  simp [«reduce/1», dec, Term.getMapKeys, Term.isMember, hs, hne, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]

/-- `digit_count/2` on a positive coefficient counts its digits: `10^m ≤ c < 10^(m+1)`. -/
theorem digit_count_low (c : Nat) : 0 < c → ∀ n : Int, ∃ m : Nat,
    «digit_count/2» (.integer c) (.integer n) = .ok (.integer (n + m)) ∧ (10 : Int) ^ m ≤ c ∧
      (c : Int) < 10 ^ (m + 1) := by
  induction c using Nat.strongRecOn with
  | _ c ih =>
    intro hc n
    rw [«digit_count/2».eq_def]
    by_cases small : c < 10
    · have hlt : compare (c : Int) 10 = .lt := Int.compare_eq_lt.mpr (by omega)
      exact ⟨0, by simp [Erlang.erlang.«</2», hlt], by simp; omega, by simp; omega⟩
    · have hnlt : ¬ compare (c : Int) 10 = .lt := fun h => small (by have := Int.compare_eq_lt.mp h; omega)
      obtain ⟨m, hm, hl, hb⟩ := ih (c / 10) (by omega) (by omega) (n + 1)
      have hdiv : Int.tdiv (c : Int) 10 = (c : Int) / 10 := Int.tdiv_eq_ediv_of_nonneg (by omega)
      push_cast at hm hl hb
      refine ⟨m + 1, ?_, ?_, ?_⟩
      · simp [Erlang.erlang.«</2», hnlt, Erlang.erlang.«div/2», hdiv, hm]
        omega
      · rw [Int.pow_succ]; omega
      · rw [Int.pow_succ]; omega

/-- `coefficient_digits/1` is one more than the power of ten a positive coefficient lies between. -/
theorem coefficient_digits_eval (c : Nat) (hc : 0 < c) : ∃ m : Nat,
    «coefficient_digits/1» (.integer c) = .ok (.integer (1 + m)) ∧ (10 : Int) ^ m ≤ c ∧
      (c : Int) < 10 ^ (m + 1) := by
  obtain ⟨m, hm, hl, hb⟩ := digit_count_low c hc 1
  have hge : (compare (c : Int) 0).isGE = true := by rw [isGE_decide]; simp
  exact ⟨m, by simp [«coefficient_digits/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
    Lynx.Except.andAlso, hge, hm], hl, hb⟩

set_option linter.unusedSimpArgs false in
/-- On a positive coefficient `round_significant/3` rounds at the place that keeps `n` digits, then
reduces. -/
theorem significant_step (s : Int) (c : Nat) (e n : Int) (mode : String) (hc : 0 < c) (hn : 1 ≤ n)
    (m : Nat) (hm : «coefficient_digits/1» (.integer c) = .ok (.integer (1 + m))) :
    Elixir.Localize.Utils.Math.«round_significant/3» (dec s c e) (.integer n) (.atom mode) =
      (do
        let rounded ← «round/3» (dec s c e) (.integer (-(e + (1 + m) - n))) (.atom mode)
        «reduce/1» rounded) := by
  have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
  have hne : c ≠ 0 := by omega
  rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
  simp [dec, Term.getMapKeys, Term.isMember, Erlang.erlang.«=</2», Erlang.erlang.«+/2», Erlang.erlang.«-/2»,
    Erlang.erlang.«-/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«is_float/1», Lynx.Except.andAlso, hle, hne, hm]

set_option linter.unusedSimpArgs false in
/-- A zero coefficient is returned as it is, which the law allows. -/
theorem significant_zero (s e n : Int) (mode : String) (hn : 1 ≤ n) (hs : s = 1 ∨ s = -1) :
    «significant_chooses_neighbour:ensures/5» (.integer s) (.integer 0) (.integer e) (.integer n) (.atom mode) =
      .ok (.atom "true") := by
  have hnew := new3_eval s 0 e hs (by omega)
  have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
  have hsg := sign_eq s hs
  have hdc : «coefficient_digits/1» (.integer 0) = .ok (.integer 1) := by
    have hlt : compare (0 : Int) 10 = .lt := by decide
    have hge0 : (compare (0 : Int) 0).isGE = true := by decide
    have h0 : «digit_count/2» (.integer 0) (.integer 1) = .ok (.integer 1) := by
      rw [«digit_count/2».eq_def]; simp [Erlang.erlang.«</2», hlt]
    simp [«coefficient_digits/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, hge0,
      h0]
  have hge : (compare (n - 1) 0).isGE = true := by rw [isGE_decide]; simp; omega
  have hten := ten_to_power (n - 1).toNat
  have hcast : (((n - 1).toNat : Nat) : Int) = n - 1 := by omega
  rw [hcast] at hten
  simp only [dec] at hnew
  have hstep : Elixir.Localize.Utils.Math.«round_significant/3» (dec s 0 e) (.integer n) (.atom mode) =
      .ok (dec s 0 e) := by
    rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
    simp [dec, Term.getMapKeys, Term.isMember, Erlang.erlang.«=</2», Lynx.Except.andAlso, hle]
  simp only [dec] at hstep
  rw [«significant_chooses_neighbour:ensures/5»]
  simp [hnew, hstep, Term.getMapKeys,
    «significant?/6», «width?/2», «chosen?/5», hdc, Term.compare, Erlang.erlang.«==/2», Erlang.erlang.«-/2»,
    Erlang.erlang.«+/2», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«is_integer/1»,
    Lynx.Except.orElse, hsg, hge, hten, show e + (n - 1 - e) = n - 1 by omega]

/-- `reduce_eval` for a coefficient given as a positive integer. -/
theorem reduce_int (s c e : Int) (hc : 0 < c) : ∃ r : Int, ∃ j : Nat,
    «reduce/1» (dec s c e) = .ok (dec s r (e + j)) ∧ r * 10 ^ j = c ∧ r % 10 ≠ 0 ∧ 0 < r := by
  obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hc)
  exact reduce_eval s k e (by omega)

/-- Past the most places `round/3` pads to, a number is left as it is. -/
theorem round_past (s c e p : Int) (mode : Term) (h : 6178 < e + p) :
    «round/3» (dec s c e) (.integer p) mode = .ok (dec s c e) := by
  rw [«round/3».eq_def]
  simp [dec, Term.getMapKeys, Term.isMember, Term.mapLookup, Erlang.erlang.«map_get/2»,
    Erlang.erlang.«>/2», gt_decide, h, pure, Except.pure]

set_option linter.unusedSimpArgs false in
/-- Past the most places `round/3` pads to, the value is kept and only reduced. -/
theorem significant_past (s : Int) (c : Nat) (e n : Int) (mode : String) (hc : 0 < c) (hn : 1 ≤ n)
    (hs : s = 1 ∨ s = -1)
    (m : Nat) (hdc : «coefficient_digits/1» (.integer c) = .ok (.integer (1 + m))) (hl : (10 : Int) ^ m ≤ c)
    (hb : (c : Int) < 10 ^ (m + 1)) (far : 6178 < n - (1 + m)) :
    «significant_chooses_neighbour:ensures/5» (.integer s) (.integer c) (.integer e) (.integer n) (.atom mode) =
      .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  have hsg := sign_eq s hs
  have hstep := significant_step s c e n mode hc hn m hdc
  rw [round_past s c e _ _ (by omega)] at hstep
  generalize hk : (n - 1 - m).toNat = k
  obtain ⟨r, j, hred, hrj, hz, hrp⟩ := reduce_int s c e (by omega)
  have hmod : Int.tmod r 10 = r % 10 := Int.tmod_eq_emod_of_nonneg (by omega)
  have hge : (compare (n - (1 + m)) 0).isGE = true := by rw [isGE_decide]; simp; omega
  have hten_m := ten_to_power m
  have hten_w : «ten_to/1» (.integer (1 + (m : Int))) = .ok (.integer ((10 : Int) ^ (m + 1))) := by
    rw [show (1 + (m : Int)) = ((m + 1 : Nat) : Int) by push_cast; omega]; exact ten_to_power _
  have hten_j := ten_to_power (j + k)
  push_cast at hten_j
  have hten_k := ten_to_power k
  have hne : c ≠ 0 := by omega
  have hr0 : r ≠ 0 := by omega
  have product : r * (10 : Int) ^ (j + k) = c * 10 ^ k := by rw [Int.pow_add, ← Int.mul_assoc, hrj]
  simp only [hred, bind, Except.bind] at hstep
  simp only [dec] at hnew hstep
  rw [«significant_chooses_neighbour:ensures/5»]
  simp [hnew, hstep, Term.getMapKeys, «significant?/6», «width?/2», «chosen?/5», hdc, Term.compare, Erlang.erlang.«==/2»,
    Erlang.erlang.«-/2», Erlang.erlang.«+/2», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
    Erlang.erlang.«</2», Erlang.erlang.«/=/2», Erlang.erlang.«rem/2», Erlang.erlang.«is_integer/1»,
    Lynx.Except.andAlso, Lynx.Except.orElse, hsg, hge, hmod, hz, hne, hr0, isLE_decide, lt_decide, hl, hb,
    hten_m, hten_w, hten_j, hten_k, product, show 1 + (m : Int) - 1 = m by omega,
    show e + (j : Int) + (n - (1 + m) - e) = j + k by omega, show n - (1 + (m : Int)) = k by omega,
    show e + (j : Int) + ((k : Int) - e) = j + k by omega, isGE_decide,
    show (0 : Int) ≤ (j : Int) + k by omega]
  done

set_option linter.unusedSimpArgs false in
/-- When `significant` covers every digit, the value is kept and only reduced. -/
theorem significant_whole (s : Int) (c : Nat) (e n : Int) (mode : String) (hc : 0 < c) (hn : 1 ≤ n)
    (hs : s = 1 ∨ s = -1) (m : Nat) (hn' : n - (1 + (m : Int)) ≤ 6178)
    (hdc : «coefficient_digits/1» (.integer c) = .ok (.integer (1 + m))) (hl : (10 : Int) ^ m ≤ c)
    (hb : (c : Int) < 10 ^ (m + 1)) (hw : (m : Int) + 1 ≤ n) :
    «significant_chooses_neighbour:ensures/5» (.integer s) (.integer c) (.integer e) (.integer n) (.atom mode) =
      .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  have hsg := sign_eq s hs
  have hstep := significant_step s c e n mode hc hn m hdc
  generalize hP : -(e + (1 + (m : Int)) - n) = P at hstep
  generalize hk : (n - 1 - m).toNat = k
  have hkP : e + P = k := by omega
  have hr := round_whole s c e P mode hs (by omega) (by omega) (by omega)
  rw [show (e + P).toNat = k by omega] at hr
  have hpos : 0 < (c : Int) * 10 ^ k := Int.mul_pos (by omega) (Int.pow_pos (by decide))
  obtain ⟨r, j, hred, hrj, hz, hrp⟩ := reduce_int s _ (-P) hpos
  have hmod : Int.tmod r 10 = r % 10 := Int.tmod_eq_emod_of_nonneg (by omega)
  have hge : (compare (n - (1 + m)) 0).isGE = true := by rw [isGE_decide]; simp; omega
  have hje : (compare (-P + j + (n - (1 + m) - e)) 0).isGE = true := by rw [isGE_decide]; simp; omega
  have hten_m := ten_to_power m
  have hten_w : «ten_to/1» (.integer (1 + (m : Int))) = .ok (.integer ((10 : Int) ^ (m + 1))) := by
    rw [show (1 + (m : Int)) = ((m + 1 : Nat) : Int) by push_cast; omega]; exact ten_to_power _
  have hten_j := ten_to_power j
  have hten_k := ten_to_power k
  have hne : c ≠ 0 := by omega
  have hr0 : r ≠ 0 := by omega
  simp only [hr, hred, bind, Except.bind] at hstep
  simp only [dec] at hnew hstep
  rw [«significant_chooses_neighbour:ensures/5»]
  simp [hnew, hstep, Term.getMapKeys, «significant?/6», «width?/2», «chosen?/5», hdc, Term.compare, Erlang.erlang.«==/2»,
    Erlang.erlang.«-/2», Erlang.erlang.«+/2», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
    Erlang.erlang.«</2», Erlang.erlang.«/=/2», Erlang.erlang.«rem/2», Erlang.erlang.«is_integer/1»,
    Lynx.Except.andAlso, Lynx.Except.orElse, hsg, hge, hje, hmod, hz, hne, hr0, isLE_decide, lt_decide, hl, hb,
    hten_m, hten_w, hten_j, hten_k, hrj, show 1 + (m : Int) - 1 = m by omega,
    show -P + (j : Int) + (n - (1 + m) - e) = j by omega, show n - (1 + (m : Int)) = k by omega,
    show -P + (j : Int) + ((k : Int) - e) = j by omega, isGE_decide]
  done

set_option linter.unusedSimpArgs false in
/-- When digits are discarded, the reduced result scales back to the neighbour `round/3` chose. -/
theorem significant_frac (s : Int) (c : Nat) (e n : Int) (mode : String) (hc : 0 < c) (hn : 1 ≤ n)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1)
    (m : Nat) (hdc : «coefficient_digits/1» (.integer c) = .ok (.integer (1 + m))) (hl : (10 : Int) ^ m ≤ c)
    (hb : (c : Int) < 10 ^ (m + 1)) (hw : n < (m : Int) + 1) :
    «significant_chooses_neighbour:ensures/5» (.integer s) (.integer c) (.integer e) (.integer n) (.atom mode) =
      .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  have hsg := sign_eq s hs
  have hstep := significant_step s c e n mode hc hn m hdc
  generalize hP : -(e + (1 + (m : Int)) - n) = P at hstep
  have hr := round_frac s c e P mode (dec s c e) (Or.inl rfl) hm hs (by omega)
  generalize hk : (-(e + P)).toNat = k at hr
  have hk0 : 0 < k := by omega
  have hkm : k ≤ m := by omega
  have hD : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
  have hDm : (10 : Int) ^ k ≤ 10 ^ m := by
    have := Nat.pow_le_pow_right (show 0 < 10 by decide) hkm
    exact_mod_cast this
  have hq : 1 ≤ (c : Int) / 10 ^ k := by
    have hdef := Int.emod_def (c : Int) (10 ^ k)
    have hlt := Int.emod_lt_of_pos (c : Int) hD
    have hq0 := Int.ediv_nonneg (a := (c : Int)) (b := 10 ^ k) (by omega) (by omega)
    by_cases z : (c : Int) / 10 ^ k = 0
    · rw [z, Int.mul_zero, Int.sub_zero] at hdef; omega
    · omega
  have cond := chosen_cond mode (decide (s = 1)) c (10 ^ k) ((c : Int) / 10 ^ k) ((c : Int) % 10 ^ k) hD
    (by omega) (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ hD)
    (by rw [Int.emod_def, Int.mul_comm (10 ^ k)]; omega)
  generalize hR : ((c : Int) / 10 ^ k + if awayB mode (decide (s = 1)) ((c : Int) / 10 ^ k) ((c : Int) % 10 ^ k)
    (10 ^ k) then 1 else 0) = R at hr cond
  have hRp : 0 < R := by rw [← hR]; split <;> omega
  have hch := chosen_true R c k hk0 _ mode hm cond
  simp only [boolAtom, decide_eq_true_eq] at hch
  obtain ⟨r, j, hred, hrj, hz, hrp⟩ := reduce_int s R (-P) hRp
  have hmod : Int.tmod r 10 = r % 10 := Int.tmod_eq_emod_of_nonneg (by omega)
  have hne : c ≠ 0 := by omega
  have hr0 : r ≠ 0 := by omega
  have hten_m := ten_to_power m
  have hten_w : «ten_to/1» (.integer (1 + (m : Int))) = .ok (.integer ((10 : Int) ^ (m + 1))) := by
    rw [show (1 + (m : Int)) = ((m + 1 : Nat) : Int) by push_cast; omega]; exact ten_to_power _
  have hten_j := ten_to_power j
  simp only [hr, hred, bind, Except.bind] at hstep
  simp only [dec] at hnew hstep
  rw [«significant_chooses_neighbour:ensures/5»]
  simp [hnew, hstep, Term.getMapKeys, «significant?/6», «width?/2», hdc, Term.compare, Erlang.erlang.«==/2»,
    Erlang.erlang.«-/2», Erlang.erlang.«+/2», Erlang.erlang.«*/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
    Erlang.erlang.«</2», Erlang.erlang.«/=/2», Erlang.erlang.«rem/2», Erlang.erlang.«is_integer/1»,
    Lynx.Except.andAlso, Lynx.Except.orElse, hsg, hmod, hz, hne, hr0, isLE_decide, lt_decide, hl, hb,
    hten_m, hten_w, hten_j, hrj, hch, isGE_decide, show 1 + (m : Int) - 1 = m by omega,
    show -P + (j : Int) + (n - (1 + m) - e) = j by omega, show n - (1 + (m : Int)) = -(k : Int) by omega,
    show -P + (j : Int) + (-(k : Int) - e) = j by omega]
  done

/-- The `Decimal` law of `round_significant/3`. -/
theorem significant_holds (s : Int) (c : Nat) (e n : Int) (mode : String) (hn : 1 ≤ n)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1) :
    «significant_chooses_neighbour:ensures/5» (.integer s) (.integer c) (.integer e) (.integer n) (.atom mode) =
      .ok (.atom "true") := by
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · exact significant_zero s e n mode hn hs
  · obtain ⟨m, hdc, hl, hb⟩ := coefficient_digits_eval c hc
    by_cases hw : (m : Int) + 1 ≤ n
    · by_cases far : 6178 < n - (1 + m)
      · exact significant_past s c e n mode hc hn hs m hdc hl hb far
      · exact significant_whole s c e n mode hc hn hs m (by omega) hdc hl hb hw
    · exact significant_frac s c e n mode hc hn hm hs m hdc hl hb (by omega)

/-- Zero has one digit. -/
theorem coefficient_digits_zero : «coefficient_digits/1» (.integer 0) = .ok (.integer 1) := by
  have hlt : compare (0 : Int) 10 = .lt := by decide
  have h0 : «digit_count/2» (.integer 0) (.integer 1) = .ok (.integer 1) := by
    rw [«digit_count/2».eq_def]; simp [Erlang.erlang.«</2», hlt]
  simp [«coefficient_digits/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, h0]

set_option linter.unusedSimpArgs false in
/-- On a nonzero integer `round_significant/3` is `round/3` at `n` less the width. -/
theorem significant_integer_step (z n : Int) (mode : String) (hz : z ≠ 0) (hn : 1 ≤ n) (w : Int)
    (hw : «coefficient_digits/1» (.integer z.natAbs) = .ok (.integer w)) :
    Elixir.Localize.Utils.Math.«round_significant/3» (.integer z) (.integer n) (.atom mode) =
      Elixir.Localize.Utils.Math.«round/3» (.integer z) (.integer (n - w)) (.atom mode) := by
  have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
  rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
  simp [Term.getMapKeys, Term.isMember, Erlang.erlang.«=</2», Erlang.erlang.«-/2», Erlang.erlang.«abs/1»,
    Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«is_number/1», Lynx.Except.andAlso,
    Term.compare, hle, hz, hw]

set_option linter.unusedSimpArgs false in
/-- The integer law of `round_significant/3`, from the integer law of `round/3`. -/
theorem integer_significant_holds (z n : Int) (mode : String) (hn : 1 ≤ n)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") :
    «integer_significant_chooses_neighbour:ensures/3» (.integer z) (.integer n) (.atom mode) =
      .ok (.atom "true") := by
  by_cases hz : z = 0
  · subst hz
    have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
    have hge : (compare (n - 1) 0).isGE = true := by rw [isGE_decide]; simp; omega
    rw [«integer_significant_chooses_neighbour:ensures/3», Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
    simp [Term.getMapKeys, Term.isMember, Erlang.erlang.«=</2», Erlang.erlang.«==/2», Erlang.erlang.«-/2»,
      Erlang.erlang.«abs/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«is_number/1», Erlang.erlang.«>=/2»,
      Lynx.Except.andAlso, Lynx.Except.orElse, Term.compare, hle, hge, coefficient_digits_zero,
      «integer_significant?/4», «width?/2», «integer_rounded?/4»]
  · obtain ⟨m, hdc, hl, hb⟩ := coefficient_digits_eval z.natAbs (by omega)
    have hstep := significant_integer_step z n mode hz hn (1 + m) hdc
    have h := integer_round_holds z (n - (1 + m)) mode hm
    rw [«integer_round_chooses_neighbour:ensures/3»] at h
    generalize hres : Elixir.Localize.Utils.Math.«round/3» (.integer z) (.integer (n - (1 + m))) (.atom mode) = res
      at h hstep
    have hten_m := ten_to_power m
    have hten_w : «ten_to/1» (.integer (1 + (m : Int))) = .ok (.integer ((10 : Int) ^ (m + 1))) := by
      rw [show (1 + (m : Int)) = ((m + 1 : Nat) : Int) by push_cast; omega]; exact ten_to_power _
    cases res with
    | error x => simp at h
    | ok x =>
      simp at h
      rw [«integer_significant_chooses_neighbour:ensures/3»]
      simp [hstep, «integer_significant?/4», «width?/2», Erlang.erlang.«==/2», Erlang.erlang.«-/2», Erlang.erlang.«abs/1»,
        Erlang.erlang.«=</2», Erlang.erlang.«</2», Lynx.Except.andAlso, Lynx.Except.orElse, Term.compare, hz,
        hdc, isLE_decide, lt_decide, hl, hb, hten_m, hten_w, h, show 1 + (m : Int) - 1 = m by omega]

/-- `min/2` on two integers. -/
theorem min_eval (a b : Int) : Erlang.erlang.«min/2» (.integer a) (.integer b) = .ok (.integer (min a b)) := by
  by_cases h : a ≤ b
  · simp [Erlang.erlang.«min/2», isLE_decide, h, Int.min_eq_left h]
  · simp [Erlang.erlang.«min/2», isLE_decide, h, Int.min_eq_right (by omega : b ≤ a)]

/-- The mode `round_to_increment/3` applies to the magnitude: `:floor` and `:ceiling` become `:down` or
`:up` by the sign. -/
def mmode (mode : String) (s : Int) : String :=
  if mode = "floor" then (if s = -1 then "up" else "down")
  else if mode = "ceiling" then (if s = -1 then "down" else "up")
  else mode

/-- `magnitude_mode/2` on each mode and sign. -/
theorem magnitude_eval (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (s : Int) (hs : s = 1 ∨ s = -1) :
    «magnitude_mode/2» (.atom mode) (.integer s) = .ok (.atom (mmode mode s)) := by
  rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;>
    simp [«magnitude_mode/2», mmode]

set_option linter.unusedSimpArgs false in
/-- `rounded_quotient/4` adds one to the quotient exactly when `awayB` says the mode rounds away. -/
theorem rounded_quotient_eval (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (s : Int) (hs : s = 1 ∨ s = -1) (q rr D : Int) (hq : 0 ≤ q) (hr : 0 ≤ rr) (hrD : rr < D) :
    «rounded_quotient/4» (.integer q) (.integer rr) (.integer D) (.atom (mmode mode s)) =
      .ok (.integer (q + if awayB mode (decide (s = 1)) q rr D then 1 else 0)) := by
  have hq2 : q.tmod 2 = 0 ∨ q.tmod 2 = 1 := by
    rw [Int.tmod_eq_emod_of_nonneg hq]; omega
  by_cases z : rr = 0
  · subst z
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;>
      simp [mmode, «rounded_quotient/4», awayB, Term.compare, Erlang.erlang.«==/2»,
        Erlang.erlang.«*/2», Erlang.erlang.«>/2», Erlang.erlang.«+/2», Erlang.erlang.«rem/2», gt_decide] <;>
      omega
  · rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;>
      by_cases t : 2 * rr = D <;> by_cases g : D < 2 * rr <;> rcases hq2 with p | p <;>
      simp [mmode, «rounded_quotient/4», awayB, Term.compare, Erlang.erlang.«==/2»,
        Erlang.erlang.«*/2», Erlang.erlang.«>/2», Erlang.erlang.«+/2», Erlang.erlang.«rem/2», gt_decide, z, t, g, p]
      <;> omega

set_option linter.unusedSimpArgs false in
/-- `multiple?/5` holds of the floor or ceiling `chosen_cond` describes, for any positive step. -/
theorem multiple_true (r c D : Int) (positive : Bool) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (h : (r * D ≤ c ∧ c < r * D + D ∧ awayB mode positive r (c - r * D) D = false) ∨
      (1 ≤ r ∧ (r - 1) * D < c ∧ c < r * D ∧ awayB mode positive (r - 1) (c - (r - 1) * D) D = true)) :
    «multiple?/5» (.integer r) (.integer c) (.integer D) (boolAtom positive) (.atom mode) =
      .ok (.atom "true") := by
  have aw := away_eval mode hm positive
  have bf : boolAtom false = .atom "false" := rfl
  have bt : boolAtom true = .atom "true" := rfl
  have hsub : (r - 1) * D = r * D - D := by rw [Int.sub_mul, Int.one_mul]
  rw [«multiple?/5»]
  rcases h with ⟨h1, h2, h3⟩ | ⟨h1, h2, h3, h4⟩
  · simp [Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2», Erlang.erlang.«=</2»,
      Erlang.erlang.«</2», aw, h3, bf, isLE_decide, lt_decide, h1, h2, Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«not/1»]
  · have n1 : ¬ r * D ≤ c := by omega
    rw [hsub] at h2 h4
    simp [Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«+/2», Erlang.erlang.«=</2»,
      Erlang.erlang.«</2», Erlang.erlang.«>=/2», aw, h4, bt, isLE_decide, isGE_decide, lt_decide, h1, h2, h3, n1,
      Lynx.Except.andAlso, Lynx.Except.orElse]

set_option linter.unusedSimpArgs false in
/-- The law of `round_to_increment/3` for a number not below a tenth of the increment's place, which is
rounded at the smaller of the two exponents. -/
theorem increment_common (s : Int) (c : Nat) (a sc b w : Int) (mode : String) (hsc : 1 ≤ sc)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1)
    (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w)) (shallow : ¬ w + a < b) :
    «increment_chooses_multiple:ensures/6» (.integer s) (.integer c) (.integer a) (.integer sc) (.integer b)
      (.atom mode) = .ok (.atom "true") := by
  have hnew := new3_eval s c a hs (by omega)
  have hstep := new3_eval 1 sc b (Or.inl rfl) (by omega)
  generalize hu : (a - min a b).toNat = u
  generalize hv : (b - min a b).toNat = v
  have hau : a - min a b = u := by omega
  have hbv : b - min a b = v := by omega
  have hpu := pow_ten u
  have hpv := pow_ten v
  have htu := ten_to_power u
  have htv := ten_to_power v
  have hD : 0 < sc * 10 ^ v := Int.mul_pos (by omega) (Int.pow_pos (by decide))
  have hV : 0 ≤ (c : Int) * 10 ^ u := Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide))
  have hdiv : Int.tdiv ((c : Int) * 10 ^ u) (sc * 10 ^ v) = (c : Int) * 10 ^ u / (sc * 10 ^ v) :=
    Int.tdiv_eq_ediv_of_nonneg hV
  have hmod : Int.tmod ((c : Int) * 10 ^ u) (sc * 10 ^ v) = (c : Int) * 10 ^ u % (sc * 10 ^ v) :=
    Int.tmod_eq_emod_of_nonneg hV
  have hq : 0 ≤ (c : Int) * 10 ^ u / (sc * 10 ^ v) := Int.ediv_nonneg hV (by omega)
  have hrq := rounded_quotient_eval mode hm s hs ((c : Int) * 10 ^ u / (sc * 10 ^ v))
    ((c : Int) * 10 ^ u % (sc * 10 ^ v)) (sc * 10 ^ v) hq (Int.emod_nonneg _ (by omega))
    (Int.emod_lt_of_pos _ hD)
  have hmm := magnitude_eval mode hm s hs
  have cond := chosen_cond mode (decide (s = 1)) ((c : Int) * 10 ^ u) (sc * 10 ^ v)
    ((c : Int) * 10 ^ u / (sc * 10 ^ v)) ((c : Int) * 10 ^ u % (sc * 10 ^ v)) hD hq
    (Int.emod_nonneg _ (by omega)) (Int.emod_lt_of_pos _ hD)
    (by rw [Int.emod_def, Int.mul_comm (sc * 10 ^ v)]; omega)
  generalize hM : ((c : Int) * 10 ^ u / (sc * 10 ^ v) + if awayB mode (decide (s = 1))
    ((c : Int) * 10 ^ u / (sc * 10 ^ v)) ((c : Int) * 10 ^ u % (sc * 10 ^ v)) (sc * 10 ^ v) then 1 else 0) = M
    at hrq cond
  have hM0 : 0 ≤ M := by rw [← hM]; split <;> omega
  have hmul : 0 ≤ M * (sc * 10 ^ v) := Int.mul_nonneg hM0 (by omega)
  have hD0 : sc * 10 ^ v ≠ 0 := by omega
  have hdivM : Int.tdiv (M * (sc * 10 ^ v)) (sc * 10 ^ v) = M := by
    rw [Int.tdiv_eq_ediv_of_nonneg hmul]; exact Int.mul_ediv_cancel _ hD0
  have hmodM : Int.tmod (M * (sc * 10 ^ v)) (sc * 10 ^ v) = 0 := by
    rw [Int.tmod_eq_emod_of_nonneg hmul]; exact Int.mul_emod_left _ _
  have hch := multiple_true M ((c : Int) * 10 ^ u) (sc * 10 ^ v) (decide (s = 1)) mode hm cond
  simp only [boolAtom, decide_eq_true_eq] at hch
  have hsg := sign_eq s hs
  have hgt : compare sc 0 = .gt := Int.compare_eq_gt.mpr (by omega)
  have hlt : ¬ compare (w + a) b = .lt := by rw [lt_decide]; exact shallow
  simp only [dec] at hnew hstep
  rw [«increment_chooses_multiple:ensures/6»]
  simp [hnew, hstep, «round_to_increment/3», «increment_rounded?/7», Term.getMapKeys, Term.mapPut, min_eval,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», Erlang.erlang.«-/2», Erlang.erlang.«*/2»,
    Erlang.erlang.«div/2», Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Erlang.erlang.«is_map/1»,
    Erlang.maps.«update/3», Term.mapLookup, Lynx.Except.andAlso, Term.compare, «at_common_exponent/4», «increment_unit/6»,
    Erlang.erlang.«</2», Erlang.erlang.«+/2», hw, hlt, hau, hbv, hpu, hpv, htu, htv, hdiv, hmod, hmm,
    hrq, hdivM, hmodM, hsg, hch, hgt, hD0]


/-- A coefficient lies below ten to the power its digit count. -/
theorem coefficient_bound (c : Nat) : ∃ w : Int, «coefficient_digits/1» (.integer c) = .ok (.integer w) ∧
    1 ≤ w ∧ (c : Int) < 10 ^ w.toNat := by
  by_cases hc : c = 0
  · subst hc
    exact ⟨1, by simpa using coefficient_digits_zero, by omega, by simp⟩
  · obtain ⟨m, hm, -, hb⟩ := coefficient_digits_eval c (by omega)
    have ht : (1 + (m : Int)).toNat = m + 1 := by omega
    exact ⟨1 + m, hm, by omega, by rw [ht]; exact hb⟩

/-- Below half the step a mode rounds `c` as it rounds it against `2c + 1`. -/
theorem away_below (mode : String) (positive : Bool) (c D : Int) (hD : 2 * c < D) :
    awayB mode positive 0 c D = awayB mode positive 0 c (2 * c + 1) := by
  have h1 : ¬ D ≤ 2 * c := by omega
  have h2 : ¬ D < 2 * c := by omega
  have h3 : ¬ 2 * c = D := by omega
  have h4 : ¬ 2 * c + 1 ≤ 2 * c := by omega
  have h5 : ¬ 2 * c + 1 < 2 * c := by omega
  have h6 : ¬ 2 * c = 2 * c + 1 := by omega
  simp only [awayB, h1, h2, h3, h4, h5, h6, decide_false, Bool.false_or, Bool.false_and]

/-- No mode rounds a zero away. -/
theorem away_zero (mode : String) (positive : Bool) (D : Int) (hD : 0 < D) :
    awayB mode positive 0 0 D = false := by
  have h1 : ¬ D ≤ 2 * 0 := by omega
  have h2 : ¬ D < 2 * 0 := by omega
  have h3 : ¬ 2 * 0 = D := by omega
  simp only [awayB, h1, h2, h3, Int.lt_irrefl, decide_false, Bool.and_false, Bool.false_or, Bool.false_and]
  repeat' split
  all_goals rfl

set_option linter.unusedSimpArgs false in
/-- The law of `round_to_increment/3` for a number below a tenth of the increment's place, which is zero
or one increment at the increment's exponent. -/
theorem increment_below (s : Int) (c : Nat) (a sc b w : Int) (mode : String) (hsc : 1 ≤ sc)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1)
    (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w)) (hcw : (c : Int) < 10 ^ w.toNat)
    (hw1 : 1 ≤ w) (deep : w + a < b) :
    «increment_chooses_multiple:ensures/6» (.integer s) (.integer c) (.integer a) (.integer sc) (.integer b)
      (.atom mode) = .ok (.atom "true") := by
  have hnew := new3_eval s c a hs (by omega)
  have hstep := new3_eval 1 sc b (Or.inl rfl) (by omega)
  have hab : min a b = a := Int.min_eq_left (by omega)
  generalize hv : (b - a).toNat = v
  have hbv : b - a = v := by omega
  have hpv := pow_ten v
  have htv := ten_to_power v
  have ht0 : «ten_to/1» (.integer 0) = .ok (.integer 1) := by simpa using ten_to_power 0
  have hwv : w.toNat + 1 ≤ v := by omega
  have hpow : (10 : Int) ^ (w.toNat + 1) ≤ 10 ^ v := by
    exact_mod_cast Nat.pow_le_pow_right (by decide) hwv
  have hsucc : (10 : Int) ^ (w.toNat + 1) = 10 ^ w.toNat * 10 := Int.pow_succ _ _
  have hp0 : (0 : Int) ≤ 10 ^ v := Int.pow_nonneg (by decide)
  have hscale : (10 : Int) ^ v ≤ sc * 10 ^ v := by
    have := Int.mul_le_mul_of_nonneg_right hsc hp0
    rwa [Int.one_mul] at this
  have hD : 2 * (c : Int) < sc * 10 ^ v := by omega
  have hrq := rounded_quotient_eval mode hm s hs 0 c (2 * c + 1) (by omega) (by omega) (by omega)
  have hmm := magnitude_eval mode hm s hs
  have haw := away_below mode (decide (s = 1)) c (sc * 10 ^ v) hD
  generalize hD' : sc * 10 ^ v = D at hD haw
  have cond : (((if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) : Int) * D ≤ c ∧
      c < (if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) * D + D ∧
      awayB mode (decide (s = 1)) (if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0)
        (c - (if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) * D) D = false) ∨
      (1 ≤ ((if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) : Int) ∧
        ((if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) - 1) * D < c ∧
        c < (if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) * D ∧
        awayB mode (decide (s = 1)) ((if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) - 1)
          (c - ((if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) - 1) * D) D = true) := by
    by_cases t : awayB mode (decide (s = 1)) 0 c (2 * c + 1) = true
    · have hc0 : 0 < (c : Int) := by
        by_cases z : c = 0
        · subst z
          have := away_zero mode (decide (s = 1)) 1 (by decide)
          simp at t this
          rw [this] at t
          exact absurd t (by decide)
        · omega
      right
      simp only [t, ite_true]
      refine ⟨by omega, by omega, by omega, ?_⟩
      simp only [Int.sub_self, Int.zero_mul, Int.sub_zero]
      rw [haw]
      exact t
    · left
      simp only [t, ite_false, Bool.false_eq_true]
      refine ⟨by omega, by omega, ?_⟩
      simp only [Int.zero_mul, Int.sub_zero]
      rw [haw]
      simpa using t
  generalize hM : ((if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) : Int) = M at cond
  have hM' : (0 + if awayB mode (decide (s = 1)) 0 c (2 * c + 1) then 1 else 0) = M := by
    rw [Int.zero_add]; exact hM
  rw [hM'] at hrq
  have hM0 : 0 ≤ M := by rw [← hM]; split <;> omega
  have hmul : 0 ≤ M * sc := Int.mul_nonneg hM0 (by omega)
  have hsc0 : sc ≠ 0 := by omega
  have hdivM : Int.tdiv (M * sc) sc = M := by
    rw [Int.tdiv_eq_ediv_of_nonneg hmul]; exact Int.mul_ediv_cancel _ hsc0
  have hmodM : Int.tmod (M * sc) sc = 0 := by
    rw [Int.tmod_eq_emod_of_nonneg hmul]; exact Int.mul_emod_left _ _
  have hch := multiple_true M c D (decide (s = 1)) mode hm cond
  simp only [boolAtom, decide_eq_true_eq] at hch
  have hsg := sign_eq s hs
  have hgt : compare sc 0 = .gt := Int.compare_eq_gt.mpr (by omega)
  have hlt : compare (w + a) b = .lt := Int.compare_eq_lt.mpr deep
  have haa : a - a = ((0 : Nat) : Int) := by simp
  have hD'' : sc * 10 ^ v = D := hD'
  simp only [dec] at hnew hstep
  rw [«increment_chooses_multiple:ensures/6»]
  simp [hnew, hstep, «round_to_increment/3», «below_step/4», «increment_rounded?/7», «increment_unit/6»,
    Term.getMapKeys, Term.mapPut, min_eval, hab,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», Erlang.erlang.«-/2», Erlang.erlang.«*/2»,
    Erlang.erlang.«+/2», Erlang.erlang.«</2»,
    Erlang.erlang.«div/2», Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Erlang.erlang.«is_map/1»,
    Erlang.maps.«update/3», Term.mapLookup, Lynx.Except.andAlso, Term.compare, hbv, hpv, htv, ht0, hmm, hw, hlt, haa,
    hrq, hdivM, hmodM, hsg, hch, hgt, hsc0, hD'']

set_option linter.unusedSimpArgs false in
/-- The law of `round_to_increment/3`. -/
theorem increment_holds (s : Int) (c : Nat) (a sc b : Int) (mode : String) (hsc : 1 ≤ sc)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1) :
    «increment_chooses_multiple:ensures/6» (.integer s) (.integer c) (.integer a) (.integer sc) (.integer b)
      (.atom mode) = .ok (.atom "true") := by
  obtain ⟨w, hw, hw1, hcw⟩ := coefficient_bound c
  by_cases deep : w + a < b
  · exact increment_below s c a sc b w mode hsc hm hs hw hcw hw1 deep
  · exact increment_common s c a sc b w mode hsc hm hs hw deep

/-- `reduce/1` gives a zero coefficient the exponent 0. -/
theorem reduce_zero (s e : Int) : «reduce/1» (dec s 0 e) = .ok (dec s 0 0) := by
  simp [«reduce/1», dec, Term.getMapKeys, Term.isMember, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup,
    Term.mapPut]

/-- `reduced_within?/2` of a reduced `Decimal` with at most `p` places. -/
theorem within_eval (s r e p : Int) (h : (r = 0 ∧ e = 0) ∨ (0 < r ∧ r % 10 ≠ 0)) (he : -p ≤ e) :
    «reduced_within?/2» (dec s r e) (.integer p) = .ok Term.true := by
  have hge : (compare e (-p)).isGE = true := by rw [isGE_decide]; simp; omega
  rcases h with ⟨rfl, rfl⟩ | ⟨hr, hz⟩
  · simp [«reduced_within?/2», dec, Term.getMapKeys, Erlang.erlang.«==/2», Erlang.erlang.«-/1»,
      Erlang.erlang.«>=/2», hge, Term.true]
  · have hgt : compare r 0 = Ordering.gt := Int.compare_eq_gt.mpr hr
    have hmod : r.tmod 10 = r % 10 := Int.tmod_eq_emod_of_nonneg (by omega)
    simp [«reduced_within?/2», dec, Term.getMapKeys, Erlang.erlang.«==/2», Erlang.erlang.«-/1»,
      Erlang.erlang.«>=/2», Erlang.erlang.«>/2», Erlang.erlang.«rem/2», Erlang.erlang.«/=/2», hge, hgt,
      hmod, hz, Term.true]

/-- A `Decimal` at `-p` places, reduced, has at most `p` places and no trailing zero. -/
theorem reduce_within (s c p : Int) (hc : 0 ≤ c) (hp : 0 ≤ p) :
    ∃ t, «reduce/1» (dec s c (-p)) = .ok t ∧ «reduced_within?/2» t (.integer p) = .ok Term.true := by
  by_cases zero : c = 0
  · subst zero
    exact ⟨_, reduce_zero s (-p), within_eval s 0 0 p (Or.inl ⟨rfl, rfl⟩) (by omega)⟩
  · obtain ⟨r, j, hr, _, hz, hpos⟩ := reduce_int s c (-p) (by omega)
    exact ⟨_, hr, within_eval s r (-p + j) p (Or.inr ⟨hpos, hz⟩) (by omega)⟩

/-- `round/3` to `p` places gives a non-negative coefficient at exponent `-p`. -/
theorem round_at_places (s : Int) (n : Nat) (e p : Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + p ≤ 6178) :
    ∃ c, 0 ≤ c ∧ «round/3» (dec s n e) (.integer p) (.atom mode) = .ok (dec s c (-p)) := by
  by_cases hl : 0 ≤ e + p
  · exact ⟨_, Int.mul_nonneg (by omega) (Int.pow_nonneg (by decide)), round_whole s n e p mode hs (by omega) hp hl⟩
  · refine ⟨_, ?_, round_frac s n e p mode (dec s n e) (Or.inl rfl) hm hs (by omega)⟩
    have hq : (0 : Int) ≤ (n : Int) / 10 ^ (-(e + p)).toNat :=
      Int.ediv_nonneg (by omega) (Int.pow_nonneg (by decide))
    split <;> omega

/-- The law's `ensures`. -/
theorem round_reduce_holds (s : Int) (n : Nat) (e p : Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even")
    (hs : s = 1 ∨ s = -1) (hp : e + p ≤ 6178) (hp0 : 0 ≤ p) :
    «round_then_reduce_bounded:ensures/5» (.integer s) (.integer n) (.integer e) (.integer p) (.atom mode) =
      .ok Term.true := by
  obtain ⟨c, hc, hr⟩ := round_at_places s n e p mode hm hs hp
  obtain ⟨t, ht, hw⟩ := reduce_within s c p hc hp0
  simp [«round_then_reduce_bounded:ensures/5», new3_eval s n e hs (by omega), hr, ht, hw]

end Elixir.Localize.Utils.DecimalLawsTest
