defmodule Localize.Number.PluralRule.OrdinalTest do
  use ExUnit.Case, async: true

  doctest Localize.Number.PluralRule.Ordinal

  alias Localize.Number.PluralRule.Ordinal

  test "ordinal plural rule for English integers" do
    assert Ordinal.plural_rule(1, "en") == :one
    assert Ordinal.plural_rule(2, "en") == :two
    assert Ordinal.plural_rule(3, "en") == :few
    assert Ordinal.plural_rule(4, "en") == :other
    assert Ordinal.plural_rule(11, "en") == :other
    assert Ordinal.plural_rule(12, "en") == :other
    assert Ordinal.plural_rule(13, "en") == :other
    assert Ordinal.plural_rule(21, "en") == :one
    assert Ordinal.plural_rule(22, "en") == :two
    assert Ordinal.plural_rule(23, "en") == :few
    assert Ordinal.plural_rule(100, "en") == :other
    assert Ordinal.plural_rule(101, "en") == :one
    assert Ordinal.plural_rule(102, "en") == :two
    assert Ordinal.plural_rule(103, "en") == :few
  end

  test "ordinal pluralize with substitutions for English" do
    substitutions = %{one: "st", two: "nd", few: "rd", other: "th"}
    assert Ordinal.pluralize(1, "en", substitutions) == "st"
    assert Ordinal.pluralize(2, "en", substitutions) == "nd"
    assert Ordinal.pluralize(3, "en", substitutions) == "rd"
    assert Ordinal.pluralize(4, "en", substitutions) == "th"
  end

  test "an exact value matches only a number equal to it" do
    substitutions = %{1 => "first", one: "st", two: "nd", few: "rd", other: "th"}

    for number <- [1, 1.0, Decimal.new("1"), Decimal.new("1.00")] do
      assert {number, Ordinal.pluralize(number, "en", substitutions)} == {number, "first"}
    end

    # Each of these is 1.0 as a float.
    for digits <- ["0.99999999999999999999", "1.00000000000000000001"] do
      assert {digits, Ordinal.pluralize(Decimal.new(digits), "en", substitutions)} ==
               {digits, "th"}
    end
  end

  test "a compact float mantissa shows no trailing zero" do
    assert Ordinal.plural_rule({1.0, 0}, "en") == :one
    assert Ordinal.plural_rule({Decimal.new("1.5"), 1}, "en") == :other
  end

  test "NaN and both infinities select :other" do
    for number <- [Decimal.new("NaN"), Decimal.new("Infinity"), Decimal.new("-Infinity")],
        locale <- ["en", "cy", "it", "kk"] do
      assert Ordinal.plural_rule(number, locale) == :other
    end
  end

  test "a Decimal from 2^53 up selects as the same integer does" do
    for digits <- [
          "12345678901234567891",
          "12345678901234567892",
          "12345678901234567893",
          "12345678901234567811"
        ] do
      assert Ordinal.plural_rule(Decimal.new(digits), "en") ==
               Ordinal.plural_rule(String.to_integer(digits), "en")
    end

    assert Ordinal.plural_rule(Decimal.new("12345678901234567891"), "en") == :one
    assert Ordinal.plural_rule(Decimal.new("12345678901234567811"), "en") == :other
  end

  test "ordinal plural rule for Welsh" do
    assert Ordinal.plural_rule(0, "cy") == :zero
    assert Ordinal.plural_rule(7, "cy") == :zero
    assert Ordinal.plural_rule(1, "cy") == :one
    assert Ordinal.plural_rule(2, "cy") == :two
    assert Ordinal.plural_rule(3, "cy") == :few
    assert Ordinal.plural_rule(4, "cy") == :few
    assert Ordinal.plural_rule(5, "cy") == :many
    assert Ordinal.plural_rule(6, "cy") == :many
  end

  test "ordinal plural rule for Japanese (always :other)" do
    assert Ordinal.plural_rule(0, "ja") == :other
    assert Ordinal.plural_rule(1, "ja") == :other
    assert Ordinal.plural_rule(100, "ja") == :other
  end

  test "available_locale_names returns a non-empty sorted list" do
    locales = Ordinal.available_locale_names()
    assert is_list(locales)
    assert locales != []
    assert locales == Enum.sort(locales)
    assert :en in locales
  end

  test "plural_rules_for returns rules for a known locale" do
    rules = Ordinal.plural_rules_for("en")
    assert is_list(rules)
    assert Keyword.has_key?(rules, :one)
    assert Keyword.has_key?(rules, :two)
    assert Keyword.has_key?(rules, :few)
    assert Keyword.has_key?(rules, :other)
  end

  test "error for unknown locale" do
    result = Ordinal.plural_rule(1, "xx-UNKNOWN")

    case result do
      {:error, %Localize.UnknownPluralRulesError{}} -> :ok
      {:error, _} -> :ok
    end
  end

  describe "the rule set functions" do
    test "every locale with ordinal rules has exactly one rule set" do
      locales =
        Ordinal.rule_sets()
        |> Map.values()
        |> List.flatten()

      assert Enum.sort(locales) == Enum.sort(Map.keys(Ordinal.plural_rules()))
      assert locales == Enum.uniq(locales)
    end

    test "a rule set function selects what plural_rule/2 selects for its locales" do
      numbers = Enum.to_list(0..200) ++ Enum.map(~w(0.0 1.0 1.5 2.30 11.1 101.01), &Decimal.new/1)

      for {function_name, locales} <- Ordinal.rule_sets(),
          locale <- locales,
          Ordinal.plural_rules_for(locale) == Ordinal.plural_rules()[locale],
          number <- numbers do
        {i, v, w, f, t} = operands(number)

        assert apply(Ordinal, function_name, [i, v, w, f, t, 0]) ==
                 Ordinal.plural_rule(number, locale),
               "#{function_name} for #{locale} / #{inspect(number)}"
      end
    end
  end

  defp operands(%Decimal{} = number) do
    Localize.Number.PluralRule.Operands.from_decimal(number)
  end

  defp operands(number) do
    Localize.Number.PluralRule.Operands.from_integer(number)
  end
end
