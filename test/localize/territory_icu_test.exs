if Localize.Nif.available?() do
  defmodule Localize.TerritoryIcuTest do
    @moduledoc """
    The territories each region holds, and the other codes of each territory,
    against ICU's.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag timeout: 1_800_000
    @moduletag :nif

    # CLDR's groupings, which overlap the regions beside them. ICU keeps them
    # apart from the regions a region is divided into.
    @groupings ~w(EU EZ UN 003 019 202 419 QU)

    test "a region holds the territories, and has the codes, that ICU gives it" do
      codes = Localize.Territory.territory_codes()
      territories = Localize.Territory.known_territories()
      answers = Icu.answers(Enum.map(territories, &["region", "#{&1}"]))

      differences =
        for {territory, {:ok, answer}} <- Enum.zip(territories, answers),
            [held, numeric, alpha3] = String.split(answer, "|"),
            ours = held(territory),
            icu = {String.split(held), String.pad_leading(numeric, 3, "0"), alpha3},
            not same?(ours, codes[territory], icu) do
          {territory, ours, codes[territory], icu}
        end

      assert [] = differences
    end

    defp same?(ours, codes, {held, numeric, alpha3}) do
      Enum.empty?(held -- ours) and Enum.empty?((ours -- held) -- @groupings) and
        same_code?(codes[:numeric], numeric) and same_code?(codes[:alpha3], alpha3)
    end

    # CLDR gives ISO's codes and its own for a few territories that have none,
    # and ICU answers "-1" or nothing for a code it does not have. CLDR has none
    # for the Canary Islands or for Ceuta and Melilla, where ICU has its own.
    defp same_code?(ours, icu) do
      is_nil(ours) or icu in [ours, "", "0-1"]
    end

    defp held(territory) do
      case Localize.Territory.children(territory) do
        {:ok, children} -> Enum.map(children, &Atom.to_string/1)
        {:error, _exception} -> []
      end
    end
  end
end
