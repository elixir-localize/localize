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

For the group's carry law, `rval` and `incR` model the kept digits least
significant first, as `round_digit_list/4` holds them, and `carries_holds`
shows the rounded digits spell the kept value plus one exactly when
`increment?/5` says so, one digit longer exactly when that sum is a power
of ten.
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

theorem reverse_eval (l acc : List Int) :
    «reverse_digits/2» (Term.list (l.map .integer)) (Term.list (acc.map .integer)) =
      .ok (Term.list ((l.reverse ++ acc).map .integer)) := by
  induction l generalizing acc with
  | nil => simp [«reverse_digits/2», Term.list]
  | cons d ds ih =>
    have := ih (d :: acc)
    simp only [List.map_cons, Term.list] at this ⊢
    simp [«reverse_digits/2», this]

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem split_eval (l acc : List Int) (c : Nat) :
    «split_digits/3» (Term.list (l.map .integer)) (.integer c) (Term.list (acc.map .integer)) =
      .ok (.tuple #[Term.list (((l.take c).reverse ++ acc).map .integer), Term.list ((l.drop c).map .integer)]) := by
  induction l generalizing c acc with
  | nil =>
    rw [«split_digits/3».eq_def]
    cases c with
    | zero => simp [Erlang.erlang.«=</2», Term.list]
    | succ k =>
      have ng : ¬ ((k : Int) + 1 ≤ 0) := by omega
      simp [Erlang.erlang.«=</2», Term.list, isLE_decide, ng]
  | cons d ds ih =>
    cases c with
    | zero =>
      rw [«split_digits/3».eq_def]
      simp [Erlang.erlang.«=</2»]
    | succ k =>
      have := ih (d :: acc) k
      simp only [List.map_cons, Term.list] at this ⊢
      rw [«split_digits/3».eq_def]
      have ng : ¬ ((k : Int) + 1 ≤ 0) := by omega
      simp [Erlang.erlang.«=</2», isLE_decide, ng, this]

/-- The number digits spell when held least significant first. -/
def rval : List Int → Int
  | [] => 0
  | d :: ds => d + 10 * rval ds

/-- Adds one to digits held least significant first, as `increment_reversed/1` does, and says whether a new leading digit was needed. -/
def incR : List Int → List Int × Bool
  | [] => ([1], true)
  | d :: ds => if d = 9 then (0 :: (incR ds).1, (incR ds).2) else ((d + 1) :: ds, false)

theorem incr_eval (r : List Int) :
    «increment_reversed/1» (Term.list (r.map .integer)) =
      .ok (.tuple #[Term.list ((incR r).1.map .integer), boolAtom (incR r).2]) := by
  induction r with
  | nil => rw [«increment_reversed/1».eq_def]; simp [Term.list, incR, boolAtom]
  | cons d ds ih =>
    simp only [List.map_cons, Term.list] at ih ⊢
    by_cases nine : d = 9
    · subst nine
      rw [«increment_reversed/1».eq_def]
      simp [ih, incR, Term.list]
    · rw [«increment_reversed/1».eq_def]
      split
      · rename_i heq; simp at heq; exact absurd heq.1 nine
      · rename_i heq; simp at heq; obtain ⟨rfl, rfl⟩ := heq
        simp [incR, nine, Term.list, boolAtom]
      · rename_i heq; simp at heq
      · rename_i _ h _; exact (h _ _ rfl).elim

/-- Every element is a decimal digit. -/
def valid (l : List Int) : Prop := ∀ d ∈ l, 0 ≤ d ∧ d ≤ 9

theorem rval_bounds (r : List Int) (h : valid r) : 0 ≤ rval r ∧ rval r < 10 ^ r.length := by
  induction r with
  | nil => simp [rval]
  | cons d ds ih =>
    have hd := h d (by simp)
    have ⟨lo, hi⟩ := ih (fun x m => h x (by simp [m]))
    simp only [rval, List.length_cons, Int.pow_succ]
    generalize 10 ^ ds.length = P at hi
    omega

/-- `incR` adds one, keeps the digits valid, and lengthens them by one exactly when the sum is a power of ten. -/
theorem incR_spec (r : List Int) (h : valid r) :
    rval (incR r).1 = rval r + 1 ∧ valid (incR r).1 ∧
    (incR r).1.length = r.length + (if (incR r).2 then 1 else 0) ∧
    ((incR r).2 = true ↔ rval r + 1 = 10 ^ r.length) := by
  induction r with
  | nil => simp [incR, rval, valid]
  | cons d ds ih =>
    have hd := h d (by simp)
    have hds : valid ds := fun x m => h x (by simp [m])
    have ⟨v, ok, len, carry⟩ := ih hds
    have ⟨lo, hi⟩ := rval_bounds ds hds
    by_cases nine : d = 9
    · subst nine
      simp only [incR, ite_true, rval, List.length_cons, Int.pow_succ]
      refine ⟨by rw [v]; omega, ?_, by rw [len]; split <;> omega, ?_⟩
      · intro x m; simp at m; rcases m with rfl | m
        · omega
        · exact ok x m
      · rw [carry]; generalize 10 ^ ds.length = P at hi ⊢; omega
    · simp only [incR, nine, ite_false, rval, List.length_cons, Int.pow_succ]
      refine ⟨by omega, ?_, by simp, ?_⟩
      · intro x m; simp at m; rcases m with rfl | m
        · omega
        · exact hds x m
      · simp; generalize 10 ^ ds.length = P at hi ⊢; omega

theorem rval_append (a b : List Int) : rval (a ++ b) = rval a + 10 ^ a.length * rval b := by
  induction a with
  | nil => simp [rval]
  | cons d ds ih =>
    simp only [List.cons_append, rval, ih, List.length_cons, Int.pow_succ, Int.mul_add]
    ac_rfl

theorem spell_rval (l : List Int) : spell l 0 = rval l.reverse := by
  induction l with
  | nil => simp [spell, rval]
  | cons d ds ih =>
    simp only [spell, List.reverse_cons, rval_append, rval, List.length_reverse]
    rw [spell_shift, ih]
    simp
    ac_rfl

theorem take_eval (l : List Int) (c : Nat) :
    «take/2» (Term.list (l.map .integer)) (.integer c) = .ok (Term.list ((l.take c).map .integer)) := by
  induction l generalizing c with
  | nil =>
    rw [«take/2».eq_def]
    cases c with
    | zero => simp [Erlang.erlang.«=</2», Term.list]
    | succ k =>
      have ng : ¬ ((k : Int) + 1 ≤ 0) := by omega
      simp [Erlang.erlang.«=</2», Term.list, isLE_decide, ng]
  | cons d ds ih =>
    cases c with
    | zero => rw [«take/2».eq_def]; simp [Erlang.erlang.«=</2», Term.list]
    | succ k =>
      have := ih k
      simp only [List.map_cons, Term.list] at this ⊢
      rw [«take/2».eq_def]
      have ng : ¬ ((k : Int) + 1 ≤ 0) := by omega
      simp [Erlang.erlang.«=</2», isLE_decide, ng, this, Term.list]

theorem drop_eval (l : List Int) (c : Nat) :
    «drop/2» (Term.list (l.map .integer)) (.integer c) = .ok (Term.list ((l.drop c).map .integer)) := by
  induction l generalizing c with
  | nil =>
    rw [«drop/2».eq_def]
    cases c with
    | zero => simp [Erlang.erlang.«=</2», Term.list]
    | succ k =>
      have ng : ¬ ((k : Int) + 1 ≤ 0) := by omega
      simp [Erlang.erlang.«=</2», Term.list, isLE_decide, ng]
  | cons d ds ih =>
    cases c with
    | zero => rw [«drop/2».eq_def]; simp [Erlang.erlang.«=</2»]
    | succ k =>
      have := ih k
      simp only [List.map_cons, Term.list] at this ⊢
      rw [«drop/2».eq_def]
      have ng : ¬ ((k : Int) + 1 ≤ 0) := by omega
      simp [Erlang.erlang.«=</2», isLE_decide, ng, this]

theorem last_eval (init : List Int) (x : Int) :
    «last/1» (Term.list ((init ++ [x]).map .integer)) = .ok (.integer x) := by
  induction init with
  | nil => simp [«last/1», Term.list]
  | cons d ds ih =>
    cases ds with
    | nil => simp [«last/1», Term.list]
    | cons e es =>
      simp only [List.cons_append, List.map_cons, List.map_append, List.map_nil, Term.list] at ih ⊢
      rw [«last/1».eq_def]
      simp [ih]

theorem digits_true (l : List Int) (h : valid l) : «digits?/1» (Term.list (l.map .integer)) = .ok (.atom "true") := by
  induction l with
  | nil => simp [«digits?/1», Term.list]
  | cons d ds ih =>
    have hd := h d (by simp)
    simp only [List.map_cons, Term.list] at ih ⊢
    have hlo : (compare d 0).isGE = true := by rw [isGE_decide]; simp; omega
    have hhi : (compare d 9).isLE = true := by rw [isLE_decide]; simp; omega
    simp [«digits?/1», «digit?/1», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
      Erlang.erlang.«=</2», hlo, hhi, ih (fun x m => h x (by simp [m]))]

theorem increment_bool (p : Bool) (ls tie : Int) (rest : List Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") :
    ∃ b, «increment?/5» (boolAtom p) (.integer ls) (.integer tie) (Term.list (rest.map .integer)) (.atom mode) =
      .ok (boolAtom b) := by
  have hd := discarded_eval tie rest
  have classes : cls tie rest = "exact" ∨ cls tie rest = "below_half" ∨ cls tie rest = "half" ∨
      cls tie rest = "above_half" := by
    unfold cls
    repeat' split
    all_goals simp
  rcases classes with c | c | c | c <;> rw [c] at hd <;>
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> cases p <;>
    simp [«increment?/5», «rounds_away?/4», hd, boolAtom, Erlang.erlang.«not/1», Erlang.erlang.«==/2»,
      Erlang.erlang.«rem/2»] <;>
    first
      | exact ⟨true, by simp [boolAtom]⟩
      | exact ⟨false, by simp [boolAtom]⟩
      | (by_cases odd : ls.tmod 2 = 1 <;> simp [odd])

theorem spell_lt (K : List Int) (h : valid K) : 0 ≤ spell K 0 ∧ spell K 0 < 10 ^ K.length := by
  rw [spell_rval, ← List.length_reverse]
  exact rval_bounds _ (fun x m => h x (List.mem_reverse.mp m))

/-- `carried?/5` holds when the rounded digits spell the kept value plus the bump, with the length and carry that implies. -/
theorem carried_true (R K : List Int) (q : Bool) (β : Int) (dd p m : Term) (hR : valid R)
    (hb : «bump/4» (Term.list (K.map .integer)) dd p m = .ok (.integer β))
    (hv : spell R 0 = spell K 0 + β) (hl : R.length = K.length + (if q then 1 else 0))
    (hc : q = true ↔ spell K 0 + β = 10 ^ K.length) :
    «carried?/5» (.tuple #[Term.list (R.map .integer), boolAtom q]) (Term.list (K.map .integer)) dd p m =
      .ok (.atom "true") := by
  cases q <;> simp at hl hc <;>
    simp [«carried?/5», hb, spell_value, digits_true R hR, ten_to_nat, Erlang.erlang.«==/2»,
      Lynx.Except.andAlso, «carry_digit/1», boolAtom, hv, hl, hc]

theorem kept_unchanged (K : List Int) (hK : valid K) (dd p m : Term)
    (hb : «bump/4» (Term.list (K.map .integer)) dd p m = .ok (.integer 0)) :
    «carried?/5» (.tuple #[Term.list (K.map .integer), boolAtom false]) (Term.list (K.map .integer)) dd p m =
      .ok (.atom "true") := by
  have := spell_lt K hK
  exact carried_true K K false 0 dd p m hK hb (by simp) (by simp) (by simp; omega)

/-- `round_digit_list/4` keeps the digits up to the rounding position, adds the bump and carries. -/
theorem carries_holds (digits : List Int) (c : Nat) (p : Bool) (mode : String) (hv : valid digits)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") :
    «round_digit_list_carries:ensures/4» (Term.list (digits.map .integer)) (.integer c) (boolAtom p) (.atom mode) =
      .ok (.atom "true") := by
  have hsplit := split_eval digits [] (c + 1)
  have htake := take_eval digits (c + 1)
  have hdrop := drop_eval digits (c + 1)
  push_cast at hsplit htake hdrop
  have hK : valid (digits.take (c + 1)) := fun x m => hv x (List.mem_of_mem_take m)
  have hD : valid (digits.drop (c + 1)) := fun x m => hv x (List.mem_of_mem_drop m)
  have hlen : digits.drop (c + 1) ≠ [] → (digits.take (c + 1)).length = c + 1 := by
    intro ne
    have : c + 1 < digits.length := by
      rcases Nat.lt_or_ge (c + 1) digits.length with h | h
      · exact h
      · exact absurd (List.drop_eq_nil_of_le h) ne
    simp; omega
  generalize digits.take (c + 1) = K at *
  generalize digits.drop (c + 1) = Dd at *
  simp only [List.append_nil, List.map_nil, Term.list] at hsplit
  cases Dd with
  | nil =>
    have hb : «bump/4» (Term.list (K.map .integer)) .nil (boolAtom p) (.atom mode) = .ok (.integer 0) := by
      simp [«bump/4»]
    have := reverse_eval K.reverse []
    simp only [List.reverse_reverse, List.append_nil, List.map_nil, List.map_reverse, Term.list] at this
    simp [«round_digit_list_carries:ensures/4», «round_digit_list/4», hsplit, htake, hdrop,
      «round_kept/4», Term.list, this]
    simpa [Term.list, boolAtom] using kept_unchanged K hK _ _ _ hb
  | cons tie rest =>
    have hKlen := hlen (by simp)
    obtain ⟨x, tl, hrev⟩ : ∃ x tl, K.reverse = x :: tl := by
      cases h : K.reverse with
      | nil => simp at h; subst h; simp at hKlen
      | cons x tl => exact ⟨x, tl, rfl⟩
    have hKeq : K = tl.reverse ++ [x] := by rw [← List.reverse_reverse K, hrev]; simp
    have hrev' : (K.map Term.integer).reverse = .integer x :: tl.map .integer := by
      rw [← List.map_reverse, hrev]; simp
    have hlast : «last/1» (Term.list (K.map .integer)) = .ok (.integer x) := by
      rw [hKeq]; exact last_eval _ x
    obtain ⟨b, hinc⟩ := increment_bool p x tie rest mode hm
    have hKrv : valid (x :: tl) := fun d m => hK d (by rw [← List.mem_reverse, hrev]; exact m)
    have ⟨iv, iok, ilen, icarry⟩ := incR_spec (x :: tl) hKrv
    have hinc_eval := incr_eval (x :: tl)
    simp only [List.map_cons, Term.list] at hinc_eval
    have hspell : spell K 0 = rval (x :: tl) := by rw [spell_rval, hrev]
    have hKl : K.length = (x :: tl).length := by rw [← List.length_reverse, hrev]
    generalize incR (x :: tl) = I at *
    have hrevI := reverse_eval I.1 []
    simp only [List.append_nil, List.map_nil, List.map_reverse, Term.list] at hrevI
    have hrevK := reverse_eval K.reverse []
    simp only [List.reverse_reverse, List.append_nil, List.map_nil, List.map_reverse, Term.list] at hrevK
    rw [hrev'] at hrevK
    simp only [Term.list] at hrevK
    cases b
    · have hf : boolAtom false = .atom "false" := rfl
      rw [hf] at hinc
      have hb : «bump/4» (Term.list (K.map .integer)) (.cons (.integer tie) (Term.list (rest.map .integer)))
          (boolAtom p) (.atom mode) = .ok (.integer 0) := by
        simp [«bump/4», hlast, hinc]
      simp [«round_digit_list_carries:ensures/4», «round_digit_list/4», hsplit, htake, hdrop,
        «round_kept/4», Term.list, hrev', hinc, hrevK]
      simpa [Term.list, boolAtom] using kept_unchanged K hK _ _ _ hb
    · have ht : boolAtom true = .atom "true" := rfl
      rw [ht] at hinc
      have hb : «bump/4» (Term.list (K.map .integer)) (.cons (.integer tie) (Term.list (rest.map .integer)))
          (boolAtom p) (.atom mode) = .ok (.integer 1) := by
        simp [«bump/4», hlast, hinc]
      have hR : valid I.1.reverse := fun d m => iok d (List.mem_reverse.mp m)
      have key := carried_true I.1.reverse K I.2 1 _ _ _ hR hb
        (by rw [spell_rval, List.reverse_reverse, iv, hspell])
        (by rw [List.length_reverse, ilen, hKl])
        (by rw [icarry, hspell, hKl])
      simp [«round_digit_list_carries:ensures/4», «round_digit_list/4», hsplit, htake, hdrop,
        «round_kept/4», Term.list, hrev', hinc, hinc_eval, hrevI]
      simpa [Term.list] using key

end Elixir.Localize.Utils.MathLawsTest
