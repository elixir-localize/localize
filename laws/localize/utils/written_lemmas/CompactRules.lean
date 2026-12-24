module

public import PrioritisedLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-! The rule of compact notation: the code's walk through the rules finds the greatest at or below the
number, and a greater number never finds a lesser exponent than there are digits for. -/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

open Elixir.Localize.Utils.Decimal Elixir.Localize.Number.Format

/-- A rule as the law requires it: its number, its patterns, its format and the format's zeros. -/
theorem rules_cons (rule rules : Term) (least : Int) (h : «compact_rules?/2» (.cons rule rules) (.integer least) =
    .ok Term.true) : ∃ (z : Int) (M format : Term) (n w : Int), rule = .cons (.integer z) (.cons M .nil) ∧
      Term.getMapKeys [.atom "other"] M = [.cons format (.cons (.integer n) .nil)] ∧ 1 ≤ z ∧ 1 ≤ n ∧ 1 ≤ w ∧
      «coefficient_digits/1» (.integer z) = .ok (.integer w) ∧ least ≤ w ∧
      «compact_rules?/2» rules (.integer w) = .ok Term.true := by
  rw [«compact_rules?/2».eq_def] at h
  split at h
  · simp at *
  · split at h
    · rename_i number M rules' heq
      injection heq with h1 h2
      subst h1 h2
      split at h
      · rename_i format zeros keys
        simp only [Term.true, Lynx.Except.andAlso_eq_true] at h
        obtain ⟨⟨⟨⟨⟨i1, h1⟩, i2⟩, h2⟩, h3⟩, h4⟩ := h
        obtain ⟨z, rfl⟩ := integer_of _ i1
        obtain ⟨n, rfl⟩ := integer_of _ i2
        simp [Erlang.erlang.«>=/2», isGE_decide] at h1 h2
        obtain ⟨w, w1, hw⟩ := width_eval z (by omega)
        simp [hw, Erlang.erlang.«=</2», isLE_decide, bind, Except.bind] at h3 h4
        exact ⟨z, M, format, n, w, rfl, keys, h1, h2, w1, hw, h3, h4⟩
      · simp [pure, Except.pure, Term.true] at h
    · simp [pure, Except.pure, Term.true] at h

theorem rule_magnitude (z w : Int) (hz : 1 ≤ z) (hw : «coefficient_digits/1» (.integer z) = .ok (.integer w)) :
    Rounding.«magnitude/1» (.integer z) = .ok (.integer (w - 1)) := by
  rw [Rounding.«magnitude/1»]
  simp [Term.getMapKeys, Lynx.Except.guard, Erlang.erlang.«is_integer/1», Erlang.erlang.«abs/1»,
    Int.natAbs_of_nonneg (show 0 ≤ z by omega), hw, Erlang.erlang.«-/2»]

/-- The exponent and the patterns of a rule: none for a pattern of "0". -/
theorem rule_exponent_eval (z n w : Int) (M format : Term)
    (keys : Term.getMapKeys [.atom "other"] M = [.cons format (.cons (.integer n) .nil)])
    (hz : 1 ≤ z) (hn : 1 ≤ n) (hw1 : 1 ≤ w) (hw : «coefficient_digits/1» (.integer z) = .ok (.integer w)) :
    ∃ (k : Int) (patterns : Term), k ≤ w - 1 ∧
      «rule_exponent/1» (.cons (.integer z) (.cons M .nil)) = .ok (.tuple #[.integer k, patterns]) ∧
      ∀ rules found : Term, ∀ P : Int, w ≤ P → Rounding.«compact_rule/3»
        (.cons (.cons (.integer z) (.cons M .nil)) rules) (.integer (P - 1)) found =
        Rounding.«compact_rule/3» rules (.integer (P - 1)) (.tuple #[.integer k, patterns]) := by
  have hm : Rounding.«magnitude/1» (.integer z) = .ok (.integer (w - 1)) :=
    rule_magnitude z w hz hw
  have equal : ∃ b, Erlang.erlang.«==/2» format (.bitstring ⟨#[48]⟩ 0 (Term.Bitstring.valid_aligned _)) =
      .ok (boolAtom b) := by
    simp only [Erlang.erlang.«==/2»]
    split
    · exact ⟨true, rfl⟩
    · exact ⟨false, rfl⟩
  obtain ⟨b, equal⟩ := equal
  cases b
  · refine ⟨w - n, M, by omega, ?_, fun rules found P h => ?_⟩
    · rw [«rule_exponent/1»]
      simp [keys, hw, equal, boolAtom, Erlang.erlang.«-/2»]
      intro h; cases h
    · rw [Rounding.«compact_rule/3».eq_def]
      simp [keys, hm, equal, boolAtom, Erlang.erlang.«-/2», Erlang.erlang.«>/2», gt_decide,
        show ¬ (P - 1 < w - 1) by omega, show w - 1 - (n - 1) = w - n by omega]
  · refine ⟨0, .atom "nil", by omega, by simp [«rule_exponent/1», keys, equal, boolAtom], fun rules found P h => ?_⟩
    rw [Rounding.«compact_rule/3».eq_def]
    simp [keys, hm, equal, boolAtom, Erlang.erlang.«>/2», gt_decide, show ¬ (P - 1 < w - 1) by omega]

/-- A rule above the number ends the code's walk. -/
theorem rule_above (z n w P : Int) (M format rules found : Term)
    (keys : Term.getMapKeys [.atom "other"] M = [.cons format (.cons (.integer n) .nil)]) (hz : 1 ≤ z)
    (hw : «coefficient_digits/1» (.integer z) = .ok (.integer w)) (h : P < w) :
    Rounding.«compact_rule/3» (.cons (.cons (.integer z) (.cons M .nil)) rules) (.integer (P - 1)) found =
      .ok found := by
  rw [Rounding.«compact_rule/3».eq_def]
  simp [keys, rule_magnitude z w hz hw, Erlang.erlang.«>/2», gt_decide, show P - 1 < w - 1 by omega]

/-- What the walk through the rules has found: the rules before gave `found`, and these the greatest at or
below the number, if any. -/
def walked (G found : Term) : Except Lynx.Exception Term :=
  match G with
  | .atom "nil" => .ok found
  | G => «rule_exponent/1» G

theorem walked_some (G found : Term) (h : G ≠ .atom "nil") : walked G found = «rule_exponent/1» G := by
  unfold walked
  split
  · exact absurd rfl h
  · rfl

theorem rules_walk (rules : Term) : ∀ least : Int, «compact_rules?/2» rules (.integer least) = .ok Term.true →
    (∀ P : Int, P < least → «greatest_rule/2» rules (.integer P) = .ok (.atom "nil")) ∧
    ∀ P : Int, ∃ G, «greatest_rule/2» rules (.integer P) = .ok G ∧
      (∀ found, Rounding.«compact_rule/3» rules (.integer (P - 1)) found = walked G found) ∧
      ((G = .atom "nil" ∧ ∀ Q ≤ P, «greatest_rule/2» rules (.integer Q) = .ok (.atom "nil")) ∨
       (G ≠ .atom "nil" ∧ Erlang.erlang.«==/2» G (.atom "nil") = .ok (.atom "false") ∧ ∃ (k : Int) (patterns : Term),
         1 ≤ P ∧ k ≤ P - 1 ∧ «rule_exponent/1» G = .ok (.tuple #[.integer k, patterns]))) := by
  induction rules
  case nil =>
    intro least _
    have none : ∀ P, «greatest_rule/2» .nil (.integer P) = .ok (.atom "nil") := fun P => by
      rw [«greatest_rule/2».eq_def]; rfl
    refine ⟨fun P _ => none P, fun P => ⟨_, none P, fun found => ?_, Or.inl ⟨rfl, fun Q _ => none Q⟩⟩⟩
    rw [Rounding.«compact_rule/3».eq_def]; simp [walked]
  case cons rule rules ih1 ih2 =>
    intro least h
    obtain ⟨z, M, format, n, w, rfl, keys, hz, hn, hw1, hw, hl, rest⟩ := rules_cons _ _ _ h
    obtain ⟨before, walk⟩ := ih2 w rest
    obtain ⟨k, patterns, hk, exponent, past⟩ := rule_exponent_eval z n w M format keys hz hn hw1 hw
    have above : ∀ P : Int, P < w → «greatest_rule/2» (.cons (.cons (.integer z) (.cons M .nil)) rules) (.integer P) =
        .ok (.atom "nil") := fun P hP => by
      rw [«greatest_rule/2».eq_def]
      simp [before P hP, equal_self, hw, Erlang.erlang.«=</2», isLE_decide, show ¬ w ≤ P by omega]
    refine ⟨fun P hP => above P (by omega), fun P => ?_⟩
    by_cases hP : P < w
    · exact ⟨_, above P hP, fun found => by
        rw [rule_above z n w P M format rules found keys hz hw hP]; simp [walked],
        Or.inl ⟨rfl, fun Q hQ => above Q (by omega)⟩⟩
    · obtain ⟨G, greatest, walks, found⟩ := walk P
      rcases found with ⟨rfl, -⟩ | ⟨some, unequal, k', patterns', p1, kp, exponent'⟩
      · refine ⟨.cons (.integer z) (.cons M .nil), ?_, fun found => ?_, Or.inr ⟨by simp, ?_, k, patterns, by omega,
          by omega, exponent⟩⟩
        · rw [«greatest_rule/2».eq_def]
          simp [greatest, equal_self, hw, Erlang.erlang.«=</2», isLE_decide, show w ≤ P by omega]
        · rw [past rules found P (by omega), walks, walked_some (.cons (.integer z) (.cons M .nil)) found (by simp), exponent]; rfl
        · simp [Erlang.erlang.«==/2», Term.compare]
      · refine ⟨G, ?_, fun found => ?_, Or.inr ⟨some, unequal, k', patterns', p1, kp, exponent'⟩⟩
        · rw [«greatest_rule/2».eq_def]
          simp [greatest, unequal]
        · rw [past rules found P (by omega), walks, walked_some G found some, walked_some G _ some]
  all_goals
    intro least h
    rw [«compact_rules?/2».eq_def] at h
    simp [pure, Except.pure, Term.true] at h

/-- The rule for a number, in the code and in the specification. A rule at or below the number divides it by
no more than leaves an integer digit; with none, no lesser number has one either. -/
theorem rule_eval (rules : Term) (h : «compact_rules?/2» rules (.integer 1) = .ok Term.true) (P : Int) :
    ∃ (k : Int) (patterns : Term), «rule_at/2» rules (.integer P) = .ok (.tuple #[.integer k, patterns]) ∧
      Rounding.«compact_rule/3» rules (.integer (P - 1)) (.tuple #[.integer 0, .atom "nil"]) =
        .ok (.tuple #[.integer k, patterns]) ∧
      ((1 ≤ P ∧ k ≤ P - 1) ∨
        (k = 0 ∧ ∀ Q ≤ P, «rule_at/2» rules (.integer Q) = .ok (.tuple #[.integer 0, .atom "nil"]))) := by
  have none : «rule_exponent/1» (.atom "nil") = .ok (.tuple #[.integer 0, .atom "nil"]) := by
    simp [«rule_exponent/1»]
  obtain ⟨G, greatest, walks, found⟩ := (rules_walk rules 1 h).2 P
  rcases found with ⟨rfl, all⟩ | ⟨some, -, k, patterns, p1, kp, exponent⟩
  · refine ⟨0, .atom "nil", ?_, ?_, Or.inr ⟨rfl, fun Q hQ => ?_⟩⟩
    · simp [«rule_at/2», greatest, none]
    · simp [walks, walked]
    · simp [«rule_at/2», all Q hQ, none]
  · refine ⟨k, patterns, ?_, ?_, Or.inl ⟨p1, kp⟩⟩
    · simp [«rule_at/2», greatest, exponent]
    · rw [walks, walked_some _ _ some, exponent]
