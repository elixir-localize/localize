defmodule Localize.Number.Rbnf do
  @moduledoc """
  Rules-Based Number Formatting (RBNF) for algorithmic number
  systems and spellout forms.

  RBNF provides formatting for number systems that don't have
  simple digit-to-digit mappings, such as Roman numerals, Hebrew
  numerals, Chinese numerals, and spellout forms like "one hundred
  twenty-three".

  RBNF rules are loaded from locale data at runtime and interpreted
  by an internal rule processor. Parsed rule ASTs are cached in
  `:persistent_term` for performance.

  ### Where a rule set is looked for

  A rule set is looked for in the locale's own data, then in each
  parent's in turn, and last in the root locale `und`, whose rules
  write Roman, Hebrew and other numerals. A locale without a
  spellout rule set gets an `Localize.UnknownRbnfRuleError` rather
  than root's digit stubs, so a number is never spelled in another
  language's words.

  CLDR keeps some locales' rules in a parent: Norwegian's spellout
  rules are in `no`, the parent of `nb` and `nn`, and `en-GB` has
  none of its own and takes English's from `en`. A parent's rules
  are reached only when the parent is a supported locale, since
  only a supported locale's data is installed. An application
  whose `supported_locales` names `nb` or `en-GB` lists `no` or
  `en` as well to spell numbers out in them. Until it does, the
  `Localize.UnknownRbnfRuleError` names that parent in its
  `:rules_in` field and its message.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.Number.Rbnf.{Processor, Resolver}
  alias Localize.Utils.Helpers

  # The most fraction digits a decimal128 value can have, and the most of a
  # `Decimal` that are spelled one by one. A number with more is read as a
  # float, which has at most 324.
  @max_fraction_digits 6_176

  @doc """
  Formats a number using RBNF rules.

  ### Arguments

  * `number` is an integer, a float or a `t:Decimal.t/0`. A
    `Decimal` is spelled exactly, unless it has more than 6,176
    fraction digits, when it is spelled as the nearest float.

  * `rule_name` is the rule set name atom or string
    (e.g., `:spellout_cardinal`, `"roman-upper"`), or a family:
    `:ordinal` (digits ordinals where the locale has them, else
    spelled-out ordinals), `:spellout` (`spellout_numbering`, else
    the cardinals), or one family's own name, `:digits_ordinal`,
    `:spellout_ordinal`, `:spellout_cardinal` or
    `:spellout_numbering`. A family resolves to the rule set
    whose grammatical features agree with the options below. See
    "Choosing a rule set by grammatical features".

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is `:en`.

  * `:grammatical_gender` is the gender the number agrees with:
    `:masculine`, `:feminine`, `:neuter`, `:common`, or CLDR's
    masculine animacy genders `:animate`, `:inanimate` and
    `:personal`. The default is the family's unmarked rule set
    where it has one, else the masculine.

  * `:grammatical_case` is the case, such as `:nominative`,
    `:genitive`, `:dative` or `:accusative`. The default is
    `:nominative`.

  * `:grammatical_number` is `:singular`, `:plural` or `:dual`. The
    default is `:singular`.

  * `:grammatical_definiteness` is `:indefinite`, `:definite`,
    `:construct` or `:unspecified`. The default is `:indefinite`.

  Each grammatical option takes an atom or its name as a string, and
  applies only to a family; with any other rule name it is an error.
  A feature the locale's family does not vary on is ignored, so
  `grammatical_gender: :feminine` with `locale: :en` gives "3rd".

  ### Choosing a rule set by grammatical features

  CLDR names gendered and declined rule sets by their features, as
  in `digits_ordinal_masculine_genitive`. With no grammatical option
  a family takes its unmarked rule set (`digits_ordinal`), as CLDR
  intends. Otherwise, or where it has none, the rule set agreeing
  with every requested feature, and marking the most of them, is
  chosen; with no gender requested the masculine is preferred. A
  requested value the locale's family does not have is an error.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the number, rule name or options are
    not valid, the rules are not available, or no rule set of the
    family agrees with the grammatical options.

  ### Examples

      iex> Localize.Number.Rbnf.to_string(123, :spellout_cardinal, locale: :en)
      {:ok, "one hundred twenty-three"}

      iex> Localize.Number.Rbnf.to_string(1, :spellout, locale: :en)
      {:ok, "one"}

      iex> Localize.Number.Rbnf.to_string(1, :ordinal, locale: :en)
      {:ok, "1st"}

      iex> Localize.Number.Rbnf.to_string(3, :ordinal, locale: :ru, grammatical_gender: :masculine)
      {:ok, "3-й"}

      iex> Localize.Number.Rbnf.to_string(3, :ordinal, locale: :pl)
      {:ok, "trzeci"}

  """
  @spec to_string(number() | Decimal.t(), atom() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(number, rule_name, options \\ [])

  def to_string(number, rule_name, options)
      when (is_number(number) or is_struct(number, Decimal)) and
             (is_atom(rule_name) or is_binary(rule_name)) and is_keyword_list(options) do
    requested_locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, grammar} <- Localize.GrammaticalFeature.from_options(options),
         {:ok, language_tag} <- Localize.validate_locale(requested_locale) do
      lookup_and_format(rbnf_value(number), rule_name, grammar, language_tag)
    end
  end

  def to_string(_number, _rule_name, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def to_string(number, rule_name, _options)
      when is_number(number) or is_struct(number, Decimal) do
    {:error, Localize.Utils.Helpers.invalid_value(rule_name, "a rule name atom or string")}
  end

  def to_string(number, _rule_name, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(number, "a number or a Decimal")}
  end

  # The number as `Localize.Number.Rbnf.Processor` takes it, exactly: a
  # whole-valued `Decimal` as an integer, for the integer rules, and any
  # other as itself without trailing zeros, "1.50" being spelled as 1.5 is.
  # NaN and ±Infinity have no native numeric form for the processor, so
  # they are tagged and formatted by `format_non_finite/4`.
  defp rbnf_value(%Decimal{coef: :NaN}) do
    {:non_finite, :nan}
  end

  defp rbnf_value(%Decimal{coef: :inf, sign: -1}) do
    {:non_finite, :negative_infinity}
  end

  defp rbnf_value(%Decimal{coef: :inf}) do
    {:non_finite, :infinity}
  end

  defp rbnf_value(number) do
    coerce_number(number)
  end

  defp coerce_number(%Decimal{} = decimal) do
    cond do
      Decimal.integer?(decimal) -> Decimal.to_integer(decimal)
      decimal.exp < -@max_fraction_digits -> Localize.Utils.Decimal.to_float(decimal)
      true -> Localize.Utils.Decimal.reduce(decimal)
    end
  end

  defp coerce_number(number) do
    number
  end

  # Look the rule up in each CLDR locale of the locale's inheritance
  # chain, its own first and `und` last, and format with the first that
  # has it. When none does, return an `UnknownRbnfRuleError` that reports
  # the requested locale.
  defp lookup_and_format(number, rule_name, grammar, language_tag) do
    with {:ok, requested_id} <- matched_locale_id_from(language_tag) do
      requested_id
      |> locale_chain()
      |> Enum.find_value(&format_in(number, rule_name, grammar, &1, requested_id))
      |> Kernel.||(
        {:error,
         Localize.UnknownRbnfRuleError.exception(
           rule_name: rule_name,
           locale: requested_id,
           available: available_rule_names(requested_id),
           rules_in: unlisted_rules_locale(language_tag, requested_id)
         )}
      )
    end
  end

  # The nearest ancestor of the locale with RBNF rules of its own, where
  # that ancestor is not a supported locale and so was not read: `no` for
  # `nb`, `en` for `en-GB`. `nil` where the locale has rules of its own,
  # where the ancestor was read, or where no ancestor has rules.
  defp unlisted_rules_locale(language_tag, requested_id) do
    language_tag
    |> nearest_rules_ancestor()
    |> unlisted(requested_id)
  end

  defp unlisted(nil, _requested_id) do
    nil
  end

  defp unlisted(requested_id, requested_id) do
    nil
  end

  defp unlisted(ancestor, _requested_id) do
    if ancestor in Localize.supported_locales() do
      nil
    else
      ancestor
    end
  end

  # The first CLDR locale with rules of its own on the locale's fallback
  # chain, whether supported or not, which is what finds an unlisted
  # parent.
  defp nearest_rules_ancestor(language_tag) do
    rbnf_locales = Localize.SupplementalData.rbnf_locales()

    case Localize.Locale.fallback_chain(language_tag) do
      {:ok, [_locale_id | parents]} -> Enum.find(parents, &(&1 in rbnf_locales))
      _other -> nil
    end
  end

  defp format_in(number, rule_name, grammar, locale_id, requested_id) do
    case rule_set_in(rule_name, grammar, locale_id, requested_id) do
      {:ok, resolved_name, rule_set, all_rule_sets} ->
        # The digits are formatted in the requested locale; the plural forms of
        # `$(cardinal,…)$` come from the locale whose rules were found, since
        # they select among that locale's own words.
        format_with_rule_set(number, resolved_name, rule_set, all_rule_sets, %{
          locale: requested_id,
          plural_locale: Localize.Locale.data_locale_id(locale_id),
          rules_locale: locale_id
        })

      # The locale has the family but nothing agreeing with the request:
      # its parents would not either, so the error is the answer.
      {:halt, error} ->
        error

      {:error, _not_in_this_locale} ->
        nil
    end
  end

  defp format_with_rule_set({:non_finite, kind}, _name, rule_set, all_rule_sets, context) do
    {:ok, format_non_finite(kind, rule_set.rules, all_rule_sets, context)}
  end

  defp format_with_rule_set(number, name, rule_set, all_rule_sets, context) do
    Processor.process(
      number,
      name,
      rule_set.rules,
      all_rule_sets,
      Map.delete(context, :rules_locale)
    )
  end

  # TR35 gives a rule set `NaN:` and `Inf:` rules, and a negative number
  # takes the `-x:` rule, so -∞ is the `-x:` rule's text around the
  # formatted ∞. TR35 does not say what a rule set without those rules
  # writes; ICU writes the locale's NaN or infinity symbol, and a minus
  # sign where there is no `-x:` rule, as the processor does for a
  # negative number reaching a special rule. CLDR's `NaN:` and `Inf:`
  # rules are plain text, and its `-x:` rules substitute with `>>`,
  # another rule set or a decimal format.
  defp format_non_finite(:nan, rules, _all_rule_sets, context) do
    rule_text(rules, "NaN") || non_finite_symbol(:nan, context)
  end

  defp format_non_finite(:infinity, rules, _all_rule_sets, context) do
    rule_text(rules, "Inf") || non_finite_symbol(:infinity, context)
  end

  defp format_non_finite(:negative_infinity, rules, all_rule_sets, context) do
    rule = Enum.find(rules, &(&1.base_value == "-x"))

    if is_nil(rule) do
      "-" <> format_non_finite(:infinity, rules, all_rule_sets, context)
    else
      negative_infinity(rule, rules, all_rule_sets, context)
    end
  end

  defp negative_infinity(rule, rules, all_rule_sets, context) do
    case Localize.Number.Rbnf.Rule.parse(rule.definition) do
      {:ok, parsed} ->
        Enum.map_join(parsed, &negative_infinity_part(&1, rules, all_rule_sets, context))

      {:error, _reason} ->
        "-" <> format_non_finite(:infinity, rules, all_rule_sets, context)
    end
  end

  defp negative_infinity_part({:literal, text}, _rules, _all_rule_sets, _context) do
    text
  end

  defp negative_infinity_part({:modulo, nil}, rules, all_rule_sets, context) do
    format_non_finite(:infinity, rules, all_rule_sets, context)
  end

  defp negative_infinity_part({:modulo, {:rule, name}}, rules, all_rule_sets, context) do
    case find_rule_set(all_rule_sets, Kernel.to_string(name), context.rules_locale) do
      {:ok, rule_set} -> format_non_finite(:infinity, rule_set.rules, all_rule_sets, context)
      {:error, _unknown} -> format_non_finite(:infinity, rules, all_rule_sets, context)
    end
  end

  defp negative_infinity_part({:modulo, {:format, format}}, _rules, _all_rule_sets, context) do
    case Localize.Number.to_string(Decimal.new("Inf"), format: format, locale: context.locale) do
      {:ok, string} -> string
      {:error, _reason} -> non_finite_symbol(:infinity, context)
    end
  end

  defp negative_infinity_part(_other, rules, all_rule_sets, context) do
    format_non_finite(:infinity, rules, all_rule_sets, context)
  end

  defp rule_text(rules, base_value) do
    rule = Enum.find(rules, &(&1.base_value == base_value))

    if is_nil(rule) do
      nil
    else
      rule.definition
    end
  end

  # The locale's NaN or infinity symbol in its default number system.
  defp non_finite_symbol(kind, context) do
    case default_symbols(context.locale) do
      {:ok, symbols} -> Map.fetch!(symbols, kind)
      {:error, _no_symbols} -> fallback_symbol(kind)
    end
  end

  defp default_symbols(locale) do
    with {:ok, system} <- Localize.Number.System.system_name_from(:default, locale) do
      Localize.Number.Symbol.number_symbols_for(locale, system)
    end
  end

  defp fallback_symbol(:nan) do
    "NaN"
  end

  defp fallback_symbol(:infinity) do
    "∞"
  end

  # The rule set of this name in this locale, with the locale's whole set of
  # rules, which `$(cardinal,…)$` and `%%rule` references are resolved in.
  defp rule_set_in(rule_name, grammar, locale_id, requested_id) do
    with {:ok, rbnf_data} <- load_rbnf_data(locale_id),
         {:ok, all_rule_sets} <- extract_rule_sets(rbnf_data),
         {:ok, resolved_name} <- resolve_rule_name(rule_name, grammar, all_rule_sets, locale_id),
         :ok <- reject_und_spellout_stub(locale_id, requested_id, resolved_name),
         {:ok, rule_set} <- find_rule_set(all_rule_sets, resolved_name, locale_id) do
      {:ok, resolved_name, rule_set, all_rule_sets}
    end
  end

  # The CLDR locales a locale's rules are looked up in: its own, then the
  # locales its data inherits from (`Localize.Locale.data_parents/1`: its
  # fallback chain kept to the supported locales, then `und`, whose rules
  # write Hebrew and Roman numerals). A parent is never negotiated among
  # the supported locales, so one that is not supported is skipped rather
  # than replaced by a neighbour.
  defp locale_chain(locale_id) do
    [locale_id | Localize.Locale.data_parents(locale_id)]
  end

  # The `und` (root) locale's spellout rule sets are digit-format
  # stubs (`=#,##0.#=`). Falling back to them for a spellout request
  # would silently format digits instead of words — e.g. `ru` has
  # only gendered spellout rule sets, so `:spellout_cardinal` used
  # to fall through to `und` and return "2 000 000". Refuse the
  # `und` fallback for spellout-family rules (unless `und` was the
  # requested locale) so the caller gets an `UnknownRbnfRuleError`
  # listing the locale's actual rule sets. Non-spellout rules
  # (roman numerals, hebrew, digit ordinals, …) genuinely live in
  # `und` and still fall back normally.
  defp reject_und_spellout_stub(locale_id, requested_id, resolved_name) do
    if und?(locale_id) and not und?(requested_id) and spellout_family?(resolved_name) do
      {:error, :und_spellout_stub}
    else
      :ok
    end
  end

  # `matched_locale_id_from/1` always returns an atom locale id.
  defp und?(locale_id) do
    locale_id == :und
  end

  # The resolved name is always a string: `Resolver.resolve/4` returns one.
  defp spellout_family?(rule_name) when is_binary(rule_name) do
    String.starts_with?(rule_name, "spellout")
  end

  # The public rule set names for a locale, used to populate the
  # `available:` field of `UnknownRbnfRuleError`. Sorted for
  # deterministic output; empty when the locale has no RBNF data.
  defp available_rule_names(locale_id) do
    case rule_names_for_locale(locale_id) do
      {:ok, names} -> Enum.sort(names)
      {:error, _} -> []
    end
  end

  @doc """
  Returns the available RBNF rule names for a locale.

  ### Arguments

  * `locale` is a locale identifier atom or string.

  ### Returns

  * `{:ok, rule_names}` where `rule_names` is a sorted list of
    strings.

  * `{:error, exception}` if RBNF data is not available.

  ### Examples

      iex> {:ok, names} = Localize.Number.Rbnf.rule_names_for_locale(:en)
      iex> "spellout_cardinal" in names
      true

      iex> {:ok, names} = Localize.Number.Rbnf.rule_names_for_locale(:en)
      iex> "digits_ordinal" in names
      true

  """
  @spec rule_names_for_locale(Localize.locale() | String.t()) ::
          {:ok, [String.t()]} | {:error, Exception.t()}
  def rule_names_for_locale(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, rbnf_data} <- load_rbnf_data(language_tag),
         {:ok, all_rule_sets} <- extract_rule_sets(rbnf_data) do
      names =
        all_rule_sets
        |> Map.keys()
        |> Enum.map(&to_string_key/1)
        |> Enum.filter(fn name ->
          rule_set = all_rule_sets[name] || all_rule_sets[String.to_atom(name)]
          rule_set && Map.get(rule_set, :access, :public) == :public
        end)
        # A map's atom keys come back in the order the atoms were created,
        # which varies from one VM to the next.
        |> Enum.sort()

      {:ok, names}
    end
  end

  # ── Private helpers ──────────────────────────────────────────

  defp load_rbnf_data(locale_id) do
    Localize.Locale.get(locale_id, [:rbnf])
  end

  defp extract_rule_sets(rbnf_data) when is_map(rbnf_data) do
    # RBNF data is organized by rule group type:
    # %{SpelloutRules: %{spellout_cardinal: %{access: "public", rules: [...]}}}
    # Flatten into a single map of rule_name => rule_set
    all_sets =
      Enum.reduce(rbnf_data, %{}, fn {_group_type, rule_sets}, acc ->
        if is_map(rule_sets) do
          Map.merge(acc, rule_sets, &resolve_name_collision/3)
        else
          acc
        end
      end)

    {:ok, all_sets}
  end

  defp extract_rule_sets(_) do
    {:error, "No RBNF data available"}
  end

  defp find_rule_set(all_rule_sets, rule_name_str, locale_id) do
    # Try various key forms: string, atom, hyphenated, underscored
    rule_set =
      Map.get(all_rule_sets, rule_name_str) ||
        Map.get(all_rule_sets, safe_to_atom(rule_name_str)) ||
        Map.get(all_rule_sets, String.replace(rule_name_str, "_", "-")) ||
        Map.get(all_rule_sets, safe_to_atom(String.replace(rule_name_str, "_", "-"))) ||
        Map.get(all_rule_sets, String.replace(rule_name_str, "-", "_")) ||
        Map.get(all_rule_sets, safe_to_atom(String.replace(rule_name_str, "-", "_")))

    if rule_set do
      {:ok, %{rules: extract_rules(rule_set), access: Map.get(rule_set, :access, :public)}}
    else
      {:error,
       Localize.UnknownRbnfRuleError.exception(
         rule_name: rule_name_str,
         locale: locale_id,
         available: all_rule_sets |> Map.keys() |> Enum.map(&to_string_key/1) |> Enum.sort()
       )}
    end
  end

  # The rule-set name a request resolves to in one locale: a family
  # (`:ordinal`, `:spellout`, `:spellout_ordinal`, …) by the grammatical
  # features its names mark, any other name as it is. See
  # `Localize.Number.Rbnf.Resolver`.
  #
  # The name a family resolves to depends on the locale's rule sets and the
  # grammatical options alone, so it is kept. Any other name is a caller's
  # own text, which would grow the cache, and names its rule set as it is.
  defp resolve_rule_name(rule_name, grammar, all_rule_sets, locale_id) do
    if Resolver.family?(rule_name) do
      family_rule_name(rule_name, grammar, all_rule_sets, locale_id)
    else
      resolved(Resolver.resolve(rule_name, grammar, [], locale_id))
    end
  end

  defp family_rule_name(rule_name, grammar, all_rule_sets, locale_id) do
    key = {:rbnf_family, locale_id, rule_name, grammar}

    case Localize.FormatCache.lookup(key) do
      {:ok, name} ->
        {:ok, name}

      :miss ->
        with {:ok, name} <- resolve_family(rule_name, grammar, all_rule_sets, locale_id) do
          Localize.FormatCache.store(key, name)
          {:ok, name}
        end
    end
  end

  defp resolve_family(rule_name, grammar, all_rule_sets, locale_id) do
    public_names = public_rule_names(all_rule_sets)

    rule_name
    |> Resolver.resolve(grammar, public_names, locale_id)
    |> resolved()
  end

  defp resolved({:ok, name}) do
    {:ok, name}
  end

  defp resolved(:not_found) do
    {:error, :not_found}
  end

  defp resolved({:error, _exception} = error) do
    {:halt, error}
  end

  # Sorted so a listing is deterministic — map iteration order varies
  # across OTP releases, which once made `:spellout` pick a different
  # gendered rule set per OTP version.
  defp public_rule_names(all_rule_sets) do
    all_rule_sets
    |> Enum.filter(fn {_key, rule_set} ->
      is_map(rule_set) and Map.get(rule_set, :access, :public) == :public
    end)
    |> Enum.map(fn {key, _rule_set} ->
      key |> to_string_key() |> String.replace("_", "-")
    end)
    |> Enum.sort()
  end

  # A rule set name is unique only within its group, so flattening the groups
  # can collide. CLDR 49 gave `en` a private `%%digits-ordinal` helper inside
  # SpelloutRules alongside the long-standing public `%digits-ordinal` in
  # OrdinalRules; under last-writer-wins the private one landed on top, which
  # demoted the public rule set and dropped `digits_ordinal` from
  # `rule_names_for_locale/1` altogether. Public wins a collision — it is the
  # one callers can name, and it is the one that carries the full rule list
  # (the private helper here lacks the `-x` negative rule).
  defp resolve_name_collision(_name, existing, replacement) do
    if rule_set_access(existing) == :public and rule_set_access(replacement) == :private do
      existing
    else
      replacement
    end
  end

  defp rule_set_access(rule_set) when is_map(rule_set) do
    case Map.get(rule_set, :access, :public) do
      :private -> :private
      "private" -> :private
      _public -> :public
    end
  end

  defp rule_set_access(_rule_set) do
    :public
  end

  defp extract_rules(%{rules: rules}) when is_list(rules) do
    rules
  end

  defp extract_rules(%{"rules" => rules}) when is_list(rules) do
    rules
  end

  defp extract_rules(rule_set) when is_map(rule_set) do
    Map.get(rule_set, :rules, [])
  end

  defp matched_locale_id_from(locale) do
    Localize.Locale.matched_locale_id_from(locale)
  end

  defp to_string_key(key) when is_atom(key) do
    Atom.to_string(key)
  end

  defp to_string_key(key) when is_binary(key) do
    key
  end

  defp safe_to_atom(string) do
    Helpers.existing_atom(string)
  end
end
