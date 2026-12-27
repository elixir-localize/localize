if Localize.Nif.available?() do
  defmodule Localize.DateTime.RelativeIcuTest do
    @moduledoc """
    Relative times formatted by Localize against the same formatted by ICU, for
    every unit and three weekdays, in each style, with names ("yesterday") and
    with numbers alone.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @units ~w(year quarter month week day hour minute second mon thu sun)a

    @styles [standard: "long", short: "short", narrow: "narrow"]

    @offsets [-3, -2, -1, 0, 1, 2, 3, 5, 21, -1234, 12_345]

    test "a relative time is written as ICU writes it, or for a reason TR35 gives" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([&minimum_grouping?/1])
    end

    defp cases(language_tag, id) do
      for unit <- @units,
          {style, icu_style} <- @styles,
          names <- ["auto", "numeric"],
          offset <- @offsets do
        options = [locale: language_tag, unit: unit, format: style] ++ numeric(names)

        {{unit, style, names, offset},
         ["relative", id, icu_style, names, Atom.to_string(unit), Integer.to_string(offset)],
         fn -> Localize.DateTime.Relative.to_string(offset, options) end}
      end
    end

    defp numeric("numeric") do
      [numeric: :always]
    end

    defp numeric("auto") do
      []
    end

    # CLDR's `minimumGroupingDigits` leaves "1234" ungrouped in `es`, and TR35
    # gives it to every number the locale's pattern groups. ICU writes "1234"
    # alone and "hace 1.234 minutos" in a relative time.
    defp minimum_grouping?(%{locale: language_tag, label: label, ours: ours, icu: icu}) do
      {_unit, _style, _names, offset} = label
      {:ok, number} = Localize.Number.to_string(abs(offset), locale: language_tag)

      {:ok, grouped} =
        Localize.Number.to_string(abs(offset), locale: language_tag, use_grouping: :always)

      number != grouped and String.contains?(ours, number) and
        String.replace(ours, number, grouped) == icu
    end
  end
end
