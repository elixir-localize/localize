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
    postlude "resolution_lemmas"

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
      rcases cls with rfl | rfl | ⟨l', s', t', rfl, kl, ks, kt⟩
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
