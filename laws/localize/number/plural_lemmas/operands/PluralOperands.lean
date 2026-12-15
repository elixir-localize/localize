module

public import Elixir.Localize.Number.PluralRuleLawsTest

@[expose] public section

/-!
Lemmas about `Localize.Number.PluralRule.Operands.from_coefficient/2`, for
O1 and O2 in `Localize.Number.PluralRuleLawsTest`: `power_of_10/1` is
10^k, `integer_and_fraction/2` splits a coefficient at its exponent by
Euclidean division, and `without_trailing_zeros/2` takes from f the zeros
at its end and no others, never more than v of them. O4 follows: an integer
and the Decimal of its digits have the same operands.
-/

open Lynx
open Elixir.Localize.Number.PluralRule.Operands

namespace Elixir.Localize.Number.PluralRuleLawsTest

theorem compare_gt_of_pos {a : Int} (h : 0 < a) : compare a 0 = Ordering.gt :=
  Int.compare_eq_gt.mpr h

theorem power_of_10_even (k : Nat) (hk : 0 < k) (he : k % 2 = 0) :
    «power_of_10/1» (.integer k) = (do let h ← «power_of_10/1» (.integer ((k : Int) / 2)); Erlang.erlang.«*/2» h h) := by
  have hgt := compare_gt_of_pos (a := (k : Int)) (by omega)
  have htm : (k : Int).tmod 2 = 0 := by rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
  rw [«power_of_10/1».eq_2 _ (by simp; omega)]
  simp [Erlang.erlang.«>/2», Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Erlang.erlang.«div/2»,
    Lynx.Except.andAlso, hgt, htm]

theorem power_of_10_odd (k : Nat) (hk : 0 < k) (he : k % 2 = 1) :
    «power_of_10/1» (.integer k) = (do let h ← «power_of_10/1» (.integer ((k : Int) - 1)); Erlang.erlang.«*/2» (.integer 10) h) := by
  have hgt := compare_gt_of_pos (a := (k : Int)) (by omega)
  have htm : (k : Int).tmod 2 ≠ 0 := by rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
  rw [«power_of_10/1».eq_2 _ (by simp; omega)]
  simp [Erlang.erlang.«>/2», Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Lynx.Except.andAlso, hgt, htm]

theorem power_of_10_nat (k : Nat) : «power_of_10/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k using Nat.strongRecOn with
  | ind k ih =>
    rcases Nat.eq_zero_or_pos k with rfl | hk
    · rw [show ((0 : Nat) : Int) = 0 from rfl, «power_of_10/1».eq_1]; rfl
    · rcases Nat.mod_two_eq_zero_or_one k with he | ho
      · rw [power_of_10_even k hk he]
        have hh : (k : Int) / 2 = ((k / 2 : Nat) : Int) := by omega
        rw [hh, ih (k / 2) (by omega)]
        simp
        rw [← Int.pow_add]; congr 1; omega
      · rw [power_of_10_odd k hk ho]
        have hh : (k : Int) - 1 = ((k - 1 : Nat) : Int) := by omega
        rw [hh, ih (k - 1) (by omega)]
        simp
        rw [← Int.pow_succ']; congr 1; omega

theorem ten_to_nat (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [show ((0 : Nat) : Int) = 0 from rfl, «ten_to/1».eq_1]; rfl
  | succ k ih =>
    have hgt := compare_gt_of_pos (a := (k : Int) + 1) (by omega)
    rw [«ten_to/1».eq_2 _ (by simp; omega)]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem isGE_of_nonneg {a : Int} (h : 0 ≤ a) : (compare a 0).isGE = true := by
  have : compare a 0 ≠ Ordering.lt := by rw [Ne, Int.compare_eq_lt]; omega
  revert this; cases compare a 0 <;> simp

theorem not_isGE_of_neg {a : Int} (h : a < 0) : (compare a 0).isGE = false := by
  rw [Int.compare_eq_lt.mpr h]; rfl

theorem ten_to_zero : «ten_to/1» (.integer 0) = .ok (.integer 1) :=
  «ten_to/1».eq_1

theorem int_isGE (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem int_isLE (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem integer_and_fraction_nonneg (coef : Int) (e : Nat) :
    «integer_and_fraction/2» (.integer coef) (.integer e) =
      .ok (.tuple #[.integer (coef * 10 ^ e), .integer 0, .integer 0]) := by
  rw [«integer_and_fraction/2»]
  have hge : (compare (e : Int) 0).isGE = true := isGE_of_nonneg (by omega)
  simp [Erlang.erlang.«>=/2», hge, power_of_10_nat]

theorem integer_and_fraction_neg (coef : Int) (hc : 0 ≤ coef) (e : Nat) (he : 0 < e) :
    «integer_and_fraction/2» (.integer coef) (.integer (-(e : Int))) =
      .ok (.tuple #[.integer (coef / 10 ^ e), .integer e, .integer (coef % 10 ^ e)]) := by
  rw [«integer_and_fraction/2»]
  have hlt := not_isGE_of_neg (a := -(e : Int)) (by omega)
  have hpos : (0 : Int) < 10 ^ e := Int.pow_pos (by decide)
  simp [Erlang.erlang.«>=/2», hlt, Erlang.erlang.«-/1», power_of_10_nat,
    Erlang.erlang.«div/2», Erlang.erlang.«rem/2», Int.tdiv_eq_ediv_of_nonneg hc,
    Int.tmod_eq_emod_of_nonneg hc, Int.ne_of_gt hpos]

theorem without_trailing_zeros_zero (v : Term) :
    «without_trailing_zeros/2» (.integer 0) v = .ok (.tuple #[.integer 0, .integer 0]) :=
  «without_trailing_zeros/2».eq_1 v

theorem without_trailing_zeros_pos (f : Nat) (hf : 0 < f) (v : Int) :
    ∃ t z : Nat, «without_trailing_zeros/2» (.integer f) (.integer v) =
        .ok (.tuple #[.integer t, .integer (v - z)]) ∧ t * 10 ^ z = f ∧ t % 10 ≠ 0 := by
  induction f using Nat.strongRecOn generalizing v with
  | ind f ih =>
    rw [«without_trailing_zeros/2».eq_2 _ _ (by simp; omega)]
    have htm : (f : Int).tmod 10 = ((f % 10 : Nat) : Int) := by
      rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
    by_cases h10 : f % 10 = 0
    · obtain ⟨t, z, hw, ht, hr⟩ := ih (f / 10) (by omega) (by omega) (v - 1)
      refine ⟨t, z + 1, ?_, ?_, hr⟩
      · have hm : (f : Int) % 10 = 0 := by omega
        have hd : (f : Int) / 10 = ((f / 10 : Nat) : Int) := by omega
        simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», Erlang.erlang.«div/2», htm, hm]
        rw [hd, hw]
        simp
        omega
      · rw [Nat.pow_succ, ← Nat.mul_assoc, ht]; omega
    · refine ⟨f, 0, ?_, by simp, h10⟩
      have hm : ¬ (f : Int) % 10 = 0 := by omega
      simp [Erlang.erlang.«rem/2», Erlang.erlang.«==/2», htm, hm]

theorem without_trailing_zeros_spec (f e : Nat) (hf : f < 10 ^ e) :
    ∃ t z : Nat, «without_trailing_zeros/2» (.integer f) (.integer e) =
        .ok (.tuple #[.integer t, .integer ((e : Int) - z)]) ∧ z ≤ e ∧ t * 10 ^ z = f ∧
        ((t = 0 ∧ z = e) ∨ t % 10 ≠ 0) := by
  rcases Nat.eq_zero_or_pos f with rfl | hpos
  · refine ⟨0, e, ?_, Nat.le_refl e, by simp, Or.inl ⟨rfl, rfl⟩⟩
    rw [show ((0 : Nat) : Int) = 0 from rfl, without_trailing_zeros_zero]
    simp
  · obtain ⟨t, z, hw, ht, hr⟩ := without_trailing_zeros_pos f hpos e
    have ht0 : 0 < t := by
      rcases Nat.eq_zero_or_pos t with h | h
      · subst h; simp at hr
      · exact h
    have hz : 10 ^ z < 10 ^ e := by
      have : 10 ^ z ≤ t * 10 ^ z := Nat.le_mul_of_pos_left _ ht0
      omega
    exact ⟨t, z, hw, Nat.le_of_lt ((Nat.pow_lt_pow_iff_right (by decide)).mp hz), ht, Or.inr hr⟩


theorem requires_cases (coef exp : Term)
    (requires : Lynx.Except.andAlso
      (Lynx.Except.andAlso (Erlang.erlang.«is_integer/1» coef)
        (Erlang.erlang.«>=/2» coef (Term.integer 0)))
      (Erlang.erlang.«is_integer/1» exp) = .ok Term.true) :
    ∃ c x : Int, coef = .integer c ∧ exp = .integer x ∧ 0 ≤ c := by
  cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Except.andAlso] at requires
  rename_i c
  by_cases hc : 0 ≤ c
  · cases exp <;> simp [hc] at requires
    rename_i x
    exact ⟨c, x, rfl, rfl, hc⟩
  · simp [hc] at requires

theorem decomposition_holds (coef exp : Term)
    (requires : «decomposition:requires/2» coef exp = .ok Term.true) :
    «decomposition:ensures/2» coef exp = .ok Term.true := by
  obtain ⟨c, x, rfl, rfl, hc⟩ := requires_cases coef exp requires
  rw [«decomposition:ensures/2», «from_coefficient/2»]
  rcases Int.lt_or_le x 0 with hx | hx
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, x = -(e : Int) := ⟨x.natAbs, by omega⟩
    have hpos : (0 : Int) < 10 ^ e := Int.pow_pos (by decide)
    rw [integer_and_fraction_neg c hc e (by omega)]
    obtain ⟨fn, hfn⟩ : ∃ n : Nat, c % 10 ^ e = n :=
      ⟨(c % 10 ^ e).toNat, by have := Int.emod_nonneg c (Int.ne_of_gt hpos); omega⟩
    have hlt : fn < 10 ^ e := by
      have := Int.emod_lt_of_pos c hpos
      have h2 : ((10 ^ e : Nat) : Int) = 10 ^ e := by simp
      omega
    obtain ⟨t, z, hw, hz, ht, hr⟩ := without_trailing_zeros_spec fn e hlt
    have hlt' : (fn : Int) < 10 ^ e := by
      have h2 : ((10 ^ e : Nat) : Int) = 10 ^ e := by simp
      omega
    have he : e ≠ 0 := by omega
    have hdm : c / 10 ^ e * 10 ^ e + (fn : Int) = c := by
      rw [← hfn, Int.mul_comm]; exact Int.mul_ediv_add_emod c (10 ^ e)
    simp [hfn, hw]
    simp [«decomposes?/3», Erlang.erlang.«-/1», Erlang.erlang.«max/2», Erlang.erlang.«==/2»,
      Erlang.erlang.«>=/2», Erlang.erlang.«</2», ten_to_nat,
      ten_to_zero, Lynx.Except.andAlso, int_isGE, Int.compare_eq_lt, hlt', he, hdm]
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, x = (e : Int) := ⟨x.toNat, by omega⟩
    rw [integer_and_fraction_nonneg c e]
    simp [without_trailing_zeros_zero]
    by_cases he : e = 0
    · subst he
      simp [«decomposes?/3», Erlang.erlang.«-/1», Erlang.erlang.«max/2», Erlang.erlang.«==/2»,
        Erlang.erlang.«>=/2», Erlang.erlang.«</2», ten_to_zero, Lynx.Except.andAlso,
        Int.compare_eq_lt]
    · simp [«decomposes?/3», Erlang.erlang.«-/1», Erlang.erlang.«max/2», Erlang.erlang.«==/2»,
        Erlang.erlang.«>=/2», Erlang.erlang.«</2», ten_to_zero, ten_to_nat, Lynx.Except.andAlso,
        int_isGE, Int.compare_eq_lt, he]

theorem trailing_zeros_hold (coef exp : Term)
    (requires : «trailing_zeros:requires/2» coef exp = .ok Term.true) :
    «trailing_zeros:ensures/2» coef exp = .ok Term.true := by
  obtain ⟨c, x, rfl, rfl, hc⟩ := requires_cases coef exp requires
  rw [«trailing_zeros:ensures/2», «from_coefficient/2»]
  rcases Int.lt_or_le x 0 with hx | hx
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, x = -(e : Int) := ⟨x.natAbs, by omega⟩
    have hpos : (0 : Int) < 10 ^ e := Int.pow_pos (by decide)
    rw [integer_and_fraction_neg c hc e (by omega)]
    obtain ⟨fn, hfn⟩ : ∃ n : Nat, c % 10 ^ e = n :=
      ⟨(c % 10 ^ e).toNat, by have := Int.emod_nonneg c (Int.ne_of_gt hpos); omega⟩
    have hlt : fn < 10 ^ e := by
      have := Int.emod_lt_of_pos c hpos
      have h2 : ((10 ^ e : Nat) : Int) = 10 ^ e := by simp
      omega
    obtain ⟨t, z, hw, hz, ht, hr⟩ := without_trailing_zeros_spec fn e hlt
    have hvw : (e : Int) - ((e : Int) - z) = (z : Int) := by omega
    have hmul : (t : Int) * 10 ^ z = fn := by exact_mod_cast ht
    have hle : (e : Int) - z ≤ e := by omega
    simp [hfn, hw]
    simp [«trailing_zeros_removed?/1», Erlang.erlang.«==/2», Erlang.erlang.«>=/2»,
      Erlang.erlang.«=</2», Erlang.erlang.«/=/2», Erlang.erlang.«rem/2», Lynx.Except.andAlso,
      Lynx.Except.orElse, int_isGE, hvw, ten_to_nat, hmul, hz, int_isLE, hle]
    rcases hr with ⟨rfl, rfl⟩ | hr
    · simp
    · have ht0 : t ≠ 0 := by intro h; subst h; simp at hr
      have htm : ¬ (t : Int).tmod 10 = 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
      simp [ht0, htm]
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, x = (e : Int) := ⟨x.toNat, by omega⟩
    rw [integer_and_fraction_nonneg c e]
    simp [without_trailing_zeros_zero, «trailing_zeros_removed?/1»,
      Erlang.erlang.«==/2», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Lynx.Except.andAlso,
      Lynx.Except.orElse, ten_to_zero]

/-- `Decimal.new/3` builds the struct for a sign, a natural coefficient and
an exponent. -/
theorem decimal_new_integer (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    Elixir.Decimal.«new/3» (.integer sign) (.integer coef) (.integer exp) =
      .ok (.map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer sign),
        (.atom "coef", .integer coef), (.atom "exp", .integer exp)]) := by
  have hge : (compare (coef : Int) 0).isGE = true := by
    rw [int_isGE]; simp
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge]

/-- O4: an integer and the Decimal of its digits have the same operands. -/
theorem integer_and_decimal_agree_holds (k : Term)
    (hreq : «integer_and_decimal_agree:requires/1» k = .ok Term.true) :
    «integer_and_decimal_agree:ensures/1» k = .ok Term.true := by
  cases k <;> simp [«integer_and_decimal_agree:requires/1», Erlang.erlang.«is_integer/1»] at hreq
  rename_i a
  have h := integer_and_fraction_nonneg (a.natAbs : Int) 0
  simp at h
  simp [«integer_and_decimal_agree:ensures/1», «from_integer/1», «from_decimal/1», «from_coefficient/2»,
    Erlang.erlang.«abs/1», «sign/1»]
  by_cases hn : a < 0 <;>
    simp [hn, decimal_new_integer, Term.getMapKeys, List.find?, h, without_trailing_zeros_zero,
      Erlang.erlang.«=:=/2»]

end Elixir.Localize.Number.PluralRuleLawsTest
