module

public import Elixir.Localize.Number.PluralRuleLawsTest

@[expose] public section

/-!
Tactics and lemmas shared by the proofs about the CLDR plural rule sets in
`Localize.Number.PluralRuleLawsTest`. A compiled rule set is a `cond` over
integer remainders and comparisons of its operands, so for integer operands
it is a tree of `if`s: `unfold_rule_sets` unfolds whichever rule set function
a goal calls, so new or changed CLDR rules need no new lemma, and
`case_first_if` splits on each condition in turn.
-/

open Lynx

namespace Elixir.Localize.Number.PluralRuleLawsTest

open Lean Elab Tactic Meta in
/-- Unfolds every cardinal or ordinal rule set function the goal calls, and
every literal Lynx lifted out of the translated code, such as the rule data
of the specification. -/
elab "unfold_rule_sets" : tactic => do
  let goal ← getMainGoal
  let target ← instantiateMVars (← goal.getType)
  let literal (name : Name) : Bool :=
    match name with
    | .str _ last => last.startsWith "lynx_literal_"
    | _ => false
  let rule_sets := target.getUsedConstants.filter fun name =>
    (`Elixir.Localize.Number.PluralRule.Cardinal).isPrefixOf name ||
      (`Elixir.Localize.Number.PluralRule.Ordinal).isPrefixOf name || literal name
  let mut unfolded := goal
  for name in rule_sets do
    unfolded ← unfoldTarget unfolded name
  replaceMainGoal [unfolded]

open Lean Elab Tactic Meta in
/-- Splits the goal on the condition of its first `if`. -/
elab "case_first_if" : tactic => do
  let goal ← getMainGoal
  let target ← instantiateMVars (← goal.getType)
  let some term := target.find? (fun expression => expression.isAppOfArity ``ite 5)
    | throwError "no if-then-else left"
  let (positive, negative) ← goal.byCases (term.getArg! 1)
  replaceMainGoal [positive.mvarId, negative.mvarId]

theorem rule_set_isGE (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem rule_set_isLE (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem integer_of_non_neg {x : Term} (h : «non_neg_integer?/1» x = .ok Term.true) :
    ∃ a : Int, x = .integer a ∧ 0 ≤ a := by
  cases x <;> simp [«non_neg_integer?/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
    rule_set_isGE] at h ⊢
  exact h

theorem integers_of_operands {i v w f t e : Term}
    (h : «operands?/6» i v w f t e = .ok Term.true) :
    ∃ a b c d g k : Int, i = .integer a ∧ v = .integer b ∧ w = .integer c ∧
      f = .integer d ∧ t = .integer g ∧ e = .integer k ∧ 0 ≤ a ∧ 0 ≤ b ∧ 0 ≤ d := by
  have h' : «operands?/6» i v w f t e = .ok (.atom "true") := h
  simp only [«operands?/6», Lynx.Except.andAlso_eq_true] at h'
  obtain ⟨⟨⟨⟨⟨hi, hv⟩, hw⟩, hf⟩, ht⟩, he⟩ := h'
  obtain ⟨a, rfl, ha⟩ := integer_of_non_neg hi
  obtain ⟨b, rfl, hb⟩ := integer_of_non_neg hv
  obtain ⟨c, rfl, -⟩ := integer_of_non_neg hw
  obtain ⟨d, rfl, hd⟩ := integer_of_non_neg hf
  obtain ⟨g, rfl, -⟩ := integer_of_non_neg ht
  obtain ⟨k, rfl, -⟩ := integer_of_non_neg he
  exact ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl, ha, hb, hd⟩

end Elixir.Localize.Number.PluralRuleLawsTest
