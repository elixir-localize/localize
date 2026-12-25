defmodule Localize.Number.Rbnf.Processor do
  @moduledoc false

  # Runtime RBNF rule interpreter.
  #
  # Unlike ex_cldr which generates function clauses at compile time,
  # this processor interprets RBNF rules at runtime. A rule is parsed on
  # first use and kept in the format cache (`Rule.parsed/1`).

  alias Localize.Number.Rbnf.Rule
  alias Localize.Utils.Digits
  alias Localize.Utils.Helpers

  # A number with a fraction, which the fraction rules spell: a float, or a
  # `Decimal`, which keeps the digits a float would lose. A whole number is
  # an integer, or a float such as 1.0.
  defguardp is_fractional(number) when is_float(number) or is_struct(number, Decimal)

  defguardp is_negative(number)
            when (is_number(number) and number < 0) or
                   (is_struct(number, Decimal) and number.sign == -1)

  # # process/5
  # Processes a number through an RBNF rule set.
  #
  # ### Arguments
  # * `number` is an integer, a float or a finite `Decimal` that is no
  #   whole number.
  # * `rule_set_name` is the rule set's name, a string or an atom.
  # * `rules` is a list of rule maps from the locale data.
  # * `all_rule_sets` holds the rule sets of the locale, which rules
  #   call by name, as `rule_set/2` takes them.
  # * `context` is a map of two locale ids, threaded through the
  #   processor. `:locale` is the requested locale, whose number
  #   symbols format the digits and whose decimal separator picks
  #   the `x.x` or `x,x` rule. `:plural_locale` is the locale of
  #   the data the rule sets came from, whose plural rules select
  #   the forms of `$(cardinal,…)$` and `$(ordinal,…)$` — those
  #   forms are the data's own words, so the rules choosing among
  #   them have to be the data's too.
  #
  # ### Returns
  # * `{:ok, formatted_string}` or `{:error, reason}`.
  @spec process(number() | Decimal.t(), atom() | String.t(), list(), map() | [map()], %{
          locale: atom(),
          plural_locale: atom()
        }) ::
          {:ok, String.t()} | {:error, String.t()}
  def process(
        number,
        rule_set_name,
        rules,
        all_rule_sets,
        context \\ %{locale: :en, plural_locale: :en}
      ) do
    case find_matching_rule(number, rules, context) do
      nil ->
        {:error, "No matching rule for #{inspect(number)} in #{rule_set_name}"}

      rule ->
        process_matched_rule(number, rule, {rule_set_name, rules}, all_rule_sets, context)
    end
  end

  defp process_matched_rule(number, rule, {_name, rules} = rule_set, all_rule_sets, context) do
    rule_struct = to_rule_struct(rule)

    # Synthesize a leading "-" when a negative number falls
    # through to a *special-base* rule (`0.x`, `x.x`, `x,x`,
    # `Inf`, `NaN`) that isn't itself `-x`. Without this,
    # locales whose rule set lacks a `-x` rule (e.g. ko
    # `spellout-numbering`) silently drop the sign because the
    # body's `<<` and `>>>` operate on the absolute-valued
    # digits emitted by `Digits.to_digits/1`.
    #
    # We must NOT synthesize a minus when the matched rule has
    # an integer base value: those rules typically delegate via
    # `=%cardinal=` (e.g. ja `spellout-numbering` is one rule
    # `=%spellout-cardinal=`), and the cardinal rule set has
    # its own `-x` handler that produces the locale-correct
    # word ("マイナス"/"moins"/"minus"/etc.). Stripping the
    # sign here would hide that handler.
    need_minus =
      is_negative(number) and special_base_other_than_minus_x?(rule_struct.base_value)

    effective_number =
      if need_minus do
        magnitude(number)
      else
        number
      end

    case Rule.parsed(rule_struct.definition) do
      {:ok, parsed} ->
        result =
          do_rule(
            effective_number,
            rule_set,
            with_preceding_rule(rule_struct, parsed, rules),
            parsed,
            all_rule_sets,
            context
          )

        case result do
          {:error, _} = error -> error
          string when is_binary(string) and need_minus -> {:ok, "-" <> string}
          string -> {:ok, string}
        end

      {:error, reason} ->
        {:error, "Failed to parse rule: #{inspect(reason)}"}
    end
  end

  # A "special-base" rule is one whose base value is a TR35-defined
  # symbolic string rather than an integer: `-x`, `0.x`, `x.x`,
  # `x,x`, `Inf`, `NaN`. We use this to decide whether to
  # synthesize a leading minus on a fall-through path (see
  # `process/4`): integer-base rules typically delegate to another
  # rule set via `=%name=` which can find `-x` itself, but
  # special-base rules apply directly and don't recurse for the
  # sign.
  defp special_base_other_than_minus_x?(base) when is_binary(base) do
    base != "-x" and base in ["0.x", "x.x", "x,x", "Inf", "NaN"]
  end

  defp special_base_other_than_minus_x?(_) do
    false
  end

  # Stash the source-order preceding rule on the matched rule
  # struct so `:modulo_preceding` (TR35 `>>>`) can apply it for
  # integer modulo without re-running rule selection. Source
  # order is the order of the `rules` list, not that of the base values.
  # Only a rule that writes `>>>` reads it, and few do.
  defp with_preceding_rule(rule_struct, parsed, rules) do
    if operation?(parsed, [:modulo_preceding]) do
      %{rule_struct | preceding_rule: preceding_chain(rule_struct.base_value, rules)}
    else
      rule_struct
    end
  end

  # The chain is built all the way down, not one link. `>>>` formats the
  # remainder with the rule preceding the current one in source order, and
  # that rule may use `>>>` in turn. Japanese year digits are `1000: <<>>>`
  # over `100: <<>>>` over `10: <<>>>` over `0: =%spellout-numbering=`, and
  # 1001 spells "一〇〇一" only if each level can reach its own predecessor.
  # Linking a single level left the second `>>>` with none, so it fell back to
  # ordinary rule selection and lost a digit ("一〇一").
  defp preceding_chain(base_value, rules) do
    case Enum.find_index(rules, &(get_base_value(&1) == base_value)) do
      nil ->
        nil

      0 ->
        nil

      index ->
        preceding = Enum.at(rules, index - 1)

        preceding
        |> to_rule_struct()
        |> Map.put(:preceding_rule, preceding_chain(get_base_value(preceding), rules))
    end
  end

  # ── Rule matching ──────────────────────────────────────────

  defp find_matching_rule(number, rules, context) when is_negative(number) do
    # Look for -x rule first
    Enum.find(rules, fn rule ->
      base = get_base_value(rule)
      base == "-x"
    end) || find_matching_rule(magnitude(number), rules, context)
  end

  defp find_matching_rule(number, rules, context) when is_fractional(number) do
    # Per TR35: when the integer part is zero but the value is
    # non-zero (e.g. `0.05`), prefer the `0.x` rule if the locale
    # defines one. This is currently used by `ee` and `ko`. Falls
    # back to the locale-conventional `x.x`/`x,x` rule, then to
    # integer rule selection on the whole part.
    zero_x_rule =
      if whole(number) == 0 and number != 0.0 do
        Enum.find(rules, fn rule -> get_base_value(rule) == "0.x" end)
      end

    zero_x_rule || decimal_separator_rule(rules, context) ||
      find_matching_integer_rule(whole(number), rules)
  end

  defp find_matching_rule(number, rules, _context) when is_integer(number) do
    find_matching_integer_rule(number, rules)
  end

  # A locale may define both `x.x` and `x,x` — Catalan spells 0.5 as "zero
  # punt cinc" under one and "zero coma cinc" under the other — and the one
  # to use is the one matching the locale's own decimal separator. Taking
  # whichever appeared first in the rule list meant `ca`, `es` and every
  # other comma locale that ships both was spelled with the point form.
  defp decimal_separator_rule(rules, context) do
    preferred =
      if decimal_separator(context.locale) == "," do
        "x,x"
      else
        "x.x"
      end

    Enum.find(rules, &(get_base_value(&1) == preferred)) ||
      Enum.find(rules, &(get_base_value(&1) in ["x.x", "x,x"]))
  end

  defp decimal_separator(locale) do
    case Localize.Number.Symbol.number_symbols_for(locale) do
      {:ok, %{latn: %Localize.Number.Symbol{decimal: %{standard: separator}}}}
      when is_binary(separator) ->
        separator

      _no_latin_symbols ->
        "."
    end
  end

  # The rule of the highest base value not above the number whose range
  # allows it, or the rule for 0.
  defp find_matching_integer_rule(number, rules) do
    rules
    |> highest_applying(number, nil, -1)
    |> roll_back_rule(number, rules)
    |> Kernel.||(Enum.find(rules, &(get_base_value(&1) == 0)))
  end

  # Every rule is looked at, in whatever order they are listed: CLDR lists
  # them by ascending base value, and an application's own locale data
  # (`Localize.Locale.Transformer`) need not. Where two have the highest
  # base value the first is taken. A search runs for each part of a number,
  # so it is one pass that calls nothing.
  defp highest_applying(
         [%{base_value: base, range: range} = rule | rules],
         number,
         _found,
         highest
       )
       when is_integer(base) and base > highest and base <= number and
              (range == "undefined" or is_nil(range) or (is_integer(range) and number < range)) do
    highest_applying(rules, number, rule, base)
  end

  defp highest_applying([_other_rule | rules], number, found, highest) do
    highest_applying(rules, number, found, highest)
  end

  defp highest_applying([], _number, found, _highest) do
    found
  end

  # The rule of the highest integer base value below `limit`, or `nil`.
  defp highest_below([%{base_value: base} = rule | rules], limit, _found, highest)
       when is_integer(base) and base > highest and base < limit do
    highest_below(rules, limit, rule, base)
  end

  defp highest_below([_other_rule | rules], limit, found, highest) do
    highest_below(rules, limit, found, highest)
  end

  defp highest_below([], _limit, found, _highest) do
    found
  end

  # TR35's rule selection: "Binary-search the rule list for the rule with
  # the highest base value less than or equal to the number. If that rule
  # has two substitutions, its base value is not an even multiple of its
  # divisor, and the number *is* an even multiple of the rule's divisor, use
  # the rule that precedes it in the rule list."
  #
  # RBNF's standard idiom pairs a rule for exact multiples with one for the
  # same magnitude carrying a remainder, numbered one higher: Burmese has
  # `100: <<ရာ;` beside `101: <<ရာ့[>>];`, and Bulgarian `20: и <%…<десет;`
  # beside `21: <%…<десет >>;`. Selecting purely on "largest base value not
  # above the number" always picks the second, so 200 was spelled "နှစ်ရာ့"
  # with the remainder form's suffix and no remainder to justify it, and 40
  # became "четиридесет и нула" — "forty and zero". A base value that *is*
  # an even multiple needs no rollback: that rule's optional part already
  # omits itself.
  #
  # ICU rolls back from a rule with a remainder substitution, whether or
  # not it has a second one (`NFRule.shouldRollBack`). No number a rule set
  # of CLDR 49 is given tells the two apart: of the 339 rules with a
  # remainder and no quotient whose base value is no multiple of their
  # divisor, two hold a multiple of it, the last rules of root's
  # `%%cyrillic-lower-final` and `%%hebrew-0-99`, which are never given 100.
  defp roll_back_rule(nil, _number, _rules) do
    nil
  end

  defp roll_back_rule(rule, number, rules) do
    base = get_base_value(rule)
    divisor = get_divisor(rule)

    if rolls_back?(rule, number, base, divisor) do
      highest_below(rules, base, nil, -1) || rule
    else
      rule
    end
  end

  # A rule rolls back to the preceding one where its divisor divides the
  # number but not its own base value, and where it writes both of its
  # substitutions.
  defp rolls_back?(rule, number, base, divisor) do
    is_integer(divisor) and divisor > 0 and rem(number, divisor) == 0 and
      rem(base, divisor) != 0 and two_substitutions?(rule)
  end

  # True when the rule has its two substitutions: a quotient, `<<` or
  # `<%name<`, and a remainder, `>>`, `>%name>` or `>>>`. One in optional
  # text counts: a rule whose base value is not an even multiple of its
  # divisor is never split, so its brackets always render and the
  # substitution inside them always runs.
  defp two_substitutions?(rule) do
    case Rule.parsed(get_definition(rule) || "") do
      {:ok, parsed} ->
        operation?(parsed, [:modulo, :modulo_preceding]) and operation?(parsed, [:quotient])

      _unparseable ->
        false
    end
  end

  # Whether a parsed rule has any of `operations`, in its optional text or
  # outside it.
  defp operation?([{:conditional, argument} | parsed], operations) do
    operation?(argument, operations) or operation?(parsed, operations)
  end

  defp operation?([{:conditional_alternate, {present, absent}} | parsed], operations) do
    operation?(present, operations) or operation?(absent, operations) or
      operation?(parsed, operations)
  end

  defp operation?([{:literal, _text} | parsed], operations) do
    operation?(parsed, operations)
  end

  defp operation?([{operation, _argument} | parsed], operations) do
    operation in operations or operation?(parsed, operations)
  end

  defp operation?([], _operations) do
    false
  end

  defp get_definition(%Rule{definition: definition}) do
    definition
  end

  defp get_definition(rule) when is_map(rule) do
    rule[:definition]
  end

  defp get_divisor(%Rule{divisor: divisor}) do
    divisor
  end

  defp get_divisor(rule) when is_map(rule) do
    rule[:divisor]
  end

  # ── Rule execution ─────────────────────────────────────────

  # `rule_set` is the name and the rules of the set the rule is in, which
  # `<<` and `>>` apply again.
  defp do_rule(number, rule_set, rule, parsed, all_rule_sets, context) do
    parts =
      Enum.map(parsed, fn {operation, argument} ->
        do_operation(operation, number, rule_set, rule, argument, all_rule_sets, context)
      end)

    if all_text?(parts) do
      IO.iodata_to_binary(parts)
    else
      {:error, joined_errors(parts)}
    end
  end

  defp all_text?([part | parts]) do
    is_binary(part) and all_text?(parts)
  end

  defp all_text?([]) do
    true
  end

  defp joined_errors(parts) do
    parts
    |> Enum.reject(&is_binary/1)
    |> Enum.map_join(", ", fn {:error, message} -> message end)
  end

  # ── Operations ─────────────────────────────────────────────

  defp do_operation(:literal, _number, _rule_set, _rule, string, _all_sets, _context) do
    string
  end

  # Modulo for negative numbers (-x rule)
  defp do_operation(:modulo, number, rule_set, _rule, argument, all_sets, context)
       when is_negative(number) do
    case argument do
      {:rule, rule_name} ->
        apply_named_rule_set(magnitude(number), rule_name, all_sets, context)

      nil ->
        apply_rule_set(magnitude(number), rule_set, all_sets, context)

      {:format, format} ->
        format_with_pattern(magnitude(number), format, context)
    end
  end

  # Modulo for a number with a fraction (fraction processing).
  #
  # The `nil` arg case is the common one: `>>` on a fraction →
  # spell each digit. The `{:rule, _}` and `{:format, _}` cases
  # are exercised by a small number of locales (e.g. ky's
  # `%spellout-cardinal x.x: ←← бүтүн →%%z-spellout-fraction→`).
  # TR35 specifies a numerator/denominator algorithm for those
  # cases; we provide non-crashing best-effort handling here and
  # leave the full algorithm as a follow-up.
  defp do_operation(:modulo, number, rule_set, _rule, nil, all_sets, context)
       when is_fractional(number) do
    format_fraction(number, rule_set, all_sets, " ", context)
  end

  defp do_operation(:modulo, number, _rule_set, _rule, {:rule, rule_name}, all_sets, context)
       when is_fractional(number) do
    # Full TR35 fraction-with-rule numerator/denominator
    # algorithm: rule selection runs against the denominator
    # (smallest power of the radix ≥ the fractional part's
    # reciprocal), and `<<` in the matched rule body substitutes
    # the numerator. Used by ky `%%z-spellout-fraction`
    # (`x.x: ←← бүтүн →%%z-spellout-fraction→`); produces e.g.
    # `1.5 ky → бир бүтүн ондон беш` instead of the prior
    # best-effort `бир бүтүн беш`.
    format_fraction_via_rule(number, rule_name, all_sets, context)
  end

  defp do_operation(:modulo, number, _rule_set, _rule, {:format, format}, _all_sets, context)
       when is_fractional(number) do
    # Apply the decimal-format pattern to the fractional digits
    # treated as an integer.
    {digits, exp, _sign} = Digits.to_digits(number)

    fraction =
      cond do
        exp >= length(digits) -> 0
        exp >= 0 -> digits |> Enum.drop(exp) |> Integer.undigits()
        exp < 0 -> Integer.undigits(List.duplicate(0, -exp) ++ digits)
      end

    format_with_pattern(fraction, format, context)
  end

  # Modulo for integers
  defp do_operation(:modulo, number, rule_set, rule, argument, all_sets, context)
       when is_integer(number) do
    mod = number - div(number, rule.divisor) * rule.divisor

    case argument do
      {:rule, rule_name} ->
        apply_named_rule_set(mod, rule_name, all_sets, context)

      nil ->
        apply_rule_set(mod, rule_set, all_sets, context)

      {:format, format} ->
        format_with_pattern(mod, format, context)
    end
  end

  # `>>>` (modulo-preceding): per TR35, bypasses normal rule
  # selection and applies the rule preceding this one in the rule
  # list. In the fraction context (the common case — ja, ko, zh,
  # th, lo, km, ak, yue, root all use it for `x.x` rules) it also
  # signals that the per-digit results should be concatenated
  # without a separator, producing e.g. zh `三点一四` rather than
  # `三点一 四`.
  #
  # The "preceding rule" semantic for non-fraction integer modulo
  # is not exercised by any locale in current CLDR data; for that
  # case we fall back to standard rule-selection on the remainder.
  defp do_operation(:modulo_preceding, number, rule_set, _rule, nil, all_sets, context)
       when is_fractional(number) do
    format_fraction(number, rule_set, all_sets, "", context)
  end

  # `>>>` for integers: TR35 says "bypass normal rule selection
  # and apply the rule preceding this one in the rule list".
  # Compute the modulo and walk the *preceding* rule's body
  # directly. Falls through to `:modulo` (same-rule-set selection)
  # when no preceding rule is available — at-source-list-position
  # 0, or for the synthesized special-base path that has no
  # source neighbour.
  defp do_operation(
         :modulo_preceding,
         number,
         rule_set,
         %Rule{preceding_rule: preceding} = rule,
         argument,
         all_sets,
         context
       )
       when is_integer(number) and not is_nil(preceding) do
    mod = number - div(number, rule.divisor) * rule.divisor

    apply_preceding_rule(mod, preceding, rule_set, all_sets, context, argument)
  end

  defp do_operation(:modulo_preceding, number, rule_set, rule, argument, all_sets, context) do
    do_operation(:modulo, number, rule_set, rule, argument, all_sets, context)
  end

  # Quotient for a number with a fraction. It takes the integer
  # part of the number (`whole/1`) and then applies the
  # caller-specified rule set, named rule, or decimal format. The
  # named-rule and decimal-format variants are needed because
  # locale `0.x` rules use `<%spellout-cardinal-sinokorean<` on
  # the integer side (e.g. ko); without these clauses the `0.x`
  # path crashes on a float input.
  defp do_operation(:quotient, number, rule_set, _rule, nil, all_sets, context)
       when is_fractional(number) do
    apply_rule_set(whole(number), rule_set, all_sets, context)
  end

  defp do_operation(:quotient, number, _rule_set, _rule, {:rule, rule_name}, all_sets, context)
       when is_fractional(number) do
    apply_named_rule_set(whole(number), rule_name, all_sets, context)
  end

  defp do_operation(
         :quotient,
         number,
         _rule_set,
         _rule,
         {:format, format},
         _all_sets,
         context
       )
       when is_fractional(number) do
    format_with_pattern(whole(number), format, context)
  end

  # Quotient for integers. The TR35 syntax allows three argument
  # shapes — `<<` (no descriptor), `<%name<` (named rule), and
  # `<#,##0<` (decimal format). Real CLDR data exercises the third
  # form in private rule sets such as ky's `%%z-spellout-fraction`
  # at base 10^12. Without the `{:format, _}` clause the case
  # raises `no case clause matching: {:format, "..."}`.
  #
  # When the rule has a non-nil `:fraction_numerator` field
  # (set by `format_fraction_via_rule/4`), `<<` substitutes the
  # numerator directly rather than computing
  # `div(denominator, rule.divisor)`. This implements the TR35
  # numerator/denominator algorithm for `>%name>` substitutions
  # on a float in a parent rule's body.
  defp do_operation(:quotient, number, rule_set, rule, argument, all_sets, context)
       when is_integer(number) do
    divisor =
      case rule do
        %{fraction_numerator: numerator} when is_integer(numerator) -> numerator
        _ -> div(number, rule.divisor)
      end

    case argument do
      {:rule, rule_name} ->
        apply_named_rule_set(divisor, rule_name, all_sets, context)

      nil ->
        apply_rule_set(divisor, rule_set, all_sets, context)

      {:format, format} ->
        format_with_pattern(divisor, format, context)
    end
  end

  # Call another rule or format
  defp do_operation(:call, number, _rule_set, _rule, {:format, format}, _all_sets, context) do
    format_with_pattern(number, format, context)
  end

  defp do_operation(:call, number, _rule_set, _rule, {:rule, rule_name}, all_sets, context) do
    apply_named_rule_set(number, rule_name, all_sets, context)
  end

  # Plural operations — use the requested locale (Bug L). Without
  # this, every plural-keyed substitution looked up the form in
  # English, which is correct for `:en` only and for any locale
  # whose rule body uses the same value for every plural key.
  # Locales whose ordinal/cardinal categories differ from English
  # for the input number (notably fr where `21` is `:other` not
  # `:one`, producing `21e` not `21er`) now select the right key.
  # Per TR35, the plural category for a `$(cardinal,…)$` /
  # `$(ordinal,…)$` substitution is selected on "the number divided
  # by the radix to the power of the exponent of the base value",
  # the value divided by the rule's divisor — the quotient the rule
  # body spells out — not on the full number. Russian `2_000_000`
  # with the base-1000000 rule spells the quotient `2`, so the
  # plural is `plural(2)` → `:few` → "миллиона", not
  # `plural(2_000_000)` → `:many` → "миллионов". For values below 1
  # (fraction rules), of which TR35 says nothing, the selection is on
  # `round(number * divisor)`, as in ICU's formatter, which TR35 names
  # as the reference for RBNF's details.
  defp do_operation(:ordinal, number, _rule_set, rule, plurals, _all_sets, context) do
    plural =
      Localize.Number.PluralRule.Ordinal.plural_rule(
        plural_operand(number, rule),
        context.plural_locale
      )

    Map.get(plurals, plural) || Map.get(plurals, :other, "")
  end

  defp do_operation(:cardinal, number, _rule_set, rule, plurals, _all_sets, context) do
    plural =
      Localize.Number.PluralRule.Cardinal.plural_rule(
        plural_operand(number, rule),
        context.plural_locale
      )

    Map.get(plurals, plural) || Map.get(plurals, :other, "")
  end

  # Optional text renders when the remainder is non-zero — but only for a rule
  # whose base value is positive and an even multiple of its divisor. TR35
  # has the text of every normal rule omitted "when the number is an even
  # multiple of the rule's divisor". ICU, which TR35 names as the reference
  # for RBNF, implements `[…]` by expanding such a rule into one that omits
  # the text and one, numbered a step higher, that keeps it
  # (`NFRule.makeRules`), and any other rule keeps a single form with the text
  # always present. CLDR's own test data (`common/testData/rbnf`) is made so:
  # Afrikaans `%%2d-year`'s `0: honderd[ >%spellout-numbering>]` spells 1100
  # "elf honderd nul" there, where TR35's sentence gives "elf honderd". The
  # test data is followed (user, 2026-10-06, `plans/tr35-audit.md`).
  defp do_operation(:conditional, number, rule_set, rule, argument, all_sets, context)
       when is_integer(number) do
    mod = number - div(number, rule.divisor) * rule.divisor

    if mod > 0 or not splits_on_optional_text?(rule) do
      do_rule(mod, rule_set, rule, argument, all_sets, context)
    else
      ""
    end
  end

  # A fraction rule (`x.x`) brackets the integer part, and the bracket is
  # taken when that part is non-zero: Russian's
  # `x.x: [<…< $(cardinal,one{целой}other{целыми})$ ]>%%fractions…>` renders
  # 1.5 as "одной целой пятью десятыми" and 0.5 as just "пятью десятыми".
  # Returning "" for every non-integer dropped the integer part from all of
  # them.
  defp do_operation(:conditional, number, rule_set, rule, argument, all_sets, context)
       when is_fractional(number) do
    if whole(magnitude(number)) > 0 do
      do_rule(number, rule_set, rule, argument, all_sets, context)
    else
      ""
    end
  end

  defp do_operation(:conditional, _number, _rule_set, _rule, _argument, _all_sets, _context) do
    ""
  end

  # CLDR 49's `[A|B]`: A when the remainder is non-zero, B when it is zero.
  # Where the plain `[A]` form renders nothing in the zero case, this renders
  # B — which is how `twent[y->>|ieth]` yields both "twenty-first" and
  # "twentieth" from a single rule, replacing CLDR 48's `%%tieth` helper.
  defp do_operation(
         :conditional_alternate,
         number,
         rule_set,
         rule,
         {present, absent},
         all_sets,
         context
       )
       when is_integer(number) do
    mod = number - div(number, rule.divisor) * rule.divisor

    branch =
      if mod > 0 do
        present
      else
        absent
      end

    # Both branches are evaluated against the original number, not the
    # remainder. A branch may carry a quotient substitution as well as a
    # remainder one — Russian's `200: [<%spellout-cardinal-feminine<сти >>|…]`
    # needs `<<` to see 201 so it can spell "две", and passing the remainder
    # gave it 0 and spelled "ноль". `>>` reaches the same value either way,
    # since it takes the remainder of whatever it is given.
    do_rule(number, rule_set, rule, branch, all_sets, context)
  end

  # A non-integer has no whole remainder to test. The plain form omits its
  # content here, so the alternation renders the branch that stands for
  # omission.
  defp do_operation(
         :conditional_alternate,
         number,
         rule_set,
         rule,
         {_present, absent},
         all_sets,
         context
       ) do
    do_rule(number, rule_set, rule, absent, all_sets, context)
  end

  # ── Helpers ────────────────────────────────────────────────

  # A bracketed rule has an omitting and an including form only when its
  # base value is positive and an even multiple of the divisor; any other
  # rule keeps its optional text unconditionally, as CLDR's test data has it
  # (`do_operation/7` for `:conditional`).
  defp splits_on_optional_text?(%{base_value: base, divisor: divisor})
       when is_integer(base) and is_integer(divisor) and divisor > 0 do
    base > 0 and rem(base, divisor) == 0
  end

  defp splits_on_optional_text?(_rule) do
    false
  end

  # The value on which `$(cardinal,…)$` / `$(ordinal,…)$` selects
  # its plural category: the number divided by the rule's divisor
  # (see the comment on `do_operation(:ordinal, …)` above).
  # In the fraction-with-rule path the rule body runs against the
  # *denominator*, with `<<` substituting the numerator (see
  # `format_fraction_via_rule/4`). The plural has to agree with the number
  # actually spelled, so it selects on the numerator too. Russian's
  # `10: <…< $(cardinal,one{десятой}other{десятыми})$` spells 0.5 as "пятью
  # десятыми": five, so `other`. Selecting on the denominator gave
  # `div(10, 10)` — one — and the singular "десятой".
  defp plural_operand(_number, %Rule{fraction_numerator: numerator})
       when is_integer(numerator) do
    numerator
  end

  defp plural_operand(number, %Rule{divisor: divisor}) when is_integer(divisor) and divisor > 0 do
    whole = whole(number)

    if whole == 0 and not is_negative(number) do
      nearest_multiple(number, divisor)
    else
      div(whole, divisor)
    end
  end

  defp plural_operand(number, _rule) do
    number
  end

  # `round(number * divisor)`, in integers for a `Decimal`.
  defp nearest_multiple(%Decimal{} = number, divisor) do
    decimal_multiple(number, divisor)
  end

  defp nearest_multiple(number, divisor) do
    round(number * divisor)
  end

  # The number without its fraction, as `trunc/1` truncates it.
  defp whole(%Decimal{} = number) do
    decimal_whole(number)
  end

  defp whole(number) do
    trunc(number)
  end

  @doc false
  # The nearest integer to the magnitude of a finite `Decimal` times a
  # positive integer, a half up, as `round/1` rounds a float.
  @spec decimal_multiple(Decimal.t(), pos_integer()) :: non_neg_integer()
  def decimal_multiple(%Decimal{coef: coef, exp: exp}, divisor)
      when is_integer(coef) and is_integer(divisor) and exp >= 0 do
    coef * divisor * Integer.pow(10, exp)
  end

  def decimal_multiple(%Decimal{coef: coef, exp: exp}, divisor) do
    scale = Integer.pow(10, -exp)
    div(2 * coef * divisor + scale, 2 * scale)
  end

  @doc false
  # The whole part of a finite `Decimal`, toward zero, as `trunc/1` takes
  # a float's.
  @spec decimal_whole(Decimal.t()) :: integer()
  def decimal_whole(%Decimal{sign: sign, coef: coef, exp: exp})
      when is_integer(sign) and is_integer(coef) and exp >= 0 do
    sign * coef * Integer.pow(10, exp)
  end

  def decimal_whole(%Decimal{sign: sign, coef: coef, exp: exp}) when is_integer(sign) do
    sign * div(coef, Integer.pow(10, -exp))
  end

  defp magnitude(%Decimal{} = number) do
    %{number | sign: 1}
  end

  defp magnitude(number) do
    abs(number)
  end

  defp apply_named_rule_set(number, name, all_rule_sets, context) do
    case rule_set(all_rule_sets, name) do
      nil -> {:error, "Rule set #{inspect(to_string(name))} not found"}
      %{rules: rules} -> apply_rule_set(number, {name, rules}, all_rule_sets, context)
    end
  end

  defp apply_rule_set(number, {name, rules}, all_rule_sets, context) do
    case process(number, name, rules, all_rule_sets, context) do
      {:ok, result} -> result
      {:error, _reason} = error -> error
    end
  end

  # # rule_set/2
  # The rule set of a name, or `nil`.
  #
  # `all_rule_sets` is one map of rule sets, or a list of them, one for each
  # of CLDR's groups of rules (spellout, ordinal, numbering system).
  #
  # The locale data names a rule set by an atom with underscores, as the
  # parser names the ones a rule calls, so the first look finds it. A name
  # with hyphens, as CLDR and a caller write it, and one that starts with a
  # digit, which the parser gives an "r", are tried after that.
  @spec rule_set(map() | [map()], atom() | String.t()) :: map() | nil
  def rule_set(all_rule_sets, name) when is_map(all_rule_sets) do
    rule_set([all_rule_sets], name)
  end

  def rule_set(groups, name) when is_list(groups) do
    in_groups(groups, name, nil) || spelled_otherwise(groups, name)
  end

  # A name is unique only within its group. CLDR 49 gave `en` a private
  # `%%digits-ordinal` helper among its spellout rules beside the public
  # `%digits-ordinal` of its ordinal rules. The public one is taken: it is
  # the one a caller can name, and it has the full list of rules, where the
  # helper has no `-x` rule. Of two alike the later is taken.
  defp in_groups([], _name, found) do
    found
  end

  defp in_groups([group | groups], name, found) do
    case group do
      %{^name => rule_set} -> in_groups(groups, name, preferred(found, rule_set))
      _without_it -> in_groups(groups, name, found)
    end
  end

  defp preferred(nil, rule_set) do
    rule_set
  end

  defp preferred(found, rule_set) do
    if public?(found) and not public?(rule_set) do
      found
    else
      rule_set
    end
  end

  # # public?/1
  # Whether a caller can name the rule set.
  @spec public?(map()) :: boolean()
  def public?(rule_set) do
    Map.get(rule_set, :access, :public) not in [:private, "private"]
  end

  defp spelled_otherwise(groups, name) do
    name
    |> to_string()
    |> spellings()
    |> Enum.find_value(&in_groups(groups, &1, nil))
  end

  defp spellings(name) do
    names = Enum.uniq([name, without_r_prefix(name)])

    for spelled <- names,
        written <- [
          String.replace(spelled, "-", "_"),
          spelled,
          String.replace(spelled, "_", "-")
        ],
        key <- [Helpers.existing_atom(written), written],
        not is_nil(key),
        do: key
  end

  # The parser starts a name that begins with a digit with an "r", as
  # ex_cldr names it for a function: "%%2d-year" is `:r2d_year`.
  defp without_r_prefix(<<"r", digit, _rest::binary>> = name) when digit in ?0..?9 do
    binary_part(name, 1, byte_size(name) - 1)
  end

  defp without_r_prefix(name) do
    name
  end

  # Decimal-format substitutions (`=#,##0=`, `<#,##0<`, `>#,##0>`)
  # format with the RBNF rule's locale, not the process locale — the
  # grouping separator must be the locale's own (fr "1 141e",
  # de "1.141."). English's comma masked this when the locale was
  # dropped.
  defp format_with_pattern(number, format, context) do
    case Localize.Number.to_string(number, format: format, locale: context.locale) do
      {:ok, result} -> result
      {:error, _} -> to_string(number)
    end
  end

  defp format_fraction(number, rule_set, all_sets, separator, context) do
    number
    |> fractional_digit_list()
    |> Enum.map_join(separator, fn n ->
      # TR35 spells each fraction digit with the *current* rule set, so a
      # case-marked or gendered set carries into the fraction: Finnish
      # `%spellout-cardinal-allative-plural` renders 0.5 as "nollille pilkku
      # viisille", not "... viisi". Trying `spellout_numbering` first
      # inverted that and answered in the nominative for every such set.
      #
      # It stays as the fallback: a rule set need not define rules for the
      # single digits, and `spellout_numbering` always does.
      case apply_rule_set(n, rule_set, all_sets, context) do
        {:error, _} -> apply_named_or_string(n, :spellout_numbering, all_sets, context)
        result -> result
      end
    end)
  end

  # TR35 fraction-with-rule numerator/denominator algorithm.
  #
  # When a rule body uses `>%name>` (or its arrow form `→%name→`) on
  # a fractional value, ICU and TR35 specify that:
  #
  #   1. The denominator is the smallest power of the radix
  #      (typically `10^digit_count`) that admits the fractional
  #      part as an integer numerator.
  #   2. Rule selection in the named rule set is run against the
  #      *denominator*.
  #   3. The matched rule's body executes against the denominator
  #      as the formatted number, BUT any `<<` substitution
  #      substitutes the numerator directly rather than computing
  #      `div(denominator, rule.divisor)`.
  #
  # The numerator override is carried in `Rule.fraction_numerator`
  # and read by `do_operation(:quotient, integer, ...)` below.
  #
  # Example — ky `1.5 spellout-cardinal`:
  #
  #   x.x rule body: `←← бүтүн →%%z-spellout-fraction→`
  #
  #   * `<<` on integer 1 → `бир`
  #   * Literal ` бүтүн `
  #   * `>%%z-spellout-fraction>` on fraction 0.5:
  #       numerator = 5, denominator = 10
  #       %%z-spellout-fraction base-10 rule body: `ондон ←%spellout-numbering←`
  #       Apply with denominator 10, numerator override = 5:
  #         literal `ондон `
  #         `<%spellout-numbering<` → numerator override = 5 →
  #           apply spellout-numbering(5) → `беш`
  #       Result: `ондон беш`
  #   * Final: `бир бүтүн ондон беш`
  defp format_fraction_via_rule(number, name, all_sets, context) do
    digits = fractional_digit_list(number)

    cond do
      digits == [] ->
        ""

      digits == [0] ->
        # Integer-valued float (e.g. 1.0). No fraction to format.
        ""

      true ->
        denominator = Integer.pow(10, length(digits))
        numerator = Integer.undigits(digits)

        case rule_set(all_sets, name) do
          nil ->
            # Fall back to digit-by-digit where the named rule set
            # can't be found.
            format_fraction(number, {name, []}, all_sets, " ", context)

          %{rules: rules} ->
            apply_fraction_rule(numerator, denominator, {name, rules}, all_sets, context)
        end
    end
  end

  defp apply_fraction_rule(numerator, denominator, {_name, rules} = rule_set, all_sets, context) do
    case find_matching_rule(denominator, rules, context) do
      nil ->
        Integer.to_string(numerator)

      rule ->
        apply_matched_fraction_rule(
          rule,
          numerator,
          denominator,
          rule_set,
          all_sets,
          context
        )
    end
  end

  defp apply_matched_fraction_rule(
         rule,
         numerator,
         denominator,
         rule_set,
         all_sets,
         context
       ) do
    rule_struct = to_rule_struct(rule)
    wrapped = %{rule_struct | fraction_numerator: numerator}

    case Rule.parsed(rule_struct.definition) do
      {:ok, parsed} ->
        case do_rule(denominator, rule_set, wrapped, parsed, all_sets, context) do
          {:error, _} -> Integer.to_string(numerator)
          string when is_binary(string) -> string
        end

      {:error, _} ->
        Integer.to_string(numerator)
    end
  end

  # Returns the fractional digits of a number as a list, preserving
  # leading zeros that `Digits.fraction_as_integer/1` would discard.
  # `Digits.to_digits/1` returns `{digits, exp, sign}` where `exp`
  # is the position of the decimal point relative to the digit list:
  #
  #   * `exp >= length(digits)` — integer-valued float (e.g. `1.0`,
  #     `100.0`); we emit a single `[0]` so the rule still produces
  #     a "point zero" tail (preserving the prior behaviour rather
  #     than silently dropping the literal in `←← point →→`).
  #   * `exp >= 0` — slice off the integer part; the remainder may
  #     start with zeros (e.g. `3.04` → `[3, 0, 4]` exp `1` →
  #     fraction `[0, 4]`).
  #   * `exp < 0` — the fraction has `-exp` leading zeros before the
  #     first non-zero digit (e.g. `0.05` → `[5]` exp `-1` →
  #     fraction `[0, 5]`).
  defp fractional_digit_list(number) do
    case Digits.to_digits(number) do
      {digits, exp, _sign} when exp >= length(digits) -> [0]
      {digits, exp, _sign} when exp >= 0 -> Enum.drop(digits, exp)
      {digits, exp, _sign} -> List.duplicate(0, -exp) ++ digits
    end
  end

  # Apply a *specific* rule (typically the source-order preceding
  # rule, found via `with_preceding_rule/3`) to a value, bypassing
  # `find_matching_rule/2` rule selection. Used by `>>>` (TR35
  # `:modulo_preceding`) for integers. Falls back to standard
  # rule-selection on the same rule set on parse error.
  defp apply_preceding_rule(value, preceding_rule, rule_set, all_sets, context, _argument) do
    rule_struct = to_rule_struct(preceding_rule)

    case Rule.parsed(rule_struct.definition) do
      {:ok, parsed} ->
        case do_rule(value, rule_set, rule_struct, parsed, all_sets, context) do
          {:error, _} -> apply_rule_set(value, rule_set, all_sets, context)
          string when is_binary(string) -> string
        end

      {:error, _} ->
        apply_rule_set(value, rule_set, all_sets, context)
    end
  end

  defp apply_named_or_string(number, name, all_sets, context) do
    case apply_named_rule_set(number, name, all_sets, context) do
      {:error, _} -> to_string(number)
      result -> result
    end
  end

  # ── Data extraction helpers ────────────────────────────────

  defp get_base_value(%{base_value: base}) when is_integer(base) do
    base
  end

  defp get_base_value(%{base_value: base}) when is_binary(base) do
    base
  end

  defp get_base_value(_) do
    0
  end

  defp to_rule_struct(%Rule{} = rule) do
    rule
  end

  # A rule of the locale data has every field.
  defp to_rule_struct(%{
         base_value: base_value,
         radix: radix,
         definition: definition,
         range: range,
         divisor: divisor
       }) do
    %Rule{
      base_value: base_value,
      radix: radix || 10,
      definition: definition,
      range: range,
      divisor: divisor || 1
    }
  end

  defp to_rule_struct(rule) when is_map(rule) do
    %Rule{
      base_value: rule[:base_value],
      radix: rule[:radix] || 10,
      definition: rule[:definition],
      range: rule[:range],
      divisor: rule[:divisor] || 1
    }
  end
end
