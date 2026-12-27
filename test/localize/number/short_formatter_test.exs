defmodule Localize.Number.ShortFormatterTest do
  use ExUnit.Case, async: true

  describe "short decimal formatting" do
    test "short format for thousands" do
      # ICU compact default: at most two significant digits on the
      # mantissa, so 1234 renders "1.2K" (not "1K").
      assert {:ok, "1.2K"} = Localize.Number.to_string(1234, format: :decimal_short)
    end

    test "short format for millions" do
      assert {:ok, "523M"} = Localize.Number.to_string(523_456_789, format: :decimal_short)
    end

    test "short format for billions" do
      assert {:ok, "7.2B"} = Localize.Number.to_string(7_234_567_890, format: :decimal_short)
    end

    test "short format below 1000 uses standard" do
      assert {:ok, "123"} = Localize.Number.to_string(123, format: :decimal_short)
    end

    test "short format for Decimal" do
      assert {:ok, "1M"} =
               Localize.Number.to_string(Decimal.new(1_000_000), format: :decimal_short)
    end

    test "short format for negative Decimal" do
      assert {:ok, "-1M"} =
               Localize.Number.to_string(Decimal.new(-1_000_000), format: :decimal_short)
    end

    test "short format for negative number" do
      assert {:ok, "-100K"} =
               Localize.Number.to_string(Decimal.new(-100_000), format: :decimal_short)
    end
  end

  describe "long decimal formatting" do
    test "long format for thousands" do
      {:ok, result} = Localize.Number.to_string(1234, format: :decimal_long)
      assert String.contains?(result, "thousand")
    end

    test "long format for millions" do
      {:ok, result} = Localize.Number.to_string(7_000_000, format: :decimal_long)
      assert String.contains?(result, "million")
    end
  end

  describe ":short and :long format aliases" do
    test ":short resolves to :decimal_short without a currency" do
      assert Localize.Number.to_string(1234, format: :short) ==
               Localize.Number.to_string(1234, format: :decimal_short)
    end

    test ":long resolves to :decimal_long without a currency" do
      assert Localize.Number.to_string(1234, format: :long) ==
               Localize.Number.to_string(1234, format: :decimal_long)
    end

    test ":short resolves to :currency_short with a currency" do
      assert Localize.Number.to_string(1234, format: :short, currency: :USD) ==
               Localize.Number.to_string(1234, format: :currency_short, currency: :USD)

      assert {:ok, "$1.2K"} = Localize.Number.to_string(1234, format: :short, currency: :USD)
    end

    test ":long resolves to :currency_long with a currency" do
      assert Localize.Number.to_string(1234, format: :long, currency: :USD) ==
               Localize.Number.to_string(1234, format: :currency_long, currency: :USD)

      assert {:ok, "1,234.00 US dollars"} =
               Localize.Number.to_string(1234, format: :long, currency: :USD)
    end

    test "aliases honour number format options" do
      assert {:ok, "1.2K"} =
               Localize.Number.to_string(1234.5,
                 format: :short,
                 rounding_mode: :floor,
                 fractional_digits: 1
               )
    end
  end

  # https://github.com/elixir-localize/localize/issues/62: a Decimal zero
  # reached the rounding-carry step, which divides by the mantissa.
  describe "a Decimal zero in a compact format" do
    test "formats as the integer zero does" do
      assert {:ok, "0"} = Localize.Number.to_string(Decimal.new(0), format: :short)
      assert {:ok, "0"} = Localize.Number.to_string(Decimal.new("0.00"), format: :short)
      assert {:ok, "0"} = Localize.Number.to_string(Decimal.new(0), format: :long)

      assert {:ok, "$0"} =
               Localize.Number.to_string(Decimal.new(0), format: :currency_short, currency: :USD)
    end

    test "every zero form matches the integer or float zero in every compact format" do
      formats = [
        [format: :short],
        [format: :long],
        [format: :currency_short, currency: :USD],
        [format: :currency_long, currency: :USD],
        [format: :short, max_fractional_digits: 2]
      ]

      zeros = [
        {Decimal.new(0), 0},
        {Decimal.new("0.00"), 0},
        {Decimal.new("0E+5"), 0},
        {Decimal.new("-0"), -0.0},
        {Decimal.new("-0.000"), -0.0}
      ]

      for locale <- [:en, :de, :fr, :ja, :ar], format <- formats, {zero, number} <- zeros do
        options = [locale: locale] ++ format

        assert Localize.Number.to_string(zero, options) ==
                 Localize.Number.to_string(number, options),
               "#{inspect(zero)} with #{inspect(options)}"
      end
    end
  end

  # https://github.com/elixir-localize/localize/issues/64: the compact
  # default of two significant digits replaced a caller's own. As in
  # ECMA-402, significant digits replace the compact default and take
  # precedence over fraction digits; expected values are Intl.NumberFormat's.
  describe "rounding in a compact format" do
    test ":round_nearest rounds the number before it is abbreviated" do
      assert Localize.Number.to_string(1234, format: :short, round_nearest: 25) == {:ok, "1.2K"}

      assert Localize.Number.to_string(1234, format: :short, round_nearest: 500) ==
               {:ok, "1K"}

      assert Localize.Number.to_string(980, format: :short, round_nearest: 500) == {:ok, "1K"}
    end

    test "a cash increment is of the amount, not of the abbreviated number" do
      options = [
        locale: :en,
        format: :currency_short,
        currency: :CHF,
        currency_digits: :cash,
        max_fractional_digits: 2
      ]

      assert Localize.Number.to_string(1230, options) == {:ok, "CHF\u00A01.23K"}
      assert Localize.Number.to_string(1.23, options) == {:ok, "CHF\u00A01.25"}
    end

    test "a float is divided exactly" do
      options = [locale: :en, format: :short, max_fractional_digits: 16]

      assert Localize.Number.to_string(1234.565, options) == {:ok, "1.234565K"}
    end

    test "a negative number that rounds to zero keeps its sign" do
      options = [locale: :en, format: :short, fractional_digits: 0]

      assert Localize.Number.to_string(-0.4, options) == {:ok, "-0"}
      assert Localize.Number.to_string(-0.4, options ++ [sign_display: :negative]) == {:ok, "0"}
    end
  end

  describe "significant digits in a compact format" do
    test "a maximum replaces the compact default" do
      assert {:ok, "36.44M"} =
               Localize.Number.to_string(36_437_123,
                 format: :short,
                 max_significant_digits: 4
               )

      assert {:ok, "$142.9M"} =
               Localize.Number.to_string(142_934_567,
                 format: :short,
                 currency: :USD,
                 max_significant_digits: 4
               )

      assert {:ok, "1.234K"} =
               Localize.Number.to_string(1234, format: :short, max_significant_digits: 4)

      assert {:ok, "36.44 million"} =
               Localize.Number.to_string(36_437_123, format: :long, max_significant_digits: 4)
    end

    test "a negative number, a Decimal and a float round alike" do
      for value <- [-36_437_123, Decimal.new(-36_437_123), -36_437_123.0] do
        assert {:ok, "-36.44M"} =
                 Localize.Number.to_string(value, format: :short, max_significant_digits: 4)
      end
    end

    test "rounding that carries moves to the next magnitude" do
      assert {:ok, "1M"} =
               Localize.Number.to_string(999_950, format: :short, max_significant_digits: 4)

      assert {:ok, "1M"} =
               Localize.Number.to_string(999_950,
                 format: :short,
                 max_significant_digits: 4,
                 max_fractional_digits: 3
               )

      assert {:ok, "1.0M"} =
               Localize.Number.to_string(999_950,
                 format: :short,
                 min_significant_digits: 2,
                 max_significant_digits: 4
               )
    end

    test "a minimum alone leaves the maximum at ECMA-402's default of 21" do
      assert {:ok, "1.234K"} =
               Localize.Number.to_string(1234, format: :short, min_significant_digits: 3)

      assert {:ok, "36.437123M"} =
               Localize.Number.to_string(36_437_123,
                 format: :short,
                 min_significant_digits: 3
               )
    end

    test "significant digits take precedence over fraction digits" do
      for fraction <- [[max_fractional_digits: 3], [fractional_digits: 0]] do
        options = [format: :short, max_significant_digits: 4] ++ fraction
        assert {:ok, "36.44M"} = Localize.Number.to_string(36_437_123, options)
        assert {:ok, "0.008318"} = Localize.Number.to_string(0.00831765, options)
      end
    end

    test "the rounding priority chooses the precision a carry is checked at" do
      options = [format: :short, max_significant_digits: 4, max_fractional_digits: 3]

      assert {:ok, "999.95K"} =
               Localize.Number.to_string(999_950, options ++ [rounding_priority: :more_precision])

      assert {:ok, "1M"} =
               Localize.Number.to_string(999_950, options ++ [rounding_priority: :less_precision])

      assert {:ok, "36M"} =
               Localize.Number.to_string(36_437_123,
                 format: :short,
                 max_significant_digits: 4,
                 max_fractional_digits: 0,
                 rounding_priority: :less_precision
               )

      assert {:ok, "1M"} =
               Localize.Number.to_string(999_950, format: :short, fractional_digits: 0)
    end

    test "with no digit options the compact default still applies" do
      assert {:ok, "36M"} = Localize.Number.to_string(36_437_123, format: :short)
      assert {:ok, "1.2K"} = Localize.Number.to_string(1234, format: :short)
    end
  end

  describe "a number below the places written in a compact format" do
    test "two significant digits that need more than 6176 fraction digits are an error" do
      at_limit = Decimal.new(1, 123, -6177)
      beyond = Decimal.new(1, 123, -6178)
      deep = Decimal.new(-1, 123, -7002)

      assert {:ok, written} = Localize.Number.to_string(at_limit, format: :short)
      assert String.ends_with?(written, "12")
      assert byte_size(written) == 6178

      assert {:error, %Localize.InvalidValueError{value: ^beyond}} =
               Localize.Number.to_string(beyond, format: :short)

      assert {:error, %Localize.InvalidValueError{value: ^deep}} =
               Localize.Number.to_string(deep, format: :short)

      assert {:error, %Localize.InvalidValueError{value: ^deep}} =
               Localize.Number.to_string(deep, format: :currency_short, currency: :USD)

      assert {:error, %Localize.InvalidValueError{value: ^deep}} =
               Localize.Number.to_string(deep, format: :short, max_significant_digits: 3)
    end

    test "fraction digits or an increment round it as any other so small" do
      deep = Decimal.new(1, 123, -7002)

      assert {:ok, "0"} =
               Localize.Number.to_string(deep, format: :short, max_fractional_digits: 2)

      assert {:ok, "0.01"} =
               Localize.Number.to_string(deep,
                 format: :short,
                 max_fractional_digits: 2,
                 rounding_mode: :up
               )

      assert {:ok, "0"} = Localize.Number.to_string(deep, format: :short, round_nearest: 5)
    end
  end

  # TR35 "Compact Number Formats", step 3. Venetian has "0" for one thousand
  # beside "0 mila" for more.
  describe "a plural form of \"0\"" do
    test "writes the whole number in its normal format" do
      for {number, expected} <- [
            {1000, "1000"},
            {-1000, "-1000"},
            {1040, "1040"},
            {999.6, "1000"},
            {1100, "1,1\u00A0mila"},
            {2000, "2\u00A0mila"}
          ] do
        assert Localize.Number.to_string(number, locale: :vec, format: :decimal_short) ==
                 {:ok, expected}
      end

      assert Localize.Number.to_string(1000,
               locale: :vec,
               format: :currency_short,
               currency: :USD
             ) ==
               {:ok, "1000\u202FUSD"}
    end
  end

  describe "a compact pattern with four digits or more" do
    test "groups them as the locale's decimal pattern does" do
      # Galician writes ten thousand million with the pattern "00000 millóns".
      for {number, expected} <- [
            {1_234_567_890, "1235 millóns"},
            {12_345_678_901, "12\u00A0346 millóns"},
            {-123_456_789_012, "-123\u00A0457 millóns"}
          ] do
        assert Localize.Number.to_string(number, locale: :gl, format: :decimal_long) ==
                 {:ok, expected}
      end

      assert Localize.Number.to_string(12_345_678_901,
               locale: :eu,
               format: :currency_short,
               currency: :USD
             ) == {:ok, "12.346\u00A0M\u00A0US$"}

      assert Localize.Number.to_string(1_234_567_890,
               locale: :gl,
               format: :decimal_long,
               use_grouping: :always
             ) == {:ok, "1\u00A0235 millóns"}
    end
  end
end
