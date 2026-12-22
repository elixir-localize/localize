module

public import NumericLemmas

@[expose] public section

/-!
Lemmas for `numeric_keys_compare_by_value/4` in the group "digit runs" of
`Localize.Collation.NumericLawsTest`, in progress. A digit element has no
secondary, tertiary or case weight and no quaternary, so every level above
the primary is written by a segment's first element alone (`*_silent`).
-/

open Lynx

namespace Elixir.Localize.Collation.NumericLawsTest
open Elixir.Localize.Collation.SortKey

/-- An element with its quaternary weight, as `weighted/1` pairs them. -/
def wq (element : Term) (q : Int) : Term := .tuple #[element, .integer q]

def digitPairs (weights : List Int) : Term := termList (weights.map fun x => wq (numW x) 0)

theorem numW_subweights (x : Int) :
    Elixir.Localize.Collation.Element.«subweights/1» (numW x) =
      .ok (.tuple #[.integer x, .integer 0, .integer 0]) := rfl

theorem band_0 : Erlang.erlang.«band/2» (.integer 0) (.integer 8191) = .ok (.integer 0) := rfl

theorem weight_zero (words : Term) : «weight_words/4» (.integer 0) (.integer 0) (.atom "true") words = .ok words := by
  simp [«weight_words/4», Erlang.erlang.«>/2»]

theorem forwards_silent (weights : List Int) :
    «forwards_secondary_words/2» (digitPairs weights) (.atom "true") = .ok .nil := by
  induction weights with
  | nil => rw [«forwards_secondary_words/2».eq_def]; simp [digitPairs, termList]
  | cons x xs ih =>
    simp only [digitPairs, List.map_cons, termList] at ih ⊢
    generalize termList (xs.map fun x => wq (numW x) 0) = rest at ih ⊢
    rw [«forwards_secondary_words/2».eq_def]
    simp only [wq, numW_subweights]
    simp [ih, weight_zero, Elixir.Localize.Collation.Element.«secondary/1», Erlang.erlang.«element/2», numW]

theorem backwards_silent (weights : List Int) (words : Term) :
    «backwards_secondary_words/3» (digitPairs weights) (.atom "true") words = .ok words := by
  induction weights generalizing words with
  | nil => rw [«backwards_secondary_words/3».eq_def]; simp [digitPairs, termList]
  | cons x xs ih =>
    simp only [digitPairs, List.map_cons, termList] at ih ⊢
    generalize termList (xs.map fun x => wq (numW x) 0) = rest at ih ⊢
    rw [«backwards_secondary_words/3».eq_def]
    simp only [wq, numW_subweights]
    simp [ih, weight_zero, Elixir.Localize.Collation.Element.«secondary/1», Erlang.erlang.«element/2», numW]

theorem tertiary_silent (weights : List Int) (options : Term) :
    «tertiary_words/3» (digitPairs weights) options (.atom "true") = .ok .nil := by
  induction weights with
  | nil => rw [«tertiary_words/3».eq_def]; simp [digitPairs, termList]
  | cons x xs ih =>
    simp only [digitPairs, List.map_cons, termList] at ih ⊢
    generalize termList (xs.map fun x => wq (numW x) 0) = rest at ih ⊢
    rw [«tertiary_words/3».eq_def]
    simp only [wq, numW_subweights]
    simp [ih, Elixir.Localize.Collation.Element.«tertiary/1», Erlang.erlang.«element/2», numW,
      Erlang.erlang.«>/2», band_0]

theorem case_level_silent (weights : List Int) (entries : List (Term × Term)) (strength : Term)
    (hs : look entries (.atom "strength") = some strength) :
    «case_level_words/2» (digitPairs weights) (.map entries) = .ok .nil := by
  simp only [look] at hs
  induction weights with
  | nil => rw [«case_level_words/2».eq_def]; simp [digitPairs, termList]
  | cons x xs ih =>
    simp only [digitPairs, List.map_cons, termList] at ih ⊢
    generalize termList (xs.map fun x => wq (numW x) 0) = rest at ih ⊢
    rw [«case_level_words/2».eq_def]
    simp [wq, ih, «case_level_element?/2», Elixir.Localize.Collation.Element.«tertiary/1»,
      Erlang.erlang.«element/2», numW, band_0, Term.getMapKeys, hs]

theorem quaternary_silent (weights : List Int) :
    «quaternary_words/2» (digitPairs weights) (.atom "true") = .ok .nil := by
  induction weights with
  | nil => rw [«quaternary_words/2».eq_def]; simp [digitPairs, termList]
  | cons x xs ih =>
    simp only [digitPairs, List.map_cons, termList] at ih ⊢
    generalize termList (xs.map fun x => wq (numW x) 0) = rest at ih ⊢
    rw [«quaternary_words/2».eq_def]
    simp [wq, ih, «quaternary_word/3», weight_zero]

end Elixir.Localize.Collation.NumericLawsTest
