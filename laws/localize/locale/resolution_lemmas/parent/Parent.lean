module

public import LikelyShape

@[expose] public section

/-!
Lemmas about `Localize.Locale.Resolution.parent/4`, shared by the parent
laws of `Localize.Locale.ResolutionLawsTest`: on a likely subtags table
that meets `Localize.Locale.Resolution.Invariants.likely_shaped?/1` it
does not raise, an unlisted locale has no listed parent, and the code's
truncation and non-likely-script rule are the laws' statements of TR35's.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest

/-- The code's `without_last/1` and the law's agree on a proper list. -/
theorem without_last_same : ∀ l : List Term,
    Elixir.Localize.Locale.Resolution.«without_last/1» (Term.list l) = «without_last/1» (Term.list l) := by
  intro l
  induction l with
  | nil =>
    simp [Elixir.Localize.Locale.Resolution.«without_last/1», «without_last/1»]
  | cons v rest ih =>
    cases rest with
    | nil => simp [Elixir.Localize.Locale.Resolution.«without_last/1», «without_last/1»]
    | cons w more =>
      rw [Elixir.Localize.Locale.Resolution.«without_last/1».eq_def, «without_last/1».eq_def]
      simp only [Term.list_cons] at ih ⊢
      simp [ih]

/-- A term `proper_list?/1` accepts is a proper list. -/
theorem proper_list_list (v : Term) (h : «proper_list?/1» v = .ok Term.true) :
    ∃ l, v = Term.list l := by
  induction v with
  | nil => exact ⟨[], rfl⟩
  | cons head tail _ ih =>
    rw [«proper_list?/1».eq_def] at h
    obtain ⟨l, rfl⟩ := ih h
    exact ⟨head :: l, rfl⟩
  | _ => simp [«proper_list?/1», Term.true] at h

/-- On a shaped table `likely_script/3` does not raise. -/
theorem likely_script_ok (ln tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «likely_script/3» (.atom ln) (.atom tn) table = .ok r := by
  obtain ⟨entries, rfl⟩ : ∃ entries, table = .map entries := by
    cases table <;> simp [«likely_shaped?/1», Term.true] at shaped; exact ⟨_, rfl⟩
  obtain ⟨b0, h0⟩ : ∃ b, Erlang.erlang.«atom_to_binary/1» (.atom ln) = .ok b := ⟨_, rfl⟩
  obtain ⟨keys, hk⟩ : ∃ keys, «likely_script_keys/2» b0 (.atom tn) = .ok (Term.list keys) := by
    by_cases hn : tn = "nil"
    · subst hn; exact ⟨_, rfl⟩
    · exact ⟨_, by simp [«likely_script_keys/2», hn]; rfl⟩
  obtain ⟨m, hm⟩ := first_match_ok entries keys
  have cls := first_match_found _ _ _ hm
  rw [«likely_script/3»]
  simp only [h0, hk, hm, Lynx.Except.ok_bind]
  rcases cls with rfl | ⟨k, v, found, rfl⟩
  · exact ⟨_, rfl⟩
  · obtain ⟨e, rfl, l, sc, t, hl, hs, ht, -, -, -⟩ :=
      shaped_fields _ (found_shaped _ _ _ shaped found)
    exact ⟨sc, by simp [getMapKeys_one e _ _ hs]⟩

/-- On a shaped table `implied_script?/2` does not raise. -/
theorem implied_ok (ln sn tn : String) (v table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «implied_script?/2» (.tuple #[.atom ln, .atom sn, .atom tn, v]) table = .ok r := by
  obtain ⟨ls, hls⟩ := likely_script_ok ln tn table shaped
  simp only [«implied_script?/2», Lynx.Except.guard_eq, Lynx.Except.tryWith]
  by_cases hs : sn = "nil" <;> by_cases ht : tn = "nil" <;>
    simp [hs, ht, hls, Erlang.erlang.«==/2», Erlang.erlang.«/=/2», Erlang.erlang.«=:=/2»,
      Erlang.erlang.«not/1», Lynx.Except.andAlso, Term.true, Term.false]

/-- With neither the subtags nor their form without a script listed,
`listed_parent/3` answers `:error`. -/
theorem listed_error (ln sn tn : String) (v table : Term) (pe : List (Term × Term))
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (own : Term.mapLookup pe (.tuple #[.atom ln, .atom sn, .atom tn, v]) = none)
    (short : Term.mapLookup pe (.tuple #[.atom ln, .atom "nil", .atom tn, v]) = none) :
    «listed_parent/3» (.tuple #[.atom ln, .atom sn, .atom tn, v]) (.map pe) table =
      .ok (.atom "error") := by
  obtain ⟨r, hr⟩ := implied_ok ln sn tn v table shaped
  simp only [«listed_parent/3», Erlang.maps.«find/2», own, short, Lynx.Except.ok_bind, hr,
    Lynx.Except.guard_eq, Lynx.Except.tryWith]
  split <;> rfl

/-- The code's `truncated/1` is the law's `truncation/1`. -/
theorem truncated_same (ln sn tn : String) (l : List Term) :
    «truncated/1» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) =
      «truncation/1» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) := by
  cases l with
  | cons x rest =>
    simp only [«truncated/1», «truncation/1», Term.list_cons]
    rw [← without_last_same (x :: rest)]
  | nil =>
    by_cases ht : tn = "nil" <;> by_cases hs : sn = "nil" <;>
      simp [«truncated/1», «truncation/1», «root/0», ht, hs, Erlang.erlang.«/=/2»]

/-- The code's `nonlikely_script?/2` is the law's `nonlikely_rule?/3` for
the main component. -/
theorem nonlikely_same (ln sn tn : String) (l : List Term) (table : Term) :
    «nonlikely_script?/2» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) table =
      «nonlikely_rule?/3» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.atom "main") table := by
  by_cases ht : tn = "nil"
  · subst ht
    cases l with
    | nil => simp [«nonlikely_script?/2», «nonlikely_rule?/3»]
    | cons x rest => simp [«nonlikely_script?/2», «nonlikely_rule?/3»]
  · simp [«nonlikely_script?/2», «nonlikely_rule?/3», ht]

/-- `not/1` returns `true` only for `false`. -/
theorem not_true (x : Except Exception Term)
    (h : (do let r ← x; Erlang.erlang.«not/1» r) = .ok (.atom "true")) : x = .ok (.atom "false") := by
  cases x with
  | error e => simp at h
  | ok v =>
    simp only [Lynx.Except.ok_bind] at h
    unfold Erlang.erlang.«not/1» at h
    split at h <;> simp_all [Term.false, Term.true]

/-- The law's `without_last/1` does not raise on a nonempty proper list. -/
theorem without_last_ok : ∀ (x : Term) (rest : List Term),
    ∃ r, «without_last/1» (Term.list (x :: rest)) = .ok r := by
  intro x rest
  induction rest generalizing x with
  | nil => exact ⟨.nil, by simp [«without_last/1»]⟩
  | cons y more ih =>
    obtain ⟨r, hr⟩ := ih y
    refine ⟨.cons x r, ?_⟩
    rw [«without_last/1».eq_def]
    simp only [Term.list_cons] at hr ⊢
    simp [hr]

/-- The law's `truncation/1` does not raise on subtags with a proper list
of variants. -/
theorem truncation_ok (ln sn tn : String) (l : List Term) :
    ∃ r, «truncation/1» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) = .ok r := by
  cases l with
  | cons x rest =>
    obtain ⟨r, hr⟩ := without_last_ok x rest
    exact ⟨.tuple #[.atom ln, .atom sn, .atom tn, r],
      by simp only [«truncation/1», Term.list_cons] at hr ⊢; simp [hr]⟩
  | nil =>
    by_cases ht : tn = "nil" <;> by_cases hs : sn = "nil" <;>
      exact ⟨_, by simp [«truncation/1», Elixir.Localize.Locale.Resolution.«root/0», ht, hs,
        Erlang.erlang.«/=/2»]; rfl⟩

end Elixir.Localize.Locale.ResolutionLawsTest
