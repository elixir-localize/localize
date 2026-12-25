defmodule Localize.Number.PluralRuleDispatchTest do
  use ExUnit.Case, async: true

  alias Localize.Number.PluralRule
  alias Localize.Number.PluralRule.Compiler

  doctest Localize.Number.PluralRule

  # These languages have plural rules of their own in CLDR but no main
  # locale, so their data is the root's. The root's single category masked
  # their rules, and `bal` took Urdu's through matching.
  describe "a locale whose data is the root's" do
    test "takes its language's plural rules where CLDR has them" do
      alias Localize.Number.PluralRule.Cardinal

      assert Enum.map([1, 2, 3, 11], &Cardinal.plural_rule(&1, :ars)) == [:one, :two, :few, :many]
      assert Cardinal.plural_rule(1, :ny) == :one
      assert Cardinal.plural_rule(1, :bal) == :one
      assert Cardinal.plural_rule(1, :an) == :one
      assert Cardinal.plural_rules_for(:ny) |> Keyword.keys() |> Enum.sort() == [:one, :other]
    end

    test "takes the root's rules when the root is asked for, or the language has none" do
      alias Localize.Number.PluralRule.Cardinal

      for locale <- ["und", "und-u-nu-latn", "tlh"] do
        assert {locale, Cardinal.plural_rule(1, locale)} == {locale, :other}
      end
    end

    test "takes its language's rules for a script CLDR has no locale for" do
      # TR35 does not apply the non-likely-script rule to plurals.
      assert PluralRule.plural_type(2, locale: "ru-Latn") == :few
    end
  end

  describe "plural_type/2 with the Elixir backend" do
    test "defaults to the current locale and cardinal type" do
      assert PluralRule.plural_type(1) == :one
      assert PluralRule.plural_type(2) == :other
    end

    test "a Decimal with a fractional representation is :other in English" do
      assert PluralRule.plural_type(Decimal.new("1.0"), locale: "en") == :other
    end

    test "a float that is not an integer is :other in English" do
      assert PluralRule.plural_type(1.5, locale: "en") == :other
    end

    test "Russian cardinal categories" do
      assert PluralRule.plural_type(2, locale: "ru") == :few
      assert PluralRule.plural_type(5, locale: "ru") == :many
    end

    test "Arabic cardinal categories cover zero, two, and many" do
      assert PluralRule.plural_type(0, locale: "ar") == :zero
      assert PluralRule.plural_type(2, locale: "ar") == :two
      assert PluralRule.plural_type(11, locale: "ar") == :many
      assert PluralRule.plural_type(100, locale: "ar") == :other
    end

    test "ordinal type is dispatched to the Ordinal module" do
      assert PluralRule.plural_type(3, locale: "en", type: :ordinal) == :few
      assert PluralRule.plural_type(11, locale: "en", type: :ordinal) == :other
      assert PluralRule.plural_type(3, locale: "cy", type: :ordinal) == :few
    end

    test "an invalid locale returns an UnknownPluralRulesError" do
      assert {:error, %Localize.UnknownPluralRulesError{locale_id: "zz-invalid"}} =
               PluralRule.plural_type(1, locale: "zz-invalid")
    end
  end

  describe "plural_type/2 with the NIF backend" do
    @describetag :nif

    test "returns the plural category for a valid locale" do
      if Localize.Nif.available?() do
        # Regression: the NIF backend used to leak the NIF's `{:ok, atom}`
        # tuple while the Elixir backend returned the bare atom. Both
        # backends now return the bare category atom per the @spec.
        assert PluralRule.plural_type(1, locale: "en", backend: :nif) == :one
      end
    end

    test "returns the same bare atom as the Elixir backend" do
      if Localize.Nif.available?() do
        assert PluralRule.plural_type(2, locale: "ru", backend: :nif) ==
                 PluralRule.plural_type(2, locale: "ru", backend: :elixir)

        assert PluralRule.plural_type(2, locale: "ru", backend: :nif) == :few
      end
    end

    test "an invalid locale returns an InvalidLocaleError" do
      if Localize.Nif.available?() do
        assert {:error, %Localize.InvalidLocaleError{}} =
                 PluralRule.plural_type(1, locale: "zz-bogus", backend: :nif)
      end
    end

    test "both backends give every number the same category" do
      decimals =
        ~w(1.0 1.00 2.0 1.10 0.0 21.0 1000000.0 -1.0 1E3 1E15 1E-7 1E-1200) ++
          ["1.000000000000000000000000000001", "Infinity", "NaN"]

      numbers =
        [0, 1, 2, 5, 21, 1_000_000, Integer.pow(10, 15), Integer.pow(10, 40)] ++
          [1.0, 1.5, 1.0004, 0.0005, 1.2e-7, 1.0e20] ++ Enum.map(decimals, &Decimal.new/1)

      for locale <- [:en, :fr, :ru, :lv, :lt, :da, :ar, :cy, :pt],
          type <- [:cardinal, :ordinal],
          number <- numbers do
        options = [locale: locale, type: type]
        nif = PluralRule.plural_type(number, [backend: :nif] ++ options)

        assert {locale, type, number, nif} ==
                 {locale, type, number, PluralRule.plural_type(number, options)}
      end
    end

    test "a large number, an infinity and an invalid type are as in the Elixir backend" do
      if Localize.Nif.available?() do
        for number <- [4_294_967_297, Integer.pow(10, 40), Decimal.new("Infinity")],
            backend <- [:nif, :elixir] do
          assert PluralRule.plural_type(number, locale: "en", backend: backend) == :other
        end

        for type <- [:bogus, {1}], backend <- [:nif, :elixir] do
          assert {:error, %Localize.InvalidValueError{value: ^type, expected: :plural_type}} =
                   PluralRule.plural_type(1, locale: "en", type: type, backend: backend)
        end
      end
    end
  end

  describe "Compiler.tokenize/1 and Compiler.parse/1" do
    test "tokenizes a rule definition" do
      assert {:ok, tokens, _end_line} = Compiler.tokenize("n is 1")
      assert [{:operand, 1, ~c"n"}, {:is_op, 1, ~c"is"}, {:integer, 1, 1}] = tokens
    end

    test "parses a token list" do
      {:ok, tokens, _end_line} = Compiler.tokenize("n is 1")
      assert {:ok, [rule: {:==, _, [{:n, _, _}, 1]}]} = Compiler.parse(tokens)
    end

    test "parses a binary definition with a range" do
      assert {:ok, [rule: {:within, _, [{:n, _, _}, {:.., _, [2, 4]}]}]} =
               Compiler.parse("n = 2..4")
    end
  end
end
