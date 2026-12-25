defmodule Localize.Language.NamesTest do
  use ExUnit.Case, async: true

  alias Localize.Language.Names
  alias Localize.LanguageTag

  # "az-Arab" and "apc" are among the few codes that some locale names and
  # English does not, so they are found by the locale's own codes.
  @locales [:en, :de, :"zh-Hant", :"en-GB", :az, :"ar-SA", :ku, :no, :und]

  defp key_of(code) do
    {:ok, tag} = LanguageTag.parse(code)
    Names.key(tag.language, tag.script, tag.territory, tag.language_variants)
  end

  describe "fetch/2" do
    test "finds the names of every code a locale's data has" do
      for locale <- @locales do
        {:ok, language_tag} = Localize.validate_locale(locale)
        {:ok, languages} = Localize.Locale.get(language_tag, [:languages])
        {:ok, names} = Names.for_locale(language_tag)

        for {code, forms} <- languages do
          assert {locale, code, Names.fetch(names, key_of(code))} == {locale, code, {:ok, forms}}
        end
      end
    end

    test "finds a code that the locale names and English does not" do
      codes = %{key_of("az-Arab") => "az-Arab"}
      names = {%{"az-Arab" => %{standard: "a name"}}, codes}

      refute match?({:ok, _names}, "az-Arab" |> key_of() |> english())
      assert Names.fetch(names, key_of("az-Arab")) == {:ok, %{standard: "a name"}}
    end

    test "is an error for subtags the locale has no name for" do
      assert english(Names.key(:de, nil, :DE)) == :error
      assert english(Names.key(:zz, nil, nil)) == :error
    end
  end

  describe "for_locale/1" do
    test "keeps only the codes English does not name apart from the locale's data" do
      {:ok, {languages, other_codes}} = Names.for_locale(:en)

      assert is_map_key(languages, "en-GB")
      assert other_codes == %{}
    end
  end

  test "key/4 orders the variants" do
    assert Names.key(:sl, nil, nil, ["rozaj", "1994"]) ==
             Names.key(:sl, nil, nil, ["1994", "rozaj"])
  end

  defp english(key) do
    {:ok, names} = Names.for_locale(:en)
    Names.fetch(names, key)
  end
end
