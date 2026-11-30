defmodule Localize.RootLocaleTest do
  @moduledoc """
  The root locale is recognised as a tag whose language is `und` with no
  script, region or variant, however it is written: `:und`, "und",
  "UND", BCP 47's legacy "root", and with extensions, "und-u-nu-latn",
  which choose preferences, not the locale. "und-US" and "und-Latn" are
  not the root: there `und` asks for the likely language.

  """

  use ExUnit.Case, async: true

  alias Localize.LanguageTag

  @roots [:und, "und", "UND", "root", "Root", :root, "und-u-nu-latn", "root-u-ca-buddhist"]

  describe "LanguageTag.root_locale?/1" do
    test "is true for the root however it is written" do
      for root <- @roots do
        assert LanguageTag.root_locale?(root), "#{inspect(root)} is the root"
      end
    end

    test "is false for a locale that only uses und to ask for likely subtags" do
      for locale <- ["und-US", "und-Latn", "und_Cyrl", :en, "en", "not a locale", nil, 42] do
        refute LanguageTag.root_locale?(locale), "#{inspect(locale)} is not the root"
      end
    end

    # A validated root is maximized to `en-Latn-US`, so only the predicate tells
    # it from English.
    test "is true for a tag of the root, validated, made or parsed" do
      for root <- @roots do
        {:ok, validated} = Localize.validate_locale(root)
        {:ok, made} = LanguageTag.new(to_string(root))
        {:ok, parsed} = LanguageTag.parse(to_string(root))

        assert LanguageTag.root_locale?(validated), "validated #{inspect(root)}"
        assert LanguageTag.root_locale?(made), "new #{inspect(root)}"
        assert LanguageTag.root_locale?(parsed), "parsed #{inspect(root)}"
      end
    end

    test "is true for a tag whose data is the root's, and the parent of a language" do
      {:ok, klingon} = Localize.validate_locale("tlh")
      assert LanguageTag.root_locale?(klingon)

      {:ok, parent} = Localize.Locale.parent("en")
      assert LanguageTag.root_locale?(parent)
    end

    test "is false for a tag of a locale with data of its own" do
      for locale <- ["en", "und-US", "zh-Hant", "fr-CA"] do
        {:ok, validated} = Localize.validate_locale(locale)
        refute LanguageTag.root_locale?(validated), "validated #{inspect(locale)}"
      end

      for empty <- [:"", ""] do
        refute LanguageTag.root_locale?(empty), inspect(empty)
      end
    end
  end

  describe "LanguageTag.best_match/3" do
    test "never takes the root in the supported locales for another locale" do
      for root <- @roots do
        assert {:ok, :"en-GB", _score} = LanguageTag.best_match("en-GB", [root, :"en-GB"])
      end
    end

    test "matches a desired root to the root in the supported locales" do
      for root <- ["und", "root", "UND"] do
        assert {:ok, :und, 0} = LanguageTag.best_match(root, [:en, :und])
      end
    end
  end

  describe "Localize.Locale.matched_locale_id_from/1" do
    test "is :und for the root however it is written" do
      for root <- @roots do
        assert {:ok, :und} = Localize.Locale.matched_locale_id_from(root)
      end
    end
  end

  # CLDR's root plural rules put every number in `other`; English's put 1 in
  # `one`, which a root asked for with extensions must not take.
  describe "plural rules" do
    test "a root asked for in any form takes the root's rules" do
      for root <- ["und", "root", "und-u-nu-latn"] do
        assert :other = Localize.Number.PluralRule.Cardinal.plural_rule(1, root)
        assert :other = Localize.Number.PluralRule.Ordinal.plural_rule(1, root)
      end
    end
  end
end
