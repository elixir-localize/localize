defmodule Localize.InflectionTest do
  use ExUnit.Case
  doctest Localize.Inflection
  doctest Localize.Inflection.Concept
  doctest Localize.Inflection.PronounConcept
  doctest Localize.Inflection.SpeakableString
  doctest Localize.Inflection.Dictionary
  doctest Localize.Inflection.Inflector
  doctest Localize.Inflection.DataDir
  doctest Localize.Inflection.Provider
  doctest Localize.Inflection.Quantify
  doctest Localize.Inflection.ConceptList
  doctest Mix.Tasks.Localize.DownloadInflection

  # A locale is a well-formed identifier, never a path. "../" in one once
  # reached files outside the inflection data directory, loaded them, and
  # minted a fresh atom for each spelling of the path.
  test "a locale that is not a locale identifier names no inflection data" do
    traversal = "../../localize/locales/en"

    assert {:error, %Localize.InvalidLocaleError{}} =
             Localize.Inflection.Locale.requested_subtags(traversal)

    assert {:error, %Localize.InvalidLocaleError{}} =
             Localize.Inflection.Locale.resolve(traversal)

    assert {:error, %Localize.InvalidLocaleError{}} =
             Localize.Inflection.inflect("Haus", traversal, case: "dative")
  end

  test "a path-shaped locale creates no atom" do
    probe = "./inflection_probe_#{System.unique_integer([:positive])}"

    assert {:error, _exception} = Localize.Inflection.Locale.resolve(probe)
    assert_raise ArgumentError, fn -> String.to_existing_atom(probe) end
  end

  # Upstream finds its data by dropping the last subtag (ICU's
  # `ULocale::getFallback`), not by CLDR inheritance: `zh-TW`'s CLDR parent
  # is the root, and upstream's own list tests use `hi_Latn` with `hi`.
  describe "resolving a locale to its inflection data" do
    test "walks the locale as upstream does" do
      for {locale, data} <- [
            {"en-AU", :en},
            {:"de-CH", :de},
            {"zh-TW", :zh},
            {"zh-Hant-HK", :zh},
            {"yue-HK", :yue},
            {"sr-Latn", :sr},
            {"hi-Latn", :hi},
            {"ar-SA-u-nu-arab", :ar}
          ] do
        assert {locale, Localize.Inflection.Locale.resolve(locale)} == {locale, {:ok, data}}
      end
    end

    test "reads a deprecated language as its replacement" do
      assert Localize.Inflection.Locale.resolve("iw") == {:ok, :he}
      assert Localize.Inflection.Locale.resolve("in-ID") == {:ok, :id}
    end

    test "finds nothing for the root or an unsupported language" do
      for locale <- ["und", "und-u-nu-latn", "nn", "tlh"] do
        assert {:error, %Localize.InflectionNotSupportedError{}} =
                 Localize.Inflection.Locale.resolve(locale)
      end
    end

    test "reports a locale that does not validate as invalid" do
      for locale <- ["xx", "", nil, 42] do
        assert {:error, %Localize.InvalidLocaleError{}} =
                 Localize.Inflection.Locale.resolve(locale)
      end
    end

    test "upstream_fallback/1 drops the last subtag" do
      assert Localize.Inflection.Locale.upstream_fallback({:zh, :Hant, :TW}) == {:zh, :Hant, nil}
      assert Localize.Inflection.Locale.upstream_fallback({:zh, nil, :TW}) == {:zh, nil, nil}
      assert Localize.Inflection.Locale.upstream_fallback({:zh, :Hant, nil}) == {:zh, nil, nil}
      assert is_nil(Localize.Inflection.Locale.upstream_fallback({:zh, nil, nil}))
    end

    test "requested_subtags/1 reads the locale as requested, not maximized" do
      assert Localize.Inflection.Locale.requested_subtags("zh-TW") == {:ok, {:zh, nil, :TW}}
      assert Localize.Inflection.Locale.requested_subtags(:zh_TW) == {:ok, {:zh, nil, :TW}}
      assert Localize.Inflection.Locale.requested_subtags("iw") == {:ok, {:he, nil, nil}}
      assert Localize.Inflection.Locale.requested_subtags("und") == {:ok, {:und, nil, nil}}
    end
  end

  test "inflects with invalid constraints" do
    assert {:error, %Localize.UnknownFeatureError{feature: "sizzle"}} =
             Localize.Inflection.inflect("cat", :en, sizzle: "plural")

    assert {:error, %Localize.InvalidValueError{value: "dual", context: "number"}} =
             Localize.Inflection.inflect("cat", :en, number: "dual")
  end

  test "an explicit speak constraint carries into the rendered value" do
    {:ok, concept} =
      Localize.Inflection.Concept.new(:en, "record", constraints: %{"speak" => "rec-ORD"})

    assert Localize.Inflection.Concept.to_speakable_string(concept) == {"record", "rec-ORD"}

    {:ok, concept} =
      Localize.Inflection.Concept.new(:en, "light",
        constraints: %{"number" => "plural", "speak" => "lites"}
      )

    assert Localize.Inflection.Concept.to_speakable_string(concept) == {"lights", "lites"}
  end

  test "pronoun errors" do
    assert {:error, %Localize.UnknownPronounError{pronoun: "garbage"}} =
             Localize.Inflection.pronoun(:en, "garbage", person: "first")

    assert {:error, %Localize.InflectionNotSupportedError{locale: :tlh}} =
             Localize.Inflection.pronoun(:tlh, person: "first")
  end

  test "locales are accepted as strings, matching LanguageTag canonical_locale_id" do
    assert Localize.Inflection.inflect("cat", "en", number: :plural) == {:ok, "cats"}
    assert Localize.Inflection.feature("luces", "es", :number) == {:ok, :plural}

    assert Localize.Inflection.pronoun("zh-TW", person: :first) ==
             Localize.Inflection.pronoun(:"zh-TW", person: :first)

    assert {:ok, _values} = Localize.Inflection.feature_values("de", :case)

    assert Localize.Inflection.inflect("cat", "tlh", number: :plural) ==
             {:error, struct!(Localize.InflectionNotSupportedError, locale: "tlh")}
  end

  test "regional locales fall back to their base language" do
    assert Localize.Inflection.inflect("cat", :"en-GB", number: :plural) == {:ok, "cats"}

    assert Localize.Inflection.inflect("Haus", "de-CH", case: :dative, number: :plural) ==
             {:ok, "Häusern"}

    assert Localize.Inflection.feature("luces", "es-MX", :number) == {:ok, :plural}
    assert {:ok, _values} = Localize.Inflection.feature_values(:"fr-CA", :case)
  end

  test "locales are accepted in BCP47 and underscore forms" do
    {:ok, bcp47} = Localize.Inflection.PronounConcept.new(:"zh-TW")
    {:ok, underscore} = Localize.Inflection.PronounConcept.new(:zh_TW)

    assert bcp47.locale == underscore.locale
    assert bcp47.table_locale == {:zh, :Hant, nil}

    assert Localize.Inflection.pronoun(:"yue-CN", person: :first) ==
             Localize.Inflection.pronoun(:yue_CN, person: :first)
  end

  test "pronoun falls back to the generic entry when nothing matches" do
    {:ok, concept} = Localize.Inflection.PronounConcept.new(:en)

    {:ok, concept} =
      Localize.Inflection.PronounConcept.put_constraint(concept, "person", "second")

    {:ok, concept} =
      Localize.Inflection.PronounConcept.put_constraint(concept, "definiteness", "definite")

    refute Localize.Inflection.PronounConcept.exists?(concept)
    assert Localize.Inflection.PronounConcept.to_speakable_string(concept) == "they"
  end

  test "custom pronoun display data is matched before the locale table" do
    display_data = [
      {"y'all", %{"person" => "second", "number" => "plural", "case" => "nominative"}}
    ]

    {:ok, concept} = Localize.Inflection.PronounConcept.new(:en, display_data: display_data)

    {:ok, concept} =
      Localize.Inflection.PronounConcept.put_constraint(concept, "person", "second")

    assert Localize.Inflection.PronounConcept.to_speakable_string(concept) == "y'all"
    assert Localize.Inflection.PronounConcept.custom_match?(concept)

    {:ok, singular} =
      Localize.Inflection.PronounConcept.put_constraint(concept, "number", "singular")

    assert Localize.Inflection.PronounConcept.to_speakable_string(singular) == "you"
    refute Localize.Inflection.PronounConcept.custom_match?(singular)

    {:ok, plural} = Localize.Inflection.PronounConcept.put_constraint(concept, "number", "plural")
    assert Localize.Inflection.PronounConcept.to_speakable_string(plural) == "y'all"
  end

  test "English takes \"an\" before numbers spoken with a leading vowel" do
    for {text, article} <- [
          {"8", "an"},
          {"11", "an"},
          {"18", "an"},
          {"800", "an"},
          {"18000", "an"},
          {"7", "a"},
          {"1,800", "a"},
          {"+8", "a"},
          {",8", "a"}
        ] do
      assert Localize.Inflection.inflect(text, :en, definiteness: :indefinite) ==
               {:ok, "#{article} #{text}"}
    end
  end

  # Extensions name no inflection data, so a locale with them inflects
  # by its language's rules. Expected values from upstream's QuantifyTest
  # (ar_SA, zh_CN) and MF2 fixtures (es_MX), and the Turkish and
  # Taiwanese grammar tested elsewhere; each but the pronoun differed
  # while the extensions were kept.
  test "a locale's extensions do not change its inflection rules" do
    alias Localize.Inflection.{Concept, ConceptList, Locale, PronounConcept, Quantify}

    assert Locale.requested_subtags("ar-SA-u-nu-arab") == {:ok, {:ar, nil, :SA}}
    assert Locale.requested_subtags("ca-ES-valencia-u-nu-latn") == {:ok, {:ca, nil, :ES}}
    assert Locale.requested_subtags("en-US-x-twain") == {:ok, {:en, nil, :US}}
    assert {:error, _exception} = Locale.requested_subtags("x-twain")

    {:ok, message} = Concept.new("ar-SA-u-ca-islamic", "رسالة")
    assert Quantify.quantify("ar-SA-u-ca-islamic", 2, message) == {:ok, "رسالتان"}

    {:ok, word} = Concept.new("zh-u-ca-chinese", "word")
    assert Quantify.quantify("zh-u-ca-chinese", 1, word) == {:ok, "1word"}

    {:ok, cats} = Concept.new("es-u-co-trad", "gatos")
    {:ok, languages} = Concept.new("es-u-co-trad", "idiomas")
    {:ok, list} = ConceptList.and_list("es-u-co-trad", [cats, languages])
    assert ConceptList.to_speakable_string(list) == "gatos e idiomas"

    {:ok, you} = PronounConcept.new("zh-TW-u-ca-roc")
    {:ok, you} = PronounConcept.put_constraint(you, :person, :second)
    {:ok, you} = PronounConcept.put_constraint(you, :gender, :feminine)
    assert PronounConcept.to_speakable_string(you) == "妳"

    assert Localize.Unit.to_string(Localize.Unit.new!(2, "kilometer"),
             locale: "tr-u-ca-gregory",
             grammatical_case: :dative,
             inflect: :safe
           ) == {:ok, "2 kilometreye"}
  end

  # The German display function, as upstream's, inflected the last two
  # words only, so the article of "das kleine Haus" never agreed, and the
  # adjective declined strong whatever stood before it.
  describe "a German phrase of a determiner, adjectives and a noun" do
    test "the determiner, the adjectives and the noun agree in case and number" do
      assert Localize.Inflection.inflect("das kleine Haus", :de, case: :dative) ==
               {:ok, "dem kleinen Haus"}

      assert Localize.Inflection.inflect("das kleine Haus", :de, case: :genitive) ==
               {:ok, "des kleinen Hauses"}

      assert Localize.Inflection.inflect("das kleine Haus", :de, case: :accusative) ==
               {:ok, "das kleine Haus"}

      assert Localize.Inflection.inflect("das kleine Haus", :de, number: :plural) ==
               {:ok, "die kleinen Häuser"}

      assert Localize.Inflection.inflect("das kleine Haus", :de, number: :plural, case: :dative) ==
               {:ok, "den kleinen Häusern"}

      assert Localize.Inflection.inflect("dem kleinen Haus", :de, number: :plural) ==
               {:ok, "den kleinen Häusern"}

      assert Localize.Inflection.inflect("das kleine alte Haus", :de, case: :genitive) ==
               {:ok, "des kleinen alten Hauses"}

      assert Localize.Inflection.inflect("die schöne Katze", :de, case: :genitive) ==
               {:ok, "der schönen Katze"}

      assert Localize.Inflection.inflect("der große Hund", :de, case: :dative) ==
               {:ok, "dem großen Hund"}
    end

    # "gute" is only the noun "das Gute" to the dictionary, "rote" only
    # "die Rote" and "junge" only a verb, where "gut", "rot" and "jung"
    # are adjectives; a lower-case form is the adjective.
    test "an adjective the dictionary reads only as a noun or a verb declines from its lemma" do
      assert Localize.Inflection.inflect("der gute Wein", :de, case: :dative) ==
               {:ok, "dem guten Wein"}

      assert Localize.Inflection.inflect("die gute Frau", :de, case: :dative) ==
               {:ok, "der guten Frau"}

      assert Localize.Inflection.inflect("das rote Auto", :de, case: :genitive) ==
               {:ok, "des roten Autos"}

      assert Localize.Inflection.inflect("der junge Hund", :de, case: :dative) ==
               {:ok, "dem jungen Hund"}

      assert Localize.Inflection.inflect("ein guter Wein", :de, case: :dative) ==
               {:ok, "einem guten Wein"}
    end

    # The dictionary has "dieser" and not the other der-words.
    test "a der-word the dictionary lacks takes the definite article's endings" do
      assert Localize.Inflection.inflect("jeder alte Mann", :de, case: :dative) ==
               {:ok, "jedem alten Mann"}

      assert Localize.Inflection.inflect("jener alte Mann", :de, case: :dative) ==
               {:ok, "jenem alten Mann"}

      assert Localize.Inflection.inflect("welcher alte Mann", :de, case: :accusative) ==
               {:ok, "welchen alten Mann"}

      assert Localize.Inflection.inflect("dieser alte Mann", :de, case: :dative) ==
               {:ok, "diesem alten Mann"}
    end

    test "an adjective declines weak after a der-word and mixed after an ein-word" do
      assert Localize.Inflection.inflect("dieses kleine Haus", :de, case: :dative) ==
               {:ok, "diesem kleinen Haus"}

      assert Localize.Inflection.inflect("ein kleines Haus", :de, case: :dative) ==
               {:ok, "einem kleinen Haus"}

      assert Localize.Inflection.inflect("ein kleines Haus", :de, case: :genitive) ==
               {:ok, "eines kleinen Hauses"}

      assert Localize.Inflection.inflect("eine schöne Katze", :de, case: :dative) ==
               {:ok, "einer schönen Katze"}

      assert Localize.Inflection.inflect("ein alter Hund", :de, case: :dative) ==
               {:ok, "einem alten Hund"}
    end

    test "an ein-word the dictionary cannot inflect takes the negative article's endings" do
      assert Localize.Inflection.inflect("kein kleines Haus", :de, case: :genitive) ==
               {:ok, "keines kleinen Hauses"}

      assert Localize.Inflection.inflect("kein kleines Haus", :de, number: :plural, case: :dative) ==
               {:ok, "keinen kleinen Häusern"}

      assert Localize.Inflection.inflect("mein kleines Haus", :de, case: :dative) ==
               {:ok, "meinem kleinen Haus"}

      assert Localize.Inflection.inflect("sein kleines Haus", :de, case: :dative) ==
               {:ok, "seinem kleinen Haus"}

      assert Localize.Inflection.inflect("ihr kleines Haus", :de, case: :genitive) ==
               {:ok, "ihres kleinen Hauses"}

      assert Localize.Inflection.inflect("Ihr kleines Haus", :de, case: :dative) ==
               {:ok, "Ihrem kleinen Haus"}

      assert Localize.Inflection.inflect("unser kleines Haus", :de, case: :dative) ==
               {:ok, "unserem kleinen Haus"}

      assert Localize.Inflection.inflect("euer kleines Haus", :de, case: :dative) ==
               {:ok, "eurem kleinen Haus"}

      assert Localize.Inflection.inflect("euer kleines Haus", :de, case: :nominative) ==
               {:ok, "euer kleines Haus"}

      assert Localize.Inflection.inflect("kein Haus", :de, case: :genitive) ==
               {:ok, "keines Hauses"}

      assert Localize.Inflection.inflect("ihr Haus", :de, case: :dative) == {:ok, "ihrem Haus"}
    end

    test "an adjective before a noun with readings in two genders takes the noun's gender" do
      assert Localize.Inflection.inflect("kleine Haus", :de, case: :dative) ==
               {:ok, "kleinem Haus"}
    end

    test "two words keep upstream's reading" do
      assert Localize.Inflection.inflect("motorisierten Fenstern", :de, case: :nominative) ==
               {:ok, "motorisiertes Fenster"}

      assert Localize.Inflection.inflect("der Domain-Eigentümer", :de, gender: :feminine) ==
               {:ok, "die Domain-Eigentümerin"}

      assert Localize.Inflection.inflect("das Haus", :de, case: :genitive) == {:ok, "des Hauses"}
    end
  end

  # The Hebrew dictionary knows "ילד" only as the verb "gave birth", so a
  # plural from its tables was "ילדו", "they gave birth".
  # A Turkish suffix takes the vowel of the last word the digits are spoken
  # as, so the digits have to be read exactly: bir’in, iki’nin, üç’ün,
  # beş’in, altı’nın, dokuz’un, sıfır’ın, on’un, bin’in, milyon’un,
  # milyar’ın, trilyon’un and katrilyon’un.
  describe "a Turkish number written in digits" do
    test "takes the genitive of its last word" do
      for {digits, suffix} <- [
            {"0", "ın"},
            {"1", "in"},
            {"2", "nin"},
            {"3", "ün"},
            {"6", "nın"},
            {"9", "un"},
            {"10", "un"},
            {"1000", "in"},
            {"1000000", "un"},
            {"1000000000", "ın"},
            {"1000000000000", "un"},
            {"1000000000000000", "un"},
            {"9007199254740992", "nin"},
            {"9007199254740993", "ün"},
            {"9.007.199.254.740.993", "ün"},
            {"99999999999999999999993", "ün"},
            {"1,5", "in"},
            {"1,50", "in"},
            {"0,3", "ün"},
            {"0,05", "in"},
            {"0,00001", "in"},
            {"0,00003", "ün"},
            {"0,1234567890123456789013", "ün"},
            {"-3", "ün"},
            {"-9", "un"},
            {"2/3", "ün"},
            {"3/0", "ün"},
            {"0:00", "ın"},
            {"2e5", "in"},
            {"1e999999999", "un"},
            {"inf3", "ün"}
          ] do
        assert {digits, Localize.Inflection.inflect(digits, :tr, case: :genitive)} ==
                 {digits, {:ok, digits <> "’" <> suffix}}
      end
    end

    test "of any length takes the genitive of its last word" do
      digits = String.duplicate("9", 400) <> "3"

      assert Localize.Inflection.inflect(digits, :tr, case: :genitive) ==
               {:ok, digits <> "’ün"}

      assert Localize.Inflection.inflect("0," <> digits, :tr, case: :genitive) ==
               {:ok, "0," <> digits <> "’ün"}
    end
  end

  describe "a Hebrew word the dictionary knows only as a verb" do
    test "takes the heuristic plural when nothing but the number is asked for" do
      assert Localize.Inflection.inflect("ילד", :he, number: :plural) == {:ok, "ילדים"}

      assert Localize.Inflection.inflect("ילד", :he, number: :plural, pos: :noun) ==
               {:ok, "ילדים"}

      assert Localize.Inflection.inflect("ילד קטן", :he, number: :plural) == {:ok, "ילדים קטנים"}
      assert Localize.Inflection.quantify("3", "ילד", :he, plural: :other) == {:ok, "3 ילדים"}
      assert Localize.Inflection.inflect("ספר", :he, number: :plural) == {:ok, "ספרים"}
    end

    test "inflects the verb for a verb part of speech, a person or a gender, as upstream does" do
      assert Localize.Inflection.inflect("ילד", :he, number: :plural, pos: :verb) == {:ok, "ילדו"}

      assert Localize.Inflection.inflect("ילד", :he, number: :plural, person: :third) ==
               {:ok, "ילדו"}

      assert Localize.Inflection.inflect("הקש", :he, gender: :feminine) == {:ok, "הקישי"}
    end
  end
end
