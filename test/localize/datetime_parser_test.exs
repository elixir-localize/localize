defmodule Localize.DateTime.ParserTest do
  use ExUnit.Case, async: true

  doctest Localize.DateTime.Parser

  describe "Localize.DateTime.Parser.parse/2 — dispatch" do
    test "ISO date returns a Date" do
      assert {:ok, ~D[2026-05-16]} = Localize.DateTime.Parser.parse("2026-05-16", locale: :en)
    end

    test "locale-formatted date returns a Date" do
      assert {:ok, ~D[2026-05-16]} = Localize.DateTime.Parser.parse("5/16/26", locale: :en)
    end

    test "ISO time returns a Time" do
      assert {:ok, ~T[14:30:00]} = Localize.DateTime.Parser.parse("14:30:00", locale: :en)
    end

    test "12-hour time returns a Time" do
      assert {:ok, ~T[14:30:00]} = Localize.DateTime.Parser.parse("2:30 PM", locale: :en)
    end

    test "ISO datetime returns a NaiveDateTime" do
      assert {:ok, ~N[2026-05-16 14:30:00]} =
               Localize.DateTime.Parser.parse("2026-05-16T14:30:00", locale: :en)
    end

    test "locale-formatted datetime returns a NaiveDateTime" do
      assert {:ok, ~N[2026-05-16 14:30:00]} =
               Localize.DateTime.Parser.parse("May 16, 2026, 2:30 PM", locale: :en)
    end

    test "ISO datetime with Z offset returns a DateTime" do
      assert {:ok, %DateTime{}} =
               Localize.DateTime.Parser.parse("2026-05-16T14:30:00Z", locale: :en)
    end

    test "ISO range returns a Date.Range" do
      assert {:ok, %Date.Range{} = range} =
               Localize.DateTime.Parser.parse("2026-05-05 – 2026-05-10", locale: :en)

      assert range.first == ~D[2026-05-05]
      assert range.last == ~D[2026-05-10]
    end

    test "locale-formatted range returns a Date.Range" do
      assert {:ok, %Date.Range{} = range} =
               Localize.DateTime.Parser.parse("May 5, 2026 – May 10, 2026", locale: :en)

      assert range.first == ~D[2026-05-05]
      assert range.last == ~D[2026-05-10]
    end

    test "range with 'to' separator returns a Date.Range" do
      assert {:ok, %Date.Range{} = range} =
               Localize.DateTime.Parser.parse("May 5, 2026 to May 10, 2026", locale: :en)

      assert range.first == ~D[2026-05-05]
      assert range.last == ~D[2026-05-10]
    end
  end

  describe "the :locale option of the parsers" do
    # Only an absent or `nil` locale is the process locale: `false` is an
    # invalid locale, as it is for the formatters.
    test "false is refused and nil is the process locale" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Date.parse("1 Jan 2025", locale: false)

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.DateTime.parse("1 Jan 2025 10:00", locale: false)

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Time.parse("10:00", locale: false)

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.DateTime.Timezone.resolve("Europe/Paris", ~N[2025-01-01 10:00:00],
                 locale: false
               )

      assert Localize.Date.parse("1 Jan 2025", locale: nil) == {:ok, ~D[2025-01-01]}
    end
  end

  # Only the Gregorian half of the `:calendar` option can be exercised here.
  # The non-Gregorian cases need calendar modules that ship with
  # `calendrical`, and are covered by that package's own suite.
  describe "Localize.DateTime.Parser.parse/2 — calendar option" do
    test "calendar option accepts Calendar.ISO as alias for :gregorian" do
      assert {:ok, ~D[2026-05-16]} =
               Localize.DateTime.Parser.parse("2026-05-16", locale: :en, calendar: Calendar.ISO)
    end

    # A calendar whose module is not installed is reported rather than
    # quietly swapped for `Calendar.ISO`, before any shape is tried.
    test "a calendar whose module is absent is reported, not substituted" do
      assert {:error, %Localize.UnknownCalendarError{calendar: Calendrical.Hebrew}} =
               Localize.DateTime.Parser.parse("2026-05-16",
                 locale: :en,
                 calendar: Calendrical.Hebrew
               )
    end
  end

  # ICU4C 78.3 writes `vi`'s short, medium and long date-times
  # "HH:mm d/M/yy", "HH:mm:ss d MMM, y" and "'lúc' HH:mm:ss z d MMMM, y":
  # CLDR's `vi` date-time patterns are "{0} {1}" and "'lúc' {0} {1}", the
  # time first.
  describe "Localize.DateTime.parse/2 — a date-time pattern with the time first" do
    test "reads the time before the date" do
      assert Localize.DateTime.parse("10:05 1/4/23", locale: :vi) ==
               {:ok, ~N[2023-04-01 10:05:00]}

      assert Localize.DateTime.parse("10:05:00 1 thg 4, 2023", locale: :vi) ==
               {:ok, ~N[2023-04-01 10:05:00]}
    end

    test "reads the literal text the pattern puts before the time" do
      assert Localize.DateTime.parse("lúc 10:05:00 UTC 1 tháng 4, 2023", locale: :vi) ==
               {:ok, ~U[2023-04-01 10:05:00Z]}
    end
  end

  # CLDR joins a long date and a time with "um" in `de`, "à" in `fr` and
  # "at" in `en`, and puts "lúc" before the two in `vi`.
  describe "Localize.DateTime.parse/2 — the words that join a date and a time" do
    test "are read in any case" do
      for {locale, text} <- [
            de: "5. JANUAR 2026 UM 18:30",
            fr: "5 JANVIER 2026 À 18:30",
            en: "JANUARY 5, 2026 AT 6:30 PM",
            vi: "Lúc 18:30 5 tháng 1, 2026"
          ] do
        assert Localize.DateTime.parse(text, locale: locale) == {:ok, ~N[2026-01-05 18:30:00]},
               text
      end
    end

    test "join a date to an hour written with a word" do
      for {locale, text} <- [
            de: "5. Januar 2026 um 18 Uhr 30",
            de: "05.01.2026, 18:30 Uhr",
            fr: "5 janvier 2026 à 18h30",
            es: "5 de enero de 2026, 18:30 h",
            ja: "2026年1月5日 午後6時半",
            ko: "2026년 1월 5일 오후 6시 30분"
          ] do
        assert Localize.DateTime.parse(text, locale: locale) == {:ok, ~N[2026-01-05 18:30:00]},
               text
      end
    end
  end
end
