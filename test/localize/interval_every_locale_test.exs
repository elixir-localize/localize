defmodule Localize.IntervalEveryLocaleTest do
  @moduledoc """
  What must be true of intervals in every locale, whatever CLDR's data says and
  without ICU to compare with: the parts join to the string, and the string of
  an interval of dates is read back as the dates it was written from.

  The locales are those the suite installs, or every locale with
  `LOCALIZE_CONFORMANCE=all` (see `Localize.Test.ConformanceLocales`).
  """

  use ExUnit.Case, async: true

  alias Localize.Interval
  alias Localize.Test.ConformanceLocales

  @moduletag :conformance
  @moduletag timeout: 1_800_000

  @dates [
    {~D[2026-11-05], ~D[2026-11-18]},
    {~D[2026-11-18], ~D[2027-02-03]},
    {~D[2026-01-05], ~D[2026-03-09]}
  ]

  @times [
    {~T[08:05:00], ~T[10:30:00]},
    {~T[09:05:00], ~T[14:30:00]},
    {~N[2026-11-18 08:05:00], ~N[2026-11-18 14:30:00]},
    {~N[2026-11-18 08:05:00], ~N[2026-11-20 14:30:00]}
  ]

  # CLDR's pattern for two months of one year in these languages leaves out the
  # first month: 5 January to 9 March is "5 – 9 Machi 2026".
  @month_left_out [:sw, :rw]

  test "the parts of an interval join to its string" do
    assert_none(fn language_tag ->
      for {from, to} <- @dates ++ @times,
          format <- [:short, :medium],
          options = [locale: language_tag, format: format],
          string = Interval.to_string!(from, to, options),
          joined = Enum.map_join(Interval.to_parts!(from, to, options), & &1.value),
          joined != string do
        {format, string, joined}
      end
    end)
  end

  test "an interval of dates is read back" do
    assert_none(fn language_tag ->
      for {from, to} <- @dates,
          format <- [:short, :medium, :long],
          string = Interval.to_string!(from, to, locale: language_tag, format: format),
          read = Interval.parse(string, locale: language_tag),
          read != {:ok, Date.range(from, to)},
          not month_left_out?(language_tag, from, to) do
        {format, string, read}
      end
    end)
  end

  test "CLDR's Swahili and Kinyarwanda intervals still leave out a month" do
    for locale <- @month_left_out do
      string = Interval.to_string!(~D[2026-01-05], ~D[2026-03-09], locale: locale, format: :long)
      month = Localize.Date.to_string!(~D[2026-01-05], locale: locale, format: "MMMM")
      refute String.contains?(string, month)
    end
  end

  defp month_left_out?(%{language: language}, from, to) do
    language in @month_left_out and from.year == to.year and from.month != to.month
  end

  defp assert_none(defects) do
    found =
      ConformanceLocales.all()
      |> Task.async_stream(&{&1.matched_locale_id, defects.(&1)}, timeout: :infinity)
      |> Enum.flat_map(fn {:ok, {locale_id, found}} -> Enum.map(found, &{locale_id, &1}) end)

    assert [] = Enum.take(found, 40)
  end
end
