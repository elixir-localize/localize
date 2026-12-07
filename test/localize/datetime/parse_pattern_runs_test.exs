defmodule Localize.DateTime.ParsePatternRunsTest do
  @moduledoc """
  Covers a pattern of a date and time that writes its date fields and its
  time fields in more than two runs.

  A pattern is split into a date's pattern and a time's at the text between
  its date fields and its time fields, and the input with it. A pattern that
  goes from one to the other more than once, a time between the fields of a
  date as C's `asctime` writes it, was
  `{:error, %Localize.DateTimeFormatError{reason: :invalid_format}}`.

  """

  use ExUnit.Case, async: true

  @datetime ~N[2026-12-07 14:30:45]

  @locales [:en, :"en-GB", :de, :fr, :es, :it, :pt, :fi, :el, :ru, :tr] ++
             [:ar, :fa, :he, :hi, :th, :ja, :ko, :zh, :vi]

  defp parse(text, pattern, options \\ []) do
    Localize.DateTime.parse(text, [locale: :en, format: pattern] ++ options)
  end

  describe "a time between the fields of a date" do
    test "reads what asctime(3) writes" do
      pattern = "EEE MMM d HH:mm:ss y"

      assert parse("Mon Dec 7 14:30:45 2026", pattern) == {:ok, @datetime}
      assert parse("Mon Dec  7 14:30:45 2026", pattern) == {:ok, @datetime}
      assert parse("Mon Dec 7 14:30:45 2026\n", pattern) == {:ok, @datetime}

      assert Localize.DateTime.Parser.parse("Mon Dec 7 14:30:45 2026",
               locale: :en,
               format: pattern
             ) ==
               {:ok, @datetime}
    end

    test "reads a zone or an offset with the time, as date(1) prints one" do
      assert parse("Mon Dec 7 14:30:45 GMT 2026", "EEE MMM d HH:mm:ss zzz y") ==
               {:ok, ~U[2026-12-07 14:30:45Z]}

      assert {:ok, %DateTime{utc_offset: 3600} = datetime} =
               parse("Mon Dec 7 14:30:45 +0100 2026", "EEE MMM d HH:mm:ss xx y")

      assert DateTime.to_naive(datetime) == @datetime
    end

    test "reads a day period with the time" do
      assert parse("Mon Dec 7 2:30:45 PM 2026", "EEE MMM d h:mm:ss a y") == {:ok, @datetime}
    end

    test "returns the fields read with as: :map" do
      assert parse("Mon Dec 7 14:30:45 2026", "EEE MMM d HH:mm:ss y", as: :map) ==
               {:ok,
                %{
                  year: 2026,
                  month: 12,
                  day: 7,
                  day_of_week: 1,
                  hour: 14,
                  minute: 30,
                  second: 45,
                  calendar: Calendar.ISO
                }}

      assert {:ok, %{time_zone: "Etc/UTC", utc_offset: 0, year: 2026, hour: 14}} =
               parse("Mon Dec 7 14:30:45 GMT 2026", "EEE MMM d HH:mm:ss zzz y", as: :map)
    end
  end

  describe "runs in any order and number" do
    test "a date between the fields of a time" do
      assert parse("14:30 7 Dec 2026 GMT", "HH:mm d MMM y zzz") == {:ok, ~U[2026-12-07 14:30:00Z]}
      assert parse("14 7 Dec 30 2026", "HH d MMM mm y") == {:ok, ~N[2026-12-07 14:30:00]}
    end

    test "four runs and five" do
      assert parse("Mon 14:30 7 Dec GMT 2026", "EEE HH:mm d MMM zzz y") ==
               {:ok, ~U[2026-12-07 14:30:00Z]}

      assert parse("12 7 14 30 2026 45", "M d H m y s") == {:ok, @datetime}
      assert parse("14 12 7 30 2026", "H M d m y") == {:ok, ~N[2026-12-07 14:30:00]}
    end

    test "text between the runs that is not a space" do
      assert parse("Mon, 7 Dec, 14:30, 2026", "EEE, d MMM, HH:mm, y") ==
               {:ok, ~N[2026-12-07 14:30:00]}

      assert parse("7 Dec at 14:30 in 2026", "d MMM 'at' HH:mm 'in' y") ==
               {:ok, ~N[2026-12-07 14:30:00]}

      assert parse("2026年 14:30 12月7日", "y年 HH:mm M月d日", locale: :ja) ==
               {:ok, ~N[2026-12-07 14:30:00]}
    end

    test "text before the first field and after the last" do
      assert parse("On 7 Dec 14:30 2026.", "'On' d MMM HH:mm y'.'") ==
               {:ok, ~N[2026-12-07 14:30:00]}
    end

    test "runs with nothing between them" do
      assert parse("120714302026", "MMddHHmmyyyy") == {:ok, ~N[2026-12-07 14:30:00]}
      assert parse("071430122026", "ddHHmmMMyyyy") == {:ok, ~N[2026-12-07 14:30:00]}
    end

    test "two runs read as they did" do
      assert parse("Mon Dec 7 2026 14:30:45", "EEE MMM d y HH:mm:ss") == {:ok, @datetime}
      assert parse("14:30:45 on 7 December 2026", "HH:mm:ss 'on' d MMMM y") == {:ok, @datetime}
      assert parse("20261207143045", "yyyyMMddHHmmss") == {:ok, @datetime}
    end
  end

  describe "a field is read from its own run" do
    # Joined with a space, the date pieces "12" and "30 2026" read as the
    # pattern "M d y", and the text was the 30th at 07:14.
    test "numeric fields either side of the time stay where they are written" do
      assert parse("12 7 14 30 2026", "M d H m y") == {:ok, ~N[2026-12-07 14:30:00]}
      assert parse("7 12 14 30 2026", "d M H m y") == {:ok, ~N[2026-12-07 14:30:00]}
      assert parse("12 30 7 14 2026", "M d H m y") == {:ok, ~N[2026-12-30 07:14:00]}
    end

    test "text that holds the character the runs are joined with is not read" do
      assert {:error, %Localize.DateTimeParseError{}} =
               parse("12 7" <> <<0x1F>> <> "2026 14 30 2026", "M d H m y")

      assert {:error, %Localize.DateTimeParseError{}} =
               parse("12 7 14 30" <> <<0x1F>> <> "5 2026", "M d H m y")
    end
  end

  describe "what the formatter writes" do
    test "reads back in each locale" do
      for locale <- @locales,
          pattern <- ["EEE d MMM HH:mm:ss y", "HH:mm:ss EEEE d MMMM y", "d MMM h:mm:ss a y"] do
        {:ok, text} = Localize.DateTime.to_string(@datetime, locale: locale, format: pattern)

        assert {locale, pattern, Localize.DateTime.parse(text, locale: locale, format: pattern)} ==
                 {locale, pattern, {:ok, @datetime}}
      end
    end
  end

  describe "strptime/3" do
    test "reads the C locale's %c, which asctime(3) writes" do
      format = "%a %b %e %H:%M:%S %Y"

      assert Localize.DateTime.strptime("Mon Dec  7 14:30:45 2026", format, locale: :en) ==
               {:ok, @datetime}

      assert Localize.DateTime.strptime("Mon Dec  7 14:30:45 2026", "%c",
               locale: :en,
               preferred_datetime: format
             ) == {:ok, @datetime}
    end

    test "reads what date(1) prints" do
      assert Localize.DateTime.strptime(
               "Mon Dec  7 14:30:45 GMT 2026",
               "%a %b %e %H:%M:%S %Z %Y",
               locale: :en
             ) == {:ok, ~U[2026-12-07 14:30:45Z]}
    end

    test "reads what Calendar.strftime/3 writes with the same format" do
      format = "%a %b %d %H:%M:%S %Y"
      text = Calendar.strftime(@datetime, format)

      assert text == "Mon Dec 07 14:30:45 2026"
      assert Localize.DateTime.strptime(text, format, locale: :en) == {:ok, @datetime}
    end
  end

  describe "text the pattern does not read" do
    test "is an error" do
      pattern = "EEE MMM d HH:mm:ss y"

      for text <- [
            "",
            "   ",
            "Mon Dec 7 2026",
            "14:30:45",
            "Mon Dec 7 14:30:45",
            "Mon Dec 7 14:30:45 2026 extra",
            "Tue Dec 7 14:30:45 2026",
            "Mon Dec 7 25:30:45 2026",
            "Mon Dec 32 14:30:45 2026"
          ] do
        assert {^text, {:error, %Localize.DateTimeParseError{}}} = {text, parse(text, pattern)}
      end
    end

    test "is an error whatever its length and however often it may be cut" do
      hostile = [
        String.duplicate("1 ", 511) <> "1",
        String.duplicate("1:1 ", 255) <> "1",
        String.duplicate("1", 1_024),
        String.duplicate("Dec 7 14:30 ", 85),
        String.duplicate(<<0x1F>>, 1_024)
      ]

      for text <- hostile,
          pattern <- ["MMM d HH:mm y", "d M H y", "ddHHmmMMyyyy", "EEE HH:mm d MMM zzz y"] do
        assert {:error, %Localize.DateTimeParseError{}} = parse(text, pattern)
      end

      assert {:error, %Localize.DateTimeParseLengthError{}} =
               parse(String.duplicate("1 ", 600), "MMM d HH:mm y")
    end
  end

  describe "a pattern that is none" do
    test "is an error naming the pattern as it was given" do
      for pattern <- ["MMM d HH:mm y p", "MMM d HH:mm 'y", "MMMMMM d HH:mm y", "HHH MMM d mm y"] do
        assert parse("Dec 7 14:30 2026", pattern) ==
                 {:error,
                  Localize.DateTimeFormatError.exception(format: pattern, reason: :invalid_format)}
      end
    end

    test "is an error naming the half that is none where it is one run" do
      assert parse("Dec 7 14:30 2026", "MMM d HHH:mm y") ==
               {:error,
                Localize.DateTimeFormatError.exception(format: "HHH:mm", reason: :invalid_format)}
    end

    test "with only a date's fields or only a time's is an error, as it was" do
      for pattern <- ["MMM d y", "HH:mm:ss", "'text'", ""] do
        assert {:error, %Localize.DateTimeFormatError{reason: :invalid_format}} =
                 parse("Dec 7 14:30 2026", pattern)
      end
    end
  end

  describe "text built to be cut in many places" do
    # A cut that leaves a piece with nothing in it is dropped where it is
    # made. Followed through every later cut, as it was, text of 1,024 bytes
    # took minutes to refuse.
    test "is refused, however long, by a pattern with nothing between its runs" do
      for {text, format} <- [
            {String.duplicate("1 ", 512), "yHMmds"},
            {String.duplicate("1, ", 341), "yHMmdsyHMmds"},
            {String.duplicate("1 ", 512), "ddHHMMmmyy"}
          ] do
        {microseconds, result} =
          :timer.tc(fn -> Localize.DateTime.parse(text, locale: :en, format: format) end)

        assert {:error, _exception} = result
        assert microseconds < 5_000_000, inspect({format, microseconds})
      end
    end

    test "still reads a short text cut between any two characters" do
      assert Localize.DateTime.parse("12071430 2026", locale: :en, format: "MMddHHmm y") ==
               {:ok, ~N[2026-12-07 14:30:00]}
    end
  end

  describe "a pattern that is not UTF-8" do
    test "is a format error, as the date and the time parsers have it" do
      assert {:error, %Localize.DateTimeFormatError{reason: :invalid_format}} =
               Localize.DateTime.parse("Dec 7, 2026, 2:30 PM", locale: :en, format: <<255>>)
    end

    test "is the format error of each reading the general parser tries" do
      assert {:error, %Localize.DateTimeParseError{attempts: attempts}} =
               Localize.DateTime.Parser.parse("Dec 7, 2026, 2:30 PM",
                 locale: :en,
                 format: <<255>>
               )

      assert %Localize.DateTimeFormatError{reason: :invalid_format} = attempts[:datetime]
    end
  end

  describe "a :glue option, which is the parser's own" do
    test "is not read from the caller" do
      for glue <- ["x", 5, {:runs, 1, 2, 3}, nil] do
        assert Localize.DateTime.parse("Dec 7, 2026, 2:30 PM", locale: :en, glue: glue) ==
                 {:ok, ~N[2026-12-07 14:30:00]}

        assert Localize.DateTime.Parser.parse("Dec 7, 2026, 2:30 PM", locale: :en, glue: glue) ==
                 {:ok, ~N[2026-12-07 14:30:00]}
      end
    end
  end
end
