module

public import Maximize

@[expose] public section

/-!
Lemmas about `Localize.Locale.Resolution.minimize/3`, shared by the laws of
`Localize.Locale.ResolutionLawsTest` that minimize: the trial
`first_round_trip/3` returns maximizes back, and on a shaped table neither
it nor `minimize/3` raises.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest

/-- A locale `first_round_trip/3` answers is the maximized one, or one
that maximizes to it. -/
theorem first_round_trip_result (mx table : Term) : ∀ (trials : List Term) (m' : Term),
    «first_round_trip/3» (Term.list trials) mx table = .ok m' →
    m' = mx ∨ (do
      let x ← «maximize/2» m' table
      Erlang.erlang.«==/2» x (.tuple #[.atom "ok", mx])) = .ok Term.true := by
  intro trials
  induction trials with
  | nil => intro m' h; simp [«first_round_trip/3»] at h; exact .inl h.symm
  | cons t rest ih =>
    intro m' h
    rw [Term.list_cons, «first_round_trip/3».eq_def] at h
    simp only at h
    cases hm : «maximize/2» t table with
    | error e => simp [hm] at h
    | ok x =>
      simp only [hm, Lynx.Except.ok_bind] at h
      by_cases heq : Term.compare (Term.fuel x (.tuple #[.atom "ok", mx])) x (.tuple #[.atom "ok", mx]) = .eq
      · simp [Erlang.erlang.«==/2», heq, Term.true] at h
        subst h
        right
        simp [hm, Erlang.erlang.«==/2», heq]
      · simp [Erlang.erlang.«==/2», heq, Term.false] at h
        exact ih m' h

/-- `first_round_trip/3` does not raise when no trial's maximize does. -/
theorem first_round_trip_ok (mx table : Term) : ∀ (trials : List Term),
    (∀ t ∈ trials, ∃ x, «maximize/2» t table = .ok x) →
    ∃ m', «first_round_trip/3» (Term.list trials) mx table = .ok m' := by
  intro trials
  induction trials with
  | nil => intro _; exact ⟨mx, by simp [«first_round_trip/3»]⟩
  | cons t rest ih =>
    intro h
    obtain ⟨x, hx⟩ := h t (by simp)
    obtain ⟨m, hm⟩ := ih (fun t' mem => h t' (by simp [mem]))
    rw [Term.list_cons, «first_round_trip/3».eq_def]
    simp only [hx, Lynx.Except.ok_bind]
    by_cases heq : Term.compare (Term.fuel x (.tuple #[.atom "ok", mx])) x (.tuple #[.atom "ok", mx]) = .eq
    · simp [Erlang.erlang.«==/2», heq, Term.true]
    · simp [Erlang.erlang.«==/2», heq, Term.false, hm]

/-- On a shaped table `minimize/3` does not raise. -/
theorem minimize_ok (ln sn tn : String) (favor table : Term)
    (hf : favor = .atom "region")
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «minimize/3» (.tuple #[.atom ln, .atom sn, .atom tn]) favor table = .ok r := by
  subst hf
  obtain ⟨r, hr, -⟩ := maximize_result ln sn tn table shaped
  have atoms := maximize_atoms ln sn tn table shaped r hr
  simp only [«minimize/3», hr, Lynx.Except.ok_bind]
  split
  · rename_i l' s' t' e
    obtain ⟨⟨a, rfl⟩, ⟨b, rfl⟩, ⟨c, rfl⟩⟩ := atoms _ _ _ rfl
    simp only [«favored_trials/4», pure, Except.pure, Lynx.Except.ok_bind]
    have trials : ∀ t ∈ [Term.tuple #[.atom a, .atom "nil", .atom "nil"],
        Term.tuple #[.atom a, .atom "nil", .atom c], Term.tuple #[.atom a, .atom b, .atom "nil"]],
        ∃ x, «maximize/2» t table = .ok x := by
      intro t ht
      simp only [List.mem_cons, List.not_mem_nil, or_false] at ht
      rcases ht with rfl | rfl | rfl <;>
        exact (maximize_result _ _ _ table shaped).elim fun x h => ⟨x, h.1⟩
    obtain ⟨m, hm⟩ := first_round_trip_ok (.tuple #[.atom a, .atom b, .atom c]) table _ trials
    refine ⟨.tuple #[.atom "ok", m], ?_⟩
    have e : (Term.tuple #[Term.atom a, Term.atom "nil", Term.atom "nil"]).cons
        (Term.list [Term.tuple #[Term.atom a, Term.atom "nil", Term.atom c],
          Term.tuple #[Term.atom a, Term.atom b, Term.atom "nil"]]) =
        Term.list [Term.tuple #[Term.atom a, Term.atom "nil", Term.atom "nil"],
          Term.tuple #[Term.atom a, Term.atom "nil", Term.atom c],
          Term.tuple #[Term.atom a, Term.atom b, Term.atom "nil"]] := rfl
    rw [e]
    exact (by simp only [show (Term.tuple { toList := [Term.atom a, Term.atom b, Term.atom c] }) =
      Term.tuple #[Term.atom a, Term.atom b, Term.atom c] from rfl, hm, Lynx.Except.ok_bind])
  · exact ⟨_, rfl⟩

end Elixir.Localize.Locale.ResolutionLawsTest
