module

public import Maximize

@[expose] public section

/-!
Lemmas about `Localize.Locale.Resolution.maximize/2` over a likely subtags
table that meets `Localize.Locale.Resolution.Invariants.likely_complete?/1`,
for L5 in `Localize.Locale.ResolutionLawsTest`.
-/

open Lynx
open Elixir.Localize.Locale.Resolution.Invariants
open Elixir.Localize.Locale.Resolution

namespace Elixir.Localize.Locale.ResolutionLawsTest

/-- `binary_to_atom/1` answers an atom. -/
theorem binary_to_atom_atom (l a : Term) (h : Erlang.erlang.«binary_to_atom/1» l = .ok a) :
    ∃ n, a = .atom n := by
  simp only [Erlang.erlang.«binary_to_atom/1»] at h
  unfold Erlang.erlang.«binary_to_atom/2» at h
  split at h
  · rename_i e; simp at e
  · split at h
    · simp at h
    · generalize Lynx.Conversions.utf8AtomChars _ _ _ = c at h
      cases c <;> simp [Functor.map, Except.map] at h
      exact ⟨_, h.symm⟩
  · rename_i e; simp at e
  · simp at h

/-- Every value of a list `all_complete?/1` accepts is complete. -/
theorem all_complete_mem : ∀ (entries : List (Term × Term)),
    «all_complete?/1» (Term.list (entries.map fun e => Term.tuple #[e.1, e.2])) = .ok Term.true →
    ∀ e ∈ entries, «complete_value?/1» e.2 = .ok Term.true := by
  intro entries
  induction entries with
  | nil => simp
  | cons e rest ih =>
    intro h
    simp only [List.map_cons, Term.list, «all_complete?/1», Term.true, Lynx.Except.andAlso_eq_true] at h
    intro x hx
    rcases List.mem_cons.mp hx with rfl | hx
    · simpa [Term.true] using h.1
    · exact ih h.2 x hx

/-- A value `maps:find/2` finds in a complete table is complete. -/
theorem found_complete (table key value : Term)
    (complete : «likely_complete?/1» table = .ok Term.true)
    (found : Erlang.maps.«find/2» key table = .ok (.tuple #[.atom "ok", value])) :
    «complete_value?/1» value = .ok Term.true := by
  cases table <;> simp [«likely_complete?/1», Term.true] at complete
  rename_i entries
  have lookup : Term.mapLookup entries key = some value := by
    simp only [Erlang.maps.«find/2»] at found
    split at found <;> simp_all
  simp only [Erlang.maps.«to_list/1», Lynx.Except.ok_bind] at complete
  rw [← Term.mapLookup_mapEntries] at lookup
  simp only [Term.mapLookup, Option.map_eq_some_iff] at lookup
  obtain ⟨entry, hit, rfl⟩ := lookup
  exact all_complete_mem _ complete entry (List.mem_of_find?_eq_some hit)

/-- A complete value's script and territory are neither absent nor unknown. -/
theorem complete_fields (entries : List (Term × Term)) (sn tn : String)
    (complete : «complete_value?/1» (.map entries) = .ok Term.true)
    (hs : Term.mapLookup entries (.atom "script") = some (.atom sn))
    (ht : Term.mapLookup entries (.atom "territory") = some (.atom tn)) :
    sn ≠ "nil" ∧ sn ≠ "Zzzz" ∧ tn ≠ "nil" ∧ tn ≠ "ZZ" := by
  have keys : Term.getMapKeys [.atom "script", .atom "territory"] (.map entries) = [.atom sn, .atom tn] := by
    show ([Term.atom "script", .atom "territory"].mapM (Term.mapLookup entries)).getD [] = _
    simp [hs, ht, List.mapM_cons]
  simp only [«complete_value?/1», keys] at complete
  by_cases h1 : sn = "nil" <;> by_cases h2 : sn = "Zzzz" <;> by_cases h3 : tn = "nil" <;>
    by_cases h4 : tn = "ZZ" <;>
    simp_all [Term.isMember, Erlang.erlang.«=:=/2», Erlang.erlang.«=/=/2», Term.true]

/-- A field `guard_member` fills in is an atom that is neither `nil` nor the
sentinel, when the given one is not the sentinel and the table's is
neither. -/
theorem guard_complete (n z m : String) (hz : n ≠ z) (hm : m ≠ "nil") (hmz : m ≠ z) :
    ∃ k, Lynx.Except.guard (.ok ((Term.atom n).isMember [.atom "false", .atom "nil"]))
        (fun _ => (.ok (Term.atom m) : Except Exception Term)) (fun _ => .ok (Term.atom n)) =
        .ok (Term.atom k) ∧
      k ≠ "nil" ∧ k ≠ z := by
  obtain ⟨y, hy, either, kept, filled⟩ := guard_member n (.atom m)
  by_cases hf : n = "false" ∨ n = "nil"
  · rw [filled hf] at hy; exact ⟨m, hy, hm, hmz⟩
  · have hn : n ≠ "nil" := fun h => hf (.inr h)
    rw [kept (fun h => hf (.inl h)) hn] at hy; exact ⟨n, hy, hn, hz⟩

/-- A language given, and a script and territory that are neither absent
nor unknown, are a fixed point of `maximize/2`. -/
theorem complete_fixed (a b c : String) (table : Term)
    (ha : ¬(a = "false" ∨ a = "nil" ∨ a = "und")) (hb : b ≠ "nil") (hbz : b ≠ "Zzzz")
    (hc : c ≠ "nil") (hcz : c ≠ "ZZ") :
    «maximize/2» (.tuple #[.atom a, .atom b, .atom c]) table =
      .ok (.tuple #[.atom "ok", .tuple #[.atom a, .atom b, .atom c]]) := by
  obtain ⟨L, hL, -, kL, -⟩ := guard_member a (.atom "und")
  obtain ⟨S0, hS0, kS0⟩ := strip_kept b "Zzzz"
  obtain ⟨T0, hT0, kT0⟩ := strip_kept c "ZZ"
  have eL : L = .atom a := kL (fun h => ha (.inl h)) (fun h => ha (.inr (.inl h)))
  have eS : S0 = b := kS0 hb hbz
  have eT : T0 = c := kT0 hc hcz
  subst eL eS eT
  rw [«maximize/2»]
  simp only [pure, Except.pure]
  rw [hL]
  simp only [Lynx.Except.ok_bind]
  rw [hS0]
  simp only [Lynx.Except.ok_bind]
  rw [hT0]
  simp only [Lynx.Except.ok_bind]
  rw [complete_check]
  have hu : a ≠ "und" := fun h => ha (.inr (.inr h))
  simp [hu, hb, hc]

/-- On a shaped, complete table `likely_subtags_for/4` gives a script and
a territory that are neither absent nor unknown, and an atom language,
the given one unless it is `und`. -/
theorem subtags_for_complete (ln sn tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (complete : «likely_complete?/1» table = .ok Term.true)
    (hsz : sn ≠ "Zzzz") (htz : tn ≠ "ZZ") :
    ∃ r, «likely_subtags_for/4» (.atom ln) (.atom sn) (.atom tn) table = .ok r ∧
      (r = .atom "no_data" ∨ r = .atom "error" ∨
        ∃ a b c, r = .tuple #[.atom "ok", .tuple #[.atom a, .atom b, .atom c]] ∧
          (ln ≠ "und" → a = ln) ∧ b ≠ "nil" ∧ b ≠ "Zzzz" ∧ c ≠ "nil" ∧ c ≠ "ZZ") := by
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
      exact ⟨.atom "error", by simp [Erlang.erlang.«/=/2»], .inr (.inl rfl)⟩
    · exact ⟨.atom "no_data", by simp [Erlang.erlang.«/=/2», hu], .inl rfl⟩
  · have fc := found_complete _ _ _ complete found
    obtain ⟨e, rfl, l, sc, t, hl, hs, ht, ⟨a, ha⟩, ⟨scn, rfl⟩, ⟨tn', rfl⟩⟩ :=
      shaped_fields _ (found_shaped _ _ _ shaped found)
    obtain ⟨sn1, sn2, tn1, tn2⟩ := complete_fields e scn tn' fc hs ht
    simp only [getMapKeys_one e _ _ hl, getMapKeys_one e _ _ hs, getMapKeys_one e _ _ ht,
      Lynx.Except.ok_bind, to_atom_atom]
    obtain ⟨S', hS, kS1, kS2⟩ := guard_complete sn "Zzzz" scn hsz sn1 sn2
    obtain ⟨T', hT, kT1, kT2⟩ := guard_complete tn "ZZ" tn' htz tn1 tn2
    by_cases hu : ln = "und"
    · subst hu
      obtain ⟨an, rfl⟩ := binary_to_atom_atom _ _ ha
      have hL : «likely_language/2» (.atom "und") l = .ok (.atom an) := by
        simp [«likely_language/2», to_atom_binary _ _ ha]
      rw [hL]
      simp only [Lynx.Except.ok_bind]
      rw [hS]
      simp only [Lynx.Except.ok_bind]
      rw [hT]
      simp only [Lynx.Except.ok_bind]
      exact ⟨_, rfl, .inr (.inr ⟨an, S', T', rfl, by simp, kS1, kS2, kT1, kT2⟩)⟩
    · have hL : «likely_language/2» (.atom ln) l = .ok (.atom ln) := by
        simp [«likely_language/2», hu]
      rw [hL]
      simp only [Lynx.Except.ok_bind]
      rw [hS]
      simp only [Lynx.Except.ok_bind]
      rw [hT]
      simp only [Lynx.Except.ok_bind]
      exact ⟨_, rfl, .inr (.inr ⟨ln, S', T', rfl, fun _ => rfl, kS1, kS2, kT1, kT2⟩)⟩

/-- `strip_sentinel/2` never answers the sentinel. -/
theorem strip_ne (n z : String) (hz : z ≠ "nil") :
    ∃ m, «strip_sentinel/2» (.atom n) (.atom z) = .ok (.atom m) ∧ m ≠ z ∧
      (n ≠ "nil" → n ≠ z → m = n) := by
  by_cases hn : n = "nil"
  · subst hn; exact ⟨"nil", by simp [«strip_sentinel/2»], fun h => hz h.symm, by simp⟩
  · by_cases hnz : n = z
    · subst hnz
      exact ⟨"nil", by simp [«strip_sentinel/2», hn, Erlang.erlang.«==/2»], fun h => hz h.symm, by simp⟩
    · exact ⟨n, by simp [«strip_sentinel/2», hn, hnz, Erlang.erlang.«==/2»], hnz, fun _ _ => rfl⟩

/-- On a shaped, complete table every locale `maximize/2` gives has a
script and a territory that are neither absent nor unknown. -/
theorem maximize_complete (ln sn tn : String) (table : Term)
    (shaped : «likely_shaped?/1» table = .ok Term.true)
    (complete : «likely_complete?/1» table = .ok Term.true) :
    ∃ r, «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn]) table = .ok r ∧
      (r = .atom "no_data" ∨ r = .atom "error" ∨
        ∃ a b c, r = .tuple #[.atom "ok", .tuple #[.atom a, .atom b, .atom c]] ∧
          b ≠ "nil" ∧ b ≠ "Zzzz" ∧ c ≠ "nil" ∧ c ≠ "ZZ") := by
  obtain ⟨L, hL, aL, -, -⟩ := guard_member ln (.atom "und")
  obtain ⟨S0, hS0, nS0, -⟩ := strip_ne sn "Zzzz" (by decide)
  obtain ⟨T0, hT0, nT0, -⟩ := strip_ne tn "ZZ" (by decide)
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
    exact ⟨_, rfl, .inr (.inr ⟨_, _, _, rfl, hc.2.1, nS0, hc.2.2, nT0⟩)⟩
  · simp only [hc, ite_false]
    obtain ⟨r, hr, cls⟩ := subtags_for_complete L0 S0 T0 _ shaped complete nS0 nT0
    refine ⟨r, hr, ?_⟩
    rcases cls with h | h | ⟨a, b, c, rfl, -, kb⟩
    · exact .inl h
    · exact .inr (.inl h)
    · exact .inr (.inr ⟨a, b, c, rfl, kb⟩)

end Elixir.Localize.Locale.ResolutionLawsTest
