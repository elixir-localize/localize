defmodule Localize.Number.ExponentTest do
  use ExUnit.Case, async: true

  describe "integer exponent formatting" do
    test "integer with precision" do
      assert {:ok, "1.2E3"} = Localize.Number.to_string(1234, format: "0.0E0")
      assert {:ok, "1.23E3"} = Localize.Number.to_string(1234, format: "0.00E0")
      assert {:ok, "1.234E3"} = Localize.Number.to_string(1234, format: "0.000E0")
    end
  end

  describe "float exponent formatting" do
    test "float with precision" do
      assert {:ok, "1.2E3"} = Localize.Number.to_string(1234.5678, format: "0.0E0")
      assert {:ok, "1.23E3"} = Localize.Number.to_string(1234.5678, format: "0.00E0")
      assert {:ok, "1.235E3"} = Localize.Number.to_string(1234.5678, format: "0.000E0")
    end
  end

  describe "Decimal exponent formatting" do
    test "Decimal with precision" do
      assert {:ok, "1.2E3"} =
               Localize.Number.to_string(Decimal.new("1234.5678"), format: "0.0E0")

      assert {:ok, "1.23E3"} =
               Localize.Number.to_string(Decimal.new("1234.5678"), format: "0.00E0")

      assert {:ok, "1.235E3"} =
               Localize.Number.to_string(Decimal.new("1234.5678"), format: "0.000E0")
    end

    test "Decimal and float produce identical scientific output" do
      for format <- ["0.0E0", "0.00E0", "0.000E0"] do
        assert Localize.Number.to_string(1234.5678, format: format) ==
                 Localize.Number.to_string(Decimal.new("1234.5678"), format: format)
      end
    end
  end

  describe "exponent precision" do
    test "integer with exponent precision padding" do
      assert {:ok, "1.2E03"} = Localize.Number.to_string(1234, format: "0.0E00")
      assert {:ok, "1.23E003"} = Localize.Number.to_string(1234, format: "0.00E000")
      assert {:ok, "1.234E0003"} = Localize.Number.to_string(1234, format: "0.000E0000")
    end
  end

  # TR35 engineering notation: the exponent is forced to a multiple of
  # the pattern's maximum integer-digit count and the mantissa shifts
  # right to absorb the difference. The two TR35-spec examples are:
  #
  #     ##0.#####E0  on 12345   → 12.345E3
  #     ##0.#####E0  on 123456  → 123.456E3
  #
  # We additionally test mantissa-precision interaction, negative
  # exponents, the multiple-of-grouping fast path (no shift), and the
  # fixed-width-mantissa variant (`00.###E0`, `min == max`, shift =
  # `min - 1`).
  describe "engineering notation (##0.#####E0)" do
    test "TR35 example: 12345 → 12.345E3" do
      assert {:ok, "12.345E3"} = Localize.Number.to_string(12_345, format: "##0.#####E0")
    end

    test "TR35 example: 123456 → 123.456E3" do
      assert {:ok, "123.456E3"} = Localize.Number.to_string(123_456, format: "##0.#####E0")
    end

    # TR35 gives "##0.#####E0" six significant digits (the zero before the
    # point and the five digits after it), so 1.234567 rounds to 1.23457, as
    # ICU4C 78.3 renders it.
    test "value already at a grouping boundary: 1234567 → 1.23457E6 (no shift)" do
      assert {:ok, "1.23457E6"} = Localize.Number.to_string(1_234_567, format: "##0.#####E0")
    end

    test "negative number: -12345 → -12.345E3" do
      assert {:ok, "-12.345E3"} = Localize.Number.to_string(-12_345, format: "##0.#####E0")
    end

    test "small value: 0.000123 → 123E-6 (engineering, mantissa shifted)" do
      assert {:ok, "123E-6"} = Localize.Number.to_string(0.000123, format: "##0.###E0")
    end

    test "Decimal precision preserved exactly through engineering shift" do
      assert {:ok, "12.345E3"} =
               Localize.Number.to_string(Decimal.new("12345"), format: "##0.#####E0")

      assert {:ok, "123E-6"} =
               Localize.Number.to_string(Decimal.new("0.000123"), format: "##0.###E0")
    end

    test "Decimal and float produce identical engineering output" do
      for value <- [12_345, 123_456, 1_234_567, 0.000123] do
        decimal_value =
          if is_float(value) do
            Decimal.from_float(value)
          else
            Decimal.new(value)
          end

        assert Localize.Number.to_string(value, format: "##0.#####E0") ==
                 Localize.Number.to_string(decimal_value, format: "##0.#####E0")
      end
    end

    test "zero formats without shift: 0 → 0E0" do
      assert {:ok, "0E0"} = Localize.Number.to_string(0, format: "##0.###E0")
      assert {:ok, "0E0"} = Localize.Number.to_string(0.0, format: "##0.###E0")
      assert {:ok, "0E0"} = Localize.Number.to_string(Decimal.new(0), format: "##0.###E0")
    end

    test "every engineering exponent is a multiple of 3" do
      # Cover a range of magnitudes; the rendered exponent (after `E`)
      # must always be divisible by 3.
      for power <- -10..10 do
        value = :math.pow(10, power) * 1.5
        assert {:ok, output} = Localize.Number.to_string(value, format: "##0.###E0")
        [_mantissa, exp_str] = String.split(output, "E")
        assert rem(String.to_integer(exp_str), 3) == 0, "power #{power} → #{output}"
      end
    end
  end

  # `00.###E0` is the fixed-width mantissa form: mantissa always has
  # exactly `min_integer_digits` (= 2) integer digits, exponent shifts
  # by `min - 1` (= 1) regardless of value.
  describe "fixed-width mantissa (00.###E0)" do
    test "0.00123 → 12.3E-4" do
      assert {:ok, "12.3E-4"} = Localize.Number.to_string(0.00123, format: "00.###E0")
    end

    test "1.23 → 12.3E-1" do
      assert {:ok, "12.3E-1"} = Localize.Number.to_string(1.23, format: "00.###E0")
    end

    test "123 → 12.3E1" do
      assert {:ok, "12.3E1"} = Localize.Number.to_string(123, format: "00.###E0")
    end
  end

  # The exponent emission now reads `options.symbols.exponential`,
  # `options.symbols.minus_sign`, and `options.symbols.plus_sign`
  # instead of hardcoding ASCII "E", "-", "+". CLDR ships locale- and
  # number-system-specific values: `ar/arab` uses "أس" with an
  # Arabic-letter-mark prefixed sign; `fa/arabext` uses a "×۱۰^"
  # superscripting construction; `ar/latn` keeps "E" but wraps signs
  # with U+200E (LRM); most Latin-script locales (`en`, `de`, `ru`,
  # `th/thai`) keep plain ASCII "E".
  describe "locale-aware exponent symbols" do
    test "en uses ASCII E and minus" do
      assert {:ok, "1.234E3"} = Localize.Number.to_string(1234, format: "0.000E0", locale: :en)

      assert {:ok, "1.234E-3"} =
               Localize.Number.to_string(0.001234, format: "0.000E0", locale: :en)
    end

    test "ar/arab uses أس and Arabic-letter-mark signs with Arabic-Indic digits" do
      assert {:ok, output} =
               Localize.Number.to_string(1234,
                 format: "0.000E0",
                 locale: :ar,
                 number_system: :arab
               )

      # Exponent body is the CLDR-supplied "أس" (U+0623 U+0633).
      assert String.contains?(output, "أس")
      # Sign is prefixed with U+061C Arabic letter mark.
      refute String.contains?(output, "E")
    end

    test "ar/latn keeps E but signs carry U+200E (LRM)" do
      assert {:ok, output} =
               Localize.Number.to_string(0.001234,
                 format: "0.000E0",
                 locale: :ar,
                 number_system: :latn
               )

      assert String.contains?(output, "E")
      # Negative exponent sign is "‎-" — U+200E followed by U+002D.
      assert String.contains?(output, "‎-")
    end

    test "forced exponent sign reads the locale plusSign" do
      assert {:ok, output} =
               Localize.Number.to_string(1234,
                 format: "0.000E+0",
                 locale: :ar,
                 number_system: :latn
               )

      # `+` carries the U+200E prefix in `ar/latn`.
      assert String.contains?(output, "‎+")
    end

    test "de keeps default E but applies the locale decimal separator" do
      assert {:ok, "1,234E3"} = Localize.Number.to_string(1234, format: "0.000E0", locale: :de)
    end

    test "no locale (raw pattern compilation) falls back to ASCII placeholders" do
      # Without a `:locale` option `options.symbols` is `nil`; the
      # formatter must still emit ASCII "E", "+", "-".
      assert {:ok, "1.234E3"} = Localize.Number.to_string(1234, format: "0.000E0")
      assert {:ok, "1.234E-3"} = Localize.Number.to_string(0.001234, format: "0.000E0")
      assert {:ok, "1.234E+3"} = Localize.Number.to_string(1234, format: "0.000E+0")
    end
  end

  # `:engineering` is a Localize-supplied default that resolves to
  # `"##0.######E0"` regardless of locale (CLDR ships no engineering
  # format). It produces TR35-correct engineering output (exponent ≡ 0
  # mod 3) while still honouring the locale's number system, exponent
  # symbol, decimal separator, and sign markers.
  describe "format: :engineering" do
    test "matches the explicit pattern for representative values" do
      for value <- [12_345, 123_456, 1_234_567, 0.000123, -12_345] do
        atom_result = Localize.Number.to_string(value, format: :engineering)
        string_result = Localize.Number.to_string(value, format: "##0.######E0")
        assert atom_result == string_result, "diverged on #{inspect(value)}"
      end
    end

    test "TR35 example: 12345 → 12.345E3" do
      assert {:ok, "12.345E3"} = Localize.Number.to_string(12_345, format: :engineering)
    end

    test "Decimal precision preserved" do
      assert {:ok, "12.345E3"} =
               Localize.Number.to_string(Decimal.new("12345"), format: :engineering)
    end

    test "honours the locale decimal separator" do
      assert {:ok, "12,345E3"} =
               Localize.Number.to_string(12_345, format: :engineering, locale: :de)
    end

    test "honours locale exponent symbol and number system" do
      assert {:ok, output} =
               Localize.Number.to_string(12_345,
                 format: :engineering,
                 locale: :ar,
                 number_system: :arab
               )

      # `ar/arab` uses the "أس" exponent symbol — never the ASCII "E".
      assert String.contains?(output, "أس")
      refute String.contains?(output, "E")
    end

    test ":scientific is unchanged (resolves to the locale's CLDR pattern)" do
      # `:scientific` resolves to `#E0` for `en`, so 12345 → "1.2345E4"
      # (no significant-digit rounding applied). This must NOT shift
      # like `:engineering` would.
      assert {:ok, "1.2345E4"} =
               Localize.Number.to_string(12_345, format: :scientific, locale: :en)
    end
  end

  # TR35 declares that significant-digit scientific patterns are
  # equivalent to the `0...` form with `min/max integer = 1`:
  #
  #     @@###E0  ≡  0.0###E0
  #     @@@##E0  ≡  0.00##E0
  #     @@@E0    ≡  0.00E0
  #     @@E0     ≡  0.0E0
  #     @E0      ≡  0E0
  #
  # `Localize.Number.Format.Compiler.reconcile_significant_and_scientific_digits/1`
  # applies the equivalence at compile time. Each row below asserts
  # that both pattern shapes produce identical output for a fixed
  # value, across float / Decimal / integer inputs.
  describe "TR35 @-significant ≡ 0-prefixed scientific equivalence" do
    @equivalences [
      {"@@###E0", "0.0###E0"},
      {"@@@##E0", "0.00##E0"},
      {"@@@E0", "0.00E0"},
      {"@@E0", "0.0E0"},
      {"@E0", "0E0"}
    ]

    test "every (@-form, 0-form) pair produces identical output for all input types" do
      for {sig_pattern, equiv_pattern} <- @equivalences,
          value <- [1234, 0.001234, -1234.5678, 0, Decimal.new("12345")] do
        sig_result = Localize.Number.to_string(value, format: sig_pattern)
        equiv_result = Localize.Number.to_string(value, format: equiv_pattern)

        assert sig_result == equiv_result,
               "#{sig_pattern} ≢ #{equiv_pattern} on #{inspect(value)}: " <>
                 "#{inspect(sig_result)} vs #{inspect(equiv_result)}"
      end
    end

    test "@@###E0 rounds 12345 to 4 sig figs → 1.2345E4" do
      assert {:ok, "1.2345E4"} = Localize.Number.to_string(12_345, format: "@@###E0")
    end

    test "@@E0 rounds 1234 to 2 sig figs → 1.2E3" do
      assert {:ok, "1.2E3"} = Localize.Number.to_string(1234, format: "@@E0")
    end
  end

  # `:exponent_style => :superscript` renders the `1.23 × 10⁴` form
  # advertised by TR35 via CLDR's `superscriptingExponent` symbol
  # (universally `×` / U+00D7). Exponent digits use Unicode superscript
  # characters; the `10` is in Latin digits and is transliterated by
  # the existing digit-translation pass for non-Latn number systems.
  describe ":exponent_style" do
    test "default style emits the standard E form" do
      assert {:ok, "1.234E3"} = Localize.Number.to_string(1234, format: "0.000E0")

      assert {:ok, "1.234E3"} =
               Localize.Number.to_string(1234, format: "0.000E0", exponent_style: :e)
    end

    test ":superscript emits the × 10ⁿ form" do
      assert {:ok, "1.234×10³"} =
               Localize.Number.to_string(1234, format: "0.000E0", exponent_style: :superscript)
    end

    # "##0.###E0" shows four significant digits under TR35's mantissa rule,
    # so 12.345 rounds half-even to 12.34, as ICU4C 78.3 renders "12.34E3".
    test "engineering pattern + superscript style" do
      assert {:ok, "12.34×10³"} =
               Localize.Number.to_string(12_345,
                 format: "##0.###E0",
                 exponent_style: :superscript
               )
    end

    test "negative exponent uses superscript minus (U+207B)" do
      assert {:ok, "1.234×10⁻³"} =
               Localize.Number.to_string(0.001234,
                 format: "0.000E0",
                 exponent_style: :superscript
               )
    end

    test "forced exponent sign emits superscript plus (U+207A)" do
      assert {:ok, "1.234×10⁺³"} =
               Localize.Number.to_string(1234, format: "0.000E+0", exponent_style: :superscript)
    end

    test "non-Latn number system transliterates `10` but leaves superscript digits" do
      assert {:ok, output} =
               Localize.Number.to_string(1234,
                 format: "0.000E0",
                 locale: :ar,
                 number_system: :arab,
                 exponent_style: :superscript
               )

      # `10` becomes Arabic-Indic `١٠`; the superscript exponent `³`
      # passes through the digit-translation map unchanged.
      assert String.contains?(output, "١٠")
      assert String.contains?(output, "³")
      assert String.contains?(output, "×")
    end

    test ":superscript is ignored when the pattern is not scientific" do
      assert {:ok, "1,234"} = Localize.Number.to_string(1234, exponent_style: :superscript)
    end

    test "invalid style returns an error" do
      assert {:error, exception} =
               Localize.Number.to_string(1234, format: "0.000E0", exponent_style: :bogus)

      message = Exception.message(exception)
      # `Localize.InvalidValueError` humanises the option atom to
      # "exponent style".
      assert message =~ "exponent"
      assert message =~ ":bogus"
      assert message =~ ":superscript"
    end
  end

  # The expected strings are what JavaScript's `Intl.NumberFormat` writes.
  describe "a mantissa that rounds up to ten" do
    test "takes the next exponent" do
      for {number, options, expected} <- [
            {95, [fractional_digits: 0], "1E2"},
            {999, [max_fractional_digits: 1], "1E3"},
            {-99.91, [fractional_digits: 2, rounding_mode: :floor], "-1.00E2"},
            {Decimal.new("0.0996"), [fractional_digits: 1], "1.0E-1"},
            {94, [fractional_digits: 0], "9E1"}
          ] do
        options = [locale: :en, format: :scientific] ++ options
        assert Localize.Number.to_string(number, options) == {:ok, expected}
      end
    end

    test "takes the next group in engineering notation" do
      options = [locale: :en, format: "##0.##E0", fractional_digits: 0]
      assert Localize.Number.to_string(999_600, options) == {:ok, "1E6"}
      assert Localize.Number.to_string(99_600, options) == {:ok, "100E3"}
    end
  end
end
