defmodule Localize.LanguageTagTest do
  use ExUnit.Case, async: true

  doctest Localize.LanguageTag

  alias Localize.LanguageTag

  describe "parse/1 basic language tags" do
    test "parses simple language code" do
      assert {:ok, tag} = LanguageTag.parse("en")
      assert tag.language == :en
      assert tag.script == nil
      assert tag.territory == nil
      assert tag.language_variants == []
      assert tag.requested_locale_id == "en"
    end

    test "parses language with territory" do
      assert {:ok, tag} = LanguageTag.parse("en-US")
      assert tag.language == :en
      assert tag.territory == :US
      assert tag.script == nil
    end

    test "parses language with script" do
      assert {:ok, tag} = LanguageTag.parse("zh-Hans")
      assert tag.language == :zh
      assert tag.script == :Hans
    end

    test "parses language with script and territory" do
      assert {:ok, tag} = LanguageTag.parse("zh-Hans-CN")
      assert tag.language == :zh
      assert tag.script == :Hans
      assert tag.territory == :CN
    end

    test "parses three-letter language code" do
      assert {:ok, tag} = LanguageTag.parse("yue")
      assert tag.language == :yue
    end

    test "parses language with variant" do
      assert {:ok, tag} = LanguageTag.parse("sr-Cyrl-RS-fonipa")
      assert tag.language == :sr
      assert tag.script == :Cyrl
      assert tag.territory == :RS
      assert tag.language_variants == ["fonipa"]
    end

    test "case is normalised on parse" do
      assert {:ok, tag} = LanguageTag.parse("EN-us")
      assert tag.language == :en
      assert tag.territory == :US
    end

    test "parses UN M.49 numeric region code" do
      assert {:ok, tag} = LanguageTag.parse("es-419")
      assert tag.language == :es
      assert tag.territory == :"419"
    end
  end

  describe "parse/1 unicode locale extension (-u-)" do
    test "parses calendar extension" do
      assert {:ok, tag} = LanguageTag.parse("en-US-u-ca-gregory")
      assert tag.locale == %{"ca" => "gregory"}
    end

    test "parses multiple locale keywords" do
      assert {:ok, tag} = LanguageTag.parse("en-US-u-ca-gregory-nu-arab")
      assert tag.locale["ca"] == "gregory"
      assert tag.locale["nu"] == "arab"
    end

    test "parses collation extension" do
      assert {:ok, tag} = LanguageTag.parse("de-u-co-phonebk")
      assert tag.locale["co"] == "phonebk"
    end
  end

  describe "parse/1 transform extension (-t-)" do
    test "parses transform with language" do
      assert {:ok, tag} = LanguageTag.parse("de-DE-t-en-US")
      # The parser reads the source language into a parsed tag, asked with
      # the text the extension gave.
      assert %LanguageTag{language: :en, territory: :US, requested_locale_id: "en-US"} =
               tag.transform["language"]
    end

    test "parses transform with keywords" do
      assert {:ok, tag} = LanguageTag.parse("de-DE-t-en-US-h0-hybrid")
      assert tag.transform["h0"] == "hybrid"
      assert %LanguageTag{language: :en, requested_locale_id: "en-US"} = tag.transform["language"]
    end
  end

  describe "parse/1 private use" do
    test "parses private use tag" do
      assert {:ok, tag} = LanguageTag.parse("x-private")
      assert tag.private_use == ["private"]
    end

    test "parses private use with multiple subtags" do
      assert {:ok, tag} = LanguageTag.parse("en-US-x-custom-tag")
      assert tag.language == :en
      assert tag.territory == :US
      assert tag.private_use == ["custom", "tag"]
    end
  end

  describe "parse/1 error cases" do
    test "returns error for invalid tag" do
      assert {:error, %Localize.ParseError{}} =
               LanguageTag.parse("not-valid-!")
    end

    test "returns error for empty string" do
      assert {:error, _} = LanguageTag.parse("")
    end
  end

  describe "parse!/1" do
    test "returns struct on success" do
      tag = LanguageTag.parse!("en-US")
      assert tag.language == :en
      assert tag.territory == :US
    end

    test "raises on error" do
      assert_raise Localize.ParseError, fn ->
        LanguageTag.parse!("!!!")
      end
    end
  end

  describe "to_string/1 on parsed (uncanonicalized) tags" do
    test "produces core subtags for a simple tag" do
      {:ok, tag} = LanguageTag.parse("en-US")
      assert LanguageTag.to_string(tag) == "en-US"
    end

    test "produces core subtags with script" do
      {:ok, tag} = LanguageTag.parse("zh-Hans-CN")
      assert LanguageTag.to_string(tag) == "zh-Hans-CN"
    end

    test "includes extensions from raw maps" do
      {:ok, tag} = LanguageTag.parse("en-US-u-ca-gregory-nu-arab")
      result = LanguageTag.to_string(tag)
      assert result =~ "en-US"
      assert result =~ "u-"
      assert result =~ "ca-gregory"
      assert result =~ "nu-arab"
    end
  end

  describe "canonicalize/1" do
    test "populates canonical_locale_id" do
      {:ok, tag} = LanguageTag.parse("en-US")
      assert tag.canonical_locale_id == nil

      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en-US"
    end

    test "sorts variants alphabetically" do
      {:ok, tag} = LanguageTag.parse("en-scouse-fonipa")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en-fonipa-scouse"
      assert canonical.language_variants == ["fonipa", "scouse"]
    end

    test "sorts u-extension keys alphabetically" do
      {:ok, tag} = LanguageTag.parse("en-US-u-nu-arab-ca-gregory")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en-US-u-ca-gregory-nu-arab"
    end

    test "sorts extensions by singleton: t before u" do
      {:ok, tag} = LanguageTag.parse("en-US-u-ca-gregory-t-de")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en-US-t-de-u-ca-gregory"
    end

    test "canonicalizes transform extension with language" do
      {:ok, tag} = LanguageTag.parse("de-DE-t-en-US-h0-hybrid")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "de-DE-t-en-us-h0-hybrid"
    end

    test "preserves script in title case" do
      {:ok, tag} = LanguageTag.parse("zh-hans-cn")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "zh-Hans-CN"
    end

    test "preserves territory in uppercase" do
      {:ok, tag} = LanguageTag.parse("en-us")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en-US"
    end

    test "language is lowercase" do
      {:ok, tag} = LanguageTag.parse("EN")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en"
    end

    test "preserves private use" do
      {:ok, tag} = LanguageTag.parse("en-x-custom-tag")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "en-x-custom-tag"
    end

    test "preserves UN M.49 region code" do
      {:ok, tag} = LanguageTag.parse("es-419")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.canonical_locale_id == "es-419"
    end

    test "to_string returns cached canonical name" do
      {:ok, tag} = LanguageTag.parse("en-US-u-nu-arab-ca-gregory")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert LanguageTag.to_string(canonical) == canonical.canonical_locale_id
    end
  end

  describe "canonicalize!/1" do
    test "returns canonicalized tag directly" do
      {:ok, tag} = LanguageTag.parse("en-US")
      canonical = LanguageTag.canonicalize!(tag)
      assert canonical.canonical_locale_id == "en-US"
    end
  end

  describe "requested_subtags/1" do
    # Expected values are the subtags of each request as TR35 canonicalizes
    # it: `iw` is the deprecated code for `he`, and `sh` is `sr-Latn`.
    test "reads the request, not the maximized fields" do
      for {locale, requested} <- [
            {"fr-CA", {:fr, nil, :CA, []}},
            {"zh-TW", {:zh, nil, :TW, []}},
            {"sh", {:sr, :Latn, nil, []}},
            {"und", {:und, nil, nil, []}},
            {"en-US-u-ca-buddhist", {:en, nil, :US, []}},
            {"be-Cyrl-BY-tarask", {:be, :Cyrl, :BY, ["tarask"]}}
          ] do
        {:ok, tag} = Localize.validate_locale(locale)
        assert {locale, LanguageTag.requested_subtags(tag)} == {locale, {:ok, requested}}
      end
    end

    test "reads a parsed tag's own subtags" do
      {:ok, parsed} = LanguageTag.parse("fr-CA")
      assert LanguageTag.requested_subtags(parsed) == {:ok, {:fr, nil, :CA, []}}
    end

    test "is an error for a struct that carries no locale identifier" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               LanguageTag.requested_subtags(struct!(LanguageTag, language: :en))

      assert {:error, %Localize.InvalidLocaleError{}} = LanguageTag.requested_subtags(:en)
    end
  end

  describe "new/1" do
    test "fully resolves a simple language tag" do
      {:ok, tag} = LanguageTag.new("en")
      assert tag.language == :en
      assert tag.script == :Latn
      assert tag.territory == :US
      assert tag.canonical_locale_id == "en"
      assert tag.resolved_locale_id == :en
      # Choosing the configured locale is `Localize.validate_locale/1`'s.
      assert is_nil(tag.matched_locale_id)
    end

    test "fully resolves a language with territory" do
      {:ok, tag} = LanguageTag.new("zh-TW")
      assert tag.language == :zh
      assert tag.script == :Hant
      assert tag.territory == :TW
      # canonical_locale_id preserves the caller's explicit subtags in
      # canonical syntax; the fields carry the maximized resolution.
      assert tag.canonical_locale_id == "zh-TW"
      assert tag.resolved_locale_id == :"zh-Hant"
    end

    test "resolves a CLDR locale to itself" do
      {:ok, tag} = LanguageTag.new("en-AU")
      assert tag.resolved_locale_id == :"en-AU"
    end

    test "resolves deprecated locale to cldr name" do
      {:ok, tag} = LanguageTag.new("iw")
      assert tag.language == :he
      assert tag.resolved_locale_id == :he
    end

    # TR35's resource-bundle lookup, as ICU's `ures_open` does it: the
    # locale without a script likely subtags imply, a `lang-Region` read as
    # its likely `lang-Script-Region`, then its parents.
    test "resolves a locale to the first CLDR locale it inherits from" do
      for {locale_id, expected} <- [
            {"pt-BR", :pt},
            {"fr-Latn", :fr},
            {"fr-Latn-FR", :fr},
            {"ar-Arab-EG", :"ar-EG"},
            {"zh-Hant-TW", :"zh-Hant"},
            {"zh-TW", :"zh-Hant"},
            {"sr-Cyrl-RS", :"sr-Cyrl"},
            {"sr-ME", :"sr-Latn-ME"},
            {"en-QA", :en},
            {"pt-CG", :pt},
            {"gsw-LU", :gsw},
            {"ff-NG", :"ff-Latn-NG"}
          ] do
        assert {:ok, %LanguageTag{resolved_locale_id: ^expected}} = LanguageTag.new(locale_id),
               "#{locale_id} did not resolve to #{expected}"
      end
    end

    # Matching chose another script's data (`ru-Latn` gave `ru`), a sibling
    # (`en-QA` gave `en-GB`) or another language (`gsw-LU` gave `de-LU`).
    test "gives the root for a script CLDR has no locale for, never another script's data" do
      for locale_id <- ["ru-Latn", "el-Latn", "uk-Latn", "en-Cyrl", "ja-Latn", "sa-Latn"] do
        assert {:ok, %LanguageTag{resolved_locale_id: :und}} = LanguageTag.new(locale_id),
               locale_id
      end
    end

    test "keeps a variant the caller names with explicit script and territory" do
      # The matcher ignores variants and gave `be` and `el`.
      assert {:ok, %LanguageTag{resolved_locale_id: :"be-tarask"}} =
               LanguageTag.new("be-Cyrl-BY-tarask")

      assert {:ok, %LanguageTag{resolved_locale_id: :"el-polyton"}} =
               LanguageTag.new("el-Grek-GR-polyton")
    end

    test "fully resolves with extensions" do
      {:ok, tag} = LanguageTag.new("en-US-u-ca-gregory")
      assert tag.language == :en
      assert tag.script == :Latn
      assert tag.territory == :US
      assert tag.canonical_locale_id == "en-US-u-ca-gregory"
      assert tag.resolved_locale_id == :en
    end

    # Extensions choose preferences, not the locale whose data is used, as
    # ICU reads "root@numbers=latn" as the root locale.
    test "takes the data of the same locale without its extensions" do
      for {locale_id, resolved_locale_id} <- [
            {"und", :und},
            {"und-u-nu-latn", :und},
            {"und-u-nu-arab", :und},
            {"UND-u-ca-gregory", :und},
            {"und-x-private", :und},
            {"und-TW", :"zh-Hant"},
            {"de-CH-u-nu-latn", :"de-CH"},
            {"zh-Hant-TW-u-nu-hanidec", :"zh-Hant"}
          ] do
        assert {:ok, %LanguageTag{resolved_locale_id: ^resolved_locale_id}} =
                 LanguageTag.new(locale_id),
               locale_id
      end
    end

    test "accepts a -u-rg- subdivision region override without corrupting it" do
      # A subdivision override (gbeng = GB-ENG) must not have the region
      # filler "zzzz" appended, which would produce an unresolvable value.
      {:ok, tag} = LanguageTag.new("en-u-rg-gbeng")
      assert tag.canonical_locale_id == "en-u-rg-gbeng"

      # The 2-letter region override form still round-trips with the filler.
      {:ok, region} = LanguageTag.new("en-u-rg-uszzzz")
      assert region.canonical_locale_id == "en-u-rg-uszzzz"
    end

    test "preserves requested_locale_id" do
      {:ok, tag} = LanguageTag.new("EN-us")
      assert tag.requested_locale_id == "EN-us"
    end

    test "returns error for invalid input" do
      assert {:error, _} = LanguageTag.new("!!!")
    end
  end

  describe "new!/1" do
    test "returns resolved tag directly" do
      tag = LanguageTag.new!("en")
      assert tag.language == :en
      assert tag.script == :Latn
      assert tag.territory == :US
    end

    test "raises on invalid input" do
      assert_raise Localize.ParseError, fn ->
        LanguageTag.new!("!!!")
      end
    end
  end

  describe "add_likely_subtags/1" do
    test "populates missing script and territory" do
      {:ok, tag} = LanguageTag.parse("en")
      {:ok, max} = LanguageTag.add_likely_subtags(tag)
      assert max.language == :en
      assert max.script == :Latn
      assert max.territory == :US
    end

    test "populates missing script" do
      {:ok, tag} = LanguageTag.parse("zh-TW")
      {:ok, max} = LanguageTag.add_likely_subtags(tag)
      assert max.script == :Hant
    end

    test "does not overwrite existing fields" do
      {:ok, tag} = LanguageTag.parse("zh-Hans-CN")
      {:ok, max} = LanguageTag.add_likely_subtags(tag)
      assert max.language == :zh
      assert max.script == :Hans
      assert max.territory == :CN
    end
  end

  describe "remove_likely_subtags/1" do
    test "returns struct with all fields populated" do
      {:ok, tag} = LanguageTag.parse("en-Latn-US")
      {:ok, min} = LanguageTag.remove_likely_subtags(tag)
      assert min.language == :en
      assert min.script == :Latn
      assert min.territory == :US
      assert min.canonical_locale_id == "en"
    end

    test "favor script keeps script when ambiguous" do
      {:ok, tag} = LanguageTag.parse("zh-Hant-TW")
      {:ok, min} = LanguageTag.remove_likely_subtags(tag)
      assert min.canonical_locale_id == "zh-Hant"
      # Struct still has all fields
      assert min.script == :Hant
      assert min.territory == :TW
    end
  end

  describe "alias resolution in canonicalize/1" do
    test "resolves deprecated language code iw to he" do
      {:ok, tag} = LanguageTag.parse("iw")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.language == :he
    end

    test "resolves deprecated language code in to id" do
      {:ok, tag} = LanguageTag.parse("in")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.language == :id
    end

    test "resolves deprecated language code mo to ro" do
      {:ok, tag} = LanguageTag.parse("mo")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.language == :ro
    end

    test "resolves sh to sr-Latn (language alias carries script)" do
      {:ok, tag} = LanguageTag.parse("sh")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.language == :sr
      assert canonical.script == :Latn
    end

    test "language alias does not overwrite existing script" do
      {:ok, tag} = LanguageTag.parse("sh-Cyrl")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.language == :sr
      assert canonical.script == :Cyrl
    end

    test "resolves deprecated region code" do
      {:ok, tag} = LanguageTag.parse("de-DD")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.territory == :DE
    end

    test "resolves deprecated script code" do
      {:ok, tag} = LanguageTag.parse("en-Qaai")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert canonical.script == :Zinh
    end

    test "resolves deprecated variant" do
      {:ok, tag} = LanguageTag.parse("ja-Latn-heploc")
      {:ok, canonical} = LanguageTag.canonicalize(tag)
      assert "alalc97" in canonical.language_variants
    end

    # TR35 Annex C: "Use the bcp47 data to replace keys, types, tfields,
    # and tvalues by their canonical forms", and "Remove any uvalue (aka
    # type) equal to 'true'". Expected names from TR35's examples and
    # ICU 79's UTS #35 canonicalization.
    test "replaces a -u- type alias by its type" do
      for {locale, expected} <- [
            {"en-u-ms-imperial", "en-u-ms-uksystem"},
            {"en-u-ks-primary", "en-u-ks-level1"},
            {"en-u-ca-ethiopic-amete-alem", "en-u-ca-ethioaa"},
            {"en-u-kb-yes", "en-u-kb"}
          ] do
        {:ok, tag} = LanguageTag.new(locale)
        assert {locale, tag.canonical_locale_id} == {locale, expected}
      end

      {:ok, alias_tag} = Localize.validate_locale("en-u-ms-imperial")
      {:ok, type_tag} = Localize.validate_locale("en-u-ms-uksystem")
      assert alias_tag.locale == type_tag.locale
    end

    test "refuses a -u- type alias that is not a well-formed type" do
      for locale <- ["en-u-ca-gregorian", "en-u-co-phonebook", "en-u-kn-no"] do
        assert {:error, _exception} = LanguageTag.new(locale)
      end
    end

    # TR35 Annex C: a subdivision alias in an `rg` or `sd` value is replaced,
    # with `zzzz` after a region. Expected names from TR35's example and
    # ICU 79.
    test "replaces a subdivision alias in -u-rg and -u-sd" do
      for {locale, expected} <- [
            {"en-u-rg-fi01", "en-u-rg-axzzzz"},
            {"en-u-sd-fi01", "en-u-sd-axzzzz"},
            {"en-u-sd-cn11", "en-u-sd-cnbj"},
            {"en-u-rg-lud", "en-u-rg-lucl"},
            {"en-u-sd-usca", "en-u-sd-usca"}
          ] do
        {:ok, tag} = LanguageTag.new(locale)
        assert {locale, tag.canonical_locale_id} == {locale, expected}
      end

      {:ok, tag} = Localize.validate_locale("en-u-rg-fi01")
      assert tag.locale.rg == :AX
      assert Localize.Territory.territory_from_locale(tag) == {:ok, :AX}
    end

    # CLDR 49 replaces `cn15` and `cz611` by codes that are not subdivisions
    # (cldr_issues/subdivision-alias-replacements-not-valid.md).
    test "keeps a subdivision whose alias names no valid subdivision" do
      {:ok, tag} = LanguageTag.new("en-u-sd-cn15")
      assert tag.canonical_locale_id == "en-u-sd-cn15"
    end

    test "removes a -u- value true from the canonical name" do
      for {locale, expected} <- [
            {"en-u-nu-thai-ca-buddhist-kk-true", "en-u-ca-buddhist-kk-nu-thai"},
            {"en-u-kn-true", "en-u-kn"},
            {"en-u-kn", "en-u-kn"},
            {"en-u-kn-false", "en-u-kn-false"},
            {"en-US-POSIX-u-kn-true", "en-US-u-kn-va-posix"}
          ] do
        {:ok, tag} = LanguageTag.new(locale)
        assert {locale, tag.canonical_locale_id} == {locale, expected}
      end

      {:ok, tag} = Localize.validate_locale("en-u-kn-true")
      assert tag.locale.kn == :yes
    end

    # TR35 Legacy Variants: `en_US_POSIX` is `en-US-u-va-posix`.
    test "converts the legacy POSIX variant to -u-va-posix" do
      for locale <- ["en-US-POSIX", "en_US_POSIX", "en-us-posix"] do
        {:ok, tag} = LanguageTag.new(locale)
        assert [] = tag.language_variants
        assert tag.locale.va == :posix
        assert tag.canonical_locale_id == "en-US-u-va-posix"
      end
    end

    test "keeps the other keywords beside a converted POSIX variant" do
      for locale <- ["en-US-POSIX-u-kn-true", "en-US-POSIX-u-kn-va-posix"] do
        {:ok, tag} = LanguageTag.new(locale)
        assert [] = tag.language_variants
        assert tag.locale.va == :posix
        assert tag.locale.kn == :yes
      end
    end

    test "aliases resolved via new/1 pipeline" do
      {:ok, tag} = LanguageTag.new("iw")
      assert tag.language == :he
      assert tag.script == :Hebr
      assert tag.territory == :IL
    end
  end

  describe "match_distance/2" do
    test "identical locales have zero distance" do
      assert Localize.LanguageTag.match_distance("en", "en") == 0
    end

    test "same language different territory" do
      assert Localize.LanguageTag.match_distance("en-AU", "en-GB") == 3
    end

    test "same language with territory vs without" do
      assert Localize.LanguageTag.match_distance("en-AU", "en") == 5
    end

    test "closely related languages" do
      assert Localize.LanguageTag.match_distance("nb", "no") == 1
    end

    test "one-way dialect match" do
      distance = Localize.LanguageTag.match_distance("gsw", "de")
      assert distance <= 10
    end

    test "completely different languages have high distance" do
      distance = Localize.LanguageTag.match_distance("en", "zh-Hans")
      assert distance > 100
    end
  end

  describe "struct fields" do
    test "fields are atoms" do
      {:ok, tag} = LanguageTag.parse("en-Latn-US")
      assert is_atom(tag.language)
      assert is_atom(tag.script)
      assert is_atom(tag.territory)
    end

    test "partially populated struct has correct defaults" do
      {:ok, tag} = LanguageTag.parse("en")
      assert tag.language_subtags == []
      assert tag.locale == %{}
      assert tag.transform == %{}
      assert tag.extensions == %{}
      assert tag.private_use == []
      assert tag.canonical_locale_id == nil
      assert is_nil(tag.matched_locale_id)
    end

    test "requested_locale_id preserves original input" do
      {:ok, tag} = LanguageTag.parse("EN-us")
      assert tag.requested_locale_id == "EN-us"
    end
  end

  describe "input length cap" do
    test "rejects oversized input without invoking the grammar" do
      cap = LanguageTag.max_locale_id_bytes()
      huge = String.duplicate("a", cap + 1)

      assert {:error, %Localize.InvalidLocaleError{locale_id: msg}} =
               LanguageTag.parse(huge)

      assert msg =~ "exceeds"
    end

    test "input at the cap is not rejected by the length guard" do
      cap = LanguageTag.max_locale_id_bytes()
      # At-cap input. Grammar may accept or reject; the important
      # assertion is that we don't see the cap-rejection error.
      at_cap = String.duplicate("a", cap)

      case LanguageTag.parse(at_cap) do
        {:ok, _} -> :ok
        {:error, %Localize.InvalidLocaleError{locale_id: msg}} -> refute msg =~ "exceeds"
        {:error, _} -> :ok
      end
    end
  end
end

defmodule Localize.LanguageTag.SubtagsAndSegmentsTest do
  use ExUnit.Case, async: true

  alias Localize.LanguageTag

  describe "Localize.validate_locale/1 with subtags" do
    test "resolves subtags as the same locale's text resolves" do
      for {subtags, text} <- [
            {{:und, nil, :BR, []}, "und-BR"},
            {{:und, nil, :JP, []}, "und-JP"},
            {{:und, nil, :"419", []}, "und-419"},
            {{:sr, :Latn, nil, []}, "sr-Latn"},
            {{:zh, :Hant, :TW, []}, "zh-Hant-TW"},
            {{:de, nil, :CH, ["1901"]}, "de-CH-1901"},
            {{:und, nil, nil, []}, "und"}
          ] do
        assert {:ok, from_subtags} = Localize.validate_locale(subtags)
        assert {:ok, from_text} = Localize.validate_locale(text)
        assert from_subtags.matched_locale_id == from_text.matched_locale_id
        assert from_subtags.resolved_locale_id == from_text.resolved_locale_id
        assert from_subtags.canonical_locale_id == from_text.canonical_locale_id
      end
    end

    test "refuses anything but one valid subtag in each place" do
      for subtags <- [
            {:xyzzy, nil, nil, []},
            {:"en us", nil, nil, []},
            {:"en-US", nil, nil, []},
            {:en, :Latn, :ZZZZ, []},
            {:en, nil, :"US-x-foo", []},
            {:en, nil, nil, ["!!"]},
            {:en, nil, nil, ["POSIX"]},
            {:en, nil, nil, [<<0xFF>>]},
            {:en, nil, nil, [:posix]},
            {:en, "Latn", nil, []},
            {:EN, nil, :br, []},
            {:"", nil, nil, []},
            {nil, nil, :US, []},
            {true, nil, nil, []},
            {:en, nil, :US},
            {:en, nil, :US, nil}
          ] do
        assert {:error, %Localize.InvalidLocaleError{}} = Localize.validate_locale(subtags)
      end
    end
  end

  describe "url_segment/2" do
    test "writes each part of a validated locale in lower case" do
      assert LanguageTag.url_segment("zh-Hant") == {:ok, "zh-hant"}
      assert LanguageTag.url_segment(:"zh-Hant") == {:ok, "zh-hant"}
      assert LanguageTag.url_segment("zh-Hant-HK", :matched_locale_id) == {:ok, "zh-hant-hk"}
      assert LanguageTag.url_segment("en-US", :territory) == {:ok, "us"}
      assert LanguageTag.url_segment("es-419", :territory) == {:ok, "419"}
      assert LanguageTag.url_segment("sr-Latn", :script) == {:ok, "latn"}
      assert LanguageTag.url_segment("fr", :language) == {:ok, "fr"}
    end

    test "takes a validated tag" do
      {:ok, tag} = Localize.validate_locale("pt-BR")
      assert LanguageTag.url_segment(tag) == {:ok, "pt-br"}
      assert LanguageTag.url_segment(tag, :territory) == {:ok, "br"}
    end

    test "refuses an invalid locale or part" do
      assert {:error, %Localize.InvalidLocaleError{}} = LanguageTag.url_segment("xyzzy")
      assert {:error, %Localize.InvalidLocaleError{}} = LanguageTag.url_segment(nil, :language)
      assert {:error, %Localize.InvalidLocaleError{}} = LanguageTag.url_segment("", :language)

      assert {:error, %Localize.InvalidValueError{}} = LanguageTag.url_segment("en", :bogus)
      assert {:error, %Localize.InvalidValueError{}} = LanguageTag.url_segment("en", "territory")
    end
  end

  describe "functions that take a parsed tag" do
    test "a locale string or other value is the wrong argument, not an invalid locale" do
      for value <- ["en", :en, nil] do
        for result <- [
              LanguageTag.to_string(value),
              LanguageTag.canonicalize(value),
              LanguageTag.add_likely_subtags(value),
              LanguageTag.remove_likely_subtags(value, [])
            ] do
          assert {:error,
                  %Localize.InvalidValueError{
                    value: ^value,
                    expected: "a %Localize.LanguageTag{}"
                  }} =
                   result
        end
      end
    end
  end
end
