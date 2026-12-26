module

public import JoinLemmas
public import CurrencyTermsLemmas
public import PrioritisedLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
The law `plain_digits/5`: for a pattern with no exponent,
`Rounding.digit_tuple/3` writes what `written/5` writes with the rounding the
options, the pattern and the currency resolve to. `fields_of`,
`plain_given_of` and `currency_given_of` read what the law's preconditions
hold; `option_step` and `pattern_step` read the increments as `step/2`
builds them; `digits_congr` and `parameters_congr` show that the rounding
depends on the options only through the fields `Holds` names, so the code's
options and the specification's resolved map round alike; `plain_holds` is
the law.

The law `scientific_digits/5`: for a pattern with an exponent,
`Rounding.digit_tuple/3` writes what `written_scientific/6` writes with the
pattern's mantissa layout (`layout_eval`) and the rounding the options, the
pattern and the currency resolve to, or the one a rounding priority chooses
with its exponent (`prioritised_result`, `prio_congr`); `sci_holds` is the
law.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Number.Format

theorem step_eq : Rounding.«exact_step/1» = «step_given/1» := by
  funext x; rfl

theorem terms_eq : Rounding.«currency_terms/2» = «currency_terms_given/2» := by
  funext x y; rfl

/-- A pattern's increment is one `step/2` builds. -/
theorem pattern_step (v : Term) (h : «pattern_increment?/1» v = .ok Term.true) :
    ∃ I pu pp, «step_given/1» v = .ok I ∧ «step?/2» pu pp = .ok (.atom "true") ∧ «step/2» pu pp = .ok I := by
  unfold «pattern_increment?/1» at h
  split at h
  · exact ⟨.integer 0, .integer 0, .atom "nil", rfl, rfl, rfl⟩
  · dsimp only at h
    split at h
    rename_i c e hm
    obtain ⟨entries, rfl, -, found⟩ := Term.getMapKeys_eq_cons hm
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨f1, f2, f3, f4⟩ := found
    simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨i1, h1⟩, i2⟩ := h
    obtain ⟨c, rfl⟩ := integer_of _ i1
    obtain ⟨e, rfl⟩ := integer_of _ i2
    simp [Erlang.erlang.«>/2», gt_decide] at h1
    obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ c by omega)
    have hnew := new3_eval 1 n e (Or.inl rfl) (by omega)
    have nz : (n : Int) ≠ 0 := by omega
    have hlt : ¬ (n : Int) < 0 := by omega
    refine ⟨dec 1 n e, .integer n, .integer e, ?_, rfl, ?_⟩
    · simp [«step_given/1», Term.getMapKeys_map, f1, f2, f3, f4, nz, hnew]
      split <;> simp_all
    · simp [«step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, hlt, hnew, Term.true, Term.false]
    · simp [Term.true, pure, Except.pure] at h

/-- A caller's increment, as `nearest/2` builds it. -/
theorem option_step (v : Term) (h : «increment_given?/1» v = .ok Term.true) :
    ∃ N nu np, «step_given/1» v = .ok N ∧ «nearest/2» nu np = .ok N ∧
      (nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) := by
  unfold «increment_given?/1» at h
  dsimp only at h
  split at h
  · exact ⟨.atom "nil", .atom "nil", .atom "nil", rfl, rfl, Or.inl rfl⟩
  · rename_i i
    exact ⟨.integer i, .integer i, .atom "nil", rfl, rfl, Or.inr rfl⟩
  · split at h
    · rename_i a0 a1 a2 a3 hm
      obtain ⟨entries, rfl, -, found⟩ := Term.getMapKeys_eq_cons hm
      simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
        forall_eq_or_imp, forall_eq] at found
      obtain ⟨f1, f2, f3, f4⟩ := found
      split at h
      · subst_vars
        refine ⟨.integer 0, .integer 0, .atom "nil", ?_, rfl, Or.inr rfl⟩
        simp [«step_given/1», Term.getMapKeys_map, f1, f2]
      · subst_vars
        rename_i c e _
        simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
        obtain ⟨⟨⟨⟨i1, h1⟩, i2⟩, -⟩, -⟩ := h
        obtain ⟨c, rfl⟩ := integer_of _ i1
        obtain ⟨e, rfl⟩ := integer_of _ i2
        simp [Erlang.erlang.«>/2», gt_decide] at h1
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ c by omega)
        have hnew := new3_eval 1 n e (Or.inl rfl) (by omega)
        have nz : (n : Int) ≠ 0 := by omega
        have hlt : ¬ (n : Int) < 0 := by omega
        refine ⟨dec 1 n e, .integer n, .integer e, ?_, ?_, Or.inr rfl⟩
        · simp [«step_given/1», Term.getMapKeys_map, f1, f2, f3, f4, nz, hnew]
          split <;> simp_all
        · simp [«nearest/2», «step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, hlt, hnew, Term.true,
            Term.false]
      · simp [Term.true, pure, Except.pure] at h
    · simp [Term.true, pure, Except.pure] at h

theorem digits_congr {e1 e2 : List (Term × Term)} {a b f g h : Option Int} {N mode priority : Term}
    (H1 : Holds e1 a b f g h N mode priority) (H2 : Holds e2 a b f g h N mode priority) (p q : Int) (d n : Term) :
    Rounding.«digits/4» (.map e1) (.tuple #[.integer p, .integer q]) d n =
      Rounding.«digits/4» (.map e2) (.tuple #[.integer p, .integer q]) d n := by
  by_cases z : p = 0 ∧ q = 0
  · obtain ⟨rfl, rfl⟩ := z
    simp only [Rounding.«digits/4», Rounding.«given_fraction/1», Rounding.«given_significant/2»,
      Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, H1.min_sd, H1.max_sd, H1.nearest, H1.mode,
      H1.priority, H1.min_fd, H1.max_fd, H1.both, H2.min_sd, H2.max_sd, H2.nearest, H2.mode,
      H2.priority, H2.min_fd, H2.max_fd, H2.both, Option.pure_def, Option.bind_eq_bind, Option.bind_some,
      Option.getD_some, pure, bind]
  · have z' : ¬ (p = 0 ∧ q = 0) := z
    simp only [Rounding.«digits/4», Rounding.«given_fraction/1», Rounding.«given_significant/2»,
      Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, H1.min_sd, H1.max_sd, H1.nearest, H1.mode,
      H1.priority, H1.min_fd, H1.max_fd, H1.both, H2.min_sd, H2.max_sd, H2.nearest, H2.mode,
      H2.priority, H2.min_fd, H2.max_fd, H2.both, Option.pure_def, Option.bind_eq_bind, Option.bind_some,
      Option.getD_some, pure, bind]
    split <;> split <;> simp_all


theorem parameters_congr {e1 e2 : List (Term × Term)} {a b f g h : Option Int} {N mode priority : Term}
    (H1 : Holds e1 a b f g h N mode priority) (H2 : Holds e2 a b f g h N mode priority) (p q : Int)
    (d i t n : Term) :
    Rounding.«parameters/4» (.map e1) (.tuple #[.tuple #[.integer p, .integer q], d, i]) t n =
      Rounding.«parameters/4» (.map e2) (.tuple #[.tuple #[.integer p, .integer q], d, i]) t n := by
  rw [parameters_eval H1, parameters_eval H2, digits_congr H1 H2]

/-- What options `rounding_fields?/1` accepts hold. -/
structure Fields (E : List (Term × Term)) (a b f g h mi ma : Option Int) (v : Term) (m : String)
    (priority trailing : Term) : Prop where
  min_sd : Term.mapLookup E (.atom "min_significant_digits") = some (opt a)
  max_sd : Term.mapLookup E (.atom "max_significant_digits") = some (opt b)
  nearest : Term.mapLookup E (.atom "round_nearest") = some v
  mode : Term.mapLookup E (.atom "rounding_mode") = some (.atom m)
  prio : Term.mapLookup E (.atom "rounding_priority") = some priority
  min_fd : Term.mapLookup E (.atom "min_fractional_digits") = some (opt f)
  max_fd : Term.mapLookup E (.atom "max_fractional_digits") = some (opt g)
  both : Term.mapLookup E (.atom "fractional_digits") = some (opt h)
  min_int : Term.mapLookup E (.atom "minimum_integer_digits") = some (opt mi)
  max_int : Term.mapLookup E (.atom "maximum_integer_digits") = some (opt ma)
  trailing : Term.mapLookup E (.atom "trailing_zero_display") = some trailing
  seven : Seven m
  ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21
  hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21
  hab : ∀ x y, a = some x → b = some y → x ≤ y
  hf : ∀ x, f = some x → 0 ≤ x
  hg : ∀ x, g = some x → 0 ≤ x
  hh : ∀ x, h = some x → 0 ≤ x
  order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
    ∀ x y, f.or h = some x → g.or h = some y → x ≤ y
  given : «increment_given?/1» v = .ok Term.true
  hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
    (priority = .atom "more_precision" ∨ priority = .atom "less_precision")
  hmi : ∀ x, mi = some x → 1 ≤ x
  hma : ∀ x, ma = some x → 0 ≤ x

theorem fields_of (o : Term) (h : «rounding_fields?/1» o = .ok Term.true) :
    ∃ E a b f g h mi ma v m priority trailing, o = .map E ∧ Fields E a b f g h mi ma v m priority trailing := by
  unfold «rounding_fields?/1» at h
  dsimp only at h
  split at h
  · rename_i k12 k11 k10 k9 k8 k7 k6 k5 k4 k3 k2 k1 hm
    obtain ⟨E, rfl, -, found⟩ := Term.getMapKeys_eq_cons hm
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12⟩ := found
    obtain ⟨h, -⟩ := andAlso_true h
    obtain ⟨h, -⟩ := andAlso_true h
    obtain ⟨h, places⟩ := andAlso_true h
    obtain ⟨h, least_integer⟩ := andAlso_true h
    obtain ⟨h, prioritised⟩ := andAlso_true h
    obtain ⟨h, given⟩ := andAlso_true h
    obtain ⟨h, order⟩ := andAlso_true h
    obtain ⟨h, both⟩ := andAlso_true h
    obtain ⟨h, most_fraction⟩ := andAlso_true h
    obtain ⟨h, least_fraction⟩ := andAlso_true h
    obtain ⟨h, sig_order⟩ := andAlso_true h
    obtain ⟨h, most_sig⟩ := andAlso_true h
    obtain ⟨moded, least_sig⟩ := andAlso_true h
    obtain ⟨m, rfl, seven⟩ := mode_of _ moded
    obtain ⟨a, rfl, ha⟩ := bound_opt _ 1 21 least_sig
    obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_sig
    obtain ⟨f, rfl, hf⟩ := bound_opt _ 0 6176 least_fraction
    obtain ⟨g, rfl, hg⟩ := bound_opt _ 0 6176 most_fraction
    obtain ⟨hh', rfl, hh⟩ := bound_opt _ 0 6176 both
    obtain ⟨mi, rfl, hmi⟩ := bound_opt _ 1 21 least_integer
    obtain ⟨ma, rfl, hma⟩ := given_of _ places
    exact ⟨E, a, b, f, g, hh', mi, ma, _, m, _, _, rfl,
      ⟨f6, f3, f8, f9, f10, f5, f2, f1, f7, f4, f12, seven, ha, hb, ordered_of a b sig_order,
        fun x hx => (hf x hx).1, fun x hx => (hg x hx).1, fun x hx => (hh x hx).1,
        fraction_order_of a b f g hh' _ order, given, priority_cases _ prioritised,
        fun x hx => (hmi x hx).1, hma⟩⟩
  · simp [Term.true, pure, Except.pure] at h

theorem holds_put {E : List (Term × Term)} {a b f g h mi ma : Option Int} {v : Term} {m : String}
    {priority trailing : Term} (F : Fields E a b f g h mi ma v m priority trailing) (N : Term) :
    Holds (Term.mapPut (.atom "round_nearest") N E) a b f g h N (.atom m) priority := by
  constructor <;> simp [Term.mapLookup_mapPut, Term.compareExact_eq_atom, F.min_sd, F.max_sd, F.mode, F.prio,
    F.min_fd, F.max_fd, F.both]

theorem pattern_fraction_eval {M Fd : List (Term × Term)} {dl dh : Int}
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer 0))
    (ff : Term.mapLookup M (.atom "fractional_digits") = some (.map Fd))
    (fmin : Term.mapLookup Fd (.atom "min") = some (.integer dl))
    (fmax : Term.mapLookup Fd (.atom "max") = some (.integer dh)) :
    Rounding.«pattern_fraction/1» (.map M) = .ok (.tuple #[.integer dl, .integer dh]) := by
  unfold Rounding.«pattern_fraction/1»
  dsimp only
  cases hs : Term.mapLookup M (.atom "scientific_rounding") with
  | none => simp [Term.getMapKeys_map, fe, ff, fmin, fmax, hs, pure, Except.pure]
  | some r =>
    simp only [Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fe, ff, fmin, fmax, hs, Option.pure_def,
      Option.bind_eq_bind, Option.bind_some, Option.getD_some, pure, bind]
    split
    · rename_i heq
      simp only [List.cons.injEq] at heq
      obtain ⟨rfl, rfl, -, -⟩ := heq
      simp [Lynx.Except.guard, Erlang.erlang.«>/2», gt_decide, Except.pure, Term.compare]
      split <;> rfl
    · rfl

/-- What the code resolves for a pattern with no exponent. -/
theorem plain_resolved_eval {M S Fd E : List (Term × Term)} {p q dl dh k : Int} {vm I v N cur cd T n : Term}
    (fs : Term.mapLookup M (.atom "significant_digits") = some (.map S))
    (smin : Term.mapLookup S (.atom "min") = some (.integer p))
    (smax : Term.mapLookup S (.atom "max") = some (.integer q))
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer 0))
    (ff : Term.mapLookup M (.atom "fractional_digits") = some (.map Fd))
    (fmin : Term.mapLookup Fd (.atom "min") = some (.integer dl))
    (fmax : Term.mapLookup Fd (.atom "max") = some (.integer dh))
    (fr : Term.mapLookup M (.atom "round_nearest") = some vm)
    (fk : Term.mapLookup M (.atom "multiplier") = some (.integer k))
    (hI : «step_given/1» vm = .ok I)
    (oc : Term.mapLookup E (.atom "currency") = some cur)
    (od : Term.mapLookup E (.atom "currency_digits") = some cd)
    (on : Term.mapLookup E (.atom "round_nearest") = some v)
    (hN : «step_given/1» v = .ok N) (hT : «currency_terms_given/2» cur cd = .ok T) :
    Rounding.«resolved/3» (.map M) n (.map E) = (do
      let x ← Rounding.«multiply/2» n (.integer k)
      let r ← Rounding.«parameters/4» (.map (Term.mapPut (.atom "round_nearest") N E))
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) T x
      pure (.tuple #[r, .atom "nil"])) := by
  have hpf := pattern_fraction_eval fe ff fmin fmax
  have upd : Erlang.maps.«update/3» (.atom "round_nearest") N (.map E) =
      .ok (.map (Term.mapPut (.atom "round_nearest") N E)) :=
    Erlang.maps.update_of_getMapKeys (found := v) (by simp [Term.getMapKeys_map, on])
  simp only [Rounding.«resolved/3», Rounding.«prioritised_rounding/5», Term.getMapKeys_map, List.mapM_cons,
    List.mapM_nil, fs, smin, smax, fe, ff, fr, fk, oc, od, on, step_eq, terms_eq, hI, hN, hT, hpf, upd,
    Option.pure_def, Option.bind_eq_bind, Option.bind_some, Option.getD_some, Lynx.Except.guard,
    Erlang.erlang.«is_map/1», pure, bind, Except.bind]
  simp [Except.pure, Except.tryWith, hI, hN, hT, upd]

/-- The code scales a number as `number/3` builds the scaled one. -/
theorem multiply_number (s c : Int) (x : Option Int) (k : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) (hk : 1 ≤ k) :
    ∃ n n', «number/3» (.integer s) (.integer c) (opt x) = .ok n ∧ Rounding.«multiply/2» n (.integer k) = .ok n' ∧
      «number/3» (.integer s) (.integer (c * k)) (opt x) = .ok n' ∧ Placed n' := by
  cases x with
  | none =>
    refine ⟨.integer (s * c), .integer (s * (c * k)), by simp [«number/3», opt, Erlang.erlang.«*/2»], ?_,
      by simp [«number/3», opt, Erlang.erlang.«*/2»], placed_integer _⟩
    by_cases one : k = 1
    · subst one; simp [Rounding.«multiply/2»]
    · unfold Rounding.«multiply/2»
      simp [one, Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«*/2», Term.getMapKeys,
        Int.mul_assoc]
  | some e =>
    obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le hc
    obtain ⟨j, hj⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ n * k from Int.mul_nonneg (by omega) (by omega))
    refine ⟨dec s n e, dec s j e, by simp [«number/3», opt, new3_eval s n e hs (by omega)], ?_,
      by simp [«number/3», opt, hj, new3_eval s j e hs (by omega)], placed_decimal s j e hs⟩
    by_cases one : k = 1
    · subst one
      have : (j : Int) = n := by simpa using hj.symm
      simp [Rounding.«multiply/2», this]
    · unfold Rounding.«multiply/2»
      simp [one, dec, Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«is_map/1»,
        Erlang.erlang.«*/2», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, hj, pure, Except.pure]

theorem bounded_eq (lo hi : Int) :
    Rounding.«bounded_pair/2» (.integer lo) (.integer hi) = «bounded_integer/2» (.integer lo) (.integer hi) := rfl

theorem bounded_integer_eval (lo hi : Int) (h0 : 0 ≤ lo) (h1 : 0 ≤ hi) :
    ∃ x y : Int, «bounded_integer/2» (.integer lo) (.integer hi) = .ok (.tuple #[.integer x, .integer y]) ∧
      0 ≤ x ∧ 0 ≤ y ∧ (y = 0 ∨ x ≤ y) := by
  by_cases z : hi = 0
  · subst z; exact ⟨lo, 0, rfl, h0, Int.le_refl _, Or.inl rfl⟩
  · refine ⟨min lo hi, hi, ?_, by omega, h1, Or.inr (Int.min_le_right _ _)⟩
    unfold «bounded_integer/2»
    split
    · rename_i hz; cases hz; exact absurd rfl z
    · simp [Erlang.erlang.«min/2_integers», pure, Except.pure]

/-- The integer digits: the caller's, or else the pattern's, in the code and in the specification. -/
theorem integer_pair_eval {Id E : List (Term × Term)} {imin imax : Int} {mi ma : Option Int}
    (hmin : Term.mapLookup Id (.atom "min") = some (.integer imin))
    (hmax : Term.mapLookup Id (.atom "max") = some (.integer imax))
    (emi : Term.mapLookup E (.atom "minimum_integer_digits") = some (opt mi))
    (ema : Term.mapLookup E (.atom "maximum_integer_digits") = some (opt ma))
    (h0 : 0 ≤ imin) (h1 : 0 ≤ imax) (hmi : ∀ x, mi = some x → 1 ≤ x) (hma : ∀ x, ma = some x → 0 ≤ x) :
    ∃ x y : Int, Rounding.«integer_pair/2» (.map Id) (.map E) = .ok (.tuple #[.integer x, .integer y]) ∧
      «integer_given/2» (.tuple #[opt mi, opt ma]) (.tuple #[.integer imin, .integer imax]) =
        .ok (.tuple #[.integer x, .integer y]) ∧ 0 ≤ x ∧ 0 ≤ y ∧ (y = 0 ∨ x ≤ y) := by
  have lo0 : 0 ≤ mi.getD imin := by
    cases mi with
    | none => simpa using h0
    | some v => have := hmi v rfl; simp; omega
  have hi0 : 0 ≤ ma.getD imax := by
    cases ma with
    | none => simpa using h1
    | some v => simpa using hma v rfl
  obtain ⟨x, y, hb, r⟩ := bounded_integer_eval _ _ lo0 hi0
  refine ⟨x, y, ?_, ?_, r⟩
  · rw [← hb, ← bounded_eq]
    cases mi <;> cases ma <;>
      simp [Rounding.«integer_pair/2», Term.getMapKeys_map, hmin, hmax, emi, ema, opt, Lynx.Except.guard,
        Term.isMember, pure, Except.pure, bind, Except.bind]
  · rw [← hb]
    cases mi <;> cases ma <;>
      simp [«integer_given/2», opt, Lynx.Except.guard, Term.isMember, pure, Except.pure, bind, Except.bind]

/-- The written laws say that `written/5` returns for a `Decimal`. -/
theorem decimal_written_ok (s : Int) (c : Nat) (e k : Int) (D U P y : Term) (m : String) (strip : Bool)
    (imin imax : Int) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k) (hD : «rounding_digits?/1» D = .ok (.atom "true"))
    (hp : «step?/2» U P = .ok (.atom "true")) (hy : «step/2» U P = .ok y) (hm : Seven m)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ W, Rounding.«written/5» (dec s c e) (.integer k) (.tuple #[D, y, .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) = .ok W := by
  obtain ⟨N, shaped⟩ := digits_of D hD
  obtain ⟨I, z, p, hI⟩ := step_of U P hp
  have same : I = y := by have := hI.given; rw [hy] at this; cases this; rfl
  subst same
  obtain ⟨w, -, hw⟩ := width_eval (c * k) (Int.mul_nonneg (by omega) (by omega))
  have law := number_written_holds s c e k D N w imin imax U P I z p m strip hm hs hk hI shaped hw hmin hmax hle
  simp only [«number_written:ensures/11», new3_eval s c e hs (by omega), hI.given, bind, Except.bind] at law
  cases hW : Rounding.«written/5» (dec s c e) (.integer k) (.tuple #[D, I, .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) with
  | error x => simp [hW] at law
  | ok W => exact ⟨W, rfl⟩

/-- The written laws say that `written/5` returns for an integer. -/
theorem integer_written_ok (z k : Int) (D U P y : Term) (m : String) (strip : Bool)
    (imin imax : Int) (hk : 1 ≤ k) (hD : «rounding_digits?/1» D = .ok (.atom "true"))
    (hp : «step?/2» U P = .ok (.atom "true")) (hy : «step/2» U P = .ok y) (hm : Seven m)
    (hmin : 0 ≤ imin) (hmax : 0 ≤ imax) (hle : imax = 0 ∨ imin ≤ imax) :
    ∃ W, Rounding.«written/5» (.integer z) (.integer k) (.tuple #[D, y, .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) = .ok W := by
  obtain ⟨N, shaped⟩ := digits_of D hD
  obtain ⟨I, u, p, hI⟩ := step_of U P hp
  have same : I = y := by have := hI.given; rw [hy] at this; cases this; rfl
  subst same
  obtain ⟨w, -, hw⟩ := width_eval ((z.natAbs : Int) * k) (Int.mul_nonneg (by omega) (by omega))
  have law := integer_written_holds z k D N w imin imax U P I u p m strip hm hk hI shaped hw hmin hmax hle
  simp only [«integer_written:ensures/9», hI.given, bind, Except.bind] at law
  cases hW : Rounding.«written/5» (.integer z) (.integer k) (.tuple #[D, I, .atom m]) (boolAtom strip)
      (.tuple #[.integer imin, .integer imax]) with
  | error x => simp [hW] at law
  | ok W => exact ⟨W, rfl⟩

/-- What a pattern `plain_given?/2` accepts holds. -/
structure MetaHolds (M Fd Id S : List (Term × Term)) (k p q dl dh imin imax : Int) (vm : Term) : Prop where
  fraction : Term.mapLookup M (.atom "fractional_digits") = some (.map Fd)
  integer : Term.mapLookup M (.atom "integer_digits") = some (.map Id)
  multiplier : Term.mapLookup M (.atom "multiplier") = some (.integer k)
  increment : Term.mapLookup M (.atom "round_nearest") = some vm
  significant : Term.mapLookup M (.atom "significant_digits") = some (.map S)
  fmin : Term.mapLookup Fd (.atom "min") = some (.integer dl)
  fmax : Term.mapLookup Fd (.atom "max") = some (.integer dh)
  lmin : Term.mapLookup Id (.atom "min") = some (.integer imin)
  lmax : Term.mapLookup Id (.atom "max") = some (.integer imax)
  smin : Term.mapLookup S (.atom "min") = some (.integer p)
  smax : Term.mapLookup S (.atom "max") = some (.integer q)
  hk : 1 ≤ k
  stepped : «pattern_increment?/1» vm = .ok Term.true
  hpq : (p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)
  h0 : 0 ≤ dl
  h1 : dl ≤ dh
  i0 : 0 ≤ imin
  i1 : 0 ≤ imax

theorem pattern_given_of (pat options : Term) (h : «pattern_given?/2» pat options = .ok Term.true) :
    ∃ M Fd Id S k p q dl dh imin imax vm, pat = .map M ∧ MetaHolds M Fd Id S k p q dl dh imin imax vm ∧
      «rounding_fields?/1» options = .ok Term.true ∧ «currency_given?/1» options = .ok Term.true := by
  unfold «pattern_given?/2» at h
  dsimp only at h
  split at h
  · rename_i F I0 k0 vm S0 hm
    obtain ⟨M, rfl, -, found⟩ := Term.getMapKeys_eq_cons hm
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨e2, e3, e4, e5, e6⟩ := found
    split at h
    · rename_i gmax gmin hf
      obtain ⟨Fd, rfl, -, ffound⟩ := Term.getMapKeys_eq_cons hf
      simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
        forall_eq_or_imp, forall_eq] at ffound
      obtain ⟨g1, g2⟩ := ffound
      split at h
      · rename_i jmax jmin hi
        obtain ⟨Id, rfl, -, ifound⟩ := Term.getMapKeys_eq_cons hi
        simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
          forall_eq_or_imp, forall_eq] at ifound
        obtain ⟨j1, j2⟩ := ifound
        split at h
        · rename_i smax' smin' hs
          obtain ⟨S, rfl, -, sfound⟩ := Term.getMapKeys_eq_cons hs
          simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
            forall_eq_or_imp, forall_eq] at sfound
          obtain ⟨t1, t2⟩ := sfound
          obtain ⟨h, currency⟩ := andAlso_true h
          obtain ⟨h, fields⟩ := andAlso_true h
          obtain ⟨h, integers⟩ := andAlso_true h
          obtain ⟨h, bounds⟩ := andAlso_true h
          obtain ⟨h, digits⟩ := andAlso_true h
          simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
          obtain ⟨⟨ik, least⟩, stepped⟩ := h
          obtain ⟨k, rfl⟩ := integer_of _ ik
          simp [Erlang.erlang.«>=/2», isGE_decide] at least
          obtain ⟨p, q, rfl, rfl, hpq⟩ := pattern_digits_of _ _ digits
          obtain ⟨x, y, rfl, rfl, x0, y0, -⟩ := integer_bounds_of _ _ integers
          simp only [«pattern_bounds?/2», Term.true, Lynx.Except.andAlso_eq_true] at bounds
          obtain ⟨⟨⟨i1, i2⟩, b0⟩, b1⟩ := bounds
          obtain ⟨dl, rfl⟩ := integer_of _ i1
          obtain ⟨dh, rfl⟩ := integer_of _ i2
          simp [Erlang.erlang.«=</2», isLE_decide] at b0 b1
          exact ⟨M, Fd, Id, S, k, p, q, dl, dh, x, y, vm, rfl,
            ⟨e2, e3, e4, e5, e6, g2, g1, j2, j1, t2, t1, least, stepped, hpq, b0, b1, x0, y0⟩, fields, currency⟩
        · simp [Term.true, pure, Except.pure] at h
      · simp [Term.true, pure, Except.pure] at h
    · simp [Term.true, pure, Except.pure] at h
  · simp [Term.true, pure, Except.pure] at h

theorem plain_given_of (pat options : Term) (h : «plain_given?/2» pat options = .ok Term.true) :
    ∃ M Fd Id S k p q dl dh imin imax vm, pat = .map M ∧
      Term.mapLookup M (.atom "exponent_digits") = some (.integer 0) ∧ MetaHolds M Fd Id S k p q dl dh imin imax vm ∧
      «rounding_fields?/1» options = .ok Term.true ∧ «currency_given?/1» options = .ok Term.true := by
  unfold «plain_given?/2» at h
  dsimp only at h
  split at h
  · rename_i hm
    obtain ⟨M, same, -, found⟩ := Term.getMapKeys_eq_cons hm
    subst same
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨M', Fd, Id, S, k, p, q, dl, dh, imin, imax, vm, same, Hm, fields, currency⟩ := pattern_given_of _ _ h
    cases same
    exact ⟨M, Fd, Id, S, k, p, q, dl, dh, imin, imax, vm, rfl, found, Hm, fields, currency⟩
  · simp [Term.true, pure, Except.pure] at h

theorem currency_given_of (E : List (Term × Term)) (h : «currency_given?/1» (.map E) = .ok Term.true) :
    ∃ cur cd t, Term.mapLookup E (.atom "currency") = some cur ∧
      Term.mapLookup E (.atom "currency_digits") = some cd ∧
      «currency_terms_given/2» cur cd = .ok (termsT t) ∧ ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u := by
  unfold «currency_given?/1» at h
  dsimp only at h
  split at h
  · rename_i cur cd hm
    obtain ⟨E', same, -, found⟩ := Term.getMapKeys_eq_cons hm
    cases same
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨c1, c2⟩ := found
    cases hT : «currency_terms_given/2» cur cd with
    | error x => simp [hT, bind, Except.bind] at h
    | ok T =>
      simp only [hT, bind, Except.bind] at h
      unfold «terms_given?/1» at h
      split at h
      · rename_i d u
        simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
        obtain ⟨⟨⟨i1, d0⟩, i2⟩, u1⟩ := h
        obtain ⟨d, rfl⟩ := integer_of _ i1
        obtain ⟨u, rfl⟩ := integer_of _ i2
        simp [Erlang.erlang.«>=/2», isGE_decide] at d0 u1
        exact ⟨cur, cd, some (d, u), c1, c2, hT, by intro d' u' e; cases e; omega⟩
      · have hn : T = .atom "nil" := by
          cases T with
          | atom a =>
            by_cases an : a = "nil"
            · rw [an]
            · simp [Erlang.erlang.«==/2», Term.compare, an, Term.true] at h
          | _ => simp [Erlang.erlang.«==/2», Term.compare, Term.true] at h
        subst hn
        exact ⟨cur, cd, none, c1, c2, hT, by simp⟩
  · simp [Term.true, pure, Except.pure] at h

/-- A finite number the formatter writes with no overflow. -/
def InPlace (n : Term) : Prop :=
  (∃ z, n = .integer z) ∨ ∃ (s : Int) (c : Nat) (e : Int), (s = 1 ∨ s = -1) ∧ n = dec s c e ∧
    (c = 0 ∨ ∃ w, Elixir.Localize.Utils.Decimal.«coefficient_digits/1» (.integer c) = .ok (.integer w) ∧ w + e ≤ 6145)

theorem written_digits_eval {M Fd Id S : List (Term × Term)} {k p q dl dh imin imax : Int} {vm : Term}
    (Hm : MetaHolds M Fd Id S k p q dl dh imin imax vm) (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer 0))
    {E : List (Term × Term)} {trailing B IP : Term}
    (ft : Term.mapLookup E (.atom "trailing_zero_display") = some trailing)
    (hB : Rounding.«strip?/1» trailing = .ok B) (hIP : Rounding.«integer_pair/2» (.map Id) (.map E) = .ok IP)
    (n R : Term) :
    Rounding.«written_digits/4» n (.map M) (.tuple #[R, .atom "nil"]) (.map E) =
      Rounding.«written/5» n (.integer k) R B IP := by
  simp [Rounding.«written_digits/4», Term.getMapKeys_map, fe, Hm.multiplier, Hm.integer, ft, hB, hIP,
    pure, Except.pure, bind, Except.bind]

/-- A number that does not overflow is not made infinite. -/
theorem within_in_place (n : Term) (hn : InPlace n) : Rounding.«within_decimal_range/1» n = .ok n := by
  rcases hn with ⟨z, rfl⟩ | ⟨s, c, e, hs, rfl, hc⟩
  · simp [Rounding.«within_decimal_range/1», Term.getMapKeys, pure, Except.pure]
  · rcases hc with rfl | ⟨w, hw, hwe⟩
    · simp [Rounding.«within_decimal_range/1», dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
        Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», gt_decide, pure, Except.pure]
    · by_cases c0 : (c : Int) = 0
      · simp [Rounding.«within_decimal_range/1», dec, Term.getMapKeys, Lynx.Except.guard,
          Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», gt_decide, c0, pure,
          Except.pure]
      · have : 0 < (c : Int) := by omega
        have nb : ¬ 6144 < w + e - 1 := by omega
        have cpos : 0 < c := by omega
        simp [cpos, Rounding.«within_decimal_range/1», dec, Term.getMapKeys, Lynx.Except.guard,
          Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», gt_decide, this, hw,
          Erlang.erlang.«+/2», Erlang.erlang.«-/2», nb, pure, Except.pure, bind, Except.bind]

/-- `writable/3` passes an integer, a zero and a `Decimal` with an exponent from -6150. -/
theorem writable_shallow (n : Term) (hn : InPlace n)
    (hd : ∀ s c e, n = dec s c e → c ≠ 0 → -6150 ≤ e) (Mt R X : Term) :
    Rounding.«writable/3» n Mt (.tuple #[R, X]) = .ok (.tuple #[.atom "ok", n]) := by
  rcases hn with ⟨z, rfl⟩ | ⟨s, c, e, hs, rfl, hc⟩
  · simp [Rounding.«writable/3», Term.getMapKeys, pure, Except.pure]
  · by_cases c0 : (c : Int) = 0
    · simp [Rounding.«writable/3», dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
        Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», gt_decide, c0, pure, Except.pure]
    · have e0 : -6150 ≤ e := hd s c e rfl (by omega)
      have nlt : ¬ e < -6150 := by omega
      have cpos : 0 < c := by omega
      simp [cpos, Rounding.«writable/3», dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
        Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», Erlang.erlang.«</2», gt_decide, lt_decide, nlt,
        pure, Except.pure]

/-- `writable/3` on a `Decimal` with an exponent below -6150 is `deep_writable/4` on its rounding. -/
theorem writable_deep (s : Int) (c : Nat) (e : Int) (hc : 0 < c) (he : e < -6150) (M : List (Term × Term))
    (ed : Int) (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer ed)) (R X : Term) :
    Rounding.«writable/3» (dec s c e) (.map M) (.tuple #[R, X]) =
      (Rounding.«magnitude_rounding/2» R (dec s c e) >>= fun r =>
        Rounding.«deep_writable/4» r (.integer ed) (dec s c e) (.map M)) := by
  have cpos : (0 : Int) < c := by omega
  have hk : Term.getMapKeys [.atom "exponent_digits"] (.map M) = [.integer ed] := by
    simp [Term.getMapKeys_map, fe, Option.pure_def, Option.bind_eq_bind, Option.bind_some, Option.getD_some]
  simp only [Rounding.«writable/3», hk]
  simp [dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1»,
    Erlang.erlang.«>/2», Erlang.erlang.«</2», gt_decide, lt_decide, cpos, hc, he, pure, Except.pure, bind,
    Except.bind]

theorem multiply_dec (s : Int) (c : Nat) (e k : Int) :
    Rounding.«multiply/2» (dec s c e) (.integer k) = .ok (dec s (c * k) e) := by
  by_cases one : k = 1
  · subst one
    simp [Rounding.«multiply/2», dec, pure, Except.pure]
  · simp [Rounding.«multiply/2», dec, Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_map/1»,
      Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Erlang.erlang.«*/2», one, pure, Except.pure]

/-- The places significant digits need for a non-zero value are an integer. -/
theorem places_needed_eval (lo hi s n e : Int) (hn : 0 < n) :
    ∃ v : Int, Rounding.«places_needed/2» (.tuple #[.integer lo, .integer hi]) (dec s n e) = .ok (.integer v) := by
  obtain ⟨w, -, hw⟩ := width_eval n (by omega)
  have hm := magnitude_positive s n e w (by omega) hw
  refine ⟨max (lo - 1 - (w + e - 1)) (min (hi - 1 - (w + e - 1)) (-e)), ?_⟩
  simp only [dec] at hm
  simp [Rounding.«places_needed/2», dec, Term.getMapKeys, hm, Erlang.erlang.«-/2», Erlang.erlang.«-/1»,
    min_eval, max_eval, bind, Except.bind]

/-- An increment the law takes, and whether the specification reads it as none. -/
theorem no_increment_step (U P y : Term) (hp : «step?/2» U P = .ok Term.true) (hy : «step/2» U P = .ok y) :
    ∃ z p, Increment U P y z p ∧ «no_increment?/1» y = .ok (boolAtom (decide (z = 0))) := by
  obtain ⟨I, z, p, hI⟩ := step_of U P hp
  have same : I = y := by have := hI.given; rw [hy] at this; cases this; rfl
  subst same
  refine ⟨z, p, hI, ?_⟩
  have hg := hI.given
  have hx := hI.exact
  rw [hI.units] at hg hp
  cases P with
  | integer q =>
    by_cases neg : z < 0
    · rw [show «step/2» (.integer z) (.integer q) = .ok (dec (-1) (-z) q) by
        simp [«step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, neg, Erlang.erlang.«-/1»,
          new3_eval (-1) (-z) q (Or.inr rfl) (by omega), Term.true]] at hg
      cases hg
      have nz : ¬ (-z = 0) := by omega
      have nz' : ¬ z = 0 := by omega
      simp [«no_increment?/1», dec, Term.getMapKeys, Erlang.erlang.«==/2», Term.compare, boolAtom, nz, nz',
        Term.true, Term.false]
    · rw [show «step/2» (.integer z) (.integer q) = .ok (dec 1 z q) by
        simp [«step/2», Lynx.Except.guard, Erlang.erlang.«</2», lt_decide, neg,
          new3_eval 1 z q (Or.inl rfl) (by omega), Term.true, Term.false]] at hg
      cases hg
      by_cases z0 : z = 0
      · simp [«no_increment?/1», dec, Term.getMapKeys, Erlang.erlang.«==/2», Term.compare, boolAtom, z0,
          Term.true, Term.false]
      · simp [«no_increment?/1», dec, Term.getMapKeys, Erlang.erlang.«==/2», Term.compare, boolAtom, z0,
          Term.true, Term.false]
  | atom a =>
    by_cases n : a = "nil"
    · subst n
      simp [«step/2», pure, Except.pure] at hg
      subst hg
      by_cases z0 : z = 0
      · simp [«no_increment?/1», Term.getMapKeys, Erlang.erlang.«==/2», Term.compare, boolAtom, z0,
          Term.true, Term.false]
      · simp [«no_increment?/1», Term.getMapKeys, Erlang.erlang.«==/2», Term.compare, boolAtom, z0,
          Term.true, Term.false]
    · by_cases f : a = "float"
      · subst f
        simp [«step/2», pure, Except.pure] at hg
        subst hg
        have ex0 : Rounding.«exact_increment/1» (.float ⟨false, 0, 0⟩) = .ok (.integer 0) := by rfl
        rw [ex0] at hx
        have z0 : z = 0 := by
          unfold stepT at hx
          split at hx
          · omega
          · simp [dec] at hx
        subst z0
        rfl
      · simp [«step?/2», Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«==/2»,
          Erlang.erlang.«is_integer/1», n, f, Term.true, Term.false] at hp
  | _ => simp [«step?/2», Lynx.Except.orElse, Lynx.Except.andAlso, Erlang.erlang.«==/2»,
      Erlang.erlang.«is_integer/1», Term.true, Term.false] at hp

/-- `writable/3` refuses a `Decimal` below -6150 exactly when the specification's `refused?/3` does. -/
theorem deep_agrees (s : Int) (hs : s = 1 ∨ s = -1) (c : Nat) (e : Int) (hc : 0 < c) (he : e < -6150)
    (k : Int) (hk : 1 ≤ k) (M : List (Term × Term))
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer 0))
    (fm : Term.mapLookup M (.atom "multiplier") = some (.integer k))
    (D : Term) (N : Int) (hD : Shape D N) (U P y : Term) (hp : «step?/2» U P = .ok Term.true)
    (hy : «step/2» U P = .ok y) (m : String) (hm : Seven m) (X : Term) :
    ∃ b, «refused?/3» (dec s c e) (.integer k) (.tuple #[D, y, .atom m]) = .ok (boolAtom b) ∧
      Rounding.«writable/3» (dec s c e) (.map M) (.tuple #[.tuple #[D, y, .atom m], X]) =
        .ok (if b then .tuple #[.atom "unwritable", dec s c e] else .tuple #[.atom "ok", dec s c e]) := by
  obtain ⟨z, p, hI, hni⟩ := no_increment_step U P y hp hy
  have hneg := below_zero s
  have hswap := swapped_eval m hm s hs
  have hmr : Rounding.«magnitude_rounding/2» (.tuple #[D, y, .atom m]) (dec s c e) =
      .ok (.tuple #[D, stepT z.natAbs p, .atom (swap m s)]) := by
    simp [Rounding.«magnitude_rounding/2», Rounding.«negative?/1», dec, Term.getMapKeys, hneg, hswap, hI.exact]
  rw [writable_deep s c e hc he M 0 fe, hmr]
  have cpos : (0 : Int) < c := by omega
  have hmul := multiply_dec s c e k
  have hck : (0 : Int) < c * k := Int.mul_pos cpos (by omega)
  have hnew := new3_eval s (c * k) e hs (by omega)
  rcases hD with ⟨lo, hi, g, rfl, -⟩ | ⟨lo, hi, f, g, h, rfl, -⟩
  · refine ⟨false, ?_, ?_⟩
    · simp [«refused?/3», fractionT, dec, Term.getMapKeys, boolAtom, pure, Except.pure]
    · simp [Rounding.«deep_writable/4», fractionT, bind, Except.bind, pure, Except.pure]
  · obtain ⟨v, hv⟩ := places_needed_eval lo hi s (c * k) e hck
    refine ⟨decide (z = 0) && decide (6176 < v), ?_, ?_⟩
    · simp only [dec] at hni hv hnew
      by_cases z0 : z = 0 <;> by_cases vv : 6176 < v <;>
        simp [«refused?/3», significantT, dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
          Erlang.erlang.«>/2», Erlang.erlang.«</2», gt_decide, lt_decide, cpos, hc, he, hni, hnew, hv,
          Erlang.erlang.«*/2», boolAtom, z0, vv, bind, Except.bind, pure, Except.pure]
    · by_cases z0 : z = 0
      · subst z0
        simp only [dec] at hmul hv
        by_cases vv : 6176 < v <;> simp [vv, Rounding.«deep_writable/4», significantT, stepT, Rounding.«significant_writable/3»,
          Term.getMapKeys_map, fm, dec, hmul, hv, Erlang.erlang.«>/2», gt_decide, Option.pure_def,
          Option.bind_eq_bind, Option.bind_some, Option.getD_some, bind, Except.bind, pure, Except.pure]
      · have nz : ¬ ((z.natAbs : Int) = 0) := by omega
        simp [Rounding.«deep_writable/4», significantT, stepT, nz, z0, dec, bind, Except.bind, pure,
          Except.pure]

theorem digit_tuple_steps (n : Term) (hn : InPlace n) (Mt Et R X W : Term)
    (hres : Rounding.«resolved/3» Mt n Et = .ok (.tuple #[R, X]))
    (hwr : Rounding.«writable/3» n Mt (.tuple #[R, X]) = .ok (.tuple #[.atom "ok", n]))
    (hw : Rounding.«written_digits/4» n Mt (.tuple #[R, X]) Et = .ok W) :
    Rounding.«digit_tuple/3» n Mt Et = .ok (.tuple #[.atom "ok", n, W]) := by
  have within := within_in_place n hn
  rcases hn with ⟨z, rfl⟩ | ⟨s, c, e, hs, rfl, hc⟩
  · simp [Rounding.«digit_tuple/3», Rounding.«exact/1», within, Rounding.«finite_digits/3», Term.getMapKeys,
      hres, hwr, hw, pure, Except.pure, bind, Except.bind]
  · simp only [dec] at within hwr hres hw ⊢
    simp [Rounding.«digit_tuple/3», Rounding.«exact/1», within, Rounding.«finite_digits/3»,
      Term.getMapKeys, Lynx.Except.guard, Term.isMember, hres, hwr, hw, pure, Except.pure, bind, Except.bind]

/-- `writable/3` refuses a number the formatter writes exactly when the specification's `refused?/3` does. -/
theorem writable_agrees (n : Term) (hn : InPlace n) (k : Int) (hk : 1 ≤ k) (M : List (Term × Term))
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer 0))
    (fm : Term.mapLookup M (.atom "multiplier") = some (.integer k))
    (D : Term) (N : Int) (hD : Shape D N) (U P y : Term) (hp : «step?/2» U P = .ok Term.true)
    (hy : «step/2» U P = .ok y) (m : String) (hm : Seven m) (X : Term) :
    ∃ b, «refused?/3» n (.integer k) (.tuple #[D, y, .atom m]) = .ok (boolAtom b) ∧
      Rounding.«writable/3» n (.map M) (.tuple #[.tuple #[D, y, .atom m], X]) =
        .ok (if b then .tuple #[.atom "unwritable", n] else .tuple #[.atom "ok", n]) := by
  have hn0 := hn
  have hD' := hD
  rcases hn with ⟨z, rfl⟩ | ⟨s, c, e, hs, rfl, -⟩
  · refine ⟨false, ?_, ?_⟩
    · rcases hD' with ⟨lo, hi, g, rfl, -⟩ | ⟨lo, hi, f, g, h, rfl, -⟩ <;>
        simp [«refused?/3», fractionT, significantT, Term.getMapKeys, boolAtom]
    · simpa using writable_shallow (.integer z) hn0 (by intro s c e h; simp [dec] at h) (.map M)
        (.tuple #[D, y, .atom m]) X
  · by_cases deep : 0 < c ∧ e < -6150
    · exact deep_agrees s hs c e deep.1 deep.2 k hk M fe fm D N hD U P y hp hy m hm X
    · refine ⟨false, ?_, ?_⟩
      · rcases hD' with ⟨lo, hi, g, rfl, -⟩ | ⟨lo, hi, f, g, h, rfl, -⟩
        · simp [«refused?/3», fractionT, dec, Term.getMapKeys, boolAtom]
        · by_cases c0 : c = 0
          · subst c0
            simp [«refused?/3», significantT, dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
              Erlang.erlang.«>/2», gt_decide, boolAtom]
          · have he : ¬ e < -6150 := fun h => deep ⟨by omega, h⟩
            have cpos : (0 : Int) < c := by omega
            have cpos' : 0 < c := by omega
            simp [«refused?/3», significantT, dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
              Erlang.erlang.«>/2», Erlang.erlang.«</2», gt_decide, lt_decide, cpos, cpos', he, boolAtom]
      · simpa using writable_shallow (dec s c e) hn0
          (fun s' c' e' h hc' => by
            simp only [dec, Term.map.injEq, List.cons.injEq, Prod.mk.injEq, Term.integer.injEq, and_true,
              true_and] at h
            omega) (.map M) (.tuple #[D, y, .atom m]) X

/-- `writable/3` passes every number the formatter writes with an exponent. -/
theorem writable_scientific (n : Term) (hn : InPlace n) (M : List (Term × Term)) (xd : Int) (hx : 0 < xd)
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer xd)) (D U P y : Term)
    (hp : «step?/2» U P = .ok Term.true) (hy : «step/2» U P = .ok y) (m : String) (hm : Seven m) (X : Term) :
    Rounding.«writable/3» n (.map M) (.tuple #[.tuple #[D, y, .atom m], X]) = .ok (.tuple #[.atom "ok", n]) := by
  have hn0 := hn
  rcases hn with ⟨z, rfl⟩ | ⟨s, c, e, hs, rfl, -⟩
  · exact writable_shallow (.integer z) hn0 (by intro s c e h; simp [dec] at h) (.map M) _ X
  · by_cases deep : 0 < c ∧ e < -6150
    · obtain ⟨z, p, hI, -⟩ := no_increment_step U P y hp hy
      have hneg := below_zero s
      have hswap := swapped_eval m hm s hs
      have hmr : Rounding.«magnitude_rounding/2» (.tuple #[D, y, .atom m]) (dec s c e) =
          .ok (.tuple #[D, stepT z.natAbs p, .atom (swap m s)]) := by
        simp [Rounding.«magnitude_rounding/2», Rounding.«negative?/1», dec, Term.getMapKeys, hneg, hswap,
          hI.exact]
      rw [writable_deep s c e deep.1 deep.2 M xd fe, hmr]
      have nz : xd ≠ 0 := by omega
      simp [Rounding.«deep_writable/4», nz, bind, Except.bind, pure, Except.pure]
    · exact writable_shallow (dec s c e) hn0
        (fun s' c' e' h hc' => by
          simp only [dec, Term.map.injEq, List.cons.injEq, Prod.mk.injEq, Term.integer.injEq, and_true,
            true_and] at h
          omega) (.map M) _ X

/-- What `digit_tuple/3` returns, refused or written. -/
theorem digit_tuple_result (n : Term) (hn : InPlace n) (Mt Et R X W : Term) (b : Bool)
    (hres : Rounding.«resolved/3» Mt n Et = .ok (.tuple #[R, X]))
    (hwr : Rounding.«writable/3» n Mt (.tuple #[R, X]) =
      .ok (if b then .tuple #[.atom "unwritable", n] else .tuple #[.atom "ok", n]))
    (hw : Rounding.«written_digits/4» n Mt (.tuple #[R, X]) Et = .ok W) :
    Rounding.«digit_tuple/3» n Mt Et =
      .ok (if b then .tuple #[.atom "unwritable", n] else .tuple #[.atom "ok", n, W]) := by
  cases b with
  | false => simpa using digit_tuple_steps n hn Mt Et R X W hres (by simpa using hwr) hw
  | true =>
    simp only [ite_true] at hwr ⊢
    have within := within_in_place n hn
    rcases hn with ⟨z, rfl⟩ | ⟨s, c, e, hs, rfl, hc⟩
    · simp [Rounding.«digit_tuple/3», Rounding.«exact/1», within, Rounding.«finite_digits/3», Term.getMapKeys,
        hres, hwr, pure, Except.pure, bind, Except.bind]
    · simp only [dec] at within hwr hres ⊢
      simp [Rounding.«digit_tuple/3», Rounding.«exact/1», within, Rounding.«finite_digits/3»,
        Term.getMapKeys, Lynx.Except.guard, Term.isMember, hres, hwr, pure, Except.pure, bind, Except.bind]

theorem strip_given (t : Term) :
    ∃ b, Rounding.«strip?/1» t = .ok (boolAtom b) ∧
      Erlang.erlang.«==/2» t (.atom "strip_if_integer") = .ok (boolAtom b) := by
  refine ⟨Term.equal (Term.fuel t (.atom "strip_if_integer")) t (.atom "strip_if_integer"), ?_, ?_⟩ <;>
    simp [Rounding.«strip?/1», Erlang.erlang.«==/2», boolAtom, Term.true, Term.false] <;> split <;> rfl

theorem seven_mode (m : String) (hm : Seven m) : Rounding.«mode/1» (.atom m) = .ok (.atom m) := by
  rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl

/-- The law `plain_digits/5`, from what its preconditions hold. -/
theorem plain_holds (s c : Int) (x : Option Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c)
    (hin : ∀ e, x = some e → c = 0 ∨
      ∃ w, Elixir.Localize.Utils.Decimal.«coefficient_digits/1» (.integer c) = .ok (.integer w) ∧ w + e ≤ 6145)
    {M Fd Id S : List (Term × Term)} {k p q dl dh imin imax : Int} {vm : Term}
    (Hm : MetaHolds M Fd Id S k p q dl dh imin imax vm) (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer 0))
    {E : List (Term × Term)} {a b f g h mi ma : Option Int} {v : Term} {m : String} {priority trailing : Term}
    (F : Fields E a b f g h mi ma v m priority trailing) {cur cd : Term} {t : Option (Int × Int)}
    (oc : Term.mapLookup E (.atom "currency") = some cur)
    (od : Term.mapLookup E (.atom "currency_digits") = some cd)
    (hT : «currency_terms_given/2» cur cd = .ok (termsT t)) (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) :
    «plain_digits:ensures/5» (.integer s) (.integer c) (opt x) (.map M) (.map E) = .ok (.atom "true") := by
  obtain ⟨n, n', hn, hmul, hn', placed⟩ := multiply_number s c x k hs hc Hm.hk
  obtain ⟨N, nu, np, hN, hnear, given⟩ := option_step v F.given
  obtain ⟨I, pu, pp, hI, hp, hstep⟩ := pattern_step vm Hm.stepped
  have hres := plain_resolved_eval (n := n) Hm.significant Hm.smin Hm.smax fe Hm.fraction Hm.fmin
    Hm.fmax Hm.increment Hm.multiplier hI oc od F.nearest hN hT
  obtain ⟨o, e2, ho, -, -, -, -, -, H2, hr⟩ := resolve_eval a b f g h t false N (.atom m) priority
    (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) n'
  simp only [defaultDigits, filled, Bool.false_eq_true, ↓reduceIte] at H2
  have H1 := holds_put F N
  have hz := seven_mode m F.seven
  obtain ⟨D, d1, d2⟩ := digits_join H1 n' placed hz F.seven F.hP p q dl dh Hm.hpq Hm.h0 Hm.h1 F.ha F.hb F.hab
    (F.order.imp id (fun or => ⟨F.hf, F.hg, F.hh, or⟩))
  obtain ⟨y, U, P, i1, -, i3, i4⟩ := increment_join nu np N hnear given t ht pu pp I hp hstep
  have params : Rounding.«parameters/4» (.map (Term.mapPut (.atom "round_nearest") N E))
      (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) (termsT t) n' =
      .ok (.tuple #[D, y, .atom m]) := by
    rw [parameters_eval H1, d1, i1, hz]; rfl
  have params2 := params
  rw [parameters_congr H1 H2] at params2
  rw [hmul] at hres
  simp only [params, bind, Except.bind, pure, Except.pure] at hres
  obtain ⟨lo, hi, ip1, ip2, l0, h0, lh⟩ := integer_pair_eval Hm.lmin Hm.lmax F.min_int F.max_int Hm.i0 Hm.i1
    F.hmi F.hma
  obtain ⟨st, hst1, hst2⟩ := strip_given trailing
  have hwd := written_digits_eval Hm fe F.trailing hst1 ip1 n (.tuple #[D, y, .atom m])
  obtain ⟨W, hW⟩ : ∃ W, Rounding.«written/5» n (.integer k) (.tuple #[D, y, .atom m]) (boolAtom st)
      (.tuple #[.integer lo, .integer hi]) = .ok W := by
    cases x with
    | none =>
      simp only [«number/3», opt, Erlang.erlang.«*/2»] at hn
      cases hn
      exact integer_written_ok (s * c) k D U P y m st lo hi Hm.hk d2 i3 i4 F.seven l0 h0 lh
    | some e =>
      obtain ⟨j, rfl⟩ := Int.eq_ofNat_of_zero_le hc
      simp only [«number/3», opt, new3_eval s j e hs (by omega)] at hn
      cases hn
      exact decimal_written_ok s j e k D U P y m st lo hi hs Hm.hk d2 i3 i4 F.seven l0 h0 lh
  have inplace : InPlace n := by
    cases x with
    | none =>
      simp only [«number/3», opt, Erlang.erlang.«*/2»] at hn
      cases hn
      exact Or.inl ⟨_, rfl⟩
    | some e =>
      obtain ⟨j, rfl⟩ := Int.eq_ofNat_of_zero_le hc
      simp only [«number/3», opt, new3_eval s j e hs (by omega)] at hn
      cases hn
      refine Or.inr ⟨s, j, e, hs, rfl, ?_⟩
      rcases hin e rfl with z | r
      · left; omega
      · exact Or.inr r
  obtain ⟨N0, shaped⟩ := digits_of D d2
  obtain ⟨b, hrf, hwr⟩ := writable_agrees n inplace k Hm.hk M fe Hm.multiplier D N0 shaped U P y i3 i4 m
    F.seven (.atom "nil")
  have code := digit_tuple_result n inplace _ _ _ _ W b hres hwr (by rw [hwd]; exact hW)
  simp only [«plain_digits:ensures/5», hn, code, «plain_result/3», «plain_rounding/3», «plain_written/3»,
    Term.getMapKeys_map, List.mapM_cons,
    List.mapM_nil, Hm.fraction, Hm.integer, Hm.multiplier, Hm.increment, Hm.significant, Hm.fmin, Hm.fmax,
    Hm.lmin, Hm.lmax, Hm.smin, Hm.smax, oc, od, F.min_sd, F.max_sd, F.nearest, F.mode, F.prio, F.min_fd,
    F.max_fd, F.both, F.min_int, F.max_int, F.trailing, Option.pure_def, Option.bind_eq_bind, Option.bind_some,
    Option.getD_some, hN, ho, hI, hT, Erlang.erlang.«*/2», hn', bind, Except.bind]
  simp only [givenT, flagT, Bool.false_eq_true, ↓reduceIte] at hr
  cases b <;> simp only [boolAtom, Bool.false_eq_true, ↓reduceIte] at hrf <;>
    simp [hr, params2, hst2, ip2, hW, hrf, Term.isMember, Lynx.Except.guard, pure, Except.pure]

theorem in_place_of (c : Int) (x : Option Int) (hc : 0 ≤ c)
    (h : «in_place?/2» (.integer c) (opt x) = .ok Term.true) :
    ∀ e, x = some e → c = 0 ∨
      ∃ w, Elixir.Localize.Utils.Decimal.«coefficient_digits/1» (.integer c) = .ok (.integer w) ∧ w + e ≤ 6145 := by
  intro e he
  subst he
  by_cases z : c = 0
  · exact Or.inl z
  · right
    obtain ⟨w, -, hw⟩ := width_eval c hc
    have ne1 : Erlang.erlang.«==/2» (.integer e) (.atom "nil") = .ok Term.false := by
      simp [Erlang.erlang.«==/2», Term.compare, Term.false]
    have ne2 : Erlang.erlang.«==/2» (.integer c) (.integer 0) = .ok Term.false := by
      simp [Erlang.erlang.«==/2», Term.compare, Term.false, z]
    simp only [«in_place?/2», opt, ne1, ne2, hw, Lynx.Except.orElse, Term.false, Term.true, bind,
      Except.bind, Erlang.erlang.«+/2», Erlang.erlang.«=</2», isLE_decide] at h
    refine ⟨w, hw, ?_⟩
    by_cases le : w + e ≤ 6145
    · exact le
    · have gt : (compare (w + e) 6145).isLE = false := by
        rw [Int.compare_eq_gt.mpr (by omega)]; rfl
      simp [gt] at h

/-- The law `plain_digits/5`, from its preconditions. -/
theorem plain_law (sign coef exp pat options : Term)
    (requires : «plain_digits:requires/5» sign coef exp pat options = .ok Term.true) :
    «plain_digits:ensures/5» sign coef exp pat options = .ok (.atom "true") := by
  simp only [«plain_digits:requires/5», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, counted⟩, placed⟩, given⟩ := requires
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨x, rfl⟩ := count_of _ counted
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  have hin := in_place_of c x nonneg placed
  obtain ⟨M, Fd, Id, S, k, p, q, dl, dh, imin, imax, vm, rfl, fe, Hm, fields, currency⟩ :=
    plain_given_of pat options given
  obtain ⟨E, a, b, f, g, h, mi, ma, v, m, priority, trailing, rfl, F⟩ := fields_of options fields
  obtain ⟨cur, cd, t, oc, od, hT, ht⟩ := currency_given_of E currency
  exact plain_holds s c x hs nonneg hin Hm fe F oc od hT ht

/-- The fraction digits the code reads from a pattern with an exponent are those `scientific_fraction/2` gives. -/
theorem sci_fraction_eval {M Fd : List (Term × Term)} {xd pr dl dh : Int}
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer xd)) (hx : 0 < xd)
    (fs : Term.mapLookup M (.atom "scientific_rounding") = some (.integer pr))
    (ff : Term.mapLookup M (.atom "fractional_digits") = some (.map Fd))
    (fmin : Term.mapLookup Fd (.atom "min") = some (.integer dl))
    (fmax : Term.mapLookup Fd (.atom "max") = some (.integer dh)) :
    Rounding.«pattern_fraction/1» (.map M) = «scientific_fraction/2» (.integer pr) (.tuple #[.integer dl, .integer dh]) := by
  have gt : Erlang.erlang.«>/2» (.integer xd) (.integer 0) = .ok (.atom "true") := by
    simp [Erlang.erlang.«>/2», gt_decide, Term.compare, hx]
  by_cases z : pr = 0 ∧ dl = 0 ∧ dh = 0
  · obtain ⟨rfl, rfl, rfl⟩ := z
    simp [Rounding.«pattern_fraction/1», «scientific_fraction/2», Term.getMapKeys_map, fe, fs, ff, fmin, fmax,
      Lynx.Except.guard, gt, pure, Except.pure]
  · unfold Rounding.«pattern_fraction/1» «scientific_fraction/2»
    simp only [Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fe, fs, ff, fmin, fmax, Option.pure_def,
      Option.bind_eq_bind, Option.bind_some, Option.getD_some, pure, bind]
    by_cases p0 : pr = 0
    · subst p0
      have z' : ¬ (dl = 0 ∧ dh = 0) := by omega
      simp only [Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fmin, fmax, Option.pure_def,
        Option.bind_eq_bind, Option.bind_some, Option.getD_some]
      split
      · rename_i heq
        simp only [List.cons.injEq, Term.integer.injEq] at heq
        omega
      · simp [Except.pure]
        split
        · rename_i heq
          simp only [Term.tuple.injEq, Array.mk.injEq, List.cons.injEq, Term.integer.injEq] at heq
          omega
        · rfl
    · simp [p0]

/-- `scientific_fraction/2` gives ordered fraction digits. -/
theorem sci_fraction_bounds (pr dl dh : Int) (h0 : 0 ≤ dl) (h1 : dl ≤ dh) :
    ∃ d0 d1 : Int, «scientific_fraction/2» (.integer pr) (.tuple #[.integer dl, .integer dh]) =
      .ok (.tuple #[.integer d0, .integer d1]) ∧ 0 ≤ d0 ∧ d0 ≤ d1 := by
  by_cases z : pr = 0 ∧ dl = 0 ∧ dh = 0
  · obtain ⟨rfl, rfl, rfl⟩ := z
    exact ⟨0, 3, rfl, by omega, by omega⟩
  · refine ⟨dl, dh, ?_, h0, h1⟩
    unfold «scientific_fraction/2»
    by_cases p0 : pr = 0
    · subst p0
      by_cases d0 : dl = 0
      · subst d0
        have : dh ≠ 0 := by omega
        simp [this, pure, Except.pure]
      · simp [d0, pure, Except.pure]
    · simp [p0, pure, Except.pure]

/-- The maximum integer digits: the caller's, unless none or zero, else the pattern's. -/
def maxGiven (ma : Option Int) (imax : Int) : Int :=
  match ma with
  | some x => if x = 0 then imax else x
  | none => imax

theorem max_given_code (ma : Option Int) (imax : Int) :
    Rounding.«integer_maximum/2» (opt ma) (.integer imax) = .ok (.integer (maxGiven ma imax)) := by
  cases ma with
  | none => simp [Rounding.«integer_maximum/2», opt, maxGiven, Lynx.Except.guard, Term.isMember, pure, Except.pure]
  | some x =>
    by_cases z : x = 0
    · subst z
      simp [Rounding.«integer_maximum/2», opt, maxGiven, Lynx.Except.guard, Term.isMember, pure, Except.pure]
    · simp [Rounding.«integer_maximum/2», opt, maxGiven, Lynx.Except.guard, Term.isMember, z, pure, Except.pure]

theorem max_given_spec (ma : Option Int) (imax : Int) :
    «maximum_given/2» (opt ma) (.integer imax) = .ok (.integer (maxGiven ma imax)) := by
  cases ma with
  | none => simp [«maximum_given/2», opt, maxGiven, Lynx.Except.guard, Term.isMember, pure, Except.pure]
  | some x =>
    by_cases z : x = 0
    · subst z
      simp [«maximum_given/2», opt, maxGiven, Lynx.Except.guard, Term.isMember, pure, Except.pure]
    · simp [«maximum_given/2», opt, maxGiven, Lynx.Except.guard, Term.isMember, z, pure, Except.pure]

/-- The mantissa layout the code takes from a pattern with an exponent is the one `layout_given/3` gives. -/
theorem layout_eval {M Id E : List (Term × Term)} {pr imin imax : Int} {mi ma : Option Int}
    (fs : Term.mapLookup M (.atom "scientific_rounding") = some (.integer pr))
    (fi : Term.mapLookup M (.atom "integer_digits") = some (.map Id))
    (lmin : Term.mapLookup Id (.atom "min") = some (.integer imin))
    (lmax : Term.mapLookup Id (.atom "max") = some (.integer imax))
    (omin : Term.mapLookup E (.atom "minimum_integer_digits") = some (opt mi))
    (omax : Term.mapLookup E (.atom "maximum_integer_digits") = some (opt ma))
    (i0 : 0 ≤ imin) (i1 : 0 ≤ imax) (hmi : ∀ x, mi = some x → 1 ≤ x) (hma : ∀ x, ma = some x → 0 ≤ x) :
    ∃ le gr pa, Rounding.«mantissa_layout/2» (.map M) (.map E) = .ok (layoutT pr le gr pa) ∧
      «layout_given/3» (.integer pr) (.tuple #[opt mi, opt ma]) (.tuple #[.integer imin, .integer imax]) =
        .ok (layoutT pr le gr pa) ∧ 1 ≤ le ∧ 0 ≤ gr ∧ 0 ≤ pa := by
  have hc := max_given_code ma imax
  have hs := max_given_spec ma imax
  have mx0 : 0 ≤ maxGiven ma imax := by
    cases ma with
    | none => simpa [maxGiven] using i1
    | some x =>
      by_cases z : x = 0
      · simpa [maxGiven, z] using i1
      · simpa [maxGiven, z] using hma x rfl
  generalize maxGiven ma imax = mx at hc hs mx0
  simp only [opt] at hc hs
  by_cases lt : min imin mx < mx
  · refine ⟨1, mx, mi.getD (min (min imin mx) 1), ?_, ?_, by omega, mx0, ?_⟩
    · cases mi <;> simp [Rounding.«mantissa_layout/2», Term.getMapKeys_map, fs, fi, lmin, lmax, omin, omax, hc,
        Erlang.erlang.«>/2», gt_decide, Term.compare, lt, Lynx.Except.guard, Term.isMember, opt, layoutT,
        pure, Except.pure, bind, Except.bind]
    · cases mi <;> simp [«layout_given/3», hs, Erlang.erlang.«>/2», gt_decide, Term.compare, lt, Lynx.Except.guard,
        Term.isMember, opt, layoutT, pure, Except.pure, bind, Except.bind]
    · cases mi with
      | none => simp; omega
      | some y => simpa using (by have := hmi y rfl; omega : (0 : Int) ≤ y)
  · refine ⟨max (min imin mx) 1, 0, mi.getD (min imin mx), ?_, ?_, by omega, by omega, ?_⟩
    · cases mi <;> simp [Rounding.«mantissa_layout/2», Term.getMapKeys_map, fs, fi, lmin, lmax, omin, omax, hc,
        Erlang.erlang.«>/2», gt_decide, Term.compare, lt, Lynx.Except.guard, Term.isMember, opt, layoutT,
        pure, Except.pure, bind, Except.bind]
    · cases mi <;> simp [«layout_given/3», hs, Erlang.erlang.«>/2», gt_decide, Term.compare, lt, Lynx.Except.guard,
        Term.isMember, opt, layoutT, pure, Except.pure, bind, Except.bind]
    · cases mi with
      | none => simp; omega
      | some y => simpa using (by have := hmi y rfl; omega : (0 : Int) ≤ y)

theorem scientific_given_of (pat options : Term) (h : «scientific_given?/2» pat options = .ok Term.true) :
    ∃ M Fd Id S k p q dl dh imin imax vm xd pr, pat = .map M ∧
      Term.mapLookup M (.atom "exponent_digits") = some (.integer xd) ∧ 0 < xd ∧
      Term.mapLookup M (.atom "scientific_rounding") = some (.integer pr) ∧ 0 ≤ pr ∧
      MetaHolds M Fd Id S k p q dl dh imin imax vm ∧
      «rounding_fields?/1» options = .ok Term.true ∧ «currency_given?/1» options = .ok Term.true := by
  unfold «scientific_given?/2» at h
  dsimp only at h
  split at h
  · rename_i X Pr hm
    obtain ⟨M, same, -, found⟩ := Term.getMapKeys_eq_cons hm
    subst same
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨fx, fp⟩ := found
    simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨⟨ix, hx⟩, ip⟩, hp⟩, given⟩ := h
    obtain ⟨xd, rfl⟩ := integer_of _ ix
    obtain ⟨pr, rfl⟩ := integer_of _ ip
    simp [Erlang.erlang.«>/2», Erlang.erlang.«>=/2», gt_decide, isGE_decide, Term.compare] at hx hp
    obtain ⟨M', Fd, Id, S, k, p, q, dl, dh, imin, imax, vm, same, Hm, fields, currency⟩ :=
      pattern_given_of _ _ (by simpa [Term.true] using given)
    cases same
    exact ⟨M, Fd, Id, S, k, p, q, dl, dh, imin, imax, vm, xd, pr, rfl, fx, hx, fp, hp, Hm, fields, currency⟩
  · simp [Term.true, pure, Except.pure] at h

/-- What the code resolves for a pattern with an exponent, from the layout and the rounding. -/
theorem sci_resolved_eval {M S Fd E : List (Term × Term)} {p q dl dh k xd pr : Int} {vm I v N cur cd T n L R X : Term}
    (fs : Term.mapLookup M (.atom "significant_digits") = some (.map S))
    (smin : Term.mapLookup S (.atom "min") = some (.integer p))
    (smax : Term.mapLookup S (.atom "max") = some (.integer q))
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer xd)) (hx : 0 < xd)
    (fp : Term.mapLookup M (.atom "scientific_rounding") = some (.integer pr))
    (ff : Term.mapLookup M (.atom "fractional_digits") = some (.map Fd))
    (fmin : Term.mapLookup Fd (.atom "min") = some (.integer dl))
    (fmax : Term.mapLookup Fd (.atom "max") = some (.integer dh))
    (fr : Term.mapLookup M (.atom "round_nearest") = some vm)
    (fk : Term.mapLookup M (.atom "multiplier") = some (.integer k))
    (hI : «step_given/1» vm = .ok I)
    (oc : Term.mapLookup E (.atom "currency") = some cur)
    (od : Term.mapLookup E (.atom "currency_digits") = some cd)
    (on : Term.mapLookup E (.atom "round_nearest") = some v)
    (op : Term.mapLookup E (.atom "rounding_priority") = some priority)
    (hN : «step_given/1» v = .ok N) (hT : «currency_terms_given/2» cur cd = .ok T)
    {PF : Term} (hPF : «scientific_fraction/2» (.integer pr) (.tuple #[.integer dl, .integer dh]) = .ok PF)
    (hL : Rounding.«mantissa_layout/2» (.map M) (.map (Term.mapPut (.atom "round_nearest") N E)) = .ok L)
    (hR : ((priority = .atom "more_precision" ∨ priority = .atom "less_precision") ∧
        Rounding.«prioritised_scientific/6» (.map (Term.mapPut (.atom "round_nearest") N E))
          (.tuple #[.tuple #[.integer p, .integer q], PF, I]) T n (.integer k) L = .ok (.tuple #[R, X])) ∨
      ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ X = .atom "nil" ∧
        Rounding.«parameters/4» (.map (Term.mapPut (.atom "round_nearest") N E))
          (.tuple #[.tuple #[.integer p, .integer q], PF, I]) T n = .ok R)) :
    Rounding.«resolved/3» (.map M) n (.map E) = .ok (.tuple #[R, .tuple #[L, X]]) := by
  have hpf : Rounding.«pattern_fraction/1» (.map M) = .ok PF := by
    rw [sci_fraction_eval fe hx fp ff fmin fmax, hPF]
  have upd : Erlang.maps.«update/3» (.atom "round_nearest") N (.map E) =
      .ok (.map (Term.mapPut (.atom "round_nearest") N E)) :=
    Erlang.maps.update_of_getMapKeys (found := v) (by simp [Term.getMapKeys_map, on])
  have op' : Term.mapLookup (Term.mapPut (.atom "round_nearest") N E) (.atom "rounding_priority") = some priority := by
    simp [Term.mapLookup_mapPut, Term.compareExact_eq_atom, op]
  have x0 : xd ≠ 0 := by omega
  rcases hR with ⟨hP, hR⟩ | ⟨hP, rfl, hR⟩
  · have mem : Term.isMember priority [.atom "more_precision", .atom "less_precision"] = Term.true := by
      rcases hP with rfl | rfl <;> rfl
    simp only [Rounding.«resolved/3», Rounding.«prioritised_rounding/5», Term.getMapKeys_map, List.mapM_cons,
      List.mapM_nil, fs, smin, smax, fe, ff, fr, fk, oc, od, on, op', step_eq, terms_eq, hI, hN, hT, hpf, upd,
      Option.pure_def, Option.bind_eq_bind, Option.bind_some, Option.getD_some, Lynx.Except.guard,
      Erlang.erlang.«is_map/1», pure, bind, Except.bind]
    simp [Except.pure, Except.tryWith, hI, hN, hT, upd, x0, mem, hL, hR, op', Term.getMapKeys_map, fk]
  · have mem : Term.isMember priority [.atom "more_precision", .atom "less_precision"] = Term.false := by
      rcases hP with rfl | rfl <;> rfl
    simp only [Rounding.«resolved/3», Rounding.«prioritised_rounding/5», Term.getMapKeys_map, List.mapM_cons,
      List.mapM_nil, fs, smin, smax, fe, ff, fr, fk, oc, od, on, op', step_eq, terms_eq, hI, hN, hT, hpf, upd,
      Option.pure_def, Option.bind_eq_bind, Option.bind_some, Option.getD_some, Lynx.Except.guard,
      Erlang.erlang.«is_map/1», pure, bind, Except.bind]
    simp [Except.pure, Except.tryWith, hI, hN, hT, upd, x0, mem, hL, hR, op', Term.getMapKeys_map, fk]

/-- `written_scientific/6` returns, for the roundings and layouts its law takes. -/
theorem sci_written_ok (s : Int) (c : Nat) (k : Int) (E D U P y X n : Term) (m : String) (strip : Bool)
    (pr le gr pa : Int) (hm : Seven m) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k)
    (hE : «exponent_or_integer?/3» E (.integer s) (.integer c) = .ok (.atom "true"))
    (hD : «rounding_digits?/1» D = .ok (.atom "true")) (hp : «step?/2» U P = .ok (.atom "true"))
    (hy : «step/2» U P = .ok y) (hX : X = .atom "nil" ∨ ∃ x : Int, X = .integer x)
    (hn : «number/3» (.integer s) (.integer c) E = .ok n)
    (hx : 0 ≤ pr) (hl : 1 ≤ le) (hw : 0 ≤ gr) (hv : 0 ≤ pa) :
    ∃ W, Rounding.«written_scientific/6» n (.integer k) (.tuple #[D, y, .atom m]) X (boolAtom strip)
      (layoutT pr le gr pa) = .ok W := by
  obtain ⟨J, z, j, increment⟩ := step_of U P hp
  obtain rfl : J = y := by have := increment.given; rw [hy] at this; exact (Except.ok.inj this).symm
  obtain ⟨Y, rfl⟩ : ∃ Y : Option Int, X = opt Y := by
    rcases hX with rfl | ⟨x, rfl⟩
    · exact ⟨none, rfl⟩
    · exact ⟨some x, rfl⟩
  have hL : «layout?/4» (.integer pr) (.integer le) (.integer gr) (.integer pa) = .ok (.atom "true") := by
    simp [«layout?/4», Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», isGE_decide,
      Term.compare, hx, hl, hw, hv, Term.true]
  have H := scientific_written_holds s c k E D U P J z j Y m strip (.integer pr) (.integer le) (.integer gr)
    (.integer pa) hm hs hk hE hD increment hL
  unfold «scientific_written:ensures/14» at H
  simp only [hn, hy, bind, Except.bind] at H
  generalize hr : Rounding.«written_scientific/6» n (.integer k) (.tuple #[D, J, .atom m]) (opt Y) (boolAtom strip)
    (.tuple #[.integer pr, .integer le, .integer gr, .integer pa]) = r at H
  cases r with
  | error _ => simp at H
  | ok W => exact ⟨W, by simpa [layoutT] using hr⟩

/-- A rounding priority's choice depends on the options only through `parameters/4`. -/
theorem prio_congr (O1 O2 G A X K L : Term) (h : ∀ x, Rounding.«parameters/4» O1 G A x = Rounding.«parameters/4» O2 G A x) :
    Rounding.«prioritised_scientific/6» O1 G A X K L = Rounding.«prioritised_scientific/6» O2 G A X K L := by
  unfold Rounding.«prioritised_scientific/6»
  simp only [h]

theorem terms_given (t : Option (Int × Int)) : ∃ du uu, «terms/2» du uu = .ok (termsT t) := by
  rcases t with _ | ⟨d, u⟩
  · exact ⟨.atom "nil", .atom "nil", rfl⟩
  · exact ⟨.integer d, .integer u, rfl⟩

/-- For a pattern with an exponent the code writes in scientific notation. -/
theorem sci_written_digits_eval {M Fd Id S : List (Term × Term)} {k p q dl dh imin imax : Int} {vm : Term}
    (Hm : MetaHolds M Fd Id S k p q dl dh imin imax vm)
    {E : List (Term × Term)} {trailing B : Term}
    (ft : Term.mapLookup E (.atom "trailing_zero_display") = some trailing)
    (hB : Rounding.«strip?/1» trailing = .ok B) (n R L X : Term) :
    Rounding.«written_digits/4» n (.map M) (.tuple #[R, .tuple #[L, X]]) (.map E) =
      Rounding.«written_scientific/6» n (.integer k) R X B L := by
  simp [Rounding.«written_digits/4», Term.getMapKeys_map, Hm.multiplier, ft, hB,
    pure, Except.pure, bind, Except.bind]

/-- What a rounding priority chooses for a mantissa is a rounding the written laws take, and an exponent. -/
theorem prioritised_result (s : Int) (c : Nat) (E : Term) (k : Int) (hs : s = 1 ∨ s = -1) (hk : 1 ≤ k)
    (hE : «exponent_or_integer?/3» E (.integer s) (.integer c) = .ok (.atom "true"))
    (a b f g h : Option Int) (nu np N : Term) (hN : «nearest/2» nu np = .ok N)
    (given : nu = .atom "nil" ∨ «step?/2» nu np = .ok (.atom "true")) (mode : Term) (m : String)
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m) (priority : Term)
    (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision"))
    (du uu : Term) (t : Option (Int × Int)) (hu : «terms/2» du uu = .ok (termsT t))
    (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) (kc : Bool) (p q dl dh : Int)
    (hpq : (p = 0 ∧ q = 0) ∨ (1 ≤ p ∧ p ≤ q)) (h0 : 0 ≤ dl) (h1 : dl ≤ dh)
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y) (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
      ∀ x y, f.or h = some x → g.or h = some y → x ≤ y)
    (pu pp I : Term) (hp : «step?/2» pu pp = .ok (.atom "true")) (hI : «step/2» pu pp = .ok I)
    (pr le gr pa : Int) (hx : 0 ≤ pr) (_hy : 1 ≤ le) (hw : 0 ≤ gr) (hv : 0 ≤ pa) (X : Term)
    (hX : «number/3» (.integer s) (.integer c) E = .ok X) :
    ∃ o D y U P x1, «rounding_options/4» (.tuple #[opt a, opt b]) N mode priority = .ok o ∧
      «prioritised/7» o (givenT f g h) (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I])
        (.tuple #[termsT t, flagT kc]) X (.integer k) (layoutT pr le gr pa) =
        .ok (.tuple #[.tuple #[D, y, .atom m], .integer x1]) ∧
      «rounding_digits?/1» D = .ok (.atom "true") ∧ «step?/2» U P = .ok (.atom "true") ∧ «step/2» U P = .ok y := by
  obtain ⟨e, he⟩ : ∃ e : Int, «place_of/1» E = .ok (.integer e) := by
    obtain ⟨X, V, e, -, n2, -⟩ := number_eval s c k E (.atom "nil") (.integer 0) 0 0 m hm hs hk (by rfl) hE
    exact ⟨e, n2⟩
  obtain ⟨n, hn⟩ := Int.eq_ofNat_of_zero_le (show (0 : Int) ≤ c * k from Int.mul_nonneg (by omega) (by omega))
  obtain ⟨width, -, w2⟩ := width_eval n (by omega)
  have value := multiplied_eval s c k E X e hs hk hE hX he
  rw [hn] at value
  obtain ⟨x0, y1, y2, -⟩ := exponent_eval s n e pr le gr pa hw
  rw [← exponent_sign s n e _] at y1
  have resolved := fun x : Int => resolved_rounding_parts (dec s n (e - x)) (placed_decimal s n (e - x) hs) a b f g h nu np N
    hN given mode m hz hm priority hP du uu t hu ht kc p q dl dh hpq h0 h1 ha hb hab hf hg hh order pu pp I hp hI
  obtain ⟨o, pattern, D, y, U, P, ho, rfl, r1, r2, r3, r4, r5⟩ := resolved x0
  obtain ⟨opts, same, prioritised⟩ := prioritised_eval a b f g h t kc N mode priority o ho
  obtain ⟨J, z, j, increment⟩ := step_of U P r4
  obtain rfl : J = y := by have := increment.given; rw [r5] at this; exact (Except.ok.inj this).symm
  obtain ⟨M, fraction, lo, hi, f', g', h', digits⟩ := mantissa_digits_of D (by simpa [Term.true] using r2)
  obtain ⟨X', V, e', n1, n2, n3, n4, n5⟩ := number_eval s c k E D J z.natAbs j m hm hs hk increment.exact hE
  obtain rfl : X' = X := by rw [hX] at n1; exact (Except.ok.inj n1).symm
  obtain rfl : e' = e := by rw [he] at n2; simpa using n2.symm
  rw [hn] at n5
  obtain ⟨T, R, x1, m1, m2, m3⟩ := mantissa_rounded_eval s n e' k X' V D J M width lo hi j z.natAbs fraction f' g' h'
    pr le gr pa m hm hs digits hx hw hv (by omega) n3 n4 n5 w2
  obtain ⟨o', pattern', D', y', U', P', ho', rfl, q1, q2, -, q4, q5⟩ := resolved x1
  obtain rfl : o' = o := by rw [ho] at ho'; exact (Except.ok.inj ho').symm
  have p1 := same (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) (dec s n (e' - x0))
  have p2 := same (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer dl, .integer dh], I]) (dec s n (e' - x1))
  rw [r1] at p1
  rw [q1] at p2
  refine ⟨o', D', y', U', P', x1, ho', ?_, q2, q4, q5⟩
  rw [prioritised]
  generalize hq : Rounding.«multiply/2» X' (.integer k) = qq at value
  cases qq with
  | error _ => simp [bind, Except.bind] at value
  | ok qq =>
    simp only [bind, Except.bind] at value
    exact prioritised_code _ _ _ _ _ _ qq _ _ _ _ _ T x0 x1 hq value y1 (shift_signed s n e' (-x0)) p1.symm m1
      (shift_signed s n e' (-x1)) p2.symm

/-- A number the law takes is placed and in place. -/
theorem number_facts (s : Int) (c : Nat) (x : Option Int) (hs : s = 1 ∨ s = -1)
    (hin : ∀ e, x = some e → (c : Int) = 0 ∨
      ∃ w, Elixir.Localize.Utils.Decimal.«coefficient_digits/1» (.integer c) = .ok (.integer w) ∧ w + e ≤ 6145) :
    ∃ n, «number/3» (.integer s) (.integer c) (opt x) = .ok n ∧ Placed n ∧ InPlace n := by
  cases x with
  | none =>
    exact ⟨.integer (s * c), by simp [«number/3», opt, Erlang.erlang.«*/2»], placed_integer _, Or.inl ⟨_, rfl⟩⟩
  | some e =>
    refine ⟨dec s c e, by simp [«number/3», opt, new3_eval s c e hs (by omega)], placed_decimal s c e hs,
      Or.inr ⟨s, c, e, hs, rfl, ?_⟩⟩
    rcases hin e rfl with z | r
    · left; omega
    · exact Or.inr r

/-- The law `scientific_digits/5`, from what its preconditions hold. -/
theorem sci_holds (s : Int) (c : Nat) (x : Option Int) (hs : s = 1 ∨ s = -1)
    (hin : ∀ e, x = some e → (c : Int) = 0 ∨
      ∃ w, Elixir.Localize.Utils.Decimal.«coefficient_digits/1» (.integer c) = .ok (.integer w) ∧ w + e ≤ 6145)
    (hE : «exponent_or_integer?/3» (opt x) (.integer s) (.integer c) = .ok (.atom "true"))
    {M Fd Id S : List (Term × Term)} {k p q dl dh imin imax xd pr : Int} {vm : Term}
    (Hm : MetaHolds M Fd Id S k p q dl dh imin imax vm)
    (fe : Term.mapLookup M (.atom "exponent_digits") = some (.integer xd)) (hx : 0 < xd)
    (fp : Term.mapLookup M (.atom "scientific_rounding") = some (.integer pr)) (hpr : 0 ≤ pr)
    {E : List (Term × Term)} {a b f g h mi ma : Option Int} {v : Term} {m : String} {priority trailing : Term}
    (F : Fields E a b f g h mi ma v m priority trailing) {cur cd : Term} {t : Option (Int × Int)}
    (oc : Term.mapLookup E (.atom "currency") = some cur)
    (od : Term.mapLookup E (.atom "currency_digits") = some cd)
    (hT : «currency_terms_given/2» cur cd = .ok (termsT t)) (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) :
    «scientific_digits:ensures/5» (.integer s) (.integer c) (opt x) (.map M) (.map E) = .ok (.atom "true") := by
  obtain ⟨n, hn, placed, inplace⟩ := number_facts s c x hs hin
  obtain ⟨N, nu, np, hN, hnear, given⟩ := option_step v F.given
  obtain ⟨I, pu, pp, hI, hp, hstep⟩ := pattern_step vm Hm.stepped
  obtain ⟨d0, d1, hPF, e0, e1⟩ := sci_fraction_bounds pr dl dh Hm.h0 Hm.h1
  have omin : Term.mapLookup (Term.mapPut (.atom "round_nearest") N E) (.atom "minimum_integer_digits") = some (opt mi) := by
    simp [Term.mapLookup_mapPut, Term.compareExact_eq_atom, F.min_int]
  have omax : Term.mapLookup (Term.mapPut (.atom "round_nearest") N E) (.atom "maximum_integer_digits") = some (opt ma) := by
    simp [Term.mapLookup_mapPut, Term.compareExact_eq_atom, F.max_int]
  obtain ⟨le, gr, pa, hLc, hLs, hl, hw, hv⟩ := layout_eval fp Hm.integer Hm.lmin Hm.lmax omin omax Hm.i0 Hm.i1 F.hmi F.hma
  have H1 := holds_put F N
  have hz := seven_mode m F.seven
  obtain ⟨st, hst1, hst2⟩ := strip_given trailing
  rcases F.hP with hP | hP
  · obtain ⟨D, dd1, dd2⟩ := digits_join H1 n placed hz F.seven F.hP p q d0 d1 Hm.hpq e0 e1 F.ha F.hb F.hab
      (F.order.imp id (fun or => ⟨F.hf, F.hg, F.hh, or⟩))
    obtain ⟨y, U, P, i1, -, i3, i4⟩ := increment_join nu np N hnear given t ht pu pp I hp hstep
    have params : Rounding.«parameters/4» (.map (Term.mapPut (.atom "round_nearest") N E))
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) (termsT t) n =
        .ok (.tuple #[D, y, .atom m]) := by
      rw [parameters_eval H1, dd1, i1, hz]; rfl
    have hres := sci_resolved_eval (n := n) (X := .atom "nil") Hm.significant Hm.smin Hm.smax fe hx fp Hm.fraction
      Hm.fmin Hm.fmax Hm.increment Hm.multiplier hI oc od F.nearest F.prio hN hT hPF hLc (Or.inr ⟨hP, rfl, params⟩)
    have hwd := sci_written_digits_eval Hm F.trailing hst1 n (.tuple #[D, y, .atom m]) (layoutT pr le gr pa) (.atom "nil")
    obtain ⟨W, hW⟩ := sci_written_ok s c k (opt x) D U P y (.atom "nil") n m st pr le gr pa F.seven hs Hm.hk hE dd2 i3 i4
      (Or.inl rfl) hn hpr hl hw hv
    have code := digit_tuple_steps n inplace _ _ _ _ W hres
      (writable_scientific n inplace M xd hx fe D U P y i3 i4 m F.seven _) (by rw [hwd]; exact hW)
    obtain ⟨o, e2, ho, -, -, -, -, op, H2, hr⟩ := resolve_eval a b f g h t false N (.atom m) priority
      (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) n
    simp only [defaultDigits, filled, Bool.false_eq_true, ↓reduceIte] at H2
    have params2 := params
    rw [parameters_congr H1 H2] at params2
    have mem : Term.isMember priority [.atom "more_precision", .atom "less_precision"] = Term.false := by
      rcases hP with rfl | rfl <;> rfl
    have rounding : «scientific_rounding/5» (.map o) (givenT f g h)
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I])
        (.tuple #[termsT t, flagT false]) (.tuple #[n, .integer k, layoutT pr le gr pa]) =
        .ok (.tuple #[.tuple #[D, y, .atom m], .atom "nil"]) := by
      simp [«scientific_rounding/5», Term.getMapKeys_map, op, mem, Lynx.Except.guard, hr, params2, pure, Except.pure,
        bind, Except.bind]
    simp only [«scientific_digits:ensures/5», hn, code, «scientific_written/3», Term.getMapKeys_map, List.mapM_cons,
      List.mapM_nil, Hm.fraction, Hm.integer, Hm.multiplier, Hm.increment, Hm.significant, Hm.fmin, Hm.fmax,
      Hm.lmin, Hm.lmax, Hm.smin, Hm.smax, fp, oc, od, F.min_sd, F.max_sd, F.nearest, F.mode, F.prio, F.min_fd,
      F.max_fd, F.both, F.min_int, F.max_int, F.trailing, Option.pure_def, Option.bind_eq_bind, Option.bind_some,
      Option.getD_some, hN, ho, hI, hT, hPF, hLs, bind, Except.bind]
    simp only [givenT, flagT, Bool.false_eq_true, ↓reduceIte] at rounding
    simp only [rounding, hst2, hW, pure, Except.pure]
    simp [Erlang.erlang.«==/2», equal_self]
  · obtain ⟨du, uu, hu⟩ := terms_given t
    obtain ⟨o', D, y, U, P, x1, ho', hprio, dd2, i3, i4⟩ := prioritised_result s c (opt x) k hs Hm.hk hE a b f g h nu np
      N hnear given (.atom m) m hz F.seven priority F.hP du uu t hu ht false p q d0 d1 Hm.hpq e0 e1 F.ha F.hb F.hab
      F.hf F.hg F.hh F.order pu pp I hp hstep pr le gr pa hpr hl hw hv n hn
    obtain ⟨opts, same, prio⟩ := prioritised_eval a b f g h t false N (.atom m) priority o' ho'
    have congr : ∀ z, Rounding.«parameters/4» opts
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) (termsT t) z =
        Rounding.«parameters/4» (.map (Term.mapPut (.atom "round_nearest") N E))
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) (termsT t) z := by
      intro z
      obtain ⟨o, e2, ho, -, -, -, -, -, H2, hr⟩ := resolve_eval a b f g h t false N (.atom m) priority
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) z
      simp only [defaultDigits, filled, Bool.false_eq_true, ↓reduceIte] at H2
      obtain rfl : o' = .map o := by rw [ho'] at ho; exact Except.ok.inj ho
      rw [← same, hr, parameters_congr H2 H1]
    have codeprio : Rounding.«prioritised_scientific/6» (.map (Term.mapPut (.atom "round_nearest") N E))
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) (termsT t) n (.integer k)
        (layoutT pr le gr pa) = .ok (.tuple #[.tuple #[D, y, .atom m], .integer x1]) := by
      rw [← prio_congr _ _ _ _ _ _ _ congr, ← prio, hprio]
    have hres := sci_resolved_eval (n := n) Hm.significant Hm.smin Hm.smax fe hx fp Hm.fraction
      Hm.fmin Hm.fmax Hm.increment Hm.multiplier hI oc od F.nearest F.prio hN hT hPF hLc (Or.inl ⟨hP, codeprio⟩)
    have hwd := sci_written_digits_eval Hm F.trailing hst1 n (.tuple #[D, y, .atom m]) (layoutT pr le gr pa)
      (.integer x1)
    obtain ⟨W, hW⟩ := sci_written_ok s c k (opt x) D U P y (.integer x1) n m st pr le gr pa F.seven hs Hm.hk hE dd2 i3
      i4 (Or.inr ⟨x1, rfl⟩) hn hpr hl hw hv
    have code := digit_tuple_steps n inplace _ _ _ _ W hres
      (writable_scientific n inplace M xd hx fe D U P y i3 i4 m F.seven _) (by rw [hwd]; exact hW)
    obtain ⟨o, e2, ho, -, -, -, -, op, -, -⟩ := resolve_eval a b f g h t false N (.atom m) priority
      (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I]) n
    obtain rfl : o' = .map o := by rw [ho'] at ho; exact Except.ok.inj ho
    have mem : Term.isMember priority [.atom "more_precision", .atom "less_precision"] = Term.true := by
      rcases hP with rfl | rfl <;> rfl
    have rounding : «scientific_rounding/5» (.map o) (givenT f g h)
        (.tuple #[.tuple #[.integer p, .integer q], .tuple #[.integer d0, .integer d1], I])
        (.tuple #[termsT t, flagT false]) (.tuple #[n, .integer k, layoutT pr le gr pa]) =
        .ok (.tuple #[.tuple #[D, y, .atom m], .integer x1]) := by
      simp [«scientific_rounding/5», Term.getMapKeys_map, op, mem, Lynx.Except.guard, hprio, Term.true]
    simp only [«scientific_digits:ensures/5», hn, code, «scientific_written/3», Term.getMapKeys_map, List.mapM_cons,
      List.mapM_nil, Hm.fraction, Hm.integer, Hm.multiplier, Hm.increment, Hm.significant, Hm.fmin, Hm.fmax,
      Hm.lmin, Hm.lmax, Hm.smin, Hm.smax, fp, oc, od, F.min_sd, F.max_sd, F.nearest, F.mode, F.prio, F.min_fd,
      F.max_fd, F.both, F.min_int, F.max_int, F.trailing, Option.pure_def, Option.bind_eq_bind, Option.bind_some,
      Option.getD_some, hN, ho, hI, hT, hPF, hLs, bind, Except.bind]
    simp only [givenT, flagT, Bool.false_eq_true, ↓reduceIte] at rounding
    simp only [rounding, hst2, hW, pure, Except.pure]
    simp [Erlang.erlang.«==/2», equal_self]

/-- The law `scientific_digits/5`, from its preconditions. -/
theorem scientific_law (sign coef exp pat options : Term)
    (requires : «scientific_digits:requires/5» sign coef exp pat options = .ok Term.true) :
    «scientific_digits:ensures/5» sign coef exp pat options = .ok (.atom "true") := by
  simp only [«scientific_digits:requires/5», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, counted⟩, numeric⟩, placed⟩, given⟩ := requires
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨x, rfl⟩ := count_of _ counted
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  have hin := in_place_of c x nonneg placed
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  obtain ⟨M, Fd, Id, S, k, p, q, dl, dh, imin, imax, vm, xd, pr, rfl, fe, hx, fp, hpr, Hm, fields, currency⟩ :=
    scientific_given_of pat options given
  obtain ⟨E, a, b, f, g, h, mi, ma, v, m, priority, trailing, rfl, F⟩ := fields_of options fields
  obtain ⟨cur, cd, t, oc, od, hT, ht⟩ := currency_given_of E currency
  exact sci_holds s n x hs hin numeric Hm fe hx fp hpr F oc od hT ht

/-- A `Decimal` that is not finite. -/
def special (s : Int) (k : String) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s), (.atom "coef", .atom k),
    (.atom "exp", .integer 0)]

theorem new_special (s : Int) (k : String) (hs : s = 1 ∨ s = -1) (hk : k = "NaN" ∨ k = "inf") :
    Elixir.Decimal.«new/3» (.integer s) (.atom k) (.integer 0) = .ok (special s k) := by
  rcases hs with rfl | rfl <;> rcases hk with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», special, Lynx.Except.andAlso, Lynx.Except.orElse, Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«=:=/2», Term.isMember, Lynx.Except.guard, Lynx.Except.tryWith, pure, Except.pure]

theorem special_tuple (s : Int) (k : String) (hk : k = "NaN" ∨ k = "inf") (pat options : Term) :
    Rounding.«digit_tuple/3» (special s k) pat options = .ok (.tuple #[.atom "ok", special s k, .atom "nil"]) := by
  rcases hk with rfl | rfl <;>
    simp [Rounding.«digit_tuple/3», Rounding.«exact/1», Rounding.«within_decimal_range/1»,
      Rounding.«finite_digits/3», special, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
      Erlang.erlang.«is_binary/1», Erlang.erlang.«is_float/1», Erlang.erlang.«is_integer/1», Term.isMember,
      pure, Except.pure, bind, Except.bind]

theorem sign_of (sign : Term) (h1 : Erlang.erlang.«is_integer/1» sign = .ok Term.true)
    (h2 : Lynx.Except.orElse (Erlang.erlang.«==/2» sign (.integer 1)) (Erlang.erlang.«==/2» sign (.integer (-1))) =
      .ok Term.true) : ∃ s, sign = .integer s ∧ (s = 1 ∨ s = -1) := by
  obtain ⟨s, rfl⟩ := integer_of _ h1
  refine ⟨s, rfl, ?_⟩
  by_cases one : s = 1
  · exact Or.inl one
  · by_cases minus : s = -1
    · exact Or.inr minus
    · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus, Term.true] at h2

theorem special_law (s : Int) (k : String) (hs : s = 1 ∨ s = -1) (hk : k = "NaN" ∨ k = "inf") (pat options : Term) :
    (do
      let n ← Elixir.Decimal.«new/3» (.integer s) (.atom k) (.integer 0)
      let r ← Rounding.«digit_tuple/3» n pat options
      let n' ← Elixir.Decimal.«new/3» (.integer s) (.atom k) (.integer 0)
      Erlang.erlang.«==/2» r (.tuple #[.atom "ok", n', .atom "nil"])) = .ok (.atom "true") := by
  simp [new_special s k hs hk, special_tuple s k hk, Erlang.erlang.«==/2», equal_self, bind, Except.bind]

theorem not_a_number_law (sign pat options : Term)
    (requires : «not_a_number_passed:requires/3» sign pat options = .ok Term.true) :
    «not_a_number_passed:ensures/3» sign pat options = .ok (.atom "true") := by
  simp only [«not_a_number_passed:requires/3», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨s, rfl, hs⟩ := sign_of sign requires.1 requires.2
  exact special_law s "NaN" hs (Or.inl rfl) pat options

theorem infinity_law (sign pat options : Term)
    (requires : «infinity_passed:requires/3» sign pat options = .ok Term.true) :
    «infinity_passed:ensures/3» sign pat options = .ok (.atom "true") := by
  simp only [«infinity_passed:requires/3», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨s, rfl, hs⟩ := sign_of sign requires.1 requires.2
  exact special_law s "inf" hs (Or.inr rfl) pat options

theorem string_law (number pat options : Term)
    (requires : «string_passed:requires/3» number pat options = .ok Term.true) :
    «string_passed:ensures/3» number pat options = .ok (.atom "true") := by
  simp only [«string_passed:requires/3», Erlang.erlang.«is_binary/1»] at requires
  cases number with
  | bitstring bytes last valid =>
    by_cases z : last = 0
    · subst z
      simp [«string_passed:ensures/3», Rounding.«digit_tuple/3», Erlang.erlang.«==/2», equal_self, pure, Except.pure,
        bind, Except.bind]
    · simp [z, Term.true] at requires
  | _ => simp [Term.true] at requires

theorem overflow_law (sign coef exp pat options : Term)
    (requires : «overflow_infinite:requires/5» sign coef exp pat options = .ok Term.true) :
    «overflow_infinite:ensures/5» sign coef exp pat options = .ok (.atom "true") := by
  simp only [«overflow_infinite:requires/5», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, positive⟩, integer_exp⟩, beyond⟩ := requires
  obtain ⟨s, rfl, hs⟩ := sign_of sign integer_sign signed
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  simp [Erlang.erlang.«>/2», gt_decide, Term.compare] at positive
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt positive)
  obtain ⟨w, -, hw⟩ := width_eval n (by omega)
  simp [hw, Erlang.erlang.«+/2», Erlang.erlang.«-/2», Erlang.erlang.«>/2», gt_decide, Term.compare] at beyond
  have cpos : 0 < n := by omega
  have within : Rounding.«within_decimal_range/1» (dec s n e) = .ok (special s "inf") := by
    have hinf := new_special s "inf" hs (Or.inr rfl)
    simp [Rounding.«within_decimal_range/1», dec, Term.getMapKeys, Lynx.Except.guard, Lynx.Except.andAlso,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>/2», gt_decide, cpos, hw, Erlang.erlang.«+/2», Erlang.erlang.«-/2»,
      beyond, hinf, pure, Except.pure, bind, Except.bind]
  have code : Rounding.«digit_tuple/3» (dec s n e) pat options = .ok (.tuple #[.atom "ok", special s "inf", .atom "nil"]) := by
    have := special_tuple s "inf" (Or.inr rfl) pat options
    simp only [Rounding.«digit_tuple/3»] at this ⊢
    simp only [dec] at within ⊢
    simp [Lynx.Except.guard, Erlang.erlang.«is_binary/1», Rounding.«exact/1», Erlang.erlang.«is_float/1», within,
      Rounding.«finite_digits/3», special, Term.getMapKeys, Term.isMember, pure, Except.pure, bind, Except.bind]
  simp [«overflow_infinite:ensures/5», new3_eval s n e hs (by omega), code, new_special s "inf" hs (Or.inr rfl),
    Erlang.erlang.«==/2», equal_self, bind, Except.bind]

theorem mode_default_eq : «mode_or_default/1» = Rounding.«mode/1» := by
  funext x; rfl

/-- `nearest/3` on a `Decimal`, as `nearest_rounded/8` specifies it. -/
theorem nearest_holds (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) (U P Mo Dg Tu : Term)
    (hU : U = .atom "nil" ∨ «step?/2» U P = .ok Term.true) (m : String)
    (hmo : Rounding.«mode/1» Mo = .ok (.atom m)) (hm : Seven m) (t : Option (Int × Int))
    (hterms : «terms/2» Dg Tu = .ok (termsT t)) (ht : ∀ d u, t = some (d, u) → 0 ≤ d ∧ 1 ≤ u) :
    «nearest_rounded:ensures/8» (.integer s) (.integer c) (.integer e) U P Mo Dg Tu = .ok (.atom "true") := by
  obtain ⟨N, hN⟩ : ∃ N, «nearest/2» U P = .ok N := by
    rcases hU with rfl | h
    · exact ⟨_, rfl⟩
    · obtain ⟨I, z, p, hI⟩ := step_of U P h
      refine ⟨I, ?_⟩
      have hg := hI.given
      rw [hI.units] at hg ⊢
      simpa [«nearest/2»] using hg
  obtain ⟨y, U', P', i1, i2, i3, i4⟩ := increment_join U P N hN hU t ht (.integer 0) (.atom "nil")
    (.integer 0) rfl rfl
  obtain ⟨z, p, hI, -⟩ := no_increment_step U' P' y i3 i4
  have hnew := new3_eval s c e hs (by omega)
  have hex := hI.exact
  have hpl := hI.place
  rw [hI.units] at i2
  have hmd : «mode_or_default/1» Mo = .ok (.atom m) := by rw [mode_default_eq]; exact hmo
  by_cases z0 : z = 0
  · subst z0
    simp only [stepT, Int.natAbs_zero, Int.natCast_zero, ↓reduceIte] at hex
    simp only [dec] at hnew
    simp [«nearest_rounded:ensures/8», «nearest_rounded?/4», Rounding.«nearest/3», hnew, hN, hterms, i1, i2,
      hex, hmo, Rounding.«round_to_increment/3», Term.getMapKeys, Erlang.erlang.«==/2», equal_self, Term.compare,
      bind, Except.bind, pure, Except.pure]
  · have hz : ((z.natAbs : Nat) : Int) ≠ 0 := by omega
    simp only [stepT, hz, ↓reduceIte] at hex
    have hinc := increment_holds s c e z.natAbs p m (by omega) hm hs
    have hnew1 := new3_eval 1 z.natAbs p (Or.inl rfl) (by omega)
    simp only [«increment_chooses_multiple:ensures/6», hnew, hnew1, bind, Except.bind] at hinc
    simp only [dec] at hnew hinc
    simp [«nearest_rounded:ensures/8», «nearest_rounded?/4», Rounding.«nearest/3», hnew, hN, hterms, i1, i2,
      hex, hmo, hmd, hpl, Rounding.«round_to_increment/3», Rounding.«to_decimal/1», Term.getMapKeys,
      Erlang.erlang.«==/2», Erlang.erlang.«abs/1», Term.compare, z0, dec, hinc, bind, Except.bind, pure,
      Except.pure]

theorem nearest_law (sign coef exp U P Mo Dg Tu : Term)
    (requires : «nearest_rounded:requires/8» sign coef exp U P Mo Dg Tu = .ok Term.true) :
    «nearest_rounded:ensures/8» sign coef exp U P Mo Dg Tu = .ok (.atom "true") := by
  simp only [«nearest_rounded:requires/8», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, stepped⟩, moded⟩, termed⟩ :=
    requires
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  have hU : U = .atom "nil" ∨ «step?/2» U P = .ok Term.true := by
    by_cases hn : U = .atom "nil"
    · exact Or.inl hn
    · right
      have ne : Erlang.erlang.«==/2» U (.atom "nil") = .ok Term.false := by
        cases U <;> simp_all [Erlang.erlang.«==/2», Term.compare, Term.false]
      simpa [Lynx.Except.orElse, ne, Term.false] using stepped
  obtain ⟨m, hmo, seven⟩ := mode_or_nil Mo moded
  obtain ⟨t, terms_eq, terms_in⟩ := terms_of _ _ termed
  exact nearest_holds s n e hs U P Mo Dg Tu hU m hmo seven t terms_eq terms_in

/-- The first place and magnitude of any `Decimal` with an integer coefficient. -/
theorem place_magnitude (s : Int) (c : Nat) (e : Int) : ∃ M : Int,
    «first_place/1» (dec s c e) = .ok (.integer (M + 1)) ∧ Rounding.«magnitude/1» (dec s c e) = .ok (.integer M) := by
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · exact ⟨0, by simp [«first_place/1», dec, Term.getMapKeys],
      by simp [Rounding.«magnitude/1», dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard]⟩
  · obtain ⟨k, hk, -, -⟩ := coefficient_digits_eval c hc
    have hne : c ≠ 0 := by omega
    refine ⟨1 + k + e - 1, ?_, magnitude_positive s c e (1 + k) (by omega) hk⟩
    simp [«first_place/1», dec, Term.getMapKeys, hk, hne, Erlang.erlang.«+/2»]

theorem compact_places_holds (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) (kind : String)
    (hk : kind = "fraction" ∨ kind = "significant") (a b : Int) (G : Term) :
    «compact_places_kept:ensures/7» (.integer s) (.integer c) (.integer e) (.atom kind) (.integer a)
      (.integer b) G = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  simp only [dec] at hnew
  rcases hk with rfl | rfl
  · by_cases d : b < -e
    · simp [«compact_places_kept:ensures/7», Rounding.«compact_places/2», «places_kept?/3», «asked_places/2»,
        «written_bounds/4», «drops?/2», hnew, Term.getMapKeys, Erlang.erlang.«==/2», equal_self,
        Erlang.erlang.«>/2», Erlang.erlang.«</2», Erlang.erlang.«-/1», Erlang.erlang.«not/1», lt_decide, d,
        Lynx.Except.andAlso, Lynx.Except.orElse, bind, Except.bind, pure, Except.pure] <;> by_cases g : compare b 6176 = Ordering.gt <;> simp [g]
    · simp [«compact_places_kept:ensures/7», Rounding.«compact_places/2», «places_kept?/3», «asked_places/2»,
        «written_bounds/4», «drops?/2», hnew, Term.getMapKeys, Erlang.erlang.«==/2», equal_self,
        Erlang.erlang.«>/2», Erlang.erlang.«</2», Erlang.erlang.«-/1», Erlang.erlang.«not/1», lt_decide, d,
        Lynx.Except.andAlso, Lynx.Except.orElse, bind, Except.bind, pure, Except.pure] <;> by_cases g : compare b 6176 = Ordering.gt <;> simp [g]
  · obtain ⟨M, hf, hm⟩ := place_magnitude s c e
    simp only [dec] at hf hm
    have e1 : a - 1 - M = a - (M + 1) := by omega
    have e2 : b - 1 - M = b - (M + 1) := by omega
    by_cases g : b - (M + 1) > 6176
    · have g' : compare (b - (M + 1)) 6176 = Ordering.gt := by
        rw [Int.compare_eq_gt]; exact g
      simp [«compact_places_kept:ensures/7», Rounding.«compact_places/2», Rounding.«fraction_bounds/3»,
        Rounding.«significant_places/3», Rounding.«increment_places/1», Rounding.«fraction_pair/2», places_eval,
        «places_kept?/3», «asked_places/2», «written_bounds/4», «step_places/2», held_places_eval, «fraction_bounds/2»,
        «given/2», «fraction_defaults/4», hnew, hf, hm, max_eval, e1, e2, Erlang.erlang.«-/2», Erlang.erlang.«==/2»,
        equal_self, Erlang.erlang.«>/2», g', Lynx.Except.andAlso, Lynx.Except.orElse, bind, Except.bind, pure,
        Except.pure]
    · have g' : compare (b - (M + 1)) 6176 ≠ Ordering.gt := by
        rw [ne_eq, Int.compare_eq_gt]; exact g
      have nd : ¬ (b - (M + 1) < -e) → ¬ (held (max (b - (M + 1)) 0) < -e) := by
        intro h; simp only [held]; omega
      by_cases d : b - (M + 1) < -e
      · simp [«compact_places_kept:ensures/7», Rounding.«compact_places/2», Rounding.«fraction_bounds/3»,
          Rounding.«significant_places/3», Rounding.«increment_places/1», Rounding.«fraction_pair/2», places_eval,
          «places_kept?/3», «asked_places/2», «written_bounds/4», «step_places/2», held_places_eval,
          «fraction_bounds/2», «given/2», «fraction_defaults/4», «drops?/2», hnew, hf, hm, max_eval, e1, e2,
          Erlang.erlang.«-/2», Erlang.erlang.«==/2», equal_self, Erlang.erlang.«>/2», g', Erlang.erlang.«</2»,
          Erlang.erlang.«-/1», lt_decide, d, Term.getMapKeys, Lynx.Except.andAlso, Lynx.Except.orElse, bind,
          Except.bind, pure, Except.pure]
      · simp [«compact_places_kept:ensures/7», Rounding.«compact_places/2», Rounding.«fraction_bounds/3»,
          Rounding.«significant_places/3», Rounding.«increment_places/1», Rounding.«fraction_pair/2», places_eval,
          «places_kept?/3», «asked_places/2», «written_bounds/4», «step_places/2», held_places_eval,
          «fraction_bounds/2», «given/2», «fraction_defaults/4», «drops?/2», hnew, hf, hm, max_eval, e1, e2,
          Erlang.erlang.«-/2», Erlang.erlang.«==/2», equal_self, Erlang.erlang.«>/2», g', Erlang.erlang.«</2»,
          Erlang.erlang.«-/1», Erlang.erlang.«not/1», lt_decide, d, nd d, Term.getMapKeys, Lynx.Except.andAlso,
          Lynx.Except.orElse, bind, Except.bind, pure, Except.pure]

theorem compact_places_law (sign coef exp kind minimum maximum given : Term)
    (requires : «compact_places_kept:requires/7» sign coef exp kind minimum maximum given = .ok Term.true) :
    «compact_places_kept:ensures/7» sign coef exp kind minimum maximum given = .ok (.atom "true") := by
  simp only [«compact_places_kept:requires/7», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, kinded⟩, integer_min⟩,
    integer_max⟩, -⟩, -⟩ := requires
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  obtain ⟨a, rfl⟩ := integer_of _ integer_min
  obtain ⟨b, rfl⟩ := integer_of _ integer_max
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  obtain ⟨k, rfl, hk⟩ : ∃ k, kind = .atom k ∧ (k = "fraction" ∨ k = "significant") := by
    cases kind <;> simp [Term.isMember] at kinded ⊢
    exact Classical.or_iff_not_imp_left.mpr kinded
  exact compact_places_holds s n e hs k hk a b given

def unitT (P V : Term) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Localize.Unit"), (.atom "parsed", P), (.atom "value", V)]

/-- `Localize.Unit.Math.round/3` on a unit that is not a mixed one and has a value. -/
theorem unit_round_eval (a : String) (V : Term) (hV : V ≠ .atom "nil") (p : Int) (m : String) (hm : Seven m) :
    Elixir.Localize.Unit.Math.«round/3» (unitT (.atom a) V) (.integer p) (.atom m) =
      (do
        let r ← Elixir.Localize.Unit.Math.«round_value/3» V (.integer p) (.atom m)
        pure (.tuple #[.atom "ok", unitT (.atom a) r])) := by
  have hne : Erlang.erlang.«==/2» V (.atom "nil") = .ok Term.false := by
    cases V <;> simp_all [Erlang.erlang.«==/2», Term.compare, Term.false]
  have hmem : Term.isMember (.atom m) [.atom "down", .atom "half_up", .atom "half_even", .atom "ceiling",
      .atom "floor", .atom "half_down", .atom "up"] = Term.true := by
    rcases hm with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> rfl
  rw [Elixir.Localize.Unit.Math.«round/3»]
  cases hr : Elixir.Localize.Unit.Math.«round_value/3» V (.integer p) (.atom m) <;>
    simp [unitT, Term.getMapKeys, hne, hmem, hr, Lynx.Except.guard, Lynx.Except.tryWith, Lynx.Except.andAlso,
      Erlang.erlang.«not/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«=:=/2», Erlang.erlang.«is_map/1»,
      Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Term.true, Term.false, Term.compare, bind, Except.bind, pure,
      Except.pure]

/-- A `Decimal` that already has fewer places than the most `Localize.Utils.Decimal.round/3` pads to is kept. -/
theorem round_past_padding (s : Int) (c : Nat) (e p : Int) (m : String) (h : e + p > 6178) :
    Elixir.Localize.Utils.Decimal.«round/3» (dec s c e) (.integer p) (.atom m) = .ok (dec s c e) := by
  have g : compare (e + p) 6178 = Ordering.gt := by rw [Int.compare_eq_gt]; exact h
  rw [Elixir.Localize.Utils.Decimal.«round/3»]
  simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard, Lynx.Except.tryWith, Erlang.erlang.«map_get/2»,
    Erlang.erlang.«+/2», Erlang.erlang.«>/2», g, Term.mapLookup, Term.compare, bind, Except.bind, pure, Except.pure]

theorem unit_decimal_holds (a : String) (s : Int) (c : Nat) (e p : Int) (m : String) (hm : Seven m)
    (hs : s = 1 ∨ s = -1) :
    «unit_decimal_rounded:ensures/6» (.atom a) (.integer s) (.integer c) (.integer e) (.integer p) (.atom m) =
      .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  have hV : dec s c e ≠ .atom "nil" := by simp [dec]
  have hu := unit_round_eval a (dec s c e) hV p m hm
  have hrv : Elixir.Localize.Unit.Math.«round_value/3» (dec s c e) (.integer p) (.atom m) =
      Elixir.Localize.Utils.Decimal.«round/3» (dec s c e) (.integer p) (.atom m) := by
    rw [Elixir.Localize.Unit.Math.«round_value/3»]
    simp [dec, Term.getMapKeys]
    all_goals (intro x hx; cases hx)
  rw [hrv] at hu
  by_cases big : e + p > 6178
  · have g : compare (e + p) 6178 = Ordering.gt := by rw [Int.compare_eq_gt]; exact big
    simp [round_past_padding s c e p m big, bind, Except.bind, pure, Except.pure] at hu
    simp only [dec] at hu hnew
    have huo : «unit_of/2» (.atom a) (.map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
        (.atom "coef", .integer c), (.atom "exp", .integer e)]) = .ok (unitT (.atom a) (.map [(.atom "__struct__",
        .atom "Elixir.Decimal"), (.atom "sign", .integer s), (.atom "coef", .integer c), (.atom "exp", .integer e)])) :=
      rfl
    simp only [«unit_decimal_rounded:ensures/6», hnew, huo, hu, bind, Except.bind]
    simp [unitT, «unit_rounded?/5», Term.getMapKeys, Erlang.erlang.«+/2», Erlang.erlang.«>/2», g,
      Erlang.erlang.«==/2», equal_self, Lynx.Except.andAlso, hnew, bind, Except.bind, pure, Except.pure]
  · have g : compare (e + p) 6178 ≠ Ordering.gt := by rw [ne_eq, Int.compare_eq_gt]; exact big
    have hr := round_holds s c e p m hm hs (by omega)
    simp only [«round_chooses_neighbour:ensures/5», hnew, bind, Except.bind] at hr
    simp only [dec] at hu hnew hr
    cases hR : Elixir.Localize.Utils.Decimal.«round/3» (.map [(.atom "__struct__", .atom "Elixir.Decimal"),
        (.atom "sign", .integer s), (.atom "coef", .integer c), (.atom "exp", .integer e)]) (.integer p) (.atom m) with
    | error x => simp [hR] at hr
    | ok R =>
      simp only [hR, bind, Except.bind, pure, Except.pure] at hr hu
      have huo : «unit_of/2» (.atom a) (.map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s),
          (.atom "coef", .integer c), (.atom "exp", .integer e)]) = .ok (unitT (.atom a) (.map [(.atom "__struct__",
          .atom "Elixir.Decimal"), (.atom "sign", .integer s), (.atom "coef", .integer c), (.atom "exp", .integer e)])) :=
        rfl
      simp only [«unit_decimal_rounded:ensures/6», hnew, huo, hu, bind, Except.bind]
      simp [unitT, «unit_rounded?/5», Term.getMapKeys, Erlang.erlang.«+/2», Erlang.erlang.«>/2», g,
        Erlang.erlang.«==/2», equal_self, Lynx.Except.andAlso, hr, pure, Except.pure]

theorem unit_integer_holds (a : String) (z p : Int) (m : String) (hm : Seven m) :
    «unit_integer_rounded:ensures/4» (.atom a) (.integer z) (.integer p) (.atom m) = .ok (.atom "true") := by
  have hu := unit_round_eval a (.integer z) (by simp) p m hm
  have hrv : Elixir.Localize.Unit.Math.«round_value/3» (.integer z) (.integer p) (.atom m) =
      Elixir.Localize.Utils.Math.«round/3» (.integer z) (.integer p) (.atom m) := by
    rw [Elixir.Localize.Unit.Math.«round_value/3»]
    simp [Term.getMapKeys]
  rw [hrv] at hu
  have hr := integer_round_holds z p m hm
  simp only [«integer_round_chooses_neighbour:ensures/3», bind, Except.bind] at hr
  cases hR : Elixir.Localize.Utils.Math.«round/3» (.integer z) (.integer p) (.atom m) with
  | error x => simp [hR] at hr
  | ok R =>
    simp only [hR, bind, Except.bind, pure, Except.pure] at hr hu
    have huo : «unit_of/2» (.atom a) (.integer z) = .ok (unitT (.atom a) (.integer z)) := rfl
    simp only [«unit_integer_rounded:ensures/4», huo, hu, bind, Except.bind]
    simp [unitT, «integer_unit_rounded?/5», Term.getMapKeys, Erlang.erlang.«==/2», equal_self,
      Lynx.Except.andAlso, hr, pure, Except.pure]

theorem unit_decimal_law (parsed sign coef exp places mode : Term)
    (requires : «unit_decimal_rounded:requires/6» parsed sign coef exp places mode = .ok Term.true) :
    «unit_decimal_rounded:ensures/6» parsed sign coef exp places mode = .ok (.atom "true") := by
  simp only [«unit_decimal_rounded:requires/6», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨⟨⟨atom_parsed, integer_sign⟩, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_places⟩, moded⟩ :=
    requires
  obtain ⟨a, rfl⟩ : ∃ a, parsed = .atom a := by
    cases parsed <;> simp [Erlang.erlang.«is_atom/1», Term.false] at atom_parsed ⊢
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  obtain ⟨p, rfl⟩ := integer_of _ integer_places
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
  exact unit_decimal_holds a s n e p m named hs

theorem unit_integer_law (parsed number places mode : Term)
    (requires : «unit_integer_rounded:requires/4» parsed number places mode = .ok Term.true) :
    «unit_integer_rounded:ensures/4» parsed number places mode = .ok (.atom "true") := by
  simp only [«unit_integer_rounded:requires/4», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨atom_parsed, integer_number⟩, integer_places⟩, moded⟩ := requires
  obtain ⟨a, rfl⟩ : ∃ a, parsed = .atom a := by
    cases parsed <;> simp [Erlang.erlang.«is_atom/1», Term.false] at atom_parsed ⊢
  obtain ⟨z, rfl⟩ := integer_of _ integer_number
  obtain ⟨p, rfl⟩ := integer_of _ integer_places
  obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
  exact unit_integer_holds a z p m named

/-- The integer part step on a finite `Decimal`, and the specification's reading of the same rounding. -/
theorem integer_part_eval (a : String) (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) (m : String)
    (hm : Seven m) :
    ∃ R : Int, Elixir.Localize.Unit.Math.«integer_part/2» (dec s c e) (.atom m) = .ok (.integer R) ∧
      «whole_rounded?/4» (.tuple #[.atom "ok", unitT (.atom a) (.integer R)]) (.atom a)
        (.tuple #[.integer s, .integer c, .integer e]) (.atom m) = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  simp only [dec] at hnew
  by_cases big : e > 6178
  · have hr := round_past_padding s c e 0 m (by omega)
    obtain ⟨k, hk⟩ : ∃ k : Nat, e = k := ⟨e.toNat, by omega⟩
    subst hk
    have hp := pow_ten k
    have g : compare (k : Int) 6178 = Ordering.gt := by rw [Int.compare_eq_gt]; exact big
    simp only [dec] at hr
    refine ⟨s * c * 10 ^ k, ?_, ?_⟩
    · simp [Elixir.Localize.Unit.Math.«integer_part/2», dec, hr, Term.getMapKeys, hp, Erlang.erlang.«*/2», bind,
        Except.bind, pure, Except.pure]
    · simp [«whole_rounded?/4», unitT, hnew, hr, Term.getMapKeys, hp, g, Erlang.erlang.«*/2», Erlang.erlang.«>/2»,
        Erlang.erlang.«==/2», equal_self, Lynx.Except.andAlso, bind, Except.bind, pure, Except.pure]
  · have hr := round_eval s c e 0 m hm hs (by omega)
    have hh := round_holds s c e 0 m hm hs (by omega)
    simp only [«round_chooses_neighbour:ensures/5», hnew, bind, Except.bind] at hh
    simp only [dec, Int.neg_zero] at hr hh
    simp only [hr] at hh
    have hp : Elixir.Integer.«pow/2» (.integer 10) (.integer 0) = .ok (.integer 1) := by simpa using pow_ten 0
    have g : compare e 6178 ≠ Ordering.gt := by rw [ne_eq, Int.compare_eq_gt]; exact big
    refine ⟨s * roundedCoef m s c e 0, ?_, ?_⟩
    · simp [Elixir.Localize.Unit.Math.«integer_part/2», dec, hr, Term.getMapKeys, hp, Erlang.erlang.«*/2», bind,
        Except.bind, pure, Except.pure]
    · simp [«whole_rounded?/4», unitT, hnew, hr, hh, Term.getMapKeys, hp, g, Erlang.erlang.«*/2»,
        Erlang.erlang.«>/2», Erlang.erlang.«==/2», equal_self, Lynx.Except.andAlso, bind, Except.bind, pure,
        Except.pure]

theorem unit_ceil_holds (a : String) (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) :
    «unit_ceil_whole:ensures/4» (.atom a) (.integer s) (.integer c) (.integer e) = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  obtain ⟨R, hR, hw⟩ := integer_part_eval a s c e hs "ceiling" (by simp [Seven])
  have hv : Elixir.Localize.Unit.Math.«ceil_value/1» (dec s c e) = .ok (.integer R) := by
    rw [Elixir.Localize.Unit.Math.«ceil_value/1»]
    simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard] at hR ⊢
    all_goals first | exact hR | (intro x hx; cases hx)
  have hu : Elixir.Localize.Unit.Math.«ceil/1» (unitT (.atom a) (dec s c e)) =
      .ok (.tuple #[.atom "ok", unitT (.atom a) (.integer R)]) := by
    rw [Elixir.Localize.Unit.Math.«ceil/1»]
    simp only [dec] at hv
    simp [unitT, dec, Term.getMapKeys, hv, Lynx.Except.guard, Erlang.erlang.«/=/2», Erlang.erlang.«is_map/1»,
      Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Term.compare, bind, Except.bind, pure, Except.pure]
  have huo : «unit_of/2» (.atom a) (dec s c e) = .ok (unitT (.atom a) (dec s c e)) := rfl
  simp only [dec] at hnew huo hu
  simp only [«unit_ceil_whole:ensures/4», hnew, huo, hu, bind, Except.bind]
  exact hw

theorem unit_whole_law_ceil (parsed sign coef exp : Term)
    (requires : «unit_ceil_whole:requires/4» parsed sign coef exp = .ok Term.true) :
    «unit_ceil_whole:ensures/4» parsed sign coef exp = .ok (.atom "true") := by
  simp only [«unit_ceil_whole:requires/4», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨atom_parsed, integer_sign⟩, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩ := requires
  obtain ⟨a, rfl⟩ : ∃ a, parsed = .atom a := by
    cases parsed <;> simp [Erlang.erlang.«is_atom/1», Term.false] at atom_parsed ⊢
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  exact unit_ceil_holds a s n e hs

theorem unit_floor_holds (a : String) (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) :
    «unit_floor_whole:ensures/4» (.atom a) (.integer s) (.integer c) (.integer e) = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  obtain ⟨R, hR, hw⟩ := integer_part_eval a s c e hs "floor" (by simp [Seven])
  have hv : Elixir.Localize.Unit.Math.«floor_value/1» (dec s c e) = .ok (.integer R) := by
    rw [Elixir.Localize.Unit.Math.«floor_value/1»]
    simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard] at hR ⊢
    all_goals first | exact hR | (intro x hx; cases hx)
  have hu : Elixir.Localize.Unit.Math.«floor/1» (unitT (.atom a) (dec s c e)) =
      .ok (.tuple #[.atom "ok", unitT (.atom a) (.integer R)]) := by
    rw [Elixir.Localize.Unit.Math.«floor/1»]
    simp only [dec] at hv
    simp [unitT, dec, Term.getMapKeys, hv, Lynx.Except.guard, Erlang.erlang.«/=/2», Erlang.erlang.«is_map/1»,
      Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Term.compare, bind, Except.bind, pure, Except.pure]
  have huo : «unit_of/2» (.atom a) (dec s c e) = .ok (unitT (.atom a) (dec s c e)) := rfl
  simp only [dec] at hnew huo hu
  simp only [«unit_floor_whole:ensures/4», hnew, huo, hu, bind, Except.bind]
  exact hw

theorem unit_whole_law_floor (parsed sign coef exp : Term)
    (requires : «unit_floor_whole:requires/4» parsed sign coef exp = .ok Term.true) :
    «unit_floor_whole:ensures/4» parsed sign coef exp = .ok (.atom "true") := by
  simp only [«unit_floor_whole:requires/4», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨atom_parsed, integer_sign⟩, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩ := requires
  obtain ⟨a, rfl⟩ : ∃ a, parsed = .atom a := by
    cases parsed <;> simp [Erlang.erlang.«is_atom/1», Term.false] at atom_parsed ⊢
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  exact unit_floor_holds a s n e hs

theorem unit_trunc_holds (a : String) (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) :
    «unit_trunc_whole:ensures/4» (.atom a) (.integer s) (.integer c) (.integer e) = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  obtain ⟨R, hR, hw⟩ := integer_part_eval a s c e hs "down" (by simp [Seven])
  have hv : Elixir.Localize.Unit.Math.«trunc_value/1» (dec s c e) = .ok (.integer R) := by
    rw [Elixir.Localize.Unit.Math.«trunc_value/1»]
    simp [dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard] at hR ⊢
    all_goals first | exact hR | (intro x hx; cases hx)
  have hu : Elixir.Localize.Unit.Math.«trunc/1» (unitT (.atom a) (dec s c e)) =
      .ok (.tuple #[.atom "ok", unitT (.atom a) (.integer R)]) := by
    rw [Elixir.Localize.Unit.Math.«trunc/1»]
    simp only [dec] at hv
    simp [unitT, dec, Term.getMapKeys, hv, Lynx.Except.guard, Erlang.erlang.«/=/2», Erlang.erlang.«is_map/1»,
      Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, Term.compare, bind, Except.bind, pure, Except.pure]
  have huo : «unit_of/2» (.atom a) (dec s c e) = .ok (unitT (.atom a) (dec s c e)) := rfl
  simp only [dec] at hnew huo hu
  simp only [«unit_trunc_whole:ensures/4», hnew, huo, hu, bind, Except.bind]
  exact hw

theorem unit_whole_law_trunc (parsed sign coef exp : Term)
    (requires : «unit_trunc_whole:requires/4» parsed sign coef exp = .ok Term.true) :
    «unit_trunc_whole:ensures/4» parsed sign coef exp = .ok (.atom "true") := by
  simp only [«unit_trunc_whole:requires/4», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨⟨atom_parsed, integer_sign⟩, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩ := requires
  obtain ⟨a, rfl⟩ : ∃ a, parsed = .atom a := by
    cases parsed <;> simp [Erlang.erlang.«is_atom/1», Term.false] at atom_parsed ⊢
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  exact unit_trunc_holds a s n e hs

/-- `NumberConcept.whole/1` on a finite `Decimal` is `Unit.Math`'s integer part rounded toward zero. -/
theorem concept_whole_eq (s : Int) (c : Nat) (e : Int) :
    Elixir.Localize.Inflection.NumberConcept.«whole/1» (dec s c e) =
      Elixir.Localize.Unit.Math.«integer_part/2» (dec s c e) (.atom "down") := by
  simp [Elixir.Localize.Inflection.NumberConcept.«whole/1», Elixir.Localize.Unit.Math.«integer_part/2», dec,
    Term.getMapKeys, Term.isMember, Lynx.Except.guard]
  all_goals first | rfl | (intro x hx; cases hx)

theorem concept_whole_holds (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) :
    «concept_whole_truncated:ensures/3» (.integer s) (.integer c) (.integer e) = .ok (.atom "true") := by
  have hnew := new3_eval s c e hs (by omega)
  obtain ⟨R, hR, hw⟩ := integer_part_eval "whole" s c e hs "down" (by simp [Seven])
  have hv : Elixir.Localize.Inflection.NumberConcept.«whole/1» (dec s c e) = .ok (.integer R) := by
    rw [concept_whole_eq]; exact hR
  have huo : «unit_of/2» (.atom "whole") (.integer R) = .ok (unitT (.atom "whole") (.integer R)) := rfl
  simp only [dec] at hnew hv
  simp only [«concept_whole_truncated:ensures/3», hnew, hv, huo, bind, Except.bind, pure, Except.pure]
  exact hw

theorem concept_whole_law (sign coef exp : Term)
    (requires : «concept_whole_truncated:requires/3» sign coef exp = .ok Term.true) :
    «concept_whole_truncated:ensures/3» sign coef exp = .ok (.atom "true") := by
  simp only [«concept_whole_truncated:requires/3», Term.true, Lynx.Except.andAlso_eq_true] at requires
  obtain ⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩ := requires
  obtain ⟨s, rfl⟩ := integer_of _ integer_sign
  obtain ⟨c, rfl⟩ := integer_of _ integer_coef
  obtain ⟨e, rfl⟩ := integer_of _ integer_exp
  have hs : s = 1 ∨ s = -1 := by
    by_cases one : s = 1
    · exact Or.inl one
    · by_cases minus : s = -1
      · exact Or.inr minus
      · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
  simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
  exact concept_whole_holds s n e hs

end Elixir.Localize.Utils.DecimalLawsTest