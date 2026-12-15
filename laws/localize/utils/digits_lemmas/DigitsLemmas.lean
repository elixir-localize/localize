module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for `Localize.Utils.DigitsLawsTest`. `spell` is the number a list
of digits spells; `integer_value/3`, the loop in `Digits.to_integer/1`,
reads `spell` of the digits before the decimal point and a zero for each
place past the last digit, and the law's `integer_part/3` is the same
integer by division, so `to_integer_integer_part` splits on where the
decimal point falls: at or past the last digit, inside the digits, or
before them.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- The number digits spell, read after `value`. -/
def spell : List Int → Int → Int
  | [], value => value
  | digit :: digits, value => spell digits (value * 10 + digit)

theorem le_integers (a b : Int) :
    Erlang.erlang.«=</2» (.integer a) (.integer b) = .ok (if a ≤ b then Term.true else Term.false) := by
  by_cases h : a < b
  · simp [Erlang.erlang.«=</2», Int.compare_eq_lt.mpr h]; omega
  · by_cases h2 : a = b
    · subst h2; simp [Erlang.erlang.«=</2»]
    · simp [Erlang.erlang.«=</2», Int.compare_eq_gt.mpr (show b < a by omega)]; omega

theorem value_at_point (digits : Term) (place value : Int) (h : place ≤ 0) :
    «integer_value/3» digits (.integer place) (.integer value) = .ok (.integer value) := by
  rw [«integer_value/3».eq_def]
  simp [h]

theorem value_zeros (zeros : Nat) (value : Int) :
    «integer_value/3» .nil (.integer zeros) (.integer value) = .ok (.integer (value * 10 ^ zeros)) := by
  induction zeros generalizing value with
  | zero => simpa using value_at_point .nil 0 value (by omega)
  | succ zeros ih =>
    rw [«integer_value/3».eq_def]
    simp [ih, Int.pow_succ', Int.mul_assoc]

theorem value_digits (digits : List Int) (place : Nat) (value : Int) :
    «integer_value/3» (Term.list (digits.map .integer)) (.integer place) (.integer value) =
      .ok (.integer (if digits.length ≤ place
        then spell digits value * 10 ^ (place - digits.length)
        else spell (digits.take place) value)) := by
  induction digits generalizing place value with
  | nil => simpa [spell] using value_zeros place value
  | cons digit digits ih =>
    cases place with
    | zero => simpa [spell] using value_at_point _ 0 value (by omega)
    | succ place =>
      rw [«integer_value/3».eq_def]
      simp [ih, spell]
      done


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

theorem spell_value (digits : List Int) (value : Int) :
    «digits_value/2» (Term.list (digits.map .integer)) (.integer value) = .ok (.integer (spell digits value)) := by
  induction digits generalizing value with
  | nil => simp [«digits_value/2», spell]
  | cons digit digits ih => simp [«digits_value/2», spell, ih]

theorem ten_to_power (k : Nat) : «ten_to/1» (.integer k) = .ok (.integer ((10 : Int) ^ k)) := by
  induction k with
  | zero => rw [«ten_to/1».eq_def]; simp [Erlang.erlang.«>/2»]
  | succ k ih =>
    have hgt : compare ((k : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«ten_to/1».eq_def]
    simp [Erlang.erlang.«>/2», hgt, ih, Int.pow_succ']

theorem digits_of : ∀ (term : Term), «digits?/1» term = .ok Term.true →
    ∃ digits : List Int, term = Term.list (digits.map .integer) ∧ ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9
  | .nil, _ => ⟨[], rfl, by simp⟩
  | .cons head tail, h => by
    simp only [«digits?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨⟨⟨hi, hlo⟩, hhi⟩, rest⟩ := h
    obtain ⟨n, rfl⟩ : ∃ n, head = .integer n := by
      cases head <;> simp [Erlang.erlang.«is_integer/1», Term.false] at hi ⊢
    obtain ⟨digits, rfl, bounds⟩ := digits_of tail (by simpa [Term.true] using rest)
    refine ⟨n :: digits, rfl, ?_⟩
    simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2»] at hlo hhi
    have h0 : ¬ n < 0 := fun lt => hlo (Int.compare_eq_lt.mpr lt)
    have h9 : ¬ 9 < n := fun gt => hhi (Int.compare_eq_gt.mpr gt)
    intro d member
    rcases List.mem_cons.mp member with rfl | member
    · omega
    · exact bounds d member
  | .integer _, h | .float _, h | .atom _, h | .reference _, h | .function _ _ _ _ _, h
  | .pid _, h | .tuple _, h | .map _, h | .bitstring _ _ _, h => by simp [«digits?/1»] at h

theorem isGE_decide (a b : Int) : (compare a b).isGE = decide (b ≤ a) := by
  by_cases h : a < b
  · rw [Int.compare_eq_lt.mpr h]; simp; omega
  · by_cases h2 : a = b
    · subst h2; rw [Int.compare_eq_eq.mpr rfl]; simp
    · rw [Int.compare_eq_gt.mpr (by omega)]; simp; omega

theorem split_spell (digits : List Int) (place : Nat) :
    spell digits 0 = spell (digits.take place) 0 * 10 ^ (digits.drop place).length + spell (digits.drop place) 0 := by
  conv => lhs; rw [← List.take_append_drop place digits]
  rw [spell_append, spell_shift]

theorem to_integer_integer_part (digits : List Int) (bounds : ∀ d ∈ digits, 0 ≤ d ∧ d ≤ 9) (place sign : Int) :
    ∃ r, «to_integer/1» (.tuple #[Term.list (digits.map .integer), .integer place, .integer sign]) = .ok r ∧
      «integer_part/3» (Term.list (digits.map .integer)) (.integer place) (.integer sign) = .ok r := by
  have ⟨lo, hi⟩ := spell_bounds digits bounds
  rw [«to_integer/1», «integer_part/3»]
  simp only [spell_value, Erlang.erlang.«length/1_list», List.length_map, Lynx.Except.ok_bind]
  by_cases past : (digits.length : Int) ≤ place
  · obtain ⟨p, rfl⟩ : ∃ p : Nat, place = p := ⟨place.toNat, by omega⟩
    have past' : digits.length ≤ p := by omega
    have gap : (p : Int) - digits.length = ((p - digits.length : Nat) : Int) := by omega
    simp [value_digits, past', Erlang.erlang.«>=/2», gap, ten_to_power, isGE_decide]
    ac_rfl
  · obtain ⟨gap, hgap⟩ : ∃ gap : Nat, (digits.length : Int) - place = gap :=
      ⟨(digits.length - place).toNat, by omega⟩
    have hpow : (0 : Int) < 10 ^ gap := Int.pow_pos (by decide)
    by_cases inside : 0 ≤ place
    · obtain ⟨p, rfl⟩ : ∃ p : Nat, place = p := ⟨place.toNat, by omega⟩
      have inside' : ¬ digits.length ≤ p := by omega
      have dropped : (digits.drop p).length = gap := by simp; omega
      have ⟨dlo, dhi⟩ := spell_bounds (digits.drop p) (fun d m => bounds d (List.mem_of_mem_drop m))
      rw [dropped] at dhi
      have tlo := (spell_bounds (digits.take p) (fun d m => bounds d (List.mem_of_mem_take m))).1
      have scaled := Int.mul_nonneg tlo (Int.le_of_lt hpow)
      simp [value_digits, inside', Erlang.erlang.«>=/2», isGE_decide, past, hgap, ten_to_power,
        Int.ne_of_gt hpow]
      rw [split_spell digits p, dropped, Int.tdiv_eq_ediv_of_nonneg (by omega), Int.add_comm,
        Int.add_mul_ediv_right _ _ (Int.ne_of_gt hpow), Int.ediv_eq_zero_of_lt dlo dhi]
      simp [Int.mul_comm]
    · have below : ∃ q : Nat, gap = digits.length + q := ⟨gap - digits.length, by omega⟩
      obtain ⟨q, rfl⟩ := below
      have big : 10 ^ digits.length ≤ (10 : Int) ^ (digits.length + q) := by
        rw [Int.pow_add]
        have : (1 : Int) ≤ 10 ^ q := Int.pow_pos (by decide)
        have := Int.mul_le_mul_of_nonneg_left this (Int.le_of_lt (Int.pow_pos (by decide) : (0 : Int) < 10 ^ digits.length))
        simpa using this
      have power := ten_to_power (digits.length + q)
      simp only [Int.natCast_add] at power
      simp [value_at_point _ place 0 (by omega), Erlang.erlang.«>=/2», isGE_decide, past, hgap, power,
        Int.ne_of_gt hpow]
      rw [Int.tdiv_eq_ediv_of_nonneg lo, Int.ediv_eq_zero_of_lt lo (by omega)]
      simp

end Elixir.Localize.Utils.DigitsLawsTest
