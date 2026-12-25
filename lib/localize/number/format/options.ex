defmodule Localize.Number.Format.Options do
  @moduledoc """
  Validation and resolution of number formatting options.

  `validate_options/2` resolves a keyword list of the options accepted by `Localize.Number.to_string/2` into a `t:Localize.Number.Format.Options.t/0` struct — locale validation, number system resolution, format pattern lookup, currency data loading and symbol resolution all happen once. Passing the resulting struct to `Localize.Number.to_string/2` bypasses that resolution on every call, which is significantly faster when formatting many numbers with the same locale and format. See the [Performance and optimization](number_formatting.html#performance-and-optimization) section of the Number Formatting guide for benchmarks.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]
  import Localize.Macros, only: [warn_once: 2]

  alias Localize.Number.{Format, Symbol, System}
  alias Localize.Number.Format.Rounding

  @deprecated_options [
    minimum_significant_digits: :min_significant_digits,
    maximum_significant_digits: :max_significant_digits
  ]

  @options [
    :locale,
    :number_system,
    :currency,
    :format,
    :grammatical_case,
    :grammatical_gender,
    :grammatical_number,
    :grammatical_definiteness,
    :currency_digits,
    :currency_spacing,
    :currency_symbol,
    :symbols,
    :use_grouping,
    :minimum_grouping_digits,
    :locale_minimum_grouping_digits,
    :pattern,
    :rounding_mode,
    :fractional_digits,
    :min_fractional_digits,
    :max_fractional_digits,
    :maximum_integer_digits,
    :minimum_integer_digits,
    :min_significant_digits,
    :max_significant_digits,
    :round_nearest,
    :wrapper,
    :exponent_style,
    :sign_display,
    :trailing_zero_display,
    :rounding_priority
  ]

  @exponent_styles [:e, :superscript]

  @sign_displays Rounding.sign_displays()

  # ECMA-402's `useGrouping`, whose `false` is `:never` as in MessageFormat 2.
  @use_groupings [:auto, :always, :min2, :never]

  # Which of a currency's digit counts sets the fraction digits: CLDR's
  # (accounting), CLDR's cash digits and increment, or ISO 4217's. An
  # integer up to `@maximum_currency_digits` is that many digits.
  @currency_digits [:accounting, :cash, :iso]
  @maximum_currency_digits 6143

  @rounding_modes Rounding.rounding_modes()

  # The options `Rounding.validated_options/2` validates, and what it gives
  # for a number formatted with none of them and no currency's digits, as
  # most are.
  @rounding_options [
    :rounding_mode,
    :min_significant_digits,
    :max_significant_digits,
    :minimum_integer_digits,
    :maximum_integer_digits,
    :sign_display,
    :trailing_zero_display,
    :rounding_priority,
    :fractional_digits,
    :min_fractional_digits,
    :max_fractional_digits,
    :round_nearest
  ]
  @default_rounding @rounding_options |> Map.new(&{&1, nil}) |> Rounding.validated_options(nil)

  @standard_formats [
    :standard,
    :accounting,
    :currency,
    :scientific,
    :engineering,
    :percent,
    :permille,
    :currency_no_symbol,
    :accounting_no_symbol,
    :currency_alpha_next_to_number,
    :accounting_alpha_next_to_number
  ]

  # TR35 specifies the engineering rule but CLDR ships no
  # `scientificFormats/engineering` block. When the user passes
  # `format: :engineering`, we synthesize this pattern: max 3 integer
  # digits → exponent forced to a multiple of 3; up to 6 fraction
  # digits in the mantissa for full `Decimal` precision through the
  # exponent shift. Users wanting different precision should pass an
  # explicit pattern string such as `"##0.###E0"`.
  @default_engineering_pattern "##0.######E0"

  @short_formats [
    :currency_short,
    :currency_long_with_symbol,
    :currency_long,
    :decimal_short,
    :decimal_long
  ]

  # The fields of a locale's `Localize.Number.Format` a decimal format reads,
  # kept per locale and number system in `Localize.FormatCache`. The compact
  # formats are left out: they are most of the struct, an ETS read copies
  # the entry, and the compact formatters read them from the locale.
  @cached_format_fields @standard_formats ++ [:currency_spacing]

  # The struct has at most 31 fields, so with `:__struct__` it is a flat
  # map: past 32 keys a map is a hash map, and building or updating one
  # costs about a microsecond where a flat map costs tens of nanoseconds.
  # A test holds it there.
  defstruct @options

  @type t :: %__MODULE__{}

  @currency_indicator "¤"

  # The most fraction digits any number is written with, and the exponents a
  # `Decimal` increment may have: those of a decimal128.
  @maximum_fraction_digits Rounding.maximum_places()

  # Set default fractional digits from the currency data when the
  # caller hasn't provided fractional_digits and the format is either a
  # standard currency format (an atom like :currency or :accounting) or
  # a pattern string with a currency sign. TR35 has the currency's
  # supplemental data override a currency pattern's decimal places, as
  # ICU does; a pattern with significant digits keeps them.
  @currency_fraction_formats [
    :currency,
    :accounting,
    :standard,
    :currency_no_symbol,
    :accounting_no_symbol,
    :currency_alpha_next_to_number,
    :accounting_alpha_next_to_number,
    # The long forms apply the currency's fraction digits to the
    # number portion per ECMA-402 `currencyDisplay: "name"`:
    # "1,234.50 US dollars", not "1,234.5 US dollars".
    :currency_long,
    :currency_long_with_symbol
  ]

  # # Returns the default options for number formatting.
  # #
  # # These serve as the base options that user-supplied
  # # options are merged on top of.
  # defp default_options do
  #   [
  #     locale: :en,
  #     number_system: :default,
  #     currency: nil,
  #     format: :standard,
  #     grammatical_case: :nominative,
  #     grammatical_gender: nil,
  #     currency_format: nil,
  #     currency_digits: :accounting,
  #     currency_spacing: nil,
  #     currency_symbol: nil,
  #     symbols: nil,
  #     minimum_grouping_digits: 0,
  #     pattern: nil,
  #     rounding_mode: :half_even,
  #     fractional_digits: nil,
  #     maximum_integer_digits: nil,
  #     round_nearest: nil,
  #     wrapper: nil,
  #     separators: nil
  #   ]
  # end

  @doc """
  Validates and resolves number formatting options into an
  `Options` struct.

  This function performs locale validation, number system
  resolution, format pattern lookup, currency data loading,
  and symbol resolution. The resulting struct can be passed
  directly to `Localize.Number.to_string/2` to bypass options
  resolution on each call.

  This is useful when formatting many numbers with the same
  locale and format. See the
  [Performance and optimization](number_formatting.html#performance-and-optimization)
  section of the Number Formatting guide for benchmarks and
  usage guidance.

  ### Arguments

  * `number` is a representative number, such as `0`. The
    struct formats numbers of either sign: each call takes the
    sign from the number it formats.

  * `options` is a keyword list of the same options accepted by
    `Localize.Number.to_string/2`.

  ### Returns

  * `{:ok, options_struct}` where `options_struct` is a
    `t:Localize.Number.Format.Options.t/0`.

  * `{:error, exception}` if any option is invalid.

  ### Examples

      iex> {:ok, options} = Localize.Number.Format.Options.validate_options(0, locale: :en)
      iex> {:ok, _} = Localize.Number.to_string(1234.56, options)

  """
  @spec validate_options(number() | Decimal.t(), Keyword.t()) ::
          {:ok, t()} | {:error, Exception.t()}
  def validate_options(number, options) when is_keyword_list(options) do
    options = deprecated_option_names(options)
    locale = Keyword.get(options, :locale, Localize.get_locale())
    currency = Keyword.get(options, :currency)
    format = options |> Keyword.get(:format, :standard) |> resolve_format_alias(currency)
    number_system = Keyword.get(options, :number_system, :default)
    rounding_mode = Keyword.get(options, :rounding_mode, :half_even)
    currency_digits = Localize.Currency.currency_digits_choice(options)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_data} <- locale_number_data(language_tag, number_system),
         {:ok, currency_struct} <- resolve_currency(format, currency, language_tag),
         format <-
           maybe_switch_currency_format(
             format,
             currency_struct,
             language_tag,
             options[:currency_symbol]
           ),
         :ok <- validate_currency_terms(currency_struct, currency_digits),
         :ok <- validate_exponent_style(Keyword.get(options, :exponent_style)),
         :ok <- validate_use_grouping(Keyword.get(options, :use_grouping)),
         :ok <- validate_grouping_digits(Keyword.get(options, :minimum_grouping_digits)),
         {:ok, rounding} <-
           validate_rounding(options, rounding_mode, format, currency_struct, currency_digits),
         :ok <- validate_wrapper(Keyword.get(options, :wrapper)),
         {:ok, grammar} <- Localize.GrammaticalFeature.from_options(options),
         {:ok, symbols} <- resolve_symbols(locale_data.symbols, currency_struct),
         {:ok, resolved_format, formats} <- resolve_format(format, locale_data) do
      currency_symbol = resolve_currency_symbol(currency_struct, options[:currency_symbol])
      currency_spacing = resolve_currency_spacing(currency_struct, formats)

      pattern =
        if negative?(number) do
          :negative
        else
          :positive
        end

      # The struct is built by one update of every field, a single copy of
      # its flat map. A field the options name and nothing resolves is taken
      # as given: the first value of a key given twice, as validated.
      {:ok,
       %{
         struct(__MODULE__)
         | locale: language_tag,
           number_system: locale_data.system_name,
           currency: currency_struct,
           format: resolved_format,
           symbols: symbols,
           locale_minimum_grouping_digits: locale_data.minimum_grouping_digits,
           currency_symbol: currency_symbol,
           currency_spacing: currency_spacing,
           currency_digits: currency_digits,
           pattern: pattern,
           use_grouping: Keyword.get(options, :use_grouping),
           minimum_grouping_digits: Keyword.get(options, :minimum_grouping_digits),
           wrapper: Keyword.get(options, :wrapper),
           exponent_style: Keyword.get(options, :exponent_style),
           grammatical_case: Map.get(grammar, :grammatical_case),
           grammatical_gender: Map.get(grammar, :grammatical_gender),
           grammatical_number: Map.get(grammar, :grammatical_number),
           grammatical_definiteness: Map.get(grammar, :grammatical_definiteness),
           rounding_mode: rounding.rounding_mode,
           min_significant_digits: rounding.min_significant_digits,
           max_significant_digits: rounding.max_significant_digits,
           minimum_integer_digits: rounding.minimum_integer_digits,
           maximum_integer_digits: rounding.maximum_integer_digits,
           sign_display: rounding.sign_display,
           trailing_zero_display: rounding.trailing_zero_display,
           rounding_priority: rounding.rounding_priority,
           fractional_digits: rounding.fractional_digits,
           min_fractional_digits: rounding.min_fractional_digits,
           max_fractional_digits: rounding.max_fractional_digits,
           round_nearest: rounding.round_nearest
       }}
    end
  end

  def validate_options(_number, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  # ── Format aliases ──────────────────────────────────────────

  # `:short` and `:long` are accepted for compatibility with ex_cldr,
  # resolving to the compact decimal formats or, when a currency is
  # specified, to the compact currency formats.
  defp resolve_format_alias(:short, nil) do
    :decimal_short
  end

  defp resolve_format_alias(:short, _currency) do
    :currency_short
  end

  defp resolve_format_alias(:long, nil) do
    :decimal_long
  end

  defp resolve_format_alias(:long, _currency) do
    :currency_long
  end

  defp resolve_format_alias(format, _currency) do
    format
  end

  # ── Number system resolution ────────────────────────────────

  defp resolve_number_system(language_tag, :default) do
    System.number_system_from_locale(language_tag)
  end

  defp resolve_number_system(language_tag, nil) do
    System.number_system_from_locale(language_tag)
  end

  defp resolve_number_system(language_tag, system_name) do
    System.system_name_from(system_name, language_tag)
  end

  # ── Currency resolution ─────────────────────────────────────

  defp resolve_currency(_format, %Localize.Currency{} = currency, _language_tag) do
    {:ok, currency}
  end

  defp resolve_currency(format, nil, %Localize.LanguageTag{} = language_tag)
       when format in [:currency, :currency_long, :currency_long_with_symbol] do
    with {:ok, code} <- Localize.Currency.currency_from_locale(language_tag) do
      currency_for_locale(code, language_tag)
    end
  end

  defp resolve_currency(format, nil, %Localize.LanguageTag{} = language_tag)
       when is_binary(format) do
    if String.contains?(format, @currency_indicator) do
      with {:ok, code} <- Localize.Currency.currency_from_locale(language_tag) do
        currency_for_locale(code, language_tag)
      end
    else
      {:ok, nil}
    end
  end

  defp resolve_currency(_, currency, language_tag) when not is_nil(currency) do
    with {:ok, code} <- Localize.Currency.validate_currency(currency) do
      currency_for_locale(code, language_tag)
    end
  end

  defp resolve_currency(_format, _currency, _language_tag) do
    {:ok, nil}
  end

  # A locale's CLDR data lists the currencies it names, and a sparse
  # locale lists few, so a currency missing from it ("ady" has no KWD,
  # "es" no VED) is formatted with its parent's data, ending at the
  # default locale. The digits are the currency's own whatever the
  # locale; only the symbol and names come from a fallback locale.
  defp currency_for_locale(code, language_tag) do
    Localize.Currency.currency_for_code(code, locale: language_tag, fallback: true)
  end

  # ── Format auto-switch ──────────────────────────────────────

  # `currency_symbol: :none` flips any currency-shaped format to
  # the corresponding no-symbol variant. The result uses the
  # CLDR `currency_no_symbol` (or `accounting_no_symbol`) pattern
  # so spacing, grouping and decimal separators stay locale-
  # correct — only the symbol character is omitted.
  defp maybe_switch_currency_format(:standard, %Localize.Currency{}, _language_tag, :none) do
    :currency_no_symbol
  end

  defp maybe_switch_currency_format(:currency, %Localize.Currency{}, _language_tag, :none) do
    :currency_no_symbol
  end

  defp maybe_switch_currency_format(:accounting, %Localize.Currency{}, _language_tag, :none) do
    :accounting_no_symbol
  end

  defp maybe_switch_currency_format(:standard, %Localize.Currency{}, language_tag, _symbol) do
    case Localize.Currency.currency_format_from_locale(language_tag) do
      {:ok, format} -> format
      _ -> :currency
    end
  end

  defp maybe_switch_currency_format(format, _currency, _language_tag, _symbol) do
    format
  end

  # ── Rounding mode validation ────────────────────────────────

  # ── Rounding options validation ─────────────────────────────

  # The rounding options, validated by `Rounding.validated_options/2`, which
  # also fills the fraction digits a currency format's currency gives for
  # the bounds the caller did not, as ECMA-402's currency defaults are. A
  # float increment is read as its shortest decimal, which every step after
  # this rounds with exactly.
  defp validate_rounding(options, rounding_mode, format, currency, currency_digits) do
    default = default_currency_fractional_digits(format, currency, currency_digits)

    if is_nil(default) and not Enum.any?(options, &rounding_option?/1) do
      @default_rounding
    else
      validate_given_rounding(options, rounding_mode, default)
    end
  end

  defp rounding_option?({option, _value}) do
    option in @rounding_options
  end

  defp validate_given_rounding(options, rounding_mode, default) do
    given = %{
      rounding_mode: rounding_mode,
      min_significant_digits: Keyword.get(options, :min_significant_digits),
      max_significant_digits: Keyword.get(options, :max_significant_digits),
      minimum_integer_digits: Keyword.get(options, :minimum_integer_digits),
      maximum_integer_digits: Keyword.get(options, :maximum_integer_digits),
      sign_display: Keyword.get(options, :sign_display),
      trailing_zero_display: Keyword.get(options, :trailing_zero_display),
      rounding_priority: Keyword.get(options, :rounding_priority),
      fractional_digits: Keyword.get(options, :fractional_digits),
      min_fractional_digits: Keyword.get(options, :min_fractional_digits),
      max_fractional_digits: Keyword.get(options, :max_fractional_digits),
      round_nearest: exact_increment(Keyword.get(options, :round_nearest))
    }

    case Rounding.validated_options(given, default) do
      {:ok, fields} -> {:ok, fields}
      {:error, {option, value}} -> {:error, invalid_rounding_option(option, value)}
    end
  end

  defp exact_increment(increment) when is_float(increment) and increment >= 0 do
    Rounding.to_decimal(increment)
  end

  defp exact_increment(increment) do
    increment
  end

  defp invalid_rounding_option(:rounding_mode, mode) do
    Localize.InvalidValueError.exception(
      value: mode,
      expected: :rounding_mode,
      allowed_values: @rounding_modes
    )
  end

  defp invalid_rounding_option(option, value)
       when option in [:min_significant_digits, :max_significant_digits] do
    Localize.InvalidValueError.exception(
      value: value,
      expected: "an integer in 1..21",
      context: Atom.to_string(option)
    )
  end

  defp invalid_rounding_option(:significant_order, {min, max}) do
    Localize.InvalidValueError.exception(
      value: {min, max},
      expected: "max_significant_digits (#{max}) to be >= min_significant_digits (#{min})"
    )
  end

  defp invalid_rounding_option(:minimum_integer_digits, digits) do
    Localize.InvalidValueError.exception(
      value: digits,
      expected: "minimum_integer_digits to be an integer in 1..21"
    )
  end

  defp invalid_rounding_option(:sign_display, sign_display) do
    Localize.InvalidValueError.exception(
      value: sign_display,
      expected: :sign_display,
      allowed_values: @sign_displays
    )
  end

  defp invalid_rounding_option(:trailing_zero_display, display) do
    Localize.InvalidValueError.exception(
      value: display,
      expected: :trailing_zero_display,
      allowed_values: [:auto, :strip_if_integer]
    )
  end

  defp invalid_rounding_option(:rounding_priority, priority) do
    Localize.InvalidValueError.exception(
      value: priority,
      expected: :rounding_priority,
      allowed_values: [:auto, :more_precision, :less_precision]
    )
  end

  defp invalid_rounding_option(:fraction_order, {minimum, maximum}) do
    Localize.InvalidValueError.exception(
      value: {minimum, maximum},
      expected:
        "the maximum fractional digits (#{maximum}) to be >= the minimum fractional digits (#{minimum})"
    )
  end

  defp invalid_rounding_option(:round_nearest, increment) do
    Localize.InvalidValueError.exception(
      value: increment,
      expected: "round_nearest to be a finite number that is not negative"
    )
  end

  defp invalid_rounding_option(:maximum_integer_digits = key, digits) do
    non_negative_digits(key, digits)
  end

  defp invalid_rounding_option(key, digits) when is_integer(digits) and digits >= 0 do
    Localize.InvalidValueError.exception(
      value: digits,
      expected: "#{key} to be an integer from 0 to #{@maximum_fraction_digits}"
    )
  end

  defp invalid_rounding_option(key, digits) do
    non_negative_digits(key, digits)
  end

  defp non_negative_digits(key, digits) do
    Localize.InvalidValueError.exception(
      value: digits,
      expected: "#{key} to be a non-negative integer"
    )
  end

  # ── Currency digits validation ──────────────────────────────

  # With a currency, its own terms are checked as `Localize.Currency.round/3`
  # checks them, so a custom currency with invalid digits or rounding is an
  # error here too rather than formatted with a default.
  defp validate_currency_terms(nil, currency_digits) do
    validate_currency_digits(currency_digits)
  end

  defp validate_currency_terms(%Localize.Currency{} = currency, currency_digits) do
    case Localize.Currency.rounding_terms(currency, currency_digits: currency_digits) do
      {:ok, _terms} -> :ok
      {:error, _exception} = error -> error
    end
  end

  defp validate_currency_digits(digits) when digits in @currency_digits do
    :ok
  end

  defp validate_currency_digits(digits)
       when is_integer(digits) and digits in 0..@maximum_currency_digits do
    :ok
  end

  defp validate_currency_digits(digits) do
    {:error,
     Localize.InvalidValueError.exception(
       value: digits,
       expected: :currency_digits,
       allowed_values: @currency_digits
     )}
  end

  # The names the significant-digit options had before 1.14.0, read until
  # 2.0 with a warning logged once for each. The new name wins when both
  # are given.
  defp deprecated_option_names(options) do
    Enum.reduce(@deprecated_options, options, &rename_deprecated_option/2)
  end

  defp rename_deprecated_option({deprecated, current}, options) do
    {value, options} = Keyword.pop(options, deprecated)

    if is_nil(value) do
      options
    else
      warn_deprecated(deprecated, current)
      Keyword.put_new(options, current, value)
    end
  end

  defp warn_deprecated(deprecated, current) do
    warn_once(
      deprecated,
      "The #{inspect(deprecated)} option is deprecated and will be removed in " <>
        "Localize 2.0. Use #{inspect(current)}."
    )
  end

  # ── Significant-digit validation ────────────────────────────

  # Per ECMA-402 / TR35, both options must be positive integers in
  # 1..21, and `maximum` must be `>= minimum` when both are set.
  # `nil` means "not set"; the formatter falls back to the format
  # pattern's significant-digit metadata (which defaults to no
  # rounding when the pattern has no `@`).
  # ── Exponent style validation ──────────────────────────────

  # Controls how scientific patterns render the exponent. `:e` (the
  # default, including `nil`) emits `<exp_symbol><sign><digits>` per
  # `Localize.Number.Formatter.Decimal.reassemble_number_string/3`.
  # `:superscript` emits `<superscriptingExponent>10<superscript_digits>`
  # — the `1.23 × 10⁴` form. Anything else is rejected so unfamiliar
  # values surface as clear errors rather than silently emitting the
  # default.
  defp validate_use_grouping(use_grouping)
       when is_nil(use_grouping) or use_grouping in @use_groupings do
    :ok
  end

  defp validate_use_grouping(use_grouping) do
    {:error,
     Localize.InvalidValueError.exception(
       value: use_grouping,
       expected: :use_grouping,
       allowed_values: @use_groupings
     )}
  end

  defp validate_grouping_digits(digits)
       when is_nil(digits) or (is_integer(digits) and digits >= 0) do
    :ok
  end

  defp validate_grouping_digits(digits) do
    {:error,
     Localize.InvalidValueError.exception(
       value: digits,
       expected: "minimum_grouping_digits to be a non-negative integer"
     )}
  end

  defp validate_exponent_style(nil) do
    :ok
  end

  defp validate_exponent_style(style) when style in @exponent_styles do
    :ok
  end

  defp validate_exponent_style(style) do
    {:error,
     Localize.InvalidValueError.exception(
       value: style,
       expected: :exponent_style,
       allowed_values: @exponent_styles
     )}
  end

  # ── Minimum integer digits validation ──────────────────────

  # ECMA-402 `minimumIntegerDigits`: a positive integer in 1..21.
  # `nil` means "not set" — the format pattern's own minimum
  # integer width (its leading `0` placeholders) applies unchanged.
  # ── Digit count validation ─────────────────────────────────

  # `:fractional_digits`, `:min_fractional_digits`,
  # `:max_fractional_digits` and `:maximum_integer_digits` are digit
  # counts, so none is negative. `nil` means "not set". Fraction digits are
  # no more than are ever written, the places decimal128 has.
  # A minimum above the maximum has no digits to write, as for significant
  # digits. `:fractional_digits` is the bound that is not given itself. As
  # ECMA-402 does, bounds that significant digits cause to be ignored are not
  # compared.
  # ── Rounding increment validation ──────────────────────────

  # `:round_nearest` is a finite number, not negative; `nil` means "not set".
  # Zero is no increment, which is how a currency's own is turned off. A
  # `Decimal` is well formed and its exponent is one `Localize.Currency.round/3`
  # takes, so that no power of ten the size of a larger one is built.
  # ── Wrapper validation ─────────────────────────────────────

  # `:wrapper` is called with each formatted string and its tag.
  defp validate_wrapper(nil) do
    :ok
  end

  defp validate_wrapper(wrapper) when is_function(wrapper, 2) do
    :ok
  end

  defp validate_wrapper(wrapper) do
    {:error,
     Localize.InvalidValueError.exception(
       value: wrapper,
       expected: "wrapper to be a function of arity 2"
     )}
  end

  # ── Rounding priority validation ───────────────────────────

  # ECMA-402 `roundingPriority`: resolves the conflict when both
  # fraction-digit and significant-digit bounds are given. `:auto`
  # (or `nil`, the default) lets significant digits win;
  # `:more_precision` / `:less_precision` pick the bound that
  # yields more/fewer digits for the value being formatted.
  # ── Trailing zero display validation ───────────────────────

  # ECMA-402 `trailingZeroDisplay`: `:auto` (or `nil`, the default)
  # keeps the minimum-fraction padding; `:strip_if_integer` drops
  # the fraction entirely when the rounded value is an integer.
  # ── Sign display validation ────────────────────────────────

  # Mirrors ECMA-402 `signDisplay` (auto | always | exceptZero |
  # negative | never) as snake_case atoms. `nil` means "not set"
  # and behaves as `:auto` — the format pattern's own sign
  # handling applies unchanged.
  # ── Symbols resolution ──────────────────────────────────────

  # A currency amount is separated by the locale's currency symbols where it
  # has them: CLDR gives `fr-CH` a `currencyDecimal` and `de-AT` a
  # `currencyGroup` that differ from their plain-number separators.
  defp resolve_symbols(nil, _currency) do
    {:ok, nil}
  end

  defp resolve_symbols(symbols, nil) do
    {:ok, symbols}
  end

  defp resolve_symbols(symbols, currency) do
    {:ok, Symbol.for_currency(symbols, currency)}
  end

  # ── Locale number data ──────────────────────────────────────

  # The locale data a format reads: the number system the request
  # resolves to, and the symbols, standard format patterns, currency
  # spacing and minimum grouping digits of that system. The data pipeline
  # stores them in each locale's `:number_data` (`number_data/4`), so a
  # format reads them from the locale data, which copies nothing, and
  # only the number system is resolved here.
  #
  # Locale data generated before `:number_data` was stored, and any read
  # while a `Localize.Locale.Transformer` is configured (the stored data
  # has not been through it), derive them from reads of the locale. Those
  # reads and the merge of the system's formats with its fallbacks' were
  # most of a format's cost (#67), so their result is kept in
  # `Localize.FormatCache` per locale and number system.
  defp locale_number_data(language_tag, number_system) do
    case generated_number_data(language_tag) do
      {:ok, number_data} -> system_number_data(number_data, language_tag, number_system)
      :none -> cached_locale_number_data(language_tag, number_system)
    end
  end

  defp generated_number_data(language_tag) do
    if Localize.Locale.transformer?() do
      :none
    else
      case Localize.Locale.get(language_tag, [:number_data]) do
        {:ok, %{by_system: _} = number_data} -> {:ok, number_data}
        _not_generated -> :none
      end
    end
  end

  # A system the locale lists has its own entry; any other system in the
  # CLDR inventory takes its symbols and formats from the same fallback
  # systems, so they share one entry, given the system's name here.
  defp system_number_data(number_data, language_tag, number_system) do
    with {:ok, system_name} <- system_in(number_data.systems, language_tag, number_system) do
      case Map.fetch(number_data.by_system, system_name) do
        {:ok, system_data} -> {:ok, system_data}
        :error -> {:ok, %{number_data.unlisted | system_name: system_name}}
      end
    end
  end

  # As `Localize.Number.System.number_system_from_locale/1` and
  # `system_name_from/2` resolve it, from the locale's number systems the
  # number data holds.
  defp system_in(systems, %Localize.LanguageTag{locale: locale}, number_system)
       when number_system in [:default, nil] do
    case locale do
      %{nu: type} when type in [:native, :traditional, :finance] ->
        {:ok, Map.get_lazy(systems, type, fn -> Map.fetch!(systems, :default) end)}

      %{nu: system_name} when not is_nil(system_name) ->
        {:ok, system_name}

      _no_number_system ->
        {:ok, Map.fetch!(systems, :default)}
    end
  end

  defp system_in(systems, _language_tag, number_system) do
    System.resolve_system_name(number_system, systems)
  end

  @doc false
  # A locale's number data, as the data pipeline stores it under
  # `:number_data`: for each number system the locale has data for, the
  # entry a format reads, and one entry for every other system, whose
  # symbols and formats come from the same fallback systems. The entries
  # are built by `Localize.Number.Symbol.symbols_in/3` and
  # `Localize.Number.Format.formats_in/3`, which the readers of a single
  # system call too, so the two cannot differ.
  @spec number_data(map(), map(), map(), non_neg_integer() | nil) :: map()
  def number_data(number_systems, symbols, formats, minimum_grouping_digits) do
    listed =
      (Map.values(number_systems) ++ Map.keys(symbols) ++ Map.keys(formats))
      |> Enum.uniq()

    entry = fn system_name ->
      %{
        system_name: system_name,
        symbols: Symbol.symbols_in(symbols, number_systems, system_name),
        formats: cached_formats(Format.formats_in(formats, number_systems, system_name)),
        minimum_grouping_digits: minimum_grouping_digits
      }
    end

    %{
      systems: number_systems,
      by_system: Map.new(listed, &{&1, entry.(&1)}),
      unlisted: entry.(nil)
    }
  end

  defp cached_locale_number_data(language_tag, number_system) do
    key =
      {:localize, :number_locale_data, language_tag.matched_locale_id,
       system_key(language_tag, number_system)}

    case Localize.FormatCache.lookup(key) do
      {:ok, locale_data} -> {:ok, locale_data}
      :miss -> resolve_locale_number_data(key, language_tag, number_system)
    end
  end

  defp resolve_locale_number_data(key, language_tag, number_system) do
    with {:ok, system_name} <- resolve_number_system(language_tag, number_system) do
      locale_data = %{
        system_name: system_name,
        symbols: symbols_for_system(language_tag, system_name),
        formats: cached_formats(formats_for_system(language_tag, system_name)),
        minimum_grouping_digits: minimum_grouping_digits_for(language_tag)
      }

      Localize.FormatCache.store(key, locale_data)
      {:ok, locale_data}
    end
  end

  # A tag's `-u-nu-` names the system a `:default` request resolves to,
  # as `resolve_number_system/2` reads it. It is kept apart from the same
  # name given as `:number_system`, which resolves differently: `-u-nu-`
  # with a system type the locale lacks, such as `finance` in `en`, is the
  # default system, where the option is an error.
  defp system_key(%Localize.LanguageTag{locale: locale}, number_system)
       when number_system in [:default, nil] do
    case locale do
      %{nu: system_name} when not is_nil(system_name) -> {:nu, system_name}
      _no_number_system -> :default
    end
  end

  defp system_key(_language_tag, number_system) do
    number_system
  end

  defp symbols_for_system(language_tag, system_name) do
    case Symbol.number_symbols_for(language_tag, system_name) do
      {:ok, symbols} -> symbols
      {:error, _no_symbols} -> nil
    end
  end

  defp formats_for_system(language_tag, system_name) do
    case Format.formats_for(language_tag, system_name) do
      {:ok, formats} -> formats
      {:error, _no_formats} -> nil
    end
  end

  defp cached_formats(nil) do
    nil
  end

  defp cached_formats(%Format{} = formats) do
    Map.take(formats, @cached_format_fields)
  end

  defp minimum_grouping_digits_for(language_tag) do
    case Format.minimum_grouping_digits_for(language_tag) do
      {:ok, digits} -> digits
      {:error, _no_digits} -> nil
    end
  end

  # ── Format resolution ───────────────────────────────────────

  # `:engineering` is intercepted before the generic standard-formats
  # lookup. The locale's `Format` struct still goes through (so
  # caller-side downstream resolutions — currency spacing, etc. — still
  # work), but the pattern is the struct's `:engineering` pattern when it
  # is populated or the synthesised default, never the atom literal.
  defp resolve_format(:engineering, %{formats: formats}) do
    pattern =
      case formats do
        %{engineering: p} when is_binary(p) -> p
        _ -> @default_engineering_pattern
      end

    {:ok, pattern, formats}
  end

  # Standard formats: look up the pattern in the locale's formats for
  # the number system. `Format.formats_for/2` inherits per-field from
  # the locale's default system when the requested system has no data
  # of its own, so a numeric system requested via `-u-nu-` (for
  # example `en-u-nu-thai`) always resolves to a pattern string.
  #
  # `:standard` with an algorithmic system (`:hans`, `:roman`, …) is
  # the exception: it stays an atom so `Localize.Number.to_string/2`
  # dispatches to the system's RBNF rules instead of the decimal
  # formatter: TR35 has "the rules for presentation of numbers in an
  # algorithmic system" given by its RBNF rule set. All other standard
  # formats degrade to the default system's pattern (with latin
  # digits) since algorithmic systems define no patterns for them.
  defp resolve_format(format, %{system_name: system_name, formats: formats})
       when format in @standard_formats do
    cond do
      format == :standard and algorithmic_system?(system_name) -> {:ok, :standard, nil}
      is_nil(formats) -> {:ok, format, nil}
      true -> {:ok, Map.get(formats, format) || format, formats}
    end
  end

  # Short formats need no resolution, and a custom pattern none either,
  # but the locale's formats still supply the currency spacing TR35
  # applies wherever a currency sign meets the number.
  defp resolve_format(format, %{formats: formats})
       when format in @short_formats or is_binary(format) do
    {:ok, format, formats}
  end

  defp resolve_format(format, _locale_data) do
    {:ok, format, nil}
  end

  defp algorithmic_system?(system_name) do
    Map.has_key?(System.algorithmic_systems(), system_name)
  end

  # ── Currency symbol resolution ──────────────────────────────

  # ── Currency fractional digits ─────────────────────────────

  defp default_currency_fractional_digits(format, %Localize.Currency{} = currency, digits)
       when format in @currency_fraction_formats do
    currency_fraction_digits(currency, digits)
  end

  defp default_currency_fractional_digits(format, %Localize.Currency{} = currency, digits)
       when is_binary(format) do
    if currency_pattern?(format) do
      currency_fraction_digits(currency, digits)
    end
  end

  defp default_currency_fractional_digits(_format, _currency, _currency_digits) do
    nil
  end

  # The fraction bounds given, with the currency's default for the rest.
  # The digits `Localize.Currency.round/3` rounds to, so a rounded amount
  # formats as it was rounded. The terms were validated with the options.
  defp currency_fraction_digits(currency, currency_digits) do
    case Localize.Currency.rounding_terms(currency, currency_digits: currency_digits) do
      {:ok, {digits, _increment}} -> digits
      {:error, _exception} -> nil
    end
  end

  # A pattern with a currency sign and no significant digits. An invalid
  # pattern is reported when the number is formatted.
  defp currency_pattern?(format) do
    case Localize.Number.Formatter.Decimal.metadata(format) do
      {:ok, %{currency: %{}, significant_digits: %{max: 0}}} -> true
      _other -> false
    end
  end

  # ── Currency symbol resolution ──────────────────────────────

  # Per TR35: if no symbol data is available for a currency in a locale,
  # fall back to the ISO 4217 currency code (e.g., "CHF").
  # Delegates to `Localize.Currency.symbol/2` which is the public
  # entry point for symbol-kind resolution.
  defp resolve_currency_symbol(nil, _option) do
    ""
  end

  defp resolve_currency_symbol(%Localize.Currency{} = currency, option) do
    {:ok, symbol} = Localize.Currency.symbol(currency, option)
    symbol
  end

  # ── Currency spacing resolution ─────────────────────────────

  defp resolve_currency_spacing(nil, _formats) do
    nil
  end

  defp resolve_currency_spacing(%Localize.Currency{}, %{currency_spacing: spacing}) do
    spacing
  end

  defp resolve_currency_spacing(%Localize.Currency{}, _formats) do
    nil
  end

  # ── Sign detection ──────────────────────────────────────────

  defp negative?(%Decimal{sign: sign}) when sign < 0 do
    true
  end

  # IEEE-754 negative zero compares equal to zero, so `< 0` misses it, but it
  # is negative and CLDR's decimal conformance data has it rendered with its
  # sign — `-0.0` is "-0", not "0". Read the sign bit rather
  # than the value; for every other float it agrees with `< 0`.
  defp negative?(number) when is_float(number) do
    match?(<<1::1, _::bitstring>>, <<number::float>>)
  end

  defp negative?(number) when is_number(number) and number < 0 do
    true
  end

  defp negative?(_) do
    false
  end
end
