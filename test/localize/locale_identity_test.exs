defmodule Localize.LocaleIdentityTest do
  @moduledoc """
  Locale identity is decided on language tags, never on spellings: a POSIX
  name, a different case and an atom name the CLDR locale their tag does.

  """

  # `put_supported_locales/1` changes the supported locales for the VM.
  use ExUnit.Case, async: false

  describe "available_locale_id?/1" do
    test "is true for a CLDR locale however it is spelled" do
      for locale <- [:en, "en", "EN", :"en-GB", "en_GB", :en_GB, "sr-Cyrl", :"ar-EG", "pt_BR"] do
        assert Localize.available_locale_id?(locale), "#{inspect(locale)} is a CLDR locale"
      end
    end

    test "is true for a request no distance from a CLDR locale" do
      assert Localize.available_locale_id?("en-US")
    end

    test "is false for a locale that only inherits from one, and for anything else" do
      for locale <- ["de-JP", :zzzz, "not a locale", "", nil, 42] do
        refute Localize.available_locale_id?(locale), "#{inspect(locale)} is no CLDR locale"
      end
    end
  end

  describe "put_supported_locales/1" do
    setup do
      original = Localize.supported_locales()
      on_exit(fn -> Localize.put_supported_locales(original) end)
    end

    test "stores the CLDR locale each entry names" do
      assert :ok = Localize.put_supported_locales([:en_GB, :fr, :"en-US"])
      supported = Localize.supported_locales()

      assert :"en-GB" in supported
      assert :fr in supported
      assert :en in supported
      refute :en_GB in supported
      refute :"en-US" in supported
    end

    test "refuses an entry that names no CLDR locale, and stores nothing" do
      before = Localize.supported_locales()

      assert {:error, %Localize.UnknownLocaleError{}} =
               Localize.put_supported_locales([:fr, :not_a_locale_at_all])

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.put_supported_locales([:fr, :"1"])

      assert Localize.supported_locales() == before
    end
  end

  describe "Localize.Locale.fallback_chain/2 with :supported" do
    test "takes an atom as the CLDR locale its tag names" do
      assert Localize.Locale.fallback_chain(:"en-AU", supported: [:en_GB, :en]) ==
               Localize.Locale.fallback_chain(:"en-AU", supported: [:"en-GB", :en])
    end
  end

  describe "LanguageTag.best_match/3" do
    test "matches a supported locale the same however it is spelled" do
      spellings = [
        [:"en-GB", :en, :"es-419", :es, :pt],
        ["en-GB", "en", "es-419", "es", "pt"],
        ["en_GB", "en", "es_419", "es", "pt"]
      ]

      for desired <- ["en-IN", "en-ZA", "en-US", "es-AR", "es-MX", "pt-PT", "pt-MZ", "en-001"] do
        positions =
          Enum.map(spellings, fn supported ->
            {:ok, matched, score} = Localize.LanguageTag.best_match(desired, supported)
            {Enum.find_index(supported, &(&1 == matched)), score}
          end)

        assert Enum.uniq(positions) |> length() == 1,
               "#{desired} matched differently by spelling: #{inspect(positions)}"
      end
    end
  end
end
