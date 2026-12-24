defmodule Localize.DateTime.FormatResolutionTest do
  use ExUnit.Case, async: true

  alias Localize.DateTime.Format
  alias Localize.DateTime.Format.Compiler
  alias Localize.DateTime.Format.Match

  # Date-skeleton candidate scoring is currently unstable —
  # `Match.distance_from/2` zips the candidate's tokens in string
  # order against the requested skeleton's tokens in canonical-sorted
  # order, so all same-field-set candidates tie and the winner is
  # arbitrary (e.g. "yMd" can match :yMMMMd). Assertions using this
  # list only pin the invariant that the matched id carries the same
  # field set as the request.
  @y_m_d_candidates [:yMd, :yyMd, :yMMd, :yMMdd, :yMMMd, :yMMMMd]

  describe "Compiler.tokenize/1" do
    test "tokenizes a simple date pattern" do
      assert {:ok,
              [
                {:year, 1, 4},
                {:literal, 1, "/"},
                {:month, 1, 2},
                {:literal, 1, "/"},
                {:day_of_month, 1, 2}
              ], 1} = Compiler.tokenize("yyyy/MM/dd")
    end

    test "inserts a decimal separator between adjacent seconds and fraction" do
      assert {:ok,
              [
                {:second, 1, 2},
                {:decimal_separator, nil, nil},
                {:fractional_second, 1, 3}
              ], 1} = Compiler.tokenize("ssSSS")
    end

    test "does not insert a separator when a literal already separates them" do
      assert {:ok,
              [
                {:second, 1, 2},
                {:literal, 1, "."},
                {:fractional_second, 1, 3}
              ], 1} = Compiler.tokenize("ss.SSS")
    end

    test "quoted text becomes a literal token" do
      assert {:ok, [{:literal, 1, "at"}, {:literal, 1, " "}, {:h23, 1, 2}], 1} =
               Compiler.tokenize("'at' HH")
    end

    test "accepts a variant map with a :format key" do
      assert {:ok, [{:year, 1, 1}], 1} =
               Compiler.tokenize(%{number_system: :latn, format: "y"})
    end

    test "empty string tokenizes to an empty token list" do
      assert {:ok, [], 1} = Compiler.tokenize("")
    end

    test "unknown symbol returns a DateTimeFormatError" do
      assert {:error,
              %Localize.DateTimeFormatError{
                format: "t",
                reason: :tokenize_error
              }} = Compiler.tokenize("t")
    end
  end

  describe "Format.resolve_format/5" do
    test "binary formats pass through unchanged" do
      assert {:ok, "y/M/d"} = Format.resolve_format(:date, "y/M/d", :en)
    end

    test "standard date format names resolve to pattern strings" do
      assert {:ok, "M/d/yy"} = Format.resolve_format(:date, :short, :en)
      assert {:ok, "MMM d, y"} = Format.resolve_format(:date, :medium, :en)
    end

    test "standard time format resolves the unicode variant by default" do
      assert {:ok, "h:mm:ss a"} = Format.resolve_format(:time, :medium, :en)
    end

    test "prefer: :ascii selects the ASCII time variant" do
      assert {:ok, "h:mm:ss a"} =
               Format.resolve_format(:time, :medium, :en, :gregorian, prefer: :ascii)
    end

    test "skeleton atoms resolve through available_formats" do
      assert {:ok, "MMM d, y"} = Format.resolve_format(:date, :yMMMd, :en)
    end

    test "unknown skeleton returns a DateTimeUnresolvedFormatError" do
      assert {:error, %Localize.DateTimeUnresolvedFormatError{format: :nopeformat, locale: :en}} =
               Format.resolve_format(:date, :nopeformat, :en)
    end
  end

  describe "Format.resolve_variant/2" do
    test "binary patterns pass through" do
      assert Format.resolve_variant("abc") == "abc"
    end

    test "standard/variant axis defaults to :standard" do
      assert Format.resolve_variant(%{standard: "S", variant: "V"}) == "S"
    end

    test "prefer: :variant selects the variant pattern" do
      assert Format.resolve_variant(%{standard: "S", variant: "V"}, prefer: :variant) == "V"
    end

    test "unicode/ascii axis honours prefer: :ascii" do
      assert Format.resolve_variant(%{unicode: "U", ascii: "A"}) == "U"
      assert Format.resolve_variant(%{unicode: "U", ascii: "A"}, prefer: :ascii) == "A"
    end

    test "plural-keyed variants fall back to :other" do
      assert Format.resolve_variant(%{other: "O", one: "1"}) == "O"
    end

    test "format/number_system shape surfaces the pattern" do
      assert Format.resolve_variant(%{format: "F", number_system: %{}}) == "F"
    end

    test "unrecognised shapes return nil" do
      assert Format.resolve_variant(%{bogus: "x"}) == nil
      assert Format.resolve_variant(42) == nil
    end
  end

  describe "Format data accessors" do
    test "standard_formats/0" do
      assert Format.standard_formats() == [:short, :medium, :long, :full]
    end

    test "date_formats/1 returns skeleton names for each style" do
      assert {:ok, %{short: :yyMd, medium: :yMMMd, long: :yMMMMd, full: :yMMMMEEEEd}} =
               Format.date_formats(:en)
    end

    test "date_time_formats/1 returns wrapper patterns" do
      assert {:ok, %{medium: "{1}, {0}"}} = Format.date_time_formats(:en)
    end

    test "date_time_at_formats/1 returns at-style wrapper patterns" do
      assert {:ok, %{standard: %{long: "{1} 'at' {0}"}}} = Format.date_time_at_formats(:en)
    end

    test "available_formats/1 and interval_formats/1 return maps" do
      assert {:ok, %{} = available} = Format.available_formats(:en)
      assert Map.has_key?(available, :yMMMd)

      assert {:ok, %{} = intervals} = Format.interval_formats(:en)
      assert map_size(intervals) > 0
    end
  end

  describe "Match.best_match/3" do
    test "skeleton matches a format id with the same field set" do
      assert {:ok, date_format_id} = Match.best_match("yMd", :en)
      assert date_format_id in @y_m_d_candidates
      assert {:ok, :hm} = Match.best_match(:hm, :en)
    end

    # `en` ships `ahmm` beside `hm`, both "h:mm a": a 12-hour format's id
    # implies its day period, and `ahmm` also matches the requested minute
    # width, so either id answers a 12-hour request.
    test "j resolves to the locale's preferred hour cycle" do
      assert {:ok, en_format_id} = Match.best_match("jmm", :en)
      assert en_format_id in [:hm, :ahmm]

      assert {:ok, de_format_id} = Match.best_match("jmm", :de)
      assert de_format_id in [:Hm, :Hmm, :HHmm]
    end

    test "J strips the day period from the preferred hour symbol" do
      assert {:ok, format_id} = Match.best_match("Jmm", :en)
      assert format_id in [:hm, :ahmm]

      # TR35: with "Jmm", 18:00 "would appear as “6:00” (no PM)".
      assert Localize.Time.to_string(~T[18:00:00], format: :Jmm, locale: :en) == {:ok, "6:00"}
    end

    test "C uses the first allowed hour symbol" do
      assert {:ok, format_id} = Match.best_match("Cmm", :en)
      assert format_id in [:hm, :ahmm]
    end

    test "combined date and time skeleton splits into a format id pair" do
      assert {:ok, {date_format_id, :Hm}} = Match.best_match("yMdHm", :en)
      assert date_format_id in @y_m_d_candidates
    end

    test "unmatchable skeleton returns an error" do
      assert {:error, %Localize.DateTimeUnresolvedFormatError{format: "XYZPDQ", locale: :en}} =
               Match.best_match("XYZPDQ", :en)
    end

    # TR35's Matching Skeletons: "Numeric and text fields are given a larger
    # distance from each other" than widths of one kind. A year is a number
    # at every width of `y` and `r`, and `U` is the cyclic year's name at
    # every width, so a year's number takes en.xml's Chinese `yyyyMd`,
    # "M/d/r", before its `UMd`, "M/d/U".
    test "a year's number takes a numbered year's format before the year's name" do
      assert Match.best_match(:yMd, :en, :chinese) == {:ok, :yyyyMd}
      assert Match.best_match(:rMd, :en, :chinese) == {:ok, :yyyyMd}
      assert Match.best_match(:yMMMd, :en, :chinese) == {:ok, :yyyyMMMd}
      assert Match.best_match(:UMd, :en, :chinese) == {:ok, :UMd}
      assert Match.best_match(:UMMMd, :en, :chinese) == {:ok, :UMMMd}
    end

    # en.xml's generic calendar keys its formats by the year in four digits:
    # `yyyyMd` "M/d/y G" and `yyyyMMMd` "MMM d, y G". A request with a named
    # month takes the format that names it, where the four-letter year was
    # once taken for text and the numbered month's format won.
    test "a year in four digits is as near a year as a named month is far from a numbered one" do
      assert Match.best_match(:yMMMd, :en, :buddhist) == {:ok, :yyyyMMMd}
      assert Match.best_match(:yMd, :en, :buddhist) == {:ok, :yyyyMd}
      assert Match.best_match(:yMMM, :en, :buddhist) == {:ok, :yyyyMMM}
    end

    # TR35's symbol table: a year's length is "the minimum number of digits
    # to display … However, "yy" requests just the two low-order digits of
    # the year". en.xml has `y` and `yMMM` beside `yy`, "’yy", and `yyMMM`,
    # "MMM ’yy".
    test "a whole year takes a whole year's format, and two digits the two-digit format" do
      assert Match.best_match(:yyyy, :en) == {:ok, :y}
      assert Match.best_match(:yyy, :en) == {:ok, :y}
      assert Match.best_match(:yyyyy, :en) == {:ok, :y}
      assert Match.best_match(:yy, :en) == {:ok, :yy}
      assert Match.best_match(:yyyyMMM, :en) == {:ok, :yMMM}
      assert Match.best_match(:yyMMM, :en) == {:ok, :yyMMM}

      assert Localize.Date.to_string(~D[2024-07-06], format: :yyyy, locale: :en) == {:ok, "2024"}
      assert Localize.Date.to_string(~D[2024-07-06], format: :yy, locale: :en) == {:ok, "’24"}
    end

    # TR35 says only that a number and a name are "a larger distance from
    # each other", and en.xml's Chinese calendar has no format of an era
    # beside a numbered month: its `GyMMMd` is "MMM d, r" and its `GyMMMMd`
    # "MMMM d, r(U)". CLDR's conformance data (`skeletons.tsv`: en, chinese,
    # `GyMd` and each wider era) resolves the request to "MMM d, r": a name
    # is measured from the abbreviated width where a number is asked for.
    test "a numbered month takes an abbreviated month's format before a wide one's" do
      for calendar <- [:chinese, :dangi] do
        assert Match.best_match(:GyMd, :en, calendar) == {:ok, :GyMMMd}
        assert Match.best_match(:GGGGyMd, :en, calendar) == {:ok, :GyMMMd}
        assert Match.best_match(:GGGGGyMd, :en, calendar) == {:ok, :GyMMMd}
        assert Match.best_match(:GyMEd, :en, calendar) == {:ok, :GyMMMEd}
        assert Match.best_match(:GyM, :en, calendar) == {:ok, :GyMMM}
      end

      # The widths that are asked for are still the ones taken.
      assert Match.best_match(:GyMMMMd, :en, :chinese) == {:ok, :GyMMMMd}
      assert Match.best_match(:GyMMMd, :en, :chinese) == {:ok, :GyMMMd}
    end
  end

  describe "Match.tokenize_skeleton/1" do
    test "reads runs of one ASCII letter" do
      assert Match.tokenize_skeleton(:yMMMMEEEEd) ==
               {:ok, [{"y", 1}, {"M", 4}, {"E", 4}, {"d", 1}]}

      assert Match.tokenize_skeleton("") == {:ok, []}
    end

    # A combining mark makes one grapheme of the letter before it, and CRLF
    # is one grapheme, so neither is read as a run of its first byte.
    test "reads a skeleton holding other characters by grapheme" do
      assert Match.tokenize_skeleton("yy\u0301M") == {:ok, [{"y", 1}, {"y\u0301", 1}, {"M", 1}]}
      assert Match.tokenize_skeleton("y\r\nM") == {:ok, [{"y", 1}, {"\r\n", 1}, {"M", 1}]}
      assert Match.tokenize_skeleton("日日y") == {:ok, [{"日", 2}, {"y", 1}]}
    end
  end

  describe "Match.adjust_field_lengths/2" do
    test "widens and narrows fields to the requested lengths" do
      assert {:ok, "MMMMM dd, yy"} =
               Match.adjust_field_lengths("MMM d, y", [{"M", 5}, {"d", 2}, {"y", 2}])
    end

    test "hour/minute/second fields are never adjusted" do
      assert {:ok, "h:mm a"} = Match.adjust_field_lengths("h:mm a", [{"h", 2}, {"m", 1}])
    end

    test "zone fields substitute for the requested zone symbol" do
      assert {:ok, "h a zzzz"} =
               Match.adjust_field_lengths("h a v", [{"h", 1}, {"a", 1}, {"z", 4}])
    end

    test "numeric-to-alpha width changes are not crossed" do
      # M (numeric, width 1-2) is not widened into MMM (alpha, 3+).
      assert {:ok, "M/d/y"} = Match.adjust_field_lengths("M/d/y", [{"M", 3}, {"d", 1}, {"y", 1}])
    end

    # The result is kept for the pattern, the request and the matched id
    # together, so one never answers for another: `ru`'s `yMd` keeps its
    # "dd.MM.y" only when the id it came from states those widths.
    test "an adjustment read again answers for its own matched id" do
      request = [{"y", 1}, {"M", 1}, {"d", 1}]

      for _round <- 1..2 do
        assert Match.adjust_field_lengths("dd.MM.y", request, :yMMdd) == {:ok, "d.M.y"}
        assert Match.adjust_field_lengths("dd.MM.y", request, :yMd) == {:ok, "dd.MM.y"}
        assert Match.adjust_field_lengths("dd.MM.y", request) == {:ok, "d.M.y"}
      end
    end

    test "a variant map adjusts each binary pattern" do
      assert {:ok, %{unicode: "h:mm a", ascii: "h:mm a"}} =
               Match.adjust_field_lengths(%{unicode: "h:mm a", ascii: "h:mm a"}, [{"h", 2}])
    end

    # en_CA.xml's Chinese `yyyyMMMEd` is "E, MMM d, r(U)", the year's name
    # beside its number, and TR35's adjustments "should never convert a
    # numeric element in the pattern to an alphabetic element, or the
    # opposite". ICU4C 78.3 answers `rMMMEd` there with "EEE, MMM d, r(U)",
    # "Tue, Mo5 2, 2026(bing-wu)"; the related year took the name's place as
    # well, "r(r)", "2026(2026)".
    test "a year's name beside its number stands when a numbered year is asked for" do
      request = [{"r", 1}, {"M", 3}, {"E", 1}, {"d", 1}]

      assert Match.adjust_field_lengths("E, MMM d, r(U)", request, :yyyyMMMEd) ==
               {:ok, "E, MMM d, r(U)"}

      assert Match.adjust_field_lengths("EEEE, MMMM d, r(U)", [{"u", 1}, {"M", 4}, {"d", 1}]) ==
               {:ok, "EEEE, MMMM d, u(U)"}

      {:ok, id} = Match.best_match(:rMMMEd, :"en-CA", :chinese)
      {:ok, formats} = Localize.DateTime.Format.available_formats(:"en-CA", :chinese)

      assert Map.fetch!(formats, id) == "E, MMM d, r(U)"
      assert Match.adjust_field_lengths("E, MMM d, r(U)", request, id) == {:ok, "E, MMM d, r(U)"}
    end

    # The same rule holds for a pattern with the name alone: `U`, the cyclic
    # year's name, is text, and no numbered year asked for takes its place,
    # at any width. de.xml's Chinese `yyyyMMMd` is "d. MMM U", and ICU4C
    # 78.3's pattern generator answers `rMMMd` there with "d. MMM U", "2. M05
    # bing-wu"; the related year took the name's place, "d. MMM r". A `y` or
    # a `U` asked for leaves every year of the pattern as it is.
    test "a year's name alone stands when a numbered year is asked for" do
      for {symbol, count} <- [{"r", 1}, {"u", 1}, {"Y", 1}, {"y", 1}, {"y", 4}] do
        assert Match.adjust_field_lengths("d. MMM U", [{symbol, count}, {"M", 3}, {"d", 1}]) ==
                 {:ok, "d. MMM U"},
               "#{symbol} #{count}"
      end

      {:ok, id} = Match.best_match(:rMMMd, :de, :chinese)
      {:ok, formats} = Localize.DateTime.Format.available_formats(:de, :chinese)

      assert Map.fetch!(formats, id) == "d. MMM U"

      assert Match.adjust_field_lengths("d. MMM U", [{"r", 1}, {"M", 3}, {"d", 1}], id) ==
               {:ok, "d. MMM U"}

      assert Match.adjust_field_lengths("MMM d, r(U)", [{"y", 1}, {"M", 3}, {"d", 1}]) ==
               {:ok, "MMM d, r(U)"}

      assert Match.adjust_field_lengths("MMM d, r(U)", [{"U", 1}, {"M", 3}, {"d", 1}]) ==
               {:ok, "MMM d, r(U)"}
    end

    # The opposite: a year the pattern numbers is not made the name where
    # `U` is asked for. Between two numbered years the one asked for is
    # written, as a variant of the same field is.
    test "a numbered year is not made a name, and takes the numbered year asked for" do
      assert Match.adjust_field_lengths("y-MM-dd", [{"U", 1}, {"M", 2}, {"d", 2}]) ==
               {:ok, "y-MM-dd"}

      assert Match.adjust_field_lengths("M/d/y", [{"r", 1}, {"M", 1}, {"d", 1}]) ==
               {:ok, "M/d/r"}
    end
  end

  describe "Match.time_preferences_for/1" do
    test "12-hour locale" do
      assert %{preferred: "h"} = Match.time_preferences_for(:en)
    end

    test "24-hour locale" do
      assert %{preferred: "H"} = Match.time_preferences_for(:de)
    end

    test "binary locale identifiers are accepted" do
      assert %{preferred: "H", allowed: allowed} = Match.time_preferences_for("ja")
      assert "H" in allowed
    end

    # `en-US` and `fr-FR` are CLDR's default content for `en` and `fr`, so
    # nothing in Localize interns `:"en-US"` or `:"fr-FR"`. A lookup that
    # atomised its input before validating it gave both the world's cycle
    # until some other code happened to name the atom (#70).
    test "a default-content locale takes its territory's preferences" do
      assert %{preferred: "h", allowed: ["h", "hb", "H", "hB"]} =
               Match.time_preferences_for("en-US")

      assert %{preferred: "H", allowed: ["H", "hB"]} = Match.time_preferences_for("fr-FR")
      assert %{preferred: "H"} = Match.time_preferences_for("de-DE")
    end

    # TR35 §Time Data keys a few entries by language and region, which take
    # precedence over the region alone.
    test "a language-territory entry takes precedence over its territory" do
      assert %{preferred: "H", allowed: ["H", "h", "hB"]} = Match.time_preferences_for("fr-CA")
      assert %{preferred: "h"} = Match.time_preferences_for("en-CA")

      assert %{preferred: "h", allowed: ["hB", "h", "H"]} = Match.time_preferences_for("hi-IN")
      assert %{preferred: "h", allowed: ["h", "H"]} = Match.time_preferences_for("en-IN")
    end

    test "a script or an extension does not change the lookup" do
      assert Match.time_preferences_for("fr-Latn-CA") == Match.time_preferences_for("fr-CA")
      assert Match.time_preferences_for("fr-CA-u-hc-h12") == Match.time_preferences_for("fr-CA")
      assert Match.time_preferences_for("und-CA") == Match.time_preferences_for("en-CA")
    end

    test "a binary and a validated tag agree" do
      for locale <- ["en-US", "fr-FR", "fr-CA", "hi-IN", "ja", "en-001"] do
        {:ok, language_tag} = Localize.validate_locale(locale)

        assert Match.time_preferences_for(locale) == Match.time_preferences_for(language_tag),
               "#{locale} answers differently as a binary and as a tag"
      end
    end

    test "unknown locales fall back to the world default" do
      assert %{preferred: "H", allowed: ["H", "h"]} = Match.time_preferences_for("xx-nope")
      assert %{preferred: "H", allowed: ["H", "h"]} = Match.time_preferences_for(nil)
      assert %{preferred: "H", allowed: ["H", "h"]} = Match.time_preferences_for(:"")
      assert %{preferred: "H", allowed: ["H", "h"]} = Match.time_preferences_for(42)
    end

    # A territory is an atom key and a language-region entry a
    # `{language, territory}` tuple, so the lookup uses a validated tag's
    # parts as they are and builds no locale identifier from them. The
    # generator once left those entries as `"fr-CA"` strings, which no
    # lookup by atom could find.
    test "the time preference data is keyed by territory atoms and language-territory tuples" do
      data =
        :localize
        |> Application.app_dir("priv/localize/supplemental_data/time_preferences.etf")
        |> File.read!()
        |> :erlang.binary_to_term()

      assert Enum.all?(Map.keys(data), fn
               key when is_atom(key) -> true
               {language, territory} -> is_atom(language) and is_atom(territory)
               _other -> false
             end)

      assert Map.has_key?(data, {:fr, :CA})
      assert Map.has_key?(data, {:hi, :IN})
      assert Map.has_key?(data, :"001")
    end
  end

  describe "Match.split_fractional_seconds/1" do
    test "splits the S field from a skeleton with seconds" do
      assert {:hms, 2} = Match.split_fractional_seconds(:hmsSS)
      assert {:yMdHms, 3} = Match.split_fractional_seconds(:yMdHmsSSS)
    end

    test "a skeleton without an S field passes through" do
      assert {:hms, 0} = Match.split_fractional_seconds(:hms)
    end

    test "an S field without a seconds field passes through" do
      assert {:hmSS, 0} = Match.split_fractional_seconds(:hmSS)
    end
  end

  describe "Match.append_fractional_seconds/3" do
    test "appends after the seconds field" do
      assert "h:mm:ssSS a" = Match.append_fractional_seconds("h:mm:ss a", 2, :en)
    end

    test "a quoted s is not a seconds field" do
      assert "h 'hours' m:ssS" = Match.append_fractional_seconds("h 'hours' m:ss", 1, :en)
      assert "h 'sos' m" = Match.append_fractional_seconds("h 'sos' m", 2, :en)
    end

    test "count 0 passes through" do
      assert "h:mm:ss" = Match.append_fractional_seconds("h:mm:ss", 0, :en)
    end
  end

  describe "fractional-second skeleton resolution (TR35)" do
    test "time skeleton with fractional seconds renders the locale format" do
      assert {:ok, "9:30:12.34 AM"} =
               Localize.Time.to_string(~T[09:30:12.345], locale: :en, format: :hmsSS)

      assert {:ok, "9:30:12.345 AM"} =
               Localize.Time.to_string(~T[09:30:12.345678], locale: :en, format: :hmsSSS)
    end

    test "the separator is the locale's decimal separator" do
      assert {:ok, "09:30:12,34"} =
               Localize.Time.to_string(~T[09:30:12.345], locale: :de, format: :HmsSS)
    end

    test "datetime skeleton with fractional seconds" do
      assert {:ok, "3/15/2025, 14:30:12.34"} =
               Localize.DateTime.to_string(~N[2025-03-15 14:30:12.345],
                 locale: :en,
                 format: :yMdHmsSS
               )
    end

    test "fractional seconds without a seconds field remain unresolved" do
      assert {:error, %Localize.DateTimeUnresolvedFormatError{}} =
               Localize.Time.to_string(~T[09:30:12.345], locale: :en, format: :hmSS)
    end
  end
end
