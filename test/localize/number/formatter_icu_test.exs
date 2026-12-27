if Localize.Nif.available?() do
  defmodule Localize.Number.FormatterIcuTest do
    @moduledoc """
    Numbers and amounts formatted by Localize against the same formatted by
    ICU: decimals, percents, compact and scientific forms, and currencies by
    symbol, code and name.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @numbers ~w(0 1 -1 5 21 1000 -1000 999.6 1040 1100 1500 2000 999999 1000000 12345678901 0.5 0.005 1234.5678 -1234567.891)

    @not_numbers ~w(NaN Infinity -Infinity)

    # ICU's own default is six fraction digits, where CLDR's pattern has three.
    @kinds [
      decimal: {".###", []},
      percent: {"percent scale/100 precision-integer", [format: :percent]},
      compact_short: {"compact-short", [format: :decimal_short]},
      compact_long: {"compact-long", [format: :decimal_long]},
      scientific: {"scientific .######", [format: :scientific, max_fractional_digits: 6]},
      dollars: {"currency/USD", [currency: :USD]},
      accounting: {"currency/USD sign-accounting", [currency: :USD, format: :accounting]},
      yen: {"currency/JPY", [currency: :JPY]},
      dinars: {"currency/KWD", [currency: :KWD]},
      euro_code: {"currency/EUR unit-width-iso-code", [currency: :EUR, currency_symbol: :iso]},
      euro_narrow: {"currency/EUR unit-width-narrow", [currency: :EUR, currency_symbol: :narrow]},
      franc_name: {"currency/CHF unit-width-full-name", [currency: :CHF, format: :currency_long]},
      dollars_short: {"currency/USD compact-short", [currency: :USD, format: :currency_short]}
    ]

    test "a number is written as ICU writes it, or for a reason TR35 or CLDR gives" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([
        &scientific_pattern?/1,
        &not_a_number?/1,
        &broken_digit?/1,
        &inherited_pattern?/1,
        &no_compact_form?/1,
        &name_before_number?/1,
        &name_in_own_script?/1,
        &currency_pattern?/1
      ])
    end

    defp cases(language_tag, id) do
      for {kind, {skeleton, options}} <- @kinds, digits <- @numbers ++ @not_numbers do
        {{kind, digits}, ["number", id, skeleton, digits],
         fn -> written(digits, language_tag, options) end}
      end
    end

    defp written(digits, locale, options) do
      Localize.Number.to_string(Decimal.new(digits), [locale: locale] ++ options)
    end

    # The locale's own scientific pattern, "[#E0]" in Hindi, where ICU writes
    # every locale's scientific notation with the pattern "#E0".
    defp scientific_pattern?(%{label: {:scientific, digits}, locale: language_tag, icu: icu}) do
      written(digits, language_tag, format: "#E0", max_fractional_digits: 6) == {:ok, icu}
    end

    defp scientific_pattern?(_difference) do
      false
    end

    # TR35 on NaN: "This is the only value for which the prefixes and suffixes
    # are not used". ICU writes "NaN%" and "$NaN".
    defp not_a_number?(%{label: {_kind, "NaN"}, locale: language_tag, ours: ours, icu: icu}) do
      written("NaN", language_tag, []) == {:ok, ours} and String.contains?(icu, ours)
    end

    defp not_a_number?(_difference) do
      false
    end

    # ICU breaks a digit outside the Basic Multilingual Plane in an exponent of
    # two digits, writing half of it, which is no text at all.
    defp broken_digit?(%{icu: icu}) do
      String.contains?(icu, "\uFFFD")
    end

    # CLDR's Asturian long pattern from a thousand million up is inherited,
    # which is the short pattern: "12G". ICU has none and writes the pattern
    # for millions.
    defp inherited_pattern?(%{label: {:compact_long, digits}, locale: language_tag, ours: ours}) do
      written(digits, language_tag, format: :decimal_short) == {:ok, ours}
    end

    defp inherited_pattern?(_difference) do
      false
    end

    # CLDR's Venetian pattern for one thousand is "0", for which TR35 has the
    # number written in its normal format. ICU divides it, and writes "1" for
    # 1000.
    defp no_compact_form?(%{
           label: {kind, digits},
           locale: %{language: :vec},
           ours: ours,
           icu: icu
         })
         when kind in [:compact_short, :dollars_short] do
      {:ok, normal} =
        written(digits, :vec, max_fractional_digits: 0, minimum_grouping_digits: 2)

      String.starts_with?(ours, normal) and String.replace(icu, ~r/[^\d-]/, "") in ["1", "-1"]
    end

    defp no_compact_form?(_difference) do
      false
    end

    # CLDR's Burmese pattern for an amount with a name is "{1} {0}": the name
    # and then the number, which ICU writes the other way.
    defp name_before_number?(%{label: {:franc_name, _digits}, ours: ours, icu: icu}) do
      case String.split(icu, " ", parts: 2) do
        [number, name] -> ours == name <> " " <> number
        _no_name -> false
      end
    end

    defp name_before_number?(_difference) do
      false
    end

    # Montenegrin Serbian in Cyrillic, whose names ICU takes from the locale's
    # data in Latin script.
    defp name_in_own_script?(%{locale: %{script: :Cyrl}, ours: ours, icu: icu}) do
      ours =~ ~r/\p{Cyrillic}/u and not (icu =~ ~r/\p{Cyrillic}/u)
    end

    defp name_in_own_script?(_difference) do
      false
    end

    # Known defect, plans/conformance-testing.md: CLDR gives the
    # euro a pattern and separators of its own in the English locales of
    # Europe, which are those of `en`, and Localize's locale data leaves them
    # out.
    defp currency_pattern?(%{locale: %{language: :en}, label: {kind, digits}, icu: icu})
         when kind in [:euro_code, :euro_narrow] do
      {_skeleton, options} = @kinds[kind]
      written(digits, :en, options) == {:ok, icu}
    end

    defp currency_pattern?(_difference) do
      false
    end
  end
end
