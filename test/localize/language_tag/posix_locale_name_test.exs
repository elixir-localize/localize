defmodule Localize.LanguageTag.PosixLocaleNameTest do
  use ExUnit.Case, async: true

  # A POSIX locale name, as `LANG` holds it, is
  # `language[_territory][.codeset][@modifier]` (POSIX.1-2017, 8.2;
  # glibc `locale(7)`). The codeset is an encoding and is left out; the
  # modifier `euro` is the currency, a script's name is its script, and
  # another modifier is a variant. The portable locale `C`, also named
  # `POSIX`, is CLDR's `en_US_POSIX`, which TR35's Legacy Variants convert to
  # `en-US-u-va-posix`; ICU maps `C` and `POSIX` to `en_US_POSIX` too.

  @posix_names [
    {"en_US.UTF-8", "en-US"},
    {"fr_CA.ISO-8859-1", "fr-CA"},
    {"en_US.", "en-US"},
    {"de_DE@euro", "de-DE-u-cu-eur"},
    {"de_DE.UTF-8@euro", "de-DE-u-cu-eur"},
    {"sr_RS@latin", "sr-Latn-RS"},
    {"sr_RS.UTF-8@latin", "sr-Latn-RS"},
    {"uz_UZ@cyrillic", "uz-Cyrl-UZ"},
    {"ca_ES@valencia", "ca-ES-valencia"},
    {"ca_ES.UTF-8@valencia", "ca-ES-valencia"},
    {"C", "en-US-u-va-posix"},
    {"POSIX", "en-US-u-va-posix"},
    {"C.UTF-8", "en-US-u-va-posix"},
    {"c", "en-US-u-va-posix"}
  ]

  describe "validate_locale/1 with a POSIX locale name" do
    for {name, canonical_locale_id} <- @posix_names do
      test "#{name} is #{canonical_locale_id}" do
        assert {:ok, tag} = Localize.validate_locale(unquote(name))
        assert tag.canonical_locale_id == unquote(canonical_locale_id)
        assert tag.requested_locale_id == unquote(name)
      end
    end

    test "a name with a script modifier matches the script's locale" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :"sr-Latn"}} =
               Localize.validate_locale("sr_RS.UTF-8@latin")
    end

    test "the portable locale matches en" do
      assert {:ok, %Localize.LanguageTag{matched_locale_id: :en}} =
               Localize.validate_locale("C.UTF-8")
    end

    for name <- ["", ".", "@", ".UTF-8", "en_US@", "en_US_POSIX@colNumeric=yes"] do
      test "#{inspect(name)} is an InvalidLocaleError" do
        assert {:error, %Localize.InvalidLocaleError{}} = Localize.validate_locale(unquote(name))
      end
    end

    test "a BCP 47 tag is read as it was" do
      assert {:ok, %Localize.LanguageTag{canonical_locale_id: "en-US-u-va-posix"}} =
               Localize.validate_locale("en-US-u-va-posix")

      assert {:ok, %Localize.LanguageTag{canonical_locale_id: "pt-BR"}} =
               Localize.validate_locale("pt_BR")
    end
  end
end
