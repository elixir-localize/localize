defmodule Localize.Number do
  @moduledoc """
  Functions for formatting numbers in a locale-aware manner.

  This module provides the primary public API for converting
  numbers to localized string representations, including
  standard decimal formatting, currency formatting, percentage
  formatting, and scientific notation.

  All formatting is driven by CLDR locale data accessed at
  runtime via the locale provider.

  """

  alias Localize.Number.Format
  alias Localize.Number.Format.Options
  alias Localize.Number.Formatter
  alias Localize.Number.Rbnf
  alias Localize.Number.System

  @doc """
  Formats a number as a localized string.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by `Localize.Number.Format.Options.validate_options/2`, which is used as it is, without validating it again.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  * `:number_system` is a number system name or type atom.
    The default is `:default`.

  * `:format` is a format style atom or a format pattern string.
    The default is `:standard`. Common styles include `:standard`,
    `:currency`, `:accounting`, `:percent`, `:permille`, `:scientific`,
    `:engineering`, `:decimal_short`, `:decimal_long`. The aliases
    `:short` and `:long` resolve to `:decimal_short` and
    `:decimal_long`, or to `:currency_short` and `:currency_long`
    when a `:currency` is specified. `:permille` multiplies by 1000
    and writes the locale's per mille sign where its percent pattern
    puts the percent sign; CLDR ships no per mille pattern. `:scientific`
    resolves to the locale's CLDR `scientificFormats/standard` pattern
    (e.g. `"#E0"`). `:engineering` resolves to `"##0.######E0"`,
    forcing the exponent to a multiple of 3 — CLDR ships no
    engineering pattern, so this is a Localize-supplied default;
    pass an explicit pattern string for a different mantissa
    precision. Any RBNF rule name atom supported by the locale is
    also accepted (e.g., `:spellout_cardinal`, `:spellout_ordinal`,
    `:digits_ordinal`, `:roman_upper`). The atoms `:spellout` and
    `:ordinal`, and a family's own name such as
    `:spellout_ordinal`, resolve to the rule set of the locale
    whose grammatical features agree with the grammatical options
    below; see `Localize.Number.Rbnf.to_string/3`. See
    `Localize.Number.Rbnf.rule_names_for_locale/1` to discover the
    rule names supported by a locale.

  * `:grammatical_gender`, `:grammatical_case`,
    `:grammatical_number` and `:grammatical_definiteness` choose
    the rule set of an RBNF family format, such as a Russian
    ordinal's gender and case; with any other format they are
    validated and have no effect. Each takes an atom or its name as
    a string. See `Localize.Number.Rbnf.to_string/3` for the values
    and defaults.

  * `:currency` is a currency code atom (e.g., `:USD`). When
    provided, currency formatting is applied.

  * `:currency_digits` chooses which of the currency's digit counts
    sets the fraction digits: `:accounting` (the default) uses CLDR's
    digits, `:cash` uses CLDR's cash digits and rounds to the cash
    increment (CHF 1.23 is "CHF 1.25"), and `:iso` uses the ISO 4217
    digits, or CLDR's digits for a currency ISO 4217 no longer lists.
    An integer from `0` to `6143` is that many digits, with no
    increment. These are the terms `Localize.Currency.round/3` rounds
    with. An explicit `:fractional_digits`, `:min_fractional_digits`
    or `:max_fractional_digits` still sets the number of digits shown.

  * `:rounding_mode` is one of `:down`, `:half_up`, `:half_even`,
    `:ceiling`, `:floor`, `:half_down`, `:up`. The default is
    `:half_even`.

  * `:fractional_digits` is an integer from `0` to `6176` that sets both the minimum
    and maximum fractional digits to the same value. Equivalent to
    setting `:min_fractional_digits` and `:max_fractional_digits`
    to the same integer. Overridden by either of those options when
    they are also provided.

  * `:min_fractional_digits` is an integer from `0` to `6176`, no more than
    the maximum when both are given, specifying the minimum
    number of fractional digits. Trailing zeros are added to reach
    this count. When not set, falls back to `:fractional_digits`
    or the format pattern default.

  * `:max_fractional_digits` is an integer from `0` to `6176` specifying the maximum
    number of fractional digits. Values are rounded to fit. When
    not set, falls back to `:fractional_digits` or the format
    pattern default.

  * `:round_nearest` is a positive number or `t:Decimal.t/0`, the
    increment to round to a multiple of: `1234` with
    `round_nearest: 25` renders "1,225", and `1.23` with
    `round_nearest: 0.05` renders "1.25". It replaces a currency's own
    increment, and `0` rounds to none. A compact format rounds the
    number to the increment before it is abbreviated, so `1234` with
    `round_nearest: 25` and `format: :short` renders "1.2K", and
    "1.225K" with `max_fractional_digits: 3`. The default is the
    currency's increment, or else the format pattern's, or none.

  * `:use_grouping` is `:auto` (the default), `:always`, `:min2` or `:never`,
    mirroring ECMA-402's `useGrouping`. `:auto` groups as the locale
    prefers, so 1234 is "1234" in Spanish, `:always` groups it as "1.234",
    `:min2` groups only where two digits precede the separator, and
    `:never` writes no grouping separators. A compact format takes `:min2`
    for `:auto`.

  * `:maximum_integer_digits` is a non-negative integer specifying the maximum
    number of integer digits to display, the leading ones being dropped:
    `12345` with `maximum_integer_digits: 3` renders "345", and `0` is no
    maximum. In scientific notation no digit is dropped. It is the most
    integer digits of the mantissa, and the exponent is a multiple of it when
    the pattern has fewer: `12345` with `format: "0.00E0"` and
    `maximum_integer_digits: 3` renders "12.30E3".

  * `:minimum_integer_digits` is an integer in `1..21` specifying the minimum number of integer digits to display, mirroring ECMA-402's `minimumIntegerDigits`. The integer part is zero-padded to the requested width and the padding digits group normally, so `123` with `minimum_integer_digits: 5` renders "00,123". In scientific notation the mantissa is padded: `12345` with `format: "0.00E0"` and `minimum_integer_digits: 3` renders "001.23E4". The default is the width implied by the format pattern's leading `0` placeholders.

  * `:trailing_zero_display` is `:auto` (the default) or `:strip_if_integer`, mirroring ECMA-402's `trailingZeroDisplay`. With `:strip_if_integer` the fraction is dropped entirely when the rounded value is an integer, even when a fraction minimum would otherwise pad it: `1000` with `fractional_digits: 2` renders "1,000" while `1000.5` renders "1,000.50".

  * `:rounding_priority` is `:auto` (the default), `:more_precision`, or `:less_precision`, mirroring ECMA-402's `roundingPriority`. Under `:auto` a significant-digit bound, when given, wins over any fraction-digit bound. Under `:more_precision` and `:less_precision` both bounds always take part, a bound not given taking its default (one to 21 significant digits, the format's own fraction digits), and whichever yields more or fewer digits for the value being formatted applies; on a tie `:more_precision` takes the significant digits and `:less_precision` the fraction digits.

  * `:min_significant_digits` is an integer in `1..21` specifying the minimum number of significant digits the formatted output should retain. When set, significant-digit precision overrides the format pattern's fractional-digit settings. Defaults to the value derived from the format pattern's `@@##` notation, or `nil` (no significant-digit constraint).

  * `:minimum_significant_digits` is the deprecated name of `:min_significant_digits`, accepted until Localize 2.0.

  * `:max_significant_digits` is an integer in `1..21` specifying the maximum number of significant digits to display. Values are rounded to fit using the configured `:rounding_mode`. Pairs with `:min_significant_digits`; when only one is set the other defaults to the corresponding ECMA-402 boundary (`1` for minimum, `21` for maximum).

  * `:maximum_significant_digits` is the deprecated name of `:max_significant_digits`, accepted until Localize 2.0.

  * `:sign_display` controls when the number's sign is shown,
    mirroring ECMA-402's `signDisplay` option. `:auto` (the
    default) shows the sign for negative numbers only, including
    one that rounds to zero ("-0", "-0.00"). `:always`
    shows a sign for every number, rendering the locale's plus
    sign for positive numbers and zero. `:except_zero` shows a
    sign for every number except those that round to zero.
    `:negative` is like `:auto` except that negative numbers
    rounding to zero display no sign. `:never` never shows a
    sign. Zero-ness is judged after rounding, so `-0.2` with
    `fractional_digits: 0` counts as zero. Sign placement follows
    the format's negative subpattern — `format: :accounting`
    keeps parentheses for negative numbers and prefixes the plus
    sign for positive ones. The option applies to decimal,
    currency, percent, scientific and compact formats; it is
    ignored by RBNF formats such as `:spellout`.

  * `:exponent_style` controls how scientific patterns render the
    exponent. `:e` (the default) emits the standard `1.234E3` form
    using the locale's `exponential` symbol and minus/plus signs.
    `:superscript` emits the `1.234 × 10³` form using CLDR's
    `superscriptingExponent` symbol (universally `×`, U+00D7) and
    Unicode superscript digits (`⁰¹²³⁴⁵⁶⁷⁸⁹`, with `⁻` and `⁺`
    for signs). The option is ignored for non-scientific patterns.

  * `:wrapper` is a function of arity 2 that wraps formatted
    components. Useful for adding HTML markup.

  * `:backend` is `:nif` or `:elixir`. The default is `:elixir`. With
    `:nif`, ICU4C formats the number where the NIF is available and the
    only other options are `:locale` and `:currency`. A call with any
    other option, or in a locale whose number system has rules, such as
    `zh-u-nu-hans`, is formatted in Elixir.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if options are invalid or formatting fails,
    or if a `Decimal` is so small that its significant digits, when
    they are what is asked for, need more than 6,176 fraction digits.

  ### Examples

      iex> Localize.Number.to_string(1234)
      {:ok, "1,234"}

      iex> Localize.Number.to_string(1234.5, locale: :en)
      {:ok, "1,234.5"}

      iex> Localize.Number.to_string(0.56, format: :percent, locale: :en)
      {:ok, "56%"}

      iex> Localize.Number.to_string(0.045, format: :permille, locale: :tr)
      {:ok, "\u203045"}

      iex> Localize.Number.to_string(3, format: :ordinal, locale: :ru, grammatical_gender: :masculine)
      {:ok, "3-й"}

  """
  @spec to_string(number() | Decimal.t(), Keyword.t() | Options.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(number, options \\ [])

  def to_string(number, %Options{} = validated_options) do
    with :ok <- validate_numbers([number]) do
      dispatch_format(number, validated_options)
    end
  end

  def to_string(number, options) do
    with :ok <- validate_arguments([number], options) do
      format_number(number, options, Localize.Backend.resolve(options, &given_to_icu?/1))
    end
  end

  # Of the number options, ICU is given a currency it knows.
  defp given_to_icu?({:currency, currency}) do
    Localize.Currency.known_currency_code?(currency)
  end

  defp given_to_icu?(_option) do
    false
  end

  # ICU is given the canonical BCP 47 string of the validated locale, so
  # both backends resolve aliases, likely subtags and `-u-` extensions
  # identically.
  defp format_number(number, options, :nif) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, digits} <- Localize.Backend.max_fraction_digits(language_tag) do
      if is_nil(digits) do
        format_number(number, Keyword.put(options, :locale, language_tag), :elixir)
      else
        locale_string = Localize.LanguageTag.to_string(language_tag)
        Localize.Nif.number_format(number, locale_string, icu_options(options[:currency], digits))
      end
    end
  end

  defp format_number(number, options, :elixir) do
    with {:ok, validated_options} <- Options.validate_options(number, options) do
      dispatch_format(number, validated_options)
    end
  end

  # A currency has fraction digits of its own.
  defp icu_options(nil, digits) do
    [max_fraction_digits: digits]
  end

  defp icu_options(currency, _digits) do
    [currency: currency]
  end

  # Arguments of the wrong type are answered with an error rather than
  # raised on: options that are not a keyword list, or a value that is not a
  # number.
  defp validate_arguments(numbers, options) do
    if Keyword.keyword?(options) do
      validate_numbers(numbers)
    else
      {:error, invalid_options(options)}
    end
  end

  defp validate_numbers(numbers) do
    case Enum.reject(numbers, &number?/1) do
      [invalid | _rest] -> {:error, invalid_number(invalid)}
      [] -> :ok
    end
  end

  # A `Decimal` built by hand with a negative or non-integer coefficient, a
  # sign other than 1 or -1, or a non-integer exponent is not a number.
  defp number?(%Decimal{sign: sign, coef: coef, exp: exp}) do
    sign in [1, -1] and is_integer(exp) and
      ((is_integer(coef) and coef >= 0) or coef in [:NaN, :inf])
  end

  defp number?(value) do
    is_number(value)
  end

  defp invalid_options(options) do
    Localize.InvalidValueError.exception(value: options, expected: "a keyword list of options")
  end

  defp invalid_number(value) do
    Localize.InvalidValueError.exception(
      value: value,
      expected: "a number (integer, float, or Decimal)"
    )
  end

  defp dispatch_format(number, validated_options) do
    format = validated_options.format

    if is_binary(format) do
      Formatter.Decimal.to_string(number, format, validated_options)
    else
      dispatch_format_style(number, format, validated_options)
    end
  end

  # The grammatical options, which choose the rule set when the format is an
  # RBNF family such as `:ordinal`. They were validated with the others.
  defp grammar(validated_options) do
    for feature <- Localize.GrammaticalFeature.features(),
        value = Map.get(validated_options, feature),
        not is_nil(value),
        into: %{},
        do: {feature, value}
  end

  defp dispatch_format_style(number, format, validated_options) do
    cond do
      format in [:decimal_short, :decimal_long, :currency_short] ->
        Formatter.Short.to_string(number, format, validated_options)

      format in [:currency_long, :currency_long_with_symbol] ->
        Formatter.Currency.to_string(number, format, validated_options)

      # `:standard` survives options resolution as an atom only when
      # the number system is algorithmic (`:hans`, `:roman`, …) —
      # numeric systems always resolve it to a pattern string. TR35:
      # "the rules for presentation of numbers in an algorithmic
      # system are defined using the RBNF syntax", the system's `rules`.
      format == :standard and algorithmic_system?(validated_options.number_system) ->
        System.to_system(number, validated_options.number_system)

      is_atom(format) ->
        Rbnf.format(number, format, grammar(validated_options), validated_options.locale)

      true ->
        {:error,
         Localize.InvalidValueError.exception(
           value: format,
           expected: "a format string or known format style",
           context: "Localize.Number.to_string/2"
         )}
    end
  end

  defp algorithmic_system?(system_name) do
    Map.has_key?(System.algorithmic_systems(), system_name)
  end

  @doc """
  Same as `to_string/2` but raises on error.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  ### Raises

  * Raises an exception if formatting fails.

  ### Example

      iex> Localize.Number.to_string!(1234)
      "1,234"

  """
  @spec to_string!(number() | Decimal.t(), Keyword.t() | Options.t()) :: String.t()
  def to_string!(number, options \\ []) do
    case to_string(number, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a number into a list of typed parts, mirroring ECMA-402's `formatToParts`.

  The parts concatenate to exactly the string `to_string/2` produces with the same options, but each segment is tagged with its role so callers can style, wrap, or reorder individual pieces. Part types follow ECMA-402 in snake_case: `:integer`, `:group`, `:decimal`, `:fraction`, `:currency`, `:percent_sign`, `:per_mille`, `:minus_sign`, `:plus_sign`, `:exponent_separator`, `:exponent_minus_sign`, `:exponent_plus_sign`, `:exponent_integer`, `:compact`, `:literal`, `:nan`, and `:infinity`.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by `Localize.Number.Format.Options.validate_options/2`, which is used as it is, without validating it again. All `to_string/2` options are supported except `:wrapper` and `backend: :nif` (parts are produced by the Elixir formatting pipeline).

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t()}` maps.

  * `{:error, exception}` for invalid options, or for formats that do not decompose into parts (the RBNF rule-name formats such as `:spellout`).

  ### Examples

      iex> Localize.Number.to_parts(-1234.5)
      {:ok,
       [
         %{type: :minus_sign, value: "-"},
         %{type: :integer, value: "1"},
         %{type: :group, value: ","},
         %{type: :integer, value: "234"},
         %{type: :decimal, value: "."},
         %{type: :fraction, value: "5"}
       ]}

      iex> Localize.Number.to_parts(1234.5, currency: :USD)
      {:ok,
       [
         %{type: :currency, value: "$"},
         %{type: :integer, value: "1"},
         %{type: :group, value: ","},
         %{type: :integer, value: "234"},
         %{type: :decimal, value: "."},
         %{type: :fraction, value: "50"}
       ]}

  """
  @spec to_parts(number() | Decimal.t(), Keyword.t() | Options.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(number, options \\ [])

  def to_parts(number, %Options{} = validated_options) do
    with :ok <- validate_numbers([number]) do
      dispatch_parts(number, validated_options)
    end
  end

  def to_parts(number, options) do
    with :ok <- validate_arguments([number], options),
         {:ok, validated_options} <- Options.validate_options(number, options) do
      dispatch_parts(number, validated_options)
    end
  end

  @doc """
  Same as `to_parts/2` but raises on error.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`.

  ### Options

  See `to_parts/2` for the supported options.

  ### Returns

  * A list of `%{type: atom(), value: String.t()}` maps.

  ### Raises

  * Raises an exception if formatting fails.

  ### Example

      iex> Localize.Number.to_parts!(42, minimum_integer_digits: 3)
      [%{type: :integer, value: "042"}]

  """
  @spec to_parts!(number() | Decimal.t(), Keyword.t() | Options.t()) ::
          [%{type: atom(), value: String.t()}]
  def to_parts!(number, options \\ []) do
    case to_parts(number, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  # TR35 takes the plural operands from the source number, "the visual
  # appearance of the digits of the result", so a plural category follows
  # the number as `to_string/2` displays it with the same options: the float
  # 1.0 displays as "1" (`:one` in English) and the integer 1 with
  # `fractional_digits: 2` as "1.00" (`:other`). The digits are read back
  # from latn parts, so the value carries whatever rounding, significant
  # digits or increment the formatter applied. It covers decimal patterns;
  # a compact or scientific exponent is not read. A number that displays
  # without digits (NaN, infinity) is returned unchanged.
  @doc false
  @spec source_number(number() | Decimal.t(), Keyword.t() | struct()) :: number() | Decimal.t()
  def source_number(number, options \\ [])

  def source_number(number, %Options{} = validated_options) do
    number
    |> to_parts(%{validated_options | number_system: :latn})
    |> number_from_parts(number)
  end

  def source_number(number, options) when is_list(options) do
    number
    |> to_parts(Keyword.put(options, :number_system, :latn))
    |> number_from_parts(number)
  end

  # `to_string/2` and `source_number/2` from one rounding of the number,
  # for a caller that writes a number and chooses a plural form by its
  # digits: `{:ok, string, source_number}`. A decimal pattern takes both
  # from the digits it writes; any other format writes the number and then
  # reads its digits back, as `source_number/2` does.
  @doc false
  @spec to_string_with_source(number() | Decimal.t(), Options.t()) ::
          {:ok, String.t(), number() | Decimal.t()} | {:error, Exception.t()}
  def to_string_with_source(number, %Options{} = validated_options) do
    with :ok <- validate_numbers([number]) do
      written_with_source(number, validated_options)
    end
  end

  # `to_parts/2` and `source_number/2` from one rounding of the number.
  @doc false
  @spec to_parts_with_source(number() | Decimal.t(), Options.t()) ::
          {:ok, [%{type: atom(), value: String.t()}], number() | Decimal.t()}
          | {:error, Exception.t()}
  def to_parts_with_source(number, %Options{} = validated_options) do
    with :ok <- validate_numbers([number]) do
      parts_with_source(number, validated_options)
    end
  end

  defp written_with_source(number, %Options{format: format} = validated_options)
       when is_binary(format) do
    with {:ok, string, displayed} <-
           Formatter.Decimal.to_string_displayed(number, format, validated_options) do
      {:ok, string, displayed || number}
    end
  end

  defp written_with_source(number, validated_options) do
    with {:ok, string} <- dispatch_format(number, validated_options) do
      {:ok, string, source_number(number, validated_options)}
    end
  end

  defp parts_with_source(number, %Options{format: format} = validated_options)
       when is_binary(format) do
    with {:ok, parts, displayed} <-
           Formatter.Decimal.to_parts_displayed(number, format, validated_options) do
      {:ok, parts, displayed || number}
    end
  end

  defp parts_with_source(number, validated_options) do
    with {:ok, parts} <- dispatch_parts(number, validated_options) do
      {:ok, parts, source_number(number, validated_options)}
    end
  end

  defp number_from_parts({:ok, parts}, number) do
    case Decimal.parse(displayed_digits(parts)) do
      {%Decimal{} = decimal, ""} -> decimal
      _other -> number
    end
  end

  defp number_from_parts(_error, number) do
    number
  end

  defp displayed_digits(parts) do
    integer = for %{type: :integer, value: digits} <- parts, into: "", do: digits

    case for(%{type: :fraction, value: digits} <- parts, into: "", do: digits) do
      "" -> integer
      fraction -> integer <> "." <> fraction
    end
  end

  defp dispatch_parts(number, validated_options) do
    format = validated_options.format

    cond do
      is_binary(format) ->
        Formatter.Decimal.to_parts(number, format, validated_options)

      format in [:decimal_short, :decimal_long, :currency_short] ->
        Formatter.Short.to_parts(number, format, validated_options)

      format in [:currency_long, :currency_long_with_symbol] ->
        Formatter.Currency.to_parts(number, format, validated_options)

      # Algorithmic numbering systems format via RBNF; the rendered
      # numeral is a single opaque token, so it is one integer part.
      format == :standard and algorithmic_system?(validated_options.number_system) ->
        with {:ok, formatted} <- System.to_system(number, validated_options.number_system) do
          {:ok, [%{type: :integer, value: formatted}]}
        end

      true ->
        {:error,
         Localize.InvalidValueError.exception(
           value: format,
           expected: "a format that decomposes into parts",
           context: "Localize.Number.to_parts/2"
         )}
    end
  end

  @doc """
  Formats an Elixir `t:Range.t/0` as a localized string.

  Equivalent to `to_range_string(range.first, range.last, options)`.
  See `to_range_string/3` for the full description and options.

  ### Arguments

  * `range` is an Elixir `t:Range.t/0` (e.g., `3..5`).

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`. See `to_range_string/3`.

  ### Returns

  * `{:ok, formatted_range}` on success.

  * `{:error, exception}` if formatting fails.

  ### Example

      iex> Localize.Number.to_range_string(3..5, locale: :en)
      {:ok, "3–5"}

  """
  @spec to_range_string(Range.t(), Keyword.t() | Options.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_range_string(%Range{first: first, last: last}, options) do
    to_range_string(first, last, options)
  end

  @doc """
  Formats a numeric range as a localized string.

  Uses the locale's range pattern (e.g., `"3–5"` in English,
  `"3～5"` in Japanese) to combine two formatted numbers. When the
  start and end are written the same, the locale's approximately
  pattern is used instead (e.g., `"~5"`): 2.9999 to 3.0001 is
  `"~3"`, as both ends round to `"3"`.

  ### Arguments

  * `number_start` is the start of the range (integer, float,
    or Decimal).

  * `number_end` is the end of the range (integer, float, or
    Decimal).

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`, used for both numbers as it is. The
    struct carries no `:approximate`, so a range formatted with one is not made approximate.

  ### Options

  All options accepted by `to_string/2` are supported and applied
  to both numbers. Additional options:

  * `:approximate` is a boolean. When `true` and the start and end
    are written differently, the formatted range is wrapped in the
    locale's approximately pattern (e.g. `"~3–5"`). When they are
    written the same, the approximately pattern is applied to the
    single number (which also happens by default). The default is
    `false`.

  ### Returns

  * `{:ok, formatted_range}` on success.

  * `{:error, exception}` if formatting fails.

  ### Examples

      iex> Localize.Number.to_range_string(3, 5, locale: :en)
      {:ok, "3–5"}

      iex> Localize.Number.to_range_string(5, 5, locale: :en)
      {:ok, "~5"}

      iex> Localize.Number.to_range_string(2.999, 3.001, locale: :en, currency: :USD)
      {:ok, "~$3.00"}

      iex> Localize.Number.to_range_string(3, 5, locale: :en, approximate: true)
      {:ok, "~3–5"}

  """
  @spec to_range_string(number() | Decimal.t(), number() | Decimal.t(), Keyword.t() | Options.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_range_string(number_start, number_end, options \\ [])

  def to_range_string(number_start, number_end, %Options{} = validated_options) do
    with :ok <- validate_numbers([number_start, number_end]) do
      validated_range_string(number_start, number_end, false, validated_options)
    end
  end

  def to_range_string(number_start, number_end, options) do
    with :ok <- validate_arguments([number_start, number_end], options),
         {approximate, format_options} = Keyword.pop(options, :approximate, false),
         {:ok, validated_options} <- Options.validate_options(number_start, format_options) do
      validated_range_string(number_start, number_end, approximate, validated_options)
    end
  end

  # Both ends are written with the one validated struct: validation does
  # not depend on the number, since each format chooses its sign pattern
  # from the number it writes.
  defp validated_range_string(number_start, number_end, approximate, validated_options) do
    with {:ok, patterns} <- range_patterns(validated_options),
         {:ok, formatted_start} <- to_string(number_start, validated_options),
         {:ok, formatted_end} <-
           format_range_end(number_start, number_end, formatted_start, validated_options) do
      {:ok, range_string(formatted_start, formatted_end, approximate, patterns)}
    end
  end

  # The range and approximately patterns of the locale's own number system,
  # whatever system the numbers are written in.
  defp range_patterns(%Options{locale: language_tag}) do
    with {:ok, number_system} <- System.number_system_from_locale(language_tag) do
      Format.misc_patterns_for(language_tag, number_system)
    end
  end

  # The same number is written the same, so it is formatted once. Not so a
  # float: before OTP 27, 0.0 matches -0.0, which is written "-0".
  defp format_range_end(number, number, formatted, _validated_options)
       when not is_float(number) do
    {:ok, formatted}
  end

  defp format_range_end(_number_start, number_end, _formatted_start, validated_options) do
    to_string(number_end, validated_options)
  end

  # TR35 formats both ends before it compares them, so whether a range is
  # one approximate number depends on how its ends are written, never on
  # their values: 2.9999 and 3.0001 are both "3". `:approximate` puts the
  # whole range in the approximately pattern ("~3–5").
  defp range_string(formatted, formatted, _approximate, patterns) do
    substitute_pattern([formatted], patterns.approximately)
  end

  defp range_string(formatted_start, formatted_end, approximate, patterns) do
    range = substitute_pattern([formatted_start, formatted_end], patterns.range)

    if approximate do
      substitute_pattern([range], patterns.approximately)
    else
      range
    end
  end

  defp substitute_pattern(values, pattern) do
    values
    |> Localize.Substitution.substitute(pattern)
    |> IO.iodata_to_binary()
  end

  @doc """
  Same as `to_range_string/2` but raises on error.

  ### Arguments

  * `range` is an Elixir `t:Range.t/0` (e.g., `3..5`).

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`. See `to_range_string/3`.

  ### Returns

  * A formatted string.

  * Raises an exception if formatting fails.

  ### Example

      iex> Localize.Number.to_range_string!(3..5, locale: :en)
      "3–5"

  """
  @spec to_range_string!(Range.t(), Keyword.t() | Options.t()) :: String.t()
  def to_range_string!(%Range{} = range, options) do
    case to_range_string(range, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Same as `to_range_string/3` but raises on error.

  ### Arguments

  * `number_start` is the start of the range (integer, float,
    or Decimal).

  * `number_end` is the end of the range (integer, float, or
    Decimal).

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`.

  ### Options

  See `to_range_string/3` for the supported options.

  ### Returns

  * A formatted string.

  ### Example

      iex> Localize.Number.to_range_string!(3, 5, locale: :en)
      "3–5"

  """
  @spec to_range_string!(
          number() | Decimal.t(),
          number() | Decimal.t(),
          Keyword.t() | Options.t()
        ) ::
          String.t()
  def to_range_string!(number_start, number_end, options \\ []) do
    case to_range_string(number_start, number_end, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a numeric range into a list of typed parts, mirroring ECMA-402's `formatRangeToParts`.

  The parts concatenate to exactly the string `to_range_string/3` produces with the same options. In addition to the `:type` and `:value` keys of `to_parts/2`, every part carries a `:source` key: `:start_range` for parts of the range start, `:end_range` for parts of the range end, and `:shared` for separators and signs belonging to neither.

  ### Arguments

  * `number_start` is the start of the range (integer, float, or Decimal).

  * `number_end` is the end of the range (integer, float, or Decimal).

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by `Localize.Number.Format.Options.validate_options/2`, used for both numbers as it is. The struct carries no `:approximate`, so a range formatted with one is not made approximate.

  ### Options

  All options accepted by `to_parts/2` are supported and applied to both numbers, plus the `:approximate` option of `to_range_string/3`. When the start and end are written the same the locale's approximately pattern applies and the approximately sign is tagged `:approximately_sign`, matching ECMA-402.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t(), source: atom()}` maps.

  * `{:error, exception}` if the options are invalid or the format does not decompose into parts.

  ### Examples

      iex> Localize.Number.to_range_parts(3, 5, locale: :en)
      {:ok,
       [
         %{type: :integer, value: "3", source: :start_range},
         %{type: :literal, value: "–", source: :shared},
         %{type: :integer, value: "5", source: :end_range}
       ]}

      iex> Localize.Number.to_range_parts(5, 5, locale: :en)
      {:ok,
       [
         %{type: :approximately_sign, value: "~", source: :shared},
         %{type: :integer, value: "5", source: :shared}
       ]}

  """
  @spec to_range_parts(number() | Decimal.t(), number() | Decimal.t(), Keyword.t() | Options.t()) ::
          {:ok, [%{type: atom(), value: String.t(), source: atom()}]} | {:error, Exception.t()}
  def to_range_parts(number_start, number_end, options \\ [])

  def to_range_parts(number_start, number_end, %Options{} = validated_options) do
    with :ok <- validate_numbers([number_start, number_end]) do
      validated_range_parts(number_start, number_end, false, validated_options)
    end
  end

  def to_range_parts(number_start, number_end, options) do
    with :ok <- validate_arguments([number_start, number_end], options),
         {approximate, format_options} = Keyword.pop(options, :approximate, false),
         {:ok, validated_options} <- Options.validate_options(number_start, format_options) do
      validated_range_parts(number_start, number_end, approximate, validated_options)
    end
  end

  defp validated_range_parts(number_start, number_end, approximate, validated_options) do
    with {:ok, patterns} <- range_patterns(validated_options),
         {:ok, start_parts} <- to_parts(number_start, validated_options),
         {:ok, end_parts} <-
           range_end_parts(number_start, number_end, start_parts, validated_options) do
      {:ok, range_parts(start_parts, end_parts, approximate, patterns)}
    end
  end

  @doc """
  Same as `to_range_parts/3` but raises on error.

  ### Arguments

  * `number_start` is the start of the range.

  * `number_end` is the end of the range.

  * `options` is a keyword list of options, or a `t:Localize.Number.Format.Options.t/0` returned by
    `Localize.Number.Format.Options.validate_options/2`. See `to_range_parts/3`.

  ### Returns

  * A list of `%{type: atom(), value: String.t(), source: atom()}` maps.

  ### Raises

  * Raises an exception if formatting fails.

  ### Example

      iex> Localize.Number.to_range_parts!(3, 5, locale: :en) |> length()
      3

  """
  @spec to_range_parts!(
          number() | Decimal.t(),
          number() | Decimal.t(),
          Keyword.t() | Options.t()
        ) ::
          [%{type: atom(), value: String.t(), source: atom()}]
  def to_range_parts!(number_start, number_end, options \\ []) do
    case to_range_parts(number_start, number_end, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  defp range_end_parts(number, number, parts, _validated_options) when not is_float(number) do
    {:ok, parts}
  end

  defp range_end_parts(_number_start, number_end, _start_parts, validated_options) do
    to_parts(number_end, validated_options)
  end

  # The parts of `range_string/4`: the two ends are the same number when
  # their parts are the same, as those concatenate to the formatted number.
  defp range_parts(parts, parts, _approximate, patterns) do
    [parts]
    |> Localize.Substitution.substitute_parts(patterns.approximately, :approximately_sign)
    |> put_source(:shared)
  end

  defp range_parts(start_parts, end_parts, approximate, patterns) do
    parts =
      Localize.Substitution.substitute_parts(
        [put_source(start_parts, :start_range), put_source(end_parts, :end_range)],
        patterns.range
      )

    if approximate do
      [parts]
      |> Localize.Substitution.substitute_parts(patterns.approximately, :approximately_sign)
      |> put_default_source(:shared)
    else
      put_default_source(parts, :shared)
    end
  end

  defp put_source(parts, source) do
    Enum.map(parts, &Map.put(&1, :source, source))
  end

  defp put_default_source(parts, source) do
    Enum.map(parts, &Map.put_new(&1, :source, source))
  end

  @doc """
  Formats a number with the locale's "at least" pattern.

  Produces strings like `"5+"` (English) or `"5以上"` (Japanese).

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, formatted}` on success.

  * `{:error, exception}` if formatting fails.

  ### Example

      iex> Localize.Number.to_at_least_string(5, locale: :en)
      {:ok, "5+"}

  """
  @spec to_at_least_string(number() | Decimal.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_at_least_string(number, options \\ []) do
    format_misc_pattern(number, :at_least, options)
  end

  @doc """
  Same as `to_at_least_string/2` but raises on error.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  ### Example

      iex> Localize.Number.to_at_least_string!(5, locale: :en)
      "5+"

  """
  @spec to_at_least_string!(number() | Decimal.t(), Keyword.t()) :: String.t()
  def to_at_least_string!(number, options \\ []) do
    case to_at_least_string(number, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a number with the locale's "at most" pattern.

  Produces strings like `"≤5"` (English) or `"5以下"` (Japanese).

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, formatted}` on success.

  * `{:error, exception}` if formatting fails.

  ### Example

      iex> Localize.Number.to_at_most_string(5, locale: :en)
      {:ok, "≤5"}

  """
  @spec to_at_most_string(number() | Decimal.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_at_most_string(number, options \\ []) do
    format_misc_pattern(number, :at_most, options)
  end

  @doc """
  Same as `to_at_most_string/2` but raises on error.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  ### Example

      iex> Localize.Number.to_at_most_string!(5, locale: :en)
      "≤5"

  """
  @spec to_at_most_string!(number() | Decimal.t(), Keyword.t()) :: String.t()
  def to_at_most_string!(number, options \\ []) do
    case to_at_most_string(number, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a number with the locale's approximately pattern.

  Produces strings like `"~5"` (English) or `"約 5"` (Japanese).

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, formatted}` on success.

  * `{:error, exception}` if formatting fails.

  ### Example

      iex> Localize.Number.to_approximately_string(5, locale: :en)
      {:ok, "~5"}

  """
  @spec to_approximately_string(number() | Decimal.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_approximately_string(number, options \\ []) do
    format_misc_pattern(number, :approximately, options)
  end

  @doc """
  Same as `to_approximately_string/2` but raises on error.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  ### Example

      iex> Localize.Number.to_approximately_string!(5, locale: :en)
      "~5"

  """
  @spec to_approximately_string!(number() | Decimal.t(), Keyword.t()) :: String.t()
  def to_approximately_string!(number, options \\ []) do
    case to_approximately_string(number, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  defp format_misc_pattern(number, pattern_key, options) do
    with :ok <- validate_arguments([number], options),
         locale = Keyword.get(options, :locale, Localize.get_locale()),
         options = Keyword.put_new(options, :locale, locale),
         {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, number_system} <- System.number_system_from_locale(language_tag),
         {:ok, patterns} <- Format.misc_patterns_for(language_tag, number_system),
         {:ok, formatted} <- to_string(number, options) do
      pattern = Map.fetch!(patterns, pattern_key)
      result = Localize.Substitution.substitute([formatted], pattern)
      {:ok, IO.iodata_to_binary(result)}
    end
  end

  # ── Ratio formatting ────────────────────────────────────────

  @doc """
  Formats a number as a rational fraction string.

  Converts a decimal number to its rational fraction representation
  using the continued fraction algorithm, then formats it with CLDR
  rational format patterns.

  > #### Rational formats are a technical preview {: .warning}
  >
  > TR35 designates rational number formatting a technical preview, so
  > the patterns and the output may change with a later CLDR release.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is `Localize.get_locale()`.

  * `:prefer` is a list of rendering preferences. Valid values are `:default`, `:super_sub`, and `:precomposed`. The default is `[:default]`.

  * `:max_denominator` is the largest permitted denominator. The default is `10`.

  * `:max_iterations` is the maximum continued fraction iterations. The default is `20`.

  * `:epsilon` is the tolerance for float comparisons. The default is `1.0e-10`.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the number cannot be converted to a ratio or locale data is unavailable.

  ### Examples

      iex> Localize.Number.to_ratio_string(0.5)
      {:ok, "1⁄2"}

      iex> Localize.Number.to_ratio_string(0.5, prefer: [:precomposed])
      {:ok, "½"}

      iex> Localize.Number.to_ratio_string(0.5, prefer: [:super_sub])
      {:ok, "¹⁄₂"}

      iex> Localize.Number.to_ratio_string(1.5)
      {:ok, "1\u202F1⁄2"}

      iex> Localize.Number.to_ratio_string(1.5, prefer: [:super_sub, :precomposed])
      {:ok, "1\u2060½"}

  """
  @spec to_ratio_string(number() | Decimal.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_ratio_string(number, options \\ []) do
    with :ok <- validate_arguments([number], options),
         :ok <- Localize.Utils.Helpers.validate_prefer(Keyword.get(options, :prefer, [])) do
      Localize.Number.Formatter.Ratio.to_ratio_string(number, options)
    end
  end

  @doc """
  Same as `to_ratio_string/2` but raises on error.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  See `to_ratio_string/2` for the supported options.

  ### Returns

  * The formatted ratio string.

  ### Raises

  * Raises an exception if the number cannot be converted.

  ### Example

      iex> Localize.Number.to_ratio_string!(0.5)
      "1⁄2"

  """
  @spec to_ratio_string!(number() | Decimal.t(), Keyword.t()) :: String.t()
  def to_ratio_string!(number, options \\ []) do
    case to_ratio_string(number, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Scans a string and returns a list of strings and numbers.

  Delegates to `Localize.Number.Parser.scan/2`.

  ### Arguments

  * `string` is any string.

  * `options` is a keyword list of options.

  ### Options

  * `:number` is one of `:integer`, `:float`, `:decimal`, or
    `nil`. The default is `nil` (auto-detect).

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:number_system` is a number system name or type.

  ### Returns

  * A list of strings and numbers.

  * `{:error, exception}` if the locale or number system is invalid.

  ### Examples

      iex> Localize.Number.scan("The prize is 23")
      ["The prize is ", 23]

      iex> Localize.Number.scan("1kg")
      [1, "kg"]

  """
  @spec scan(String.t(), Keyword.t()) ::
          list(String.t() | integer() | float() | Decimal.t())
          | {:error, Exception.t()}
  defdelegate scan(string, options \\ []), to: Localize.Number.Parser

  @doc """
  Parses a string to a number in a locale-aware manner.

  Delegates to `Localize.Number.Parser.parse/2`.

  ### Arguments

  * `string` is any string.

  * `options` is a keyword list of options.

  ### Options

  * `:number` is one of `:integer`, `:float`, `:decimal`, or
    `nil`. The default is `nil` (auto-detect).

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:number_system` is a number system name or type.

  * `:format` set to `:percent` or `:permille` reads a percent or a
    per mille and returns its value, so `"45%"` is 0.45. See
    `Localize.Number.Parser.parse/2`.

  The other options of `Localize.Number.Parser.parse/2` apply too.

  ### Returns

  * `{:ok, number}` on success.

  * `{:error, exception}` if parsing fails.

  ### Examples

      iex> Localize.Number.parse("+1.000,34", locale: :de)
      {:ok, 1000.34}

      iex> Localize.Number.parse("45 %", locale: :fr, format: :percent, number: :decimal)
      {:ok, Decimal.new("0.45")}

      iex> Localize.Number.parse("-1_000_000.34")
      {:ok, -1000000.34}

  """
  @spec parse(String.t(), Keyword.t()) ::
          {:ok, integer() | float() | Decimal.t()}
          | {:error, Exception.t()}
  defdelegate parse(string, options \\ []), to: Localize.Number.Parser

  @doc """
  Resolves currencies from strings within a list.

  Delegates to `Localize.Number.Parser.resolve_currencies/2`.

  ### Arguments

  * `list` is a list of strings and numbers, typically the output
    of `scan/2`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:only` is a filter for currencies to include.

  * `:except` is a filter for currencies to exclude.

  * `:fuzzy` is a float between `0.0` and `1.0` for fuzzy matching
    via `String.jaro_distance/2`.

  ### Returns

  * A list with currency strings replaced by currency code atoms, or

  * `{:error, exception}` if `list` is not a list or `options` is not a
    keyword list.

  ### Example

      iex> Localize.Number.scan("100 US dollars") |> Localize.Number.resolve_currencies()
      [100, :USD]

  """
  @spec resolve_currencies([String.t() | number()], Keyword.t()) ::
          list(atom() | String.t() | number()) | {:error, Exception.t()}
  defdelegate resolve_currencies(list, options \\ []), to: Localize.Number.Parser

  @doc """
  Resolves a currency from a string.

  Delegates to `Localize.Number.Parser.resolve_currency/2`.

  ### Arguments

  * `string` is a string potentially containing a currency name
    or symbol.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:only` is a filter for currencies to include.

  * `:except` is a filter for currencies to exclude.

  * `:fuzzy` is a float between `0.0` and `1.0` for fuzzy matching
    via `String.jaro_distance/2`.

  ### Returns

  * A list with the currency code and any remaining string.

  * `{:error, exception}` if no currency can be resolved.

  ### Example

      iex> Localize.Number.resolve_currency("US dollars")
      [:USD]

  """
  @spec resolve_currency(String.t(), Keyword.t()) ::
          list(atom() | String.t()) | {:error, Exception.t()}
  defdelegate resolve_currency(string, options \\ []), to: Localize.Number.Parser

  @doc """
  Parses a string that holds one currency amount into its currency and
  its amount.

  Delegates to `Localize.Number.Parser.parse_currency_amount/2`, which
  describes the forms it reads.

  ### Arguments

  * `string` is the string to parse.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:number_system` and `:separators` are as for
    `Localize.Number.Parser.parse/2`.

  * `:only`, `:except` and `:fuzzy` are as for `resolve_currency/2`.

  * `:default_currency` is the currency of an amount that names none.

  * `:caller_currency` is a function naming currencies of the caller's
    own, such as digital tokens.

  ### Returns

  * `{:ok, {currency, amount}}` where `amount` is a `t:Decimal.t/0`, or

  * `{:error, exception}` if the string is not one currency amount.

  ### Example

      iex> Localize.Number.parse_currency_amount("1.234,56 €", locale: :de)
      {:ok, {:EUR, Decimal.new("1234.56")}}

  """
  @spec parse_currency_amount(String.t(), Keyword.t()) ::
          {:ok, {Localize.Currency.currency_code() | term(), Decimal.t()}}
          | {:error, Exception.t()}
  defdelegate parse_currency_amount(string, options \\ []), to: Localize.Number.Parser

  @doc """
  Resolves percent and permille symbols from strings within a list.

  Delegates to `Localize.Number.Parser.resolve_pers/2`.

  ### Arguments

  * `list` is a list of strings and numbers, typically the output
    of `scan/2`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:number_system` is a number system name or type.

  * `:lenient` governs how strictly grouping separators must be
    positioned. `true`, the default, requires each group to be at
    least two digits, which is what keeps `"3 4 5"` three numbers
    rather than one. `false` requires each
    group to be exactly the locale's grouping size, so `fr` takes
    `"1 234 567"` and refuses `"1 23"`.

  ### Returns

  * A list with percent/permille strings replaced by `:percent`
    or `:permille` atoms, or

  * `{:error, exception}` if `list` is not a list or `options` is not a
    keyword list.

  ### Example

      iex> Localize.Number.scan("11%") |> Localize.Number.resolve_pers()
      [11, :percent]

  """
  @spec resolve_pers([String.t() | number()], Keyword.t()) ::
          list(atom() | String.t() | number()) | {:error, Exception.t()}
  defdelegate resolve_pers(list, options \\ []), to: Localize.Number.Parser

  @doc """
  Resolves percent or permille from a string.

  Delegates to `Localize.Number.Parser.resolve_per/2`.

  ### Arguments

  * `string` is a string potentially containing percent or
    permille symbols.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale
    returned by `Localize.get_locale/0`.

  * `:number_system` is a number system name or type.

  * `:lenient` governs how strictly grouping separators must be
    positioned. `true`, the default, requires each group to be at
    least two digits, which is what keeps `"3 4 5"` three numbers
    rather than one. `false` requires each
    group to be exactly the locale's grouping size, so `fr` takes
    `"1 234 567"` and refuses `"1 23"`.

  ### Returns

  * A list with the symbol replaced by `:percent` or `:permille`.

  * `{:error, exception}` if no symbol is found.

  ### Example

      iex> Localize.Number.resolve_per("11%")
      ["11", :percent]

  """
  @spec resolve_per(String.t(), Keyword.t()) ::
          list(atom() | String.t()) | {:error, Exception.t()}
  defdelegate resolve_per(string, options \\ []), to: Localize.Number.Parser
end
