defmodule Localize.DateTime.ParsePunctuationSpacingTest do
  @moduledoc """
  Covers the spaces beside the punctuation of a date.

  TR35's parsing has spaces "ignored (except to delimit the tokens of the
  input string)", and punctuation delimits without them. A space a pattern
  writes beside punctuation was required of the text, and one it does not
  write was refused: `en` did not read "Dec 7,2026", `cs` did not read
  "7.12.2026" nor `ko` "2026.12.7.", and `de` did not read "7. 12. 2026".

  """

  use ExUnit.Case, async: true

  @date ~D[2026-12-07]

  @locales [:en, :"en-GB", :de, :fr, :es, :it, :pt, :nl, :sv, :da, :fi, :pl, :cs, :hu] ++
             [:ru, :uk, :tr, :el, :he, :ar, :hi, :th, :ja, :ko, :zh, :vi]

  @dashes ["-", "‑", "–", "—", "−"]
  @spaces [" ", " ", " ", " ", "　"]

  defp mark?(grapheme) do
    grapheme not in @dashes and String.match?(grapheme, ~r/\A[\p{P}\p{S}]\z/u)
  end

  # The text with no space beside punctuation.
  defp compact(text) do
    runs =
      text
      |> String.graphemes()
      |> Enum.chunk_by(&(&1 in @spaces))

    [nil | runs]
    |> Enum.concat([nil])
    |> Enum.chunk_every(3, 1, :discard)
    |> Enum.map_join(&compact_run/1)
  end

  defp compact_run([before, [grapheme | _rest] = run, later]) do
    beside_a_mark? =
      (is_list(before) and mark?(List.last(before))) or (is_list(later) and mark?(hd(later)))

    if grapheme in @spaces and beside_a_mark? do
      ""
    else
      Enum.join(run)
    end
  end

  # The text with a space either side of each mark of its punctuation.
  defp spaced(text) do
    text
    |> String.graphemes()
    |> Enum.map_join(&spaced_grapheme/1)
    |> String.trim()
  end

  defp spaced_grapheme(grapheme) do
    if mark?(grapheme) do
      " " <> grapheme <> " "
    else
      grapheme
    end
  end

  defp read(text, options) do
    case Localize.Date.parse(text, options) do
      {:ok, date} -> date
      {:error, %exception{}} -> exception
    end
  end

  describe "a space the pattern writes beside punctuation" do
    test "may be left out after a comma" do
      for text <- ["Dec 7,2026", "December 7,2026", "Mon,Dec 7,2026", "Monday,December 7,2026"] do
        assert {text, read(text, locale: :en)} == {text, @date}
      end

      assert read("Dec 7,2026", locale: :en, format: "MMM d, y") == @date
      assert read("Mon,7 Dec 2026", locale: :en, format: "EEE, d MMM y") == @date
      assert read("Dec 7,26", locale: :en) == @date
    end

    test "may be left out after a period" do
      assert read("7.12.2026", locale: :cs) == @date
      assert read("2026.12.7.", locale: :ko) == @date
      assert read("7.Dezember 2026", locale: :de) == @date
      assert read("Montag,7.Dezember 2026", locale: :de) == @date
    end

    test "may be left out after the punctuation a name is written with" do
      assert read("7.Dez.2026", locale: :de) == @date
      assert read("2026.dec.7.", locale: :hu) == @date
      assert read("7 дек.2026 г.", locale: :ru) == @date
    end

    test "may come before the punctuation as well as after it" do
      assert read("Dec 7 , 2026", locale: :en) == @date
      assert read("Dec 7 ,2026", locale: :en) == @date
      assert read("7 . Dezember 2026", locale: :de) == @date
      assert read("Mon , 7 Dec 2026", locale: :en, format: "EEE, d MMM y") == @date
    end

    test "still reads as the pattern writes it, and with its comma left out" do
      assert read("Dec 7, 2026", locale: :en) == @date
      assert read("Dec 7 2026", locale: :en) == @date
      assert read("7. Dezember 2026", locale: :de) == @date
      assert read("2026. 12. 7.", locale: :ko) == @date
    end
  end

  describe "a space the pattern does not write" do
    test "may be put beside punctuation" do
      assert read("12 / 7 / 2026", locale: :en) == @date
      assert read("12/ 7/ 2026", locale: :en) == @date
      assert read("7. 12. 2026", locale: :de) == @date
      assert read("7 / 12 / 2026", locale: :en, format: "d/M/y") == @date
    end
  end

  describe "a space that sets two fields apart" do
    # Two numbers, and two words, are one without a space between them.
    test "is still needed where no punctuation does" do
      assert read("Dec 72026", locale: :en) == Localize.DateParseError
      assert read("127 2026", locale: :en, format: "M d y") == Localize.DateParseError
      assert read("MonDec 7 2026", locale: :en, format: "EEE MMM d y") == Localize.DateParseError
      assert read("7dediciembrede2026", locale: :es) == Localize.DateParseError
      assert read("7 Dezember 2026", locale: :de) == Localize.DateParseError
    end

    # `en-ZW`'s "dd MMM,y" has a comma and no space: with the comma left
    # out, "May 2019" read as the 20th of May 2019.
    test "is not made of a comma that is a pattern's only separator" do
      assert read("20 May,2019", locale: :"en-ZW") == ~D[2019-05-20]
      assert read("20 May, 2019", locale: :"en-ZW") == ~D[2019-05-20]
      assert read("May 2019", locale: :"en-ZW") == Localize.DateParseError
    end
  end

  describe "a dash" do
    # A dash with spaces about it joins the two dates of an interval.
    test "is read as a date's separator with no spaces about it" do
      assert read("12-7-2026", locale: :en) == @date
      assert read("12 - 7 - 2026", locale: :en) == Localize.DateParseError
      assert read("2026 - 12 - 07", locale: :en) == Localize.DateParseError
      assert read("5/6 - 7", locale: :en) == Localize.DateParseError
    end

    test "with spaces about it joins two dates" do
      assert Localize.Interval.parse("5/6 - 7/8", locale: :en, reference_date: ~D[2026-01-01]) ==
               {:ok, Date.range(~D[2026-05-06], ~D[2026-07-08])}

      assert Localize.Interval.parse("12 / 7 / 2026 - 12 / 10 / 2026", locale: :en) ==
               {:ok, Date.range(@date, ~D[2026-12-10])}

      assert {:error, %Localize.DateRangeParseError{}} =
               Localize.Interval.parse("5 - 10", locale: :en, reference_date: ~D[2026-01-01])
    end
  end

  describe "what each locale writes" do
    test "reads with no space beside its punctuation" do
      for locale <- @locales, format <- [:short, :medium, :long, :full] do
        {:ok, text} = Localize.Date.to_string(@date, locale: locale, format: format)
        compact = compact(text)

        assert {locale, format, compact, read(compact, locale: locale)} ==
                 {locale, format, compact, @date}
      end
    end

    # A name may be written with punctuation of its own, "Dez." or "d’",
    # which no writer sets apart from it, so the names of the longer formats
    # are left as they are and only their commas are spaced.
    test "reads with a space either side of its punctuation" do
      for locale <- @locales, format <- [:short, :medium, :long, :full] do
        {:ok, text} = Localize.Date.to_string(@date, locale: locale, format: format)

        spaced =
          if format == :short do
            spaced(text)
          else
            String.replace(text, ",", " , ")
          end

        assert {locale, format, spaced, read(spaced, locale: locale)} ==
                 {locale, format, spaced, @date}
      end
    end
  end

  describe "intervals" do
    test "read with no space beside the punctuation of their dates" do
      range = Date.range(@date, ~D[2026-12-10])

      assert Localize.Interval.parse("Dec 7,2026 – Dec 10,2026", locale: :en) == {:ok, range}
      assert Localize.Interval.parse("Dec 7–10,2026", locale: :en) == {:ok, range}
      assert Localize.Interval.parse("7.12.2026 – 10.12.2026", locale: :cs) == {:ok, range}
      assert Localize.Interval.parse("7. – 10. 12. 2026", locale: :cs) == {:ok, range}
    end
  end

  describe "a date and time" do
    test "are joined by the locale's punctuation with no space beside it" do
      datetime = ~N[2026-12-07 14:30:00]

      assert Localize.DateTime.parse("Dec 7, 2026,2:30 PM", locale: :en) == {:ok, datetime}
      assert Localize.DateTime.parse("Dec 7,2026,2:30 PM", locale: :en) == {:ok, datetime}
      assert Localize.DateTime.parse("Dec 7, 2026 , 2:30 PM", locale: :en) == {:ok, datetime}
      assert Localize.DateTime.parse("Dec 7, 2026, 2:30 PM", locale: :en) == {:ok, datetime}
      assert Localize.DateTime.parse("7.12.2026 14:30", locale: :cs) == {:ok, datetime}
    end

    test "read with a pattern whose punctuation the text writes without spaces" do
      datetime = ~N[2026-12-07 14:30:00]

      assert Localize.DateTime.parse("Mon,7 Dec,14:30,2026",
               locale: :en,
               format: "EEE, d MMM, HH:mm, y"
             ) == {:ok, datetime}

      assert Localize.DateTime.parse("Mon,7 Dec 2026,14:30",
               locale: :en,
               format: "EEE, d MMM y, HH:mm"
             ) == {:ok, datetime}
    end
  end
end
