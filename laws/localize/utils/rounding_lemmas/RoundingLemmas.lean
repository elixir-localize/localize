module

public import Elixir.Localize.Utils.MathLawsTest

@[expose] public section

/-!
Lemmas for the group "rounding table" of `Localize.Utils.MathLawsTest`.
`discarded/2` classes the discarded digits by their first digit and whether
the rest are all zero (`cls`), and `classify` shows each class is how the
value of those digits compares with half a unit of the kept place, so
`increment_holds` checks each rounding mode, in each class and for either
sign, against the law's numeric definition `away?/5`.
-/

open Lynx
open Elixir.Localize.Utils.Math

namespace Elixir.Localize.Utils.MathLawsTest

/-- Every digit of the list is zero. -/
def allZero (l : List Int) : Bool := l.all (· == 0)

theorem zero_digits_eval (l : List Int) :
    «zero_digits?/1» (Term.list (l.map .integer)) = .ok (if allZero l then .atom "true" else .atom "false") := by
  induction l with
  | nil => rw [«zero_digits?/1».eq_def]; simp [Term.list, allZero]
  | cons d ds ih =>
    simp only [List.map_cons, Term.list] at ih ⊢
    by_cases z : d = 0
    · subst z
      rw [«zero_digits?/1».eq_def]
      simp only [allZero] at ih
      simp [ih, allZero]
    · rw [«zero_digits?/1».eq_def]
      split
      · rename_i heq; simp at heq
      · rename_i heq; simp at heq; exact absurd heq.1 z
      · simp [allZero, z]
      · rename_i _ _ h3; exact (h3 _ _ rfl).elim

/-- The class `discarded/2` gives the digits a rounding discards. -/
def cls (tie : Int) (rest : List Int) : String :=
  if tie = 0 then (if allZero rest then "exact" else "below_half")
  else if tie = 5 then (if allZero rest then "half" else "above_half")
  else if tie < 5 then "below_half" else "above_half"

theorem discarded_eval (tie : Int) (rest : List Int) :
    «discarded/2» (.integer tie) (Term.list (rest.map .integer)) = .ok (.atom (cls tie rest)) := by
  by_cases t0 : tie = 0
  · subst t0
    by_cases a : allZero rest <;>
      simp [«discarded/2», zero_digits_eval, a, cls, Term.isMember]
  · by_cases t5 : tie = 5
    · subst t5
      by_cases a : allZero rest <;>
        simp [«discarded/2», zero_digits_eval, a, cls, Term.isMember]
    · rw [«discarded/2».eq_def]
      split
      · rename_i heq; simp at heq; omega
      · rename_i heq; simp at heq; omega
      · by_cases lt : tie < 5
        · simp [cls, t0, t5, lt, Erlang.erlang.«</2», Int.compare_eq_lt.mpr lt]
        · have nlt : compare tie 5 ≠ .lt := by rw [Ne, Int.compare_eq_lt]; exact lt
          simp [cls, t0, t5, lt, Erlang.erlang.«</2», nlt]

/-- The number a list of digits spells after `value`. -/
def spell : List Int → Int → Int
  | [], value => value
  | digit :: digits, value => spell digits (value * 10 + digit)

theorem spell_shift (digits : List Int) (value : Int) :
    spell digits value = value * 10 ^ digits.length + spell digits 0 := by
  induction digits generalizing value with
  | nil => simp [spell]
  | cons digit digits ih =>
    simp only [spell, List.length_cons]
    rw [ih (value * 10 + digit), ih (0 * 10 + digit)]
    rw [Int.pow_succ]
    simp [Int.add_mul, Int.mul_assoc]
    ac_rfl

theorem spell_bounds (digits : List Int) (h : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) :
    0 ≤ spell digits 0 ∧ spell digits 0 < 10 ^ digits.length ∧ (spell digits 0 = 0 ↔ allZero digits = true) := by
  induction digits with
  | nil => simp [spell, allZero]
  | cons digit digits ih =>
    have hd := h digit (by simp)
    have ⟨lo, hi, zero⟩ := ih (fun d m => h d (by simp [m]))
    have shift := spell_shift digits (0 * 10 + digit)
    simp only [spell] at shift ⊢
    rw [shift]
    have hp : (0 : Int) < 10 ^ digits.length := Int.pow_pos (by decide)
    have expand : (0 * 10 + digit) * 10 ^ digits.length = digit * 10 ^ digits.length := by simp
    rw [expand]
    simp only [List.length_cons, Int.pow_succ]
    generalize 10 ^ digits.length = P at hp hi ⊢
    have range : digit = 0 ∨ digit = 1 ∨ digit = 2 ∨ digit = 3 ∨ digit = 4 ∨ digit = 5 ∨ digit = 6 ∨
        digit = 7 ∨ digit = 8 ∨ digit = 9 := by omega
    simp only [allZero, List.all_cons, Bool.and_eq_true, beq_iff_eq] at zero ⊢
    rcases range with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
      refine ⟨by omega, by omega, ?_⟩ <;> simp [zero] <;> omega

/-- The class of the discarded digits is how their value compares with half the scale. -/
theorem classify (tie : Int) (rest : List Int) (ht : 0 ≤ tie ∧ tie ≤ 9) (hr : ∀ d ∈ rest, 0 ≤ d ∧ d ≤ 9) :
    (cls tie rest = "exact" ∧ spell (tie :: rest) 0 = 0) ∨
    (cls tie rest = "below_half" ∧ 0 < spell (tie :: rest) 0 ∧ 2 * spell (tie :: rest) 0 < 10 ^ (rest.length + 1)) ∨
    (cls tie rest = "half" ∧ 0 < spell (tie :: rest) 0 ∧ 2 * spell (tie :: rest) 0 = 10 ^ (rest.length + 1)) ∨
    (cls tie rest = "above_half" ∧ 0 < spell (tie :: rest) 0 ∧ 10 ^ (rest.length + 1) < 2 * spell (tie :: rest) 0) := by
  have ⟨lo, hi, zero⟩ := spell_bounds rest hr
  have shift := spell_shift rest (0 * 10 + tie)
  have hp : (0 : Int) < 10 ^ rest.length := Int.pow_pos (by decide)
  simp only [spell]
  rw [shift, Int.pow_succ]
  have expand : (0 * 10 + tie) * 10 ^ rest.length = tie * 10 ^ rest.length := by simp
  rw [expand]
  generalize 10 ^ rest.length = P at hp hi ⊢
  generalize spell rest 0 = V at lo hi zero ⊢
  have range : tie = 0 ∨ tie = 1 ∨ tie = 2 ∨ tie = 3 ∨ tie = 4 ∨ tie = 5 ∨ tie = 6 ∨
      tie = 7 ∨ tie = 8 ∨ tie = 9 := by omega
  by_cases a : allZero rest = true
  · have v0 : V = 0 := zero.mpr a
    rcases range with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [cls, a] <;> omega
  · have v0 : V ≠ 0 := fun h => a (zero.mp h)
    rcases range with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> simp [cls, a] <;> omega

theorem spell_value (digits : List Int) (value : Int) :
    «digits_value/2» (Term.list (digits.map .integer)) (.integer value) = .ok (.integer (spell digits value)) := by
  induction digits generalizing value with
  | nil => simp [«digits_value/2», spell]
  | cons digit digits ih => simp [«digits_value/2», spell, ih]

theorem ten_to_nat (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem compare_gt_decide (a b : Int) : (compare a b = .gt) = (b < a) := by
  apply propext; constructor
  · intro h; exact Int.compare_eq_gt.mp h
  · intro h; exact Int.compare_eq_gt.mpr h

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

/-- The atom an Elixir boolean is. -/
def boolAtom (b : Bool) : Term := if b then .atom "true" else .atom "false"

set_option linter.unusedSimpArgs false in
/-- `increment?/5` follows each mode's definition; the cases share one simp set. -/
theorem increment_holds (positive : Bool) (ls tie : Int) (rest : List Int) (mode : String)
    (ht : 0 ≤ tie ∧ tie ≤ 9) (hr : ∀ d ∈ rest, 0 ≤ d ∧ d ≤ 9)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") :
    «increment_follows_mode:ensures/5» (boolAtom positive) (.integer ls) (.integer tie)
      (Term.list (rest.map .integer)) (.atom mode) = .ok (.atom "true") := by
  have hv : «digits_value/2» (.cons (.integer tie) (Term.list (rest.map .integer))) (.integer 0) =
      .ok (.integer (spell (tie :: rest) 0)) := by simpa [Term.list] using spell_value (tie :: rest) 0
  have hs : «ten_to/1» (.integer ((rest.length : Int) + 1)) = .ok (.integer ((10 : Int) ^ (rest.length + 1))) := by
    simpa using ten_to_nat (rest.length + 1)
  have hl : Erlang.erlang.«length/1» (Term.list (rest.map .integer)) = .ok (.integer rest.length) := by simp
  have hd := discarded_eval tie rest
  have hpos : (0 : Int) < 10 ^ (rest.length + 1) := Int.pow_pos (by decide)
  by_cases odd : ls.tmod 2 = 1
  all_goals
    rcases classify tie rest ht hr with ⟨c, d0⟩ | ⟨c, dpos, dlt⟩ | ⟨c, dpos, deq⟩ | ⟨c, dpos, dgt⟩
    all_goals
      rw [c] at hd
      generalize spell (tie :: rest) 0 = D at *
      generalize (10 : Int) ^ (rest.length + 1) = S at *
    · subst d0
      have f1 : ¬ S ≤ 0 := by omega
      have f0 : ¬ S < 0 := by omega
      have f2 : ¬ 0 = S := by omega
      rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> cases positive <;>
        simp [*, «increment_follows_mode:ensures/5», «increment?/5», «rounds_away?/4», «away?/5», boolAtom,
          Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2», Erlang.erlang.«*/2», Erlang.erlang.«rem/2»,
          Erlang.erlang.«not/1», Erlang.erlang.«+/2», Lynx.Except.andAlso, Lynx.Except.orElse, compare_gt_decide,
          isGE_decide]
    · have f1 : ¬ S ≤ 2 * D := by omega
      have f2 : ¬ 2 * D = S := by omega
      have f3 : ¬ S < 2 * D := by omega
      rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> cases positive <;>
        simp [*, «increment_follows_mode:ensures/5», «increment?/5», «rounds_away?/4», «away?/5», boolAtom,
          Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2», Erlang.erlang.«*/2», Erlang.erlang.«rem/2»,
          Erlang.erlang.«not/1», Erlang.erlang.«+/2», Lynx.Except.andAlso, Lynx.Except.orElse, compare_gt_decide,
          isGE_decide]
    · have f1 : S ≤ 2 * D := by omega
      have f3 : ¬ S < 2 * D := by omega
      rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> cases positive <;>
        simp [*, «increment_follows_mode:ensures/5», «increment?/5», «rounds_away?/4», «away?/5», boolAtom,
          Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2», Erlang.erlang.«*/2», Erlang.erlang.«rem/2»,
          Erlang.erlang.«not/1», Erlang.erlang.«+/2», Lynx.Except.andAlso, Lynx.Except.orElse, compare_gt_decide,
          isGE_decide]
    · have f1 : S ≤ 2 * D := by omega
      have f2 : ¬ 2 * D = S := by omega
      rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> cases positive <;>
        simp [*, «increment_follows_mode:ensures/5», «increment?/5», «rounds_away?/4», «away?/5», boolAtom,
          Erlang.erlang.«>/2», Erlang.erlang.«>=/2», Erlang.erlang.«==/2», Erlang.erlang.«*/2», Erlang.erlang.«rem/2»,
          Erlang.erlang.«not/1», Erlang.erlang.«+/2», Lynx.Except.andAlso, Lynx.Except.orElse, compare_gt_decide,
          isGE_decide]

theorem boolean_of (t : Term) (h : Erlang.erlang.«is_boolean/1» t = .ok Term.true) : ∃ b, t = boolAtom b := by
  cases t <;> simp [Erlang.erlang.«is_boolean/1», Term.true] at h
  rename_i a
  by_cases ht : a = "true"
  · exact ⟨true, by simp [boolAtom, ht]⟩
  · by_cases hf : a = "false"
    · exact ⟨false, by simp [boolAtom, hf]⟩
    · simp_all

theorem digit_of (t : Term) (h : «digit?/1» t = .ok Term.true) : ∃ n, t = .integer n ∧ 0 ≤ n ∧ n ≤ 9 := by
  simp only [«digit?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
  obtain ⟨⟨hi, hlo⟩, hhi⟩ := h
  obtain ⟨n, rfl⟩ : ∃ n, t = .integer n := by
    cases t <;> simp [Erlang.erlang.«is_integer/1», Term.false] at hi ⊢
  simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2»] at hlo hhi
  have h0 : ¬ n < 0 := fun lt => hlo (Int.compare_eq_lt.mpr lt)
  have h9 : ¬ 9 < n := fun gt => hhi (Int.compare_eq_gt.mpr gt)
  exact ⟨n, rfl, by omega, by omega⟩

theorem digits_of : ∀ (term : Term), «digits?/1» term = .ok Term.true →
    ∃ digits : List Int, term = Term.list (digits.map .integer) ∧ ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9
  | .nil, _ => ⟨[], rfl, by simp⟩
  | .cons head tail, h => by
    simp only [«digits?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨hd, rest⟩ := h
    obtain ⟨n, rfl, lo, hi⟩ := digit_of head (by simpa [Term.true] using hd)
    obtain ⟨digits, rfl, bounds⟩ := digits_of tail (by simpa [Term.true] using rest)
    refine ⟨n :: digits, rfl, ?_⟩
    intro d member
    rcases List.mem_cons.mp member with rfl | member
    · exact ⟨lo, hi⟩
    · exact bounds d member
  | .integer _, h | .float _, h | .atom _, h | .reference _, h | .function _ _ _ _ _, h
  | .pid _, h | .tuple _, h | .map _, h | .bitstring _ _ _, h => by simp [«digits?/1»] at h

theorem mode_of (t : Term) (h : «mode?/1» t = .ok Term.true) : ∃ m, t = .atom m ∧
    (m = "down" ∨ m = "up" ∨ m = "ceiling" ∨ m = "floor" ∨ m = "half_up" ∨ m = "half_down" ∨ m = "half_even") := by
  cases t <;> simp [«mode?/1», Lynx.Except.orElse, Erlang.erlang.«==/2», Term.true] at h
  rename_i a
  refine ⟨a, rfl, ?_⟩
  by_cases h1 : a = "down" <;> by_cases h2 : a = "up" <;> by_cases h3 : a = "ceiling" <;>
    by_cases h4 : a = "floor" <;> by_cases h5 : a = "half_up" <;> by_cases h6 : a = "half_down" <;>
    simp_all

end Elixir.Localize.Utils.MathLawsTest
