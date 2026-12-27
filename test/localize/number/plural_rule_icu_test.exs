if Localize.Nif.available?() do
  defmodule Localize.Number.PluralRuleIcuTest do
    @moduledoc """
    The plural categories Localize gives numbers against the ones ICU gives
    them, cardinal and ordinal. The two are the same everywhere.
    """

    use ExUnit.Case, async: true

    alias Localize.Number.PluralRule
    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    @integers Enum.to_list(0..130) ++
                [200, 201, 211, 300, 1000, 1001, 1002, 1011, 2000, 10_000, 100_000] ++
                [1_000_000, 1_000_001, 2_000_000, 1_000_000_000, -1, -2, -21]

    # The digits after the decimal sign count, so "1.0" is not "1".
    @fractions ~w(0.0 0.1 0.5 1.0 1.1 1.2 1.5 1.6 1.7 2.0 2.1 2.5 3.4 5.0 10.0 10.1 11.0
      21.1 100.1 0.01 1.00 1.01 1.02 1.03 1.21 2.05 1000000.0 1.000 1.001 0.001)

    test "a number has the category ICU gives it" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([])
    end

    defp cases(language_tag, id) do
      integers =
        for type <- [:cardinal, :ordinal], integer <- @integers do
          request = [Atom.to_string(type), "precision-integer", Integer.to_string(integer)]
          one_case(language_tag, id, type, integer, request)
        end

      fractions =
        for digits <- @fractions do
          [_integer, fraction] = String.split(digits, ".")
          precision = "." <> String.duplicate("0", String.length(fraction))
          request = ["cardinal", precision, digits]
          one_case(language_tag, id, :cardinal, Decimal.new(digits), request)
        end

      integers ++ fractions
    end

    defp one_case(language_tag, id, type, number, request) do
      {{type, number}, ["plural", id | request],
       fn ->
         category = PluralRule.plural_type(number, locale: language_tag, type: type)
         {:ok, Atom.to_string(category)}
       end}
    end
  end
end
