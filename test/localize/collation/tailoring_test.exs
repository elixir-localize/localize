defmodule Localize.Collation.TailoringTest do
  use ExUnit.Case, async: true

  doctest Localize.Collation.Tailoring
  doctest Localize.Collation.Tailoring.LocaleDefaults
  doctest Localize.Collation.Tailoring.Rules

  # ===================================================================
  # Rule Parser Unit Tests
  # ===================================================================

  describe "parse_rules/1" do
    test "parses simple primary tailoring" do
      ops = Localize.Collation.Tailoring.parse_rules("&N<ñ<<<Ñ")
      # Targets are NFD: ñ = n(110) + combining tilde(771)
      assert [{:reset, [?N]}, {:primary, [110, 771]}, {:tertiary, [78, 771]}] = ops
    end

    test "parses secondary tailoring" do
      ops = Localize.Collation.Tailoring.parse_rules("&AE<<ä<<<Ä")
      # Targets are NFD: ä = a(97) + combining diaeresis(776)
      assert [{:reset, [?A, ?E]}, {:secondary, [97, 776]}, {:tertiary, [65, 776]}] = ops
    end

    test "parses multi-character contraction" do
      ops = Localize.Collation.Tailoring.parse_rules("&C<ch<<<Ch<<<CH")

      assert [
               {:reset, [?C]},
               {:primary, [?c, ?h]},
               {:tertiary, [?C, ?h]},
               {:tertiary, [?C, ?H]}
             ] = ops
    end

    test "parses option override" do
      ops = Localize.Collation.Tailoring.parse_rules("[caseFirst upper]")
      assert [{:option, :case_first, :upper}] = ops
    end

    test "parses before reset" do
      ops = Localize.Collation.Tailoring.parse_rules("&[before 1]ǀ<æ<<<Æ")

      assert [
               {:reset_before, 1, [?ǀ]},
               {:primary, [?æ]},
               {:tertiary, [?Æ]}
             ] = ops
    end

    test "parses multiple lines" do
      rules = "&N<ñ<<<Ñ\n&C<ch<<<Ch<<<CH"
      ops = Localize.Collation.Tailoring.parse_rules(rules)
      assert Enum.count(ops) == 7
    end

    test "parses star syntax with a positional anchor" do
      ops = Localize.Collation.Tailoring.parse_rules("&[last regular]<*abc")

      assert [
               {:reset_special, _},
               {:primary, ~c"a"},
               {:primary, ~c"b"},
               {:primary, ~c"c"}
             ] = ops
    end

    test "parses secondary and tertiary star syntax" do
      assert [{:reset, ~c"a"}, {:secondary, ~c"x"}, {:secondary, ~c"y"}] =
               Localize.Collation.Tailoring.parse_rules("&a<<*xy")

      assert [{:reset, ~c"a"}, {:tertiary, ~c"x"}, {:tertiary, ~c"y"}] =
               Localize.Collation.Tailoring.parse_rules("&a<<<*xy")
    end

    test "parses identical (=) rules" do
      assert [{:reset, ~c"a"}, {:identical, ~c"b"}] =
               Localize.Collation.Tailoring.parse_rules("&a=b")
    end

    test "parses expansion rules with slash syntax" do
      assert [{:reset, ~c"x"}, {:primary, ~c"y", ~c"e"}] =
               Localize.Collation.Tailoring.parse_rules("&x<y/e")
    end

    test "parses quaternary relations and their starred form" do
      assert [{:reset, ~c"a"}, {:quaternary, ~c"b"}] =
               Localize.Collation.Tailoring.parse_rules("&a<<<<b")

      assert [{:reset, ~c"k"}, {:quaternary, ~c"q"}, {:quaternary, ~c"Q"}] =
               Localize.Collation.Tailoring.parse_rules("&k<<<<*qQ")
    end

    test "parses the starred identical relation" do
      assert [{:reset, ~c"v"}, {:identical, ~c"V"}, {:identical, ~c"w"}, {:identical, ~c"W"}] =
               Localize.Collation.Tailoring.parse_rules("&v=*VwW")
    end

    test "expands code point ranges in starred relations" do
      assert [{:reset, ~c"a"} | relations] =
               Localize.Collation.Tailoring.parse_rules("&a<*bcd-gp-s")

      assert Enum.map(relations, fn {:primary, [codepoint]} -> codepoint end) == ~c"bcdefgpqrs"
    end

    test "reads quoted text as literal characters" do
      assert [{:reset, ~c"="}, {:primary, [?=, 0x0338]}] =
               Localize.Collation.Tailoring.parse_rules("&'='<'≠'")

      assert [{:reset, [0x20]}, {:primary, [0x20, 0x2F]}] =
               Localize.Collation.Tailoring.parse_rules("&' '<' /'")
    end

    test "reads two adjacent apostrophes as one apostrophe, quoted or not" do
      assert [{:reset, ~c"C"}, {:primary, ~c"c'h"}] =
               Localize.Collation.Tailoring.parse_rules("&C<c''h")

      assert [{:reset, ~c"a"}, {:primary, ~c"'b"}] =
               Localize.Collation.Tailoring.parse_rules("&a<'''b'")
    end

    test "reads a quoted range bound in a starred relation" do
      assert [{:reset, ~c"A"} | relations] =
               Localize.Collation.Tailoring.parse_rules("&A<*' '-'/'")

      assert Enum.map(relations, fn {:primary, [codepoint]} -> codepoint end) ==
               Enum.to_list(0x20..0x2F)
    end

    test "ignores unquoted white space between tokens" do
      assert [{:reset, ~c"a"}, {:primary, ~c"b"}, {:tertiary, ~c"B"}] =
               Localize.Collation.Tailoring.parse_rules("& a < b <<< B")
    end

    test "parses a prefix before a relation string, decomposed" do
      assert [{:reset_before, 3, ~c"ぁ"}, {:prefix, ~c"ぁ", :tertiary, ~c"ー", nil}] =
               Localize.Collation.Tailoring.parse_rules("&[before 3]ぁ<<<ぁ|ー")

      assert [{:reset, ~c"う"}, {:prefix, ~c"う", :tertiary, [0x309D, 0x3099], [0x3099]}] =
               Localize.Collation.Tailoring.parse_rules("&う<<<う|ゞ/゙")
    end

    test "parses before resets at levels 2 and 3" do
      assert [{:reset_before, 2, ~c"a"}, {:secondary, _}] =
               Localize.Collation.Tailoring.parse_rules("&[before 2]a<<x")

      assert [{:reset_before, 3, ~c"a"}, {:tertiary, _}] =
               Localize.Collation.Tailoring.parse_rules("&[before 3]a<<<x")
    end

    test "parses strength option directives" do
      assert [{:option, :strength, :primary}] =
               Localize.Collation.Tailoring.parse_rules("[strength 1]")

      assert [{:option, :strength, :secondary}] =
               Localize.Collation.Tailoring.parse_rules("[strength 2]")

      assert [{:option, :strength, :quaternary}] =
               Localize.Collation.Tailoring.parse_rules("[strength 4]")

      assert [] = Localize.Collation.Tailoring.parse_rules("[strength 9]")
    end

    test "parses caseFirst variants" do
      assert [{:option, :case_first, :lower}] =
               Localize.Collation.Tailoring.parse_rules("[caseFirst lower]")

      assert [{:option, :case_first, false}] =
               Localize.Collation.Tailoring.parse_rules("[caseFirst off]")

      assert [] = Localize.Collation.Tailoring.parse_rules("[caseFirst sideways]")
    end

    test "parses the remaining boolean option directives" do
      assert [{:option, :case_level, true}] =
               Localize.Collation.Tailoring.parse_rules("[caseLevel on]")

      assert [{:option, :backwards, true}] =
               Localize.Collation.Tailoring.parse_rules("[backwards 2]")

      assert [{:option, :alternate, :shifted}] =
               Localize.Collation.Tailoring.parse_rules("[alternate shifted]")

      assert [{:option, :normalization, true}] =
               Localize.Collation.Tailoring.parse_rules("[normalization on]")
    end

    test "parses reorder option directives" do
      assert [{:option, :reorder, [:Grek, :latn]}] =
               Localize.Collation.Tailoring.parse_rules("[reorder Grek latn]")
    end

    test "parses suppressContractions with ranges and escapes" do
      assert [{:option, :suppress_contractions, ~c"abxyz"}] =
               Localize.Collation.Tailoring.parse_rules("[suppressContractions [ab x-z]]")

      assert [{:option, :suppress_contractions, [0x0041]}] =
               Localize.Collation.Tailoring.parse_rules("[suppressContractions [\\u0041]]")
    end

    test "malformed suppressContractions yields an empty character list" do
      assert [{:option, :suppress_contractions, []}] =
               Localize.Collation.Tailoring.parse_rules("[suppressContractions")
    end

    test "strips full-line and inline comments" do
      rules = """
      # a full-line comment
      &N<ñ # an inline comment
      """

      assert [{:reset, ~c"N"}, {:primary, [?n, 771]}] =
               Localize.Collation.Tailoring.parse_rules(rules)
    end

    test "joins continuation lines onto the previous rule" do
      rules = "&a<b\n<c"
      ops = Localize.Collation.Tailoring.parse_rules(rules)

      assert [{:reset, ~c"a"}, {:primary, ~c"b"}, {:primary, ~c"c"}] = ops
    end

    test "unknown directives produce no operations" do
      assert [] = Localize.Collation.Tailoring.parse_rules("[import und-u-co-search]")
    end

    test "a reset with no following rules produces only the reset" do
      assert [{:reset, ~c"a"}] = Localize.Collation.Tailoring.parse_rules("&a")
    end
  end

  # ===================================================================
  # Tailoring overlay unit tests
  # ===================================================================

  describe "get_tailoring/2" do
    setup do
      Localize.Collation.ensure_loaded()
      :ok
    end

    test "returns overlay for Spanish standard" do
      {overlay, options} = Localize.Collation.Tailoring.get_tailoring("es", :standard)
      assert is_map(overlay)
      assert map_size(overlay) > 0
      assert options == []
    end

    test "returns overlay with option overrides for Danish" do
      {overlay, options} = Localize.Collation.Tailoring.get_tailoring("da", :standard)
      assert is_map(overlay)
      assert options == [case_first: :upper]
    end

    test "returns overlay for German phonebook" do
      {overlay, options} = Localize.Collation.Tailoring.get_tailoring("de", :phonebook)
      assert is_map(overlay)
      assert options == []
      # Overlay keys are NFD: ä = {97, 776}, ö = {111, 776}, ü = {117, 776}
      assert Map.has_key?(overlay, {97, 776})
      assert Map.has_key?(overlay, {111, 776})
      assert Map.has_key?(overlay, {117, 776})
    end

    test "returns nil for unsupported locale" do
      assert nil == Localize.Collation.Tailoring.get_tailoring("en", :standard)
    end

    test "walks the parent chain to find a tailoring" do
      # nb (Norwegian Bokmål) has no tailoring of its own; its CLDR
      # parent chain reaches no, which does.
      assert {overlay, _options} = Localize.Collation.Tailoring.get_tailoring("nb", :standard)
      assert is_map(overlay)

      assert {parent_overlay, _} = Localize.Collation.Tailoring.get_tailoring("no", :standard)
      assert overlay == parent_overlay
    end

    test "falls back to the und tailoring for the search type" do
      assert {overlay, _options} = Localize.Collation.Tailoring.get_tailoring("en", :search)
      assert is_map(overlay)
      assert map_size(overlay) > 0
    end

    test "returns nil for a language with no tailoring anywhere in the chain" do
      assert nil == Localize.Collation.Tailoring.get_tailoring("zz", :standard)
    end

    test "returns nil for an invalid language identifier" do
      assert nil == Localize.Collation.Tailoring.get_tailoring("not a language!", :standard)
    end
  end

  describe "supported_locales/0" do
    test "lists available tailorings" do
      locales = Localize.Collation.Tailoring.supported_locales()
      assert {:es, :standard} in locales
      assert {:de, :phonebook} in locales
      assert {:sv, :standard} in locales
      assert {:"fr-CA", :standard} in locales
    end
  end

  # Expected orders are ICU 79's (CLDR 49), from a harness sorting with
  # `Collator::createInstance` at the strength and alternate setting named.
  describe "orderings of rules the TR35 syntax makes" do
    test "quaternary relations are equal at ja's own strength" do
      for {kana, katakana} <- [{"あ", "ア"}, {"ゝ", "ヽ"}, {"ゞ", "ヾ"}],
          alternate <- [:non_ignorable, :shifted] do
        assert Localize.Collation.compare(kana, katakana, locale: "ja", alternate: alternate) ==
                 :eq
      end
    end

    test "quaternary relations order at quaternary strength" do
      expected = ["ゝ", "ヽ", "ゞ", "ヾ", "あ", "ア"]

      for alternate <- [:non_ignorable, :shifted] do
        assert Localize.Collation.sort(Enum.reverse(expected),
                 locale: "ja",
                 strength: :quaternary,
                 alternate: alternate
               ) == expected
      end
    end

    test "a starred identical relation makes each character identical" do
      assert Localize.Collation.compare(" ", "\u3000", locale: "ja") == :eq
      assert Localize.Collation.compare(" ", "￣", locale: "ja") == :eq
    end

    test "a quoted reset in the search collations" do
      assert Localize.Collation.compare("=", "≠", locale: "de-u-co-search", strength: :primary) ==
               :lt
    end

    test "an escaped backslash is a backslash" do
      assert Localize.Collation.compare("\\", "＼", locale: "ja") == :eq
    end

    test "apostrophes in relation strings" do
      assert Localize.Collation.sort(["d", "c'h", "CH"], locale: "br") == ["CH", "c'h", "d"]
      assert Localize.Collation.compare("c'h", "cʼh", locale: "br") == :eq
      assert Localize.Collation.compare("c'h", "c’h", locale: "br") == :eq

      assert Localize.Collation.sort(["'y", "ʼy", "ƴ", "Y"], locale: "ha") == [
               "Y",
               "ƴ",
               "ʼy",
               "'y"
             ]

      assert Localize.Collation.compare("o'", "oʻ", locale: "uz") == :eq
      assert Localize.Collation.sort(["K'", "ĸ", "q", "K"], locale: "kl") == ["K", "q", "ĸ", "K'"]
    end
  end

  # TR35 Orderings: a tailored weight lies between its position's and the
  # next weight at its level. The expected values are ICU 79's.
  describe "tailored weights" do
    test "a primary relation sorts after every string its position begins" do
      assert Localize.Collation.sort(["ং", "ঔa", "ঔ"], locale: "bn-u-co-trad", strength: :primary) ==
               ["ঔ", "ঔa", "ং"]

      assert Localize.Collation.sort(["ٹ", "تھa", "تھ"], locale: "ur", strength: :primary) ==
               ["تھ", "تھa", "ٹ"]

      assert Localize.Collation.sort(["b", "Á", "A", "Áa"], locale: "is", strength: :primary) ==
               ["A", "Á", "Áa", "b"]
    end

    test "a secondary relation sorts between its position and the next secondary" do
      assert Localize.Collation.sort(["af", "ä", "ae"],
               locale: "de-u-co-phonebk",
               strength: :secondary
             ) == ["ae", "ä", "af"]

      assert Localize.Collation.compare("AE", "ä", locale: "de-u-co-phonebk") == :lt
    end

    test "a tertiary relation after a reset before a weight sorts below it" do
      assert Localize.Collation.compare("かゝ", "かか", locale: "ja") == :lt
      assert Localize.Collation.compare("かゝ", "カヽ", locale: "ja") == :eq
      assert Localize.Collation.compare("かー", "かぁ", locale: "ja") == :lt
    end

    test "a reset is mapped with the tailoring's own strings" do
      assert Localize.Collation.compare("ক", "ক্অ", locale: "bn-u-co-trad") == :eq
    end

    test "a collation with no tailoring writes weights alone" do
      assert Localize.Collation.sort_key("a", locale: "en", strength: :primary) ==
               Localize.Collation.sort_key("a", locale: "und", strength: :primary)

      assert byte_size(Localize.Collation.sort_key("a", locale: "en", strength: :primary)) == 2
    end
  end

  # TR35 Context Before. The expected values are ICU 79's.
  describe "prefix relations" do
    test "the length mark sorts as the vowel of the kana before it" do
      for {with_mark, with_vowel} <- [{"かー", "かあ"}, {"きー", "きい"}, {"ｶー", "ｶｱ"}] do
        assert Localize.Collation.compare(with_mark, with_vowel, locale: "ja", strength: :primary) ==
                 :eq
      end
    end

    test "a length mark with no kana before it keeps its own weight" do
      assert Localize.Collation.compare("ー", "あー", locale: "ja", strength: :primary) == :lt
    end

    test "an iteration mark sorts as the kana before it" do
      for {iterated, repeated} <- [{"かゝ", "かか"}, {"かゞ", "かが"}, {"ぐゞ", "ぐぐ"}] do
        assert Localize.Collation.compare(iterated, repeated, locale: "ja", strength: :primary) ==
                 :eq
      end
    end

    test "a voiced iteration mark differs at the secondary level" do
      assert Localize.Collation.compare("かゝ", "かゞ", locale: "ja", strength: :secondary) == :lt
      assert Localize.Collation.compare("きゝ", "きぎ", locale: "ja", strength: :secondary) == :lt
      assert Localize.Collation.compare("きゞ", "きぎ", locale: "ja", strength: :secondary) == :eq
    end

    test "a prefix relation at the quaternary level" do
      for {hiragana, katakana} <- [{"かー", "カー"}, {"ぐゞ", "グヾ"}] do
        assert Localize.Collation.compare(hiragana, katakana, locale: "ja") == :eq

        assert Localize.Collation.compare(hiragana, katakana, locale: "ja", strength: :quaternary) ==
                 :lt
      end
    end

    test "numeric collation reads prefixes too" do
      assert Localize.Collation.compare("かー2", "かあ10",
               locale: "ja",
               strength: :primary,
               numeric: true
             ) == :lt

      assert Localize.Collation.compare("かー10", "かあ10",
               locale: "ja",
               strength: :primary,
               numeric: true
             ) == :eq
    end
  end

  # The root's prefix mappings `L|·` and `l|·` (the Greek ano teleia
  # decomposes to the middle dot) make the dot after L or l a secondary
  # difference, for Catalan l·l. They are prefixes, not contractions, so
  # they apply after a tailored `ll` too. Expected orders from ICU 79.
  describe "root prefix mappings" do
    test "make the middle dot after l a secondary difference" do
      assert Localize.Collation.compare("l·l", "ll", strength: :primary) == :eq
      assert Localize.Collation.compare("l·l", "ll", strength: :primary) == :eq
      assert Localize.Collation.compare("ll", "l·l", strength: :secondary) == :lt

      assert Localize.Collation.sort(["lm", "l·l", "ab", "LL", "L·L", "a·b", "l·", "ll"]) ==
               ["a·b", "ab", "l·", "ll", "LL", "l·l", "L·L", "lm"]
    end

    test "leave the middle dot after another letter its own weight" do
      assert Localize.Collation.compare("a·b", "ab", strength: :primary) == :lt
    end

    test "apply after a tailored ll" do
      assert Localize.Collation.compare("Ll·", "ll", locale: "es-u-co-trad", strength: :primary) ==
               :eq

      assert Localize.Collation.sort(["lz", "ll·a", "lla", "Ll·", "ll", "lb", "m"],
               locale: "es-u-co-trad"
             ) ==
               ["lb", "lz", "ll", "Ll·", "lla", "ll·a", "m"]

      assert Localize.Collation.sort(["lly", "ll·y", "llz", "ly"], locale: "cy") ==
               ["ly", "lly", "ll·y", "llz"]

      assert Localize.Collation.sort(["lla", "ll·a", "lz", "Lla"], locale: "sq") ==
               ["lz", "lla", "Lla", "ll·a"]
    end

    test "leave Catalan's tailored l·l as the tailoring places it" do
      assert Localize.Collation.sort(["colla", "col·la", "coll", "colm", "Col·la"], locale: "ca") ==
               ["coll", "colla", "col·la", "Col·la", "colm"]
    end

    test "apply in numeric collation" do
      assert Localize.Collation.compare("l·l10", "ll10", strength: :primary, numeric: true) == :eq
    end
  end

  # Expected orders from ICU 79, which follows TR35 Case Parameters here.
  describe "case values" do
    test "a tailored string takes the case of its root elements, not of its position" do
      assert Localize.Collation.sort(~w(be bđ bĐ bd bD), locale: "da") ==
               ~w(bD bd bĐ bđ be)

      assert Localize.Collation.sort(~w(i ħ Ħ c C ċ Ċ), locale: "mt") ==
               ~w(Ċ ċ C c Ħ ħ i)
    end

    test "a tailored string whose last element stands for several root elements of both cases is mixed" do
      assert Localize.Collation.sort(~w(ccs Ccs CCS cs Cs CS), locale: "hu-u-kf-upper") ==
               ~w(CS Cs cs CCS Ccs ccs)

      assert Localize.Collation.sort(~w(CCS Ccs ccs CS Cs cs), locale: "hu") ==
               ~w(cs Cs CS ccs Ccs CCS)
    end

    test "untailored case values come from TR35's list of upper case tertiary weights" do
      assert Localize.Collation.sort(~w(ｧ ァ ぁ ｱ ア あ), locale: "en-u-kf-upper") ==
               ~w(あ ア ｱ ぁ ァ ｧ)

      assert Localize.Collation.sort(~w(ß ẞ ss Ss SS), locale: "en-u-kf-upper") ==
               ~w(SS Ss ss ẞ ß)

      assert Localize.Collation.sort(~w(Ⓐ Ａ A ⓐ ａ a), locale: "en-u-kf-lower") ==
               ~w(a ａ ⓐ A Ａ Ⓐ)
    end

    test "the case level ignores accents at primary strength and follows them at secondary" do
      assert Localize.Collation.compare("á", "a", locale: "en-u-kc", strength: :primary) == :eq
      assert Localize.Collation.compare("A", "á", locale: "en-u-kc", strength: :primary) == :gt

      assert Localize.Collation.sort(~w(b Á á A a), locale: "en-u-kc", strength: :secondary) ==
               ~w(a A á Á b)
    end

    test "Norwegian and Danish search collations are lower case first" do
      for locale <- ["no", "nb", "nn", "da-u-co-search"] do
        assert {locale, Localize.Collation.sort(~w(B b A a), locale: locale)} ==
                 {locale, ~w(a A b B)}
      end
    end
  end

  # CLDR keeps the POSIX rules in `en_US_POSIX`, which `en-US-u-va-posix`
  # names (TR35 Legacy Variants). Expected orders from ICU 79.
  describe "the POSIX variant" do
    test "orders ASCII in code point order" do
      strings = ["a", "B", "b", "A", "_", "~", "1", "@", " ", "Z", "é"]
      expected = [" ", "1", "@", "A", "B", "Z", "_", "a", "b", "é", "~"]

      for locale <- [
            "en-US-u-va-posix",
            "en-US-POSIX",
            "en_US_POSIX",
            "en-US-u-kf-upper-va-posix"
          ] do
        assert Localize.Collation.sort(strings, locale: locale) == expected
      end
    end

    test "takes the POSIX chain only for the locale CLDR has POSIX rules for" do
      strings = ["a", "B", "b", "A", "_", "~", "1", "@", " ", "Z", "é"]
      expected = [" ", "_", "@", "~", "1", "a", "A", "b", "B", "é", "Z"]

      for locale <- [
            "en-US",
            "en-GB-u-va-posix",
            "en-CA-u-va-posix",
            "de-u-va-posix",
            "en-US-u-co-search-va-posix"
          ] do
        assert Localize.Collation.sort(strings, locale: locale) == expected
      end
    end

    test "is the collation chain of a tag with the variant" do
      {:ok, posix} = Localize.validate_locale("en-US-u-va-posix")
      {:ok, english} = Localize.validate_locale("en-US")

      assert Localize.Collation.Tailoring.collation_chain(posix) == [:"en-US-POSIX", :und]
      assert Localize.Collation.Tailoring.collation_chain(english) == [:und]
      assert Localize.Collation.Tailoring.default_type(posix) == :standard
    end
  end

  # A locale with CLDR collation rules but no main data in Localize, such as
  # `cu`, validates to the root, and its collation is found by the language
  # it names, as TR35's resource bundle lookup finds it by truncation. ICU
  # 79 ships none of them: the expected orders are ICU's from the same CLDR
  # rules compiled as a `RuleBasedCollator`.
  describe "collation data without main data" do
    test "is found by the requested language, whatever else is requested" do
      for locale <- ["cu", "cu-RU", "cu-Latn", "aa-ET", "sgs-LT", "vo-001"] do
        {:ok, language_tag} = Localize.validate_locale(locale)
        [first | _rest] = Localize.Collation.Tailoring.collation_chain(language_tag)
        assert {locale, first} == {locale, language_tag.language}
      end
    end

    # `und-Glag` has the likely language `cu`, but the bundle lookup
    # truncates what was requested, `und-Glag`, to the root.
    test "is not found by a likely language" do
      {:ok, language_tag} = Localize.validate_locale("und-Glag")
      assert language_tag.language == :cu
      assert Localize.Collation.Tailoring.collation_chain(language_tag) == [:und]
    end

    test "applies the rules and settings of cu" do
      assert Localize.Collation.sort(["а", "А", "б", "є", "ё", "е"], locale: "cu") ==
               ["А", "а", "б", "е", "є", "ё"]

      assert Localize.Collation.sort(["a", "҅a", "꙾a"], locale: "cu", strength: :secondary) ==
               ["a", "꙾a", "҅a"]

      assert Localize.Collation.compare("꙾a", "a", locale: "cu", strength: :secondary) == :eq
    end

    test "applies the rules of aa and vo" do
      assert Localize.Collation.sort(["c", "b", "d", "x", "q"], locale: "aa") == [
               "b",
               "c",
               "x",
               "d",
               "q"
             ]

      assert Localize.Collation.sort(["z", "b", "ä", "a"], locale: "vo") == ["a", "ä", "b", "z"]
    end
  end

  # TR35 Logical Reset Positions: "Each of these special reset positions
  # always maps to a single collation element", the root's for the
  # ignorable positions. Expected orders from ICU 79.
  describe "logical reset positions" do
    test "[last primary ignorable] is a primary ignorable" do
      assert Localize.Collation.compare("ـa", "a", locale: "und-u-co-search", strength: :primary) ==
               :eq

      assert Localize.Collation.sort(["b", "ـa", "a"],
               locale: "de-u-co-search",
               strength: :primary
             ) ==
               ["ـa", "a", "b"]
    end

    test "[last secondary ignorable] is a secondary ignorable" do
      assert Localize.Collation.sort(["ࣥ", "ﳳ", "ࣤ", "ﳲ"], locale: "ar") == ["ﳲ", "ࣤ", "ﳳ", "ࣥ"]
    end
  end

  # TR35 Collation Reordering moves whole groups and keeps every weight's
  # place within its group. Expected orders from ICU 79.
  describe "reordering" do
    test "keeps a tailored weight in its place within its script" do
      assert Localize.Collation.sort(~w(ы ь і І Іa э ъ), locale: "kk") == ~w(ъ ы і І Іa ь э)
      assert Localize.Collation.sort(["အီ", "ဣင္", "အု", "ဤ"], locale: "my") == ["ဣင္", "အီ", "ဤ", "အု"]
    end

    test "moves the Han characters, implicit weights and all" do
      assert Localize.Collation.sort(["a", "一", "ア", "𠀀"], locale: "en-u-kr-hani-latn") ==
               ["一", "𠀀", "a", "ア"]

      assert Localize.Collation.sort(["一", "ア", "a", "𠀀"], locale: "ja") == ["a", "ア", "一", "𠀀"]
    end

    # `&[before 1]ཀ<།…` places marks before ཀ, the first Tibetan weight, so
    # they move with Tibetan under `[reorder Tibt]`.
    test "keeps a position before the first letter of a script with that script" do
      assert Localize.Collation.sort(["༌a", "ཀ", "b༌", "bཀ", "།", "ka"], locale: "bo") ==
               ["།", "༌a", "ཀ", "b༌", "bཀ", "ka"]
    end

    # ICU 79 sorts Latin-1 ² before `a` under `kr-latn-digit` while it is
    # equal to 2 at the primary level, and 2 after `a`; TR35 puts it with
    # the digits, as ICU does ₂.
    test "moves a digit-group character with the digits" do
      assert Localize.Collation.sort(["²", "a", "2", "b", "₂"], locale: "en-u-kr-latn-digit") ==
               ["a", "b", "2", "²", "₂"]
    end

    test "moves a script ahead of the others" do
      assert Localize.Collation.sort(~w(ь і ы a), locale: "en-u-kr-cyrl") == ~w(і ы ь a)
    end
  end

  # A shifted element's quaternary weight is its primary weight, sub-weight
  # and all. Expected order from ICU 79.
  describe "shifted quaternary weights" do
    test "keep a tailored variable element's place" do
      assert Localize.Collation.sort(["ๆa", "๛", "ๆ", "๛a"], locale: "th", strength: :quaternary) ==
               ["๛", "ๆ", "๛a", "ๆa"]
    end
  end
end
