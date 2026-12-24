module

public import Elixir.Localize.Number.PluralRule.OperandsLawsTest

@[expose] public section

/-!
Lemmas for the group "float rounding" of
`Localize.Number.PluralRule.OperandsLawsTest`. `half_even/2` is evaluated
by Euclidean division and its remainder compared with half the scale;
`from_coefficient_tuple` shows the operands are always five integers, so the
code's and the law's reading of them agree. The power and operand lemmas
are those of `Localize.Number.PluralRuleLawsTest`, which a postlude of
another test module cannot import.
-/

set_option linter.unusedSimpArgs false

open Lynx
open Elixir.Localize.Number.PluralRule.Operands

namespace Elixir.Localize.Number.PluralRule.OperandsLawsTest

/-- The map `Decimal.new/3` builds. -/
def dec (s c e : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer s), (.atom "coef", .integer c),
    (.atom "exp", .integer e)]

theorem new3_eval (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    Elixir.Decimal.«new/3» (.integer s) (.integer c) (.integer e) = .ok (dec s c e) := by
  have hge : (compare c 0).isGE = true := by
    by_cases lt : 0 < c
    · rw [Int.compare_eq_gt.mpr lt]; rfl
    · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
  rcases hs with rfl | rfl <;>
    simp [Elixir.Decimal.«new/3», dec, Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge, Term.isMember]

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



/-- The operands are a tuple of five integers. -/
theorem from_coefficient_tuple (c e : Int) (hc : 0 ≤ c) :
    ∃ a b d f g : Int, «from_coefficient/2» (.integer c) (.integer e) =
      .ok (.tuple #[.integer a, .integer b, .integer d, .integer f, .integer g]) := by
  by_cases he : 0 ≤ e
  · have hi := integer_and_fraction_nonneg c e.toNat
    rw [show (e.toNat : Int) = e by omega] at hi
    exact ⟨c * 10 ^ e.toNat, 0, 0, 0, 0, by simp [«from_coefficient/2», hi, without_trailing_zeros_zero]⟩
  · obtain ⟨k, hk, rfl⟩ : ∃ k : Nat, 0 < k ∧ e = -(k : Int) := ⟨(-e).toNat, by omega, by omega⟩
    have hi := integer_and_fraction_neg c hc k hk
    have hX : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
    have r1 := Int.emod_nonneg c (show (10 : Int) ^ k ≠ 0 by omega)
    have r2 := Int.emod_lt_of_pos c hX
    obtain ⟨n, hn⟩ : ∃ n : Nat, c % 10 ^ k = n := ⟨(c % 10 ^ k).toNat, by omega⟩
    have hlt : n < 10 ^ k := by
      have : ((10 ^ k : Nat) : Int) = 10 ^ k := by simp
      omega
    obtain ⟨t, z, hw, -, -, -⟩ := without_trailing_zeros_spec n k hlt
    exact ⟨c / 10 ^ k, k, k - z, n, t, by simp [«from_coefficient/2», hi, hn, hw]⟩

theorem half_even_eval (c s : Int) (hc : 0 ≤ c) (hs : 0 < s) :
    «half_even/2» (.integer c) (.integer s) =
      .ok (.integer (if s < 2 * (c % s) ∨ (2 * (c % s) = s ∧ (c / s) % 2 = 1) then c / s + 1 else c / s)) := by
  have q0 := Int.ediv_nonneg hc (Int.le_of_lt hs)
  have nz : ¬ s = 0 := by omega
  simp [«half_even/2», Erlang.erlang.«div/2», Erlang.erlang.«rem/2», Erlang.erlang.«*/2», nz,
    Int.tdiv_eq_ediv_of_nonneg hc, Int.tmod_eq_emod_of_nonneg hc, Int.tmod_eq_emod_of_nonneg q0,
    Erlang.erlang.«>/2», Erlang.erlang.«==/2», Erlang.erlang.«+/2», Lynx.Except.orElse, Lynx.Except.andAlso]
  by_cases g : s < 2 * (c % s)
  · simp [Int.compare_eq_gt.mpr g, g]
  · have ng : compare (2 * (c % s)) s ≠ .gt := by rw [Ne, Int.compare_eq_gt]; exact g
    by_cases e : 2 * (c % s) = s
    · by_cases o : c / s % 2 = 1 <;> simp [ng, g, e, o]
    · simp [ng, g, e]

theorem half_even_holds (c s : Int) (hc : 0 ≤ c) (hs : 0 < s) :
    «half_even_nearest:ensures/2» (.integer c) (.integer s) = .ok Term.true := by
  have q0 := Int.ediv_nonneg hc (Int.le_of_lt hs)
  have r1 := Int.emod_nonneg c (show s ≠ 0 by omega)
  have r2 := Int.emod_lt_of_pos c hs
  have r3 := Int.mul_ediv_add_emod c s
  simp only [«half_even_nearest:ensures/2», half_even_eval c s hc hs, bind, Except.bind]
  generalize c / s = q at *
  generalize c % s = r at *
  have two : ∀ k : Int, (2 * k) * s = 2 * (s * k) := by
    intro k; rw [Int.mul_assoc, Int.mul_comm k s]
  by_cases up : s < 2 * r ∨ 2 * r = s ∧ q % 2 = 1
  · simp only [up, ↓reduceIte]
    have hd : 2 * c - 2 * (q + 1) * s = 2 * r - 2 * s := by
      rw [two, Int.mul_add, Int.mul_one]; omega
    have odd : 2 * r = s → (q + 1) % 2 = 0 := by intro h; omega
    simp [«nearest_even?/3», Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«-/1», hd,
      Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«/=/2», Erlang.erlang.«==/2»,
      Erlang.erlang.«rem/2», Lynx.Except.andAlso, Lynx.Except.orElse, int_isGE, int_isLE,
      Int.tmod_eq_emod_of_nonneg (show 0 ≤ q + 1 by omega), show 0 ≤ q + 1 by omega,
      show 2 * r - 2 * s ≤ s by omega, show -s ≤ 2 * r - 2 * s by omega, show ¬ 2 * r - 2 * s = s by omega]
    by_cases e : 2 * r = s
    · simp [show 2 * r - 2 * s = -s by omega, odd e]
    · simp [show ¬ 2 * r - 2 * s = -s by omega]
  · simp only [up, ↓reduceIte]
    have hd : 2 * c - 2 * q * s = 2 * r := by rw [two]; omega
    simp [«nearest_even?/3», Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«-/1», hd,
      Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«/=/2», Erlang.erlang.«==/2»,
      Erlang.erlang.«rem/2», Lynx.Except.andAlso, Lynx.Except.orElse, int_isGE, int_isLE,
      Int.tmod_eq_emod_of_nonneg q0, q0, show 2 * r ≤ s by omega, show -s ≤ 2 * r by omega,
      show ¬ 2 * r = -s by omega]
    by_cases e : 2 * r = s
    · simp [e, show q % 2 = 0 by omega]
    · simp [e]

theorem exact_key_integer_holds (n : Int) :
    «exact_key_of_integer:ensures/1» (.integer n) = .ok Term.true := by
  simp [«exact_key_of_integer:ensures/1», «exact_key/1», Term.getMapKeys, Erlang.erlang.«trunc/1»,
    Erlang.erlang.«==/2»]

theorem exact_key_decimal_holds (s c e : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «exact_key_of_decimal:ensures/3» (.integer s) (.integer c) (.integer e) = .ok Term.true := by
  simp only [«exact_key_of_decimal:ensures/3», new3_eval s c e hs hc, bind, Except.bind]
  by_cases he : 0 ≤ e
  · have hi := integer_and_fraction_nonneg c e.toNat
    have ht := ten_to_nat e.toNat
    rw [show (e.toNat : Int) = e by omega] at hi ht
    simp [«exact_key/1», dec, Term.getMapKeys, Term.isMember, hi, «exact_key?/4», Erlang.erlang.«>=/2»,
      int_isGE, he, ht, Erlang.erlang.«*/2», Lynx.Except.guard, Int.mul_assoc]
  · obtain ⟨k, hk, rfl⟩ : ∃ k : Nat, 0 < k ∧ e = -(k : Int) := ⟨(-e).toNat, by omega, by omega⟩
    have hi := integer_and_fraction_neg c hc k hk
    have ht := ten_to_nat k
    have hX : (0 : Int) < 10 ^ k := Int.pow_pos (by decide)
    have nz : ¬ (10 : Int) ^ k = 0 := by omega
    have hlt : ¬ (0 : Int) ≤ -(k : Int) := by omega
    have k0 : ¬ k = 0 := by omega
    by_cases z : c % 10 ^ k = 0
    · simp [«exact_key/1», dec, Term.getMapKeys, Term.isMember, hi, «exact_key?/4», Erlang.erlang.«>=/2»,
        int_isGE, hlt, k0, ht, Erlang.erlang.«*/2», Lynx.Except.guard, z, Erlang.erlang.«-/1»,
        Erlang.erlang.«rem/2», Erlang.erlang.«div/2», Erlang.erlang.«==/2», nz,
        Int.tdiv_eq_ediv_of_nonneg hc, Int.tmod_eq_emod_of_nonneg hc]
    · simp [«exact_key/1», dec, Term.getMapKeys, Term.isMember, hi, «exact_key?/4», Erlang.erlang.«>=/2»,
        int_isGE, hlt, k0, ht, Erlang.erlang.«*/2», Lynx.Except.guard, z, Erlang.erlang.«-/1»,
        Erlang.erlang.«rem/2», Erlang.erlang.«div/2», Erlang.erlang.«==/2», nz,
        Int.tdiv_eq_ediv_of_nonneg hc, Int.tmod_eq_emod_of_nonneg hc, new3_eval s c _ hs hc]


theorem half_even_nonneg (c s : Int) (hc : 0 ≤ c) (hs : 0 < s) :
    ∃ q : Int, 0 ≤ q ∧ «half_even/2» (.integer c) (.integer s) = .ok (.integer q) := by
  have q0 := Int.ediv_nonneg hc (Int.le_of_lt hs)
  rw [half_even_eval c s hc hs]
  split <;> exact ⟨_, by omega, rfl⟩

theorem rounded_operands_holds (s c e r : Int) (hs : s = 1 ∨ s = -1) (hc : 0 ≤ c) :
    «rounded_operands_read:ensures/4» (.integer s) (.integer c) (.integer e) (.integer r) = .ok Term.true := by
  simp only [«rounded_operands_read:ensures/4», new3_eval s c e hs hc, bind, Except.bind]
  by_cases few : -r ≤ e
  · obtain ⟨a, b, d, f, g, h⟩ := from_coefficient_tuple c e hc
    simp [«rounded_operands/2», «shown/3», dec, Term.getMapKeys, Erlang.erlang.«>=/2», Erlang.erlang.«-/1»,
      int_isGE, few, h, Lynx.Except.guard, Lynx.Except.tryWith, «shown_operands/1»]
  · obtain ⟨k, hk⟩ : ∃ k : Nat, -e - r = k := ⟨(-e - r).toNat, by omega⟩
    have hp := power_of_10_nat k
    have ht := ten_to_nat k
    rw [← hk] at hp ht
    obtain ⟨q, q0, hq⟩ := half_even_nonneg c (10 ^ k) hc (Int.pow_pos (by decide))
    obtain ⟨a, b, d, f, g, h⟩ := from_coefficient_tuple q (-r) q0
    simp [«rounded_operands/2», «shown/3», dec, Term.getMapKeys, Erlang.erlang.«>=/2», Erlang.erlang.«-/1»,
      Erlang.erlang.«-/2», int_isGE, few, h, Lynx.Except.guard, Lynx.Except.tryWith, «shown_operands/1»,
      hp, ht, hq]

end Elixir.Localize.Number.PluralRule.OperandsLawsTest
