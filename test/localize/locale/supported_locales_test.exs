defmodule Localize.Locale.SupportedLocalesTest do
  use ExUnit.Case, async: false

  setup do
    original_supported = Localize.supported_locales()

    on_exit(fn ->
      Localize.put_supported_locales(original_supported)
    end)

    %{original_supported: original_supported}
  end

  describe "supported_locales/0" do
    test "returns all locale IDs when persistent_term is not set", context do
      :persistent_term.erase({:localize, :supported_locales})
      assert Localize.supported_locales() == Localize.all_locale_ids()
      Localize.put_supported_locales(context.original_supported)
    end

    test "returns the list set by put_supported_locales/1", context do
      Localize.put_supported_locales([:en, :fr, :de])

      result = Localize.supported_locales()
      assert is_list(result)
      assert :en in result
      assert :fr in result
      assert :de in result
      Localize.put_supported_locales(context.original_supported)
    end

    test "returns root alone when set to empty list", context do
      Localize.put_supported_locales([])
      assert Localize.supported_locales() == [:und]
      Localize.put_supported_locales(context.original_supported)
    end

    test "adds :und to a list that does not name it, and once only", context do
      Localize.put_supported_locales([:en, :fr])
      assert Localize.supported_locales() == [:en, :fr, :und]

      Localize.put_supported_locales([:und, :en])
      assert Localize.supported_locales() == [:und, :en]

      Localize.put_supported_locales(context.original_supported)
    end
  end

  describe "supported_locales/0 lazy resolution" do
    setup do
      original_env = Application.get_env(:localize, :supported_locales)

      on_exit(fn ->
        case original_env do
          nil -> Application.delete_env(:localize, :supported_locales)
          value -> Application.put_env(:localize, :supported_locales, value)
        end
      end)

      :ok
    end

    test "resolves and caches from application env when cache is empty", context do
      :persistent_term.erase({:localize, :supported_locales})
      Application.put_env(:localize, :supported_locales, [:en, :fr, :de])

      result = Localize.supported_locales()

      assert Enum.sort(result) == [:de, :en, :fr, :und]
      assert :persistent_term.get({:localize, :supported_locales}) == result

      Localize.put_supported_locales(context.original_supported)
    end

    test "expands wildcard entries from application env", context do
      :persistent_term.erase({:localize, :supported_locales})
      Application.put_env(:localize, :supported_locales, ["en-*"])

      result = Localize.supported_locales()

      assert :"en-AU" in result
      assert :"en-GB" in result
      refute :en in result
      assert :und in result
      assert Enum.all?(result -- [:und], &(&1 |> Atom.to_string() |> String.starts_with?("en-")))
      assert :persistent_term.get({:localize, :supported_locales}) == result

      Localize.put_supported_locales(context.original_supported)
    end

    test "falls back to all locale IDs without caching when env is not set", context do
      :persistent_term.erase({:localize, :supported_locales})
      Application.delete_env(:localize, :supported_locales)

      assert Localize.supported_locales() == Localize.all_locale_ids()
      assert :persistent_term.get({:localize, :supported_locales}, :not_set) == :not_set

      Localize.put_supported_locales(context.original_supported)
    end

    test "validate_locale honors application env when cache is empty", context do
      :persistent_term.erase({:localize, :supported_locales})
      Localize.Locale.Loader.clear_locale_cache()
      Application.put_env(:localize, :supported_locales, [:"de-CH", :"en-CH", :"fr-CH", :"it-CH"])

      {:ok, tag} = Localize.validate_locale("de")

      assert tag.matched_locale_id == :"de-CH"

      Localize.put_supported_locales(context.original_supported)
    end
  end

  describe "validate_locale with supported_locales" do
    test "resolves en-AU to :en when only :en is supported", context do
      Localize.put_supported_locales([:en, :fr, :de])

      {:ok, tag} = Localize.validate_locale("en-AU")
      assert tag.matched_locale_id == :en
      Localize.put_supported_locales(context.original_supported)
    end

    test "resolves en-AU to :en-AU when en-AU is supported", context do
      Localize.put_supported_locales([:en, :"en-AU", :fr])

      {:ok, tag} = Localize.validate_locale("en-AU")
      assert tag.matched_locale_id == :"en-AU"
      Localize.put_supported_locales(context.original_supported)
    end

    test "resolves fr-CA to :fr when only :fr is supported", context do
      Localize.put_supported_locales([:en, :fr, :de])

      {:ok, tag} = Localize.validate_locale("fr-CA")
      assert tag.matched_locale_id == :fr
      Localize.put_supported_locales(context.original_supported)
    end

    test "resolves to all CLDR locales when supported_locales is not set", context do
      Localize.put_supported_locales(Localize.all_locale_ids())

      {:ok, tag} = Localize.validate_locale("en-AU")
      assert tag.matched_locale_id == :"en-AU"
      Localize.put_supported_locales(context.original_supported)
    end
  end

  # Root being a supported locale must not take a locale from the ones
  # configured: `:und` scored as a match candidate is `en-Latn-US`, so
  # `en` and `en-US` resolved to `:und` where `en-GB` was the only
  # English locale (#71).
  describe "the root locale never answers for a configured language" do
    test "English resolves to en-GB when it is the only English locale", context do
      Localize.put_supported_locales([:"en-GB", :"sv-FI", :fi])

      for locale <- [:en, :"en-US", :"en-AU", :"en-CA", :"en-GB", "en", "en-US", "en_US"] do
        {:ok, tag} = Localize.validate_locale(locale)
        assert tag.matched_locale_id == :"en-GB", inspect(locale)
      end

      Localize.put_supported_locales(context.original_supported)
    end

    test "the other configured locales and the fallback are unchanged", context do
      Localize.put_supported_locales([:"en-GB", :"sv-FI", :fi])

      for {locale, expected} <- [sv: :"sv-FI", fi: :fi, de: :"en-GB", und: :und] do
        {:ok, tag} = Localize.validate_locale(locale)
        assert tag.matched_locale_id == expected, inspect(locale)
      end

      Localize.put_supported_locales(context.original_supported)
    end

    test "a regional locale's language resolves to it, for several languages", context do
      Localize.put_supported_locales([:"fr-CA", :"pt-PT", :"es-MX", :"zh-Hant", :"en-AU"])

      expectations = [
        en: :"en-AU",
        "en-US": :"en-AU",
        fr: :"fr-CA",
        pt: :"pt-PT",
        es: :"es-MX",
        "zh-TW": :"zh-Hant"
      ]

      for {locale, expected} <- expectations do
        {:ok, tag} = Localize.validate_locale(locale)
        assert tag.matched_locale_id == expected, inspect(locale)
      end

      Localize.put_supported_locales(context.original_supported)
    end

    test "no installed locale but the root resolves to :und", context do
      Localize.put_supported_locales([:"en-GB", :"sv-FI", :fi])

      for locale <- Localize.Test.InstalledLocales.all() -- [:und] do
        {:ok, tag} = Localize.validate_locale(locale)
        refute tag.matched_locale_id == :und, inspect(locale)
      end

      Localize.put_supported_locales(context.original_supported)
    end
  end

  # Root is a supported locale whether or not it is configured, so `und`
  # resolves to itself and every parent chain ends at it (#68).
  describe "root with supported_locales that do not name it" do
    test "und resolves to :und, not to the default locale", context do
      Localize.put_supported_locales([:en, :ru, :nb])

      {:ok, tag} = Localize.validate_locale(:und)
      assert tag.matched_locale_id == :und

      Localize.put_supported_locales(context.original_supported)
    end

    test "every parent chain ends at :und", context do
      Localize.put_supported_locales([:en, :da, :ru, :"zh-Hant"])

      for locale <- [:da, :ru, :"en-AU", :"zh-Hant"] do
        {:ok, tag} = Localize.validate_locale(locale)
        assert List.last(cldr_chain(tag)) == :und, inspect(locale)
      end

      Localize.put_supported_locales(context.original_supported)
    end

    test "a spellout rule set the locale lacks is an error, not English words", context do
      # Korean's cardinals are all style variants (`sinokorean`, `native`),
      # so it has no `spellout_cardinal` family to resolve.
      Localize.put_supported_locales([:en, :ko, :nb])

      assert {:error, %Localize.UnknownRbnfRuleError{locale: :ko}} =
               Localize.Number.Rbnf.to_string(2_000_000, :spellout_cardinal, locale: :ko)

      assert {:error, %Localize.UnknownRbnfRuleError{locale: :nb}} =
               Localize.Number.to_string(3, format: :spellout, locale: :nb)

      Localize.put_supported_locales(context.original_supported)
    end

    test "root's own rule sets are still reached", context do
      Localize.put_supported_locales([:en, :ru])

      assert Localize.Number.Rbnf.to_string(1999, :roman_upper, locale: :ru) == {:ok, "MCMXCIX"}

      Localize.put_supported_locales(context.original_supported)
    end

    test "the error names an unlisted parent whose rules the locale takes", context do
      Localize.put_supported_locales([:en, :nb])

      assert {:error, %Localize.UnknownRbnfRuleError{locale: :nb, rules_in: :no} = error} =
               Localize.Number.to_string(3, format: :spellout, locale: :nb)

      assert Exception.message(error) =~ "whose rules are those of :no, which is not a supported"

      Localize.put_supported_locales([:fr, :"en-GB"])

      assert {:error, %Localize.UnknownRbnfRuleError{locale: :"en-GB", rules_in: :en}} =
               Localize.Number.Rbnf.to_string(3, :spellout_cardinal, locale: :"en-GB")

      Localize.put_supported_locales(context.original_supported)
    end

    test "the error names no parent where the locale has rules of its own", context do
      Localize.put_supported_locales([:en, :ko])

      assert {:error, %Localize.UnknownRbnfRuleError{locale: :ko, rules_in: nil} = error} =
               Localize.Number.Rbnf.to_string(2_000_000, :spellout_cardinal, locale: :ko)

      refute Exception.message(error) =~ "supported locale"

      Localize.put_supported_locales(context.original_supported)
    end

    test "the error names no parent that was read", context do
      Localize.put_supported_locales([:en, :nb, :no])

      assert {:error, %Localize.UnknownRbnfRuleError{locale: :nb, rules_in: nil}} =
               Localize.Number.Rbnf.to_string(3, :spellout_cardinal_locative, locale: :nb)

      Localize.put_supported_locales(context.original_supported)
    end

    test "a parent's rules are reached once the parent is supported", context do
      Localize.put_supported_locales([:en, :nb])

      assert {:error, %Localize.UnknownRbnfRuleError{}} =
               Localize.Number.to_string(3, format: :spellout, locale: :nb)

      Localize.put_supported_locales([:en, :nb, :no])
      assert Localize.Number.to_string(3, format: :spellout, locale: :nb) == {:ok, "tre"}

      Localize.put_supported_locales(context.original_supported)
    end

    # The chain is the locale's fallback chain kept to the supported locales,
    # read from them on each call, so it follows them with nothing stored
    # for the locale.
    test "a locale chain follows the supported locales and stores nothing per locale", context do
      Localize.put_supported_locales([:en, :nb, :no])
      assert Localize.Number.to_string(3, format: :spellout, locale: :nb) == {:ok, "tre"}

      refute Enum.any?(:persistent_term.get(), &match?({{Localize.Number.Rbnf, _, _}, _}, &1))

      assert Localize.Locale.Loader.cache_lookup({Localize.Number.Rbnf, :locale_chain, :nb}) ==
               :miss

      Localize.put_supported_locales([:en, :nb])

      assert {:error, %Localize.UnknownRbnfRuleError{rules_in: :no}} =
               Localize.Number.to_string(3, format: :spellout, locale: :nb)

      Localize.put_supported_locales(context.original_supported)
    end
  end

  # The CLDR locale of each ancestor of a tag, up to the root.
  defp cldr_chain(tag) do
    tag
    |> Stream.unfold(fn tag ->
      case Localize.Locale.parent(tag) do
        {:ok, parent} ->
          {:ok, locale_id} = Localize.Locale.matched_locale_id_from(parent)
          {locale_id, parent}

        {:error, _reason} ->
          nil
      end
    end)
    |> Enum.to_list()
  end
end
