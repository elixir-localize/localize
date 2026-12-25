defmodule Localize.Number.PluralRule do
  @moduledoc """
  Defines plural rule modules for cardinal and ordinal number
  categories according to the CLDR plural rules specification.

  At compile time, this module generates two child modules:

  * `Localize.Number.PluralRule.Cardinal` — implements cardinal
    plural rules (used for counting: "1 item", "2 items").

  * `Localize.Number.PluralRule.Ordinal` — implements ordinal
    plural rules (used for ordering: "1st", "2nd", "3rd").

  Each generated module contains per-locale `plural_rule/2`
  functions that classify a number into one of the CLDR plural
  categories: `:zero`, `:one`, `:two`, `:few`, `:many`, or
  `:other`.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.LanguageTag
  alias Localize.Number.PluralRule.Operands
  alias Localize.Utils.Math

  @type operand :: any()

  @typedoc """
  The plural categories into which a number can be classified.

  """
  @type plural_type :: :zero | :one | :two | :few | :many | :other

  @typedoc """
  A plural rule definition before compilation.

  """
  @type plural_rule :: Keyword.t()

  @plural_types [:zero, :one, :two, :few, :many, :other]

  # ICU is given a number of up to 15 digits, which its operands hold exactly.
  @icu_operand_limit 1_000_000_000_000_000

  @doc """
  Returns the list of possible plural categories.

  ### Returns

  * A list of plural type atoms.

  ### Example

      iex> Localize.Number.PluralRule.known_plural_types()
      [:zero, :one, :two, :few, :many, :other]

  """
  @spec known_plural_types :: [plural_type(), ...]
  def known_plural_types do
    @plural_types
  end

  @doc """
  Returns the plural category for a given number.

  ### Arguments

  * `number` is an integer, float, or Decimal number.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale identifier string or a
    `t:Localize.LanguageTag.t/0`. The default is `"en"`.

  * `:type` is either `:cardinal` or `:ordinal`.
    The default is `:cardinal`.

  ### Returns

  * A plural category atom: `:zero`, `:one`, `:two`, `:few`,
    `:many`, or `:other`.

  * `{:error, exception}` if no plural rules are available
    for the given locale.

  ### Examples

      iex> Localize.Number.PluralRule.plural_type(1, locale: "en")
      :one

      iex> Localize.Number.PluralRule.plural_type(2, locale: "en")
      :other

      iex> Localize.Number.PluralRule.plural_type(1, locale: "en", type: :ordinal)
      :one

      iex> Localize.Number.PluralRule.plural_type(2, locale: "en", type: :ordinal)
      :two

  """
  @spec plural_type(number() | Decimal.t(), Keyword.t()) ::
          plural_type() | {:error, Exception.t()}
  @dialyzer {:nowarn_function, plural_type: 2}
  def plural_type(number, options \\ [])

  def plural_type(number, options)
      when (is_number(number) or is_struct(number, Decimal)) and is_keyword_list(options) do
    case Localize.Backend.resolve(options) do
      :nif -> plural_type_nif(number, options)
      :elixir -> plural_type_elixir(number, options)
    end
  end

  def plural_type(_number, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def plural_type(number, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(number, "a number or a Decimal")}
  end

  # A number with more digits than ICU's operands hold exactly takes the
  # Elixir rules.
  defp plural_type_nif(number, options) do
    icu_number = icu_number(number)

    if icu_operands?(icu_number) do
      icu_plural_type(icu_number, options)
    else
      plural_type_elixir(number, options)
    end
  end

  # `Localize.Nif.plural_rule/3` returns `{:ok, plural_type}`, and both
  # backends the bare category.
  defp icu_plural_type(number, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    type = Keyword.get(options, :type, :cardinal)

    with {:ok, _module} <- plural_rules_module(type),
         {:ok, locale_string} <- validated_locale_string(locale),
         {:ok, plural} <- Localize.Nif.plural_rule(number, locale_string, type) do
      plural
    end
  end

  # A float is rounded to the fraction digits the Elixir rules consider, and
  # read by its shortest digits. A `Decimal` keeps the digits it shows.
  defp icu_number(number) when is_float(number) do
    number
    |> Operands.shortest_decimal()
    |> Localize.Utils.Decimal.round(Math.default_rounding(), Math.default_rounding_mode())
    |> Localize.Utils.Decimal.reduce()
  end

  defp icu_number(number) do
    number
  end

  # ICU holds the value as a float and its integer and fraction digits as
  # 64-bit integers, so 15 digits are exact in each.
  defp icu_operands?(number) when is_integer(number) do
    abs(number) < @icu_operand_limit
  end

  defp icu_operands?(%Decimal{coef: coef}) when coef in [:NaN, :inf] do
    true
  end

  defp icu_operands?(%Decimal{coef: coef, exp: exp}) when exp in 0..15 do
    coef * Integer.pow(10, exp) < @icu_operand_limit
  end

  defp icu_operands?(%Decimal{coef: coef, exp: exp}) do
    exp in -15..-1//1 and coef < @icu_operand_limit
  end

  # The NIF backend validates the locale through the same canonical
  # path as the Elixir backend (`Localize.validate_locale/1`) and hands
  # ICU the canonical BCP 47 string, so both backends resolve aliases,
  # likely subtags and `-u-` extensions identically.
  defp validated_locale_string(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      {:ok, LanguageTag.to_string(language_tag)}
    end
  end

  defp plural_type_elixir(number, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    type = Keyword.get(options, :type, :cardinal)

    locale =
      case Localize.validate_locale(locale) do
        {:ok, language_tag} -> language_tag
        {:error, _} -> nil
      end

    if locale do
      with {:ok, module} <- plural_rules_module(type) do
        module.plural_rule(number, locale)
      end
    else
      {:error,
       Localize.UnknownPluralRulesError.exception(
         locale_id: Keyword.get(options, :locale, Localize.get_locale()),
         type: type
       )}
    end
  end

  defp plural_rules_module(:cardinal) do
    {:ok, Localize.Number.PluralRule.Cardinal}
  end

  defp plural_rules_module(:ordinal) do
    {:ok, Localize.Number.PluralRule.Ordinal}
  end

  defp plural_rules_module(type) do
    {:error,
     Localize.InvalidValueError.exception(
       value: type,
       expected: :plural_type,
       allowed_values: [:cardinal, :ordinal]
     )}
  end

  @doc false
  # The locale whose plural rules apply to a tag, given the locales that
  # have rules. TR35 gives plural rules their own inheritance, the
  # `plurals` component of `parentLocales`, so this is the first locale on
  # the tag's plurals chain that has rules. The chain starts from the CLDR
  # locale the request resolves to, never the configured locale that
  # serves its data: CLDR has plural rules for every locale, and `ru` in
  # an application configured for `en` alone took English rules.
  #
  # A request that resolves to the root still takes its language's rules
  # where CLDR has them (`ars`, `bal`, `ny`); the root itself, asked for as
  # `und`, takes the root's, although its validated tag carries the likely
  # language `en`.
  @spec rules_locale(LanguageTag.t(), %{atom() => true}) :: atom()
  def rules_locale(%LanguageTag{resolved_locale_id: locale_id} = language_tag, rule_locales) do
    chain_locale = chain_rules_locale(locale_id, rule_locales)

    if is_nil(chain_locale) do
      root_rules_locale(language_tag, rule_locales)
    else
      chain_locale
    end
  end

  defp chain_rules_locale(locale_id, rule_locales)
       when is_atom(locale_id) and not is_nil(locale_id) do
    case Localize.Locale.fallback_chain(locale_id, component: :plurals) do
      {:ok, chain} -> Enum.find(chain, &(&1 != :und and is_map_key(rule_locales, &1)))
      {:error, _exception} -> nil
    end
  end

  defp chain_rules_locale(_locale_id, _rule_locales) do
    nil
  end

  defp root_rules_locale(%LanguageTag{language: language} = language_tag, rule_locales) do
    cond do
      requests_root?(language_tag) -> :und
      is_map_key(rule_locales, language) -> language
      true -> :und
    end
  end

  # A validated tag carries the likely subtags of the root, `en-Latn-US`;
  # its canonical id is what was asked for, "und" or "und-u-nu-latn".
  defp requests_root?(%LanguageTag{canonical_locale_id: canonical}) when is_binary(canonical) do
    LanguageTag.root_locale?(canonical)
  end

  defp requests_root?(%LanguageTag{}) do
    false
  end

  # ── Compile-time data loading ─────────────────────────────────
  #
  # Moved to `Localize.Number.PluralRule.Loader` so that the
  # `Cardinal` and `Ordinal` modules can compile-time depend on a
  # leaf module without inheriting this module's runtime back-edges
  # into the broader compile-connected cycle.
end
