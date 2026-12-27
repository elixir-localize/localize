defmodule Localize.DateParseOrdinalTest do
  # Days written as ordinals, "15th", in dates and in ranges of dates. "th"
  # is also the short name of Thursday in English.
  use ExUnit.Case, async: true

  @reference [locale: :en, reference_date: ~D[2026-06-01]]

  test "an ordinal names a day and no weekday" do
    for day <- 1..31 do
      {:ok, ordinal} = Localize.Number.to_string(day, format: :digits_ordinal, locale: :en)

      for text <- [ordinal, String.upcase(ordinal)] do
        assert {text, fields(Localize.Date.parse(text, [as: :map] ++ @reference))} ==
                 {text, %{day: day}}
      end
    end
  end

  test "an ordinal keeps the weekday written before it" do
    for {name, weekday} <- [{"Thursday", 4}, {"Friday", 5}, {"Mon", 1}] do
      assert fields(Localize.Date.parse(name <> " 15th", [as: :map] ++ @reference)) ==
               %{day: 15, day_of_week: weekday}
    end

    assert {:ok, ~D[2026-05-15]} = Localize.Date.parse("Fri 15th May 2026", @reference)
    assert {:error, _} = Localize.Date.parse("Fri 16th May 2026", @reference)
  end

  test "a time follows an ordinal" do
    assert fields(Localize.DateTime.parse("15th at 3pm", locale: :en, as: :map)) ==
             %{day: 15, hour: 15}
  end

  test "a weekday written apart, or asked for by the format, is read" do
    weekday = %{day: 15, day_of_week: 4}

    assert fields(Localize.Date.parse("15 Th", [as: :map] ++ @reference)) == weekday
    assert fields(Localize.Date.parse("Th 15", [as: :map] ++ @reference)) == weekday

    assert fields(Localize.Date.parse("15Th", [as: :map, format: "dEEEEEE"] ++ @reference)) ==
             weekday
  end

  test "a range is read with ordinals as with plain numbers" do
    for {ordinals, numbers} <- [
          {"June 4th – 6th, 2026", "June 4 – 6, 2026"},
          {"June 1st – 3rd", "June 1 – 3"},
          {"15th – 17th June", "15 – 17 June"},
          {"June 15th – July 17th", "June 15 – July 17"},
          {"4th June – 6th July 2026", "4 June – 6 July 2026"}
        ] do
      assert {:ok, range} = Localize.Interval.parse(ordinals, @reference)
      assert {ordinals, {:ok, range}} == {ordinals, Localize.Interval.parse(numbers, @reference)}
    end

    assert {:ok, {%{day: 15} = from, %{day: 17} = to}} =
             Localize.Interval.parse("Friday 15th – 17th", [as: :map] ++ @reference)

    assert from.day_of_week == 5
    refute Map.has_key?(to, :day_of_week)
  end

  defp fields({:ok, fields}) do
    Map.delete(fields, :calendar)
  end

  defp fields(error) do
    error
  end
end
