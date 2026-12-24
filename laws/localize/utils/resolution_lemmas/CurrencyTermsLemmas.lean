module

public import DecimalRoundLemmas
public import Lynx
import Lynx.Runner.Elab

@[expose] public section

/-!
Lemmas for `currency_terms_chosen/2`. `currency_of` turns the law's
`currency?/1` into one lookup for each field, which settles every pattern
either side matches the currency with; `checked_eval` evaluates
`checked_terms/3`; and `currency_terms_hold` is the law, by cases on the
choice.
-/

open Lynx

set_option linter.unusedSimpArgs false

namespace Elixir.Localize.Utils.DecimalLawsTest

/-- A number of digits the law's `places?/1` accepts is an integer in range. -/
theorem places_of (t : Term) (h : «places?/1» t = .ok Term.true) :
    ∃ d : Int, t = .integer d ∧ 0 ≤ d ∧ d ≤ 6143 := by
  cases t with
  | integer d =>
    refine ⟨d, rfl, ?_⟩
    simp [«places?/1», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
      Lynx.Except.andAlso, Term.true, Term.false, isLE_decide, isGE_decide] at h
    by_cases low : 0 ≤ d <;> by_cases high : d ≤ 6143 <;> simp [low, high] at h ⊢
  | _ => simp [«places?/1», Erlang.erlang.«is_integer/1», Lynx.Except.andAlso, Term.true, Term.false] at h

/-- Rounding units the law's `units?/1` accepts are `nil` or a non-negative integer. -/
theorem units_of (t : Term) (h : «units?/1» t = .ok Term.true) :
    t = .atom "nil" ∨ ∃ u : Int, t = .integer u ∧ 0 ≤ u := by
  cases t with
  | atom a =>
    by_cases hn : a = "nil"
    · exact .inl (by rw [hn])
    · simp [«units?/1», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
        Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false, hn] at h
  | integer u =>
    refine .inr ⟨u, rfl, ?_⟩
    simp [«units?/1», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2»,
      Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false, isGE_decide] at h
    by_cases low : 0 ≤ u <;> simp [low] at h ⊢
  | _ => simp [«units?/1», Erlang.erlang.«==/2», Erlang.erlang.«is_integer/1»,
      Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false] at h

theorem andAlso_true {a b : Except Exception Term} (h : Lynx.Except.andAlso a b true = .ok Term.true) :
    a = .ok Term.true ∧ b = .ok Term.true := by
  cases a with
  | error e => simp [Lynx.Except.andAlso] at h
  | ok v =>
    simp [Lynx.Except.andAlso] at h
    split at h <;> simp_all [Term.true, Term.false]

/-- A currency the law accepts is a map whose fields the code finds. -/
theorem currency_of (c : Term) (h : «currency?/1» c = .ok Term.true) :
    ∃ (entries : List (Term × Term)) (d k : Int) (r q i : Term), c = .map entries ∧
      Term.mapLookup entries (.atom "__struct__") = some (.atom "Elixir.Localize.Currency") ∧
      Term.mapLookup entries (.atom "digits") = some (.integer d) ∧ 0 ≤ d ∧ d ≤ 6143 ∧
      Term.mapLookup entries (.atom "rounding") = some r ∧
      (r = .atom "nil" ∨ ∃ u : Int, r = .integer u ∧ 0 ≤ u) ∧
      Term.mapLookup entries (.atom "cash_digits") = some (.integer k) ∧ 0 ≤ k ∧ k ≤ 6143 ∧
      Term.mapLookup entries (.atom "cash_rounding") = some q ∧
      (q = .atom "nil" ∨ ∃ u : Int, q = .integer u ∧ 0 ≤ u) ∧
      Term.mapLookup entries (.atom "iso_digits") = some i ∧
      (i = .atom "nil" ∨ ∃ n : Int, i = .integer n ∧ 0 ≤ n ∧ n ≤ 6143) := by
  unfold «currency?/1» at h
  dsimp only at h
  split at h
  · rename_i kd kr d i r hm
    obtain ⟨entries, rfl, -, found⟩ := Term.getMapKeys_eq_cons hm
    simp only [List.zip_cons_cons, List.zip_nil_right, List.mem_cons, List.not_mem_nil, or_false,
      forall_eq_or_imp, forall_eq] at found
    obtain ⟨f1, f2, f3, f4, f5, f6⟩ := found
    obtain ⟨h, hi⟩ := andAlso_true h
    obtain ⟨h, hkr⟩ := andAlso_true h
    obtain ⟨h, hkd⟩ := andAlso_true h
    obtain ⟨hd, hr⟩ := andAlso_true h
    obtain ⟨d, rfl, d0, d1⟩ := places_of _ hd
    obtain ⟨k, rfl, k0, k1⟩ := places_of _ hkd
    refine ⟨entries, d, k, _, _, _, rfl, f1, f4, d0, d1, f6, units_of _ hr, f2, k0, k1, f3,
      units_of _ hkr, f5, ?_⟩
    by_cases hn : i = .atom "nil"
    · exact .inl hn
    · right
      have : «places?/1» i = .ok Term.true := by
        have ne : Erlang.erlang.«==/2» i (.atom "nil") = .ok Term.false := by
          cases i <;> simp_all [Erlang.erlang.«==/2»]
        simpa [ne, Lynx.Except.orElse, Term.false, bind, Except.bind] using hi
      exact places_of _ this
  · simp [Term.true] at h

/-- `checked_terms/3` passes digits in range with their units, an increment of zero or `nil` being one. -/
theorem checked_eval (c r : Term) (d : Int) (d0 : 0 ≤ d) (d1 : d ≤ 6143)
    (hr : r = .atom "nil" ∨ ∃ u : Int, r = .integer u ∧ 0 ≤ u) :
    ∃ u, «increment_units/1» r = .ok u ∧
      Elixir.Localize.Currency.«checked_terms/3» c (.integer d) r =
        .ok (.tuple #[.atom "ok", .tuple #[.integer d, u]]) := by
  rcases hr with rfl | ⟨u, rfl, hu⟩
  · exact ⟨.integer 1, by simp [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure],
      by simp [Elixir.Localize.Currency.«checked_terms/3», Term.isMember, Lynx.Except.guard,
        Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
        isLE_decide, isGE_decide, d0, d1, Term.true, pure, Except.pure, bind, Except.bind]⟩
  · by_cases z : u = 0
    · subst z
      exact ⟨.integer 1, by simp [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure],
        by simp [Elixir.Localize.Currency.«checked_terms/3», Term.isMember, Lynx.Except.guard,
          Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
          isLE_decide, isGE_decide, d0, d1, Term.true, pure, Except.pure, bind, Except.bind]⟩
    · have pos : 0 < u := by omega
      exact ⟨.integer u, by simp [«increment_units/1», Term.isMember, Lynx.Except.guard, z, pure, Except.pure],
        by simp [Elixir.Localize.Currency.«checked_terms/3», Term.isMember, Lynx.Except.guard,
          Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2»,
          Erlang.erlang.«>/2», gt_decide, z, pos,
          isLE_decide, isGE_decide, d0, d1, Term.true, pure, Except.pure, bind, Except.bind]⟩

/-- A choice the law accepts: none, one of the three names, or a number of digits. -/
theorem choice_of (t : Term) (h : «currency_choice?/1» t = .ok Term.true) :
    t = .atom "nil" ∨ t = .atom "accounting" ∨ t = .atom "cash" ∨ t = .atom "iso" ∨
      ∃ d : Int, t = .integer d ∧ 0 ≤ d ∧ d ≤ 6143 := by
  cases t with
  | atom a =>
    simp [«currency_choice?/1», «places?/1», Term.isMember, Erlang.erlang.«is_integer/1»,
      Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false, bind, Except.bind] at h
    by_cases h1 : a = "nil" <;> by_cases h2 : a = "accounting" <;> by_cases h3 : a = "cash" <;>
      by_cases h4 : a = "iso" <;> simp_all
  | integer d =>
    have : «places?/1» (.integer d) = .ok Term.true := by
      simpa [«currency_choice?/1», Term.isMember, Lynx.Except.orElse, Term.false, bind, Except.bind] using h
    exact .inr (.inr (.inr (.inr (places_of _ this))))
  | _ => simp [«currency_choice?/1», «places?/1», Term.isMember, Erlang.erlang.«is_integer/1»,
      Lynx.Except.orElse, Lynx.Except.andAlso, Term.true, Term.false, bind, Except.bind] at h

/-- `:currency_digits` chooses the terms `chosen_terms/2` says, for every currency. -/
theorem currency_terms_hold (currency choice : Term) (hc : «currency?/1» currency = .ok Term.true)
    (ht : «currency_choice?/1» choice = .ok Term.true) :
    «currency_terms_chosen:ensures/2» currency choice = .ok Term.true := by
  obtain ⟨entries, d, k, r, q, i, rfl, fs, fd, d0, d1, fr, hr, fk, k0, k1, fq, hq, fi, hi⟩ := currency_of _ hc
  obtain ⟨u, hu, eu⟩ := checked_eval (.map entries) r d d0 d1 hr
  obtain ⟨v, hv, ev⟩ := checked_eval (.map entries) q k k0 k1 hq
  obtain ⟨w, hw, ew⟩ := checked_eval (.map entries) (.integer 0) d d0 d1 (.inr ⟨0, rfl, by omega⟩)
  have w1 : w = .integer 1 := by
    simpa [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure, eq_comm] using hw
  subst w1
  have iso : ∀ n : Int, 0 ≤ n → n ≤ 6143 → Elixir.Localize.Currency.«checked_terms/3» (.map entries)
      (.integer n) (.integer 0) = .ok (.tuple #[.atom "ok", .tuple #[.integer n, .integer 1]]) := by
    intro n n0 n1
    obtain ⟨w, hw, ew⟩ := checked_eval (.map entries) (.integer 0) n n0 n1 (.inr ⟨0, rfl, by omega⟩)
    have w1 : w = .integer 1 := by
      simpa [«increment_units/1», Term.isMember, Lynx.Except.guard, pure, Except.pure, eq_comm] using hw
    rw [ew, w1]
  rcases choice_of _ ht with rfl | rfl | rfl | rfl | ⟨n, rfl, n0, n1⟩
  case inr.inr.inr.inl =>
    rcases hi with rfl | ⟨n, rfl, n0, n1⟩
    · simp [«currency_terms_chosen:ensures/2», Elixir.Localize.Currency.«rounding_terms/2»,
        Elixir.Localize.Currency.«currency_digits_choice/1»,
        Elixir.Localize.Currency.«currency_struct/1», Elixir.Localize.Currency.«currency_terms/2»,
        «chosen_terms/2», Elixir.Keyword.«get/2», Elixir.Keyword.«get/3», Erlang.lists.«keyfind/3»,
        Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd, fr, fk, fq, fi, Term.list,
        Term.isMember, Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, iso d d0 d1,
        Erlang.erlang.«==/2», Erlang.erlang.«=:=/2», Erlang.erlang.«is_list/1», Erlang.erlang.«is_atom/1»,
        Erlang.erlang.«is_tuple/1», Erlang.erlang.«tuple_size/1», Erlang.erlang.«hd/1»,
        Erlang.erlang.«element/2», Term.true, Term.false, pure, Except.pure, bind, Except.bind]
    · simp [«currency_terms_chosen:ensures/2», Elixir.Localize.Currency.«rounding_terms/2»,
        Elixir.Localize.Currency.«currency_digits_choice/1»,
        Elixir.Localize.Currency.«currency_struct/1», Elixir.Localize.Currency.«currency_terms/2»,
        «chosen_terms/2», Elixir.Keyword.«get/2», Elixir.Keyword.«get/3», Erlang.lists.«keyfind/3»,
        Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd, fr, fk, fq, fi, Term.list,
        Term.isMember, Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, iso n n0 n1,
        Erlang.erlang.«==/2», Erlang.erlang.«=:=/2», Erlang.erlang.«is_list/1», Erlang.erlang.«is_atom/1»,
        Erlang.erlang.«is_tuple/1», Erlang.erlang.«tuple_size/1», Erlang.erlang.«hd/1»,
        Erlang.erlang.«element/2», Term.true, Term.false, pure, Except.pure, bind, Except.bind]
  all_goals
    simp [«currency_terms_chosen:ensures/2», Elixir.Localize.Currency.«rounding_terms/2»,
        Elixir.Localize.Currency.«currency_digits_choice/1»,
        Elixir.Localize.Currency.«currency_struct/1», Elixir.Localize.Currency.«currency_terms/2»,
        «chosen_terms/2», Elixir.Keyword.«get/2», Elixir.Keyword.«get/3», Erlang.lists.«keyfind/3»,
        Term.getMapKeys_map, List.mapM_cons, List.mapM_nil, fs, fd, fr, fk, fq, fi, Term.list,
        Term.isMember, Lynx.Except.guard, Lynx.Except.andAlso, Lynx.Except.orElse, hu, eu, hv, ev,
        Erlang.erlang.«==/2», Erlang.erlang.«=:=/2», Erlang.erlang.«is_list/1», Erlang.erlang.«is_atom/1»,
        Erlang.erlang.«is_tuple/1», Erlang.erlang.«tuple_size/1», Erlang.erlang.«hd/1»,
        Erlang.erlang.«is_integer/1», Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isLE_decide, isGE_decide,
        Erlang.erlang.«element/2», Term.true, Term.false, pure, Except.pure, bind, Except.bind, *]

end Elixir.Localize.Utils.DecimalLawsTest
