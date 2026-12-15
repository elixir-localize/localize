module

public import Walk
public import Minimize

@[expose] public section

/-!
Lemmas about `Localize.Locale.Resolution.bundle_locale_id/4`, for B1 and B2
in `Localize.Locale.ResolutionLawsTest`: before its one aliased step the
bundle walk keeps the subtags shaped, the aliased step lands on subtags P3
bounds, and after it the walk follows the parent walk, so under I2 the walk
returns `und` or a value of the index.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest

/-- The bundle walk's tables. -/
def tablesTerm (ie pe : List (Term × Term)) (table : Term) : Term :=
  .tuple #[.map ie, .map pe, table]

/-- A locale id the bundle walk may return: `und` or a value of the index. -/
def inIndex (ie : List (Term × Term)) (v : Term) : Prop :=
  v = .atom "und" ∨ ∃ k, Term.mapLookup ie k = some v

/-- The walk from a locale other than the root looks it up in the index,
and walks up when it is not there. -/
theorem walk_step (s a table : Term) (ie pe : List (Term × Term))
    (hs : ∀ v, s ≠ .tuple #[.atom "und", .atom "nil", .atom "nil", v]) :
    «walk/3» s (tablesTerm ie pe table) a =
      match Term.mapLookup ie s with
      | some q => .ok q
      | none => «walk_up/3» s (tablesTerm ie pe table) a := by
  rw [tablesTerm, «walk/3».eq_2 _ _ _ _ _ (fun v e => hs v e)]
  simp only [Erlang.maps.«find/2»]
  cases Term.mapLookup ie s <;> rfl

/-- Once aliased, the walk takes the main parent. -/
theorem walk_up_true (s table : Term) (ie pe : List (Term × Term)) :
    «walk_up/3» s (tablesTerm ie pe table) (.atom "true") =
      (do let q ← «parent/4» s (.atom "main") (.map pe) table; «walk/3» q (tablesTerm ie pe table) (.atom "true")) := by
  rw [«walk_up/3».eq_3 _ _ _ (by intros; simp_all)]
  simp [«main_parent/2», tablesTerm]

/-- Subtags are the root's in some variants, or not. -/
theorem root_or_not (s : Term) :
    (∃ v, s = .tuple #[.atom "und", .atom "nil", .atom "nil", v]) ∨
      (∀ v, s ≠ .tuple #[.atom "und", .atom "nil", .atom "nil", v]) := by
  by_cases h : ∃ v, s = .tuple #[.atom "und", .atom "nil", .atom "nil", v]
  · exact .inl h
  · exact .inr (fun v e => h ⟨v, e⟩)

/-- The walk ends at the root's subtags, whatever their variants. -/
theorem walk_root (v t a : Term) :
    «walk/3» (.tuple #[.atom "und", .atom "nil", .atom "nil", v]) t a = .ok (.atom "und") :=
  «walk/3».eq_1 _ _ _

/-- Once aliased, the walk from a locale whose parent walk reaches the root
returns `und` or a value of the index. -/
theorem walk_true (ie pe : List (Term × Term)) (table : Term) : ∀ (n : Nat) (s : Term),
    «reaches_root?/5» s (.atom "main") (.map pe) table (.integer n) = .ok Term.true →
    ∃ v, «walk/3» s (tablesTerm ie pe table) (.atom "true") = .ok v ∧ inIndex ie v := by
  intro n
  induction n with
  | zero =>
    intro s h
    rcases root_or_not s with ⟨v, rfl⟩ | hs
    · exact ⟨_, walk_root _ _ _, .inl rfl⟩
    · rw [show ((0 : Nat) : Int) = 0 from rfl, reaches_root_zero _ _ _ _ (hs .nil)] at h
      simp [Term.true, Term.false] at h
  | succ n ih =>
    intro s h
    rcases root_or_not s with ⟨v, rfl⟩ | hs
    · exact ⟨_, walk_root _ _ _, .inl rfl⟩
    rw [show ((n + 1 : Nat) : Int) = (n : Int) + 1 by omega, reaches_root_step _ _ _ _ _ (hs .nil)] at h
    rw [walk_step _ _ _ _ _ hs]
    cases hk : Term.mapLookup ie s with
    | some q => exact ⟨q, rfl, .inr ⟨s, hk⟩⟩
    | none =>
      simp only
      rw [walk_up_true]
      cases hp : «parent/4» s (.atom "main") (.map pe) table with
      | error e => simp [hp] at h
      | ok q =>
        simp only [hp, Lynx.Except.ok_bind] at h ⊢
        exact ih q h

/-- On a shaped table `likely_script/3` returns an atom. -/
theorem likely_script_atom (ln tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ n, «likely_script/3» (.atom ln) (.atom tn) table = .ok (.atom n) := by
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
  · exact ⟨"nil", rfl⟩
  · obtain ⟨e, rfl, l, sc, t, hl, hs, ht, -, ⟨n, rfl⟩, -⟩ :=
      shaped_fields _ (found_shaped _ _ _ shaped found)
    exact ⟨n, by simp [getMapKeys_one e _ _ hs]⟩

/-- On a shaped table `aliases_to_script?/2` does not raise. -/
theorem aliases_ok (ln tn : String) (v : Term) (ie pe : List (Term × Term)) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «aliases_to_script?/2» (.tuple #[.atom ln, .atom "nil", .atom tn, v]) (tablesTerm ie pe table) =
      .ok r := by
  obtain ⟨x, hx⟩ := listed_ok ln "nil" tn v table pe shaped
  obtain ⟨n, hn⟩ := likely_script_atom ln tn table shaped
  simp only [«aliases_to_script?/2», tablesTerm, Lynx.Except.guard_eq, Lynx.Except.tryWith]
  by_cases ht : tn = "nil"
  · subst ht; simp [Erlang.erlang.«/=/2»]
  · simp [Erlang.erlang.«/=/2», ht, hx, hn, Lynx.Except.andAlso]
    split <;> by_cases hc : Term.compare (Term.fuel x (.atom "error")) x (.atom "error") = .eq <;>
      simp [Erlang.erlang.«==/2», hc]

/-- A term `Invariants.proper_list?/1` accepts is a list. -/
theorem invariants_proper_list (v : Term)
    (h : Elixir.Localize.Locale.Resolution.Invariants.«proper_list?/1» v = .ok (.atom "true")) :
    ∃ l : List Term, v = Term.list l := by
  induction v with
  | nil => exact ⟨[], rfl⟩
  | cons x rest _ ih =>
    rw [Elixir.Localize.Locale.Resolution.Invariants.«proper_list?/1».eq_def] at h
    obtain ⟨l, rfl⟩ := ih h
    exact ⟨x :: l, rfl⟩
  | _ => simp [Elixir.Localize.Locale.Resolution.Invariants.«proper_list?/1»] at h

/-- Every parent of a table `parents_shaped?/1` accepts is subtags. -/
theorem listed_shaped (pe : List (Term × Term)) (k q : Term)
    (hp : «parents_shaped?/1» (.map pe) = .ok Term.true)
    (hq : Term.mapLookup pe k = some q) :
    ∃ (ln sn tn : String) (l : List Term), q = .tuple #[.atom ln, .atom sn, .atom tn, Term.list l] := by
  have mem : ∀ (entries : List (Term × Term)),
      «all_parents_shaped?/1» (Term.list (entries.map fun e => Term.tuple #[e.1, e.2])) = .ok Term.true →
      ∀ e ∈ entries, «shaped_subtags?/1» e.2 = .ok Term.true := by
    intro entries
    induction entries with
    | nil => simp
    | cons e rest ih =>
      intro h
      simp only [List.map_cons, Term.list, «all_parents_shaped?/1», Term.true,
        Lynx.Except.andAlso_eq_true] at h
      intro x hx
      rcases List.mem_cons.mp hx with rfl | hx
      · simpa [Term.true] using h.1
      · exact ih h.2 x hx
  simp only [«parents_shaped?/1», Erlang.maps.«to_list/1», Lynx.Except.ok_bind] at hp
  rw [← Term.mapLookup_mapEntries] at hq
  simp only [Term.mapLookup, Option.map_eq_some_iff] at hq
  obtain ⟨entry, hit, rfl⟩ := hq
  have hs := mem _ hp entry (List.mem_of_find?_eq_some hit)
  generalize entry.2 = q at hs
  simp only [«shaped_subtags?/1», Lynx.Except.guard_eq, Lynx.Except.tryWith] at hs
  split at hs
  · rename_i a b c d
    generalize hg : Lynx.Except.andAlso _ _ = g at hs
    cases g with
    | error e => cases e <;> simp at hs
    | ok w =>
      simp only at hs
      split at hs
      · rename_i hw
        obtain ⟨ln, rfl⟩ : ∃ n, a = .atom n := by
          cases a <;> simp [Lynx.Except.andAlso, Erlang.erlang.«is_atom/1»] at hg ⊢
          all_goals (subst hg; simp at hw)
        obtain ⟨sn, rfl⟩ : ∃ n, b = .atom n := by
          cases b <;> simp [Lynx.Except.andAlso, Erlang.erlang.«is_atom/1»] at hg ⊢
          all_goals (subst hg; simp at hw)
        obtain ⟨tn, rfl⟩ : ∃ n, c = .atom n := by
          cases c <;> simp [Lynx.Except.andAlso, Erlang.erlang.«is_atom/1»] at hg ⊢
          all_goals (subst hg; simp at hw)
        obtain ⟨l, rfl⟩ := invariants_proper_list d hs
        exact ⟨ln, sn, tn, l, rfl⟩
      · simp at hs
  · simp at hs

/-- Before aliasing, the walk from subtags whose parent walk reaches the root
returns `und` or a value of the index: a parent step keeps the subtags shaped,
and the one aliased step lands on subtags P3 bounds. -/
theorem walk_false (ie pe : List (Term × Term)) (table : Term) (f : Nat)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (pshaped : «parents_shaped?/1» (.map pe) = .ok Term.true)
    (walks : «parent_walks_end?/4» (.map pe) (.atom "main") table (.integer f) = .ok Term.true) :
    ∀ (n : Nat) (ln sn tn : String) (l : List Term),
      «reaches_root?/5» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.atom "main") (.map pe)
        table (.integer n) = .ok Term.true →
      ∃ v, «walk/3» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (tablesTerm ie pe table)
        (.atom "false") = .ok v ∧ inIndex ie v := by
  intro n
  induction n with
  | zero =>
    intro ln sn tn l h
    rcases root_or_not (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) with ⟨v, e⟩ | hs
    · rw [e]; exact ⟨_, walk_root _ _ _, .inl rfl⟩
    · rw [show ((0 : Nat) : Int) = 0 from rfl, reaches_root_zero _ _ _ _ (hs .nil)] at h
      simp [Term.true, Term.false] at h
  | succ n ih =>
    intro ln sn tn l h
    rcases root_or_not (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) with ⟨v, e⟩ | hs
    · rw [e]; exact ⟨_, walk_root _ _ _, .inl rfl⟩
    rw [show ((n + 1 : Nat) : Int) = (n : Int) + 1 by omega, reaches_root_step _ _ _ _ _ (hs .nil)] at h
    -- The main parent step, shared by both clauses of `walk_up/3`.
    have up : ∃ v, (do
        let q ← «parent/4» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.atom "main") (.map pe) table
        «walk/3» q (tablesTerm ie pe table) (.atom "false")) = .ok v ∧ inIndex ie v := by
      obtain ⟨q, hq, cls⟩ := parent_cases ln sn tn "main" l pe table shaped
      rw [hq] at h ⊢
      simp only [Lynx.Except.ok_bind] at h ⊢
      rcases cls with ⟨k, hk⟩ | rfl | ⟨sn', tn', l', rfl, -⟩
      · obtain ⟨ln', sn', tn', l', rfl⟩ := listed_shaped pe k q pshaped hk
        exact ih _ _ _ _ h
      · exact ⟨_, walk_root _ _ _, .inl rfl⟩
      · exact ih _ _ _ _ h
    rw [walk_step _ _ _ _ _ hs]
    cases hk : Term.mapLookup ie (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) with
    | some q => exact ⟨q, rfl, .inr ⟨_, hk⟩⟩
    | none =>
      simp only
      by_cases hsn : sn = "nil"
      · subst hsn
        obtain ⟨r, hr⟩ := aliases_ok ln tn (Term.list l) ie pe table shaped
        rw [tablesTerm] at hr up ⊢
        rw [«walk_up/3».eq_1]
        simp only [hr, Lynx.Except.ok_bind, Lynx.Except.guard_eq, Lynx.Except.tryWith]
        generalize r.isMember _ = m
        split
        · simpa [«main_parent/2»] using up
        · obtain ⟨sc, hsc⟩ := likely_script_atom ln tn table shaped
          simp only [hsc, Lynx.Except.ok_bind]
          have reach := walk_ends "main" pe table f shaped walks (sz ln sc tn l) ln sc tn l (Nat.le_refl _)
          exact walk_true ie pe table _ _ reach
      · rw [«walk_up/3».eq_3 _ _ _ (by intro a b c e; simp at e; exact fun _ => hsn e.2.1)]
        simpa [«main_parent/2», tablesTerm] using up

/-- On a shaped table `implied_script?/2` answers `true` or `false`. -/
theorem implied_bool (ln sn tn : String) (v table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «implied_script?/2» (.tuple #[.atom ln, .atom sn, .atom tn, v]) table = .ok r ∧
      (r = .atom "true" ∨ r = .atom "false") := by
  obtain ⟨ls, hls⟩ := likely_script_ok ln tn table shaped
  simp only [«implied_script?/2», Lynx.Except.guard_eq, Lynx.Except.tryWith]
  by_cases hs : sn = "nil" <;> by_cases ht : tn = "nil" <;>
    simp [hs, ht, hls, Erlang.erlang.«==/2», Erlang.erlang.«/=/2», Erlang.erlang.«=:=/2»,
      Erlang.erlang.«not/1», Lynx.Except.andAlso, Term.true, Term.false]
  all_goals exact Classical.em _

/-- On a shaped table `implied_language_script?/2` answers `true` or `false`. -/
theorem implied_language_bool (ln sn tn : String) (v table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «implied_language_script?/2» (.tuple #[.atom ln, .atom sn, .atom tn, v]) table = .ok r ∧
      (r = .atom "true" ∨ r = .atom "false") := by
  obtain ⟨ls, hls⟩ := likely_script_ok ln "nil" table shaped
  simp only [«implied_language_script?/2», Lynx.Except.guard_eq, Lynx.Except.tryWith]
  by_cases hs : sn = "nil" <;> by_cases ht : tn = "nil" <;>
    simp [hs, ht, hls, Erlang.erlang.«==/2», Erlang.erlang.«/=/2»]
  all_goals exact Classical.em _

/-- `without_implied_script/2` keeps the subtags or drops their script. -/
theorem without_implied_ok (ln sn tn : String) (l : List Term) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ sn', «without_implied_script/2» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) table =
      .ok (.tuple #[.atom ln, .atom sn', .atom tn, Term.list l]) := by
  obtain ⟨r1, h1, b1⟩ := implied_bool ln sn tn (Term.list l) table shaped
  obtain ⟨r2, h2, b2⟩ := implied_language_bool ln sn tn (Term.list l) table shaped
  simp only [«without_implied_script/2», Lynx.Except.orElse, h1, Lynx.Except.ok_bind]
  rcases b1 with rfl | rfl
  · simp [Term.isMember]
  · simp only [h2]
    rcases b2 with rfl | rfl
    · simp [Term.isMember]
    · simp [Term.isMember]

/-- `Map.get/2` answers `nil`, or a value of the map. -/
theorem map_get_cases (ie : List (Term × Term)) (k : Term) :
    ∃ v, Elixir.Map.«get/2» (.map ie) k = .ok v ∧ (v = .atom "nil" ∨ Term.mapLookup ie k = some v) := by
  have keys : ∀ ks, Term.getMapKeys ks (.map ie) = (ks.mapM (Term.mapLookup ie)).getD [] :=
    fun _ => rfl
  simp only [Elixir.Map.«get/2», Elixir.Map.«get/3», keys]
  cases hl : Term.mapLookup ie k <;> simp [hl, List.mapM_cons]

/-- `start_locale_id/2` answers `nil`, or a value of the index. -/
theorem start_cases (ie pe : List (Term × Term)) (table : Term) (ln sn tn : String) (l : List Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ x, «start_locale_id/2» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (tablesTerm ie pe table) =
      .ok x ∧ (x = .atom "nil" ∨ ∃ k, Term.mapLookup ie k = some x) := by
  simp only [«start_locale_id/2», tablesTerm, Erlang.maps.«find/2»]
  cases hk : Term.mapLookup ie (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) with
  | some q => exact ⟨q, rfl, .inr ⟨_, hk⟩⟩
  | none =>
    simp only [Lynx.Except.ok_bind]
    cases l with
    | nil => exact ⟨_, by simp [«variant_locale_id/2»], .inl rfl⟩
    | cons x rest =>
      obtain ⟨r, hr⟩ := minimize_ok ln sn tn (.atom "region") table rfl shaped
      simp only [«variant_locale_id/2», hr, Lynx.Except.ok_bind]
      split
      · obtain ⟨w, hg, hw⟩ := map_get_cases ie _
        rw [hg]
        rcases hw with rfl | hw
        · exact ⟨_, rfl, .inl rfl⟩
        · exact ⟨_, rfl, .inr ⟨_, hw⟩⟩
      · exact ⟨_, rfl, .inl rfl⟩

/-- B1 for a language other than `und`: the index, the start or the walk. -/
theorem bundle_given (ie pe : List (Term × Term)) (table : Term) (f : Nat)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (pshaped : «parents_shaped?/1» (.map pe) = .ok Term.true)
    (walks : «parent_walks_end?/4» (.map pe) (.atom "main") table (.integer f) = .ok Term.true)
    (ln sn tn : String) (l : List Term) (hu : ln ≠ "und") :
    ∃ v, «bundle_locale_id/4» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.map ie) (.map pe)
      table = .ok v ∧ inIndex ie v := by
  rw [«bundle_locale_id/4».eq_3 _ _ _ _ (by simp [hu]) (by simp [hu])]
  simp only [Erlang.maps.«find/2»]
  cases hk : Term.mapLookup ie (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) with
  | some q => exact ⟨q, rfl, .inr ⟨_, hk⟩⟩
  | none =>
    obtain ⟨sn', hs⟩ := without_implied_ok ln sn tn l table shaped
    obtain ⟨x, hx, cls⟩ := start_cases ie pe table ln sn' tn l shaped
    simp only [tablesTerm] at hx
    simp only [Lynx.Except.ok_bind, pure, Except.pure, hs, hx]
    have walked := walk_false ie pe table f shaped pshaped walks _ ln sn' tn l
      (walk_ends "main" pe table f shaped walks (sz ln sn' tn l) ln sn' tn l (Nat.le_refl _))
    simp only [tablesTerm] at walked
    rcases cls with rfl | ⟨k, hx'⟩
    · exact walked
    · split
      · exact walked
      · exact ⟨x, rfl, .inr ⟨k, hx'⟩⟩

/-- B1 for any subtags: `und` with a script or territory takes the language
likely subtags give it, once. -/
theorem bundle_any (ie pe : List (Term × Term)) (table : Term) (f : Nat)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (pshaped : «parents_shaped?/1» (.map pe) = .ok Term.true)
    (walks : «parent_walks_end?/4» (.map pe) (.atom "main") table (.integer f) = .ok Term.true)
    (ln sn tn : String) (l : List Term) :
    ∃ v, «bundle_locale_id/4» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.map ie) (.map pe)
      table = .ok v ∧ inIndex ie v := by
  by_cases hu : ln = "und"
  · subst hu
    by_cases hr : sn = "nil" ∧ tn = "nil"
    · obtain ⟨rfl, rfl⟩ := hr
      exact ⟨_, «bundle_locale_id/4».eq_1 _ _ _ _, .inl rfl⟩
    rw [«bundle_locale_id/4».eq_2 _ _ _ _ _ _ (by intro a b; simp at a b; exact hr ⟨a, b⟩)]
    obtain ⟨r, hm, -⟩ := maximize_result "und" sn tn table shaped
    have atoms := maximize_atoms "und" sn tn table shaped r hm
    simp only [hm, Lynx.Except.ok_bind]
    split
    · exact ⟨_, rfl, .inl rfl⟩
    · rename_i L s' t' hne
      obtain ⟨⟨a, rfl⟩, -, -⟩ := atoms _ _ _ rfl
      have ha : a ≠ "und" := by
        intro e; subst e
        exact hne rfl
      exact bundle_given ie pe table f shaped pshaped walks a sn tn l ha
    · exact ⟨_, rfl, .inl rfl⟩
  · exact bundle_given ie pe table f shaped pshaped walks ln sn tn l hu

/-- A locale id the bundle walk may return passes `in_index?/2`. -/
theorem in_index_true (ie : List (Term × Term)) (v : Term) (h : inIndex ie v) :
    «in_index?/2» v (.map ie) = .ok Term.true := by
  simp only [«in_index?/2», Lynx.Except.orElse]
  rcases h with rfl | ⟨k, hk⟩
  · simp [Erlang.erlang.«==/2», Term.true]
  · have mem : ∃ x ∈ (Term.mapEntries ie).map Prod.snd,
        Term.compareExact (Term.fuel x v) x v = .eq := by
      rw [← Term.mapLookup_mapEntries] at hk
      simp only [Term.mapLookup, Option.map_eq_some_iff] at hk
      obtain ⟨entry, hit, rfl⟩ := hk
      exact ⟨entry.2, List.mem_map_of_mem (List.mem_of_find?_eq_some hit), Term.compareExact_self _⟩
    by_cases hc : Term.compare (Term.fuel v (.atom "und")) v (.atom "und") = .eq
    · simp [Erlang.erlang.«==/2», hc, Term.true]
    · simp only [List.mem_map] at mem
      obtain ⟨x, ⟨e, he, rfl⟩, hx⟩ := mem
      simp [Erlang.erlang.«==/2», hc, Term.true, Term.false, Erlang.maps.«values/1»]
      exact ⟨e.2, ⟨e.1, he⟩, hx⟩

/-- A key of the index that is not an `und` key resolves to its own id. -/
theorem bundle_hit (ln sn tn : String) (v : Term) (ie : List (Term × Term)) (p t q : Term)
    (hu : ln ≠ "und") (hq : Term.mapLookup ie (.tuple #[.atom ln, .atom sn, .atom tn, v]) = some q) :
    «bundle_locale_id/4» (.tuple #[.atom ln, .atom sn, .atom tn, v]) (.map ie) p t = .ok q := by
  rw [«bundle_locale_id/4».eq_3 _ _ _ _ (by simp [hu]) (by simp [hu])]
  simp [Erlang.maps.«find/2», hq]

end Elixir.Localize.Locale.ResolutionLawsTest
