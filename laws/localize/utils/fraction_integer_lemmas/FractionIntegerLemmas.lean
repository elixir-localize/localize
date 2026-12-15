module

public import FractionDigitsLemmas

@[expose] public section

/-!
Lemmas for `fraction_as_integer_below_point/3` in the group "fraction
digits" of `Localize.Utils.DigitsLawsTest`. `to_tuple/1` splits a
`Decimal`'s coefficient at the point whatever its sign
(`to_tuple_signed`), and `fraction_as_integer/1` reads the fraction
digits with `Integer.undigits/1` (`fraction_digits_read`), or gives zero
when there are none (`fraction_nil`). `below_point_holds` takes the three
places the point can fall: after the digits (no fraction), before them
(leading zeros, which add nothing, and the whole coefficient below the
point) and inside them (the digits after the split, which are the
coefficient's remainder by ten to the places). The digit lemmas from
`Localize.Utils.MathLawsTest`'s "normal form" group are copied here,
since a postlude cannot import another test module's.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

theorem spell_shift (digits : List Int) (value : Int) :
    spell digits value = value * 10 ^ digits.length + spell digits 0 := by
  induction digits generalizing value with
  | nil => simp [spell]
  | cons digit digits ih =>
    simp only [spell, List.length_cons]
    rw [ih (value * 10 + digit), ih (0 * 10 + digit)]
    simp [Int.pow_succ', Int.add_mul, Int.mul_assoc]
    omega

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

/-- `Integer.digits/3` puts the digits of `n`, each from 0 to 9, in front of `acc`. -/
theorem digits_spell_bounded (n : Nat) : ∀ (acc : List Int), ∃ front : List Int,
    Elixir.Integer.«digits/3» (.integer n) (.integer 10) (Term.list (acc.map .integer)) =
      .ok (Term.list ((front ++ acc).map .integer)) ∧
    spell front 0 = n ∧ ∀ d ∈ front, 0 ≤ d ∧ d ≤ 9 := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases zero : n = 0
    · subst zero
      refine ⟨[], ?_, rfl, by simp⟩
      rw [Elixir.Integer.«digits/3».eq_def]; simp
    · obtain ⟨front, hf, hs, hb⟩ := ih (n / 10) (by omega) ((n % 10 : Nat) :: acc)
      refine ⟨front ++ [((n % 10 : Nat) : Int)], ?_, ?_, ?_⟩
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

theorem decimal_new_integer (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    Elixir.Decimal.«new/3» (.integer sign) (.integer coef) (.integer exp) = .ok (decimalMap sign coef exp) := by
  have hge : (compare (coef : Int) 0).isGE = true := by
    rw [isGE_decide]; simp
  rcases hs with rfl | rfl <;>
    simp [decimalMap, Elixir.Decimal.«new/3», Lynx.Except.andAlso, Lynx.Except.orElse,
      Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=:=/2», hge]

/-- `Integer.undigits/3` reads digits in base ten. -/
theorem integer_undigits_eval (digits : List Int) (hb : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) (acc : Int) :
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


/-- The digits of any coefficient: at least one, each from 0 to 9, spelling it. -/
theorem integer_digits_bounded (coef : Nat) : ∃ digits : List Int,
    «integer_digits/1» (.integer coef) = .ok (Term.list (digits.map .integer)) ∧ spell digits 0 = coef ∧
    (∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) ∧ digits ≠ [] := by
  by_cases zero : coef = 0
  · subst zero
    exact ⟨[0], by simpa using integer_digits_zero, rfl, by simp, by simp⟩
  · obtain ⟨front, hf, hs, hb⟩ := digits_spell_bounded coef []
    have hne : front ≠ [] := by intro h; subst h; simp [spell] at hs; omega
    refine ⟨front, ?_, hs, hb, hne⟩
    simp only [List.append_nil, List.map_nil] at hf
    simp [«integer_digits/1», Elixir.Integer.«digits/1», Elixir.Integer.«digits/2», hf]
    split
    · rename_i heq; simp at heq; omega
    · rfl

/-- `to_tuple/1` on a `Decimal` of either sign splits its coefficient's digits at the point. -/
theorem to_tuple_signed (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int)
    (digits whole fraction : Term)
    (hd : «integer_digits/1» (.integer coef) = .ok digits)
    (hp : «split_at_point/2» digits (.integer exp) = .ok (.tuple #[whole, fraction])) :
    «to_tuple/1» (decimalMap sign coef exp) = .ok (.tuple #[whole, fraction, .integer sign]) := by
  rcases hs with rfl | rfl <;> simp [«to_tuple/1», decimalMap, Term.getMapKeys, hd, hp, Erlang.erlang.«==/2»]

/-- `fraction_as_integer/1` on a split with no fraction. -/
theorem fraction_nil (whole : Term) (sign : Int) :
    «fraction_as_integer/1» (.tuple #[whole, .nil, .integer sign]) = .ok (.integer 0) := by
  rw [«fraction_as_integer/1».eq_def]; rfl

/-- `fraction_as_integer/1` reads fraction digits from 0 to 9 as one integer. -/
theorem fraction_digits_read (whole : Term) (fraction : List Int) (hne : fraction ≠ [])
    (hb : ∀ d ∈ fraction, 0 ≤ d ∧ d ≤ 9) (sign : Int) :
    «fraction_as_integer/1» (.tuple #[whole, Term.list (fraction.map .integer), .integer sign]) =
      .ok (.integer (spell fraction 0)) := by
  have hu := integer_undigits_eval fraction hb 0
  obtain ⟨x, rest, rfl⟩ : ∃ x rest, fraction = x :: rest := by
    cases fraction with
    | nil => exact absurd rfl hne
    | cons x rest => exact ⟨x, rest, rfl⟩
  simp only [List.map_cons, Term.list] at hu ⊢
  rw [«fraction_as_integer/1».eq_def]
  simp [Erlang.erlang.«is_list/1», Elixir.Integer.«undigits/1», Elixir.Integer.«undigits/2»,
    Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», isGE_decide, Lynx.Except.andAlso, Term.true, hu]


/-- `fraction_as_integer/1` on a `Decimal` reads the tuple `to_tuple/1` gives. -/
theorem fraction_of_decimal (sign coef exp : Int) (t : Term)
    (ht : «to_tuple/1» (decimalMap sign coef exp) = .ok t) :
    «fraction_as_integer/1» (decimalMap sign coef exp) = «fraction_as_integer/1» t := by
  rw [«fraction_as_integer/1».eq_def]
  simp only [decimalMap] at ht ⊢
  simp [ht]

/-- Leading zeros add nothing to the digits' value. -/
theorem spell_leading (count : Nat) (digits : List Int) :
    spell (List.replicate count 0 ++ digits) 0 = spell digits 0 := by
  rw [spell_append, spell_zeros]; simp

/-- The part of `coef` below the point, for `fraction_as_integer_below_point/3`. -/
theorem below_point_holds (sign : Int) (hs : sign = 1 ∨ sign = -1) (coef : Nat) (exp : Int) :
    «fraction_as_integer_below_point:ensures/3» (.integer sign) (.integer coef) (.integer exp) =
      .ok Term.true := by
  obtain ⟨digits, hd, hspell, hb, hne⟩ := integer_digits_bounded coef
  have hbound := (spell_bounds digits hb).2
  rw [hspell] at hbound
  by_cases after : 0 ≤ exp
  · obtain ⟨e, rfl⟩ : ∃ e : Nat, exp = e := ⟨exp.toNat, by omega⟩
    have ht := to_tuple_signed sign hs coef e _ _ _ hd (point_after _ e)
    simp [«fraction_as_integer_below_point:ensures/3», decimal_new_integer sign hs, fraction_of_decimal _ _ _ _ ht,
      fraction_nil, «below_point/2», Erlang.erlang.«>=/2», isGE_decide, Erlang.erlang.«==/2»]
  · obtain ⟨e, he⟩ : ∃ e : Nat, exp = -(e : Int) := ⟨(-exp).toNat, by omega⟩
    subst he
    have positive : 0 < e := by omega
    have hten : «ten_to/1» (.integer (e : Int)) = .ok (.integer ((10 : Int) ^ e)) := ten_to_power e
    have hpow : (0 : Int) < 10 ^ e := Int.pow_pos (by decide)
    by_cases short : digits.length ≤ e
    · have hp := point_before (digits.map .integer) e positive (by simpa using short)
      have hf : List.replicate (e - (digits.map Term.integer).length) (Term.integer 0) ++ digits.map .integer =
          (List.replicate (e - digits.length) 0 ++ digits).map .integer := by simp
      rw [hf] at hp
      have ht := to_tuple_signed sign hs coef (-(e : Int)) _ _ _ hd hp
      have hr := fraction_digits_read (Term.list [.integer 0]) (List.replicate (e - digits.length) 0 ++ digits)
        (by simp [hne]) (by
          intro d hm
          simp at hm
          rcases hm with ⟨_, rfl⟩ | hm
          · decide
          · exact hb d hm) sign
      rw [spell_leading, hspell] at hr
      simp only [List.map_append, List.map_replicate] at hr
      have hle : (10 : Int) ^ digits.length ≤ 10 ^ e := by
        have h : ((10 ^ digits.length : Nat) : Int) ≤ ((10 ^ e : Nat) : Int) :=
          Int.ofNat_le.mpr (Nat.pow_le_pow_right (by decide) short)
        simpa using h
      have hlt : (coef : Int) < 10 ^ e := Int.lt_of_lt_of_le hbound hle
      have hmod : (coef : Int).tmod (10 ^ e) = coef := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega)]; exact Int.emod_eq_of_lt (by omega) hlt
      simp [«fraction_as_integer_below_point:ensures/3», decimal_new_integer sign hs, fraction_of_decimal _ _ _ _ ht,
        hr, «below_point/2», Erlang.erlang.«>=/2», isGE_decide, Erlang.erlang.«-/1», hten, Erlang.erlang.«rem/2»,
        hmod, Erlang.erlang.«==/2», show (10 : Int) ^ e ≠ 0 by omega, show e ≠ 0 by omega]
    · have hp := point_inside (digits.map .integer) e positive (by simpa using (by omega : e < digits.length))
      simp only [List.length_map, ← List.map_take, ← List.map_drop] at hp
      have ht := to_tuple_signed sign hs coef (-(e : Int)) _ _ _ hd hp
      have hlen : (digits.drop (digits.length - e)).length = e := by simp; omega
      have hr := fraction_digits_read (Term.list ((digits.take (digits.length - e)).map .integer))
        (digits.drop (digits.length - e)) (by intro h; rw [h] at hlen; simp at hlen; omega)
        (fun d hm => hb d (List.mem_of_mem_drop hm)) sign
      simp only [List.map_take, List.map_drop] at hr
      have hsplit := spell_shift (digits.drop (digits.length - e)) (spell (digits.take (digits.length - e)) 0)
      rw [← spell_append, List.take_append_drop, hspell, hlen] at hsplit
      have hlow := spell_bounds (digits.drop (digits.length - e)) (fun d hm => hb d (List.mem_of_mem_drop hm))
      rw [hlen] at hlow
      have hmod : (coef : Int).tmod (10 ^ e) = spell (digits.drop (digits.length - e)) 0 := by
        rw [Int.tmod_eq_emod_of_nonneg (by omega), hsplit, Int.add_comm, Int.add_mul_emod_self_right]
        exact Int.emod_eq_of_lt hlow.1 hlow.2
      simp [«fraction_as_integer_below_point:ensures/3», decimal_new_integer sign hs, fraction_of_decimal _ _ _ _ ht,
        hr, «below_point/2», Erlang.erlang.«>=/2», isGE_decide, Erlang.erlang.«-/1», hten, Erlang.erlang.«rem/2»,
        hmod, Erlang.erlang.«==/2», show (10 : Int) ^ e ≠ 0 by omega, show e ≠ 0 by omega]

end Elixir.Localize.Utils.DigitsLawsTest
