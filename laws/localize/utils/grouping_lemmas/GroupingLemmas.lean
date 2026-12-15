module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for the group "grouping" of `Localize.Utils.DigitsLawsTest`.
`placeM` models `place_separators/5`, which reads the integer digits from
the right. `tModel` places a separator before a digit once a boundary
count of digits has been read, and a phase invariant (`Phase`) shows the
two agree. Reversed, `tModel` over the reversed digits is `leftModel`, the
specification's reading from the left, and `separated?/5` holds of it.
`group_fraction/3` is `placeM` over the digits as they come, so it is
`tModel` with both sizes equal, whose boundaries are the positive
multiples of the size `fraction_separated?/4` expects.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- `place_separators/5` as a list function, in the order it reads its digits: `placed` is built by
putting this list on it in reverse. -/
def placeM (sep : Term) : List Term → Nat → Nat → List Term
  | [], _, _ => []
  | x :: xs, 0, 0 => sep :: x :: xs
  | x :: xs, 0, r + 1 => sep :: x :: placeM sep xs r (r + 1)
  | x :: xs, l + 1, r => x :: placeM sep xs l r

/-- A count of zero with digits left puts a separator and starts a group of `rest`. -/
theorem place_step_reset (sep x xs placed : Term) (r : Nat) :
    «place_separators/5» (.cons x xs) (.integer 0) (.integer ((r : Int) + 1)) sep placed =
      «place_separators/5» (.cons x xs) (.integer ((r : Int) + 1)) (.integer ((r : Int) + 1)) sep
        (.cons sep placed) := by
  rw [«place_separators/5».eq_def]
  have : ((r : Int) + 1) ≠ 0 := by omega
  simp [this]

/-- A positive count places a digit and counts down. -/
theorem place_step_digit (sep x xs placed : Term) (l : Nat) (r : Int) :
    «place_separators/5» (.cons x xs) (.integer ((l : Int) + 1)) (.integer r) sep placed =
      «place_separators/5» xs (.integer l) (.integer r) sep (.cons x placed) := by
  rw [«place_separators/5».eq_def]
  have : ((l : Int) + 1) ≠ 0 := by omega
  simp [this]

/-- `place_separators/5` is `placeM`. -/
theorem place_eval (sep : Term) (r : Nat) : ∀ (xs : List Term) (l : Nat) (placed : List Term),
    «place_separators/5» (Term.list xs) (.integer l) (.integer r) sep (Term.list placed) =
      .ok (Term.list ((placeM sep xs l r).reverse ++ placed)) := by
  intro xs
  induction xs with
  | nil => intro l placed; rw [«place_separators/5».eq_def]; simp [placeM]
  | cons x xs ih =>
    intro l placed
    rcases l with _ | l
    · rcases r with _ | r
      · rw [«place_separators/5».eq_def]
        have := Erlang.lists.«reverse/2_lists» (x :: xs) (sep :: placed)
        simp at this
        simp [placeM, this]
      · have h := ih r (x :: sep :: placed)
        have s1 := place_step_reset sep x (Term.list xs) (Term.list placed) r
        have s2 := place_step_digit sep x (Term.list xs) (.cons sep (Term.list placed)) r ((r : Int) + 1)
        push_cast at h ⊢
        simp only [Term.list] at h ⊢
        rw [s1, s2, h]
        simp [placeM]
    · have h := ih l (x :: placed)
      have s := place_step_digit sep x (Term.list xs) (Term.list placed) l r
      push_cast at h ⊢
      simp only [Term.list] at h ⊢
      rw [s, h]
      simp [placeM]

/-- `boundary?/3`: `n` digits to the right is the primary size, or the primary size plus a multiple of
the secondary one. -/
def bnd (n f r : Int) : Bool :=
  decide (f ≤ n) && (decide (n = f) || (decide (0 < r) && decide ((n - f).tmod r = 0)))

/-- The atom an Elixir boolean is. -/
def boolAtom (b : Bool) : Term := if b then .atom "true" else .atom "false"

/-- `isGE` of an integer comparison as a decision. -/
theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  rcases Int.lt_trichotomy a b with h | h | h
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · rw [Int.compare_eq_eq.mpr h]; simp; omega
  · rw [Int.compare_eq_gt.mpr h]; simp; omega

/-- A greater-than comparison as a proposition. -/
theorem gt_decide (a b : Int) : (compare a b = .gt) = (b < a) := by
  rcases Int.lt_trichotomy a b with h | h | h
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · rw [Int.compare_eq_eq.mpr h]; simp; omega
  · rw [Int.compare_eq_gt.mpr h]; simpa using h

set_option linter.unusedSimpArgs false in
/-- `boundary?/3` on integers is `bnd`. -/
theorem boundary_eval (n f r : Int) :
    «boundary?/3» (.integer n) (.integer f) (.integer r) = .ok (boolAtom (bnd n f r)) := by
  by_cases c : 0 < r
  · have hr0 : r ≠ 0 := by omega
    by_cases a : f ≤ n <;> by_cases b : n = f <;> by_cases d : (n - f).tmod r = 0 <;>
      simp [«boundary?/3», bnd, boolAtom, Erlang.erlang.«>=/2», Erlang.erlang.«==/2», Erlang.erlang.«>/2»,
        Erlang.erlang.«-/2», Erlang.erlang.«rem/2», Lynx.Except.andAlso, Lynx.Except.orElse, Term.compare,
        isGE_decide, gt_decide, a, b, c, d, hr0] <;> omega
  · by_cases a : f ≤ n <;> by_cases b : n = f <;>
      simp [«boundary?/3», bnd, boolAtom, Erlang.erlang.«>=/2», Erlang.erlang.«==/2», Erlang.erlang.«>/2»,
        Lynx.Except.andAlso, Lynx.Except.orElse, Term.compare, isGE_decide, gt_decide, a, b, c] <;> omega

/-- The digits read from the right, a separator before each digit once a boundary count of digits has
been read. -/
def tModel (sep : Term) (f r : Int) : List Term → Int → List Term
  | [], _ => []
  | x :: xs, c => if bnd c f r then sep :: x :: tModel sep f r xs (c + 1) else x :: tModel sep f r xs (c + 1)

/-- After `c` digits, `l` more reach the next boundary. -/
def Phase (f r : Nat) (c : Int) (l : Nat) : Prop :=
  c + l = f ∨ (0 < r ∧ l < r ∧ ∃ k : Nat, 1 ≤ k ∧ c + l = f + k * r)

/-- `k * r - l` leaves `r - l` over a multiple of `r`. -/
theorem tail_mod (k r l : Nat) (hk : 1 ≤ k) (hl : 0 < l) (hlr : l < r) :
    ((k * r : Int) - l).tmod r = r - l := by
  have h1 : ((k * r : Int) - l) = (r - l) + (k - 1) * r := by
    rw [Int.sub_mul, Int.one_mul]; omega
  have hnn : 0 ≤ ((k * r : Int) - l) := by
    have : (r : Int) ≤ k * r := by
      have := Nat.mul_le_mul_right r hk; simpa using (Int.ofNat_le.mpr this)
    omega
  rw [Int.tmod_eq_emod_of_nonneg hnn, h1, Int.add_mul_emod_self_right]
  exact Int.emod_eq_of_lt (by omega) (by omega)

/-- Under the phase invariant, a boundary is where no digits are left in the group. -/
theorem bnd_phase (f r : Nat) (c : Int) (l : Nat) (h : Phase f r c l) :
    bnd c f r = decide (l = 0) := by
  rcases h with h | ⟨hr, hlr, k, hk, h⟩
  · by_cases l0 : l = 0
    · subst l0; simp [bnd]; omega
    · simp [bnd, l0]; omega
  · have hkr : (r : Int) ≤ k * r := by
      have := Nat.mul_le_mul_right r hk; simpa using (Int.ofNat_le.mpr this)
    by_cases l0 : l = 0
    · subst l0
      have hm : (c - f).tmod r = 0 := by
        rw [show c - f = (k : Int) * r by omega]
        exact Int.mul_tmod_left _ _
      simp [bnd, hm, hr]; omega
    · have hm := tail_mod k r l hk (by omega) hlr
      have hcf : c - f = (k * r : Int) - l := by omega
      simp [bnd, l0, hcf, hm]; omega

/-- Past the primary group with no secondary size, no separator is placed. -/
theorem t_after (sep : Term) (f : Nat) : ∀ (xs : List Term) (c : Int), (f : Int) < c →
    tModel sep f 0 xs c = xs := by
  intro xs
  induction xs with
  | nil => intro c _; simp [tModel]
  | cons x xs ih =>
    intro c hc
    have hb : bnd c f 0 = false := by simp [bnd]; omega
    simp [tModel, hb, ih (c + 1) (by omega)]

/-- `placeM` from a phase is the boundary model from its count. -/
theorem place_phase (sep : Term) (f r : Nat) : ∀ (xs : List Term) (c : Int) (l : Nat),
    0 ≤ c → Phase f r c l → placeM sep xs l r = tModel sep f r xs c := by
  intro xs
  induction xs with
  | nil => intro c l _ _; rcases l with _ | l <;> rcases r with _ | r <;> simp [placeM, tModel]
  | cons x xs ih =>
    intro c l hc h
    have hb := bnd_phase f r c l h
    rcases l with _ | l
    · rcases r with _ | r
      · have hcf : c = f := by
          rcases h with h | ⟨hr, _⟩
          · omega
          · omega
        push_cast at hb; simp at hb
        simp [placeM, tModel, hb, t_after sep f xs (c + 1) (by omega)]
      · have h' : Phase f (r + 1) (c + 1) r := by
          right
          refine ⟨by omega, by omega, ?_⟩
          rcases h with h | ⟨_, _, k, hk, h⟩
          · exact ⟨1, by omega, by push_cast; omega⟩
          · refine ⟨k + 1, by omega, ?_⟩
            push_cast at h ⊢; rw [Int.add_mul, Int.one_mul]; omega
        push_cast at hb ih ⊢; simp at hb
        simp [placeM, tModel, hb, ih (c + 1) r (by omega) h']
    · have h' : Phase f r (c + 1) l := by
        rcases h with h | ⟨hr, hlr, k, hk, h⟩
        · left; push_cast at h; omega
        · right; exact ⟨hr, by omega, k, hk, by push_cast at h; omega⟩
      simp [placeM, tModel, hb, ih (c + 1) l (by omega) h']

/-- The specification's reading: each digit, then a separator when a boundary count of digits stands to
its right. -/
def leftModel (sep : Term) (f r : Int) : List Term → List Term
  | [] => []
  | x :: xs => x :: (if bnd xs.length f r then sep :: leftModel sep f r xs else leftModel sep f r xs)

/-- The boundary model reads a list in two parts. -/
theorem t_append (sep : Term) (f r : Int) : ∀ (xs ys : List Term) (c : Int),
    tModel sep f r (xs ++ ys) c = tModel sep f r xs c ++ tModel sep f r ys (c + xs.length) := by
  intro xs
  induction xs with
  | nil => intro ys c; simp [tModel]
  | cons x xs ih =>
    intro ys c
    have h := ih ys (c + 1)
    rw [show c + 1 + (xs.length : Int) = c + ((x :: xs).length : Nat) by simp; omega] at h
    by_cases b : bnd c f r <;> simp [tModel, b, h]

/-- Reversed, the boundary model over the reversed digits is the specification's reading. -/
theorem t_left (sep : Term) (f r : Int) : ∀ xs : List Term,
    (tModel sep f r xs.reverse 0).reverse = leftModel sep f r xs := by
  intro xs
  induction xs with
  | nil => simp [tModel, leftModel]
  | cons x xs ih =>
    rw [List.reverse_cons, t_append, List.reverse_append, ih]
    by_cases b : bnd xs.length f r <;> simp [tModel, leftModel, b]

/-- `=:=/2` on equal integers. -/
theorem eqx_eval (d : Int) : Erlang.erlang.«=:=/2» (.integer d) (.integer d) = .ok (.atom "true") := by
  simp [Erlang.erlang.«=:=/2»]

set_option linter.unusedSimpArgs false in
/-- `separated?/5` holds of the specification's reading. -/
theorem separated_left (f r : Int) : ∀ ds : List Int,
    «separated?/5» (Term.list (leftModel (.atom "separator") f r (ds.map .integer))) (Term.list (ds.map .integer))
      (.integer ds.length) (.integer f) (.integer r) = .ok (.atom "true") := by
  intro ds
  induction ds with
  | nil => rw [«separated?/5».eq_def]; simp [leftModel]
  | cons d ds ih =>
    have hb := boundary_eval (ds.length) f r
    by_cases b : bnd ds.length f r
    · rw [«separated?/5».eq_def]
      simp [leftModel, b, boolAtom] at hb ⊢
      simp [Erlang.erlang.«=:=/2», Erlang.erlang.«-/2», hb, ih, Lynx.Except.andAlso]
    · rcases ds with _ | ⟨d2, ds2⟩
      · simp at b
        rw [«separated?/5».eq_def]
        simp [leftModel, b, boolAtom] at hb ⊢
        simp [Erlang.erlang.«=:=/2», Erlang.erlang.«-/2», hb]
        rw [«separated?/5».eq_def]
        rfl
      · simp at b
        rw [«separated?/5».eq_def]
        simp [leftModel, b, boolAtom] at hb ih ⊢
        simp [Erlang.erlang.«=:=/2», Erlang.erlang.«-/2», hb]
        simpa [leftModel] using ih

/-- A term `integers?/1` accepts is a list of integers. -/
theorem integers_of : ∀ (term : Term), «integers?/1» term = .ok Term.true →
    ∃ values : List Int, term = Term.list (values.map .integer)
  | .nil, _ => ⟨[], rfl⟩
  | .cons head tail, h => by
    simp only [«integers?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨hi, rest⟩ := h
    obtain ⟨n, rfl⟩ : ∃ n, head = .integer n := by
      cases head <;> simp [Erlang.erlang.«is_integer/1», Term.false] at hi ⊢
    obtain ⟨values, rfl⟩ := integers_of tail (by simpa [Term.true] using rest)
    exact ⟨n :: values, rfl⟩
  | .integer _, h | .float _, h | .atom _, h | .reference _, h | .function _ _ _ _ _, h
  | .pid _, h | .tuple _, h | .map _, h | .bitstring _ _ _, h => by simp [«integers?/1»] at h

/-- `lists:reverse/1` on a list. -/
theorem reverse1_eval (xs : List Term) : Erlang.lists.«reverse/1» (Term.list xs) = .ok (Term.list xs.reverse) := by
  rcases xs with _ | ⟨a, _ | ⟨b, l⟩⟩
  · simp [Erlang.lists.«reverse/1»]
  · simp [Erlang.lists.«reverse/1»]
  · rcases l with _ | ⟨c, l⟩
    · simp [Erlang.lists.«reverse/1»]
    · have := Erlang.lists.«reverse/2_lists» (c :: l) [b, a]
      simp [Erlang.lists.«reverse/1»] at this ⊢
      simpa using this

set_option linter.unusedSimpArgs false in
/-- The grouping law. -/
theorem grouping_holds (ds : List Int) (f r : Nat) (m : Int) :
    «integer_grouping:ensures/4» (Term.list (ds.map .integer)) (.integer f) (.integer r) (.integer m) =
      .ok (.atom "true") := by
  rcases f with _ | f
  · rw [«integer_grouping:ensures/4»]
    simp [«group_integer/5», «integer_grouped?/5», Erlang.erlang.«==/2», Lynx.Except.orElse, Term.compare]
  · by_cases short : (ds.length : Int) < m
    · have hlt : compare (ds.length : Int) m = .lt := Int.compare_eq_lt.mpr short
      have hf : ((f : Int) + 1) ≠ 0 := by omega
      rw [«integer_grouping:ensures/4»]
      simp [«group_integer/5», «integer_grouped?/5», Erlang.erlang.«==/2», Erlang.erlang.«</2»,
        Lynx.Except.orElse, Term.compare, hlt, hf]
    · have hnlt : ¬ compare (ds.length : Int) m = .lt := fun h => short (Int.compare_eq_lt.mp h)
      have hp := place_eval (.atom "separator") r (ds.map Term.integer).reverse (f + 1) []
      rw [place_phase (.atom "separator") (f + 1) r _ 0 (f + 1) (by omega) (Or.inl (by simp))] at hp
      have hl := t_left (.atom "separator") ((f + 1 : Nat) : Int) r (ds.map Term.integer)
      simp only [List.append_nil, hl] at hp
      have hs := separated_left ((f + 1 : Nat) : Int) r ds
      have hnil : Term.list [] = Term.nil := rfl
      rw [hnil] at hp
      push_cast at hp hs
      rw [«integer_grouping:ensures/4»]
      simp [«group_integer/5», «integer_grouped?/5», Erlang.erlang.«==/2», Erlang.erlang.«</2»,
        Lynx.Except.orElse, Term.compare, hnlt, reverse1_eval, hp, hs, show ((f : Int) + 1) ≠ 0 by omega]

/-- `fraction_boundary?/2`: a positive count of digits to the left that is a multiple of `s`. -/
def fb (c s : Int) : Bool := decide (0 < c) && decide (c.tmod s = 0)

set_option linter.unusedSimpArgs false in
/-- `fraction_boundary?/2` on integers is `fb`. -/
theorem fraction_boundary_eval (c s : Int) (hs : 0 < s) :
    «fraction_boundary?/2» (.integer c) (.integer s) = .ok (boolAtom (fb c s)) := by
  have hs0 : s ≠ 0 := by omega
  by_cases a : 0 < c <;> by_cases d : c.tmod s = 0 <;>
    simp [«fraction_boundary?/2», fb, boolAtom, Erlang.erlang.«==/2», Erlang.erlang.«>/2»,
      Erlang.erlang.«rem/2», Lynx.Except.andAlso, Term.compare, gt_decide, a, d, hs0]

/-- With both sizes `s`, a boundary of `tModel` is a fraction boundary. -/
theorem bnd_fraction (c s : Int) (hc : 0 ≤ c) (hs : 0 < s) : bnd c s s = fb c s := by
  by_cases h : s ≤ c
  · have hm : (c - s).tmod s = c.tmod s := by
      rw [Int.tmod_eq_emod_of_nonneg (by omega), Int.tmod_eq_emod_of_nonneg hc,
        show c - s = c + (-1) * s by omega, Int.add_mul_emod_self_right]
    by_cases e : c = s
    · subst e; simp [bnd, fb, hs, Int.tmod_self]
    · simp [bnd, fb, hm, hs, e, h]; omega
  · have hm : c.tmod s = c := by
      rw [Int.tmod_eq_emod_of_nonneg hc]; exact Int.emod_eq_of_lt hc (by omega)
    simp [bnd, fb, h, hm]; omega

set_option linter.unusedSimpArgs false in
/-- `fraction_separated?/4` holds of `tModel` with both sizes `s`, from any count. -/
theorem fraction_separated_t (s : Int) (hs : 0 < s) : ∀ (ds : List Int) (c : Int), 0 ≤ c →
    «fraction_separated?/4» (Term.list (tModel (.atom "separator") s s (ds.map .integer) c))
      (Term.list (ds.map .integer)) (.integer c) (.integer s) = .ok (.atom "true") := by
  intro ds
  induction ds with
  | nil => intro c _; rw [«fraction_separated?/4».eq_def]; simp [tModel]
  | cons d ds ih =>
    intro c hc
    have hb := fraction_boundary_eval c s hs
    have ih' := ih (c + 1) (by omega)
    by_cases b : fb c s
    · rw [«fraction_separated?/4».eq_def]
      simp [tModel, bnd_fraction c s hc hs, b, boolAtom] at hb ⊢
      simp [Erlang.erlang.«=:=/2», Erlang.erlang.«+/2», hb, ih', Lynx.Except.andAlso]
    · rw [«fraction_separated?/4».eq_def]
      simp [tModel, bnd_fraction c s hc hs, b, boolAtom] at hb ⊢
      simp [Erlang.erlang.«=:=/2», Erlang.erlang.«+/2», hb, ih']

set_option linter.unusedSimpArgs false in
/-- The fraction grouping law. -/
theorem fraction_grouping_holds (ds : List Int) (s : Nat) :
    «fraction_grouping:ensures/2» (Term.list (ds.map .integer)) (.integer s) = .ok (.atom "true") := by
  rcases s with _ | s
  · rw [«fraction_grouping:ensures/2»]
    simp [«group_fraction/3», «fraction_grouped?/3», Erlang.erlang.«==/2», Term.compare]
  · have hp := place_eval (.atom "separator") (s + 1) (ds.map Term.integer) (s + 1) []
    rw [place_phase (.atom "separator") (s + 1) (s + 1) _ 0 (s + 1) (by omega) (Or.inl (by simp))] at hp
    have hnil : Term.list [] = Term.nil := rfl
    rw [hnil] at hp
    have hf := fraction_separated_t ((s + 1 : Nat) : Int) (by omega) ds 0 (by omega)
    push_cast at hp hf
    rw [«fraction_grouping:ensures/2»]
    simp [«group_fraction/3», «fraction_grouped?/3», Erlang.erlang.«==/2», Term.compare, hp, reverse1_eval,
      hf, show ((s : Int) + 1) ≠ 0 by omega]

end Elixir.Localize.Utils.DigitsLawsTest
