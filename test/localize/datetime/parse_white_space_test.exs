defmodule Localize.DateTime.ParseWhiteSpaceTest do
  @moduledoc """
  Covers the white space the parse functions read between the fields of a
  date and time.

  A run of ASCII white space, and a tab or a newline on its own, is read as
  one space, in the text and in a pattern given as a format. A single tab
  between a date and a time, as a tab-separated export writes them, was
  refused, and a pattern written with two spaces matched no text at all,
  since the text's two spaces were read as one and the pattern's were not.

  """

  use ExUnit.Case, async: true

  @white_space ["\t", "\n", "\r\n", "\v", "\f", "  ", " \t", "\t\t", "\t \n"]

  describe "white space in the text" do
    test "between an ISO 8601 date and its time is a space" do
      for white_space <- @white_space do
        text = "2018-07-31" <> white_space <> "06:44:39"

        assert Localize.DateTime.parse(text, locale: :en) == {:ok, ~N[2018-07-31 06:44:39]}
        assert Localize.DateTime.Parser.parse(text, locale: :en) == {:ok, ~N[2018-07-31 06:44:39]}
      end
    end

    test "between the fields of a date is a space" do
      for white_space <- @white_space do
        text = "Jul" <> white_space <> "31," <> white_space <> "2018"

        assert Localize.Date.parse(text, locale: :en) == {:ok, ~D[2018-07-31]}
      end
    end

    test "between a time and its day period is a space" do
      for white_space <- @white_space do
        assert Localize.Time.parse("6:44" <> white_space <> "AM", locale: :en) ==
                 {:ok, ~T[06:44:00]}
      end
    end

    test "between a locale's date and its time is a space" do
      assert Localize.DateTime.parse("Jul 31, 2018,\t6:44 AM", locale: :en) ==
               {:ok, ~N[2018-07-31 06:44:00]}
    end

    test "before a zone is a space" do
      assert Localize.DateTime.parse("2018-07-31 06:44:39\tUTC", locale: :en) ==
               {:ok, ~U[2018-07-31 06:44:39Z]}
    end

    test "in an interval is a space, in one text and in a pair" do
      range = Date.range(~D[2026-05-05], ~D[2026-05-10])

      assert Localize.Interval.parse("May 5\t–\tMay 10, 2026", locale: :en) == {:ok, range}

      assert Localize.Interval.parse({"May\t5, 2026", "May\n10, 2026"}, locale: :en) ==
               {:ok, range}
    end

    test "at either end is ignored" do
      assert Localize.Date.parse("\tJul 31, 2018\r\n", locale: :en) == {:ok, ~D[2018-07-31]}
    end

    test "that a locale writes as a no-break space still reads" do
      assert Localize.DateTime.parse("4 août 2020 à 14:30", locale: :fr) ==
               {:ok, ~N[2020-08-04 14:30:00]}

      assert Localize.Time.parse("9:30 p. m.", locale: :es) == {:ok, ~T[21:30:00]}
    end

    test "is not read where the text has none" do
      assert {:error, %Localize.DateParseError{}} = Localize.Date.parse("Jul\t\t", locale: :en)
      assert {:error, %Localize.TimeParseError{}} = Localize.Time.parse("\t\n", locale: :en)
    end
  end

  describe "white space in a pattern" do
    test "matches the text's, whichever characters either is written with" do
      for pattern_space <- [" " | @white_space], text_space <- [" " | @white_space] do
        format = "dd" <> pattern_space <> "MM" <> pattern_space <> "y"
        text = "31" <> text_space <> "07" <> text_space <> "2018"

        assert Localize.Date.parse(text, locale: :en, format: format) == {:ok, ~D[2018-07-31]},
               "#{inspect(text)} with #{inspect(format)}"
      end
    end

    test "matches in a time" do
      for pattern_space <- [" " | @white_space], text_space <- [" " | @white_space] do
        format = "HH" <> pattern_space <> "mm"
        text = "06" <> text_space <> "44"

        assert Localize.Time.parse(text, locale: :en, format: format) == {:ok, ~T[06:44:00]},
               "#{inspect(text)} with #{inspect(format)}"
      end
    end

    test "matches between the date and the time of a date and time" do
      for pattern_space <- [" " | @white_space], text_space <- [" " | @white_space] do
        format = "y-MM-dd" <> pattern_space <> "HH:mm"
        text = "2018-07-31" <> text_space <> "06:44"

        assert Localize.DateTime.parse(text, locale: :en, format: format) ==
                 {:ok, ~N[2018-07-31 06:44:00]},
               "#{inspect(text)} with #{inspect(format)}"
      end
    end

    test "matches in each half's format" do
      assert Localize.DateTime.parse("31\t07\t2018 06  44",
               locale: :en,
               date_format: "dd  MM  y",
               time_format: "HH\tmm"
             ) == {:ok, ~N[2018-07-31 06:44:00]}
    end

    test "does not match text that runs its fields together" do
      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("31072018", locale: :en, format: "dd\tMM\ty")
    end
  end
end
