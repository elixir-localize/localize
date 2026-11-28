defmodule Localize.Locale.ExpandLocaleListTest do
  @moduledoc """
  `expand_locale_list/2` resolves each entry as a language tag, never by
  rewriting or prefix-matching its text. The expected locales are CLDR's
  own: `common/main` holds `zh_Hant_HK`, `zh_Hant_MO`, `zh_Hant_MY` and
  `zh_Hant_TW`, the last the default content of `zh_Hant` and so no locale
  of its own.

  """

  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Localize.Locale

  defp expand(entries) do
    Locale.expand_locale_list(entries, :supported_locales)
  end

  describe "a locale entry" do
    test "a POSIX name, as a string or an atom, is the locale it names" do
      assert [:"en-AU"] = expand(["en_AU"])
      assert [:"en-GB"] = expand([:en_GB])
      assert [:pt] = expand(["pt_BR"])
      assert [:pt] = expand([:pt_BR])
    end

    test "a CLDR locale written as a string is that locale, as its atom is" do
      for locale_id <- [:"ar-EG", :"sr-Cyrl", :"zh-Hans", :"ca-ES-valencia", :"pa-Guru"] do
        assert [^locale_id] = expand([Atom.to_string(locale_id)])
        assert [^locale_id] = expand([locale_id])
      end
    end

    test "a request no distance from a CLDR locale is that locale" do
      assert [:en] = expand(["en-US"])
      assert [:en] = expand([:"en-US"])
      assert [:en] = expand(["EN"])
    end

    test "a locale that only inherits from a CLDR locale is refused with a warning" do
      log = capture_log(fn -> assert [] = expand(["de-JP"]) end)
      assert log =~ "de-JP"
    end
  end

  describe "a wildcard entry" do
    test "is every CLDR locale that extends the prefix, and not the prefix itself" do
      assert [:"zh-Hant-HK", :"zh-Hant-MO", :"zh-Hant-MY"] = expand(["zh-Hant-*"])

      english = expand(["en-*"])
      assert :"en-GB" in english
      assert :"en-001" in english
      refute :en in english
      assert Enum.all?(english, &String.starts_with?(Atom.to_string(&1), "en-"))
    end

    test "takes a POSIX separator" do
      assert expand(["en_*"]) == expand(["en-*"])
    end

    test "\"*\" alone is every CLDR locale" do
      assert expand(["*"]) == Localize.SupplementalData.all_locale_ids()
    end
  end
end
