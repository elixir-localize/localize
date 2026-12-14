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

/-- `to_atom/1` keeps an atom. -/
theorem to_atom_atom (n : String) : «to_atom/1» (.atom n) = .ok (.atom n) := by
  by_cases hn : n = "nil" <;> simp [«to_atom/1», hn]

/-- `to_atom/1` converts the text `binary_to_atom/1` converts. -/
theorem to_atom_binary (l a : Term) (h : Erlang.erlang.«binary_to_atom/1» l = .ok a) :
    «to_atom/1» l = .ok a := by
  cases l with
  | bitstring bytes lastBits valid =>
    by_cases z : lastBits = 0
    · subst z
      simpa [«to_atom/1»] using h
    · have : «to_atom/1» (.bitstring bytes lastBits valid) =
          .error (.error (.atom "function_clause")) := by
        simp only [«to_atom/1»]; split <;> simp_all
      have : Erlang.erlang.«binary_to_atom/1» (.bitstring bytes lastBits valid) =
          .error (.error (.atom "badarg")) := by
        simp only [Erlang.erlang.«binary_to_atom/1», Erlang.erlang.«binary_to_atom/2»]; split <;> simp_all
      simp_all
  | _ => simp_all [Erlang.erlang.«binary_to_atom/1», Erlang.erlang.«binary_to_atom/2»]

/-- A subtag that is neither `false` nor `nil` is kept; otherwise the
alternative is taken. -/
theorem guard_member (n : String) (x : Term) :
    ∃ y, Lynx.Except.guard (.ok ((Term.atom n).isMember [.atom "false", .atom "nil"]))
        (fun _ => .ok x) (fun _ => .ok (.atom n)) = .ok y ∧
      (y = x ∨ y = .atom n) ∧ (n ≠ "false" → n ≠ "nil" → y = .atom n) ∧
      (n = "false" ∨ n = "nil" → y = x) := by
  by_cases hf : n = "false"
  · subst hf; exact ⟨x, by simp [Term.isMember], .inl rfl, by simp, fun _ => rfl⟩
  · by_cases hn : n = "nil"
    · subst hn; exact ⟨x, by simp [Term.isMember], .inl rfl, by simp, fun _ => rfl⟩
    · exact ⟨.atom n, by simp [Term.isMember, hf, hn], .inr rfl, fun _ _ => rfl,
        fun h => (h.elim hf hn).elim⟩

/-- A language other than `und` is kept; `und` takes the table's language. -/
theorem language_kept (ln : String) (l a : Term) (ha : Erlang.erlang.«binary_to_atom/1» l = .ok a) :
    ∃ y, «likely_language/2» (.atom ln) l = .ok y ∧ (ln ≠ "und" → y = .atom ln) := by
  by_cases hu : ln = "und"
  · subst hu; exact ⟨a, by simp [«likely_language/2», to_atom_binary _ _ ha], by simp⟩
  · exact ⟨.atom ln, by simp [«likely_language/2», hu], fun _ => rfl⟩

/-- On a shaped table `likely_subtags_for/4` does not raise, and keeps every
given subtag. -/
theorem subtags_for_result (ln sn tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «likely_subtags_for/4» (.atom ln) (.atom sn) (.atom tn) table = .ok r ∧
      ((r = .atom "no_data" ∧ ln ≠ "und") ∨ (r = .atom "error" ∧ ln = "und") ∨
        ∃ l' s' t', r = .tuple #[.atom "ok", .tuple #[l', s', t']] ∧
          (ln ≠ "und" → l' = .atom ln) ∧
          (sn ≠ "false" → sn ≠ "nil" → s' = .atom sn) ∧
          (tn ≠ "false" → tn ≠ "nil" → t' = .atom tn)) := by
  obtain ⟨entries, rfl⟩ : ∃ entries, table = .map entries := by
    cases table <;> simp [«likely_shaped?/1», Term.true] at shaped; exact ⟨_, rfl⟩
  have atb : ∀ n, ∃ b, Erlang.erlang.«atom_to_binary/1» (.atom n) = .ok b := by
    intro n; exact ⟨_, rfl⟩
  have stx : ∀ n, ∃ b, «subtag_text/1» (.atom n) = .ok b := by
    intro n
    by_cases hn : n = "nil"
    · subst hn; exact ⟨_, rfl⟩
    · obtain ⟨b, hb⟩ := atb n; exact ⟨b, by simp [«subtag_text/1», hn, hb]⟩
  obtain ⟨b0, h0⟩ := atb ln
  obtain ⟨b1, h1⟩ := stx sn
  obtain ⟨b2, h2⟩ := stx tn
  obtain ⟨m, hm⟩ := first_match_ok entries
    [.tuple #[b0, b1, b2], .tuple #[b0, b1, .atom "nil"], .tuple #[b0, .atom "nil", b2],
      .tuple #[b0, .atom "nil", .atom "nil"]]
  have cls := first_match_found _ _ _ hm
  rw [«likely_subtags_for/4»]
  simp only [h0, h1, h2, «candidates/3», Lynx.Except.ok_bind, pure, Except.pure]
  rw [hm]
  simp only [Lynx.Except.ok_bind]
  rcases cls with rfl | ⟨k, v, found, rfl⟩
  · by_cases hu : ln = "und"
    · subst hu
      refine ⟨.atom "error", ?_, .inr (.inl ⟨rfl, rfl⟩)⟩
      simp [Erlang.erlang.«/=/2»]
    · refine ⟨.atom "no_data", ?_, .inl ⟨rfl, hu⟩⟩
      simp [Erlang.erlang.«/=/2», hu]
  · obtain ⟨e, rfl, l, sc, t, hl, hs, ht, ⟨a, ha⟩, ⟨scn, rfl⟩, ⟨tn', rfl⟩⟩ :=
      shaped_fields _ (found_shaped _ _ _ shaped found)
    simp only [getMapKeys_one e _ _ hl, getMapKeys_one e _ _ hs, getMapKeys_one e _ _ ht,
      Lynx.Except.ok_bind, to_atom_atom]
    obtain ⟨L, hL, kL⟩ := language_kept ln l a ha
    obtain ⟨S', hS, -, kS, -⟩ := guard_member sn (.atom scn)
    obtain ⟨T', hT, -, kT, -⟩ := guard_member tn (.atom tn')
    rw [hL]
    simp only [Lynx.Except.ok_bind]
    rw [hS]
    simp only [Lynx.Except.ok_bind]
    rw [hT]
    simp only [Lynx.Except.ok_bind]
    exact ⟨_, rfl, .inr (.inr ⟨L, S', T', rfl, kL, kS, kT⟩)⟩

/-- `strip_sentinel/2` keeps an atom other than `nil` and the sentinel. -/
theorem strip_kept (n z : String) :
    ∃ m, «strip_sentinel/2» (.atom n) (.atom z) = .ok (.atom m) ∧
      (n ≠ "nil" → n ≠ z → m = n) := by
  by_cases hn : n = "nil"
  · subst hn; exact ⟨"nil", by simp [«strip_sentinel/2»], by simp⟩
  · by_cases hz : n = z
    · subst hz; exact ⟨"nil", by simp [«strip_sentinel/2», hn, Erlang.erlang.«==/2»], by simp⟩
    · exact ⟨n, by simp [«strip_sentinel/2», hn, hz, Erlang.erlang.«==/2»], fun _ _ => rfl⟩

/-- The completeness test of `maximize/2` on atoms. -/
theorem complete_check (a b c : String) :
    Lynx.Except.andAlso
        (Lynx.Except.andAlso (Erlang.erlang.«/=/2» (.atom a) (.atom "und"))
          (Erlang.erlang.«/=/2» (.atom b) (.atom "nil")))
        (Erlang.erlang.«/=/2» (.atom c) (.atom "nil")) =
      .ok (.atom (if a ≠ "und" ∧ b ≠ "nil" ∧ c ≠ "nil" then "true" else "false")) := by
  by_cases ha : a = "und" <;> by_cases hb : b = "nil" <;> by_cases hc : c = "nil" <;>
    simp [Erlang.erlang.«/=/2», Lynx.Except.andAlso, ha, hb, hc]

/-- On a shaped table `maximize/2` does not raise, and keeps every subtag
that is given and is not `und`, `Zzzz` or `ZZ`. Of its two failures,
`:error` is for an absent language and `:no_data` for a given one. -/
theorem maximize_result (ln sn tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true) :
    ∃ r, «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn]) table = .ok r ∧
      ((r = .atom "no_data" ∧ ¬(ln = "false" ∨ ln = "nil" ∨ ln = "und")) ∨
        (r = .atom "error" ∧ (ln = "false" ∨ ln = "nil" ∨ ln = "und")) ∨
        ∃ l' s' t', r = .tuple #[.atom "ok", .tuple #[l', s', t']] ∧
          (ln ≠ "false" → ln ≠ "nil" → ln ≠ "und" → l' = .atom ln) ∧
          (sn ≠ "false" → sn ≠ "nil" → sn ≠ "Zzzz" → s' = .atom sn) ∧
          (tn ≠ "false" → tn ≠ "nil" → tn ≠ "ZZ" → t' = .atom tn)) := by
  obtain ⟨L, hL, aL, kL, mL⟩ := guard_member ln (.atom "und")
  obtain ⟨S0, hS0, kS0⟩ := strip_kept sn "Zzzz"
  obtain ⟨T0, hT0, kT0⟩ := strip_kept tn "ZZ"
  obtain ⟨L0, rfl⟩ : ∃ L0, L = .atom L0 := by rcases aL with rfl | rfl <;> exact ⟨_, rfl⟩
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
    refine ⟨_, rfl, .inr (.inr ⟨_, _, _, rfl, ?_, ?_, ?_⟩)⟩
    · intro h1 h2 _; exact kL h1 h2
    · intro _ h2 h3; rw [kS0 h2 h3]
    · intro _ h2 h3; rw [kT0 h2 h3]
  · simp only [hc, ite_false]
    obtain ⟨r, hr, cls⟩ := subtags_for_result L0 S0 T0 table shaped
    refine ⟨r, hr, ?_⟩
    rcases cls with ⟨rfl, hu⟩ | ⟨rfl, hu⟩ | ⟨l', s', t', rfl, kl, ks, kt⟩
    · refine .inl ⟨rfl, ?_⟩
      rintro (h | h | h)
      · have := mL (.inl h); simp at this; exact hu this
      · have := mL (.inr h); simp at this; exact hu this
      · rcases aL with e | e <;> simp at e <;> simp_all
    · refine .inr (.inl ⟨rfl, ?_⟩)
      by_cases h1 : ln = "false"
      · exact .inl h1
      · by_cases h2 : ln = "nil"
        · exact .inr (.inl h2)
        · have e : Term.atom L0 = .atom ln := kL h1 h2
          cases e
          exact .inr (.inr hu)
    · refine .inr (.inr ⟨l', s', t', rfl, ?_, ?_, ?_⟩)
      · intro h1 h2 h3
        have e : Term.atom L0 = .atom ln := kL h1 h2
        cases e
        exact kl h3
      · intro h1 h2 h3
        have e := kS0 h2 h3
        subst e
        exact ks h1 h2
      · intro h1 h2 h3
        have e := kT0 h2 h3
        subst e
        exact kt h1 h2

/-- `kept?/2`'s test of one field, for an absent test of the shape
`absent_language?/1` has. -/
theorem field_kept (absent : Term → Except Exception Term) (n : String) (x : Term)
    (sentinel : String)
    (absent_def : ∀ m, absent (.atom m) =
      .ok (.atom (if m = "nil" ∨ m = "false" ∨ m = sentinel then "true" else "false")))
    (k : n ≠ "false" → n ≠ "nil" → n ≠ sentinel → x = .atom n) :
    Lynx.Except.orElse (absent (.atom n)) (Erlang.erlang.«==/2» x (.atom n)) true =
      .ok (.atom "true") := by
  by_cases h : n = "nil" ∨ n = "false" ∨ n = sentinel
  · simp [absent_def, h]
  · simp only [not_or] at h
    rw [k h.2.1 h.1 h.2.2, absent_def]
    simp [h, Erlang.erlang.«==/2»]

/-- Triples whose first elements differ are different keys. -/
theorem tuple_first_ne (b0 x y kt ks kr : Term)
    (hne : Term.compareExact (Term.fuel kt b0) kt b0 ≠ .eq) :
    Term.compareExact (Term.fuel (.tuple #[b0, x, y]) (.tuple #[kt, ks, kr]))
      (.tuple #[b0, x, y]) (.tuple #[kt, ks, kr]) ≠ .eq := by
  rw [Term.compareExact_tuple]
  intro h
  simp only [List.compareLex_cons_cons, Array.toList] at h
  rw [Ordering.then_eq_eq, Ordering.then_eq_eq] at h
  exact hne (Term.compareExact_eq_symm h.2.1)

/-- Putting a key none of the candidates is leaves `first_match/2`'s answer
unchanged. -/
theorem first_match_put (key v : Term) (e : List (Term × Term)) : ∀ (keys : List Term),
    (∀ c ∈ keys, Term.compareExact (Term.fuel c key) c key ≠ .eq) →
    «first_match/2» (Term.list keys) (.map (Term.mapPut key v e)) =
      «first_match/2» (Term.list keys) (.map e) := by
  intro keys
  induction keys with
  | nil => intro _; simp [«first_match/2»]
  | cons c rest ih =>
    intro hc
    rw [Term.list_cons, «first_match/2».eq_def, «first_match/2».eq_def]
    simp only [Erlang.maps.«find/2», Term.mapLookup_mapPut, hc c List.mem_cons_self, ite_false]
    rw [ih (fun c' m => hc c' (List.mem_cons_of_mem _ m))]

/-- Putting a key for another language leaves `likely_subtags_for/4`'s
answer unchanged. -/
theorem subtags_for_put (ln sn tn : String) (b0 kt ks kr v : Term) (e : List (Term × Term))
    (hb : Erlang.erlang.«atom_to_binary/1» (.atom ln) = .ok b0)
    (hne : Term.compareExact (Term.fuel kt b0) kt b0 ≠ .eq) :
    «likely_subtags_for/4» (.atom ln) (.atom sn) (.atom tn)
        (.map (Term.mapPut (.tuple #[kt, ks, kr]) v e)) =
      «likely_subtags_for/4» (.atom ln) (.atom sn) (.atom tn) (.map e) := by
  have stx : ∀ n, ∃ b, «subtag_text/1» (.atom n) = .ok b := by
    intro n
    by_cases hn : n = "nil"
    · subst hn; exact ⟨_, rfl⟩
    · exact ⟨_, by simp [«subtag_text/1», hn]; rfl⟩
  obtain ⟨b1, h1⟩ := stx sn
  obtain ⟨b2, h2⟩ := stx tn
  rw [«likely_subtags_for/4», «likely_subtags_for/4»]
  simp only [hb, h1, h2, «candidates/3», Lynx.Except.ok_bind, pure, Except.pure]
  rw [first_match_put _ _ _ _ (by
    intro c hc
    simp only [Term.list, List.mem_cons, List.not_mem_nil, or_false] at hc
    rcases hc with rfl | rfl | rfl | rfl <;> exact tuple_first_ne _ _ _ _ _ _ hne)]

/-- Putting a key for another language leaves `maximize/2`'s answer
unchanged, for a given language. -/
theorem maximize_put (ln sn tn : String) (b0 kt ks kr v : Term) (e : List (Term × Term))
    (hf : ln ≠ "false") (hn : ln ≠ "nil")
    (hb : Erlang.erlang.«atom_to_binary/1» (.atom ln) = .ok b0)
    (hne : Term.compareExact (Term.fuel kt b0) kt b0 ≠ .eq) :
    «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn])
        (.map (Term.mapPut (.tuple #[kt, ks, kr]) v e)) =
      «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn]) (.map e) := by
  obtain ⟨L, hL, -, kL, -⟩ := guard_member ln (.atom "und")
  have e1 := kL hf hn
  subst e1
  obtain ⟨S0, hS0, -⟩ := strip_kept sn "Zzzz"
  obtain ⟨T0, hT0, -⟩ := strip_kept tn "ZZ"
  rw [«maximize/2», «maximize/2»]
  simp only [pure, Except.pure]
  rw [hL]
  simp only [Lynx.Except.ok_bind]
  rw [hS0]
  simp only [Lynx.Except.ok_bind]
  rw [hT0]
  simp only [Lynx.Except.ok_bind]
  rw [complete_check]
  simp only [Lynx.Except.ok_bind]
  rw [subtags_for_put ln S0 T0 b0 kt ks kr v e hb hne]

end Elixir.Localize.Locale.ResolutionLawsTest
