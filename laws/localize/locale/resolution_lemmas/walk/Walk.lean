module

public import Parent

@[expose] public section

/-!
Lemmas about `Localize.Locale.Resolution.Invariants.reaches_root?/5`, the
parent walk, for P3 in `Localize.Locale.ResolutionLawsTest`: every step of
`Localize.Locale.Resolution.parent/4` goes to a listed parent, to the root,
or to a locale with fewer subtags, so under I2 the walk from any locale
ends.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest


/-- The root's subtags. -/
def rootTerm : Term := .tuple #[.atom "und", .atom "nil", .atom "nil", .nil]

/-- The walk from the root has reached it, whatever its fuel. -/
theorem reaches_root_root (c p t f : Term) : «reaches_root?/5» rootTerm c p t f = .ok Term.true := by
  rw [«reaches_root?/5».eq_def]
  rfl

/-- With no fuel left the walk from any other locale has not reached the root. -/
theorem reaches_root_zero (s c p t : Term) (hs : s ≠ rootTerm) :
    «reaches_root?/5» s c p t (.integer 0) = .ok Term.false := by
  rw [«reaches_root?/5».eq_2 _ _ _ _ hs]
  rfl

/-- With fuel left the walk from any other locale takes one parent step. -/
theorem reaches_root_step (n : Nat) (s c p t : Term) (hs : s ≠ rootTerm) :
    «reaches_root?/5» s c p t (.integer ((n : Int) + 1)) =
      (do let q ← «parent/4» s c p t; «reaches_root?/5» q c p t (.integer n)) := by
  rw [«reaches_root?/5».eq_3 _ _ _ _ _ hs (by simp; omega)]
  have gt : compare ((n : Int) + 1) 0 = Ordering.gt := by
    rw [Int.compare_eq_gt]; omega
  simp [Erlang.erlang.«>/2», gt]

/-- A walk that reaches the root with some fuel reaches it with more. -/
theorem reaches_root_mono (c p t : Term) : ∀ (n : Nat) (s : Term),
    «reaches_root?/5» s c p t (.integer n) = .ok Term.true →
    ∀ m : Nat, n ≤ m → «reaches_root?/5» s c p t (.integer m) = .ok Term.true := by
  intro n
  induction n with
  | zero =>
    intro s h m _
    by_cases hs : s = rootTerm
    · subst hs; exact reaches_root_root _ _ _ _
    · rw [show ((0 : Nat) : Int) = 0 from rfl, reaches_root_zero s c p t hs] at h
      simp [Term.false, Term.true] at h
  | succ k ih =>
    intro s h m hm
    by_cases hs : s = rootTerm
    · subst hs; exact reaches_root_root _ _ _ _
    obtain ⟨j, rfl⟩ : ∃ j, m = j + 1 := ⟨m - 1, by omega⟩
    rw [show ((k + 1 : Nat) : Int) = (k : Int) + 1 by omega, reaches_root_step k s c p t hs] at h
    rw [show ((j + 1 : Nat) : Int) = (j : Int) + 1 by omega, reaches_root_step j s c p t hs]
    cases hp : «parent/4» s c p t with
    | error e => simp [hp] at h
    | ok q =>
      simp only [hp, Lynx.Except.ok_bind] at h ⊢
      exact ih q h j (by omega)


/-- `maps:find/2` answers `:error`, or a value its key looks up. -/
theorem find_cases (k : Term) (pe : List (Term × Term)) (x : Term)
    (h : Erlang.maps.«find/2» k (.map pe) = .ok x) :
    x = .atom "error" ∨ ∃ q, Term.mapLookup pe k = some q ∧ x = .tuple #[.atom "ok", q] := by
  simp only [Erlang.maps.«find/2»] at h
  cases hl : Term.mapLookup pe k <;> simp [hl] at h
  · exact .inl h.symm
  · exact .inr ⟨_, rfl, h.symm⟩

/-- `listed_parent/3` answers `:error`, or a value of the parent locales. -/
theorem listed_cases (a b c d table x : Term) (pe : List (Term × Term))
    (h : «listed_parent/3» (.tuple #[a, b, c, d]) (.map pe) table = .ok x) :
    x = .atom "error" ∨ ∃ k q, Term.mapLookup pe k = some q ∧ x = .tuple #[.atom "ok", q] := by
  simp only [«listed_parent/3»] at h
  generalize hf : Erlang.maps.«find/2» (.tuple #[a, b, c, d]) (.map pe) = f at h
  cases f with
  | error e => simp at h
  | ok y =>
    simp only [Lynx.Except.ok_bind] at h
    rcases find_cases _ _ _ hf with rfl | ⟨q, hq, rfl⟩
    · simp only at h
      generalize hi : «implied_script?/2» (.tuple #[a, b, c, d]) table = i at h
      cases i with
      | error e => simp at h
      | ok r =>
        simp only [Lynx.Except.ok_bind, Lynx.Except.guard_eq, Lynx.Except.tryWith] at h
        generalize r.isMember _ = m at h
        split at h
        · simp at h; exact .inl h.symm
        · rcases find_cases _ _ _ h with rfl | ⟨q, hq, rfl⟩
          · exact .inl rfl
          · exact .inr ⟨_, _, hq, rfl⟩
    · simp at h; exact .inr ⟨_, q, hq, h.symm⟩


/-- The number of subtags `size/1` counts. -/
def sz (ln sn tn : String) (l : List Term) : Nat :=
  (if ln = "und" then 0 else 1) + (if sn = "nil" then 0 else 1) + (if tn = "nil" then 0 else 1) + l.length

/-- The code's `without_last/1` removes one variant. -/
theorem code_without_last : ∀ (x : Term) (rest : List Term),
    ∃ r : List Term, Elixir.Localize.Locale.Resolution.«without_last/1» (Term.list (x :: rest)) =
      .ok (Term.list r) ∧ r.length = rest.length := by
  intro x rest
  induction rest generalizing x with
  | nil => exact ⟨[], by simp [Elixir.Localize.Locale.Resolution.«without_last/1»], rfl⟩
  | cons y more ih =>
    obtain ⟨r, hr, hl⟩ := ih y
    refine ⟨x :: r, ?_, by simp [hl]⟩
    rw [Elixir.Localize.Locale.Resolution.«without_last/1».eq_def]
    simp [hr]

/-- Truncation gives the root, or a locale in the same language with fewer
subtags. -/
theorem truncated_cases (ln sn tn : String) (l : List Term) :
    ∃ q, «truncated/1» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) = .ok q ∧
      (q = rootTerm ∨ ∃ sn' tn' l', q = .tuple #[.atom ln, .atom sn', .atom tn', Term.list l'] ∧
        sz ln sn' tn' l' < sz ln sn tn l) := by
  cases l with
  | cons x rest =>
    obtain ⟨r, hr, hl⟩ := code_without_last x rest
    refine ⟨.tuple #[.atom ln, .atom sn, .atom tn, Term.list r], ?_, .inr ⟨sn, tn, r, rfl, ?_⟩⟩
    · simp only [«truncated/1»] at hr ⊢
      simp [hr]
    · simp [sz, hl]
  | nil =>
    by_cases ht : tn = "nil"
    · subst ht
      by_cases hs : sn = "nil"
      · subst hs
        exact ⟨rootTerm, by simp [«truncated/1», rootTerm, Erlang.erlang.«/=/2»], .inl rfl⟩
      · refine ⟨.tuple #[.atom ln, .atom "nil", .atom "nil", Term.list []], ?_, .inr ⟨"nil", "nil", [], rfl, ?_⟩⟩
        · simp [«truncated/1», hs, Erlang.erlang.«/=/2»]
        · simp [sz, hs]
    · refine ⟨.tuple #[.atom ln, .atom sn, .atom "nil", Term.list []], ?_, .inr ⟨sn, "nil", [], rfl, ?_⟩⟩
      · simp [«truncated/1», ht, Erlang.erlang.«/=/2»]
      · simp [sz, ht]


/-- On a shaped table `nonlikely_script?/2` does not raise. -/
theorem nonlikely_ok (ln sn tn : String) (l : List Term) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «nonlikely_script?/2» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) table = .ok r := by
  obtain ⟨ls, hls⟩ := likely_script_ok ln "nil" table shaped
  by_cases ht : tn = "nil"
  · subst ht
    cases l with
    | nil =>
      by_cases hs : sn = "nil"
      · subst hs; exact ⟨_, by simp [«nonlikely_script?/2», Erlang.erlang.«/=/2»]; rfl⟩
      · exact ⟨_, by simp [«nonlikely_script?/2», hs, hls, Erlang.erlang.«/=/2»]; rfl⟩
    | cons x rest => exact ⟨_, by simp [«nonlikely_script?/2»]; rfl⟩
  · exact ⟨_, by simp [«nonlikely_script?/2», ht]; rfl⟩

/-- `unlisted_parent/3` gives the root or the truncation. -/
theorem unlisted_cases (ln sn tn cn : String) (l : List Term) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ q, «unlisted_parent/3» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.atom cn) table = .ok q ∧
      (q = rootTerm ∨ «truncated/1» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) = .ok q) := by
  obtain ⟨t, ht, -⟩ := truncated_cases ln sn tn l
  by_cases hm : cn = "main"
  · subst hm
    obtain ⟨r, hr⟩ := nonlikely_ok ln sn tn l table shaped
    simp only [«unlisted_parent/3», hr, Lynx.Except.ok_bind, Lynx.Except.guard_eq, Lynx.Except.tryWith]
    generalize r.isMember _ = m
    split
    · exact ⟨t, ht, .inr ht⟩
    · exact ⟨rootTerm, rfl, .inl rfl⟩
  · exact ⟨t, by simp [«unlisted_parent/3», hm, ht], .inr ht⟩


/-- On a shaped table `listed_parent/3` does not raise. -/
theorem listed_ok (ln sn tn : String) (v table : Term) (pe : List (Term × Term))
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ x, «listed_parent/3» (.tuple #[.atom ln, .atom sn, .atom tn, v]) (.map pe) table = .ok x := by
  obtain ⟨r, hr⟩ := implied_ok ln sn tn v table shaped
  simp only [«listed_parent/3», Erlang.maps.«find/2»]
  cases Term.mapLookup pe (.tuple #[.atom ln, .atom sn, .atom tn, v]) with
  | some q => exact ⟨_, rfl⟩
  | none =>
    simp only [Lynx.Except.ok_bind, hr, Lynx.Except.guard_eq, Lynx.Except.tryWith]
    generalize r.isMember _ = m
    split
    · exact ⟨_, rfl⟩
    · cases Term.mapLookup pe (.tuple #[.atom ln, .atom "nil", .atom tn, v]) <;> exact ⟨_, rfl⟩

/-- On a shaped table `parent/4` gives a listed parent, the root, or a
locale in the same language with fewer subtags. -/
theorem parent_cases (ln sn tn cn : String) (l : List Term) (pe : List (Term × Term)) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ q, «parent/4» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.atom cn) (.map pe) table = .ok q ∧
      ((∃ k, Term.mapLookup pe k = some q) ∨ q = rootTerm ∨
        ∃ sn' tn' l', q = .tuple #[.atom ln, .atom sn', .atom tn', Term.list l'] ∧
          sz ln sn' tn' l' < sz ln sn tn l) := by
  obtain ⟨x, hx⟩ := listed_ok ln sn tn (Term.list l) table pe shaped
  rcases listed_cases _ _ _ _ _ _ _ hx with rfl | ⟨k, q, hq, rfl⟩
  · obtain ⟨q, hq, cls⟩ := unlisted_cases ln sn tn cn l table shaped
    refine ⟨q, by simp [«parent/4», hx, hq], ?_⟩
    rcases cls with rfl | ht
    · exact .inr (.inl rfl)
    · obtain ⟨t, ht', cls'⟩ := truncated_cases ln sn tn l
      rw [ht'] at ht
      cases ht
      rcases cls' with rfl | h
      · exact .inr (.inl rfl)
      · exact .inr (.inr h)
  · exact ⟨q, by simp [«parent/4», hx], .inl ⟨k, hq⟩⟩


/-- Every parent of a list `all_walks_end?/5` accepts reaches the root. -/
theorem all_walks_mem (c p t f : Term) : ∀ (entries : List (Term × Term)),
    «all_walks_end?/5» (Term.list (entries.map fun e => Term.tuple #[e.1, e.2])) c p t f = .ok Term.true →
    ∀ e ∈ entries, «reaches_root?/5» e.2 c p t f = .ok Term.true := by
  intro entries
  induction entries with
  | nil => simp
  | cons e rest ih =>
    intro h
    simp only [List.map_cons, Term.list, «all_walks_end?/5», Term.true, Lynx.Except.andAlso_eq_true] at h
    intro x hx
    rcases List.mem_cons.mp hx with rfl | hx
    · simpa [Term.true] using h.1
    · exact ih h.2 x hx

/-- Under I2 every listed parent reaches the root within the fuel. -/
theorem listed_reaches (c t : Term) (pe : List (Term × Term)) (f : Term) (k q : Term)
    (walks : «parent_walks_end?/4» (.map pe) c t f = .ok Term.true)
    (hq : Term.mapLookup pe k = some q) :
    «reaches_root?/5» q c (.map pe) t f = .ok Term.true := by
  simp only [«parent_walks_end?/4», Lynx.Except.guard_eq, Lynx.Except.tryWith] at walks
  generalize hg : Lynx.Except.andAlso _ _ = g at walks
  cases g with
  | error e => cases e <;> simp at walks
  | ok v =>
    simp only at walks
    split at walks
    · simp only [Erlang.maps.«to_list/1», Lynx.Except.ok_bind] at walks
      rw [← Term.mapLookup_mapEntries] at hq
      simp only [Term.mapLookup, Option.map_eq_some_iff] at hq
      obtain ⟨entry, hit, rfl⟩ := hq
      exact all_walks_mem _ _ _ _ _ walks entry (List.mem_of_find?_eq_some hit)
    · simp at walks


/-- P3: under I2 the walk from a locale with at most `k` subtags reaches
the root within `k + 1` steps more than the fuel. -/
theorem walk_ends (c : String) (pe : List (Term × Term)) (table : Term) (f : Nat)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (walks : «parent_walks_end?/4» (.map pe) (.atom c) table (.integer f) = .ok Term.true) :
    ∀ k : Nat, ∀ ln sn tn (l : List Term), sz ln sn tn l ≤ k →
      «reaches_root?/5» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) (.atom c) (.map pe) table
        (.integer ((k + 1 + f : Nat) : Int)) = .ok Term.true := by
  intro k
  induction k with
  | zero =>
    intro ln sn tn l hs
    by_cases hr : Term.tuple #[.atom ln, .atom sn, .atom tn, Term.list l] = rootTerm
    · rw [hr]; exact reaches_root_root _ _ _ _
    rw [show (((0 + 1 + f : Nat)) : Int) = ((f : Nat) : Int) + 1 by omega, reaches_root_step _ _ _ _ _ hr]
    obtain ⟨q, hq, cls⟩ := parent_cases ln sn tn c l pe table shaped
    simp only [hq, Lynx.Except.ok_bind]
    rcases cls with ⟨k', hk⟩ | rfl | ⟨sn', tn', l', rfl, hlt⟩
    · exact listed_reaches _ _ _ _ _ _ walks hk
    · exact reaches_root_root _ _ _ _
    · omega
  | succ j ih =>
    intro ln sn tn l hs
    by_cases hr : Term.tuple #[.atom ln, .atom sn, .atom tn, Term.list l] = rootTerm
    · rw [hr]; exact reaches_root_root _ _ _ _
    rw [show (((j + 1 + 1 + f : Nat)) : Int) = ((j + 1 + f : Nat) : Int) + 1 by omega,
      reaches_root_step _ _ _ _ _ hr]
    obtain ⟨q, hq, cls⟩ := parent_cases ln sn tn c l pe table shaped
    simp only [hq, Lynx.Except.ok_bind]
    rcases cls with ⟨k', hk⟩ | rfl | ⟨sn', tn', l', rfl, hlt⟩
    · exact reaches_root_mono _ _ _ f q (listed_reaches _ _ _ _ _ _ walks hk) _ (by omega)
    · exact reaches_root_root _ _ _ _
    · exact ih ln sn' tn' l' (by omega)

/-- `size/1` counts the subtags `sz` does. -/
theorem size_eq (ln sn tn : String) (l : List Term) :
    «size/1» (.tuple #[.atom ln, .atom sn, .atom tn, Term.list l]) = .ok (.integer (sz ln sn tn l)) := by
  have len : Erlang.erlang.«length/1» (Term.list l) = .ok (.integer l.length) := by
    simp
  by_cases h1 : ln = "und" <;> by_cases h2 : sn = "nil" <;> by_cases h3 : tn = "nil" <;>
    simp [«size/1», «present/1», sz, len, h1, h2, h3, Erlang.erlang.«/=/2»] <;> omega

end Elixir.Localize.Locale.ResolutionLawsTest
