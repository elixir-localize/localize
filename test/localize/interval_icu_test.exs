if Localize.Nif.available?() do
  defmodule Localize.IntervalIcuTest do
    @moduledoc """
    Intervals of dates, times and datetimes formatted by Localize against the
    same formatted by ICU's `DateIntervalFormat`, for skeletons of every kind and
    ends that part at every field.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @intervals [
      {~N[2026-01-05 08:05:00], ~N[2026-01-05 08:05:00]},
      {~N[2026-01-05 08:05:00], ~N[2026-01-05 08:45:00]},
      {~N[2026-01-05 08:05:00], ~N[2026-01-05 10:30:00]},
      {~N[2026-01-05 08:05:00], ~N[2026-01-05 14:30:00]},
      {~N[2026-01-05 08:05:00], ~N[2026-01-09 14:30:00]},
      {~N[2026-01-05 08:05:00], ~N[2026-03-09 14:30:00]},
      {~N[2026-11-28 14:30:00], ~N[2027-02-03 08:05:00]}
    ]

    @date_skeletons ~w(
      d M Md MEd MMM MMMd MMMEd MMMM MMMMd MMMMEd y yM yMd yMEd yMMM yMMMd yMMMEd
      yMMMM yMMMMd yMMMMEEEEd GyMMMd
    )

    @time_skeletons ~w(H Hm h hm j jm Bhm)

    @datetime_skeletons ~w(yMMMdjm MMMdHm yMdhm yMMMEdHm)

    test "an interval is written as ICU writes it, or for a reason TR35 gives" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([
        &two_in_full?/1,
        &one_date?/1,
        &date_time_join?/1,
        &names_at_width?/1
      ])
    end

    defp cases(language_tag, id) do
      for {from, to} <- @intervals, {kind, skeleton} <- skeletons(from, to) do
        {{kind, skeleton, from, to},
         ["interval", id <> "-u-ca-gregory", skeleton, ms(from), ms(to)],
         fn -> interval(kind, from, to, skeleton, language_tag) end}
      end
    end

    # A time alone has no day to end on, so times are of one day.
    defp skeletons(from, to) do
      dates = Enum.map(@date_skeletons, &{:date, &1})
      datetimes = Enum.map(@datetime_skeletons, &{:datetime, &1})

      if NaiveDateTime.to_date(from) == NaiveDateTime.to_date(to) do
        dates ++ Enum.map(@time_skeletons, &{:time, &1}) ++ datetimes
      else
        dates ++ datetimes
      end
    end

    defp interval(kind, from, to, skeleton, locale) do
      options = [locale: locale, format: {:skeleton, skeleton}]
      Localize.Interval.to_string(value(kind, from), value(kind, to), options)
    end

    # TR35 looks up the greatest difference among the fields of the pattern,
    # and where there is no item for it writes both about the fallback pattern,
    # each with the fields asked for. ICU adds the larger fields that differ:
    # 28 November to 3 February at `d` is "2026-11-28 – 2027-02-03".
    defp two_in_full?(%{label: {kind, skeleton, from, to}, locale: language_tag, ours: ours}) do
      {:ok, fallback} =
        Localize.Locale.get(language_tag, [
          :dates,
          :calendars,
          :gregorian,
          :interval_formats,
          :interval_format_fallback
        ])

      both = Enum.map([from, to], &single(kind, &1, skeleton, language_tag))

      both
      |> Localize.Substitution.substitute(fallback)
      |> IO.iodata_to_binary() == ours
    end

    # TR35: "If there is no difference among any of the fields in the pattern,
    # format a single date". January 2026 to January 2027 at `MMM` is "Jan".
    defp one_date?(%{label: {kind, skeleton, from, to}, locale: language_tag, ours: ours}) do
      Enum.map([from, to], &single(kind, &1, skeleton, language_tag)) == [ours, ours]
    end

    # TR35 joins a date to its times by the date-time pattern for the fields
    # asked for, which for a numeric date is the short one. ICU always takes the
    # medium one.
    defp date_time_join?(%{label: {:datetime, skeleton, from, to}} = difference) do
      %{locale: language_tag, ours: ours, icu: icu} = difference
      [date, time] = Regex.run(~r/\A(.*d)([hH]m)\z/, skeleton, capture: :all_but_first)
      date = single(:date, from, date, language_tag)
      {:ok, times} = interval(:time, from, to, time, language_tag)

      joined =
        Enum.map([:short, :medium], fn length ->
          {:ok, pattern} =
            Localize.Locale.get(language_tag, [
              :dates,
              :calendars,
              :gregorian,
              :date_time_formats,
              length
            ])

          pattern
          |> Localize.DateTime.Format.resolve_variant()
          |> String.replace("{1}", date)
          |> String.replace("{0}", times)
        end)

      joined == [ours, icu]
    end

    defp date_time_join?(_difference) do
      false
    end

    # TR35 gives an item's fields the lengths of the skeleton asked for, as it
    # does for a single date. ICU leaves the month Mongolian writes as a Roman
    # numeral, and the weekday Russian writes in short, at the item's own.
    # Interlingue's pattern for `yMMMEd` has the weekday in full, which ICU
    # shortens and Localize leaves as CLDR has it.
    defp names_at_width?(%{label: {_kind, _skeleton, from, to}} = difference) do
      %{locale: language_tag, ours: ours, icu: icu} = difference

      Enum.any?([{"MMMM", "MMMMM"}, {"EEEE", "ccc"}], fn {wide, own} ->
        Enum.reduce([from, to], ours, fn value, text ->
          [wide_name, own_name] = Enum.map([wide, own], &name(value, &1, language_tag))
          String.replace(text, wide_name, own_name, global: false)
        end) == icu
      end)
    end

    defp name(value, pattern, locale) do
      {:ok, name} =
        Localize.Date.to_string(NaiveDateTime.to_date(value), locale: locale, format: pattern)

      name
    end

    # `style: :default` is the standard join, which an interval takes.
    defp single(kind, value, skeleton, locale) do
      format = {:skeleton, skeleton}

      {:ok, formatted} =
        case kind do
          :date ->
            Localize.Date.to_string(value(:date, value), locale: locale, format: format)

          :time ->
            Localize.Time.to_string(value(:time, value), locale: locale, format: format)

          :datetime ->
            Localize.DateTime.to_string(value, locale: locale, format: format, style: :default)
        end

      formatted
    end

    defp value(:date, datetime) do
      NaiveDateTime.to_date(datetime)
    end

    defp value(:time, datetime) do
      NaiveDateTime.to_time(datetime)
    end

    defp value(:datetime, datetime) do
      datetime
    end

    defp ms(datetime) do
      datetime
      |> DateTime.from_naive!("Etc/UTC")
      |> DateTime.to_unix(:millisecond)
      |> Integer.to_string()
    end
  end
end
