defmodule Localize.Locale.ResolutionLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Locale.Resolution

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
      simp only [«complete_input_kept:requires/4», «complete?/3»] at requires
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

  # A language other than `und` with a script and a territory, none of
  # them the unknown `Zzzz` or `ZZ`. `false` is excluded with `nil`,
  # since `maximize/2` reads an absent language with `||`.
  def complete?(language, script, territory) do
    is_atom(language) and not is_nil(language) and language != false and language != :und and
      is_atom(script) and not is_nil(script) and script != :Zzzz and
      is_atom(territory) and not is_nil(territory) and territory != :ZZ
  end
end
