module

public import CompactRounding
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `compact_rounded/12`: the digits of a compact mantissa, and the number rounded once, with its rule
chosen again for the rounded number.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- The two significant digits an integer is given in compact notation, in the code and the specification. -/
theorem second_digit_eval (s : Int) (c : Nat) (e : Int) : ∃ x : Int, 0 ≤ x ∧
    Rounding.«two_digit_places/1» (dec s c e) = .ok (.integer x) ∧
    «second_digit/1» (dec s c e) = .ok (.integer x) := by
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · exact ⟨0, by omega, by simp [Rounding.«two_digit_places/1», dec, Term.getMapKeys],
      by simp [«second_digit/1», dec, Term.getMapKeys]⟩
  · obtain ⟨k, hk, -, -⟩ := coefficient_digits_eval c hc
    have hne : c ≠ 0 := by omega
    have hm := magnitude_positive s c e (1 + k) (by omega) hk
    have hf : «first_place/1» (dec s c e) = .ok (.integer (1 + k + e)) := by
      simp [«first_place/1», dec, Term.getMapKeys, hk, hne, Erlang.erlang.«+/2»]
    simp only [dec] at hm hf
    refine ⟨max 0 (1 - (1 + k + e - 1)), by omega, ?_, ?_⟩
    · simp [Rounding.«two_digit_places/1», dec, Term.getMapKeys, hne, hm, Erlang.erlang.«-/2», max_eval]
    · simp [«second_digit/1», dec, Term.getMapKeys, hne, hf, Erlang.erlang.«-/2», max_eval,
        show 2 - (1 + (k : Int) + e) = 1 - (1 + k + e - 1) by omega]

theorem compact_digits_eval {l : List (Term × Term)} {a b f g h : Option Int} {N mode : Term} {m : String}
    {priority : Term} (H : Holds l a b f g h N mode priority) (hz : Rounding.«mode/1» mode = .ok (.atom m))
    (hm : Seven m) (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision"))
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨ Ordered f g h)
    (s : Int) (hs : s = 1 ∨ s = -1) (c : Nat) (e : Int) :
    ∃ D, Rounding.«compact_digits/2» (.map l) (dec s c e) = .ok D ∧
      «compact_digits/2» (.map l) (dec s c e) = .ok D ∧ «rounding_digits?/1» D = .ok (.atom "true") := by
  have h1 := H.min_sd; have h2 := H.max_sd; have h3 := H.priority
  have h4 := H.min_fd; have h5 := H.max_fd; have h6 := H.both
  obtain ⟨D, d1, d2⟩ := digits_join H (dec s c e) (placed_decimal s c e hs) hz hm hP 0 0 0 3 (Or.inl ⟨rfl, rfl⟩)
    (by omega) (by omega) ha hb hab order
  obtain ⟨i, hi, -⟩ := options_increment_eval N (.integer 0) none (by simp)
  have hp := parameters_eval H (.tuple #[.integer 0, .integer 0]) (.tuple #[.integer 0, .integer 3]) (.integer 0)
    (.atom "nil") (dec s c e)
  rw [d1, show Rounding.«increment/3» N (.atom "nil") (.integer 0) = .ok i from hi, hz] at hp
  simp only [bind, Except.bind, pure, Except.pure] at hp
  by_cases given : a = none ∧ b = none ∧ f = none ∧ g = none ∧ h = none ∧
      (priority = .atom "nil" ∨ priority = .atom "auto")
  · obtain ⟨rfl, rfl, rfl, rfl, rfl, hP⟩ := given
    obtain ⟨x, x0, x1, x2⟩ := second_digit_eval s c e
    refine ⟨fractionT 0 x (givenT none none none), ?_, ?_, rounding_fraction 0 x none none none (by omega) x0
      ⟨by simp, by simp, by simp, by simp⟩⟩
    all_goals
      simp only [opt] at h1 h2 h4 h5 h6
      rcases hP with rfl | rfl <;>
        simp [Rounding.«compact_digits/2», «compact_digits/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h1, h2,
          h3, h4, h5, h6, x1, x2, fractionT, givenT, opt, Term.isMember, Lynx.Except.guard, Lynx.Except.tryWith,
          Erlang.erlang.«=:=/2», Term.true, Term.false, pure, Except.pure, bind, Except.bind]
  · refine ⟨D, ?_, ?_, d2⟩
    all_goals
      simp only [dec] at d1 hp ⊢
      rcases a with _ | a <;> rcases b with _ | b <;> rcases f with _ | f <;> rcases g with _ | g <;>
        rcases h with _ | h <;> simp only [opt] at h1 h2 h4 h5 h6 <;>
        first
        | (simp [Rounding.«compact_digits/2», «compact_digits/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h1,
            h2, h3, h4, h5, h6, d1, hp, pure, Except.pure, bind, Except.bind]; done)
        | (have hP := hP.resolve_left (by simpa using given)
           rcases hP with rfl | rfl <;>
           simp [Rounding.«compact_digits/2», «compact_digits/2», Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, h1,
            h2, h3, h4, h5, h6, d1, hp, Term.isMember, Lynx.Except.guard, Lynx.Except.tryWith,
            Erlang.erlang.«=:=/2», Term.true, Term.false, pure, Except.pure, bind, Except.bind])

theorem ten_to_any (x : Int) : «ten_to/1» (.integer x) = .ok (.integer ((10 : Int) ^ x.toNat)) := by
  by_cases h : 0 ≤ x
  · have := ten_to_power x.toNat
    rwa [Int.toNat_of_nonneg h] at this
  · rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», gt_decide, Lynx.Except.guard, show ¬ 0 < x by omega, show x.toNat = 0 by omega]

/-- Two ways to write one number, divided alike, are the same number. -/
theorem same_rep (s : Int) {R p : Int} {r r' : Nat} {e e' : Int} (h : Rep R p r e) (h' : Rep R p r' e') (t : Int) :
    «same_number?/2» (dec s r (e + t)) (dec s r' (e' + t)) = .ok (.atom "true") := by
  obtain ⟨j, h1, rfl⟩ := h
  obtain ⟨j', h1', rfl⟩ := h'
  have key : (r : Int) * 10 ^ (-p + j + t - (-p + j' + t)).toNat = r' * 10 ^ (-p + j' + t - (-p + j + t)).toNat := by
    rcases Nat.le_total j j' with le | le
    · apply Int.eq_of_mul_eq_mul_right (Int.ne_of_gt (ten_pos j))
      rw [Int.mul_assoc, Int.mul_assoc, ← Int.pow_add, ← Int.pow_add,
        show (-p + (j : Int) + t - (-p + j' + t)).toNat + j = j by omega,
        show (-p + (j' : Int) + t - (-p + j + t)).toNat + j = j' by omega, h1, h1']
    · apply Int.eq_of_mul_eq_mul_right (Int.ne_of_gt (ten_pos j'))
      rw [Int.mul_assoc, Int.mul_assoc, ← Int.pow_add, ← Int.pow_add,
        show (-p + (j : Int) + t - (-p + j' + t)).toNat + j' = j by omega,
        show (-p + (j' : Int) + t - (-p + j + t)).toNat + j' = j' by omega, h1, h1']
  simp [«same_number?/2», dec, Term.getMapKeys, Erlang.erlang.«==/2», Term.compare, Lynx.Except.andAlso,
    Erlang.erlang.«-/2», Erlang.erlang.«*/2», ten_to_any, key]

theorem shift_any (s : Int) (c : Nat) (e x : Int) :
    Rounding.«shift/2» (dec s c e) (.integer x) = .ok (dec s c (e + x)) := by
  simp [Rounding.«shift/2», dec, Term.getMapKeys, Term.isMember, Lynx.Except.guard, Erlang.erlang.«+/2»,
    Erlang.erlang.«is_map/1», Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]

theorem mantissa_at (s : Int) (hs : s = 1 ∨ s = -1) (c : Nat) (e x : Int) :
    «mantissa/2» (dec s c e) (.integer x) = .ok (dec s c (e - x)) := by
  have := new3_eval s c (e - x) hs (by omega)
  simp [«mantissa/2», dec, Term.getMapKeys, Erlang.erlang.«-/2»] at this ⊢
  exact this

/-- The place of the first digit of a number with a coefficient of `w` digits. -/
theorem first_at (s : Int) (c : Nat) (e w : Int) (hc : 0 < c) (hw : «coefficient_digits/1» (.integer c) = .ok (.integer w)) :
    «first_place/1» (dec s c e) = .ok (.integer (w + e)) ∧
      Rounding.«magnitude/1» (dec s c e) = .ok (.integer (w + e - 1)) := by
  have hne : c ≠ 0 := by omega
  exact ⟨by simp [«first_place/1», dec, Term.getMapKeys, hw, hne, Erlang.erlang.«+/2»],
    magnitude_positive s c e w (by omega) hw⟩

theorem not_dropped (s : Int) (c : Nat) (e P : Int) (h : -e ≤ P) :
    «drops?/2» (dec s c e) (.integer P) = .ok (.atom "false") := by
  simp [«drops?/2», dec, Term.getMapKeys, Erlang.erlang.«-/1», Erlang.erlang.«</2», lt_decide, show ¬ P < -e by omega]

/-- The digits chosen for one digit followed by zeros leave nothing to round. -/
theorem one_asked (D : Term) (hD : «rounding_digits?/1» D = .ok (.atom "true")) (s e : Int) (he : 0 ≤ e) :
    ∃ P, «asked_places/2» D (dec s (1 : Nat) e) = .ok (.integer P) ∧ -e ≤ P := by
  obtain ⟨N, fraction, lo, hi, f, g, h, ⟨rfl, -, low, high, -, -, -, -⟩⟩ := mantissa_digits_of D hD
  have w1 := width_of 1 0 (by simp) (by simp)
  have first : «first_place/1» (dec s 1 e) = .ok (.integer (1 + e)) := (first_at s 1 e 1 (by omega) (by simpa using w1)).1
  cases fraction <;> simp at low
  · exact ⟨hi - (1 + e), by simp [«asked_places/2», digitsT, significantT, first, Erlang.erlang.«-/2»], by omega⟩
  · exact ⟨hi, by simp [«asked_places/2», digitsT, fractionT], by omega⟩

theorem rounding_mode_key (l : List (Term × Term)) (mode : Term)
    (hl : Term.mapLookup l (.atom "rounding_mode") = some mode) :
    Term.getMapKeys [.atom "rounding_mode"] (.map l) = [mode] := by
  simp [Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, hl]

/-- The code's steps for a number other than zero, over what they return. -/
theorem compact_code (l : List (Term × Term)) (mode z V rules D W pat r : Term) (s : Int) (c : Nat) (e M k : Int)
    (hc : c ≠ 0) (hl : Term.mapLookup l (.atom "rounding_mode") = some mode) (hV : V = dec s c e)
    (h1 : Rounding.«magnitude/1» V = .ok (.integer M))
    (h2 : Rounding.«compact_rule/3» rules (.integer M) (.tuple #[.integer 0, .atom "nil"]) =
      .ok (.tuple #[.integer k, pat]))
    (h3 : Rounding.«shift/2» V (.integer (-k)) = .ok W) (h4 : Rounding.«compact_digits/2» (.map l) W = .ok D)
    (h5 : Rounding.«mode/1» mode = .ok z) (h6 : Rounding.«round_to_digits/3» W D z = .ok r) :
    Rounding.«compact/3» V rules (.map l) =
      Rounding.«carry/6» r (.tuple #[.integer k, pat]) D W rules (.map l) := by
  subst hV
  have key := rounding_mode_key l mode hl
  unfold Rounding.«compact/3»
  simp only [dec, key] at h1 h3 ⊢
  simp [Term.getMapKeys, Term.isMember, Lynx.Except.guard, hc, h1, h2, h3, h4, h5, h6,
    Erlang.erlang.«-/1», bind, Except.bind, pure, Except.pure]

/-- The specification's steps for a number other than zero, over what they return. -/
theorem compact_specification (l : List (Term × Term)) (mode z V rules D W pat r m' pat' D' P : Term) (s : Int) (c : Nat)
    (e : Int) (L k : Term) (hc : c ≠ 0) (hl : Term.mapLookup l (.atom "rounding_mode") = some mode) (hV : V = dec s c e)
    (h1 : «first_place/1» V = .ok L) (h2 : «rule_at/2» rules L = .ok (.tuple #[k, pat]))
    (h3 : «mantissa/2» V k = .ok W) (h4 : «compact_digits/2» (.map l) W = .ok D)
    (h5 : «mode_or_default/1» mode = .ok z) (h6 : «asked_places/2» D W = .ok P)
    (h7 : «once/3» W P z = .ok r) (h8 : «once?/4» r W P z = .ok (.atom "true"))
    (h9 : «rounding_digits?/1» D' = .ok (.atom "true")) :
    «compacted?/4» (.tuple #[m', pat', D']) V rules (.map l) =
      «carried?/6» (.tuple #[m', pat', D']) (.tuple #[W, pat, D]) r k rules (.map l) := by
  subst hV
  have key := rounding_mode_key l mode hl
  unfold «compacted?/4»
  simp only [dec, key] at h1 h3 ⊢
  simp [Term.getMapKeys, hc, h1, h2, h3, h4, h5, h6, h7, h8, h9, Lynx.Except.andAlso, bind, Except.bind, pure, Except.pure]

/-- A mantissa rounded to zero keeps its rule. -/
theorem carry_zero (s e k : Int) (pat D W rules O : Term) :
    Rounding.«carry/6» (dec s 0 e) (.tuple #[.integer k, pat]) D W rules O = .ok (.tuple #[W, pat, D]) ∧
      ∀ (e' : Int), «carried?/6» (.tuple #[W, pat, D]) (.tuple #[W, pat, D]) (dec s 0 e') (.integer k) rules O =
        .ok (.atom "true") := by
  refine ⟨by simp [Rounding.«carry/6», dec, Term.getMapKeys], fun e' => ?_⟩
  simp [«carried?/6», dec, Term.getMapKeys, equal_self]

/-- A mantissa rounded to anything else has the rule for the rounded number: unchanged, its digits are the ones it
was rounded by. -/
theorem carry_same (s e e' k L : Int) (c c' : Nat) (pat pat' D W rules O P : Term) (hc : c ≠ 0) (hc' : c' ≠ 0)
    (h1 : Rounding.«magnitude/1» (dec s c e) = .ok (.integer (L - 1)))
    (h2 : Rounding.«compact_rule/3» rules (.integer (L + k - 1)) (.tuple #[.integer 0, .atom "nil"]) =
      .ok (.tuple #[.integer k, pat']))
    (h3 : «first_place/1» (dec s c' e') = .ok (.integer L))
    (h4 : «rule_at/2» rules (.integer (L + k)) = .ok (.tuple #[.integer k, pat']))
    (h5 : «mantissa/2» (dec s c' e') (.integer 0) = .ok (dec s c' e'))
    (h6 : «same_number?/2» (dec s c e) (dec s c' e') = .ok (.atom "true"))
    (h7 : «asked_places/2» D (dec s c e) = .ok P) (h8 : «drops?/2» (dec s c e) P = .ok (.atom "false")) :
    Rounding.«carry/6» (dec s c e) (.tuple #[.integer k, pat]) D W rules O = .ok (.tuple #[dec s c e, pat', D]) ∧
      «carried?/6» (.tuple #[dec s c e, pat', D]) (.tuple #[W, pat, D]) (dec s c' e') (.integer k) rules O =
        .ok (.atom "true") := by
  rw [show L + k - 1 = L - 1 + k by omega] at h2
  simp only [dec] at *
  constructor
  · simp [Rounding.«carry/6», Term.getMapKeys, hc, h1, h2, Erlang.erlang.«+/2», Erlang.erlang.«=:=/2», Term.true,
      Lynx.Except.guard, bind, Except.bind]
  · simp [«carried?/6», Term.getMapKeys, hc', h3, h4, h5, h6, h7, h8, Erlang.erlang.«+/2», Erlang.erlang.«-/2», equal_self,
      «carried_digits/4», Lynx.Except.andAlso, Erlang.erlang.«not/1», bind, Except.bind, pure, Except.pure]

/-- Changed, the mantissa is divided again and has the digits chosen for it. -/
theorem carry_changed (s e e' k k' L : Int) (c c' : Nat) (pat pat' D D' W T R R' rules O P : Term) (hc : c ≠ 0)
    (hc' : c' ≠ 0) (hk : k' ≠ k) (h1 : Rounding.«magnitude/1» (dec s c e) = .ok (.integer (L - 1)))
    (h2 : Rounding.«compact_rule/3» rules (.integer (L + k - 1)) (.tuple #[.integer 0, .atom "nil"]) =
      .ok (.tuple #[.integer k', pat']))
    (s1 : Rounding.«shift/2» (dec s c e) (.integer (k - k')) = .ok T) (s2 : «reduce/1» T = .ok R)
    (s3 : Rounding.«compact_digits/2» O R = .ok D') (s4 : «compact_digits/2» O R = .ok D')
    (h3 : «first_place/1» (dec s c' e') = .ok (.integer L))
    (h4 : «rule_at/2» rules (.integer (L + k)) = .ok (.tuple #[.integer k', pat']))
    (h5 : «mantissa/2» (dec s c' e') (.integer (k' - k)) = .ok R')
    (h6 : «same_number?/2» R R' = .ok (.atom "true"))
    (h7 : «asked_places/2» D' R = .ok P) (h8 : «drops?/2» R P = .ok (.atom "false")) :
    Rounding.«carry/6» (dec s c e) (.tuple #[.integer k, pat]) D W rules O = .ok (.tuple #[R, pat', D']) ∧
      «carried?/6» (.tuple #[R, pat', D']) (.tuple #[W, pat, D]) (dec s c' e') (.integer k) rules O =
        .ok (.atom "true") := by
  rw [show L + k - 1 = L - 1 + k by omega] at h2
  simp only [dec] at *
  constructor
  · simp [Rounding.«carry/6», Term.getMapKeys, hc, h1, h2, s1, s2, s3, hk, Erlang.erlang.«+/2», Erlang.erlang.«-/2»,
      Erlang.erlang.«=:=/2», Term.true, Term.false, Lynx.Except.guard, bind, Except.bind, pure, Except.pure]
  · have ne : Erlang.erlang.«==/2» (.integer k') (.integer k) = .ok (.atom "false") := by
      simp [Erlang.erlang.«==/2», Term.compare, hk]
    simp [«carried?/6», Term.getMapKeys, hc', h3, h4, h5, h6, h7, h8, s4, ne, Erlang.erlang.«+/2», Erlang.erlang.«-/2»,
      equal_self, «carried_digits/4», Lynx.Except.andAlso, Erlang.erlang.«not/1», bind, Except.bind, pure, Except.pure]

theorem compact_options_eval (a b f g h : Option Int) (N mode priority : Term) : ∃ l,
    «compact_options/5» (.tuple #[opt a, opt b]) (.tuple #[opt f, opt g, opt h]) N mode priority = .ok (.map l) ∧
      Holds l a b f g h N mode priority := by
  refine ⟨_, by simp only [«compact_options/5», pure, Except.pure]; rfl, ?_⟩
  constructor <;> simp [Term.mapLookup]

theorem compact_zero (O V rules D : Term) (s e : Int) (hV : V = dec s 0 e)
    (d1 : Rounding.«compact_digits/2» O V = .ok D) (d2 : «compact_digits/2» O V = .ok D)
    (d3 : «rounding_digits?/1» D = .ok (.atom "true")) :
    Rounding.«compact/3» V rules O = .ok (.tuple #[V, .atom "nil", D]) ∧
      «compacted?/4» (.tuple #[V, .atom "nil", D]) V rules O = .ok (.atom "true") := by
  subst hV
  simp only [dec] at *
  constructor
  · simp [Rounding.«compact/3», Term.getMapKeys, Term.isMember, Lynx.Except.guard, d1]
  · simp [«compacted?/4», Term.getMapKeys, d2, d3, equal_self, Lynx.Except.andAlso]

/-- The law's statement, from what its steps return. -/
theorem compact_statement (s c e rules a b f g h N mode priority V O R : Term)
    (h1 : Elixir.Decimal.«new/3» s c e = .ok V)
    (h2 : «compact_options/5» (.tuple #[a, b]) (.tuple #[f, g, h]) N mode priority = .ok O)
    (h3 : Rounding.«compact/3» V rules O = .ok R) (h4 : «compacted?/4» R V rules O = .ok (.atom "true")) :
    «compact_rounded:ensures/12» s c e rules a b f g h N mode priority = .ok (.atom "true") := by
  unfold «compact_rounded:ensures/12»
  exact bind_ok h1 (bind_ok h2 (bind_ok h3 (bind_ok h1 (bind_ok h2 h4))))

/-- A number other than zero, by the options its digits are chosen from. -/
theorem compact_nonzero (s : Int) (hs : s = 1 ∨ s = -1) (c : Nat) (hc : 0 < c) (e : Int) (rules : Term)
    (ruled : «compact_rules?/2» rules (.integer 1) = .ok Term.true) (l : List (Term × Term)) (mode : Term) (m : String)
    (hl : Term.mapLookup l (.atom "rounding_mode") = some mode) (hz : Rounding.«mode/1» mode = .ok (.atom m))
    (hm : Seven m) (asked : ∀ (c : Nat) (e : Int), ∃ D, Rounding.«compact_digits/2» (.map l) (dec s c e) = .ok D ∧
      «compact_digits/2» (.map l) (dec s c e) = .ok D ∧ «rounding_digits?/1» D = .ok (.atom "true")) :
    ∃ R, Rounding.«compact/3» (dec s c e) rules (.map l) = .ok R ∧
      «compacted?/4» R (dec s c e) rules (.map l) = .ok (.atom "true") := by
  obtain ⟨w, hw, low, high⟩ := coefficient_digits_eval c hc
  have hne : c ≠ 0 := by omega
  obtain ⟨first, magnitude⟩ := first_at s c e (1 + w) hc hw
  obtain ⟨k, pat, spec_rule, code_rule, -⟩ := rule_eval rules ruled (1 + w + e)
  obtain ⟨D, d1, d2, d3⟩ := asked c (e + -k)
  obtain ⟨Y, fraction, lo, hi, f, g, h, Q⟩ := mantissa_digits_of D d3
  obtain ⟨p, r, r', e1, e2, p1, r1, o1, o2, rep, rep', fits⟩ := rounded_once D Y lo hi fraction f g h Q s c (e + -k) m hm hs hc w hw low high
  obtain ⟨z', hz', mode_spec⟩ := mode_default_eval mode
  obtain rfl : z' = .atom m := by rw [hz] at hz'; exact (Except.ok.inj hz').symm
  have code := compact_code l mode _ _ rules D _ pat _ s c e _ k hne hl rfl magnitude code_rule
    (shift_any s c e (-k)) d1 hz r1
  have spec := fun R pat' D' (h9 : «rounding_digits?/1» D' = .ok (.atom "true")) =>
    compact_specification l mode _ _ rules D _ pat _ R pat' D' _ s c e _ _ hne hl rfl first spec_rule
      (by rw [mantissa_at s hs, Int.sub_eq_add_neg]) d2 mode_spec p1 o1 o2 h9
  generalize hW : dec s c (e + -k) = W at *
  generalize hR : roundedCoef m s c (e + -k) p = R at *
  have finish : ∀ M pat' D', «rounding_digits?/1» D' = .ok (.atom "true") →
      Rounding.«carry/6» (dec s r e1) (.tuple #[.integer k, pat]) D W rules (.map l) = .ok (.tuple #[M, pat', D']) →
      «carried?/6» (.tuple #[M, pat', D']) (.tuple #[W, pat, D]) (dec s r' e2) (.integer k) rules (.map l) =
        .ok (.atom "true") → ∃ R, Rounding.«compact/3» (dec s c e) rules (.map l) = .ok R ∧
      «compacted?/4» R (dec s c e) rules (.map l) = .ok (.atom "true") := fun M pat' D' h9 c1 c2 =>
    ⟨.tuple #[M, pat', D'], by rw [code, c1], by rw [spec M pat' D' h9, c2]⟩
  -- the first digit of the rounded number, of `n + 1` digits at `p` places
  have placed : ∀ n : Nat, (10 : Int) ^ n ≤ R → R < 10 ^ (n + 1) →
      0 < r ∧ 0 < r' ∧ Rounding.«magnitude/1» (dec s r e1) = .ok (.integer (1 + n - p - 1)) ∧
        «first_place/1» (dec s r' e2) = .ok (.integer (1 + n - p)) := by
    intro n below above
    have R0 : 0 < R := by have := ten_pos n; omega
    have p1 := rep_pos rep R0
    have p2 := rep_pos rep' R0
    obtain ⟨w1, x1, y1, -⟩ := rep_width rep n below above
    obtain ⟨w2, x2, y2, -⟩ := rep_width rep' n below above
    refine ⟨p1, p2, ?_, ?_⟩
    · rw [← y1]; exact (first_at s r e1 w1 p1 x1).2
    · rw [← y2]; exact (first_at s r' e2 w2 p2 x2).1
  have unchanged : ∀ (n : Nat) (pat' : Term), (10 : Int) ^ n ≤ R → R < 10 ^ (n + 1) →
      «rule_at/2» rules (.integer (1 + n - p + k)) = .ok (.tuple #[.integer k, pat']) →
      Rounding.«compact_rule/3» rules (.integer (1 + n - p + k - 1)) (.tuple #[.integer 0, .atom "nil"]) =
        .ok (.tuple #[.integer k, pat']) →
      ∃ R, Rounding.«compact/3» (dec s c e) rules (.map l) = .ok R ∧
        «compacted?/4» R (dec s c e) rules (.map l) = .ok (.atom "true") := by
    intro n pat' below above rule rule'
    obtain ⟨r0, r0', y1, y2⟩ := placed n below above
    obtain ⟨P, q1, q2⟩ := fits r0
    have same := same_rep s rep rep' 0
    simp only [Int.add_zero] at same
    obtain ⟨c1, c2⟩ := carry_same s e1 e2 k (1 + n - p) r r' pat pat' D W rules (.map l) _ (by omega) (by omega) y1 rule'
      y2 rule (by rw [mantissa_at s hs, Int.sub_zero]) same q1 (not_dropped s r e1 P q2)
    exact finish _ _ _ d3 c1 c2
  rcases rounded_first m s c (e + -k) p w low high with ⟨zero, -⟩ | ⟨n, hn, below, above⟩ | ⟨n, hn, power⟩
  · rw [hR] at zero
    subst zero
    obtain rfl := rep_zero rep
    obtain rfl := rep_zero rep'
    obtain ⟨c1, c2⟩ := carry_zero s e1 k pat D W rules (.map l)
    exact finish _ _ _ d3 c1 (c2 e2)
  · rw [hR] at below above
    have place : 1 + (n : Int) - p + k = 1 + w + e := by omega
    exact unchanged n pat below above (by rw [place]; exact spec_rule) (by rw [place]; exact code_rule)
  · rw [hR] at power
    have below : (10 : Int) ^ n ≤ R := by omega
    have above : R < 10 ^ (n + 1) := by have := ten_pos n; rw [power, Int.pow_succ]; omega
    obtain ⟨k', pat', rule, rule', found⟩ := rule_eval rules ruled (1 + n - p + k)
    by_cases same : k' = k
    · subst same
      exact unchanged n pat' below above rule rule'
    · have within : k' ≤ 1 + n - p + k - 1 := by
        rcases found with ⟨-, within⟩ | ⟨rfl, none⟩
        · exact within
        · have := none (1 + w + e) (by omega)
          rw [spec_rule] at this
          simp at this; omega
      obtain ⟨r0, r0', y1, y2⟩ := placed n below above
      obtain ⟨u, j, reduced, hj, hmod, u0⟩ := reduce_int s r (e1 + (k - k')) (by omega)
      obtain ⟨u, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt u0)
      obtain ⟨i, hi, he⟩ := rep
      obtain ⟨one, exact_places⟩ := power_reduced u (j + i) n (by
        rw [Int.pow_add, ← Int.mul_assoc, hj, hi, power]) hmod
      obtain rfl : u = 1 := by omega
      obtain ⟨D', s3, s4, d3'⟩ := asked 1 (e1 + (k - k') + j)
      obtain ⟨P, q1, q2⟩ := one_asked D' d3' s (e1 + (k - k') + j) (by omega)
      have again := same_rep s (r := 1) (e := e1 + j) ⟨j + i, by rw [Int.pow_add, ← Int.mul_assoc, hj, hi], by omega⟩ rep'
        (k - k')
      rw [show e1 + (j : Int) + (k - k') = e1 + (k - k') + j by omega] at again
      obtain ⟨c1, c2⟩ := carry_changed s e1 e2 k k' (1 + n - p) r r' pat pat' D D' W _ _ _ rules (.map l) _ (by omega)
        (by omega) same y1 rule' (shift_any s r e1 (k - k')) reduced s3 s4 y2 rule (mantissa_at s hs r' e2 (k' - k))
        (by rw [show e2 - (k' - k) = e2 + (k - k') by omega]; exact again) q1 (not_dropped s 1 _ P q2)
      exact finish _ _ _ d3' c1 c2

theorem compact_rounded_holds (s : Int) (c : Nat) (e : Int) (hs : s = 1 ∨ s = -1) (rules : Term)
    (ruled : «compact_rules?/2» rules (.integer 1) = .ok Term.true) (a b f g h : Option Int) (N mode : Term) (m : String)
    (hz : Rounding.«mode/1» mode = .ok (.atom m)) (hm : Seven m) (priority : Term)
    (hP : (priority = .atom "nil" ∨ priority = .atom "auto") ∨
      (priority = .atom "more_precision" ∨ priority = .atom "less_precision"))
    (ha : ∀ x, a = some x → 1 ≤ x ∧ x ≤ 21) (hb : ∀ x, b = some x → 1 ≤ x ∧ x ≤ 21)
    (hab : ∀ x y, a = some x → b = some y → x ≤ y) (hf : ∀ x, f = some x → 0 ≤ x) (hg : ∀ x, g = some x → 0 ≤ x)
    (hh : ∀ x, h = some x → 0 ≤ x)
    (order : ((priority = .atom "nil" ∨ priority = .atom "auto") ∧ (a ≠ none ∨ b ≠ none)) ∨
      ∀ x y, f.or h = some x → g.or h = some y → x ≤ y) :
    «compact_rounded:ensures/12» (.integer s) (.integer c) (.integer e) rules (opt a) (opt b) (opt f) (opt g) (opt h) N
      mode priority = .ok (.atom "true") := by
  obtain ⟨l, options, H⟩ := compact_options_eval a b f g h N mode priority
  have asked := compact_digits_eval H hz hm hP ha hb hab (order.imp id fun o => ⟨hf, hg, hh, o⟩) s hs
  have number := new3_eval s c e hs (by omega)
  rcases Nat.eq_zero_or_pos c with rfl | hc
  · obtain ⟨D, d1, d2, d3⟩ := asked 0 e
    obtain ⟨h1, h2⟩ := compact_zero (.map l) _ rules D s e rfl d1 d2 d3
    exact compact_statement _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ number options h1 h2
  · obtain ⟨R, h1, h2⟩ := compact_nonzero s hs c hc e rules ruled l mode m H.mode hz hm asked
    exact compact_statement _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ number options h1 h2
