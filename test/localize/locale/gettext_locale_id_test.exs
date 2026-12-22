defmodule Localize.Locale.GettextLocaleIdTest do
  @moduledoc """
  Covers the cached Gettext locale match.

  `gettext_locale_id/2` matches a locale against a backend's known locales,
  which a web application asks on every request and which costs about 15 µs.
  The answer, a miss as well as a match, is cached, keyed by the locale and by
  the backend's known locales rather than by the backend module, so two
  backends that know different locales cannot be served each other's answer
  and a backend recompiled with other locales cannot be served a stale one.

  """

  # async: false because a test asserts what the global cache holds: the
  # cache is bounded, and a test storing entries at the same time can evict
  # an arbitrary one once it is full.
  use ExUnit.Case, async: false

  alias Localize.Locale

  defmodule SwissBackend do
    @moduledoc false
    def __gettext__(:known_locales) do
      ["de", "en", "fr", "it"]
    end

    def __gettext__(_) do
      nil
    end
  end

  defmodule SwissGermanBackend do
    @moduledoc false
    def __gettext__(:known_locales) do
      ["de", "de_CH", "en"]
    end

    def __gettext__(_) do
      nil
    end
  end

  describe "a cached match" do
    test "answers the same for each backend on every call" do
      {:ok, tag} = Localize.validate_locale("de-CH")

      # Twice, so the second call reads the cache the first one wrote.
      for _call <- 1..2 do
        assert {:ok, "de"} = Locale.gettext_locale_id(tag, SwissBackend)
        assert {:ok, "de_CH"} = Locale.gettext_locale_id(tag, SwissGermanBackend)
        assert {:ok, "de_CH"} = Locale.gettext_locale_id("de-CH", SwissGermanBackend)
        assert {:ok, "fr"} = Locale.gettext_locale_id(:"fr-CH", SwissBackend)
      end
    end

    test "is keyed by the known locales, so one backend does not shadow another" do
      # Same locale, two backends whose known locales differ: the second must
      # not read the first one's entry.
      assert {:ok, "de"} = Locale.gettext_locale_id("de-CH", SwissBackend)
      assert {:ok, "de_CH"} = Locale.gettext_locale_id("de-CH", SwissGermanBackend)
      assert {:ok, "de"} = Locale.gettext_locale_id("de-CH", SwissBackend)
    end

    test "a distant locale answers the same on a repeated call" do
      # Whatever `best_match/2` makes of a locale the backend does not know,
      # the cached call must agree with the first one.
      first = Locale.gettext_locale_id("zh-Hant", SwissBackend)
      assert Locale.gettext_locale_id("zh-Hant", SwissBackend) == first
    end

    test "a tag, an atom and a string for one locale agree" do
      {:ok, tag} = Localize.validate_locale("fr-CH")

      assert Locale.gettext_locale_id(tag, SwissBackend) ==
               Locale.gettext_locale_id(:"fr-CH", SwissBackend)

      assert Locale.gettext_locale_id("fr-CH", SwissBackend) ==
               Locale.gettext_locale_id(:"fr-CH", SwissBackend)
    end
  end

  defmodule BrazilBackend do
    @moduledoc false
    def __gettext__(:known_locales) do
      ["en", "pt_BR"]
    end

    def __gettext__(_) do
      nil
    end
  end

  # CLDR's language matching puts another language 80 apart, beyond
  # `LanguageTag.default_distance/0` (49), and a regional variant of a
  # language within a few points of it.
  describe "the distance threshold" do
    test "a language the backend has no catalogue for matches none" do
      for locale <- ["fa", "ja", "ar", "th", "zh-Hant", "pt-BR", :fa, "fa_IR"] do
        assert {:error, %Localize.UnknownLocaleError{}} =
                 Locale.gettext_locale_id(locale, SwissBackend),
               "#{inspect(locale)} matched a catalogue in another language"
      end
    end

    test "a regional variant matches its language" do
      assert {:ok, "en"} = Locale.gettext_locale_id(:"en-AU", SwissBackend)
      assert {:ok, "fr"} = Locale.gettext_locale_id("fr-CA", SwissBackend)
      assert {:ok, "de"} = Locale.gettext_locale_id("de_AT", SwissBackend)
    end

    test "a miss is cached, and answers the same again" do
      {:ok, tag} = Localize.validate_locale("fa")
      known = Gettext.known_locales(SwissBackend)
      key = {:localize, :gettext_locale_id, tag.canonical_locale_id, known}

      assert {:error, %Localize.UnknownLocaleError{}} =
               first = Locale.gettext_locale_id(tag, SwissBackend)

      assert {:ok, ^first} = Localize.FormatCache.lookup(key)
      assert Locale.gettext_locale_id("fa", SwissBackend) == first
    end
  end

  describe "Gettext locale names" do
    test "a POSIX name is matched as the tag it validates to" do
      assert {:ok, "pt_BR"} = Locale.gettext_locale_id("pt-BR", BrazilBackend)
      assert {:ok, "pt_BR"} = Locale.gettext_locale_id(:pt, BrazilBackend)
      assert {:ok, "pt_BR"} = Locale.gettext_locale_id("pt_BR", BrazilBackend)
      assert {:ok, "de_CH"} = Locale.gettext_locale_id("de_CH", SwissGermanBackend)
    end
  end

  describe "an invalid locale" do
    test "is an error" do
      assert {:error, _} = Locale.gettext_locale_id("not a locale", SwissBackend)
      assert {:error, _} = Locale.gettext_locale_id(42, SwissBackend)
    end
  end

  describe "a module that is not a Gettext backend" do
    test "is an error rather than a cached match" do
      assert {:error, _} = Locale.gettext_locale_id("de-CH", Enum)
    end
  end
end
