defmodule Localize.GuidesConformanceTest do
  @moduledoc """
  `guides/conformance.md` says of each feature of TR35 whether Localize has it,
  and what checks that. This holds the guide to it: a feature it calls
  implemented names tests that exist, whose expected values come from where the
  guide says they do, and the functions it names are there to be called.
  """

  use ExUnit.Case, async: true

  @guide Path.expand("../guides/conformance.md", __DIR__)
  @external_resource @guide

  @tests Path.expand("localize", __DIR__)

  @statuses [
    "Implemented",
    "Partial",
    "Not implemented",
    "Not applicable",
    "Separate library"
  ]

  # What a file whose expected values come from each source has in it.
  @evidence %{
    "ICU" => ~r/ICU|\bIcu\b|Localize\.Nif/,
    "CLDR" =>
      ~r/CLDR|support\/data|[cC]onformance|PreferenceData|LocaleDisplayNameGenerator|sample_types/,
    "By hand" => ~r/assert|doctest/
  }

  @rows @guide
        |> File.read!()
        |> String.split("\n")
        |> Enum.filter(&String.starts_with?(&1, "| "))
        |> Enum.map(fn line ->
          ~r/(?<!\\)\|/
          |> Regex.split(line)
          |> Enum.map(&String.trim/1)
          |> Enum.slice(1..-2//1)
        end)
        |> Enum.reject(&(hd(&1) in ["Feature", "Function"]))

  # The table of Localize's own MF2 functions, which TR35 does not define, has
  # two columns.
  @features Enum.filter(@rows, &match?([_feature, _status, _notes, _checked], &1))

  test "every feature has a status and a cell for what checks it" do
    assert Enum.count_until(@features, 201) == 201

    for row <- @rows, not match?([":localize:" <> _name | _], row) do
      assert match?([_, _, _, _], row) or match?(["`:localize:" <> _, _], row), inspect(row)
    end

    unknown = Enum.reject(@features, fn [_feature, status | _rest] -> status in @statuses end)
    assert [] = unknown
  end

  test "every feature the guide calls implemented names the tests that check it" do
    unchecked =
      for [feature, "Implemented", _notes, checked] <- @features, checked == "", do: feature

    assert [] = unchecked
  end

  test "every test the guide names exists, and has the evidence the guide claims" do
    unproved =
      for [feature, _status, _notes, checked] <- @features,
          {source, file} <- sources(checked),
          not evidence?(source, file) do
        {feature, source, file}
      end

    assert [] = unproved
  end

  test "every function the guide names can be called" do
    missing =
      for [feature, _status, notes, _checked] <- @features,
          [_all, module, function, arity] <-
            Regex.scan(~r/`(Localize(?:\.[A-Z]\w*)*)\.([a-z_]+[?!]?)\/(\d)`/, notes),
          not exported?(Module.concat([module]), function, String.to_integer(arity)) do
        {feature, "#{module}.#{function}/#{arity}"}
      end

    assert [] = missing
  end

  defp sources("") do
    []
  end

  defp sources(checked) do
    for part <- String.split(checked, "; "),
        [source, files] = String.split(part, ": "),
        [_all, file] <- Regex.scan(~r/`([^`]+)`/, files) do
      {source, file}
    end
  end

  defp evidence?(source, file) do
    path = Path.join(@tests, file)
    File.exists?(path) and File.read!(path) =~ Map.fetch!(@evidence, source)
  end

  defp exported?(module, function, arity) do
    Code.ensure_loaded?(module) and
      Enum.any?(module.__info__(:functions) ++ module.__info__(:macros), fn {name, name_arity} ->
        Atom.to_string(name) == function and name_arity == arity
      end)
  end
end
