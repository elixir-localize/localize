module

public import WrittenLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `scientific_written/14`: the mantissa, exponent and rounding of a
number written in scientific and engineering notation.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The layout of a mantissa. -/
def layoutT (precision leading grouping padding : Int) : Term :=
  .tuple #[.integer precision, .integer leading, .integer grouping, .integer padding]

def shapeT (leading grouping : Int) : Term := .tuple #[.integer leading, .integer grouping]

theorem mod_eval (a b : Int) (hb : 0 < b) :
    Elixir.Integer.«mod/2» (.integer a) (.integer b) = .ok (.integer (a % b)) := by
  have hne : b ≠ 0 := by omega
  have key := Int.emod_def a b
  have t1 : a.tmod b = if 0 ≤ a ∨ a % b = 0 then a % b else a % b - b := by
    rw [Int.tmod_eq_emod]
    have hd : b ∣ a ↔ a % b = 0 := Int.dvd_iff_emod_eq_zero
    have hab : (b.natAbs : Int) = b := by omega
    simp only [hd, hab]
    split <;> simp <;> omega
  have hnn := Int.emod_nonneg a hne
  have hlt := Int.emod_lt_of_pos a hb
  by_cases c : 0 ≤ a ∨ a % b = 0
  · rw [ite_eq_left c] at t1
    have h0 : ¬ a % b * b < 0 := by have := Int.mul_nonneg hnn (Int.le_of_lt hb); omega
    simp [Elixir.Integer.«mod/2», Erlang.erlang.«rem/2», hne, t1, Erlang.erlang.«*/2», Erlang.erlang.«</2», lt_decide,
      h0, pure, Except.pure]
  · rw [ite_eq_right c] at t1
    have h0 : (a % b - b) * b < 0 := Int.mul_neg_of_neg_of_pos (by omega) hb
    simp [Elixir.Integer.«mod/2», Erlang.erlang.«rem/2», hne, t1, Erlang.erlang.«*/2», Erlang.erlang.«</2», lt_decide,
      h0, Erlang.erlang.«+/2», pure, Except.pure]

/-- The exponent of a number, in the code and in the specification. -/
theorem exponent_eval (s : Int) (c : Nat) (e precision leading grouping padding : Int) (hg : 0 ≤ grouping) :
    ∃ x : Int, Rounding.«exponent/2» (dec 1 c e) (layoutT precision leading grouping padding) = .ok (.integer x) ∧
      «mantissa_exponent/2» (dec s c e) (shapeT leading grouping) = .ok (.integer x) ∧
      «mantissa_exponent?/3» (.integer x) (dec s c e) (shapeT leading grouping) = .ok (.atom "true") := by
  obtain ⟨M, m1, m2, -, -⟩ := first_eval s c e
  by_cases zero : c = 0
  · subst zero
    exact ⟨0, by simp [Rounding.«exponent/2», dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard, pure, Except.pure],
      by simp [«mantissa_exponent/2», dec, Term.getMapKeys, pure, Except.pure],
      by simp [«mantissa_exponent?/3», dec, Term.getMapKeys, equal_self, Erlang.erlang.«==/2», Term.true]⟩
  · by_cases g0 : grouping = 0
    · subst g0
      refine ⟨M - (leading - 1), ?_, ?_, ?_⟩
      · simp only [dec] at m1 ⊢
        simp [Rounding.«exponent/2», Term.getMapKeys, Term.isMember, Lynx.Except.guard, zero, m1, layoutT,
          Rounding.«mantissa_shift/2», Erlang.erlang.«-/2»]
      · simp only [dec] at m2 ⊢
        simp [«mantissa_exponent/2», Term.getMapKeys, zero, m2, shapeT, Erlang.erlang.«-/2»]
        omega
      · simp only [dec] at m2 ⊢
        have same : M + 1 - (M - (leading - 1)) = leading := by omega
        simp [«mantissa_exponent?/3», Term.getMapKeys, zero, m2, shapeT, Erlang.erlang.«-/2», same,
          Erlang.erlang.«==/2», Term.true]
    · have md := mod_eval M grouping (by omega)
      have b1 := Int.emod_nonneg M g0
      have b2 := Int.emod_lt_of_pos M (show 0 < grouping by omega)
      have r0 : (M - M % grouping).tmod grouping = 0 := by
        have := Int.emod_def M grouping
        rw [show M - M % grouping = grouping * (M / grouping) by omega]
        simp
      refine ⟨M - M % grouping, ?_, ?_, ?_⟩
      · simp only [dec] at m1 ⊢
        simp [Rounding.«exponent/2», Term.getMapKeys, Term.isMember, Lynx.Except.guard, zero, m1, layoutT, g0, md,
          Rounding.«mantissa_shift/2», Erlang.erlang.«-/2»]
      · simp only [dec] at m2 ⊢
        simp [«mantissa_exponent/2», Term.getMapKeys, zero, m2, shapeT, Erlang.erlang.«-/2», g0, md]
      · simp only [dec] at m2 ⊢
        have a1 : 1 ≤ M + 1 - (M - M % grouping) := by omega
        have a2 : M + 1 - (M - M % grouping) ≤ grouping := by omega
        simp [«mantissa_exponent?/3», Term.getMapKeys, zero, m2, shapeT, Erlang.erlang.«-/2», g0, r0,
          Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Term.true, Erlang.erlang.«=</2», isLE_decide, a1, a2,
          Lynx.Except.andAlso]

/-- The significant digits a mantissa keeps, `none` for no limit. -/
def mantissaDigits (fraction : Bool) (stepped : Bool) (hi precision : Int) (f g h : Option Int) (integer : Int) :
    Option Int :=
  if fraction then
    if precision = 0 then none else
      match f, g, h with
      | none, none, none => some precision
      | some least, none, none => some (max precision (integer + least))
      | _, _, _ => none
  else if stepped then none else some hi

def fewer : Option Int → Option Int → Option Int
  | none, b => b
  | a, none => a
  | some a, some b => some (min a b)

/-- The place a mantissa is rounded at. -/
def mantissaPlace (fraction stepped : Bool) (hi precision : Int) (f g h : Option Int) (M X : Int) : Option Int :=
  fewer ((mantissaDigits fraction stepped hi precision f g h (M + 1 - X)).map (· - (M + 1))) ((g.or h).map (· - X))

theorem fewer_code (a b : Option Int) : Rounding.«coarser/2» (opt a) (opt b) = .ok (opt (fewer a b)) := by
  cases a <;> cases b <;> simp [Rounding.«coarser/2», opt, fewer, min_eval, pure, Except.pure]

theorem fewer_spec (a b : Option Int) : «fewest/2» (opt a) (opt b) = .ok (opt (fewer a b)) := by
  cases a <;> cases b <;> simp [«fewest/2», opt, fewer, min_eval, pure, Except.pure]

theorem limit_eval (a : Option Int) (x : Int) :
    Rounding.«limit_places/2» (opt a) (.integer x) = .ok (opt (a.map (· + x))) := by
  cases a <;> simp [Rounding.«limit_places/2», opt, Erlang.erlang.«+/2», pure, Except.pure]

theorem less_eval (a : Option Int) (x : Int) : «less/2» (opt a) (.integer x) = .ok (opt (a.map (· - x))) := by
  cases a <;> simp [«less/2», opt, Erlang.erlang.«-/2», pure, Except.pure]

theorem given_maximum_any (fraction : Bool) (lo hi : Int) (f g h : Option Int) :
    Rounding.«given_maximum/1» (digitsT fraction lo hi f g h) = .ok (opt (g.or h)) := by
  cases fraction <;> cases g <;> cases h <;>
    simp [Rounding.«given_maximum/1», digitsT, significantT, fractionT, givenT, opt, Term.isMember, Lynx.Except.guard,
      pure, Except.pure]

theorem mantissa_precision_eval (fraction : Bool) (lo hi : Int) (f g h : Option Int) (first precision leading grouping padding : Int) :
    Rounding.«mantissa_precision/3» (digitsT fraction lo hi f g h) (.integer first)
      (layoutT precision leading grouping padding) =
      .ok (opt (if fraction then mantissaDigits true true hi precision f g h (first + 1) else none)) := by
  by_cases p0 : precision = 0
  · subst p0; cases fraction <;> simp [Rounding.«mantissa_precision/3», layoutT, mantissaDigits, opt, pure, Except.pure]
  · cases fraction <;> cases f <;> cases g <;> cases h <;>
      simp [Rounding.«mantissa_precision/3», layoutT, mantissaDigits, digitsT, fractionT, significantT, givenT, opt, p0,
        max_eval, Erlang.erlang.«+/2», pure, Except.pure]

/-- The place the code rounds a mantissa at. -/
theorem round_at_mantissa_eval (fraction stepped : Bool) (lo hi : Int) (f g h Y : Option Int) (M x : Int) (V : Term)
    (precision leading grouping padding : Int) (mode : Term)
    (hM : Rounding.«magnitude/1» V = .ok (.integer M))
    (hx : Rounding.«exponent/2» V (layoutT precision leading grouping padding) = .ok (.integer x)) :
    Rounding.«round_at_mantissa/5» V (opt (if fraction || stepped then none else some hi))
      (.tuple #[digitsT fraction lo hi f g h, mode]) (opt Y) (layoutT precision leading grouping padding) =
    Rounding.«round_at/3» V (opt (mantissaPlace fraction stepped hi precision f g h M (Y.getD x))) mode := by
  have given : ∀ X : Int, Y.getD x = X → Rounding.«round_at_mantissa/5» V (opt (if fraction || stepped then none else some hi))
      (.tuple #[digitsT fraction lo hi f g h, mode]) (opt Y) (layoutT precision leading grouping padding) =
      Rounding.«round_at/3» V (opt (mantissaPlace fraction stepped hi precision f g h M X)) mode := by
    intro X hX
    have hp := mantissa_precision_eval fraction lo hi f g h (M - X) precision leading grouping padding
    have hg := given_maximum_any fraction lo hi f g h
    have place : fewer ((fewer (if fraction || stepped then none else some hi)
          (if fraction then mantissaDigits true true hi precision f g h (M - X + 1) else none)).map (· + (-1 - M)))
        ((g.or h).map (· + -X)) = mantissaPlace fraction stepped hi precision f g h M X := by
      have a1 : (fun y : Int => y + (-1 - M)) = (fun y => y - (M + 1)) := by funext y; omega
      have a2 : (fun y : Int => y + -X) = (fun y => y - X) := by funext y; omega
      have a3 : M - X + 1 = M + 1 - X := by omega
      unfold mantissaPlace
      rw [a1, a2, a3]
      cases fraction <;> cases stepped <;> simp [fewer, mantissaDigits]
    simp only [Bool.or_eq_true] at place
    cases Y with
    | none =>
      simp only [Option.getD] at hX
      subst hX
      simp [Rounding.«round_at_mantissa/5», Lynx.Except.guard, Term.isMember, show opt none = Term.atom "nil" from rfl,
        hx, hM, hg, hp, Erlang.erlang.«-/2», Erlang.erlang.«-/1»]
      simp only [← show opt none = Term.atom "nil" from rfl, fewer_code, limit_eval, bind, Except.bind]
      rw [← place]
    | some y =>
      simp only [Option.getD] at hX
      subst hX
      simp [Rounding.«round_at_mantissa/5», Lynx.Except.guard, Term.isMember, show opt (some y) = Term.integer y from rfl,
        hM, hg, hp, Erlang.erlang.«-/2», Erlang.erlang.«-/1», pure, Except.pure]
      simp only [fewer_code, limit_eval, bind, Except.bind]
      rw [← place]
  exact given _ rfl

/-- The place the specification rounds a mantissa at. -/
theorem mantissa_places_eval (fraction : Bool) (lo hi units : Int) (f g h : Option Int) (M X : Int) (value : Term)
    (precision : Int) (h0 : 0 ≤ precision) (hM : «first_place/1» value = .ok (.integer (M + 1))) :
    («limiting/2» (digitsT fraction lo hi f g h) (.integer units) >>= fun l =>
      «mantissa_places/4» l value (.integer X) (.integer precision)) =
    .ok (opt (mantissaPlace fraction (decide (units ≠ 0)) hi precision f g h M X)) := by
  have hl := last_given_eval f g h
  have hs : ∀ kind bounds : Term, ∀ a : Option Int,
      «significant_places/5» kind bounds (givenT f g h) (.integer (M + 1 - X)) (.integer precision) = .ok (opt a) →
      «mantissa_places/4» (.tuple #[kind, bounds, givenT f g h]) value (.integer X) (.integer precision) =
        .ok (opt (fewer (a.map (· - (M + 1))) ((g.or h).map (· - X)))) := by
    intro kind bounds a ha
    simp only [«mantissa_places/4», hM, Erlang.erlang.«-/2», ha, less_eval, hl, fewer_spec, bind, Except.bind]
  cases fraction with
  | true =>
    have hlim : «limiting/2» (digitsT true lo hi f g h) (.integer units) =
        .ok (.tuple #[.atom "fraction", .tuple #[.integer lo, .integer hi], givenT f g h]) := by
      simp [«limiting/2», digitsT, fractionT, pure, Except.pure]
    simp only [hlim, bind, Except.bind]
    rw [hs _ _ (mantissaDigits true (decide (units ≠ 0)) hi precision f g h (M + 1 - X)) ?_]
    · rfl
    · by_cases p0 : precision = 0
      · subst p0
        cases f <;> cases g <;> cases h <;>
          simp [«significant_places/5», givenT, opt, mantissaDigits, Lynx.Except.guard, Erlang.erlang.«>=/2», isGE_decide,
            pure, Except.pure]
      · have p1 : 1 ≤ precision := by omega
        cases f <;> cases g <;> cases h <;>
          simp [«significant_places/5», givenT, opt, mantissaDigits, Lynx.Except.guard, Erlang.erlang.«>=/2», isGE_decide,
            p0, p1, max_eval, Erlang.erlang.«+/2», pure, Except.pure]
  | false =>
    by_cases u0 : units = 0
    · subst u0
      have hlim : «limiting/2» (digitsT false lo hi f g h) (.integer 0) =
          .ok (.tuple #[.atom "significant", .tuple #[.integer lo, .integer hi], givenT f g h]) := by
        simp [«limiting/2», digitsT, significantT, pure, Except.pure]
      simp only [hlim, bind, Except.bind]
      rw [hs _ _ (some hi) (by simp [«significant_places/5», opt, pure, Except.pure])]
      rfl
    · have hlim : «limiting/2» (digitsT false lo hi f g h) (.integer units) =
          .ok (.tuple #[.atom "rounded", .atom "nil", givenT f g h]) := by
        simp [«limiting/2», digitsT, significantT, u0, pure, Except.pure]
      simp only [hlim, bind, Except.bind]
      rw [hs _ _ none (by simp [«significant_places/5», opt, Lynx.Except.guard, pure, Except.pure])]
      simp [mantissaPlace, mantissaDigits, u0]

/-- A number rounded at a place, when that drops a digit: the code's magnitude and the specification's number. -/
theorem once_eval (s : Int) (c : Nat) (e : Int) (P : Option Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1) :
    ∃ (c' : Nat) (e' : Int),
      Rounding.«round_at/3» (dec 1 c e) (opt P) (.atom (swap m s)) = .ok (dec 1 c' e') ∧
      «once/3» (dec s c e) (opt P) (.atom m) = .ok (dec s c' e') ∧
      «once?/4» (dec s c' e') (dec s c e) (opt P) (.atom m) = .ok (.atom "true") := by
  cases P with
  | none =>
    exact ⟨c, e, by simp [Rounding.«round_at/3», opt, pure, Except.pure],
      by simp [«once/3», «drops?/2», opt, Lynx.Except.guard, Term.isMember, pure, Except.pure],
      by simp [«once?/4», «drops?/2», opt, Lynx.Except.guard, Term.isMember, Erlang.erlang.«=:=/2», Term.true, pure, Except.pure]⟩
  | some p =>
    by_cases keep : -e ≤ p
    · have ngt : ¬ p < -e := by omega
      exact ⟨c, e, by simp [Rounding.«round_at/3», opt, dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.tryWith,
          Erlang.erlang.«-/1», Erlang.erlang.«>=/2», isGE_decide, keep, pure, Except.pure],
        by simp [«once/3», «drops?/2», opt, dec, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«-/1»,
          Erlang.erlang.«</2», lt_decide, ngt, pure, Except.pure],
        by simp [«once?/4», «drops?/2», opt, dec, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«-/1»,
          Erlang.erlang.«</2», lt_decide, ngt, Erlang.erlang.«=:=/2», Term.true, pure, Except.pure]⟩
    · have lt : p < -e := by omega
      have r1 := round_eval s c e p m hm hs (by omega)
      have r2 := round_eval 1 c e p (swap m s) (swap_seven m hm s hs) (Or.inl rfl) (by omega)
      rw [roundedCoef_magnitude m hm s hs] at r2
      have law := round_holds s c e p m hm hs (by omega)
      have hnew := new3_eval s c e hs (by omega)
      simp only [«round_chooses_neighbour:ensures/5», hnew, r1, bind, Except.bind] at law
      obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le (roundedCoef_nonneg m s c e p)
      rw [hr] at r1 r2 law
      simp only [dec] at r1 r2 law ⊢
      exact ⟨r, -p, by simp [Rounding.«round_at/3», opt, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.tryWith,
          Erlang.erlang.«-/1», Erlang.erlang.«>=/2», isGE_decide, keep, r2, pure, Except.pure],
        by simp [«once/3», «drops?/2», opt, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«-/1»,
          Erlang.erlang.«</2», lt_decide, lt, r1, pure, Except.pure],
        by simp [«once?/4», «drops?/2», opt, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«-/1»,
          Erlang.erlang.«</2», lt_decide, lt, law, pure, Except.pure]⟩

theorem power_unique (a b : Nat) (c : Int) (a1 : (10 : Int) ^ a ≤ c) (a2 : c < 10 ^ (a + 1)) (b1 : (10 : Int) ^ b ≤ c)
    (b2 : c < 10 ^ (b + 1)) : a = b := by
  rcases Nat.lt_trichotomy a b with lt | eq | gt
  · have := pow_le (a + 1) b (by omega); omega
  · exact eq
  · have := pow_le (b + 1) a (by omega); omega

/-- Trailing zeros moved into the exponent leave the first digit's place. -/
theorem magnitude_reduced (s : Int) (c r j : Nat) (e M : Int) (hr : 0 < r) (hc : (r : Int) * 10 ^ j = c)
    (hM : «first_place/1» (dec s c e) = .ok (.integer (M + 1))) :
    Rounding.«magnitude/1» (dec 1 r (e + j)) = .ok (.integer M) := by
  have hj : (0 : Int) < 10 ^ j := Int.pow_pos (by decide)
  have hc0 : 0 < c := by have := Int.mul_pos (show (0 : Int) < r by omega) hj; omega
  obtain ⟨k, d1, d2, d3⟩ := coefficient_digits_eval r hr
  obtain ⟨l, f1, f2, f3⟩ := coefficient_digits_eval c hc0
  have same : l = k + j := by
    apply power_unique l (k + j) c f2 f3
    · rw [Int.pow_add, ← hc]; exact Int.mul_le_mul_of_nonneg_right d2 (Int.le_of_lt hj)
    · rw [show k + j + 1 = (k + 1) + j by omega, Int.pow_add, ← hc]; exact Int.mul_lt_mul_of_pos_right d3 hj
  have hne : c ≠ 0 := by omega
  have value : M + 1 = 1 + l + e := by
    simp [«first_place/1», dec, Term.getMapKeys, f1, hne, Erlang.erlang.«+/2»] at hM
    omega
  rw [magnitude_positive 1 r (e + j) (1 + k) (by omega) d1]
  congr 2
  omega

/-- The fewest fraction digits of a mantissa. -/
theorem mantissa_bounds_eval (fraction : Bool) (lo hi : Int) (f g h : Option Int) (V S : Term) (M : Int)
    (low : if fraction then 0 ≤ lo else 1 ≤ lo) (hle : lo ≤ hi)
    (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x) (ho : ∀ x y, f.or h = some x → g.or h = some y → x ≤ y)
    (hV : Rounding.«magnitude/1» V = .ok (.integer M)) (hS : «first_place/1» S = .ok (.integer (M + 1))) :
    ∃ a b : Int, Rounding.«fraction_bounds/3» (digitsT fraction lo hi f g h) V (.integer 0) =
        .ok (.tuple #[.integer a, .integer b]) ∧
      «written_bounds/4» (digitsT fraction lo hi f g h) S (.integer 0) (.integer 0) =
        .ok (.tuple #[.integer a, .integer b]) ∧ 0 ≤ a := by
  cases fraction with
  | true =>
    exact ⟨lo, hi, by simp [Rounding.«fraction_bounds/3», digitsT, fractionT, pure, Except.pure],
      by simp [«written_bounds/4», digitsT, fractionT, pure, Except.pure], by simpa using low⟩
  | false =>
    obtain ⟨q, q1, q2, q3⟩ := step_places_eval 0 0
    have q0 : q = 0 := by omega
    subst q0
    simp only [stepT, ↓reduceIte] at q1
    have order := bounds_order f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) 0))
      (max (mostGiven f g h) (held (max (hi - (M + 1)) 0))) hf hg hh ho
      (by unfold held; omega) (by unfold held; omega) (by omega) (by omega)
    refine ⟨_, (bounds f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) 0))).2, ?_, ?_, order.1⟩
    · have sp : Rounding.«significant_places/3» (.tuple #[.integer lo, .integer hi]) (.integer M) (.integer 0) =
          .ok (.tuple #[.integer (held (lo - (M + 1))), .integer (held (max (hi - (M + 1)) 0))]) := by
        simp [Rounding.«significant_places/3», q1, max_eval, places_eval, Erlang.erlang.«-/2», pure, Except.pure,
          show ∀ x : Int, x - 1 - M = x - (M + 1) by intro x; omega]
      have fp := fraction_pair_eval f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) 0))
      simp only [Rounding.«fraction_bounds/3», digitsT, significantT, Bool.false_eq_true, ↓reduceIte, hV, bind,
        Except.bind, sp, fp]
    · have fb := fraction_bounds_eval f g h (held (lo - (M + 1))) (held (max (hi - (M + 1)) 0))
      simp [«written_bounds/4», digitsT, significantT, hS, q2, max_eval, held_places_eval, Erlang.erlang.«-/2», fb]

theorem shift_eval (c e x : Int) : Rounding.«shift/2» (dec 1 c e) (.integer x) = .ok (dec 1 c (e + x)) := by
  simp [Rounding.«shift/2», dec, Term.getMapKeys, Lynx.Except.guard, Term.isMember, Erlang.erlang.«+/2»,
    Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]

/-- The digits of a rounded number at an exponent, written with no digit left out. -/
theorem mantissa_core (s : Int) (c : Nat) (e x padding : Int) (fraction strip : Bool) (lo hi : Int) (f g h : Option Int)
    (mode : Term) (low : if fraction then 0 ≤ lo else 1 ≤ lo) (hle : lo ≤ hi)
    (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x) (ho : ∀ x y, f.or h = some x → g.or h = some y → x ≤ y) (hp : 0 ≤ padding) :
    ∃ (V T : Term) (a b : Int),
      (Rounding.«shift/2» (dec 1 c e) (.integer (-x)) >>= fun v => «reduce/1» v) = .ok V ∧
      Rounding.«fraction_bounds/3» (digitsT fraction lo hi f g h) V (.integer 0) =
        .ok (.tuple #[.integer a, .integer b]) ∧
      Rounding.«output/5» (.tuple #[V, .integer x]) (.tuple #[.integer a, .atom "nil"]) mode (boolAtom strip)
        (.tuple #[.integer padding, .integer 0]) = .ok T ∧
      «mantissa_written?/6» T (digitsT fraction lo hi f g h) (dec s c e) (.integer x) (boolAtom strip)
        (.integer padding) = .ok (.atom "true") := by
  obtain ⟨M, m1, m2, -, -⟩ := first_eval 1 c (e - x)
  obtain ⟨r, j, hred, hrc, reduced, hV⟩ : ∃ (r j : Nat), «reduce/1» (dec 1 c (e - x)) = .ok (dec 1 r (if c = 0 then 0 else e - x + j)) ∧
      (r : Int) * 10 ^ j = c ∧ ((c = 0 ∧ r = 0) ∨ (0 < c ∧ 0 < r ∧ r % 10 ≠ 0)) ∧
      Rounding.«magnitude/1» (dec 1 r (if c = 0 then 0 else e - x + j)) = .ok (.integer M) := by
    rcases Nat.eq_zero_or_pos c with rfl | hc
    · refine ⟨0, 0, by simpa using reduce_zero 1 (e - x), by simp, Or.inl ⟨rfl, rfl⟩, ?_⟩
      obtain ⟨M', n1, -, n3, -⟩ := first_eval 1 0 0
      obtain ⟨M'', n1', -, n3', -⟩ := first_eval 1 0 (e - x)
      have z : ∀ y : Int, Rounding.«magnitude/1» (dec 1 0 y) = .ok (.integer 0) := by
        intro y
        rw [Rounding.«magnitude/1»]
        simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard]
        all_goals (intro a h; cases h)
      have := z (e - x)
      simp only [Int.natCast_zero] at m1
      rw [this] at m1
      simpa [z] using m1
    · obtain ⟨r, j, h1, h2, h3, h4⟩ := reduce_eval 1 c (e - x) hc
      obtain ⟨r', rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt h4)
      have hne : c ≠ 0 := by omega
      refine ⟨r', j, by simpa [hne] using h1, h2, Or.inr ⟨hc, by omega, by omega⟩, ?_⟩
      have := magnitude_reduced 1 c r' j (e - x) M (by omega) h2 m2
      simpa [hne] using this
  obtain ⟨a, b, b1, b2, a0⟩ := mantissa_bounds_eval fraction lo hi f g h _ _ M low hle hf hg hh ho hV m2
  generalize hE : (if c = 0 then 0 else e - x + (j : Int)) = E at *
  generalize hmax : max a (x - e) = maximum
  generalize hC : (c : Int) * 10 ^ (maximum + e - x).toNat = C
  have least : -maximum ≤ E := by
    rw [← hE]; split <;> omega
  have hcr : C = r * 10 ^ (E + maximum).toNat := by
    rw [← hC, ← hrc]
    rcases reduced with ⟨-, r0⟩ | ⟨c0, -, -⟩
    · subst r0; simp
    · have hne : c ≠ 0 := by omega
      rw [ite_eq_right hne] at hE
      rw [Int.mul_assoc, ← Int.pow_add]; congr 2; omega
  have hrE : -maximum + ((E + maximum).toNat : Int) = E := by omega
  have facts := padded_facts 1 r (E + maximum).toNat C a maximum strip (Or.inl rfl) a0 (by omega) hcr (by
    rcases reduced with ⟨c0, r0⟩ | ⟨-, r0, r1⟩
    · left; exact ⟨r0, by rw [hrE, ← hE, ite_eq_left c0]⟩
    · right; exact ⟨r0, r1⟩)
  rw [hrE] at facts
  obtain ⟨whole, fractional, padded, digits, htuple, hpad, split, hds, hval, hlong, hC0, hshort, hlast, hint⟩ := facts
  obtain ⟨W, P, rfl, rfl, rfl⟩ : ∃ W P : List Int, whole = W.map .integer ∧ padded = P.map .integer ∧
      digits = W ++ P := by
    obtain ⟨W, P, h1, h2, h3⟩ := List.map_eq_append_iff.mp split.symm
    exact ⟨W, P, h2.symm, h3.symm, h1⟩
  simp only [List.length_map] at hval hlong hshort hlast
  obtain ⟨T, z, t1, t2, t3, t4⟩ := written_core W P x C a maximum padding 0 strip
    (fun d m => hds d (by simp [m])) (fun d m => hds d (by simp [m])) hval hlong hC0 a0
    (by simpa using hshort) hlast (by simpa using hint) hp (by omega) (Or.inl rfl)
  have hkept := kept_eval 1 C maximum 0 hC0 (by omega) (by omega)
  simp only [↓reduceIte] at hkept
  simp only [hkept, bind, Except.bind] at t4
  refine ⟨_, T, a, b, ?_, b1, ?_, ?_⟩
  · simp only [shift_eval, bind, Except.bind]; exact hred
  · simp only [bind, Except.bind] at t1
    simp only [dec] at htuple ⊢
    simp [Rounding.«output/5», Elixir.Localize.Utils.Math.«fraction_digits/5», Elixir.Localize.Utils.Math.«round_fraction/3»,
      htuple, hpad, pure, Except.pure]
    exact t1
  · have hnew := new3_eval 1 c (e - x) (Or.inl rfl) (by omega)
    have hnew2 := new3_eval 1 C (-maximum) (Or.inl rfl) hC0
    have hz : «zero_coefficient?/1» (dec s c e) = .ok z := by
      have positive : (0 : Int) < 10 ^ (maximum + e - x).toNat := Int.pow_pos (by decide)
      rw [← t4]
      rcases Nat.eq_zero_or_pos c with c0 | c0
      · subst c0
        have : C = 0 := by rw [← hC]; simp
        subst this
        simp [«zero_coefficient?/1», dec, Term.getMapKeys]
      · have h1 : C ≠ 0 := by have := Int.mul_pos (show (0 : Int) < c by omega) positive; omega
        have h2 : c ≠ 0 := by omega
        simp [«zero_coefficient?/1», dec, Term.getMapKeys, h1, h2]
    have hten : «ten_to/1» (.integer (maximum + e - x)) = .ok (.integer (10 ^ (maximum + e - x).toNat)) := by
      have := ten_to_power (maximum + e - x).toNat
      rwa [show (((maximum + e - x).toNat : Nat) : Int) = maximum + e - x by omega] at this
    simp only [dec] at b2 hnew hnew2 t2 hz ⊢
    simp [«mantissa_written?/6», Term.getMapKeys, Erlang.erlang.«-/2», Erlang.erlang.«-/1», Erlang.erlang.«+/2»,
      Erlang.erlang.«*/2», hnew, b2, max_eval, hmax, hten, hC, hnew2, t2, t3, hz, equal_self, Lynx.Except.andAlso,
      Term.true]

theorem significant_limit_eval (fraction : Bool) (lo hi : Int) (f g h : Option Int) :
    Rounding.«significant_limit/1» (digitsT fraction lo hi f g h) =
      .ok (opt (if fraction || false then none else some hi)) := by
  cases fraction <;> simp [Rounding.«significant_limit/1», digitsT, fractionT, significantT, opt, pure, Except.pure]

/-- A number whose increment is applied, written in scientific notation. -/
theorem scientific_tail (s : Int) (c : Nat) (e : Int) (D : Term) (N lo hi units : Int) (fraction strip : Bool)
    (f g h Y : Option Int) (precision leading grouping padding : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hD : MantissaDigits D N fraction lo hi f g h) (h0 : 0 ≤ precision) (hg : 0 ≤ grouping) (hp : 0 ≤ padding) :
    ∃ (r V T L first places R exponent : Term) (a b : Int),
      Rounding.«round_at_mantissa/5» (dec 1 c e) (opt (if fraction || decide (units ≠ 0) then none else some hi))
        (.tuple #[D, .atom (swap m s)]) (opt Y) (layoutT precision leading grouping padding) = .ok r ∧
      (match Y with
        | none => Rounding.«exponent/2» r (layoutT precision leading grouping padding)
        | some y => .ok (.integer y)) = .ok exponent ∧
      (Erlang.erlang.«-/1» exponent >>= fun x => Rounding.«shift/2» r x >>= fun v => «reduce/1» v) = .ok V ∧
      Rounding.«fraction_bounds/3» D V (.integer 0) = .ok (.tuple #[.integer a, .integer b]) ∧
      Rounding.«output/5» (.tuple #[V, exponent]) (.tuple #[.integer a, .atom "nil"]) (.atom m) (boolAtom strip)
        (.tuple #[.integer padding, .integer 0]) = .ok T ∧
      «given_exponent/3» (opt Y) (dec s c e) (shapeT leading grouping) = .ok first ∧
      «limiting/2» D (.integer units) = .ok L ∧
      «mantissa_places/4» L (dec s c e) first (.integer precision) = .ok places ∧
      «once/3» (dec s c e) places (.atom m) = .ok R ∧
      «given_exponent/3» (opt Y) R (shapeT leading grouping) = .ok exponent ∧
      «once?/4» R (dec s c e) places (.atom m) = .ok (.atom "true") ∧
      «exponent_written?/4» (opt Y) first (dec s c e) (shapeT leading grouping) = .ok (.atom "true") ∧
      «exponent_written?/4» (opt Y) exponent R (shapeT leading grouping) = .ok (.atom "true") ∧
      «mantissa_written?/6» T D R exponent (boolAtom strip) (.integer padding) = .ok (.atom "true") ∧
      ∃ i : Int, exponent = .integer i := by
  obtain ⟨rfl, -, low, high, least, most, both, ordered⟩ := hD
  obtain ⟨M, m1, m2, -, -⟩ := first_eval s c e
  obtain ⟨x, x1, x2, x3⟩ := exponent_eval s c e precision leading grouping padding hg
  have code := round_at_mantissa_eval fraction (decide (units ≠ 0)) lo hi f g h Y M x _ precision leading grouping padding
    (.atom (swap m s)) m1 x1
  have spec := mantissa_places_eval fraction lo hi units f g h M (Y.getD x) _ precision h0 m2
  obtain ⟨L, hL⟩ : ∃ L, «limiting/2» (digitsT fraction lo hi f g h) (.integer units) = .ok L := by
    generalize hq : «limiting/2» (digitsT fraction lo hi f g h) (.integer units) = q at spec
    cases q with
    | ok l => exact ⟨l, rfl⟩
    | error _ => simp [bind, Except.bind] at spec
  simp only [hL, bind, Except.bind] at spec
  obtain ⟨c', e', o1, o2, o3⟩ := once_eval s c e
    (mantissaPlace fraction (decide (units ≠ 0)) hi precision f g h M (Y.getD x)) m hm hs
  obtain ⟨x', y1, y2, y3⟩ := exponent_eval s c' e' precision leading grouping padding hg
  obtain ⟨V, T, a, b, t1, t2, t3, t4⟩ := mantissa_core s c' e' (Y.getD x') padding fraction strip lo hi f g h (.atom m)
    low high least most both ordered hp
  refine ⟨dec 1 c' e', V, T, L, .integer (Y.getD x), opt _, dec s c' e', .integer (Y.getD x'), a, b, by rw [code, o1], ?_,
    ?_, t2, t3, ?_, hL, spec, o2, ?_, o3, ?_, ?_, t4, _, rfl⟩
  · cases Y with
    | none => exact y1
    | some y => rfl
  · simpa [Erlang.erlang.«-/1», bind, Except.bind] using t1
  · cases Y with
    | none => simpa [«given_exponent/3», opt] using x2
    | some y => simp [«given_exponent/3», opt, pure, Except.pure]
  · cases Y with
    | none => simpa [«given_exponent/3», opt] using y2
    | some y => simp [«given_exponent/3», opt, pure, Except.pure]
  · cases Y with
    | none => simpa [«exponent_written?/4», opt] using x3
    | some y => simp [«exponent_written?/4», opt, pure, Except.pure]
  · cases Y with
    | none => simpa [«exponent_written?/4», opt] using y3
    | some y => simp [«exponent_written?/4», opt, pure, Except.pure]

/-- The law, for any number whose magnitude times the multiplier is `n` with exponent `e`. -/
theorem scientific_core (s : Int) (n : Nat) (e k : Int) (X V D I : Term) (N w lo hi p units : Int) (fraction strip : Bool)
    (f g h Y : Option Int) (precision leading grouping padding : Int) (m : String) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hD : MantissaDigits D N fraction lo hi f g h) (h0 : 0 ≤ precision) (hg : 0 ≤ grouping) (hp : 0 ≤ padding)
    (hu : 0 ≤ units)
    (hmr : Rounding.«magnitude_rounding/2» (.tuple #[D, I, .atom m]) X = .ok (.tuple #[D, stepT units p, .atom (swap m s)]))
    (hscaled : Rounding.«scaled_magnitude/2» X (.integer k) = .ok V) (hdec : Rounding.«to_decimal/1» V = .ok (dec 1 n e))
    (hw : «coefficient_digits/1» (.integer n) = .ok (.integer w)) :
    (Rounding.«written_scientific/6» X (.integer k) (.tuple #[D, I, .atom m]) (opt Y) (boolAtom strip)
        (layoutT precision leading grouping padding) >>= fun t =>
      «scientific_written?/6» t (.tuple #[.integer s, .integer n, .integer e])
        (.tuple #[D, .tuple #[.integer units, .integer p], .atom m]) (opt Y) (boolAtom strip)
        (.tuple #[.integer precision, shapeT leading grouping, .integer padding])) = .ok (.atom "true") := by
  have hnew := new3_eval s n e hs (by omega)
  obtain ⟨c1, e1, v1, v2, v3⟩ : ∃ (c1 : Nat) (e1 : Int),
      «stepped/5» (dec s n e) D (.integer units) (.integer p) (.atom m) = .ok (dec s c1 e1) ∧
      (∀ layout, Rounding.«round_mantissa/4» (dec 1 n e) (.tuple #[D, stepT units p, .atom (swap m s)]) (opt Y) layout =
        Rounding.«round_at_mantissa/5» (dec 1 c1 e1) (opt (if fraction || decide (units ≠ 0) then none else some hi))
          (.tuple #[D, .atom (swap m s)]) (opt Y) layout) ∧
      «stepped?/5» (dec s c1 e1) (.tuple #[.integer s, .integer n, .integer e]) D
        (.tuple #[.integer units, .integer p]) (.atom m) = .ok (.atom "true") := by
    by_cases u0 : units = 0
    · subst u0
      refine ⟨n, e, by simp [«stepped/5», pure, Except.pure], fun layout => ?_, by simp [«stepped?/5», pure, Except.pure]⟩
      have := significant_limit_eval fraction lo hi f g h
      rw [← hD.term] at this
      simp [Rounding.«round_mantissa/4», stepT, this]
    · obtain ⟨r, e', q1, q2, q3⟩ := significant_stage s n e D N w m hm hs hD.shape hw
      obtain ⟨r', x', j1, j2, j3⟩ := step_signed s r e' units p m hm hs (by omega) _ (Or.inl rfl)
      refine ⟨r', x', by simp [«stepped/5», u0, q1, j2], fun layout => ?_, by simp [«stepped?/5», u0, hnew, q1, q3, j3, Lynx.Except.andAlso]⟩
      have hr : Rounding.«rounded/2» (dec 1 n e) (.tuple #[D, stepT units p, .atom (swap m s)]) =
          .ok (dec 1 r' x') := by
        simp only [Rounding.«rounded/2», q2, j1, bind, Except.bind]
      simp only [stepT, u0, ↓reduceIte, dec] at hr ⊢
      simp [Rounding.«round_mantissa/4», hr, opt, u0]
  obtain ⟨r, T0, T, L, first, places, R, x, a, b, t1, t2, t3, t4, t5, z1, z2, z3, z4, z5, z6, z7, z8, z9, -⟩ :=
    scientific_tail s c1 e1 D N lo hi units fraction strip f g h Y precision leading grouping padding m hm hs hD h0 hg hp
  have v4 := (v2 (layoutT precision leading grouping padding)).trans t1
  clear v2 t1
  have mant : Rounding.«rounded_mantissa/5» X (.integer k) (.tuple #[D, I, .atom m]) (opt Y)
      (layoutT precision leading grouping padding) = .ok (.tuple #[T0, x]) := by
    simp only [bind, Except.bind] at t3
    split at t3
    · simp at t3
    · rename_i q hq
      split at t3
      · simp at t3
      · rename_i u hu'
        cases Y with
        | none =>
          simp only [show opt none = Term.atom "nil" from rfl] at v4 ⊢
          simp only at t2
          simp [Rounding.«rounded_mantissa/5», hmr, hscaled, hdec, v4, t2, hq, hu', t3, Lynx.Except.guard, Term.isMember,
            pure, Except.pure]
        | some y =>
          simp only [Except.ok.injEq] at t2
          subst t2
          simp only [show opt (some y) = Term.integer y from rfl] at v4 ⊢
          simp [Rounding.«rounded_mantissa/5», hmr, hscaled, hdec, v4, hq, hu', t3, Lynx.Except.guard, Term.isMember,
            pure, Except.pure]
  have code : Rounding.«written_scientific/6» X (.integer k) (.tuple #[D, I, .atom m]) (opt Y) (boolAtom strip)
      (layoutT precision leading grouping padding) = .ok T := by
    simp only [layoutT] at mant ⊢
    simp [Rounding.«written_scientific/6», mant, t4, t5]
  simp only [code, bind, Except.bind]
  simp only [shapeT] at *
  simp [«scientific_written?/6», hnew, v1, v3, z1, z2, z3, z4, z5, z6, z7, z8, z9, Lynx.Except.andAlso]

/-- The numbers the law is given: a `Decimal`, or an integer with no exponent. -/
theorem number_eval (s : Int) (c : Nat) (k : Int) (E D I : Term) (z p : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k) (hI : Rounding.«exact_increment/1» I = .ok (stepT z p))
    (hE : «exponent_or_integer?/3» E (.integer s) (.integer c) = .ok (.atom "true")) :
    ∃ (X V : Term) (e : Int), «number/3» (.integer s) (.integer c) E = .ok X ∧ «place_of/1» E = .ok (.integer e) ∧
      Rounding.«magnitude_rounding/2» (.tuple #[D, I, .atom m]) X =
        .ok (.tuple #[D, stepT z p, .atom (swap m s)]) ∧
      Rounding.«scaled_magnitude/2» X (.integer k) = .ok V ∧
      Rounding.«to_decimal/1» V = .ok (dec 1 (c * k) e) := by
  have hswap := swapped_eval m hm s hs
  have hck : 0 ≤ (c : Int) * k := Int.mul_nonneg (by omega) (by omega)
  by_cases none : E = .atom "nil"
  · subst none
    have pos : s = 1 ∨ 1 ≤ (c : Int) := by
      by_cases one : s = 1
      · exact Or.inl one
      · right
        simpa [«exponent_or_integer?/3», Lynx.Except.orElse, Erlang.erlang.«==/2», Term.compare, one, Term.true,
          Term.false, Erlang.erlang.«>=/2», isGE_decide] using hE
    have hneg := below_zero (s * c)
    have hsign : decide (s * (c : Int) < 0) = decide (s < 0) := by
      rcases hs with rfl | rfl
      · simp
      · have : (1 : Int) ≤ c := by omega
        simp; omega
    rw [hsign] at hneg
    have habs : ((s * (c : Int)).natAbs : Int) = c := by rcases hs with rfl | rfl <;> omega
    refine ⟨.integer (s * c), .integer (c * k), 0, by simp [«number/3», Erlang.erlang.«*/2»],
      by simp [«place_of/1», pure, Except.pure], ?_, ?_, ?_⟩
    · simp [Rounding.«magnitude_rounding/2», Rounding.«negative?/1», Term.getMapKeys, hneg, hswap, hI]
    · simp only [Rounding.«scaled_magnitude/2», Erlang.erlang.«abs/1», Erlang.erlang.«*/2», habs]
      simp [habs]
    · have hlt : ¬ (c : Int) * k < 0 := by omega
      have := new3_eval 1 (c * k) 0 (Or.inl rfl) hck
      simp [Rounding.«to_decimal/1», Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1»,
        Erlang.erlang.«</2», Lynx.Except.andAlso, lt_decide, hlt, this]
  · obtain ⟨e, rfl⟩ : ∃ e, E = .integer e := by
      apply integer_of
      revert hE
      unfold «exponent_or_integer?/3»
      split
      · exact absurd rfl none
      · intro h; simpa [Term.true] using h
    have hnew := new3_eval s c e hs (by omega)
    have hneg := below_zero s
    refine ⟨dec s c e, _, e, by simp [«number/3», hnew], by simp [«place_of/1», pure, Except.pure], ?_,
      scaled_decimal s c e k hk, ?_⟩
    · simp [Rounding.«magnitude_rounding/2», Rounding.«negative?/1», dec, Term.getMapKeys, hneg, hswap, hI]
    · simp [Rounding.«to_decimal/1», dec, Term.getMapKeys, pure, Except.pure]

theorem layout_of (a b c d : Term) (h : «layout?/4» a b c d = .ok (.atom "true")) :
    ∃ x y z w : Int, a = .integer x ∧ b = .integer y ∧ c = .integer z ∧ d = .integer w ∧ 0 ≤ x ∧ 1 ≤ y ∧ 0 ≤ z ∧ 0 ≤ w := by
  simp only [«layout?/4», Lynx.Except.andAlso_eq_true] at h
  obtain ⟨⟨⟨⟨⟨⟨⟨i1, h1⟩, i2⟩, h2⟩, i3⟩, h3⟩, i4⟩, h4⟩ := h
  obtain ⟨x, rfl⟩ := integer_of _ i1
  obtain ⟨y, rfl⟩ := integer_of _ i2
  obtain ⟨z, rfl⟩ := integer_of _ i3
  obtain ⟨w, rfl⟩ := integer_of _ i4
  simp [Erlang.erlang.«>=/2», isGE_decide] at h1 h2 h3 h4
  exact ⟨x, y, z, w, rfl, rfl, rfl, rfl, h1, h2, h3, h4⟩

/-- The law of scientific and engineering notation. -/
theorem scientific_written_holds (s : Int) (c : Nat) (k : Int) (E D U P I : Term) (z p : Int) (Y : Option Int) (m : String)
    (strip : Bool) (precision leading grouping padding : Term) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k)
    (hE : «exponent_or_integer?/3» E (.integer s) (.integer c) = .ok (.atom "true"))
    (hD : «rounding_digits?/1» D = .ok (.atom "true")) (hI : Increment U P I z p)
    (hL : «layout?/4» precision leading grouping padding = .ok (.atom "true")) :
    «scientific_written:ensures/14» (.integer s) (.integer c) E (.integer k) D U P (.atom m) (boolAtom strip) (opt Y)
      precision leading grouping padding = .ok (.atom "true") := by
  obtain ⟨N, fraction, lo, hi, f, g, h, digits⟩ := mantissa_digits_of D (by simpa [Term.true] using hD)
  obtain ⟨x, y, w, v, rfl, rfl, rfl, rfl, hx, hy, hw, hv⟩ := layout_of _ _ _ _ hL
  obtain ⟨X, V, e, n1, n2, n3, n4, n5⟩ := number_eval s c k E D I z.natAbs p m hm hs hk hI.exact hE
  obtain ⟨n, hn⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ c * k from Int.mul_nonneg (by omega) (by omega))
  obtain ⟨width, -, w2⟩ := width_eval n (by omega)
  rw [hn] at n5
  have core := scientific_core s n e k X V D I N width lo hi p z.natAbs fraction strip f g h Y x y w v m hm hs digits hx hw hv
    (by omega) n3 n4 n5 w2
  have hmul : Erlang.erlang.«*/2» (.integer c) (.integer k) = .ok (.integer n) := by
    simp [Erlang.erlang.«*/2», hn]
  have habsu : Erlang.erlang.«abs/1» U = .ok (.integer z.natAbs) := by rw [hI.units]; simp [Erlang.erlang.«abs/1»]
  simp only [layoutT, shapeT, bind, Except.bind] at core
  simp only [«scientific_written:ensures/14», n1, hI.given, hI.place, n2, hmul, habsu, bind, Except.bind]
  exact core

end Elixir.Localize.Utils.DecimalLawsTest
