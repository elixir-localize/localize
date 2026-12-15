module

public import Elixir.Localize.Number.PluralRuleLawsTest
public import PluralRuleCommon

@[expose] public section

/-!
O6: every CLDR plural rule set returns one of its own categories for every
tuple of non-negative integer operands. Splitting on every condition leaves
branches that each return one of the set's categories.
-/

open Lynx

namespace Elixir.Localize.Number.PluralRuleLawsTest

set_option maxHeartbeats 4000000 in
theorem cardinal_total_holds (rule_set i v w f t e : Term)
    (h : «operands?/6» i v w f t e = .ok Term.true) :
    «cardinal_total?/7» rule_set i v w f t e = .ok Term.true := by
  obtain ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl, -, -, -⟩ := integers_of_operands h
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
  obtain ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl, -, -, -⟩ := integers_of_operands h
  rw [«ordinal_total?/7».eq_def]
  split
  all_goals unfold_rule_sets
  all_goals simp [Erlang.erlang.«==/2», Erlang.erlang.«rem/2», Erlang.erlang.«>=/2»,
    Erlang.erlang.«=</2», Lynx.Except.andAlso, Lynx.Except.orElse, rule_set_isGE, rule_set_isLE]
  all_goals repeat' (case_first_if <;> simp [*])

end Elixir.Localize.Number.PluralRuleLawsTest
