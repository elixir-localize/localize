defmodule Localize.CurrencyTest do
  use ExUnit.Case, async: true

  doctest Localize.Currency

  alias Localize.Currency

  describe "known_currency_codes/0" do
    test "returns a non-empty list" do
      codes = Currency.known_currency_codes()
      assert is_list(codes)
      assert codes != []
    end

    test "includes common currency codes" do
      codes = Currency.known_currency_codes()
      assert :USD in codes
      assert :EUR in codes
      assert :GBP in codes
      assert :JPY in codes
      assert :AUD in codes
    end
  end

  describe "known_currency_code?/1" do
    test "returns true for known codes" do
      assert Currency.known_currency_code?(:USD)
      assert Currency.known_currency_code?(:EUR)
      assert Currency.known_currency_code?("AUD")
    end

    test "returns false for unknown codes" do
      refute Currency.known_currency_code?(:GGG)
      refute Currency.known_currency_code?("ZZZ")
    end
  end

  describe "validate_currency/1" do
    test "validates known currency codes as atoms" do
      assert {:ok, :USD} = Currency.validate_currency(:USD)
      assert {:ok, :EUR} = Currency.validate_currency(:EUR)
    end

    test "validates known currency codes as strings" do
      assert {:ok, :USD} = Currency.validate_currency("USD")
      assert {:ok, :AUD} = Currency.validate_currency("aud")
    end

    test "returns error for unknown codes" do
      assert {:error, %Localize.UnknownCurrencyError{}} =
               Currency.validate_currency(:GGG)
    end
  end

  describe "territory_currencies/0" do
    test "returns a map of territories" do
      territories = Currency.territory_currencies()
      assert is_map(territories)
      assert map_size(territories) > 0
    end

    test "US has USD" do
      territories = Currency.territory_currencies()
      assert Map.has_key?(territories[:US], :USD)
    end
  end

  describe "territory_currencies/1" do
    test "returns currencies for a known territory" do
      assert {:ok, currencies} = Currency.territory_currencies(:US)
      assert Map.has_key?(currencies, :USD)
    end

    test "accepts string territory codes" do
      assert {:ok, currencies} = Currency.territory_currencies("AU")
      assert Map.has_key?(currencies, :AUD)
    end

    test "returns error for unknown territory" do
      assert {:error, _} = Currency.territory_currencies(:UNKNOWN)
    end
  end

  describe "current_currency_for_territory/1" do
    test "returns the current currency for US" do
      assert :USD = Currency.current_currency_for_territory(:US)
    end

    test "returns the current currency for Australia" do
      assert :AUD = Currency.current_currency_for_territory(:AU)
    end

    test "returns the current currency for Japan" do
      assert :JPY = Currency.current_currency_for_territory(:JP)
    end

    test "accepts string territory codes" do
      assert :GBP = Currency.current_currency_for_territory("GB")
    end

    test "returns nil for territory with no current currency" do
      assert is_nil(Currency.current_currency_for_territory(:UNKNOWN))
    end

    # Regression: where several currencies are current tender, the first the
    # territory's map yielded won, which follows atom-creation order: LS gave
    # LSL and ZW gave USD. CLDR lists the primary currency first.
    test "returns CLDR's primary currency where several are current tender" do
      for {territory, currency} <- [BT: :BTN, HT: :HTG, LS: :ZAR, NA: :NAD, PA: :PAB, ZW: :ZWG] do
        assert Currency.current_currency_for_territory(territory) == currency
      end
    end

    # Regression: ML lists XOF for two periods and the older one was kept,
    # so ML had no current currency.
    test "a currency listed for two periods keeps its current one" do
      assert Currency.current_currency_for_territory(:ML) == :XOF
      assert {:ok, %{XOF: %{from: ~D[1984-06-01]} = xof}} = Currency.territory_currencies(:ML)
      refute Map.has_key?(xof, :to)
    end
  end

  describe "current_territory_currencies/0" do
    test "returns a map of territory to current currency" do
      map = Currency.current_territory_currencies()
      assert is_map(map)
      assert Map.get(map, :US) == :USD
      assert Map.get(map, :AU) == :AUD
      assert Map.get(map, :JP) == :JPY
    end

    test "excludes ZZ territory" do
      map = Currency.current_territory_currencies()
      refute Map.has_key?(map, :ZZ)
    end
  end

  describe "currency_from_locale/1" do
    test "returns currency from territory" do
      {:ok, tag} = Localize.LanguageTag.parse("en-US")
      {:ok, tag} = Localize.LanguageTag.canonicalize(tag)
      assert {:ok, :USD} = Currency.currency_from_locale(tag)
    end

    test "returns currency from cu extension" do
      {:ok, tag} = Localize.LanguageTag.parse("en-US-u-cu-eur")
      {:ok, tag} = Localize.LanguageTag.canonicalize(tag)
      assert {:ok, :EUR} = Currency.currency_from_locale(tag)
    end

    test "accepts a string locale identifier" do
      assert {:ok, :AUD} = Currency.currency_from_locale("en-AU")
    end

    test "accepts an atom locale identifier" do
      assert {:ok, :USD} = Currency.currency_from_locale(:en)
    end
  end

  describe "currency_format_from_locale/1" do
    test "returns :currency by default" do
      {:ok, tag} = Localize.LanguageTag.parse("en-US")
      {:ok, tag} = Localize.LanguageTag.canonicalize(tag)
      assert {:ok, :currency} = Currency.currency_format_from_locale(tag)
    end

    test "returns :accounting for cf-account" do
      {:ok, tag} = Localize.LanguageTag.parse("en-US-u-cf-account")
      {:ok, tag} = Localize.LanguageTag.canonicalize(tag)
      assert {:ok, :accounting} = Currency.currency_format_from_locale(tag)
    end

    test "accepts a string locale identifier" do
      assert {:ok, :currency} = Currency.currency_format_from_locale("en-US")
    end
  end

  describe "current_currency_from_locale/1" do
    test "returns currency for a language tag" do
      {:ok, tag} = Localize.LanguageTag.parse("en-AU")
      {:ok, tag} = Localize.LanguageTag.canonicalize(tag)
      assert {:ok, :AUD} = Currency.current_currency_from_locale(tag)
    end

    test "accepts a string locale identifier" do
      assert {:ok, :USD} = Currency.current_currency_from_locale("en-US")
    end

    test "accepts an atom locale identifier" do
      assert {:ok, _currency} = Currency.current_currency_from_locale(:en)
    end
  end

  describe "struct" do
    test "has expected default values" do
      currency = struct!(Currency)
      assert currency.code == nil
      assert currency.name == ""
      assert currency.symbol == ""
      assert currency.digits == 0
      assert currency.tender == false
    end
  end

  describe "locale-specific currency functions" do
    test "currency_for_code returns localized currency data" do
      assert {:ok, currency} = Currency.currency_for_code(:USD)
      assert currency.code == :USD
      assert currency.name == "US Dollar"
      assert currency.symbol == "$"
      assert currency.digits == 2
    end

    test "currency_for_code with locale option" do
      assert {:ok, currency} = Currency.currency_for_code(:USD, locale: :en)
      assert currency.name == "US Dollar"
    end

    test "currency_for_code returns error for unknown currency" do
      assert {:error, %Localize.UnknownCurrencyError{}} =
               Currency.currency_for_code(:ZZZ)
    end

    test "currency_for_code returns CurrencyNotLocalizedError for valid currency missing in locale" do
      # VED (Bolívar Soberano) and UYW (Uruguayan Nominal Wage Index Unit) are
      # tender currencies whose CLDR display names exist in :en but not in many
      # other locales. Without :fallback, the request must fail explicitly
      # rather than returning {:ok, nil} or masking as UnknownCurrencyError.
      assert {:error, %Localize.CurrencyNotLocalizedError{currency: :VED, locale: :es}} =
               Currency.currency_for_code(:VED, locale: :es)

      assert {:error, %Localize.CurrencyNotLocalizedError{currency: :UYW, locale: :de}} =
               Currency.currency_for_code(:UYW, locale: :de)
    end

    test "currency_for_code with fallback: true walks the locale chain" do
      assert {:ok, currency} = Currency.currency_for_code(:VED, locale: :es, fallback: true)
      assert currency.code == :VED
      assert is_binary(currency.name)

      assert {:ok, currency} = Currency.currency_for_code(:UYW, locale: :de, fallback: true)
      assert currency.code == :UYW
      assert is_binary(currency.name)
    end

    test "currency_for_code with fallback: true still errors for unknown codes" do
      assert {:error, %Localize.UnknownCurrencyError{}} =
               Currency.currency_for_code(:ZZZ, locale: :es, fallback: true)
    end

    test "currency_for_code with fallback: true uses requested locale when data exists" do
      # When the requested locale already has the currency, fallback must not
      # change the answer.
      assert {:ok, currency} = Currency.currency_for_code(:USD, locale: :fr, fallback: true)
      assert currency.code == :USD
      assert currency.name == "dollar des États-Unis"
    end

    test "currencies_for_locale returns all currencies for a locale" do
      assert {:ok, currencies} = Currency.currencies_for_locale(:en)
      assert is_map(currencies)
      assert Map.has_key?(currencies, :USD)
      assert %Currency{} = currencies[:USD]
    end

    test "currencies_for_locale with string locale" do
      assert {:ok, currencies} = Currency.currencies_for_locale("en")
      assert Map.has_key?(currencies, :USD)
    end

    test "currency_strings returns inverted string map" do
      assert {:ok, strings} = Currency.currency_strings(:en)
      assert is_map(strings)
      assert strings["us dollar"] == :USD || strings["us dollars"] == :USD
    end

    test "display_name returns the currency name" do
      assert {:ok, "US Dollar"} = Currency.display_name(:USD)
    end

    test "display_name with struct" do
      currency = struct!(Currency, name: "Euro", code: :EUR)
      assert {:ok, "Euro"} = Currency.display_name(currency)
    end

    test "display_name with nil name returns error" do
      currency = struct!(Currency, name: nil, code: :XYZ)

      assert {:error, %Localize.CurrencyNoDisplayNameError{}} =
               Currency.display_name(currency)
    end

    test "pluralize returns singular form" do
      assert {:ok, "US dollar"} = Currency.pluralize(1, :USD)
    end

    test "pluralize returns plural form" do
      assert {:ok, "US dollars"} = Currency.pluralize(3, :USD)
    end
  end

  describe "currencies_for_locale/2 filtering options" do
    test "filtering by only: :current excludes historic currencies" do
      {:ok, current} = Currency.currencies_for_locale(:en, only: :current)
      refute Map.has_key?(current, :SDP)
      assert Map.has_key?(current, :USD)
    end

    test "filtering by only: :historic includes historic currencies" do
      {:ok, historic} = Currency.currencies_for_locale(:en, only: :historic)
      assert Map.has_key?(historic, :SDP)
      assert Map.has_key?(historic, :ZWR)
    end

    test "filtering by only: :tender includes only tender currencies" do
      {:ok, tender} = Currency.currencies_for_locale(:en, only: :tender)

      Enum.each(tender, fn {_code, currency} ->
        assert Currency.tender?(currency)
      end)
    end

    test "filtering by only: :unannotated excludes annotated currencies" do
      {:ok, unannotated} = Currency.currencies_for_locale(:en, only: :unannotated)

      Enum.each(unannotated, fn {_code, currency} ->
        refute String.contains?(currency.name, "(")
      end)
    end

    test "filtering with only: :all returns all currencies" do
      {:ok, all} = Currency.currencies_for_locale(:en, only: :all)
      assert map_size(all) > 200
    end

    test "filtering with :except removes currencies" do
      {:ok, all} = Currency.currencies_for_locale(:en)
      {:ok, no_historic} = Currency.currencies_for_locale(:en, except: :historic)
      assert map_size(no_historic) < map_size(all)
    end

    test "a list filter combines statuses and currency codes" do
      {:ok, filtered} = Currency.currencies_for_locale(:en, only: [:current, :ZWR])
      assert Map.has_key?(filtered, :USD)
      assert Map.has_key?(filtered, :ZWR)
      refute Map.has_key?(filtered, :SDP)
    end
  end

  # Invokes a currency function through variable function-name and
  # argument bindings so the deliberately removed positional-filter
  # form stays opaque to both the compiler's type analysis (a direct
  # ill-typed call warns) and credo's Refactor.Apply check (which
  # flags apply with a literal argument list).
  defp positional_filter_outcome(function, arguments) do
    apply(Currency, function, arguments)
  end

  describe "removed positional filter forms" do
    test "a positional :only filter is an error" do
      assert {:error, %Localize.InvalidValueError{}} =
               positional_filter_outcome(:currencies_for_locale, [:en, :historic])
    end

    test "a positional list filter is an error rather than being misread as options" do
      assert {:error, %Localize.InvalidValueError{}} =
               positional_filter_outcome(:currencies_for_locale, [:en, [:current, :ZWR]])
    end

    test "the strings variant returns the error and the bang variants raise it" do
      assert {:error, %Localize.InvalidValueError{}} =
               positional_filter_outcome(:currency_strings, [:en, :current])

      assert_raise Localize.InvalidValueError, fn ->
        positional_filter_outcome(:currencies_for_locale!, [:en, :current])
      end

      assert_raise Localize.InvalidValueError, fn ->
        positional_filter_outcome(:currency_strings!, [:en, :current])
      end
    end
  end

  describe "currency predicates" do
    test "current?/1 returns true for active currencies" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      assert Currency.current?(currencies[:USD])
      assert Currency.current?(currencies[:EUR])
    end

    test "historic?/1 returns true for currencies with nil iso_digits" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      assert Currency.historic?(currencies[:SDP])
      assert Currency.historic?(currencies[:ZWR])
    end

    test "historic?/1 returns false for active currencies" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      refute Currency.historic?(currencies[:USD])
    end

    test "tender?/1 returns true for legal tender" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      assert Currency.tender?(currencies[:USD])
    end

    test "annotated?/1 returns true for currencies with annotations" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      # USN has "(Next day)" annotation
      assert Currency.annotated?(currencies[:USN])
    end

    test "unannotated?/1 returns true for currencies without annotations" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      assert Currency.unannotated?(currencies[:USD])
    end
  end

  describe "symbol/2 with a currency code" do
    test "resolves a code the process locale has no data for" do
      {:ok, _} = Localize.put_locale(:ady)

      assert Currency.symbol(:KWD) == {:ok, "KWD"}
    end
  end

  describe "symbol/2 with :variant" do
    # Expected symbols come from the CLDR source rather than library output.
    # cldr-numbers-full/main/hy/currencies.json gives AMD the triple symbol
    # "֏", symbol-alt-narrow "֏", symbol-alt-variant "դր."; ru gives UAH "₴",
    # "₴", "грн."; en gives SAR "SAR" with symbol-alt-variant "⃁" and no
    # symbol-alt-narrow.
    test "prefers the variant symbol over the standard and narrow forms" do
      {:ok, amd} = Currency.currency_for_code(:AMD, locale: "hy")

      assert Currency.symbol(amd, :variant) == {:ok, "դր."}
      assert Currency.symbol(amd, :symbol) == {:ok, "֏"}
      assert Currency.symbol(amd, :narrow) == {:ok, "֏"}
    end

    test "resolves per locale" do
      {:ok, uah} = Currency.currency_for_code(:UAH, locale: "ru")
      assert Currency.symbol(uah, :variant) == {:ok, "грн."}

      # en has no symbol-alt-variant for UAH, so it falls back to the symbol.
      {:ok, uah} = Currency.currency_for_code(:UAH, locale: "en")
      assert Currency.symbol(uah, :variant) == {:ok, "UAH"}
    end

    test "a variant with no narrow counterpart still resolves both kinds" do
      {:ok, sar} = Currency.currency_for_code(:SAR, locale: "en")

      assert Currency.symbol(sar, :variant) == {:ok, "⃁"}
      assert Currency.symbol(sar, :narrow) == {:ok, "SAR"}
    end

    test "falls back to the standard symbol when the currency has no variant" do
      {:ok, usd} = Currency.currency_for_code(:USD, locale: "en")

      assert usd.variant_symbol == nil
      assert Currency.symbol(usd, :variant) == {:ok, "$"}
    end

    test "falls back to the ISO code when the currency has neither" do
      currency = struct!(Currency, code: :XYZ, symbol: nil, variant_symbol: nil)
      assert Currency.symbol(currency, :variant) == {:ok, "XYZ"}
    end
  end

  describe "currency_strings edge cases" do
    test "dollar sign maps to USD in en locale" do
      {:ok, strings} = Currency.currency_strings(:en)
      assert strings["$"] == :USD
    end

    test "narrow symbol R maps to ZAR in en locale" do
      {:ok, strings} = Currency.currency_strings(:en)
      assert strings["r"] == :ZAR
    end

    # Regression: a shared narrow symbol went to whichever currency the
    # locale's map yielded first, which follows atom-creation order.
    test "a narrow symbol shared by several current currencies is left out" do
      {:ok, strings} = Currency.currency_strings(:en)
      refute Map.has_key?(strings, "kr")
      refute Map.has_key?(strings, "rs")
    end

    test "a shared narrow symbol goes to the one current currency among historic ones" do
      {:ok, strings} = Currency.currency_strings(:en)
      assert strings["bs"] == :BOB
    end

    test "narrowing the currencies resolves a shared narrow symbol" do
      {:ok, strings} = Currency.currency_strings(:en, only: [:SEK])
      assert strings["kr"] == :SEK
    end

    test "annotated currency names are preserved" do
      {:ok, currencies} = Currency.currencies_for_locale(:en)
      usn = currencies[:USN]
      assert usn.name =~ "(Next day)"
    end

    test "RTL markers are stripped from currency strings" do
      {:ok, strings} = Currency.currency_strings(:ar)
      # No string should end with the RTL mark
      rtl_mark = "\u200F"

      Enum.each(strings, fn {string, _code} ->
        refute String.ends_with?(string, rtl_mark),
               "String #{inspect(string)} should not end with RTL mark"
      end)
    end

    test "currency strings work with non-Latin locales" do
      {:ok, strings} = Currency.currency_strings(:ar)
      assert is_map(strings)
      assert map_size(strings) > 0
      assert Map.has_key?(strings, "mad")
    end
  end

  describe "strings_for_currency/2" do
    test "returns all string variants for a currency" do
      {:ok, strings} = Currency.strings_for_currency(:AUD, :en)
      assert is_list(strings)
      assert "aud" in strings
      assert "australian dollar" in strings || "australian dollars" in strings
    end

    test "returns strings for a string currency code" do
      {:ok, strings} = Currency.strings_for_currency("USD", :en)
      assert "usd" in strings
      assert "us dollar" in strings
    end

    test "includes symbol strings" do
      {:ok, strings} = Currency.strings_for_currency(:AUD, :en)
      assert "a$" in strings
    end

    test "returns error for unknown currency" do
      assert {:error, %Localize.UnknownCurrencyError{}} =
               Currency.strings_for_currency(:ZZZ, :en)
    end
  end

  describe "bang versions" do
    test "currency_for_code! returns currency struct" do
      currency = Currency.currency_for_code!(:USD)
      assert %Currency{} = currency
      assert currency.code == :USD
      assert currency.name == "US Dollar"
    end

    test "currency_for_code! raises for unknown currency" do
      assert_raise Localize.UnknownCurrencyError, fn ->
        Currency.currency_for_code!(:ZZZ)
      end
    end

    test "currencies_for_locale! returns currencies map" do
      currencies = Currency.currencies_for_locale!(:en)
      assert is_map(currencies)
      assert Map.has_key?(currencies, :USD)
    end

    test "currencies_for_locale! with filter" do
      current = Currency.currencies_for_locale!(:en, only: :current)
      assert Map.has_key?(current, :USD)
      refute Map.has_key?(current, :SDP)
    end

    test "currency_strings! returns string map" do
      strings = Currency.currency_strings!(:en)
      assert is_map(strings)
      assert strings["us dollar"] == :USD
    end

    test "display_name! returns name string" do
      assert "US Dollar" = Currency.display_name!(:USD)
    end

    test "display_name! raises for currency with no name" do
      currency = struct!(Currency, name: nil, code: :XYZ)

      # `apply/3` is type-opaque so the Elixir 1.20 type checker does
      # not flag this deliberate contract-violation test — we want to
      # exercise the runtime guard against a name-less currency.
      assert_raise Localize.CurrencyNoDisplayNameError, fn ->
        # credo:disable-for-next-line Credo.Check.Refactor.Apply
        apply(Currency, :display_name!, [currency])
      end
    end
  end

  describe "current_currency_for_territory edge cases" do
    test "Antarctica has no current currency" do
      assert is_nil(Currency.current_currency_for_territory(:AQ))
    end
  end

  # Regression: each of these public entry points used to call
  # `String.to_atom/1` on the binary input BEFORE checking membership
  # in the validity set, so an attacker could grow the atom table
  # unboundedly. Atomisation is now gated on `Helpers.existing_atom/1`.
  #
  # We verify by feeding a unique bogus string into each entry point
  # and asserting the atom doesn't exist after the call — checking
  # `:erlang.system_info(:atom_count)` would race with concurrent
  # async tests creating unrelated atoms.
  describe "atom-table bound on unknown binary input" do
    test "validate_currency does not create an atom for unknown code" do
      bogus = "ZZZ_validate_currency_#{System.unique_integer([:positive])}"
      assert {:error, _} = Currency.validate_currency(bogus)
      assert {:error, _} = Currency.validate_currency(String.downcase(bogus))
      assert nil == Localize.Utils.Helpers.existing_atom(bogus)
      assert nil == Localize.Utils.Helpers.existing_atom(String.upcase(bogus))
    end

    test "territory_currencies does not create an atom for unknown territory" do
      bogus = "ZZZ_territory_#{System.unique_integer([:positive])}"
      assert {:error, _} = Currency.territory_currencies(bogus)
      assert nil == Localize.Utils.Helpers.existing_atom(bogus)
      assert nil == Localize.Utils.Helpers.existing_atom(String.upcase(bogus))
    end

    test "current_currency_for_territory does not create an atom for unknown territory" do
      bogus = "ZZZ_current_#{System.unique_integer([:positive])}"
      assert is_nil(Currency.current_currency_for_territory(bogus))
      assert nil == Localize.Utils.Helpers.existing_atom(bogus)
      assert nil == Localize.Utils.Helpers.existing_atom(String.upcase(bogus))
    end

    test "currencies_for_locale filter does not create an atom for unknown code" do
      bogus = "ZZZ_filter_#{System.unique_integer([:positive])}"
      # `only` accepts a list of filter terms including bare currency
      # codes. Unknown binary codes must filter to no rows without
      # atomising.
      assert {:ok, result} = Currency.currencies_for_locale(:en, only: [bogus])
      assert result == %{}
      assert nil == Localize.Utils.Helpers.existing_atom(bogus)
    end
  end

  describe "rounding_terms/2" do
    test "gives the digits and the increment of each choice" do
      assert Localize.Currency.rounding_terms(:CHF) == {:ok, {2, 1}}
      assert Localize.Currency.rounding_terms(:CHF, currency_digits: :cash) == {:ok, {2, 5}}
      assert Localize.Currency.rounding_terms(:IRR) == {:ok, {0, 1}}
      assert Localize.Currency.rounding_terms(:IRR, currency_digits: :iso) == {:ok, {2, 1}}
      assert Localize.Currency.rounding_terms(:ADP, currency_digits: :iso) == {:ok, {0, 1}}
      assert Localize.Currency.rounding_terms("usd", currency_digits: 4) == {:ok, {4, 1}}
      assert Localize.Currency.rounding_terms(:USD, currency_digits: nil) == {:ok, {2, 1}}
    end

    test "reads a custom currency's own digits and increment" do
      currency = struct(Localize.Currency, code: :XAE, digits: 2, rounding: 5, cash_digits: 0)

      assert Localize.Currency.rounding_terms(currency) == {:ok, {2, 5}}
      assert Localize.Currency.rounding_terms(currency, currency_digits: :iso) == {:ok, {0, 1}}
      assert Localize.Currency.rounding_terms(currency, currency_digits: 1) == {:ok, {1, 1}}
    end

    test "returns an error for an unknown currency, an invalid choice or invalid terms" do
      assert {:error, %Localize.UnknownCurrencyError{}} = Localize.Currency.rounding_terms(:XYZ)

      for choice <- [:bogus, "iso", -1, 6144, 1.0, false] do
        assert {:error, %Localize.InvalidValueError{value: ^choice}} =
                 Localize.Currency.rounding_terms(:USD, currency_digits: choice)
      end

      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Currency.rounding_terms(struct(Localize.Currency, code: :XAE, digits: -1))

      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Currency.rounding_terms(
                 struct(Localize.Currency, code: :XAE, rounding: -5)
               )

      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Currency.rounding_terms(:USD, :bad)
    end
  end

  describe "round/3" do
    test "rounds to the currency's digits and increment" do
      assert Localize.Currency.round(Decimal.new("1.749"), :USD) == {:ok, Decimal.new("1.75")}
      assert Localize.Currency.round(Decimal.new("7"), :USD) == {:ok, Decimal.new("7.00")}
      assert Localize.Currency.round(3, :KWD) == {:ok, Decimal.new("3.000")}

      assert Localize.Currency.round(19.99, :USD, currency_digits: :iso) ==
               {:ok, Decimal.new("19.99")}

      assert Localize.Currency.round(Decimal.new("1.23"), :CHF, currency_digits: :cash) ==
               {:ok, Decimal.new("1.25")}

      assert Localize.Currency.round(Decimal.new("-1.23"), :CHF,
               currency_digits: :cash,
               rounding_mode: :floor
             ) ==
               {:ok, Decimal.new("-1.25")}

      assert Localize.Currency.round(Decimal.new("1.5"), :IRR) == {:ok, Decimal.new("2")}

      assert Localize.Currency.round(Decimal.new("1.5"), :IRR, currency_digits: :iso) ==
               {:ok, Decimal.new("1.50")}
    end

    test "rounds half even by default" do
      assert Localize.Currency.round(Decimal.new("2.5"), :JPY) == {:ok, Decimal.new("2")}

      assert Localize.Currency.round(Decimal.new("2.5"), :JPY, rounding_mode: :half_up) ==
               {:ok, Decimal.new("3")}
    end

    test "an explicit digit count rounds at its last digit, with no increment" do
      currency = struct(Localize.Currency, code: :XAE, digits: 2, rounding: 5)

      assert Localize.Currency.round(Decimal.new("7.123"), currency) == {:ok, Decimal.new("7.10")}

      assert Localize.Currency.round(Decimal.new("7.123"), currency, currency_digits: 1) ==
               {:ok, Decimal.new("7.1")}
    end

    test "is exact for an amount of any width" do
      amount = Decimal.new("123456789012345678901234567890.125")

      assert Localize.Currency.round(amount, :USD) ==
               {:ok, Decimal.new("123456789012345678901234567890.12")}

      tiny = struct(Decimal, sign: 1, coef: 1, exp: -6000)
      assert Localize.Currency.round(tiny, :USD) == {:ok, Decimal.new("0.00")}
      assert Localize.Currency.round(tiny, :USD, rounding_mode: :up) == {:ok, Decimal.new("0.01")}
    end

    test "keeps the sign of an amount that rounds to zero" do
      assert Localize.Currency.round(Decimal.new("-0.004"), :USD) == {:ok, Decimal.new("-0.00")}

      assert {:ok, %Decimal{sign: -1, coef: 0}} =
               Localize.Currency.round(Decimal.new("-0.4"), :JPY)

      assert {:ok, %Decimal{sign: 1, coef: 0}} =
               Localize.Currency.round(Decimal.new("0.4"), :JPY)
    end

    test "returns NaN and infinity unchanged" do
      assert {:ok, %Decimal{coef: :NaN}} =
               Localize.Currency.round(Decimal.new("NaN"), :USD)

      assert {:ok, %Decimal{coef: :inf, sign: -1}} =
               Localize.Currency.round(Decimal.new("-Inf"), :USD)
    end

    test "returns an error for invalid input" do
      for amount <- [
            "1.5",
            nil,
            :"",
            struct(Decimal, sign: 1, coef: 1, exp: 7000),
            struct(Decimal, sign: 1, coef: 1.5, exp: -3),
            struct(Decimal, sign: 1, coef: -15, exp: -3),
            struct(Decimal, sign: 0, coef: 15, exp: -3),
            struct(Decimal, sign: 1, coef: 15, exp: 1.0),
            struct(Decimal, sign: 1, coef: :foo, exp: 0),
            struct(Decimal, sign: 1, coef: 1, exp: -7000)
          ] do
        assert {:error, %Localize.InvalidValueError{}} = Localize.Currency.round(amount, :USD)
      end

      assert {:error, %Localize.InvalidValueError{expected: :rounding_mode}} =
               Localize.Currency.round(Decimal.new("1.5"), :USD, rounding_mode: :bogus)

      # `false` is not a mode; only an absent or `nil` mode is the default.
      for mode <- [false, true, "up", 1] do
        assert {:error, %Localize.InvalidValueError{expected: :rounding_mode, value: ^mode}} =
                 Localize.Currency.round(Decimal.new("1.235"), :CHF, rounding_mode: mode)
      end

      assert Localize.Currency.round(Decimal.new("1.235"), :CHF, rounding_mode: nil) ==
               {:ok, Decimal.new("1.24")}

      assert {:error, %Localize.UnknownCurrencyError{}} = Localize.Currency.round(1, :XYZ)
      assert {:error, %Localize.InvalidValueError{}} = Localize.Currency.round(1, :USD, :bad)
    end

    # A rounded amount formats as it was rounded: the formatter and round/3
    # read the same terms, for every known currency and every choice.
    test "agrees with Localize.Number.to_string/2" do
      amounts =
        ~w(0 -0 0.005 0.025 0.075 0.25 1.749 2.5 19.99 1234.5678 -0.004 -0.075 -0.25 -0.4 -7.125)

      for code <- Localize.Currency.known_currency_codes(),
          choice <- [:accounting, :cash, :iso, 0, 3],
          amount <- Enum.map(amounts, &Decimal.new/1) do
        options = [locale: :en, currency: code, currency_digits: choice]
        {:ok, rounded} = Localize.Currency.round(amount, code, currency_digits: choice)

        assert Localize.Number.to_string(amount, options) ==
                 Localize.Number.to_string(rounded, options),
               inspect({code, choice, amount})
      end
    end

    test "agrees with Localize.Number.to_string/2 in every rounding mode, for every kind of number" do
      amounts = [0, 7, -12, 1235, 0.025, -0.075, 1.749, 2.5, -7.125, 1234.5678]
      modes = [nil, :down, :up, :ceiling, :floor, :half_up, :half_down, :half_even]

      for code <- [:USD, :CHF, :JPY, :BHD, :CAD],
          choice <- [:accounting, :cash, :iso, 0, 3],
          mode <- modes,
          amount <- amounts ++ Enum.map(amounts, &Decimal.new(to_string(&1))) do
        options = [currency_digits: choice, rounding_mode: mode]
        {:ok, rounded} = Localize.Currency.round(amount, code, options)
        options = [locale: :en, currency: code] ++ options

        assert Localize.Number.to_string(amount, options) ==
                 Localize.Number.to_string(rounded, options),
               inspect({code, choice, mode, amount})
      end
    end
  end
end
