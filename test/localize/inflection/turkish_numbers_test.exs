defmodule Localize.Inflection.TurkishNumbersTest do
  use ExUnit.Case, async: true

  alias Localize.Inflection.TurkishNumbers

  # The words are checked against CLDR's own Turkish rules, which the RBNF
  # engine reads from the locale's data.
  defp cldr(number, rule) do
    {:ok, words} = Localize.Number.Rbnf.to_string(number, rule, locale: :tr)
    String.replace(words, "\u00AD", "")
  end

  @integers Enum.to_list(0..1200) ++
              [1961, 9999, 10_000, 100_000, 1_000_000, 1_000_001, 1_000_000_000] ++
              [1_000_000_000_000, 3_000_000_000_000, 1_000_000_000_000_000] ++
              [9_007_199_254_740_993, 12_345_678_901_234_567, 999_999_999_999_999_999]

  test "an integer is spelled as CLDR's Turkish rules spell it" do
    for number <- @integers do
      assert {number, TurkishNumbers.cardinal(number)} ==
               {number, cldr(number, "spellout-cardinal")}

      assert {number, TurkishNumbers.ordinal(number)} ==
               {number, cldr(number, "spellout-ordinal")}
    end
  end

  test "a Decimal is spelled as the digits it is written with" do
    for {digits, words} <- [
          {"1.5", "bir virgül beş"},
          {"1.50", "bir virgül beş"},
          {"1.0", "bir"},
          {"0.05", "sıfır virgül sıfır beş"},
          {"0.00001", "sıfır virgül sıfır sıfır sıfır sıfır bir"},
          {"12.304", "on iki virgül üç sıfır dört"},
          {"9007199254740993.0", cldr(9_007_199_254_740_993, "spellout-cardinal")},
          {"9007199254740993.3",
           cldr(9_007_199_254_740_993, "spellout-cardinal") <> " virgül üç"},
          {"0.12345678901234567893",
           "sıfır virgül bir iki üç dört beş altı yedi sekiz dokuz sıfır bir iki üç dört beş altı yedi sekiz dokuz üç"}
        ] do
      assert {digits, TurkishNumbers.cardinal(Decimal.new(digits))} == {digits, words}
    end
  end

  test "the sign is not spelled" do
    assert TurkishNumbers.cardinal(-3) == "üç"
    assert TurkishNumbers.cardinal(Decimal.new("-1.5")) == "bir virgül beş"
  end
end
