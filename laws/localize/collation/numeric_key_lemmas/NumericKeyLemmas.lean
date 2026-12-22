module

public import NumericLemmas
public import KeyEncodingLemmas

@[expose] public section

/-!
Lemmas for `numeric_keys_compare_by_value/4` in the group "digit runs" of
`Localize.Collation.NumericLawsTest`. A digit element has no secondary,
tertiary or case weight and no quaternary, so every level above the primary
is written by a segment's first element alone (`*_silent`, `run_*`), and
whatever the options ask for, each run writes the same levels after its
primary words (`run_levels`). Its key is then its primary words' bits and
bits all runs share (`run_key_bits`). Two keys part at the digit count or
at a digit of runs of one length (`compareLex_keys`), so they compare as
the primary words, which `NumericLemmas` compares by value.
-/

open Lynx Lynx.Term.Bitstring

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

/-- The elements `weighted/1` gives a run: the lead, then its length and digits. -/
def runPairs (p q : Int) (weights : List Int) : Term := .cons (wq (leadT p) q) (digitPairs weights)

theorem leadT_subweights (p : Int) :
    Elixir.Localize.Collation.Element.«subweights/1» (leadT p) =
      .ok (.tuple #[.integer 65535, .integer 65535, .integer 65535]) := rfl

theorem leadT_primary (p : Int) :
    Elixir.Localize.Collation.Element.«primary/1» (leadT p) = .ok (.integer (p - 1)) := rfl

theorem leadT_secondary (p : Int) :
    Elixir.Localize.Collation.Element.«secondary/1» (leadT p) = .ok (.integer 32) := rfl

theorem leadT_tertiary (p : Int) :
    Elixir.Localize.Collation.Element.«tertiary/1» (leadT p) = .ok (.integer 2) := rfl

theorem weight_sub (weight : Int) (words : Term) :
    «weight_words/4» (.integer weight) (.integer 65535) (.atom "true") words =
      .ok (.cons (.integer weight) (.cons (.integer 65535) words)) := by
  by_cases h : 0 < weight
  · simp [«weight_words/4», Erlang.erlang.«>/2», Int.compare_eq_gt.mpr h]
  · have : Ord.compare weight 0 ≠ .gt := by rw [ne_eq, Int.compare_eq_gt]; exact h
    simp [«weight_words/4», Erlang.erlang.«>/2», this,
      show Ord.compare (65535 : Int) 0 = .gt from Int.compare_eq_gt.mpr (by decide)]

theorem leadT_case_value (p : Int) :
    Elixir.Localize.Collation.Element.«case_value/1» (leadT p) = .ok (.atom "lower") := by
  have b : Erlang.erlang.«band/2» (.integer 2) (.integer 32768) = .ok (.integer 0) := rfl
  simp [Elixir.Localize.Collation.Element.«case_value/1», leadT, Erlang.erlang.«element/2», b,
    Erlang.erlang.«/=/2»]

theorem run_primary (p q : Int) (weights : List Int) (pos : ∀ x ∈ weights, 0 < x) :
    «primary_words/2» (runPairs p q weights) (.atom "true") =
      .ok (intList ((p - 1) :: 65535 :: weights.flatMap fun x => [0, x])) := by
  have tail : «primary_words/2» (digitPairs weights) (.atom "true") = _ := weights_words weights pos
  rw [runPairs]
  generalize digitPairs weights = rest at tail ⊢
  rw [«primary_words/2».eq_def]
  simp only [wq, leadT_subweights, leadT_primary]
  simp [tail, weight_sub, intList]

theorem run_forwards (p q : Int) (weights : List Int) :
    «forwards_secondary_words/2» (runPairs p q weights) (.atom "true") = .ok (intList [32, 65535]) := by
  have tail := forwards_silent weights
  rw [runPairs]
  generalize digitPairs weights = rest at tail ⊢
  rw [«forwards_secondary_words/2».eq_def]
  simp only [wq, leadT_subweights, leadT_secondary]
  simp [tail, weight_sub, intList]

theorem run_backwards (p q : Int) (weights : List Int) :
    «backwards_secondary_words/3» (runPairs p q weights) (.atom "true") .nil = .ok (intList [32, 65535]) := by
  have tail := backwards_silent weights
  rw [runPairs]
  generalize digitPairs weights = rest at tail ⊢
  rw [«backwards_secondary_words/3».eq_def]
  simp only [wq, leadT_subweights, leadT_secondary]
  simp [tail, weight_sub, intList]

theorem run_secondary (p q : Int) (entries : List (Term × Term)) (weights : List Int) :
    «secondary_words/3» (runPairs p q weights) (.map entries) (.atom "true") = .ok (intList [32, 65535]) := by
  simp only [«secondary_words/3», run_forwards, run_backwards]
  split <;> rfl

theorem run_quaternary (p q : Int) (weights : List Int) :
    «quaternary_words/2» (runPairs p q weights) (.atom "true") =
      .ok (intList (if 0 < q then [q, 0] else [])) := by
  have tail := quaternary_silent weights
  rw [runPairs]
  generalize digitPairs weights = rest at tail ⊢
  rw [«quaternary_words/2».eq_def]
  by_cases h : 0 < q
  · simp [wq, tail, «quaternary_word/3», «weight_words/4», Erlang.erlang.«>/2»,
      Int.compare_eq_gt.mpr h, h, intList]
  · have : Ord.compare q 0 ≠ .gt := by rw [ne_eq, Int.compare_eq_gt]; exact h
    simp [wq, tail, «quaternary_word/3», «weight_words/4», Erlang.erlang.«>/2», this, h, intList]

theorem isMember_bool (value : Term) (candidates : List Term) :
    Term.isMember value candidates = .atom "true" ∨ Term.isMember value candidates = .atom "false" := by
  induction candidates with
  | nil => simp
  | cons candidate rest ih =>
    rw [Term.isMember_cons]
    split
    · simp
    · exact ih

theorem gt_2 : Ord.compare (2 : Int) 0 = .gt := Int.compare_eq_gt.mpr (by decide)
theorem gt_32 : Ord.compare (32 : Int) 0 = .gt := Int.compare_eq_gt.mpr (by decide)

theorem equal_bool (a b : Term) :
    Erlang.erlang.«==/2» a b = .ok (.atom "true") ∨ Erlang.erlang.«==/2» a b = .ok (.atom "false") := by
  unfold Erlang.erlang.«==/2»
  split <;> simp

theorem leadT_case_weight (p : Int) (caseFirst : Term) :
    ∃ w, «case_weight/2» (leadT p) caseFirst = .ok (.integer w) := by
  unfold «case_weight/2»
  split
  · exact ⟨3, by simp [leadT_case_value]⟩
  · exact ⟨1, by simp [leadT_case_value]⟩

theorem leadT_tertiary_weight (p : Int) (entries : List (Term × Term)) (caseFirst : Term)
    (hf : look entries (.atom "case_first") = some caseFirst) :
    ∃ w, «tertiary_weight/3» (leadT p) (.integer 2) (.map entries) = .ok (.integer w) := by
  obtain ⟨c, hc⟩ := leadT_case_weight p caseFirst
  simp only [look] at hf
  unfold «tertiary_weight/3»
  dsimp only
  split
  · exact ⟨2, rfl⟩
  · split
    · exact ⟨2, rfl⟩
    · have s : Lynx.Except.andAlso (Erlang.erlang.«==/2» (.integer (p - 1)) (.integer 0))
          (Erlang.erlang.«==/2» (.integer 32) (.integer 0)) = .ok (.atom "false") := by
        by_cases h : p - 1 = 0 <;> simp [Erlang.erlang.«==/2», h]
      simp only [leadT_primary, leadT_secondary, Lynx.Except.ok_bind, s]
      simp [Term.getMapKeys, hf, hc, Erlang.erlang.«bsl/2», Erlang.erlang.«bor/2»]
      generalize c <<< 14 = shifted
      cases shifted <;> exact ⟨_, rfl⟩

theorem run_tertiary (p q : Int) (entries : List (Term × Term)) (caseFirst : Term)
    (hf : look entries (.atom "case_first") = some caseFirst) :
    ∃ w, ∀ weights, «tertiary_words/3» (runPairs p q weights) (.map entries) (.atom "true") =
      .ok (intList [w, 65535]) := by
  obtain ⟨w, hw⟩ := leadT_tertiary_weight p entries caseFirst hf
  refine ⟨w, fun weights => ?_⟩
  have tail := tertiary_silent weights (.map entries)
  rw [runPairs]
  generalize digitPairs weights = rest at tail ⊢
  rw [«tertiary_words/3».eq_def]
  simp only [wq, leadT_subweights, leadT_tertiary, Lynx.Except.ok_bind, tail, hw, weight_sub]
  simp [Erlang.erlang.«>/2», gt_2, intList]

theorem run_case_level (p q : Int) (entries : List (Term × Term)) (strength caseFirst : Term)
    (hs : look entries (.atom "strength") = some strength)
    (hf : look entries (.atom "case_first") = some caseFirst) :
    ∃ words, ∀ weights, «case_level_words/2» (runPairs p q weights) (.map entries) = .ok (intList words) := by
  obtain ⟨w, hw⟩ := leadT_case_weight p caseFirst
  have member : «case_level_element?/2» (leadT p) strength = .ok (.atom "true") ∨
      «case_level_element?/2» (leadT p) strength = .ok (.atom "false") := by
    simp only [«case_level_element?/2», leadT_tertiary, leadT_primary, leadT_secondary, Lynx.Except.ok_bind]
    by_cases h : Ord.compare (p - 1) 0 = .gt
    · simp [Erlang.erlang.«>/2», h]
    · have z : Erlang.erlang.«==/2» (.integer 2) (.integer 0) = .ok (.atom "false") := rfl
      rcases equal_bool strength (.atom "primary") with e | e <;>
        simp [Erlang.erlang.«>/2», z, h, e, gt_32]
  have silent := fun weights => case_level_silent weights entries strength hs
  simp only [look] at hs hf
  rcases member with member | member
  · refine ⟨[w], fun weights => ?_⟩
    have tail := silent weights
    rw [runPairs]
    generalize digitPairs weights = rest at tail ⊢
    rw [«case_level_words/2».eq_def]
    simp [wq, tail, Term.getMapKeys, hs, hf, member, hw, intList]
  · refine ⟨[], fun weights => ?_⟩
    have tail := silent weights
    rw [runPairs]
    generalize digitPairs weights = rest at tail ⊢
    rw [«case_level_words/2».eq_def]
    simp [wq, tail, Term.getMapKeys, hs, member, intList]

/-- What `numeric?/1` asks of the options' entries. -/
structure NumericOptions (entries : List (Term × Term)) (strength caseLevel caseFirst : Term) : Prop where
  struct : look entries (.atom "__struct__") = some (.atom "Elixir.Localize.Collation.Options")
  numeric : look entries (.atom "numeric") = some (.atom "true")
  strength : look entries (.atom "strength") = some strength
  caseLevel : look entries (.atom "case_level") = some caseLevel
  caseFirst : look entries (.atom "case_first") = some caseFirst

theorem numeric_decode (options : Term) (h : «numeric?/1» options = .ok (.atom "true")) :
    ∃ entries strength caseLevel caseFirst, options = .map entries ∧
      NumericOptions entries strength caseLevel caseFirst := by
  cases options
  case map entries =>
    simp only [«numeric?/1», Term.getMapKeys] at h
    split at h
    · rename_i heq
      cases hS : look entries (.atom "__struct__") <;> cases hC : look entries (.atom "case_level") <;>
        cases hN : look entries (.atom "numeric") <;> cases hT : look entries (.atom "strength") <;>
        cases hF : look entries (.atom "case_first") <;> cases hB : look entries (.atom "backwards") <;>
        simp only [look] at hS hC hN hT hF hB <;> simp [hS, hC, hN, hT, hF, hB] at heq
      obtain ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩ := heq
      exact ⟨entries, _, _, _, rfl, hS, hN, hT, hC, hF⟩
    · simp at h
  all_goals simp [«numeric?/1», Term.getMapKeys] at h

/-- The levels above the primary: secondary, case level, tertiary and
quaternary, each where the options ask for it. -/
def restM (secondary caseLevel tertiary quaternary : Bool) (caseWords : List Int) (t q : Int) : List (List Int) :=
  (if secondary then [[32, 65535]] else []) ++ (if caseLevel then [caseWords] else []) ++
    (if tertiary then [[t, 65535]] else []) ++
    (if quaternary then [if 0 < q then [q, 0] else []] else [])

set_option hygiene false in
/-- One reading of the options: the levels it asks for, evaluated. -/
local macro "run_levels_step" : tactic => `(tactic|
  simp [«levels/2», Term.getMapKeys, -Term.isMember_cons, struct, hs, hl, e4, e3, el, e2, w, ht, hc,
    run_secondary, run_quaternary, run_primary p q weights pos, levelsTerm, restM, Term.list])

/-- Above the primary level every run writes the same levels. -/
theorem run_levels (p q : Int) (entries : List (Term × Term)) (strength caseLevel caseFirst : Term)
    (o : NumericOptions entries strength caseLevel caseFirst) :
    ∃ rest, ∀ weights, (∀ x ∈ weights, 0 < x) →
      «levels/2» (runPairs p q weights) (.map entries) =
        .ok (levelsTerm (((p - 1) :: 65535 :: weights.flatMap fun x => [0, x]) :: rest)) := by
  obtain ⟨t, ht⟩ := run_tertiary p q entries caseFirst o.caseFirst
  obtain ⟨c, hc⟩ := run_case_level p q entries strength caseFirst o.strength o.caseFirst
  obtain ⟨struct, numeric, hs, hl, _⟩ := o
  simp only [look] at struct numeric hs hl
  have w : «wide?/1» (.map entries) = .ok (.atom "true") := by
    simp [«wide?/1», Term.getMapKeys, struct, numeric]
  rcases isMember_bool strength [.atom "quaternary", .atom "identical"] with e4 | e4 <;>
    rcases isMember_bool strength [.atom "tertiary", .atom "quaternary", .atom "identical"] with e3 | e3 <;>
    rcases isMember_bool caseLevel [.atom "false", .atom "nil"] with el | el <;>
    rcases isMember_bool strength [.atom "secondary", .atom "tertiary", .atom "quaternary",
      .atom "identical"] with e2 | e2
  · exact ⟨restM true false true true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false false true true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true true true true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false true true true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true false false true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false false false true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true true false true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false true false true c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true false true false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false false true false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true true true false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false true true false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true false false false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false false false false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM true true false false c t q, fun weights pos => by run_levels_step⟩
  · exact ⟨restM false true false false c t q, fun weights pos => by run_levels_step⟩

theorem weighted_digits (weights : List Int) :
    «weighted/1» (termList (weights.map numW)) = .ok (digitPairs weights) := by
  have silent : ∀ x, «quaternary/1» (numW x) = .ok (.integer 0) := by
    intro x
    simp [«quaternary/1», numW, Elixir.Localize.Collation.Element.«primary/1», Erlang.erlang.«element/2»,
      Erlang.erlang.«>/2»]
  induction weights with
  | nil => rw [«weighted/1».eq_def]; simp [termList, digitPairs]
  | cons x xs ih =>
    simp only [List.map_cons, termList, digitPairs] at ih ⊢
    rw [«weighted/1».eq_def]
    simp [ih, silent, wq]

theorem weighted_run (p : Int) : ∃ q, ∀ weights,
    «weighted/1» (.cons (leadT p) (termList (weights.map numW))) = .ok (runPairs p q weights) := by
  have lead : ∃ q, «quaternary/1» (leadT p) = .ok (.integer q) := by
    simp only [«quaternary/1», leadT_primary, Lynx.Except.ok_bind]
    by_cases h : Ord.compare (p - 1) 0 = .gt
    · exact ⟨65280, by simp [Erlang.erlang.«>/2», h]⟩
    · exact ⟨0, by simp [Erlang.erlang.«>/2», h]⟩
  obtain ⟨q, hq⟩ := lead
  refine ⟨q, fun weights => ?_⟩
  rw [«weighted/1».eq_def]
  simp [hq, weighted_digits, runPairs, wq]

/-- The bits a key writes after its primary level. -/
def restBits : List (List Int) → List Bool
  | [] => []
  | levels => enc 0 ++ (joinLevels levels).flatMap enc

theorem joined_split (level : List Int) (levels : List (List Int)) :
    (joinLevels (level :: levels)).flatMap enc =
      level.flatMap enc ++ restBits levels := by
  cases levels <;> simp [joinLevels, restBits]

theorem build_bits (entries : List (Term × Term)) (strength : Term)
    (struct : look entries (.atom "__struct__") = some (.atom "Elixir.Localize.Collation.Options"))
    (hs : look entries (.atom "strength") = some strength) :
    ∃ suffix : List Bool, ∀ elements levels, «levels/2» elements (.map entries) = .ok (levelsTerm levels) →
      ∃ bytes : ByteArray, «build/2» elements (.map entries) = .ok (.bitstring bytes 0 (valid_aligned bytes)) ∧
        toBits bytes 0 = (joinLevels levels).flatMap enc ++ suffix := by
  simp only [look] at struct hs
  rcases equal_bool strength (.atom "identical") with e | e
  · refine ⟨enc 0, fun elements levels h => ?_⟩
    obtain ⟨bytes, hb, bits⟩ := encode_bits levels
    refine ⟨bytes ++ pack (enc 0), ?_, by rw [toBits_append, bits, toBits_pack _ (by simp [enc])]⟩
    have zero : ofBits (enc 0) = .bitstring (pack (enc 0)) 0 (valid_aligned _) :=
      ofBits_aligned _ (by simp [enc])
    simp [«build/2», «build/3», Term.getMapKeys, struct, hs, h, hb, e, «identical_level/1»,
      binarySegment_aligned, zero, append, bind, Except.bind]
    exact ByteArray.append_empty
  · refine ⟨[], fun elements levels h => ?_⟩
    obtain ⟨bytes, hb, bits⟩ := encode_bits levels
    refine ⟨bytes, ?_, by simpa using bits⟩
    simp [«build/2», «build/3», Term.getMapKeys, struct, hs, h, hb, e]

/-- A run's key is its primary words and then bits every run shares. -/
theorem run_key_bits (p : Int) (entries : List (Term × Term)) (strength caseLevel caseFirst : Term)
    (o : NumericOptions entries strength caseLevel caseFirst) :
    ∃ suffix : List Bool, ∀ digits, digits ≠ [] → (∀ d ∈ digits, 0 ≤ d) → (stripM digits).length ≤ 254 →
      ∃ bytes : ByteArray, «run_key/3» (intList digits) (.integer p) (.map entries) =
          .ok (.bitstring bytes 0 (valid_aligned bytes)) ∧
        toBits bytes 0 = (runWords p digits).flatMap enc ++ suffix := by
  obtain ⟨q, hq⟩ := weighted_run p
  obtain ⟨rest, hrest⟩ := run_levels p q entries strength caseLevel caseFirst o
  obtain ⟨suffix, hsuffix⟩ := build_bits entries strength o.struct o.strength
  refine ⟨restBits rest ++ suffix, ?_⟩
  intro digits nonempty nonneg fits
  have pos : ∀ x ∈ ((stripM digits).length : Int) :: (stripM digits).map (· + 1), 0 < x := by
    intro x m
    simp only [List.mem_cons, List.mem_map] at m
    rcases m with rfl | ⟨d, md, rfl⟩
    · have : 0 < (stripM digits).length := List.length_pos_iff.mpr (stripM_ne_nil digits nonempty)
      omega
    · have := nonneg d (stripM_mem digits d md)
      omega
  have elements : runElements (leadT p) digits =
      .cons (leadT p) (termList ((((stripM digits).length : Int) :: (stripM digits).map (· + 1)).map numW)) := by
    simp [runElements, digitWeights, termList, Function.comp_def]
  obtain ⟨bytes, hb, bits⟩ := hsuffix _ _ (hrest _ pos)
  refine ⟨bytes, ?_, ?_⟩
  · simp only [«run_key/3», numeric_lead_eval, digit_elements_eval digits (leadT p) fits, elements, hq,
      Lynx.Except.ok_bind, hb]
  · rw [bits, joined_split, List.append_assoc]
    rfl

theorem compareLex_self (bits : List Bool) : List.compareLex Ord.compare bits bits = .eq := by
  induction bits with
  | nil => simp [List.compareLex_nil_nil]
  | cons bit bits ih => cases bit <;> simp [List.compareLex_cons_cons, ih, Ordering.then]

/-- The words of a run that follow its digit count. -/
def digitWords (digits : List Int) : List Int := ((stripM digits).map (· + 1)).flatMap fun x => [0, x]

theorem runWords_split (p : Int) (digits : List Int) :
    runWords p digits = [p - 1, 65535, 0, ((stripM digits).length : Int)] ++ digitWords digits := by
  simp [runWords, digitWords]

theorem digitWords_length (digits : List Int) : (digitWords digits).length = 2 * (stripM digits).length := by
  unfold digitWords
  generalize stripM digits = ds
  induction ds with
  | nil => simp
  | cons d ds ih => simp at ih ⊢; omega

theorem digitWords_words (digits : List Int) (h : ∀ d ∈ digits, Digit d) : ∀ w ∈ digitWords digits, Word w := by
  intro w m
  simp only [digitWords, List.mem_flatMap, List.mem_map, List.mem_cons, List.not_mem_nil, or_false] at m
  obtain ⟨x, ⟨d, md, rfl⟩, rfl | rfl⟩ := m
  · exact ⟨by omega, by omega⟩
  · have := h d (stripM_mem digits d md)
    unfold Digit at this
    exact ⟨by omega, by omega⟩

theorem enc_length (words : List Int) : (words.flatMap enc).length = 16 * words.length := by
  induction words with
  | nil => simp
  | cons w ws ih => simp [ih, enc]; omega

/-- Two runs' keys compare as their primary words: they part at the digit
count, or at a digit of runs of one length, or are the same. -/
theorem compareLex_keys (p : Int) (l r : List Int) (suffix : List Bool) (wp : Word (p - 1))
    (dl : ∀ d ∈ l, Digit d) (dr : ∀ d ∈ r, Digit d)
    (fl : (stripM l).length ≤ 254) (fr : (stripM r).length ≤ 254) :
    List.compareLex Ord.compare ((runWords p l).flatMap enc ++ suffix) ((runWords p r).flatMap enc ++ suffix) =
      List.compareLex Ord.compare (runWords p l) (runWords p r) := by
  have wl : ∀ w ∈ [p - 1, 65535, 0, ((stripM l).length : Int)], Word w := by
    intro w m
    simp only [List.mem_cons, List.not_mem_nil, or_false] at m
    rcases m with rfl | rfl | rfl | rfl
    · exact wp
    all_goals exact ⟨by omega, by omega⟩
  have wr : ∀ w ∈ [p - 1, 65535, 0, ((stripM r).length : Int)], Word w := by
    intro w m
    simp only [List.mem_cons, List.not_mem_nil, or_false] at m
    rcases m with rfl | rfl | rfl | rfl
    · exact wp
    all_goals exact ⟨by omega, by omega⟩
  rw [runWords_split, runWords_split, List.flatMap_append, List.flatMap_append, List.append_assoc,
    List.append_assoc, compareLex_append _ _ _ _ (by simp only [enc_length, List.length_cons, List.length_nil]),
    compareLex_flatMap _ _ wl wr, compareLex_append _ _ (digitWords l) (digitWords r) (by simp)]
  by_cases same : (stripM l).length = (stripM r).length
  · rw [compareLex_append _ _ _ _ (by rw [enc_length, enc_length, digitWords_length, digitWords_length, same]),
      compareLex_flatMap _ _ (digitWords_words l dl) (digitWords_words r dr), compareLex_self, Ordering.then_eq]
  · have parted : List.compareLex Ord.compare [p - 1, 65535, 0, ((stripM l).length : Int)]
        [p - 1, 65535, 0, ((stripM r).length : Int)] =
          Ord.compare ((stripM l).length : Int) (stripM r).length := by
      simp only [List.compareLex_cons_cons, List.compareLex_nil_nil, Int.compare_eq_eq.mpr rfl]
      cases Ord.compare ((stripM l).length : Int) (stripM r).length <;> rfl
    rw [parted]
    by_cases lt : (stripM l).length < (stripM r).length
    · rw [Int.compare_eq_lt.mpr (by omega)]; rfl
    · rw [Int.compare_eq_gt.mpr (by omega)]; rfl

/-- The sort keys of two runs of at most 254 significant digits compare as their values compare. -/
theorem numeric_keys_compare_holds (left right first options : Term)
    (requires : «numeric_keys_compare_by_value:requires/4» left right first options = .ok Term.true) :
    «numeric_keys_compare_by_value:ensures/4» left right first options = .ok Term.true := by
  simp only [«numeric_keys_compare_by_value:requires/4», Term.true] at requires
  obtain ⟨h1, hopt⟩ := andAlso_true requires
  obtain ⟨h1, hmax⟩ := andAlso_true h1
  obtain ⟨h1, hpos⟩ := andAlso_true h1
  obtain ⟨h1, hint⟩ := andAlso_true h1
  obtain ⟨h1, hsr⟩ := andAlso_true h1
  obtain ⟨h1, hsl⟩ := andAlso_true h1
  obtain ⟨hl, hr⟩ := andAlso_true h1
  obtain ⟨l, rfl, nl, dl⟩ := digits_decode left hl
  obtain ⟨r, rfl, nr, dr⟩ := digits_decode right hr
  obtain ⟨p, rfl⟩ : ∃ p, first = .integer p := by
    cases first <;> simp [Erlang.erlang.«is_integer/1»] at hint
    exact ⟨_, rfl⟩
  obtain ⟨entries, strength, caseLevel, caseFirst, rfl, o⟩ := numeric_decode options hopt
  simp [significant_eval, Erlang.erlang.«=</2»] at hsl hsr hmax
  simp [Erlang.erlang.«>/2»] at hpos
  rw [Int.compare_eq_gt] at hsl hsr hmax hpos
  have fl : (stripM l).length ≤ 254 := by omega
  have fr : (stripM r).length ≤ 254 := by omega
  obtain ⟨suffix, keys⟩ := run_key_bits p entries strength caseLevel caseFirst o
  obtain ⟨a, ha, bits_a⟩ := keys l nl (fun d m => (dl d m).1) fl
  obtain ⟨b, hb, bits_b⟩ := keys r nr (fun d m => (dr d m).1) fr
  simp only [«numeric_keys_compare_by_value:ensures/4», ha, hb, Lynx.Except.ok_bind, byte_order_eval,
    value_eval, compare_values_eval]
  rw [bits_a, bits_b, compareLex_keys p l r suffix ⟨by omega, by omega⟩ dl dr fl fr, compareLex_runWords,
    show l.foldl (fun value digit => value * 10 + digit) 0 = val l from rfl,
    show r.foldl (fun value digit => value * 10 + digit) 0 = val r from rfl,
    val_compare_runs l r nl nr dl dr]
  exact order_same _

end Elixir.Localize.Collation.NumericLawsTest
