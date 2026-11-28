defmodule Localize.Inflection.ConceptListLocaleTest do
  @moduledoc """
  A concept list validates its locale once and chooses its language's
  conjunctions by the tag's language and territory, never by the text of
  the locale. Upstream's list provider routes Hong Kong Chinese to the
  Cantonese conjunction 同, and CLDR's language alias data makes `iw` the
  deprecated code for Hebrew, whose and-list hyphenates ו before a digit.

  """

  use ExUnit.Case, async: true

  alias Localize.Inflection.{Concept, ConceptList}

  defp and_join(locale, words) do
    concepts =
      for word <- words do
        {:ok, concept} = Concept.new(locale, word)
        concept
      end

    {:ok, list} = ConceptList.and_list(locale, concepts)
    ConceptList.to_speakable_string(list)
  end

  test "Hong Kong Chinese takes the Cantonese conjunction however the locale is written" do
    for locale <- [:"zh-HK", "zh_HK", "zh-Hant-HK", :yue] do
      assert and_join(locale, ["1", "2", "3"]) == "1、2同3"
    end

    refute and_join(:zh, ["1", "2", "3"]) == "1、2同3"
  end

  test "a deprecated language code takes its replacement's conjunction" do
    assert and_join("iw", ["1", "2", "3"]) == and_join(:he, ["1", "2", "3"])
  end

  test "the list keeps the validated tag" do
    {:ok, list} = ConceptList.and_list("es_419", [])
    assert %Localize.LanguageTag{language: :es, territory: :"419"} = list.locale
  end

  test "a locale that does not validate is an error" do
    assert {:error, %Localize.InvalidLocaleError{}} = ConceptList.and_list("zz-not-a-locale", [])
    assert {:error, %Localize.InvalidLocaleError{}} = ConceptList.or_list("zz-not-a-locale", [])

    assert {:error, %Localize.InvalidLocaleError{}} =
             ConceptList.plain_list("zz-not-a-locale", [])
  end
end
