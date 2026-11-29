defmodule Localize.CollationOptionsTest do
  @moduledoc """
  Collation options carried by a locale's `-u-` extension, locale tailorings,
  and the characters the root collation orders by rule rather than by table.

  Expected orderings come from ICU4C 78.3's `Collator` for each locale tag:
  numeric ordering (`kn`), upper or lower case first (`kf`), shifted
  punctuation (`ka`), strength (`ks`), a case level (`kc`), backwards
  secondary weights (`kb`), script reordering (`kr`), the German phonebook
  collation (`co`), Swedish's tailored ö, Hangul syllables and the jamo they
  decompose to, and the implicit weights of CJK ideographs, private-use and
  unassigned code points.

  """

  use ExUnit.Case, async: true

  @cases [
    {"en", "a2", "a10", :gt},
    {"en-u-kn-true", "a2", "a10", :lt},
    {"en", "a", "A", :lt},
    {"en-u-kf-upper", "a", "A", :gt},
    {"en-u-kf-lower", "a", "A", :lt},
    {"en", "a-b", "ab", :lt},
    {"en-u-ka-shifted", "a-b", "ab", :eq},
    {"en-u-ks-level1", "a", "A", :eq},
    {"en-u-ks-level1", "a", "á", :eq},
    {"en-u-ks-level2", "a", "á", :lt},
    {"en-u-ks-level2", "a", "A", :eq},
    {"en-u-kc-true-ks-level1", "a", "A", :lt},
    {"fr-u-kb-true", "coté", "côte", :gt},
    {"fr", "coté", "côte", :lt},
    {"de-u-co-phonebk", "Müller", "Mueller", :gt},
    {"de", "Müller", "Mueller", :gt},
    {"ko", "가", "각", :lt},
    {"en", "가", "가", :eq},
    {"en", "一", "二", :lt},
    {"en", "", "a", :gt},
    {"en", "͸", "͹", :lt},
    {"en-u-kr-grek-latn", "α", "a", :lt},
    {"en", "α", "a", :gt},
    {"en-u-kr-digit-latn", "1", "a", :lt},
    {"sv", "ö", "z", :gt},
    {"en", "ö", "z", :lt}
  ]

  test "orderings match ICU" do
    for {locale, string_a, string_b, expected} <- @cases do
      assert {locale, string_a, string_b,
              Localize.Collation.compare(string_a, string_b, locale: locale)} ==
               {locale, string_a, string_b, expected}
    end
  end

  # An option given explicitly takes precedence over the locale's `-u-`
  # keywords and its tailoring's settings, whatever its value, as an ICU
  # attribute set after the locale does. Expected orders from ICU 79, given
  # the locale with the keyword replaced.
  describe "explicit options take precedence over the locale" do
    test "a default strength overrides -u-ks" do
      assert Localize.Collation.sort(["ⓐ", "A", "a"],
               locale: "en-u-ks-level2",
               strength: :tertiary
             ) ==
               ["a", "ⓐ", "A"]
    end

    test "a default case_first overrides the tailoring's and -u-kf" do
      assert Localize.Collation.sort(~w(B b A a), locale: "da", case_first: false) == ~w(a A b B)

      assert Localize.Collation.sort(~w(B b A a), locale: "en-u-kf-upper", case_first: false) ==
               ~w(a A b B)
    end

    test "a default backwards overrides the tailoring's" do
      assert Localize.Collation.sort(~w(côte coté cote côté), locale: "fr-CA", backwards: false) ==
               ~w(cote coté côte côté)
    end

    test "default numeric, alternate and reorder override -u-kn, -u-ka and -u-kr" do
      assert Localize.Collation.sort(~w(a2 2 a10 10), locale: "en-u-kn", numeric: false) ==
               ~w(10 2 a10 a2)

      assert Localize.Collation.compare("ab", "a-b",
               locale: "en-u-ka-shifted",
               alternate: :non_ignorable
             ) ==
               :gt

      assert Localize.Collation.sort(["α", "z", "a"], locale: "en-u-kr-grek", reorder: []) == [
               "a",
               "z",
               "α"
             ]
    end

    test "a type overrides -u-co" do
      assert Localize.Collation.sort(~w(cz ch d c), locale: "es-u-co-trad", type: :standard) ==
               ~w(c ch cz d)
    end

    test "a shorthand overrides -u-ks as the options it stands for" do
      assert Localize.Collation.sort(["ab", "a-b", "Ab"],
               locale: "en-u-ks-level2",
               ignore_punctuation: true
             ) ==
               ["ab", "a-b", "Ab"]

      assert Localize.Collation.compare("ab", "Ab",
               locale: "en-u-ks-level2",
               ignore_punctuation: true
             ) ==
               :lt
    end
  end
end
