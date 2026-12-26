module

public import Elixir.Localize.Message.InterpreterLawsTest

@[expose] public section

/-!
Lemmas for the group "numbers" of `Localize.Message.InterpreterLawsTest`.
`reduce/1` takes a positive coefficient to one with no trailing zero, and
`normal_unique` shows two such forms are the same number only when they are
equal, so `canonical/1` compares values. `round/3` toward zero at no places
is evaluated in its three cases, and `whole_number_spec` shows the integer or
`Decimal` it returns has the value it was given. The `Decimal` lemmas are
those of `Localize.Utils.DecimalLawsTest`, which a postlude of another test
module cannot import.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.Utils.Decimal
open Elixir.Localize.Message.Interpreter

namespace Elixir.Localize.Message.InterpreterLawsTest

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

/-- `reduce/1` gives a zero coefficient the exponent 0. -/
theorem reduce_zero (s e : Int) : «reduce/1» (dec s 0 e) = .ok (dec s 0 0) := by
  simp [«reduce/1», dec, Term.getMapKeys, Term.isMember, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup,
    Term.mapPut]


/-- `ratCompare` on two integers is equal exactly when they are. -/
theorem rat_eq (a b : Int) : Term.Compare.ratCompare a b = .eq ↔ a = b := by
  simp only [Term.Compare.ratCompare, compareOfLessAndEq]
  by_cases h : a < b
  · have hq : (a : Rat) < b := by exact_mod_cast h
    simp [hq]; omega
  · have hq : ¬ (a : Rat) < b := by intro q; exact h (by exact_mod_cast q)
    by_cases h2 : a = b
    · subst h2; simp
    · have hq2 : ¬ (a : Rat) = b := by intro q; exact h2 (by exact_mod_cast q)
      simp [hq, hq2, h2]

theorem tuple2_eq (a b c d : Int) :
    Erlang.erlang.«==/2» (.tuple #[.integer a, .integer b]) (.tuple #[.integer c, .integer d]) =
      .ok (if a = c ∧ b = d then Term.true else Term.false) := by
  simp [Erlang.erlang.«==/2», Term.fuel, Term.equal, Term.nesting, Term.nestingList, Term.compare,
    Term.Compare.compareStep, List.compareLex, Ordering.then]
  by_cases h1 : a = c
  · subst h1
    have e1 : Term.Compare.ratCompare a a = .eq := (rat_eq a a).mpr rfl
    by_cases h2 : b = d
    · subst h2
      simp [e1, (rat_eq b b).mpr rfl]
    · simp [e1, h2]
      split <;> simp_all [rat_eq]
  · simp [h1]
    split <;> simp_all [rat_eq]

/-- A unit times a coefficient with no trailing zero, times a power of ten, is a unit times
another such coefficient times a power of ten only with the same coefficient and power. -/
theorem normal_unique (s1 s2 r1 r2 : Int) (A B : Nat) (hs1 : s1 = 1 ∨ s1 = -1) (hs2 : s2 = 1 ∨ s2 = -1)
    (hz1 : r1 % 10 ≠ 0) (hz2 : r2 % 10 ≠ 0) (h : s1 * r1 * 10 ^ A = s2 * r2 * 10 ^ B) :
    s1 * r1 = s2 * r2 ∧ A = B := by
  have unit : ∀ s x : Int, (s = 1 ∨ s = -1) → x % 10 ≠ 0 → (s * x) % 10 ≠ 0 := by
    intro s x hs hx; rcases hs with rfl | rfl <;> omega
  have u1 := unit s1 r1 hs1 hz1
  have u2 := unit s2 r2 hs2 hz2
  generalize s1 * r1 = x at *
  generalize s2 * r2 = y at *
  have hp : ∀ k : Nat, (0 : Int) < 10 ^ k := fun k => Int.pow_pos (by decide)
  rcases Nat.lt_trichotomy A B with lt | eq | gt
  · exfalso
    obtain ⟨k, rfl⟩ : ∃ k, B = A + (k + 1) := ⟨B - A - 1, by omega⟩
    rw [Int.pow_add, ← Int.mul_assoc, Int.mul_right_comm y] at h
    have h' := Int.eq_of_mul_eq_mul_right (Int.ne_of_gt (hp A)) h
    rw [Int.pow_succ, ← Int.mul_assoc] at h'
    apply u1; rw [h']; exact Int.mul_emod_left _ _
  · subst eq
    exact ⟨Int.eq_of_mul_eq_mul_right (Int.ne_of_gt (hp A)) h, rfl⟩
  · exfalso
    obtain ⟨k, rfl⟩ : ∃ k, A = B + (k + 1) := ⟨A - B - 1, by omega⟩
    rw [Int.pow_add, ← Int.mul_assoc, Int.mul_right_comm x] at h
    have h' := Int.eq_of_mul_eq_mul_right (Int.ne_of_gt (hp B)) h
    rw [Int.pow_succ, ← Int.mul_assoc] at h'
    apply u2; rw [← h']; exact Int.mul_emod_left _ _

theorem canon_zero (s e : Int) : «canonical/1» (dec s 0 e) = .ok (.integer 0) := by
  simp only [«canonical/1», reduce_zero, bind, Except.bind]
  simp [dec, Term.getMapKeys]

theorem canon_pos (s c e : Int) (hc : 0 < c) : ∃ r : Int, ∃ j : Nat,
    «canonical/1» (dec s c e) = .ok (.tuple #[.integer (s * r), .integer (e + j)]) ∧
      r * 10 ^ j = c ∧ r % 10 ≠ 0 ∧ 0 < r := by
  obtain ⟨r, j, hred, hr, hz, hp⟩ := reduce_int s c e hc
  refine ⟨r, j, ?_, hr, hz, hp⟩
  have hne : r ≠ 0 := by omega
  simp only [«canonical/1», hred, bind, Except.bind]
  simp [dec, Term.getMapKeys, hne, Erlang.erlang.«*/2»]

theorem compare_gt_of_pos {a : Int} (h : 0 < a) : compare a 0 = Ordering.gt :=
  Int.compare_eq_gt.mpr h

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [show ((0 : Nat) : Int) = 0 from rfl, «ten_to/1».eq_1]; rfl
  | succ k ih =>
    have hgt := compare_gt_of_pos (a := (k : Int) + 1) (by omega)
    rw [«ten_to/1».eq_2 _ (by simp; omega)]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

/-- The values compared at the smaller exponent, as `equal_values?/4` compares them. -/
abbrev sameV (m e n f : Int) : Prop :=
  if e ≤ f then m = n * 10 ^ (f - e).toNat else m * 10 ^ (e - f).toNat = n

theorem equal_values_eval (m e n f : Int) :
    «equal_values?/4» (.integer m) (.integer e) (.integer n) (.integer f) =
      .ok (if sameV m e n f then Term.true else Term.false) := by
  by_cases h : e ≤ f
  · have ht := ten_to_power (f - e).toNat
    rw [show (((f - e).toNat : Nat) : Int) = f - e by omega] at ht
    simp [«equal_values?/4», sameV, h, Erlang.erlang.«=</2», isLE_decide, Erlang.erlang.«-/2», ht,
      Erlang.erlang.«*/2», Lynx.Except.guard]
  · have ht := ten_to_power (e - f).toNat
    rw [show (((e - f).toNat : Nat) : Int) = e - f by omega] at ht
    simp [«equal_values?/4», sameV, h, Erlang.erlang.«=</2», isLE_decide, Erlang.erlang.«-/2», ht,
      Erlang.erlang.«*/2», Lynx.Except.guard]

theorem zero_ne_tuple (a b : Int) :
    Erlang.erlang.«==/2» (.integer 0) (.tuple #[.integer a, .integer b]) = .ok Term.false := by
  simp [Erlang.erlang.«==/2», Term.fuel, Term.equal, Term.nesting, Term.nestingList, Term.compare,
    Term.Compare.compareStep]

theorem tuple_ne_zero (a b : Int) :
    Erlang.erlang.«==/2» (.tuple #[.integer a, .integer b]) (.integer 0) = .ok Term.false := by
  simp [Erlang.erlang.«==/2», Term.fuel, Term.equal, Term.nesting, Term.nestingList, Term.compare,
    Term.Compare.compareStep]

theorem unit_mul_pos (s c : Int) (hs : s = 1 ∨ s = -1) (hc : 0 < c) (k : Nat) : s * c * 10 ^ k ≠ 0 := by
  have : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
  have : 0 < c * 10 ^ k := Int.mul_pos hc this
  rcases hs with rfl | rfl <;> simp <;> omega

theorem same_value_eval (s1 c1 e1 s2 c2 e2 : Int) (hs1 : s1 = 1 ∨ s1 = -1) (hs2 : s2 = 1 ∨ s2 = -1)
    (hc1 : 0 ≤ c1) (hc2 : 0 ≤ c2) :
    «same_value?/2» (dec s1 c1 e1) (dec s2 c2 e2) =
      .ok (if sameV (s1 * c1) e1 (s2 * c2) e2 then Term.true else Term.false) := by
  have hp : ∀ k : Nat, (0 : Int) < 10 ^ k := fun k => Int.pow_pos (by decide)
  rcases Int.lt_or_eq_of_le hc1 with p1 | z1 <;> rcases Int.lt_or_eq_of_le hc2 with p2 | z2
  · obtain ⟨r1, j1, h1, hr1, hz1, hp1⟩ := canon_pos s1 c1 e1 p1
    obtain ⟨r2, j2, h2, hr2, hz2, hp2⟩ := canon_pos s2 c2 e2 p2
    simp only [«same_value?/2», h1, h2, bind, Except.bind, tuple2_eq]
    subst hr1 hr2
    have iff : (s1 * r1 = s2 * r2 ∧ e1 + j1 = e2 + j2) ↔ sameV (s1 * (r1 * 10 ^ j1)) e1 (s2 * (r2 * 10 ^ j2)) e2 := by
      unfold sameV
      by_cases le : e1 ≤ e2
      · simp only [le, ↓reduceIte]
        rw [← Int.mul_assoc, ← Int.mul_assoc, Int.mul_assoc (s2 * r2), ← Int.pow_add]
        constructor
        · rintro ⟨hv, he⟩; rw [hv]; congr 2; omega
        · intro h; obtain ⟨hv, hj⟩ := normal_unique s1 s2 r1 r2 _ _ hs1 hs2 hz1 hz2 h; exact ⟨hv, by omega⟩
      · simp only [le, ↓reduceIte]
        rw [← Int.mul_assoc, ← Int.mul_assoc, Int.mul_assoc (s1 * r1), ← Int.pow_add]
        constructor
        · rintro ⟨hv, he⟩; rw [hv]; congr 2; omega
        · intro h; obtain ⟨hv, hj⟩ := normal_unique s1 s2 r1 r2 _ _ hs1 hs2 hz1 hz2 h; exact ⟨hv, by omega⟩
    by_cases hv : sameV (s1 * (r1 * 10 ^ j1)) e1 (s2 * (r2 * 10 ^ j2)) e2
    · simp [hv, iff.mpr hv]
    · have : ¬ (s1 * r1 = s2 * r2 ∧ e1 + j1 = e2 + j2) := fun h => hv (iff.mp h)
      simp only [hv, this, ↓reduceIte]
  · subst z2
    obtain ⟨r1, j1, h1, hr1, hz1, hp1⟩ := canon_pos s1 c1 e1 p1
    simp only [«same_value?/2», h1, canon_zero, bind, Except.bind, tuple_ne_zero]
    have := unit_mul_pos s1 c1 hs1 p1
    unfold sameV
    split
    · have n : ¬ s1 * c1 = s2 * 0 * 10 ^ (e2 - e1).toNat := by have := this 0; simp_all
      simp only [n, ↓reduceIte]
    · have n : ¬ s1 * c1 * 10 ^ (e1 - e2).toNat = s2 * 0 := by have := this (e1 - e2).toNat; simp_all
      simp only [n, ↓reduceIte]
  · subst z1
    obtain ⟨r2, j2, h2, hr2, hz2, hp2⟩ := canon_pos s2 c2 e2 p2
    simp only [«same_value?/2», h2, canon_zero, bind, Except.bind, zero_ne_tuple]
    have := unit_mul_pos s2 c2 hs2 p2
    unfold sameV
    split
    · have n : ¬ s1 * 0 = s2 * c2 * 10 ^ (e2 - e1).toNat := by
        intro h; exact this (e2 - e1).toNat (by simp at h; exact h.symm)
      simp only [n, ↓reduceIte]
    · have n : ¬ s1 * 0 * 10 ^ (e1 - e2).toNat = s2 * c2 := by
        intro h; exact this 0 (by simp at h; simp [← h])
      simp only [n, ↓reduceIte]
  · subst z1 z2
    simp [«same_value?/2», canon_zero, sameV]

theorem same_holds (s1 c1 e1 s2 c2 e2 : Int) (hs1 : s1 = 1 ∨ s1 = -1) (hs2 : s2 = 1 ∨ s2 = -1)
    (hc1 : 0 ≤ c1) (hc2 : 0 ≤ c2) :
    «same_value_compares_numbers:ensures/6» (.integer s1) (.integer c1) (.integer e1) (.integer s2)
      (.integer c2) (.integer e2) = .ok Term.true := by
  simp only [«same_value_compares_numbers:ensures/6», new3_eval s1 c1 e1 hs1 hc1, new3_eval s2 c2 e2 hs2 hc2,
    bind, Except.bind, same_value_eval s1 c1 e1 s2 c2 e2 hs1 hs2 hc1 hc2, Erlang.erlang.«*/2», equal_values_eval,
    Erlang.erlang.«==/2_self»]

/-- `whole_number/1` gives an integer or a reduced `Decimal` of the same value, which `scaled/2`
counts in units of `10^m` for any `m` at most zero and at most the exponent. -/
theorem whole_number_spec (s c e m : Int) (hc : 0 ≤ c) (hm0 : m ≤ 0) (hme : m ≤ e) :
    ∃ t, «whole_number/1» (dec s c e) = .ok t ∧
      «scaled/2» t (.integer m) = .ok (.integer (s * c * 10 ^ (e - m).toNat)) := by
  have htm := ten_to_power (-m).toNat
  rw [show (((-m).toNat : Nat) : Int) = -m by omega] at htm
  rcases Int.lt_or_eq_of_le hc with pos | zero
  · obtain ⟨r, j, hred, hr, hz, hp⟩ := reduce_int s c e pos
    by_cases inside : 0 ≤ e + j ∧ e + j ≤ 6144
    · have hpow := pow_ten (e + j).toNat
      rw [show (((e + j).toNat : Nat) : Int) = e + j by omega] at hpow
      refine ⟨.integer (s * r * 10 ^ (e + j).toNat), ?_, ?_⟩
      · simp only [«whole_number/1», dec, Term.getMapKeys] at hred ⊢
        simp [hred, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
          isGE_decide, isLE_decide, inside, hpow, Erlang.erlang.«*/2»]
      · simp [«scaled/2», Erlang.erlang.«-/1», htm, Erlang.erlang.«*/2»]
        rw [← hr, Int.mul_assoc (s * r), ← Int.pow_add, show (e + j).toNat + (-m).toNat = j + (e - m).toNat by omega,
          Int.pow_add]
        ac_rfl
    · have hexp : ¬ (0 ≤ e + j ∧ e + j ≤ 6144) := inside
      refine ⟨dec s r (e + j), ?_, ?_⟩
      · simp only [«whole_number/1», dec, Term.getMapKeys] at hred ⊢
        by_cases lo : 0 ≤ e + j
        · have hi : ¬ e + j ≤ 6144 := fun h => hexp ⟨lo, h⟩
          simp [hred, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
            isGE_decide, isLE_decide, lo, hi]
        · simp [hred, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», isGE_decide, lo]
      · have ht := ten_to_power (e + j - m).toNat
        rw [show (((e + j - m).toNat : Nat) : Int) = e + j - m by omega] at ht
        have hge : (compare (e + j) m).isGE = true := by rw [isGE_decide]; simp; omega
        simp [«scaled/2», dec, Term.getMapKeys, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
          Erlang.erlang.«>=/2», hge, Erlang.erlang.«-/2», ht, Erlang.erlang.«*/2», Lynx.Except.guard]
        rw [← hr, show (e + j - m).toNat = j + (e - m).toNat by omega, Int.pow_add]
        ac_rfl
  · subst zero
    refine ⟨.integer 0, ?_, ?_⟩
    · have hpow : Elixir.Integer.«pow/2» (.integer 10) (.integer 0) = .ok (.integer 1) := by
        simpa using pow_ten 0
      have hz := reduce_zero s e
      simp only [dec] at hz
      simp only [«whole_number/1», dec, Term.getMapKeys]
      have hle : (compare (0 : Int) 6144).isLE = true := by decide
      simp [hz, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
        hpow, Erlang.erlang.«*/2», hle]
    · simp [«scaled/2», Erlang.erlang.«-/1», htm, Erlang.erlang.«*/2»]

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

theorem increment_down (s q t d : Int) :
    «increment/5» (.atom "down") (.integer s) (.integer q) (.integer t) (.integer d) = .ok (.integer 0) := by
  by_cases ht : t = 0
  · subst ht; simp [«increment/5»]
  · simp [«increment/5», ht]

/-- `round/3` toward zero at no places, below the units: the quotient by the discarded power. -/
theorem round_down_frac (s : Int) (n : Nat) (e : Int) (hs : s = 1 ∨ s = -1) (hl : e < 0) :
    «round/3» (dec s n e) (.integer 0) (.atom "down") = .ok (dec s ((n : Int) / 10 ^ (-e).toNat) 0) := by
  generalize hk : (-e).toNat = k
  have hkp : -e = (k : Int) := by omega
  have hk0 : 0 < k := by omega
  have hD : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
  have hgt : ¬ compare e 6178 = .gt := by rw [gt_decide]; omega
  have hge : (compare e 0).isGE = false := by rw [isGE_decide]; simp; omega
  obtain ⟨m, hdc, hb⟩ := digit_count_eval n 1
  have q_nonneg : 0 ≤ (n : Int) / 10 ^ k := Int.ediv_nonneg (by omega) (by omega)
  rw [«round/3».eq_def]
  by_cases big : (1 + m : Int) < k
  · have hcmp : compare (k : Int) (1 + m) = .gt := Int.compare_eq_gt.mpr big
    have mono : (10 : Int) ^ (m + 1) * 10 ≤ 10 ^ k := by
      rw [← Int.pow_succ]
      exact_mod_cast Nat.pow_le_pow_right (by decide) (by omega)
    have hq : (n : Int) / 10 ^ k = 0 := Int.ediv_eq_zero_of_lt (by omega) (by omega)
    have hnew := new3_eval s 0 0 hs (by omega)
    simp only [dec] at hnew
    simp [dec, Term.getMapKeys, Term.isMember, Term.mapLookup, Term.compare, Erlang.erlang.«map_get/2»,
      Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«-/1»,
      Erlang.erlang.«*/2», Lynx.Except.tryWith, hgt, hge, hdc, hkp, hcmp, increment_down, hnew, hq]
  · have hcmp : ¬ compare (k : Int) (1 + m) = .gt := by rw [gt_decide]; omega
    have hpow := pow_ten k
    have hD0 : ¬ (10 : Int) ^ k = 0 := by omega
    have hdiv : Int.tdiv (n : Int) (10 ^ k) = (n : Int) / 10 ^ k := Int.tdiv_eq_ediv_of_nonneg (by omega)
    have hmod : Int.tmod (n : Int) (10 ^ k) = (n : Int) % 10 ^ k := Int.tmod_eq_emod_of_nonneg (by omega)
    have hnew := new3_eval s ((n : Int) / 10 ^ k) 0 hs q_nonneg
    simp only [dec] at hnew
    simp [dec, Term.getMapKeys, Term.isMember, Term.mapLookup, Term.compare, Erlang.erlang.«map_get/2»,
      Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«-/1»,
      Erlang.erlang.«*/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2», Lynx.Except.tryWith, hgt, hge, hdc, hkp,
      hcmp, hpow, hdiv, hmod, increment_down, hnew, hD0]

theorem whole_holds (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «whole_part_truncates:ensures/3» (.integer s) (.integer c) (.integer e) = .ok Term.true := by
  simp only [«whole_part_truncates:ensures/3», new3_eval s c e hs hc, bind, Except.bind, «whole_part/1»]
  by_cases he : 0 ≤ e
  · have ht := ten_to_power e.toNat
    rw [show ((e.toNat : Nat) : Int) = e by omega] at ht
    have hge : (compare e 0).isGE = true := by rw [isGE_decide]; simp; omega
    by_cases past : 6178 < e
    · rw [round_past s c e 0 _ (by omega)]
      obtain ⟨t, hw, hsc⟩ := whole_number_spec s c e 0 hc (by omega) he
      simp only [hw, Int.sub_zero] at hsc ⊢
      simp [«truncated?/4», Erlang.erlang.«>=/2», hge, hsc, ht, Erlang.erlang.«*/2», Lynx.Except.guard]
    · have hr := round_whole s c e 0 "down" hs hc (by omega) (by omega)
      simp only [Int.add_zero, Int.neg_zero] at hr
      rw [hr]
      obtain ⟨t, hw, hsc⟩ := whole_number_spec s (c * 10 ^ e.toNat) 0 0
        (Int.mul_nonneg hc (Int.pow_nonneg (by decide))) (by omega) (by omega)
      simp only [hw, Int.sub_zero] at hsc ⊢
      simp [«truncated?/4», Erlang.erlang.«>=/2», hge, hsc, ht, Erlang.erlang.«*/2», Lynx.Except.guard,
        Int.mul_assoc]
  · obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le hc
    have hge : (compare e 0).isGE = false := by rw [isGE_decide]; simp; omega
    have ht := ten_to_power (-e).toNat
    rw [show (((-e).toNat : Nat) : Int) = -e by omega] at ht
    have hX : (0 : Int) < 10 ^ (-e).toNat := Int.pow_pos (by decide)
    have nz : ¬ (10 : Int) ^ (-e).toNat = 0 := by omega
    rw [round_down_frac s n e hs (by omega)]
    obtain ⟨t, hw, hsc⟩ := whole_number_spec s ((n : Int) / 10 ^ (-e).toNat) 0 0
      (Int.ediv_nonneg (by omega) (Int.le_of_lt hX)) (by omega) (by omega)
    simp only [hw, Int.sub_zero] at hsc ⊢
    simp [«truncated?/4», Erlang.erlang.«>=/2», hge, hsc, ht, Erlang.erlang.«*/2», Lynx.Except.guard,
      Erlang.erlang.«-/1», Erlang.erlang.«div/2», nz, Int.tdiv_eq_ediv_of_nonneg (show (0 : Int) ≤ n by omega)]

/-- `min/2` on two integers. -/
theorem min_eval (a b : Int) : Erlang.erlang.«min/2» (.integer a) (.integer b) = .ok (.integer (min a b)) := by
  by_cases h : a ≤ b
  · simp [Erlang.erlang.«min/2», isLE_decide, h, Int.min_eq_left h]
  · simp [Erlang.erlang.«min/2», isLE_decide, h, Int.min_eq_right (by omega : b ≤ a)]

theorem signed_eval (x sc : Int) : ∃ sg a : Int,
    «signed_decimal/2» (.integer x) (.integer sc) = .ok (dec sg a sc) ∧ 0 ≤ a ∧ sg * a = x := by
  by_cases neg : x < 0
  · refine ⟨-1, -x, ?_, by omega, by omega⟩
    have hnew := new3_eval (-1) (-x) sc (by omega) (by omega)
    simp [«signed_decimal/2», Erlang.erlang.«</2», Int.compare_eq_lt.mpr neg, Erlang.erlang.«-/1», hnew,
      Lynx.Except.guard]
  · refine ⟨1, x, ?_, by omega, by omega⟩
    have hnew := new3_eval 1 x sc (by omega) (by omega)
    have hn : compare x 0 ≠ .lt := by rw [Ne, Int.compare_eq_lt]; exact neg
    simp [«signed_decimal/2», Erlang.erlang.«</2», hn, hnew, Lynx.Except.guard]

theorem add_integer_eval (s c e k : Int) (lo : -6144 ≤ e) (hi : e ≤ 6144) :
    «add_integer/2» (dec s c e) (.integer k) =
      «signed_decimal/2» (.integer (s * c * 10 ^ (e - min e 0).toNat + k * 10 ^ (-min e 0).toNat))
        (.integer (min e 0)) := by
  have hp1 := pow_ten (e - min e 0).toNat
  rw [show (((e - min e 0).toNat : Nat) : Int) = e - min e 0 by omega] at hp1
  have hp2 := pow_ten (-min e 0).toNat
  rw [show (((-min e 0).toNat : Nat) : Int) = -min e 0 by omega] at hp2
  have g1 : (compare e (-6144)).isGE = true := by rw [isGE_decide]; simp; omega
  have g2 : (compare e 6144).isLE = true := by rw [isLE_decide]; simp; omega
  rw [«add_integer/2».eq_def]
  simp [dec, Term.getMapKeys, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=</2», g1, g2, Lynx.Except.guard, min_eval, Erlang.erlang.«*/2», Erlang.erlang.«-/2»,
    Erlang.erlang.«-/1», Erlang.erlang.«+/2», hp1, hp2]

theorem offset_holds (s c e k : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) (lo : -6144 ≤ e) (hi : e ≤ 6144) :
    «offset_adds_exactly:ensures/4» (.integer s) (.integer c) (.integer e) (.integer k) = .ok Term.true := by
  obtain ⟨sg, a, hsd, ha, hsum⟩ := signed_eval (s * c * 10 ^ (e - min e 0).toNat + k * 10 ^ (-min e 0).toNat) (min e 0)
  obtain ⟨t, hw, hsc⟩ := whole_number_spec sg a (min e 0) (min e 0) ha (by omega) (by omega)
  have ht1 := ten_to_power (e - min e 0).toNat
  rw [show (((e - min e 0).toNat : Nat) : Int) = e - min e 0 by omega] at ht1
  have ht2 := ten_to_power (-min e 0).toNat
  rw [show (((-min e 0).toNat : Nat) : Int) = -min e 0 by omega] at ht2
  simp only [Int.sub_self] at hsc
  simp only [«offset_adds_exactly:ensures/4», new3_eval s c e hs hc, bind, Except.bind, «offset_number/2»,
    add_integer_eval s c e k lo hi, hsd, hw, min_eval, hsc, Erlang.erlang.«*/2», Erlang.erlang.«-/2»,
    Erlang.erlang.«-/1», ht1, ht2, Erlang.erlang.«+/2»]
  simp [hsum]

end Elixir.Localize.Message.InterpreterLawsTest
