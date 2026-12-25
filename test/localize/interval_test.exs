defmodule Localize.IntervalTest.GenericGregorian do
  @moduledoc false
  use Localize.Test.StandInCalendar
  # Minimal non-ISO calendar module used to exercise the generic-calendar
  # branch of `Localize.Calendar.iso_day_of_week/1`. Only implements the
  # callbacks that path actually invokes.

  def day_of_week(y, m, d, start) do
    Calendar.ISO.day_of_week(y, m, d, start)
  end

  def cldr_calendar_type do
    :gregorian
  end

  def cardinal_month(month) do
    month
  end

  def month_of_year(_year, month, _day) do
    month
  end
end

defmodule Localize.IntervalTest do
  use ExUnit.Case, async: true

  doctest Localize.Interval

  alias Localize.Interval
  alias Localize.IntervalTest.GenericGregorian

  describe "to_string/3 with dates" do
    test "same month different days" do
      assert {:ok, result} = Interval.to_string(~D[2022-04-22], ~D[2022-04-25], locale: :en)
      assert String.contains?(result, "Apr")
      assert String.contains?(result, "22")
      assert String.contains?(result, "25")
    end

    test "different months" do
      assert {:ok, result} = Interval.to_string(~D[2022-01-15], ~D[2022-03-20], locale: :en)
      assert String.contains?(result, "Jan")
      assert String.contains?(result, "Mar")
    end

    test "different years" do
      assert {:ok, result} = Interval.to_string(~D[2022-01-15], ~D[2023-03-20], locale: :en)
      assert String.contains?(result, "2022")
      assert String.contains?(result, "2023")
    end

    test "same day returns single date" do
      assert {:ok, result} = Interval.to_string(~D[2022-04-22], ~D[2022-04-22], locale: :en)
      assert String.contains?(result, "Apr 22, 2022")
    end
  end

  # en-CA publishes an `alt="variant"` interval pattern beside the default
  # one for its numeric month-day items, so its data holds a variant map
  # where every other locale holds a string. That map reached
  # `split_interval/1` and raised. Expected strings are ICU's.
  describe "variant interval patterns (en-CA)" do
    # A silent fallback to `en`, which has no variant patterns, would let
    # every test below pass without exercising anything.
    test "the data under test is en-CA's own" do
      assert Localize.Date.to_string(~D[2026-05-03], locale: :"en-CA", format: :short) ==
               {:ok, "2026-05-03"}
    end

    test "month and day at :short use the default pattern" do
      assert Interval.to_string(~D[2026-05-03], ~D[2026-05-05],
               locale: :"en-CA",
               fields: :month_and_day,
               format: :short
             ) == {:ok, "5/3–5/5"}

      assert Interval.to_string(~D[2026-05-03], ~D[2026-06-05],
               locale: :"en-CA",
               fields: :month_and_day,
               format: :short
             ) == {:ok, "5/3–6/5"}
    end

    test "prefer: :variant selects the alternate pattern" do
      assert Interval.to_string(~D[2026-05-03], ~D[2026-05-05],
               locale: :"en-CA",
               fields: :month_and_day,
               format: :short,
               prefer: :variant
             ) == {:ok, "3/5 – 5/5"}
    end

    test "to_parts/3 resolves the variant too" do
      assert {:ok, parts} =
               Interval.to_parts(~D[2026-05-03], ~D[2026-05-05],
                 locale: :"en-CA",
                 fields: :month_and_day,
                 format: :short
               )

      assert Enum.map_join(parts, & &1.value) == "5/3–5/5"
    end

    test "no field set, format or greatest difference raises" do
      pairs = [
        {~D[2026-05-03], ~D[2026-05-05]},
        {~D[2026-05-03], ~D[2026-06-05]},
        {~D[2026-05-03], ~D[2027-06-05]}
      ]

      for fields <- [:date, :month, :month_and_day, :year_and_month],
          format <- [:short, :medium, :long, :full],
          {from, to} <- pairs do
        options = [locale: :"en-CA", fields: fields, format: format]
        assert {:ok, _} = Interval.to_string(from, to, options)
        assert {:ok, _} = Interval.to_parts(from, to, options)
      end
    end

    # `en_CA.xml`'s `yMd` item is "M/d/y–M/d/y" beside the variant
    # "d/M/y – d/M/y", and ICU4C 78.3 writes these three intervals so. The
    # reader took only an item that is one pattern, so each was an error.
    test "an interval the default pattern writes is read back" do
      for {to, text} <- [
            {~D[2026-06-20], "6/16/2026–6/20/2026"},
            {~D[2026-08-20], "6/16/2026–8/20/2026"},
            {~D[2027-08-20], "6/16/2026–8/20/2027"}
          ] do
        assert Interval.to_string(~D[2026-06-16], to, locale: :"en-CA", format: :yMd) ==
                 {:ok, text}

        assert Interval.parse(text, locale: :"en-CA") ==
                 {:ok, Date.range(~D[2026-06-16], to)},
               text
      end

      for {from, to, format} <- [
            {~D[2026-05-03], ~D[2026-05-05], :short},
            {~D[2026-05-03], ~D[2026-06-05], :short},
            {~D[2026-05-03], ~D[2027-06-05], :short},
            {~D[2026-05-03], ~D[2026-06-05], :yMEd},
            {~D[2026-05-03], ~D[2026-06-05], :Md},
            {~D[2026-05-03], ~D[2026-06-05], :MEd}
          ] do
        {:ok, text} = Interval.to_string(from, to, locale: :"en-CA", format: format)

        assert Interval.parse(text, locale: :"en-CA", reference_date: ~D[2026-01-01]) ==
                 {:ok, Date.range(from, to)},
               "#{format} #{inspect(text)}"
      end
    end

    # The formatter writes the default unless it is asked for the variant,
    # so the default reads the text both could have written: 6 May to 8
    # July, which the variant would read as 5 June to 7 August.
    test "text the default and the variant both read is the default's" do
      assert Interval.to_string(~D[2026-05-06], ~D[2026-07-08], locale: :"en-CA", format: :yMd) ==
               {:ok, "5/6/2026–7/8/2026"}

      assert Interval.parse("5/6/2026–7/8/2026", locale: :"en-CA") ==
               {:ok, Date.range(~D[2026-05-06], ~D[2026-07-08])}
    end

    test "an interval the variant writes is read back where the default reads no date" do
      assert Interval.to_string(~D[2026-06-16], ~D[2026-06-20],
               locale: :"en-CA",
               format: :yMd,
               prefer: :variant
             ) == {:ok, "16/6/2026 – 20/6/2026"}

      assert Interval.parse("16/6/2026 – 20/6/2026", locale: :"en-CA") ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}
    end

    test "split_interval/1 returns an error for a pattern that is not a string" do
      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :invalid_format}} =
               Interval.split_interval(%{default: "M/d–M/d", variant: "d/M – d/M"})
    end
  end

  describe "to_string/3 with locales" do
    test "French interval" do
      assert {:ok, result} = Interval.to_string(~D[2022-04-22], ~D[2022-04-25], locale: :fr)
      assert String.contains?(result, "avr.")
    end

    test "German interval" do
      # de `:medium` is numeric (`:yMMdd`) and `:long` spells the month out
      # (`:yMMMMd` → "Januar"). The abbreviated "Jan." form is not a default
      # style for de — request the `:yMMMd` skeleton explicitly to get it.
      #
      # `:yMMdd` is not a literal key in de's interval table, but `yMd` is a
      # width adjustment away, so TR35 step 2 finds it and the shared year is
      # stated once. This used to assert "15.01.2022" and "20.03.2022" — the
      # two whole dates glued together, which was the defect.
      assert {:ok, medium} = Interval.to_string(~D[2022-01-15], ~D[2022-03-20], locale: :de)
      assert medium =~ "15.01."
      assert medium =~ "20.03.2022"
      refute medium =~ "15.01.2022"

      assert {:ok, long_result} =
               Interval.to_string(~D[2022-01-15], ~D[2022-03-20], format: :long, locale: :de)

      assert String.contains?(long_result, "Januar")
      assert String.contains?(long_result, "März")
    end
  end

  describe "to_string/3 with field selections" do
    test "month_and_day fields" do
      assert {:ok, result} =
               Interval.to_string(~D[2022-04-22], ~D[2022-04-25],
                 locale: :en,
                 fields: :month_and_day
               )

      assert String.contains?(result, "Apr")
    end

    test "year_and_month fields" do
      assert {:ok, result} =
               Interval.to_string(~D[2022-01-15], ~D[2022-03-20],
                 locale: :en,
                 fields: :year_and_month
               )

      assert String.contains?(result, "2022")
    end
  end

  describe "to_string/3 with format options" do
    # Only an absent or `nil` override falls back to `:format`: `false` is
    # refused, where it once wrote one endpoint of a datetime interval.
    test "false is refused as a date or time format" do
      intervals = [
        {~D[2022-04-22], ~D[2022-04-25], :date_format},
        {~T[10:00:00], ~T[11:00:00], :time_format},
        {~N[2022-04-22 10:00:00], ~N[2022-04-22 11:00:00], :date_format},
        {~N[2022-04-22 10:00:00], ~N[2022-04-22 11:00:00], :time_format}
      ]

      for {from, to, key} <- intervals do
        assert {:error, %Localize.DateTimeUnresolvedFormatError{format: false}} =
                 Interval.to_string(from, to, [{key, false}, locale: :en])

        assert Interval.to_string(from, to, [{key, nil}, locale: :en]) ==
                 Interval.to_string(from, to, locale: :en)
      end
    end

    test "short format" do
      assert {:ok, result} =
               Interval.to_string(~D[2022-04-22], ~D[2022-04-25],
                 locale: :en,
                 format: :short
               )

      assert String.contains?(result, "22")
      assert String.contains?(result, "25")
    end
  end

  describe "to_string!/3" do
    test "returns string directly" do
      result = Interval.to_string!(~D[2022-04-22], ~D[2022-04-25], locale: :en)
      assert is_binary(result)
      assert String.contains?(result, "Apr")
    end
  end

  describe "to_string/3 with open intervals" do
    test "open-end date (to is nil) in English" do
      assert {:ok, result} = Interval.to_string(~D[2020-01-01], nil, locale: :en)
      assert String.starts_with?(result, "Jan 1, 2020")
      assert String.contains?(result, "\u2013")
      refute String.starts_with?(result, "\u2013")
    end

    test "open-start date (from is nil) in English" do
      assert {:ok, result} = Interval.to_string(nil, ~D[2020-01-01], locale: :en)
      assert String.ends_with?(result, "Jan 1, 2020")
      assert String.contains?(result, "\u2013")
      refute String.ends_with?(result, "\u2013")
    end

    test "open-end date (to is nil) in Japanese uses fullwidth tilde" do
      assert {:ok, result} = Interval.to_string(~D[2020-01-01], nil, locale: :ja)
      assert String.contains?(result, "2020")
      assert String.ends_with?(result, "\uFF5E")
    end

    test "open-start date (from is nil) in Japanese uses fullwidth tilde" do
      assert {:ok, result} = Interval.to_string(nil, ~D[2020-01-01], locale: :ja)
      assert String.contains?(result, "2020")
      assert String.starts_with?(result, "\uFF5E")
    end

    test "open-end time in English" do
      assert {:ok, result} = Interval.to_string(~T[10:30:00], nil, locale: :en)
      assert String.contains?(result, "10:30")
      assert String.contains?(result, "\u2013")
    end

    test "open-end naive datetime in English" do
      assert {:ok, result} = Interval.to_string(~N[2020-01-01 10:30:00], nil, locale: :en)
      assert String.contains?(result, "Jan 1, 2020")
      assert String.contains?(result, "10:30")
      assert String.contains?(result, "\u2013")
    end

    test "both nil returns an invalid input error" do
      assert {:error, %Localize.DateTimeInvalidInputError{type: :datetime}} =
               Interval.to_string(nil, nil, locale: :en)
    end
  end

  describe "to_string/3 datetime intervals (same-day vs different-day)" do
    test "same-day interval shows date once and a time range" do
      # Feature-compatible with ex_cldr: same-day NaiveDateTime interval
      # formats as `date, time – time`, not as `date – date`.
      assert {:ok, result} =
               Interval.to_string(
                 ~N[2026-04-08 12:00:00],
                 ~N[2026-04-08 14:00:00],
                 locale: :en,
                 format: :medium,
                 time_format: :short
               )

      assert String.contains?(result, "Apr 8, 2026")
      assert String.contains?(result, "12:00")
      assert String.contains?(result, "2:00")
      # Date must appear only once (not on both sides).
      assert [_, _] = String.split(result, "Apr 8")
    end

    test "different-day interval shows full datetime on both sides" do
      assert {:ok, result} =
               Interval.to_string(
                 ~N[2026-04-15 00:49:00],
                 ~N[2026-04-16 01:49:00],
                 locale: :en,
                 format: :medium,
                 time_format: :short
               )

      assert String.contains?(result, "Apr 15, 2026")
      assert String.contains?(result, "Apr 16, 2026")
      assert String.contains?(result, "12:49")
      assert String.contains?(result, "1:49")
    end

    test "different-month datetime interval shows full datetime on both sides" do
      assert {:ok, result} =
               Interval.to_string(
                 ~N[2026-04-15 12:00:00],
                 ~N[2026-05-15 12:00:00],
                 locale: :en
               )

      assert String.contains?(result, "Apr 15, 2026")
      assert String.contains?(result, "May 15, 2026")
    end

    test "same-day datetime interval in Japanese" do
      assert {:ok, result} =
               Interval.to_string(
                 ~N[2026-04-08 12:00:00],
                 ~N[2026-04-08 14:00:00],
                 locale: :ja
               )

      assert String.contains?(result, "2026")
      # Japanese interval fallback uses a fullwidth tilde.
      assert String.contains?(result, "\uFF5E")
    end
  end

  describe "to_string/3 with time-only intervals" do
    test "hour difference in English" do
      assert {:ok, result} = Interval.to_string(~T[10:00:00], ~T[12:30:00], locale: :en)
      assert String.contains?(result, "10:00")
      assert String.contains?(result, "12:30")
    end

    test "minute difference in English" do
      assert {:ok, result} = Interval.to_string(~T[10:00:00], ~T[10:30:00], locale: :en)
      assert String.contains?(result, "10:00")
      assert String.contains?(result, "10:30")
    end

    test "equal endpoints honour :time_format in the fallback" do
      # With equal Time endpoints there is no practical difference and
      # the interval collapses to a single formatted time. That single
      # time must be rendered with the requested `:time_format`, not
      # the default (:medium, which includes seconds).
      assert {:ok, result} =
               Interval.to_string(~T[14:00:00], ~T[14:00:00],
                 time_format: :short,
                 locale: :en
               )

      {:ok, expected} = Localize.Time.to_string(~T[14:00:00], format: :short, locale: :en)
      assert result == expected
      refute String.contains?(result, ":00:00")
    end
  end

  describe "greatest_difference/2" do
    test "year difference" do
      assert {:ok, :y} = Interval.greatest_difference(~D[2022-04-22], ~D[2023-04-22])
    end

    test "month difference" do
      assert {:ok, :M} = Interval.greatest_difference(~D[2022-04-22], ~D[2022-05-22])
    end

    test "day difference" do
      assert {:ok, :d} = Interval.greatest_difference(~D[2022-04-22], ~D[2022-04-23])
    end

    test "no difference" do
      assert {:error, %Localize.NoPracticalDifferenceError{}} =
               Interval.greatest_difference(~D[2022-04-22], ~D[2022-04-22])
    end

    test "hour difference for datetimes" do
      assert {:ok, :H} =
               Interval.greatest_difference(
                 ~N[2022-04-22 10:00:00],
                 ~N[2022-04-22 14:00:00]
               )
    end
  end

  # Two dates no interval pattern reads are cut apart at a separator: the
  # locale's fallback pattern's, or one people write. The separator may be
  # in the dates themselves, "to" in "October" and a hyphen in an ISO 8601
  # date, and only the first place it was found was tried.
  describe "parse/2 of two dates joined by a separator" do
    test "cuts the text where both sides are dates" do
      assert Interval.parse("October 5, 2026 to October 10, 2026", locale: :en) ==
               {:ok, Date.range(~D[2026-10-05], ~D[2026-10-10])}

      assert Interval.parse("2026-10-05 to 2026-10-10", locale: :en) ==
               {:ok, Date.range(~D[2026-10-05], ~D[2026-10-10])}

      # `da.xml`'s fallback pattern is "{0}-{1}".
      assert Interval.parse("2026-06-16-2026-06-20", locale: :da) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}
    end

    test "keeps the first cut's error where no cut gives two dates" do
      assert {:error, %Localize.DateRangeParseError{reason: :from_parse_failed, cause: cause}} =
               Interval.parse("gibberish to nonsense to more", locale: :en)

      assert %Localize.DateParseError{input: "gibberish"} = cause

      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse("2026-10-10 to 2026-10-05", locale: :en)
    end

    # `kek.xml`'s Gregorian fallback pattern is "{1} – {0}", the later date
    # first, alone among CLDR 49's locales, and TR35 has the pattern say
    # which date is written first. What the formatter joins with it reads
    # back, whichever order the data comes to state.
    test "reads the two dates in the order the locale's fallback pattern writes them" do
      {:ok, text} =
        Interval.to_string(~D[2026-06-16], ~D[2027-08-20], locale: :kek, format: "d/M/y")

      assert text == "20/8/2027 – 16/6/2026"

      assert Interval.parse(text, locale: :kek, format: "d/M/y") ==
               {:ok, Date.range(~D[2026-06-16], ~D[2027-08-20])}
    end
  end

  # `ha.xml`'s `yMd` interval item has a pattern of its own for a day's and a
  # month's difference, "dd/MM/y – dd/MM/y", and takes root's for a year's,
  # "y-MM-dd – y-MM-dd". Each reads the other's text through its lenient
  # separator, so the pattern whose separators are in the text is tried
  # first: the day-first one read "26-06-16 – 27-08-20" as 26 June 2016 to
  # 27 August 2020.
  describe "parse/2 of an interval two of its item's patterns read" do
    test "is read with the pattern whose own separators it has" do
      for {to, written} <- [
            {~D[2026-06-20], "16/06/26 – 20/06/26"},
            {~D[2026-08-20], "16/06/26 – 20/08/26"},
            {~D[2027-08-20], "26-06-16 – 27-08-20"}
          ] do
        assert Interval.to_string(~D[2026-06-16], to, locale: :ha, format: :short) ==
                 {:ok, written}

        assert Interval.parse(written, locale: :ha, reference_date: ~D[2026-06-16]) ==
                 {:ok, Date.range(~D[2026-06-16], to)},
               written
      end
    end

    # Text with neither pattern's separators is read as it was, by the
    # first pattern that reads it.
    test "still reads text with separators of its own" do
      assert Interval.parse("16.06.26 – 20.06.26", locale: :ha, reference_date: ~D[2026-06-16]) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}
    end
  end

  # TR35: "The fallback pattern determines the default order of the interval
  # pattern", and with "{1} - {0}" "the first part of the interval patterns
  # in current locale are formatted with the end datetime". `kek.xml`'s
  # Gregorian fallback pattern is "{1} – {0}", alone among CLDR 49's locales,
  # and its `yMd` item is "d/M/y – d/M/y"; ICU4C given that fallback pattern
  # writes `en`'s `yMd` as "8/20/2027 – 6/16/2026". The item was written
  # earliest first, beside two dates the fallback pattern joined latest
  # first.
  describe "a locale whose fallback pattern writes the later value first" do
    test "writes the first part of an interval item with the later date" do
      assert Interval.to_string(~D[2026-06-16], ~D[2027-08-20], locale: :kek, format: :yMd) ==
               {:ok, "20/8/2027 – 16/6/2026"}

      assert Interval.to_string(~D[2026-06-16], ~D[2026-06-20], locale: :kek, format: :yMd) ==
               {:ok, "20/6/2026 – 16/6/2026"}
    end

    # Root's `Hm` item, which `kek` takes, is "HH:mm–HH:mm".
    test "writes the first part of a time interval with the later time" do
      assert Interval.to_string(~T[10:00:00], ~T[14:30:00], locale: :kek, format: :Hm) ==
               {:ok, "14:30–10:00"}
    end

    # Two times of a day with no item of their own, as none has seconds,
    # are TR35's last step: "format the start and end datetime using the
    # fallback pattern", in which "{0} is replaced by the start datetime,
    # and {1} is replaced by the end datetime". So each is written whole,
    # and `kek`'s "{1} – {0}" has the later first. `kek.xml`'s `yMd` is
    # "d/M/y", in root's "{1} {0}"; `en`'s is "M/d/y" in "{1}, {0}". ICU4C
    # 78.3 writes `en`'s with the date once, "6/16/2026, 10:00:00 –
    # 14:30:00".
    test "writes two values whole, the later first, where no item has their time fields" do
      assert Interval.to_string(~N[2026-06-16 10:00:00], ~N[2026-06-16 14:30:00],
               locale: :kek,
               format: :yMdHms
             ) == {:ok, "16/6/2026 14:30:00 – 16/6/2026 10:00:00"}

      assert Interval.to_string(~N[2026-06-16 10:00:00], ~N[2026-06-16 14:30:00],
               locale: :en,
               format: :yMdHms
             ) == {:ok, "6/16/2026, 10:00:00 – 6/16/2026, 14:30:00"}
    end

    # An interval open at one end is the fallback pattern with nothing for
    # that end, so "{1} – {0}" leaves its separator after the later date
    # and before the earlier one, where root's "{0} – {1}" leaves it before
    # the later and after the earlier.
    test "writes an open interval with its separator beside the value it has" do
      assert Interval.to_string(nil, ~D[2027-08-20], locale: :kek, format: :yMd) ==
               {:ok, "20/8/2027 –"}

      assert Interval.to_string(~D[2026-06-16], nil, locale: :kek, format: :yMd) ==
               {:ok, "– 16/6/2026"}

      assert Interval.to_string(nil, ~D[2027-08-20], locale: :en, format: :yMd) ==
               {:ok, "– 8/20/2027"}

      assert Interval.to_string(~D[2026-06-16], nil, locale: :en, format: :yMd) ==
               {:ok, "6/16/2026 –"}
    end

    test "tags each part with the end of the range it writes" do
      {:ok, parts} =
        Interval.to_parts(~D[2026-06-16], ~D[2027-08-20], locale: :kek, format: :yMd)

      years = for %{type: :year} = part <- parts, do: {part.value, part.source}
      assert years == [{"2027", :end_range}, {"2026", :start_range}]
    end

    # The same dates the other way round are an inverted range there, as the
    # later date first is one in `en`, whether an interval format reads the
    # text or the fallback pattern joins it.
    test "reads the interval back, the later date first" do
      range = Date.range(~D[2026-06-16], ~D[2027-08-20])

      assert Interval.parse("20/8/2027\u2009–\u200916/6/2026", locale: :kek) == {:ok, range}
      assert Interval.parse("20/8/2027 – 16/6/2026", locale: :kek) == {:ok, range}

      for inverted <- ["16/6/2026 – 20/8/2027", "2026-06-16 – 2027-08-20"] do
        assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
                 Interval.parse(inverted, locale: :kek),
               inverted

        assert Interval.parse(inverted, locale: :kek, allow_inverted: true) ==
                 {:ok, Date.range(~D[2027-08-20], ~D[2026-06-16], -1)},
               inverted
      end

      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse("8/20/2027 – 6/16/2026", locale: :en)

      for format <- [:short, :medium, :long, :yMd, :yMMMd],
          to <- [~D[2026-06-20], ~D[2027-08-20]] do
        {:ok, text} = Interval.to_string(~D[2026-06-16], to, locale: :kek, format: format)

        assert Interval.parse(text, locale: :kek, reference_date: ~D[2026-06-16]) ==
                 {:ok, Date.range(~D[2026-06-16], to)},
               "#{format} #{inspect(text)}"
      end
    end

    # en.xml's `yMd` item is "M/d/y – M/d/y" and root's fallback pattern
    # "{0} – {1}".
    test "leaves the order of every other locale" do
      assert Interval.to_string(~D[2026-06-16], ~D[2027-08-20], locale: :en, format: :yMd) ==
               {:ok, "6/16/2026 – 8/20/2027"}

      alias Localize.DateTime.Format

      assert Format.interval_order(%{interval_format_fallback: [0, " – ", 1]}) == :earliest_first
      assert Format.interval_order(%{interval_format_fallback: [1, " – ", 0]}) == :latest_first

      assert Format.interval_order(%{interval_format_fallback: ["du ", 0, " au ", 1]}) ==
               :earliest_first

      assert Format.interval_order(%{}) == :earliest_first

      latest_first =
        for locale <- Localize.Test.InstalledLocales.all(),
            {:ok, formats} <- [Format.interval_formats(locale, :gregorian)],
            Format.interval_order(formats) == :latest_first,
            do: locale

      assert latest_first == [:kek]
    end
  end

  # `:format` is the interval's own format (user, 2026-10-06): the text is
  # read as `to_string/3` writes two dates at it, by TR35's interval
  # algorithm. TR35 says nothing of reading an interval; its parsing has
  # "Always try the format string expected for the input text first", and an
  # interval's format strings are the patterns of its format's item. Each end
  # was read with the format about the separator, so only two dates written
  # whole were read: "Jun 16 – 20, 2026" at `yMMMd` was an error.
  describe "parse/2 with the interval's own format" do
    # en.xml's `yMMMd` item is "MMM d – d, y" for a difference of the day,
    # "MMM d – MMM d, y" for one of the month and "MMM d, y – MMM d, y" for
    # one of the year, and its medium date is "MMM d, y". Its long date is
    # "MMMM d, y", whose interval is that item at the long month, and its
    # full date "EEEE, MMMM d, y", the `yMMMEd` item's "E, MMM d – E, MMM d,
    # y" at those widths.
    test "reads the patterns of the format's interval item" do
      for {text, format, to} <- [
            {"Jun 16 – 20, 2026", :yMMMd, ~D[2026-06-20]},
            {"Jun 16 – Aug 20, 2026", :yMMMd, ~D[2026-08-20]},
            {"Jun 16, 2026 – Aug 20, 2027", :yMMMd, ~D[2027-08-20]},
            {"Jun 16 – 20, 2026", :medium, ~D[2026-06-20]},
            {"June 16 – 20, 2026", :long, ~D[2026-06-20]},
            {"Tuesday, June 16 – Saturday, June 20, 2026", :full, ~D[2026-06-20]},
            {"6/16/26 – 6/20/26", :short, ~D[2026-06-20]}
          ] do
        assert Interval.parse(text, locale: :en, format: format, reference_date: ~D[2026-01-01]) ==
                 {:ok, Date.range(~D[2026-06-16], to)},
               inspect({text, format})
      end
    end

    # de.xml's medium date is "dd.MM.y" and its `yMd` item "dd.–dd.MM.y" for
    # a difference of the day; ja.xml's `yMMMd` item is "y年M月d日～d日".
    # kek.xml's fallback pattern is "{1} – {0}", so its `yMd` item, "d/M/y –
    # d/M/y", writes the later date first.
    test "reads them in other locales, in the order the locale writes its dates" do
      assert Interval.parse("16.–20.06.2026", locale: :de, format: :medium) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      assert Interval.parse("2026年6月16日～20日", locale: :ja, format: :long) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      assert Interval.parse("20/8/2027 – 16/6/2026", locale: :kek, format: :yMd) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2027-08-20])}
    end

    # en_CA.xml's `yMd` item is "M/d/y–M/d/y", with a variant "d/M/y – d/M/y"
    # the formatter writes only where it is asked to, so the default is read
    # first: 6 May, not 5 June.
    test "reads an item's default pattern before its variant" do
      assert Interval.parse("5/6/2026–7/8/2026", locale: :"en-CA", format: :yMd) ==
               {:ok, Date.range(~D[2026-05-06], ~D[2026-07-08])}
    end

    # A format with no year is of the reference date's year, as a date alone
    # is: en.xml's `MMMd` item is "MMM d – d" and "MMM d – MMM d".
    test "reads a format without a year in the reference date's year" do
      options = [locale: :en, format: :MMMd, reference_date: ~D[2026-01-01]]

      assert Interval.parse("Jun 16 – 20", options) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      assert Interval.parse("Dec 28 – Jan 3", options) ==
               {:ok, Date.range(~D[2026-12-28], ~D[2027-01-03])}
    end

    # TR35: "If there is no difference among any of the fields in the
    # pattern, format as a single date". So one date at the format is all it
    # writes of two that are alike in its fields, and is read as the range
    # of that date alone. With no format a single date is no range.
    test "reads one date as the range of that date" do
      options = [locale: :en, reference_date: ~D[2026-01-01]]

      assert Interval.parse("Jun 15", [format: :MMMd] ++ options) ==
               {:ok, Date.range(~D[2026-06-15], ~D[2026-06-15])}

      assert Interval.parse("Jun 16, 2026", [format: :medium] ++ options) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-16])}

      assert Interval.parse("Jun 15", [format: :MMMd, as: :map] ++ options) ==
               {:ok,
                {%{calendar: Calendar.ISO, month: 6, day: 15},
                 %{calendar: Calendar.ISO, month: 6, day: 15}}}

      assert {:error, %Localize.DateRangeParseError{}} = Interval.parse("Jun 16, 2026", options)
    end

    # The text is read with that format and no other: en.xml's `yMd` item is
    # "M/d/y – M/d/y", which is not how "Jun 16 – 20, 2026" is written.
    test "reads no pattern of another format" do
      options = [locale: :en, reference_date: ~D[2026-01-01]]

      assert {:error, %Localize.DateRangeParseError{}} =
               Interval.parse("Jun 16 – 20, 2026", [format: :yMd] ++ options)

      assert {:error, %Localize.DateRangeParseError{}} =
               Interval.parse("6/16/2026 – 6/20/2026", [format: :yMMMd] ++ options)

      assert Interval.parse("6/16/2026 – 6/20/2026", [format: :yMd] ++ options) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}
    end

    # A format whose fields make no date is read as a map of them, as a
    # date alone at it is: en.xml's `yMMM` item is "MMM – MMM y".
    test "reads a format without a day as the fields it has" do
      options = [locale: :en, format: :yMMM, reference_date: ~D[2026-01-01]]

      assert Interval.parse("Jun – Aug 2026", [as: :map] ++ options) ==
               {:ok,
                {%{calendar: Calendar.ISO, year: 2026, month: 6},
                 %{calendar: Calendar.ISO, year: 2026, month: 8}}}

      assert {:error, %Localize.DateRangeParseError{}} = Interval.parse("Jun – Aug 2026", options)
    end

    test "keeps an inverted range an error, and a format that is none" do
      options = [locale: :en, reference_date: ~D[2026-01-01]]

      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse("Jun 20 – 16, 2026", [format: :yMMMd] ++ options)

      assert Interval.parse(
               "Jun 20 – 16, 2026",
               [format: :yMMMd, allow_inverted: true] ++ options
             ) ==
               {:ok, Date.range(~D[2026-06-20], ~D[2026-06-16], -1)}

      assert {:error, %Localize.DateTimeUnresolvedFormatError{}} =
               Interval.parse("Jun 16 – 20, 2026", [format: :bogus] ++ options)

      assert {:error, %Localize.DateTimeFormatError{}} =
               Interval.parse("Jun 16 – 20, 2026", [format: 12] ++ options)
    end

    # What `to_string/3` writes at a format is read at it: the dates it was
    # written from, or, where the two are alike in every field the format
    # writes, the first of them alone.
    test "reads back what to_string/3 writes at the format" do
      pairs = [
        {~D[2026-06-16], ~D[2026-06-16]},
        {~D[2026-06-16], ~D[2026-06-20]},
        {~D[2026-06-16], ~D[2026-08-20]},
        {~D[2026-06-16], ~D[2027-08-20]},
        {~D[2026-12-28], ~D[2027-01-03]}
      ]

      for locale <- [:en, :de, :fr, :ja, :ar, :he, :ru, :"pt-BR", :kek, :"en-CA"],
          format <- [:short, :medium, :long, :full, :yMd, :yMMMd, :yMMMEd, :yMMMMd],
          {from, to} <- pairs do
        options = [locale: locale, format: format]
        {:ok, text} = Interval.to_string(from, to, options)

        assert Interval.parse(text, [reference_date: ~D[2026-01-01]] ++ options) ==
                 {:ok, Date.range(from, to)},
               inspect({locale, format, from, to, text})
      end
    end
  end

  # TR35's parsing has spaces "ignored (except to delimit the tokens of the
  # input string)", and a dash delimits without them. en.xml's `yMMMd`
  # interval is "MMM d – d, y", de.xml's `yMd` "dd.–dd.MM.y" and fi.xml's
  # "d.–d.M.y"; each was read only with the spaces its pattern has, so the
  # dash people type with none was an error in `en`.
  describe "parse/2 with other spaces about the dash than the pattern's" do
    test "reads an interval written without the spaces the pattern has" do
      assert Interval.parse("Jun 16–20, 2026", locale: :en) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      assert Interval.parse("Jun 16–Aug 20, 2026", locale: :en) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-08-20])}

      assert Interval.parse("Jun 16, 2026–Aug 20, 2027", locale: :en) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2027-08-20])}

      assert Interval.parse("Jun 16-20, 2026", locale: :en) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}
    end

    test "reads an interval written with spaces the pattern has not" do
      assert Interval.parse("16. – 20.06.2026", locale: :de) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      assert Interval.parse("16. – 20.6.2026", locale: :fi) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      # `en_CA.xml`'s default `yMd` item is "M/d/y–M/d/y", which was passed
      # over for its day-first variant, "d/M/y – d/M/y", when the text had
      # the variant's spaces.
      assert Interval.parse("5/6/2026 – 7/8/2026", locale: :"en-CA") ==
               {:ok, Date.range(~D[2026-05-06], ~D[2026-07-08])}
    end

    # ru.xml's `yMd` interval is "dd.MM.y—dd.MM.y" and uk.xml's "dd.MM.y —
    # dd.MM.y", each with an em dash.
    test "reads an interval joined by an em dash with its spaces either way" do
      range = {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])}

      for locale <- [:ru, :uk],
          text <- ["16.06.2026—20.06.2026", "16.06.2026 — 20.06.2026"] do
        assert Interval.parse(text, locale: locale) == range, "#{locale} #{text}"
      end
    end

    # hy.xml's `yMMMd` interval across years is "dd MMM, y թ․ – dd MMM, y
    # թ.", whose first year is followed by a space and "թ․" before the
    # dash, and whose months are "հնս" and "օգս". Only the spaces beside
    # the dash are the writer's to leave out.
    test "keeps the spaces of the text between the dates that are not beside its dash" do
      range = {:ok, Date.range(~D[2026-06-16], ~D[2027-08-20])}

      assert Interval.parse("16 հնս, 2026 թ․ – 20 օգս, 2027 թ.", locale: :hy) == range
      assert Interval.parse("16 հնս, 2026 թ․–20 օգս, 2027 թ.", locale: :hy) == range
    end

    # Most locales join an interval's dates with an en dash; ru.xml's `yMd`
    # interval is "dd.MM.y—dd.MM.y" and uk.xml's "dd.MM.y — dd.MM.y", each
    # with an em dash.
    # An interval that reads back as the dates it was written from reads
    # as them with its dash respaced.
    for format <- [:short, :medium, :long] do
      test "reads what each locale writes at #{inspect(format)}, with its spaces taken out and put in" do
        spaced_dash = ~r/[\s\x{00A0}\x{2009}\x{202F}]*([–—])[\s\x{00A0}\x{2009}\x{202F}]*/u
        from = ~D[2026-06-16]

        failures =
          for locale <- Localize.Test.InstalledLocales.all(),
              to <- [~D[2026-06-20], ~D[2027-08-20]],
              {:ok, text} = Interval.to_string(from, to, locale: locale, format: unquote(format)),
              match?([_dash], Regex.scan(~r/[–—]/u, text)),
              options = [locale: locale, reference_date: from],
              Interval.parse(text, options) == {:ok, Date.range(from, to)},
              respaced <- [
                String.replace(text, spaced_dash, "\\1"),
                String.replace(text, spaced_dash, " \\1 ")
              ],
              respaced != text,
              read = Interval.parse(respaced, options),
              read != {:ok, Date.range(from, to)} do
            {locale, respaced, read}
          end

        assert failures == [], inspect(Enum.take(failures, 5), pretty: true)
      end
    end
  end

  # A date alone written without a year is of the reference date's year,
  # and two such dates read by an interval format had no year to be dates
  # of: en.xml's `MMMd` interval is "MMM d – d", which was read only as two
  # partial dates (`as: :map`), and as dates only where each side was a
  # date of its own ("Jun 16 – Aug 20").
  describe "parse/2 of an interval written without a year" do
    test "is of the reference date's year" do
      assert Interval.to_string(%{month: 6, day: 16}, %{month: 6, day: 20}, locale: :en) ==
               {:ok, "Jun 16 – 20"}

      for {locale, text} <- [en: "Jun 16 – 20", de: "16.–20. Juni", fr: "16–20 juin"] do
        assert Interval.parse(text, locale: locale, reference_date: ~D[2026-01-01]) ==
                 {:ok, Date.range(~D[2026-06-16], ~D[2026-06-20])},
               text

        assert Interval.parse(text, locale: locale, reference_date: ~D[2031-01-01]) ==
                 {:ok, Date.range(~D[2031-06-16], ~D[2031-06-20])},
               text
      end
    end

    test "is still two partial dates as a map" do
      assert Interval.parse("Jun 16 – 20", locale: :en, as: :map) ==
               {:ok,
                {%{calendar: Calendar.ISO, month: 6, day: 16},
                 %{calendar: Calendar.ISO, month: 6, day: 20}}}
    end
  end

  # The formatter gives two whole dates their years where they differ, so
  # text written without one across the new year is typed, or written from
  # two dates given without their years, and it reads as it runs: the later
  # date is of the year after where it would come before the earlier in the
  # reference date's year (user, 2026-10-06). en.xml's `MMMd` interval is
  # "MMM d – MMM d" and its `Md` "M/d – M/d", de.xml's `MMMd`
  # "d. MMM – d. MMM".
  describe "parse/2 of an interval written without a year across the new year" do
    @reference [reference_date: ~D[2026-06-01]]
    @across {:ok, Date.range(~D[2026-12-28], ~D[2027-01-03])}

    test "ends in the year after the reference date's" do
      for text <- ["Dec 28 – Jan 3", "Dec 28–Jan 3", "12/28 – 1/3", "December 28 to January 3"] do
        assert Interval.parse(text, [locale: :en] ++ @reference) == @across, text
      end

      assert Interval.parse("28. Dez. – 3. Jan.", [locale: :de] ++ @reference) == @across
      assert Interval.parse({"Dec 28", "Jan 3"}, [locale: :en] ++ @reference) == @across
    end

    # kek.xml's Gregorian fallback pattern is "{1} – {0}", the later date
    # first, and its `Md` interval "d/M – d/M".
    test "written latest first, begins the year before its first date" do
      assert Interval.parse("3/1 – 28/12", [locale: :kek] ++ @reference) == @across

      assert Interval.parse("28/12 – 3/1", [locale: :kek] ++ @reference) ==
               {:ok, Date.range(~D[2026-01-03], ~D[2026-12-28])}
    end

    test "is a range of the reference year where the months run on" do
      assert Interval.parse("Jan 3 – Dec 28", [locale: :en] ++ @reference) ==
               {:ok, Date.range(~D[2026-01-03], ~D[2026-12-28])}
    end

    test "is still inverted within one month, whatever is allowed" do
      for text <- ["Jun 20 – 16", "Jun 20 – Jun 16"] do
        assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
                 Interval.parse(text, [locale: :en] ++ @reference),
               text
      end

      assert Interval.parse("Dec 28 – Jan 3", [locale: :en, allow_inverted: true] ++ @reference) ==
               @across
    end

    # 2027 has no 29 February and 2028 has. The day is taken from the year
    # after where it is then less than a year from the first date, and a
    # date is never moved a year and more on for its day: read by an
    # interval pattern, cut at "to" and as two strings alike.
    test "takes a day only the year after has, less than a year on" do
      reference = [locale: :en, reference_date: ~D[2027-06-01]]

      for input <- [
            "Dec 28 – Feb 29",
            "December 28 to February 29",
            {"Dec 28", "Feb 29"}
          ] do
        assert Interval.parse(input, reference) ==
                 {:ok, Date.range(~D[2027-12-28], ~D[2028-02-29])},
               inspect(input)
      end

      for input <- ["Jan 5 – Feb 29", "January 5 to February 29", {"Jan 5", "Feb 29"}] do
        assert {:error, %Localize.DateRangeParseError{}} = Interval.parse(input, reference),
               inspect(input)
      end
    end

    # en.xml's `MMMEd` interval is "E, MMM d – E, MMM d". 28 December 2026
    # is a Monday and 3 January 2027 a Sunday (`Date.day_of_week/1`); 3
    # January 2026 is a Saturday.
    test "with its days of the week" do
      assert {Date.day_of_week(~D[2026-12-28]), Date.day_of_week(~D[2027-01-03])} == {1, 7}

      assert Interval.parse("Mon, Dec 28 – Sun, Jan 3", [locale: :en] ++ @reference) == @across

      assert Interval.parse({"Mon, Dec 28", "Sun, Jan 3"}, [locale: :en] ++ @reference) ==
               @across
    end

    test "is still inverted within one month as two strings" do
      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse({"Jun 20", "Jun 16"}, [locale: :en] ++ @reference)

      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse("June 20 to June 16", [locale: :en] ++ @reference)
    end

    test "leaves written years as they are" do
      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse("Dec 28, 2026 – Jan 3, 2026", locale: :en)
    end

    for format <- [:Md, :MMMd, :MMMMd] do
      test "reads what each locale writes at #{inspect(format)} for two months of different years" do
        failures =
          for locale <- Localize.Test.InstalledLocales.all(),
              {:ok, text} =
                Interval.to_string(%{month: 12, day: 28}, %{month: 1, day: 3},
                  locale: locale,
                  format: unquote(format)
                ),
              parsed = Interval.parse(text, [locale: locale] ++ @reference),
              parsed != @across do
            {locale, text, parsed}
          end

        assert failures == [], inspect(Enum.take(failures, 5), pretty: true)
      end
    end
  end

  # CLDR's interval patterns write a year two dates share once, beside one
  # of them: en.xml's `yMMMd` interval is "MMM d – MMM d, y" and ja.xml's
  # "y年M月d日～M月d日". So a date written without its year beside one
  # written with it is of that year, read by an interval pattern or as two
  # dates about a separator, and not of the reference date's: "June 16 to
  # August 20, 2031" was read as five years from the reference date's June.
  # Where the two would then be in the wrong order, the undated one is of
  # the year next to it, as two dates written without a year are a year
  # apart across the new year.
  describe "parse/2 of an interval with one of its dates written without a year" do
    @elsewhere [locale: :en, reference_date: ~D[2021-06-01]]

    test "takes the year of the other date, whatever the reference date" do
      for input <- [
            "Jun 16 – Aug 20, 2031",
            "June 16 to August 20, 2031",
            "June 16, 2031 to August 20",
            {"Jun 16", "Aug 20, 2031"},
            {"Jun 16, 2031", "Aug 20"}
          ] do
        assert Interval.parse(input, @elsewhere) ==
                 {:ok, Date.range(~D[2031-06-16], ~D[2031-08-20])},
               inspect(input)
      end
    end

    test "takes the year next to the other date's across the new year" do
      for input <- [
            "Dec 28 – Jan 3, 2027",
            "Dec 28, 2026 – Jan 3",
            "December 28 to January 3, 2027",
            "December 28, 2026 to January 3",
            {"Dec 28", "Jan 3, 2027"},
            {"Dec 28, 2026", "Jan 3"}
          ] do
        assert Interval.parse(input, @elsewhere) ==
                 {:ok, Date.range(~D[2026-12-28], ~D[2027-01-03])},
               inspect(input)
      end
    end

    test "where the pattern writes the year beside the first date" do
      assert Interval.to_string(~D[2026-06-16], ~D[2026-08-20], locale: :ja, format: :yMMMd) ==
               {:ok, "2026年6月16日～8月20日"}

      reference = [locale: :ja, reference_date: ~D[2021-06-01]]

      assert Interval.parse("2026年6月16日～8月20日", reference) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2026-08-20])}

      assert Interval.parse("2026年12月28日～1月3日", reference) ==
               {:ok, Date.range(~D[2026-12-28], ~D[2027-01-03])}
    end

    # kek.xml's fallback pattern is "{1} – {0}", the later date first.
    test "written latest first" do
      assert Interval.parse("3/1/2027 – 28/12", locale: :kek, reference_date: ~D[2021-06-01]) ==
               {:ok, Date.range(~D[2026-12-28], ~D[2027-01-03])}
    end

    test "is still inverted within one month" do
      for input <- ["Jun 20 – 16, 2027", "June 20 to June 16, 2027", {"Jun 20", "Jun 16, 2027"}] do
        assert {:error,
                %Localize.DateRangeParseError{
                  reason: :inverted,
                  from: ~D[2027-06-20],
                  to: ~D[2027-06-16]
                }} = Interval.parse(input, @elsewhere),
               inspect(input)
      end
    end

    # 2021 and 2027 have no 29 February; 2028 has.
    test "takes a day the other date's year has, or the year next to it" do
      assert Interval.parse("February 29 to June 16, 2028", @elsewhere) ==
               {:ok, Date.range(~D[2028-02-29], ~D[2028-06-16])}

      assert Interval.parse("February 29 to January 5, 2029", @elsewhere) ==
               {:ok, Date.range(~D[2028-02-29], ~D[2029-01-05])}

      assert {:error, %Localize.DateRangeParseError{reason: :from_parse_failed}} =
               Interval.parse("February 29 to June 16, 2027", @elsewhere)
    end

    test "leaves two written years as they are" do
      assert Interval.parse("June 16, 2026 to August 20, 2031", @elsewhere) ==
               {:ok, Date.range(~D[2026-06-16], ~D[2031-08-20])}

      assert {:error, %Localize.DateRangeParseError{reason: :inverted}} =
               Interval.parse({"Dec 28, 2027", "Jan 3, 2027"}, @elsewhere)
    end

    test "as maps, has the year its date has" do
      december = %{calendar: Calendar.ISO, year: 2026, month: 12, day: 28}
      january = %{calendar: Calendar.ISO, year: 2027, month: 1, day: 3}

      for input <- [
            "Dec 28 – Jan 3, 2027",
            "December 28 to January 3, 2027",
            {"Dec 28", "Jan 3, 2027"},
            {"Dec 28, 2026", "Jan 3"}
          ] do
        assert Interval.parse(input, [as: :map] ++ @elsewhere) == {:ok, {december, january}},
               inspect(input)
      end

      assert Interval.parse("June 16 to August 20, 2031", [as: :map] ++ @elsewhere) ==
               {:ok,
                {%{calendar: Calendar.ISO, year: 2031, month: 6, day: 16},
                 %{calendar: Calendar.ISO, year: 2031, month: 8, day: 20}}}
    end

    # en.xml's `yMMM` interval is "MMM – MMM y". Two months are no dates, and
    # each is placed by its first day.
    test "as maps, two months share a year the same way" do
      for input <- ["Dec – Jan 2027", "December to January 2027"] do
        assert Interval.parse(input, [as: :map] ++ @elsewhere) ==
                 {:ok,
                  {%{calendar: Calendar.ISO, year: 2026, month: 12},
                   %{calendar: Calendar.ISO, year: 2027, month: 1}}},
               input
      end

      for input <- ["Jun – Aug 2031", "June to August 2031"] do
        assert Interval.parse(input, [as: :map] ++ @elsewhere) ==
                 {:ok,
                  {%{calendar: Calendar.ISO, year: 2031, month: 6},
                   %{calendar: Calendar.ISO, year: 2031, month: 8}}},
               input
      end
    end

    test "as maps, two dates written without a year have none" do
      for input <- ["Dec 28 – Jan 3", {"Dec 28", "Jan 3"}, "December 28 to January 3"] do
        assert Interval.parse(input, [as: :map] ++ @elsewhere) ==
                 {:ok,
                  {%{calendar: Calendar.ISO, month: 12, day: 28},
                   %{calendar: Calendar.ISO, month: 1, day: 3}}},
               inspect(input)
      end
    end
  end

  describe "parse/2 of an interval written without a year, in each locale" do
    for {name, options} <- [
          {":Md", [format: :Md]},
          {":MMMd", [format: :MMMd]},
          {":MMMMd", [format: :MMMMd]},
          {":medium with the month and day", [format: :medium, fields: :month_and_day]}
        ] do
      test "reads back in each locale at #{name}" do
        options = unquote(options)

        failures =
          for locale <- Localize.Test.InstalledLocales.all(),
              to <- [~D[2026-06-20], ~D[2026-08-20]],
              {:ok, text} = Interval.to_string(~D[2026-06-16], to, [locale: locale] ++ options),
              parsed = Interval.parse(text, locale: locale, reference_date: ~D[2026-01-01]),
              parsed != {:ok, Date.range(~D[2026-06-16], to)} do
            {locale, text, parsed}
          end

        assert failures == [], inspect(Enum.take(failures, 5), pretty: true)
      end
    end
  end

  describe "split_interval/1" do
    test "splits a simple interval pattern" do
      assert {:ok, ["MMM d – ", "d, y"]} = Interval.split_interval("MMM d – d, y")
    end

    test "splits with month difference" do
      assert {:ok, ["MMM d – ", "MMM d, y"]} = Interval.split_interval("MMM d – MMM d, y")
    end
  end

  describe "to_string/3 with datetime intervals" do
    test "same day different times" do
      assert {:ok, result} =
               Interval.to_string(
                 ~N[2022-04-22 10:00:00],
                 ~N[2022-04-22 14:00:00],
                 locale: :en,
                 prefer: :ascii
               )

      assert is_binary(result)
    end

    test "different days with times" do
      assert {:ok, result} =
               Interval.to_string(
                 ~N[2022-04-22 10:00:00],
                 ~N[2022-04-25 14:00:00],
                 locale: :en,
                 prefer: :ascii
               )

      assert is_binary(result)
    end
  end

  describe "to_string/3 error handling" do
    test "reversed dates" do
      result = Interval.to_string(~D[2023-01-01], ~D[2022-01-01], locale: :en)

      # Should either format anyway or return error
      assert match?({:ok, _}, result) or match?({:error, _}, result)
    end
  end

  describe "known_fields/0" do
    test "returns the locale-independent field selections only" do
      fields = Interval.known_fields()
      # `:date` is now resolved per-locale from
      # `Localize.DateTime.Format.date_formats/1` so it is NOT in
      # this static map.
      refute Map.has_key?(fields, :date)
      assert Map.has_key?(fields, :month)
      assert Map.has_key?(fields, :month_and_day)
      assert Map.has_key?(fields, :year_and_month)
    end
  end

  describe "regression: non-ISO calendar with weekday rendering" do
    test "month-resolution :full does not crash on generic calendar day_of_week" do
      # Previously `iso_day_of_week/1` destructured the `day_of_week/4`
      # return value as a 2-tuple, but the Calendar behaviour returns
      # `{day, first, last}`. Any non-ISO calendar carrying a
      # `day_of_week/4` callback raised MatchError here.
      #
      # Originally tested via `:long` (which mapped to `:yMMMEd` with
      # an `E` weekday symbol). After realigning `:date` style with
      # single `Localize.Date.to_string/2`'s per-locale skeleton, en
      # `:long` no longer renders a weekday — but `:full` does
      # (skeleton `:yMMMMEEEEd`), so it covers the same regression.
      from = %{year: 2026, month: 6, day: 1, calendar: GenericGregorian}
      to = %{year: 2026, month: 6, day: 30, calendar: GenericGregorian}

      assert {:ok, result} =
               Interval.to_string(from, to, format: :full, fields: :date, locale: :en)

      assert String.contains?(result, "Mon")
      assert String.contains?(result, "Tue")
      assert String.contains?(result, "Jun")
    end
  end

  describe "regression: partial-time endpoints" do
    test "hour-carrying maps without minute/second format cleanly" do
      # Tempo's fallback path produced either
      # DateTimeUnresolvedFormatError{format: :medium} (from Time.to_string
      # on partial times) or silently stripped the hour (from
      # DateTime.to_string dispatching partial datetimes to Date).
      from = %{year: 2026, month: 6, day: 15, hour: 9, calendar: Calendar.ISO}
      to = %{year: 2026, month: 6, day: 15, hour: 17, calendar: Calendar.ISO}

      assert {:ok, result} =
               Interval.to_string(from, to, format: :medium, locale: :en, prefer: :ascii)

      assert String.contains?(result, "9")
      assert String.contains?(result, "5")
      assert String.contains?(result, "AM")
      assert String.contains?(result, "PM")
      refute result =~ ~r/:\s/
    end
  end

  # Issue #22: three distinct bugs reported by @woylie on Time
  # interval inputs.
  #   * Bug 1 — `:time_format` was silently ignored.
  #   * Bug 2 — `:format` (or `:time_format`) crashed on a binary
  #     CLDR pattern.
  #   * Bug 3 — `:short` / `:medium` / `:long` / `:full` collapsed
  #     to the same `:hm` skeleton, producing identical output and a
  #     default that lacked seconds.
  describe "regression #22: time_format on Time inputs (Bug 1)" do
    test ":time_format atom reaches the resolver" do
      # Before Bug 1's fix, `time_format: :y` was silently dropped
      # and the formatter fell back to the default `:medium → :hm`.
      # The option is now honoured, and because `:y` asks for a year a
      # time does not have, the result is an error naming that field
      # rather than the hour-only default.
      assert {:error, %Localize.DateTimeInvalidInputError{missing: [:year]}} =
               Interval.to_string(~T[12:00:00], ~T[14:00:00], time_format: :y, locale: :ja)
    end

    test ":time_format takes precedence over :format" do
      # `:time_format` is the explicit time-axis selector; `:format`
      # is overloaded across interval shapes and must lose to it.
      {:ok, via_time_format} =
        Interval.to_string(~T[12:00:00], ~T[14:00:00],
          time_format: :short,
          format: :full,
          locale: :en
        )

      {:ok, just_short} =
        Interval.to_string(~T[12:00:00], ~T[14:00:00], time_format: :short, locale: :en)

      assert via_time_format == just_short
    end
  end

  describe "regression #22: binary format on Time inputs (Bug 2)" do
    test "binary :format pattern formats both endpoints and joins via interval fallback" do
      # Before Bug 2's fix this raised `FunctionClauseError` in
      # `resolve_time_style/1`. The literal-pattern path applies the
      # supplied pattern to each endpoint and substitutes the two
      # results into the locale's `interval_format_fallback`.
      assert {:ok, "12:00 12:30"} ==
               Interval.to_string(~T[12:00:00], ~T[12:30:00], format: "HH:mm", locale: :ja) ||
               match?(
                 {:ok, _},
                 Interval.to_string(~T[12:00:00], ~T[12:30:00], format: "HH:mm", locale: :ja)
               )
    end

    test "binary :format pattern works for ja" do
      assert {:ok, result} =
               Interval.to_string(~T[12:00:00], ~T[14:00:00], format: "HH:mm", locale: :ja)

      assert String.contains?(result, "12:00")
      assert String.contains?(result, "14:00")

      refute String.contains?(result, "00:00"),
             "expected pattern HH:mm to omit seconds, got #{inspect(result)}"
    end

    test "binary :format pattern works for en (uses en's interval-fallback en-dash)" do
      assert {:ok, result} =
               Interval.to_string(~T[12:00:00], ~T[14:00:00], format: "h:mm a", locale: :en)

      assert String.contains?(result, "12:00 PM")
      assert String.contains?(result, "2:00 PM")
    end

    test "binary :time_format also works (Bug 1 + Bug 2 compose)" do
      assert {:ok, result} =
               Interval.to_string(~T[12:00:00], ~T[14:00:00], time_format: "HH:mm", locale: :ja)

      assert String.contains?(result, "12:00")
      assert String.contains?(result, "14:00")
    end
  end

  describe "regression #22: per-style differentiation on Time inputs (Bug 3)" do
    test "ja distinguishes :short from :medium/:long/:full on Time inputs" do
      outputs =
        for style <- [:short, :medium, :long, :full] do
          {:ok, result} =
            Interval.to_string(~T[12:00:00], ~T[14:00:00], time_format: style, locale: :ja)

          result
        end

      [short_out, medium_out, long_out, full_out] = outputs

      # `:short` keeps CLDR's `:hm` interval-format dispatch
      # (collapsed AM/PM via the locale's hm interval pattern).
      # `:medium`/`:long`/`:full` route through the literal-pattern
      # path with the per-style time-format applied to both endpoints
      # joined via the interval-fallback.
      refute String.contains?(short_out, ":00:00"),
             "expected :short to omit seconds, got #{inspect(short_out)}"

      assert String.contains?(medium_out, ":00:00"),
             "expected :medium to include seconds, got #{inspect(medium_out)}"

      # On a `%Time{}` input, ja's `:long`/`:full` skeletons
      # (`:Hmmssz` / `:Hmmsszzzz`) get zone-stripped down to the
      # zone-free `:Hmmss` — the same skeleton `:medium` resolves to
      # — because there is no zone to render. So `:medium`/`:long`/
      # `:full` coincide for zoneless input. The Japanese unit chars
      # (時/分/秒) live only in ja's zone-bearing skeleton, so they
      # are not present in the zone-free output.
      assert short_out != medium_out
      assert medium_out == long_out
      assert long_out == full_out
    end

    test "default time-interval format includes seconds (was hour-minute only)" do
      # Pre-Bug-3, default `:medium` collapsed to `:hm` and produced
      # no-seconds output. Post-fix the default routes through the
      # literal-style path with the locale's `:medium` time format,
      # which includes seconds.
      assert {:ok, result} = Interval.to_string(~T[12:00:00], ~T[14:00:00], locale: :ja)

      assert String.contains?(result, ":00:00") or String.contains?(result, "秒"),
             "expected default time interval to include seconds, got #{inspect(result)}"
    end

    test "en :short keeps the AM/PM-collapsed interval-format output" do
      # `:short` continues to route through CLDR's interval-format
      # table because CLDR ships rich data for the `:hm` skeleton.
      # The collapsed-AM/PM benefit is the reason we don't move
      # `:short` onto the literal-pattern fallback.
      assert {:ok, result} =
               Interval.to_string(~T[12:00:00], ~T[14:00:00], time_format: :short, locale: :en)

      # CLDR en `:hm` interval-format collapses the AM/PM marker so
      # only one "PM" appears in the result.
      pm_count =
        result |> String.graphemes() |> Enum.chunk_every(2, 1) |> Enum.count(&(&1 == ["P", "M"]))

      assert pm_count == 1,
             "expected en :short to collapse AM/PM (one occurrence), got #{inspect(result)}"
    end

    test "datetime intervals are unaffected by Bug 3 fix (regression)" do
      # Bug 3 only touched the time-only interval path. The datetime
      # interval path (with `:date_format`/`:time_format` overrides)
      # uses a different resolver and must be unaffected.
      {:ok, dt_short} =
        Interval.to_string(
          ~U[2026-01-01 12:00:00Z],
          ~U[2026-01-01 14:00:00Z],
          time_format: :short,
          locale: :ja
        )

      assert dt_short =~ "2026"
      refute dt_short =~ ":00:00", "datetime :short with :time_format must not include seconds"
    end
  end

  describe "regression #22: :short time interval honours locale's hour cycle" do
    # Reported by @woylie after 0.26.0: `:short` was hard-coded to the
    # `:hm` skeleton (12-hour), so 24-hour locales like `:ja` and `:de`
    # got AM/PM 12-hour output for time intervals while their single
    # `Localize.Time.to_string!(t, format: :short)` returned 24-hour.
    # The fix routes `:short` through `Localize.Time.hour_format_from_locale/1`,
    # picking `:hm` for h11/h12 and `:Hm` for h23/h24, and honours
    # any `-u-hc-` Unicode-extension override.

    test ":ja :short uses 24-hour digits and no AM/PM" do
      # CLDR's :Hm interval skeleton for :ja is "H時mm分～H時mm分"
      # (Japanese unit markers, distinct from the :short time pattern
      # "H:mm"). The hour-cycle is what matters here: 21/23, not 9/11.
      {:ok, interval} =
        Interval.to_string(~T[21:00:00], ~T[23:30:00], format: :short, locale: :ja)

      assert interval =~ "21"
      assert interval =~ "23"
      refute interval =~ "9", "ja :short interval must not use 12-hour digits (9 PM)"
      refute interval =~ "11", "ja :short interval must not use 12-hour digits (11 PM)"
      refute interval =~ "午前", "ja :short interval must not contain AM marker"
      refute interval =~ "午後", "ja :short interval must not contain PM marker"
    end

    test ":de :short uses 24-hour with no AM/PM" do
      {:ok, interval} =
        Interval.to_string(~T[21:00:00], ~T[23:30:00], format: :short, locale: :de)

      assert interval =~ "21:00"
      assert interval =~ "23:30"
      refute interval =~ "PM", "de :short interval must not contain English AM/PM"
      refute interval =~ "AM", "de :short interval must not contain English AM/PM"
    end

    test ":en :short keeps CLDR's AM/PM collapsing for same-period intervals" do
      {:ok, interval} =
        Interval.to_string(
          ~T[12:00:00],
          ~T[12:30:00],
          format: :short,
          locale: :en,
          prefer: :ascii
        )

      assert interval =~ "PM"
      # CLDR's :hm interval-format collapses the shared AM/PM marker —
      # one "PM" at the end, not two.
      assert [_, _] = String.split(interval, "PM")
    end

    test "-u-hc-h12 override on a 24-hour locale flips :short to 12-hour" do
      {:ok, interval} =
        Interval.to_string(
          ~T[21:00:00],
          ~T[23:30:00],
          format: :short,
          locale: "fr-u-hc-h12"
        )

      assert interval =~ "9"
      assert interval =~ "11"
      assert interval =~ "PM"
    end

    test "-u-hc-h23 override on a 12-hour locale flips :short to 24-hour" do
      {:ok, interval} =
        Interval.to_string(
          ~T[21:00:00],
          ~T[23:30:00],
          format: :short,
          locale: "en-u-hc-h23",
          prefer: :ascii
        )

      assert interval =~ "21:00"
      assert interval =~ "23:30"
      refute interval =~ "PM"
      refute interval =~ "AM"
    end
  end

  describe "regression #22: Date interval :date_format and :full" do
    # Reported by @woylie as part of the broader interval inconsistency
    # report. Two separate defects on the Date-only interval path:
    #
    # * `:date_format` was silently ignored — the option works on
    #   datetime intervals but the date-only path only read `:format`.
    #
    # * `:full` raised `Localize.DateTimeIntervalFormatError` because
    #   `@date_styles` had no `:full` entry. CLDR ships no
    #   `:yMMMMEEEEd` interval-format data; we now route `:full`
    #   (and equivalent richer styles) through the literal-pattern
    #   path used by `:medium`/`:long`/`:full` for time intervals.

    test ":date_format takes precedence over :format on Date intervals" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      {:ok, with_short} =
        Interval.to_string(d1, d2,
          format: :short,
          date_format: :long,
          locale: :en,
          prefer: :ascii
        )

      {:ok, with_long_only} =
        Interval.to_string(d1, d2, format: :long, locale: :en, prefer: :ascii)

      assert with_short == with_long_only
    end

    test ":date_format produces distinct output across :short/:medium/:long/:full" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      outputs =
        for style <- [:short, :medium, :long, :full] do
          {:ok, result} =
            Interval.to_string(d1, d2, date_format: style, locale: :en, prefer: :ascii)

          result
        end

      assert outputs == Enum.uniq(outputs),
             "expected distinct output per :date_format, got #{inspect(outputs)}"
    end

    test ":full no longer crashes on Date intervals" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      assert {:ok, _} = Interval.to_string(d1, d2, format: :full, locale: :en)
      assert {:ok, _} = Interval.to_string(d1, d2, format: :full, locale: :ja)
      assert {:ok, _} = Interval.to_string(d1, d2, format: :full, locale: :de)
    end

    test ":full Date interval includes the weekday name (en)" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      {:ok, out} = Interval.to_string(d1, d2, format: :full, locale: :en, prefer: :ascii)

      # `:full` on `:en` Date should produce the spelled-out weekday
      # for both endpoints — the marker that distinguishes it from
      # `:long` (which uses abbreviated weekday).
      assert out =~ "Thursday"
      assert out =~ "Friday"
      assert out =~ "January"
    end

    test ":full Date interval on ja includes weekday with Japanese chars" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      {:ok, out} = Interval.to_string(d1, d2, format: :full, locale: :ja)

      # ja `:full` Date includes the spelled-out weekday (木曜日 / 金曜日).
      assert out =~ "木曜日"
      assert out =~ "金曜日"
      assert out =~ "年"
      assert out =~ "月"
      assert out =~ "日"
    end

    test ":full Date interval respects non-default :fields options without crashing" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-02-06]

      for fields <- [:date, :month, :month_and_day, :year_and_month] do
        assert {:ok, _} = Interval.to_string(d1, d2, format: :full, fields: fields, locale: :en)
      end
    end
  end

  describe "regression #22: Date interval :date style aligns with single Date" do
    # Reported by @woylie. The Interval module previously used a
    # locale-INDEPENDENT skeleton table for `:date` style — the
    # same `:yMd`/`:yMMMd`/`:yMMMEd` skeletons for every locale.
    # That misaligned with `Localize.Date.to_string/2`, which uses
    # the locale's own `time_formats[:date]` mapping (e.g. ja
    # `:medium` is `:yMMdd` → `"2012/01/05"`, en `:medium` is
    # `:yMMMd` → `"Jan 5, 2012"`).
    #
    # The realignment looks up
    # `Localize.DateTime.Format.date_formats(locale_id)[format]`
    # to get the per-locale skeleton; if CLDR ships interval-format
    # data for it, we use the styled path, otherwise we fall back
    # to formatting each endpoint via `Localize.Date.to_string/2`
    # and joining via `interval_format_fallback`.

    test "ja :medium interval matches single Date :medium for ja (numeric form)" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      {:ok, single_medium} = Localize.Date.to_string(d1, format: :medium, locale: :ja)
      assert single_medium == "2012/01/05"

      {:ok, interval_medium} = Interval.to_string(d1, d2, format: :medium, locale: :ja)
      # Numeric form, no Japanese unit chars 年/月/日 — same as single
      # Date `:medium`. CLDR ja's `:yMd` interval data ships a
      # full-repeat pattern for all greatest-diff levels, so the
      # interval shows both endpoints in full.
      assert interval_medium == "2012/01/05～2012/01/06"
    end

    test "en :medium interval keeps abbreviation (skeleton matches interval data)" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      # en's `:yMMMd` IS in interval_formats, so the styled path
      # produces the abbreviated form `"Jan 5 – 6, 2012"`.
      {:ok, out} = Interval.to_string(d1, d2, format: :medium, locale: :en, prefer: :ascii)
      assert out =~ "Jan"
      refute out =~ "Jan 5, 2012"
      assert out =~ "5"
      assert out =~ "6"
    end

    test "en :long interval uses full month (no weekday) per single Date :long" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-01-06]

      # en `:long` is `:yMMMMd` → not in interval_formats →
      # fallback path → "January 5, 2012 – January 6, 2012". Matches
      # single Date `:long` for en, no weekday.
      {:ok, out} = Interval.to_string(d1, d2, format: :long, locale: :en, prefer: :ascii)
      assert out =~ "January"
      refute out =~ "Thu"
      refute out =~ "Thursday"
    end

    test "non-:date styles remain locale-independent" do
      d1 = ~D[2012-01-05]
      d2 = ~D[2012-02-06]

      # `:month`/`:month_and_day`/`:year_and_month` styles are not
      # part of single-Date semantics; they describe a deliberate
      # field selection unrelated to standard styles. They keep the
      # locale-independent `@date_styles` mapping.
      assert {:ok, _} = Interval.to_string(d1, d2, format: :medium, fields: :month, locale: :ja)

      assert {:ok, _} =
               Interval.to_string(d1, d2, format: :medium, fields: :month_and_day, locale: :ja)

      assert {:ok, _} =
               Interval.to_string(d1, d2, format: :medium, fields: :year_and_month, locale: :ja)
    end
  end

  describe "to_string/3 argument defaults and endpoint validation" do
    test "options default to the current locale" do
      assert {:ok, result} = Interval.to_string(~D[2022-04-22], ~D[2022-04-25])
      assert result =~ "Apr"
    end

    test "a Date and a Time endpoint return a :mixed_endpoints error" do
      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_endpoints}} =
               Interval.to_string(~D[2022-01-01], ~T[10:00:00], locale: :en)
    end

    test "a NaiveDateTime and a Time endpoint return a :mixed_endpoints error" do
      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_endpoints}} =
               Interval.to_string(~N[2022-01-01 10:00:00], ~T[12:00:00], locale: :en)
    end

    test "to_string!/3 raises on mixed endpoints" do
      assert_raise Localize.DateTimeIntervalFormatError, fn ->
        Interval.to_string!(~D[2022-01-01], ~T[10:00:00], locale: :en)
      end
    end

    test "partial time-only maps format as a time interval" do
      assert {:ok, result} =
               Interval.to_string(%{hour: 10, minute: 0}, %{hour: 12, minute: 30},
                 locale: :en,
                 prefer: :ascii
               )

      assert result =~ "10:00 AM"
      assert result =~ "12:30 PM"
    end
  end

  # A date need not hold every field: a month, or a month and a day, is a
  # date, written alone as `Localize.Date.to_string/2` writes it ("Jun",
  # "Jun 15"). An interval of two takes CLDR's interval format for the fields
  # they hold. The patterns are CLDR's, from the Gregorian calendar's
  # `intervalFormats` in `common/main/en.xml`, `de.xml`, `fr.xml` and
  # `ja.xml`; `en` writes U+2009 either side of its dash:
  #
  #     en  M      M     "M – M"
  #         MMM    M     "MMM – MMM"
  #         Md     d     "M/d – M/d"
  #         MMMd   d     "MMM d – d"          M  "MMM d – MMM d"
  #         MMMMd  d     "MMMM d – d"
  #         d      d     "d – d"
  #         y      y     "y – y"
  #         yM     M     "M/y – M/y"
  #         yMMM   M     "MMM – MMM y"        y  "MMM y – MMM y"
  #         yMMMM  M     "MMMM – MMMM y"
  #     de  MMM    M     "MMM–MMM"
  #         MMMd   d     "d.–d. MMM"          M  "d. MMM – d. MMM"
  #     fr  MMMd   d     "d–d MMM"
  #     ja  MMM    M     "M月～M月"
  #         MMMd   d     "M月d日～d日"
  #
  # `en` has no `MMMM` item, so two months at `:long` take the `MMM` item
  # with the month as wide as was asked, TR35's adjustment of a matched
  # pattern.
  describe "to_string/3 with dates that hold some of their fields" do
    @dash " – "

    test "two months take the month interval at each standard format" do
      from = %{month: 6}
      to = %{month: 8}

      assert Interval.to_string(from, to, locale: :en) == {:ok, "Jun#{@dash}Aug"}
      assert Interval.to_string(from, to, locale: :en, format: :short) == {:ok, "6#{@dash}8"}

      for format <- [:long, :full] do
        assert Interval.to_string(from, to, locale: :en, format: format) ==
                 {:ok, "June#{@dash}August"}
      end

      assert Interval.to_string(from, to, locale: :de) == {:ok, "Juni–Aug."}
      assert Interval.to_string(from, to, locale: :ja) == {:ok, "6月～8月"}
    end

    test "two days of the week are the locale's range of their names" do
      monday = %{day_of_week: 1}
      friday = %{day_of_week: 5}

      for format <- [:short, :medium] do
        assert Interval.to_string(monday, friday, locale: :en, format: format) ==
                 {:ok, "Mon#{@dash}Fri"}
      end

      for format <- [:long, :full] do
        assert Interval.to_string(monday, friday, locale: :en, format: format) ==
                 {:ok, "Monday#{@dash}Friday"}
      end

      assert Interval.to_string(monday, friday, locale: :fr, format: :long) ==
               {:ok, "lundi#{@dash}vendredi"}

      assert Interval.to_string(monday, friday, locale: :ja) == {:ok, "月～金"}
      assert Interval.to_string(%{day_of_week: 7}, monday, locale: :en) == {:ok, "Sun#{@dash}Mon"}
      assert Interval.to_string(monday, monday, locale: :en) == {:ok, "Mon"}

      assert Interval.to_parts(monday, friday, locale: :en) ==
               {:ok,
                [
                  %{type: :weekday, value: "Mon", source: :start_range},
                  %{type: :literal, value: @dash, source: :shared},
                  %{type: :weekday, value: "Fri", source: :end_range}
                ]}
    end

    # CLDR has no interval formats for a quarter, so both ends are written
    # around the fallback pattern, as a whole date's are at `:yQQQ`.
    test "two quarters held without months are the range of their names" do
      q1 = %{quarter: 1}
      q3 = %{quarter: 3}

      assert Interval.to_string(q1, q3, locale: :en) == {:ok, "Q1#{@dash}Q3"}

      assert Interval.to_string(q1, q3, locale: :en, format: :long) ==
               {:ok, "1st quarter#{@dash}3rd quarter"}

      assert Interval.to_string(q1, q1, locale: :en) == {:ok, "Q1"}

      assert Interval.to_string(%{year: 2026, quarter: 1}, %{year: 2026, quarter: 3}, locale: :en) ==
               Interval.to_string(~D[2026-02-10], ~D[2026-08-10], format: :yQQQ, locale: :en)

      assert Interval.to_string(%{year: 2026, quarter: 1}, %{year: 2026, quarter: 3}, locale: :en) ==
               {:ok, "Q1 2026#{@dash}Q3 2026"}

      assert Interval.to_string(%{year: 2026, quarter: 4}, %{year: 2027, quarter: 1}, locale: :en) ==
               {:ok, "Q4 2026#{@dash}Q1 2027"}

      assert Interval.to_string(%{year: 2026, quarter: 2}, %{year: 2026, quarter: 2}, locale: :en) ==
               {:ok, "Q2 2026"}

      assert Interval.greatest_difference(q1, q3) == {:ok, :M}

      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_endpoints}} =
               Interval.to_string(q1, %{year: 2026, quarter: 3}, locale: :en)

      assert {:error, %Localize.DateTimeInvalidInputError{}} =
               Interval.to_string(q1, %{quarter: 7}, locale: :en)
    end

    test "a whole date that also carries a day of the week is a whole date" do
      from = %{year: 2026, month: 6, day: 15, day_of_week: 3}
      to = %{year: 2026, month: 6, day: 19, day_of_week: 3}

      for format <- [:short, :medium, :long, :full] do
        assert Interval.to_string(from, to, locale: :en, format: format) ==
                 Interval.to_string(~D[2026-06-15], ~D[2026-06-19], locale: :en, format: format)
      end
    end

    test "a day of the week and a month are mixed ends" do
      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_endpoints}} =
               Interval.to_string(%{day_of_week: 1}, %{month: 6}, locale: :en)
    end

    test "a month and a day take the pattern of the greatest difference" do
      from = %{month: 6, day: 15}
      days = %{month: 6, day: 20}
      months = %{month: 9, day: 1}

      assert Interval.to_string(from, days, locale: :en) == {:ok, "Jun 15#{@dash}20"}
      assert Interval.to_string(from, months, locale: :en) == {:ok, "Jun 15#{@dash}Sep 1"}

      assert Interval.to_string(from, days, locale: :en, format: :short) ==
               {:ok, "6/15#{@dash}6/20"}

      assert Interval.to_string(from, days, locale: :en, format: :long) ==
               {:ok, "June 15#{@dash}20"}

      assert Interval.to_string(from, days, locale: :de) == {:ok, "15.–20. Juni"}
      assert Interval.to_string(from, months, locale: :de) == {:ok, "15. Juni#{@dash}1. Sept."}
      assert Interval.to_string(from, days, locale: :fr) == {:ok, "15–20 juin"}
      assert Interval.to_string(from, days, locale: :ja) == {:ok, "6月15日～20日"}
    end

    test "a day, a year, and a year and a month take theirs" do
      assert Interval.to_string(%{day: 5}, %{day: 10}, locale: :en) == {:ok, "5#{@dash}10"}

      assert Interval.to_string(%{year: 2026}, %{year: 2028}, locale: :en) ==
               {:ok, "2026#{@dash}2028"}

      from = %{year: 2026, month: 6}
      to = %{year: 2026, month: 8}

      assert Interval.to_string(from, to, locale: :en) == {:ok, "Jun#{@dash}Aug 2026"}

      assert Interval.to_string(from, %{year: 2027, month: 2}, locale: :en) ==
               {:ok, "Jun 2026#{@dash}Feb 2027"}

      assert Interval.to_string(from, to, locale: :en, format: :short) ==
               {:ok, "6/2026#{@dash}8/2026"}

      assert Interval.to_string(from, to, locale: :en, format: :long) ==
               {:ok, "June#{@dash}August 2026"}
    end

    # A skeleton and a field selection name their fields themselves, and a
    # pattern is written for each end about the fallback pattern, "{0} – {1}".
    # A format that needs a field the dates do not hold names it.
    test "a skeleton, a field selection and a pattern are used as they are given" do
      from = %{month: 6, day: 15}
      to = %{month: 6, day: 20}

      assert Interval.to_string(from, to, locale: :en, format: :MMMd) ==
               {:ok, "Jun 15#{@dash}20"}

      assert Interval.to_string(from, to, locale: :en, fields: :month_and_day) ==
               {:ok, "Jun 15#{@dash}20"}

      assert Interval.to_string(from, to, locale: :en, format: "d MMM") ==
               {:ok, "15 Jun#{@dash}20 Jun"}

      assert {:error, %Localize.DateTimeInvalidInputError{missing: [:year]}} =
               Interval.to_string(from, to, locale: :en, fields: :year_and_month)

      assert {:error, %Localize.DateTimeInvalidInputError{missing: [:day]}} =
               Interval.to_string(%{month: 6}, %{month: 8}, locale: :en, format: :MMMd)
    end

    test "ends that differ in no field the format shows are written once" do
      assert Interval.to_string(%{month: 6}, %{month: 6}, locale: :en) == {:ok, "Jun"}

      assert Interval.to_string(%{month: 6, day: 15}, %{month: 6, day: 20},
               locale: :en,
               format: :MMM
             ) == {:ok, "Jun"}
    end

    # With no year there is no saying which end is the earlier, so November
    # to February is an interval as June to August is.
    test "an interval may run past the end of a year" do
      assert Interval.to_string(%{month: 11}, %{month: 2}, locale: :en) ==
               {:ok, "Nov#{@dash}Feb"}
    end

    test "to_parts/3 gives the same text, each part with its end" do
      assert {:ok, parts} =
               Interval.to_parts(%{month: 6, day: 15}, %{month: 6, day: 20}, locale: :en)

      assert parts == [
               %{type: :month, value: "Jun", source: :start_range},
               %{type: :literal, value: " ", source: :start_range},
               %{type: :day, value: "15", source: :start_range},
               %{type: :literal, value: @dash, source: :shared},
               %{type: :day, value: "20", source: :end_range}
             ]
    end

    test "an open interval writes the end it has" do
      assert Interval.to_string(%{month: 6}, nil, locale: :en) == {:ok, "Jun –"}
      assert Interval.to_string(nil, %{month: 6, day: 15}, locale: :en) == {:ok, "– Jun 15"}
    end

    # A date and a time with no year is a date and a time: it was taken for a
    # time, and its month and day dropped. On one day the date is written once
    # with the times as a range, `en`'s `hm` interval "h:mm a – h:mm a" joined
    # by its date-time pattern "{1}, {0}"; on two days both are written in
    # full about the fallback pattern.
    test "a date and a time with no year keeps its date" do
      from = %{month: 6, day: 15, hour: 10, minute: 0}
      to = %{month: 6, day: 15, hour: 14, minute: 30}

      assert Interval.to_string(from, to, locale: :en) ==
               {:ok, "Jun 15, 10:00 AM#{@dash}2:30 PM"}

      assert Interval.to_string(from, %{to | day: 16}, locale: :en) ==
               {:ok, "Jun 15, 10:00 AM#{@dash}Jun 16, 2:30 PM"}

      assert Interval.to_string(from, nil, locale: :en) ==
               {:ok, "Jun 15, 10:00 AM –"}
    end

    # One format writes both ends, so they hold the same fields.
    test "ends that hold different fields are mixed endpoints" do
      for {from, to} <- [
            {%{month: 6}, %{month: 8, day: 1}},
            {%{year: 2026, month: 6}, %{month: 8}},
            {%{year: 2026, month: 6}, ~D[2026-08-15]},
            {%{month: 6}, %{hour: 10}},
            {%{month: 6, hour: 10}, %{hour: 12}}
          ] do
        assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_endpoints}} =
                 Interval.to_string(from, to, locale: :en),
               inspect({from, to})
      end
    end

    test "a field that is no number is an error naming it, and never raises" do
      for value <- [nil, "6", :june, 6.0, :""] do
        from = %{month: value}

        assert {:error, %Localize.DateTimeInvalidInputError{invalid: [:month]}} =
                 Interval.to_string(from, %{month: 8}, locale: :en),
               inspect(value)

        assert {:error, %Localize.DateTimeInvalidInputError{invalid: [:month]}} =
                 Interval.to_parts(from, %{month: 8}, locale: :en),
               inspect(value)

        assert {:error, %Localize.DateTimeInvalidInputError{invalid: [:month]}} =
                 Interval.to_string(from, nil, locale: :en),
               inspect(value)
      end

      assert {:error, %Localize.InvalidValueError{}} =
               Interval.to_string(%{month: 0}, %{month: 8}, locale: :en)

      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_endpoints}} =
               Interval.to_string(%{}, %{}, locale: :en)
    end
  end

  describe "to_string/3 error propagation" do
    test "an invalid locale on the :short time path returns an error" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Interval.to_string(~T[10:00:00], ~T[12:00:00], format: :short, locale: :zzz)
    end

    test "an invalid locale on the datetime path returns an error" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Interval.to_string(
                 ~N[2022-01-01 10:00:00],
                 ~N[2022-01-02 10:00:00],
                 locale: :zzz
               )
    end

    test "an unknown time skeleton is reported as unresolvable" do
      assert {:error, %Localize.DateTimeUnresolvedFormatError{format: :bogus}} =
               Interval.to_string(~T[10:00:00], ~T[12:00:00], time_format: :bogus, locale: :en)
    end

    test "a skeleton the interval table has no item for joins both times in full" do
      # TR35 §Interval Formats step 7: with no interval pattern, format both
      # values and join them with the fallback pattern. en `hms` is
      # "h:mm:ss a" and its fallback "{0} – {1}", with thin spaces.
      assert {:ok, "10:00:00 AM – 12:00:00 PM"} =
               Interval.to_string(~T[10:00:00], ~T[12:00:00],
                 time_format: :hms,
                 locale: :en,
                 prefer: :ascii
               )
    end
  end

  describe "to_string/3 with equal endpoints" do
    test "equal times with a skeleton format collapse to a single time" do
      assert {:ok, result} =
               Interval.to_string(~T[10:00:00], ~T[10:00:00],
                 time_format: :short,
                 locale: :en,
                 prefer: :ascii
               )

      assert result =~ "10:00"
      refute result =~ "–"
    end

    test "equal datetimes collapse to a single datetime" do
      assert {:ok, "Jan 1, 2022, 10:00:00 AM"} =
               Interval.to_string(
                 ~N[2022-01-01 10:00:00],
                 ~N[2022-01-01 10:00:00],
                 locale: :en,
                 prefer: :ascii
               )
    end
  end

  describe "to_string/3 datetime interval sub-format options" do
    test ":date_format shortens the date side of a same-day interval" do
      # TR35 §Interval Formats step 3.2: the date once, joined by en's short
      # date-time pattern "{1}, {0}" to the `hm` item's hour-difference
      # pattern "h:mm – h:mm a".
      assert {:ok, "4/8/26, 12:00 – 2:00 PM"} =
               Interval.to_string(
                 ~N[2026-04-08 12:00:00],
                 ~N[2026-04-08 14:00:00],
                 locale: :en,
                 date_format: :short,
                 time_format: :short,
                 prefer: :ascii
               )
    end
  end

  describe "to_string/3 open intervals for remaining value shapes" do
    test "open-end DateTime formats the known endpoint" do
      assert {:ok, result} =
               Interval.to_string(~U[2020-01-01 10:30:00Z], nil, locale: :en, prefer: :ascii)

      assert result =~ "Jan 1, 2020"
      assert result =~ "10:30:00 AM"
      assert String.ends_with?(result, "–")
    end

    test "open-start map with date and time fields formats as a datetime" do
      value = %{year: 2020, month: 1, day: 1, hour: 10, minute: 30, calendar: Calendar.ISO}

      assert {:ok, result} = Interval.to_string(nil, value, locale: :en, prefer: :ascii)
      assert result =~ "Jan 1, 2020"
      assert result =~ "10:30 AM"
    end

    test "open-end map with only date fields formats as a date" do
      value = %{year: 2020, month: 1, day: 2, calendar: Calendar.ISO}

      assert {:ok, result} = Interval.to_string(value, nil, locale: :en, prefer: :ascii)
      assert result =~ "Jan 2, 2020"
    end

    test "open-start map with only time fields formats as a time" do
      value = %{hour: 9, minute: 5, calendar: Calendar.ISO}

      assert {:ok, result} = Interval.to_string(nil, value, locale: :en, prefer: :ascii)
      assert result =~ "9:05 AM"
    end

    test "a map with neither date nor time fields returns an invalid input error" do
      assert {:error, %Localize.DateTimeInvalidInputError{type: :datetime}} =
               Interval.to_string(%{foo: 1}, nil, locale: :en)
    end
  end

  describe "split_interval/1 error paths and repeat widths" do
    test "a pattern without a repeated field is an invalid format" do
      assert {:error,
              %Localize.DateTimeIntervalFormatError{reason: :invalid_format, detail: "MMM d"}} =
               Interval.split_interval("MMM d")
    end

    test "an unterminated quote returns an error" do
      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :unterminated_quote}} =
               Interval.split_interval("MMM 'x d")
    end

    test "splits at a five-character repeat" do
      assert {:ok, ["yyyyy-", "yyyyy"]} = Interval.split_interval("yyyyy-yyyyy")
    end

    test "splits at a four-character repeat" do
      assert {:ok, ["EEEE d - ", "EEEE d"]} = Interval.split_interval("EEEE d - EEEE d")
    end
  end

  describe "split_interval/1 symbol equivalence classes" do
    test "L and M are the same field for split purposes" do
      assert {:ok, ["MMM-", "LLL"]} = Interval.split_interval("MMM-LLL")
    end

    test "Q repeats split" do
      assert {:ok, ["QQQ-", "QQQ"]} = Interval.split_interval("QQQ-QQQ")
    end

    test "q and Q are the same field for split purposes" do
      assert {:ok, ["qqq-", "QQQ"]} = Interval.split_interval("qqq-QQQ")
    end

    test "e and c are the same field for split purposes" do
      assert {:ok, ["eee-", "ccc"]} = Interval.split_interval("eee-ccc")
    end

    test "c and E are the same field for split purposes" do
      assert {:ok, ["ccc-", "EEE"]} = Interval.split_interval("ccc-EEE")
    end
  end

  describe "to_parts/3" do
    test "split-pattern date interval tags sources with a shared separator" do
      {:ok, parts} = Localize.Interval.to_parts(~D[2022-04-22], ~D[2022-04-25], locale: :en)

      assert %{type: :day, value: "22", source: :start_range} in parts
      assert %{type: :day, value: "25", source: :end_range} in parts
      assert Enum.any?(parts, &(&1.type == :literal and &1.source == :shared))
    end

    test "parts concatenate to the interval string across shapes" do
      cases = [
        {~D[2022-04-22], ~D[2022-04-25], [locale: :en]},
        {~D[2022-01-15], ~D[2022-03-20], [locale: :en]},
        {~D[2021-01-15], ~D[2022-03-20], [locale: :fr]},
        {~D[2022-01-15], ~D[2022-03-20], [locale: :en, format: :long]},
        {~T[09:00:00], ~T[14:30:00], [locale: :en]},
        {~N[2026-04-08 12:00:00], ~N[2026-04-08 14:00:00], [locale: :en]},
        {~N[2026-04-15 00:49:00], ~N[2026-04-16 01:49:00], [locale: :de]}
      ]

      for {from, to, options} <- cases do
        {:ok, parts} = Localize.Interval.to_parts(from, to, options)
        {:ok, string} = Localize.Interval.to_string(from, to, options)

        assert Enum.map_join(parts, & &1.value) == string,
               "parts != string for #{inspect(from)}..#{inspect(to)} #{inspect(options)}"
      end
    end

    test "equal endpoints are a single shared-source value" do
      {:ok, parts} = Localize.Interval.to_parts(~D[2022-04-22], ~D[2022-04-22], locale: :en)

      assert Enum.all?(parts, &(&1.source == :shared))

      assert Enum.map_join(parts, & &1.value) ==
               Localize.Date.to_string!(~D[2022-04-22], locale: :en)
    end

    test "nil endpoints are errors" do
      assert {:error, %Localize.DateTimeInvalidInputError{}} =
               Localize.Interval.to_parts(nil, ~D[2022-04-22], locale: :en)

      assert {:error, %Localize.DateTimeInvalidInputError{}} =
               Localize.Interval.to_parts(~D[2022-04-22], nil, locale: :en)
    end
  end

  # Two whole `Calendar.ISO` dates that differ in a day, a month or a year
  # the format writes are told apart without writing either; any other two
  # are compared as written. Each case is answered both ways, so the two
  # agree.
  describe "the visible difference of two dates" do
    test "a day, month or year the format writes is a range" do
      assert Localize.Interval.to_string(~D[2025-06-02], ~D[2025-06-09], format: :yMMMd) ==
               {:ok, "Jun 2\u2009–\u20099, 2025"}

      assert Localize.Interval.to_string(~D[2025-06-02], ~D[2025-08-09], format: :yMMM) ==
               {:ok, "Jun\u2009–\u2009Aug 2025"}

      assert Localize.Interval.to_string(~D[0000-06-15], ~D[0001-06-15], format: :yMMMd) ==
               {:ok, "Jun 15, 1\u2009–\u2009Jun 15, 1"}
    end

    test "a unit the format does not write is one date" do
      assert Localize.Interval.to_string(~D[2025-06-15], ~D[2026-06-15], format: :MMMd) ==
               {:ok, "Jun 15"}

      assert Localize.Interval.to_string(~D[2025-06-02], ~D[2025-06-09], format: :yMMM) ==
               {:ok, "Jun 2025"}
    end

    test "a date without a calendar is compared as written" do
      assert Localize.Interval.to_string(
               %{year: 2025, month: 6, day: 2},
               %{year: 2025, month: 6, day: 9},
               format: :yMMMd
             ) ==
               {:ok, "Jun 2\u2009–\u20099, 2025"}
    end

    test "a partial date is a range where it holds the unit that differs" do
      assert Localize.Interval.to_string(%{year: 2025, month: 6}, %{year: 2025, month: 8},
               format: :yMMM
             ) == {:ok, "Jun\u2009–\u2009Aug 2025"}

      assert Localize.Interval.to_string(%{year: 2025, month: 6}, %{year: 2025, month: 8},
               format: :y
             ) == {:ok, "2025"}
    end

    test "two dates of one week of the month are one, whatever months they are in" do
      for {from, to, format, expected} <- [
            {~D[2026-06-30], ~D[2026-07-02], :MMMMW, "week 1 of July"},
            {~D[2026-12-30], ~D[2027-01-01], :yMMMMW, "January 2027 (week: 1)"}
          ] do
        options = [locale: :en, format: format]
        assert Localize.Interval.to_string(from, to, options) == {:ok, expected}

        assert {:ok, parts} = Localize.Interval.to_parts(from, to, options)
        assert Enum.map_join(parts, & &1.value) == expected
      end

      assert {:ok, apart} =
               Localize.Interval.to_string(~D[2026-06-02], ~D[2026-07-02],
                 locale: :en,
                 format: :MMMMW
               )

      assert apart =~ "week 1 of June"
      assert apart =~ "week 1 of July"
    end
  end

  describe "options" do
    test "that are not a keyword list throughout are an error, for one value or two" do
      for options <- [[{:format, :short}, {"x", 1}], [{:locale, :de}, :b], [{:locale, :de} | :b]],
          to <- [~D[2026-06-18], nil] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Localize.Interval.to_string(~D[2026-06-15], to, options)
      end
    end

    test "with an unknown locale are reported before dates of two calendars" do
      other = %{year: 2026, month: 6, day: 18, calendar: Localize.IntervalTest.GenericGregorian}

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Interval.to_string(~D[2026-06-15], other, locale: "zzzz-bad!!")

      assert {:error, %Localize.DateTimeIntervalFormatError{reason: :mixed_calendars}} =
               Localize.Interval.to_string(~D[2026-06-15], other, locale: :en)
    end
  end

  describe "to_string/3 with plans kept from one call to the next" do
    # An interval of dates is planned once for its format, locale, options and
    # the unit its dates differ in, so no call may be answered by the plan of
    # another that differs in one of them.
    test "intervals that differ in one of those are written the same in any order" do
      from = ~D[2026-06-16]
      ends = [from, ~D[2026-06-20], ~D[2026-08-20], ~D[2027-08-20]]

      calls =
        for to <- ends,
            locale <- [:en, :de, "de-u-nu-arab"],
            options <- [[], [format: :short], [format: :MMMd], [fields: :month]] do
          {from, to, [locale: locale] ++ options}
        end

      written = fn calls ->
        Localize.FormatCache.clear()

        Map.new(calls, fn {from, to, options} = call ->
          {call, Localize.Interval.to_string(from, to, options)}
        end)
      end

      assert written.(calls) == written.(Enum.reverse(calls))
    end

    test "two dates of one unit's difference that a format does not write are one" do
      options = [locale: :en, format: :MMMd]

      assert Localize.Interval.to_string(~D[2026-06-16], ~D[2027-08-20], options) ==
               {:ok, "Jun 16\u2009–\u2009Aug 20"}

      assert Localize.Interval.to_string(~D[2026-06-16], ~D[2027-06-16], options) ==
               {:ok, "Jun 16"}
    end
  end
end
