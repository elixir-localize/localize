module

public import PriorityLemmas
public import DecimalFractionLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `options_resolved/17` and `priority_resolved/19`: the two
stages that resolve the options, composed. `resolve_eval` says what
`parameters/4` finds in the options once the currency's digits fill the
fraction bounds, and `parameters_eval` that its result is the digits, the
increment and the mode. `digits_caller`, `digits_pattern` and
`digits_fraction` are the digits with no priority. Under one,
`digits_priority` gives what `priority_digits/6` chooses, and
`priority_digits_filled` lets `priority_holds` speak for it, since filling
the bounds with the currency's digits is defaulting to them.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Number.Format

/-- The caller's fraction digits as the code holds them. -/
def givenT (f g h : Option Int) : Term := .tuple #[opt f, opt g, opt h]

/-- A currency's terms, or `nil`. -/
def termsT : Option (Int × Int) → Term
  | none => .atom "nil"
  | some (d, u) => .tuple #[.integer d, .integer u]

def flagT (b : Bool) : Term := .atom (if b then "true" else "false")

/-- The currency's digits, where they are the format's default digits. -/
def defaultDigits (t : Option (Int × Int)) (b : Bool) : Option Int :=
  if b then t.map Prod.fst else none

/-- The fraction digits once the currency's fill them. -/
def filled : Option Int → Option Int → Option Int → Option Int → Option Int × Option Int × Option Int
  | f, g, h, none => (f, g, h)
  | none, none, none, some d => (none, none, some d)
  | none, some m, none, some d => (some (min d m), some m, none)
  | some m, none, none, some d => (some m, some (max d m), none)
  | f, g, h, some _ => (f, g, h)

theorem default_digits_eval (t : Option (Int × Int)) (b : Bool) :
    «default_digits/2» (termsT t) (flagT b) = .ok (opt (defaultDigits t b)) := by
  rcases t with _ | ⟨d, u⟩ <;> cases b <;>
    simp [«default_digits/2», termsT, flagT, defaultDigits, opt, pure, Except.pure]

theorem currency_fraction_eval (f g h c : Option Int) :
    Rounding.«currency_fraction/2» (givenT f g h) (opt c) =
      .ok (givenT (filled f g h c).1 (filled f g h c).2.1 (filled f g h c).2.2) := by
  cases c with
  | none => simp [Rounding.«currency_fraction/2», givenT, opt, filled, pure, Except.pure]
  | some d =>
    cases f <;> cases g <;> cases h <;>
      simp [Rounding.«currency_fraction/2», givenT, opt, filled, pure, Except.pure, bind, Except.bind,
        Erlang.erlang.«min/2», Erlang.erlang.«max/2», Int.min_def, Int.max_def, isLE_decide, isGE_decide] <;>
      (split <;> first | rfl | (simp; omega) | omega)

/-- The options `parameters/4` reads: the caller's, with the filled fraction digits. -/
structure Holds (e : List (Term × Term)) (a b f g h : Option Int) (nearest mode priority : Term) : Prop where
  min_sd : Term.mapLookup e (.atom "min_significant_digits") = some (opt a)
  max_sd : Term.mapLookup e (.atom "max_significant_digits") = some (opt b)
  nearest : Term.mapLookup e (.atom "round_nearest") = some nearest
  mode : Term.mapLookup e (.atom "rounding_mode") = some mode
  priority : Term.mapLookup e (.atom "rounding_priority") = some priority
  min_fd : Term.mapLookup e (.atom "min_fractional_digits") = some (opt f)
  max_fd : Term.mapLookup e (.atom "max_fractional_digits") = some (opt g)
  both : Term.mapLookup e (.atom "fractional_digits") = some (opt h)

theorem resolve_eval (a b f g h : Option Int) (t : Option (Int × Int)) (c : Bool)
    (nearest mode priority pattern number : Term) :
    ∃ o e, «rounding_options/4» (.tuple #[opt a, opt b]) nearest mode priority = .ok (.map o) ∧
      Term.mapLookup o (.atom "min_significant_digits") = some (opt a) ∧
      Term.mapLookup o (.atom "max_significant_digits") = some (opt b) ∧
      Term.mapLookup o (.atom "round_nearest") = some nearest ∧
      Term.mapLookup o (.atom "rounding_mode") = some mode ∧
      Term.mapLookup o (.atom "rounding_priority") = some priority ∧
      Holds e a b (filled f g h (defaultDigits t c)).1 (filled f g h (defaultDigits t c)).2.1
        (filled f g h (defaultDigits t c)).2.2 nearest mode priority ∧
      «resolve/5» (.map o) (givenT f g h) pattern (.tuple #[termsT t, flagT c]) number =
        Rounding.«parameters/4» (.map e) pattern (termsT t) number := by
  let o : List (Term × Term) := [(.atom "min_significant_digits", opt a),
    (.atom "max_significant_digits", opt b), (.atom "round_nearest", nearest),
    (.atom "rounding_mode", mode), (.atom "rounding_priority", priority)]
  refine ⟨o, Term.mapPut (.atom "fractional_digits") (opt (filled f g h (defaultDigits t c)).2.2)
      (Term.mapPut (.atom "max_fractional_digits") (opt (filled f g h (defaultDigits t c)).2.1)
        (Term.mapPut (.atom "min_fractional_digits") (opt (filled f g h (defaultDigits t c)).1) o)),
    rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  case refine_7 =>
    simp only [«resolve/5», default_digits_eval, currency_fraction_eval, bind, Except.bind]
    rfl
  case refine_6 =>
    constructor <;> simp only [Term.mapLookup_mapPut] <;> simp [o, Term.mapLookup]
  all_goals simp [o, Term.mapLookup]

/-- `parameters/4` is its three parts. -/
theorem parameters_eval {e : List (Term × Term)} {a b f g h : Option Int} {nearest mode priority : Term}
    (H : Holds e a b f g h nearest mode priority) (s d p t n : Term) :
    Rounding.«parameters/4» (.map e) (.tuple #[s, d, p]) t n = (do
      let x ← Rounding.«digits/4» (.map e) s d n
      let y ← Rounding.«increment/3» nearest t p
      let z ← Rounding.«mode/1» mode
      pure (.tuple #[x, y, z])) := by
  simp [Rounding.«parameters/4», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, H.nearest, H.mode,
    pure, Except.pure, bind, Except.bind]

theorem mode_default_eval (m : Term) : ∃ r, Rounding.«mode/1» m = .ok r ∧ «mode_or_default/1» m = .ok r := by
  by_cases hn : m = .atom "nil"
  · subst hn; exact ⟨_, rfl, rfl⟩
  · refine ⟨m, ?_, ?_⟩
    · unfold Rounding.«mode/1»; split <;> simp_all [pure, Except.pure]
    · unfold «mode_or_default/1»; split <;> simp_all [pure, Except.pure]

/-- The increment is the caller's, or else the currency's, or else the pattern's. -/
theorem options_increment_eval (nearest p : Term) (t : Option (Int × Int)) (ht : ∀ d u, t = some (d, u) → 1 ≤ u) :
    ∃ r, Rounding.«increment/3» nearest (termsT t) p = .ok r ∧ «increment_of/3» nearest (termsT t) p = .ok r := by
  by_cases hn : nearest = .atom "nil"
  · subst hn
    rcases t with _ | ⟨d, u⟩
    · exact ⟨_, rfl, rfl⟩
    · by_cases one : u = 1
      · subst one; exact ⟨_, rfl, rfl⟩
      · have hu := ht d u rfl
        have := new3_eval 1 u (-d) (.inl rfl) (by omega)
        refine ⟨dec 1 u (-d), ?_, ?_⟩ <;>
          simp [Rounding.«increment/3», «increment_of/3», termsT, one, Erlang.erlang.«-/1», this, bind, Except.bind]
  · refine ⟨nearest, ?_, ?_⟩
    · unfold Rounding.«increment/3»; split <;> simp_all [pure, Except.pure]
    · unfold «increment_of/3»; split <;> simp_all [pure, Except.pure]

/-- ECMA-402's fraction bounds for the ones given and a pair of defaults. -/
def bounds (f g h : Option Int) (dl dh : Int) : Int × Int :=
  match f.or h, g.or h with
  | none, none => (dl, dh)
  | none, some m => (min dl m, m)
  | some m, none => (m, max dh m)
  | some l, some m => (l, m)

theorem fraction_pair_eval (f g h : Option Int) (dl dh : Int) :
    Rounding.«fraction_pair/2» (givenT f g h) (.tuple #[.integer dl, .integer dh]) =
      .ok (.tuple #[.integer (bounds f g h dl dh).1, .integer (bounds f g h dl dh).2]) := by
  cases f <;> cases g <;> cases h <;>
    simp [Rounding.«fraction_pair/2», givenT, opt, bounds, pure, Except.pure, bind, Except.bind,
      Term.isMember, Lynx.Except.guard, Term.true, Term.false,
      Erlang.erlang.«min/2», Erlang.erlang.«max/2», Int.min_def, Int.max_def, isLE_decide, isGE_decide] <;>
    (split <;> first | rfl | (simp; omega) | omega)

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

/-- Filling the bounds with the currency's digits is defaulting to them. -/
theorem filled_bounds (f g h : Option Int) (d dl dh : Int) :
    bounds (filled f g h (some d)).1 (filled f g h (some d)).2.1 (filled f g h (some d)).2.2 dl dh =
      bounds f g h d d := by
  cases f <;> cases g <;> cases h <;> simp [filled, bounds]

/-- With the currency's digits filled in, the maximum given is the maximum. -/
theorem filled_maximum (f g h : Option Int) (d : Int) :
    (filled f g h (some d)).2.1.or (filled f g h (some d)).2.2 = some (bounds f g h d d).2 := by
  cases f <;> cases g <;> cases h <;> simp [filled, bounds]

theorem given_eval (g h : Option Int) : «given/2» (opt g) (opt h) = .ok (opt (g.or h)) := by
  cases g <;> cases h <;> simp [«given/2», opt, pure, Except.pure]

section Digits

variable {e : List (Term × Term)} {a b f g h : Option Int} {nearest mode priority : Term}

/-- The caller's significant digits are the only ones that apply. -/
theorem digits_caller (H : Holds e a b f g h nearest mode priority)
    (hp : priority = .atom "nil" ∨ priority = .atom "auto") (hab : a ≠ none ∨ b ≠ none) (p q : Int) (d n : Term) :
    Rounding.«digits/4» (.map e) (.tuple #[.integer p, .integer q]) d n = .ok (.tuple #[.atom "significant",
      .tuple #[.integer (a.getD 1), .integer (b.getD 21)],
      .tuple #[.atom "nil", .atom "nil", .atom "nil"]]) := by
  have h1 := H.min_sd; have h2 := H.max_sd; have h3 := H.priority
  rcases hp with rfl | rfl <;> cases a <;> cases b <;> simp at hab <;>
    by_cases p0 : p = 0 <;> by_cases q0 : q = 0 <;> simp only [opt] at h1 h2 <;>
    simp [p0, q0, Rounding.«digits/4», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h1, h2, h3, opt,
      Term.isMember, Lynx.Except.guard, Term.true, Term.false, pure, Except.pure, bind, Except.bind]

/-- With none, a pattern's significant digits round and the fraction digits apply to the result. -/
theorem digits_pattern (H : Holds e none none f g h nearest mode priority)
    (hp : priority = .atom "nil" ∨ priority = .atom "auto") (p q : Int) (hq : q ≠ 0) (d n : Term) :
    Rounding.«digits/4» (.map e) (.tuple #[.integer p, .integer q]) d n = .ok (.tuple #[.atom "significant",
      .tuple #[.integer p, .integer q], givenT f g h]) := by
  have h1 := H.min_sd; have h2 := H.max_sd; have h3 := H.priority
  have h4 := H.min_fd; have h5 := H.max_fd; have h6 := H.both
  simp only [opt] at h1 h2
  rcases hp with rfl | rfl <;>
    simp [Rounding.«digits/4», Rounding.«given_fraction/1», Term.getMapKeys_map, List.mapM_cons,
      List.mapM_nil, h1, h2, h3, h4, h5, h6, hq, givenT, Term.isMember, Lynx.Except.guard,
      Term.true, Term.false, pure, Except.pure, bind, Except.bind]

/-- With neither, the fraction digits apply. -/
theorem digits_fraction (H : Holds e none none f g h nearest mode priority)
    (hp : priority = .atom "nil" ∨ priority = .atom "auto") (dl dh : Int) (n : Term) :
    Rounding.«digits/4» (.map e) (.tuple #[.integer 0, .integer 0]) (.tuple #[.integer dl, .integer dh]) n =
      .ok (.tuple #[.atom "fraction",
        .tuple #[.integer (bounds f g h dl dh).1, .integer (bounds f g h dl dh).2], givenT f g h]) := by
  have h1 := H.min_sd; have h2 := H.max_sd; have h3 := H.priority
  have h4 := H.min_fd; have h5 := H.max_fd; have h6 := H.both
  have pair := fraction_pair_eval f g h dl dh
  simp only [opt] at h1 h2
  simp only [givenT] at pair ⊢
  rcases hp with rfl | rfl <;>
    simp [Rounding.«digits/4», Rounding.«given_fraction/1», Term.getMapKeys_map, List.mapM_cons,
      List.mapM_nil, h1, h2, h3, h4, h5, h6, pair, Term.isMember, Lynx.Except.guard,
      Term.true, Term.false, pure, Except.pure, bind, Except.bind]

end Digits

theorem opt_none : opt none = .atom "nil" := rfl

theorem opt_some (k : Int) : opt (some k) = .integer k := rfl

theorem equal_self (x : Term) : Erlang.erlang.«==/2» x x = .ok (.atom "true") := by
  simp [Erlang.erlang.«==/2», Term.true]

/-- `resolved?/5` once the mode and the increment are the specified ones. -/
theorem resolved_eval {o : List (Term × Term)} {a b : Option Int} {nearest mode y z p : Term}
    {t : Option (Int × Int)} {c : Bool}
    (o1 : Term.mapLookup o (.atom "min_significant_digits") = some (opt a))
    (o2 : Term.mapLookup o (.atom "max_significant_digits") = some (opt b))
    (o3 : Term.mapLookup o (.atom "round_nearest") = some nearest)
    (o4 : Term.mapLookup o (.atom "rounding_mode") = some mode)
    (hy : «increment_of/3» nearest (termsT t) p = .ok y) (hz : «mode_or_default/1» mode = .ok z)
    (x frac s d : Term) :
    «resolved?/5» (.tuple #[x, y, z]) (.map o) frac (.tuple #[s, d, p]) (.tuple #[termsT t, flagT c]) =
      «digits_resolved?/6» x (.tuple #[opt a, opt b]) s frac d (opt (defaultDigits t c)) := by
  simp [«resolved?/5», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, o1, o2, o3, o4, hy, hz,
    default_digits_eval, equal_self, Lynx.Except.andAlso, pure, Except.pure, bind, Except.bind]

/-- The two stages composed resolve what `resolved?/5` specifies, with no rounding priority. -/
theorem options_hold (a b f g h : Option Int) (t : Option (Int × Int)) (c : Bool)
    (nearest mode priority du uu : Term) (p q dl dh : Int) (pi number : Term)
    (hu : «terms/2» du uu = .ok (termsT t)) (ht : ∀ d u, t = some (d, u) → 1 ≤ u)
    (hp : priority = .atom "nil" ∨ priority = .atom "auto") (h0 : 0 ≤ p) (hpq : p ≤ q)
    (hc : q = 0 ∨ c = false) :
    «options_resolved:ensures/17» (opt a) (opt b) (opt f) (opt g) (opt h) nearest mode priority du uu
      (flagT c) (.integer p) (.integer q) (.integer dl) (.integer dh) pi number = .ok (.atom "true") := by
  obtain ⟨o, e, ho, o1, o2, o3, o4, o5, H, hr⟩ := resolve_eval a b f g h t c nearest mode priority
    (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], pi]) number
  obtain ⟨y, y1, y2⟩ := options_increment_eval nearest pi t ht
  obtain ⟨z, z1, z2⟩ := mode_default_eval mode
  rw [parameters_eval H, y1, z1] at hr
  have step : ∀ x, Rounding.«digits/4» (.map e) (.tuple #[.integer p, .integer q])
      (.tuple #[.integer dl, .integer dh]) number = .ok x →
      «digits_resolved?/6» x (.tuple #[opt a, opt b]) (.tuple #[.integer p, .integer q]) (givenT f g h)
        (.tuple #[.integer dl, .integer dh]) (opt (defaultDigits t c)) = .ok (.atom "true") →
      «options_resolved:ensures/17» (opt a) (opt b) (opt f) (opt g) (opt h) nearest mode priority du uu
        (flagT c) (.integer p) (.integer q) (.integer dl) (.integer dh) pi number = .ok (.atom "true") := by
    intro x hx good
    rw [hx] at hr
    simp only [bind, Except.bind, pure, Except.pure] at hr
    simp only [givenT] at hr good
    simp only [«options_resolved:ensures/17», ho, hu, hr, bind, Except.bind]
    rw [resolved_eval o1 o2 o3 o4 y2 z2]
    exact good
  by_cases hab : a = none ∧ b = none
  · obtain ⟨rfl, rfl⟩ := hab
    by_cases q0 : q = 0
    · subst q0
      have p0 : p = 0 := by omega
      subst p0
      refine step _ (digits_fraction H hp dl dh number) ?_
      cases hd : defaultDigits t c with
      | none =>
        have fb := fraction_bounds_eval f g h dl dh
        have gv := given_eval g h
        simp only [givenT] at fb ⊢
        simp [«digits_resolved?/6», filled, fb, gv, «fraction_digits?/4», equal_self, opt_none, opt_some,
          Lynx.Except.andAlso, bind, Except.bind]
      | some d =>
        have fb := fraction_bounds_eval f g h d d
        have gv := given_eval (filled f g h (some d)).2.1 (filled f g h (some d)).2.2
        have eb := filled_bounds f g h d dl dh
        rw [filled_maximum] at gv
        simp only [givenT] at fb ⊢
        simp only [eb]
        simp [«digits_resolved?/6», fb, gv, «fraction_digits?/4», equal_self, opt_none, opt_some,
          Lynx.Except.andAlso, bind, Except.bind]
    · have cf : c = false := by simpa [q0] using hc
      subst cf
      refine step _ (digits_pattern H hp p q q0 _ number) ?_
      simp [«digits_resolved?/6», defaultDigits, filled, opt_none, opt_some, q0, equal_self]
  · refine step _ (digits_caller H hp (Classical.not_and_iff_not_or_not.mp hab) p q _ number) ?_
    cases a <;> cases b <;> simp at hab <;>
      simp [«digits_resolved?/6», «minimum_significant/1», «maximum_significant/1», opt_none, opt_some, equal_self,
        pure, Except.pure, bind, Except.bind]

/-- The significant digits given: the caller's, or else the pattern's, or else none. -/
def givenSignificant (a b : Option Int) (p q : Int) : Option Int × Option Int :=
  if a = none ∧ b = none then (if p = 0 ∧ q = 0 then (none, none) else (some p, some q)) else (a, b)

theorem significant_given_eval (a b : Option Int) (p q : Int) :
    «significant_given/2» (.tuple #[opt a, opt b]) (.tuple #[.integer p, .integer q]) =
      .ok (.tuple #[opt (givenSignificant a b p q).1, opt (givenSignificant a b p q).2]) := by
  cases a <;> cases b <;> by_cases p0 : p = 0 <;> by_cases q0 : q = 0 <;>
    simp [«significant_given/2», givenSignificant, opt_none, opt_some, p0, q0, pure, Except.pure]

/-- `priority_digits/6` reads the fraction digits given only through their bounds. -/
theorem priority_digits_filled (P s n m : Term) (f g h c : Option Int) (dl dh : Int) :
    Rounding.«priority_digits/6» P s (givenT (filled f g h c).1 (filled f g h c).2.1 (filled f g h c).2.2)
        (.tuple #[.integer dl, .integer dh]) n m =
      Rounding.«priority_digits/6» P s (givenT f g h)
        (.tuple #[.integer (c.getD dl), .integer (c.getD dh)]) n m := by
  cases c with
  | none => simp [filled]
  | some d =>
    unfold Rounding.«priority_digits/6»
    simp only [fraction_pair_eval, filled_bounds, Option.getD_some]

/-- A priority chooses one pair of bounds. -/
theorem priority_digits_shape (P s f d n m r : Term) (h : Rounding.«priority_digits/6» P s f d n m = .ok r) :
    ∃ x y, r = .tuple #[.atom "significant", x, y] ∨ r = .tuple #[.atom "fraction", x, y] := by
  unfold Rounding.«priority_digits/6» at h
  simp only [bind, Except.bind, pure, Except.pure, Lynx.Except.guard, tryCatch, tryCatchThe,
    MonadExceptOf.tryCatch, Except.tryCatch, Except.tryWith] at h
  repeat' split at h
  all_goals first
    | cases h; done
    | (cases h; exact ⟨_, _, .inl rfl⟩)
    | (cases h; exact ⟨_, _, .inr rfl⟩)
    | (split at h <;> cases h
       · exact ⟨_, _, .inr rfl⟩
       · exact ⟨_, _, .inl rfl⟩)

/-- Under a priority the digits are the pair `priority_digits/6` chooses, and nothing else applies. -/
theorem digits_priority {e : List (Term × Term)} {a b f g h : Option Int} {nearest mode z : Term} {P : String}
    (H : Holds e a b f g h nearest mode (.atom P)) (hP : P = "more_precision" ∨ P = "less_precision")
    (hz : Rounding.«mode/1» mode = .ok z) (p q : Int) (d n r : Term)
    (hr : Rounding.«priority_digits/6» (.atom P) (.tuple #[opt (givenSignificant a b p q).1,
      opt (givenSignificant a b p q).2]) (givenT f g h) d n z = .ok r) :
    ∃ x, Rounding.«digits/4» (.map e) (.tuple #[.integer p, .integer q]) d n = .ok x ∧
      «chosen_bounds/1» x = .ok r ∧
      (∀ y z, r = .tuple #[.atom "significant", y, z] →
        x = .tuple #[.atom "significant", .tuple #[y, z], .tuple #[opt none, opt none, opt none]]) ∧
      (∀ y z, r = .tuple #[.atom "fraction", y, z] →
        x = .tuple #[.atom "fraction", .tuple #[y, z], .tuple #[y, z, .atom "nil"]]) := by
  have h1 := H.min_sd; have h2 := H.max_sd; have h3 := H.priority; have h7 := H.mode
  have h4 := H.min_fd; have h5 := H.max_fd; have h6 := H.both
  have gf : Rounding.«given_fraction/1» (.map e) = .ok (givenT f g h) := by
    simp [Rounding.«given_fraction/1», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h4, h5, h6,
      givenT, pure, Except.pure, bind, Except.bind]
  have gs : Rounding.«given_significant/2» (.map e) (.tuple #[.integer p, .integer q]) =
      .ok (.tuple #[opt (givenSignificant a b p q).1, opt (givenSignificant a b p q).2]) := by
    cases a <;> cases b <;> by_cases p0 : p = 0 <;> by_cases q0 : q = 0 <;>
      simp only [opt_none, opt_some] at h1 h2 <;>
      simp [Rounding.«given_significant/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h1, h2,
        givenSignificant, opt_none, opt_some, p0, q0, pure, Except.pure, bind, Except.bind]
  have mem : Term.isMember (.atom P) [.atom "more_precision", .atom "less_precision"] = .atom "true" := by
    rcases hP with rfl | rfl <;> simp [Term.isMember]
  obtain ⟨x, y, rfl | rfl⟩ := priority_digits_shape _ _ _ _ _ _ _ hr
  · refine ⟨.tuple #[.atom "significant", .tuple #[x, y], .tuple #[.atom "nil", .atom "nil", .atom "nil"]], ?_, ?_,
      by intro y z h; cases h; rfl, by intro y z h; simp at h⟩
    · unfold Rounding.«digits/4»
      simp [Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h3, h7, gf, gs, hz, hr, mem,
        Lynx.Except.guard, pure, Except.pure, bind, Except.bind]
    · simp [«chosen_bounds/1», pure, Except.pure]
  · refine ⟨.tuple #[.atom "fraction", .tuple #[x, y], .tuple #[x, y, .atom "nil"]], ?_, ?_,
      by intro y z h; simp at h, by intro y z h; cases h; rfl⟩
    · unfold Rounding.«digits/4»
      simp [Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h3, h7, gf, gs, hz, hr, mem,
        Lynx.Except.guard, pure, Except.pure, bind, Except.bind]
    · simp [«chosen_bounds/1», Erlang.erlang.«=:=/2», Erlang.erlang.«and/2», Lynx.Except.guard, Term.true,
        pure, Except.pure, bind, Except.bind]

/-- `priority_resolved?/6` once the mode and the increment are the specified ones. -/
theorem priority_resolved_eval {o : List (Term × Term)} {a b f g h : Option Int} {nearest mode y z i : Term}
    {P : String} {t : Option (Int × Int)} {k : Bool} {p q dl dh : Int}
    (o1 : Term.mapLookup o (.atom "min_significant_digits") = some (opt a))
    (o2 : Term.mapLookup o (.atom "max_significant_digits") = some (opt b))
    (o3 : Term.mapLookup o (.atom "round_nearest") = some nearest)
    (o4 : Term.mapLookup o (.atom "rounding_mode") = some mode)
    (o5 : Term.mapLookup o (.atom "rounding_priority") = some (.atom P))
    (hy : «increment_of/3» nearest (termsT t) i = .ok y) (hz : «mode_or_default/1» mode = .ok z)
    (x r rd : Term) (hx : «chosen_bounds/1» x = .ok r) :
    «priority_resolved?/6» (.tuple #[x, y, z]) rd (.map o) (givenT f g h)
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], i])
        (.tuple #[termsT t, flagT k]) =
      «priority_chosen?/6» r rd (.atom P)
        (.tuple #[opt (givenSignificant a b p q).1, opt (givenSignificant a b p q).2]) (givenT f g h)
        (.tuple #[.integer ((defaultDigits t k).getD dl), .integer ((defaultDigits t k).getD dh)]) := by
  have sg := significant_given_eval a b p q
  cases hd : defaultDigits t k <;>
    simp [«priority_resolved?/6», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, o1, o2, o3, o4, o5, hy, hz,
      hx, sg, hd, default_digits_eval, «priority_defaults/2», opt_none, opt_some, equal_self,
      Lynx.Except.andAlso, pure, Except.pure, bind, Except.bind]

theorem given_eq (f g h : Option Int) : Term.tuple #[opt f, opt g, opt h] = givenT f g h := by
  unfold givenT
  exact Eq.refl _

/-- What `priority_chooses_bounds/12` says, one step at a time. -/
theorem chosen_parts (S C X P a b f g h dl dh m n : Term) (hn : Elixir.Decimal.«new/3» S C X = .ok n)
    (h' : «priority_chooses_bounds:ensures/12» S C X P a b f g h dl dh m = .ok (.atom "true")) :
    ∃ r w v, Rounding.«priority_digits/6» P (.tuple #[a, b]) (.tuple #[f, g, h]) (.tuple #[dl, dh]) n m = .ok r ∧
      «maximum_significant/1» (.tuple #[a, b]) = .ok w ∧
      Elixir.Localize.Utils.Math.«round_significant/3» n w m = .ok v ∧
      «priority_chosen?/6» r v P (.tuple #[a, b]) (.tuple #[f, g, h]) (.tuple #[dl, dh]) = .ok (.atom "true") := by
  unfold «priority_chooses_bounds:ensures/12» at h'
  simp only [hn, bind, Except.bind] at h'
  cases hr : Rounding.«priority_digits/6» P (.tuple #[a, b]) (.tuple #[f, g, h]) (.tuple #[dl, dh]) n m with
  | error => simp [hr] at h'
  | ok r =>
    cases hw : «maximum_significant/1» (.tuple #[a, b]) with
    | error => simp [hr, hw] at h'
    | ok w =>
      cases hv : Elixir.Localize.Utils.Math.«round_significant/3» n w m with
      | error => simp [hr, hw, hv] at h'
      | ok v =>
        simp only [hr, hw, hv] at h'
        exact ⟨r, w, v, rfl, rfl, hv, h'⟩

/-- `priority_resolved/19` from its steps. -/
theorem resolved_parts (S C X a b f g h nearest mode P D U k p q dl dh i n o t r x w z v : Term)
    (hn : Elixir.Decimal.«new/3» S C X = .ok n)
    (ho : «rounding_options/4» (.tuple #[a, b]) nearest mode P = .ok o) (ht : «terms/2» D U = .ok t)
    (hr : «resolve/5» o (.tuple #[f, g, h]) (.tuple #[.tuple #[p, q], .tuple #[dl, dh], i]) (.tuple #[t, k]) n = .ok r)
    (hx : «significant_given/2» (.tuple #[a, b]) (.tuple #[p, q]) = .ok x) (hw : «maximum_significant/1» x = .ok w)
    (hz : «mode_or_default/1» mode = .ok z) (hv : Elixir.Localize.Utils.Math.«round_significant/3» n w z = .ok v) :
    «priority_resolved:ensures/19» S C X a b f g h nearest mode P D U k p q dl dh i =
      «priority_resolved?/6» r v o (.tuple #[f, g, h]) (.tuple #[.tuple #[p, q], .tuple #[dl, dh], i])
        (.tuple #[t, k]) := by
  unfold «priority_resolved:ensures/19»
  rw [ho, ht, hn]
  simp only [bind, Except.bind]
  rw [hr, hx]
  simp only
  rw [hw, hz]
  simp only
  rw [hv]

/-- The two stages composed resolve what `priority_resolved?/6` specifies, under a rounding priority. -/
theorem priority_resolved_holds (s : Int) (c : Nat) (x : Int) (a b f g h : Option Int) (t : Option (Int × Int))
    (k : Bool) (nearest mode du uu : Term) (P m : String) (p q dl dh : Int) (i : Term)
    (hs : s = 1 ∨ s = -1) (hu : «terms/2» du uu = .ok (termsT t))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (hP : P = "more_precision" ∨ P = "less_precision")
    (hz : Rounding.«mode/1» mode = .ok (.atom m))
    (hm : m = "down" ∨ m = "up" ∨ m = "ceiling" ∨ m = "floor" ∨ m = "half_up" ∨
      m = "half_down" ∨ m = "half_even")
    (hb : ∀ n, b = some n → 1 ≤ n ∧ n ≤ 21) (hq : (p = 0 ∧ q = 0) ∨ (1 ≤ q ∧ q ≤ 21))
    (hd : 0 ≤ dl ∧ dl ≤ dh) :
    «priority_resolved:ensures/19» (.integer s) (.integer c) (.integer x) (opt a) (opt b) (opt f) (opt g) (opt h)
      nearest mode (.atom P) du uu (flagT k) (.integer p) (.integer q) (.integer dl) (.integer dh) i =
        .ok (.atom "true") := by
  obtain ⟨o, e, ho, o1, o2, o3, o4, o5, H, hr⟩ := resolve_eval a b f g h t k nearest mode (.atom P)
    (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], i]) (dec s c x)
  obtain ⟨y, y1, y2⟩ := options_increment_eval nearest i t (fun d u e => (ht d u e).2)
  obtain ⟨z, z1, z2⟩ := mode_default_eval mode
  obtain rfl : z = .atom m := by rw [hz] at z1; cases z1; rfl
  have hb' : ∀ n, (givenSignificant a b p q).2 = some n → 1 ≤ n ∧ n ≤ 21 := by
    intro n hn
    unfold givenSignificant at hn
    split at hn
    · split at hn
      · cases hn
      · cases hn; omega
    · exact hb n hn
  have hd' : 0 ≤ (defaultDigits t k).getD dl ∧ (defaultDigits t k).getD dl ≤ (defaultDigits t k).getD dh := by
    rcases t with _ | ⟨d, u⟩ <;> cases k <;> simp [defaultDigits] <;> first | omega | exact (ht d u rfl).1
  have chosen := priority_holds s c x P hP (givenSignificant a b p q).1 (givenSignificant a b p q).2 f g h
    ((defaultDigits t k).getD dl) ((defaultDigits t k).getD dh) m hm hs hb' hd'
  have hnew := new3_eval s c x hs (by omega)
  have filled_eq := priority_digits_filled (.atom P)
    (.tuple #[opt (givenSignificant a b p q).1, opt (givenSignificant a b p q).2]) (dec s c x) (.atom m) f g h
    (defaultDigits t k) dl dh
  obtain ⟨r, w, v, hpd, hms, hrd, good⟩ := chosen_parts _ _ _ _ _ _ _ _ _ _ _ _ _ hnew chosen
  rw [given_eq] at hpd good
  rw [← filled_eq] at hpd
  obtain ⟨x', hx, cx, _, _⟩ := digits_priority H hP hz p q _ _ r hpd
  rw [parameters_eval H, y1, z1, hx] at hr
  simp only [bind, Except.bind, pure, Except.pure] at hr
  rw [← given_eq] at hr
  rw [resolved_parts _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ hnew ho hu hr
    (significant_given_eval a b p q) hms z2 hrd, given_eq]
  exact (priority_resolved_eval o1 o2 o3 o4 o5 y2 z2 x' r v cx).trans good

/-- A bound the law's `count?/1` accepts is `nil` or an integer. -/
theorem count_of (t : Term) (h : «count?/1» t = .ok Term.true) : ∃ o : Option Int, t = opt o := by
  cases t with
  | atom a =>
    by_cases hn : a = "nil"
    · subst hn; exact ⟨none, rfl⟩
    · simp [«count?/1», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
        Lynx.Except.orElse, Term.true, Term.false, hn] at h
  | integer k => exact ⟨some k, rfl⟩
  | _ => simp [«count?/1», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
      Lynx.Except.orElse, Term.true, Term.false] at h

theorem integer_of (t : Term) (h : Erlang.erlang.«is_integer/1» t = .ok Term.true) : ∃ k, t = .integer k := by
  cases t <;> simp [Erlang.erlang.«is_integer/1», Term.true, Term.false] at h ⊢

theorem flag_of (t : Term) (h : Erlang.erlang.«is_boolean/1» t = .ok Term.true) : ∃ b, t = flagT b := by
  obtain ⟨b, rfl⟩ := boolean_of t h
  exact ⟨b, by cases b <;> rfl⟩

/-- Terms the law's `terms?/2` accepts are none, or digits and an increment of at least one. -/
theorem terms_of (d u : Term) (h : «terms?/2» d u = .ok Term.true) :
    ∃ t, «terms/2» d u = .ok (termsT t) ∧ ∀ x y, t = some (x, y) → 0 ≤ x ∧ 1 ≤ y := by
  by_cases hn : u = .atom "nil"
  · subst hn; exact ⟨none, rfl, by simp⟩
  · have ne : Erlang.erlang.«==/2» u (.atom "nil") = .ok Term.false := by
      cases u <;> simp_all [Erlang.erlang.«==/2»]
    have h' : Lynx.Except.andAlso (Lynx.Except.andAlso (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» u)
        (Erlang.erlang.«>=/2» u (.integer 1))) (Erlang.erlang.«is_integer/1» d))
        (Erlang.erlang.«>=/2» d (.integer 0)) = .ok (.atom "true") := by
      simpa only [«terms?/2», ne, Lynx.Except.orElse, Term.false, Term.true, bind, Except.bind] using h
    simp only [Lynx.Except.andAlso_eq_true] at h'
    obtain ⟨⟨⟨hu, u1⟩, hd⟩, d0⟩ := h'
    obtain ⟨k, rfl⟩ := integer_of u hu
    obtain ⟨n, rfl⟩ := integer_of d hd
    simp [Erlang.erlang.«>=/2», isGE_decide] at u1 d0
    refine ⟨some (n, k), by simp [«terms/2», termsT, pure, Except.pure], ?_⟩
    intro x y e
    cases e
    exact ⟨d0, u1⟩

/-- Every mode the law accepts, or none, is one of the seven once defaulted. -/
theorem mode_or_nil (t : Term)
    (h : Lynx.Except.orElse (Erlang.erlang.«==/2» t (.atom "nil")) («mode?/1» t) = .ok Term.true) :
    ∃ m, Rounding.«mode/1» t = .ok (.atom m) ∧ (m = "down" ∨ m = "up" ∨ m = "ceiling" ∨ m = "floor" ∨
      m = "half_up" ∨ m = "half_down" ∨ m = "half_even") := by
  by_cases hn : t = .atom "nil"
  · subst hn; exact ⟨"half_even", rfl, by simp⟩
  · have ne : Erlang.erlang.«==/2» t (.atom "nil") = .ok Term.false := by
      cases t <;> simp_all [Erlang.erlang.«==/2»]
    rw [ne] at h
    obtain ⟨m, rfl, named⟩ := mode_of t (by simpa [Lynx.Except.orElse, Term.false, bind, Except.bind] using h)
    refine ⟨m, ?_, named⟩
    rcases named with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl

/-- The pattern's significant digits: none, or at least one of each. -/
theorem pattern_of (p q : Term) (h : «pattern_significant?/2» p q = .ok Term.true) :
    ∃ x y : Int, p = .integer x ∧ q = .integer y ∧ ((x = 0 ∧ y = 0) ∨ (1 ≤ y ∧ y ≤ 21)) := by
  unfold «pattern_significant?/2» at h
  split at h
  · exact ⟨0, 0, rfl, rfl, .inl ⟨rfl, rfl⟩⟩
  · simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨⟨⟨hp, _⟩, _⟩, hq⟩, q1⟩, q2⟩ := h
    obtain ⟨x, rfl⟩ := integer_of _ hp
    obtain ⟨y, rfl⟩ := integer_of _ hq
    simp [Erlang.erlang.«=</2», isLE_decide] at q1 q2
    exact ⟨x, y, rfl, rfl, .inr ⟨q1, q2⟩⟩

end Elixir.Localize.Utils.DecimalLawsTest
