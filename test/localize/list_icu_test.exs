if Localize.Nif.available?() do
  defmodule Localize.ListIcuTest do
    @moduledoc """
    Lists formatted by Localize against the same lists formatted by ICU, in
    every style and with the items the Spanish and Hebrew conjunctions change
    before. The two are the same everywhere, so no difference has a reason.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @items [
      ["A"],
      ["A", "B"],
      ["A", "B", "C"],
      ["A", "B", "C", "D"],
      ["A", "B", "C", "D", "E"],
      ["5", "iglesia"],
      ["agua", "hielo"],
      ["a", "b", "hijo"],
      ["x", "octubre"],
      ["x", "8"],
      ["x", "11"],
      ["x", "1100"],
      ["a", "yeso"],
      ["אב", "גד"],
      ["אב", "5"],
      ["אב", "ab"]
    ]

    @styles [
      {"and", "wide", :standard},
      {"and", "short", :standard_short},
      {"and", "narrow", :standard_narrow},
      {"or", "wide", :or},
      {"or", "short", :or_short},
      {"or", "narrow", :or_narrow},
      {"units", "wide", :unit},
      {"units", "short", :unit_short},
      {"units", "narrow", :unit_narrow}
    ]

    test "a list is written as ICU writes it" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([])
    end

    defp cases(language_tag, id) do
      for {type, width, style} <- @styles, items <- @items do
        {{style, items}, ["list", id, type, width, Enum.join(items, "|")],
         fn -> Localize.List.to_string(items, locale: language_tag, list_style: style) end}
      end
    end
  end
end
