defmodule Localize.Number.Formatter.Short do
  @moduledoc false

  # Formats a number according to locale-specific short/long formats.
  #
  # Short formats produce compact representations like "1.2K" or
  # "1.2 thousand". They use CLDR's compact decimal format rules
  # which define format patterns at each power of 10 with plural
  # variants.

  alias Localize.Number.Format
  alias Localize.Number.Format.{Options, Rounding}
  alias Localize.Number.Formatter

  # # to_string/3
  # Formats a number using short/long format style.
  #
  # ### Arguments
  # * `number` is an integer, float, or Decimal.
  # * `style` is `:decimal_short`, `:decimal_long`,
  #   `:currency_short`, or `:currency_long`.
  # * `options` is a `Localize.Number.Format.Options.t()`.
  #
  # ### Returns
  # * `{:ok, formatted_string}` or `{:error, exception}`.
  @spec to_string(number() | Decimal.t(), atom(), Options.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(number, _style, _options) when is_binary(number) do
    {:error,
     Localize.InvalidValueError.exception(
       value: number,
       expected: "a number (not a string)",
       context: "Short formats only support number or Decimal arguments"
     )}
  end

  def to_string(number, style, options) do
    with {:ok, normalized_number, format, options} <- resolve_short_format(number, style, options) do
      Formatter.Decimal.to_string(normalized_number, format, options)
    end
  end

  # Formats a compact number into typed parts per ECMA-402
  # `formatToParts`. The compact affix is carried by the pattern's
  # literal tokens, so the decimal formatter's `:literal` parts are
  # retagged `:compact` — everything else in a compact pattern is
  # digits and separators.
  @spec to_parts(number() | Decimal.t(), atom(), Options.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(number, style, options) do
    with {:ok, normalized_number, format, options} <- resolve_short_format(number, style, options),
         {:ok, parts} <- Formatter.Decimal.to_parts(normalized_number, format, options) do
      {:ok,
       Enum.map(parts, fn
         %{type: :literal} = part -> %{part | type: :compact}
         part -> part
       end)}
    end
  end

  defp resolve_short_format(number, style, options) do
    # `options.number_system` is the resolved name, which `formats_for/2`
    # resolves against the locale itself; resolving it first here read the
    # locale once more (#67).
    with {:ok, formats} <- Format.formats_for(options.locale, options.number_system) do
      format_rules = Map.get(formats, style)

      if is_nil(format_rules) do
        {:error,
         Localize.InvalidValueError.exception(
           value: style,
           expected: "a format style with data for this locale",
           context: "Localize.Number.Formatter.Short"
         )}
      else
        # The compact rules, and the standard (or currency) pattern a value
        # no rule applies to is written with: a number below 1000, NaN,
        # infinity, or a rule whose pattern is a bare "0". Read once here;
        # the selection read the formats again for each of those (#67).
        rules = %{
          compact: format_rules,
          standard: Map.get(formats, standard_or_currency(options))
        }

        abbreviate(number, rules, options)
      end
    end
  end

  # The mantissa, the pattern it is written with and the options it is
  # written under. An increment rounds the value, not the mantissa, as it
  # does in scientific notation, so it is applied before a rule divides. A
  # number with no compact rule, one below 1000, NaN, infinity or one whose
  # rule is a bare "0", takes the standard or the currency pattern, as ICU and
  # ECMA-402 write it. The plural form is chosen last, once the rounding has
  # settled which rule applies.
  defp abbreviate(number, rules, options) do
    nearest = nearest(number, options)

    case written(nearest, rules, options) do
      {:ok, _mantissa, "0", _options} -> written(nearest, %{rules | compact: []}, options)
      written -> written
    end
  end

  # A plural form of "0" is no compact form, whatever the others of its rule
  # are, and leaves the number undivided: Venetian has "0" for one thousand
  # and "0 mila" for two.
  defp written(number, rules, options) do
    {mantissa, patterns, digits} = Rounding.compact(number, rules.compact, options)

    options =
      %{options | round_nearest: 0}
      |> Rounding.put_places(digits, mantissa)
      |> maybe_set_minimum_grouping()

    with :ok <- Rounding.places_writable(digits, mantissa, number),
         {:ok, format} <- pluralize_format(mantissa, patterns || rules.standard, options) do
      format = with_grouping(format, rules.standard)
      {:ok, mantissa, format, %{options | format: format}}
    end
  end

  # TR35 formats what is left of the number "according to the normal decimal
  # pattern", with its grouping separators. A compact pattern shows only its
  # digits, and in some locales has enough of them to group: Galician writes
  # 12,345,678,901 with "00000 millóns", as "12 346 millóns".
  defp with_grouping(format, standard) when is_binary(format) and is_binary(standard) do
    if String.contains?(format, "0000") do
      [digits] = Regex.run(~r/[#0,]+/, standard)
      String.replace(format, ~r/0{4,}/, digits)
    else
      format
    end
  end

  defp with_grouping(format, _standard) do
    format
  end

  # The number as a `Decimal`, a float as its shortest decimal, rounded to its
  # increment. Every step after this is exact: 1234.565 divided by a thousand
  # as a float is 1.2345650000000001.
  defp nearest(number, options) do
    terms = Rounding.currency_terms(options.currency, options.currency_digits)

    number
    |> Rounding.to_decimal()
    |> Rounding.within_decimal_range()
    |> Rounding.nearest(options, terms)
  end

  # Compact notation groups only where at least two digits precede the
  # separator, the `min2` of ECMA-402's `useGrouping` and of TR35's
  # MessageFormat. That is one rule, and it accounts for two opposite-looking
  # results — German renders a compact 5000 as "5000" where the standard
  # format would give "5.000", while Bengali renders 50000 as "৫০,০০০" where
  # a compact format carrying no grouping at all would give "৫০০০০".
  # Expressed as `minimum_grouping_digits` it is simply 2, which
  # `minimum_group_size/2` then adds to the locale's primary group size.
  #
  # TR35's compact steps say otherwise of a number whose pattern is "0": it
  # takes "the normal formatting for the locale (such as the grouping
  # separators)", which for German's 5000 is "5.000". CLDR's own test data
  # (`common/testData/decimal`) has "5000", and it is followed (user,
  # 2026-10-06, `plans/tr35-audit.md`).
  defp maybe_set_minimum_grouping(%{minimum_grouping_digits: nil} = options) do
    %{options | minimum_grouping_digits: 2}
  end

  defp maybe_set_minimum_grouping(%{minimum_grouping_digits: 0} = options) do
    %{options | minimum_grouping_digits: 2}
  end

  defp maybe_set_minimum_grouping(options) do
    options
  end

  # Per TR35 (Compact Number Formats, step 8) the plural category is
  # determined from the mantissa *as it will be displayed*, after the numeric
  # precision settings are applied. Selecting on the unrounded mantissa while
  # rendering the rounded one produced grammatically impossible output such as
  # es "1 millones" for 1_050_000. The digits do not depend on the plural
  # form, so they are read with the pattern for `other`.
  defp pluralize_format(mantissa, %{other: [format, _zeros]} = plural_selectors, options)
       when map_size(plural_selectors) > 1 do
    with {:ok, displayed} <- Formatter.Decimal.displayed_number(mantissa, format, options) do
      [format, _number_of_zeros] = plural_form(displayed, mantissa, plural_selectors, options)
      {:ok, format}
    end
  end

  defp pluralize_format(_mantissa, %{other: [format, _zeros]}, _options) do
    {:ok, format}
  end

  defp pluralize_format(_mantissa, format, _options) do
    {:ok, format}
  end

  # An exact value's own form, such as `fr`'s "mille" for 1, comes before the
  # form for its plural category. TR35 has it for "the exact numeric values 0
  # and 1", so it is not the form for -1, "-1 millier".
  defp plural_form(displayed, mantissa, plural_selectors, options) do
    category = Formatter.Decimal.plural_category(displayed, options)

    exact_form(displayed, mantissa, plural_selectors) || Map.get(plural_selectors, category) ||
      plural_selectors.other
  end

  defp exact_form(_displayed, %Decimal{sign: -1}, _plural_selectors) do
    nil
  end

  defp exact_form(displayed, _mantissa, plural_selectors) do
    if Decimal.integer?(displayed) do
      Map.get(plural_selectors, Decimal.to_integer(displayed))
    end
  end

  defp standard_or_currency(options) do
    if options.currency do
      :currency
    else
      :standard
    end
  end
end
