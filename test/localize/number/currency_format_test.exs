defmodule Localize.Number.CurrencyFormatTest do
  use ExUnit.Case, async: true

  alias Localize.Number

  describe ":currency_long format" do
    test "applies the currency fraction digits per ECMA-402 currencyDisplay name" do
      assert Number.to_string(123, format: :currency_long, currency: :USD) ==
               {:ok, "123.00 US dollars"}
    end

    test "plural selection follows the displayed value" do
      # "1.00" carries plural operand v=2 and selects :other in en,
      # matching Intl.NumberFormat: "1.00 US dollars".
      assert Number.to_string(1, format: :currency_long, currency: :USD) ==
               {:ok, "1.00 US dollars"}
    end

    test "singular currency name for one with no fraction digits" do
      assert Number.to_string(1, format: :currency_long, currency: :USD, fractional_digits: 0) ==
               {:ok, "1 US dollar"}
    end

    test "a zero-digit currency shows no fraction" do
      assert Number.to_string(1, format: :currency_long, currency: :JPY) ==
               {:ok, "1 Japanese yen"}
    end

    test "explicit fractional digits are honoured" do
      assert Number.to_string(1.5, format: :currency_long, currency: :USD, fractional_digits: 1) ==
               {:ok, "1.5 US dollars"}
    end

    test "German locale with euro" do
      assert Number.to_string(123, format: :currency_long, currency: :EUR, locale: "de") ==
               {:ok, "123,00 Euro"}
    end

    test "French locale with pounds sterling" do
      assert Number.to_string(2, format: :currency_long, currency: :GBP, locale: "fr") ==
               {:ok, "2,00 livres sterling"}
    end

    test "French singular for one with displayed fraction digits" do
      # fr selects :one for "1,00" (the i=1 rule ignores v), unlike en.
      assert Number.to_string(1, format: :currency_long, currency: :GBP, locale: "fr") ==
               {:ok, "1,00 livre sterling"}
    end

    test "Decimal amount is formatted with the currency default digits" do
      assert Number.to_string(Decimal.new("123.45"), format: :currency_long, currency: :USD) ==
               {:ok, "123.45 US dollars"}
    end

    test "string input returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} =
               Number.to_string("abc", format: :currency_long, currency: :USD)
    end
  end

  describe "currency_symbol option" do
    test ":iso uses the ISO code joined with a non-breaking space" do
      assert Number.to_string(1234.56, currency: :USD, currency_symbol: :iso) ==
               {:ok, "USD 1,234.56"}
    end

    test ":narrow uses the narrow symbol" do
      assert Number.to_string(1234.56, currency: :USD, currency_symbol: :narrow) ==
               {:ok, "$1,234.56"}
    end

    # Expected symbols are read from the CLDR source, not from library output:
    # cldr-numbers-full/main/<locale>/currencies.json gives en TRY the triple
    # symbol "TRY", symbol-alt-narrow "₺", symbol-alt-variant "TL", and hy AMD
    # the triple "֏", "֏", "դր.". USD has no symbol-alt-variant in any locale.
    # "TL" and "TRY" end in a letter, so en's currencySpacing afterCurrency
    # rule (currencyMatch "[[:^S:]&[:^Z:]]", surroundingMatch "[:digit:]")
    # inserts U+00A0 before the digits. "₺" is Sc and does not match.
    test ":variant uses the variant symbol" do
      assert Number.to_string(1234.56, currency: :TRY, currency_symbol: :variant) ==
               {:ok, "TL 1,234.56"}
    end

    test ":variant is distinct from :symbol and :narrow" do
      assert Number.to_string(1234.56, currency: :TRY, currency_symbol: :symbol) ==
               {:ok, "TRY 1,234.56"}

      assert Number.to_string(1234.56, currency: :TRY, currency_symbol: :narrow) ==
               {:ok, "₺1,234.56"}
    end

    test ":variant falls back to the standard symbol when the currency has no variant" do
      assert Number.to_string(1234.56, currency: :USD, currency_symbol: :variant) ==
               {:ok, "$1,234.56"}
    end

    test ":none switches to the plain decimal format" do
      assert Number.to_string(1234.56, currency: :USD, currency_symbol: :none) ==
               {:ok, "1,234.56"}
    end

    test "default symbol for USD is the dollar sign" do
      assert Number.to_string(1234.56, currency: :USD) == {:ok, "$1,234.56"}
    end
  end

  describe "accounting format" do
    test "negative amounts are wrapped in parentheses" do
      assert Number.to_string(-1234.56, currency: :USD, format: :accounting) ==
               {:ok, "($1,234.56)"}
    end

    test "positive amounts are unaffected" do
      assert Number.to_string(1234.56, currency: :USD, format: :accounting) ==
               {:ok, "$1,234.56"}
    end
  end

  describe "a currency the locale has no data for" do
    # CLDR's ady and az-Cyrl list no KWD or BHD, and es lists no VED, so
    # these format with the parent locale's symbol and the locale's own
    # separators; KWD and BHD keep their three decimal places.
    test "formats with the parent locale's data" do
      assert {:error, %Localize.CurrencyNotLocalizedError{}} =
               Localize.Currency.currency_for_code(:KWD, locale: :ady)

      assert Number.to_string(1234.5, currency: :KWD, locale: :ady) ==
               {:ok, "KWD\u00A01\u00A0234,500"}

      assert Number.to_string(1234.5, currency: :VED, locale: :es) ==
               {:ok, "1234,50\u00A0VED"}
    end

    test "formats without a symbol" do
      assert Number.to_string(1234.5, currency: :KWD, locale: :ady, currency_symbol: :none) ==
               {:ok, "1\u00A0234,500"}

      assert Number.to_string(-1234.5,
               currency: :BHD,
               locale: :"az-Cyrl",
               currency_symbol: :none
             ) == {:ok, "-1.234,500"}
    end
  end

  describe "currency_digits option" do
    test "JPY defaults to zero fractional digits" do
      assert Number.to_string(1234.56, currency: :JPY) == {:ok, "¥1,235"}
    end

    test "CHF cash rounding rounds to 0.05" do
      assert Number.to_string(1234.56, currency: :CHF, currency_digits: :cash, locale: "de-CH") ==
               {:ok, "CHF 1'234.55"}
    end

    test "CHF accounting digits keep the exact cents" do
      assert Number.to_string(1234.56, currency: :CHF, locale: "de-CH") ==
               {:ok, "CHF 1'234.56"}
    end

    test "TWD cash digits round to a whole number" do
      assert Number.to_string(1234.56, currency: :TWD, currency_digits: :cash) ==
               {:ok, "NT$1,235"}
    end

    test "TWD iso digits keep two fractional digits" do
      assert Number.to_string(1234.56, currency: :TWD, currency_digits: :iso) ==
               {:ok, "NT$1,234.56"}
    end

    test "iso digits round to the last digit, not to a multiple of the digit count" do
      for {amount, currency, expected} <- [
            {"19.99", :USD, "$19.99"},
            {"1.250", :KWD, "KWD\u00A01.250"},
            {"0.05", :CHF, "CHF\u00A00.05"},
            {"0.01", :USD, "$0.01"}
          ] do
        assert Number.to_string(Decimal.new(amount),
                 locale: :en,
                 currency: currency,
                 currency_digits: :iso
               ) == {:ok, expected}
      end
    end

    test "iso digits of a currency ISO 4217 no longer lists are CLDR's digits" do
      assert Number.to_string(Decimal.new("1.5"),
               locale: :en,
               currency: :ADP,
               currency_digits: :iso
             ) ==
               {:ok, "ADP\u00A02"}

      assert Number.to_string(Decimal.new("1.5"),
               locale: :en,
               currency: :AFA,
               currency_digits: :iso
             ) ==
               {:ok, "AFA\u00A01.50"}
    end

    test "nil is the accounting default" do
      assert Number.to_string(1234.56, currency: :CHF, currency_digits: nil, locale: "de-CH") ==
               {:ok, "CHF\u00A01'234.56"}
    end

    test "an integer is that many fraction digits, with no increment" do
      assert Number.to_string(Decimal.new("1.2345"),
               locale: :en,
               currency: :USD,
               currency_digits: 3
             ) ==
               {:ok, "$1.234"}

      assert Number.to_string(Decimal.new("1.23"),
               locale: :en,
               currency: :CHF,
               currency_digits: 1
             ) ==
               {:ok, "CHF\u00A01.2"}
    end

    test "an unknown value is an error" do
      for value <- [:bogus, "iso", :"", -1, 6144, 1.0, false] do
        assert {:error, %Localize.InvalidValueError{expected: :currency_digits, value: ^value}} =
                 Number.to_string(1, currency: :USD, currency_digits: value)
      end
    end

    test "a custom currency with invalid digits or rounding is an error, as in Localize.Currency.round/3" do
      {:ok, usd} = Localize.Currency.currency_for_code(:USD)

      for currency <- [%{usd | digits: nil}, %{usd | digits: -1}, %{usd | rounding: -5}] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Number.to_string(1.234, currency: currency)

        assert {:error, %Localize.InvalidValueError{}} = Localize.Currency.round(1.234, currency)
      end
    end
  end

  describe "error paths" do
    test "unknown currency returns UnknownCurrencyError" do
      assert {:error, %Localize.UnknownCurrencyError{currency: :XYZ}} =
               Number.to_string(1234, currency: :XYZ)
    end
  end
end
