defmodule Localize.Test.TabularIslamicCalendar do
  @moduledoc false

  # The tabular Islamic civil calendar (Reingold and Dershowitz,
  # "Calendrical Calculations", the arithmetic Islamic calendar): years of
  # 354 days, 355 in eleven of every thirty, months of 30 and 29 days in
  # turn, and a first day of Friday 16 July 622 in the Julian calendar. Its
  # year is eleven days shorter than the Gregorian calendar's, so its years
  # and their related Gregorian years drift apart, about three in a century.
  use Localize.Test.StandInCalendar

  # The ISO day of 1 Muharram of year 1, Gregorian 0622-07-19.
  @epoch 227_380

  def cldr_calendar_type do
    :islamic_civil
  end

  def cardinal_month(month) do
    month
  end

  def month_of_year(_year, month, _day) do
    month
  end

  def calendar_year(year, _month, _day) do
    year
  end

  def year_of_era(year, _month, _day) do
    {year, 0}
  end

  def months_in_year(_year) do
    12
  end

  def days_in_month(year, 12) do
    if Integer.mod(14 + 11 * year, 30) < 11 do
      30
    else
      29
    end
  end

  def days_in_month(_year, month) do
    if rem(month, 2) == 1 do
      30
    else
      29
    end
  end

  def valid_date?(year, month, day) do
    month in 1..12 and day in 1..days_in_month(year, month)
  end

  def related_gregorian_year(year, _month, _day) do
    {gregorian_year, _month, _day} = Calendar.ISO.date_from_iso_days(first_day(year))
    gregorian_year
  end

  def day_of_week(year, month, day, starting_on) do
    {days, _fraction} = naive_datetime_to_iso_days(year, month, day, 0, 0, 0, {0, 0})
    {year, month, day} = Calendar.ISO.date_from_iso_days(days)
    Calendar.ISO.day_of_week(year, month, day, starting_on)
  end

  defdelegate date_to_string(year, month, day), to: Calendar.ISO
  defdelegate day_rollover_relative_to_midnight_utc, to: Calendar.ISO

  def naive_datetime_to_iso_days(year, month, day, hour, minute, second, microsecond) do
    days = first_day(year) + 29 * (month - 1) + div(month, 2) + day - 1
    {days, Calendar.ISO.time_to_day_fraction(hour, minute, second, microsecond)}
  end

  def naive_datetime_from_iso_days({days, fraction}) do
    year = Integer.floor_div(30 * (days - @epoch) + 10_646, 10_631)
    {month, day} = month_and_day(year, days - first_day(year) + 1, 1)
    {hour, minute, second, microsecond} = Calendar.ISO.time_from_day_fraction(fraction)
    {year, month, day, hour, minute, second, microsecond}
  end

  defp first_day(year) do
    @epoch + (year - 1) * 354 + Integer.floor_div(3 + 11 * year, 30)
  end

  defp month_and_day(year, day, month) do
    days = days_in_month(year, month)

    if day <= days do
      {month, day}
    else
      month_and_day(year, day - days, month + 1)
    end
  end
end
