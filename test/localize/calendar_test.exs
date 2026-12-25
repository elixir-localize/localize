defmodule Localize.CalendarTest.BuddhistLikeCalendar do
  @moduledoc false
  # Minimal era-aware calendar: reports the Buddhist CLDR calendar
  # type and a `year_of_era/3` returning the BE era-year and the
  # Buddhist era index 0.
  use Localize.Test.StandInCalendar

  def cldr_calendar_type do
    :buddhist
  end

  def year_of_era(year, _month, _day) do
    {year + 543, 0}
  end
end

# A stand-in for a calendar of each CLDR calendar type the tests name its
# data by, as a calendar of Calendrical's names its type with
# `cldr_calendar_type/0`.
for {name, calendar_type} <- [
      Hebrew: :hebrew,
      Islamic: :islamic,
      IslamicCivil: :islamic_civil,
      IslamicUmalqura: :islamic_umalqura,
      Roc: :roc,
      Dangi: :dangi,
      Chinese: :chinese
    ] do
  defmodule Module.concat(Localize.CalendarTest.Typed, name) do
    @moduledoc false
    use Localize.Test.StandInCalendar

    def cldr_calendar_type do
      unquote(calendar_type)
    end
  end
end

defmodule Localize.CalendarTest.NoYearOfEraCalendar do
  @moduledoc false
  # A calendar with neither `year_of_era/3` nor the rest of the `Calendar`
  # behaviour, which Localize refuses where a date in it enters.

  def cldr_calendar_type do
    :gregorian
  end

  def cardinal_month(month) do
    month
  end

  def month_of_year(_year, month, _day) do
    month
  end
end

defmodule Localize.CalendarTest.BadYearOfEraCalendar do
  @moduledoc false
  # A calendar whose `year_of_era/3` answers with something that is not a
  # year of era and an era.
  use Localize.Test.StandInCalendar

  def year_of_era(_year, _month, _day) do
    :not_a_tuple
  end
end

defmodule Localize.CalendarTest.NextDayWeekCalendar do
  @moduledoc false
  # A calendar whose weekday is the ISO weekday of the next day, so a name
  # that follows it is the calendar's answer, not the ISO date's.
  use Localize.Test.StandInCalendar

  def day_of_week(year, month, day, starting_on) do
    {day_of_week, first, last} = Calendar.ISO.day_of_week(year, month, day, starting_on)
    {rem(day_of_week, last) + first, first, last}
  end
end

defmodule Localize.CalendarTest.BadDayOfWeekCalendar do
  @moduledoc false
  # A calendar whose `day_of_week/4` answers with something that is not a
  # day of the week.
  use Localize.Test.StandInCalendar

  def day_of_week(_year, _month, _day, _starting_on) do
    {:error, :no_weekdays}
  end
end

defmodule Localize.CalendarTest do
  use ExUnit.Case, async: true

  alias Localize.CalendarTest.BadDayOfWeekCalendar
  alias Localize.CalendarTest.BadYearOfEraCalendar
  alias Localize.CalendarTest.BuddhistLikeCalendar
  alias Localize.CalendarTest.NextDayWeekCalendar
  alias Localize.CalendarTest.NoYearOfEraCalendar

  alias Localize.CalendarTest.Typed

  # Their examples name Calendrical's Chinese calendar, which Localize does
  # not depend on: the tests of `cyclic_years/2` and `month_patterns/2`
  # check them with a stand-in of its CLDR type.
  doctest Localize.Calendar, except: [cyclic_years: 2, month_patterns: 2]

  # ── Locale data access ─────────────────────────────────────────

  describe "eras/2" do
    test "returns era names for :en" do
      {:ok, eras} = Localize.Calendar.eras(:en)
      assert get_in(eras, [:abbreviated, 0]) == "BC"
      assert get_in(eras, [:abbreviated, 1]) == "AD"
    end

    test "returns era names for :de" do
      {:ok, eras} = Localize.Calendar.eras(:de)
      assert get_in(eras, [:abbreviated, 0]) == "v. Chr."
      assert get_in(eras, [:abbreviated, 1]) == "n. Chr."
    end
  end

  describe "months/2" do
    test "returns month names for :en" do
      {:ok, months} = Localize.Calendar.months(:en)
      assert get_in(months, [:format, :wide, 1]) == "January"
      assert get_in(months, [:format, :wide, 12]) == "December"
      assert get_in(months, [:format, :abbreviated, 6]) == "Jun"
    end

    test "returns month names for :fr" do
      {:ok, months} = Localize.Calendar.months(:fr)
      assert get_in(months, [:format, :wide, 6]) == "juin"
    end
  end

  describe "days/2" do
    test "returns day names for :en" do
      {:ok, days} = Localize.Calendar.days(:en)
      assert get_in(days, [:format, :wide, 1]) == "Monday"
      assert get_in(days, [:format, :wide, 6]) == "Saturday"
      assert get_in(days, [:format, :wide, 7]) == "Sunday"
    end

    test "returns abbreviated day names" do
      {:ok, days} = Localize.Calendar.days(:en)
      assert get_in(days, [:format, :abbreviated, 1]) == "Mon"
    end
  end

  describe "quarters/2" do
    test "returns quarter names for :en" do
      {:ok, quarters} = Localize.Calendar.quarters(:en)
      assert get_in(quarters, [:format, :abbreviated, 1]) == "Q1"
      assert get_in(quarters, [:format, :abbreviated, 4]) == "Q4"
    end
  end

  describe "day_periods/2" do
    test "returns day period names for :en" do
      {:ok, periods} = Localize.Calendar.day_periods(:en)
      assert get_in(periods, [:format, :abbreviated, :am, :default]) == "AM"
      assert get_in(periods, [:format, :abbreviated, :pm, :default]) == "PM"
    end
  end

  # ── localize/3 ──────────────────────────────────────────────────

  describe "localize/3 with :month" do
    test "defaults to the wide month name, matching display_name/3" do
      assert Localize.Calendar.localize(~D[2019-06-01], :month) == {:ok, "June"}
      assert Localize.Calendar.display_name(:month, 6) == {:ok, "June"}
    end

    test "returns abbreviated month name" do
      assert Localize.Calendar.localize(~D[2019-06-01], :month, style: :abbreviated) ==
               {:ok, "Jun"}
    end

    test "returns narrow month name" do
      assert Localize.Calendar.localize(~D[2019-06-01], :month, style: :narrow) == {:ok, "J"}
    end

    test "returns month name in German" do
      assert Localize.Calendar.localize(~D[2019-06-01], :month, locale: :de) == {:ok, "Juni"}
    end
  end

  describe "localize/3 with :day_of_week" do
    test "returns abbreviated day name for Saturday" do
      assert Localize.Calendar.localize(~D[2019-06-01], :day_of_week, style: :abbreviated) ==
               {:ok, "Sat"}
    end

    test "defaults to the wide day name" do
      assert Localize.Calendar.localize(~D[2019-06-01], :day_of_week) == {:ok, "Saturday"}
    end

    test "returns narrow day name" do
      assert Localize.Calendar.localize(~D[2019-06-01], :day_of_week, style: :narrow) ==
               {:ok, "S"}
    end

    # `:short` exists in CLDR for days but not for months, quarters,
    # eras or day periods — it used to return nil for every part.
    test "returns the short day name, which only the day parts carry" do
      assert Localize.Calendar.localize(~D[2019-06-01], :day_of_week, style: :short) ==
               {:ok, "Sa"}

      assert {:error, %Localize.InvalidValueError{value: :short, allowed_values: allowed}} =
               Localize.Calendar.localize(~D[2019-06-01], :month, style: :short)

      assert allowed == [:abbreviated, :narrow, :wide]
    end

    test "returns day name in Arabic" do
      assert {:ok, result} = Localize.Calendar.localize(~D[2019-06-01], :day_of_week, locale: :ar)
      assert is_binary(result)
    end

    test "names a day of the week held without a date" do
      assert Localize.Calendar.localize(%{day_of_week: 1}, :day_of_week) == {:ok, "Monday"}

      assert Localize.Calendar.localize(%{day_of_week: 7}, :day_of_week,
               style: :abbreviated,
               locale: :fr
             ) == {:ok, "dim."}

      assert Localize.Calendar.localize(%{month: 6, day: 15, day_of_week: 1}, :day_of_week) ==
               {:ok, "Monday"}
    end

    test "names a quarter held without a year and a month" do
      assert Localize.Calendar.localize(%{quarter: 2}, :quarter) == {:ok, "2nd quarter"}

      assert Localize.Calendar.localize(%{year: 2026, quarter: 2}, :quarter, style: :abbreviated) ==
               {:ok, "Q2"}

      assert Localize.Calendar.localize(%{quarter: 3}, :quarter, style: :abbreviated, locale: :fr) ==
               {:ok, "T3"}

      for quarter <- [0, 5, nil, "1", 1.0] do
        assert {:error, %Localize.DateTimeInvalidInputError{}} =
                 Localize.Calendar.localize(%{quarter: quarter}, :quarter)
      end
    end

    test "names a whole date's own day, whatever day of the week it also holds" do
      assert Localize.Calendar.localize(
               %{year: 2019, month: 6, day: 1, day_of_week: 1, calendar: Calendar.ISO},
               :day_of_week
             ) == {:ok, "Saturday"}
    end

    test "a day of the week outside 1 to 7 names no day" do
      for day <- [0, 8, :monday, "1"] do
        assert {:error, %Localize.DateTimeInvalidInputError{}} =
                 Localize.Calendar.localize(%{day_of_week: day}, :day_of_week)
      end
    end
  end

  describe "localize/3 with :era" do
    test "returns the wide era for a positive year" do
      assert Localize.Calendar.localize(~D[2019-01-01], :era) == {:ok, "Anno Domini"}
    end

    test "returns the variant era" do
      assert Localize.Calendar.localize(~D[2019-01-01], :era, era: :variant) ==
               {:ok, "Common Era"}
    end

    test "returns the abbreviated era" do
      assert Localize.Calendar.localize(~D[2019-01-01], :era, style: :abbreviated) == {:ok, "AD"}

      assert Localize.Calendar.localize(~D[2019-01-01], :era, style: :abbreviated, era: :variant) ==
               {:ok, "CE"}
    end
  end

  describe "localize/3 with :quarter" do
    test "returns the wide quarter by default" do
      assert Localize.Calendar.localize(~D[2019-01-01], :quarter) == {:ok, "1st quarter"}
    end

    test "returns Q2 for June" do
      assert Localize.Calendar.localize(~D[2019-06-01], :quarter, style: :abbreviated) ==
               {:ok, "Q2"}
    end

    test "returns Q4 for December" do
      assert Localize.Calendar.localize(~D[2019-12-01], :quarter, style: :abbreviated) ==
               {:ok, "Q4"}
    end
  end

  describe "localize/3 with :days_of_week" do
    test "returns all 7 days" do
      assert {:ok, days} = Localize.Calendar.localize(~D[2019-01-01], :days_of_week)
      assert Enum.count(days) == 7
      assert {1, "Monday"} = hd(days)
      assert {7, "Sunday"} = List.last(days)
    end
  end

  describe "localize/3 error handling" do
    test "an unknown part is an error, not a FunctionClauseError" do
      assert {:error, %Localize.InvalidValueError{value: :bogus}} =
               Localize.Calendar.localize(~D[2019-06-01], :bogus)
    end

    # The parts and types are named alike across both functions, so a
    # caller reaching for the other one's name gets a list of the
    # right names rather than a FunctionClauseError.
    test "an unknown display_name type is an error listing the known types" do
      assert {:error, %Localize.InvalidValueError{value: :day, allowed_values: types}} =
               Localize.Calendar.display_name(:day, 1)

      assert :day_of_week in types
    end

    test "an error is never returned as a bare value a caller might interpolate" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Calendar.localize(~D[2019-06-01], :month, locale: :xx)
    end
  end

  describe "localize!/3" do
    test "returns the bare name" do
      assert Localize.Calendar.localize!(~D[2019-06-01], :month) == "June"
    end

    test "raises on error" do
      # `apply/3` is type-opaque so the Elixir 1.20 type checker does not flag
      # the unknown field this test passes on purpose.
      assert_raise Localize.InvalidValueError, fn ->
        # credo:disable-for-next-line Credo.Check.Refactor.Apply
        apply(Localize.Calendar, :localize!, [~D[2019-06-01], :bogus])
      end
    end
  end

  # ── strftime_options! ───────────────────────────────────────────

  describe "strftime_options!/1" do
    test "returns month name callbacks for :en" do
      options = Localize.Calendar.strftime_options!(locale: :en)
      assert options[:month_names].(6) == "June"
      assert options[:abbreviated_month_names].(6) == "Jun"
    end

    test "returns day name callbacks for :en" do
      options = Localize.Calendar.strftime_options!(locale: :en)
      assert options[:day_of_week_names].(6) == "Saturday"
      assert options[:abbreviated_day_of_week_names].(1) == "Mon"
    end

    test "returns AM/PM callbacks for :en" do
      options = Localize.Calendar.strftime_options!(locale: :en)
      assert options[:am_pm_names].(:am) == "AM"
      assert options[:am_pm_names].(:pm) == "PM"
    end

    test "returns German month names" do
      options = Localize.Calendar.strftime_options!(locale: :de)
      assert options[:month_names].(1) == "Januar"
    end

    test "returns German day names" do
      options = Localize.Calendar.strftime_options!(locale: :de)
      assert options[:abbreviated_day_of_week_names].(1) == "Mo."
    end
  end

  # ── Territory preferences ───────────────────────────────────────

  describe "first_day_for_territory/1" do
    test "US starts on Sunday" do
      assert Localize.Calendar.first_day_for_territory(:US) == {:ok, 7}
    end

    test "GB starts on Monday" do
      assert Localize.Calendar.first_day_for_territory(:GB) == {:ok, 1}
    end
  end

  describe "min_days_for_territory/1" do
    test "US min days is 1" do
      assert Localize.Calendar.min_days_for_territory(:US) == {:ok, 1}
    end

    test "GB min days is 4" do
      assert Localize.Calendar.min_days_for_territory(:GB) == {:ok, 4}
    end
  end

  describe "weekend/1" do
    test "US weekend is Saturday-Sunday" do
      assert Localize.Calendar.weekend(:US) == {:ok, [6, 7]}
    end

    test "Israel weekend is Friday-Saturday" do
      assert Localize.Calendar.weekend(:IL) == {:ok, [5, 6]}
    end
  end

  describe "weekdays/1" do
    test "US weekdays" do
      assert Localize.Calendar.weekdays(:US) == {:ok, [1, 2, 3, 4, 5]}
    end
  end

  # ── Calendar data availability ─────────────────────────────────

  describe "Buddhist calendar data" do
    test "has era names" do
      {:ok, eras} = Localize.Calendar.eras(:en, BuddhistLikeCalendar)
      assert get_in(eras, [:abbreviated, 0]) == "BE"
    end

    test "has month names" do
      {:ok, months} = Localize.Calendar.months(:en, BuddhistLikeCalendar)
      assert get_in(months, [:format, :wide, 1]) == "January"
    end
  end

  describe "Hebrew calendar data" do
    test "has era names" do
      {:ok, eras} = Localize.Calendar.eras(:en, Typed.Hebrew)
      assert get_in(eras, [:abbreviated, 0]) == "AM"
    end

    test "has month names" do
      {:ok, months} = Localize.Calendar.months(:en, Typed.Hebrew)
      assert get_in(months, [:format, :wide, 1]) == "Tishri"
      assert get_in(months, [:format, :wide, 8]) == "Nisan"
    end
  end

  describe "Islamic calendar data" do
    test "has era names for :islamic" do
      {:ok, eras} = Localize.Calendar.eras(:en, Typed.Islamic)
      assert get_in(eras, [:abbreviated, 0]) == "AH"
    end

    test "has month names for :islamic" do
      {:ok, months} = Localize.Calendar.months(:en, Typed.Islamic)
      assert get_in(months, [:format, :wide, 1]) == "Muharram"
      assert get_in(months, [:format, :wide, 9]) == "Ramadan"
    end

    test "has era names for :islamic_civil" do
      {:ok, eras} = Localize.Calendar.eras(:en, Typed.IslamicCivil)
      assert get_in(eras, [:abbreviated, 0]) == "AH"
    end

    test "has era names for :islamic_umalqura" do
      {:ok, eras} = Localize.Calendar.eras(:en, Typed.IslamicUmalqura)
      assert get_in(eras, [:abbreviated, 0]) == "AH"
    end
  end

  describe "ROC (Minguo) calendar data" do
    test "has era names" do
      {:ok, eras} = Localize.Calendar.eras(:en, Typed.Roc)
      assert get_in(eras, [:abbreviated, 0]) == "B.R.O.C."
      assert get_in(eras, [:abbreviated, 1]) == "Minguo"
    end

    test "has month names" do
      {:ok, months} = Localize.Calendar.months(:en, Typed.Roc)
      assert get_in(months, [:format, :wide, 1]) == "January"
    end
  end

  describe "known_calendars/0 includes all calendar systems" do
    test "includes Buddhist, Hebrew, Islamic variants, and ROC" do
      calendars = Localize.Calendar.known_calendars()
      assert :buddhist in calendars
      assert :hebrew in calendars
      assert :islamic in calendars
      assert :islamic_civil in calendars
      assert :islamic_umalqura in calendars
      assert :roc in calendars
      assert :indian in calendars
    end
  end

  describe "first_day_for_locale/1" do
    test "returns first day for :en locale" do
      assert Localize.Calendar.first_day_for_locale(:en) == {:ok, 7}
    end

    test "the -u-fw- extension overrides the territory default" do
      assert Localize.Calendar.first_day_for_locale("en-u-fw-mon") == {:ok, 1}
      assert Localize.Calendar.first_day_for_locale("en-u-fw-sat") == {:ok, 6}
      assert Localize.Calendar.first_day_for_locale("de-u-fw-sun") == {:ok, 7}

      {:ok, tag} = Localize.validate_locale("en-u-fw-wed")
      assert Localize.Calendar.first_day_for_locale(tag) == {:ok, 3}
    end

    test "returns an error for an invalid locale" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Calendar.first_day_for_locale(:zzz)
    end

    # TR35's own examples of its first day algorithm (tr35-dates, "First Day
    # Overrides"): the day a `-u-fw-` key names; else the first day of a
    # `-u-rg-` region; else Monday for the `iso8601` calendar; else the first
    # day of the region the identifier carries, of its `-u-sd-` subdivision's
    # region, of the region its likely subtags add, or of the world. CLDR's
    # weekData gives Afghanistan Saturday, Australia, the United Kingdom and
    # the world Monday, and Canada and the United States Sunday.
    test "follows TR35's first day algorithm" do
      for {locale, first_day} <- [
            {"en-AU-u-ca-iso8601-fw-tue-rg-afzzzz-sd-cabc", 2},
            {"en-AU-u-ca-iso8601-rg-afzzzz-sd-cabc", 6},
            {"en-AU-u-ca-iso8601-sd-cabc", 1},
            {"en-AU-u-sd-cabc", 1},
            {"en-u-sd-cabc", 7},
            {"en", 7},
            {"zxx", 1}
          ] do
        assert Localize.Calendar.first_day_for_locale(locale) == {:ok, first_day}, locale
      end
    end

    # The subdivision's region counts only where the identifier carries no
    # region of its own, and a region override may name a subdivision
    # ("gbsct") as well as a whole region ("gbzzzz"). ICU4C 78.3 gives the
    # same first days.
    test "reads a subdivision's region and a region override" do
      assert Localize.Calendar.first_day_for_locale("en-u-sd-gbsct") == {:ok, 1}
      assert Localize.Calendar.first_day_for_locale("en-CA-u-sd-gbsct") == {:ok, 7}
      assert Localize.Calendar.first_day_for_locale("en-u-rg-gbzzzz") == {:ok, 1}
      assert Localize.Calendar.first_day_for_locale("en-u-rg-gbsct") == {:ok, 1}
      assert Localize.Calendar.first_day_for_locale("en-u-ca-iso8601") == {:ok, 1}
      assert Localize.Calendar.first_day_for_locale("en-u-ca-gregory") == {:ok, 7}
    end
  end

  describe "min_days_for_locale/1" do
    test "returns min days for :de locale" do
      assert Localize.Calendar.min_days_for_locale(:de) == {:ok, 4}
    end

    # The minimum days are the region's that TR35's first day algorithm
    # finds, a `-u-fw-` day aside: the United Kingdom's four for a region
    # override or a subdivision, the world's one for a locale with no
    # region. The `iso8601` calendar's weeks hold four days, as ISO 8601's
    # do, whatever the region; ICU4C 78.3 gives the same.
    test "follows the region TR35's first day algorithm finds" do
      for {locale, min_days} <- [
            {"en", 1},
            {"en-GB", 4},
            {"en-u-rg-gbzzzz", 4},
            {"en-u-sd-gbsct", 4},
            {"en-AU-u-sd-gbsct", 1},
            {"en-u-fw-mon", 1},
            {"zxx", 1},
            {"pt-PT", 4},
            {"en-u-ca-iso8601", 4},
            {"en-AU-u-ca-iso8601-rg-afzzzz-sd-cabc", 4}
          ] do
        assert Localize.Calendar.min_days_for_locale(locale) == {:ok, min_days}, locale
      end
    end

    test "returns an error for an invalid locale" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Calendar.min_days_for_locale(:zzz)
    end
  end

  describe "territory week functions validate the territory" do
    test "take a string and an alias as validate_territory/1 does" do
      assert Localize.Calendar.first_day_for_territory("us") == {:ok, 7}
      assert Localize.Calendar.min_days_for_territory("UK") == {:ok, 4}
      assert Localize.Calendar.weekend("IL") == {:ok, [5, 6]}
      assert Localize.Calendar.weekdays("IL") == {:ok, [1, 2, 3, 4, 7]}
    end

    test "refuse an unknown territory, nil and the empty atom" do
      for function <- [:first_day_for_territory, :min_days_for_territory, :weekend, :weekdays],
          territory <- [:ZZZZ, nil, :"", ""] do
        assert {:error, %{__exception__: true}} =
                 apply(Localize.Calendar, function, [territory]),
               "#{function}/1 with #{inspect(territory)}"
      end
    end
  end

  describe "territory fallbacks to the world default" do
    test "unknown territory first day falls back to Monday" do
      assert Localize.Calendar.first_day_for_territory(:ZZ) == {:ok, 1}
    end

    test "unknown territory min days falls back to one" do
      assert Localize.Calendar.min_days_for_territory(:ZZ) == {:ok, 1}
    end

    test "unknown territory weekend falls back to Saturday-Sunday" do
      assert Localize.Calendar.weekend(:ZZ) == {:ok, [6, 7]}
    end
  end

  # ── display_name/3 ─────────────────────────────────────────────

  describe "display_name/3 with :calendar" do
    test "returns the localized calendar name" do
      assert {:ok, "Buddhist Calendar"} = Localize.Calendar.display_name(:calendar, :buddhist)
    end

    test "localizes the calendar name for :de" do
      assert {:ok, "Gregorianischer Kalender"} =
               Localize.Calendar.display_name(:calendar, :gregorian, locale: :de)
    end

    test "returns an error for an unknown calendar" do
      assert {:error, %Localize.UnknownCalendarError{calendar: :bogus}} =
               Localize.Calendar.display_name(:calendar, :bogus)
    end

    test "accepts the BCP 47 calendar name" do
      assert {:ok, "Ethiopic Amete Alem Calendar"} =
               Localize.Calendar.display_name(:calendar, :ethioaa)
    end

    test "prefer: :menu returns the short name for a menu" do
      assert {:ok, "Gregorian"} =
               Localize.Calendar.display_name(:calendar, :gregorian, prefer: :menu)

      assert {:ok, "buddhistisch"} =
               Localize.Calendar.display_name(:calendar, :buddhist, prefer: :menu, locale: :de)
    end

    test "an unknown preference is an error" do
      assert {:error, %Localize.InvalidValueError{value: :short}} =
               Localize.Calendar.display_name(:calendar, :gregorian, prefer: :short)
    end
  end

  describe "display_name/3 with :date_time_field" do
    test "returns the wide field name by default" do
      assert {:ok, "day of the week"} =
               Localize.Calendar.display_name(:date_time_field, :weekday)
    end

    test "supports :short and :narrow styles" do
      assert {:ok, "yr."} =
               Localize.Calendar.display_name(:date_time_field, :year, style: :short)

      assert {:ok, "yr"} =
               Localize.Calendar.display_name(:date_time_field, :year, style: :narrow)
    end

    test "returns an error for an unknown field" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Calendar.display_name(:date_time_field, :bogus)
    end
  end

  describe "display_name/3 with :era" do
    test "returns wide era names by index" do
      assert {:ok, "Before Christ"} = Localize.Calendar.display_name(:era, 0)
      assert {:ok, "Anno Domini"} = Localize.Calendar.display_name(:era, 1)
    end

    test "supports the :abbreviated style" do
      assert {:ok, "AD"} = Localize.Calendar.display_name(:era, 1, style: :abbreviated)
    end

    test "returns an error for an unknown era index" do
      assert {:error, %Localize.InvalidValueError{value: 99}} =
               Localize.Calendar.display_name(:era, 99)
    end

    test "returns an error for a non-integer era value" do
      assert {:error, %Localize.InvalidValueError{value: :not_index}} =
               Localize.Calendar.display_name(:era, :not_index)
    end
  end

  describe "display_name/3 with :quarter, :month, and :day" do
    test "quarter supports the :stand_alone context" do
      assert {:ok, "1st quarter"} =
               Localize.Calendar.display_name(:quarter, 1, context: :stand_alone)
    end

    test "quarter outside 1..4 is an invalid value" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Calendar.display_name(:quarter, 5)
    end

    test "month 13 exists in the Hebrew calendar but not Gregorian" do
      assert {:ok, "Elul"} = Localize.Calendar.display_name(:month, 13, calendar: Typed.Hebrew)

      assert {:error, %Localize.InvalidValueError{value: 13}} =
               Localize.Calendar.display_name(:month, 13)
    end

    test "month outside 1..13 is an invalid value" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Calendar.display_name(:month, 99)
    end

    test "day 7 is Sunday and day 8 is invalid" do
      assert {:ok, "Sunday"} = Localize.Calendar.display_name(:day_of_week, 7)

      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Calendar.display_name(:day_of_week, 8)
    end
  end

  describe "display_name/3 with :day_period" do
    test "returns noon and midnight names" do
      assert {:ok, "noon"} = Localize.Calendar.display_name(:day_period, :noon)

      assert {:ok, "midnight"} =
               Localize.Calendar.display_name(:day_period, :midnight, style: :wide)
    end

    test "returns an error for an unknown day period" do
      assert {:error, %Localize.InvalidValueError{value: :bogus}} =
               Localize.Calendar.display_name(:day_period, :bogus)
    end
  end

  describe "display_name!/3" do
    test "returns the name directly" do
      assert Localize.Calendar.display_name!(:day_of_week, 1, style: :short) == "Mo"
    end

    test "raises on an invalid value" do
      assert_raise Localize.InvalidValueError, fn ->
        Localize.Calendar.display_name!(:month, 99)
      end
    end
  end

  # ── Cyclic years and month patterns ────────────────────────────

  describe "cyclic_years/2" do
    test "returns cyclic name sets for the Dangi calendar" do
      {:ok, cyclic} = Localize.Calendar.cyclic_years(:en, Typed.Dangi)
      assert get_in(cyclic, [:zodiacs, :format, :abbreviated, 1]) == "Rat"
    end

    test "returns an error for a calendar without cyclic names" do
      assert {:error, %Localize.ItemNotFoundError{}} =
               Localize.Calendar.cyclic_years(:en, Calendar.ISO)
    end
  end

  describe "month_patterns/2" do
    test "returns leap month patterns for the Chinese calendar" do
      {:ok, patterns} = Localize.Calendar.month_patterns(:en, Typed.Chinese)
      assert get_in(patterns, [:format, :wide, :leap]) == [0, "bis"]
    end

    test "returns an error for a calendar without month patterns" do
      assert {:error, %Localize.ItemNotFoundError{}} =
               Localize.Calendar.month_patterns(:en, Calendar.ISO)
    end
  end

  describe "the Chinese calendar's names, as the examples give them" do
    test "cyclic_years/2 names its years" do
      {:ok, cyclic} = Localize.Calendar.cyclic_years(:en, Typed.Chinese)

      assert cyclic
             |> Map.keys()
             |> Enum.sort() == [:day_parts, :days, :months, :solar_terms, :years, :zodiacs]

      assert get_in(cyclic, [:zodiacs, :format, :abbreviated, 1]) == "Rat"
    end

    test "month_patterns/2 gives its leap month pattern" do
      {:ok, patterns} = Localize.Calendar.month_patterns(:en, Typed.Chinese)
      assert get_in(patterns, [:format, :narrow, :leap]) == [0, "b"]
    end
  end

  describe "displayed_year/1 of Calendar.ISO" do
    test "is the year of the era, for whole and partial dates" do
      for {year, displayed} <- [{2025, 2025}, {1, 1}, {0, 1}, {-1, 2}, {-44, 45}] do
        assert Localize.Calendar.displayed_year(%{year: year}) == {:ok, displayed}
        assert Localize.Calendar.displayed_year(%{year: year, month: 6}) == {:ok, displayed}

        assert Localize.Calendar.displayed_year(%{
                 year: year,
                 month: 6,
                 day: 15,
                 calendar: Calendar.ISO
               }) == {:ok, displayed}
      end
    end
  end

  describe "written_day/1" do
    # Its months begin on the 25th of the month that names them.
    defmodule MonthsFromThe25th do
      @moduledoc false
      use Localize.Test.StandInCalendar

      def written_date(year, month, day) do
        {year, month, day + 24}
      end
    end

    test "is the day the calendar writes a whole date with" do
      assert Localize.Calendar.written_day(~D[2025-06-15]) == 15

      assert Localize.Calendar.written_day(%{
               year: 2025,
               month: 3,
               day: 1,
               calendar: MonthsFromThe25th
             }) == 25
    end

    test "is the day held by a date without its year or month, or nil" do
      assert Localize.Calendar.written_day(%{day: 1, calendar: MonthsFromThe25th}) == 1
      assert is_nil(Localize.Calendar.written_day(%{year: 2025, month: 3}))
    end
  end

  describe "a calendar is a calendar module, never a CLDR calendar type" do
    # One test per function, so a function that lets a CLDR type through is
    # named by its own failure. `:gregorian` and `:hebrew` are CLDR types, not
    # calendars, as is any string; `String` is a module that is no calendar.
    for name <- [:eras, :quarters, :months, :days, :day_periods, :cyclic_years, :month_patterns] do
      test "#{name}/2 refuses a CLDR calendar type and anything else not a calendar module" do
        function = Function.capture(Localize.Calendar, unquote(name), 2)

        for calendar <- [:hebrew, :gregorian, "hebrew", "gregorian", nil, :"", 42, String] do
          assert {:error, %Localize.UnknownCalendarError{calendar: ^calendar}} =
                   function.(:en, calendar),
                 inspect(calendar)
        end
      end
    end

    test "validate_calendar/1 accepts a calendar module and refuses everything else" do
      for calendar <- [Calendar.ISO, Localize.Calendar.ISO, Typed.Hebrew, Typed.Islamic] do
        assert Localize.Calendar.validate_calendar(calendar) == :ok, inspect(calendar)
      end

      for calendar <- [
            :hebrew,
            :gregorian,
            "hebrew",
            "gregorian",
            nil,
            :"",
            true,
            42,
            %{},
            String,
            :crypto,
            :persistent_term,
            :httpc,
            NoYearOfEraCalendar
          ] do
        assert {:error, %Localize.UnknownCalendarError{calendar: ^calendar}} =
                 Localize.Calendar.validate_calendar(calendar),
               inspect(calendar)
      end
    end

    test "validate_calendar/1 checks a calendar, not a value holding one" do
      assert {:error, %Localize.UnknownCalendarError{}} =
               Localize.Calendar.validate_calendar(%{calendar: Calendar.ISO})

      assert {:error, %Localize.UnknownCalendarError{}} =
               Localize.Calendar.validate_calendar(~D[2026-12-01])
    end

    test "a module that exports info/0 without the Calendar behaviour is no calendar" do
      for calendar <- [:crypto, :persistent_term, :httpc] do
        assert {:error, %Localize.UnknownCalendarError{calendar: ^calendar}} =
                 Localize.Calendar.months(:en, calendar)

        assert {:error, %Localize.UnknownCalendarError{calendar: ^calendar}} =
                 Localize.Date.to_string(%{year: 2026, month: 1, day: 1, calendar: calendar})
      end
    end

    test "Calendar.ISO is the default and names the Gregorian calendar" do
      assert Localize.Calendar.months(:en, Calendar.ISO) == Localize.Calendar.months(:en)
      assert Localize.Calendar.eras(:en, Calendar.ISO) == Localize.Calendar.eras(:en)
      assert {:ok, %{format: %{wide: %{1 => "January"}}}} = Localize.Calendar.months(:en)
    end

    test "the module names the CLDR calendar whose data is given" do
      assert {:ok, %{format: %{wide: %{1 => "Tishri"}}}} =
               Localize.Calendar.months(:en, Typed.Hebrew)

      assert {:ok, %{format: %{wide: %{9 => "Ramadan"}}}} =
               Localize.Calendar.months(:en, Typed.Islamic)
    end

    test "display_name/3 takes a calendar module as :calendar and refuses a type" do
      assert {:ok, "Tishri"} = Localize.Calendar.display_name(:month, 1, calendar: Typed.Hebrew)

      assert {:ok, "AM"} =
               Localize.Calendar.display_name(:era, 0,
                 calendar: Typed.Hebrew,
                 style: :abbreviated
               )

      for type <- [:month, :day_of_week, :quarter, :era] do
        assert {:error, %Localize.UnknownCalendarError{calendar: :hebrew}} =
                 Localize.Calendar.display_name(type, 1, calendar: :hebrew),
               inspect(type)
      end

      assert {:error, %Localize.UnknownCalendarError{calendar: :hebrew}} =
               Localize.Calendar.display_name(:day_period, :am, calendar: :hebrew)
    end

    test "localize/3 names a date's parts from its calendar, whatever :calendar says" do
      assert {:ok, "June"} = Localize.Calendar.localize(~D[2019-06-01], :month, calendar: :hebrew)
    end

    test "strftime_options!/1 takes a calendar module as :calendar and raises on a type" do
      options = Localize.Calendar.strftime_options!(locale: :en, calendar: Typed.Hebrew)
      assert options[:month_names].(1) == "Tishri"

      assert_raise Localize.UnknownCalendarError, fn ->
        Localize.Calendar.strftime_options!(locale: :en, calendar: :hebrew)
      end
    end

    test "every other entry point that takes a bare calendar refuses a CLDR calendar type" do
      for calendar <- [:gregorian, "gregorian", :hebrew] do
        assert {:error, %Localize.UnknownCalendarError{calendar: ^calendar}} =
                 Localize.DateTime.numeric_separators(:en, calendar),
               inspect(calendar)

        assert {:error, %Localize.UnknownCalendarError{calendar: ^calendar}} =
                 Localize.Calendar.display_name(:month, 1, calendar: calendar),
               inspect(calendar)

        assert_raise Localize.UnknownCalendarError, fn ->
          Localize.Calendar.strftime_options!(locale: :en, calendar: calendar)
        end
      end
    end
  end

  describe "data access error paths" do
    test "eras/2 returns an error for an invalid locale" do
      assert {:error, %Localize.InvalidLocaleError{}} = Localize.Calendar.eras(:zzz)
    end
  end

  # ── localize/3 remaining branches ───────────────────────────────

  describe "localize/3 :era with era-aware calendars" do
    test "a calendar reporting year_of_era and a Buddhist type renders BE" do
      date = %{year: 2020, month: 6, day: 1, calendar: BuddhistLikeCalendar}

      assert Localize.Calendar.localize(date, :era, locale: :en, style: :abbreviated) ==
               {:ok, "BE"}
    end

    test "a calendar without year_of_era is refused" do
      date = %{year: 2020, month: 6, day: 1, calendar: NoYearOfEraCalendar}

      assert {:error, %Localize.UnknownCalendarError{calendar: NoYearOfEraCalendar}} =
               Localize.Calendar.localize(date, :era, locale: :en, style: :abbreviated)
    end

    test "a calendar answering year_of_era with something else is an error" do
      date = %{year: 2020, month: 6, day: 1, calendar: BadYearOfEraCalendar}

      assert {:error, %Localize.InvalidValueError{value: :not_a_tuple}} =
               Localize.Calendar.localize(date, :era, locale: :en, style: :abbreviated)
    end

    test "a BC date renders the era at index zero, with variant BCE" do
      bc_date = struct!(Date, year: -100, month: 1, day: 1, calendar: Calendar.ISO)

      assert Localize.Calendar.localize(bc_date, :era, locale: :en, style: :abbreviated) ==
               {:ok, "BC"}

      assert Localize.Calendar.localize(bc_date, :era,
               locale: :en,
               style: :abbreviated,
               era: :variant
             ) == {:ok, "BCE"}
    end
  end

  describe "localize/3 :day_period variants and errors" do
    test "the :variant option selects lowercase names in en" do
      assert Localize.Calendar.localize(~T[15:00:00], :day_period,
               locale: :en,
               style: :abbreviated,
               day_period: :variant
             ) == {:ok, "pm"}
    end

    test "localizes AM/PM for Japanese" do
      assert Localize.Calendar.localize(~T[15:00:00], :day_period,
               locale: :ja,
               style: :abbreviated
             ) ==
               {:ok, "午後"}
    end

    test "a value without an hour returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Calendar.localize(~D[2024-07-06], :day_period, locale: :en)
    end
  end

  describe "localize/3 :day_of_week from the calendar" do
    # 6 July 2024 is a Saturday.
    test "the day is named as the calendar answers it" do
      date = %{year: 2024, month: 7, day: 6, calendar: NextDayWeekCalendar}

      assert Localize.Calendar.localize(date, :day_of_week, locale: :en, style: :abbreviated) ==
               {:ok, "Sun"}
    end

    test "a calendar without day_of_week/4 is refused" do
      date = %{year: 2024, month: 7, day: 6, calendar: NoYearOfEraCalendar}

      assert {:error, %Localize.UnknownCalendarError{calendar: NoYearOfEraCalendar}} =
               Localize.Calendar.localize(date, :day_of_week, locale: :en, style: :abbreviated)
    end

    test "a calendar answering day_of_week with something else is an error" do
      date = %{year: 2024, month: 7, day: 6, calendar: BadDayOfWeekCalendar}

      assert {:error, %Localize.InvalidValueError{value: {:error, :no_weekdays}}} =
               Localize.Calendar.localize(date, :day_of_week, locale: :en, style: :abbreviated)
    end

    test "a bare map without a :calendar key uses Calendar.ISO" do
      date = %{year: 2024, month: 7, day: 6}

      assert Localize.Calendar.localize(date, :day_of_week, locale: :en, style: :abbreviated) ==
               {:ok, "Sat"}
    end
  end

  describe "localize/3 of a value that lacks the part" do
    # A part is named from the value's own fields: an era from the year, a
    # quarter from the year and the month, a month from the month and a day
    # of the week from the whole date. A value without one of them has no
    # such part, and is an error naming the field with the pattern symbol
    # that asks a format for the part, as `Localize.Date.to_string/2` gives
    # for the same value (user, 2026-10-06). The first value of the part was
    # named: the current era, the first quarter, January and Monday.
    defp lacking(value, part) do
      assert {:error, %Localize.DateTimeInvalidInputError{} = error} =
               Localize.Calendar.localize(value, part, locale: :en, style: :abbreviated)

      {error.format, error.missing, error.invalid}
    end

    test "a value with no date field has no era, quarter, month or day of the week" do
      for value <- [%{}, ~T[10:00:00]] do
        assert lacking(value, :era) == {"G", [:year], []}
        assert lacking(value, :quarter) == {"Q", [:year, :month], []}
        assert lacking(value, :month) == {"M", [:month], []}
        assert lacking(value, :day_of_week) == {"E", [:year, :month, :day], []}
      end
    end

    test "each part names the fields the value lacks, and only those" do
      assert lacking(%{month: 6, day: 16}, :era) == {"G", [:year], []}
      assert lacking(%{year: 2026}, :quarter) == {"Q", [:month], []}
      assert lacking(%{month: 5}, :quarter) == {"Q", [:year], []}
      assert lacking(%{year: 2026}, :month) == {"M", [:month], []}
      assert lacking(%{year: 2026, month: 6}, :day_of_week) == {"E", [:day], []}
      assert lacking(%{month: 6, day: 16}, :day_of_week) == {"E", [:year], []}
    end

    test "the error is the one a pattern for the part gives the same value" do
      for {value, part, pattern} <- [
            {%{month: 6, day: 16}, :era, "G"},
            {%{year: 2026}, :quarter, "Q"},
            {%{month: 5}, :quarter, "Q"},
            {%{year: 2026}, :month, "M"},
            {%{year: 2026, month: 6}, :day_of_week, "E"}
          ] do
        assert Localize.Calendar.localize(value, part, locale: :en) ==
                 Localize.Date.to_string(value, format: pattern, locale: :en)
      end
    end

    test "a field that is not an integer is invalid, not missing" do
      assert lacking(%{year: "2026"}, :era) == {"G", [], [:year]}
      assert lacking(%{year: 2026, month: nil}, :quarter) == {"Q", [], [:month]}
      assert lacking(%{month: 6.0}, :month) == {"M", [], [:month]}
      assert lacking(%{year: 2026, month: 6, day: "16"}, :day_of_week) == {"E", [], [:day]}
    end

    test "a value holding the part's fields is named, whatever else it lacks" do
      options = [locale: :en, style: :abbreviated]

      assert Localize.Calendar.localize(%{year: 2026}, :era, options) == {:ok, "AD"}
      assert Localize.Calendar.localize(%{year: 2026, month: 5}, :quarter, options) == {:ok, "Q2"}
      assert Localize.Calendar.localize(%{month: 6}, :month, options) == {:ok, "Jun"}

      assert Localize.Calendar.localize(%{year: 2024, month: 7, day: 6}, :day_of_week, options) ==
               {:ok, "Sat"}
    end

    test "every day of the week is named for any value, which names no day of its own" do
      assert {:ok, [{1, "Mon"} | _rest]} =
               Localize.Calendar.localize(%{}, :days_of_week, locale: :en, style: :abbreviated)
    end

    test "a value that is no map is an error, never a first month" do
      for value <- [nil, "2026-06-16", 20_260_616, [year: 2026]], part <- [:month, :era] do
        assert {:error, %Localize.InvalidValueError{value: ^value}} =
                 Localize.Calendar.localize(value, part, locale: :en)
      end
    end
  end

  describe "localize/3 :month in the :stand_alone context" do
    test "Russian stand-alone months are nominative" do
      assert Localize.Calendar.localize(~D[2024-01-15], :month,
               locale: :ru,
               context: :stand_alone,
               style: :wide
             ) == {:ok, "январь"}
    end
  end

  # ── strftime_options! remaining branches ───────────────────────

  describe "strftime_options!/1 defaults and errors" do
    test "defaults the options argument" do
      options = Localize.Calendar.strftime_options!()

      assert Keyword.keys(options) == [
               :am_pm_names,
               :month_names,
               :abbreviated_month_names,
               :day_of_week_names,
               :abbreviated_day_of_week_names
             ]
    end

    test "raises for an invalid locale" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Localize.Calendar.strftime_options!(locale: :zzz)
      end
    end

    test "raises for the :calendar_type option of versions before 1.12" do
      assert_raise Localize.UnknownCalendarError, fn ->
        Localize.Calendar.strftime_options!(calendar_type: :hebrew)
      end
    end

    test "the am_pm callback returns an empty string for unknown keys" do
      options = Localize.Calendar.strftime_options!(locale: :en)
      assert options[:am_pm_names].(:bogus) == ""
    end
  end
end
