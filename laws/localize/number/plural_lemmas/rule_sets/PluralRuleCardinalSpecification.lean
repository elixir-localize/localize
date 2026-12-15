module

public import Elixir.Localize.Number.PluralRuleLawsTest
public import PluralRuleCommon
public import PluralRuleSpecification

@[expose] public section

/-!
O7 for the cardinal rule sets, from the lemmas in `PluralRuleSpecification`.
-/

open Lynx

namespace Elixir.Localize.Number.PluralRuleLawsTest

set_option maxHeartbeats 10000000 in
theorem cardinal_specified_holds (rule_set i v w f t e : Term)
    (h : «cardinal_specified:requires/7» rule_set i v w f t e = .ok Term.true) :
    «cardinal_specified?/7» rule_set i v w f t e = .ok Term.true := by
  have h' : «cardinal_specified:requires/7» rule_set i v w f t e = .ok (.atom "true") := h
  simp only [«cardinal_specified:requires/7», Lynx.Except.andAlso_eq_true] at h'
  obtain ⟨hops, hlt⟩ := h'
  obtain ⟨a, b, c, d, g, k, rfl, rfl, rfl, rfl, rfl, rfl, ha, hb, hd⟩ := integers_of_operands hops
  obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le hb
  simp [ten_to_power, Erlang.erlang.«</2»] at hlt
  have hf : d < (10 : Int) ^ n := Int.compare_eq_lt.mp hlt
  clear hlt hops hb
  rw [«cardinal_specified?/7».eq_def]
  split
  all_goals unfold_rule_sets
  all_goals specification_unfolds
  all_goals repeat' (case_first_if <;> simp [*])
  all_goals omega

end Elixir.Localize.Number.PluralRuleLawsTest
