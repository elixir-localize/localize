module

public import Elixir.Localize.Number.PluralRuleLawsTest
public import PluralRuleCommon

@[expose] public section

/-!
O7, with O5 inside it: every compiled CLDR plural rule set selects the
category TR35's own reading of its parsed rules selects. The specification
reads `n` as the decimal it is, numerator `i·p + f` over scale `p = 10^v`.
The `scaled_` lemmas, for `0 < p` and `0 ≤ f < p`, take each relation on that
value back to the integer digits, which is TR35's own equivalence for `n`:
`n % m` is `(i % m)·p + f` over `p`, and `n` equals an integer, or lies at or
above one, exactly when its digits do. The `holds_n_` lemmas state the result
for each relation on `n`, so the proof compares two trees of integer tests.
-/

open Lynx

namespace Elixir.Localize.Number.PluralRuleLawsTest

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [show ((0 : Nat) : Int) = 0 from rfl, «ten_to/1».eq_1]; rfl
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_2 _ (by simp; omega)]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem scaled_tmod_scale (x f p : Int) (hx : 0 ≤ x) (hp : 0 < p) (hf0 : 0 ≤ f) (hfp : f < p) :
    (x * p + f).tmod p = f := by
  have hn : 0 ≤ x * p + f := Int.add_nonneg (Int.mul_nonneg hx (Int.le_of_lt hp)) hf0
  rw [Int.tmod_eq_emod_of_nonneg hn, Int.add_comm, Int.add_mul_emod_self_right, Int.emod_eq_of_lt hf0 hfp]

theorem scaled_tmod (i f p m : Int) (hi : 0 ≤ i) (hp : 0 < p) (hf0 : 0 ≤ f) (hfp : f < p) (hm : 0 < m) :
    (i * p + f).tmod (m * p) = i.tmod m * p + f := by
  have hn : 0 ≤ i * p + f := Int.add_nonneg (Int.mul_nonneg hi (Int.le_of_lt hp)) hf0
  rw [Int.tmod_eq_emod_of_nonneg hn, Int.tmod_eq_emod_of_nonneg hi]
  have hr0 : 0 ≤ i % m := Int.emod_nonneg _ (by omega)
  have hrm : i % m < m := Int.emod_lt_of_pos _ hm
  have hsplit : i * p + f = (i % m * p + f) + (m * p) * (i / m) := by
    have : i % m + m * (i / m) = i := by have := Int.mul_ediv_add_emod i m; omega
    calc i * p + f = (i % m + m * (i / m)) * p + f := by rw [this]
      _ = _ := by rw [Int.add_mul, Int.mul_assoc, Int.mul_comm (i / m) p, ← Int.mul_assoc]; omega
  rw [hsplit, Int.add_mul_emod_self_left]
  apply Int.emod_eq_of_lt (Int.add_nonneg (Int.mul_nonneg hr0 (Int.le_of_lt hp)) hf0)
  have : (i % m + 1) * p ≤ m * p := Int.mul_le_mul_of_nonneg_right (by omega) (Int.le_of_lt hp)
  rw [Int.add_mul, Int.one_mul] at this
  omega

theorem scaled_le_scaled (x y p : Int) (hp : 0 < p) : x * p ≤ y * p ↔ x ≤ y :=
  Int.mul_le_mul_right hp

theorem scaled_le (lo x f p : Int) (hp : 0 < p) (hf0 : 0 ≤ f) (hfp : f < p) :
    lo * p ≤ x * p + f ↔ lo ≤ x := by
  constructor
  · intro h
    apply Int.not_lt.mp
    intro hlt
    have : (x + 1) * p ≤ lo * p := Int.mul_le_mul_of_nonneg_right (by omega) (Int.le_of_lt hp)
    rw [Int.add_mul, Int.one_mul] at this
    omega
  · intro h
    have : lo * p ≤ x * p := Int.mul_le_mul_of_nonneg_right h (Int.le_of_lt hp)
    omega

theorem scaled_eq (x f k p : Int) (hp : 0 < p) (hf0 : 0 ≤ f) (hfp : f < p) :
    x * p + f = k * p ↔ f = 0 ∧ x = k := by
  constructor
  · intro h
    have h1 := (scaled_le k x f p hp hf0 hfp).mp (by omega)
    have h2 := (scaled_le x k 0 p hp (by omega) hp).mp (by omega)
    have hxk : x = k := by omega
    subst hxk
    omega
  · rintro ⟨rfl, rfl⟩; omega

theorem holds_n_equals (a c d g e j : Int) (n : Nat) (hd : 0 ≤ d) (hf : d < 10 ^ n) :
    «holds?/2» (.cons (.atom "equals") (.cons (.atom "n") (.cons (.integer j) .nil)))
      (.tuple #[.integer a, .integer n, .integer c, .integer d, .integer g, .integer e]) =
      .ok (if d = 0 ∧ a = j then .atom "true" else .atom "false") := by
  have hp : 0 < (10 : Int) ^ n := Int.pow_pos (by decide)
  simp [«holds?/2», «value_of/2», ten_to_power, Erlang.erlang.«==/2»]
  generalize (10 : Int) ^ n = p at *
  simp [scaled_eq a d j p hp hd hf]

theorem holds_n_mod_equals (a c d g e j m : Int) (n : Nat) (ha : 0 ≤ a) (hd : 0 ≤ d)
    (hf : d < 10 ^ n) (hm : 0 < m) :
    «holds?/2» (.cons (.atom "equals") (.cons (.cons (.atom "mod") (.cons (.atom "n")
        (.cons (.integer m) .nil))) (.cons (.integer j) .nil)))
      (.tuple #[.integer a, .integer n, .integer c, .integer d, .integer g, .integer e]) =
      .ok (if d = 0 ∧ a.tmod m = j then .atom "true" else .atom "false") := by
  have hp : 0 < (10 : Int) ^ n := Int.pow_pos (by decide)
  simp [«holds?/2», «value_of/2», ten_to_power, Erlang.erlang.«==/2», Erlang.erlang.«*/2»,
    Erlang.erlang.«rem/2»]
  generalize (10 : Int) ^ n = p at *
  have hmp : m * p ≠ 0 := by
    have := Int.mul_pos hm hp; omega
  simp [hmp, scaled_tmod a d p m ha hp hd hf hm, scaled_eq (a.tmod m) d j p hp hd hf]

theorem holds_n_in (a c d g e lo hi : Int) (n : Nat) (ha : 0 ≤ a) (hd : 0 ≤ d) (hf : d < 10 ^ n) :
    «holds?/2» (.cons (.atom "in") (.cons (.atom "n") (.cons (.integer lo) (.cons (.integer hi) .nil))))
      (.tuple #[.integer a, .integer n, .integer c, .integer d, .integer g, .integer e]) =
      .ok (if d = 0 ∧ lo ≤ a ∧ a ≤ hi then .atom "true" else .atom "false") := by
  have hp : 0 < (10 : Int) ^ n := Int.pow_pos (by decide)
  simp [«holds?/2», «value_of/2», ten_to_power, Erlang.erlang.«==/2», Erlang.erlang.«rem/2»,
    Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Lynx.Except.andAlso, rule_set_isGE, rule_set_isLE]
  generalize (10 : Int) ^ n = p at *
  have hp0 : p ≠ 0 := by omega
  by_cases h0 : d = 0
  · subst h0
    simp [hp0, scaled_le_scaled _ _ p hp]
    by_cases hl : lo ≤ a <;> simp [hl]
  · simp [hp0, scaled_tmod_scale a d p ha hp hd hf, h0]

theorem holds_n_mod_in (a c d g e lo hi m : Int) (n : Nat) (ha : 0 ≤ a) (hd : 0 ≤ d)
    (hf : d < 10 ^ n) (hm : 0 < m) :
    «holds?/2» (.cons (.atom "in") (.cons (.cons (.atom "mod") (.cons (.atom "n")
        (.cons (.integer m) .nil))) (.cons (.integer lo) (.cons (.integer hi) .nil))))
      (.tuple #[.integer a, .integer n, .integer c, .integer d, .integer g, .integer e]) =
      .ok (if d = 0 ∧ lo ≤ a.tmod m ∧ a.tmod m ≤ hi then .atom "true" else .atom "false") := by
  have hp : 0 < (10 : Int) ^ n := Int.pow_pos (by decide)
  simp [«holds?/2», «value_of/2», ten_to_power, Erlang.erlang.«==/2», Erlang.erlang.«*/2»,
    Erlang.erlang.«rem/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Lynx.Except.andAlso]
  generalize (10 : Int) ^ n = p at *
  have hp0 : p ≠ 0 := by omega
  have hmp : m * p ≠ 0 := by
    have := Int.mul_pos hm hp; omega
  have hr : 0 ≤ a.tmod m := Int.tmod_nonneg _ ha
  rw [scaled_tmod a d p m ha hp hd hf hm] at *
  by_cases h0 : d = 0
  · subst h0
    simp [hp0, hmp, scaled_le_scaled _ _ p hp, rule_set_isGE, rule_set_isLE]
    by_cases hl : lo ≤ a.tmod m <;> simp [hl]
  · simp [hp0, hmp, scaled_tmod_scale (a.tmod m) d p hr hp hd hf, h0]

/-- Each relation of the specification on `n`, reduced to the integer digits
by the four lemmas above, which fire before `holds?/2` unfolds; what is
left is the same tree of integer tests as the compiled rule set's. -/
macro "specification_unfolds" : tactic => `(tactic| (
  simp [↓holds_n_equals, ↓holds_n_mod_equals, ↓holds_n_in, ↓holds_n_mod_in, *,
    «specified_category/2», «holds?/2», «value_of/2», Erlang.erlang.«==/2», Erlang.erlang.«rem/2»,
    Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«*/2», Erlang.erlang.«+/2»,
    Erlang.erlang.«not/1», Erlang.erlang.«=:=/2», Erlang.erlang.«/=/2», Lynx.Except.tryWith,
    Lynx.Except.andAlso, Lynx.Except.orElse, rule_set_isGE, rule_set_isLE]))

end Elixir.Localize.Number.PluralRuleLawsTest
