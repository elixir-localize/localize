defmodule Localize.DateTime.ParseNormalizationTest do
  @moduledoc """
  Covers the Unicode normalization form of the text the parse functions read.

  CLDR's names and patterns are in Normalization Form C. Text typed on some
  keyboards, and text from macOS file names and some databases, is in Form D:
  "août" with a combining circumflex. Each parse function reads either form,
  and a pattern given as a format is read in either form too.

  """

  use ExUnit.Case, async: true

  alias Localize.DateTime.Timezone

  @zone "heure d’été de l’Est nord-américain"

  defp nfd(text) do
    String.normalize(text, :nfd)
  end

  # Erlang/OTP before 28 takes a two-part vowel sign after its consonant apart
  # in Form C, so text given in Form C was no longer the text of CLDR's names.
  @two_part_vowel_locales [:bn, :or, :ta, :kn, :ml, :si, :te, :my]

  describe "text whose Form C composes within a grapheme cluster" do
    test "is left as it is given" do
      for locale <- @two_part_vowel_locales, format <- [:medium, :long, :full] do
        {:ok, text} = Localize.Date.to_string(~D[2024-10-21], locale: locale, format: format)
        assert Localize.DateTime.ParseOptions.nfc(text) == text, inspect({locale, format, text})
      end
    end

    test "reads as a date in either form" do
      for locale <- @two_part_vowel_locales, format <- [:medium, :long, :full] do
        {:ok, text} = Localize.Date.to_string(~D[2024-10-21], locale: locale, format: format)

        assert Localize.Date.parse(text, locale: locale) == {:ok, ~D[2024-10-21]},
               inspect({locale, format, text})

        assert Localize.Date.parse(nfd(text), locale: locale) == {:ok, ~D[2024-10-21]},
               inspect({locale, format, :nfd, text})
      end
    end

    test "is composed from its parts by the pass that makes up for the VM" do
      recompose = &Localize.DateTime.ParseOptions.recompose/1

      assert recompose.(<<0x0995::utf8, 0x09C7::utf8, 0x09BE::utf8>>) ==
               <<0x0995::utf8, 0x09CB::utf8>>

      assert recompose.(<<0x0B15::utf8, 0x0B47::utf8, 0x0B3E::utf8>>) ==
               <<0x0B15::utf8, 0x0B4B::utf8>>

      assert recompose.(<<0x1100::utf8, 0x1161::utf8, 0x11A8::utf8>>) == <<0xAC01::utf8>>
      assert recompose.("e\u0301") == "é"
    end

    test "is left apart where Unicode excludes the pair from composition" do
      excluded = <<0x09AF::utf8, 0x09BC::utf8>>

      assert Localize.DateTime.ParseOptions.recompose(excluded) == excluded
      assert Localize.DateTime.ParseOptions.nfc(<<0x09DF::utf8>>) == excluded
      assert Localize.DateTime.ParseOptions.recompose("4 août 2020") == "4 août 2020"
    end
  end

  describe "text in Normalization Form D" do
    test "is not the text in Form C" do
      refute nfd("4 août 2020") == "4 août 2020"
      refute nfd("2020년 8월 4일") == "2020년 8월 4일"
    end

    test "reads as a date" do
      assert Localize.Date.parse(nfd("4 août 2020"), locale: :fr) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse(nfd("4. März 2020"), locale: :de) == {:ok, ~D[2020-03-04]}
    end

    test "reads as a date written in Hangul jamo" do
      assert Localize.Date.parse(nfd("2020년 8월 4일"), locale: :ko) == {:ok, ~D[2020-08-04]}
    end

    test "reads as the fields of a partial date" do
      assert Localize.Date.parse(nfd("août 2020"), locale: :fr, as: :map) ==
               {:ok, %{calendar: Calendar.ISO, month: 8, year: 2020}}
    end

    test "reads as a time with a day period" do
      assert Localize.Time.parse(nfd("9:05 de l’après-midi"), locale: :fr) ==
               Localize.Time.parse("9:05 de l’après-midi", locale: :fr)

      assert {:ok, ~T[21:05:00]} = Localize.Time.parse(nfd("9:05 de l’après-midi"), locale: :fr)
    end

    test "reads as a date and time" do
      assert Localize.DateTime.parse(nfd("mardi 4 août 2020 à 14:30"), locale: :fr) ==
               {:ok, ~N[2020-08-04 14:30:00]}
    end

    test "reads as a date and time with a named zone" do
      text = "samedi 1 juillet 2023 à 10:05:00 " <> @zone

      assert {:ok, %DateTime{time_zone: "America/New_York", hour: 10}} =
               Localize.DateTime.parse(nfd(text), locale: :fr)
    end

    test "reads as an interval, as one text and as a pair" do
      range = Date.range(~D[2020-08-04], ~D[2020-08-10])

      assert Localize.Interval.parse(nfd("4–10 août 2020"), locale: :fr) == {:ok, range}

      assert Localize.Interval.parse({nfd("4 août 2020"), nfd("10 août 2020")}, locale: :fr) ==
               {:ok, range}
    end

    test "reads where the shape is not known" do
      assert Localize.DateTime.Parser.parse(nfd("4 août 2020"), locale: :fr) ==
               {:ok, ~D[2020-08-04]}
    end

    test "reads with a strftime format" do
      assert Localize.Date.strptime(nfd("4 août 2020"), "%d %B %Y", locale: :fr) ==
               {:ok, ~D[2020-08-04]}
    end

    test "reads as a time zone" do
      assert Timezone.parse_zone(nfd(@zone), locale: :fr) ==
               {:ok, {:zone, "America/New_York", :daylight}}

      assert {:ok, %DateTime{time_zone: "America/New_York"}} =
               Timezone.resolve(nfd(@zone), ~N[2023-07-01 10:05:00], locale: :fr)
    end
  end

  describe "a pattern in Normalization Form D" do
    test "reads text in either form" do
      for format <- ["d MMMM 'à' y", nfd("d MMMM 'à' y")],
          text <- ["4 août à 2020", nfd("4 août à 2020")] do
        assert Localize.Date.parse(text, locale: :fr, format: format) == {:ok, ~D[2020-08-04]}
      end
    end

    test "reads a time" do
      assert Localize.Time.parse("14 hé 30", locale: :fr, format: nfd("HH 'hé' mm")) ==
               {:ok, ~T[14:30:00]}
    end

    test "reads each half of a date and time" do
      assert Localize.DateTime.parse(nfd("4 août 2020 14:30"),
               locale: :fr,
               date_format: nfd("d MMMM y"),
               time_format: "HH:mm"
             ) == {:ok, ~N[2020-08-04 14:30:00]}
    end

    test "reads with a strftime format's literal text" do
      assert Localize.Date.strptime("4 août à 2020", nfd("%d %B à %Y"), locale: :fr) ==
               {:ok, ~D[2020-08-04]}
    end
  end

  describe "text that is refused" do
    test "is refused in either form" do
      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse(nfd("4 aoûtx 2020"), locale: :fr)

      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("4 aoûtx 2020", locale: :fr)
    end

    test "that is not UTF-8 is an invalid value" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Date.parse(<<255, 204, 130>>, locale: :fr)
    end

    test "is measured as it was given" do
      text = String.duplicate("é", 600)

      assert {:error, %Localize.DateTimeParseLengthError{input_length: 1_200}} =
               Localize.Date.parse(text, locale: :fr)
    end
  end
end
