if Localize.Nif.available?() do
  defmodule Localize.Unit.FormatterIcuTest do
    @moduledoc """
    Units formatted by Localize against the same units formatted by ICU: every
    unit CLDR lists and compounds of each kind TR35 composes, in each style.

    ICU carries CLDR's data as Localize does, so the two write the same string
    but where ICU departs from TR35. `Localize.Test.UnitIcuComparison` tests
    each difference for one of those reasons, and one without a reason fails.

    The test runs wherever the ICU NIF is loaded, over the locales the suite
    installs. With `LOCALIZE_CONFORMANCE=all` it runs over every locale ICU has
    unit data for, which is done before a release and takes some minutes.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.UnitIcuComparison

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    # Zero, numbers of each plural form, one with a sign, one
    # with a fraction and one with groups, and one that gives each unit of a
    # mixed unit a number that is not zero.
    @numbers [0, 1, 2, 3, 5, 21, -2, 1.5, 2.2625, 1_234_567]

    test "a unit is written as ICU writes it, or for a reason TR35 gives" do
      units = UnitIcuComparison.units()

      results =
        ConformanceLocales.icu_unit_locales()
        |> Task.async_stream(&compared(&1, units), timeout: :infinity, ordered: false)
        |> Enum.flat_map(fn {:ok, result} -> result end)

      unexplained = for {:unexplained, locale, difference} <- results, do: {locale, difference}

      assert Enum.empty?(unexplained),
             "#{length(unexplained)} differences from ICU that TR35 does not explain, such as\n" <>
               Enum.map_join(Enum.take(unexplained, 20), "\n", &described/1)

      assert Enum.any?(results, &match?({:same, _locale, _count}, &1))
    end

    # The differences are kept and the rest only counted: a locale has several
    # thousand strings.
    defp compared(language_tag, units) do
      {unexplained, rest} =
        language_tag
        |> UnitIcuComparison.compare(units, @numbers)
        |> Enum.split_with(fn {result, _strings} -> result == :unexplained end)

      same = Enum.count(rest, fn {result, _strings} -> result == :same end)

      [
        {:same, language_tag.requested_locale_id, same}
        | for {:unexplained, strings} <- unexplained do
            {:unexplained, language_tag.requested_locale_id, strings}
          end
      ]
    end

    defp described({locale, {unit, style, number, ours, icu}}) do
      "  #{locale} #{number} #{unit} #{style}: #{inspect(ours)}, ICU #{inspect(icu)}"
    end
  end
end
