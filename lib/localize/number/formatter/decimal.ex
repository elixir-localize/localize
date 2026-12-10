defmodule Localize.Number.Formatter.Decimal do
  @moduledoc false

  # Formats a number according to a locale-specific format pattern.
  #
  # This is the core number formatting engine. It takes a number,
  # parses it according to the format metadata, applies grouping,
  # rounding, transliteration, and assembles the final string.

  alias Localize.Number.Format.Compiler
  alias Localize.Number.Format.Options
  alias Localize.Utils.{Digits, Math}

  @empty_string ""

  # Compile-time pattern placeholders and the zero-width currency
  # sentinel, defined ahead of every function per house style.
  @group_separator Compiler.placeholder(:group)
  @decimal_separator Compiler.placeholder(:decimal)
  @exponent_separator Compiler.placeholder(:exponent)

  # The largest adjusted exponent of Decimal's default decimal128 context.
  # Every Decimal operation overflows a larger value to ±Infinity.
  @decimal_emax 6_144

  # Below 2^53 a float divides and multiplies by a rounding increment
  # without overflow; above it the value is rounded as a Decimal.
  @max_exact_float 9_007_199_254_740_992
  @exponent_sign Compiler.placeholder(:exponent_sign)
  @minus_placeholder Compiler.placeholder(:minus)
  @nbsp "\u200b"

  @superscript_digits %{
    "0" => "⁰",
    "1" => "¹",
    "2" => "²",
    "3" => "³",
    "4" => "⁴",
    "5" => "⁵",
    "6" => "⁶",
    "7" => "⁷",
    "8" => "⁸",
    "9" => "⁹"
  }

  # # to_string/3
  # Formats a number using a format string and validated options.
  #
  # ### Arguments
  # * `number` is an integer, float, Decimal, or string.
  # * `format` is a format pattern string.
  # * `options` is a `Localize.Number.Format.Options.t()`.
  #
  # ### Returns
  # * `{:ok, formatted_string}` or `{:error, exception}`.
  @spec to_string(number() | Decimal.t() | String.t(), String.t(), Options.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(number, format, %Options{} = options) when is_binary(format) do
    case metadata(format) do
      {:ok, meta} ->
        number = within_decimal_range(number)
        meta = update_meta(meta, number, options)
        result = do_to_string(number, meta, options)
        {:ok, result}

      {:error, reason} ->
        {:error,
         Localize.InvalidValueError.exception(
           value: format,
           expected: "a valid number format",
           context: Exception.message(reason)
         )}
    end
  end

  # # to_parts/3
  # Formats a number into a list of typed parts per ECMA-402
  # `formatToParts`: `[%{type: atom(), value: String.t()}]`. The
  # pipeline mirrors `to_string/3` exactly — same metadata, same
  # rounding, same grouping — but the assembly stage emits tagged
  # segments instead of a concatenated binary.
  @spec to_parts(number() | Decimal.t(), String.t(), Options.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(number, format, %Options{} = options) when is_binary(format) do
    case metadata(format) do
      {:ok, meta} ->
        number = within_decimal_range(number)
        meta = update_meta(meta, number, options)
        {:ok, do_to_parts(number, meta, options)}

      {:error, reason} ->
        {:error,
         Localize.InvalidValueError.exception(
           value: format,
           expected: "a valid number format",
           context: Exception.message(reason)
         )}
    end
  end

  # # metadata/1
  # Returns the parsed metadata for a format string.
  @doc false
  def metadata(format) when is_binary(format) do
    key = {:localize, :number_format_meta, format}

    case Localize.FormatCache.lookup(key) do
      {:ok, meta} ->
        {:ok, meta}

      :miss ->
        case Compiler.format_to_metadata(format) do
          {:ok, meta} ->
            Localize.FormatCache.store(key, meta)
            {:ok, meta}

          error ->
            error
        end
    end
  end

  @doc false
  def metadata!(format) do
    case metadata(format) do
      {:ok, meta} -> meta
      {:error, reason} -> raise ArgumentError, Exception.message(reason)
    end
  end

  @doc false
  def update_meta(meta, number, options) do
    options = resolve_rounding_priority(options, scaled(number, meta), meta.fractional_digits)

    meta
    |> apply_significant_digit_options(options)
    |> adjust_fraction_for_currency(options.currency, options.currency_digits)
    |> adjust_fraction_for_significant_digits(number)
    |> adjust_for_fractional_digits(options)
    |> adjust_for_integer_digits(options.maximum_integer_digits)
    |> adjust_for_minimum_integer_digits(options.minimum_integer_digits)
    |> adjust_for_round_nearest(options.round_nearest)
    |> Map.put(:number, number)
  end

  # Caller-supplied `:min_significant_digits` /
  # `:max_significant_digits` override whatever the format
  # pattern's `@@##` metadata produced. Per TR35 / ECMA-402,
  # significant-digit settings take precedence over fractional-
  # digit settings — this is enforced naturally because the
  # formatter applies `round_to_significant_digits/2` before any
  # fractional-digit rounding, and `adjust_fraction_for_significant_digits/2`
  # widens the fractional-digit envelope to `%{max: 10, min: 1}`
  # whenever significant digits are active.
  #
  # When only one of the two options is set, the other defaults to
  # the same value (single-digit precision) for `:min_significant_digits`
  # and to `21` (the ECMA-402 upper bound) for unset
  # `:max_significant_digits`. When neither is set, the meta
  # struct is unchanged.
  defp apply_significant_digit_options(meta, options) do
    min = options.min_significant_digits
    max = options.max_significant_digits

    if is_nil(min) and is_nil(max) do
      meta
    else
      resolved_min = min || 1
      resolved_max = max || 21
      %{meta | significant_digits: %{min: resolved_min, max: resolved_max}}
    end
  end

  @doc false
  # The digit options that apply to `number` once the rounding priority has
  # chosen between significant and fraction digits, as `to_string/3` resolves
  # them. The compact formatter checks a rounding carry at this precision;
  # it supplies its own fraction bounds, so the defaults here are ECMA-402's
  # for a pattern with no fraction digits of its own.
  def resolve_digit_options(options, number) do
    resolve_rounding_priority(options, number, %{min: 0, max: 3})
  end

  # ECMA-402 `roundingPriority` (`SetNumberFormatDigitOptions` and
  # `FormatNumericToString`). Under `:more_precision` and `:less_precision`
  # both bounds always take part: a significant-digit bound the caller did
  # not give defaults to 1..21, and a fraction-digit bound to the format
  # pattern's own fraction digits (0..3 for "#,##0.###", 0..0 for a percent,
  # the currency's digits for a currency pattern), as ECMA-402's style
  # defaults are. Each bound's rounding magnitude is compared and the more
  # (or less) precise one applies, the other being discarded; on a tie
  # `morePrecision` takes the significant digits and `lessPrecision` the
  # fraction digits.
  defp resolve_rounding_priority(%{rounding_priority: priority} = options, number, defaults)
       when priority in [:more_precision, :less_precision] do
    min_sd = options.min_significant_digits || 1
    max_sd = options.max_significant_digits || 21
    # A minimum the caller gave raises the defaulted maximum to it, and a
    # maximum caps the defaulted minimum, as ECMA-402's defaults do.
    max_fd =
      options.max_fractional_digits || options.fractional_digits ||
        max(defaults.max, options.min_fractional_digits || 0)

    min_fd =
      options.min_fractional_digits || options.fractional_digits || min(defaults.min, max_fd)

    significant_magnitude = significant_rounding_magnitude(number, max_sd, options.rounding_mode)

    if significant_wins?(priority, significant_magnitude, -max_fd) do
      %{
        options
        | min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          fractional_digits: nil,
          min_fractional_digits: nil,
          max_fractional_digits: nil
      }
    else
      %{
        options
        | min_significant_digits: nil,
          max_significant_digits: nil,
          fractional_digits: nil,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd
      }
    end
  end

  # The default (`nil` / `:auto`): per ECMA-402
  # SetNumberFormatDigitOptions, a significant-digit bound causes
  # the fraction-digit bounds to be ignored entirely — significant
  # digits win outright, not merely round first.
  defp resolve_rounding_priority(options, _number, _defaults) do
    significant? =
      not is_nil(options.min_significant_digits) or
        not is_nil(options.max_significant_digits)

    if significant? do
      %{
        options
        | fractional_digits: nil,
          min_fractional_digits: nil,
          max_fractional_digits: nil
      }
    else
      options
    end
  end

  defp significant_wins?(:more_precision, significant_magnitude, fraction_magnitude) do
    significant_magnitude <= fraction_magnitude
  end

  defp significant_wins?(:less_precision, significant_magnitude, fraction_magnitude) do
    significant_magnitude > fraction_magnitude
  end

  # ECMA-402's `RoundingMagnitude` of `ToRawPrecision`: the place of the last
  # significant digit kept, taken from the value once rounded, so 999.5 at
  # three significant digits (1000) rounds at the tens.
  defp significant_rounding_magnitude(number, max_sd, rounding_mode) do
    rounded = Math.round_significant(number, max_sd, rounding_mode || :half_even)
    magnitude(rounded) - (max_sd - 1)
  end

  # The exponent of the most significant digit: floor(log10(|x|)),
  # with 0 for zero and non-finite values (rounding does not apply
  # to them).
  defp magnitude(%Decimal{coef: coef}) when coef in [:NaN, :inf] do
    0
  end

  defp magnitude(%Decimal{coef: 0}) do
    0
  end

  defp magnitude(%Decimal{coef: coef, exp: exp}) when is_integer(coef) do
    Localize.Utils.Digits.number_of_digits(coef) + exp - 1
  end

  defp magnitude(number) when is_number(number) do
    absolute = abs(number)

    cond do
      absolute == 0 -> 0
      absolute >= 1 -> Digits.number_of_integer_digits(absolute) - 1
      true -> floor(:math.log10(absolute))
    end
  end

  # ── Core formatting pipeline ──────────────────────────────

  # TR35, Special Values: NaN "is the only value for which the prefixes
  # and suffixes are not used", so no sign, currency symbol, percent sign
  # or padding is added to the locale's NaN symbol.
  # A Decimal whose adjusted exponent is beyond the default context's emax
  # overflows to ±Infinity in the first Decimal operation the pipeline
  # applies, so it is formatted as the infinity it becomes.
  defp within_decimal_range(%Decimal{sign: sign, coef: coef, exp: exp} = number)
       when is_integer(coef) and coef > 0 do
    if Localize.Utils.Digits.number_of_digits(coef) + exp - 1 > @decimal_emax do
      Decimal.new(sign, :inf, 0)
    else
      number
    end
  end

  defp within_decimal_range(number) do
    number
  end

  defp do_to_string(%Decimal{coef: :NaN}, _meta, options) do
    options.symbols.nan
  end

  defp do_to_string(%Decimal{coef: :inf} = number, meta, options) do
    options = resolve_sign_display(options, number, false)

    options.symbols.infinity
    |> assemble_format(meta, options)
  end

  defp do_to_string(string, meta, options) when is_binary(string) do
    assemble_format(string, meta, options)
  end

  defp do_to_string(number, %{integer_digits: _} = meta, options) do
    rounding_options = magnitude_rounding(options, number)

    digit_tuple =
      number
      |> absolute_value()
      |> multiply_by_factor(meta)
      |> round_to_significant_digits(meta, rounding_options)
      |> round_to_nearest(meta, rounding_options)
      |> set_exponent(meta, rounding_options)
      |> round_fractional_digits(meta, rounding_options)
      |> output_to_tuple()
      |> adjust_leading_zeros(meta)
      |> adjust_trailing_zeros(meta, rounding_options)
      |> set_max_integer_digits(meta)

    options = resolve_sign_display(options, number, rounds_to_zero?(digit_tuple))

    digit_tuple
    |> apply_grouping(meta, options)
    |> reassemble_number_string(meta, options)
    |> transliterate_string(options)
    |> assemble_format(meta, options, digit_tuple)
  end

  defp do_to_string(number, meta, options) do
    assemble_format(number, meta, options)
  end

  # ── Parts pipeline ─────────────────────────────────────────

  # Mirrors `do_to_string/3`: the digit pipeline is identical up to
  # `apply_grouping/3`; the number body is then split into typed
  # segments instead of fused into a binary. The plain formatted
  # number string is still computed — the currency-spacing
  # predicates, padding width, and the zero-suppressed minus all
  # depend on it.
  defp do_to_parts(%Decimal{coef: :NaN}, _meta, options) do
    [%{type: :nan, value: options.symbols.nan}]
  end

  defp do_to_parts(%Decimal{coef: :inf} = number, meta, options) do
    options = resolve_sign_display(options, number, false)
    body = [%{type: :infinity, value: options.symbols.infinity}]
    walk_format_parts(body, options.symbols.infinity, meta, options)
  end

  defp do_to_parts(number, %{integer_digits: _} = meta, options) do
    rounding_options = magnitude_rounding(options, number)

    digit_tuple =
      number
      |> absolute_value()
      |> multiply_by_factor(meta)
      |> round_to_significant_digits(meta, rounding_options)
      |> round_to_nearest(meta, rounding_options)
      |> set_exponent(meta, rounding_options)
      |> round_fractional_digits(meta, rounding_options)
      |> output_to_tuple()
      |> adjust_leading_zeros(meta)
      |> adjust_trailing_zeros(meta, rounding_options)
      |> set_max_integer_digits(meta)

    options = resolve_sign_display(options, number, rounds_to_zero?(digit_tuple))
    grouped_tuple = apply_grouping(digit_tuple, meta, options)

    number_string =
      grouped_tuple
      |> reassemble_number_string(meta, options)
      |> transliterate_string(options)

    body = number_body_parts(grouped_tuple, meta, options)
    walk_format_parts(body, number_string, meta, options, digit_tuple)
  end

  defp number_body_parts({_sign, integer, fraction, exponent_sign, exponent}, meta, options) do
    digit_map = parts_transliteration_map(options)
    group_symbol = parts_symbol(options, :group, @group_separator)
    decimal_symbol = parts_symbol(options, :decimal, @decimal_separator)

    integer =
      if integer == [] do
        [?0]
      else
        integer
      end

    integer_parts = split_grouped_digits(integer, :integer, group_symbol, digit_map)

    fraction_parts =
      if fraction == [] do
        []
      else
        [
          %{type: :decimal, value: decimal_symbol}
          | split_grouped_digits(fraction, :fraction, group_symbol, digit_map)
        ]
      end

    integer_parts ++ fraction_parts ++ exponent_parts(exponent_sign, exponent, meta, options)
  end

  # The grouped charlists interleave digit codepoints with the
  # group-separator placeholder; each digit run becomes one part.
  defp split_grouped_digits(grouped, part_type, group_symbol, digit_map) do
    grouped
    |> List.flatten()
    |> Enum.chunk_by(&(&1 == @group_separator or &1 == [@group_separator]))
    |> Enum.map(fn
      [sep | _] = chunk when sep == @group_separator or not is_integer(sep) ->
        List.duplicate(%{type: :group, value: group_symbol}, length(chunk))

      digits ->
        [%{type: part_type, value: transliterate_part_value(List.to_string(digits), digit_map)}]
    end)
    |> List.flatten()
  end

  defp exponent_parts(_exponent_sign, _exponent, %{exponent_digits: 0}, _options) do
    []
  end

  defp exponent_parts(exponent_sign, exponent, meta, options) do
    digit_map = parts_transliteration_map(options)

    digits =
      exponent
      |> List.to_string()
      |> String.pad_leading(meta.exponent_digits, "0")
      |> transliterate_part_value(digit_map)

    sign_parts =
      cond do
        exponent_sign < 0 ->
          [
            %{
              type: :exponent_minus_sign,
              value: IO.iodata_to_binary(exponent_minus_symbol(options))
            }
          ]

        meta.exponent_sign ->
          [
            %{
              type: :exponent_plus_sign,
              value: IO.iodata_to_binary(exponent_plus_symbol(options))
            }
          ]

        true ->
          []
      end

    separator = IO.iodata_to_binary(exponent_separator_symbol(options))

    [%{type: :exponent_separator, value: separator}] ++
      sign_parts ++ [%{type: :exponent_integer, value: digits}]
  end

  defp parts_symbol(%{symbols: nil}, _kind, placeholder) do
    placeholder
  end

  defp parts_symbol(%{symbols: symbols}, kind, placeholder) do
    extract_symbol(Map.fetch!(symbols, kind)) || placeholder
  end

  defp parts_transliteration_map(%{number_system: system})
       when system not in [nil, :latn] do
    case transliteration_map(system) do
      {:ok, map} -> map
      {:error, _no_digits} -> nil
    end
  end

  defp parts_transliteration_map(_options) do
    nil
  end

  defp transliterate_part_value(value, nil) do
    value
  end

  defp transliterate_part_value(value, digit_map) do
    Localize.Number.Transliterate.transliterate_digits(value, digit_map)
  end

  # The parts counterpart of `assemble_parts/5`: walks the same
  # affix token list, emitting typed parts. Part type names follow
  # ECMA-402 `formatToParts` in snake_case (`:minus_sign`,
  # `:percent_sign`, `:currency`, …); currency spacing and padding
  # surface as `:literal` parts, as in `Intl.NumberFormat`.
  defp walk_format_parts(body_parts, number_string, meta, options, displayed \\ nil) do
    meta.format
    |> pattern_parts(options.pattern)
    |> resolve_currency_tokens(displayed, options)
    |> walk_tokens(body_parts, number_string, meta, options)
    |> List.flatten()
    |> Enum.reject(&(&1.value in [nil, ""]))
  end

  # TR35 gives each width of currency sign its own replacement: ¤ is the
  # symbol the `:currency_symbol` option selects, ¤¤ the ISO code, ¤¤¤ the
  # display name in the plural category of the number as displayed, and
  # ¤¤¤¤¤ the narrow symbol. Any other width is invalid and formats as
  # U+FFFD, following TR35's handling of invalid patterns. Each currency
  # token is replaced by its symbol before assembly.
  defp resolve_currency_tokens(tokens, displayed, options) do
    Enum.map(tokens, fn
      {:currency, width} -> {:currency, currency_symbol(width, displayed, options)}
      token -> token
    end)
  end

  defp currency_symbol(1, _digits, options) do
    options.currency_symbol
  end

  defp currency_symbol(width, _digits, _options) when width not in [2, 3, 5] do
    "�"
  end

  defp currency_symbol(_width, _digits, %{currency: nil}) do
    ""
  end

  defp currency_symbol(2, _digits, %{currency: currency}) do
    symbol_of_kind(currency, :iso)
  end

  defp currency_symbol(3, digits, options) do
    currency_plural_name(digits, options)
  end

  defp currency_symbol(5, _digits, %{currency: currency}) do
    symbol_of_kind(currency, :narrow)
  end

  defp symbol_of_kind(currency, kind) do
    case Localize.Currency.symbol(currency, kind) do
      {:ok, symbol} -> symbol
      {:error, _exception} -> "�"
    end
  end

  # The plural category is taken from the digits the number displays, as
  # TR35's operands are (`v`, "the number of visible fraction digits in N,
  # with trailing zeros"), so "1.00" (v=2) selects `other` in English. NaN
  # and infinity display no digits and select `other`. The rules are those of
  # the loaded locale data, whose currency names they select.
  defp currency_plural_name(digits, %{currency: currency, locale: locale}) do
    category =
      case digits do
        nil ->
          :other

        digits ->
          Localize.Number.PluralRule.Cardinal.plural_rule(
            displayed_decimal(digits),
            Localize.Locale.data_locale_id(locale)
          )
      end

    counts = currency.count || %{}
    Map.get(counts, category) || Map.get(counts, :other) || currency.name
  end

  # A digit tuple as a decimal that keeps its trailing zeros, built from
  # integers so that no digit string, however long, is parsed.
  defp displayed_decimal({_sign, integer, fraction, exponent_sign, exponent}) do
    coefficient = List.to_integer([?0 | integer ++ fraction])
    scale = exponent_sign * List.to_integer(exponent) - length(fraction)
    Decimal.new(1, coefficient, scale)
  end

  defp walk_tokens([], _body, _number_string, _meta, _options) do
    []
  end

  defp walk_tokens(
         [{:format, _}, {:currency, symbol} | rest],
         body,
         number_string,
         meta,
         %{currency_spacing: spacing} = options
       )
       when not is_nil(spacing) do
    before_spacing = spacing[:before_currency]

    spacing_parts =
      if before_spacing && before_currency_match?(number_string, symbol, before_spacing) do
        [%{type: :literal, value: before_spacing[:insert_between]}]
      else
        []
      end

    [body, spacing_parts, currency_part(symbol)] ++
      [walk_tokens(rest, body, number_string, meta, options)]
  end

  defp walk_tokens(
         [{:currency, symbol}, {:format, _} | rest],
         body,
         number_string,
         meta,
         %{currency_spacing: spacing} = options
       )
       when not is_nil(spacing) do
    after_spacing = spacing[:after_currency]

    spacing_parts =
      if after_spacing && after_currency_match?(number_string, symbol, after_spacing) do
        [%{type: :literal, value: after_spacing[:insert_between]}]
      else
        []
      end

    [currency_part(symbol), spacing_parts, body] ++
      [walk_tokens(rest, body, number_string, meta, options)]
  end

  defp walk_tokens([{:currency, symbol} | rest], body, number_string, meta, options) do
    [currency_part(symbol) | walk_tokens(rest, body, number_string, meta, options)]
  end

  defp walk_tokens([{:format, _} | rest], body, number_string, meta, options) do
    [body | walk_tokens(rest, body, number_string, meta, options)]
  end

  defp walk_tokens([{:pad, _} | rest], body, number_string, meta, options) do
    [
      %{type: :literal, value: padding_string(meta, number_string)}
      | walk_tokens(rest, body, number_string, meta, options)
    ]
  end

  defp walk_tokens([{:plus, _} | rest], body, number_string, meta, options) do
    [
      %{type: :plus_sign, value: options.symbols.plus_sign}
      | walk_tokens(rest, body, number_string, meta, options)
    ]
  end

  defp walk_tokens([{:minus, _} | rest], body, number_string, meta, options) do
    # Mirrors the `{:minus, _}` clause of `assemble_parts/5`: in
    # `:auto` mode a value that rounds down to a bare zero drops the minus
    # sign, but an actual negative zero keeps it.
    sign = minus_sign_for(number_string, meta, options)

    [
      %{type: :minus_sign, value: sign}
      | walk_tokens(rest, body, number_string, meta, options)
    ]
  end

  defp walk_tokens([{:percent, _} | rest], body, number_string, meta, options) do
    [
      %{type: :percent_sign, value: options.symbols.percent_sign}
      | walk_tokens(rest, body, number_string, meta, options)
    ]
  end

  defp walk_tokens([{:permille, _} | rest], body, number_string, meta, options) do
    [
      %{type: :per_mille, value: options.symbols.per_mille}
      | walk_tokens(rest, body, number_string, meta, options)
    ]
  end

  defp walk_tokens([{:literal, literal} | rest], body, number_string, meta, options) do
    [%{type: :literal, value: literal} | walk_tokens(rest, body, number_string, meta, options)]
  end

  defp walk_tokens([{:quote, _} | rest], body, number_string, meta, options) do
    [%{type: :literal, value: "'"} | walk_tokens(rest, body, number_string, meta, options)]
  end

  defp walk_tokens([{:quoted_char, char} | rest], body, number_string, meta, options) do
    [%{type: :literal, value: char} | walk_tokens(rest, body, number_string, meta, options)]
  end

  defp currency_part(@nbsp) do
    []
  end

  defp currency_part(symbol) do
    [%{type: :currency, value: symbol}]
  end

  # ── Sign display ────────────────────────────────────────────

  # ECMA-402 `signDisplay` semantics. The `:sign_display` option
  # overrides the sign pattern chosen by `Options.validate_options/2`:
  # `:positive` and `:negative` select the format's subpatterns as
  # usual; the derived `:positive_plus` pattern renders the locale's
  # plus sign (see `pattern_parts/2`). Zero-ness is judged on the
  # digits after rounding, as ECMA-402 judges it — `-0.001` at zero
  # fractional digits is a zero for `:except_zero` and `:negative`.
  defp resolve_sign_display(options, number, zero?) do
    %{
      options
      | pattern: sign_display_pattern(options.sign_display, negative_number?(number), zero?)
    }
  end

  defp sign_display_pattern(:never, _negative?, _zero?) do
    :positive
  end

  defp sign_display_pattern(:always, true, _zero?) do
    :negative
  end

  defp sign_display_pattern(:always, false, _zero?) do
    :positive_plus
  end

  defp sign_display_pattern(:except_zero, _negative?, true) do
    :positive
  end

  defp sign_display_pattern(:except_zero, true, false) do
    :negative
  end

  defp sign_display_pattern(:except_zero, false, false) do
    :positive_plus
  end

  defp sign_display_pattern(:negative, _negative?, true) do
    :positive
  end

  defp sign_display_pattern(:negative, true, false) do
    :negative
  end

  defp sign_display_pattern(:negative, false, false) do
    :positive
  end

  defp sign_display_pattern(auto, true, _zero?) when auto in [nil, :auto] do
    :negative
  end

  defp sign_display_pattern(auto, false, _zero?) when auto in [nil, :auto] do
    :positive
  end

  # In `:auto` mode a number whose digits round away to a bare zero drops its
  # minus sign, so `-0.4` at no fraction digits is "0". Negative zero is not
  # that case: it is already zero and its sign is the only information it
  # carries. ECMA-402 defines `signDisplay: "auto"` as signing negative
  # numbers "including negative zero", ICU agrees, and CLDR's decimal
  # conformance data asserts `-0.0` formats as "-0" across every locale.
  defp minus_sign_for(number_string, meta, options) do
    auto_sign_display? = options.sign_display in [nil, :auto]

    if number_string == "0" and auto_sign_display? and
         not negative_zero?(Map.get(meta, :number)) do
      ""
    else
      options.symbols.minus_sign
    end
  end

  defp negative_zero?(%Decimal{sign: sign, coef: 0}) do
    sign < 0
  end

  defp negative_zero?(number) when is_float(number) do
    number == 0.0 and match?(<<1::1, _::bitstring>>, <<number::float>>)
  end

  defp negative_zero?(_number) do
    false
  end

  defp negative_number?(%Decimal{sign: sign}) do
    sign < 0
  end

  # Matches `Options.negative?/1` — see the note there on why the sign bit is
  # read rather than the value.
  defp negative_number?(number) when is_float(number) do
    match?(<<1::1, _::bitstring>>, <<number::float>>)
  end

  defp negative_number?(number) do
    number < 0
  end

  # True when every rounded digit is zero — the displayed value is
  # zero regardless of the exponent.
  defp rounds_to_zero?({_sign, integer, fraction, _exp_sign, _exponent}) do
    Enum.all?(integer, &(&1 == ?0)) and Enum.all?(fraction, &(&1 == ?0))
  end

  # ── Pipeline stages ─────────────────────────────────────────

  # The digits are rounded as a magnitude, so `:floor` and `:ceiling`, which
  # round toward an infinity, swap for a negative number: -1.25 floored to
  # one place is -1.3, the magnitude rounded up.
  defp magnitude_rounding(%{rounding_mode: mode} = options, number)
       when mode in [:floor, :ceiling] do
    if negative?(number) do
      %{options | rounding_mode: opposite_rounding(mode)}
    else
      options
    end
  end

  defp magnitude_rounding(options, _number) do
    options
  end

  defp negative?(%Decimal{sign: sign}) do
    sign < 0
  end

  defp negative?(number) do
    number < 0
  end

  defp opposite_rounding(:floor) do
    :ceiling
  end

  defp opposite_rounding(:ceiling) do
    :floor
  end

  # `Decimal.abs/1`, `Decimal.mult/2` and `Decimal.div/2` round to the
  # context's 34 digits, so a Decimal with more is changed on the struct,
  # exactly, where the operation is a sign, a coefficient or an exponent.
  defp absolute_value(%Decimal{} = number) do
    %{number | sign: 1}
  end

  defp absolute_value(number) do
    abs(number)
  end

  defp multiply_by_factor(number, %{multiplier: 1}) do
    number
  end

  defp multiply_by_factor(%Decimal{coef: coef} = number, %{multiplier: factor})
       when is_integer(coef) and is_integer(factor) and factor > 0 do
    %{number | coef: coef * factor}
  end

  defp multiply_by_factor(%Decimal{} = number, %{multiplier: factor}) do
    Decimal.mult(number, Decimal.new(factor))
  end

  defp multiply_by_factor(number, %{multiplier: factor}) when is_number(number) do
    # Use Decimal for large floats to avoid ArithmeticError overflow
    if is_float(number) and (abs(number) > 1.0e300 or abs(factor) > 1.0e300) do
      Decimal.mult(Decimal.from_float(number), Decimal.new(factor))
    else
      number * factor
    end
  end

  defp round_to_significant_digits(number, %{significant_digits: %{min: 0, max: 0}}, _options) do
    number
  end

  # TR35 rounds half-even unless another rounding mode is asked for, so
  # "@@@" shows 12250 as 12200, as ICU does.
  defp round_to_significant_digits(number, %{significant_digits: %{max: max}}, options) do
    Math.round_significant(number, max, rounding_mode(options))
  end

  defp rounding_mode(%{rounding_mode: rounding_mode}) when not is_nil(rounding_mode) do
    rounding_mode
  end

  defp rounding_mode(_options) do
    :half_even
  end

  defp round_to_nearest(number, %{round_nearest: rounding}, _options)
       when rounding == 0 do
    number
  end

  # A Decimal, and an integer to an integer increment, are rounded exactly:
  # `Decimal.div/2` and `Decimal.mult/2` round to 34 digits, and dividing an
  # integer as a float overflows past the float range.
  defp round_to_nearest(%Decimal{} = number, %{round_nearest: rounding}, options) do
    round_to_multiple(number, increment(rounding), rounding_mode(options))
  end

  defp round_to_nearest(number, %{round_nearest: rounding}, options)
       when is_integer(number) and is_integer(rounding) do
    number
    |> Decimal.new()
    |> round_to_multiple(Decimal.new(rounding), rounding_mode(options))
    |> Decimal.to_integer()
  end

  defp round_to_nearest(number, %{round_nearest: rounding}, %{rounding_mode: rounding_mode})
       when is_float(number) and abs(number) < @max_exact_float do
    number
    |> Kernel./(rounding)
    |> Math.round(0, rounding_mode)
    |> Kernel.*(rounding)
  end

  defp round_to_nearest(number, %{round_nearest: rounding}, %{rounding_mode: rounding_mode})
       when is_integer(number) and abs(number) < @max_exact_float do
    number
    |> Kernel./(rounding)
    |> Math.round(0, rounding_mode)
    |> Kernel.*(rounding)
    |> trunc()
  end

  defp round_to_nearest(number, %{round_nearest: rounding}, options) do
    number
    |> to_decimal()
    |> round_to_multiple(increment(rounding), rounding_mode(options))
  end

  defp increment(rounding) when is_integer(rounding) do
    Decimal.new(rounding)
  end

  defp increment(rounding) when is_float(rounding) do
    Decimal.from_float(rounding)
  end

  defp to_decimal(number) when is_integer(number) do
    Decimal.new(number)
  end

  defp to_decimal(number) when is_float(number) do
    Decimal.from_float(number)
  end

  # Both are brought to the smaller exponent, so the value and the
  # increment are integers and the multiple is found by integer division.
  defp round_to_multiple(
         %Decimal{sign: sign, coef: coef, exp: exp} = number,
         %Decimal{coef: step_coef, exp: step_exp},
         mode
       )
       when is_integer(coef) and is_integer(step_coef) and step_coef > 0 do
    common = min(exp, step_exp)
    value = coef * Integer.pow(10, exp - common)
    step = step_coef * Integer.pow(10, step_exp - common)
    quotient = div(value, step)
    remainder = rem(value, step)
    multiple = rounded_quotient(quotient, remainder, step, magnitude_mode(mode, sign))

    %{number | coef: multiple * step, exp: common}
  end

  defp round_to_multiple(number, _increment, _mode) do
    number
  end

  # The quotient of a magnitude, rounded by a mode that applies to
  # magnitudes: `:down` toward zero, `:up` away from it.
  defp rounded_quotient(quotient, 0, _step, _mode) do
    quotient
  end

  defp rounded_quotient(quotient, _remainder, _step, :down) do
    quotient
  end

  defp rounded_quotient(quotient, _remainder, _step, :up) do
    quotient + 1
  end

  defp rounded_quotient(quotient, remainder, step, :half_even) when 2 * remainder == step do
    quotient + rem(quotient, 2)
  end

  defp rounded_quotient(quotient, remainder, step, :half_up) when 2 * remainder == step do
    quotient + 1
  end

  defp rounded_quotient(quotient, remainder, step, _half) when 2 * remainder > step do
    quotient + 1
  end

  defp rounded_quotient(quotient, _remainder, _step, _half) do
    quotient
  end

  # `:floor` and `:ceiling` round toward an infinity, so on a magnitude
  # they are `:down` or `:up` according to the sign.
  defp magnitude_mode(:floor, -1) do
    :up
  end

  defp magnitude_mode(:floor, _sign) do
    :down
  end

  defp magnitude_mode(:ceiling, -1) do
    :down
  end

  defp magnitude_mode(:ceiling, _sign) do
    :up
  end

  defp magnitude_mode(mode, _sign) do
    mode
  end

  defp set_exponent(number, %{exponent_digits: 0}, _options) do
    {number, 0}
  end

  # TR35 scientific notation. Three flavours, all routed here:
  #
  #   1. Pure scientific (`0.###E0`): mantissa has 1 integer digit, no
  #      shift after `Math.coef_exponent/1`.
  #
  #   2. Engineering (`##0.###E0`, `engineering_grouping = 3`): exponent
  #      forced to a multiple of `engineering_grouping`. The mantissa
  #      shifts right by `exp - floor_div(exp, grouping) * grouping`
  #      positions to absorb the difference.
  #
  #   3. Fixed-width mantissa (`00.###E0`, `min_integer_digits > 1`,
  #      `max == min`, `engineering_grouping = 0`): the mantissa always
  #      shows exactly `min_integer_digits` integer digits, so shift by
  #      `min - 1` regardless of the original exponent.
  #
  # Rounding to the pattern's mantissa precision (`scientific_rounding`)
  # happens BEFORE the shift, on the canonical 1-integer-digit form, so
  # round-up carries cannot perturb the engineering grouping.
  #
  # All numeric inputs are promoted to `%Decimal{}` up front so the
  # shift (a single `exp` field bump on the struct, multiplying by
  # `10^k` exactly) preserves every digit. Float inputs that pass
  # through `Math.coef_exponent/1` directly would surface IEEE 754
  # representation noise once the mantissa is shifted into the visible
  # range — e.g. 12345 → 1.2345 (float) → 12.344999999999999E3 — which
  # the scientific short-circuit in `round_fractional_digits/3` can no
  # longer mask.
  defp set_exponent(number, meta, options) do
    {coef, exponent} =
      number
      |> promote_to_decimal()
      |> Math.coef_exponent()
      |> round_mantissa(meta.scientific_rounding, rounding_mode(options))

    shift = mantissa_shift(exponent, meta)
    {shift_decimal_point_right(coef, shift), exponent - shift}
  end

  # A mantissa rounds like any other number, half-even by default, so
  # "0.###E0" shows 12345 as 1.234E4. Rounding can carry into a new digit —
  # 9.9995 to four digits is 10.00 — which is 1.000 at the next exponent.
  defp round_mantissa({coef, exponent}, digits, rounding_mode) do
    rounded = Math.round_significant(coef, digits, rounding_mode)

    if Decimal.compare(%{rounded | sign: 1}, 10) == :lt do
      {rounded, exponent}
    else
      {%{rounded | exp: rounded.exp - 1}, exponent + 1}
    end
  end

  defp promote_to_decimal(%Decimal{} = decimal) do
    decimal
  end

  defp promote_to_decimal(n) when is_integer(n) do
    Decimal.new(n)
  end

  defp promote_to_decimal(n) when is_float(n) do
    Decimal.from_float(n)
  end

  # Pure scientific: 1 integer digit, no shift.
  defp mantissa_shift(_exponent, %{engineering_grouping: 0, integer_digits: %{min: min}})
       when min <= 1 do
    0
  end

  # Fixed-width mantissa (e.g. `00.###E0`): exactly `min` integer digits.
  defp mantissa_shift(_exponent, %{engineering_grouping: 0, integer_digits: %{min: min}}) do
    min - 1
  end

  # Engineering (e.g. `##0.###E0`): exponent ≡ 0 (mod grouping).
  defp mantissa_shift(exponent, %{engineering_grouping: group}) when group > 0 do
    exponent - Integer.floor_div(exponent, group) * group
  end

  defp shift_decimal_point_right(%Decimal{} = decimal, 0) do
    decimal
  end

  defp shift_decimal_point_right(%Decimal{} = decimal, shift) do
    # `%Decimal{sign, coef, exp}` represents `sign * coef * 10^exp`.
    # Bumping `exp` by `shift` multiplies the value by `10^shift` exactly
    # — no arithmetic, no rounding, no precision loss.
    %{decimal | exp: decimal.exp + shift}
  end

  defp round_fractional_digits({number, exponent}, _meta, _options)
       when is_integer(number) do
    {number, exponent}
  end

  # Scientific notation carries its fraction digits on the mantissa, and the
  # usual `#E0` pattern declares none. For scientific that means
  # "unconstrained", not "round to an integer", so a pattern-derived maximum
  # is ignored here — rounding 1.5E0 to zero fraction digits would give 2E0.
  # TR35 has it so: "#E0 means infinite precision". A maximum the caller
  # asked for is a different thing and is applied: CLDR's conformance data is
  # made with six fraction digits on the mantissa, and without this the
  # mantissa carried the input's full float precision
  # (`-1.5000000000000002E-1` for `-1.5E-1`).
  defp round_fractional_digits({number, exponent}, %{exponent_digits: exp_digits}, options)
       when exp_digits > 0 do
    case options.max_fractional_digits || options.fractional_digits do
      nil ->
        {number, exponent}

      max ->
        number =
          number
          |> Math.round(max, options.rounding_mode)
          |> strip_trailing_zeros()

        {number, exponent}
    end
  end

  defp round_fractional_digits({number, exponent}, %{fractional_digits: %{max: max}}, %{
         rounding_mode: rounding_mode
       }) do
    number =
      number
      |> Math.round(max, rounding_mode)
      |> strip_trailing_zeros()

    {number, exponent}
  end

  # `Decimal.round/3` returns a value with exactly the requested scale
  # (e.g., rounding `Decimal.new("1234.56")` to 3 places yields
  # `Decimal<1234.560>`). That surfaces later as a trailing `0` in the
  # fraction tuple and diverges from float behaviour, where the rounding
  # path preserves only the digits actually needed. Normalizing here
  # drops the synthetic trailing zeros; `adjust_trailing_zeros/2` still
  # pads back up to `fractional_digits[:min]` for formats (like
  # currency) that mandate a minimum scale.
  defp strip_trailing_zeros(%Decimal{} = number) do
    Localize.Utils.Decimal.reduce(number)
  end

  defp strip_trailing_zeros(number) do
    number
  end

  defp output_to_tuple({coef, exponent}) do
    {integer, fraction, sign} = Digits.to_tuple(coef)

    exponent_sign =
      if exponent >= 0 do
        1
      else
        -1
      end

    integer = Enum.map(integer, &Kernel.+(&1, ?0))
    fraction = Enum.map(fraction, &Kernel.+(&1, ?0))

    exponent =
      if exponent == 0 do
        [?0]
      else
        Integer.to_charlist(abs(exponent))
      end

    {sign, integer, fraction, exponent_sign, exponent}
  end

  defp adjust_leading_zeros({sign, integer, fraction, exp_sign, exponent}, %{
         integer_digits: integer_digits
       }) do
    count = integer_digits[:min] - length(integer)

    integer =
      if count > 0 do
        :lists.duplicate(count, ?0) ++ integer
      else
        integer
      end

    {sign, integer, fraction, exp_sign, exponent}
  end

  # ECMA-402 `trailingZeroDisplay: "stripIfInteger"`: when the
  # rounded value is an integer (its fraction has stripped to
  # nothing), suppress the minimum-fraction padding entirely —
  # 1000 with a fraction minimum of 2 renders "1,000" while
  # 1000.5 still renders "1,000.50".
  defp adjust_trailing_zeros({_sign, _integer, [], _exp_sign, _exponent} = digit_tuple, _meta, %{
         trailing_zero_display: :strip_if_integer
       }) do
    digit_tuple
  end

  defp adjust_trailing_zeros(
         {sign, integer, fraction, exp_sign, exponent},
         %{fractional_digits: fraction_digits},
         _options
       ) do
    count = fraction_digits[:min] - length(fraction)

    fraction =
      if count > 0 do
        fraction ++ :lists.duplicate(count, ?0)
      else
        fraction
      end

    {sign, integer, fraction, exp_sign, exponent}
  end

  defp set_max_integer_digits(number, %{integer_digits: %{max: 0}}) do
    number
  end

  defp set_max_integer_digits({sign, integer, fraction, exp_sign, exponent}, %{
         integer_digits: %{max: max}
       }) do
    over = length(integer) - max

    integer =
      if over > 0 do
        {_rest, kept} = Enum.split(integer, over)
        kept
      else
        integer
      end

    {sign, integer, fraction, exp_sign, exponent}
  end

  defp apply_grouping(
         {sign, integer, [] = fraction, exp_sign, exponent},
         %{grouping: groups},
         options
       ) do
    integer =
      do_grouping(
        integer,
        groups[:integer],
        length(integer),
        minimum_group_size(groups[:integer], options),
        :reverse
      )

    {sign, integer, fraction, exp_sign, exponent}
  end

  defp apply_grouping(
         {sign, integer, fraction, exp_sign, exponent},
         %{grouping: groups},
         options
       ) do
    integer =
      do_grouping(
        integer,
        groups[:integer],
        length(integer),
        minimum_group_size(groups[:integer], options),
        :reverse
      )

    fraction =
      do_grouping(
        fraction,
        groups[:fraction],
        length(fraction),
        minimum_group_size(groups[:fraction], options),
        :forward
      )

    {sign, integer, fraction, exp_sign, exponent}
  end

  defp minimum_group_size(%{first: group_size}, %{minimum_grouping_digits: min_digits} = options) do
    if is_nil(min_digits) or min_digits == 0 do
      locale_minimum_grouping_digits(options) + group_size
    else
      min_digits + group_size
    end
  end

  # The locale's minimum grouping digits come resolved in the options
  # `Localize.Number.Format.Options.validate_options/2` builds. Options
  # built elsewhere read the locale: it goes through as it came, since
  # reducing a tag to its id here only made `minimum_grouping_digits_for/1`
  # resolve the locale again, and a tag that carries no id is better
  # validated there than silently read as `:en`.
  defp locale_minimum_grouping_digits(%{locale_minimum_grouping_digits: digits})
       when is_integer(digits) do
    digits
  end

  defp locale_minimum_grouping_digits(%{locale: locale}) do
    case Localize.Number.Format.minimum_grouping_digits_for(locale) do
      {:ok, digits} -> digits
      _no_digits -> 1
    end
  end

  defp do_grouping(number, _, length, min_grouping, :reverse) when length < min_grouping do
    number
  end

  defp do_grouping(number, %{first: first, rest: first}, length, _, _) when length <= first do
    number
  end

  defp do_grouping(number, %{first: 0, rest: 0}, _, _, _) do
    number
  end

  defp do_grouping(number, %{first: 3, rest: 3} = grouping, length, min, :reverse) do
    number
    |> Enum.reverse()
    |> do_grouping(grouping, length, min, :forward)
    |> Enum.reverse()
  end

  # The length is carried down rather than measured again for each group,
  # which made grouping quadratic in the number of digits.
  defp do_grouping([a, b, c | rest], %{first: 3, rest: 3} = grouping, length, min, :forward) do
    [a, b, c, @group_separator | do_grouping(rest, grouping, length - 3, min, :forward)]
  end

  defp do_grouping(number, %{first: first, rest: first}, length, _, :forward) do
    split_point = div(length, first) * first
    {rest, last_group} = Enum.split(number, split_point)

    add_separator(rest, first, @group_separator)
    |> add_last_group(last_group, @group_separator)
  end

  defp do_grouping(number, %{first: first, rest: first}, length, _, :reverse) do
    split_point = length - div(length, first) * first
    {first_group, rest} = Enum.split(number, split_point)

    add_separator(rest, first, @group_separator)
    |> add_first_group(first_group, @group_separator)
  end

  defp do_grouping(number, %{first: first, rest: rest}, length, _min, :reverse) do
    {others, first_group} = Enum.split(number, length - first)

    do_grouping(others, %{first: rest, rest: rest}, length(others), 1, :reverse)
    |> add_last_group(first_group, @group_separator)
  end

  defp add_separator([], _every, _separator) do
    []
  end

  defp add_separator(group, every, separator) do
    {_, [_ | rest]} =
      Enum.reduce(group, {1, []}, fn elem, {counter, list} ->
        list = [elem | list]

        list =
          if rem(counter, every) == 0 do
            [separator | list]
          else
            list
          end

        {counter + 1, list}
      end)

    Enum.reverse(rest)
  end

  defp add_first_group(groups, [], _separator) do
    groups
  end

  defp add_first_group(groups, first, separator) do
    [first, separator, groups]
  end

  defp add_last_group(groups, [], _separator) do
    groups
  end

  defp add_last_group(groups, last, separator) do
    [groups, separator, last]
  end

  defp reassemble_number_string(
         {_sign, integer, fraction, exponent_sign, exponent},
         meta,
         options
       ) do
    integer =
      if integer == [] do
        [~c"0"]
      else
        integer
      end

    fraction =
      if fraction == [] do
        fraction
      else
        [@decimal_separator, fraction]
      end

    exponent_part =
      if meta.exponent_digits > 0 do
        digits =
          exponent
          |> List.to_string()
          |> String.pad_leading(meta.exponent_digits, "0")

        case Map.get(options, :exponent_style) do
          :superscript -> superscript_exponent_part(exponent_sign, digits, meta, options)
          _ -> default_exponent_part(exponent_sign, digits, meta, options)
        end
      else
        []
      end

    [integer, fraction, exponent_part]
    |> :erlang.iolist_to_binary()
  end

  defp default_exponent_part(exponent_sign, digits, meta, options) do
    exp_sign =
      cond do
        exponent_sign < 0 -> exponent_minus_symbol(options)
        meta.exponent_sign -> exponent_plus_symbol(options)
        true -> ~c""
      end

    [exponent_separator_symbol(options), exp_sign, digits]
  end

  # `:exponent_style => :superscript` renders the `1.23 × 10⁴` form
  # advertised by TR35 via the `superscriptingExponent` symbol (CLDR
  # universally ships `"×"` / U+00D7). The `10` is rendered in Latin
  # digits up front and transliterated later by `transliterate_string/2`
  # to the active number system. The exponent itself uses Unicode
  # superscript characters — these are not in any number-system digit
  # set, so they pass through the digit transliteration map unchanged.
  defp superscript_exponent_part(exponent_sign, digits, meta, options) do
    sign_glyph =
      cond do
        exponent_sign < 0 -> "⁻"
        meta.exponent_sign -> "⁺"
        true -> ""
      end

    super_digits =
      digits
      |> String.graphemes()
      |> Enum.map_join(&superscript_digit/1)

    [superscripting_symbol(options), "10", sign_glyph, super_digits]
  end

  defp superscripting_symbol(%{symbols: %{superscripting_exponent: s}})
       when is_binary(s) and s != "" do
    s
  end

  defp superscripting_symbol(_options) do
    "×"
  end

  defp superscript_digit(grapheme) do
    Map.get(@superscript_digits, grapheme, grapheme)
  end

  # Locale-aware exponent symbols. CLDR's `symbols-numberSystem-…`
  # block carries `exponential` (e.g. "E" in `en`, "أس" in `ar/arab`,
  # "×۱۰^" in `fa/arabext`), `minusSign`, and `plusSign`. When no
  # symbol set is configured — raw `Format.to_string/2` callers, the
  # compiler-only tests, etc. — we fall back to the compile-time ASCII
  # placeholders.
  defp exponent_separator_symbol(%{symbols: %{exponential: e}})
       when is_binary(e) and e != "" do
    e
  end

  defp exponent_separator_symbol(_options) do
    @exponent_separator
  end

  defp exponent_minus_symbol(%{symbols: %{minus_sign: m}})
       when is_binary(m) and m != "" do
    m
  end

  defp exponent_minus_symbol(_options) do
    @minus_placeholder
  end

  defp exponent_plus_symbol(%{symbols: %{plus_sign: p}})
       when is_binary(p) and p != "" do
    p
  end

  defp exponent_plus_symbol(_options) do
    @exponent_sign
  end

  defp transliterate_string(number_string, %{number_system: :latn} = options) do
    transliterate_separators(number_string, options)
  end

  defp transliterate_string(number_string, %{number_system: nil} = options) do
    transliterate_separators(number_string, options)
  end

  defp transliterate_string(number_string, %{number_system: number_system} = options) do
    number_string
    |> transliterated_digits(number_system)
    |> transliterate_separators(options)
  end

  # The `:latn` digits are bundled in the supplemental data and should always
  # resolve, but if either side is missing the digits are left as they are
  # rather than failing the whole format pipeline.
  defp transliterated_digits(number_string, number_system) do
    case transliteration_map(number_system) do
      {:ok, map} -> Localize.Number.Transliterate.transliterate_digits(number_string, map)
      {:error, _no_digits} -> number_string
    end
  end

  defp transliteration_map(number_system) do
    with {:ok, digits} <- Localize.Number.System.number_system_digits(number_system),
         {:ok, latn_digits} <- Localize.Number.System.number_system_digits(:latn) do
      {:ok, Localize.Number.System.generate_transliteration_map(latn_digits, digits)}
    end
  end

  # Replace placeholder separators (,.) with locale-specific symbols
  defp transliterate_separators(number_string, %{symbols: nil}) do
    number_string
  end

  defp transliterate_separators(number_string, %{symbols: symbols}) do
    group_sym = extract_symbol(symbols.group)
    decimal_sym = extract_symbol(symbols.decimal)

    # If both are the same as placeholders, nothing to do
    if (group_sym == @group_separator or group_sym == nil) and
         (decimal_sym == @decimal_separator or decimal_sym == nil) do
      number_string
    else
      # Single-pass replacement to avoid conflicts when separators
      # swap (e.g., German: "," → "." and "." → ",")
      number_string
      |> String.graphemes()
      |> Enum.map_join(fn
        @group_separator -> group_sym || @group_separator
        @decimal_separator -> decimal_sym || @decimal_separator
        char -> char
      end)
    end
  end

  defp extract_symbol(%{standard: value}) do
    value
  end

  defp extract_symbol(value) when is_binary(value) do
    value
  end

  defp extract_symbol(_) do
    ""
  end

  defp assemble_format(number_string, meta, options, displayed \\ nil) do
    format =
      meta.format
      |> pattern_parts(options.pattern)
      |> resolve_currency_tokens(displayed, options)

    assemble_parts(format, number_string, meta.number, meta, options)
    |> :erlang.iolist_to_binary()
  end

  # The `:positive_plus` pattern is derived, not compiled, as TR35's
  # explicit plus is: "Get the negative subpattern (explicit or
  # implicit). Replace any unquoted ASCII minus sign by an ASCII plus
  # sign. If there are any replacements, use that for the positive
  # subpattern." Where there is none, the negative subpattern carrying
  # no minus token (accounting's `(¤#,##0.00)`), TR35 forms no explicit
  # plus, and ECMA-402's `signDisplay: "always"` still asks for a sign:
  # the plus sign is prefixed to the positive subpattern, `+$1.00`
  # beside `($1.00)`.
  defp pattern_parts(format, :positive_plus) do
    negative = format[:negative] || []

    if Enum.any?(negative, &match?({:minus, _}, &1)) do
      Enum.map(negative, fn
        {:minus, _} -> {:plus, nil}
        part -> part
      end)
    else
      [{:plus, nil} | format[:positive]]
    end
  end

  defp pattern_parts(format, pattern) do
    format[pattern]
  end

  # ── Format assembly ─────────────────────────────────────────

  defp assemble_parts([], _number_string, _number, _meta, _options) do
    []
  end

  # Currency spacing is decided on the symbol itself, before a wrapper's
  # markup surrounds it.
  defp assemble_parts(
         [{:format, _}, {:currency, symbol} | rest],
         number_string,
         number,
         meta,
         %{currency_spacing: spacing, wrapper: wrapper} = options
       )
       when not is_nil(spacing) do
    number_string_wrapped = maybe_wrap(number_string, :number, wrapper)
    symbol_wrapped = maybe_wrap(symbol, :currency_symbol, wrapper)
    before_spacing = spacing[:before_currency]

    if before_spacing && before_currency_match?(number_string, symbol, before_spacing) do
      [
        number_string_wrapped,
        maybe_wrap(before_spacing[:insert_between], :currency_space, wrapper),
        symbol_wrapped
        | assemble_parts(rest, number_string, number, meta, options)
      ]
    else
      [
        number_string_wrapped,
        symbol_wrapped
        | assemble_parts(rest, number_string, number, meta, options)
      ]
    end
  end

  defp assemble_parts(
         [{:currency, symbol}, {:format, _} | rest],
         number_string,
         number,
         meta,
         %{currency_spacing: spacing, wrapper: wrapper} = options
       )
       when not is_nil(spacing) do
    number_string_wrapped = maybe_wrap(number_string, :number, wrapper)
    symbol_wrapped = maybe_wrap(symbol, :currency_symbol, wrapper)
    after_spacing = spacing[:after_currency]

    if after_spacing && after_currency_match?(number_string, symbol, after_spacing) do
      [
        symbol_wrapped,
        maybe_wrap(after_spacing[:insert_between], :currency_space, wrapper),
        number_string_wrapped
        | assemble_parts(rest, number_string, number, meta, options)
      ]
    else
      [
        symbol_wrapped,
        number_string_wrapped
        | assemble_parts(rest, number_string, number, meta, options)
      ]
    end
  end

  defp assemble_parts([{:currency, @nbsp} | rest], number_string, number, meta, options) do
    assemble_parts(rest, number_string, number, meta, options)
  end

  defp assemble_parts([{:currency, symbol} | rest], number_string, number, meta, options) do
    [
      maybe_wrap(symbol, :currency_symbol, options.wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:format, _} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap(number_string, :number, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts([{:pad, _} | rest], number_string, number, meta, options) do
    [
      padding_string(meta, number_string)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:plus, _} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap(options.symbols.plus_sign, :plus, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:minus, _} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    # With an explicit `:sign_display`, `resolve_sign_display/3` has already
    # decided whether this zero shows its sign (`:always` keeps the minus on
    # `-0`), so the pattern choice is final; `minus_sign_for/3` handles the
    # `:auto` case.
    sign =
      number_string
      |> minus_sign_for(meta, options)
      |> maybe_wrap(:minus, wrapper)

    [sign | assemble_parts(rest, number_string, number, meta, options)]
  end

  defp assemble_parts(
         [{:percent, _} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap(options.symbols.percent_sign, :percent, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:permille, _} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap(options.symbols.per_mille, :permille, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:literal, literal} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap(literal, :literal, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:quote, _} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap("'", :quote, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp assemble_parts(
         [{:quoted_char, char} | rest],
         number_string,
         number,
         meta,
         %{wrapper: wrapper} = options
       ) do
    [
      maybe_wrap(char, :literal, wrapper)
      | assemble_parts(rest, number_string, number, meta, options)
    ]
  end

  defp maybe_wrap(string, _tag, nil) do
    string
  end

  defp maybe_wrap(string, tag, wrapper) do
    case wrapper.(string, tag) do
      {:safe, iodata} -> iodata
      iodata when is_list(iodata) -> iodata
      string when is_binary(string) -> string
    end
  end

  defp padding_string(%{padding_length: 0}, _number_string) do
    @empty_string
  end

  defp padding_string(meta, number_string) do
    pad_length = meta.padding_length - String.length(number_string)

    if pad_length > 0 do
      String.duplicate(meta.padding_char, pad_length)
    else
      @empty_string
    end
  end

  # ── Meta adjustments ───────────────────────────────────────

  defp adjust_fraction_for_currency(meta, nil, _currency_digits) do
    meta
  end

  defp adjust_fraction_for_currency(meta, %Localize.Currency{} = currency, :accounting) do
    do_adjust_fraction(meta, currency.digits, currency.rounding)
  end

  defp adjust_fraction_for_currency(meta, %Localize.Currency{} = currency, :cash) do
    do_adjust_fraction(meta, currency.cash_digits, currency.cash_rounding)
  end

  defp adjust_fraction_for_currency(meta, %Localize.Currency{} = currency, :iso) do
    do_adjust_fraction(meta, currency.iso_digits, currency.iso_digits)
  end

  defp adjust_fraction_for_currency(meta, _currency, _digits) do
    meta
  end

  defp do_adjust_fraction(meta, digits, rounding) do
    rounding = Math.power(10, -digits) * rounding
    %{meta | round_nearest: rounding}
  end

  defp adjust_fraction_for_significant_digits(%{significant_digits: nil} = meta, _number) do
    meta
  end

  defp adjust_fraction_for_significant_digits(
         %{significant_digits: %{max: 0, min: 0}} = meta,
         _number
       ) do
    meta
  end

  # NaN and ±Infinity have no digits to count; they format as their symbols.
  defp adjust_fraction_for_significant_digits(meta, %Decimal{coef: coef})
       when coef in [:NaN, :inf] do
    meta
  end

  # When significant digits are active they own the fraction display:
  # TR35 has a formatter that uses them use "however many integer and
  # fraction digits are required". Enough fraction digits are forced to reach `min`
  # significant digits (1.0 at min 3 → "1.00") and none are forced when
  # the rounded value already carries them in its integer part
  # (1234.567 at max 3 → "1,230", not "1,230.0"). The max of 10 stops
  # the pattern's fractional limit from clipping small values like
  # 0.00123 whose significant digits sit deep in the fraction.
  # `number_of_integer_digits/1` returns 0 for |value| < 1, so sub-one
  # values force `min` fraction digits — the integer zero in "0.5" is
  # not a significant digit.
  defp adjust_fraction_for_significant_digits(
         %{significant_digits: %{min: min_sig, max: max_sig}} = meta,
         number
       ) do
    # Counted on the value as written: a percent's 0.5 is written 50, whose
    # two integer digits need no fraction digit.
    rounded = Math.round_significant(scaled(number, meta), max_sig)
    integer_digit_count = Digits.number_of_integer_digits(rounded)
    fraction_min = max(min_sig - integer_digit_count, 0)

    %{meta | fractional_digits: %{max: 10, min: fraction_min}}
  end

  # The value as it is written, after a percent or per-mille pattern's
  # multiplier, which is the value whose digits are counted and rounded.
  # Scaled as the formatting pipeline scales it, so a float near the top of
  # its range is multiplied as a Decimal rather than overflowing.
  defp scaled(number, %{multiplier: _multiplier} = meta) do
    multiply_by_factor(number, meta)
  end

  defp scaled(number, _meta) do
    number
  end

  defp adjust_for_fractional_digits(meta, options) do
    fd = options.fractional_digits
    min_fd = options.min_fractional_digits
    max_fd = options.max_fractional_digits

    cond do
      # Explicit min/max take precedence
      min_fd != nil or max_fd != nil ->
        max_val = fraction_maximum(max_fd, fd, min_fd, meta)
        min_val = fraction_minimum(min_fd, fd, max_val, meta)
        %{meta | fractional_digits: %{max: max_val, min: min_val}}

      # Legacy :fractional_digits sets both min and max
      fd != nil ->
        %{meta | fractional_digits: %{max: fd, min: fd}}

      # No override — keep format-derived defaults
      true ->
        meta
    end
  end

  # ECMA-402 raises a defaulted maximum to the minimum given and caps a
  # defaulted minimum at the maximum given (`mxfd` defaults to
  # max(mxfdDefault, mnfd), `mnfd` to min(mnfdDefault, mxfd)): a percent at
  # `min_fractional_digits: 1` keeps that digit, and a currency at
  # `max_fractional_digits: 0` writes "$1", not "$1.00".
  defp fraction_maximum(max_fd, fd, min_fd, meta) do
    max_fd || fd || max(meta.fractional_digits[:max], min_fd || 0)
  end

  defp fraction_minimum(min_fd, fd, max_val, meta) do
    min_fd || fd || min(meta.fractional_digits[:min], max_val)
  end

  defp adjust_for_integer_digits(meta, nil) do
    meta
  end

  defp adjust_for_integer_digits(meta, digits) do
    integer_digits = Map.put(meta.integer_digits, :max, digits)
    %{meta | integer_digits: integer_digits}
  end

  # ECMA-402 `minimumIntegerDigits`: zero-pad the integer part to
  # the requested width. The pipeline pads via
  # `adjust_leading_zeros/2` before grouping is applied, so the
  # padding digits group like ordinary digits ("00,123").
  defp adjust_for_minimum_integer_digits(meta, nil) do
    meta
  end

  defp adjust_for_minimum_integer_digits(meta, digits) do
    integer_digits = Map.put(meta.integer_digits, :min, digits)
    %{meta | integer_digits: integer_digits}
  end

  defp adjust_for_round_nearest(meta, nil) do
    meta
  end

  defp adjust_for_round_nearest(meta, digits) do
    %{meta | round_nearest: digits}
  end

  # ── Currency spacing helpers ────────────────────────────────

  # CLDR's currency match `[[:^S:]&[:^Z:]]` is a set intersection, written
  # here as the equivalent `[^\p{S}\p{Z}]`. TR35 tests the symbol character
  # next to the number: the first one when the symbol follows the number,
  # the last one when it precedes it.
  defp before_currency_match?(
         number_string,
         symbol,
         %{currency_match: "[[:^S:]&[:^Z:]]"} = spacing
       ) do
    String.match?(number_string, Regex.compile!(spacing[:surrounding_match] <> "$", "u")) &&
      String.match?(to_string(symbol), ~r/^[^\p{S}\p{Z}]/u)
  end

  defp before_currency_match?(number_string, symbol, spacing) do
    String.match?(number_string, Regex.compile!(spacing[:surrounding_match] <> "$", "u")) &&
      String.match?(to_string(symbol), Regex.compile!("^" <> spacing[:currency_match], "u"))
  end

  defp after_currency_match?(
         number_string,
         symbol,
         %{currency_match: "[[:^S:]&[:^Z:]]"} = spacing
       ) do
    String.match?(number_string, Regex.compile!("^" <> spacing[:surrounding_match], "u")) &&
      String.match?(to_string(symbol), ~r/[^\p{S}\p{Z}]$/u)
  end

  defp after_currency_match?(number_string, symbol, spacing) do
    String.match?(number_string, Regex.compile!("^" <> spacing[:surrounding_match], "u")) &&
      String.match?(to_string(symbol), Regex.compile!(spacing[:currency_match] <> "$", "u"))
  end
end
