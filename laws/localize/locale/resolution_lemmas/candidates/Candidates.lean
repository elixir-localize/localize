module

public import Maximize

@[expose] public section

/-!
Lemmas for L4's candidate half in `Localize.Locale.ResolutionLawsTest`:
`maximize/2` returns `:error` or `:no_data` only when none of the four
lookup keys TR35 names for a language, script and territory is a key of the
likely subtags table, so `first_match/2` never passes over a key that is
there and the table is looked up by the text the law expects.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest

/-- `first_match/2` answers `:error` only when no key is in the table. -/
theorem first_match_absent (entries : List (Term × Term)) : ∀ (keys : List Term),
    «first_match/2» (Term.list keys) (.map entries) = .ok (.atom "error") →
    «none_present?/2» (Term.list keys) (.map entries) = .ok (.atom "true") := by
  intro keys
  induction keys with
  | nil => intro _; simp [«none_present?/2»]
  | cons k rest ih =>
    intro h
    rw [Term.list_cons, «first_match/2».eq_def] at h
    simp only [Erlang.maps.«find/2»] at h
    cases hk : Term.mapLookup entries k with
    | some v => simp [hk] at h
    | none =>
      simp only [hk, Lynx.Except.ok_bind] at h
      rw [Term.list_cons, «none_present?/2»]
      simp [Erlang.erlang.«is_map_key/2», hk, Term.false, ih h]

/-- The law's `subtag_key/2` is the text `maximize/2` looks a subtag up by:
`subtag_text/1` of what `strip_sentinel/2` keeps. -/
theorem key_text (n z : String) :
    ∃ b, «subtag_key/2» (.atom n) (.atom z) = .ok b ∧
      ∀ m, «strip_sentinel/2» (.atom n) (.atom z) = .ok (.atom m) → «subtag_text/1» (.atom m) = .ok b := by
  by_cases hn : n = "nil"
  · subst hn
    refine ⟨.atom "nil", by simp [«subtag_key/2»], ?_⟩
    intro m h; simp [«strip_sentinel/2»] at h; subst h; simp [«subtag_text/1»]
  · by_cases hz : n = z
    · subst hz
      refine ⟨.atom "nil", by simp [«subtag_key/2», hn, Erlang.erlang.«==/2»], ?_⟩
      intro m h; simp [«strip_sentinel/2», hn, Erlang.erlang.«==/2»] at h; subst h; simp [«subtag_text/1»]
    · obtain ⟨b, hb⟩ : ∃ b, Erlang.erlang.«atom_to_binary/1» (.atom n) = .ok b := ⟨_, rfl⟩
      refine ⟨b, by simp [«subtag_key/2», hn, hz, Erlang.erlang.«==/2», hb], ?_⟩
      intro m h; simp [«strip_sentinel/2», hn, hz, Erlang.erlang.«==/2»] at h; subst h
      simp [«subtag_text/1», hn, hb]

/-- L4's candidate half: on a shaped table, `maximize/2` fails only when
none of TR35's lookup keys for the triple is a key of the table. -/
theorem failure_only_without_key_result (ln sn tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r keys, «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn]) table = .ok r ∧
      «lookup_keys/3» (.atom ln) (.atom sn) (.atom tn) = .ok keys ∧
      «failure_without_key?/3» r keys table = .ok (.atom "true") := by
  obtain ⟨entries, rfl⟩ : ∃ entries, table = .map entries := by
    cases table <;> simp [«likely_shaped?/1», Term.true] at shaped; exact ⟨_, rfl⟩
  obtain ⟨L, hL, aL, -, -⟩ := guard_member ln (.atom "und")
  obtain ⟨L0, rfl⟩ : ∃ L0, L = .atom L0 := by rcases aL with rfl | rfl <;> exact ⟨_, rfl⟩
  obtain ⟨S0, hS0, -⟩ := strip_kept sn "Zzzz"
  obtain ⟨T0, hT0, -⟩ := strip_kept tn "ZZ"
  obtain ⟨b0, h0⟩ : ∃ b, Erlang.erlang.«atom_to_binary/1» (.atom L0) = .ok b := ⟨_, rfl⟩
  obtain ⟨b1, hk1, ht1⟩ := key_text sn "Zzzz"
  obtain ⟨b2, hk2, ht2⟩ := key_text tn "ZZ"
  have hkeys : «lookup_keys/3» (.atom ln) (.atom sn) (.atom tn) =
      .ok (Term.list [.tuple #[b0, b1, b2], .tuple #[b0, b1, .atom "nil"],
        .tuple #[b0, .atom "nil", b2], .tuple #[b0, .atom "nil", .atom "nil"]]) := by
    rw [«lookup_keys/3»]
    simp only [pure, Except.pure]
    rw [hL]
    simp [h0, hk1, hk2]
  suffices hm : ∃ r, «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn]) (.map entries) = .ok r ∧
      «failure_without_key?/3» r (Term.list [.tuple #[b0, b1, b2], .tuple #[b0, b1, .atom "nil"],
        .tuple #[b0, .atom "nil", b2], .tuple #[b0, .atom "nil", .atom "nil"]]) (.map entries) =
        .ok (.atom "true") by
    obtain ⟨r, hr, hf⟩ := hm
    exact ⟨r, _, hr, hkeys, hf⟩
  rw [«maximize/2»]
  simp only [pure, Except.pure]
  rw [hL]
  simp only [Lynx.Except.ok_bind]
  rw [hS0]
  simp only [Lynx.Except.ok_bind]
  rw [hT0]
  simp only [Lynx.Except.ok_bind]
  rw [complete_check]
  simp only [Lynx.Except.ok_bind]
  by_cases hc : L0 ≠ "und" ∧ S0 ≠ "nil" ∧ T0 ≠ "nil"
  · simp only [hc, ne_eq, not_false_eq_true, and_self, ite_true]
    exact ⟨_, rfl, by simp [«failure_without_key?/3»]⟩
  · simp only [hc, ite_false]
    rw [«likely_subtags_for/4»]
    simp only [h0, ht1 S0 hS0, ht2 T0 hT0, «candidates/3», Lynx.Except.ok_bind, pure, Except.pure]
    obtain ⟨m, hm⟩ := first_match_ok entries
      [.tuple #[b0, b1, b2], .tuple #[b0, b1, .atom "nil"], .tuple #[b0, .atom "nil", b2],
        .tuple #[b0, .atom "nil", .atom "nil"]]
    have cls := first_match_found _ _ _ hm
    rw [hm]
    simp only [Lynx.Except.ok_bind]
    rcases cls with rfl | ⟨k, v, found, rfl⟩
    · have hn := first_match_absent entries _ hm
      by_cases hu : L0 = "und"
      · subst hu
        refine ⟨.atom "error", by simp [Erlang.erlang.«/=/2»], ?_⟩
        simpa [«failure_without_key?/3»] using hn
      · refine ⟨.atom "no_data", by simp [Erlang.erlang.«/=/2», hu], ?_⟩
        simpa [«failure_without_key?/3»] using hn
    · obtain ⟨e, rfl, l, sc, t, hl, hs, ht, ⟨a, ha⟩, ⟨scn, rfl⟩, ⟨tn', rfl⟩⟩ :=
        shaped_fields _ (found_shaped _ _ _ shaped found)
      simp only [getMapKeys_one e _ _ hl, getMapKeys_one e _ _ hs, getMapKeys_one e _ _ ht,
        Lynx.Except.ok_bind, to_atom_atom]
      obtain ⟨L', hL', -⟩ := language_kept L0 l a ha
      obtain ⟨S', hS, -, -, -⟩ := guard_member S0 (.atom scn)
      obtain ⟨T', hT, -, -, -⟩ := guard_member T0 (.atom tn')
      rw [hL']
      simp only [Lynx.Except.ok_bind]
      rw [hS]
      simp only [Lynx.Except.ok_bind]
      rw [hT]
      simp only [Lynx.Except.ok_bind]
      exact ⟨_, rfl, by simp [«failure_without_key?/3»]⟩

end Elixir.Localize.Locale.ResolutionLawsTest
