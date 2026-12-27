if Localize.Nif.available?() do
  defmodule Localize.Locale.LocaleDataIcuTest do
    @moduledoc """
    What CLDR says of a locale beside its names and formats, against ICU's
    answers: the first day and the first week of its year, its weekend, its
    measurement system and paper size, its direction and its quotation marks.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    # ICU's weeks begin with Sunday.
    @days [7, 1, 2, 3, 4, 5, 6]

    test "a locale's week, measurement, direction and quotation marks are ICU's" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([])
    end

    defp cases(language_tag, id) do
      [
        {:week, ["week", id], fn -> week(language_tag) end},
        {:measure, ["measure", id], fn -> measure(language_tag) end},
        {:delimit, ["delimit", id], fn -> delimit(language_tag) end}
      ]
    end

    defp week(language_tag) do
      with {:ok, first_day} <- Localize.Calendar.first_day_for_locale(language_tag),
           {:ok, min_days} <- Localize.Calendar.min_days_for_locale(language_tag),
           {:ok, territory} <- Localize.Territory.territory_from_locale(language_tag),
           {:ok, weekend} <- Localize.Calendar.weekend(territory) do
        {:ok,
         "#{rem(first_day, 7) + 1}|#{min_days}|#{Enum.map_join(@days, &in_week(&1, weekend))}"}
      end
    end

    defp in_week(day, weekend) do
      if day in weekend do
        "1"
      else
        "0"
      end
    end

    defp measure(language_tag) do
      with {:ok, system} <- Localize.Unit.measurement_system_from_locale(language_tag),
           {:ok, paper} <-
             Localize.Unit.measurement_system_from_locale(language_tag, :paper_size),
           {:ok, direction} <- Localize.Locale.direction(language_tag) do
        {:ok, "#{system}|#{paper}|#{direction}"}
      end
    end

    defp delimit(language_tag) do
      with {:ok, main} <- Localize.quote("text", locale: language_tag),
           {:ok, inner} <- Localize.quote("text", locale: language_tag, format: :variant) do
        {:ok, Enum.map_join([main, inner], "|", &String.replace(&1, "text", "|"))}
      end
    end
  end
end
