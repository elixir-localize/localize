defmodule Localize.Locale.DisplayNamesBySubtagsTest do
  @moduledoc """
  Language display names are found by a tag's subtags, never by text built
  from them. The expected names are CLDR's own, from `common/main/en.xml`:
  `en_GB` "British English" (short "UK English"), `es_419` "Latin American
  Spanish", `zh_Hant` "Traditional Chinese" (long "Traditional Mandarin
  Chinese"), `nds_NL` "Low Saxon", `fr_CA` "Canadian French" and `de_CH`
  "Swiss High German".

  """

  use ExUnit.Case, async: true

  @names [
    {"en-GB", "British English"},
    {"es-419", "Latin American Spanish"},
    {"zh-Hant", "Traditional Chinese"},
    {"nds-NL", "Low Saxon"},
    {"fr-CA", "Canadian French"},
    {"de-CH", "Swiss High German"}
  ]

  describe "Localize.Language.display_name/2" do
    test "finds a compound code's name by its subtags" do
      for {locale, name} <- @names do
        assert {:ok, ^name} = Localize.Language.display_name(locale, locale: :en)
      end
    end

    test "however the locale is written" do
      assert {:ok, "British English"} = Localize.Language.display_name("en_GB", locale: :en)
      assert {:ok, "Traditional Chinese"} = Localize.Language.display_name("ZH-hant", locale: :en)
    end

    test "with a style, falling back to the standard name" do
      assert {:ok, "UK English"} =
               Localize.Language.display_name("en-GB", locale: :en, style: :short)

      assert {:ok, "Traditional Mandarin Chinese"} =
               Localize.Language.display_name("zh-Hant", locale: :en, style: :long)

      assert {:ok, "Low Saxon"} =
               Localize.Language.display_name("nds-NL", locale: :en, style: :short)
    end
  end

  describe "Localize.Locale.LocaleDisplay.display_name/2 in dialect mode" do
    test "names a compound code by its subtags" do
      for {locale, name} <- @names do
        assert {:ok, ^name} =
                 Localize.Locale.LocaleDisplay.display_name(locale,
                   locale: :en,
                   language_display: :dialect
                 )
      end
    end

    test "names a -t- language by its subtags" do
      assert {:ok, "Japanese (Transform: Canadian French)"} =
               Localize.Locale.LocaleDisplay.display_name("ja-t-fr-ca",
                 locale: :en,
                 language_display: :dialect
               )

      assert {:ok, "Japanese (Transform: Traditional Chinese, Taiwan)"} =
               Localize.Locale.LocaleDisplay.display_name("ja-t-zh-hant-tw",
                 locale: :en,
                 language_display: :dialect
               )
    end
  end
end
