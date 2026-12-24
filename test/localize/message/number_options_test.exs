defmodule Localize.Message.NumberOptionsTest do
  use ExUnit.Case, async: true

  alias Localize.Message.{Interpreter, Parser}

  defp format(source, bindings) do
    format_with_locale(source, bindings, "en-US")
  end

  defp format_with_locale(source, bindings, locale) do
    {:ok, parsed} = Parser.parse(source)
    options = [locale: locale, bidi: :none]

    case Interpreter.format_list(parsed, bindings, options) do
      {:ok, iolist, _, _} ->
        :erlang.iolist_to_binary(iolist)

      {:error, iolist, _, _} ->
        :erlang.iolist_to_binary(iolist)

      {:format_error, payload} ->
        # Don't crash with `CaseClauseError` on unexpected formatter
        # failures — that hides the real diagnosis. Flunk with the
        # payload visible so the cause is obvious in CI output.
        flunk("MF2 interpreter returned :format_error → #{inspect(payload)}")
    end
  end

  describe "useGrouping option" do
    test "useGrouping=auto uses locale default (grouped)" do
      assert format("{{The total is {$n :number useGrouping=auto}}}", %{"n" => 12_345}) ==
               "The total is 12,345"
    end

    test "useGrouping=always uses locale default (grouped)" do
      assert format("{{The total is {$n :number useGrouping=always}}}", %{"n" => 12_345}) ==
               "The total is 12,345"
    end

    test "useGrouping=never suppresses grouping separators" do
      assert format("{{The total is {$n :number useGrouping=never}}}", %{"n" => 12_345}) ==
               "The total is 12345"
    end

    test "useGrouping=never with large number" do
      assert format("{{{$n :number useGrouping=never}}}", %{"n" => 1_234_567}) ==
               "1234567"
    end

    test "useGrouping=never with small number (no effect)" do
      assert format("{{{$n :number useGrouping=never}}}", %{"n" => 42}) ==
               "42"
    end

    test "useGrouping=min2 groups only when 2+ digits in group" do
      assert format("{{{$n :number useGrouping=min2}}}", %{"n" => 1000}) ==
               "1000"
    end

    test "useGrouping=min2 groups when 2+ digits in highest group" do
      assert format("{{{$n :number useGrouping=min2}}}", %{"n" => 10_000}) ==
               "10,000"
    end

    test "useGrouping=min2 with large number" do
      assert format("{{{$n :number useGrouping=min2}}}", %{"n" => 1_234_567}) ==
               "1,234,567"
    end

    test "useGrouping with :integer function" do
      assert format("{{{$n :integer useGrouping=never}}}", %{"n" => 12_345}) ==
               "12345"
    end

    test "useGrouping=never combined with minimumFractionDigits" do
      assert format("{{{$n :number useGrouping=never minimumFractionDigits=2}}}", %{
               "n" => 1234
             }) ==
               "1234.00"
    end
  end

  describe "maximumFractionDigits option" do
    test "truncates to specified number of decimal places" do
      assert format("{{{$n :number maximumFractionDigits=2}}}", %{"n" => 3.14159}) ==
               "3.14"
    end

    test "does not pad when fewer digits" do
      assert format("{{{$n :number maximumFractionDigits=2}}}", %{"n" => 3.1}) ==
               "3.1"
    end

    test "no decimal for whole number" do
      assert format("{{{$n :number maximumFractionDigits=2}}}", %{"n" => 3.0}) ==
               "3"
    end

    test "maximumFractionDigits=0 removes all decimals" do
      assert format("{{{$n :number maximumFractionDigits=0}}}", %{"n" => 3.14}) ==
               "3"
    end

    test "maximumFractionDigits=4 allows up to 4 places" do
      assert format("{{{$n :number maximumFractionDigits=4}}}", %{"n" => 3.14159}) ==
               "3.1416"
    end

    test "preserves grouping separators" do
      assert format("{{{$n :number maximumFractionDigits=2}}}", %{"n" => 12_345.6789}) ==
               "12,345.68"
    end

    test "combined with minimumFractionDigits" do
      assert format(
               "{{{$n :number minimumFractionDigits=1 maximumFractionDigits=4}}}",
               %{"n" => 3.14159}
             ) == "3.1416"
    end

    test "combined min/max pads to minimum" do
      assert format(
               "{{{$n :number minimumFractionDigits=1 maximumFractionDigits=4}}}",
               %{"n" => 3.0}
             ) == "3.0"
    end

    test "combined with useGrouping=never" do
      assert format(
               "{{{$n :number maximumFractionDigits=2 useGrouping=never}}}",
               %{"n" => 12_345.6789}
             ) == "12345.68"
    end
  end

  describe "numberingSystem option" do
    test "numberingSystem=arab formats with Arabic-Indic digits" do
      assert format_with_locale(
               "{{{$n :number numberingSystem=arab}}}",
               %{"n" => 12_345},
               "ar"
             ) ==
               "\u{0661}\u{0662}\u{066C}\u{0663}\u{0664}\u{0665}"
    end

    test "numberingSystem=latn overrides native system" do
      assert format_with_locale(
               "{{{$n :number numberingSystem=latn}}}",
               %{"n" => 12_345},
               "ar"
             ) ==
               "12,345"
    end

    test "numberingSystem with :integer function" do
      assert format_with_locale(
               "{{{$n :integer numberingSystem=arab}}}",
               %{"n" => 99},
               "ar"
             ) ==
               "\u{0669}\u{0669}"
    end

    test "numberingSystem combined with useGrouping=never" do
      result =
        format_with_locale(
          "{{{$n :number numberingSystem=arab useGrouping=never}}}",
          %{"n" => 12_345},
          "ar"
        )

      # Should use Arabic digits without grouping separator
      refute String.contains?(result, ",")
      refute String.contains?(result, "\u{066C}")
    end

    test "numberingSystem=thai renders Thai digits in an en locale (Intl/ICU semantics)" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=thai}",
               %{"n" => 5},
               locale: :en
             ) == {:ok, "\u{0E55}"}
    end

    # `numberingSystem` names a system as the `nu` locale key does, and `en`
    # has no `arab` symbols of its own, so it takes root's: ICU4C 78.3
    # formats 1234.5 in `en-u-nu-arab` as "١٬٢٣٤٫٥".
    test "a foreign numberingSystem takes root's symbols for it" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=arab}",
               %{"n" => 1234.5},
               locale: :en
             ) == {:ok, "\u{0661}\u{066C}\u{0662}\u{0663}\u{0664}\u{066B}\u{0665}"}
    end

    test "a foreign numberingSystem works with :currency" do
      assert Localize.Message.format(
               "{$n :currency currency=USD numberingSystem=thai}",
               %{"n" => 2},
               locale: :en
             ) == {:ok, "$\u{0E52}.\u{0E50}\u{0E50}"}
    end

    test "a numeric numberingSystem transliterates digits with the locale's grouping" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=thai}",
               %{"n" => 1234.5},
               locale: :en
             ) == {:ok, "\u{0E51},\u{0E52}\u{0E53}\u{0E54}.\u{0E55}"}
    end

    test "an algorithmic numberingSystem formats via RBNF (hans)" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=hans}",
               %{"n" => 1234},
               locale: :en
             ) == {:ok, "一千二百三十四"}
    end

    test "an algorithmic numberingSystem formats via RBNF (roman)" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=roman}",
               %{"n" => 1234},
               locale: :en
             ) == {:ok, "MCCXXXIV"}
    end

    test "an algorithmic numberingSystem works with :integer" do
      assert Localize.Message.format(
               "{$n :integer numberingSystem=roman}",
               %{"n" => 42},
               locale: :en
             ) == {:ok, "XLII"}
    end

    test "an algorithmic numberingSystem matches Localize.Number.to_string/2" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=hans}",
               %{"n" => 1234},
               locale: :en
             ) == Localize.Number.to_string(1234, number_system: :hans, locale: :en)
    end

    test "an algorithmic numberingSystem formats negative numbers via RBNF" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=hans}",
               %{"n" => -1234},
               locale: :en
             ) == {:ok, "负一千二百三十四"}
    end

    test "useGrouping is ignored for an algorithmic numberingSystem" do
      assert Localize.Message.format(
               "{$n :number numberingSystem=hans useGrouping=never}",
               %{"n" => 1234},
               locale: :en
             ) == {:ok, "一千二百三十四"}
    end

    test ":percent with an algorithmic numberingSystem degrades to the default system's pattern" do
      assert Localize.Message.format(
               "{$n :percent numberingSystem=hans}",
               %{"n" => 0.5},
               locale: :en
             ) == {:ok, "50%"}
    end

    test "an unknown numberingSystem name is still an error" do
      assert {:error, %Localize.FormatError{}} =
               Localize.Message.format(
                 "{$n :number numberingSystem=bogus}",
                 %{"n" => 5},
                 locale: :en
               )
    end
  end

  # The MF2 `signDisplay` option delegates to the `:sign_display`
  # option of `Localize.Number.to_string/2` — the interpreter does
  # no sign handling of its own.
  describe "signDisplay option" do
    test "auto shows only the negative sign" do
      assert format("{{{$n :number signDisplay=auto}}}", %{"n" => -1234.5}) == "-1,234.5"
      assert format("{{{$n :number signDisplay=auto}}}", %{"n" => 1234.5}) == "1,234.5"
    end

    test "always shows a sign on every value including zero" do
      assert format("{{{$n :number signDisplay=always}}}", %{"n" => 1234.5}) == "+1,234.5"
      assert format("{{{$n :number signDisplay=always}}}", %{"n" => -1234.5}) == "-1,234.5"
      assert format("{{{$n :number signDisplay=always}}}", %{"n" => 0}) == "+0"
    end

    test "exceptZero shows a sign except on zero" do
      assert format("{{{$n :number signDisplay=exceptZero}}}", %{"n" => 1234.5}) == "+1,234.5"
      assert format("{{{$n :number signDisplay=exceptZero}}}", %{"n" => -1234.5}) == "-1,234.5"
      assert format("{{{$n :number signDisplay=exceptZero}}}", %{"n" => 0}) == "0"
    end

    test "negative shows a sign only on negative non-zero values" do
      assert format("{{{$n :number signDisplay=negative}}}", %{"n" => -1234.5}) == "-1,234.5"
      assert format("{{{$n :number signDisplay=negative}}}", %{"n" => 1234.5}) == "1,234.5"
      assert format("{{{$n :number signDisplay=negative}}}", %{"n" => 0}) == "0"
    end

    test "never suppresses the sign entirely" do
      assert format("{{{$n :number signDisplay=never}}}", %{"n" => -1234.5}) == "1,234.5"
      assert format("{{{$n :number signDisplay=never}}}", %{"n" => 1234.5}) == "1,234.5"
    end

    test "signDisplay composes with numberingSystem" do
      assert Localize.Message.format(
               "{$n :number signDisplay=always numberingSystem=thai}",
               %{"n" => 1234.5},
               locale: :en
             ) == {:ok, "+๑,๒๓๔.๕"}
    end

    test "signDisplay matches Localize.Number.to_string/2" do
      assert Localize.Message.format(
               "{$n :number signDisplay=exceptZero}",
               %{"n" => 1234.5},
               locale: :en
             ) == Localize.Number.to_string(1234.5, locale: :en, sign_display: :except_zero)
    end

    test "an invalid signDisplay value is an error" do
      assert {:error, %Localize.FormatError{}} =
               Localize.Message.format(
                 "{$n :number signDisplay=sometimes}",
                 %{"n" => 5},
                 locale: :en
               )
    end
  end

  # The TR35 digit-control options map onto the corresponding
  # `Localize.Number.to_string/2` options; the interpreter only
  # maps names and values, the number formatter does the work.
  describe "digit-control options" do
    test "minimumIntegerDigits zero-pads with grouping" do
      assert format("{{{$n :number minimumIntegerDigits=5}}}", %{"n" => 123}) == "00,123"
      assert format("{{{$n :integer minimumIntegerDigits=3}}}", %{"n" => 7}) == "007"
    end

    test "minimumIntegerDigits applies to currency" do
      assert Localize.Message.format(
               "{$p :currency currency=USD minimumIntegerDigits=5}",
               %{"p" => 1.5},
               locale: :en
             ) == {:ok, "$00,001.50"}
    end

    test "trailingZeroDisplay stripIfInteger drops an integral fraction" do
      assert format(
               "{{{$n :number minimumFractionDigits=2 trailingZeroDisplay=stripIfInteger}}}",
               %{"n" => 1000}
             ) == "1,000"

      assert Localize.Message.format(
               "{$p :currency currency=USD trailingZeroDisplay=stripIfInteger}",
               %{"p" => 1000},
               locale: :en
             ) == {:ok, "$1,000"}
    end

    test "significant digits options are honoured" do
      assert format("{{{$n :number maximumSignificantDigits=3}}}", %{"n" => 1234.567}) ==
               "1,230"
    end

    test "roundingPriority resolves fraction versus significant bounds" do
      source =
        "{$n :number maximumFractionDigits=3 maximumSignificantDigits=2 roundingPriority=%s}"

      assert format("{{#{String.replace(source, "%s", "morePrecision")}}}", %{"n" => 1.23456}) ==
               "1.235"

      assert format("{{#{String.replace(source, "%s", "lessPrecision")}}}", %{"n" => 1.23456}) ==
               "1.2"
    end

    test "matches Localize.Number.to_string/2" do
      assert Localize.Message.format(
               "{$n :number minimumIntegerDigits=4 trailingZeroDisplay=stripIfInteger minimumFractionDigits=2}",
               %{"n" => 42},
               locale: :en
             ) ==
               Localize.Number.to_string(42,
                 locale: :en,
                 minimum_integer_digits: 4,
                 trailing_zero_display: :strip_if_integer,
                 min_fractional_digits: 2
               )
    end

    test "invalid option values are errors" do
      for source <- [
            "{$n :number minimumIntegerDigits=0}",
            "{$n :number minimumSignificantDigits=0}",
            "{$n :number trailingZeroDisplay=sometimes}",
            "{$n :number roundingPriority=sometimes}"
          ] do
        assert {:error, %Localize.FormatError{}} =
                 Localize.Message.format(source, %{"n" => 5}, locale: :en)
      end
    end
  end

  # The expected values are those of `Intl.NumberFormat` in Node 23.
  describe "useGrouping in every numeric function" do
    test "is followed whatever the locale groups by default" do
      for {function, option, locale, expected} <- [
            {":number", "auto", "es", "1234,5"},
            {":number", "always", "es", "1.234,5"},
            {":number", "min2", "en", "1234.5"},
            {":percent", "never", "en", "123450%"},
            {":currency currency=USD", "never", "en", "$1234.50"},
            {":currency currency=USD", "min2", "en", "$1234.50"},
            {":currency currency=USD", "always", "es", "1.234,50\u00A0US$"},
            {":unit unit=meter", "never", "en", "1234.5 meters"},
            {":unit unit=meter", "always", "es", "1.234,5 metros"}
          ] do
        message = "{$n #{function} useGrouping=#{option}}"
        assert {message, format_message(message, 1234.5, locale)} == {message, expected}
      end
    end

    test "is an error for a value the specification does not list" do
      assert_bad_option("{$n :number useGrouping=sometimes}", "useGrouping")
    end
  end

  describe "roundingMode option" do
    @modes %{
      "ceil" => {"2", "3", "-2", "-3"},
      "floor" => {"1", "2", "-3", "-4"},
      "expand" => {"2", "3", "-3", "-4"},
      "trunc" => {"1", "2", "-2", "-3"},
      "halfCeil" => {"1", "3", "-2", "-3"},
      "halfFloor" => {"1", "2", "-3", "-3"},
      "halfExpand" => {"1", "3", "-3", "-3"},
      "halfTrunc" => {"1", "2", "-2", "-3"},
      "halfEven" => {"1", "2", "-2", "-3"}
    }

    test "rounds each way the specification lists, for every type of number" do
      for {mode, {low, tie, negative_tie, negative}} <- @modes,
          {value, expected} <- [{1.4, low}, {2.5, tie}, {-2.5, negative_tie}, {-3.1, negative}],
          operand <- [value, Decimal.from_float(value), Float.to_string(value)] do
        message = "{$n :number maximumFractionDigits=0 roundingMode=#{mode}}"
        assert {mode, operand, format_message(message, operand)} == {mode, operand, expected}
      end
    end

    test "applies to percentages, currencies and units" do
      assert format_message("{$n :percent roundingMode=ceil}", 0.121) == "13%"
      assert format_message("{$n :currency currency=USD roundingMode=trunc}", 1.239) == "$1.23"

      assert format_message(
               "{$n :unit unit=meter maximumFractionDigits=0 roundingMode=expand}",
               1.1
             ) ==
               "2 meters"
    end

    test "decides the plural category of a selector" do
      message = """
      .input {$n :number maximumFractionDigits=0 roundingMode=ceil}
      .match $n
      one {{one}}
      * {{other}}
      """

      assert format_message(message, 0.2) == "one"
    end

    test "is an error for a value the specification does not list" do
      assert_bad_option("{$n :number roundingMode=up}", "roundingMode")
    end
  end

  describe "roundingIncrement option" do
    test "counts units of the last fraction digit" do
      for {options, value, expected} <- [
            {"roundingIncrement=5", 1234.56, "1,235"},
            {"roundingIncrement=250", 1234.56, "1,250"},
            {"roundingIncrement=5 maximumFractionDigits=1", 1234.7, "1,234.5"},
            {"roundingIncrement=25 minimumFractionDigits=2", 1.3, "1.25"},
            {"roundingIncrement=1 maximumFractionDigits=1", 1234.56, "1,234.6"}
          ] do
        message = "{$n :number #{options}}"
        assert {message, format_message(message, value)} == {message, expected}
      end
    end

    test "counts units of a currency's own digits" do
      assert format_message("{$n :currency currency=USD roundingIncrement=5}", 1.23) == "$1.25"
      assert format_message("{$n :currency currency=JPY roundingIncrement=5}", 1233) == "¥1,235"

      assert format_message(
               "{$n :currency currency=USD fractionDigits=0 roundingIncrement=5}",
               13
             ) ==
               "$15"
    end

    test "is discarded by :integer and :percent, as the specification has it" do
      declaration = ".local $x = {$n :number roundingIncrement=5}"

      assert format_message("#{declaration} {{{$x} {$x :integer} {$x :percent}}}", 12) ==
               "10 12 1,200%"
    end

    test "is an error for another increment, or with significant digits" do
      assert_bad_option("{$n :number roundingIncrement=3}", "roundingIncrement")

      assert_bad_option(
        "{$n :number roundingIncrement=5 maximumSignificantDigits=2}",
        "roundingIncrement"
      )
    end
  end

  test "an option set from a variable of any type is an error, not a raise" do
    for option <- ~w(signDisplay useGrouping roundingMode roundingIncrement numberingSystem),
        value <- [1.5, %{}, [], {1}, ~D[2026-01-01], self()] do
      assert_bad_option("{$n :number #{option}=$value}", "", %{"value" => value})
    end
  end

  defp format_message(message, value, locale \\ "en") do
    {:ok, formatted} = Localize.Message.format(message, %{"n" => value}, locale: locale)
    String.replace(formatted, ["\u2066", "\u2067", "\u2068", "\u2069"], "")
  end

  defp assert_bad_option(message, option, bindings \\ %{}) do
    assert {:error, %Localize.FormatError{} = error} =
             Localize.Message.format(message, Map.put(bindings, "n", 1), locale: "en")

    assert Exception.message(error) =~ option
    refute Exception.message(error) =~ "clause"
  end
end
