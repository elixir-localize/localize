defmodule Localize.Number.PluralRule.CardinalTest do
  use ExUnit.Case, async: true

  doctest Localize.Number.PluralRule.Cardinal

  alias Localize.Number.PluralRule.Cardinal

  test "cardinal plural rule for English integers" do
    assert Cardinal.plural_rule(0, "en") == :other
    assert Cardinal.plural_rule(1, "en") == :one
    assert Cardinal.plural_rule(2, "en") == :other
    assert Cardinal.plural_rule(5, "en") == :other
    assert Cardinal.plural_rule(100, "en") == :other
  end

  test "cardinal plural rule for Arabic integers" do
    assert Cardinal.plural_rule(0, "ar") == :zero
    assert Cardinal.plural_rule(1, "ar") == :one
    assert Cardinal.plural_rule(2, "ar") == :two
    assert Cardinal.plural_rule(3, "ar") == :few
    assert Cardinal.plural_rule(11, "ar") == :many
    assert Cardinal.plural_rule(100, "ar") == :other
  end

  test "cardinal plural rule for French integers" do
    assert Cardinal.plural_rule(0, "fr") == :one
    assert Cardinal.plural_rule(1, "fr") == :one
    assert Cardinal.plural_rule(2, "fr") == :other
    assert Cardinal.plural_rule(1_000_000, "fr") == :many
  end

  test "cardinal plural rule for Russian integers" do
    assert Cardinal.plural_rule(1, "ru") == :one
    assert Cardinal.plural_rule(2, "ru") == :few
    assert Cardinal.plural_rule(5, "ru") == :many
    assert Cardinal.plural_rule(21, "ru") == :one
    assert Cardinal.plural_rule(22, "ru") == :few
    assert Cardinal.plural_rule(25, "ru") == :many
  end

  test "cardinal plural rule for Japanese (always :other)" do
    assert Cardinal.plural_rule(0, "ja") == :other
    assert Cardinal.plural_rule(1, "ja") == :other
    assert Cardinal.plural_rule(100, "ja") == :other
  end

  test "cardinal pluralize with substitutions" do
    substitutions = %{one: "one", other: "other"}
    assert Cardinal.pluralize(1, "en", substitutions) == "one"
    assert Cardinal.pluralize(2, "en", substitutions) == "other"
  end

  test "non-integer decimal pluralization" do
    decimal = Decimal.new("1234.50")
    substitutions = %{one: "one", two: "two", other: "other"}
    assert Cardinal.pluralize(decimal, "en", substitutions) == "other"
  end

  test "cardinal plural rule for float" do
    # A float is read by its shortest digits, as ICU and ECMA-402 read it,
    # so 1.0 is "1" (v = 0) and :one in English, where the Decimal "1.0"
    # has a visible fraction digit and is :other.
    assert Cardinal.plural_rule(1.0, "en") == :one
    assert Cardinal.plural_rule(Decimal.new("1.0"), "en") == :other
    assert Cardinal.plural_rule(1.5, "en") == :other
    assert Cardinal.plural_rule(1.0001, "en") == :one
    assert Cardinal.plural_rule(2.0, "pl") == :few
    assert Cardinal.plural_rule(1.0e20, "en") == :other
  end

  test "a float whose fraction begins with a zero selects as its Decimal does" do
    for {number, locale, category} <- [
          {1.001, "hr", :one},
          {0.001, "sr", :one},
          {1.001, "lv", :one}
        ] do
      assert Cardinal.plural_rule(number, locale) == category
      assert Cardinal.plural_rule(Decimal.from_float(number), locale) == category
    end
  end

  # The categories `new Intl.PluralRules(locale, {roundingMode: "halfEven"})`
  # selects in Node 23. A tie in the fourth digit lies to one side in binary.
  test "a float is rounded by its shortest digits, as Intl rounds it" do
    for {locale, categories} <- [
          {"lv",
           %{0.0095 => :one, 0.0005 => :zero, 0.0015 => :other, 1.0005 => :one, 0.1005 => :one}},
          {"lt",
           %{0.0095 => :many, 0.0005 => :other, 0.0015 => :many, 1.0005 => :one, 1.9995 => :few}},
          {"mk",
           %{0.0095 => :one, 0.0005 => :other, 1.0005 => :one, 1.0015 => :other, 0.1005 => :one}},
          {"da",
           %{0.0095 => :one, 0.0005 => :other, 0.0015 => :one, 0.0025 => :one, 1.9995 => :other}}
        ],
        {number, category} <- categories do
      assert {locale, number, Cardinal.plural_rule(number, locale)} == {locale, number, category}
    end
  end

  test "a compact float mantissa shows no trailing zero" do
    assert Cardinal.plural_rule({1.0, 0}, "en") == :one
    assert Cardinal.plural_rule({Decimal.new("1.0"), 0}, "en") == :other
    assert Cardinal.plural_rule({1.0, 6}, "fr") == Cardinal.plural_rule({1, 6}, "fr")
  end

  test "NaN and both infinities select :other" do
    for number <- [Decimal.new("NaN"), Decimal.new("Infinity"), Decimal.new("-Infinity")],
        locale <- ["en", "fr", "ru", "ar", "lv"] do
      assert Cardinal.plural_rule(number, locale) == :other
    end
  end

  test "a Decimal from 2^53 up selects as the same integer does" do
    for {digits, locale} <- [
          {"12345678901234567891", "lv"},
          {"100000000000000000003", "ar"},
          {"100000000000000000011", "ru"},
          {"9007199254740993", "lt"}
        ] do
      integer = String.to_integer(digits)

      assert Cardinal.plural_rule(Decimal.new(digits), locale) ==
               Cardinal.plural_rule(integer, locale)
    end

    assert Cardinal.plural_rule(Decimal.new("12345678901234567891"), "lv") == :one
    assert Cardinal.plural_rule(Decimal.new("100000000000000000003"), "ar") == :few
    assert Cardinal.plural_rule(Decimal.new("12345678901234567891.5"), "lv") == :other
  end

  test "cardinal plural rule for Decimal" do
    assert Cardinal.plural_rule(Decimal.new("1"), "en") == :one
    assert Cardinal.plural_rule(Decimal.new("2"), "en") == :other
    assert Cardinal.plural_rule(Decimal.new("1.5"), "en") == :other
  end

  test "available_locale_names returns a non-empty sorted list" do
    locales = Cardinal.available_locale_names()
    assert is_list(locales)
    assert locales != []
    assert locales == Enum.sort(locales)
    assert :en in locales
  end

  test "plural_rules_for returns rules for a known locale" do
    rules = Cardinal.plural_rules_for("en")
    assert is_list(rules)
    assert Keyword.has_key?(rules, :one)
    assert Keyword.has_key?(rules, :other)
  end

  test "error for unknown locale" do
    result = Cardinal.plural_rule(1, "xx-UNKNOWN")

    case result do
      {:error, %Localize.UnknownPluralRulesError{}} -> :ok
      {:error, _} -> :ok
    end
  end

  # A string locale must resolve its likely subtags (via Localize.validate_locale/1)
  # so that region-specific CLDR rules apply. Portuguese (Portugal) differs from the
  # base `pt` (Brazil) rules at n = 0: pt-PT is :other, pt/pt-BR is :one. A previous
  # parse-and-canonicalize path left matched_locale_id nil and silently used base rules.
  test "string locale resolves region-specific rules (pt-PT vs pt)" do
    assert Cardinal.plural_rule(0, "pt-PT") == :other
    assert Cardinal.plural_rule(0, "pt") == :one
    assert Cardinal.plural_rule(0, "pt-BR") == :one
  end

  test "a string and an equivalent language tag select the same plural category" do
    for locale <- ["pt-PT", "es-419", "lv", "en"], number <- [0, 1, 2, 11] do
      {:ok, tag} = Localize.validate_locale(locale)

      assert Cardinal.plural_rule(number, locale) == Cardinal.plural_rule(number, tag),
             "mismatch for #{locale} / #{number}"
    end
  end

  describe "the rule set functions" do
    test "every locale with cardinal rules has exactly one rule set" do
      locales =
        Cardinal.rule_sets()
        |> Map.values()
        |> List.flatten()

      assert Enum.sort(locales) == Enum.sort(Map.keys(Cardinal.plural_rules()))
      assert locales == Enum.uniq(locales)
    end

    test "a rule set function selects what plural_rule/2 selects for its locales" do
      numbers = Enum.to_list(0..200) ++ Enum.map(~w(0.0 1.0 1.5 2.30 11.1 101.01), &Decimal.new/1)

      for {function_name, locales} <- Cardinal.rule_sets(),
          locale <- locales,
          Cardinal.plural_rules_for(locale) == Cardinal.plural_rules()[locale],
          number <- numbers do
        {i, v, w, f, t} = operands(number)

        assert apply(Cardinal, function_name, [i, v, w, f, t, 0]) ==
                 Cardinal.plural_rule(number, locale),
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

  # Icelandic "one" holds when t % 10 = 1 and t % 100 != 11. TR35 gives
  # "1.1201" t = 1201, which a fraction with a zero inside it once lost.
  test "a fraction with a zero inside it keeps that zero in t" do
    assert Cardinal.plural_rule(Decimal.new("1.1201"), "is") == :one
    assert Cardinal.plural_rule(Decimal.new("1.1211"), "is") == :other
    assert Cardinal.plural_rule(1.1201, "is", 4) == :one
  end
end
