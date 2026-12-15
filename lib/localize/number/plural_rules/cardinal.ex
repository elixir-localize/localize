defmodule Localize.Number.PluralRule.Cardinal do
  @moduledoc """
  Implements cardinal plural rules for numbers.

  Cardinal plural rules are used for counting quantities
  (e.g., "1 item", "2 items", "5 items"). Each locale has
  its own set of rules that classify a number into one of
  the plural categories: `:zero`, `:one`, `:two`, `:few`,
  `:many`, or `:other`.

  All plural rule functions are generated at compile time
  from the CLDR plural rules data.

  """

  alias Localize.Number.PluralRule.Operands
  alias Localize.Utils.Math

  import Localize.Number.PluralRule.Transformer

  alias Localize.LanguageTag
  alias Localize.SupplementalData

  # Load rules at compile time for function generation only.
  # The attribute is deleted after generation so the raw data
  # is not embedded in the BEAM file.
  #
  # Declaring the ETF as an external resource is what makes a CLDR data
  # refresh recompile this module. Without it `mix` sees no edge from the
  # data to the BEAM, so a regenerated `plural_rules_cardinal.etf` leaves
  # last release's rules compiled in — and because the sample tests are
  # themselves generated from the fresh data, the mismatch surfaces as a
  # wall of failures that reads like a CLDR regression rather than a stale
  # build.
  @external_resource Application.app_dir(
                       :localize,
                       "priv/localize/supplemental_data/plural_rules_cardinal.etf"
                     )

  @rules_at_compile Localize.Number.PluralRule.Loader.load_plural_rules(:cardinal)

  # The locales with rules of their own, as a map a guard can test. A
  # locale whose data is the root's takes its language's rules where CLDR
  # has them: `ars`, `bal` and `ny` have plural rules but no main locale.
  @rule_locales Map.new(Map.keys(@rules_at_compile), &{&1, true})

  # The distinct rule sets, as `{function_name, locales, rules}`. Each is a
  # public function of the integer operands named for the first locale that
  # has the set (`ast/6` serves `en` and `de` in the cardinal rules), so a
  # law can reach one rule set at a time.
  @rule_sets rule_sets(@rules_at_compile)
  @rule_set_locales Map.new(@rule_sets, fn {name, locales, _rules} -> {name, locales} end)

  @default_substitution :other

  @doc """
  Returns the locale names for which cardinal plural rules
  are defined.

  ### Returns

  * A sorted list of locale name atoms.

  ### Examples

      iex> :en in Localize.Number.PluralRule.Cardinal.available_locale_names()
      true

  """
  @spec available_locale_names :: [atom(), ...]
  def available_locale_names do
    SupplementalData.plural_rules_locales(:cardinal)
  end

  @doc """
  Returns all the cardinal plural rules defined in CLDR.

  ### Returns

  * A map of locale names to their parsed plural rule definitions.

  ### Examples

      iex> rules = Localize.Number.PluralRule.Cardinal.plural_rules()
      iex> rules[:en] |> Keyword.keys() |> Enum.sort()
      [:one, :other]

  """
  @spec plural_rules() :: %{optional(atom()) => Keyword.t()}
  def plural_rules do
    SupplementalData.plural_rules(:cardinal)
  end

  @doc """
  Pluralize a number using cardinal plural rules and a
  substitution map.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `locale` is a locale name string or atom, or a
    `t:Localize.LanguageTag.t/0`.

  * `substitutions` is a map that maps plural categories to
    substitution values. The valid keys are `:zero`, `:one`,
    `:two`, `:few`, `:many`, and `:other`.

  ### Returns

  * The substitution value for the plural category of the
    given number, or `nil` if no matching substitution is found.

  * `{:error, exception}` if the locale, the number or the
    substitutions are not valid.

  ### Examples

      iex> Localize.Number.PluralRule.Cardinal.pluralize(1, "en", %{one: "one", other: "other"})
      "one"

      iex> Localize.Number.PluralRule.Cardinal.pluralize(2, "en", %{one: "one", other: "other"})
      "other"

  """

  @spec pluralize(
          number() | Decimal.t(),
          atom() | String.t() | LanguageTag.t(),
          map()
        ) :: term()
  def pluralize(number, locale_name, substitutions)
      when is_atom(locale_name) or is_binary(locale_name) do
    with {:ok, language_tag} <- Localize.validate_locale(locale_name) do
      pluralize(number, language_tag, substitutions)
    end
  end

  def pluralize(number, %LanguageTag{} = locale, %{} = substitutions)
      when is_number(number) do
    do_pluralize(number, locale, substitutions)
  end

  def pluralize(
        %Decimal{sign: _sign, coef: coef, exp: 0} = number,
        %LanguageTag{} = locale,
        %{} = substitutions
      )
      when is_integer(coef) do
    number
    |> Decimal.to_integer()
    |> do_pluralize(locale, substitutions)
  end

  def pluralize(%Decimal{sign: sign, coef: coef, exp: exp}, locale, substitutions)
      when is_integer(coef) and exp > 0 do
    number = Decimal.new(sign, coef * 10, exp - 1)
    pluralize(number, locale, substitutions)
  end

  def pluralize(%Decimal{sign: sign, coef: coef, exp: exp}, locale, substitutions)
      when is_integer(coef) and exp < 0 and rem(coef, 10) == 0 do
    number = Decimal.new(sign, Kernel.div(coef, 10), exp + 1)
    pluralize(number, locale, substitutions)
  end

  # Converting to a float here dropped the operands the rule selects on. TR35
  # keys plural choice on the *visible* fraction digits (v) and their value
  # (f), which a Decimal carries and a float does not: "1.20" has v = 2,
  # while the float 1.2 is read by its shortest digits as "1.2". Pass the
  # Decimal through.
  def pluralize(%Decimal{} = number, %LanguageTag{} = locale, %{} = substitutions) do
    do_pluralize(number, locale, substitutions)
  end

  def pluralize(_number, %LanguageTag{}, substitutions) when not is_map(substitutions) do
    {:error,
     Localize.Utils.Helpers.invalid_value(substitutions, "a map of plural categories to values")}
  end

  def pluralize(number, %LanguageTag{}, _substitutions) do
    {:error, Localize.Utils.Helpers.invalid_value(number, "a number or a Decimal")}
  end

  def pluralize(_number, locale, _substitutions) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  defp do_pluralize(number, %LanguageTag{} = locale, %{} = substitutions) do
    plural = plural_rule(number, locale)

    substitutions[exact_key(number)] || substitutions[plural] ||
      substitutions[@default_substitution]
  end

  # Substitution maps may carry exact-value keys (`%{0 => ..., 1 => ...}`)
  # alongside the plural categories, so an integral value is looked up as an
  # integer first.
  # NaN and ±Infinity round to themselves but are no integer.
  defp exact_key(%Decimal{coef: coef} = number) when coef in [:NaN, :inf] do
    number
  end

  # A Decimal whose fraction digits are all zero is an integer: its integer
  # digits with its sign.
  defp exact_key(%Decimal{sign: sign, coef: coef, exp: exp} = number) do
    case Operands.integer_and_fraction(coef, exp) do
      {integer, _fraction_digits, 0} -> sign * integer
      _fraction -> number
    end
  end

  defp exact_key(number) do
    truncated = trunc(number)

    if truncated == number do
      truncated
    else
      number
    end
  end

  @doc """
  Return the plural rules for a locale.

  ### Arguments

  * `locale` is a locale name string or atom, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * A keyword list of `{category, parsed_rule}` pairs, or `nil` if
    the locale has no cardinal plural rules.

  * `{:error, exception}` if the locale identifier is invalid.

  ### Examples

      iex> Localize.Number.PluralRule.Cardinal.plural_rules_for(:en) |> Keyword.keys() |> Enum.sort()
      [:one, :other]

  """
  @spec plural_rules_for(atom() | String.t() | LanguageTag.t()) ::
          Keyword.t() | nil | {:error, Exception.t()}
  def plural_rules_for(%LanguageTag{} = language_tag) do
    plural_rules()[rules_locale(language_tag)]
  end

  def plural_rules_for(locale_name) when is_atom(locale_name) or is_binary(locale_name) do
    with {:ok, locale} <- Localize.validate_locale(locale_name) do
      plural_rules_for(locale)
    end
  end

  def plural_rules_for(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  # The locale whose rules apply, found on the plurals chain of the locale
  # the request resolves to (`Localize.Number.PluralRule.rules_locale/2`).
  defp rules_locale(%LanguageTag{} = language_tag) do
    Localize.Number.PluralRule.rules_locale(language_tag, @rule_locales)
  end

  # ── Plural rule function: public API ──────────────────────────

  @doc """
  Return the plural category for a given number in a given locale.

  Returns which plural category (`:zero`, `:one`, `:two`, `:few`,
  `:many`, or `:other`) a given number belongs to within the
  context of a given locale.

  ### Arguments

  * `number` is any integer, float, or Decimal.

  * `locale` is a locale name string or a
    `t:Localize.LanguageTag.t/0`.

  * `rounding` is a positive integer specifying the number of
    fractional digits to consider. The default is `3`.

  ### Returns

  * A plural category atom.

  * `{:error, exception}` if the number, locale or rounding is
    not valid, or no plural rules are available for the locale.

  ### Examples

      iex> Localize.Number.PluralRule.Cardinal.plural_rule(0, "en")
      :other

      iex> Localize.Number.PluralRule.Cardinal.plural_rule(1, "en")
      :one

      iex> Localize.Number.PluralRule.Cardinal.plural_rule(2, "en")
      :other

  """
  @spec plural_rule(
          number() | Decimal.t(),
          atom() | String.t() | LanguageTag.t(),
          pos_integer()
        ) :: Localize.Number.PluralRule.plural_type() | {:error, Exception.t()}

  def plural_rule(number, locale, rounding \\ Math.default_rounding())

  def plural_rule(number, %LanguageTag{} = locale, rounding) when is_binary(number) do
    case Decimal.parse(number) do
      {decimal, ""} -> plural_rule(decimal, locale, rounding)
      _other -> {:error, Localize.Utils.Helpers.invalid_value(number, "a number string")}
    end
  end

  # Plural rule for an integer
  def plural_rule(number, %LanguageTag{} = locale, _rounding) when is_integer(number) do
    {i, v, w, f, t} = Operands.from_integer(number)
    do_plural_rule(locale, i, v, w, f, t, 0)
  end

  # For a compact value `{mantissa, exponent}` — the "1.2c6" notation
  # used by compact decimal formatting. Per TR35 the n, i, f, t, v and
  # w operands are computed *after* shifting the decimal point by the
  # exponent (1.2c6 has the operands of 1200000), and the exponent
  # becomes the `e` operand. The shift is exact: the mantissa is
  # converted to `Decimal` and the exponent added to `Decimal.exp`.
  def plural_rule({number, e}, %LanguageTag{} = locale, rounding)
      when is_integer(number) and is_integer(e) and e >= 0 do
    plural_rule_with_exponent(Decimal.new(number), e, locale, rounding)
  end

  def plural_rule({number, e}, %LanguageTag{} = locale, rounding)
      when is_float(number) and is_integer(e) and e >= 0 do
    plural_rule_with_exponent(Decimal.from_float(number), e, locale, rounding)
  end

  # NaN and ±Infinity have no TR35 plural operands, and TR35 does not
  # say how to select for them. ICU and ECMA-402 (`Intl.PluralRules`)
  # select `other`, so this does too.
  def plural_rule({%Decimal{coef: coef}, e}, %LanguageTag{}, rounding)
      when coef in [:NaN, :inf] and is_integer(e) and e >= 0 and is_integer(rounding) and
             rounding > 0 do
    :other
  end

  def plural_rule(%Decimal{coef: coef}, %LanguageTag{}, rounding)
      when coef in [:NaN, :inf] and is_integer(rounding) and rounding > 0 do
    :other
  end

  def plural_rule({%Decimal{} = number, e}, %LanguageTag{} = locale, rounding)
      when is_integer(e) and e >= 0 do
    plural_rule_with_exponent(number, e, locale, rounding)
  end

  # Plural rule for a float
  def plural_rule(number, %LanguageTag{} = locale, rounding)
      when is_float(number) and is_integer(rounding) and rounding > 0 do
    {i, v, w, f, t} = Operands.from_float(number, rounding)
    do_plural_rule(locale, i, v, w, f, t, 0)
  end

  # Plural rule for a %Decimal{}
  def plural_rule(%Decimal{} = number, %LanguageTag{} = locale, rounding)
      when is_integer(rounding) and rounding > 0 do
    {i, v, w, f, t} = Operands.from_decimal(number)
    do_plural_rule(locale, i, v, w, f, t, 0)
  end

  # Fallback: validate the locale identifier and retry
  def plural_rule(number, locale_name, rounding)
      when is_binary(locale_name) or is_atom(locale_name) do
    with {:ok, locale} <- Localize.validate_locale(locale_name) do
      plural_rule(number, locale, rounding)
    end
  end

  def plural_rule(number, %LanguageTag{}, rounding)
      when (is_float(number) or is_struct(number, Decimal)) and
             not (is_integer(rounding) and rounding > 0) do
    {:error, Localize.Utils.Helpers.invalid_value(rounding, "a positive integer")}
  end

  def plural_rule(number, %LanguageTag{}, _rounding) do
    {:error,
     Localize.Utils.Helpers.invalid_value(number, "a number, a Decimal or a number string")}
  end

  def plural_rule(_number, locale, _rounding) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  defp plural_rule_with_exponent(%Decimal{} = number, e, locale, _rounding) do
    shifted = %{number | exp: number.exp + e}
    {i, v, w, f, t} = Operands.from_decimal(shifted)
    do_plural_rule(locale, i, v, w, f, t, e)
  end

  # ── Generated plural rule functions ───────────────────────────

  @doc false
  # The rule set functions, each with the locales it serves.
  #
  # The map is a literal, so its success typing names every rule set and
  # locale; the spec states the shape instead.
  @dialyzer {:nowarn_function, rule_sets: 0}
  @spec rule_sets() :: %{atom() => [atom(), ...]}
  def rule_sets do
    @rule_set_locales
  end

  # Silence warnings since the success typing of each rule set function
  # depends on the categories its rules name.
  @dialyzer {:nowarn_function, [do_plural_rule: 7, locale_plural_rule: 7]}

  @spec do_plural_rule(
          LanguageTag.t(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer(),
          non_neg_integer()
        ) :: Localize.Number.PluralRule.plural_type() | {:error, Exception.t()}

  defp do_plural_rule(%LanguageTag{} = language_tag, i, v, w, f, t, e) do
    language_tag
    |> rules_locale()
    |> locale_plural_rule(i, v, w, f, t, e)
  end

  # One public function per rule set, of the operands i, v, w, f, t and e
  # (`Localize.Number.PluralRule.Operands`), returning the category its
  # rules select in semantic order.
  for {function_name, _locales, rules} <- @rule_sets do
    function_body = rules_to_condition_statement(rules, __MODULE__)

    @doc false
    @dialyzer {:nowarn_function, [{function_name, 6}]}
    @spec unquote(function_name)(
            non_neg_integer(),
            non_neg_integer(),
            non_neg_integer(),
            non_neg_integer(),
            non_neg_integer(),
            non_neg_integer()
          ) :: Localize.Number.PluralRule.plural_type()
    def unquote(function_name)(i, v, w, f, t, e) do
      # silence unused variable warnings
      _ = {i, v, w, f, t, e}
      unquote(function_body)
    end
  end

  for {function_name, locales, _rules} <- @rule_sets, locale_name <- locales do
    defp locale_plural_rule(unquote(locale_name), i, v, w, f, t, e) do
      unquote(function_name)(i, v, w, f, t, e)
    end
  end

  Module.delete_attribute(__MODULE__, :rules_at_compile)
  Module.delete_attribute(__MODULE__, :rule_sets)

  defp locale_plural_rule(locale_id, _i, _v, _w, _f, _t, _e) do
    {:error, Localize.UnknownPluralRulesError.exception(locale_id: locale_id, type: :cardinal)}
  end
end
