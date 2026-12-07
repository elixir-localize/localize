defmodule Localize.DateTime.ParseDigitsTest do
  @moduledoc """
  Covers the digits the parse functions read a date and time in.

  TR35's Parsing Numbers has a parser accept any character with the decimal
  digit property, and `Localize.Number.Parser` reads a number so. The date
  and time parsers read only the digits of the locale's default number
  system and Latin ones: `hi`, which writes Latin digits by default, refused
  a date in Devanagari digits, and no locale read fullwidth digits. A
  decimal digit of any number system is read in any locale.

  """

  use ExUnit.Case, async: true

  # The first digit of some decimal number systems: Arabic-Indic, extended
  # Arabic-Indic, Devanagari, Bengali, Thai, Tibetan and fullwidth.
  @zeros [0x0660, 0x06F0, 0x0966, 0x09E6, 0x0E50, 0x0F20, 0xFF10]

  @locales [:en, :hi, :"ar-EG", :ja]

  # The text with its Latin digits written in the number system whose zero
  # is `zero`.
  defp in_digits(text, zero) do
    for <<character::utf8 <- text>>, into: "" do
      if character in ?0..?9 do
        <<character - ?0 + zero::utf8>>
      else
        <<character::utf8>>
      end
    end
  end

  describe "a decimal digit of any number system" do
    test "reads in a date, in any locale" do
      for zero <- @zeros, locale <- @locales do
        {:ok, text} = Localize.Date.to_string(~D[2020-08-04], locale: locale, format: :medium)
        {:ok, latin} = Localize.Date.parse(text, locale: locale)

        assert latin == ~D[2020-08-04]

        assert Localize.Date.parse(in_digits(text, zero), locale: locale) == {:ok, latin},
               "#{inspect(in_digits(text, zero))} in #{inspect(locale)}"
      end
    end

    test "reads in a locale that writes Latin digits by default" do
      assert Localize.Date.parse("४ अगस्त २०२०", locale: :hi) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse("٤ أغسطس ٢٠٢٠", locale: :ar) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse("８/４/２０２０", locale: :en) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse("２０２０年８月４日", locale: :ja) == {:ok, ~D[2020-08-04]}
    end

    test "reads beside the digits of other systems" do
      assert Localize.Date.parse("Aug ٤, 20२०", locale: :en) == {:ok, ~D[2020-08-04]}
    end

    test "reads in an ISO 8601 date, time and date and time" do
      for zero <- @zeros, locale <- @locales do
        assert Localize.Date.parse(in_digits("2020-08-04", zero), locale: locale) ==
                 {:ok, ~D[2020-08-04]}

        assert Localize.Date.parse(in_digits("2026-W25-2", zero), locale: locale) ==
                 {:ok, ~D[2026-06-16]}

        assert Localize.Time.parse(in_digits("T1430", zero), locale: locale) ==
                 {:ok, ~T[14:30:00]}

        assert Localize.DateTime.parse(in_digits("2020-08-04T14:30:00", zero), locale: locale) ==
                 {:ok, ~N[2020-08-04 14:30:00]}
      end
    end

    test "reads in a time" do
      assert Localize.Time.parse("２:３０ PM", locale: :en) == {:ok, ~T[14:30:00]}
      assert Localize.Time.parse("١٤:٣٠", locale: :de) == {:ok, ~T[14:30:00]}
    end

    test "reads in a date and time, its offset with it" do
      assert Localize.DateTime.parse("४ अगस्त २०२०, २:३० pm", locale: :hi) ==
               {:ok, ~N[2020-08-04 14:30:00]}

      assert {:ok, %DateTime{hour: 14, minute: 30, utc_offset: 19_800}} =
               Localize.DateTime.parse("Aug ٤, ٢٠٢٠, ٢:٣٠ PM GMT+٥:٣٠", locale: :en)
    end

    test "reads in an interval, as one text and as a pair" do
      range = Date.range(~D[2026-05-05], ~D[2026-05-10])

      assert Localize.Interval.parse("May ٥ – ١٠, ٢٠٢٦", locale: :en) == {:ok, range}
      assert Localize.Interval.parse("५–१० मई २०२६", locale: :hi) == {:ok, range}
      assert Localize.Interval.parse({"२०२६-०५-०५", "२०२६-०५-१०"}, locale: :en) == {:ok, range}
    end

    test "reads where the shape is not known" do
      assert Localize.DateTime.Parser.parse("४ अगस्त २०२०", locale: :hi) == {:ok, ~D[2020-08-04]}
    end

    test "reads as the fields of a map" do
      assert Localize.Date.parse("४/८/२०२०", locale: :hi, as: :map) ==
               {:ok, %{calendar: Calendar.ISO, year: 2020, month: 8, day: 4}}
    end

    test "reads a two-digit year in its century" do
      assert Localize.Date.parse("८/४/२०", locale: :en, reference_date: ~D[2026-01-01]) ==
               {:ok, ~D[2020-08-04]}
    end

    test "reads with a pattern and with a strftime format" do
      assert Localize.Date.parse("४-८-२०२०", locale: :en, format: "d-M-y") ==
               {:ok, ~D[2020-08-04]}

      assert Localize.Time.parse("१४h३०", locale: :en, format: "HH'h'mm") == {:ok, ~T[14:30:00]}

      assert Localize.Date.strptime("０４/０８/２０２０", "%d/%m/%Y", locale: :en) ==
               {:ok, ~D[2020-08-04]}
    end

    test "among a pattern's literal text matches the text's" do
      for format <- ["'٢'/d/M/y", "'2'/d/M/y"], text <- ["٢/4/8/2020", "2/4/8/2020"] do
        assert Localize.Date.parse(text, locale: :en, format: format) == {:ok, ~D[2020-08-04]}
      end
    end
  end

  describe "names a locale writes in digits" do
    test "read back in the locale's digits and in Latin ones" do
      for locale <- [:dz, :fa, :bn], format <- [:medium, :full] do
        {:ok, text} = Localize.Date.to_string(~D[2020-08-04], locale: locale, format: format)

        assert Localize.Date.parse(text, locale: locale) == {:ok, ~D[2020-08-04]},
               "#{inspect(text)} in #{inspect(locale)}"
      end
    end
  end

  describe "whether a locale's names hold digits, which is kept" do
    test "gives the same reading on each parse" do
      for locale <- [:dz, :fa, :en, :hi], _parse <- 1..3 do
        {:ok, text} = Localize.Date.to_string(~D[2020-08-04], locale: locale, format: :full)

        assert Localize.Date.parse(text, locale: locale) == {:ok, ~D[2020-08-04]}
      end
    end

    test "gives the same reading of an interval on each parse" do
      range = Date.range(~D[2026-05-05], ~D[2026-05-10])

      for locale <- [:fa, :en], _parse <- 1..2 do
        {:ok, text} =
          Localize.Interval.to_string(range.first, range.last, locale: locale, format: :long)

        assert Localize.Interval.parse(text, locale: locale) == {:ok, range}
      end
    end
  end

  describe "digits that are not decimal digits" do
    test "are numbers for a locale that writes its numbers in them" do
      assert Localize.Date.parse("二〇二〇年八月四日", locale: "zh-u-nu-hanidec") ==
               {:ok, ~D[2020-08-04]}
    end

    test "are no numbers for another locale" do
      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("二〇二〇年八月四日", locale: :ja)
    end

    test "are not read as Roman numerals or superscripts are not" do
      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("Aug Ⅳ, 2020", locale: :en)

      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("Aug ⁴, 2020", locale: :en)
    end
  end
end
