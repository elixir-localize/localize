module

public import Elixir.Localize.Utils.MathLawsTest

@[expose] public section

/-!
Lemmas for `Localize.Utils.MathLawsTest`. `Integer.floor_div/2` is
characterised by the range of the remainder it leaves, from the bounds and
sign of the truncated remainder; `mod/2`, `div_mod/2`, `amod/2` and
`div_amod/2` all read that one quotient, so `integer_division` evaluates the
four of them together and the laws need only the sign of the divisor and
whether the remainder is zero.
-/

open Lynx

namespace Elixir.Localize.Utils.MathLawsTest

/-- Erlang's `rem/2`, Lean's `tmod`, takes the dividend's sign and is smaller than the divisor. -/
theorem tmod_facts (a m : Int) :
    (0 ≤ a → 0 ≤ a.tmod m) ∧ (a < 0 → a.tmod m ≤ 0) ∧
    (0 < m → -m < a.tmod m ∧ a.tmod m < m) ∧ (m < 0 → m < a.tmod m ∧ a.tmod m < -m) := by
  refine ⟨fun ha => Int.tmod_nonneg _ ha, fun ha => ?_, fun hm => ⟨Int.lt_tmod_of_pos _ hm, Int.tmod_lt_of_pos _ hm⟩,
    fun hm => ?_⟩
  · have := Int.tmod_nonneg m (show 0 ≤ -a by omega)
    rw [Int.neg_tmod] at this; omega
  · have h1 := Int.lt_tmod_of_pos a (show 0 < -m by omega)
    have h2 := Int.tmod_lt_of_pos a (show 0 < -m by omega)
    rw [Int.tmod_neg] at h1 h2
    omega

/-- `Integer.floor_div/2` truncates, then steps down one when the signs differ and a remainder is left. -/
theorem floor_div_eval (a m : Int) (h : m ≠ 0) :
    Elixir.Integer.«floor_div/2» (.integer a) (.integer m) =
      .ok (.integer (if (a < 0 ↔ ¬ m < 0) ∧ a.tmod m ≠ 0 then a.tdiv m - 1 else a.tdiv m)) := by
  by_cases ha : a < 0 <;> by_cases hm : m < 0 <;> by_cases ht : a.tmod m = 0 <;>
    simp [Elixir.Integer.«floor_div/2», Erlang.erlang.«</2», Int.compare_eq_lt, ha, hm, ht, h,
      Erlang.erlang.«xor/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», Erlang.erlang.«/=/2»]

/-- The remainder after `Integer.floor_div/2` takes the sign of the divisor and is smaller than it. -/
theorem floor_div_spec (a m : Int) (h : m ≠ 0) : ∃ q,
    Elixir.Integer.«floor_div/2» (.integer a) (.integer m) = .ok (.integer q) ∧
    (0 < m → 0 ≤ a - q * m ∧ a - q * m < m) ∧ (m < 0 → m < a - q * m ∧ a - q * m ≤ 0) := by
  refine ⟨_, floor_div_eval a m h, ?_⟩
  have decomposed := Int.tdiv_mul_add_tmod a m
  have ⟨f1, f2, f3, f4⟩ := tmod_facts a m
  have shifted : (a.tdiv m - 1) * m = a.tdiv m * m - m := by rw [Int.sub_mul, Int.one_mul]
  split <;> rename_i condition
  · rw [shifted]
    generalize a.tdiv m * m = product at decomposed ⊢
    generalize a.tmod m = remainder at decomposed f1 f2 f3 f4 condition
    omega
  · generalize a.tdiv m * m = product at decomposed ⊢
    generalize a.tmod m = remainder at decomposed f1 f2 f3 f4 condition
    omega

open Elixir.Localize.Utils.Math in
/-- `mod/2`, `div_mod/2`, `amod/2` and `div_amod/2` on integers, from the one floored quotient. -/
theorem integer_division (a m : Int) (h : m ≠ 0) : ∃ q,
    «mod/2» (.integer a) (.integer m) = .ok (.integer (a - q * m)) ∧
    «div_mod/2» (.integer a) (.integer m) = .ok (.tuple #[.integer q, .integer (a - q * m)]) ∧
    «amod/2» (.integer a) (.integer m) = .ok (.integer (if a - q * m = 0 then m else a - q * m)) ∧
    «div_amod/2» (.integer a) (.integer m) =
      .ok (if a - q * m = 0 then .tuple #[.integer (q - 1), .integer m] else .tuple #[.integer q, .integer (a - q * m)]) ∧
    (0 < m → 0 ≤ a - q * m ∧ a - q * m < m) ∧ (m < 0 → m < a - q * m ∧ a - q * m ≤ 0) := by
  obtain ⟨q, hq, positive, negative⟩ := floor_div_spec a m h
  have hmod : «mod/2» (.integer a) (.integer m) = .ok (.integer (a - q * m)) := by
    rw [«mod/2».eq_def]
    simp [hq]
  refine ⟨q, hmod, ?_, ?_, ?_, positive, negative⟩
  · simp [«div_mod/2», hq]
  · by_cases zero : a - q * m = 0 <;> simp [«amod/2», hmod, Term.getMapKeys, zero]
  · by_cases zero : a - q * m = 0 <;> simp [«div_amod/2», «div_mod/2», hq, zero]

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

theorem compare_gt_decide (a b : Int) : (compare a b = .gt) = (b < a) := by
  apply propext; constructor
  · intro h; exact Int.compare_eq_gt.mp h
  · intro h; exact Int.compare_eq_gt.mpr h

theorem compare_lt_decide (a b : Int) : (compare a b = .lt) = (a < b) := by
  apply propext; constructor
  · intro h; exact Int.compare_eq_lt.mp h
  · intro h; exact Int.compare_eq_lt.mpr h

theorem rebuild (q m a : Int) : q * m + (a - q * m) = a := by omega

open Elixir.Localize.Utils.Math in
open Elixir.Localize.Utils.MathLawsTest in
theorem div_mod_floored (a m : Int) (h : m ≠ 0) : ∃ r, «div_mod/2» (.integer a) (.integer m) = .ok r ∧
    «floored?/3» r (.integer a) (.integer m) = .ok (.atom "true") := by
  obtain ⟨q, hmod, hdm, -, -, positive, negative⟩ := integer_division a m h
  refine ⟨_, hdm, ?_⟩
  by_cases sign : 0 < m
  · have ⟨lo, hi⟩ := positive sign
    have lo' : q * m ≤ a := by omega
    simp [«floored?/3», «floored_range?/2», hmod, Lynx.Except.andAlso, Erlang.erlang.«>/2», Erlang.erlang.«>=/2»,
      Erlang.erlang.«</2», Erlang.erlang.«==/2», rebuild, compare_gt_decide, compare_lt_decide, isGE_decide,
      sign, lo', hi]
  · have ⟨lo, hi⟩ := negative (by omega)
    simp [«floored?/3», «floored_range?/2», hmod, Lynx.Except.andAlso, Erlang.erlang.«>/2», Erlang.erlang.«=</2»,
      Erlang.erlang.«==/2», rebuild, compare_gt_decide, isLE_decide, sign, lo, hi]

open Elixir.Localize.Utils.Math in
open Elixir.Localize.Utils.MathLawsTest in
theorem div_amod_adjusted (a m : Int) (h : m ≠ 0) : ∃ r, «div_amod/2» (.integer a) (.integer m) = .ok r ∧
    «adjusted?/3» r (.integer a) (.integer m) = .ok (.atom "true") := by
  obtain ⟨q, -, -, hamod, hdam, positive, negative⟩ := integer_division a m h
  refine ⟨_, hdam, ?_⟩
  by_cases zero : a - q * m = 0
  · have lowered : (q - 1) * m + m = a := by rw [Int.sub_mul, Int.one_mul]; omega
    by_cases sign : 0 < m
    · simp [zero, hamod, «adjusted?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«>/2»,
        Erlang.erlang.«=</2», Erlang.erlang.«==/2», lowered, compare_gt_decide, sign]
    · have below : m < 0 := by omega
      simp [zero, hamod, «adjusted?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«>/2»,
        Erlang.erlang.«</2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2», lowered, compare_gt_decide,
        compare_lt_decide, sign, below]
  · by_cases sign : 0 < m
    · have ⟨lo, hi⟩ := positive sign
      have lo' : q * m < a := by omega
      simp [zero, hamod, «adjusted?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«>/2»,
        Erlang.erlang.«=</2», Erlang.erlang.«==/2», rebuild, compare_gt_decide, isLE_decide, sign, lo']
      omega
    · have ⟨lo, hi⟩ := negative (by omega)
      have below : a - q * m < 0 := by omega
      have above : m ≤ a - q * m := by omega
      simp [zero, hamod, «adjusted?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«>/2»,
        Erlang.erlang.«</2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2», rebuild, compare_gt_decide,
        compare_lt_decide, isGE_decide, sign, below, above]

/-- What `mod/2` leaves differs from the dividend by a multiple of the divisor. -/
theorem multiple_tmod (q m : Int) (a : Int) (h : a - (a - q * m) = q * m) :
    (a - (a - q * m)).tmod m = 0 := by
  rw [h]; exact Int.mul_tmod_left q m

open Elixir.Localize.Utils.Math in
theorem mod_floored (a m : Int) (h : m ≠ 0) : ∃ r, «mod/2» (.integer a) (.integer m) = .ok r ∧
    «floored_remainder?/3» r (.integer a) (.integer m) = .ok (.atom "true") := by
  obtain ⟨q, hmod, -, -, -, positive, negative⟩ := integer_division a m h
  refine ⟨_, hmod, ?_⟩
  have multiple : (a - (a - q * m)).tmod m = 0 := multiple_tmod q m a (by omega)
  by_cases sign : 0 < m
  · have ⟨lo, hi⟩ := positive sign
    have lo' : q * m ≤ a := by omega
    simp [«floored_remainder?/3», «floored_range?/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», h, multiple,
      Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«</2», Erlang.erlang.«==/2»,
      compare_gt_decide, compare_lt_decide, isGE_decide, sign, lo', hi]
  · have ⟨lo, hi⟩ := negative (by omega)
    simp [«floored_remainder?/3», «floored_range?/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», h, multiple,
      Erlang.erlang.«>/2», Erlang.erlang.«=</2», Erlang.erlang.«==/2», compare_gt_decide, isLE_decide,
      sign, lo, hi]

open Elixir.Localize.Utils.Math in
theorem amod_adjusted (a m : Int) (h : m ≠ 0) : ∃ r, «amod/2» (.integer a) (.integer m) = .ok r ∧
    «adjusted_remainder?/3» r (.integer a) (.integer m) = .ok (.atom "true") := by
  obtain ⟨q, -, -, hamod, -, positive, negative⟩ := integer_division a m h
  refine ⟨_, hamod, ?_⟩
  by_cases zero : a - q * m = 0
  · have multiple : (a - m).tmod m = 0 := by
      rw [show a - m = (q - 1) * m by rw [Int.sub_mul, Int.one_mul]; omega]
      exact Int.mul_tmod_left _ m
    by_cases sign : 0 < m
    · simp [zero, «adjusted_remainder?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», h,
        multiple, Erlang.erlang.«>/2», Erlang.erlang.«=</2», Erlang.erlang.«==/2», compare_gt_decide, sign]
    · have below : m < 0 := by omega
      simp [zero, «adjusted_remainder?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», h,
        multiple, Erlang.erlang.«>/2», Erlang.erlang.«</2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2»,
        compare_gt_decide, compare_lt_decide, sign, below]
  · have multiple : (a - (a - q * m)).tmod m = 0 := multiple_tmod q m a (by omega)
    by_cases sign : 0 < m
    · have ⟨lo, hi⟩ := positive sign
      have lo' : q * m < a := by omega
      simp [zero, «adjusted_remainder?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», h,
        multiple, Erlang.erlang.«>/2», Erlang.erlang.«=</2», Erlang.erlang.«==/2», compare_gt_decide, isLE_decide,
        sign, lo']
      omega
    · have ⟨lo, hi⟩ := negative (by omega)
      have below : a - q * m < 0 := by omega
      have above : m ≤ a - q * m := by omega
      simp [zero, «adjusted_remainder?/3», «adjusted_range?/2», Lynx.Except.andAlso, Erlang.erlang.«rem/2», h,
        multiple, Erlang.erlang.«>/2», Erlang.erlang.«</2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2»,
        compare_gt_decide, compare_lt_decide, isGE_decide, sign, below, above]

end Elixir.Localize.Utils.MathLawsTest
