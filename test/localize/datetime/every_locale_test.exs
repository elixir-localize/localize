defmodule Localize.DateTime.EveryLocaleTest do
  @moduledoc """
  What must be true of dates, times and datetimes in every locale, whatever
  CLDR's data says and without ICU to compare with: the parts join to the
  string, and the string is read back as the value it was written from.

  The locales are those the suite installs, or every locale with
  `LOCALIZE_CONFORMANCE=all` (see `Localize.Test.ConformanceLocales`).
  """

  use ExUnit.Case, async: true

  alias Localize.Test.ConformanceLocales

  @moduletag :conformance
  @moduletag timeout: 1_800_000

  @datetimes [~N[2026-11-18 14:05:09], ~N[2026-01-05 00:30:00], ~N[2027-06-30 12:00:00]]

  # A time needs a zone for its long and full formats.
  @formats [
    {Localize.Date, [:short, :medium, :long, :full]},
    {Localize.Time, [:short, :medium]},
    {Localize.DateTime, [:short, :medium]}
  ]

  test "the parts of a date, a time and a datetime join to the string" do
    assert_none(fn language_tag ->
      for {module, value, format} <- cases(),
          options = [locale: language_tag, format: format],
          string = module.to_string!(value, options),
          joined = Enum.map_join(module.to_parts!(value, options), & &1.value),
          joined != string do
        {module, format, string, joined}
      end
    end)
  end

  test "a date, a time and a datetime are read back" do
    assert_none(fn language_tag ->
      for {module, value, format} <- cases(),
          string = module.to_string!(value, locale: language_tag, format: format),
          read = module.parse(string, locale: language_tag),
          read != {:ok, written(value, format)} do
        {module, format, string, read}
      end
    end)
  end

  defp cases do
    for datetime <- @datetimes, {module, formats} <- @formats, format <- formats do
      {module, value(module, datetime), format}
    end
  end

  defp value(Localize.Date, datetime) do
    NaiveDateTime.to_date(datetime)
  end

  defp value(Localize.Time, datetime) do
    NaiveDateTime.to_time(datetime)
  end

  defp value(Localize.DateTime, datetime) do
    datetime
  end

  # No short time of CLDR's writes seconds.
  defp written(%{second: _second} = value, :short) do
    %{value | second: 0}
  end

  defp written(value, _format) do
    value
  end

  defp assert_none(defects) do
    found =
      ConformanceLocales.all()
      |> Task.async_stream(&{&1.matched_locale_id, defects.(&1)}, timeout: :infinity)
      |> Enum.flat_map(fn {:ok, {locale_id, found}} -> Enum.map(found, &{locale_id, &1}) end)

    assert [] = Enum.take(found, 40)
  end
end
