module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for `integer_truncated/6` in the group "truncate integer" of
`Localize.Utils.DigitsLawsTest`. With a maximum of zero
`truncate_integer/2` returns the tuple as it is. With any other it drops
`(length - maximum).toNat` characters from the integer's front
(`truncate_eval`, `drop_eval`), which leaves `min(length, maximum)` of
them (`min_eval`) and is what `dropped?/3` checks (`dropped_eval`).
`integers_of` and `length_eval` repeat those in `pad_integer_lemmas`,
which belong to another group of this test module.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- A term `integers?/1` accepts is a list of integers. -/
theorem integers_of : ∀ (term : Term), «integers?/1» term = .ok Term.true →
    ∃ values : List Int, term = Term.list (values.map .integer)
  | .nil, _ => ⟨[], rfl⟩
  | .cons head tail, h => by
    simp only [«integers?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    obtain ⟨hi, rest⟩ := h
    obtain ⟨n, rfl⟩ : ∃ n, head = .integer n := by
      cases head <;> simp [Erlang.erlang.«is_integer/1», Term.false] at hi ⊢
    obtain ⟨values, rfl⟩ := integers_of tail (by simpa [Term.true] using rest)
    exact ⟨n :: values, rfl⟩
  | .integer _, h | .float _, h | .atom _, h | .reference _, h | .function _ _ _ _ _, h
  | .pid _, h | .tuple _, h | .map _, h | .bitstring _ _ _, h => by simp [«integers?/1»] at h

/-- `length/1` counts a proper list. -/
theorem length_eval : ∀ l : List Term, Erlang.erlang.«length/1» (Term.list l) = .ok (.integer l.length)
  | [] => rfl
  | x :: l => by
    have h := length_eval l
    simp only [Term.list] at h ⊢
    rw [Erlang.erlang.«length/1», h]
    simp

/-- `drop_leading/2` drops `count` elements from the front of a list, or all of them. -/
theorem drop_eval : ∀ (digits : List Term) (count : Int),
    «drop_leading/2» (Term.list digits) (.integer count) = .ok (Term.list (digits.drop count.toNat))
  | [], count => by
    rw [«drop_leading/2».eq_def]; simp
  | d :: digits, count => by
    rw [«drop_leading/2».eq_def]
    by_cases positive : 0 < count
    · have hgt : compare count 0 = Ordering.gt := Int.compare_eq_gt.mpr positive
      have ih := drop_eval digits (count - 1)
      have ht : count.toNat = (count - 1).toNat + 1 := by omega
      simp [Erlang.erlang.«>/2», hgt, ih]
      rw [ht]
      rfl
    · have hng : ¬ compare count 0 = Ordering.gt := by rw [Int.compare_eq_gt]; omega
      have ht : count.toNat = 0 := by omega
      simp [Erlang.erlang.«>/2», hng, ht]

/-- `dropped?/3` accepts a list with `count` elements dropped from its front. -/
theorem dropped_eval : ∀ (digits : List Term) (count : Nat), count ≤ digits.length →
    «dropped?/3» (Term.list digits) (Term.list (digits.drop count)) (.integer count) = .ok Term.true
  | digits, 0, _ => by
    rw [«dropped?/3».eq_def]
    simp [Erlang.erlang.«==/2», Term.true]
  | [], count + 1, h => by simp at h
  | d :: digits, count + 1, h => by
    have ih := dropped_eval digits count (by simp at h; omega)
    have hgt : compare ((count : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«dropped?/3».eq_def]
    split
    · rename_i heq; simp at heq; omega
    · simp [Erlang.erlang.«>/2», hgt, ih]

/-- `truncate_integer/2` with a maximum other than zero drops the integer's excess front. -/
theorem truncate_eval (sign fraction exponent_sign exponent : Term) (digits : List Term) (maximum : Int)
    (nonzero : maximum ≠ 0) :
    Elixir.Localize.Utils.Digits.«truncate_integer/2»
        (.tuple #[sign, Term.list digits, fraction, exponent_sign, exponent]) (.integer maximum) =
      .ok (.tuple #[sign, Term.list (digits.drop ((digits.length : Int) - maximum).toNat), fraction,
        exponent_sign, exponent]) := by
  rw [Elixir.Localize.Utils.Digits.«truncate_integer/2».eq_def]
  split
  · rename_i heq; simp at heq; omega
  · rename_i heq _
    simp at heq
    obtain ⟨rfl, rfl, rfl, rfl, rfl⟩ := heq
    simp [drop_eval]
  · rename_i h _
    exact (h sign (Term.list digits) fraction exponent_sign exponent rfl).elim

/-- `min/2` of a list's length and a positive maximum is the length kept. -/
theorem min_eval (length maximum : Nat) (positive : 0 < maximum) :
    Erlang.erlang.«min/2» (.integer length) (.integer maximum) =
      .ok (.integer ((length - ((length : Int) - maximum).toNat : Nat) : Int)) := by
  by_cases le : length ≤ maximum
  · have hle : (compare (length : Int) (maximum : Int)).isLE = true := by
      rcases Nat.lt_or_eq_of_le le with lt | eq
      · rw [Int.compare_eq_lt.mpr (by omega)]; rfl
      · rw [Int.compare_eq_eq.mpr (by omega)]; rfl
    simp [Erlang.erlang.«min/2», hle]
    omega
  · have hle : (compare (length : Int) (maximum : Int)).isLE = false := by
      rw [Int.compare_eq_gt.mpr (by omega)]; rfl
    simp [Erlang.erlang.«min/2», hle]
    omega

/-- The law's `ensures`. -/
theorem integer_truncated_holds (sign fraction exponent_sign exponent : Term) (digits : List Term) (maximum : Nat) :
    «integer_truncated:ensures/6» sign (Term.list digits) fraction exponent_sign exponent (.integer maximum) =
      .ok Term.true := by
  have hn := length_eval digits
  rcases Nat.eq_zero_or_pos maximum with zero | positive
  · subst zero
    have hd := dropped_eval digits 0 (by omega)
    simp at hd
    simp [«integer_truncated:ensures/6», Elixir.Localize.Utils.Digits.«truncate_integer/2», «truncated?/3»,
      hn, «kept_length/2», Erlang.erlang.«==/2», Lynx.Except.andAlso, hd, Term.true]
  · have ht := truncate_eval sign fraction exponent_sign exponent digits maximum (by omega)
    have hd := dropped_eval digits ((digits.length : Int) - maximum).toNat (by omega)
    have hk := length_eval (digits.drop ((digits.length : Int) - maximum).toNat)
    simp only [List.length_drop] at hk
    have hmin := min_eval digits.length maximum positive
    have hc : (digits.length : Int) - ((digits.length - ((digits.length : Int) - maximum).toNat : Nat) : Int) =
        ((((digits.length : Int) - maximum).toNat : Nat) : Int) := by omega
    have hkl : Elixir.Localize.Utils.DigitsLawsTest.«kept_length/2» (.integer digits.length) (.integer maximum) =
        .ok (.integer ((digits.length - ((digits.length : Int) - maximum).toNat : Nat) : Int)) := by
      rw [«kept_length/2».eq_def]
      split
      · rename_i heq; simp at heq; omega
      · exact hmin
    generalize ((digits.length : Int) - maximum).toNat = k at ht hd hk hmin hc hkl
    simp [«integer_truncated:ensures/6», ht, «truncated?/3», hn, hk, hkl, Erlang.erlang.«==/2»,
      Lynx.Except.andAlso, hc, hd, Term.true]

end Elixir.Localize.Utils.DigitsLawsTest
