module

public import Elixir.Localize.Number.PluralRuleLawsTest

@[expose] public section

/-!
Totality of every CLDR plural rule set, for O6 in
`Localize.Number.PluralRuleLawsTest`. A compiled rule set is a `cond` over
integer remainders and comparisons of its operands, so for integer
operands it is a tree of `if`s, and splitting on every condition in turn
leaves branches that each return one of the set's own categories.

The proofs name no rule set: `unfold_rule_sets` unfolds whichever rule set
function a goal calls, so new or changed CLDR rules need no new lemma.
-/

open Lynx

namespace Elixir.Localize.Number.PluralRuleLawsTest

open Lean Elab Tactic Meta in
/-- Unfolds every cardinal or ordinal rule set function the goal calls. -/
elab "unfold_rule_sets" : tactic => do
  let goal ← getMainGoal
  let target ← instantiateMVars (← goal.getType)
  let rule_sets := target.getUsedConstants.filter fun name =>
    (`Elixir.Localize.Number.PluralRule.Cardinal).isPrefixOf name ||
      (`Elixir.Localize.Number.PluralRule.Ordinal).isPrefixOf name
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
    ∃ a : Int, x = .integer a := by
  cases x <;> simp [«non_neg_integer?/1», Erlang.erlang.«is_integer/1»] at h ⊢

theorem integers_of_operands {i v w f t e : Term}
    (h : «operands?/6» i v w f t e = .ok Term.true) :
    ∃ a b c d g k : Int, i = .integer a ∧ v = .integer b ∧ w = .integer c ∧
      f = .integer d ∧ t = .integer g ∧ e = .integer k := by
  have h' : «operands?/6» i v w f t e = .ok (.atom "true") := h
  simp only [«operands?/6», Lynx.Except.andAlso_eq_true] at h'
  obtain ⟨⟨⟨⟨⟨hi, hv⟩, hw⟩, hf⟩, ht⟩, he⟩ := h'
  obtain ⟨a, rfl⟩ := integer_of_non_neg hi
  obtain ⟨b, rfl⟩ := integer_of_non_neg hv
  obtain ⟨c, rfl⟩ := integer_of_non_neg hw
  obtain ⟨d, rfl⟩ := integer_of_non_neg hf
  obtain ⟨g, rfl⟩ := integer_of_non_neg ht
  obtain ⟨k, rfl⟩ := integer_of_non_neg he
  exact ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl⟩

set_option maxHeartbeats 4000000 in
theorem cardinal_total_holds (rule_set i v w f t e : Term)
    (h : «operands?/6» i v w f t e = .ok Term.true) :
    «cardinal_total?/7» rule_set i v w f t e = .ok Term.true := by
  obtain ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl⟩ := integers_of_operands h
  rw [«cardinal_total?/7».eq_def]
  split
  all_goals unfold_rule_sets
  all_goals simp [Erlang.erlang.«==/2», Erlang.erlang.«rem/2», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=</2», Lynx.Except.andAlso, Lynx.Except.orElse, rule_set_isGE, rule_set_isLE]
  all_goals repeat' (case_first_if <;> simp [*])

set_option maxHeartbeats 4000000 in
theorem ordinal_total_holds (rule_set i v w f t e : Term)
    (h : «operands?/6» i v w f t e = .ok Term.true) :
    «ordinal_total?/7» rule_set i v w f t e = .ok Term.true := by
  obtain ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl⟩ := integers_of_operands h
  rw [«ordinal_total?/7».eq_def]
  split
  all_goals unfold_rule_sets
  all_goals simp [Erlang.erlang.«==/2», Erlang.erlang.«rem/2», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=</2», Lynx.Except.andAlso, Lynx.Except.orElse, rule_set_isGE, rule_set_isLE]
  all_goals repeat' (case_first_if <;> simp [*])

end Elixir.Localize.Number.PluralRuleLawsTest
