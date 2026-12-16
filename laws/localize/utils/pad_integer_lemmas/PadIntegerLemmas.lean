module

public import Elixir.Localize.Utils.DigitsLawsTest

@[expose] public section

/-!
Lemmas for `integer_padded/6` in the group "pad integer" of
`Localize.Utils.DigitsLawsTest`. `pad_integer/2` puts
`(minimum - length).toNat` zeros in front of the integer characters with
`zeros/3` (`zeros_eval`), so the result is `max(minimum, length)` long
(`hmax`) and `zero_padded?/3` reads that many zeros off its front
(`zero_padded_eval`). `zeros_eval` and `integers_of` repeat those in
`fraction_digits_lemmas` and `grouping_lemmas`, which belong to other
groups of this test module.
-/

open Lynx
open Elixir.Localize.Utils.Digits

namespace Elixir.Localize.Utils.DigitsLawsTest

/-- `zeros/3` puts `count` copies of `zero` in front of a list. -/
theorem zeros_eval (count : Int) (tail : List Term) (zero : Term) :
    «zeros/3» (.integer count) (Term.list tail) zero =
      .ok (Term.list (List.replicate count.toNat zero ++ tail)) := by
  induction h : count.toNat generalizing count tail with
  | zero =>
    rw [«zeros/3».eq_def]
    have hng : ¬ compare count 0 = Ordering.gt := by rw [Int.compare_eq_gt]; omega
    simp [Erlang.erlang.«>/2», hng]
  | succ n ih =>
    rw [«zeros/3».eq_def]
    have hgt : compare count 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    have := ih (count - 1) (zero :: tail) (by omega)
    simp [Erlang.erlang.«>/2», hgt, this, List.replicate_succ']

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

/-- `zero_padded?/3` accepts `count` zeros in front of the integer. -/
theorem zero_padded_eval (tail : List Term) : ∀ count : Nat,
    «zero_padded?/3» (Term.list (List.replicate count (.integer 48) ++ tail)) (Term.list tail) (.integer count) =
      .ok Term.true
  | 0 => by
    rw [«zero_padded?/3».eq_def]
    simp [Erlang.erlang.«==/2», Term.true]
  | count + 1 => by
    have ih := zero_padded_eval tail count
    have hgt : compare ((count : Int) + 1) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
    rw [«zero_padded?/3».eq_def]
    split
    · rename_i heq; simp at heq; omega
    · simp [List.replicate_succ, Erlang.erlang.«>/2», hgt, ih]

/-- The law's `ensures`. -/
theorem integer_padded_holds (sign fraction exponent_sign exponent : Term) (digits : List Term) (minimum : Int) :
    «integer_padded:ensures/6» sign (Term.list digits) fraction exponent_sign exponent (.integer minimum) =
      .ok Term.true := by
  have hz := zeros_eval (minimum - digits.length) digits (.integer 48)
  have hp := zero_padded_eval digits (minimum - digits.length).toNat
  have hl := length_eval (List.replicate (minimum - digits.length).toNat (.integer 48) ++ digits)
  have hn := length_eval digits
  simp only [List.length_append, List.length_replicate] at hl
  have hmax : Erlang.erlang.«max/2» (.integer minimum) (.integer digits.length) =
      .ok (.integer (((minimum - digits.length).toNat + digits.length : Nat) : Int)) := by
    by_cases ge : (digits.length : Int) ≤ minimum
    · have hge : (compare minimum (digits.length : Int)).isGE = true := by
        rcases Int.lt_or_eq_of_le ge with lt | eq
        · rw [Int.compare_eq_gt.mpr lt]; rfl
        · rw [Int.compare_eq_eq.mpr eq.symm]; rfl
      simp [Erlang.erlang.«max/2», hge]
      omega
    · have hge : (compare minimum (digits.length : Int)).isGE = false := by
        rw [Int.compare_eq_lt.mpr (by omega)]; rfl
      simp [Erlang.erlang.«max/2», hge]
      omega
  generalize (minimum - digits.length).toNat = k at hz hp hl hmax
  simp [«integer_padded:ensures/6», Elixir.Localize.Utils.Digits.«pad_integer/2», hn, hz, «padded?/3»,
    Erlang.erlang.«==/2», Lynx.Except.andAlso, hmax, hl, hp, Term.true]

end Elixir.Localize.Utils.DigitsLawsTest
