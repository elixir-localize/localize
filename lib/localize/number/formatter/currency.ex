defmodule Localize.Number.Formatter.Currency do
  @moduledoc false

  # Formats a number in currency long form.
  #
  # This is different from standard currency formatting (which uses
  # a decimal format mask with a currency placeholder). Currency
  # long format combines the number with a localized, pluralized
  # currency display name.
  #
  # Example:
  #   Standard: "$123.00"
  #   Long:     "123.00 US dollars"

  alias Localize.Number.{Format, System}
  alias Localize.Number.Format.Options
  alias Localize.Number.Formatter

  # # to_string/3
  # Formats a number using currency long format.
  #
  # ### Arguments
  # * `number` is an integer, float, or Decimal.
  # * `style` is `:currency_long` or `:currency_long_with_symbol`.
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
       context: "Currency long formats only support number or Decimal arguments"
     )}
  end

  def to_string(number, :currency_long, options) do
    locale = options.locale

    with {:ok, number_system} <- System.system_name_from(options.number_system, locale),
         {:ok, formats} <- Format.formats_for(locale, number_system),
         {:ok, currency_long_formats} <- fetch_currency_long_formats(formats, :currency_long) do
      format_currency_long(number, currency_long_formats, options)
    end
  end

  def to_string(number, :currency_long_with_symbol, options) do
    # The long plural pattern ("{0} US dollars") is filled with the
    # symbol-formatted number ("$123.00") instead of the bare number.
    with {:ok, number_system} <- System.system_name_from(options.number_system, options.locale),
         {:ok, formats} <- Format.formats_for(options.locale, number_system),
         {:ok, currency_long_formats} <-
           fetch_currency_long_formats(formats, :currency_long_with_symbol) do
      format_long_with_symbol(number, formats, currency_long_formats, options)
    end
  end

  # # to_parts/3
  #
  # The parts sibling of `to_string/3`: the number decomposes through
  # `Formatter.Decimal.to_parts/3` and the pluralized currency name
  # becomes a `:currency` part, substituted into the same plural
  # pattern. The parts concatenate to the `to_string/3` result.
  @spec to_parts(number() | Decimal.t(), atom(), Options.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(number, _style, _options) when is_binary(number) do
    {:error,
     Localize.InvalidValueError.exception(
       value: number,
       expected: "a number (not a string)",
       context: "Currency long formats only support number or Decimal arguments"
     )}
  end

  def to_parts(number, :currency_long, options) do
    locale = options.locale

    with {:ok, number_system} <- System.system_name_from(options.number_system, locale),
         {:ok, formats} <- Format.formats_for(locale, number_system),
         {:ok, currency_long_formats} <- fetch_currency_long_formats(formats, :currency_long) do
      parts_currency_long(number, currency_long_formats, options)
    end
  end

  def to_parts(number, :currency_long_with_symbol, options) do
    with {:ok, number_system} <- System.system_name_from(options.number_system, options.locale),
         {:ok, formats} <- Format.formats_for(options.locale, number_system),
         {:ok, currency_long_formats} <-
           fetch_currency_long_formats(formats, :currency_long_with_symbol) do
      parts_long_with_symbol(number, formats, currency_long_formats, options)
    end
  end

  # Believed unreachable with current CLDR data — see the note in
  # `to_string/3`. Kept as a defensive guard.
  # The long plural patterns, which every CLDR plural set completes with
  # `:other`, the pattern `select_plural/2` falls back to. Every locale has
  # them for `latn`, and a numbering system without its own inherits those;
  # a set with no `:other` is data this formatter cannot use, and an error.
  defp fetch_currency_long_formats(formats, style) do
    case Map.get(formats, :currency_long) do
      %{other: _pattern} = currency_long_formats ->
        {:ok, currency_long_formats}

      _missing ->
        {:error,
         Localize.InvalidValueError.exception(
           value: style,
           expected: "a locale with currency_long formats",
           context: "Localize.Number.Formatter.Currency"
         )}
    end
  end

  defp parts_currency_long(number, formats, options) do
    with {:ok, format} <- standard_format(options) do
      long_parts(number, format, formats, options)
    end
  end

  defp parts_long_with_symbol(number, formats, currency_long_formats, options) do
    long_parts(number, currency_format(formats), currency_long_formats, options)
  end

  defp long_parts(number, format, currency_long_formats, options) do
    with {:ok, number_parts, displayed} <-
           Formatter.Decimal.to_parts_displayed(number, format, options) do
      category = Formatter.Decimal.plural_category(displayed, options)
      name = currency_display_name(category, options)
      plural_format = select_plural(category, currency_long_formats)
      {:ok, substitute_as_parts([number_parts, currency_part(name)], plural_format)}
    end
  end

  # # number_options/1
  #
  # The options that write only the number of a long format, which a range of
  # numbers is written with before it is named.
  @spec number_options(Options.t()) :: {:ok, Options.t()} | {:error, Exception.t()}
  def number_options(%{format: :currency_long} = options) do
    with {:ok, format} <- standard_format(options) do
      {:ok, %{options | format: format}}
    end
  end

  def number_options(%{format: :currency_long_with_symbol} = options) do
    with {:ok, number_system} <- System.system_name_from(options.number_system, options.locale),
         {:ok, formats} <- Format.formats_for(options.locale, number_system) do
      {:ok, %{options | format: currency_format(formats)}}
    end
  end

  # # named_parts/3
  #
  # The parts of a number, or of a range of them, with the currency's name
  # for a plural category.
  @spec named_parts([map()], atom(), Options.t()) :: {:ok, [map()]} | {:error, Exception.t()}
  def named_parts(number_parts, category, %{format: style} = options) do
    with {:ok, number_system} <- System.system_name_from(options.number_system, options.locale),
         {:ok, formats} <- Format.formats_for(options.locale, number_system),
         {:ok, currency_long_formats} <- fetch_currency_long_formats(formats, style) do
      name = currency_display_name(category, options)
      plural_format = select_plural(category, currency_long_formats)

      parts =
        [number_parts, currency_part(name)]
        |> substitute_as_parts(plural_format)
        |> Enum.map(&Map.put_new(&1, :source, :shared))

      {:ok, parts}
    end
  end

  defp currency_part("") do
    []
  end

  defp currency_part(name) do
    [%{type: :currency, value: name}]
  end

  defp substitute_as_parts(parts_lists, format) when is_list(format) do
    Localize.Substitution.substitute_parts(parts_lists, format)
  end

  defp substitute_as_parts(_parts_lists, format) when is_binary(format) do
    [%{type: :literal, value: format}]
  end

  # ── Private helpers ──────────────────────────────────────────

  defp format_currency_long(number, formats, options) do
    with {:ok, format} <- standard_format(options) do
      long_string(number, format, formats, options)
    end
  end

  defp format_long_with_symbol(number, formats, currency_long_formats, options) do
    long_string(number, currency_format(formats), currency_long_formats, options)
  end

  # The number is written by the decimal formatter with the currency's own
  # rounding terms, and its plural category is taken from the digits written,
  # as TR35's operands are: "1.00" (v=2) selects `other` ("1.00 US dollars")
  # and "1" selects `one` ("1 US dollar").
  defp long_string(number, format, currency_long_formats, options) do
    with {:ok, number_string, displayed} <-
           Formatter.Decimal.to_string_displayed(number, format, options) do
      category = Formatter.Decimal.plural_category(displayed, options)
      name = currency_display_name(category, options)
      plural_format = select_plural(category, currency_long_formats)
      result = substitute([number_string, name], plural_format)
      {:ok, :erlang.iolist_to_binary(result)}
    end
  end

  defp standard_format(options) do
    with {:ok, formats} <- Format.formats_for(options.locale, options.number_system) do
      {:ok, Map.get(formats, :standard) || "#,##0.###"}
    end
  end

  defp currency_format(formats) do
    Map.get(formats, :currency) || "¤#,##0.00"
  end

  # The `:count` field is `map() | nil` (see `t:Localize.Currency.t/0`).
  # Pluralized display names apply only when the plural-count map is
  # populated; otherwise fall back to the currency's base name. Without
  # the guard this first clause matched every `Currency` struct (the
  # field always exists), making the name fallback unreachable and
  # crashing `pluralize/3` when `count` was `nil`.
  # TR35's display name for a currency in a long format: the name for the
  # number's plural count, or for `other`, then the name with no count, and
  # with no name at all the currency code itself, as `ckb` has none for the
  # US dollar ("٣٫٠٠ USD").
  defp currency_display_name(category, %{currency: %Localize.Currency{} = currency}) do
    count_display_name(category, currency.count) || currency.name ||
      Kernel.to_string(currency.code)
  end

  defp currency_display_name(_category, _options) do
    ""
  end

  defp count_display_name(category, count) when is_map(count) and map_size(count) > 0 do
    select_plural(category, count)
  end

  defp count_display_name(_category, _count) do
    nil
  end

  defp select_plural(category, substitutions) do
    Map.get(substitutions, category) || Map.get(substitutions, :other)
  end

  # Substitution of [number_string, currency_string] into a format
  # like [0, " ", 1] where 0 = number and 1 = currency name
  defp substitute(values, format) when is_list(format) do
    Localize.Substitution.substitute(values, format)
  end

  defp substitute(_values, format) when is_binary(format) do
    [format]
  end
end
