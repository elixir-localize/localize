module

public import Elixir.Localize.Locale.ResolutionLawsTest

@[expose] public section

/-!
Lemmas about a likely subtags table that meets
`Localize.Locale.Resolution.Invariants.likely_shaped?/1`, shared by the
proofs of `Localize.Locale.ResolutionLawsTest`: every value a lookup finds
in such a table is a map with a language, a script and a territory, the
language converts to an atom, and the script and territory are atoms.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest

/-- Every value of a list `all_shaped?/1` accepts is shaped. -/
theorem all_shaped_mem : ∀ (entries : List (Term × Term)),
    «all_shaped?/1» (Term.list (entries.map fun e => Term.tuple #[e.1, e.2])) = .ok Term.true →
    ∀ e ∈ entries, «shaped_value?/1» e.2 = .ok Term.true := by
  intro entries
  induction entries with
  | nil => simp
  | cons e rest ih =>
    intro h
    simp only [List.map_cons, Term.list, «all_shaped?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    intro x hx
    rcases List.mem_cons.mp hx with rfl | hx
    · simpa [Term.true] using h.1
    · exact ih h.2 x hx

/-- A value `maps:find/2` finds in a shaped table is shaped. -/
theorem found_shaped (table key value : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (found : Erlang.maps.«find/2» key table = .ok (.tuple #[.atom "ok", value])) :
    «shaped_value?/1» value = .ok Term.true := by
  cases table <;> simp [«likely_shaped?/1», Term.true] at shaped
  rename_i entries
  have lookup : Term.mapLookup entries key = some value := by
    simp only [Erlang.maps.«find/2»] at found
    split at found <;> simp_all
  simp only [Erlang.maps.«to_list/1», Lynx.Except.ok_bind] at shaped
  rw [← Term.mapLookup_mapEntries] at lookup
  simp only [Term.mapLookup, Option.map_eq_some_iff] at lookup
  obtain ⟨entry, hit, rfl⟩ := lookup
  exact all_shaped_mem _ shaped entry (List.mem_of_find?_eq_some hit)

/-- A shaped value is a map holding a language that converts to an atom,
and an atom script and territory. -/
theorem shaped_fields (value : Term) (shaped : «shaped_value?/1» value = .ok Term.true) :
    ∃ entries, value = .map entries ∧ ∃ l s t,
      Term.mapLookup entries (.atom "language") = some l ∧
      Term.mapLookup entries (.atom "script") = some s ∧
      Term.mapLookup entries (.atom "territory") = some t ∧
      (∃ a, Erlang.erlang.«binary_to_atom/1» l = .ok a) ∧ (∃ n, s = .atom n) ∧ (∃ n, t = .atom n) := by
  cases value
  case map entries =>
    refine ⟨entries, rfl, ?_⟩
    have keys : ∀ ks, Term.getMapKeys ks (.map entries) = (ks.mapM (Term.mapLookup entries)).getD [] :=
      fun _ => rfl
    simp only [«shaped_value?/1», keys] at shaped
    cases hl : Term.mapLookup entries (.atom "language") <;>
      cases hs : Term.mapLookup entries (.atom "script") <;>
      cases ht : Term.mapLookup entries (.atom "territory") <;>
      simp [hl, hs, ht, List.mapM_cons, Term.true] at shaped
    rename_i l sc t
    simp only [Lynx.Except.tryWith] at shaped
    generalize hc : Lynx.Except.andAlso (Erlang.erlang.«is_binary/1» l)
      (Lynx.Except.andAlso (Erlang.erlang.«is_atom/1» sc) (Erlang.erlang.«is_atom/1» t)) = c at shaped
    cases c with
    | error e => cases e <;> simp at shaped
    | ok v =>
      simp only at shaped
      split at shaped
      · cases hb : Erlang.erlang.«binary_to_atom/1» l with
        | error e => simp [hb] at shaped
        | ok a =>
          simp only [Lynx.Except.andAlso_eq_true] at hc
          obtain ⟨_, hsc, ht⟩ := hc
          refine ⟨l, sc, t, rfl, rfl, rfl, ⟨a, hb⟩, ?_, ?_⟩
          · cases sc <;> simp [Erlang.erlang.«is_atom/1»] at hsc ⊢
          · cases t <;> simp [Erlang.erlang.«is_atom/1»] at ht ⊢
      · simp at shaped
  all_goals simp [«shaped_value?/1», Term.getMapKeys, Term.true] at shaped

/-- `first_match/2` answers `:error`, or a value `maps:find/2` found. -/
theorem first_match_found (table : Term) : ∀ (keys : List Term) (r : Term),
    «first_match/2» (Term.list keys) table = .ok r →
    r = .atom "error" ∨
      ∃ k v, Erlang.maps.«find/2» k table = .ok (.tuple #[.atom "ok", v]) ∧ r = .tuple #[.atom "ok", v] := by
  intro keys
  induction keys with
  | nil => intro r h; simp [«first_match/2»] at h; exact .inl h.symm
  | cons k rest ih =>
    intro r h
    rw [Term.list_cons, «first_match/2».eq_def] at h
    simp only at h
    cases hf : Erlang.maps.«find/2» k table with
    | error e => simp [hf] at h
    | ok x =>
      simp only [hf, Lynx.Except.ok_bind] at h
      split at h
      · rename_i matched
        simp at h
        exact .inr ⟨k, matched, hf, h.symm⟩
      · exact ih r h
      · simp at h

/-- `first_match/2` never raises on a map. -/
theorem first_match_ok (entries : List (Term × Term)) : ∀ (keys : List Term),
    ∃ r, «first_match/2» (Term.list keys) (.map entries) = .ok r := by
  intro keys
  induction keys with
  | nil => exact ⟨.atom "error", by simp [«first_match/2»]⟩
  | cons k rest ih =>
    obtain ⟨r, hr⟩ := ih
    rw [Term.list_cons, «first_match/2».eq_def]
    simp only [Erlang.maps.«find/2»]
    split <;> simp_all

/-- Reading one field a map holds gives its value. -/
theorem getMapKeys_one (entries : List (Term × Term)) (k v : Term)
    (h : Term.mapLookup entries k = some v) : Term.getMapKeys [k] (.map entries) = [v] := by
  show ([k].mapM (Term.mapLookup entries)).getD [] = [v]
  simp [h]

end Elixir.Localize.Locale.ResolutionLawsTest
