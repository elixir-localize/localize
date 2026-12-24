module

public import WrittenTuple
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `number_written/11` and `integer_written/9`: the fewest and most
fraction digits. `fraction_bounded` and `significant_bounded` say the code and
the specification find the same bounds, and that they are in order.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The place of a value's first digit, as the code and the specification find it. -/
theorem first_eval (s : Int) (r : Nat) (e : Int) : ∃ M : Int,
    Rounding.«magnitude/1» (dec 1 r e) = .ok (.integer M) ∧
    «first_place/1» (dec s r e) = .ok (.integer (M + 1)) ∧
    ((r = 0 ∧ M = 0) ∨ e ≤ M) ∧ (e = 0 → Rounding.«magnitude/1» (.integer r) = .ok (.integer M)) := by
  have hge : (compare (r : Int) 0).isGE = true := by rw [isGE_decide]; simp
  rcases Nat.eq_zero_or_pos r with rfl | hr
  · refine ⟨0, ?_, ?_, Or.inl ⟨rfl, rfl⟩, fun _ => ?_⟩
    · rw [Rounding.«magnitude/1»]
      simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard]
      all_goals (intro a h; cases h)
    · simp [«first_place/1», dec, Term.getMapKeys]
    · rw [Rounding.«magnitude/1»]
      simp [Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«abs/1»,
        coefficient_digits_zero, Erlang.erlang.«-/2»]
  · obtain ⟨k, hdc, -, -⟩ := coefficient_digits_eval r hr
    refine ⟨1 + k + e - 1, magnitude_positive 1 r e (1 + k) (by omega) hdc, ?_, Or.inr (by omega), fun h => ?_⟩
    · have hne : r ≠ 0 := by omega
      simp [«first_place/1», dec, Term.getMapKeys, hdc, hne, Erlang.erlang.«+/2»]
      try omega
    · subst h
      rw [Rounding.«magnitude/1»]
      simp [Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«abs/1»,
        hdc, Erlang.erlang.«-/2»]

/-- Places held between none and the most `Decimal` has. -/
def held (x : Int) : Int := min (max x 0) 6176

theorem max_eval (a b : Int) : Erlang.erlang.«max/2» (.integer a) (.integer b) = .ok (.integer (max a b)) := by
  by_cases h : b ≤ a
  · simp [Erlang.erlang.«max/2», isGE_decide, h, Int.max_eq_left h]
  · simp [Erlang.erlang.«max/2», isGE_decide, h, Int.max_eq_right (by omega : a ≤ b)]

theorem places_eval (x : Int) : Rounding.«places/1» (.integer x) = .ok (.integer (held x)) := by
  simp [Rounding.«places/1», max_eval, min_eval, held]

theorem held_places_eval (x : Int) : «held_places/1» (.integer x) = .ok (.integer (held x)) := by
  simp [«held_places/1», max_eval, min_eval, held]

def fractionT (lo hi : Int) (g : Term) : Term := .tuple #[.atom "fraction", .tuple #[.integer lo, .integer hi], g]

def significantT (lo hi : Int) (f g h : Option Int) : Term :=
  .tuple #[.atom "significant", .tuple #[.integer lo, .integer hi], givenT f g h]

/-- The most digits a rounding asks for. -/
def mostGiven (f g h : Option Int) : Int := max (f.getD 0) (max (g.getD 0) (h.getD 0))

/-- The bounds a rounding's digits resolve to for a value, in the code and in the specification, and that
they are in order. -/
def Bounded (D V S step units place : Term) : Prop := ∃ lo hi : Int,
  Rounding.«fraction_bounds/3» D V step = .ok (.tuple #[.integer lo, .integer hi]) ∧
  «written_bounds/4» D S units place = .ok (.tuple #[.integer lo, .integer hi]) ∧
  0 ≤ lo ∧ lo ≤ hi

theorem fraction_bounded (lo hi : Int) (g V S step units place : Term) (h0 : 0 ≤ lo) (h1 : lo ≤ hi) :
    Bounded (fractionT lo hi g) V S step units place :=
  ⟨lo, hi, by simp [Rounding.«fraction_bounds/3», fractionT, pure, Except.pure],
    by simp [«written_bounds/4», fractionT, pure, Except.pure], h0, h1⟩

theorem bounds_order (f g h : Option Int) (dl dh N : Int) (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x) (ho : ∀ x y, f.or h = some x → g.or h = some y → x ≤ y) (d0 : 0 ≤ dl)
    (d1 : dl ≤ dh) (n1 : mostGiven f g h ≤ N) (n2 : dh ≤ N) :
    0 ≤ (bounds f g h dl dh).1 ∧ (bounds f g h dl dh).1 ≤ (bounds f g h dl dh).2 ∧ (bounds f g h dl dh).2 ≤ N := by
  unfold mostGiven at n1
  cases f <;> cases g <;> cases h <;> simp [bounds] at * <;> omega

theorem significant_bounded (lo hi : Int) (f g h : Option Int) (s : Int) (r : Nat) (e q : Int) (V step units place : Term)
    (h2 : lo ≤ hi)
    (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x) (ho : ∀ x y, f.or h = some x → g.or h = some y → x ≤ y)
    (hV : V = dec 1 r e ∨ (V = .integer r ∧ e = 0))
    (hq1 : Rounding.«increment_places/1» step = .ok (.integer q))
    (hq2 : «step_places/2» units place = .ok (.integer q)) :
    Bounded (significantT lo hi f g h) V (dec s r e) step units place := by
  obtain ⟨M, m1, m2, -, m4⟩ := first_eval s r e
  have mv : Rounding.«magnitude/1» V = .ok (.integer M) := by
    rcases hV with rfl | ⟨rfl, he⟩
    · exact m1
    · exact m4 he
  have order := bounds_order f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) q))
    (max (mostGiven f g h) (held (max (hi - (M + 1)) q))) hf hg hh ho
    (by unfold held; omega) (by unfold held; omega) (by omega) (by omega)
  refine ⟨_, _, ?_, ?_, order.1, order.2.1⟩
  · have sp : Rounding.«significant_places/3» (.tuple #[.integer lo, .integer hi]) (.integer M) step =
        .ok (.tuple #[.integer (held (lo - (M + 1))), .integer (held (max (hi - (M + 1)) q))]) := by
      simp [Rounding.«significant_places/3», hq1, max_eval, places_eval, Erlang.erlang.«-/2», pure, Except.pure,
        show ∀ x : Int, x - 1 - M = x - (M + 1) by intro x; omega]
    have fp := fraction_pair_eval f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) q))
    simp only [Rounding.«fraction_bounds/3», significantT, mv, bind, Except.bind, sp, fp]
  · have fb := fraction_bounds_eval f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) q))
    simp [«written_bounds/4», significantT, m2, hq2, max_eval, held_places_eval, Erlang.erlang.«-/2», fb]

/-- Fraction digits given stop before the last significant digit. -/
def coarser (g h : Option Int) (hi M : Int) : Bool :=
  match g.or h with
  | none => false
  | some p => decide (p < hi - (M + 1))

theorem coarser_eval (f g h : Option Int) (hi M : Int) (V : Term)
    (hM : Rounding.«magnitude/1» V = .ok (.integer M)) :
    Rounding.«fraction_coarser?/3» (givenT f g h) (.integer hi) V = .ok (boolAtom (coarser g h hi M)) := by
  have same : ∀ p : Int, (p < hi - 1 - M) = (p < hi - (M + 1)) := by intro p; apply propext; omega
  cases g <;> cases h <;>
    simp [Rounding.«fraction_coarser?/3», givenT, opt, coarser, hM, Erlang.erlang.«-/2», Erlang.erlang.«</2»,
      lt_decide, same, boolAtom, Term.isMember, Lynx.Except.guard, pure, Except.pure] <;>
    split <;> simp_all

theorem first_given_eval (f g h : Option Int) (hi M : Int) (number : Term)
    (hM : «first_place/1» number = .ok (.integer (M + 1))) :
    «fraction_first?/3» (givenT f g h) (.integer hi) number = .ok (boolAtom (coarser g h hi M)) := by
  cases g <;> cases h <;>
    simp [«fraction_first?/3», «last_given/1», «given/2», givenT, opt, coarser, hM, Erlang.erlang.«-/2»,
      Erlang.erlang.«</2», Erlang.erlang.«is_integer/1», lt_decide, boolAtom, Lynx.Except.andAlso, Term.true,
      Term.false, pure, Except.pure] <;>
    split <;> simp_all

theorem last_given_eval (f g h : Option Int) : «last_given/1» (givenT f g h) = .ok (opt (g.or h)) := by
  cases g <;> cases h <;> simp [«last_given/1», «given/2», givenT, opt, pure, Except.pure]

theorem given_maximum_eval (lo hi : Int) (f g h : Option Int) :
    Rounding.«given_maximum/1» (significantT lo hi f g h) = .ok (opt (g.or h)) := by
  cases g <;> cases h <;>
    simp [Rounding.«given_maximum/1», significantT, givenT, opt, Term.isMember, Lynx.Except.guard, pure, Except.pure]

end Elixir.Localize.Utils.DecimalLawsTest
