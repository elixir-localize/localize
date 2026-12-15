defmodule Localize.Locale.ResolutionLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Locale.Resolution
  alias Localize.Locale.Resolution.Invariants

  # The laws of plans/formal-verification.md that hold for every table,
  # with no invariant: L1 to L4 over `Resolution.maximize/2`, and P1 and
  # P2 over `Resolution.parent/4`.

  laws "likely subtags" do
    law complete_input_kept(language, script, territory, likely_subtags),
      requires: complete?(language, script, territory) and is_map(likely_subtags),
      ensures:
        Resolution.maximize({language, script, territory}, likely_subtags) ===
          {:ok, {language, script, territory}},
      proof: ~LEAN"""
      simp only [«complete_input_kept:requires/4», «complete?/3», «known_language?/1»,
        «known_script?/1», «known_territory?/1»] at requires
      cases language <;> simp [Lynx.Except.andAlso, Erlang.erlang.«/=/2»] at requires
      rename_i l
      by_cases ln : l = "nil" <;> by_cases lf : l = "false" <;> by_cases lu : l = "und" <;>
        simp [ln, lf, lu] at requires
      cases script <;> simp at requires
      rename_i sc
      by_cases sn : sc = "nil" <;> by_cases sz : sc = "Zzzz" <;> simp [sn, sz] at requires
      cases territory <;> simp at requires
      rename_i r
      by_cases rn : r = "nil" <;> by_cases rz : r = "ZZ" <;> simp [rn, rz] at requires
      simp [«complete_input_kept:ensures/4», Elixir.Localize.Locale.Resolution.«maximize/2»,
        Elixir.Localize.Locale.Resolution.«strip_sentinel/2», Lynx.Except.andAlso,
        Erlang.erlang.«/=/2», Erlang.erlang.«==/2», Erlang.erlang.«=:=/2», ln, lf, lu, sn, sz, rn, rz]
      """
  end

  laws "likely subtags lookup" do
    postlude ["resolution_lemmas/shape", "resolution_lemmas/maximize"]

    law given_subtags_kept(language, script, territory, likely_subtags),
      requires:
        triple?(language, script, territory) and Invariants.likely_shaped?(likely_subtags),
      ensures:
        kept?(
          {language, script, territory},
          Resolution.maximize({language, script, territory}, likely_subtags)
        ),
      proof: ~LEAN"""
      simp only [«given_subtags_kept:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨tr, shaped⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      obtain ⟨r, hr, cls⟩ := maximize_result ln sn tn likely_subtags (by simpa [Lynx.Term.true] using shaped)
      simp only [«given_subtags_kept:ensures/4», hr, Lynx.Except.ok_bind]
      rcases cls with ⟨rfl, -⟩ | ⟨rfl, -⟩ | ⟨l', s', t', rfl, kl, ks, kt⟩
      · simp [«kept?/2», Lynx.Term.true]
      · simp [«kept?/2», Lynx.Term.true]
      · have al : ∀ m, «absent_language?/1» (.atom m) =
            .ok (.atom (if m = "nil" ∨ m = "false" ∨ m = "und" then "true" else "false")) := by
          intro m
          by_cases h1 : m = "nil" <;> by_cases h2 : m = "false" <;> by_cases h3 : m = "und" <;>
            simp_all [«absent_language?/1», Erlang.erlang.«==/2», Lynx.Except.orElse]
        have as : ∀ m, «absent_script?/1» (.atom m) =
            .ok (.atom (if m = "nil" ∨ m = "false" ∨ m = "Zzzz" then "true" else "false")) := by
          intro m
          by_cases h1 : m = "nil" <;> by_cases h2 : m = "false" <;> by_cases h3 : m = "Zzzz" <;>
            simp_all [«absent_script?/1», Erlang.erlang.«==/2», Lynx.Except.orElse]
        have at' : ∀ m, «absent_territory?/1» (.atom m) =
            .ok (.atom (if m = "nil" ∨ m = "false" ∨ m = "ZZ" then "true" else "false")) := by
          intro m
          by_cases h1 : m = "nil" <;> by_cases h2 : m = "false" <;> by_cases h3 : m = "ZZ" <;>
            simp_all [«absent_territory?/1», Erlang.erlang.«==/2», Lynx.Except.orElse]
        simp only [«kept?/2», «language_kept?/2», «script_kept?/2», «territory_kept?/2»]
        rw [field_kept _ ln l' "und" al kl, field_kept _ sn s' "Zzzz" as ks,
          field_kept _ tn t' "ZZ" at' kt]
        simp [Lynx.Term.true]
      """
  end

  laws "likely subtags failures" do
    postlude ["resolution_lemmas/shape", "resolution_lemmas/maximize"]

    law failure_follows_language(language, script, territory, likely_subtags),
      requires:
        triple?(language, script, territory) and Invariants.likely_shaped?(likely_subtags),
      ensures:
        failure_shape?(
          language,
          Resolution.maximize({language, script, territory}, likely_subtags)
        ),
      proof: ~LEAN"""
      simp only [«failure_follows_language:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨tr, shaped⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      obtain ⟨r, hr, cls⟩ :=
        maximize_result ln sn tn likely_subtags (by simpa [Lynx.Term.true] using shaped)
      simp only [«failure_follows_language:ensures/4», hr, Lynx.Except.ok_bind]
      have al : «absent_language?/1» (.atom ln) =
          .ok (.atom (if ln = "false" ∨ ln = "nil" ∨ ln = "und" then "true" else "false")) := by
        by_cases h1 : ln = "nil" <;> by_cases h2 : ln = "false" <;> by_cases h3 : ln = "und" <;>
          simp_all [«absent_language?/1», Erlang.erlang.«==/2», Lynx.Except.orElse]
      rcases cls with ⟨rfl, ha⟩ | ⟨rfl, ha⟩ | ⟨l', s', t', rfl, -⟩
      · simp only [«failure_shape?/2», al, ha, ite_false, Lynx.Except.ok_bind]
        simp [Erlang.erlang.«not/1», Lynx.Term.true]
      · simp only [«failure_shape?/2», al, ha, ite_true, Lynx.Term.true]
      · simp [«failure_shape?/2», Lynx.Term.true]
      """
  end

  laws "likely subtags lookup keys" do
    postlude [
      "resolution_lemmas/shape",
      "resolution_lemmas/maximize",
      "resolution_lemmas/candidates"
    ]

    law failure_only_without_key(language, script, territory, likely_subtags),
      requires:
        triple?(language, script, territory) and Invariants.likely_shaped?(likely_subtags),
      ensures:
        failure_without_key?(
          Resolution.maximize({language, script, territory}, likely_subtags),
          lookup_keys(language, script, territory),
          likely_subtags
        ),
      proof: ~LEAN"""
      simp only [«failure_only_without_key:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨tr, shaped⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      obtain ⟨r, keys, hr, hk, hf⟩ :=
        failure_only_without_key_result ln sn tn likely_subtags (by simpa [Lynx.Term.true] using shaped)
      simp only [«failure_only_without_key:ensures/4», hr, hk, Lynx.Except.ok_bind]
      simpa [Lynx.Term.true] using hf
      """
  end

  laws "likely subtags language-only lookup" do
    postlude ["resolution_lemmas/shape", "resolution_lemmas/maximize"]

    law other_language_entry_ignored(language, script, territory, likely_subtags, key, value),
      requires:
        triple?(language, script, territory) and not absent_language?(language) and
          other_language_key?(key, language) and Invariants.likely_shaped?(likely_subtags) and
          Invariants.likely_shaped?(Map.put(likely_subtags, key, value)),
      ensures:
        Resolution.maximize({language, script, territory}, likely_subtags) ===
          Resolution.maximize({language, script, territory}, Map.put(likely_subtags, key, value)),
      proof: ~LEAN"""
      simp only [«other_language_entry_ignored:requires/6», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨tr, present⟩, other⟩, shaped⟩, shaped_put⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      obtain ⟨entries, rfl⟩ : ∃ entries, likely_subtags = .map entries := by
        cases likely_subtags <;> simp [Elixir.Localize.Locale.Resolution.Invariants.«likely_shaped?/1»] at shaped; exact ⟨_, rfl⟩
      have hf : ln ≠ "false" := by
        intro h; subst h
        simp [«absent_language?/1», Lynx.Term.isMember, Erlang.erlang.«not/1», Lynx.Except.orElse] at present
      have hn : ln ≠ "nil" := by
        intro h; subst h
        simp [«absent_language?/1», Lynx.Term.isMember, Erlang.erlang.«not/1», Lynx.Except.orElse] at present
      obtain ⟨b0, hb⟩ : ∃ b, Erlang.erlang.«atom_to_binary/1» (.atom ln) = .ok b := ⟨_, rfl⟩
      obtain ⟨kt, ks, kr, rfl, hne⟩ : ∃ kt ks kr, key = .tuple #[kt, ks, kr] ∧
          Lynx.Term.compareExact (Lynx.Term.fuel kt b0) kt b0 ≠ .eq := by
        simp only [«other_language_key?/2»] at other
        split at other
        · rename_i kt ks kr
          refine ⟨kt, ks, kr, rfl, ?_⟩
          simp only [Lynx.Except.andAlso_eq_true, hb, Lynx.Except.ok_bind, Erlang.erlang.«=/=/2»] at other
          intro h
          simp [Lynx.Term.equalExact_eq_decide, h, Lynx.Term.false] at other
        · simp at other
      obtain ⟨r, hr, -⟩ := maximize_result ln sn tn (.map entries) (by simpa [Lynx.Term.true] using shaped)
      simp only [«other_language_entry_ignored:ensures/6», Erlang.maps.«put/3», hr, Lynx.Except.ok_bind,
        maximize_put ln sn tn b0 kt ks kr value entries hf hn hb hne, Erlang.erlang.«=:=/2»]
      simp
      """
  end

  # L2: a likely subtags key for a language other than the given one. A
  # table filtered to the keys of one language is the table with every
  # such key removed, so L2 over `Map.put/3` gives the filtered form by
  # induction over the keys removed.
  def other_language_key?({language_text, _script, _territory}, language) do
    is_atom(language) and language_text !== Atom.to_string(language)
  end

  def other_language_key?(_key, _language) do
    false
  end

  laws "likely subtags closure" do
    postlude [
      "resolution_lemmas/shape",
      "resolution_lemmas/maximize",
      "resolution_lemmas/minimize",
      "resolution_lemmas/closure"
    ]

    # L5 for a result whose language is given: on a table whose values all
    # give a script and a territory, the result is complete, so maximizing
    # it again changes nothing.
    law maximized_language_fixed(language, script, territory, likely_subtags),
      requires:
        triple?(language, script, territory) and Invariants.likely_shaped?(likely_subtags) and
          Invariants.likely_complete?(likely_subtags),
      ensures:
        fixed_unless_und?(
          Resolution.maximize({language, script, territory}, likely_subtags),
          likely_subtags
        ),
      proof: ~LEAN"""
      simp only [«maximized_language_fixed:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨tr, shaped⟩, complete⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      obtain ⟨r, hr, cls⟩ := (maximize_complete ln sn tn likely_subtags
        (by simpa [Lynx.Term.true] using shaped) (by simpa [Lynx.Term.true] using complete))
      simp only [«maximized_language_fixed:ensures/4», hr, Lynx.Except.ok_bind]
      rcases cls with rfl | rfl | ⟨a, b, c, rfl, hb, hbz, hc, hcz⟩
      · simp [«fixed_unless_und?/2», Lynx.Term.true]
      · simp [«fixed_unless_und?/2», Lynx.Term.true]
      · have al : «absent_language?/1» (.atom a) =
            .ok (.atom (if a = "nil" ∨ a = "false" ∨ a = "und" then "true" else "false")) := by
          by_cases h1 : a = "nil" <;> by_cases h2 : a = "false" <;> by_cases h3 : a = "und" <;>
            simp_all [«absent_language?/1», Erlang.erlang.«==/2», Lynx.Except.orElse]
        simp only [«fixed_unless_und?/2», al]
        by_cases ha : a = "false" ∨ a = "nil" ∨ a = "und"
        · have : a = "nil" ∨ a = "false" ∨ a = "und" := by
            rcases ha with h | h | h <;> simp [h]
          simp [this, Lynx.Except.orElse, Lynx.Term.true]
        · have : ¬(a = "nil" ∨ a = "false" ∨ a = "und") := by
            intro h; apply ha; rcases h with h | h | h <;> simp [h]
          simp only [this, ↓reduceIte]
          simp [Lynx.Except.orElse, complete_fixed a b c likely_subtags ha hb hbz hc hcz,
            Erlang.erlang.«=:=/2», Lynx.Term.true]
      """

    # L5 for a result whose language is `und`: on a table whose `und` values
    # are keyed by a script that no key refines by the value's territory,
    # maximizing the result again finds the same value. A result in the
    # language `nil` or `false` is no tag's, and neither is a subtag `false`.
    law maximized_und_fixed(language, script, territory, likely_subtags),
      requires:
        triple?(language, script, territory) and script != false and territory != false and
          Invariants.likely_shaped?(likely_subtags) and
          Invariants.likely_complete?(likely_subtags) and Invariants.und_closed?(likely_subtags),
      ensures:
        und_fixed?(
          Resolution.maximize({language, script, territory}, likely_subtags),
          likely_subtags
        ),
      proof: ~LEAN"""
      simp only [«maximized_und_fixed:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨tr, sf⟩, tf⟩, shaped⟩, complete⟩, closed⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      have hsf : sn ≠ "false" := by
        rintro rfl; simp [Erlang.erlang.«/=/2»] at sf
      have htf : tn ≠ "false" := by
        rintro rfl; simp [Erlang.erlang.«/=/2»] at tf
      obtain ⟨entries, rfl⟩ : ∃ entries, likely_subtags = .map entries := by
        cases likely_subtags <;>
          simp [Elixir.Localize.Locale.Resolution.Invariants.«likely_shaped?/1»] at shaped
        exact ⟨_, rfl⟩
      have shaped' : Elixir.Localize.Locale.Resolution.Invariants.«likely_shaped?/1» (.map entries) =
          .ok Lynx.Term.true := by
        simpa [Lynx.Term.true] using shaped
      obtain ⟨r, hr, cls⟩ := maximize_result ln sn tn _ shaped'
      simp only [«maximized_und_fixed:ensures/4», hr, Lynx.Except.ok_bind]
      rcases cls with ⟨rfl, -⟩ | ⟨rfl, -⟩ | ⟨l', s', t', rfl, -, -, -⟩
      · simp [«und_fixed?/2», Lynx.Term.true]
      · simp [«und_fixed?/2», Lynx.Term.true]
      · by_cases hu : l' = .atom "und"
        · subst hu
          have fixed := (maximize_und_fixed ln sn tn entries s' t' shaped'
            (by simpa [Lynx.Term.true] using complete) (by simpa [Lynx.Term.true] using closed) hsf htf hr)
          simp [«und_fixed?/2», fixed, Erlang.erlang.«=:=/2», Lynx.Term.true]
        · simp only [«und_fixed?/2»]
          split
          · rename_i e; simp at e; exact absurd e.1 hu
          · rfl
      """

    # L6: under L5's hypotheses, the locale `minimize/3` gives maximizes to
    # what the locale it was given maximizes to. A maximized language `nil`
    # or `false` is no tag's.
    law minimized_round_trip(language, script, territory, favor, likely_subtags),
      requires:
        triple?(language, script, territory) and script != false and territory != false and
          favor in [:script, :region] and Invariants.likely_shaped?(likely_subtags) and
          Invariants.likely_complete?(likely_subtags) and Invariants.und_closed?(likely_subtags),
      ensures:
        round_trip?(
          Resolution.maximize({language, script, territory}, likely_subtags),
          Resolution.minimize({language, script, territory}, favor, likely_subtags),
          likely_subtags
        ),
      proof: ~LEAN"""
      simp only [«minimized_round_trip:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨tr, sf⟩, tf⟩, fav⟩, shaped⟩, complete⟩, closed⟩ := requires
      simp only [«triple?/3», Lynx.Except.andAlso_eq_true] at tr
      obtain ⟨⟨hl, hs⟩, ht⟩ := tr
      obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
        cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hl ⊢
      obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
        cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hs ⊢
      obtain ⟨tn, rfl⟩ : ∃ n, territory = .atom n := by
        cases territory <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ht ⊢
      have hsf : sn ≠ "false" := by
        rintro rfl; simp [Erlang.erlang.«/=/2»] at sf
      have htf : tn ≠ "false" := by
        rintro rfl; simp [Erlang.erlang.«/=/2»] at tf
      obtain ⟨entries, rfl⟩ : ∃ entries, likely_subtags = .map entries := by
        cases likely_subtags <;>
          simp [Elixir.Localize.Locale.Resolution.Invariants.«likely_shaped?/1»] at shaped
        exact ⟨_, rfl⟩
      have shaped' : Elixir.Localize.Locale.Resolution.Invariants.«likely_shaped?/1» (.map entries) =
          .ok Lynx.Term.true := by
        simpa [Lynx.Term.true] using shaped
      have complete' : Elixir.Localize.Locale.Resolution.Invariants.«likely_complete?/1» (.map entries) =
          .ok Lynx.Term.true := by
        simpa [Lynx.Term.true] using complete
      have closed' : Elixir.Localize.Locale.Resolution.Invariants.«und_closed?/1» (.map entries) =
          .ok Lynx.Term.true := by
        simpa [Lynx.Term.true] using closed
      have hfav : favor = .atom "script" ∨ favor = .atom "region" := by
        cases favor <;> simp [Lynx.Term.isMember] at fav
        rename_i n
        by_cases h : n = "script"
        · exact .inl (by rw [h])
        · exact .inr (by rw [fav h])
      obtain ⟨r, hr, cls⟩ := maximize_complete ln sn tn _ shaped' complete'
      simp only [«minimized_round_trip:ensures/5», hr, Lynx.Except.ok_bind, Elixir.Localize.Locale.Resolution.«minimize/3»]
      rcases cls with rfl | rfl | ⟨a, b, c, rfl, hb, hbz, hc, hcz⟩
      · simp [«round_trip?/3», Lynx.Term.true]
      · simp [«round_trip?/3», Lynx.Term.true]
      have mx : ∀ x y z : String, ∃ r, Elixir.Localize.Locale.Resolution.«maximize/2» (.tuple #[.atom x, .atom y, .atom z]) (.map entries) = .ok r :=
        fun x y z => (maximize_result x y z _ shaped').imp fun _ h => h.1
      have trials : ∃ ts, Elixir.Localize.Locale.Resolution.«favored_trials/4» (.atom a) (.atom b) (.atom c) favor = .ok (Lynx.Term.list ts) ∧
          ∀ t ∈ ts, ∃ r, Elixir.Localize.Locale.Resolution.«maximize/2» t (.map entries) = .ok r := by
        rcases hfav with rfl | rfl
        · refine ⟨_, rfl, ?_⟩
          simp only [List.mem_cons, List.not_mem_nil, or_false]
          rintro t (rfl | rfl)
          · exact mx a b "nil"
          · exact mx a "nil" c
        · refine ⟨_, rfl, ?_⟩
          simp only [List.mem_cons, List.not_mem_nil, or_false]
          rintro t (rfl | rfl)
          · exact mx a "nil" c
          · exact mx a b "nil"
      obtain ⟨ts, hts, hall⟩ := trials
      obtain ⟨m', hm'⟩ := first_round_trip_ok (.tuple #[.atom a, .atom b, .atom c]) (.map entries)
        (.tuple #[.atom a, .atom "nil", .atom "nil"] :: ts) (by
          intro t mem
          rcases List.mem_cons.mp mem with rfl | mem
          · exact mx a "nil" "nil"
          · exact hall t mem)
      simp only [hts, Lynx.Except.ok_bind, pure, Except.pure]
      rw [← Lynx.Term.list_cons, hm']
      simp only [Lynx.Except.ok_bind, «round_trip?/3»]
      by_cases ha : a = "nil" ∨ a = "false"
      · rcases ha with rfl | rfl <;> simp [Lynx.Term.isMember, Lynx.Except.orElse, Lynx.Term.true]
      have hn : a ≠ "nil" := fun h => ha (.inl h)
      have hf : a ≠ "false" := fun h => ha (.inr h)
      have hm : (Lynx.Term.atom a).isMember [.atom "nil", .atom "false"] = Lynx.Term.false := by
        simp [Lynx.Term.isMember, hn, hf, Lynx.Term.false]
      simp only [hm, Lynx.Except.orElse, Lynx.Term.false]
      rcases first_round_trip_result _ _ _ _ hm' with rfl | h
      · have fixed : Elixir.Localize.Locale.Resolution.«maximize/2» (.tuple #[.atom a, .atom b, .atom c]) (.map entries) =
            .ok (.tuple #[.atom "ok", .tuple #[.atom a, .atom b, .atom c]]) := by
          by_cases hu : a = "und"
          · subst hu
            exact maximize_und_fixed ln sn tn entries (.atom b) (.atom c) shaped' complete' closed' hsf htf hr
          · exact complete_fixed a b c _ (by rintro (h | h | h) <;> contradiction) hb hbz hc hcz
        simp [fixed, Erlang.erlang.«==/2», Lynx.Term.true]
      · exact h
      """
  end

  laws "parent locales" do
    postlude [
      "resolution_lemmas/shape",
      "resolution_lemmas/maximize",
      "resolution_lemmas/minimize",
      "resolution_lemmas/parent",
      "resolution_lemmas/walk",
      "resolution_lemmas/bundle"
    ]

    # The walk is bounded by its fuel, an integer, which Lean cannot see
    # decrease through the subtraction; the law proves it ends.
    termination_suffix &Invariants.reaches_root?/5, ~LEAN"partial_fixpoint"

    # The bundle walk follows the parent walk, which P3 shows ends, and
    # `bundle_locale_id/4` calls itself once for `und`; B1 proves both end.
    termination_suffix &Resolution.walk/3, ~LEAN"partial_fixpoint", recur: true
    termination_suffix &Resolution.bundle_locale_id/4, ~LEAN"partial_fixpoint"

    # B1: under I2 for the main component, with every listed parent given
    # as subtags, resolving any subtags returns, with `:und` or a locale id
    # of the index.
    law bundle_in_index(subtags, index, parent_locales, likely_subtags, fuel),
      requires:
        subtags?(subtags) and is_map(index) and Invariants.likely_shaped?(likely_subtags) and
          Invariants.parents_shaped?(parent_locales) and
          Invariants.parent_walks_end?(parent_locales, :main, likely_subtags, fuel),
      ensures:
        in_index?(
          Resolution.bundle_locale_id(subtags, index, parent_locales, likely_subtags),
          index
        ),
      proof: ~LEAN"""
      simp only [«bundle_in_index:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨hsub, hi⟩, shaped⟩, pshaped⟩, walks⟩ := requires
      simp only [«subtags?/1»] at hsub
      split at hsub
      · rename_i a b c d
        simp only [Lynx.Except.andAlso_eq_true] at hsub
        obtain ⟨⟨⟨ha, hb⟩, hcc⟩, hd⟩ := hsub
        obtain ⟨ln, rfl⟩ : ∃ n, a = .atom n := by
          cases a <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ha ⊢
        obtain ⟨sn, rfl⟩ : ∃ n, b = .atom n := by
          cases b <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hb ⊢
        obtain ⟨tn, rfl⟩ : ∃ n, c = .atom n := by
          cases c <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hcc ⊢
        obtain ⟨l, rfl⟩ := proper_list_list d (by simpa [Lynx.Term.true] using hd)
        have arr : (Lynx.Term.tuple ⟨[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, Lynx.Term.list l]⟩) =
            Lynx.Term.tuple #[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, Lynx.Term.list l] := rfl
        rw [arr]
        obtain ⟨ie, rfl⟩ : ∃ ie, index = .map ie := by
          cases index <;> simp [Erlang.erlang.«is_map/1»] at hi; exact ⟨_, rfl⟩
        have walks' : Elixir.Localize.Locale.Resolution.Invariants.«parent_walks_end?/4» parent_locales (.atom "main") likely_subtags fuel = .ok Lynx.Term.true := by
          simpa [Lynx.Term.true] using walks
        obtain ⟨pe, rfl⟩ : ∃ pe, parent_locales = .map pe := by
          cases parent_locales <;>
            simp [Elixir.Localize.Locale.Resolution.Invariants.«parent_walks_end?/4», Erlang.erlang.«is_map/1», Lynx.Except.andAlso, Lynx.Term.false] at walks'
          exact ⟨_, rfl⟩
        obtain ⟨f, rfl⟩ : ∃ f : Nat, fuel = .integer f := by
          cases fuel <;>
            simp [Elixir.Localize.Locale.Resolution.Invariants.«parent_walks_end?/4», Erlang.erlang.«is_map/1», Erlang.erlang.«is_integer/1»,
              Lynx.Except.andAlso, Lynx.Term.false, Lynx.Term.true] at walks'
          rename_i n
          by_cases hn : 0 ≤ n
          · exact ⟨n.toNat, by simp [Int.toNat_of_nonneg hn]⟩
          · simp [hn] at walks'
        obtain ⟨v, hv, hin⟩ := bundle_any ie pe likely_subtags f (by simpa [Lynx.Term.true] using shaped)
          (by simpa [Lynx.Term.true] using pshaped) walks' ln sn tn l
        simp only [«bundle_in_index:ensures/5», hv, Lynx.Except.ok_bind]
        exact in_index_true ie v hin
      · simp at hsub
      """

    # B2: a key of the index whose language is not `und` resolves to its
    # own locale id, so resolving the subtags of a resolved locale, which I3
    # makes the one key with that id, gives it back.
    law bundle_exact_hit(subtags, index, parent_locales, likely_subtags),
      requires: subtags?(subtags) and elem(subtags, 0) != :und and is_map_key(index, subtags),
      ensures:
        Resolution.bundle_locale_id(subtags, index, parent_locales, likely_subtags) ===
          :maps.get(subtags, index),
      proof: ~LEAN"""
      simp only [«bundle_exact_hit:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨hsub, hu⟩, hk⟩ := requires
      simp only [«subtags?/1»] at hsub
      split at hsub
      · rename_i a b c d
        simp only [Lynx.Except.andAlso_eq_true] at hsub
        obtain ⟨⟨⟨ha, hb⟩, hcc⟩, -⟩ := hsub
        obtain ⟨ln, rfl⟩ : ∃ n, a = .atom n := by
          cases a <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ha ⊢
        obtain ⟨sn, rfl⟩ : ∃ n, b = .atom n := by
          cases b <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hb ⊢
        obtain ⟨tn, rfl⟩ : ∃ n, c = .atom n := by
          cases c <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hcc ⊢
        have arr : (Lynx.Term.tuple ⟨[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, d]⟩) =
            Lynx.Term.tuple #[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, d] := rfl
        rw [arr] at hu hk ⊢
        have hln : ln ≠ "und" := by
          intro e; subst e
          simp [Erlang.erlang.«element/2», Erlang.erlang.«/=/2»] at hu
        obtain ⟨ie, rfl⟩ : ∃ ie, index = .map ie := by
          cases index <;> simp [Erlang.erlang.«is_map_key/2»] at hk; exact ⟨_, rfl⟩
        obtain ⟨q, hq⟩ : ∃ q, Lynx.Term.mapLookup ie (.tuple #[.atom ln, .atom sn, .atom tn, d]) = some q := by
          cases h : Lynx.Term.mapLookup ie (.tuple #[.atom ln, .atom sn, .atom tn, d]) <;>
            simp [Erlang.erlang.«is_map_key/2», h] at hk
          exact ⟨_, rfl⟩
        simp [«bundle_exact_hit:ensures/4», bundle_hit ln sn tn d ie _ _ q hln hq,
          Erlang.erlang.«map_get/2», hq]
      · simp at hsub
      """

    # P3: under I2, the parent walk from any locale reaches the root within
    # its size plus one plus the fuel I2 was checked with, since every step
    # before a listed parent truncates or goes to the root.
    law parent_walk_ends(subtags, component, parent_locales, likely_subtags, fuel),
      requires:
        subtags?(subtags) and is_atom(component) and Invariants.likely_shaped?(likely_subtags) and
          Invariants.parent_walks_end?(parent_locales, component, likely_subtags, fuel),
      ensures:
        Invariants.reaches_root?(
          subtags,
          component,
          parent_locales,
          likely_subtags,
          Invariants.size(subtags) + 1 + fuel
        ),
      proof: ~LEAN"""
      simp only [«parent_walk_ends:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨hsub, hc⟩, shaped⟩, walks⟩ := requires
      simp only [«subtags?/1»] at hsub
      split at hsub
      · rename_i a b c d
        simp only [Lynx.Except.andAlso_eq_true] at hsub
        obtain ⟨⟨⟨ha, hb⟩, hcc⟩, hd⟩ := hsub
        obtain ⟨ln, rfl⟩ : ∃ n, a = .atom n := by
          cases a <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ha ⊢
        obtain ⟨sn, rfl⟩ : ∃ n, b = .atom n := by
          cases b <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hb ⊢
        obtain ⟨tn, rfl⟩ : ∃ n, c = .atom n := by
          cases c <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hcc ⊢
        obtain ⟨l, rfl⟩ := proper_list_list d (by simpa [Lynx.Term.true] using hd)
        obtain ⟨cn, rfl⟩ : ∃ n, component = .atom n := by
          cases component <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hc ⊢
        have arr : (Lynx.Term.tuple ⟨[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, Lynx.Term.list l]⟩) =
            Lynx.Term.tuple #[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, Lynx.Term.list l] := rfl
        rw [arr]
        have walks' : Elixir.Localize.Locale.Resolution.Invariants.«parent_walks_end?/4» parent_locales (.atom cn) likely_subtags fuel = .ok Lynx.Term.true := by
          simpa [Lynx.Term.true] using walks
        obtain ⟨pe, rfl⟩ : ∃ pe, parent_locales = .map pe := by
          cases parent_locales <;>
            simp [Elixir.Localize.Locale.Resolution.Invariants.«parent_walks_end?/4», Erlang.erlang.«is_map/1», Lynx.Except.andAlso, Lynx.Term.false] at walks'
          exact ⟨_, rfl⟩
        obtain ⟨f, rfl⟩ : ∃ f : Nat, fuel = .integer f := by
          cases fuel <;>
            simp [Elixir.Localize.Locale.Resolution.Invariants.«parent_walks_end?/4», Erlang.erlang.«is_map/1», Erlang.erlang.«is_integer/1»,
              Lynx.Except.andAlso, Lynx.Term.false, Lynx.Term.true] at walks'
          rename_i n
          by_cases hn : 0 ≤ n
          · exact ⟨n.toNat, by simp [Int.toNat_of_nonneg hn]⟩
          · simp [hn] at walks'
        have hw := walk_ends cn pe likely_subtags f (by simpa [Lynx.Term.true] using shaped) walks'
          (sz ln sn tn l) ln sn tn l (Nat.le_refl _)
        simp only [«parent_walk_ends:ensures/5», size_eq, Lynx.Except.ok_bind, Erlang.erlang.«+/2»]
        simpa using hw
      · simp at hsub
      """

    law unlisted_parent_truncates(subtags, component, parent_locales, likely_subtags),
      requires:
        subtags?(subtags) and is_atom(component) and unlisted?(subtags, parent_locales) and
          Invariants.likely_shaped?(likely_subtags) and
          not nonlikely_rule?(subtags, component, likely_subtags),
      ensures:
        Resolution.parent(subtags, component, parent_locales, likely_subtags) ===
          truncation(subtags),
      proof: ~LEAN"""
      simp only [«unlisted_parent_truncates:requires/4», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨hsub, hc⟩, hun⟩, shaped⟩, hnl⟩ := requires
      simp only [«subtags?/1»] at hsub
      split at hsub
      · rename_i a b c d
        simp only [Lynx.Except.andAlso_eq_true] at hsub
        obtain ⟨⟨⟨ha, hb⟩, hcc⟩, hd⟩ := hsub
        obtain ⟨ln, rfl⟩ : ∃ n, a = .atom n := by
          cases a <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ha ⊢
        obtain ⟨sn, rfl⟩ : ∃ n, b = .atom n := by
          cases b <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hb ⊢
        obtain ⟨tn, rfl⟩ : ∃ n, c = .atom n := by
          cases c <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hcc ⊢
        obtain ⟨l, rfl⟩ := proper_list_list d (by simpa [Lynx.Term.true] using hd)
        obtain ⟨cn, rfl⟩ : ∃ n, component = .atom n := by
          cases component <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hc ⊢
        have arr : (Lynx.Term.tuple ⟨[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, Lynx.Term.list l]⟩) =
            Lynx.Term.tuple #[Lynx.Term.atom ln, Lynx.Term.atom sn, Lynx.Term.atom tn, Lynx.Term.list l] := rfl
        rw [arr] at hun hnl ⊢
        obtain ⟨pe, rfl⟩ : ∃ pe, parent_locales = .map pe := by
          cases parent_locales <;> simp [«unlisted?/2», Erlang.erlang.«is_map/1», Lynx.Term.false] at hun ⊢
        simp only [«unlisted?/2», Lynx.Except.andAlso_eq_true, Erlang.erlang.«is_map_key/2»,
          Lynx.Except.ok_bind] at hun
        obtain ⟨⟨-, own⟩, short⟩ := hun
        have own' : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom sn, .atom tn, Lynx.Term.list l]) = none := by
          cases h : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom sn, .atom tn, Lynx.Term.list l]) <;>
            simp_all [Erlang.erlang.«not/1», Lynx.Term.true, Lynx.Term.false]
        have short' : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom "nil", .atom tn, Lynx.Term.list l]) = none := by
          cases h : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom "nil", .atom tn, Lynx.Term.list l]) <;>
            simp_all [Erlang.erlang.«not/1», Lynx.Term.true, Lynx.Term.false]
        have unl : Elixir.Localize.Locale.Resolution.«unlisted_parent/3»
            (.tuple #[.atom ln, .atom sn, .atom tn, Lynx.Term.list l]) (.atom cn) likely_subtags =
            Elixir.Localize.Locale.Resolution.«truncated/1»
              (.tuple #[.atom ln, .atom sn, .atom tn, Lynx.Term.list l]) := by
          by_cases hm : cn = "main"
          · subst hm
            have nf := not_true _ hnl
            rw [← nonlikely_same] at nf
            simp only [Elixir.Localize.Locale.Resolution.«unlisted_parent/3», nf, Lynx.Except.ok_bind,
              Lynx.Except.guard_eq, Lynx.Except.tryWith]
            simp [Lynx.Term.isMember]
          · simp [Elixir.Localize.Locale.Resolution.«unlisted_parent/3», hm]
        obtain ⟨t, ht⟩ := truncation_ok ln sn tn l
        simp only [«unlisted_parent_truncates:ensures/4», Elixir.Localize.Locale.Resolution.«parent/4»,
          listed_error ln sn tn _ likely_subtags pe (by simpa [Lynx.Term.true] using shaped) own' short',
          Lynx.Except.ok_bind, unl, truncated_same, ht, Erlang.erlang.«=:=/2»]
        simp
      · simp at hsub
      """

    law component_parent_keeps_language(
          language,
          script,
          component,
          parent_locales,
          likely_subtags
        ),
        requires:
          subtags?({language, script, nil, []}) and not is_nil(script) and is_atom(component) and
            component != :main and unlisted?({language, script, nil, []}, parent_locales) and
            Invariants.likely_shaped?(likely_subtags),
        ensures:
          Resolution.parent(
            {language, script, nil, []},
            component,
            parent_locales,
            likely_subtags
          ) ===
            {language, nil, nil, []},
        proof: ~LEAN"""
        simp only [«component_parent_keeps_language:requires/5», Lynx.Term.true,
          Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨hsub, hsn⟩, hc⟩, hcm⟩, hun⟩, shaped⟩ := requires
        simp only [«subtags?/1», Lynx.Except.andAlso_eq_true] at hsub
        obtain ⟨⟨⟨ha, hb⟩, -⟩, -⟩ := hsub
        obtain ⟨ln, rfl⟩ : ∃ n, language = .atom n := by
          cases language <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at ha ⊢
        obtain ⟨sn, rfl⟩ : ∃ n, script = .atom n := by
          cases script <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hb ⊢
        obtain ⟨cn, rfl⟩ : ∃ n, component = .atom n := by
          cases component <;> simp [Erlang.erlang.«is_atom/1», Lynx.Term.false] at hc ⊢
        have hs : sn ≠ "nil" := by
          intro h; subst h; simp [Erlang.erlang.«/=/2»] at hsn
        have hm : cn ≠ "main" := by
          intro h; subst h; simp [Erlang.erlang.«/=/2»] at hcm
        obtain ⟨pe, rfl⟩ : ∃ pe, parent_locales = .map pe := by
          cases parent_locales <;> simp [«unlisted?/2», Erlang.erlang.«is_map/1», Lynx.Term.false] at hun ⊢
        simp only [«unlisted?/2», Lynx.Except.andAlso_eq_true, Erlang.erlang.«is_map_key/2»,
          Lynx.Except.ok_bind] at hun
        obtain ⟨⟨-, own⟩, short⟩ := hun
        have own' : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom sn, .atom "nil", Lynx.Term.list []]) = none := by
          cases h : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom sn, .atom "nil", Lynx.Term.list []]) <;>
            simp_all [Erlang.erlang.«not/1», Lynx.Term.true, Lynx.Term.false]
        have short' : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom "nil", .atom "nil", Lynx.Term.list []]) = none := by
          cases h : Lynx.Term.mapLookup pe (.tuple #[.atom ln, .atom "nil", .atom "nil", Lynx.Term.list []]) <;>
            simp_all [Erlang.erlang.«not/1», Lynx.Term.true, Lynx.Term.false]
        have le := listed_error ln sn "nil" (Lynx.Term.list []) likely_subtags pe
          (by simpa [Lynx.Term.true] using shaped) own' short'
        simp only [«component_parent_keeps_language:ensures/5», Elixir.Localize.Locale.Resolution.«parent/4»,
          le, Lynx.Except.ok_bind]
        simp [Elixir.Localize.Locale.Resolution.«unlisted_parent/3»,
          Elixir.Localize.Locale.Resolution.«truncated/1», hm, hs, Erlang.erlang.«/=/2»,
          Erlang.erlang.«=:=/2»]
        """
  end

  # L5: maximizing a maximized locale changes nothing. A result whose
  # language is absent is the other half of the law, or no tag's.
  def fixed_unless_und?({:ok, {language, _script, _territory} = maximized}, likely_subtags) do
    absent_language?(language) or
      Resolution.maximize(maximized, likely_subtags) === {:ok, maximized}
  end

  def fixed_unless_und?(_result, _likely_subtags) do
    true
  end

  def und_fixed?({:ok, {:und, _script, _territory} = maximized}, likely_subtags) do
    Resolution.maximize(maximized, likely_subtags) === {:ok, maximized}
  end

  def und_fixed?(_result, _likely_subtags) do
    true
  end

  # L6: the minimal locale maximizes back. A maximized language `nil` or
  # `false` is no tag's.
  def round_trip?(
        {:ok, {language, _script, _territory} = maximized},
        {:ok, minimal},
        likely_subtags
      ) do
    language in [nil, false] or
      Resolution.maximize(minimal, likely_subtags) == {:ok, maximized}
  end

  def round_trip?(_maximized, _minimized, _likely_subtags) do
    true
  end

  # B1: a locale id the bundle walk may return.
  def in_index?(locale_id, index) do
    locale_id == :und or :lists.member(locale_id, :maps.values(index))
  end

  # P1 and P2: subtags as `Resolution.parent/4` takes them, a language,
  # script and territory as atoms and a list of variants.
  def subtags?({language, script, territory, variants}) do
    is_atom(language) and is_atom(script) and is_atom(territory) and proper_list?(variants)
  end

  def subtags?(_subtags) do
    false
  end

  def proper_list?([]) do
    true
  end

  def proper_list?([_variant | variants]) do
    proper_list?(variants)
  end

  def proper_list?(_variants) do
    false
  end

  # Neither the subtags nor their form without a script are keys of the
  # parent table, so `parentLocales` names no parent for them.
  def unlisted?({language, _script, territory, variants} = subtags, parent_locales) do
    is_map(parent_locales) and not Map.has_key?(parent_locales, subtags) and
      not Map.has_key?(parent_locales, {language, nil, territory, variants})
  end

  # TR35's non-likely-script rule, for the main component: a language and
  # a script that is not the one likely subtags give the language.
  def nonlikely_rule?({language, script, nil, []}, :main, likely_subtags)
      when not is_nil(script) do
    script != Resolution.likely_script(language, nil, likely_subtags)
  end

  def nonlikely_rule?(_subtags, _component, _likely_subtags) do
    false
  end

  # TR35's truncation: the last variant, else the territory, else the
  # script is removed; a language alone has the root as its parent.
  def truncation({language, script, territory, [_ | _] = variants}) do
    {language, script, territory, without_last(variants)}
  end

  def truncation({language, script, territory, []}) when not is_nil(territory) do
    {language, script, nil, []}
  end

  def truncation({language, script, nil, []}) when not is_nil(script) do
    {language, nil, nil, []}
  end

  def truncation(_subtags) do
    Resolution.root()
  end

  def without_last([_last]) do
    []
  end

  def without_last([variant | variants]) do
    [variant | without_last(variants)]
  end

  # L4: `maximize/2` fails with `:error` only for an absent language and
  # with `:no_data` only for a given one.
  def failure_shape?(language, :error) do
    absent_language?(language)
  end

  def failure_shape?(language, :no_data) do
    not absent_language?(language)
  end

  def failure_shape?(_language, {:ok, _triple}) do
    true
  end

  def failure_shape?(_language, _result) do
    false
  end

  # L4's candidate half: `maximize/2` fails only when none of TR35's lookup
  # keys is in the table.
  def failure_without_key?({:ok, _subtags}, _keys, _likely_subtags) do
    true
  end

  def failure_without_key?(_failure, keys, likely_subtags) do
    none_present?(keys, likely_subtags)
  end

  def none_present?([], _likely_subtags) do
    true
  end

  def none_present?([key | keys], likely_subtags) do
    not Map.has_key?(likely_subtags, key) and none_present?(keys, likely_subtags)
  end

  # TR35's lookup keys (Likely Subtags, Lookup) for a language other than
  # `und`, or for `und`: language, script and region; language and script;
  # language and region; the language alone. An absent language is `und`,
  # and `Zzzz` and `ZZ` are absent, as TR35 reads them. The table keys a
  # subtag by its text.
  def lookup_keys(language, script, territory) do
    language_key = Atom.to_string(language || :und)
    script_key = subtag_key(script, :Zzzz)
    territory_key = subtag_key(territory, :ZZ)

    [
      {language_key, script_key, territory_key},
      {language_key, script_key, nil},
      {language_key, nil, territory_key},
      {language_key, nil, nil}
    ]
  end

  def subtag_key(nil, _unknown) do
    nil
  end

  def subtag_key(subtag, unknown) when subtag == unknown do
    nil
  end

  def subtag_key(subtag, _unknown) do
    Atom.to_string(subtag)
  end

  # A language, script and territory as atoms, `nil` where absent.
  def triple?(language, script, territory) do
    is_atom(language) and is_atom(script) and is_atom(territory)
  end

  # L1: a subtag that is given, and not `und`, `Zzzz` or `ZZ`, is kept.
  # `:no_data` and `:error` keep nothing; any other result breaks the law.
  # `maximize/2` fills a subtag in with `||`, so `false` counts as absent
  # with `nil`; no tag has a subtag `false`.
  def kept?({language, script, territory}, {:ok, {new_language, new_script, new_territory}}) do
    language_kept?(language, new_language) and script_kept?(script, new_script) and
      territory_kept?(territory, new_territory)
  end

  def kept?(_triple, :no_data) do
    true
  end

  def kept?(_triple, :error) do
    true
  end

  def kept?(_triple, _result) do
    false
  end

  def language_kept?(language, new_language) do
    absent_language?(language) or new_language == language
  end

  def script_kept?(script, new_script) do
    absent_script?(script) or new_script == script
  end

  def territory_kept?(territory, new_territory) do
    absent_territory?(territory) or new_territory == territory
  end

  def absent_language?(language) do
    is_nil(language) or language == false or language == :und
  end

  def absent_script?(script) do
    is_nil(script) or script == false or script == :Zzzz
  end

  def absent_territory?(territory) do
    is_nil(territory) or territory == false or territory == :ZZ
  end

  # A language other than `und` with a script and a territory, none of
  # them the unknown `Zzzz` or `ZZ`. `false` is excluded with `nil`,
  # since `maximize/2` reads an absent language with `||`.
  def complete?(language, script, territory) do
    known_language?(language) and known_script?(script) and known_territory?(territory)
  end

  def known_language?(language) do
    is_atom(language) and not is_nil(language) and language != false and language != :und
  end

  def known_script?(script) do
    is_atom(script) and not is_nil(script) and script != :Zzzz
  end

  def known_territory?(territory) do
    is_atom(territory) and not is_nil(territory) and territory != :ZZ
  end
end
