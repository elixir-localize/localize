defmodule Localize.Number.RbnfRuleProcessorTest do
  use ExUnit.Case, async: true

  @en_context %{locale: :en, plural_locale: :en}

  alias Localize.Number
  alias Localize.Number.Rbnf
  alias Localize.Number.Rbnf.Rule

  describe "Rule.tokenize/1" do
    test "tokenizes a definition with a conditional and modulo call" do
      assert {:ok, tokens, 1} = Rule.tokenize("twenty[->>]")

      assert {:conditional_start, 1, ~c"["} in tokens
      assert {:modulo_call, 1, ~c">"} in tokens
      assert {:conditional_end, 1, ~c"]"} in tokens
    end

    test "tokenizes quotient calls" do
      assert {:ok, tokens, 1} = Rule.tokenize("<< hundred[ >>]")
      assert {:quotient_call, 1, ~c"<"} in tokens
    end

    test "accepts a Rule struct and tokenizes its definition" do
      rule = struct!(Rule, definition: "minus >>")
      assert {:ok, tokens, 1} = Rule.tokenize(rule)
      assert {:modulo_call, 1, ~c">"} in tokens
    end

    test "strips a single leading apostrophe" do
      assert {:ok, tokens_with, 1} = Rule.tokenize("'minus")
      assert {:ok, tokens_without, 1} = Rule.tokenize("minus")
      assert tokens_with == tokens_without
    end
  end

  describe "Rule.parse/1" do
    test "parses a literal with an optional modulo conditional" do
      assert Rule.parse("twenty[->>]") ==
               {:ok, [literal: "twenty", conditional: [literal: "-", modulo: nil]]}
    end

    test "parses quotient, literal, and conditional modulo" do
      assert Rule.parse("<< hundred[ >>]") ==
               {:ok,
                [
                  quotient: nil,
                  literal: " hundred",
                  conditional: [literal: " ", modulo: nil]
                ]}
    end

    test "parses a decimal-format call" do
      assert Rule.parse("=#,##0=") == {:ok, [call: {:format, "#,##0"}]}
    end

    test "parses a named ruleset call" do
      assert Rule.parse("=%spellout-numbering=") ==
               {:ok, [call: {:rule, :spellout_numbering}]}
    end

    test "parses an empty definition to an empty list" do
      assert Rule.parse("") == {:ok, []}
      assert Rule.parse([]) == {:ok, []}
    end

    test "returns a parser error for an unterminated construct" do
      assert {:error, {1, :localize_rbnf_parser, _reason}} = Rule.parse("twenty[->>];")
    end
  end

  describe "spellout ordinal rulesets" do
    test "English ordinals" do
      assert Number.to_string(0, format: :spellout_ordinal) == {:ok, "zeroth"}
      assert Number.to_string(1, format: :spellout_ordinal) == {:ok, "first"}
      assert Number.to_string(21, format: :spellout_ordinal) == {:ok, "twenty-first"}
      assert Number.to_string(100, format: :spellout_ordinal) == {:ok, "one hundredth"}

      assert Number.to_string(1234, format: :spellout_ordinal) ==
               {:ok, "one thousand two hundred thirty-fourth"}
    end

    test "English negative ordinal synthesizes a minus prefix" do
      assert Number.to_string(-5, format: :spellout_ordinal) == {:ok, "minus fifth"}
    end

    test "German ordinal" do
      assert Number.to_string(3, format: :spellout_ordinal, locale: "de") == {:ok, "dritte"}

      assert Number.to_string(21, format: :spellout_ordinal, locale: "de") ==
               {:ok, "ein­und­zwanzigste"}
    end

    test "French ordinal" do
      # French has no public unmarked `spellout-ordinal`, so the family
      # resolves to the masculine. "unième" is the private
      # `%%spellout-ordinal` helper, used inside "vingt-et-unième".
      assert Number.to_string(1, format: :spellout_ordinal, locale: "fr") == {:ok, "premier"}

      assert Number.to_string(21, format: :spellout_ordinal, locale: "fr") ==
               {:ok, "vingt-et-unième"}
    end

    test "Spanish gendered ordinals" do
      assert Number.to_string(2, format: :spellout_ordinal_masculine, locale: "es") ==
               {:ok, "segundo"}

      assert Number.to_string(1, format: :spellout_ordinal_feminine, locale: "es") ==
               {:ok, "primera"}
    end

    test "English verbose rulesets" do
      assert Number.to_string(123, format: :spellout_cardinal_verbose) ==
               {:ok, "one hundred and twenty-three"}

      assert Number.to_string(123, format: :spellout_ordinal_verbose) ==
               {:ok, "one hundred and twenty-third"}
    end
  end

  describe "spellout numbering year" do
    test "English years split into century pairs" do
      assert Number.to_string(1999, format: :spellout_numbering_year) ==
               {:ok, "nineteen ninety-nine"}

      assert Number.to_string(2026, format: :spellout_numbering_year) ==
               {:ok, "twenty twenty-six"}
    end

    test "negative year keeps the minus word" do
      assert Number.to_string(-47, format: :spellout_numbering_year) ==
               {:ok, "minus forty-seven"}
    end

    test "French year form" do
      assert Number.to_string(1999, format: :spellout_numbering_year, locale: "fr") ==
               {:ok, "dix-neuf-cent quatre-vingt-dix-neuf"}
    end
  end

  describe "roman numerals" do
    test "upper case values" do
      assert Number.to_string(4, format: :roman_upper) == {:ok, "IV"}
      assert Number.to_string(49, format: :roman_upper) == {:ok, "XLIX"}
      assert Number.to_string(2026, format: :roman_upper) == {:ok, "MMXXVI"}
      assert Number.to_string(3999, format: :roman_upper) == {:ok, "MMMCMXCIX"}
    end

    test "lower case values" do
      assert Number.to_string(12, format: :roman_lower) == {:ok, "xii"}
      assert Number.to_string(1988, format: :roman_lower) == {:ok, "mcmlxxxviii"}
    end

    test "zero uses the N (nulla) symbol" do
      assert Number.to_string(0, format: :roman_upper) == {:ok, "N"}
    end

    test "5000 uses the U+2181 ROMAN NUMERAL FIVE THOUSAND symbol" do
      assert Number.to_string(5000, format: :roman_upper) == {:ok, "ↁ"}
    end

    test "negative value is prefixed with U+2212 MINUS SIGN" do
      assert Number.to_string(-3, format: :roman_upper) == {:ok, "−III"}
    end
  end

  describe "generic :spellout and :ordinal resolution" do
    test ":spellout resolves for improper fractions" do
      assert Number.to_string(3.25, format: :spellout) == {:ok, "three point two five"}
    end

    test ":ordinal resolves to the digits ordinal ruleset" do
      assert Number.to_string(42, format: :ordinal) == {:ok, "42nd"}
    end

    test ":spellout accepts a Decimal" do
      assert Number.to_string(Decimal.new("123"), format: :spellout) ==
               {:ok, "one hundred twenty-three"}
    end

    test "values beyond the rule range fall back to the decimal format" do
      assert Number.to_string(12_345_678_901_234_567_890, format: :spellout) ==
               {:ok, "12,345,678,901,234,567,890"}
    end
  end

  describe "what is kept between calls" do
    test "a family is resolved for each locale and grammatical option" do
      for _call <- 1..2 do
        assert Rbnf.to_string(1, :spellout_ordinal, locale: :de) == {:ok, "erste"}

        assert Rbnf.to_string(1, :spellout_ordinal,
                 locale: :de,
                 grammatical_gender: :neuter,
                 grammatical_case: :dative
               ) == {:ok, "erstem"}

        assert Rbnf.to_string(1, :spellout, locale: :en) == {:ok, "one"}
      end
    end

    test "a caller's own rule name is not kept" do
      name = "no-such-rule-#{System.unique_integer([:positive])}"

      assert {:error, _exception} = Rbnf.to_string(1, name, locale: :en)
      assert Localize.FormatCache.lookup({:rbnf_family, :en, name, []}) == :miss
    end

    test "a rule's definition is parsed once and read back as it was parsed" do
      definition = "<<hundred[>>]"

      assert Rule.parsed(definition) == Rule.parse(definition)
      assert Rule.parsed(definition) == Rule.parse(definition)
    end

    test "a definition that is words alone is itself, and is not kept" do
      for definition <- ["seven", "vingt-et-un", "sieben und", "семь", "七"] do
        assert Rule.parsed(definition) == {:ok, [literal: definition]}
        assert Rule.parsed(definition) == Rule.parse(definition)
        assert Localize.FormatCache.lookup({:rbnf_rule, definition}) == :miss
      end
    end

    test "a definition with any syntax in it is parsed" do
      for definition <- ["", "'e ", "→→", "a→→", "←← a", "x[y]", "7", "=%a=", "a,b"] do
        assert Rule.parsed(definition) == Rule.parse(definition)
      end
    end

    test "every rule of a locale is read as the parser reads it" do
      for locale <- [:en, :de, :fr, :ja, :ru, :und] do
        {:ok, language_tag} = Localize.validate_locale(locale)
        {:ok, groups} = Localize.Locale.get(language_tag, [:rbnf])

        for {_group, rule_sets} <- groups, {_name, %{rules: rules}} <- rule_sets, rule <- rules do
          assert Rule.parsed(rule.definition) == Rule.parse(rule.definition)
        end
      end
    end
  end

  describe "rule name errors" do
    test "unknown ruleset returns UnknownRbnfRuleError" do
      assert {:error, %Localize.UnknownRbnfRuleError{rule_name: :spellout_bogus}} =
               Number.to_string(12, format: :spellout_bogus)
    end

    test "ruleset valid in one locale is an error in another" do
      assert {:ok, _formatted} =
               Number.to_string(2, format: :spellout_ordinal_masculine, locale: "es")

      assert {:error, %Localize.UnknownRbnfRuleError{}} =
               Number.to_string(2, format: :spellout_ordinal_masculine, locale: "en")
    end
  end

  describe "rule_names_for_locale/1" do
    test "English exposes the standard public rulesets" do
      {:ok, names} = Localize.Number.Rbnf.rule_names_for_locale(:en)

      for name <- ["spellout_cardinal", "spellout_ordinal", "digits_ordinal"] do
        assert name in names
      end
    end
  end

  describe "Processor.process/5 with rule maps of its own" do
    alias Localize.Number.Rbnf.Processor

    defp units do
      [
        %{
          base_value: 0,
          radix: 10,
          definition: "zero",
          range: "undefined",
          divisor: 1
        },
        %{
          base_value: 1,
          radix: 10,
          definition: "one",
          range: 2,
          divisor: 1
        },
        %{
          base_value: 2,
          radix: 10,
          definition: "two",
          range: "undefined",
          divisor: 1
        },
        %{
          base_value: 20,
          radix: 10,
          definition: "twenty[->>]",
          range: "undefined",
          divisor: 10
        }
      ]
    end

    test "returns an error when no rule matches" do
      assert Processor.process(5, "empty", [], %{}) ==
               {:error, "No matching rule for 5 in empty"}
    end

    test "selects rules by integer base value" do
      all_rule_sets = %{"units" => %{rules: units()}}

      assert Processor.process(0, "units", units(), all_rule_sets) == {:ok, "zero"}
      assert Processor.process(1, "units", units(), all_rule_sets) == {:ok, "one"}
      assert Processor.process(20, "units", units(), all_rule_sets) == {:ok, "twenty"}
    end

    test "applies a conditional modulo remainder" do
      all_rule_sets = %{"units" => %{rules: units()}}

      assert Processor.process(21, "units", units(), all_rule_sets) == {:ok, "twenty-one"}
    end

    # TR35: "When the number is an even multiple of the rule's divisor, and no
    # | symbol is used, omit the text", or with one "use the text and rules
    # between the | symbol, and the end square bracket". The divisor of a rule
    # whose base value is 0 is 1, which divides every whole number. ICU writes
    # the text before the | for all of them.
    test "omits the optional text of a rule whose base value is 0" do
      rules = [
        %{base_value: 0, radix: 10, definition: "=0=[ more]", range: "undefined", divisor: 1}
      ]

      for number <- [0, 1, 5, 10, 205] do
        assert Processor.process(number, "optional", rules, %{"optional" => %{rules: rules}}) ==
                 {:ok, Integer.to_string(number)}
      end
    end

    test "writes the alternative text of a rule whose base value is 0" do
      rules = [
        %{base_value: 0, radix: 10, definition: "[ | is ]=0=", range: "undefined", divisor: 1}
      ]

      for number <- [0, 1, 5, 10, 205] do
        assert Processor.process(number, "optional", rules, %{"optional" => %{rules: rules}}) ==
                 {:ok, " is #{number}"}
      end
    end

    # TR35: "Binary-search the rule list for the rule with the highest base
    # value less than or equal to the number. If that rule has two
    # substitutions, its base value is not an even multiple of its divisor,
    # and the number *is* an even multiple of the rule's divisor, use the
    # rule that precedes it in the rule list."
    test "rolls back from a rule of two substitutions to the rule before it" do
      rules =
        units() ++
          [
            %{
              base_value: 100,
              radix: 10,
              definition: "<< hundred",
              range: "undefined",
              divisor: 100
            },
            %{
              base_value: 101,
              radix: 10,
              definition: "<< hundred and >>",
              range: "undefined",
              divisor: 100
            }
          ]

      all_rule_sets = %{"units" => %{rules: rules}}

      assert Processor.process(200, "units", rules, all_rule_sets) == {:ok, "two hundred"}
      assert Processor.process(201, "units", rules, all_rule_sets) == {:ok, "two hundred and one"}
      assert Processor.process(100, "units", rules, all_rule_sets) == {:ok, "one hundred"}
    end

    # A rule of one substitution is the rule for the number, by the same
    # sentence, whatever its base value: its remainder is formatted though
    # it is nothing. ICU rolls back from it too. No rule set of CLDR's is
    # given such a number.
    test "does not roll back from a rule of one substitution" do
      rules =
        Enum.take(units(), 3) ++
          [
            %{base_value: 10, radix: 10, definition: "ten", range: "undefined", divisor: 10},
            %{base_value: 11, radix: 10, definition: "ten->>", range: "undefined", divisor: 10}
          ]

      all_rule_sets = %{"units" => %{rules: rules}}

      assert Processor.process(10, "units", rules, all_rule_sets) == {:ok, "ten"}
      assert Processor.process(12, "units", rules, all_rule_sets) == {:ok, "ten-two"}
      assert Processor.process(20, "units", rules, all_rule_sets) == {:ok, "ten-zero"}
    end

    test "a -x rule formats negative numbers" do
      rules = [
        %{
          base_value: "-x",
          radix: 10,
          definition: "minus >>",
          range: "undefined",
          divisor: 1
        }
        | units()
      ]

      all_rule_sets = %{"units" => %{rules: rules}}

      assert Processor.process(-2, "units", rules, all_rule_sets) == {:ok, "minus two"}
    end

    test "fractions use the 0.x rule and synthesize a minus sign" do
      rules = [
        %{
          base_value: "0.x",
          radix: 10,
          definition: "point >>",
          range: "undefined",
          divisor: 1
        },
        %{
          base_value: "x.x",
          radix: 10,
          definition: "<< point >>",
          range: "undefined",
          divisor: 1
        }
        | units()
      ]

      all_rule_sets = %{"units" => %{rules: rules}}

      assert Processor.process(0.5, "units", rules, all_rule_sets) == {:ok, "point two"}
      assert Processor.process(-0.5, "units", rules, all_rule_sets) == {:ok, "-point two"}
      assert Processor.process(2.5, "units", rules, all_rule_sets) == {:ok, "two point two"}
    end

    test "an unparseable definition returns an error" do
      rules = [
        %{
          base_value: 0,
          radix: 10,
          definition: "=%",
          range: "undefined",
          divisor: 1
        }
      ]

      assert {:error, "Failed to parse rule: " <> _rest} =
               Processor.process(0, "bad", rules, %{})
    end

    test "a decimal-format call formats with the pattern" do
      rules = [
        %{
          base_value: 0,
          radix: 10,
          definition: "=#,##0=",
          range: "undefined",
          divisor: 1
        }
      ]

      assert Processor.process(1234, "fmt", rules, %{}, @en_context) == {:ok, "1,234"}
    end

    # The plural forms of a `$(cardinal,…)$` substitution are the words of the
    # locale the rule set came from, so the rules that choose among them must
    # be that locale's too — not the requested locale's, which may have a
    # different set of categories (#55).
    test "a plural-keyed substitution selects with :plural_locale, not :locale" do
      rules = [
        %{
          base_value: 1_000_000,
          radix: 10,
          definition:
            "←←$(cardinal,one{ MILLION}few{ MILLIONA}many{ MILLIONOV}other{ MILLIONA})$",
          range: "undefined",
          divisor: 1_000_000
        },
        %{base_value: 0, radix: 10, definition: "=#,##0=", range: "undefined", divisor: 1}
      ]

      # Russian puts 2 in :few and 5 in :many; English puts both in :other.
      russian = %{locale: :en, plural_locale: :ru}
      english = %{locale: :en, plural_locale: :en}

      all_sets = %{"m" => %{rules: rules}}

      assert {:ok, two_ru} = Processor.process(2_000_000, "m", rules, all_sets, russian)
      assert {:ok, five_ru} = Processor.process(5_000_000, "m", rules, all_sets, russian)
      assert {:ok, two_en} = Processor.process(2_000_000, "m", rules, all_sets, english)

      assert String.ends_with?(two_ru, "MILLIONA")
      assert String.ends_with?(five_ru, "MILLIONOV")
      assert String.ends_with?(two_en, "MILLIONA")
      refute five_ru == String.replace(two_ru, "2", "5")
    end

    test "ruleset calls resolve string, atom, dashed and underscored names" do
      call_rules = [
        %{
          base_value: 0,
          radix: 10,
          definition: "=%units=",
          range: "undefined",
          divisor: 1
        }
      ]

      assert Processor.process(2, "call", call_rules, %{"units" => %{rules: units()}}) ==
               {:ok, "two"}

      assert Processor.process(2, "call", call_rules, %{units: %{rules: units()}}) ==
               {:ok, "two"}

      dashed_rules = [
        %{
          base_value: 0,
          radix: 10,
          definition: "=%my-units=",
          range: "undefined",
          divisor: 1
        }
      ]

      assert Processor.process(2, "call2", dashed_rules, %{"my-units" => %{rules: units()}}) ==
               {:ok, "two"}

      assert Processor.process(2, "call2", dashed_rules, %{"my_units" => %{rules: units()}}) ==
               {:ok, "two"}
    end

    test "the highest rule that applies is found in whatever order the rules are listed" do
      all_rule_sets = %{"units" => %{rules: units()}}

      for number <- [0, 1, 2, 9, 20, 21, 29],
          rules <- [Enum.reverse(units()), Enum.shuffle(units())] do
        assert Processor.process(number, "units", rules, all_rule_sets) ==
                 Processor.process(number, "units", units(), all_rule_sets)
      end
    end

    test "a name in two groups of rule sets is the public one's, whichever comes first" do
      call_rules = [
        %{base_value: 0, radix: 10, definition: "=%units=", range: "undefined", divisor: 1}
      ]

      helper = [
        %{base_value: 0, radix: 10, definition: "helper", range: "undefined", divisor: 1}
      ]

      public = %{units: %{access: :public, rules: units()}}
      private = %{units: %{access: :private, rules: helper}}

      for groups <- [[public, private], [private, public]] do
        assert Processor.process(2, "call", call_rules, groups) == {:ok, "two"}
      end
    end

    test "a missing ruleset is an error" do
      call_rules = [
        %{
          base_value: 0,
          radix: 10,
          definition: "=%units=",
          range: "undefined",
          divisor: 1
        }
      ]

      assert Processor.process(2, "call", call_rules, %{}) ==
               {:error, "Rule set \"units\" not found"}
    end
  end
end
