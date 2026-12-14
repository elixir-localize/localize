module

public import Maximize

@[expose] public section

/-!
Lemmas about `Localize.Locale.Resolution.maximize/2` over a likely subtags
table that meets `Localize.Locale.Resolution.Invariants.likely_complete?/1`,
for L5 in `Localize.Locale.ResolutionLawsTest`: a result with a given
language is complete, and with `und_closed?/1` a result in the language
`und` is found again by the key its script and the value's territory make.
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

/-- What `binary_to_atom/1` converts is a binary. -/
theorem binary_of_atom (l a : Term) (h : Erlang.erlang.«binary_to_atom/1» l = .ok a) :
    Erlang.erlang.«is_binary/1» l = .ok Term.true := by
  simp only [Erlang.erlang.«binary_to_atom/1»] at h
  unfold Erlang.erlang.«binary_to_atom/2» at h
  split at h
  · rename_i e; simp at e
  · rfl
  · rename_i e; simp at e
  · simp at h

/-- Keys that compare exactly equal look up the same binding. -/
theorem lookup_congr (entries : List (Term × Term)) (q q' : Term)
    (h : Term.compareExact (Term.fuel q q') q q' = .eq) :
    Term.mapLookup entries q = Term.mapLookup entries q' := by
  simp only [Term.mapLookup, Term.equalExact_eq_decide, Term.compareExact_congr_left h]

/-- Triples whose first two elements compare exactly equal, and whose
third is the same, compare exactly equal. -/
theorem tuple3_congr (x0 x1 a b y : Term)
    (h0 : Term.compareExact (Term.fuel x0 a) x0 a = .eq)
    (h1 : Term.compareExact (Term.fuel x1 b) x1 b = .eq) :
    Term.compareExact (Term.fuel (.tuple #[x0, x1, y]) (.tuple #[a, b, y]))
      (.tuple #[x0, x1, y]) (.tuple #[a, b, y]) = .eq := by
  rw [Term.compareExact_tuple]
  simp [List.compareLex_cons_cons, List.compareLex_nil_nil, h0, h1]

/-- A key exactly equal to a triple is a triple whose elements are
exactly equal to its elements. -/
theorem tuple3_eq (x0 x1 x2 k : Term)
    (h : Term.compareExact (Term.fuel (.tuple #[x0, x1, x2]) k) (.tuple #[x0, x1, x2]) k = .eq) :
    ∃ a b c, k = .tuple #[a, b, c] ∧
      Term.compareExact (Term.fuel x0 a) x0 a = .eq ∧
      Term.compareExact (Term.fuel x1 b) x1 b = .eq ∧
      Term.compareExact (Term.fuel x2 c) x2 c = .eq := by
  cases k
  case tuple arr =>
    obtain ⟨l⟩ := arr
    rw [Term.compareExact_tuple] at h
    match l, h with
    | [a, b, c], h =>
      simp [List.compareLex_cons_cons, List.compareLex_nil_nil, Ordering.then_eq_eq] at h
      exact ⟨a, b, c, rfl, h.1, h.2.1, h.2.2⟩
    | [], h => simp [List.compareLex_cons_nil] at h
    | [_], h => simp at h
    | [_, _], h => simp at h
    | _ :: _ :: _ :: _ :: _, h => simp at h
  all_goals rw [Term.compareExact_step] at h; simp [Term.Compare.compareStep] at h


/-- Every entry of a list `all_und_closed?/2` accepts passes
`und_closed_entry?/3`. -/
theorem all_und_closed_mem (table : Term) : ∀ (entries : List (Term × Term)),
    «all_und_closed?/2» (Term.list (entries.map fun e => Term.tuple #[e.1, e.2])) table = .ok Term.true →
    ∀ e ∈ entries, «und_closed_entry?/3» e.1 e.2 table = .ok Term.true := by
  intro entries
  induction entries with
  | nil => simp
  | cons e rest ih =>
    intro h
    simp only [List.map_cons, Term.list, «all_und_closed?/2», Term.true, Lynx.Except.andAlso_eq_true] at h
    intro x hx
    rcases List.mem_cons.mp hx with rfl | hx
    · simpa [Term.true] using h.1
    · exact ih h.2 x hx

/-- An entry `und_closed_entry?/3` accepts whose value's language is `und`
is keyed by a script, and when its key has no region the table has no key
with the value's territory in its place. -/
theorem und_entry_facts (a b c table : Term) (e : List (Term × Term)) (l t : Term)
    (hl : Term.mapLookup e (.atom "language") = some l)
    (ht : Term.mapLookup e (.atom "territory") = some t) (tn : String) (htn : t = .atom tn)
    (hu : Erlang.erlang.«binary_to_atom/1» l = .ok (.atom "und"))
    (closed : «und_closed_entry?/3» (.tuple #[a, b, c]) (.map e) table = .ok Term.true) :
    b ≠ .atom "nil" ∧ (c = .atom "nil" → ∃ entries, table = .map entries ∧
      Term.mapLookup entries (.tuple #[a, b, .bitstring tn.toUTF8 0 (Term.Bitstring.valid_aligned _)]) = none) := by
  have keys : Term.getMapKeys [.atom "language", .atom "territory"] (.map e) = [l, t] := by
    show ([Term.atom "language", .atom "territory"].mapM (Term.mapLookup e)).getD [] = [l, t]
    simp [hl, ht]
  subst htn
  have hb := binary_of_atom l _ hu
  simp only [«und_closed_entry?/3», keys] at closed
  simp only [Lynx.Except.guard, hb, Erlang.erlang.«is_atom/1», Lynx.Except.andAlso, hu, Lynx.Except.ok_bind] at closed
  by_cases hbn : b = .atom "nil"
  · subst hbn
    simp [Term.true, Erlang.erlang.«==/2»] at closed
  · refine ⟨hbn, ?_⟩
    rintro rfl
    simp [Term.true, Erlang.erlang.«==/2», hbn] at closed
    cases table
    case map entries =>
      refine ⟨entries, rfl, ?_⟩
      cases hk : Term.mapLookup entries (.tuple #[a, b, .bitstring tn.toUTF8 0 (Term.Bitstring.valid_aligned _)])
      · rfl
      · simp only [String.toUTF8] at hk
        simp [Erlang.erlang.«atom_to_binary/1», Erlang.erlang.«atom_to_binary/2», Erlang.erlang.«is_map_key/2», hk,
          Erlang.erlang.«not/1», Term.true, Term.false] at closed
    all_goals simp [Erlang.erlang.«atom_to_binary/1», Erlang.erlang.«atom_to_binary/2»,
      Erlang.erlang.«is_map_key/2»] at closed


/-- A lookup key that finds an `und` value in an `und`-closed table has a
script, and when it has no region the same key with the value's territory
finds nothing. -/
theorem found_und (entries ve : List (Term × Term)) (x0 x1 x2 l : Term) (tn : String)
    (closed : «und_closed?/1» (.map entries) = .ok Term.true)
    (hq : Term.mapLookup entries (.tuple #[x0, x1, x2]) = some (.map ve))
    (hl : Term.mapLookup ve (.atom "language") = some l)
    (ht : Term.mapLookup ve (.atom "territory") = some (.atom tn))
    (hu : Erlang.erlang.«binary_to_atom/1» l = .ok (.atom "und")) :
    x1 ≠ .atom "nil" ∧ (x2 = .atom "nil" →
      Term.mapLookup entries (.tuple #[x0, x1, .bitstring tn.toUTF8 0 (Term.Bitstring.valid_aligned _)]) = none) := by
  simp only [«und_closed?/1», Erlang.maps.«to_list/1», Lynx.Except.ok_bind] at closed
  rw [← Term.mapLookup_mapEntries] at hq
  simp only [Term.mapLookup, Option.map_eq_some_iff] at hq
  obtain ⟨entry, hit, hv⟩ := hq
  have pred := List.find?_some hit
  simp only [Term.equalExact_eq_decide, decide_eq_true_eq] at pred
  have check := all_und_closed_mem _ _ closed entry (List.mem_of_find?_eq_some hit)
  obtain ⟨a, b, c, hk, h0, h1, h2⟩ := tuple3_eq x0 x1 x2 entry.1 pred
  rw [hk, hv] at check
  obtain ⟨hb, hc⟩ := und_entry_facts a b c _ ve l _ hl ht tn rfl hu check
  refine ⟨?_, ?_⟩
  · rintro rfl
    exact hb ((Term.compareExact_eq_atom b "nil").mp (Term.compareExact_eq_symm h1))
  · rintro rfl
    obtain ⟨entries', he, hn⟩ := hc ((Term.compareExact_eq_atom c "nil").mp (Term.compareExact_eq_symm h2))
    cases he
    rw [lookup_congr _ _ _ (tuple3_congr x0 x1 a b _ h0 h1)]
    exact hn


/-- The text `subtag_text/1` gives for an atom. -/
def subtagText (n : String) : Term :=
  if n = "nil" then .atom "nil" else .bitstring n.toUTF8 0 (Term.Bitstring.valid_aligned _)

/-- The keys `likely_subtags_for/4` tries for `und` with a script and territory. -/
def undCandidates (sn tn : String) : List Term :=
  [.tuple #[.bitstring "und".toUTF8 0 (Term.Bitstring.valid_aligned _), subtagText sn, subtagText tn],
    .tuple #[.bitstring "und".toUTF8 0 (Term.Bitstring.valid_aligned _), subtagText sn, .atom "nil"],
    .tuple #[.bitstring "und".toUTF8 0 (Term.Bitstring.valid_aligned _), .atom "nil", subtagText tn],
    .tuple #[.bitstring "und".toUTF8 0 (Term.Bitstring.valid_aligned _), .atom "nil", .atom "nil"]]

/-- A subtag `||` fills in: the table's when it is `false` or `nil`. -/
def fill (n v : String) : Term :=
  if n = "false" ∨ n = "nil" then .atom v else .atom n

/-- `subtag_text/1` on an atom. -/
theorem subtag_text_eq (n : String) : «subtag_text/1» (.atom n) = .ok (subtagText n) := by
  by_cases hn : n = "nil"
  · subst hn; rfl
  · simp [«subtag_text/1», subtagText, hn, Erlang.erlang.«atom_to_binary/1», Erlang.erlang.«atom_to_binary/2»]

/-- The `||` of `likely_subtags_for/4` on an atom subtag. -/
theorem guard_fill (n v : String) :
    Lynx.Except.guard (.ok ((Term.atom n).isMember [.atom "false", .atom "nil"]))
        (fun _ => (.ok (Term.atom v) : Except Exception Term)) (fun _ => .ok (Term.atom n)) =
      .ok (fill n v) := by
  obtain ⟨y, hy, -, kept, filled⟩ := guard_member n (.atom v)
  rw [hy]
  by_cases hf : n = "false" ∨ n = "nil"
  · simp [fill, hf, filled hf]
  · simp only [fill, hf, ite_false]
    rw [kept (fun h => hf (.inl h)) (fun h => hf (.inr h))]

/-- `likely_subtags_for/4` on `und` when `first_match/2` finds a value. -/
theorem subtags_for_hit (sn tn : String) (entries ve : List (Term × Term)) (l A : Term) (sv tv : String)
    (hm : «first_match/2» (Term.list (undCandidates sn tn)) (.map entries) =
      .ok (.tuple #[.atom "ok", .map ve]))
    (hl : Term.mapLookup ve (.atom "language") = some l)
    (hs : Term.mapLookup ve (.atom "script") = some (.atom sv))
    (ht : Term.mapLookup ve (.atom "territory") = some (.atom tv))
    (ha : Erlang.erlang.«binary_to_atom/1» l = .ok A) :
    «likely_subtags_for/4» (.atom "und") (.atom sn) (.atom tn) (.map entries) =
      .ok (.tuple #[.atom "ok", .tuple #[A, fill sn sv, fill tn tv]]) := by
  rw [«likely_subtags_for/4»]
  simp only [subtag_text_eq, Erlang.erlang.«atom_to_binary/1», Erlang.erlang.«atom_to_binary/2»,
    «candidates/3», Lynx.Except.ok_bind, pure, Except.pure]
  simp only [undCandidates] at hm
  rw [hm]
  simp only [Lynx.Except.ok_bind, getMapKeys_one ve _ _ hl, getMapKeys_one ve _ _ hs,
    getMapKeys_one ve _ _ ht, to_atom_atom, «likely_language/2», to_atom_binary _ _ ha]
  simp only [Lynx.Except.ok_bind, guard_fill]
  done


/-- `first_match/2` answers the value its first key finds. -/
theorem first_match_hit (e : List (Term × Term)) (k v : Term) (rest : List Term)
    (h : Term.mapLookup e k = some v) :
    «first_match/2» (Term.list (k :: rest)) (.map e) = .ok (.tuple #[.atom "ok", v]) := by
  rw [Term.list_cons, «first_match/2».eq_def]
  simp [Erlang.maps.«find/2», h]

/-- `first_match/2` passes over a key that finds nothing. -/
theorem first_match_miss (e : List (Term × Term)) (k : Term) (rest : List Term)
    (h : Term.mapLookup e k = none) :
    «first_match/2» (Term.list (k :: rest)) (.map e) = «first_match/2» (Term.list rest) (.map e) := by
  rw [Term.list_cons, «first_match/2».eq_def]
  simp [Erlang.maps.«find/2», h]

/-- A value `first_match/2` answers is found by one of its keys. -/
theorem first_match_mem (e : List (Term × Term)) : ∀ (keys : List Term) (v : Term),
    «first_match/2» (Term.list keys) (.map e) = .ok (.tuple #[.atom "ok", v]) →
    ∃ k ∈ keys, Term.mapLookup e k = some v := by
  intro keys
  induction keys with
  | nil => intro v h; simp [«first_match/2»] at h
  | cons k rest ih =>
    intro v h
    cases hk : Term.mapLookup e k with
    | some w =>
      rw [first_match_hit e k w rest hk] at h
      simp at h
      exact ⟨k, by simp, by rw [hk, h]⟩
    | none =>
      rw [first_match_miss e k rest hk] at h
      obtain ⟨k', mem, hl⟩ := ih v h
      exact ⟨k', by simp [mem], hl⟩

/-- `likely_subtags_for/4` on `und` when `first_match/2` finds nothing. -/
theorem subtags_for_error (sn tn : String) (entries : List (Term × Term))
    (hm : «first_match/2» (Term.list (undCandidates sn tn)) (.map entries) = .ok (.atom "error")) :
    «likely_subtags_for/4» (.atom "und") (.atom sn) (.atom tn) (.map entries) = .ok (.atom "error") := by
  rw [«likely_subtags_for/4»]
  simp only [subtag_text_eq, Erlang.erlang.«atom_to_binary/1», Erlang.erlang.«atom_to_binary/2»,
    «candidates/3», Lynx.Except.ok_bind, pure, Except.pure]
  simp only [undCandidates] at hm
  rw [hm]
  simp [Erlang.erlang.«/=/2»]


/-- On a shaped, complete, `und`-closed table, a locale
`likely_subtags_for/4` gives for `und` with the language `und` has a
script and territory that are neither absent nor unknown, and
`likely_subtags_for/4` on them gives it again. -/
theorem und_core (entries : List (Term × Term)) (S0 T0 : String) (s' t' : Term)
    (shaped : «likely_shaped?/1» (.map entries) = .ok Term.true)
    (complete : «likely_complete?/1» (.map entries) = .ok Term.true)
    (closed : «und_closed?/1» (.map entries) = .ok Term.true)
    (hsf : S0 ≠ "false") (hsz : S0 ≠ "Zzzz") (htf : T0 ≠ "false") (htz : T0 ≠ "ZZ")
    (h : «likely_subtags_for/4» (.atom "und") (.atom S0) (.atom T0) (.map entries) =
      .ok (.tuple #[.atom "ok", .tuple #[.atom "und", s', t']])) :
    ∃ sn tn, s' = .atom sn ∧ t' = .atom tn ∧ sn ≠ "nil" ∧ sn ≠ "Zzzz" ∧ tn ≠ "nil" ∧ tn ≠ "ZZ" ∧
      «likely_subtags_for/4» (.atom "und") (.atom sn) (.atom tn) (.map entries) =
        .ok (.tuple #[.atom "ok", .tuple #[.atom "und", s', t']]) := by
  obtain ⟨r, hr⟩ := first_match_ok entries (undCandidates S0 T0)
  rcases first_match_found _ _ _ hr with rfl | ⟨k, v, found, rfl⟩
  · rw [subtags_for_error _ _ _ hr] at h; simp at h
  obtain ⟨ve, rfl, l, sc, t, hl, hs, ht, ⟨a, ha⟩, ⟨sv, rfl⟩, ⟨tv, rfl⟩⟩ :=
    shaped_fields _ (found_shaped _ _ _ shaped found)
  obtain ⟨svn, svz, tvn, tvz⟩ := complete_fields ve sv tv (found_complete _ _ _ complete found) hs ht
  have h0 := h
  rw [subtags_for_hit S0 T0 entries ve l a sv tv hr hl hs ht ha] at h
  simp only [Except.ok.injEq, Term.tuple.injEq] at h
  obtain ⟨ka, ks, kt⟩ : a = .atom "und" ∧ fill S0 sv = s' ∧ fill T0 tv = t' := by
    simpa using h
  subst ka ks kt
  obtain ⟨k, mem, hk⟩ := first_match_mem entries _ _ hr
  have u := fun x1 x2 (hq : Term.mapLookup entries
      (.tuple #[.bitstring "und".toUTF8 0 (Term.Bitstring.valid_aligned _), x1, x2]) = some (.map ve)) =>
    found_und entries ve _ x1 x2 l tv closed hq hl ht ha
  by_cases hS : S0 = "nil"
  · exfalso
    simp only [undCandidates, subtagText, hS, ↓reduceIte, List.mem_cons, List.not_mem_nil,
      or_false] at mem
    rcases mem with rfl | rfl | rfl | rfl <;> exact (u _ _ hk).1 rfl
  have fS : fill S0 sv = .atom S0 := by simp [fill, hS, hsf]
  by_cases hT : T0 = "nil"
  · subst hT
    have fT : fill "nil" tv = .atom tv := by simp [fill]
    rw [fS, fT]
    refine ⟨S0, tv, rfl, rfl, hS, hsz, tvn, tvz, ?_⟩
    simp only [undCandidates, subtagText, hS, ↓reduceIte, List.mem_cons, List.not_mem_nil,
      or_false] at mem
    have hkS : Term.mapLookup entries (.tuple #[.bitstring "und".toUTF8 0 (Term.Bitstring.valid_aligned _),
        .bitstring S0.toUTF8 0 (Term.Bitstring.valid_aligned _), .atom "nil"]) = some (.map ve) := by
      rcases mem with rfl | rfl | rfl | rfl
      · exact hk
      · exact hk
      · exact ((u _ _ hk).1 rfl).elim
      · exact ((u _ _ hk).1 rfl).elim
    have miss := (u _ _ hkS).2 rfl
    have hm : «first_match/2» (Term.list (undCandidates S0 tv)) (.map entries) =
        .ok (.tuple #[.atom "ok", .map ve]) := by
      simp only [undCandidates, subtagText, hS, tvn, ↓reduceIte]
      rw [first_match_miss _ _ _ miss, first_match_hit _ _ _ _ hkS]
    rw [subtags_for_hit S0 tv entries ve l _ sv tv hm hl hs ht ha]
    simp [fill, hS, hsf]
  · have fT : fill T0 tv = .atom T0 := by simp [fill, hT, htf]
    rw [fS, fT] at h0 ⊢
    exact ⟨S0, T0, rfl, rfl, hS, hsz, hT, htz, h0⟩


/-- `strip_sentinel/2` answers `nil` or the subtag, never the sentinel. -/
theorem strip_cases (n z : String) (hz : z ≠ "nil") :
    ∃ m, «strip_sentinel/2» (.atom n) (.atom z) = .ok (.atom m) ∧ m ≠ z ∧ (m = "nil" ∨ m = n) := by
  by_cases hn : n = "nil"
  · subst hn; exact ⟨"nil", by simp [«strip_sentinel/2»], fun h => hz h.symm, .inl rfl⟩
  · by_cases hnz : n = z
    · subst hnz
      exact ⟨"nil", by simp [«strip_sentinel/2», hn, Erlang.erlang.«==/2»], fun h => hz h.symm, .inl rfl⟩
    · exact ⟨n, by simp [«strip_sentinel/2», hn, hnz, Erlang.erlang.«==/2»], hnz, .inr rfl⟩

/-- `maximize/2` on `und` with a script and territory that are neither
absent nor unknown is `likely_subtags_for/4` on them. -/
theorem maximize_und (sn tn : String) (table : Term) (hsn : sn ≠ "nil") (hsz : sn ≠ "Zzzz")
    (htn : tn ≠ "nil") (htz : tn ≠ "ZZ") :
    «maximize/2» (.tuple #[.atom "und", .atom sn, .atom tn]) table =
      «likely_subtags_for/4» (.atom "und") (.atom sn) (.atom tn) table := by
  obtain ⟨L, hL, -, kL, -⟩ := guard_member "und" (.atom "und")
  obtain ⟨S0, hS0, kS0⟩ := strip_kept sn "Zzzz"
  obtain ⟨T0, hT0, kT0⟩ := strip_kept tn "ZZ"
  have eL : L = .atom "und" := kL (by decide) (by decide)
  have eS : S0 = sn := kS0 hsn hsz
  have eT : T0 = tn := kT0 htn htz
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
  simp

/-- On a shaped, complete table whose `und` values are closed, a locale
`maximize/2` gives with the language `und` is a fixed point of it. -/
theorem maximize_und_fixed (ln sn tn : String) (entries : List (Term × Term)) (s' t' : Term)
    (shaped : «likely_shaped?/1» (.map entries) = .ok Term.true)
    (complete : «likely_complete?/1» (.map entries) = .ok Term.true)
    (closed : «und_closed?/1» (.map entries) = .ok Term.true)
    (hsf : sn ≠ "false") (htf : tn ≠ "false")
    (h : «maximize/2» (.tuple #[.atom ln, .atom sn, .atom tn]) (.map entries) =
      .ok (.tuple #[.atom "ok", .tuple #[.atom "und", s', t']])) :
    «maximize/2» (.tuple #[.atom "und", s', t']) (.map entries) =
      .ok (.tuple #[.atom "ok", .tuple #[.atom "und", s', t']]) := by
  have ha : ln = "false" ∨ ln = "nil" ∨ ln = "und" := by
    obtain ⟨r, hr, cls⟩ := maximize_result ln sn tn _ shaped
    rw [h] at hr
    cases hr
    rcases cls with ⟨e, -⟩ | ⟨e, -⟩ | ⟨l', s'', t'', e, kl, -, -⟩
    · simp at e
    · simp at e
    · have el : l' = .atom "und" := by
        simp at e
        first | exact e.1.symm | exact e.1
      by_cases h1 : ln = "false"
      · exact .inl h1
      by_cases h2 : ln = "nil"
      · exact .inr (.inl h2)
      by_cases h3 : ln = "und"
      · exact .inr (.inr h3)
      have := kl h1 h2 h3
      rw [el] at this
      simp at this
      exact absurd this.symm h3
  obtain ⟨L, hL, aL, -, mL⟩ := guard_member ln (.atom "und")
  have eL : L = .atom "und" := by
    rcases ha with h1 | h1 | h1
    · exact mL (.inl h1)
    · exact mL (.inr h1)
    · subst h1; rcases aL with e | e <;> exact e
  subst eL
  obtain ⟨S0, hS0, hsz, hS⟩ := strip_cases sn "Zzzz" (by decide)
  obtain ⟨T0, hT0, htz, hT⟩ := strip_cases tn "ZZ" (by decide)
  have sf : S0 ≠ "false" := by rcases hS with e | e <;> rw [e] <;> first | decide | exact hsf
  have tf : T0 ≠ "false" := by rcases hT with e | e <;> rw [e] <;> first | decide | exact htf
  rw [«maximize/2»] at h
  simp only [pure, Except.pure] at h
  rw [hL] at h
  simp only [Lynx.Except.ok_bind] at h
  rw [hS0] at h
  simp only [Lynx.Except.ok_bind] at h
  rw [hT0] at h
  simp only [Lynx.Except.ok_bind] at h
  rw [complete_check] at h
  simp only [ne_eq, not_true_eq_false, false_and, ↓reduceIte] at h
  obtain ⟨sn', tn', rfl, rfl, h1, h2, h3, h4, h'⟩ :=
    und_core entries S0 T0 s' t' shaped complete closed sf hsz tf htz h
  rw [maximize_und sn' tn' _ h1 h2 h3 h4]
  exact h'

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

end Elixir.Localize.Locale.ResolutionLawsTest
