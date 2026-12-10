defmodule Localize.IntervalMatrixTest do
  @moduledoc """
  Date, time and datetime intervals across `:fields`, `:format`, locales and
  the shapes of difference TR35 §Interval Formats distinguishes: none, a
  day, a month, a year boundary, a year, an hour on one side of noon, across
  noon, and a minute.

  Expected values come from ICU4J 73's `DateIntervalFormat` for Gregorian
  dates in UTC (`test/support/data/interval_icu_expected.tsv`), except where
  CLDR 49 has changed the locale data since ICU 73's CLDR 43, and where ICU
  adds a year to a selection of fields without one, or writes the date once
  beside two times no interval item is keyed by, neither of which TR35's
  algorithm does; those cases are checked here against the CLDR 49 patterns
  and TR35's steps themselves. Every case goes through `to_string/3` and
  `to_parts/3`, whose parts must join to the same string and carry a valid
  `:source`.

  """

  use ExUnit.Case, async: true

  @fixture Path.join([__DIR__, "..", "support", "data", "interval_icu_expected.tsv"])
  @sources [:start_range, :end_range, :shared]

  # The locale's interval fallback pattern, about its two dates: CLDR's
  # root has "{0} – {1}" with a thin space either side of the dash, which
  # `en`, `de` and `fr` inherit, and `ja` has "{0}～{1}".
  @fallback_separators %{en: " – ", de: " – ", fr: " – ", ja: "～"}

  defp fixture_rows do
    for line <- File.stream!(@fixture),
        line = String.trim_trailing(line, "\n"),
        line != "" and not String.starts_with?(line, "#"),
        [_locale, _kind, _format, _from, _to, _expected] = row <- [String.split(line, "\t")],
        do: row
  end

  # A selection of the month, or of the month and the day, writes no year,
  # and two dates of two years differ in it.
  defp year_not_written?([_locale, kind, _format, from, to, _expected]) do
    kind in ["month", "month_and_day"] and String.slice(from, 0, 4) != String.slice(to, 0, 4)
  end

  # Two times of one day at a format with seconds. No interval item of
  # CLDR's is keyed by seconds, so TR35's step 3.2 finds none for the time
  # fields and its step 8 writes both values whole; ICU writes the date
  # once.
  defp no_item_for_the_times?([_locale, kind, format, from, to, _expected]) do
    kind == "datetime" and format == "medium" and from != to and
      String.slice(from, 0, 10) == String.slice(to, 0, 10)
  end

  test "date and time intervals match ICU wherever it does as TR35 says" do
    mismatches =
      for [locale, kind, format, from, to, expected] = row <- fixture_rows(),
          not year_not_written?(row),
          not no_item_for_the_times?(row),
          mismatch <- [check_case(locale, kind, format, from, to, expected)],
          mismatch != nil,
          do: mismatch

    assert mismatches == [], report(mismatches)
  end

  # Where two dates differ in a year the selection does not write, ICU adds
  # the year: `month_and_day` from 30 December 2025 to 2 January 2026 is
  # "Dec 30, 2025 – Jan 2, 2026" there. TR35's algorithm adds nothing (user,
  # 2026-10-06). Two dates alike in every field of the pattern are "a
  # single date", and any other two, their greatest difference a year the
  # item has no pattern for, are written with "the fallback pattern": each
  # date as the same selection writes it alone, which the fixture's rows of
  # two equal dates hold to ICU, about the locale's separator.
  test "a selection without a year writes none for dates of two years, where ICU adds one" do
    rows = Enum.filter(fixture_rows(), &year_not_written?/1)
    assert Enum.count(rows) == 93

    for [locale, kind, format, from, to, icu] <- rows do
      locale = String.to_existing_atom(locale)
      options = [fields: String.to_existing_atom(kind), format: String.to_existing_atom(format)]
      options = Keyword.put(options, :locale, locale)
      {from, to} = {Date.from_iso8601!(from), Date.from_iso8601!(to)}

      {:ok, first} = Localize.Interval.to_string(from, from, options)
      {:ok, second} = Localize.Interval.to_string(to, to, options)
      separator = Map.fetch!(@fallback_separators, locale)

      expected =
        if first == second do
          first
        else
          first <> separator <> second
        end

      assert Localize.Interval.to_string(from, to, options) == {:ok, expected},
             "#{locale} #{kind} #{format} #{from}..#{to}"

      assert expected != icu
      refute String.contains?(expected, Integer.to_string(from.year))

      assert {:ok, parts} = Localize.Interval.to_parts(from, to, options)
      assert Enum.map_join(parts, & &1.value) == expected
    end
  end

  describe "data CLDR 49 changed since ICU 73" do
    # de.xml: the `yM` interval item is "M/y – M/y" for both a month and a
    # year difference, where CLDR 43 had "MM/y".
    test "de numeric year and month" do
      assert Localize.Interval.to_string(~D[2024-07-06], ~D[2024-08-09],
               fields: :year_and_month,
               format: :short,
               locale: :de
             ) == {:ok, "7/2024 – 8/2024"}

      # A month alone writes no year, and none is added: `de`'s `M` is
      # root's "L", written for each date around the fallback pattern.
      assert Localize.Interval.to_string(~D[2025-12-30], ~D[2026-01-02],
               fields: :month,
               format: :short,
               locale: :de
             ) == {:ok, "12 – 1"}
    end

    # de.xml: `h` and its interval item's `a` entry inherit root's "h a" and
    # "h a – h a"; CLDR 43 had "h 'Uhr' a".
    test "de 12-hour hours across noon" do
      assert Localize.Interval.to_string(~T[10:00:00], ~T[14:00:00], format: :h, locale: :de) ==
               {:ok, "10 AM – 2 PM"}
    end

    # fr.xml: `H` inherits root's "HH"; CLDR 43 had "HH 'h'". Two times in
    # the same hour differ in no field `H` displays, so they format as one.
    test "fr 24-hour hour within one hour" do
      assert Localize.Interval.to_string(~T[10:00:00], ~T[10:30:00], format: :H, locale: :fr) ==
               {:ok, "10"}
    end
  end

  describe "the rules TR35 and ICU apply" do
    # TR35's last step: `en`'s `MMMd` item has patterns for a day's and a
    # month's difference and none for a year's, so "format the start and end
    # datetime using the fallback pattern", each with the fields asked for,
    # "MMM d". ICU adds the year, taking `yMMMd`'s pattern for `MMMd`: "Dec
    # 30, 2025 – Jan 2, 2026". The same day of two years is one date to a
    # selection of the month and the day (step 4).
    test "an interval across a year boundary writes no year its fields do not have" do
      assert Localize.Interval.to_string(~D[2025-12-30], ~D[2026-01-02],
               fields: :month_and_day,
               locale: :en
             ) == {:ok, "Dec 30 – Jan 2"}

      assert Localize.Interval.to_string(~D[2024-07-06], ~D[2025-07-06],
               fields: :month_and_day,
               locale: :en
             ) == {:ok, "Jul 6"}

      assert Localize.Interval.to_string(~D[2025-12-30], ~D[2026-01-02],
               fields: :year_and_month,
               locale: :en
             ) == {:ok, "Dec 2025 – Jan 2026"}
    end

    # TR35 step 4: no difference in any field the pattern displays formats
    # a single value, with the requested fields.
    test "a difference the fields do not display formats a single value" do
      assert Localize.Interval.to_string(~D[2024-07-06], ~D[2024-07-09],
               fields: :year_and_month,
               locale: :en
             ) == {:ok, "Jul 2024"}

      assert Localize.Interval.to_string(~D[2024-07-06], ~D[2024-07-06],
               fields: :month_and_day,
               locale: :en
             ) == {:ok, "Jul 6"}
    end

    # CLDR's `hm` item has an `a` entry for a difference in the day period.
    test "times across noon take the day-period pattern" do
      assert Localize.Interval.to_string(~T[10:00:00], ~T[14:00:00], format: :hm, locale: :en) ==
               {:ok, "10:00 AM – 2:00 PM"}
    end

    # TR35 step 3.2: a same-day difference in the time fields shows the date
    # once, joined to the time interval by the date-time pattern of the
    # length TR35 picks from the date fields; fr's short pattern is "{1} {0}".
    test "a same-day datetime interval shows the date once" do
      assert Localize.Interval.to_string(~N[2024-07-06 10:00:00], ~N[2024-07-06 10:30:00],
               format: :short,
               locale: :en
             ) == {:ok, "7/6/24, 10:00 – 10:30 AM"}

      assert Localize.Interval.to_string(~N[2024-07-06 10:00:00], ~N[2024-07-06 10:30:00],
               format: :short,
               locale: :fr
             ) == {:ok, "06/07/2024 10:00 – 10:30"}
    end

    # TR35's step 3.2 has the time fields of a skeleton looked up as an
    # interval item, and no item of CLDR's has seconds: `en`'s time items
    # are `h`, `hm`, `hmv`, `hv`, `H`, `Hm`, `Hmv`, `Hv`, `Bh` and `Bhm`.
    # So nothing is synthesized for a difference in the time fields, and
    # the last step applies: "Otherwise, format the start and end datetime
    # using the fallback pattern", in which "{0} is replaced by the start
    # datetime, and {1} is replaced by the end datetime". Each is `en`'s
    # medium date "MMM d, y" and medium time "h:mm:ss a" in its medium
    # date-time pattern "{1}, {0}", about root's "{0} – {1}"; `fr`'s are
    # "d MMM y", "HH:mm:ss" and "{1}, {0}". ICU writes the date once: "Jul
    # 6, 2024, 10:00:00 AM – 10:30:00 AM".
    test "with seconds, which no interval item has, both values are written whole" do
      assert Localize.Interval.to_string(~N[2024-07-06 10:00:00], ~N[2024-07-06 14:00:00],
               format: :medium,
               locale: :en
             ) == {:ok, "Jul 6, 2024, 10:00:00 AM – Jul 6, 2024, 2:00:00 PM"}

      assert Localize.Interval.to_string(~N[2024-07-06 10:00:00], ~N[2024-07-06 10:30:00],
               format: :medium,
               locale: :en
             ) == {:ok, "Jul 6, 2024, 10:00:00 AM – Jul 6, 2024, 10:30:00 AM"}

      assert Localize.Interval.to_string(~N[2024-07-06 10:00:00], ~N[2024-07-06 10:30:00],
               format: :medium,
               locale: :fr
             ) == {:ok, "6 juil. 2024, 10:00:00 – 6 juil. 2024, 10:30:00"}
    end

    # The two rows of the fixture that ICU writes with the date once are
    # the ones held above, and no other.
    test "the fixture's rows of two times with seconds are the two held to TR35" do
      rows = Enum.filter(fixture_rows(), &no_item_for_the_times?/1)

      assert Enum.map(rows, fn [locale, _kind, _format, from, to, _icu] -> {locale, from, to} end) ==
               [
                 {"en", "2024-07-06T10:00:00", "2024-07-06T10:30:00"},
                 {"fr", "2024-07-06T10:00:00", "2024-07-06T10:30:00"}
               ]

      for [locale, _kind, _format, from, to, icu] <- rows do
        {from, to} = {NaiveDateTime.from_iso8601!(from), NaiveDateTime.from_iso8601!(to)}
        options = [format: :medium, locale: String.to_existing_atom(locale)]

        assert {:ok, written} = Localize.Interval.to_string(from, to, options)
        assert written != icu

        assert {:ok, parts} = Localize.Interval.to_parts(from, to, options)
        assert Enum.map_join(parts, & &1.value) == written
        assert Enum.all?(parts, &(&1.source in @sources))
      end
    end

    test "a difference only in seconds is an interval only where seconds show" do
      from = ~N[2024-07-06 10:00:00]
      to = ~N[2024-07-06 10:00:30]

      assert Localize.Interval.to_string(from, to, format: :medium, locale: :en) ==
               {:ok, "Jul 6, 2024, 10:00:00 AM – Jul 6, 2024, 10:00:30 AM"}

      assert Localize.Interval.to_string(from, to, format: :short, locale: :en) ==
               {:ok, "7/6/24, 10:00 AM"}
    end
  end

  describe "every pairing of endpoint shapes" do
    @endpoints [
      {:date, ~D[2024-07-06]},
      {:time, ~T[14:30:00]},
      {:naive_datetime, ~N[2024-07-06 14:30:00]},
      {:date_map, %{year: 2024, month: 7, day: 6}},
      {:time_map, %{hour: 14, minute: 30}},
      {:datetime_map, %{year: 2024, month: 7, day: 6, hour: 14, minute: 30, second: 0}},
      {:year_month_map, %{year: 2024, month: 7}},
      {nil, nil}
    ]

    test "never raise, and parts join to the string" do
      failures =
        for {from_kind, from} <- @endpoints,
            {to_kind, to} <- @endpoints,
            locale <- [:en, :ja],
            format <- [:short, :medium, :long, :full],
            failure <- [pairing_failure(from, to, locale, format)],
            failure != nil,
            do: {from_kind, to_kind, locale, format, failure}

      assert failures == [], inspect(Enum.take(failures, 20), pretty: true, limit: 12)
    end
  end

  defp check_case(locale, kind, format, from, to, expected) do
    locale = String.to_existing_atom(locale)
    format = String.to_existing_atom(format)

    {from, to, options} =
      case kind do
        "time" ->
          {Time.from_iso8601!(from), Time.from_iso8601!(to), [format: format, locale: locale]}

        "datetime" ->
          {NaiveDateTime.from_iso8601!(from), NaiveDateTime.from_iso8601!(to),
           [format: format, locale: locale]}

        fields ->
          {Date.from_iso8601!(from), Date.from_iso8601!(to),
           [fields: String.to_existing_atom(fields), format: format, locale: locale]}
      end

    string = Localize.Interval.to_string(from, to, options)
    parts = Localize.Interval.to_parts(from, to, options)

    cond do
      string != {:ok, expected} ->
        {locale, kind, format, from, to, expected, string}

      not match?({:ok, _parts}, parts) ->
        {locale, kind, format, from, to, expected, {:parts, parts}}

      Enum.map_join(elem(parts, 1), & &1.value) != expected ->
        {locale, kind, format, from, to, expected, {:parts_do_not_join, parts}}

      Enum.any?(elem(parts, 1), &(&1.source not in @sources)) ->
        {locale, kind, format, from, to, expected, {:bad_source, parts}}

      true ->
        nil
    end
  end

  defp pairing_failure(from, to, locale, format) do
    options = [format: format, locale: locale]

    string = Localize.Interval.to_string(from, to, options)
    parts = Localize.Interval.to_parts(from, to, options)

    case {string, parts} do
      {{:ok, value}, {:ok, parts}} ->
        if Enum.map_join(parts, & &1.value) == value do
          nil
        else
          {:parts_do_not_join, value}
        end

      {{:ok, _value}, {:error, _exception}} when is_nil(from) or is_nil(to) ->
        nil

      {{:error, %{__exception__: true} = error}, {:error, %{__exception__: true}}} ->
        # An error without a message raises here and fails the test.
        _message = Exception.message(error)
        nil

      other ->
        {:unexpected, other}
    end
  end

  defp report(mismatches) do
    lines =
      mismatches
      |> Enum.take(25)
      |> Enum.map_join("\n", fn {locale, kind, format, from, to, expected, actual} ->
        "  #{locale} #{kind} #{format} #{from}..#{to}: expected #{inspect(expected)}, " <>
          "got #{inspect(actual, printable_limit: 200, limit: 10)}"
      end)

    "#{length(mismatches)} mismatches\n#{lines}"
  end
end
