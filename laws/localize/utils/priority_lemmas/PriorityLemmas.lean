module

public import DecimalRoundLemmas

@[expose] public section

/-!
Lemmas for `priority_chooses_bounds/12`: the formatter's ECMA-402 rounding
priority. `significant_shape` says `round_significant/3` gives a `Decimal`
with the same sign and a non-negative coefficient; `magnitudes` that the
formatter's significant rounding magnitude and the law's
`precision_magnitude/2` of that value are one integer `X`; and
`priority_holds` splits on the fraction bounds given, which decide the
maximum the law compares `X` with, and on that comparison.
-/

open Lynx
open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

namespace Elixir.Localize.Utils.DecimalLawsTest

/-- `round_significant/3` keeps the sign and gives a non-negative coefficient. -/
theorem significant_shape (s : Int) (c : Nat) (e n : Int) (mode : String) (hn : 1 ≤ n)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1) :
    ∃ r e', 0 ≤ r ∧
      Elixir.Localize.Utils.Math.«round_significant/3» (dec s c e) (.integer n) (.atom mode) = .ok (dec s r e') := by
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
    refine ⟨0, e, by omega, ?_⟩
    rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
    simp [dec, Term.getMapKeys, Term.isMember, Erlang.erlang.«=</2», hle]
  · obtain ⟨m, hdc, _, _⟩ := coefficient_digits_eval c hc
    rw [significant_step s c e n mode hc hn m hdc]
    by_cases far : 6178 < e + -(e + (1 + (m : Int)) - n)
    · rw [round_past _ _ _ _ _ far]
      obtain ⟨r, j, hred, _, _, hp⟩ := reduce_int s c e (by omega)
      exact ⟨r, _, by omega, hred⟩
    obtain ⟨c', hc', hr⟩ := round_at_places s c e (-(e + (1 + m) - n)) mode hm hs (by omega)
    rw [hr]
    simp only [bind, Except.bind]
    by_cases z : c' = 0
    · subst z
      exact ⟨0, 0, by omega, reduce_zero s _⟩
    · obtain ⟨r, j, hred, _, _, hp⟩ := reduce_int s c' _ (by omega)
      exact ⟨r, _, by omega, hred⟩


/-- A bound that is `nil` when not given. -/
def opt : Option Int → Term
  | none => .atom "nil"
  | some k => .integer k

set_option linter.unusedSimpArgs false in
/-- The law's `precision_magnitude/2` on a non-zero coefficient of `w` digits. -/
theorem precision_positive (s r e p w : Int) (hr : r ≠ 0) (hw : «coefficient_digits/1» (.integer r) = .ok (.integer w)) :
    «precision_magnitude/2» (dec s r e) (.integer p) = .ok (.integer (w - 1 + e - p + 1)) := by
  rw [«precision_magnitude/2»]
  simp [dec, Term.getMapKeys, hr, hw, Erlang.erlang.«-/2», Erlang.erlang.«+/2»]

set_option linter.unusedSimpArgs false in
/-- The formatter's `magnitude/1` on a non-zero coefficient of `w` digits. -/
theorem magnitude_positive (s r e w : Int) (hr : r ≠ 0) (hw : «coefficient_digits/1» (.integer r) = .ok (.integer w)) :
    Elixir.Localize.Number.Format.Rounding.«magnitude/1» (dec s r e) = .ok (.integer (w + e - 1)) := by
  rw [Elixir.Localize.Number.Format.Rounding.«magnitude/1»]
  simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard, hr, hw, Erlang.erlang.«-/2», Erlang.erlang.«+/2»]
  all_goals (intro a h; cases h)

set_option linter.unusedSimpArgs false in
/-- The formatter's significant rounding magnitude and the law's `precision_magnitude/2` of the
rounded value are the same integer `X`, and the rounded coefficient has `W` digits. -/
theorem magnitudes (s : Int) (c : Nat) (e n : Int) (mode : String) (hn : 1 ≤ n)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1) :
    ∃ r e' X W, Elixir.Localize.Utils.Math.«round_significant/3» (dec s c e) (.integer n) (.atom mode) =
        .ok (dec s r e') ∧
      Elixir.Localize.Number.Format.Rounding.«significant_rounding_magnitude/3» (dec s c e) (.integer n)
        (.atom mode) = .ok (.integer X) ∧
      «precision_magnitude/2» (dec s r e') (.integer n) = .ok (.integer X) ∧
      «coefficient_digits/1» (.integer r) = .ok (.integer W) ∧
      «width?/2» (.integer r) (.integer W) = .ok (.atom "true") := by
  obtain ⟨r, e', hr, hrs⟩ := significant_shape s c e n mode hn hm hs
  have hsrm : Elixir.Localize.Number.Format.Rounding.«significant_rounding_magnitude/3» (dec s c e) (.integer n)
      (.atom mode) = (do
        let x ← Elixir.Localize.Number.Format.Rounding.«magnitude/1» (dec s r e')
        Erlang.erlang.«-/2» x (.integer (n - 1))) := by
    have hexact : Elixir.Localize.Number.Format.Rounding.«exact/1» (dec s c e) = .ok (dec s c e) := by
      simp [Elixir.Localize.Number.Format.Rounding.«exact/1», dec, pure, Except.pure]
    rw [Elixir.Localize.Number.Format.Rounding.«significant_rounding_magnitude/3», hexact]
    simp [hrs, Erlang.erlang.«-/2»]
  by_cases z : r = 0
  · subst z
    refine ⟨0, e', 1 - n, 1, hrs, ?_, ?_, coefficient_digits_zero, ?_⟩
    · rw [hsrm, Elixir.Localize.Number.Format.Rounding.«magnitude/1»]
      simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard, Erlang.erlang.«-/2»]
      all_goals first | omega | (intro a h; cases h)
    · rw [«precision_magnitude/2»]
      simp [dec, Term.getMapKeys, Erlang.erlang.«-/2»]
    · simp [«width?/2», Erlang.erlang.«==/2», Term.compare, Lynx.Except.orElse]
  · obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le hr
    obtain ⟨m, hdc, hl, hb⟩ := coefficient_digits_eval k (by omega)
    have hten_m := ten_to_power m
    have hten_w : «ten_to/1» (.integer (1 + (m : Int))) = .ok (.integer ((10 : Int) ^ (m + 1))) := by
      rw [show (1 + (m : Int)) = ((m + 1 : Nat) : Int) by push_cast; omega]; exact ten_to_power _
    refine ⟨k, e', 1 + m + e' - 1 - (n - 1), 1 + m, hrs, ?_, ?_, hdc, ?_⟩
    · rw [hsrm, magnitude_positive s k e' (1 + m) (by omega) hdc]
      simp [Erlang.erlang.«-/2»]
    · rw [precision_positive s k e' n (1 + m) (by omega) hdc]
      congr 2
      omega
    · simp [«width?/2», Erlang.erlang.«==/2», Erlang.erlang.«-/2», Erlang.erlang.«=</2», Erlang.erlang.«</2»,
        Term.compare, Lynx.Except.orElse, Lynx.Except.andAlso, hten_m, hten_w, hl, hb, z, isLE_decide, lt_decide,
        show 1 + (m : Int) - 1 = m by omega, show k ≠ 0 by omega]

/-- Two integer terms compare as their integers. -/
theorem integer_compare (a b : Int) :
    Term.compare (Term.fuel (.integer a) (.integer b)) (.integer a) (.integer b) = compare a b := by
  simp [Term.fuel, Term.nesting, Term.compare, Term.Compare.compareStep, Term.Compare.ratCompare,
    compareOfLessAndEq]
  by_cases h : a < b
  · have hq : (a : Rat) < b := by exact_mod_cast h
    simp [hq, Int.compare_eq_lt.mpr h]
  · by_cases h2 : a = b
    · subst h2; simp
    · have this : b < a := by omega
      have hq : ¬ (a : Rat) < b := by
        intro q; exact h (by exact_mod_cast q)
      simp [hq, h2, Int.compare_eq_gt.mpr this]

/-- The most significant digits, 21 when none are given. -/
theorem maximum_eval (a : Term) (b : Option Int) :
    «maximum_significant/1» (.tuple #[a, opt b]) = .ok (.integer (b.getD 21)) := by
  cases b <;> simp [«maximum_significant/1», opt, pure, Except.pure]

/-- The caller's fraction digits as the code holds them. -/
def givenT (f g h : Option Int) : Term := .tuple #[opt f, opt g, opt h]

/-- ECMA-402's fraction bounds for the ones given and a pair of defaults. -/
def bounds (f g h : Option Int) (dl dh : Int) : Int × Int :=
  match f.or h, g.or h with
  | none, none => (dl, dh)
  | none, some m => (min dl m, m)
  | some m, none => (m, max dh m)
  | some l, some m => (l, m)

set_option linter.unusedSimpArgs false in
theorem fraction_pair_eval (f g h : Option Int) (dl dh : Int) :
    Rounding.«fraction_pair/2» (givenT f g h) (.tuple #[.integer dl, .integer dh]) =
      .ok (.tuple #[.integer (bounds f g h dl dh).1, .integer (bounds f g h dl dh).2]) := by
  cases f <;> cases g <;> cases h <;>
    simp [Rounding.«fraction_pair/2», givenT, opt, bounds, pure, Except.pure, bind, Except.bind,
      Term.isMember, Lynx.Except.guard, Term.true, Term.false,
      Erlang.erlang.«min/2», Erlang.erlang.«max/2», Int.min_def, Int.max_def, isLE_decide, isGE_decide] <;>
    (split <;> first | rfl | (simp; omega) | omega)

set_option linter.unusedSimpArgs false in
theorem fraction_bounds_eval (f g h : Option Int) (dl dh : Int) :
    «fraction_bounds/2» (givenT f g h) (.tuple #[.integer dl, .integer dh]) =
      .ok (.tuple #[.integer (bounds f g h dl dh).1, .integer (bounds f g h dl dh).2]) := by
  have low : ∀ m : Int, «fraction_defaults/4» (.atom "nil") (.integer m) (.integer dl) (.integer dh) =
      .ok (.tuple #[.integer (min dl m), .integer m]) := by
    intro m
    by_cases l : dl < m
    · simp [«fraction_defaults/4», Erlang.erlang.«</2», lt_decide, l, Int.min_eq_left (Int.le_of_lt l),
        Term.true, pure, Except.pure, bind, Except.bind]
    · simp [«fraction_defaults/4», Erlang.erlang.«</2», lt_decide, l, Int.min_eq_right (Int.not_lt.mp l),
        Term.false, pure, Except.pure, bind, Except.bind]
  have high : ∀ m : Int, «fraction_defaults/4» (.integer m) (.atom "nil") (.integer dl) (.integer dh) =
      .ok (.tuple #[.integer m, .integer (max dh m)]) := by
    intro m
    by_cases l : dh < m
    · simp [«fraction_defaults/4», Erlang.erlang.«</2», lt_decide, l, Int.max_eq_right (Int.le_of_lt l),
        Term.true, pure, Except.pure, bind, Except.bind]
    · simp [«fraction_defaults/4», Erlang.erlang.«</2», lt_decide, l, Int.max_eq_left (Int.not_lt.mp l),
        Term.false, pure, Except.pure, bind, Except.bind]
  cases f <;> cases g <;> cases h <;>
    simp [«fraction_bounds/2», «given/2», givenT, opt, bounds, low, high, pure, Except.pure, bind, Except.bind] <;>
    simp [«fraction_defaults/4», pure, Except.pure]

set_option linter.unusedSimpArgs false in
/-- What a priority chooses for any number `N`, from the integer `X` that is both its significant
rounding magnitude in the code and the specification's of the rounded value `r * 10 ^ e'`: by how `X`
compares with the most fraction digits. -/
theorem priority_chosen_holds (N : Term) (s r e' X W : Int) (p : String)
    (hp : p = "more_precision" ∨ p = "less_precision") (a b f g h : Option Int) (dl dh : Int) (mode : String)
    (hsrm : Rounding.«significant_rounding_magnitude/3» N (.integer (b.getD 21)) (.atom mode) = .ok (.integer X))
    (hpm : «precision_magnitude/2» (dec s r e') (.integer (b.getD 21)) = .ok (.integer X))
    (hdc : «coefficient_digits/1» (.integer r) = .ok (.integer W))
    (hw : «width?/2» (.integer r) (.integer W) = .ok (.atom "true")) :
    (Rounding.«priority_digits/6» (.atom p) (.tuple #[opt a, opt b]) (givenT f g h)
        (.tuple #[.integer dl, .integer dh]) N (.atom mode) >>= fun x =>
      «priority_chosen?/6» x (dec s r e') (.atom p) (.tuple #[opt a, opt b]) (givenT f g h)
        (.tuple #[.integer dl, .integer dh])) = .ok (.atom "true") := by
  have pair := fraction_pair_eval f g h dl dh
  have specified := fraction_bounds_eval f g h dl dh
  generalize bounds f g h dl dh = B at pair specified
  simp only [dec] at hpm ⊢
  rcases hp with rfl | rfl <;> cases a <;> cases b <;> by_cases w : X ≤ -B.2 <;>
    simp only [Option.getD_none, Option.getD_some] at hpm hsrm <;>
    simp [opt, pair, specified, hsrm, hpm, hdc, hw, Rounding.«priority_digits/6», Rounding.«significant_wins?/3»,
      «maximum_significant/1», «minimum_significant/1», «priority_chosen?/6», «fixed_chosen?/2», Term.getMapKeys,
      Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«=</2», Erlang.erlang.«</2», Erlang.erlang.«>/2»,
      Erlang.erlang.«-/1», Erlang.erlang.«not/1», Erlang.erlang.«==/2», isLE_decide, lt_decide, gt_decide, integer_compare,
      Term.compare, Lynx.Except.andAlso, Term.true, Term.false, pure, Except.pure, bind, Except.bind, w,
      Int.not_lt.mpr, Int.not_le.mp]

/-- The rounding priority law for every bound given or not. -/
theorem priority_holds (s : Int) (c : Nat) (e : Int) (p : String)
    (hp : p = "more_precision" ∨ p = "less_precision") (a b f g h : Option Int) (dl dh : Int) (mode : String)
    (hm : mode = "down" ∨ mode = "up" ∨ mode = "ceiling" ∨ mode = "floor" ∨ mode = "half_up" ∨
      mode = "half_down" ∨ mode = "half_even") (hs : s = 1 ∨ s = -1)
    (hb : ∀ k, b = some k → 1 ≤ k ∧ k ≤ 21) :
    «priority_chooses_bounds:ensures/12» (.integer s) (.integer c) (.integer e) (.atom p)
      (opt a) (opt b) (opt f) (opt g) (opt h) (.integer dl) (.integer dh) (.atom mode) = .ok (.atom "true") := by
  have hn : 1 ≤ b.getD 21 ∧ b.getD 21 ≤ 21 := by
    cases b with
    | none => simp
    | some k => simpa using hb k rfl
  obtain ⟨r, e', X, W, hrs, hsrm, hpm, hdc, hw⟩ := magnitudes s c e (b.getD 21) mode hn.1 hm hs
  have chosen := priority_chosen_holds (dec s c e) s r e' X W p hp a b f g h dl dh mode hsrm hpm hdc hw
  simp only [«priority_chooses_bounds:ensures/12», new3_eval s c e hs (by omega), maximum_eval, hrs, bind,
    Except.bind, givenT] at chosen ⊢
  exact chosen

/-- A bound the law's `bound?/3` accepts is `nil` or an integer in range. -/
theorem bound_opt (t : Term) (lo hi : Int) (h : «bound?/3» t (.integer lo) (.integer hi) = .ok Term.true) :
    ∃ o : Option Int, t = opt o ∧ ∀ k, o = some k → lo ≤ k ∧ k ≤ hi := by
  cases t with
  | atom a =>
    by_cases hn : a = "nil"
    · subst hn; exact ⟨none, rfl, by simp⟩
    · simp [«bound?/3», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
        Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false, hn] at h
  | integer k =>
    refine ⟨some k, rfl, ?_⟩
    simp [«bound?/3», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«=</2», Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false,
      isLE_decide] at h
    intro j hj
    cases hj
    by_cases low : lo ≤ k <;> by_cases high : k ≤ hi <;> simp [low, high] at h
    exact ⟨low, high⟩
  | _ => simp [«bound?/3», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
      Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false] at h

/-- The law's priority is one of the two ECMA-402 values that weigh both bounds. -/
theorem priority_of (t : Term)
    (h : Except.ok (t.isMember [.atom "more_precision", .atom "less_precision"]) =
      (Except.ok (.atom "true") : Except Exception Term)) :
    ∃ p, t = .atom p ∧ (p = "more_precision" ∨ p = "less_precision") := by
  cases t <;> simp [Term.isMember] at h ⊢
  rename_i name
  by_cases more : name = "more_precision"
  · exact Or.inl more
  · by_cases less : name = "less_precision"
    · exact Or.inr less
    · simp [more, less] at h

end Elixir.Localize.Utils.DecimalLawsTest
