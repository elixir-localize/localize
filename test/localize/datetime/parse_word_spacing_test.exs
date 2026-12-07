defmodule Localize.DateTime.ParseWordSpacingTest do
  @moduledoc """
  Covers the spaces between the numbers and the words of a date and time.

  TR35's parsing has spaces "ignored (except to delimit the tokens of the
  input string)". A number and a word are two tokens with a space between
  them or with none, so the space a pattern writes there may be left out,
  and one it does not write may be put in: `ru` did not read "7 дек.
  2026г.", `ko` did not read "2026년12월7일", `en` did not read "7Dec2026",
  and `ja` did not read "2026年 12月 7日" nor "2026年12月7日14:30".

  """

  use ExUnit.Case, async: true

  @date ~D[2026-12-07]
  @time ~T[14:30:00]
  @datetime ~N[2026-12-07 14:30:00]

  @locales [:en, :"en-GB", :de, :fr, :es, :it, :pt, :nl, :sv, :da, :fi, :pl, :cs, :hu] ++
             [:ru, :uk, :tr, :el, :he, :ar, :hi, :th, :ja, :ko, :zh, :vi, :bs, :mk]

  @space "[ \\x{00A0}\\x{2009}\\x{202F}\\x{3000}]+"

  # The text with no space between a number and a word.
  defp unspaced(text) do
    text
    |> String.replace(Regex.compile!("(?<=\\p{Nd})" <> @space <> "(?=\\p{L})", "u"), "")
    |> String.replace(Regex.compile!("(?<=[\\p{L}\\p{M}])" <> @space <> "(?=\\p{Nd})", "u"), "")
  end

  # The text with a space wherever a number meets a word.
  defp spaced(text) do
    text
    |> String.replace(~r/(?<=\p{Nd})(?=\p{L})/u, " ")
    |> String.replace(~r/(?<=[\p{L}\p{M}])(?=\p{Nd})/u, " ")
  end

  defp read(module, text, options) do
    case module.parse(text, options) do
      {:ok, value} -> value
      {:error, %exception{}} -> exception
    end
  end

  defp date(text, options) do
    read(Localize.Date, text, options)
  end

  describe "a space the pattern writes between a number and a word" do
    test "may be left out of a date" do
      assert date("7 дек. 2026г.", locale: :ru) == @date
      assert date("7 декабря2026 г.", locale: :ru) == @date
      assert date("2026년12월7일", locale: :ko) == @date
      assert date("7de diciembre de2026", locale: :es) == @date
      assert date("7décembre 2026", locale: :fr) == @date
      assert date("7.Dezember2026", locale: :de) == @date
      assert date("7ธันวาคม2026", locale: :th) == @date
      assert date("7दिसंबर2026", locale: :hi) == @date
      assert date("7בדצמבר 2026", locale: :he) == @date
    end

    test "may be left out between a field and a name" do
      for text <- ["7Dec2026", "07DEC2026", "Dec7, 2026", "Dec7,2026", "December7 2026"] do
        assert {text, date(text, locale: :en)} == {text, @date}
      end

      assert date("Dec 7 2026AD", locale: :en) == @date
      assert date("7Dec2026", locale: :en, format: "d MMM y") == @date
      assert date("Mon7Dec2026", locale: :en, format: "EEE d MMM y") == @date
    end

    test "is still needed between two numbers and between two words" do
      assert date("Dec 72026", locale: :en) == Localize.DateParseError
      assert date("127 2026", locale: :en, format: "M d y") == Localize.DateParseError
      assert date("MonDec 7 2026", locale: :en, format: "EEE MMM d y") == Localize.DateParseError
      assert date("7 dediciembre de 2026", locale: :es) == Localize.DateParseError
      assert date("7dediciembrede2026", locale: :es) == Localize.DateParseError
    end
  end

  describe "a space the pattern does not write" do
    test "may be put between a field and a word of a date" do
      assert date("2026年 12月 7日", locale: :ja) == @date
      assert date("2026 年 12 月 7 日", locale: :ja) == @date
      assert date("2026年12月7日 月曜日", locale: :ja) == @date
      assert date("2026年 12月 7日", locale: :zh) == @date
      assert date("2026年12月7日 星期一", locale: :zh) == @date
      assert date("2026 年 12 月 7 日", locale: :ja, format: "y年M月d日") == @date
    end

    test "may be put between the fields of a time, and a field and a word" do
      assert read(Localize.Time, "午後 2:30", locale: :ja) == @time
      assert read(Localize.Time, "下午 2:30", locale: :zh) == @time
      assert read(Localize.Time, "14時 30分", locale: :ja, format: "H時mm分") == @time
      assert read(Localize.Time, "14 時 30 分", locale: :ja, format: "H時mm分") == @time
    end

    test "leaves a time written as the pattern has it as it was" do
      assert read(Localize.Time, "2:30 PM", locale: :en) == @time
      assert read(Localize.Time, "2:30PM", locale: :en) == @time
      assert read(Localize.Time, "午後2:30", locale: :ja) == @time
      assert read(Localize.Time, "2:30 PMGMT", locale: :en) == Localize.TimeParseError
    end
  end

  describe "a date and a time" do
    test "are joined with no space where a number meets a word" do
      assert read(Localize.DateTime, "2026年12月7日14:30", locale: :ja) == @datetime
      assert read(Localize.DateTime, "2026年12月7日14:30", locale: :zh) == @datetime
      assert read(Localize.DateTime, "2026년12월7일 오후2:30", locale: :ko) == @datetime
      assert read(Localize.DateTime, "7Dec2026 14:30", locale: :en) == @datetime
      assert read(Localize.DateTime, "7 дек. 2026г., 14:30", locale: :ru) == @datetime
    end

    test "are joined by a word with no space beside its numbers" do
      assert read(Localize.DateTime, "7.12.2026klo14.30", locale: :fi) == @datetime
      assert read(Localize.DateTime, "7.12.2026 klo14.30", locale: :fi) == @datetime
      assert read(Localize.DateTime, "Dec 7, 2026at2:30 PM", locale: :en) == @datetime
      assert read(Localize.DateTime, "Dec 7, 2026 at2:30 PM", locale: :en) == @datetime
      assert read(Localize.DateTime, "7 décembre 2026à14:30", locale: :fr) == @datetime
      assert read(Localize.DateTime, "7. 12. 2026. u14:30", locale: :bs) == @datetime
    end

    # "at" is in "Saturday", with a letter either side of it.
    test "are not cut at a joining word inside another word" do
      assert read(Localize.DateTime, "Saturday, Dec 5, 2026 2:30 PM", locale: :en) ==
               ~N[2026-12-05 14:30:00]

      assert read(Localize.DateTime, "Saturday 2:30 PM", locale: :en) ==
               Localize.DateTimeParseError
    end

    # Text with ISO 8601's `T` is ISO 8601's, which joins no time to a week
    # with no day or to a month.
    test "are not cut before ISO 8601's time designator" do
      for text <- ["2026-W25T10:30:45", "2026-06T10:30:45", "2026T10:30"] do
        assert {text, read(Localize.DateTime, text, locale: :en)} ==
                 {text, Localize.DateTimeParseError}
      end
    end

    test "that may be cut in a great many places are read or refused, not searched at length" do
      for text <- [String.duplicate("1a", 512), String.duplicate("1at", 341)],
          locale <- [:en, :ja] do
        assert read(Localize.DateTime, text, locale: locale) == Localize.DateTimeParseError
      end
    end
  end

  describe "intervals" do
    test "read with no space between the numbers and the words of their dates" do
      range = Date.range(@date, ~D[2026-12-10])

      assert Localize.Interval.parse("7 – 10 дек. 2026г.", locale: :ru) == {:ok, range}
      assert Localize.Interval.parse("7Dec2026 – 10Dec2026", locale: :en) == {:ok, range}
      assert Localize.Interval.parse("Dec7 – 10, 2026", locale: :en) == {:ok, range}
      assert Localize.Interval.parse("2026年 12月 7日～10日", locale: :ja) == {:ok, range}
    end
  end

  describe "what each locale writes" do
    # A name may itself be a word and a number with a space between them,
    # as `vi`'s month "thg 12" is. It is one token, written as it is.
    test "reads with no space between its numbers and its words" do
      for locale <- @locales -- [:vi],
          {module, value, formats} <- [
            {Localize.Date, @date, [:short, :medium, :long, :full]},
            {Localize.Time, @time, [:short, :medium]},
            {Localize.DateTime, @datetime, [:short, :medium]}
          ],
          format <- formats do
        {:ok, text} = module.to_string(value, locale: locale, format: format)
        unspaced = unspaced(text)

        assert {locale, format, unspaced, read(module, unspaced, locale: locale)} ==
                 {locale, format, unspaced, value}
      end
    end

    # A name may itself be a number and a word with no space between them,
    # as `ko`'s month "12월" is. It is one token, which no writer sets a
    # space in, so a time, whose names are words alone, is what is spaced
    # here.
    test "reads a time with a space wherever a number meets a word" do
      for locale <- @locales, format <- [:short, :medium] do
        {:ok, text} = Localize.Time.to_string(@time, locale: locale, format: format)
        spaced = spaced(text)

        assert {locale, format, spaced, read(Localize.Time, spaced, locale: locale)} ==
                 {locale, format, spaced, @time}
      end
    end
  end
end
