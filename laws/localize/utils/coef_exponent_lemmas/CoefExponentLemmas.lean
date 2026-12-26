module

public import Elixir.Localize.Utils.MathLawsTest

@[expose] public section

/-!
Lemmas for `decimal_normal_form/3` in the group "normal form" of
`Localize.Utils.MathLawsTest`. `to_digits_decimal_full` reads a positive
`Decimal`'s coefficient without its trailing zeros as `L` digits that
spell `S`, with `10^(L-1) <= S < 10^L`; `coef_exponent_eval` puts the
point after the first of them, so the mantissa is `S` at exponent
`1 - L` and the exponent is the place less one. `unit_holds` and
`same_holds` then evaluate `unit?/2` and `same_value?/4`. The digit,
reduce and `Decimal.new/3` lemmas repeat those in `digits_lemmas` and
`digit_count_lemmas`, which belong to another test module's group.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.MathLawsTest

/-- The number digits spell, read after `value`. -/
def spell : List Int → Int → Int
  | [], value => value
  | digit :: digits, value => spell digits (value * 10 + digit)

theorem spell_shift (digits : List Int) (value : Int) :
    spell digits value = value * 10 ^ digits.length + spell digits 0 := by
  induction digits generalizing value with
  | nil => simp [spell]
  | cons digit digits ih =>
    simp only [spell, List.length_cons]
    rw [ih (value * 10 + digit), ih (0 * 10 + digit)]
    simp [Int.pow_succ', Int.add_mul, Int.mul_assoc]
    omega

theorem spell_append (front back : List Int) (value : Int) :
    spell (front ++ back) value = spell back (spell front value) := by
  induction front generalizing value with
  | nil => rfl
  | cons digit digits ih => exact ih _

theorem spell_bounds (digits : List Int) (h : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) :
    0 ≤ spell digits 0 ∧ spell digits 0 < 10 ^ digits.length := by
  induction digits with
  | nil => simp [spell]
  | cons digit digits ih =>
    have hd := h digit (by simp)
    have ⟨lo, hi⟩ := ih (fun d m => h d (by simp [m]))
    have hp : (0 : Int) < 10 ^ digits.length := Int.pow_pos (by decide)
    simp only [spell, List.length_cons]
    rw [spell_shift digits (0 * 10 + digit), Int.pow_succ']
    constructor
    · have := Int.mul_nonneg (show (0 : Int) ≤ 0 * 10 + digit by omega) (Int.le_of_lt hp); omega
    · have : (0 * 10 + digit) * 10 ^ digits.length ≤ 9 * 10 ^ digits.length :=
        Int.mul_le_mul_of_nonneg_right (by omega) (Int.le_of_lt hp)
      omega

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

/-- The guard `integer == 0.0` that opens `to_digits/1` fails for any other integer. -/
theorem integer_ne_float_zero (n : Int) (h : n ≠ 0) :
    Erlang.erlang.«==/2» (.integer n) (.float ⟨false, 0, 0⟩) = .ok Term.false := by
  simp [Erlang.erlang.«==/2», h]

/-- `strip_trailing_zeros/2` moves every trailing zero of a positive coefficient into the exponent. -/
theorem strip_zeros (coef : Nat) (positive : 0 < coef) : ∀ (exp : Int), ∃ (stripped zeros : Nat),
    Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2» (.integer coef) (.integer exp) =
      .ok (.tuple #[.integer stripped, .integer (exp + zeros)]) ∧
    coef = stripped * 10 ^ zeros ∧ 0 < stripped := by
  induction coef using Nat.strongRecOn with
  | ind coef ih =>
    intro exp
    by_cases divisible : coef % 10 = 0
    · obtain ⟨stripped, zeros, hs, hc, hp⟩ := ih (coef / 10) (by omega) (by omega) (exp + 1)
      refine ⟨stripped, zeros + 1, ?_, ?_, hp⟩
      · rw [Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2».eq_def]
        have hmod : ((coef : Int)).tmod 10 = 0 := by
          rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
        have hdiv : (coef : Int) / 10 = ((coef / 10 : Nat) : Int) := by omega
        have hexp : exp + ((zeros : Int) + 1) = exp + 1 + zeros := by omega
        simp [hmod, Erlang.erlang.«rem/2»]
        rw [hdiv, hexp]
        exact hs
      · rw [Nat.pow_succ]; have := Nat.div_add_mod coef 10; rw [divisible] at this
        rw [← Nat.mul_assoc, ← hc]; omega
    · refine ⟨coef, 0, ?_, by simp, positive⟩
      rw [Elixir.Localize.Utils.Decimal.«strip_trailing_zeros/2».eq_def]
      have hmod : ((coef : Int)).tmod 10 ≠ 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
      simp [hmod, Erlang.erlang.«rem/2»]

/-- A map is never equal to a float, so the `Decimal` clause of `to_digits/1` is reached. -/
theorem map_ne_float (entries : List (Term × Term)) (f : Term.FiniteFloat) :
    Erlang.erlang.«==/2» (.map entries) (.float f) = .ok Term.false := by
  have : ∃ n, Term.fuel (.map entries) (.float f) = n + 1 := ⟨Term.fuel (.map entries) (.float f) - 1, by
    simp [Term.fuel]⟩
  obtain ⟨n, hn⟩ := this
  simp [Erlang.erlang.«==/2», hn, Term.compare, Term.Compare.compareStep]

/-- The `Decimal` struct `Decimal.new/3` builds from integers. -/
def decimalMap (sign coef exp : Int) : Term :=
  .map [(.atom "__struct__", .atom "Elixir.Decimal"), (.atom "sign", .integer sign),
    (.atom "coef", .integer coef), (.atom "exp", .integer exp)]

theorem reduce_positive (sign : Int) (coef : Nat) (exp : Int) (positive : 0 < coef) :
    ∃ (stripped zeros : Nat), Elixir.Localize.Utils.Decimal.«reduce/1» (decimalMap sign coef exp) =
      .ok (decimalMap sign stripped (exp + zeros)) ∧ coef = stripped * 10 ^ zeros ∧ 0 < stripped := by
  obtain ⟨stripped, zeros, hs, hc, hp⟩ := strip_zeros coef positive exp
  refine ⟨stripped, zeros, ?_, hc, hp⟩
  have hne : (coef : Int) ≠ 0 := by omega
  rw [Elixir.Localize.Utils.Decimal.«reduce/1».eq_def]
  simp [decimalMap, Term.getMapKeys, hs]
  split
  · rename_i heq; simp at heq; omega
  · simp [Erlang.maps.«update/3», Term.mapLookup, Term.mapPut]
    done

theorem decimal_new_integer (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    Elixir.Decimal.«new/3» (.integer sign) (.integer coef) (.integer exp) = .ok (decimalMap sign coef exp) := by
  have hge : (compare (coef : Int) 0).isGE = true := by
    rw [isGE_decide]; simp
  rcases hs with rfl | rfl <;>
    simp [decimalMap, Elixir.Decimal.«new/3», Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge]

/-- `Integer.digits/3` puts the digits of `n` in front of `acc`, as many as `n` has. -/
theorem digits_counted (n : Nat) : ∀ (acc : List Int), ∃ front : List Int,
    Elixir.Integer.«digits/3» (.integer n) (.integer 10) (Term.list (acc.map .integer)) =
      .ok (Term.list ((front ++ acc).map .integer)) ∧
    spell front 0 = n ∧ (∀ d ∈ front, 0 ≤ d ∧ d ≤ 9) ∧ (n = 0 → front = []) ∧
    (0 < n → 10 ^ (front.length - 1) ≤ n) := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases zero : n = 0
    · subst zero
      refine ⟨[], ?_, rfl, by simp, fun _ => rfl, by omega⟩
      rw [Elixir.Integer.«digits/3».eq_def]; simp
    · obtain ⟨front, hf, hs, hb, hz, hl⟩ := ih (n / 10) (by omega) ((n % 10 : Nat) :: acc)
      refine ⟨front ++ [((n % 10 : Nat) : Int)], ?_, ?_, ?_, by omega, ?_⟩
      · rw [Elixir.Integer.«digits/3».eq_def]
        split
        · rename_i heq; simp at heq; omega
        · have hmod : ((n : Int)).tmod 10 = ((n % 10 : Nat) : Int) := by
            rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
          simp [hmod, Erlang.erlang.«rem/2»]
          simpa using hf
      · rw [spell_append, hs]; simp [spell]; omega
      · intro d member
        rcases List.mem_append.mp member with member | member
        · exact hb d member
        · simp at member; subst member; omega
      · intro _
        by_cases small : n / 10 = 0
        · rw [hz small]; simp; omega
        · have h := hl (by omega)
          have hpos : 0 < front.length := by
            rcases front with _ | _
            · simp [spell] at hs; omega
            · simp
          simp only [List.length_append, List.length_singleton, Nat.add_sub_cancel]
          rw [show front.length = front.length - 1 + 1 by omega, Nat.pow_succ]
          omega

theorem isLE_decide (a b : Int) : (compare a b).isLE = decide (a ≤ b) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega


/-- The digits `Integer.digits/1` gives a positive integer: they spell it, and there are as many as it has. -/
theorem integer_digits_full (m : Nat) (h : m ≠ 0) : ∃ digits : List Int,
    «integer_digits/1» (.integer m) = .ok (Term.list (digits.map .integer)) ∧
    spell digits 0 = m ∧ (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) ∧ 1 ≤ digits.length ∧
    10 ^ (digits.length - 1) ≤ m ∧ m < 10 ^ digits.length := by
  obtain ⟨front, hf, hs, hb, -, hl⟩ := digits_counted m []
  have hpos : 1 ≤ front.length := by
    rcases front with _ | _
    · simp [spell] at hs; omega
    · simp
  have hi := (spell_bounds front hb).2
  rw [hs] at hi
  refine ⟨front, ?_, hs, hb, hpos, hl (by omega), by exact_mod_cast hi⟩
  simp only [List.append_nil, List.map_nil] at hf
  simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
  split
  · rename_i heq; simp at heq; omega
  · rfl

/-- `to_digits/1` on a positive integer. -/
theorem to_digits_positive_full (m : Nat) (positive : 0 < m) : ∃ digits : List Int,
    «to_digits/1» (.integer m) =
      .ok (.tuple #[Term.list (digits.map .integer), .integer digits.length, .integer 1]) ∧
    spell digits 0 = m ∧ (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) ∧ 1 ≤ digits.length ∧
    10 ^ (digits.length - 1) ≤ m ∧ m < 10 ^ digits.length := by
  obtain ⟨digits, hd, hs, hb, h1, lo, hi⟩ := integer_digits_full m (by omega)
  refine ⟨digits, ?_, hs, hb, h1, lo, hi⟩
  have hm : (m : Int) ≠ 0 := by omega
  have hnn : (0 : Int) ≤ m := by omega
  generalize hn : (m : Int) = n at hm hnn hd
  rw [«to_digits/1».eq_def]
  simp [integer_ne_float_zero n hm, hm, Term.getMapKeys, hd, hnn]

/-- `to_digits/1` on a positive `Decimal`: the digits of its coefficient without trailing zeros. -/
theorem to_digits_decimal_full (sign : Int) (coef : Nat) (exp : Int) (positive : 0 < coef) :
    ∃ (digits : List Int) (stripped zeros : Nat),
      «to_digits/1» (decimalMap sign coef exp) =
        .ok (.tuple #[Term.list (digits.map .integer), .integer (digits.length + (exp + zeros)), .integer sign]) ∧
      spell digits 0 = stripped ∧ (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) ∧ coef = stripped * 10 ^ zeros ∧
      1 ≤ digits.length ∧ 10 ^ (digits.length - 1) ≤ stripped ∧ stripped < 10 ^ digits.length := by
  obtain ⟨stripped, zeros, hr, hc, hp⟩ := reduce_positive sign coef exp positive
  obtain ⟨digits, hd, hs, hb, h1, lo, hi⟩ := to_digits_positive_full stripped hp
  refine ⟨digits, stripped, zeros, ?_, hs, hb, hc, h1, lo, hi⟩
  rw [«to_digits/1».eq_def]
  simp only [decimalMap] at hr ⊢
  simp [map_ne_float, Term.getMapKeys, hr, hd]
  done

/-- `Integer.undigits/3` reads digits in base ten. -/
theorem undigits_eval (digits : List Int) (hb : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) (acc : Int) :
    Elixir.Integer.«undigits/3» (Term.list (digits.map .integer)) (.integer 10) (.integer acc) =
      .ok (.integer (spell digits acc)) := by
  induction digits generalizing acc with
  | nil => rw [Elixir.Integer.«undigits/3».eq_def]; simp [spell]
  | cons digit digits ih =>
    have hd := hb digit (by simp)
    have hge : ¬ (10 ≤ digit) := by omega
    have hle : ¬ (digit ≤ -10) := by omega
    rw [Elixir.Integer.«undigits/3».eq_def]
    simp [Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«-/1»,
      isGE_decide, isLE_decide, hge, hle, Lynx.Except.andAlso, Lynx.Except.orElse, Term.true, Term.false,
      spell, ih (fun d m => hb d (by simp [m]))]


/-- `coef_exponent/1` on a positive `Decimal`: its stripped coefficient with the point after the first digit. -/
theorem coef_exponent_eval (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) (positive : 0 < coef) :
    ∃ (length stripped zeros : Nat),
      Elixir.Localize.Utils.Math.«coef_exponent/1» (decimalMap sign coef exp) =
        .ok (.tuple #[decimalMap sign stripped (1 - length), .integer (length + (exp + zeros) - 1)]) ∧
      coef = stripped * 10 ^ zeros ∧ 1 ≤ length ∧ 10 ^ (length - 1) ≤ stripped ∧ stripped < 10 ^ length := by
  obtain ⟨digits, S, z, ht, hs', hb, hc, h1, lo, hi⟩ := to_digits_decimal_full sign coef exp positive
  refine ⟨digits.length, S, z, ?_, hc, h1, lo, hi⟩
  have hu := undigits_eval digits hb 0
  rw [hs'] at hu
  have hn := decimal_new_integer sign hs S (1 - digits.length)
  simp only [decimalMap] at ht hn ⊢
  simp [Elixir.Localize.Utils.Math.«coef_exponent/1», Elixir.Localize.Utils.Math.«coef_exponent_digits/1», ht,
    «to_number/2», «to_decimal/1», Term.getMapKeys, Elixir.Integer.«undigits/1», Elixir.Integer.«undigits/2»,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», isGE_decide, hu, hn, Lynx.Except.andAlso, Term.true]


/-- `unit?/2` holds of `L` digits with the point after the first. -/
theorem unit_holds (S L : Nat) (h1 : 1 ≤ L) (lo : 10 ^ (L - 1) ≤ S) (hi : S < 10 ^ L) :
    «unit?/2» (.integer S) (.integer (1 - L)) = .ok Term.true := by
  by_cases one : L = 1
  · subst one
    have h0 : (S : Int) < 10 := by simp at hi; omega
    have h1' : (1 : Int) ≤ S := by simp at lo; omega
    have hle : (compare (1 : Int) S).isLE = true := by rw [isLE_decide]; simpa using h1'
    have hlt : compare (S : Int) 10 = Ordering.lt := Int.compare_eq_lt.mpr h0
    have t0 := ten_to_power 0
    simp at t0
    simp [«unit?/2», Erlang.erlang.«>=/2», t0, Erlang.erlang.«=</2», Erlang.erlang.«</2», hle, hlt,
      Lynx.Except.andAlso, Term.true]
  · have hk := ten_to_power (L - 1)
    rw [show ((L - 1 : Nat) : Int) = -(1 - (L : Int)) by omega] at hk
    have hng : ¬ ((L : Int) ≤ 1) := by omega
    have lo' : ((10 : Int) ^ (L - 1)) ≤ S := by exact_mod_cast lo
    have hi' : (S : Int) < 10 * 10 ^ (L - 1) := by
      have : (10 : Int) * 10 ^ (L - 1) = 10 ^ L := by
        rw [← Int.pow_succ']; congr 1; omega
      rw [this]; exact_mod_cast hi
    have hle : (compare ((10 : Int) ^ (L - 1)) S).isLE = true := by rw [isLE_decide]; simpa using lo'
    have hlt : compare (S : Int) (10 * 10 ^ (L - 1)) = Ordering.lt := Int.compare_eq_lt.mpr hi'
    simp [«unit?/2», Erlang.erlang.«>=/2», isGE_decide, hng, Erlang.erlang.«-/1», hk,
      Erlang.erlang.«=</2», Erlang.erlang.«</2», hle, hlt, Lynx.Except.andAlso, Term.true]

/-- `same_value?/4` holds of a coefficient and its zeros moved into the exponent. -/
theorem same_holds (S z : Nat) (exp : Int) :
    «same_value?/4» (.integer S) (.integer (exp + z)) (.integer ((S * 10 ^ z : Nat) : Int)) (.integer exp) =
      .ok Term.true := by
  have hz := ten_to_power z
  rw [show ((z : Nat) : Int) = exp + z - exp by omega] at hz
  have hge : (compare (exp + z) exp).isGE = true := by rw [isGE_decide]; simp; omega
  simp [«same_value?/4», Erlang.erlang.«>=/2», hge, hz, Erlang.erlang.«==/2», Term.true]


theorem to_digits_decimal_zero (sign exp : Int) :
    «to_digits/1» (decimalMap sign 0 exp) = .ok (.tuple #[Term.list [.integer 0], .integer 1, .integer sign]) := by
  have hz : «to_digits/1» (.integer 0) = .ok (.tuple #[Term.list [.integer 0], .integer 1, .integer 1]) := by
    rw [«to_digits/1».eq_def]; simp [Erlang.erlang.«==/2»]
  rw [«to_digits/1».eq_def]
  simp [decimalMap, map_ne_float, Term.getMapKeys, Elixir.Localize.Utils.Decimal.«reduce/1»,
    Erlang.maps.«update/3», Term.mapLookup, Term.mapPut, hz]
  simp [Erlang.erlang.«length/1»]

/-- The law's `ensures`. -/
theorem normal_form_holds (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    «decimal_normal_form:ensures/3» (.integer sign) (.integer coef) (.integer exp) = .ok Term.true := by
  by_cases zero : coef = 0
  · subst zero
    have hnew := decimal_new_integer sign hs 0 exp
    have hzero := decimal_new_integer sign hs 0 0
    have ht := to_digits_decimal_zero sign exp
    have hu := undigits_eval [0] (by simp) 0
    simp only [Int.natCast_zero] at hnew hzero
    simp [spell] at hu
    have hlen : Erlang.erlang.«length/1» (Term.list [Term.integer 0]) = .ok (.integer 1) := by
      simp [Erlang.erlang.«length/1»]
    simp only [decimalMap] at hnew hzero ht
    simp [«decimal_normal_form:ensures/3», hnew, Elixir.Localize.Utils.Math.«coef_exponent/1»,
      Elixir.Localize.Utils.Math.«coef_exponent_digits/1», ht, «to_number/2», «to_decimal/1», Term.getMapKeys,
      Elixir.Integer.«undigits/1», Elixir.Integer.«undigits/2», Erlang.erlang.«is_integer/1»,
      Erlang.erlang.«>=/2», isGE_decide, hu, hlen, hzero, «normalized?/4», Erlang.erlang.«==/2», Lynx.Except.andAlso,
      Term.true]
  · obtain ⟨L, S, z, hc_eval, hc, h1, lo, hi⟩ := coef_exponent_eval sign hs coef exp (by omega)
    have hpos : 0 < S := by
      rcases Nat.eq_zero_or_pos S with h | h
      · subst h; simp at hc; omega
      · exact h
    have hu := unit_holds S L h1 lo hi
    have hv := same_holds S z exp
    rw [← hc] at hv
    rw [show (exp + z : Int) = (1 - L) + (L + (exp + z) - 1) by omega] at hv
    have hgt : compare (coef : Int) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    have hne : (coef : Int) ≠ 0 := by omega
    have hnew := decimal_new_integer sign hs coef exp
    simp only [decimalMap] at hnew hc_eval
    generalize hC : (coef : Int) = C at hne hgt hv hnew hc_eval
    simp [«decimal_normal_form:ensures/3», hnew, hc_eval, «normalized?/4», Term.getMapKeys, hne,
      Erlang.erlang.«>/2», hgt, Erlang.erlang.«==/2», hu, hv, Lynx.Except.andAlso,
      Term.true]

end Elixir.Localize.Utils.MathLawsTest
