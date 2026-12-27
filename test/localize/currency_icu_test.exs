if Localize.Nif.available?() do
  defmodule Localize.CurrencyIcuTest do
    @moduledoc """
    The symbols and names of every currency against the ones ICU gives, in each
    plural category the name has a form for.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @plurals [:one, :two, :few, :many, :other]

    test "a currency has the symbols and names ICU gives it" do
      {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      codes = Map.keys(currencies)

      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases(&1, &2, codes))
      |> Icu.assert_explained([&name_in_own_script?/1])
    end

    defp cases(language_tag, id, codes) do
      {:ok, currencies} = Localize.Currency.currencies_for_locale(language_tag)

      for code <- codes, {name, text} <- names(currencies[code]) do
        text = text || Atom.to_string(code)
        {{code, name}, ["currency", id, "#{code}", "#{name}"], fn -> {:ok, text} end}
      end
    end

    # A currency a locale does not name goes by its code.
    defp names(nil) do
      [symbol: nil, narrow: nil, name: nil, other: nil]
    end

    defp names(currency) do
      counts = currency.count || %{}

      plurals =
        for plural <- @plurals do
          {plural, counts[plural] || counts[:other] || currency.name}
        end

      [
        symbol: currency.symbol,
        narrow: currency.narrow_symbol || currency.symbol,
        name: currency.name
      ] ++ plurals
    end

    # Montenegrin Serbian in Cyrillic, whose names ICU takes from the locale's
    # data in Latin script.
    defp name_in_own_script?(%{locale: %{script: :Cyrl}, ours: ours, icu: icu}) do
      ours =~ ~r/\p{Cyrillic}/u and not (icu =~ ~r/\p{Cyrillic}/u)
    end

    defp name_in_own_script?(_difference) do
      false
    end
  end
end
