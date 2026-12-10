defmodule Localize.Number.ParserTest do
  use ExUnit.Case, async: true

  doctest Localize.Number.Parser

  alias Localize.Number.Parser

  # Locales whose percent signs and placements differ, and values to
  # format and read back with them.
  @percent_locales [:en, :de, :fr, :tr, :eu, :ar, :"ar-EG", :fa, :he, :ckb, :ur, :bn, :tok]
  @percent_values ["0.4512", "-0.45", "0", "12.5", "0.07", "-1234.5"]

  describe "parse/2" do
    test "parses an integer string" do
      assert {:ok, 1234} = Parser.parse("1234")
    end

    test "parses a float string" do
      assert {:ok, 1234.56} = Parser.parse("1234.56")
    end

    test "parses a negative number" do
      assert {:ok, -1_000_000.34} = Parser.parse("-1_000_000.34")
    end

    test "returns error for non-numeric string" do
      {:error, _} = Parser.parse("not a number")
    end
  end

  # TR35's loose matching for lenient parsing ignores every character in
  # `[:Zs:]`, and separately normalizes to NFKC, which maps the whole space
  # category onto U+0020. Either way a grouping space is a grouping space,
  # whichever one the user's keyboard or clipboard produced.
  describe "parse/2 with grouping spaces" do
    # U+202F is what `fr` actually groups with, so the others are the
    # interesting cases: U+0020 off a keyboard, U+00A0 and U+2009 out of
    # formatted output that was copied and pasted back in.
    @spaces %{
      "U+0020 SPACE" => " ",
      "U+00A0 NO-BREAK SPACE" => " ",
      "U+2007 FIGURE SPACE" => " ",
      "U+2009 THIN SPACE" => " ",
      "U+202F NARROW NO-BREAK SPACE" => " ",
      "U+205F MEDIUM MATHEMATICAL SPACE" => " ",
      "U+3000 IDEOGRAPHIC SPACE" => "　"
    }

    test "any space groups under a locale that groups with a space" do
      for {name, space} <- @spaces do
        assert {:ok, 1234.5} = Parser.parse("1#{space}234,5", locale: "fr"),
               "#{name} did not group in fr"
      end
    end

    # A number is digits joined by the locale's separators, so where the
    # locale does not group with a space, a space parts two numbers, as
    # `scan/2` reads them (user, 2026-10-28). Until then such a space was
    # deleted, so `en` "1 2" read as 12.
    test "no space groups under a locale that groups with a comma" do
      for {name, space} <- @spaces do
        assert {:error, _} = Parser.parse("1#{space}234.5", locale: "en"),
               "#{name} grouped in en"
      end

      assert {:error, _} = Parser.parse("1 2", locale: "en")
      assert {:error, _} = Parser.parse("1, 234", locale: "en")
    end

    test "no space groups under a locale that groups with a period" do
      for {name, space} <- @spaces do
        assert {:error, _} = Parser.parse("1#{space}234,5", locale: "de"),
               "#{name} grouped in de"
      end
    end

    test "a space before or after a number, or beside its sign, is not inside it" do
      assert {:ok, 100} = Parser.parse(" 100 ", locale: "en")
      assert {:ok, -100} = Parser.parse("- 100", locale: "en")
      assert {:ok, 5} = Parser.parse("+ 5", locale: "en")
    end

    test "the locale's own separators still work" do
      assert {:ok, 1234.5} = Parser.parse("1,234.5", locale: "en")
      assert {:ok, 1234.5} = Parser.parse("1.234,5", locale: "de")
    end

    test "a string that is not a number is still rejected" do
      # Stripping spaces must not turn prose into a number.
      assert {:error, _} = Parser.parse("1 2 3 apples", locale: "fr")
      assert {:error, _} = Parser.parse("   ", locale: "fr")
    end

    test "superscripts are not folded into digits" do
      # `[:Zs:]` rather than a full NFKC fold, which maps U+00B2 onto "2" and
      # would read this as 52.
      assert {:error, _} = Parser.parse("5²", locale: "en")
    end
  end

  # TR35's loose matching also ignores all format characters, "in particular ...
  # any RLM, LRM or ALM used to control BIDI formatting". CLDR embeds those
  # marks in the number symbols of 19 locales, so they arrive in real input
  # rather than only in contrived input.
  describe "parse/2 with format characters" do
    # Written as codepoints: Elixir refuses unescaped bidi characters in source.
    @marks %{
      "U+200E LEFT-TO-RIGHT MARK" => 0x200E,
      "U+200F RIGHT-TO-LEFT MARK" => 0x200F,
      "U+061C ARABIC LETTER MARK" => 0x061C,
      "U+200B ZERO WIDTH SPACE" => 0x200B,
      "U+FEFF ZERO WIDTH NO-BREAK SPACE" => 0xFEFF,
      "U+00AD SOFT HYPHEN" => 0x00AD,
      "U+2066 LEFT-TO-RIGHT ISOLATE" => 0x2066,
      "U+202B RIGHT-TO-LEFT EMBEDDING" => 0x202B
    }

    test "a format character inside the digits is ignored" do
      for {name, codepoint} <- @marks do
        assert {:ok, 1234.5} = Parser.parse("1#{<<codepoint::utf8>>}234.5", locale: "en"),
               "#{name} was not ignored"
      end
    end

    test "a leading BIDI mark is ignored, as CLDR's own minus sign carries one" do
      # `ar` and `he` both write minusSign as LRM followed by "-", so this is
      # the shape a negative number copied out of that text actually has.
      for locale <- ~w(ar he), codepoint <- [0x200E, 0x200F, 0x061C] do
        assert {:ok, -1234.5} =
                 Parser.parse("#{<<codepoint::utf8>>}-1234.5", locale: locale),
               "U+#{Integer.to_string(codepoint, 16)} was not ignored in #{locale}"
      end
    end

    test "combines with the space handling" do
      mark = <<0x200E::utf8>>
      nbsp = <<0x00A0::utf8>>

      assert {:ok, 1234.5} = Parser.parse("#{mark}1#{nbsp}234,5", locale: "fr")
    end

    test "the percent and per-mille signs still resolve" do
      # Those symbols do carry BIDI marks in CLDR, but `resolve_per/2` matches
      # them against the raw string rather than through the number
      # normalization, so stripping there must not reach them.
      assert ["50", :percent] = Parser.resolve_per("50%", locale: "en")

      {:ok, symbols} = Localize.Number.Symbol.number_symbols_for("ar")

      assert ["50", :percent] =
               Parser.resolve_per("50" <> symbols.latn.percent_sign, locale: "ar")
    end
  end

  # CLDR ships `parseLenients` data naming the characters a lenient parse should
  # treat as equivalent. It was generated into the locale data but never read,
  # so none of it applied.
  describe "parse/2 with lenient character folding" do
    test "a locale's own minus sign round-trips" do
      # 18 locales write minusSign as U+2212 MINUS SIGN rather than the ASCII
      # hyphen, so their own formatted output did not parse back.
      minus = <<0x2212::utf8>>

      assert {:ok, -1234.5} = Parser.parse("#{minus}1234,5", locale: "fi")
      assert {:ok, -1234.5} = Parser.parse("#{minus}1234,5", locale: "sv")
      assert {:ok, -1234.5} = Parser.parse("#{minus}1234.5", locale: "fa")
    end

    test "minus and plus variants fold to the ASCII signs" do
      for codepoint <- [0x2212, 0x2010, 0xFF0D, 0x207B, 0x2796] do
        assert {:ok, -1234.5} = Parser.parse("#{<<codepoint::utf8>>}1234.5", locale: "en"),
               "U+#{Integer.to_string(codepoint, 16)} did not fold to minus"
      end

      for codepoint <- [0xFF0B, 0xFE62, 0x207A, 0x2795] do
        assert {:ok, 1234.5} = Parser.parse("#{<<codepoint::utf8>>}1234.5", locale: "en"),
               "U+#{Integer.to_string(codepoint, 16)} did not fold to plus"
      end
    end

    test "comma and full stop variants fold to the separators" do
      assert {:ok, 1234.5} = Parser.parse("1#{<<0xFF0C::utf8>>}234.5", locale: "en")
      assert {:ok, 1234.5} = Parser.parse("1234#{<<0xFF0E::utf8>>}5", locale: "en")
    end

    test "the folding applies to the locale's separators too, not only the input" do
      # `de-CH` groups with an ASCII apostrophe, which the general scope folds
      # onto U+2019. Folding only the input would leave the separator unmatched
      # and break a locale that parsed correctly before.
      assert {:ok, 1234.5} = Parser.parse("1'234.5", locale: "de-CH")
      assert {:ok, 1234.5} = Parser.parse("1#{<<0x2019::utf8>>}234.5", locale: "de-CH")

      # `ar`'s arab decimal separator U+066B is itself in the comma set.
      digits = <<0x661::utf8>> <> <<0x66C::utf8>> <> <<0x662::utf8>>
      digits = digits <> <<0x663::utf8>> <> <<0x664::utf8>> <> <<0x66B::utf8>> <> <<0x665::utf8>>

      assert {:ok, 1234.5} = Parser.parse(digits, locale: "ar", number_system: :arab)
    end

    test "the sets are locale-specific" do
      # `en` folds U+2013 EN DASH onto minus; `de` does not.
      dash = <<0x2013::utf8>>

      assert {:ok, -1234.5} = Parser.parse("#{dash}1234.5", locale: "en")
      assert {:error, _} = Parser.parse("#{dash}1234,5", locale: "de")
    end

    test "Elixir's numeric literal separator still works" do
      # The minus fold uses "_" as its placeholder, so a literal "_" in the
      # input has to be dealt with before the fold rather than after.
      assert {:ok, -1_000_000.34} = Parser.parse("-1_000_000.34")
      assert {:ok, 1_000_000} = Parser.parse("1_000_000")
    end
  end

  # ICU validates grouping positions in both of its parse modes, differing only
  # in how strict "plausible" is: strict wants exactly the locale's grouping
  # size, lenient wants at least two digits. Every expectation below was taken
  # from ICU 78.3 directly rather than from the specification.
  describe "grouping shape" do
    test "lenient, the default, requires groups of at least two digits" do
      assert {:ok, 1234.5} = Parser.parse("1 234,5", locale: "fr")
      assert {:ok, 1_234_567.5} = Parser.parse("1 234 567,5", locale: "fr")
      assert {:ok, 12_345.5} = Parser.parse("12 345,5", locale: "fr")
      assert {:ok, 123.5} = Parser.parse("1 23,5", locale: "fr")

      # A single digit after the separator is not a group in any locale, which
      # is what stops "3 4 5" reading as 345.
      assert {:error, _} = Parser.parse("3 4", locale: "fr")
      assert {:error, _} = Parser.parse("1 2", locale: "fr")
    end

    test "strict requires exactly the locale's grouping size" do
      assert {:ok, 1234.5} = Parser.parse("1 234,5", locale: "fr", lenient: false)
      assert {:ok, 12_345.5} = Parser.parse("12 345,5", locale: "fr", lenient: false)

      assert {:error, _} = Parser.parse("1 23,5", locale: "fr", lenient: false)
      assert {:error, _} = Parser.parse("1234 567,5", locale: "fr", lenient: false)
      assert {:error, _} = Parser.parse("1,23", locale: "en", lenient: false)
    end

    test "the grouping size comes from the locale, not a constant" do
      # `en-IN` groups 12,34,567 — a primary run of three and a secondary of
      # two — so the western shape is the one that fails there.
      assert {:ok, 1_234_567} = Parser.parse("12,34,567", locale: "en-IN", lenient: false)
      assert {:error, _} = Parser.parse("1,234,567", locale: "en-IN", lenient: false)

      assert {:ok, 12_345_678} = Parser.parse("12,345,678", locale: "en", lenient: false)
    end

    test "an ungrouped number is accepted in either mode" do
      for lenient <- [true, false] do
        assert {:ok, 1234.5} = Parser.parse("1234,5", locale: "fr", lenient: lenient)
        assert {:ok, 1234.5} = Parser.parse("1234.5", locale: "en", lenient: lenient)
      end
    end
  end

  describe "Latin digits in a locale whose digits are not" do
    test "are read with the locale's Latin separators" do
      assert {:ok, 10_000} = Parser.parse("100,00", locale: "ar-EG")
      assert {:ok, 1234.56} = Parser.parse("1,234.56", locale: "ar-EG")
      assert {:ok, 1234.56} = Parser.parse("1,234.56", locale: "fa")
      assert [1234.56, " EGP"] = Parser.scan("1,234.56 EGP", locale: "ar-EG")
    end

    test "while the locale's own digits keep its separators" do
      assert {:ok, 1234.56} = Parser.parse("١٬٢٣٤٫٥٦", locale: "ar-EG")
      assert {:ok, 100.0} = Parser.parse("100,00", locale: "ar-EG", number_system: :arab)
    end

    test "are read with the locale's own separators where the text uses them" do
      assert {:ok, 1234.56} = Parser.parse("1٬234٫56", locale: "ar-EG")
      assert {:ok, -1234.5} = Parser.parse("−1٬234٫5", locale: "fa")
      assert {:ok, -1234.5} = Parser.parse("-1٬234٫5", locale: "ckb")
      assert {:ok, -1234.5} = Parser.parse("-1٬234.5", locale: "sd")
      assert {:ok, -1234.5} = Parser.parse("-1٬234٫5", locale: "ps")
      assert {:ok, 1234} = Parser.parse("1٬234", locale: "ur-IN")
      assert {:ok, 1234.5} = Parser.parse("1234.5", locale: "sd")
    end
  end

  describe "a grouping separator after the decimal mark" do
    test "is not a number" do
      for {string, locale} <- [
            {"1,234.56", "de"},
            {"1.234,56", "en"},
            {"1,5 6", "fr"},
            {"1.234,5.6", "de"},
            {"1,234.5,6", "en"}
          ],
          lenient <- [true, false] do
        assert {:error, _} =
                 Parser.parse(string, locale: locale, number: :decimal, lenient: lenient),
               "#{locale} #{inspect(string)} lenient: #{lenient}"
      end
    end
  end

  describe "grouping: :sizes" do
    test "refuses a group the locale does not write" do
      for {string, locale} <- [{"1.23", "de"}, {"1,23", "en"}, {"1 23", "fr"}, {"1,23", "en-IN"}] do
        assert {:error, _} = Parser.parse(string, locale: locale, grouping: :sizes),
               "#{locale} #{inspect(string)}"
      end
    end

    test "takes the groups the locale writes, in either Indian or Western form" do
      assert {:ok, 1234} = Parser.parse("1.234", locale: "de", grouping: :sizes)
      assert {:ok, 12_345_678} = Parser.parse("12.345.678", locale: "de", grouping: :sizes)
      assert {:ok, 1_234_567} = Parser.parse("1,234,567", locale: "en-IN", grouping: :sizes)
      assert {:ok, 1_234_567} = Parser.parse("12,34,567", locale: "en-IN", grouping: :sizes)
      assert {:ok, 5} = Parser.parse("5.–", locale: "de-CH", grouping: :sizes)
    end

    test "is an option with one value" do
      assert {:error, %Localize.InvalidValueError{}} = Parser.parse("1", grouping: :nope)
    end
  end

  describe "parse/2 with root_separators: true" do
    test "reads what either the locale or the root locale reads" do
      options = [locale: "de", number: :decimal, grouping: :sizes, root_separators: true]
      assert {:ok, %Decimal{} = d1} = Parser.parse("1234.56", options)
      assert Decimal.equal?(d1, "1234.56")
      assert {:ok, %Decimal{} = d2} = Parser.parse("1,5", options)
      assert Decimal.equal?(d2, "1.5")
      assert {:error, %Localize.ParseError{detail: detail}} = Parser.parse("1.234", options)
      assert detail =~ "ambiguous"
    end

    test "changes nothing where the locale reads as the root does" do
      assert {:ok, 1234.56} = Parser.parse("1,234.56", locale: "en", root_separators: true)
    end
  end

  # `de-AT` and `fr-CH` write a currency amount with other separators than a
  # plain number. Either may be typed, so both are read.
  describe "parse/2 with :currency in a locale whose currency separators differ" do
    defp amount_of(string, locale, currency) do
      Parser.parse(string, locale: locale, currency: currency, number: :decimal, grouping: :sizes)
    end

    test "reads what either set reads" do
      assert {:ok, %Decimal{} = d1} = amount_of("1.234,56", "de-AT", :EUR)
      assert Decimal.equal?(d1, "1234.56")
      assert {:ok, %Decimal{} = d2} = amount_of("1\u00A0234,56", "de-AT", :EUR)
      assert Decimal.equal?(d2, "1234.56")
      assert {:ok, %Decimal{} = d4} = amount_of("1'234,56", "fr-CH", :CHF)
      assert Decimal.equal?(d4, "1234.56")
      assert {:ok, %Decimal{} = d5} = amount_of("1'234.56", "fr-CH", :CHF)
      assert Decimal.equal?(d5, "1234.56")
    end

    # Both of `de-AT`'s sets mark the fraction with a comma, and the euro's
    # groups with a period, so a period is never its decimal point: "100.00"
    # is a malformed group, as in `de`.
    test "reads a period as de-AT's currency group, never as a decimal point" do
      assert {:ok, %Decimal{} = amount} = amount_of("1.234", "de-AT", :EUR)
      assert Decimal.equal?(amount, "1234")
      assert {:error, _} = amount_of("100.00", "de-AT", :EUR)
      assert {:error, _} = amount_of("1.23", "de-AT", :EUR)
      assert {:error, _} = amount_of("1.234,5.6", "de-AT", :EUR)
    end

    test "reads fr-CH's whole-franc price with the franc's decimal mark" do
      assert {:ok, %Decimal{} = amount} = amount_of("5.–", "fr-CH", :CHF)
      assert Decimal.equal?(amount, "5")
      assert {:ok, %Decimal{} = amount} = amount_of("5.-", "fr-CH", :CHF)
      assert Decimal.equal?(amount, "5")
    end
  end

  # The number is handed to Elixir with "." as its decimal point, so a
  # period the locale does not write is read as one only where it can be
  # nothing else.
  describe "a period that is neither of the locale's separators" do
    test "is refused where it could group thousands, or is not between digits" do
      for locale <- ["fr", "sv", "pl", "ru", "cs", "fr-CH"],
          string <- ["1.234", "12.345", "1.000.000", "5.", ".5", "5.-", "1,5.3"],
          options <- [[], [number: :decimal], [grouping: :sizes]] do
        assert {:error, _} = Parser.parse(string, [locale: locale] ++ options),
               inspect({locale, string, options})
      end
    end

    test "is the decimal point where it can be nothing else" do
      for locale <- ["fr", "sv", "pl", "ru", "cs"],
          {string, expected} <- [
            {"100.00", "100.00"},
            {"0.5", "0.5"},
            {"1234.56", "1234.56"},
            {"1234.567", "1234.567"},
            {"-100.00", "-100.00"},
            {"(0.5)", "-0.5"}
          ] do
        assert {:ok, %Decimal{} = value} = Parser.parse(string, locale: locale, number: :decimal),
               inspect({locale, string})

        assert Decimal.equal?(value, expected), inspect({locale, string})
      end
    end

    test "is read where it is one of them" do
      assert {:ok, 1.5} = Parser.parse("1,5", locale: "fr")
      assert {:ok, 1.5} = Parser.parse("1.5", locale: "en")
      assert {:ok, 1234} = Parser.parse("1.234", locale: "de")
      assert {:ok, 1.234} = Parser.parse("1.234", locale: "fr", root_separators: true)
      assert {:ok, 1.234} = Parser.parse("1.234", locale: "fr-CH", currency: :CHF)
    end
  end

  describe "lenient grouping" do
    test "refuses a group longer than the locale's longest" do
      # A separator after four digits is no grouping any locale writes, and
      # reading it as one turned "1234.56" into 123456.
      assert {:error, _} = Parser.parse("1234.56", locale: "de", number: :decimal)
      assert {:error, _} = Parser.parse("1.2345", locale: "de", number: :decimal)
      assert {:error, _} = Parser.parse("1234,567", locale: "en", number: :decimal)
    end

    test "still takes short groups and either grouping in en-IN" do
      assert {:ok, 1234} = Parser.parse("1.234", locale: "de")
      assert {:ok, 123} = Parser.parse("1 23", locale: "fr")
      assert {:ok, 1_234_567} = Parser.parse("1,234,567", locale: "en-IN")
      assert {:ok, 1_234_567} = Parser.parse("12,34,567", locale: "en-IN")
      assert {:ok, 12_345.67} = Parser.parse("12345.67", locale: "en")
    end
  end

  describe "scan/2 grouping" do
    test "finds a grouped number written with an ordinary space" do
      # The reported case: `fr` formats with U+202F, but people type U+0020.
      assert [1234.5] = Parser.scan("1 234,5", locale: "fr")
      assert [1_234_567.5] = Parser.scan("1 234 567,5", locale: "fr")
      assert [2000, " et ", 3000] = Parser.scan("2 000 et 3 000", locale: "fr")
    end

    test "does not join unrelated single-digit numbers" do
      assert ["j'ai ", 3, " ", 4, " ", 5, " pommes"] =
               Parser.scan("j'ai 3 4 5 pommes", locale: "fr")
    end

    test "strict declines the two-digit runs that lenient joins" do
      # Room numbers and phone numbers are the realistic false positives, and
      # they are what `lenient: false` exists for in a scanning context.
      assert ["chambres ", 121_416] = Parser.scan("chambres 12 14 16", locale: "fr")

      assert ["chambres ", 12, " ", 14, " ", 16] =
               Parser.scan("chambres 12 14 16", locale: "fr", lenient: false)
    end
  end

  describe "scan/2 lenient folds" do
    # `parse/2` folds with CLDR's `parseLenients` sets, so whatever it would
    # read as one number, the scanner must not split.
    test "a group separator folded onto the locale's" do
      assert ["CHF ", 1234.56] = Parser.scan("CHF 1’234.56", locale: "de-CH")
      assert ["CHF ", 1234.56] = Parser.scan("CHF 1'234.56", locale: "de-CH")
      assert [1234.56] = Parser.scan("1．234,56", locale: "de")
    end

    test "a group separator folded onto the currency's" do
      assert [1234.56, " CHF"] = Parser.scan("1’234.56 CHF", locale: "fr-CH", currency: :CHF)
    end

    test "a decimal separator folded onto the locale's" do
      assert [1234.56] = Parser.scan("1,234﹒56", locale: "en")
    end

    test "a minus sign folded onto the locale's" do
      assert [-1234.56, " kr"] = Parser.scan("−1 234,56 kr", locale: "sv")
      assert [-1234.56, " kr"] = Parser.scan("-1 234,56 kr", locale: "sv")
      assert [-1234.56] = Parser.scan("−1,234.56", locale: "en")
    end

    test "a plus sign folded onto ASCII" do
      assert [1234.56] = Parser.scan("＋1,234.56", locale: "en")
    end

    test "folds apply whether or not the scan is lenient" do
      assert [-1234.56] = Parser.scan("−1 234,56", locale: "sv", lenient: false)
    end

    test "text around a number is returned as written" do
      assert ["v", 1.2, ".", 3, " and ", 4, ",", 5] =
               Parser.scan("v1.2.3 and 4,5", locale: "en")

      assert ["_", 5] = Parser.scan("_5", locale: "en")
    end
  end

  describe "scan/2 bidi controls" do
    test "a mark between a sign and its digits keeps the sign" do
      assert [-1234.56, " ج.م.‏"] =
               Parser.scan("؜-‏١٬٢٣٤٫٥٦ ج.م.‏", locale: "ar-EG")

      assert [-5] = Parser.scan("-‎5", locale: "en")
    end

    test "marks before a number are part of it" do
      assert [-1234.56, " ج.م.‏"] =
               Parser.scan("‏‎-1,234.56 ج.م.‏", locale: "ar")

      assert [1234.56, " ج.م.‏"] =
               Parser.scan("‏1,234.56 ج.م.‏", locale: "ar")
    end

    test "marks and joiners elsewhere stay in the text" do
      assert ["abc‏def ", 5] = Parser.scan("abc‏def 5", locale: "en")
      assert ["👨‍👩 ", 2] = Parser.scan("👨‍👩 2", locale: "en")
      assert ["‏"] = Parser.scan("‏", locale: "ar")
    end
  end

  describe "resolve_currencies/2 closing periods" do
    defp scan_currency(string, locale) do
      string
      |> Parser.scan(locale: locale, number: :decimal)
      |> Parser.resolve_currencies(locale: locale)
    end

    test "a symbol CLDR writes with a closing period is matched whole" do
      assert [%Decimal{}, :DKK] = scan_currency("1.234,56 kr.", "da")
      assert [:DKK, " ", %Decimal{}] = scan_currency("kr. 5", "da")
      assert [:DKK] = Parser.resolve_currency("kr.", locale: "da")
    end

    test "with the bidi controls that close it" do
      assert [%Decimal{}, :EGP] = scan_currency("‏1,234.56 ج.م.‏", "ar")
      assert [%Decimal{}, :MAD] = scan_currency("1.234,56 د.م.‏", "ar-MA")

      assert ["(", %Decimal{}, :EGP, ")"] =
               scan_currency("(؜1,234.56 ج.م.‏)", "ar")
    end

    test "a period after any other currency is left as text" do
      assert [%Decimal{}, :USD, "."] = scan_currency("100 USD.", "en")
      assert [:USD, ". ", %Decimal{}] = scan_currency("USD. 100", "en")
    end
  end

  # TR35's heuristics take a sign as a prefix or a suffix, and CLDR's
  # accounting formats write a negative amount in parentheses.
  describe "parse/2 signs and accounting parentheses" do
    test "a sign before or after the digits, with or without a space" do
      for string <- ["-5", "5-", "- 5", "5 -"] do
        assert {:ok, -5} = Parser.parse(string, locale: "en"), inspect(string)
      end

      assert {:ok, 5} = Parser.parse("+5", locale: "en")
      assert {:ok, -127.54} = Parser.parse("127,54-", locale: "nl")
    end

    test "parentheses negate what they hold" do
      assert {:ok, -5} = Parser.parse("(5)", locale: "en")
      assert {:ok, -5} = Parser.parse("( 5 )", locale: "en")
      assert {:ok, -1234.56} = Parser.parse("(1 234,56)", locale: "fr")
      assert {:ok, -5} = Parser.parse("(5.–)", locale: "de-CH")
    end

    test "two signs, or a parenthesis without its pair, are refused" do
      for string <- ["--5", "-5-", "+-5", "(5", "5)", "((5))", ")5(", "-", "()"] do
        assert {:error, _} = Parser.parse(string, locale: "en"), inspect(string)
      end
    end

    # Swiss "–.15" and Dutch "-,50" write a dash for the zero, so a minus
    # before a decimal mark with no digit ahead of it could be either.
    test "a minus before a bare decimal mark is refused" do
      for {string, locale} <- [{"-.5", "en"}, {"\u2212.5", "en"}, {"- .5", "en"}, {"-,5", "nl"}],
          options <- [[], [number: :decimal], [number: :float]] do
        assert {:error, _} = Parser.parse(string, [locale: locale] ++ options),
               inspect({locale, string, options})
      end
    end

    test "a decimal mark that opens or closes a number reads the same for every number type" do
      assert {:ok, 0.5} = Parser.parse(".5", locale: "en")
      assert {:ok, 0.5} = Parser.parse(".5", locale: "en", number: :float)
      assert {:ok, %Decimal{} = half} = Parser.parse(".5", locale: "en", number: :decimal)
      assert Decimal.equal?(half, "0.5")
      assert {:ok, 5} = Parser.parse("5.", locale: "en")
      assert {:ok, 5} = Parser.parse("5.", locale: "en", number: :integer)
      assert {:ok, -0.5} = Parser.parse(".5-", locale: "en")
      assert {:ok, -0.5} = Parser.parse("(.5)", locale: "en")
      assert {:ok, 0.5} = Parser.parse(",5", locale: "nl")

      for string <- [".", "-.", "..5", "5.."] do
        assert {:error, _} = Parser.parse(string, locale: "en"), inspect(string)
      end
    end

    # Some read "(-5)" as -5, a negative marked twice, and others as 5.
    test "a sign and parentheses together are refused" do
      for string <- ["(-5)", "-(5)", "(5-)", "(5)-", "(+5)", "+(5)", "(\u22125)"] do
        assert {:error, _} = Parser.parse(string, locale: "en"), inspect(string)
        assert {:error, _} = Parser.parse(string, locale: "en", number: :decimal), inspect(string)
      end
    end
  end

  describe "zero fraction written as a dash" do
    test "parse/2 reads it as a whole amount" do
      assert {:ok, 5} = Parser.parse("5.–", locale: "de-CH")
      assert {:ok, 5} = Parser.parse("5.—", locale: "de-CH")
      assert {:ok, 5} = Parser.parse("5.--", locale: "de-CH")
      assert {:ok, 5} = Parser.parse("5,-", locale: "nl")
      assert {:ok, 1234} = Parser.parse("1.234,-", locale: "nl")
      assert {:ok, -5} = Parser.parse("-5.–", locale: "de-CH")
    end

    test "parse/2 reads it only leniently, and only after digits" do
      assert {:error, _} = Parser.parse("5.–", locale: "de-CH", lenient: false)
      assert {:error, _} = Parser.parse(".–", locale: "de-CH")
      assert {:error, _} = Parser.parse("5.---", locale: "de-CH")
      # A dash after the digits with no decimal mark is a trailing minus.
      assert {:ok, -5} = Parser.parse("5-", locale: "en")
    end

    test "scan/2 reads it as part of the number" do
      assert ["CHF ", 5] = Parser.scan("CHF 5.–", locale: "de-CH")
      assert ["€ ", 5, " en ", 6] = Parser.scan("€ 5,- en 6,-", locale: "nl")
      assert ["CHF ", 5, ".–"] = Parser.scan("CHF 5.–", locale: "de-CH", lenient: false)
      assert [1, ".", -2] = Parser.scan("1.-2", locale: "en")
      assert ["€ ", 127.54, "-"] = Parser.scan("€ 127,54-", locale: "nl")
    end
  end

  describe "scan/2" do
    test "scans a string with a number" do
      result = Parser.scan("The prize is 23")
      assert ["The prize is ", 23] = result
    end

    test "scans a number followed by text" do
      result = Parser.scan("1kg")
      assert [1, "kg"] = result
    end
  end

  # A percent is read back as the value `Localize.Number.to_string/2`
  # formatted with `format: :percent`, wherever the locale puts the sign:
  # after the digits (en), after a no-break space (de, ckb), before them
  # (tr), before them and a no-break space (eu), between left-to-right
  # marks (ar), and as the Arabic percent with its letter mark (ar-EG).
  describe "parse/2 refuses NaN and infinity" do
    test "in Decimal's English words, for every number type" do
      for text <- ["NaN", "nan", "-NaN", "inf", "-inf", "INF", "Infinity", "-Infinity"],
          number <- [nil, :integer, :float, :decimal],
          locale <- [:en, :de, :fa] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Parser.parse(text, locale: locale, number: number)

        assert {:error, %Localize.InvalidValueError{}} =
                 Parser.parse(text, locale: locale, number: number, format: :percent)
      end
    end

    test "every number type reads the same text, or none does" do
      pieces =
        ["1", "12", "1.5", "1,5", ".", ",", "e", "E", "e5", "e-5", "e+5", "x", "_"] ++
          ["+", "-", " ", "NaN", "nan", "inf", "Infinity", "sNaN", "∞", "%", "0x"]

      strings =
        for first <- pieces,
            second <- pieces,
            last <- ["", "1", "e5", "."],
            do: first <> second <> last

      for locale <- [:en, :de], format <- [nil, :percent], string <- Enum.uniq(strings) do
        values =
          for number <- [nil, :float, :decimal] do
            case Parser.parse(string, locale: locale, number: number, format: format) do
              {:ok, %Decimal{} = value} -> Decimal.to_float(value)
              {:ok, value} -> value * 1.0
              {:error, _exception} -> :error
            end
          end

        assert match?([_], Enum.uniq(values)),
               "#{inspect(string)} in #{locale}, format #{inspect(format)}: #{inspect(values)}"
      end
    end

    test "no parse function raises or returns NaN or infinity, whatever the input" do
      inputs =
        [nil, "", :"", :x, 1, 1.5, Decimal.new("NaN"), %{}, [], {1}, "\xFF", "1\xFF", <<0>>] ++
          ["1e400", "1e-400", "-1e309", "NaN", "sNaN", "Infinity", "∞", "-∞", "1.e5", "e5", "."] ++
          [String.duplicate("9", 10_000), "1" <> String.duplicate("0", 400) <> "e5"]

      locales = [:en, :de, :"ar-EG", :fa, "xx", nil, 12, "\xFF"]

      calls = [
        &Parser.parse(&1, locale: &2, number: &3),
        &Parser.parse(&1, locale: &2, number: &3, format: :percent),
        &Parser.parse(&1, locale: &2, number: &3, format: :permille),
        &Localize.Number.parse(&1, locale: &2, number: &3),
        &Parser.scan(&1, locale: &2, number: &3),
        &Parser.parse_currency_amount(&1, locale: &2, number: &3),
        fn input, locale, _number -> Parser.resolve_per(input, locale: locale) end
      ]

      for call <- calls,
          input <- inputs,
          locale <- locales,
          number <- [nil, :integer, :float, :decimal] do
        values =
          case call.(input, locale, number) do
            {:ok, value} -> [value]
            {:error, _exception} -> []
            list when is_list(list) -> list
          end

        refute Enum.any?(values, &match?(%Decimal{coef: coef} when not is_integer(coef), &1)),
               "#{inspect(input)} in #{inspect(locale)} as #{inspect(number)} gave #{inspect(values)}"
      end
    end

    test "blank text is a miss for the single-string resolvers, and stays text in a list" do
      for text <- ["", "  "] do
        assert {:error, _exception} = Parser.resolve_per(text, locale: :en)
        assert {:error, _exception} = Parser.resolve_currency(text, locale: :en)
        assert {:error, _exception} = Parser.find_and_replace(%{"%" => :percent}, text)
        assert [^text, 5] = Parser.resolve_pers([text, 5], locale: :en)
      end
    end

    test "leaves the words as text when scanning for decimals" do
      assert ["x NaN ", Decimal.new("5"), " y"] ==
               Parser.scan("x NaN 5 y", locale: :en, number: :decimal)
    end
  end

  describe "parse/2 with format: :percent" do
    test "reads back what to_string/2 formats as a percent" do
      for locale <- @percent_locales, value <- @percent_values do
        decimal = Decimal.new(value)

        {:ok, string} =
          Localize.Number.to_string(decimal,
            format: :percent,
            locale: locale,
            max_fractional_digits: 4
          )

        assert {:ok, parsed} =
                 Parser.parse(string, locale: locale, number: :decimal, format: :percent),
               "#{locale} #{inspect(string)}"

        assert Decimal.equal?(parsed, decimal), "#{locale} #{inspect(string)}"
      end
    end

    test "reads the sign before or after the digits, or none" do
      for string <- ["45", "45%", "45 %", "%45", " 45 % ", "45％"] do
        assert {:ok, Decimal.new("0.45")} ==
                 Parser.parse(string, locale: :en, number: :decimal, format: :percent)
      end
    end

    test "reads a minus on either side of a leading sign" do
      assert {:ok, Decimal.new("-0.45")} ==
               Parser.parse("-%45", locale: :tr, number: :decimal, format: :percent)

      assert {:ok, Decimal.new("-0.45")} ==
               Parser.parse("%-45", locale: :tr, number: :decimal, format: :percent)

      assert {:ok, Decimal.new("-0.45")} ==
               Parser.parse("(45%)", locale: :en, number: :decimal, format: :percent)
    end

    test "reads the ASCII and the Arabic percent in any locale" do
      assert {:ok, Decimal.new("0.45")} ==
               Parser.parse("۴۵%", locale: :fa, number: :decimal, format: :percent)

      assert {:ok, Decimal.new("0.45")} ==
               Parser.parse("45٪", locale: :fa, number: :decimal, format: :percent)

      assert {:ok, Decimal.new("0.45")} ==
               Parser.parse("٤٥ %", locale: :"ar-EG", number: :decimal, format: :percent)
    end

    test "groups a percent as the locale's percent pattern does" do
      assert {:ok, Decimal.new("12.50")} ==
               Parser.parse("1 250%", locale: :tok, number: :decimal, format: :percent)

      assert {:ok, Decimal.new("12345.67")} ==
               Parser.parse("12,34,567%", locale: :"en-IN", number: :decimal, format: :percent)
    end

    test "divides exactly" do
      assert {:ok, 0.29} = Parser.parse("29%", format: :percent, number: :float)
      assert {:ok, 0.07} = Parser.parse("7%", format: :percent, number: :float)

      assert {:ok, Decimal.new("0.4512")} ==
               Parser.parse("45.12%", format: :percent, number: :decimal)
    end

    test "returns an integer only where the value is one" do
      assert {:ok, 2} = Parser.parse("200%", format: :percent, number: :integer)
      assert {:ok, 2} = Parser.parse("200%", format: :percent)
      assert {:ok, 0.45} = Parser.parse("45%", format: :percent)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("45%", format: :percent, number: :integer)
    end

    test "returns an error for text that is not a percent" do
      for string <- ["", "%", "%45%", "45%%", "45%5", "abc%", "45‰"] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Parser.parse(string, locale: :en, format: :percent),
               inspect(string)
      end
    end

    test "returns an error for an unknown format" do
      assert {:error, %Localize.InvalidValueError{value: :bogus}} =
               Parser.parse("45", format: :bogus)

      assert {:error, %Localize.InvalidValueError{value: :currency}} =
               Parser.parse("45", format: :currency)
    end

    test "checks a percent's grouping against the digits of the percent pattern alone" do
      assert {:ok, 12.34} ==
               Parser.parse("1,234%", locale: :en, format: :percent, lenient: false)

      assert {:ok, 12.34} ==
               Parser.parse("1.234 %", locale: :de, format: :percent, grouping: :sizes)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("1,2345%", locale: :en, format: :percent)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("1.2345 %", locale: :de, format: :percent)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("%\u00A01\u202F2345678\u202F90",
                 locale: :blo,
                 format: :percent,
                 grouping: :sizes
               )
    end

    test "measures the percent pattern's grouping without its sign or negative subpattern" do
      sizes = fn locale ->
        {:ok, tag} = Localize.validate_locale(locale)
        Localize.Number.Lexicon.grouping_sizes(tag, :latn, :percent)
      end

      assert {3, 3} == sizes.(:en)
      assert {3, 3} == sizes.(:de)
      assert {3, 2} == sizes.(:"en-IN")
      assert {3, 3} == sizes.(:tok)
      assert {2, 2} == sizes.(:blo)
    end

    test "types the value as a plain number is typed" do
      assert {:ok, 2} == Parser.parse("200%", format: :percent)
      assert {:ok, 2.0} == Parser.parse("200.0%", format: :percent)
      assert {:ok, 1.0e98} == Parser.parse("1e100%", format: :percent)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("200.0%", format: :percent, number: :integer)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("1e100%", format: :percent, number: :integer)
    end

    test "applies the exponent limit to the value, not the figure" do
      assert {:ok, 1.0e148} == Parser.parse("1e150%", format: :percent)

      assert {:ok, Decimal.new("1E+100")} ==
               Parser.parse("1e102%", format: :percent, number: :decimal)

      assert {:error, %Localize.InvalidValueError{}} =
               Parser.parse("1e-99%", format: :percent, number: :decimal)
    end

    test "an exponent past the limit is an error naming the text and the limit" do
      for {text, options} <- [{"1e101", []}, {"1e103%", [format: :percent]}] do
        assert {:error, %Localize.InvalidValueError{value: ^text} = error} =
                 Parser.parse(text, [number: :decimal] ++ options)

        assert Exception.message(error) =~ "within ±100"
      end
    end

    test "bounds only an exponent the text writes, never plain digits" do
      tiny = "0." <> String.duplicate("0", 100) <> "1"

      assert {:ok, Decimal.new("1E-101")} == Parser.parse(tiny, number: :decimal)

      assert {:ok, Decimal.new("1E-103")} ==
               Parser.parse(tiny <> "%", format: :percent, number: :decimal)

      assert {:error, %Localize.InvalidValueError{}} = Parser.parse("1e101", number: :decimal)
      assert {:error, %Localize.InvalidValueError{}} = Parser.parse("1E-500", number: :decimal)

      for locale <- [:en, :"ar-EG", :fr, :hi] do
        {:ok, string} =
          Localize.Number.to_string(Decimal.new("1E-101"), locale: locale, fractional_digits: 101)

        assert {:ok, Decimal.new("1E-101")} ==
                 Parser.parse(string, locale: locale, number: :decimal)

        {:ok, string} =
          Localize.Number.to_string(5.0e-324, locale: locale, fractional_digits: 330)

        assert {:ok, 5.0e-324} == Parser.parse(string, locale: locale)
      end
    end

    test "reads format: :standard as a plain number" do
      assert {:ok, 1234.5} == Parser.parse("1.234,5", locale: :de, format: :standard)
      assert {:ok, 45} == Parser.parse("45", format: :standard)
    end

    test "leaves a plain number's parsing unchanged" do
      assert {:error, %Localize.InvalidValueError{}} = Parser.parse("45%", locale: :en)
    end
  end

  describe "parse/2 with format: :permille" do
    test "reads back what to_string/2 formats as a per mille" do
      for locale <- @percent_locales, value <- @percent_values do
        decimal = Decimal.new(value)

        {:ok, string} =
          Localize.Number.to_string(decimal,
            format: :permille,
            locale: locale,
            max_fractional_digits: 4
          )

        assert {:ok, parsed} =
                 Parser.parse(string, locale: locale, number: :decimal, format: :permille),
               "#{locale} #{inspect(string)}"

        assert Decimal.equal?(parsed, decimal), "#{locale} #{inspect(string)}"
      end
    end

    test "groups as the percent pattern does" do
      assert {:ok, Decimal.new("1.234")} ==
               Parser.parse("1\u00A0234\u2030", locale: :tok, number: :decimal, format: :permille)
    end

    test "reads a per mille sign and divides by 1000" do
      assert {:ok, Decimal.new("0.012")} ==
               Parser.parse("12‰", number: :decimal, format: :permille)

      assert {:ok, Decimal.new("0.012")} ==
               Parser.parse("١٢؉", locale: :ar, number: :decimal, format: :permille)
    end

    test "returns an error for a percent sign" do
      assert {:error, %Localize.InvalidValueError{}} = Parser.parse("12%", format: :permille)
    end
  end

  describe "resolve_per/2" do
    test "resolves percent symbol" do
      result = Parser.resolve_per("11%")
      assert ["11", :percent] = result
    end

    test "reads the percent sign of the locale's own digits" do
      scanned = Parser.scan("\u0664\u0665\u066A\u061C", locale: "ar-EG")
      assert [45, :percent] = Parser.resolve_pers(scanned, locale: "ar-EG")
      assert [:percent] = Parser.resolve_per("\u066A", locale: "ar-EG")
    end
  end

  describe "input length cap" do
    test "rejects oversized number string" do
      cap = Parser.max_number_bytes()
      huge = String.duplicate("1", cap + 1)

      assert {:error, %Localize.ParseError{} = exception} = Parser.parse(huge)
      assert exception.reason == :input_too_large
      assert exception.size == byte_size(huge)
      assert exception.limit == cap
    end

    test "rejects Decimal with exponent magnitude above the cap" do
      max = Parser.max_decimal_exponent()
      # `parse/2` defaults to integer/float; force Decimal parsing so
      # the exponent guard fires. Anything above `max_decimal_exponent`
      # must be rejected so downstream multiplication or formatting
      # does not materialise huge mantissas.
      text = "1e#{max + 1}"

      assert {:error, %Localize.InvalidValueError{value: ^text} = error} =
               Parser.parse(text, number: :decimal)

      assert Exception.message(error) =~ "exponent"
      assert {:ok, _} = Parser.parse("1e#{max}", number: :decimal)
    end
  end

  # TR35 Parsing Numbers: "Any character with the decimal digit property is
  # unambiguous and should be accepted." Each digit has its Unicode decimal
  # value; ٫ (U+066B) is the Arabic decimal separator and ٬ (U+066C) the
  # Arabic thousands separator.
  describe "decimal digits of any number system" do
    test "Persian reads Arabic-Indic digits as well as its own" do
      assert {:ok, 1234} = Parser.parse("۱۲۳۴", locale: :fa)
      assert {:ok, 1234} = Parser.parse("١٢٣٤", locale: :fa)
      assert {:ok, 1234.5} = Parser.parse("١٬٢٣٤٫٥", locale: :fa)
    end

    test "Arabic, whose own system is Latin, reads both Arabic systems with Arabic separators" do
      assert {:ok, 1234.5} = Parser.parse("١٢٣٤٫٥", locale: :ar)
      assert {:ok, 1234.5} = Parser.parse("۱۲۳۴٫۵", locale: :ar)
      assert {:ok, 1234.5} = Parser.parse("١٬٢٣٤٫٥", locale: :ar)
      assert {:ok, 1234.5} = Parser.parse("1,234.5", locale: :ar)
    end

    test "Egyptian Arabic reads both Arabic systems" do
      assert {:ok, 1234.5} = Parser.parse("١٢٣٤٫٥", locale: :"ar-EG")
      assert {:ok, 1234.5} = Parser.parse("۱۲۳۴٫۵", locale: :"ar-EG")
      assert {:ok, 1234.5} = Parser.parse("1,234.5", locale: :"ar-EG")
    end

    test "digits of two systems mixed in one number" do
      # Persian and Arabic keyboards differ at 4, 5 and 6.
      assert {:ok, 12_345} = Parser.parse("۱۲۳٤٥", locale: :fa)
      assert {:ok, 1234.56} = Parser.parse("۱٬۲۳٤٫٥۶", locale: :fa)
      assert {:ok, 1234.5} = Parser.parse("١٢٣۴٫۵", locale: :ar)
      assert {:ok, 15} = Parser.parse("1٥", locale: :en)
    end

    test "digits of other scripts read in any locale" do
      assert {:ok, 12} = Parser.parse("１２", locale: :en)
      assert {:ok, 1234.5} = Parser.parse("१,२३४.५", locale: :en)
      assert {:ok, 1234.5} = Parser.parse("१,२३४.५", locale: :hi)
      assert {:ok, 789} = Parser.parse("๗๘๙", locale: :de)
    end

    test "an ideograph that is no decimal digit is not read as one" do
      assert {:error, _} = Parser.parse("一", locale: :zh)
    end

    # CLDR gives `pa` and `pa-Guru` (`arabext`) and `az` (`arab`) a "," group
    # and a "٫" decimal, and `ur` and `ur-IN` (`arab`) a "," group and a "،"
    # decimal: characters of one lenient family. TR35: "any symbol must
    # appear in at most one set", so each is read as its locale says.
    test "a decimal and a group separator of one lenient family" do
      assert {:ok, 1234.5} = Parser.parse("۱,۲۳۴٫۵", locale: :pa)
      assert {:ok, -98_765.25} = Parser.parse("-۹۸,۷۶۵٫۲۵", locale: :"pa-Guru")
      assert {:ok, 1234.5} = Parser.parse("١,٢٣٤٫٥", locale: :az)
      assert {:ok, 1234.5} = Parser.parse("١,٢٣٤،٥", locale: :ur)
      assert {:ok, 1_234_567.5} = Parser.parse("١,٢٣٤,٥٦٧،٥", locale: :"ur-IN", grouping: :sizes)
      assert {:ok, 1.25} = Parser.parse("۱٫۲۵", locale: :pa)
      assert {:ok, 1.25} = Parser.parse("١،٢٥", locale: :ur)
    end

    test "a caller who names the number system reads its digits and Latin ones alone" do
      assert {:error, _} = Parser.parse("١٢", locale: :en, number_system: :latn)
      assert {:ok, 12} = Parser.parse("١٢", locale: :en, number_system: :arab)
      assert {:error, _} = Parser.parse("۱۲۳٤", locale: :fa, number_system: :arabext)
    end
  end

  describe "parse/2 reads long numbers under every number type" do
    test "more than 34 significant digits read as a decimal" do
      digits = String.duplicate("9", 40)
      integer = String.to_integer(digits)

      assert {:ok, ^integer} = Parser.parse(digits, locale: :en, number: :integer)
      assert {:ok, decimal} = Parser.parse(digits, locale: :en, number: :decimal)
      assert Decimal.equal?(decimal, Decimal.new(integer))
    end
  end

  describe "scan/2 reads a decimal mark before an exponent" do
    test "scan/2 reads \"1.e5\" as parse/2 does" do
      for type <- [nil, :float] do
        assert ["costs ", 100_000.0, " now"] =
                 Parser.scan("costs 1.e5 now", locale: :en, number: type)
      end

      assert ["costs ", %Decimal{} = decimal, " now"] =
               Parser.scan("costs 1.e5 now", locale: :en, number: :decimal)

      assert Decimal.equal?(decimal, Decimal.new("1E+5"))
      assert ["see ", 1, ".end"] = Parser.scan("see 1.end", locale: :en)
    end
  end

  describe "parse/2 at the edges of the float range" do
    test "a nonzero number too small for a float is an error for every number type" do
      for string <- ["1e-400", "1.e-400", "2e-324"],
          number <- [nil, :float, :decimal],
          format <- [nil, :percent] do
        assert {:error, _exception} =
                 Parser.parse(string, locale: :en, number: number, format: format)
      end
    end

    test "a zero is zero whatever its exponent, for every number type" do
      for string <- ["0e9999999999", "0e-9999999999", "0.000e500"], format <- [nil, :percent] do
        assert {:ok, +0.0} = Parser.parse(string, locale: :en, number: :float, format: format)

        assert {:ok, %Decimal{coef: 0}} =
                 Parser.parse(string, locale: :en, number: :decimal, format: format)

        assert {:ok, zero} = Parser.parse(string, locale: :en, format: format)
        assert zero == 0
      end
    end
  end
end
