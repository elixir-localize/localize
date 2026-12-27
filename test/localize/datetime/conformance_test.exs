defmodule Localize.DateTime.ConformanceTest do
  @moduledoc """
  Data-driven conformance tests for date/time formatting using
  CLDR test data from `test/support/data/date_time_formatting.json`.

  These tests compare Localize formatting output against the expected
  results defined by the Unicode CLDR standard.

  Adapted from DateTime.CldrUnitTest in ex_cldr_dates_times.
  """

  use ExUnit.Case, async: true

  # Localize has no calendar but `Calendar.ISO`, so these answer as
  # Calendrical's do for the dates in the data.
  defmodule Buddhist do
    @moduledoc false
    use Localize.Test.StandInCalendar

    def cldr_calendar_type do
      :buddhist
    end

    def calendar_year(year, _month, _day) do
      year + 543
    end

    def year_of_era(year, _month, _day) do
      {year + 543, 0}
    end
  end

  defmodule Japanese do
    @moduledoc false
    use Localize.Test.StandInCalendar

    def cldr_calendar_type do
      :japanese
    end

    # Reiwa began on 2019-05-01 and Heisei on 1989-01-08.
    def year_of_era(year, month, day) do
      if {year, month, day} >= {2019, 5, 1} do
        {year - 2018, 236}
      else
        {year - 1988, 235}
      end
    end

    def calendar_year(year, month, day) do
      {year_of_era, _era} = year_of_era(year, month, day)
      year_of_era
    end
  end

  # The fixture leaves a calendar type it has no atom for as text.
  @calendars %{
    :gregorian => Calendar.ISO,
    :buddhist => Buddhist,
    :japanese => Japanese,
    "islamic-civil" => Localize.Test.TabularIslamicCalendar
  }

  # Three things made every Gregorian case pass, each of which had been
  # standing in for the others:
  #
  #   * The datetime wrapper defaults to TR35's `atTime` pattern, as CLDR 48
  #     specified.
  #
  #   * The date/time split path adjusts the matched patterns' field widths.
  #     It did not, so a requested zone symbol was silently replaced by
  #     whichever the matched format carried — `:MMMMdjmsO` matched `hmsv`
  #     and rendered "GMT" where `O` gives "GMT+0".
  #
  #   * `:tz` is a test dependency, so `Australia/Adelaide` resolves to a
  #     real offset and daylight flag. Fifteen cases needed it; without a
  #     timezone database `DateTime.shift_zone/2` fails and the fixture's
  #     input silently arrives as UTC.
  #
  # In nine cases CLDR's generator writes the abbreviated day period of `th`
  # as "ก่อนเที่ยง" and "หลังเที่ยง", its names in the wide form. CLDR's data
  # has "AM" and "PM", in `th.xml` by inheritance and in the JSON outright,
  # and ICU 79 writes those.
  @thai_day_periods %{"ก่อนเที่ยง" => "AM", "หลังเที่ยง" => "PM"}

  test "every case CLDR gives is run" do
    cases = Localize.DateTime.TestData.parse()

    assert Enum.count(cases) == 312
    assert Enum.all?(cases, &is_map_key(@calendars, &1.calendar))
  end

  test "the day periods of th are the ones CLDR's data has" do
    {:ok, periods} = Localize.Calendar.day_periods(:th)

    assert %{am: %{default: "AM"}, pm: %{default: "PM"}} = periods.format.abbreviated
    assert %{am: %{default: "ก่อนเที่ยง"}, pm: %{default: "หลังเที่ยง"}} = periods.format.wide
  end

  for test <- Localize.DateTime.TestData.parse() do
    test = Map.update!(test, :input, &DateTime.convert!(&1, @calendars[test.calendar]))

    test =
      if test.locale == "th-TH" and test[:skeleton] == :hms do
        Map.update!(test, :expected, fn expected ->
          String.replace(expected, Map.keys(@thai_day_periods), &@thai_day_periods[&1])
        end)
      else
        test
      end

    case test.test_module do
      Localize.Date ->
        test "##{test.index} Date format #{inspect(test.date_format)} with locale #{inspect(test.locale)}" do
          assert {:ok, unquote(test.expected)} =
                   Localize.Date.to_string(unquote(Macro.escape(test.input)),
                     format: unquote(test.date_format),
                     locale: unquote(test.locale)
                   )
        end

      Localize.Time ->
        test "##{test.index} Time format #{inspect(test.time_format)} with locale #{inspect(test.locale)}" do
          assert {:ok, unquote(test.expected)} =
                   Localize.Time.to_string(unquote(Macro.escape(test.input)),
                     format: unquote(test.time_format),
                     locale: unquote(test.locale)
                   )
        end

      Localize.DateTime ->
        if test[:date_format] && test[:time_format] do
          test "##{test.index} DateTime date format #{inspect(test.date_format)} and time format #{inspect(test.time_format)} with locale #{inspect(test.locale)}" do
            assert {:ok, unquote(test.expected)} =
                     Localize.DateTime.to_string(unquote(Macro.escape(test.input)),
                       date_format: unquote(test.date_format),
                       time_format: unquote(test.time_format),
                       style: unquote(test.style),
                       locale: unquote(test.locale)
                     )
          end
        else
          test "##{test.index} DateTime format #{inspect(test[:skeleton])} with locale #{inspect(test.locale)}" do
            assert {:ok, unquote(test.expected)} =
                     Localize.DateTime.to_string(unquote(Macro.escape(test.input)),
                       format: unquote(test[:skeleton]),
                       style: unquote(test.style),
                       locale: unquote(test.locale)
                     )
          end
        end
    end
  end
end
