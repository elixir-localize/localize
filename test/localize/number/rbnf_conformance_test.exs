defmodule Localize.Number.RbnfConformanceTest do
  @moduledoc """
  CLDR 49's RBNF conformance suite (`common/testData/rbnf`).

  One `.ssv` file per locale, around 53,000 cases, exercising every public
  rule set. The header of each file gives the format:

      type;rule name;number;expected result
      type: spell=SpelloutRules, digits=OrdinalRules, number=NumberingSystemRules

  A handful of rows in the upstream data carry a stray leading `;`
  (`ga.ssv` line 53, among 23 others); the leading empty field is dropped
  rather than treated as a malformed row.
  """

  use ExUnit.Case, async: true

  @moduletag :conformance
  @moduletag timeout: 600_000

  @data_dir Path.join([__DIR__, "..", "..", "support", "data", "rbnf_conformance"])

  # The cases where the test data, generated from ICU, and TR35 give different
  # text, and TR35 is followed: `%%2d-year`'s `0: honderd[ >%spellout-numbering>]`
  # omits its optional text for 0, an even multiple of the rule's divisor, where
  # ICU always writes the text of a rule whose base value is 0. The report to
  # CLDR is `cldr_issues/posted/rbnf-optional-text-against-the-test-data.md`.
  @tr35_results %{
    {"af", "%spellout-numbering-year", "1100"} => {"elf honderd nul", "elf honderd"},
    {"af", "%spellout-numbering-year", "2000"} => {"twintig honderd nul", "twintig honderd"}
  }

  # All 52,936 cases match ICU exactly, but for `@tr35_results`. Any other
  # mismatch is a regression, so the test asserts zero rather than carrying a
  # ratchet.
  defp locales do
    @data_dir
    |> File.ls!()
    |> Enum.filter(&String.ends_with?(&1, ".ssv"))
    |> Enum.map(&{Path.basename(&1, ".ssv"), &1})
    |> Enum.sort()
  end

  defp cases(file) do
    @data_dir
    |> Path.join(file)
    |> File.stream!()
    |> Stream.map(&String.trim_trailing(&1, "\n"))
    |> Stream.reject(&(&1 == "" or String.starts_with?(&1, "#")))
    |> Stream.map(&(&1 |> String.trim_leading(";") |> String.split(";")))
    |> Enum.filter(&match?([_, _, _, _], &1))
  end

  # `%spellout-cardinal` in the fixture is `spellout_cardinal` here, and an
  # empty rule name means the group's default rule set.
  defp rule_name("") do
    :default
  end

  defp rule_name(rule) do
    rule |> String.trim_leading("%") |> String.replace("-", "_")
  end

  defp number(special) when special in ["Infinity", "NaN"] do
    Decimal.new(special)
  end

  defp number(string) do
    if String.contains?(string, ".") do
      String.to_float(string)
    else
      String.to_integer(string)
    end
  end

  # What TR35 has for a case, which is the test data's own result unless
  # `@tr35_results` names the case. The test data's side is matched too, so a
  # case CLDR has corrected fails here until it is taken out of the map.
  defp result(locale, rule, num, expected) do
    case Map.get(@tr35_results, {locale, rule, num}) do
      {^expected, tr35_result} -> tr35_result
      nil -> expected
    end
  end

  test "every case matches ICU, or TR35 where they differ" do
    failures =
      Enum.reduce(locales(), [], fn {locale, file}, acc ->
        Enum.reduce(cases(file), acc, fn [_type, rule, num, expected], failures ->
          expected = result(locale, rule, num, expected)

          case Localize.Number.Rbnf.to_string(number(num), rule_name(rule), locale: locale) do
            {:ok, ^expected} -> failures
            other -> [{locale, rule, num, expected, other} | failures]
          end
        end)
      end)

    assert failures == [],
           """
           #{length(failures)} of the RBNF conformance cases no longer match:

           #{failures |> Enum.reverse() |> Enum.take(10) |> Enum.map_join("\n", fn {locale, rule, num, expected, got} -> "  #{locale} #{rule} #{num}: expected #{inspect(expected)}, got #{inspect(got)}" end)}
           """
  end
end
