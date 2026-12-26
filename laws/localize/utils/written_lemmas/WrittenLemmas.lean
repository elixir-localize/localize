module

public import WrittenBounds
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The laws `number_written/11`, `integer_written/9` and `sign_shown/3`.
`written_from_value` composes the increment, the fraction digits and the digits
written of a number already rounded to its significant digits;
`number_written_holds` and `integer_written_holds` add the first step. The
`_of` lemmas read the preconditions, and `sign_shown_holds` is by cases.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- A map is not an integer. -/
theorem map_not_integer (entries : List (Term × Term)) (z : Int) :
    Erlang.erlang.«==/2» (.map entries) (.integer z) = .ok (.atom "false") := by
  have h : Term.compare (Term.fuel (.map entries) (.integer z)) (.map entries) (.integer z) ≠ .eq := by
    unfold Term.fuel
    rw [Term.compare.eq_def]
    simp [Term.Compare.compareStep]
  simp [Erlang.erlang.«==/2», h, Term.false]

/-- An increment as `exact_increment/1` gives it. -/
def stepT (units place : Int) : Term :=
  if units = 0 then .integer 0 else dec 1 units place

/-- An increment the law takes, `units` and `place`, with what the code and the specification read of it. -/
structure Increment (U P I : Term) (z p : Int) : Prop where
  units : U = .integer z
  given : «step/2» U P = .ok I
  place : «place_of/1» P = .ok (.integer p)
  exact : Rounding.«exact_increment/1» I = .ok (stepT z.natAbs p)
  some : I ≠ .atom "nil"

theorem dec_not_zero (s c e : Int) : Erlang.erlang.«==/2» (dec s c e) (.integer 0) = .ok (.atom "false") :=
  map_not_integer _ _

theorem exact_decimal (s c e : Int) :
    Rounding.«exact_increment/1» (dec s c e) = .ok (if c = 0 then .integer 0 else dec 1 c e) := by
  have nz := dec_not_zero s c e
  by_cases z : c = 0
  · subst z
    simp [Rounding.«exact_increment/1», nz, Lynx.Except.guard]
    simp [dec, Term.getMapKeys, pure, Except.pure]
  · simp [Rounding.«exact_increment/1», nz, Lynx.Except.guard, z]
    simp [dec, Term.getMapKeys, z, Rounding.«to_decimal/1», Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup,
      Term.mapPut, pure, Except.pure]

theorem exact_integer (z : Int) : Rounding.«exact_increment/1» (.integer z) = .ok (stepT z.natAbs 0) := by
  by_cases h : z = 0
  · subst h; simp [Rounding.«exact_increment/1», Lynx.Except.guard, stepT, Erlang.erlang.«==/2», pure, Except.pure]
  · have h' : (z.natAbs : Int) ≠ 0 := by omega
    by_cases neg : z < 0
    · have a := new3_eval (-1) (-z) 0 (Or.inr rfl) (by omega)
      have b : -z = (z.natAbs : Int) := by omega
      rw [b] at a
      simp [Rounding.«exact_increment/1», Lynx.Except.guard, stepT, Erlang.erlang.«==/2», Term.compare, h, h',
        Term.getMapKeys, Rounding.«to_decimal/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«</2», lt_decide, neg,
        Lynx.Except.andAlso, Erlang.erlang.«-/1», a, b, Term.true]
      simp [dec, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]
    · have a := new3_eval 1 z 0 (Or.inl rfl) (by omega)
      have b : z = (z.natAbs : Int) := by omega
      simp [Rounding.«exact_increment/1», Lynx.Except.guard, stepT, Erlang.erlang.«==/2», Term.compare, h, h',
        Term.getMapKeys, Rounding.«to_decimal/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«</2», lt_decide, neg,
        Lynx.Except.andAlso, a, Term.true, Term.false]
      rw [← b]
      simp [dec, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]

/-- A place given is a `Decimal`'s, whatever its sign. -/
theorem increment_decimal (z p : Int) : ∃ I, Increment (.integer z) (.integer p) I z p := by
  by_cases neg : z < 0
  · refine ⟨dec (-1) (-z) p, rfl, ?_, rfl, ?_, by simp [dec]⟩
    · simp [«step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, neg, Erlang.erlang.«-/1»,
        new3_eval (-1) (-z) p (Or.inr rfl) (by omega), Term.true]
    · rw [exact_decimal, show -z = (z.natAbs : Int) by omega]; rfl
  · refine ⟨dec 1 z p, rfl, ?_, rfl, ?_, by simp [dec]⟩
    · simp [«step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, neg,
        new3_eval 1 z p (Or.inl rfl) (by omega), Term.true, Term.false]
    · rw [exact_decimal]; unfold stepT; rw [show (z.natAbs : Int) = z by omega]

theorem increment_integer (z : Int) : Increment (.integer z) (.atom "nil") (.integer z) z 0 :=
  ⟨rfl, rfl, rfl, exact_integer z, by simp⟩

theorem increment_float : Increment (.integer 0) (.atom "float") (.float ⟨false, 0, 0⟩) 0 0 :=
  ⟨rfl, rfl, rfl, by rfl, by simp⟩

/-- The increment step: on the magnitude as the code takes it, and on the signed value as the
specification does. -/
theorem step_signed (s : Int) (r : Nat) (e units : Int) (p : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) (hu : 0 < units) (V : Term)
    (hV : V = dec 1 r e ∨ (V = .integer r ∧ e = 0)) :
    ∃ (r' : Nat) (x : Int), Rounding.«round_to_increment/3» V (stepT units p) (.atom (swap m s)) =
        .ok (dec 1 r' x) ∧
      «step_value/4» (dec s r e) (.integer units) (.integer p) (.atom m) =
        .ok (dec s r' x) ∧
      «step_rounded?/5» (dec s r' x) (dec s r e) (.integer units) (.integer p)
        (.atom m) = .ok (.atom "true") := by
  have hne : units ≠ 0 := by omega
  obtain ⟨r', x, h1, h2⟩ := increment_signed s r e units (p) m hm hs (by omega)
  have law := increment_holds s r e units (p) m (by omega) hm hs
  have hstep := new3_eval 1 units p (Or.inl rfl) (by omega)
  have hnew := new3_eval s r e hs (by omega)
  simp only [«increment_chooses_multiple:ensures/6», hstep, hnew, h1, bind, Except.bind] at law
  have dV : Rounding.«to_decimal/1» V = .ok (dec 1 r e) := by
    rcases hV with rfl | ⟨rfl, rfl⟩
    · simp [Rounding.«to_decimal/1», dec, Term.getMapKeys, pure, Except.pure]
    · have hlt : ¬ compare (r : Int) 0 = .lt := by rw [lt_decide]; omega
      have := new3_eval 1 r 0 (Or.inl rfl) (by omega)
      simp [Rounding.«to_decimal/1», Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1»,
        Erlang.erlang.«</2», Lynx.Except.andAlso, hlt, this]
  refine ⟨r', x, ?_, ?_, ?_⟩
  · simp only [dec] at dV h2 ⊢
    simp [Rounding.«round_to_increment/3», stepT, hne, dec, dV, h2]
  · simp [«step_value/4», hne, hstep, h1]
  · simp only [dec] at law ⊢
    simp [«step_rounded?/5», hne, Term.getMapKeys, law]

theorem step_places_eval (units p : Int) : ∃ q : Int,
    Rounding.«increment_places/1» (stepT units p) = .ok (.integer q) ∧
    «step_places/2» (.integer units) (.integer p) = .ok (.integer q) ∧
    ((units = 0 ∧ q = 0) ∨ (units ≠ 0 ∧ q = -p)) := by
  by_cases z : units = 0
  · subst z
    exact ⟨0, by simp [Rounding.«increment_places/1», stepT, pure, Except.pure],
      by simp [«step_places/2», pure, Except.pure], Or.inl ⟨rfl, rfl⟩⟩
  · exact ⟨-p, by simp [Rounding.«increment_places/1», stepT, z, dec, Term.getMapKeys, Erlang.erlang.«-/1»],
      by simp [«step_places/2», z, Erlang.erlang.«-/1»], Or.inr ⟨z, rfl⟩⟩

/-- The last rounding, to the fraction digits, and the tuple written, from the bounds and the value the
increment leaves. -/
theorem written_finish (D V step units place : Term) (s : Int) (r1 r2 : Nat) (e1 e2 imin imax : Int) (m : String)
    (strip : Bool) (hm : Seven m) (hs : s = 1 ∨ s = -1)
    (hV : V = dec 1 r2 e2 ∨ (V = .integer r2 ∧ e2 = 0))
    (hstep : «step_value/4» (dec s r1 e1) units place (.atom m) = .ok (dec s r2 e2))
    (hrounded : «step_rounded?/5» (dec s r2 e2) (dec s r1 e1) units place (.atom m) = .ok (.atom "true"))
    (hb : Bounded D V (dec s r2 e2) step units place)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ T, Rounding.«digit_tuple/4» V (.tuple #[D, step, .atom (swap m s)])
        (boolAtom strip) (.tuple #[.integer imin, .integer imax]) = .ok T ∧
      «digits_written?/5» T (dec s r1 e1) (.tuple #[D, .tuple #[units, place], .atom m]) (boolAtom strip)
        (.tuple #[.integer imin, .integer imax]) = .ok (.atom "true") := by
  obtain ⟨lo, hi, b1, b2, h0, h1⟩ := hb
  have seven := swap_seven m hm s hs
  have same := roundedCoef_magnitude m hm s hs r2 e2 hi
  obtain ⟨T, z, t1, t2, t3, t4⟩ : ∃ T z : Term,
      (Elixir.Localize.Utils.Math.«fraction_digits/5» V (.integer hi) (.integer lo)
          (.atom (swap m s)) (boolAtom strip) >>= fun f =>
        Elixir.Localize.Utils.Digits.«output_tuple/1» (.tuple #[f, .integer 0]) >>=
        fun t => Elixir.Localize.Utils.Digits.«pad_integer/2» t (.integer imin) >>=
        fun t => Elixir.Localize.Utils.Digits.«truncate_integer/2» t (.integer imax)) = .ok T ∧
      «digit_tuple?/8» T (.integer 1) (dec 1 (roundedCoef m s r2 e2 hi) (-hi)) (.integer lo)
        (.integer hi) (boolAtom strip) (.integer 0) (.tuple #[.integer imin, .integer imax]) = .ok Term.true ∧
      Rounding.«zero?/1» T = .ok z ∧
      («kept/3» (dec 1 (roundedCoef m s r2 e2 hi) (-hi)) (.integer hi) (.integer imax) >>=
        fun k => «zero_coefficient?/1» k) = .ok z := by
    rw [← same]
    rcases hV with rfl | ⟨rfl, rfl⟩
    · exact decimal_tuple r2 e2 lo hi imin imax (swap m s) strip seven h0 h1 hmin hmax hle
    · exact integer_tuple r2 lo hi imin imax (swap m s) strip h0 h1 hmin hmax hle
  refine ⟨T, ?_, ?_⟩
  · simp only [Rounding.«digit_tuple/4», Rounding.«output/5», b1, bind, Except.bind] at t1 ⊢
    exact t1
  · have hround := placed_eval s r2 e2 hi m hm hs
    have law := placed_rounded s r2 e2 hi m hm hs
    generalize roundedCoef m s r2 e2 hi = R at hround law t2 t4
    have self := equal_self z
    cases hk : «kept/3» (dec 1 R (-hi)) (.integer hi) (.integer imax) with
    | error x => rw [hk] at t4; simp at t4
    | ok k =>
      rw [hk] at t4
      simp only [bind, Except.bind] at t4
      simp only [dec, Term.true] at hstep b2 hround law t2 hk hrounded
      simp [«digits_written?/5», dec, Term.getMapKeys, hstep, b2, hround, law, t2, hk, t3, t4, self, hrounded,
        Term.mapPut, Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup]

/-- `Rounding.magnitude_mode/2` swaps the directed modes of a negative number. -/
theorem swapped_eval (m : String) (hm : Seven m) (s : Int) (hs : s = 1 ∨ s = -1) :
    Rounding.«magnitude_mode/2» (.atom m) (boolAtom (decide (s < 0))) = .ok (.atom (swap m s)) := by
  rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rcases hs with rfl | rfl <;>
    simp [Rounding.«magnitude_mode/2», swap, boolAtom, pure, Except.pure]

theorem below_zero (s : Int) : Erlang.erlang.«</2» (.integer s) (.integer 0) = .ok (boolAtom (decide (s < 0))) := by
  by_cases h : s < 0
  · simp [Erlang.erlang.«</2», lt_decide, h, boolAtom]
  · simp [Erlang.erlang.«</2», lt_decide, h, boolAtom]

/-- The kind of digits a number is rounded to. -/
def digitsT (fraction : Bool) (lo hi : Int) (f g h : Option Int) : Term :=
  if fraction then fractionT lo hi (givenT f g h) else significantT lo hi f g h

/-- The shapes `rounding_digits?/1` accepts, with what it says of them. -/
def Shape (D : Term) (N : Int) : Prop :=
  (∃ lo hi g, D = fractionT lo hi g ∧ 0 ≤ lo ∧ lo ≤ hi ∧ N = hi) ∨
  (∃ lo hi f g h, D = significantT lo hi f g h ∧ 1 ≤ lo ∧ lo ≤ hi ∧
    (∀ x, f = some x → 0 ≤ x) ∧ (∀ x, g = some x → 0 ≤ x) ∧ (∀ x, h = some x → 0 ≤ x) ∧
    (∀ x y, f.or h = some x → g.or h = some y → x ≤ y) ∧ N = max hi (mostGiven f g h))

/-- The bounds of any value the increment leaves. -/
theorem bounds_of (D : Term) (N s units p : Int) (hD : Shape D N) (V : Term) (r : Nat) (e : Int)
    (hV : V = dec 1 r e ∨ (V = .integer r ∧ e = 0)) :
    Bounded D V (dec s r e) (stepT units p) (.integer units) (.integer p) := by
  obtain ⟨q, q1, q2, -⟩ := step_places_eval units p
  rcases hD with ⟨lo, hi, g, rfl, h0, h1, rfl⟩ | ⟨lo, hi, f, g, h, rfl, h1, h2, hf, hg, hh, ho, rfl⟩
  · exact fraction_bounded lo _ g V _ _ _ _ h0 h1
  · exact significant_bounded lo hi f g h s r e q V _ _ _ h2 hf hg hh ho hV q1 q2

/-- Digits a number can be rounded to, with the caller's fraction digits in order. -/
structure MantissaDigits (D : Term) (N : Int) (fraction : Bool) (lo hi : Int) (f g h : Option Int) : Prop where
  term : D = digitsT fraction lo hi f g h
  shape : Shape D N
  low : if fraction then 0 ≤ lo else 1 ≤ lo
  high : lo ≤ hi
  least : ∀ x, f = some x → 0 ≤ x
  most : ∀ x, g = some x → 0 ≤ x
  both : ∀ x, h = some x → 0 ≤ x
  ordered : ∀ x y, f.or h = some x → g.or h = some y → x ≤ y

/-- The increment step and the final rounding of a value already rounded to its significant digits. -/
theorem written_from_value (D : Term) (N : Int) (V : Term) (s : Int) (r : Nat) (e units imin imax : Int)
    (p : Int) (m : String) (strip : Bool) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hu : 0 ≤ units)
    (hD : Shape D N) (hV : V = dec 1 r e ∨ (V = .integer r ∧ e = 0))
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ V' T, Rounding.«round_to_increment/3» V (stepT units p) (.atom (swap m s)) = .ok V' ∧
      Rounding.«digit_tuple/4» V' (.tuple #[D, stepT units p, .atom (swap m s)])
        (boolAtom strip) (.tuple #[.integer imin, .integer imax]) = .ok T ∧
      «digits_written?/5» T (dec s r e) (.tuple #[D, .tuple #[.integer units, .integer p], .atom m])
        (boolAtom strip) (.tuple #[.integer imin, .integer imax]) = .ok (.atom "true") := by
  by_cases z : units = 0
  · subst z
    have b := bounds_of D N s 0 p hD V r e hV
    obtain ⟨T, t1, t2⟩ := written_finish D V (stepT 0 p) (.integer 0) (.integer p) s r r e e imin
      imax m strip hm hs hV (by simp [«step_value/4», pure, Except.pure])
      (by simp [«step_rounded?/5», pure, Except.pure]) b hmin hmax hle
    refine ⟨V, T, ?_, t1, t2⟩
    simp [Rounding.«round_to_increment/3», stepT, Lynx.Except.guard, Erlang.erlang.«==/2», pure, Except.pure]
  · obtain ⟨r', x, c1, c2, c3⟩ := step_signed s r e units p m hm hs (by omega) V hV
    have b := bounds_of D N s units p hD (dec 1 r' x) r' _ (Or.inl rfl)
    obtain ⟨T, t1, t2⟩ := written_finish D _ (stepT units p) (.integer units) (.integer p) s r r' e _
      imin imax m strip hm hs (Or.inl rfl) c2 c3 b hmin hmax hle
    exact ⟨_, T, c1, t1, t2⟩

theorem scaled_decimal (s : Int) (c : Nat) (e k : Int) (hk : 1 ≤ k) :
    Rounding.«scaled_magnitude/2» (dec s c e) (.integer k) = .ok (dec 1 (c * k) e) := by
  by_cases one : k = 1
  · subst one
    simp [Rounding.«scaled_magnitude/2», Rounding.«to_decimal/1», Rounding.«multiply/2», dec, Term.getMapKeys,
      Lynx.Except.guard, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, pure, Except.pure]
  · simp [Rounding.«scaled_magnitude/2», Rounding.«to_decimal/1», Rounding.«multiply/2», dec, Term.getMapKeys,
      Lynx.Except.guard, Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Erlang.erlang.«*/2», one,
      pure, Except.pure]

/-- The significant step of a signed number, in the code and in the specification. -/
theorem significant_stage (s : Int) (n : Nat) (e : Int) (D : Term) (N w : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) (hD : Shape D N) (hw : «coefficient_digits/1» (.integer n) = .ok (.integer w)) :
    ∃ (r : Nat) (e' : Int),
      «significant_value/3» (dec s n e) D (.atom m) = .ok (dec s r e') ∧
      Rounding.«round_to_significant/3» (dec 1 n e) D (.atom (swap m s)) = .ok (dec 1 r e') ∧
      «significant_rounded?/4» (dec s r e') (.tuple #[.integer s, .integer n, .integer e]) D (.atom m) =
        .ok (.atom "true") := by
  have hnew' := new3_eval s n e hs (by omega)
  rcases hD with ⟨lo, hi, g, rfl, h0, h1, rfl⟩ | ⟨lo, hi, f, g, h, rfl, h1, h2, hf, hg, hh, ho, rfl⟩
  · exact ⟨n, e, by simp [«significant_value/3», fractionT, pure, Except.pure],
      by simp [Rounding.«round_to_significant/3», fractionT, pure, Except.pure],
      by simp [«significant_rounded?/4», fractionT, pure, Except.pure]⟩
  · obtain ⟨M, m1, m2, m3, -⟩ := first_eval s n e
    obtain ⟨M', m1', -, -, -⟩ := first_eval 1 n e
    have code := coarser_eval f g h hi M (dec 1 n e) m1
    have spec := first_given_eval f g h hi M (dec s n e) m2
    by_cases first : coarser g h hi M = true
    · obtain ⟨x, hx, less⟩ : ∃ x, g.or h = some x ∧ x < hi - (M + 1) := by
        unfold coarser at first
        split at first
        · simp at first
        · rename_i x hx; exact ⟨x, hx, by simpa using first⟩
      have x0 : 0 ≤ x := by
        cases g <;> cases h <;> simp at hx <;> subst hx <;> first | exact hg _ rfl | exact hh _ rfl
      obtain ⟨r, e', r1, r2, law⟩ : ∃ (r : Nat) (e' : Int),
          «round/3» (dec s n e) (.integer x) (.atom m) = .ok (dec s r e') ∧
          «round/3» (dec 1 n e) (.integer x) (.atom (swap m s)) = .ok (dec 1 r e') ∧
          «placed?/4» (dec s r e') (.tuple #[.integer s, .integer n, .integer e]) (.integer x) (.atom m) =
            .ok (.atom "true") := by
        rcases Nat.eq_zero_or_pos n with rfl | hn
        · have zero : ∀ e' : Int, «placed?/4» (dec s (0 : Nat) e')
              (.tuple #[.integer s, .integer (0 : Nat), .integer e]) (.integer x) (.atom m) = .ok (.atom "true") := by
            intro e'
            simp [«placed?/4», dec, Term.getMapKeys, equal_self, Lynx.Except.andAlso]
          by_cases small : e + x ≤ 6178
          · have r1 := round_eval s 0 e x m hm hs small
            have r2 := round_eval 1 0 e x (swap m s) (swap_seven m hm s hs) (Or.inl rfl) small
            rw [roundedCoef_zero m hm] at r1
            rw [roundedCoef_zero _ (swap_seven m hm s hs)] at r2
            exact ⟨0, -x, r1, r2, zero _⟩
          · exact ⟨0, e, round_past s _ e x _ (by omega), round_past 1 _ e x _ (by omega), zero _⟩
        by_cases far : 6178 < e + x
        · refine ⟨n, e, round_past s _ e x _ far, round_past 1 _ e x _ far, ?_⟩
          have hne : n ≠ 0 := by omega
          have self := equal_self (dec s n e)
          have moved : ¬ e = -x := by omega
          simp only [dec] at self hnew' ⊢
          simp [«placed?/4», «rounded?/6», Term.getMapKeys, hne, hnew', self, moved, Term.compare,
            Erlang.erlang.«==/2», Erlang.erlang.«-/1», Erlang.erlang.«+/2», Erlang.erlang.«>=/2», isGE_decide,
            Lynx.Except.andAlso, Lynx.Except.orElse, show 0 ≤ e + x by omega]
        · have small : e + x ≤ 6178 := by omega
          have r1 := round_eval s n e x m hm hs small
          have r2 := round_eval 1 n e x (swap m s) (swap_seven m hm s hs) (Or.inl rfl) small
          rw [roundedCoef_magnitude m hm s hs] at r2
          have law := placed_rounded s n e x m hm hs
          obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le (roundedCoef_nonneg m s n e x)
          rw [hr] at r1 r2 law
          refine ⟨r, -x, r1, r2, ?_⟩
          have hne : n ≠ 0 := by omega
          simp only [dec] at law ⊢
          simp [«placed?/4», Term.getMapKeys, hne, law, Lynx.Except.orElse]
      have last := last_given_eval f g h
      have most := given_maximum_eval lo hi f g h
      rw [hx] at last most
      simp only [opt] at last most
      have math := math_round_eval 1 n e x (.atom (swap m s))
      rw [r2] at math
      refine ⟨r, e', ?_, ?_, ?_⟩
      · simp only [first, boolAtom, ↓reduceIte] at spec
        simp only [significantT] at *
        simp [«significant_value/3», dec, Term.getMapKeys] at spec r1 ⊢
        simp [spec, last, r1]
      · simp only [first, boolAtom, ↓reduceIte] at code
        simp only [significantT] at *
        simp [Rounding.«round_to_significant/3», code, most, math]
      · simp only [first, boolAtom, ↓reduceIte] at spec
        simp only [significantT] at *
        simp [«significant_rounded?/4», hnew', spec, last, law]
    have second : coarser g h hi M = false := by simpa using first
    rw [second] at code spec
    simp only [boolAtom, Bool.false_eq_true, ↓reduceIte] at code spec
    obtain ⟨r, e', r1, r2, r3⟩ := significant_signed s n e hi w m hm hs (by omega) hw
    have law := significant_holds s n e hi m (by omega) hm hs
    simp only [«significant_chooses_neighbour:ensures/5», hnew', r1, bind, Except.bind] at law
    refine ⟨r, e', ?_, ?_, ?_⟩
    · simp only [significantT] at *
      simp [«significant_value/3», dec, Term.getMapKeys] at spec r1 ⊢
      simp [spec, r1]
    · simp only [significantT] at *
      simp [Rounding.«round_to_significant/3», code, r2]
    · simp only [significantT] at *
      simp [«significant_rounded?/4», hnew', spec, law]

/-- The law of a `Decimal`. -/
theorem number_written_holds (s : Int) (c : Nat) (e k : Int) (D : Term) (N w imin imax : Int)
    (U P I : Term) (z p : Int) (m : String) (strip : Bool) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k)
    (hI : Increment U P I z p) (hD : Shape D N) (hw : «coefficient_digits/1» (.integer (c * k)) = .ok (.integer w))
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    «number_written:ensures/11» (.integer s) (.integer c) (.integer e) (.integer k) D U P
      (.atom m) (boolAtom strip) (.integer imin) (.integer imax) = .ok (.atom "true") := by
  obtain ⟨n, hn⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ c * k from Int.mul_nonneg (by omega) (by omega))
  have hnew := new3_eval s c e hs (by omega)
  have hnew' := new3_eval s n e hs (by omega)
  have hscaled := scaled_decimal s c e k hk
  have hneg := below_zero s
  have hswap := swapped_eval m hm s hs
  have hmr : Rounding.«magnitude_rounding/2» (.tuple #[D, I, .atom m]) (dec s c e) =
      .ok (.tuple #[D, stepT z.natAbs p, .atom (swap m s)]) := by
    simp [Rounding.«magnitude_rounding/2», Rounding.«negative?/1», dec, Term.getMapKeys, hneg, hswap, hI.exact]
  have hexact : Rounding.«exact/1» (dec s c e) = .ok (dec s c e) := by
    simp [Rounding.«exact/1», dec, pure, Except.pure]
  rw [hn] at hw hscaled
  obtain ⟨r, e', v1, v2, v3⟩ := significant_stage s n e D N w m hm hs hD hw
  obtain ⟨V', T, w1, w2, w3⟩ := written_from_value D N (dec 1 r e') s r e' z.natAbs imin imax p m strip hm hs (by omega)
    hD (Or.inl rfl) hmin hmax hle
  have code : Rounding.«written/5» (dec s c e) (.integer k) (.tuple #[D, I, .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) = .ok T := by
    simp only [Rounding.«written/5», Rounding.«rounded/2», hexact, hmr, hscaled, v2, w1, w2, bind, Except.bind]
  have spec : «decimal_written?/5» T (.tuple #[.integer s, .integer n, .integer e])
      (.tuple #[D, .tuple #[.integer z.natAbs, .integer p], .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) = .ok (.atom "true") := by
    simp [«decimal_written?/5», hnew', v1, v3, w3, Lynx.Except.andAlso]
  have hmul : Erlang.erlang.«*/2» (.integer c) (.integer k) = .ok (.integer n) := by
    simp [Erlang.erlang.«*/2», hn]
  have habsu : Erlang.erlang.«abs/1» U = .ok (.integer z.natAbs) := by rw [hI.units]; simp [Erlang.erlang.«abs/1»]
  simp only [«number_written:ensures/11», hnew, hI.given, hI.place, code, hmul, habsu, spec, bind,
    Except.bind]

/-- The sign of an integer. -/
def signOf (z : Int) : Int := if z < 0 then -1 else 1

theorem signOf_cases (z : Int) : signOf z = 1 ∨ signOf z = -1 := by
  unfold signOf; split <;> simp

theorem signOf_abs (z : Int) : signOf z * (z.natAbs : Int) = z := by
  unfold signOf; split <;> omega

/-- `Math.round/3` on an integer, above the units. -/
theorem math_round_integer (z p : Int) (m : String) (hm : Seven m) (hp : p < 0) :
    Elixir.Localize.Utils.Math.«round/3» (.integer z) (.integer p) (.atom m) =
      .ok (.integer (signOf z * roundedCoef m (signOf z) z.natAbs 0 p * 10 ^ (-p).toNat)) := by
  have hge : ¬ (compare p 0).isGE = true := by rw [isGE_decide]; simp; omega
  have hr : Elixir.Localize.Utils.Decimal.«round/3» (dec0 (signOf z) z.natAbs 0) (.integer p) (.atom m) =
      .ok (dec (signOf z) (roundedCoef m (signOf z) z.natAbs 0 p) (-p)) := by
    rw [round_frac (signOf z) z.natAbs 0 p m _ (Or.inr rfl) hm (signOf_cases z) (by omega)]
    unfold roundedCoef
    rw [ite_eq_right (by omega : ¬ 0 ≤ 0 + p)]
  have hw := whole_eval (signOf z) (roundedCoef m (signOf z) z.natAbs 0 p) (-p).toNat
  rw [show (((-p).toNat : Nat) : Int) = -p by omega] at hw
  have hn := new1_eval z
  rw [show (if z < 0 then (-1 : Int) else 1) = signOf z from rfl] at hn
  rw [Elixir.Localize.Utils.Math.«round/3».eq_def]
  simp [Term.getMapKeys, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, hge, hn, hr, hw]

/-- The significant step on an integer and on its magnitude. -/
theorem integer_signed (z n w : Int) (m : String) (hm : Seven m) (hn : 1 ≤ n)
    (hw : «coefficient_digits/1» (.integer z.natAbs) = .ok (.integer w)) :
    ∃ r : Nat, Elixir.Localize.Utils.Math.«round_significant/3» (.integer z) (.integer n) (.atom m) =
        .ok (.integer (signOf z * r)) ∧
      Elixir.Localize.Utils.Math.«round_significant/3» (.integer z.natAbs) (.integer n)
        (.atom (swap m (signOf z))) = .ok (.integer r) := by
  by_cases hz : z = 0
  · subst hz
    have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
    have h : ∀ m', Elixir.Localize.Utils.Math.«round_significant/3» (.integer 0) (.integer n) (.atom m') =
        .ok (.integer 0) := by
      intro m'
      rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
      simp [Term.getMapKeys, Erlang.erlang.«=</2», Erlang.erlang.«==/2», Erlang.erlang.«is_number/1»,
        Lynx.Except.andAlso, Term.compare, hle]
    exact ⟨0, by simpa using h m, by simpa using h _⟩
  · have hna : (((z.natAbs : Int)).natAbs : Int) = z.natAbs := by simp
    have s1 := significant_integer_step z n m hz hn w hw
    have s2 := significant_integer_step z.natAbs n (swap m (signOf z)) (by omega) hn w (by rw [hna]; exact hw)
    have so : signOf (z.natAbs : Int) = 1 := by unfold signOf; rw [ite_eq_right (by omega)]
    by_cases whole : 0 ≤ n - w
    · have hge : (compare (n - w) 0).isGE = true := by rw [isGE_decide]; simp; omega
      have keep : ∀ (y : Int) m', Elixir.Localize.Utils.Math.«round/3» (.integer y) (.integer (n - w)) (.atom m') =
          .ok (.integer y) := by
        intro y m'
        rw [Elixir.Localize.Utils.Math.«round/3».eq_def]
        simp [Term.getMapKeys, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, hge]
      refine ⟨z.natAbs, ?_, by rw [s2, keep]⟩
      rw [s1, keep]
      rw [signOf_abs]
    · have r1 := math_round_integer z (n - w) m hm (by omega)
      have r2 := math_round_integer z.natAbs (n - w) _ (swap_seven m hm _ (signOf_cases z)) (by omega)
      rw [so, roundedCoef_magnitude m hm _ (signOf_cases z)] at r2
      simp only [Int.natAbs_natCast, Int.one_mul] at r2
      have big : (0 : Int) < 10 ^ (-(n - w)).toNat := Int.pow_pos (by decide)
      obtain ⟨r, hr⟩ := Int.eq_ofNat_of_zero_le
        (Int.mul_nonneg (roundedCoef_nonneg m (signOf z) z.natAbs 0 (n - w)) (Int.le_of_lt big))
      refine ⟨r, ?_, ?_⟩
      · rw [s1, r1, Int.mul_assoc, hr]
      · rw [s2, r2, hr]

/-- An integer has no digits after its units to round. -/
theorem integer_places_kept (y places : Int) (mode : Term) (h : 0 ≤ places) :
    Elixir.Localize.Utils.Math.«round/3» (.integer y) (.integer places) mode = .ok (.integer y) := by
  have hge : (compare places 0).isGE = true := by rw [isGE_decide]; simpa using h
  rw [Elixir.Localize.Utils.Math.«round/3».eq_def]
  simp [Term.getMapKeys, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Lynx.Except.andAlso, hge]

/-- As many significant digits as an integer has keep all of it. -/
theorem integer_significant_kept (y n w : Int) (m : String) (hn : 1 ≤ n)
    (hw : «coefficient_digits/1» (.integer y.natAbs) = .ok (.integer w)) (h : w ≤ n) :
    Elixir.Localize.Utils.Math.«round_significant/3» (.integer y) (.integer n) (.atom m) = .ok (.integer y) := by
  by_cases hy : y = 0
  · subst hy
    have hle : ¬ (compare n 0).isLE = true := by rw [isLE_decide]; simp; omega
    rw [Elixir.Localize.Utils.Math.«round_significant/3».eq_def]
    simp [Term.getMapKeys, Erlang.erlang.«=</2», Erlang.erlang.«==/2», Erlang.erlang.«is_number/1»,
      Lynx.Except.andAlso, Term.compare, hle]
  · rw [significant_integer_step y n m hy hn w hw, integer_places_kept y (n - w) _ (by omega)]

/-- The law of an integer. -/
theorem integer_written_holds (z k : Int) (D : Term) (N w imin imax : Int)
    (U P I : Term) (y p : Int) (m : String) (strip : Bool) (hm : Seven m) (hk : 1 ≤ k)
    (hI : Increment U P I y p) (hD : Shape D N)
    (hw : «coefficient_digits/1» (.integer ((z.natAbs : Int) * k)) = .ok (.integer w))
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    «integer_written:ensures/9» (.integer z) (.integer k) D U P
      (.atom m) (boolAtom strip) (.integer imin) (.integer imax) = .ok (.atom "true") := by
  have hs := signOf_cases z
  have hna : ((z * k).natAbs : Int) = (z.natAbs : Int) * k := by
    rw [Int.natAbs_mul]; push_cast; congr 1; omega
  have same : signOf (z * k) = signOf z := by
    unfold signOf
    by_cases neg : z < 0
    · have : z * k < 0 := Int.mul_neg_of_neg_of_pos neg (by omega)
      simp [neg, this]
    · have : ¬ z * k < 0 := by have := Int.mul_nonneg (show 0 ≤ z by omega) (show 0 ≤ k by omega); omega
      simp [neg, this]
  have hneg := below_zero z
  have hsw : decide (z < 0) = decide (signOf z < 0) := by
    unfold signOf; by_cases neg : z < 0 <;> simp [neg]
  have hswap := swapped_eval m hm _ hs
  rw [← hsw] at hswap
  have hmr : Rounding.«magnitude_rounding/2» (.tuple #[D, I, .atom m]) (.integer z) =
      .ok (.tuple #[D, stepT y.natAbs p, .atom (swap m (signOf z))]) := by
    simp [Rounding.«magnitude_rounding/2», Rounding.«negative?/1», Term.getMapKeys, hneg, hswap, hI.exact]
  have hexact : Rounding.«exact/1» (.integer z) = .ok (.integer z) := by
    simp [Rounding.«exact/1», pure, Except.pure]
  have hscaled : Rounding.«scaled_magnitude/2» (.integer z) (.integer k) = .ok (.integer (z * k).natAbs) := by
    rw [hna]; simp [Rounding.«scaled_magnitude/2», Erlang.erlang.«abs/1», Erlang.erlang.«*/2»]
  rw [← hna] at hw
  have hsign : «sign_of/1» (.integer (z * k)) = .ok (.integer (signOf z)) := by
    rw [← same]; unfold signOf
    by_cases neg : z * k < 0 <;>
      simp [«sign_of/1», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, neg, pure, Except.pure]
  have value : ∃ r : Nat,
      «significant_value/3» (.integer (z * k)) D (.atom m) = .ok (.integer (signOf z * r)) ∧
      Rounding.«round_to_significant/3» (.integer (z * k).natAbs) D (.atom (swap m (signOf z))) = .ok (.integer r) ∧
      «integer_significant_rounded?/4» (.integer (signOf z * r)) (.integer (z * k)) D (.atom m) =
        .ok (.atom "true") := by
    rcases hD with ⟨lo, hi, g, rfl, h0, h1, rfl⟩ | ⟨lo, hi, f, g, h, rfl, h1, h2, hf, hg, hh, ho, rfl⟩
    · refine ⟨(z * k).natAbs, ?_, by simp [Rounding.«round_to_significant/3», fractionT, pure, Except.pure],
        by simp [«integer_significant_rounded?/4», fractionT, pure, Except.pure]⟩
      rw [← same, signOf_abs]
      simp [«significant_value/3», fractionT, pure, Except.pure]
    · obtain ⟨r, r1, r2⟩ := integer_signed (z * k) hi w m hm (by omega) hw
      rw [same] at r1 r2
      have law := integer_significant_holds (z * k) hi m (by omega) hm
      simp only [«integer_significant_chooses_neighbour:ensures/3», r1, bind, Except.bind] at law
      refine ⟨r, by simp [«significant_value/3», significantT, Term.getMapKeys, r1], ?_,
        by simp [«integer_significant_rounded?/4», significantT, law]⟩
      obtain ⟨M, -, -, -, m4⟩ := first_eval 1 (z * k).natAbs 0
      have code := coarser_eval f g h hi M _ (m4 rfl)
      by_cases first : coarser g h hi M = true
      · obtain ⟨x, hx, less⟩ : ∃ x, g.or h = some x ∧ x < hi - (M + 1) := by
          unfold coarser at first
          split at first
          · simp at first
          · rename_i x hx; exact ⟨x, hx, by simpa using first⟩
        have x0 : 0 ≤ x := by
          cases g <;> cases h <;> simp at hx <;> subst hx <;> first | exact hg _ rfl | exact hh _ rfl
        have most := given_maximum_eval lo hi f g h
        rw [hx] at most
        simp only [opt] at most
        have width : M = w - 1 := by
          have := m4 rfl
          rw [Rounding.«magnitude/1».eq_def] at this
          simp [Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«abs/1», Term.true] at this
          simp [hw, Erlang.erlang.«-/2»] at this
          omega
        have keep := integer_places_kept (z * k).natAbs x (.atom (swap m (signOf z))) x0
        have whole := integer_significant_kept (z * k).natAbs hi w (swap m (signOf z)) (by omega) (by simpa using hw)
          (by omega)
        have same : ((z * k).natAbs : Int) = r := by
          rw [whole] at r2; simpa using r2
        simp only [first, boolAtom, ↓reduceIte] at code
        simp only [significantT] at *
        simp only [Rounding.«round_to_significant/3», code, most, bind, Except.bind]
        rw [← same]
        simpa [most] using keep
      have second : coarser g h hi M = false := by simpa using first
      rw [second] at code
      simp only [boolAtom, Bool.false_eq_true, ↓reduceIte] at code
      simp only [significantT] at *
      simp [Rounding.«round_to_significant/3», code, r2]
  obtain ⟨r, v1, v2, v3⟩ := value
  obtain ⟨V', T, w1, w2, w3⟩ := written_from_value D N (.integer r) (signOf z) r 0 y.natAbs imin imax p m strip hm hs
    (by omega) hD (Or.inr ⟨rfl, rfl⟩) hmin hmax hle
  have code : Rounding.«written/5» (.integer z) (.integer k) (.tuple #[D, I, .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) = .ok T := by
    simp only [Rounding.«written/5», Rounding.«rounded/2», hexact, hmr, hscaled, v2, w1, w2, bind, Except.bind]
  have habs : ((signOf z * (r : Int)).natAbs : Int) = r := by
    rcases hs with h | h <;> rw [h] <;> omega
  have hnew := new3_eval (signOf z) r 0 hs (by omega)
  have spec : «integer_written?/5» T (.integer (z * k))
      (.tuple #[D, .tuple #[.integer y.natAbs, .integer p], .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) = .ok (.atom "true") := by
    have ha : Erlang.erlang.«abs/1» (.integer (signOf z * r)) = .ok (.integer r) := by
      simp only [Erlang.erlang.«abs/1», habs]
    simp [«integer_written?/5», v1, v3, hsign, ha, hnew, w3, Lynx.Except.andAlso]
  have hmul : Erlang.erlang.«*/2» (.integer z) (.integer k) = .ok (.integer (z * k)) := by
    simp [Erlang.erlang.«*/2»]
  have habsu : Erlang.erlang.«abs/1» U = .ok (.integer y.natAbs) := by rw [hI.units]; simp [Erlang.erlang.«abs/1»]
  simp only [«integer_written:ensures/9», hI.given, hI.place, code, hmul, habsu, spec, bind, Except.bind]

/-- What the preconditions say of the digits, the increment and the integer digits. -/
theorem given_of (t : Term) (h : «places_given?/1» t = .ok Term.true) :
    ∃ o : Option Int, t = opt o ∧ ∀ x, o = some x → 0 ≤ x := by
  have hc : «count?/1» t = .ok Term.true := by
    cases t <;> simp_all [«places_given?/1», «count?/1», Erlang.erlang.«is_integer/1», Lynx.Except.orElse,
      Lynx.Except.andAlso, Erlang.erlang.«==/2», Term.true, Term.false, Term.compare]
  obtain ⟨o, rfl⟩ := count_of t hc
  refine ⟨o, rfl, ?_⟩
  intro x hx; subst hx
  simp [«places_given?/1», opt, Erlang.erlang.«is_integer/1», Lynx.Except.orElse, Lynx.Except.andAlso,
    Erlang.erlang.«==/2», Erlang.erlang.«>=/2», isGE_decide, Term.compare, Term.true] at h
  exact h

theorem given_digits_of (a b c : Term) (h : «given_digits?/3» a b c = .ok (.atom "true")) :
    ∃ f g h : Option Int, a = opt f ∧ b = opt g ∧ c = opt h ∧ (∀ x, f = some x → 0 ≤ x) ∧
      (∀ x, g = some x → 0 ≤ x) ∧ (∀ x, h = some x → 0 ≤ x) ∧ ∀ x y, f.or h = some x → g.or h = some y → x ≤ y := by
  simp only [«given_digits?/3», Lynx.Except.andAlso_eq_true] at h
  obtain ⟨⟨⟨g1, g2⟩, g3⟩, g4⟩ := h
  obtain ⟨f, rfl, hf⟩ := given_of _ g1
  obtain ⟨g, rfl, hg⟩ := given_of _ g2
  obtain ⟨b, rfl, hb⟩ := given_of _ g3
  simp only [given_eval, bind, Except.bind] at g4
  refine ⟨f, g, b, rfl, rfl, rfl, hf, hg, hb, ?_⟩
  intro x y hx hy
  rw [hx, hy] at g4
  simpa [«ordered?/2», opt, Lynx.Except.orElse, Erlang.erlang.«==/2», Erlang.erlang.«=</2», Term.compare,
    isLE_decide, Term.true] using g4

theorem mantissa_digits_of (D : Term) (h : «rounding_digits?/1» D = .ok Term.true) :
    ∃ N fraction lo hi f g h, MantissaDigits D N fraction lo hi f g h := by
  unfold «rounding_digits?/1» at h
  split at h
  · rename_i lo hi a b c
    simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨⟨i1, i2⟩, h0⟩, h1⟩, h2⟩ := h
    obtain ⟨lo, rfl⟩ := integer_of _ i1
    obtain ⟨hi, rfl⟩ := integer_of _ i2
    simp [Erlang.erlang.«=</2», isLE_decide] at h0 h1
    obtain ⟨f, g, b, rfl, rfl, rfl, hf, hg, hb, ho⟩ := given_digits_of _ _ _ h2
    exact ⟨hi, true, lo, hi, f, g, b, ⟨rfl, Or.inl ⟨lo, hi, _, rfl, h0, h1, rfl⟩, h0, h1, hf, hg, hb, ho⟩⟩
  · rename_i lo hi a b c
    simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨⟨i1, i2⟩, h1⟩, h2⟩, h4⟩ := h
    obtain ⟨lo, rfl⟩ := integer_of _ i1
    obtain ⟨hi, rfl⟩ := integer_of _ i2
    simp [Erlang.erlang.«=</2», isLE_decide] at h1 h2
    obtain ⟨f, g, b, rfl, rfl, rfl, hf, hg, hb, ho⟩ := given_digits_of _ _ _ h4
    exact ⟨max hi (mostGiven f g b), false, lo, hi, f, g, b,
      ⟨rfl, Or.inr ⟨lo, hi, f, g, b, rfl, h1, h2, hf, hg, hb, ho, rfl⟩, h1, h2, hf, hg, hb, ho⟩⟩
  · simp [Term.true, pure, Except.pure] at h

theorem digits_of (D : Term) (h : «rounding_digits?/1» D = .ok Term.true) :
    ∃ N, Shape D N := by
  obtain ⟨N, _, _, _, _, _, _, shaped⟩ := mantissa_digits_of D h
  exact ⟨N, shaped.shape⟩

theorem step_of (U P : Term) (h : «step?/2» U P = .ok Term.true) : ∃ I z p, Increment U P I z p := by
  simp only [«step?/2», Term.true, Lynx.Except.andAlso_eq_true] at h
  obtain ⟨i1, h1⟩ := h
  obtain ⟨z, rfl⟩ := integer_of _ i1
  cases P with
  | integer p => obtain ⟨I, h⟩ := increment_decimal z p; exact ⟨I, z, p, h⟩
  | atom a =>
    by_cases n : a = "nil"
    · subst n; exact ⟨_, z, 0, increment_integer z⟩
    · by_cases f : a = "float"
      · subst f
        have zero : z = 0 := by
          simpa [Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
            Term.compare, Term.true, Term.false] using h1
        subst zero; exact ⟨_, 0, 0, increment_float⟩
      · simp [Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», n, f,
          Term.true, Term.false] at h1
  | _ => simp [Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
      Term.true, Term.false] at h1

theorem integer_bounds_of (a b : Term) (h : «integer_bounds?/2» a b = .ok Term.true) :
    ∃ x y : Int, a = .integer x ∧ b = .integer y ∧ 0 ≤ x ∧ 0 ≤ y ∧ (y = 0 ∨ x ≤ y) := by
  simp only [«integer_bounds?/2», Term.true, Lynx.Except.andAlso_eq_true] at h
  obtain ⟨⟨⟨⟨i1, h0⟩, i2⟩, h1⟩, h2⟩ := h
  obtain ⟨x, rfl⟩ := integer_of _ i1
  obtain ⟨y, rfl⟩ := integer_of _ i2
  simp [Erlang.erlang.«>=/2», isGE_decide] at h0 h1
  refine ⟨x, y, rfl, rfl, h0, h1, ?_⟩
  by_cases zero : y = 0
  · exact Or.inl zero
  · right; simpa [Lynx.Except.orElse, Erlang.erlang.«==/2», Erlang.erlang.«=</2», isLE_decide, zero] using h2

theorem width_eval (n : Int) (h : 0 ≤ n) : ∃ w : Int, 1 ≤ w ∧ «coefficient_digits/1» (.integer n) = .ok (.integer w) := by
  obtain ⟨c, rfl⟩ := Int.eq_ofNat_of_zero_le h
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · exact ⟨1, by omega, coefficient_digits_zero⟩
  · obtain ⟨m, hm, -, -⟩ := coefficient_digits_eval c hc
    exact ⟨1 + m, by omega, hm⟩

/-- The law of the sign. -/
theorem sign_shown_holds (d : Term) (n z : Bool)
    (h : Term.isMember d [.atom "nil", .atom "auto", .atom "always", .atom "never", .atom "except_zero",
      .atom "negative"] = .atom "true") :
    «sign_shown:ensures/3» d (boolAtom n) (boolAtom z) = .ok (.atom "true") := by
  have cases : d = .atom "nil" ∨ d = .atom "auto" ∨ d = .atom "always" ∨ d = .atom "never" ∨
      d = .atom "except_zero" ∨ d = .atom "negative" := by
    cases d with
    | atom a =>
      simp [Term.isMember] at h
      by_cases h1 : a = "nil" <;> by_cases h2 : a = "auto" <;> by_cases h3 : a = "always" <;>
        by_cases h4 : a = "never" <;> by_cases h5 : a = "except_zero" <;> simp_all
    | _ => simp [Term.isMember] at h
  rcases cases with rfl | rfl | rfl | rfl | rfl | rfl <;> cases n <;> cases z <;> rfl

end Elixir.Localize.Utils.DecimalLawsTest
