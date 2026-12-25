defmodule Localize.Number.ApiCoverageTest do
  use ExUnit.Case, async: true

  alias Localize.Number
  alias Localize.Number.Format.Options

  describe "to_string!/2" do
    test "returns the string directly" do
      assert Number.to_string!(1234) == "1,234"
    end

    test "raises on an invalid locale" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_string!(123, locale: "xx")
      end
    end
  end

  describe "to_string/2 with a validated Options struct" do
    test "formats without re-validating" do
      {:ok, options} = Options.validate_options(12, locale: "en", format: :standard)
      assert Number.to_string(12, options) == {:ok, "12"}
    end
  end

  describe "to_string/2 with the NIF backend" do
    @describetag :nif

    test "formats a number" do
      if Localize.Nif.available?() do
        assert Number.to_string(1234.5, backend: :nif) == {:ok, "1,234.5"}
      end
    end

    test "returns an error for an invalid locale" do
      if Localize.Nif.available?() do
        assert {:error, %Localize.InvalidLocaleError{}} =
                 Number.to_string(1, backend: :nif, locale: "zz-bogus")
      end
    end

    test "formats a number of any size, and an infinity" do
      for number <- [Integer.pow(10, 40), Decimal.new("Infinity"), Decimal.new("NaN")] do
        assert Number.to_string(number, locale: :en, backend: :nif) ==
                 Number.to_string(number, locale: :en, backend: :elixir)
      end
    end

    test "writes the fraction digits of the locale's pattern" do
      for number <- [1.23456, 0.0005, 0.0015, -0.0004, Decimal.new("1.0005")],
          locale <- [:en, :de, :ar, :hi],
          options = [locale: locale] do
        assert Number.to_string(number, [backend: :nif] ++ options) ==
                 Number.to_string(number, options)
      end

      assert Number.to_string(1.23456, locale: :en, backend: :nif) == {:ok, "1.235"}

      # A currency has digits of its own.
      assert Number.to_string(1.23456, locale: :en, currency: :KWD, backend: :nif) ==
               Number.to_string(1.23456, locale: :en, currency: :KWD)
    end

    test "a number system with rules is written in Elixir" do
      for {locale, expected} <- [
            {"zh-u-nu-hans", "一千二百三十四"},
            {"ta-u-nu-taml", "௲௨௱௩௰௪"},
            {"en-u-nu-roman", "MCCXXXIV"}
          ] do
        options = [locale: locale, backend: :nif]

        assert Number.to_string(1234, options) == {:ok, expected}

        assert Localize.Message.format("{$n :number}", %{"n" => 1234}, [bidi: :none] ++ options) ==
                 {:ok, expected}

        assert Number.to_string(1234, [currency: :USD] ++ options) ==
                 Number.to_string(1234, currency: :USD, locale: locale)
      end
    end

    test "a message writes the fraction digits of the locale's pattern" do
      options = [locale: :en, backend: :nif, bidi: :none]

      for {message, bindings, expected} <- [
            {"{$n :number}", %{"n" => 1.23456}, "1.235"},
            {"{$n}", %{"n" => 1.23456}, "1.235"},
            {"{$n :number}", %{"n" => "1.23456"}, "1.235"},
            {"{$n :number}", %{"n" => 1.2e-7}, "0"},
            {"{$n :number}", %{"n" => "1.2e-7"}, "0"},
            {"{1.23456 :number}", %{}, "1.235"},
            {"{$n :number maximumFractionDigits=5}", %{"n" => 1.23456}, "1.23456"},
            {"{$n :number}", %{"n" => 1.5}, "1.5"}
          ] do
        assert Localize.Message.format(message, bindings, options) == {:ok, expected}
      end

      {:ok, parsed} = Localize.Message.parse("{1.23456 :number}")
      assert Localize.Message.format(parsed, %{}, options) == {:ok, "1.235"}
    end

    test "an option ICU is not given is formatted in Elixir" do
      for {options, expected} <- [
            {[format: :percent], "123,450%"},
            {[format: "0000.00"], "1234.50"},
            {[min_fractional_digits: 3], "1,234.500"},
            {[fractional_digits: 0], "1,234"},
            {[use_grouping: :never], "1234.5"},
            {[number_system: :arab], "١٬٢٣٤٫٥"},
            {[sign_display: :always], "+1,234.5"},
            {[currency: :EUR, format: :short], "€1.2K"},
            {[currency: :EUR, fractional_digits: 1], "€1,234.5"}
          ] do
        assert Number.to_string(1234.5, [locale: :en, backend: :nif] ++ options) ==
                 {:ok, expected}
      end

      assert {:error, %Localize.InvalidValueError{}} =
               Number.to_string(1, locale: :en, backend: :nif, format: "0#0.0.0")

      assert {:error, %Localize.UnknownCurrencyError{currency: :ZZZ}} =
               Number.to_string(1, locale: :en, backend: :nif, currency: :ZZZ)
    end

    test "a message formats a number with its options" do
      for {message, expected} <- [
            {"{$n :number minimumFractionDigits=3}", "1,234.500"},
            {"{$n :number useGrouping=never}", "1234.5"}
          ] do
        assert Localize.Message.format(message, %{"n" => 1234.5}, locale: :en, backend: :nif) ==
                 {:ok, expected}
      end
    end

    test "returns an exception for an invalid currency" do
      for currency <- [{1}, "TOOLONG"], backend <- [:nif, :elixir] do
        assert {:error, %Localize.UnknownCurrencyError{}} =
                 Number.to_string(1, locale: :en, currency: currency, backend: backend)
      end
    end
  end

  describe "range and approximation wrappers" do
    test "to_range_string/3 with approximate: true uses the approximately pattern" do
      # Regression: the range end used to be silently dropped ("~3").
      assert Number.to_range_string(3, 5, approximate: true) == {:ok, "~3–5"}
    end

    test "to_range_string!/3 returns the string directly" do
      assert Number.to_range_string!(3, 5) == "3–5"
    end

    test "to_range_string!/3 raises on error" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_range_string!(3, 5, locale: "xx")
      end
    end

    test "to_range_string!/2 accepts a Range" do
      assert Number.to_range_string!(3..5, []) == "3–5"
    end

    test "to_range_string!/2 raises on error" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_range_string!(3..5, locale: "xx")
      end
    end

    test "to_at_least_string!/2 returns the string directly" do
      assert Number.to_at_least_string!(5) == "5+"
    end

    test "to_at_least_string!/2 raises on error" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_at_least_string!(5, locale: "xx")
      end
    end

    test "to_at_most_string/2 and its bang variant" do
      assert Number.to_at_most_string(5) == {:ok, "≤5"}
      assert Number.to_at_most_string!(5) == "≤5"

      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_at_most_string!(5, locale: "xx")
      end
    end

    test "to_approximately_string!/2 returns the string directly" do
      assert Number.to_approximately_string!(5) == "~5"
    end

    test "to_approximately_string!/2 raises on error" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_approximately_string!(5, locale: "xx")
      end
    end
  end

  describe "ratio wrappers" do
    test "to_ratio_string!/2 returns the string directly" do
      assert Number.to_ratio_string!(0.25) == "1⁄4"
    end

    test "to_ratio_string!/2 raises on error" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Number.to_ratio_string!(0.1, locale: "xx")
      end
    end
  end

  describe "parser delegates" do
    test "scan/2 tokenizes numbers out of a string" do
      assert Number.scan("100 dollars and 50 cents") == [100, " dollars and ", 50, " cents"]
    end

    test "parse/2 parses a grouped decimal string" do
      assert Number.parse("1,234.56") == {:ok, 1234.56}
    end

    test "resolve_currencies/2 resolves currency tokens in a list" do
      assert Number.resolve_currencies(["100", "USD"]) == ["100", :USD]
    end

    test "resolve_currency/2 resolves a single currency string" do
      assert Number.resolve_currency("USD") == [:USD]
    end

    test "resolve_pers/2 resolves percent tokens in a list" do
      assert Number.resolve_pers(["5", "%"]) == ["5", :percent]
    end

    test "resolve_per/2 resolves a single percent string" do
      assert Number.resolve_per("%") == [:percent]
    end
  end

  describe "a pre-validated options struct" do
    # The sign pattern used to be fixed when the options were validated, so a
    # struct validated with `0` formatted every number as positive and one
    # validated with `-1` formatted every number as negative.
    test "formats a negative number as negative when validated with 0" do
      {:ok, options} = Options.validate_options(0, locale: :en, currency: :CHF)
      assert Number.to_string(-70, options) == {:ok, "-CHF\u00A070.00"}
    end

    test "formats a positive number as positive when validated with -1" do
      {:ok, options} = Options.validate_options(-1, locale: :en, currency: :CHF)
      assert Number.to_string(70, options) == {:ok, "CHF\u00A070.00"}
    end

    test "takes the sign from each number in a compact format" do
      {:ok, options} = Options.validate_options(0, locale: :en, format: :decimal_short)
      assert Number.to_string(-7000, options) == {:ok, "-7K"}
    end

    test "formats a Decimal NaN without a sign when validated with -1" do
      {:ok, options} = Options.validate_options(-1, locale: :en)
      assert Number.to_string(Decimal.new("NaN"), options) == {:ok, "NaN"}
    end

    test "gives the same result as formatting without a validated struct" do
      for {number, opts} <- [
            {-70, [locale: :en, currency: :CHF]},
            {-7000, [locale: :en, format: :decimal_short]},
            {-0.0, [locale: :en]},
            {0, [locale: :en]}
          ] do
        {:ok, options} = Options.validate_options(0, opts)

        assert Number.to_string(number, options) == Number.to_string(number, opts),
               "#{inspect(number)} with #{inspect(opts)} differed between the two paths"
      end
    end

    test "parts for a negative number start with a minus sign" do
      {:ok, options} = Options.validate_options(0, locale: :en, currency: :CHF)

      assert {:ok, [%{type: :minus_sign, value: "-"} | _rest]} =
               Localize.Number.Formatter.Decimal.to_parts(-70, options.format, options)
    end
  end

  describe "number system overrides" do
    test "a number system the locale does not list formats with that system's digits" do
      # Per TR35/ICU any CLDR numbering system is honoured; formats
      # and symbols inherit from the locale's default system.
      assert {:ok, "๑,๒๓๔"} =
               Number.to_string(1234, format: :standard, number_system: :thai)
    end

    test "an unknown number system returns an error" do
      assert {:error, %Localize.UnknownNumberSystemError{}} =
               Number.to_string(1234, format: :standard, number_system: :nonsense_xyz)
    end
  end
end
