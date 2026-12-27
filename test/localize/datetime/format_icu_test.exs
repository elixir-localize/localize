if Localize.Nif.available?() do
  defmodule Localize.DateTime.FormatIcuTest do
    @moduledoc """
    Dates, times and datetimes formatted by Localize against the same formatted
    by ICU, at every standard format and at skeletons of every kind.

    ICU's generator matches a skeleton against the patterns of the standard
    formats too, and Localize against CLDR's `availableFormats` alone, as TR35
    describes (`guides/icu_divergences.md`). So ICU is given the locale's
    `availableFormats` and no others, and matches against the same patterns.
    """

    use ExUnit.Case, async: true

    alias Localize.DateTime.Format
    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    # None is at a month's end, where `W` is not ICU's by decision (the guide).
    @datetimes [
      ~U[2026-01-05 08:05:09Z],
      ~U[2026-06-15 14:30:00Z],
      ~U[2026-11-18 00:03:00Z],
      ~U[2026-09-02 12:00:00Z]
    ]

    @styles [:short, :medium, :long, :full]

    @date_skeletons ~w(
      d E Ed M Md MEd MMM MMMd MMMEd MMMM MMMMd MMMMEEEEd y yM yMd yMEd yMMM yMMMd
      yMMMEd yMMMM yMMMMd yMMMMEEEEd yyMMdd GyMMMd GyMd yQQQ yQQQQ MMMMW yw EEEE cccc
      LLLL QQQ GGGGy MMMMM yyyy
    )

    @time_skeletons ~w(
      H Hm Hms h hm hms j jm jms Bh Bhm Ehm EHm ms mmss HHmm hhmm m s jjmm
    )

    @datetime_skeletons ~w(
      yMMMdjm yMMMMEEEEdjm Mdhm MMMdHms yMdjm yMMMEdhm dHm Ejm
    )

    test "a standard format is written as ICU writes it, or for a reason CLDR gives" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&standard_cases/2)
      |> Icu.assert_explained([&utc_name?/1, &short_join?/1])
    end

    test "a skeleton is written as ICU writes it, or for a reason TR35 gives" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&skeleton_cases/2)
      |> Icu.assert_explained([
        &own_pattern?/1,
        &day_period?/1,
        &generator?/1,
        &short_join?/1
      ])
    end

    defp standard_cases(language_tag, id) do
      for datetime <- @datetimes, {kind, date, time} <- styles() do
        {{kind, {date, time}, datetime},
         ["style", gregorian(id), "#{date}", "#{time}", ms(datetime)],
         fn -> standard(kind, datetime, date, time, language_tag) end}
      end
    end

    defp styles do
      Enum.map(@styles, &{:date, &1, :none}) ++
        Enum.map(@styles, &{:time, :none, &1}) ++
        for(date <- @styles, time <- @styles, do: {:datetime, date, time})
    end

    defp standard(:date, datetime, date, _time, locale) do
      Localize.Date.to_string(DateTime.to_date(datetime), locale: locale, format: date)
    end

    defp standard(:time, datetime, _date, time, locale) do
      Localize.Time.to_string(datetime, locale: locale, format: time)
    end

    defp standard(:datetime, datetime, date, time, locale) do
      Localize.DateTime.to_string(datetime, locale: locale, date_format: date, time_format: time)
    end

    # The first request gives ICU the patterns the others are matched against.
    defp skeleton_cases(language_tag, id) do
      {:ok, available} = Format.available_formats(language_tag)

      patterns =
        Enum.map_join(available, "|", fn {skeleton, pattern} ->
          "#{skeleton}=#{Format.resolve_variant(pattern)}"
        end)

      skeletons =
        Enum.map(@date_skeletons, &{:date, &1}) ++
          Enum.map(@time_skeletons, &{:time, &1}) ++
          Enum.map(@datetime_skeletons, &{:datetime, &1})

      matched =
        for datetime <- @datetimes, {kind, skeleton} <- skeletons do
          {{kind, skeleton, datetime}, ["matched", gregorian(id), skeleton, ms(datetime)],
           fn -> formatted(kind, datetime, {:skeleton, skeleton}, language_tag) end}
        end

      [{:patterns, ["formats", gregorian(id), patterns], fn -> {:ok, ""} end} | matched]
    end

    defp formatted(:date, datetime, format, locale) do
      Localize.Date.to_string(DateTime.to_date(datetime), locale: locale, format: format)
    end

    defp formatted(:time, datetime, format, locale) do
      Localize.Time.to_string(datetime, locale: locale, format: format)
    end

    defp formatted(:datetime, datetime, format, locale) do
      Localize.DateTime.to_string(datetime, locale: locale, format: format)
    end

    # CLDR gives Etc/UTC no metazone, and its conformance data names it as the
    # GMT metazone does, "Greenwich Mean Time". ICU writes "Coordinated
    # Universal Time" where a locale names that. All but the name is the same.
    defp utc_name?(%{label: {_kind, {_date, :full}, datetime}, locale: language_tag} = difference) do
      {:ok, name} = Localize.Time.to_string(datetime, locale: language_tag, format: "zzzz")

      case String.split(difference.ours, name) do
        [before, rest] ->
          String.starts_with?(difference.icu, before) and String.ends_with?(difference.icu, rest)

        _not_once ->
          false
      end
    end

    defp utc_name?(_difference) do
      false
    end

    # CLDR's short date-time pattern for Mali is "{1}, {0}", as CLDR's JSON has
    # it. ICU's data has "{1} {0}".
    defp short_join?(%{locale: %{matched_locale_id: :"fr-ML"}, ours: ours, icu: icu}) do
      String.replace(ours, ", ", " ", global: false) == icu
    end

    defp short_join?(_difference) do
      false
    end

    # TR35: a requested skeleton found in `availableFormats` is that pattern.
    # `nb` writes `E` "cccccc" and `ie` `yMMMEd` with "EEEE", and ICU adjusts
    # both to the width of the skeleton, which is their own. A date joined to a
    # time is matched alone, so the time after it is ICU's.
    defp own_pattern?(%{label: {:datetime, skeleton, datetime}, ours: ours, icu: icu} = asked) do
      date_skeleton = String.replace(skeleton, ~r/[hHj]m.*\z/, "")

      case from_own_pattern(:date, datetime, date_skeleton, asked.locale) do
        {:ok, date} ->
          String.starts_with?(ours, date) and
            String.ends_with?(icu, String.replace_prefix(ours, date, ""))

        :none ->
          false
      end
    end

    defp own_pattern?(%{label: {kind, skeleton, datetime}, locale: language_tag, ours: ours}) do
      from_own_pattern(kind, datetime, skeleton, language_tag) == {:ok, ours}
    end

    defp from_own_pattern(kind, datetime, skeleton, language_tag) do
      {:ok, available} = Format.available_formats(language_tag)

      case Enum.find(available, fn {id, _pattern} -> Atom.to_string(id) == skeleton end) do
        {_id, pattern} ->
          formatted(kind, datetime, Format.resolve_variant(pattern), language_tag)

        nil ->
          :none
      end
    end

    # CLDR's Traditional Chinese pattern for `hm` is "Bh:mm", with the period of
    # the day. ICU writes am or pm in its place, since the skeleton names none.
    defp day_period?(%{label: {_kind, _skeleton, datetime}, locale: language_tag} = difference) do
      am_pm = period("a", datetime, language_tag)

      # Three minutes past midnight is "midnight" only to a pattern without
      # minutes.
      Enum.any?(["B", "B'|'mm"], fn pattern ->
        period = period(pattern, datetime, language_tag)
        String.replace(difference.ours, period, am_pm) == difference.icu
      end)
    end

    defp period(pattern, datetime, language_tag) do
      {:ok, formatted} = formatted(:time, datetime, pattern, language_tag)

      formatted
      |> String.split("|")
      |> hd()
    end

    # Where two formats are as close to the skeleton, ICU takes the first it
    # was given. Ours is the one ICU's own generator takes from the locale.
    defp generator?(%{label: {_kind, skeleton, datetime}, locale: language_tag, ours: ours}) do
      id = Localize.LanguageTag.to_string(language_tag)
      Icu.answers([["skeleton", gregorian(id), skeleton, ms(datetime)]]) == [{:ok, ours}]
    end

    defp gregorian(id) do
      id <> "-u-ca-gregory"
    end

    defp ms(datetime) do
      datetime
      |> DateTime.to_unix(:millisecond)
      |> Integer.to_string()
    end
  end
end
