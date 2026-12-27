if Localize.Nif.available?() do
  defmodule Localize.Number.FormatterRangeIcuTest do
    @moduledoc """
    Ranges of numbers, amounts and units formatted by Localize against the same
    formatted by ICU.

    TR35's "Number Range Formatting" and ICU part in four places, and Localize
    follows TR35 in each. Each is a reason below.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @ranges [
      {"3", "5"},
      {"5", "3"},
      {"0", "1"},
      {"1", "2"},
      {"3", "3"},
      {"1000", "1500"},
      {"1.5", "2.5"},
      {"2.9999", "3.0001"},
      {"-3", "5"},
      {"-5", "-3"}
    ]

    @numbers [
      decimal: {".###", []},
      percent: {"percent scale/100 precision-integer", [format: :percent]},
      compact_short: {"compact-short", [format: :decimal_short]},
      compact_long: {"compact-long", [format: :decimal_long]},
      dollars: {"currency/USD", [currency: :USD]},
      yen_code: {"currency/JPY unit-width-iso-code", [currency: :JPY, currency_symbol: :iso]},
      franc_name: {"currency/CHF unit-width-full-name", [currency: :CHF, format: :currency_long]},
      dollars_short: {"currency/USD compact-short", [currency: :USD, format: :currency_short]}
    ]

    @units [
      {"meter", :long, "full-name"},
      {"day", :long, "full-name"},
      {"meter", :short, "short"},
      {"celsius", :short, "short"}
    ]

    @compact [:compact_short, :compact_long, :dollars_short]

    # The spaces, dashes and tildes a range pattern is made of.
    @between ~r/[\s\x{200E}\x{200F}\x{061C}]*[-–‒—～〜~至][\s\x{200E}\x{200F}\x{061C}]*/u

    @minus ~r/[-−]/u

    test "a range is written as ICU writes it, or for a reason TR35 gives" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([
        &dash_space?/1,
        &unit_shared?/1,
        &sign_kept?/1,
        &compact_kept?/1,
        &end_category?/1,
        &approximately_sign?/1,
        &name_before_number?/1,
        &name_in_own_script?/1,
        &no_compact_form?/1
      ])
    end

    defp cases(language_tag, id) do
      numbers =
        for {kind, {skeleton, options}} <- @numbers, {first, last} <- @ranges do
          {{kind, first, last}, ["range", id, skeleton, first, last],
           fn -> number_range(first, last, [locale: language_tag] ++ options) end}
        end

      units =
        for {unit, format, width} <- @units, {first, last} <- @ranges do
          skeleton = "unit/#{unit} unit-width-#{width} .######"

          {{{unit, format}, first, last}, ["range", id, skeleton, first, last],
           fn -> unit_range(first, last, unit, locale: language_tag, format: format) end}
        end

      numbers ++ units
    end

    defp number_range(first, last, options) do
      Localize.Number.to_range_string(Decimal.new(first), Decimal.new(last), options)
    end

    defp unit_range(first, last, unit, options) do
      Localize.Unit.to_range_string(
        Localize.Unit.new!(Decimal.new(first), unit),
        Localize.Unit.new!(Decimal.new(last), unit),
        [max_fractional_digits: 6] ++ options
      )
    end

    # TR35: "insert a non-breaking space (U+00A0)", and where the lower number
    # ends or the upper begins "with a character other than a digit". ICU
    # inserts U+0020, and also where the lower number begins with a sign.
    defp dash_space?(%{ours: ours, icu: icu}) do
      unspaced(ours) == unspaced(icu)
    end

    # TR35 collapses a unit both numbers end with, whatever their signs and
    # compact forms. ICU does so only where those are the same.
    defp unit_shared?(%{label: {kind, first, last}, locale: language_tag, icu: icu})
         when is_atom(kind) do
      {_skeleton, options} = @numbers[kind]
      options = [locale: language_tag, collapse: :none] ++ options

      case number_range(first, last, options) do
        {:ok, in_full} -> unspaced(in_full) == unspaced(icu)
        {:error, _exception} -> false
      end
    end

    defp unit_shared?(_difference) do
      false
    end

    # ICU collapses the sign with the unit, or alone where the locale writes it
    # with a direction mark, so that -5 to -3 reads as -5 to 3: "-500–300%".
    # TR35 collapses units, and a sign is not one.
    defp sign_kept?(%{label: {_kind, "-5", "-3"}, ours: ours, icu: icu}) do
      signs(ours) == signs(icu) + 1 and numbers(ours) == numbers(icu)
    end

    defp sign_kept?(_difference) do
      false
    end

    # TR35: "Never collapse scientific or compact notation. This is to avoid
    # producing ambiguous strings". ICU writes "1–1,5 Tausend".
    defp compact_kept?(%{label: {kind, "1000", "1500"}, ours: ours, icu: icu})
         when kind in @compact do
      numbers(ours) == numbers(icu) and String.length(ours) > String.length(icu)
    end

    defp compact_kept?(_difference) do
      false
    end

    # TR35: "If there is no value for a <start,end> pair, the default result is
    # end". ICU takes `other`, so ours is the string ICU's rule would give only
    # with the category of the last number.
    defp end_category?(%{locale: language_tag, label: {_kind, first, last}, ours: ours, icu: icu}) do
      language = Atom.to_string(language_tag.language)

      ranges =
        Localize.SupplementalData.plural_ranges()
        |> Enum.filter(&(language in &1.locales))
        |> Enum.flat_map(& &1.ranges)

      [from, to] = Enum.map([first, last], &category(&1, language_tag))

      not Enum.any?(ranges, &(&1.start == from and &1.end == to)) and
        numbers(ours) == numbers(icu)
    end

    # The categories of the numbers as written: an amount has two fraction
    # digits, so either is looked for.
    defp category(digits, language_tag) do
      Localize.Number.PluralRule.plural_type(Decimal.new(digits), locale: language_tag)
    end

    # CLDR's approximately sign for Wolof is a hyphen, which is its minus sign
    # too, so "-3" would be both. Localize writes CLDR's approximately pattern.
    defp approximately_sign?(%{locale: %{language: :wo}, ours: ours, icu: icu}) do
      String.replace(ours, "~", "-") == icu
    end

    defp approximately_sign?(_difference) do
      false
    end

    # As in `Localize.Number.FormatterIcuTest`.
    defp name_before_number?(%{label: {:franc_name, _first, _last}, ours: ours, icu: icu}) do
      case Regex.run(~r/\A(.*\p{Nd})\s(\P{Nd}+)\z/u, icu, capture: :all_but_first) do
        [numbers, name] -> unspaced(ours) == unspaced(name <> " " <> numbers)
        nil -> false
      end
    end

    defp name_before_number?(_difference) do
      false
    end

    defp name_in_own_script?(%{locale: %{script: :Cyrl}, ours: ours, icu: icu}) do
      not (ours =~ ~r/\p{Latin}/u) and icu =~ ~r/\p{Latin}/u and numbers(ours) == numbers(icu)
    end

    defp name_in_own_script?(_difference) do
      false
    end

    # CLDR's Venetian pattern for one thousand is "0", for which TR35 has the
    # number written in its normal format. ICU writes "1" for 1000.
    defp no_compact_form?(%{locale: %{language: :vec}, ours: "1000" <> _ours, icu: "1" <> icu}) do
      not String.starts_with?(icu, "000")
    end

    defp no_compact_form?(_difference) do
      false
    end

    defp unspaced(range) do
      Regex.replace(@between, range, fn between -> String.replace(between, ~r/\s/u, "") end)
    end

    defp signs(range) do
      @minus
      |> Regex.scan(range)
      |> length()
    end

    defp numbers(range) do
      ~r/\p{Nd}+/u
      |> Regex.scan(range)
      |> List.flatten()
    end
  end
end
