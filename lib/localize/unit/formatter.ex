defmodule Localize.Unit.Formatter do
  @moduledoc false

  alias Localize.Number.Format.Options
  alias Localize.Utils.Helpers

  import Kernel, except: [to_string: 1]

  @number_format_options [
    :locale,
    :number_system,
    :use_grouping,
    :sign_display,
    :minimum_integer_digits,
    :trailing_zero_display,
    :rounding_priority,
    :fractional_digits,
    :min_fractional_digits,
    :max_fractional_digits,
    :min_significant_digits,
    :minimum_significant_digits,
    :max_significant_digits,
    :maximum_significant_digits,
    :round_nearest,
    :rounding_mode,
    :grammatical_case,
    :grammatical_gender,
    :currency
  ]

  # Formats a Localize.Unit struct into a localized string.
  #
  # The formatter:
  # 1. Loads unit format patterns from locale data
  # 2. Determines the plural form for the number
  # 3. Looks up the pattern (e.g., [0, " meters"])
  # 4. Formats the number using Localize.Number
  # 5. Substitutes the number into the pattern

  # # to_string/2
  # Formats a unit as a localized string.
  #
  # ### Arguments
  # * `unit` is a `Localize.Unit.t()` struct.
  # * `options` is a keyword list of options.
  #
  # ### Options
  # * `:locale` — locale identifier (default `:en`).
  # * `:format` — `:long`, `:short`, or `:narrow` (default `:long`).
  # * `:backend` — `:nif` or `:elixir` (default `:elixir`).
  #
  # ### Returns
  # * `{:ok, formatted_string}` or `{:error, exception}`.
  @spec to_string(Localize.Unit.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(%Localize.Unit{} = unit, options \\ []) do
    to_string(unit, options, nil)
  end

  # As `to_string/2`, with the number options already validated from
  # `options` by `number_options/1`, or `nil` to validate them here.
  @doc false
  @spec to_string(Localize.Unit.t(), Keyword.t(), Options.t() | nil) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(%Localize.Unit{} = unit, options, number_options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)

    case Localize.Backend.resolve(options) do
      :nif ->
        # `Localize.Nif.unit_format/4` takes the ICU option name
        # `:style`; translate the public `:format` option so both
        # backends honour the same width.
        with {:ok, locale_string} <- validated_locale_string(locale) do
          Localize.Nif.unit_format(unit.value, unit.name, locale_string, style: format)
        end

      :elixir ->
        with {:ok, language_tag} <- Localize.validate_locale(locale),
             {:ok, locale_units} <- units_source(language_tag, format) do
          format_unit(unit, locale_units, language_tag, options, number_options)
        end
    end
  end

  # # to_range_string/3
  #
  # Formats two units of the same kind as a localized range,
  # applying the unit pattern once per TR35: the numeric range is
  # substituted into the unit pattern for the range's plural
  # category (from the TR35 plural-range rules).
  @spec to_range_string(Localize.Unit.t(), Localize.Unit.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_range_string(unit_1, unit_2, options \\ [])

  def to_range_string(
        %Localize.Unit{name: name} = unit_1,
        %Localize.Unit{name: name} = unit_2,
        options
      ) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, format),
         {:ok, number_options} <- number_options(options),
         {:ok, tokens} <-
           range_pattern_tokens(
             locale_units,
             unit_1,
             unit_2,
             language_tag,
             number_options,
             options
           ),
         {:ok, range_string} <-
           Localize.Number.to_range_string(unit_1.value, unit_2.value, number_options) do
      result = Localize.Substitution.substitute(range_string, tokens)
      {:ok, result |> :erlang.iolist_to_binary() |> String.trim()}
    end
  end

  def to_range_string(%Localize.Unit{} = unit_1, %Localize.Unit{} = unit_2, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: {unit_1.name, unit_2.name},
       expected: "two units of the same kind",
       context: "Localize.Unit.to_range_string/3"
     )}
  end

  defp range_pattern_tokens(locale_units, unit_1, unit_2, language_tag, number_options, options) do
    unit_name = normalize_unit_name(unit_1.name)

    case find_unit_formats(locale_units, unit_name) do
      unit_formats when is_map(unit_formats) ->
        range_tokens(unit_formats, unit_1, unit_2, language_tag, number_options, options)

      _no_formats ->
        {:error, no_direct_pattern(unit_1.name, "Localize.Unit.to_range_string/3")}
    end
  end

  # The range's category comes from the categories of its two numbers, and
  # those, as for a single unit, from the numbers as they are displayed:
  # with no fraction digits 1.4–1.9 is "1–2".
  defp range_tokens(unit_formats, unit_1, unit_2, language_tag, number_options, options) do
    with {:ok, range_category} <-
           Localize.Number.PluralRule.Range.plural_rule_for(
             written_number(unit_1.value, number_options),
             written_number(unit_2.value, number_options),
             plural_locale(language_tag)
           ) do
      grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

      direct_tokens(
        pattern_tokens(resolve_pattern(unit_formats, grammatical_case, range_category)),
        unit_1.name,
        "Localize.Unit.to_range_string/3"
      )
    end
  end

  # Only a unit the locale writes a pattern for can be written at all; a
  # composed one is the caller's to fall back on.
  defp direct_tokens(tokens, _name, _context) when is_list(tokens) do
    {:ok, tokens}
  end

  defp direct_tokens(_no_pattern, name, context) do
    {:error, no_direct_pattern(name, context)}
  end

  defp no_direct_pattern(name, context) do
    Localize.InvalidValueError.exception(
      value: name,
      expected: "a unit with a direct CLDR pattern",
      context: context
    )
  end

  # # to_range_parts/3
  #
  # The parts sibling of `to_range_string/3`: the numeric range's
  # parts (with their `:start_range` / `:end_range` / `:shared`
  # sources) substituted into the unit pattern, whose text becomes
  # `:unit` and `:literal` parts with source `:shared` per ECMA-402
  # `formatRangeToParts` for unit style.
  @spec to_range_parts(Localize.Unit.t(), Localize.Unit.t(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t(), source: atom()}]} | {:error, Exception.t()}
  def to_range_parts(unit_1, unit_2, options \\ [])

  def to_range_parts(
        %Localize.Unit{name: name} = unit_1,
        %Localize.Unit{name: name} = unit_2,
        options
      ) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, format),
         {:ok, number_options} <- number_options(options),
         {:ok, tokens} <-
           range_pattern_tokens(
             locale_units,
             unit_1,
             unit_2,
             language_tag,
             number_options,
             options
           ),
         {:ok, range_parts} <-
           Localize.Number.to_range_parts(unit_1.value, unit_2.value, number_options) do
      parts =
        [range_parts]
        |> Localize.Substitution.substitute_parts(tokens, :unit)
        |> split_unit_whitespace()
        |> Enum.map(&Map.put_new(&1, :source, :shared))
        |> trim_edge_whitespace()

      {:ok, parts}
    end
  end

  def to_range_parts(%Localize.Unit{} = unit_1, %Localize.Unit{} = unit_2, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: {unit_1.name, unit_2.name},
       expected: "two units of the same kind",
       context: "Localize.Unit.to_range_parts/3"
     )}
  end

  # `to_range_string/3` trims outer whitespace from the substituted
  # result; drop the equivalent whitespace-only edge literals so the
  # parts concatenate to the same string.
  defp trim_edge_whitespace(parts) do
    parts
    |> drop_edge_whitespace()
    |> Enum.reverse()
    |> drop_edge_whitespace()
    |> Enum.reverse()
  end

  defp drop_edge_whitespace([%{type: :literal, value: value} | rest] = parts) do
    if String.trim(value) == "" do
      drop_edge_whitespace(rest)
    else
      parts
    end
  end

  defp drop_edge_whitespace(parts) do
    parts
  end

  # # to_parts/2
  #
  # Formats a unit into typed parts: the number's parts from
  # `Localize.Number.to_parts/2` plus the unit pattern text as
  # `:unit` parts, with surrounding whitespace tagged `:literal`,
  # matching ECMA-402 `formatToParts` for unit style.
  @spec to_parts(Localize.Unit.t(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(%Localize.Unit{} = unit, options \\ []) do
    to_parts(unit, options, nil)
  end

  # As `to_parts/2`, with the number options already validated from
  # `options` by `number_options/1`, or `nil` to validate them here.
  @doc false
  @spec to_parts(Localize.Unit.t(), Keyword.t(), Options.t() | nil) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(%Localize.Unit{value: value, name: name}, options, given_number_options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, format),
         {:ok, number_options} <- given_number_options(given_number_options, options),
         {:ok, number_parts, plural} <- written_parts(value, language_tag, number_options),
         {:ok, tokens} <- parts_pattern_tokens(locale_units, name, plural, language_tag, options) do
      parts =
        [number_parts]
        |> Localize.Substitution.substitute_parts(tokens, :unit)
        |> split_unit_whitespace()

      {:ok, parts}
    end
  end

  defp parts_pattern_tokens(locale_units, name, plural, language_tag, options) do
    unit_name = normalize_unit_name(name)

    case find_unit_formats(locale_units, unit_name) do
      unit_formats when is_map(unit_formats) ->
        parts_tokens(unit_formats, name, plural, language_tag, options)

      _no_formats ->
        {:error, no_direct_pattern(name, "Localize.Unit.to_parts/2")}
    end
  end

  defp parts_tokens(unit_formats, name, plural, language_tag, options) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    with {:ok, pattern} <-
           select_pattern(unit_formats, grammatical_case, plural, language_tag, options) do
      direct_tokens(pattern_tokens(pattern), name, "Localize.Unit.to_parts/2")
    end
  end

  # A CLDR unit pattern literal carries its spacing (" meters");
  # ECMA-402 tags the spacing as a separate :literal part.
  defp split_unit_whitespace(parts) do
    Enum.flat_map(parts, fn
      %{type: :unit, value: value} ->
        trimmed_leading = String.trim_leading(value)
        trimmed = String.trim_trailing(trimmed_leading)
        leading = binary_part(value, 0, byte_size(value) - byte_size(trimmed_leading))

        trailing =
          binary_part(
            trimmed_leading,
            byte_size(trimmed),
            byte_size(trimmed_leading) - byte_size(trimmed)
          )

        literal_part(leading) ++ unit_part(trimmed) ++ literal_part(trailing)

      part ->
        [part]
    end)
  end

  defp literal_part("") do
    []
  end

  defp literal_part(whitespace) do
    [%{type: :literal, value: whitespace}]
  end

  defp unit_part("") do
    []
  end

  defp unit_part(text) do
    [%{type: :unit, value: text}]
  end

  # ── Grammatical gender ─────────────────────────────────────

  # Resolves the grammatical gender of a simple unit: the CLDR
  # `gender` field when present, otherwise the inflection engine
  # (see `Localize.Unit.Inflection.gender/3`).
  def grammatical_gender(%Localize.Unit{name: name}, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, :long) do
      unit_name = normalize_unit_name(name)

      case find_unit_formats(locale_units, unit_name) do
        nil ->
          {:error,
           Localize.InvalidValueError.exception(
             value: name,
             expected: "a unit with a direct CLDR pattern",
             context: "Localize.Unit.grammatical_gender/2"
           )}

        unit_formats ->
          Localize.Unit.Inflection.gender(unit_formats, language_tag, unit_name)
      end
    end
  end

  # ── Data loading ───────────────────────────────────────────

  # Where a format reads its unit data: the locale and the style, from which
  # `units_item/2` reads each unit and compound pattern the format needs,
  # `[:units, style, category, unit]`, and nothing else.
  defp units_source(language_tag, style) when style in [:long, :short, :narrow] do
    {:ok, {language_tag, style}}
  end

  defp units_source(_language_tag, style) do
    {:error,
     Localize.InvalidValueError.exception(
       value: style,
       expected: "a valid unit style (:long, :short, :narrow)",
       context: "Localize.Unit.Formatter"
     )}
  end

  # The item at `[:units, style | keys]` in the locale's data, or nil where
  # the locale has none.
  defp units_item({language_tag, style}, keys) do
    case Localize.Locale.get(language_tag, [:units, style | keys]) do
      {:ok, item} -> item
      {:error, _exception} -> nil
    end
  end

  # A compound pattern is read as a unit of the `:compound` category is,
  # `[:units, style, :compound, :per]`.
  defp compound_item(locale_units, key, field) do
    case units_item(locale_units, [:compound, key]) do
      %{^field => tokens} when is_list(tokens) -> tokens
      _no_pattern -> nil
    end
  end

  # ── Unit formatting ────────────────────────────────────────

  defp format_unit(
         %Localize.Unit{value: value, parsed: parsed} = unit,
         locale_units,
         locale,
         options,
         number_options
       ) do
    case currency_unit_parts(parsed) do
      {:ok, currency_code, denominator_units} ->
        format_currency_unit(
          value,
          currency_code,
          denominator_units,
          locale_units,
          locale,
          options
        )

      :not_currency ->
        format_measure_unit(unit, locale_units, locale, options, number_options)
    end
  end

  defp format_measure_unit(
         %Localize.Unit{value: value, name: name, parsed: parsed},
         locale_units,
         locale,
         options,
         given_number_options
       ) do
    with {:ok, number_options} <- given_number_options(given_number_options, options) do
      case find_unit_formats(locale_units, normalize_unit_name(name)) do
        nil ->
          format_compound_or_fallback(
            value,
            name,
            parsed,
            locale_units,
            locale,
            number_options,
            options
          )

        unit_formats ->
          grammatical_case = Keyword.get(options, :grammatical_case, :nominative)
          # `:grammatical_gender` is accepted on the public API but only
          # meaningful for compound-unit patterns (`compound_unit_pattern`
          # keyed by gender). For simple units the gender of the unit
          # itself is fixed by CLDR data and the option has no effect —
          # same as cldr_units' simple-unit path.
          format_with_pattern(
            value,
            unit_formats,
            locale,
            grammatical_case,
            number_options,
            options
          )
      end
    end
  end

  defp currency_unit_parts({:unit, keyword}) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    case numerator do
      [{:single_unit, kw}] ->
        case Keyword.fetch!(kw, :base) do
          "curr-" <> code -> {:ok, code, denominator}
          _ -> :not_currency
        end

      _ ->
        :not_currency
    end
  end

  defp currency_unit_parts(_) do
    :not_currency
  end

  defp format_currency_unit(
         value,
         currency_code,
         denominator_units,
         locale_units,
         locale,
         options
       ) do
    # `currency_code` arrives upper-cased and validated by
    # `Localize.Unit.validate_currency_codes/1` before parsing reaches
    # the formatter, so the atom is guaranteed to exist. Use
    # `existing_atom/1` defensively to keep this private function
    # DOS-safe against any future caller that bypasses validation.
    case Helpers.existing_atom(currency_code) do
      nil ->
        {:error, Localize.UnknownCurrencyError.exception(currency: currency_code)}

      currency_atom ->
        format_currency_unit_with_atom(
          value,
          currency_atom,
          denominator_units,
          locale_units,
          locale,
          options
        )
    end
  end

  defp format_currency_unit_with_atom(
         value,
         currency_atom,
         denominator_units,
         locale_units,
         locale,
         options
       ) do
    # A currency unit writes its amount with the currency's own options, so
    # it is validated here and not by `format_measure_unit/4`.
    currency_options =
      options
      |> Keyword.merge(currency: currency_atom, locale: locale)
      |> Keyword.take(@number_format_options)

    with {:ok, currency_string} <- Localize.Number.to_string(value, currency_options) do
      case extract_denominator_parts(denominator_units) do
        {nil, nil} ->
          {:ok, currency_string}

        {count, denominator_base} ->
          format_per_denominator(
            currency_string,
            count,
            denominator_base,
            locale_units,
            value,
            locale
          )
      end
    end
  end

  # Composes a formatted numerator string ("$2.00", "2 feet") with the
  # denominator's per-unit pattern ("{0} per second"). Shared by the
  # currency-unit path and pattern-less per-compounds like "foot-per-second".
  defp format_per_denominator(numerator_string, count, names, locale_units, _value, _locale)
       when is_list(names) do
    nouns = product_nouns(names, locale_units)
    compose_per_compound(numerator_string, count, Enum.join(names, "-"), nouns, locale_units)
  end

  defp format_per_denominator(
         numerator_string,
         count,
         denominator_base,
         locale_units,
         value,
         locale
       ) do
    denominator_name = normalize_unit_name(denominator_base)
    pattern = find_per_unit_pattern(locale_units, denominator_name, value, locale)
    nouns = denominator_nouns(locale_units, denominator_name)

    # A precomposed `per_unit_pattern` states "per one X" (TR35), so it
    # cannot carry a denominator count: "{0}/d" has nowhere to put the
    # "30" of "per-30-day". When the denominator has a constant, compose
    # the counted denominator through the locale's `compound.per`
    # pattern instead, exactly as a denominator with no per-pattern does.
    if is_nil(pattern) or not is_nil(count) do
      compose_per_compound(numerator_string, count, denominator_base, nouns, locale_units)
    else
      format_per_unit(numerator_string, pattern)
    end
  end

  # Composes a per-compound that has no precomposed `per_unit_pattern`
  # for its denominator. Combines the formatted numerator with the
  # localized denominator noun using the locale's `compound.per` pattern
  # (`{0} per {1}`, `{0} par {1}`, `{0} na {1}`, …). Per the CLDR "per"
  # derivation the denominator is singular nominative, unless a
  # denominator constant (as in "liter-per-100-kilometer") makes it a
  # counted plural. Falls back to a bare "per" only when the locale has
  # no `compound.per` pattern at all.
  defp compose_per_compound(numerator_string, count, denominator_base, nouns, locale_units) do
    denominator = per_denominator_display(count, nouns, denominator_base)

    case per_compound_pattern_tokens(locale_units) do
      nil ->
        {:ok, "#{numerator_string} per #{denominator}"}

      per_tokens ->
        {:ok, apply_compound_pattern(numerator_string, denominator, per_tokens)}
    end
  end

  # The singular and plural nouns of a denominator that is a product of
  # units, each unit's singular noun joined by the locale's
  # `compound.times` pattern, the last made plural for the plural noun:
  # "kilogram-kelvin" in English.
  defp product_nouns(names, locale_units) do
    nouns = Enum.map(names, &unit_nouns(&1, locale_units))
    {leading, [{last_singular, last_plural}]} = Enum.split(nouns, -1)
    singulars = Enum.map(leading, &elem(&1, 0))

    {join_times(singulars ++ [last_singular], locale_units),
     join_times(singulars ++ [last_plural], locale_units)}
  end

  defp unit_nouns(name, locale_units) do
    case denominator_nouns(locale_units, normalize_unit_name(name)) do
      {singular, plural} ->
        {singular, plural}

      nil ->
        noun = String.replace(name, "-", " ")
        {noun, noun}
    end
  end

  defp join_times(nouns, locale_units) do
    case times_pattern_tokens(locale_units) do
      tokens when is_list(tokens) -> combine_times_nouns(nouns, tokens)
      _no_times_pattern -> Enum.join(nouns, " ")
    end
  end

  defp per_denominator_display(count, nouns, denominator_base) do
    fallback_noun = String.replace(denominator_base, "-", " ")

    case {count, nouns} do
      {nil, {singular, _plural}} -> singular
      {nil, nil} -> fallback_noun
      {count, {_singular, plural}} -> "#{count} #{plural}"
      {count, nil} -> "#{count} #{fallback_noun}"
    end
  end

  defp per_compound_pattern_tokens(locale_units) do
    compound_item(locale_units, :per, :compound_unit_pattern)
  end

  # Substitutes the formatted numerator into the denominator's
  # precomposed `per_unit_pattern` ("{0} per second", "{0}/d"). Only
  # reached for an uncounted denominator — a counted one is composed
  # through `compose_per_compound/5` instead.
  defp format_per_unit(numerator_string, pattern) do
    per_string =
      numerator_string
      |> Localize.Substitution.substitute(pattern)
      |> :erlang.iolist_to_binary()
      |> String.trim()

    {:ok, per_string}
  end

  # Extracts the singular and plural nouns for the denominator unit
  # from its CLDR nominative plural patterns, e.g. {"kilometer",
  # "kilometers"} for :kilometer in "en". Locales without a plural
  # distinction (zh, ja) carry only an `:other` form, which is reused
  # for the singular. Returns nil when the unit has no nominative
  # `:other` form in the locale data.
  defp denominator_nouns(locale_units, denominator_name) do
    case find_unit_formats(locale_units, denominator_name) do
      %{nominative: %{other: other_pattern} = nominative} ->
        nominative_nouns(nominative, pattern_noun(other_pattern))

      _no_nominative_other ->
        nil
    end
  end

  defp nominative_nouns(nominative, plural) when is_binary(plural) do
    {pattern_noun(Map.get(nominative, :one)) || plural, plural}
  end

  defp nominative_nouns(_nominative, _no_plural_noun) do
    nil
  end

  defp pattern_noun(pattern) when is_list(pattern) do
    noun =
      pattern
      |> Enum.filter(&is_binary/1)
      |> Enum.join()
      |> String.trim()

    if noun == "" do
      nil
    else
      noun
    end
  end

  defp pattern_noun(_pattern) do
    nil
  end

  defp extract_denominator_parts([]) do
    {nil, nil}
  end

  # The denominator's constant and its unit: the unit's name when it has
  # one, or the list of names when it is a product, as `kilogram-kelvin`
  # is in `joule-per-kilogram-kelvin`.
  defp extract_denominator_parts(units) do
    constant =
      Enum.find_value(units, fn
        {:constant, value} -> value
        _ -> nil
      end)

    names = for {:single_unit, keyword} <- units, do: denominator_unit_name(keyword)

    {constant, denominator_base(names)}
  end

  defp denominator_base([]) do
    nil
  end

  defp denominator_base([name]) do
    name
  end

  defp denominator_base(names) do
    names
  end

  # Builds the full unit name for a denominator single unit, including
  # the SI prefix (kilo + meter → "kilometer") and the power
  # (square + kilometer → "square-kilometer"), so CLDR data lookups
  # resolve the actual unit rather than only its base.
  defp denominator_unit_name(keyword) do
    base = Keyword.fetch!(keyword, :base)
    prefix = Keyword.get(keyword, :prefix)
    power = Keyword.get(keyword, :power)

    prefixed =
      if prefix do
        "#{prefix}#{base}"
      else
        base
      end

    if power do
      "#{power}-#{prefixed}"
    else
      prefixed
    end
  end

  defp find_per_unit_pattern(locale_units, denominator_name, _value, _locale) do
    per_unit_pattern =
      case direct_unit_formats(locale_units, denominator_name) do
        %{per_unit_pattern: pattern} -> pattern
        _no_per_unit_pattern -> nil
      end

    case per_unit_pattern do
      [position, pattern_str] when is_integer(position) ->
        unit_pattern_to_tokens(position, pattern_str)

      tokens when is_list(tokens) ->
        tokens

      _ ->
        nil
    end
  end

  defp format_with_pattern(nil, unit_formats, _locale, _case, _number_options, _options) do
    # No value — return display name
    {:ok, Map.get(unit_formats, :display_name, "")}
  end

  defp format_with_pattern(value, unit_formats, locale, grammatical_case, number_options, options)
       when is_list(value) do
    # Mixed units — not yet supported, format the first value
    format_with_pattern(
      hd(value),
      unit_formats,
      locale,
      grammatical_case,
      number_options,
      options
    )
  end

  # CLDR unit pattern resolution: grammatical-case, plural-form, and
  # pattern-shape fallbacks each contribute a branch.
  defp format_with_pattern(value, unit_formats, locale, grammatical_case, number_options, options) do
    {written, plural} =
      written_plural(value, plural_locale(locale), number_options)

    case select_pattern(unit_formats, grammatical_case, plural, locale, options) do
      {:error, _reason} = error -> error
      {:ok, pattern} -> format_selected_pattern(pattern, written, unit_formats, number_options)
    end
  end

  defp format_selected_pattern(pattern, written, unit_formats, number_options) do
    case pattern do
      [position, pattern_str] when is_integer(position) and is_binary(pattern_str) ->
        with {:ok, number_str} <- number_string(written, number_options) do
          # Build a Substitution-compatible token list from position + pattern
          tokens = unit_pattern_to_tokens(position, pattern_str)
          result = Localize.Substitution.substitute(number_str, tokens)
          {:ok, result |> :erlang.iolist_to_binary() |> String.trim()}
        end

      tokens when is_list(tokens) ->
        # Substitution-format pattern like ["華氏 ", 0, " 度"]
        with {:ok, number_str} <- number_string(written, number_options) do
          result = Localize.Substitution.substitute(number_str, tokens)
          {:ok, result |> :erlang.iolist_to_binary() |> String.trim()}
        end

      nil ->
        format_fallback(written, Map.get(unit_formats, :display_name, ""), number_options)

      other when is_binary(other) ->
        with {:ok, number_str} <- number_string(written, number_options) do
          {:ok, "#{number_str} #{other}"}
        end
    end
  end

  # The engine fallback (`:inflect` option) synthesizes a pattern only
  # when the requested case is absent from the CLDR data; otherwise the
  # normal resolve path applies.
  defp select_pattern(unit_formats, grammatical_case, plural, locale, options) do
    case Localize.Unit.Inflection.maybe_inflect_pattern(
           unit_formats,
           grammatical_case,
           plural,
           locale,
           options
         ) do
      {:ok, pattern} -> {:ok, pattern}
      :no_inflection -> {:ok, resolve_pattern(unit_formats, grammatical_case, plural)}
      {:error, _reason} = error -> error
    end
  end

  # Resolves the CLDR pattern for a grammatical case and plural
  # category, with nominative and :other fallbacks per CLDR.
  defp resolve_pattern(unit_formats, grammatical_case, plural) do
    case_forms =
      Map.get(unit_formats, grammatical_case) ||
        Map.get(unit_formats, :nominative) ||
        Map.get(unit_formats, :other)

    cond do
      is_map(case_forms) -> Map.get(case_forms, plural) || Map.get(case_forms, :other)
      is_list(case_forms) -> case_forms
      true -> nil
    end
  end

  # Normalizes any CLDR unit pattern shape to a Substitution token
  # list, or nil when there is no pattern.
  defp pattern_tokens([position, pattern_str])
       when is_integer(position) and is_binary(pattern_str) do
    unit_pattern_to_tokens(position, pattern_str)
  end

  defp pattern_tokens(tokens) when is_list(tokens) do
    tokens
  end

  defp pattern_tokens(pattern) when is_binary(pattern) do
    [0, " " <> pattern]
  end

  defp pattern_tokens(_other) do
    nil
  end

  # Converts the CLDR unit pattern [position, suffix] into a
  # Localize.Substitution-compatible token list.
  defp unit_pattern_to_tokens(0, pattern_str) do
    [0, pattern_str]
  end

  defp unit_pattern_to_tokens(1, pattern_str) do
    [pattern_str, 0]
  end

  defp unit_pattern_to_tokens(_, pattern_str) do
    [0, pattern_str]
  end

  # ── Number formatting ──────────────────────────────────────

  # A unit format validates its number options once, with `number_options/2`,
  # and writes the number and chooses its plural category from that one
  # struct.
  defp format_number(value, %Options{} = number_options) do
    Localize.Number.to_string(value, number_options)
  end

  # The number options of a unit format, validated once. The struct serves
  # any value: each format chooses its sign pattern from the number it writes.
  @doc false
  @spec number_options(Keyword.t()) :: {:ok, Options.t()} | {:error, Exception.t()}
  def number_options(options) do
    Options.validate_options(0, Keyword.take(options, @number_format_options))
  end

  # The number options a caller validated already, or else these options
  # validated now.
  defp given_number_options(%Options{} = number_options, _options) do
    {:ok, number_options}
  end

  defp given_number_options(nil, options) do
    number_options(options)
  end

  # ── Plural form resolution ────────────────────────────────

  # TR35 defines the plural operands over the *source number* — "the visual
  # appearance of the digits of the result" — so the category follows what the
  # reader ends up seeing, not what was passed in. Under the default pattern
  # the float 1.0 renders as "1" (v=0, :one in English), while the integer 1
  # with `fractional_digits: 2` renders as "1.00" (v=2, :other). Selecting on
  # the input value gets both of those backwards, in opposite directions.
  #
  # The displayed digits are what carry the v, w, f and t operands, including
  # any rounding, significant digits or `:round_nearest` increment: under
  # `hr`, 0.0045 displays as "0,004" (`:few`), not 0.005 (`:other`).
  # A unit's number written once with its options, and the plural category
  # its digits choose: `{written, category}`. TR35 takes the plural operands
  # from the number as it is displayed, so writing it and choosing the
  # category share one rounding. `written` is `{:ok, string}`, an error, or
  # `{:unwritten, value}` for a value that is no number (`nil`), whose
  # category is `other` and which is written, or not, where it is used.
  defp written_plural(value, locale, %Options{} = number_options)
       when is_number(value) or is_struct(value, Decimal) do
    case Localize.Number.to_string_with_source(value, number_options) do
      {:ok, string, source} -> {{:ok, string}, plural_category(source, locale)}
      {:error, _exception} = error -> {error, :other}
    end
  end

  defp written_plural(value, _locale, %Options{}) do
    {{:unwritten, value}, :other}
  end

  # A unit's number written as parts once, with the plural category its
  # digits choose.
  defp written_parts(value, language_tag, %Options{} = number_options) do
    with {:ok, parts, source} <- Localize.Number.to_parts_with_source(value, number_options) do
      {:ok, parts, plural_category(source, plural_locale(language_tag))}
    end
  end

  # The locale whose plural rules choose a unit pattern: the locale whose
  # data the patterns are, since they are written in its language. That is
  # the validated tag itself unless its data came from another locale, such
  # as `fr` serving `fr-CA` in an application configured for `fr` alone;
  # only then is that locale validated.
  defp plural_locale(%Localize.LanguageTag{resolved_locale_id: locale_id} = language_tag) do
    case Localize.Locale.data_locale_id(language_tag) do
      ^locale_id -> language_tag
      data_locale_id -> validated_or_id(data_locale_id)
    end
  end

  defp plural_locale(locale) do
    Localize.Locale.data_locale_id(locale)
  end

  defp validated_or_id(locale_id) do
    case Localize.validate_locale(locale_id) do
      {:ok, language_tag} -> language_tag
      {:error, _exception} -> locale_id
    end
  end

  defp plural_category(source, locale) do
    Localize.Number.PluralRule.Cardinal.plural_rule(source, locale)
  end

  defp number_string({:unwritten, value}, number_options) do
    format_number(value, number_options)
  end

  defp number_string(written, _number_options) do
    written
  end

  # The number a unit's value is displayed as with the options, without its
  # sign.
  @doc false
  @spec written_number(number() | Decimal.t(), Keyword.t() | Options.t()) ::
          number() | Decimal.t()
  def written_number(value, %Options{} = number_options) do
    Localize.Number.source_number(value, number_options)
  end

  def written_number(value, options) do
    Localize.Number.source_number(value, Keyword.take(options, @number_format_options))
  end

  # ── Unit name resolution ───────────────────────────────────

  # A unit root names by an alias (`foodcalorie` is `kilocalorie`, `dot`
  # is `pixel`) takes whatever the locale leaves out of it, a display
  # name marked `↑↑↑` or the whole entry, from the unit the alias names
  # in the same locale and length, as TR35's inheritance resolves it.
  defp find_unit_formats(locale_units, unit_name) do
    own = own_unit_formats(locale_units, unit_name)

    case Map.fetch(Localize.Unit.Data.display_aliases(), unit_name) do
      {:ok, target_name} -> with_alias_formats(own, own_unit_formats(locale_units, target_name))
      :error -> own
    end
  end

  defp with_alias_formats(own, nil) do
    own
  end

  defp with_alias_formats(nil, target) do
    target
  end

  defp with_alias_formats(%{} = own, %{} = target) do
    Map.merge(target, own, fn _key, target_value, own_value ->
      with_alias_formats(own_value, target_value)
    end)
  end

  defp with_alias_formats(own, _target) do
    own
  end

  defp own_unit_formats(locale_units, unit_name) do
    direct = direct_unit_formats(locale_units, unit_name)

    if formattable_unit_formats?(direct) do
      direct
    else
      # A metadata-only entry (some locales carry a bare
      # `%{gender: ...}` for units like "day-person" with no patterns of
      # their own) counts as a miss, so the suffix fallback can resolve
      # the base unit's display.
      suffixed_unit_formats(locale_units, unit_name) || direct
    end
  end

  # A unit-formats map is usable only if it carries a `:display_name` or
  # at least one grammatical-case pattern map (`:nominative`, …); a
  # gender-only entry has neither.
  defp formattable_unit_formats?(%{} = formats) do
    Map.has_key?(formats, :display_name) or Enum.any?(Map.values(formats), &is_map/1)
  end

  defp formattable_unit_formats?(_other) do
    false
  end

  # A unit's own display data, read under the category CLDR files it in. A
  # name that is not a CLDR unit (a prefixed or compound unit) has none and
  # is not read.
  defp direct_unit_formats(locale_units, unit_name) do
    case Localize.Unit.Data.unit_category(unit_name) do
      {category, unit} -> units_item(locale_units, [category, unit])
      nil -> nil
    end
  end

  # CLDR marks components such as "person" as unit-id suffixes
  # (`unitIdComponent type="suffix"`). Units like "year-person"
  # (person-years) carry no display data of their own in some locales and
  # are shown as their base unit ("year" → "years"): TR35 has such units
  # "provided simply because they have different names in some languages",
  # so where a language has no other name the base unit's is the name
  # (user, 2026-10-06, `plans/tr35-audit.md`). When a direct
  # lookup misses, strip a trailing recognized suffix component and retry
  # against the base unit — which only resolves when that base is itself
  # a real unit, so it is a no-op for identifiers without display data.
  defp suffixed_unit_formats(locale_units, unit_name) do
    case strip_suffix_component(unit_name) do
      nil -> nil
      base_name -> direct_unit_formats(locale_units, base_name)
    end
  end

  defp strip_suffix_component(unit_name) do
    Enum.find_value(Localize.Unit.Data.suffix_components(), fn suffix ->
      suffixed = "_" <> suffix

      if unit_name != suffixed and String.ends_with?(unit_name, suffixed) do
        String.replace_suffix(unit_name, suffixed, "")
      end
    end)
  end

  defp normalize_unit_name(name) when is_binary(name) do
    name
    |> String.replace("-", "_")
    |> String.downcase()
  end

  defp normalize_unit_name(name) when is_atom(name) do
    Atom.to_string(name)
  end

  # ── Compound per-unit formatting ───────────────────────────
  #
  # CLDR has direct patterns only for a small set of per-compounds
  # (e.g. "meter-per-second"). When a per-compound has no direct
  # pattern (e.g. "foot-per-second"), compose the formatted numerator
  # ("2 feet") with the denominator's per-unit pattern ("{0} per
  # second"), the same composition the currency-unit path uses.

  defp format_compound_or_fallback(
         value,
         name,
         parsed,
         locale_units,
         locale,
         number_options,
         options
       ) do
    case compound_per_formats(parsed, locale_units) do
      {:ok, numerator_formats, denominator_units} ->
        format_compound_per_unit(
          value,
          numerator_formats,
          denominator_units,
          locale_units,
          locale,
          number_options,
          options
        )

      _not_a_per_compound ->
        format_times_or_fallback(
          value,
          name,
          parsed,
          locale_units,
          locale,
          number_options,
          options
        )
    end
  end

  # The locale's pattern for each half of a per-unit compound.
  defp compound_per_formats(parsed, locale_units) do
    with {:ok, numerator_name, denominator_units} <- compound_per_parts(parsed),
         numerator_formats when not is_nil(numerator_formats) <-
           find_unit_formats(locale_units, normalize_unit_name(numerator_name)),
         {_count, denominator_base} when not is_nil(denominator_base) <-
           extract_denominator_parts(denominator_units) do
      {:ok, numerator_formats, denominator_units}
    end
  end

  # A "times" compound is a product of two or more single units with no
  # denominator (e.g. "tonne-kilometer"). CLDR has direct patterns only
  # for a subset (e.g. "newton-meter"); the rest are composed at runtime
  # from the component nouns and the locale's `compound.times` pattern.
  # When composition is not possible (a component has no locale pattern,
  # or the times pattern is absent) fall back to the custom-unit / raw
  # path so nothing regresses to an error.
  defp format_times_or_fallback(
         value,
         name,
         parsed,
         locale_units,
         locale,
         number_options,
         options
       ) do
    case times_compound(value, parsed, locale_units, locale, number_options, options) do
      {:ok, string} ->
        {:ok, string}

      _not_a_times_compound ->
        format_prefixed_or_fallback(
          value,
          name,
          parsed,
          locale_units,
          locale,
          number_options,
          options
        )
    end
  end

  defp times_compound(value, parsed, locale_units, locale, number_options, options) do
    with {:ok, single_units} <- compound_times_parts(parsed) do
      format_times_compound(value, single_units, locale_units, locale, number_options, options)
    end
  end

  # An SI-prefixed unit with no precomposed CLDR pattern of its own
  # ("megajoule") composes its display from the prefix pattern and the
  # base unit's noun ("mega" + "joules" → "megajoules", "M" + "J" → "MJ"),
  # per the CLDR `si_prefix` step of `patternTimes`. Prefixed units that
  # do have their own pattern ("kilojoule", "milligram") never reach here.
  defp format_prefixed_or_fallback(
         value,
         name,
         parsed,
         locale_units,
         locale,
         number_options,
         options
       ) do
    case prefixed_unit(value, parsed, locale_units, locale, number_options, options) do
      {:ok, string} -> {:ok, string}
      _not_prefixed -> format_custom_or_fallback(value, name, locale, number_options, options)
    end
  end

  defp prefixed_unit(value, parsed, locale_units, locale, number_options, options) do
    with {:ok, prefix, base} <- prefixed_single_unit(parsed) do
      format_prefixed_unit(value, prefix, base, locale_units, locale, number_options, options)
    end
  end

  # Extracts the `{prefix, base}` of a single prefixed unit with no power
  # and no denominator ("megajoule"); anything else is `:not_prefixed`.
  defp prefixed_single_unit({:unit, keyword}) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    case {numerator, denominator} do
      {[{:single_unit, single}], []} ->
        prefix = Keyword.get(single, :prefix)
        power = Keyword.get(single, :power)
        base = Keyword.get(single, :base)

        if not is_nil(prefix) and is_nil(power) and is_binary(base) do
          {:ok, prefix, base}
        else
          :not_prefixed
        end

      _ ->
        :not_prefixed
    end
  end

  defp prefixed_single_unit(_parsed) do
    :not_prefixed
  end

  defp format_prefixed_unit(value, prefix, base, locale_units, locale, number_options, options) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    {written, count_plural} =
      written_plural(value, plural_locale(locale), number_options)

    composed =
      with prefix_tokens when is_list(prefix_tokens) <-
             si_prefix_pattern_tokens(locale_units, prefix),
           base_formats when not is_nil(base_formats) <-
             find_unit_formats(locale_units, normalize_unit_name(base)),
           base_pattern when is_list(base_pattern) <-
             resolve_pattern(base_formats, grammatical_case, count_plural),
           base_noun when is_binary(base_noun) <- pattern_noun(base_pattern) do
        style = Keyword.get(options, :format, :long)
        prefixed_noun = apply_prefix_pattern(prefix_tokens, base_noun, style)

        final_tokens =
          splice_combined_noun(pattern_tokens(base_pattern), base_noun, prefixed_noun)

        substituted(written, final_tokens, number_options)
      end

    composed_or_error(composed)
  end

  # A component the locale names no pattern for leaves nothing to compose.
  defp composed_or_error({:ok, _string} = ok) do
    ok
  end

  defp composed_or_error({:error, _exception} = error) do
    error
  end

  defp composed_or_error(_uncomposable) do
    :error
  end

  defp substituted(written, final_tokens, number_options) do
    with {:ok, number_str} <- number_string(written, number_options) do
      result = Localize.Substitution.substitute(number_str, final_tokens)
      {:ok, result |> :erlang.iolist_to_binary() |> String.trim()}
    end
  end

  # Prepends the SI prefix to the base noun using the prefix's
  # single-placeholder pattern (`["M", 0]` → "M" <> noun). Applies CLDR
  # `combineLowercasing`: for the long form with a space-free prefix, the
  # base noun is lowercased so a capitalising language composes correctly
  # ("Mega" + "Joule" → "Megajoule", not "MegaJoule").
  defp apply_prefix_pattern(prefix_tokens, noun, style) do
    prefix_literal = prefix_tokens |> Enum.filter(&is_binary/1) |> Enum.join()

    noun =
      if style == :long and prefix_literal != "" and not String.contains?(prefix_literal, " ") do
        String.downcase(noun)
      else
        noun
      end

    Enum.map_join(prefix_tokens, "", fn
      0 -> noun
      literal when is_binary(literal) -> literal
      _other -> ""
    end)
  end

  defp si_prefix_pattern_tokens(locale_units, prefix) do
    case si_prefix_compound_key(prefix) do
      key when is_binary(key) -> prefix_pattern_tokens(locale_units, key)
      _no_power_of_ten -> nil
    end
  end

  defp prefix_pattern_tokens(locale_units, key) do
    compound_item(locale_units, safe_to_atom(key), :unit_prefix_pattern)
  end

  # Maps an SI prefix atom (`:mega`, `:nano`) to the CLDR `compound` key
  # that holds its `unit_prefix_pattern` — the power of ten with a leading
  # `_` for negative exponents (`10p6` for mega, `10p_9` for nano). Binary
  # prefixes (kibi, mebi) have no `power10` and are left uncomposed.
  defp si_prefix_compound_key(prefix) do
    prefix_string = Atom.to_string(prefix)

    Enum.find_value(Localize.Unit.Data.si_prefix_data(), fn
      %{type: ^prefix_string, power10: "-" <> magnitude} -> "10p_" <> magnitude
      %{type: ^prefix_string, power10: power10} when power10 != "" -> "10p" <> power10
      _other -> nil
    end)
  end

  defp format_compound_per_unit(
         value,
         numerator_formats,
         denominator_units,
         locale_units,
         locale,
         number_options,
         options
       ) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    with {:ok, numerator_string} <-
           format_with_pattern(
             value,
             numerator_formats,
             locale,
             grammatical_case,
             number_options,
             options
           ) do
      {count, denominator_base} = extract_denominator_parts(denominator_units)

      format_per_denominator(
        numerator_string,
        count,
        denominator_base,
        locale_units,
        value,
        locale
      )
    end
  end

  # Extracts the single numerator unit name and the denominator units
  # from a parsed per-compound. Returns `:not_compound` for anything
  # other than a single-unit numerator with a non-empty denominator.
  defp compound_per_parts({:unit, keyword}) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    case {numerator, denominator} do
      {[{:single_unit, kw}], [_ | _]} ->
        {:ok, denominator_unit_name(kw), denominator}

      _ ->
        :not_compound
    end
  end

  defp compound_per_parts(_parsed) do
    :not_compound
  end

  # ── Compound times-unit formatting ─────────────────────────
  #
  # Composes the localized name of a product unit ("tonne-kilometer")
  # per the CLDR algorithm (TR35 "Compound Units", `patternTimes`):
  # each component is formatted to its noun in the grammatically-derived
  # plural/case, and the nouns are joined with the locale's
  # `compound.times` pattern. The count is carried by the trailing
  # component (and, in French, by every component); the number is then
  # placed using the leading component's own pattern so its position and
  # spacing match a simple unit in that locale.

  # Extracts the product's single units, or `:not_compound` for anything
  # that is not a two-or-more single-unit numerator with an empty
  # denominator (a `:constant` factor, or a per-compound, is excluded).
  defp compound_times_parts({:unit, keyword}) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    case {numerator, denominator} do
      {[_, _ | _] = single_units, []} ->
        if Enum.all?(single_units, &match?({:single_unit, _keyword}, &1)) do
          {:ok, single_units}
        else
          :not_compound
        end

      _ ->
        :not_compound
    end
  end

  defp compound_times_parts(_parsed) do
    :not_compound
  end

  defp format_times_compound(value, single_units, locale_units, locale, number_options, options) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    {written, count_plural} =
      written_plural(value, plural_locale(locale), number_options)

    # CLDR derives each component's plural and case from the compound as a
    # whole (grammaticalFeatures.xml `deriveComponent structure="times"`):
    # value0 governs every component but the last, value1 the last, and a
    # `:compound` derivation means "carry the compound's own category". The
    # root default renders leading components singular so the trailing one
    # carries the count ("5 newton-meters"); French pluralizes every
    # component ("5 tonnes-kilomètres"). The table is loaded from CLDR data.
    {{plural0, plural1}, {case0, case1}} = times_derivations(locale)

    leading_plural = resolve_derived_category(plural0, count_plural)
    leading_case = resolve_derived_category(case0, grammatical_case)
    trailing_plural = resolve_derived_category(plural1, count_plural)
    trailing_case = resolve_derived_category(case1, grammatical_case)

    {leading_units, [trailing_unit]} = Enum.split(single_units, -1)

    specs =
      Enum.map(leading_units, &{&1, leading_case, leading_plural}) ++
        [{trailing_unit, trailing_case, trailing_plural}]

    composed =
      with times_tokens when is_list(times_tokens) <- times_pattern_tokens(locale_units),
           {:ok, [leading_pattern | _] = patterns} <-
             resolve_times_components(specs, locale_units),
           nouns when is_list(nouns) <- every_noun(patterns) do
        combined_noun = combine_times_nouns(nouns, times_tokens)

        final_tokens =
          splice_combined_noun(pattern_tokens(leading_pattern), hd(nouns), combined_noun)

        substituted(written, final_tokens, number_options)
      end

    composed_or_error(composed)
  end

  # `nil` unless every component's pattern names a noun.
  defp every_noun(patterns) do
    nouns = Enum.map(patterns, &pattern_noun/1)

    if Enum.all?(nouns, &is_binary/1) do
      nouns
    end
  end

  # Resolves each `{single_unit, case, plural}` spec to its CLDR pattern,
  # or `:error` if any component has no pattern in the locale (an exotic
  # component the composed path cannot name).
  defp resolve_times_components(specs, locale_units) do
    patterns =
      Enum.map(specs, fn {{:single_unit, keyword}, grammatical_case, plural} ->
        unit_name = normalize_unit_name(denominator_unit_name(keyword))

        case find_unit_formats(locale_units, unit_name) do
          nil -> nil
          formats -> resolve_pattern(formats, grammatical_case, plural)
        end
      end)

    if Enum.all?(patterns, &is_list/1) do
      {:ok, patterns}
    else
      :error
    end
  end

  # Joins component nouns left-to-right with the two-placeholder
  # `compound.times` pattern (`[0, "⋅", 1]`), matching CLDR's
  # left-associative combination for three-or-more-unit products.
  defp combine_times_nouns([first | rest], times_tokens) do
    Enum.reduce(rest, first, &apply_compound_pattern(&2, &1, times_tokens))
  end

  # Substitutes two operands into a two-placeholder compound pattern —
  # `compound.times` (`[0, "⋅", 1]`) or `compound.per` (`[0, " per ", 1]`).
  defp apply_compound_pattern(left, right, tokens) do
    Enum.map_join(tokens, "", fn
      0 -> left
      1 -> right
      literal when is_binary(literal) -> literal
      _other -> ""
    end)
  end

  # Substitutes the combined product noun for the leading component's own
  # noun inside the leading pattern, so the number keeps that component's
  # placeholder position and spacing.
  defp splice_combined_noun(leading_tokens, leading_noun, combined_noun) do
    Enum.map(leading_tokens, fn
      token when is_binary(token) ->
        String.replace(token, leading_noun, combined_noun, global: false)

      token ->
        token
    end)
  end

  defp times_pattern_tokens(locale_units) do
    compound_item(locale_units, :times, :compound_unit_pattern)
  end

  # The `{plural, case}` derivations for a "times" compound in the given
  # locale, each a `{value0, value1}` tuple. Looks up the locale's base
  # language in the CLDR derivation table, falling back to `"root"` and
  # then to the hard-coded root defaults if the table is unavailable.
  defp times_derivations(locale) do
    table = Localize.SupplementalData.unit_grammatical_derivations()
    language_table = Map.get(table, times_language(locale)) || Map.get(table, "root") || %{}

    {
      get_in(language_table, [:plural, :times]) || {:one, :compound},
      get_in(language_table, [:case, :times]) || {:nominative, :compound}
    }
  end

  # A `:compound` derivation resolves to the compound's own category (the
  # count's plural category or the requested case); any other value is a
  # fixed category used verbatim.
  defp resolve_derived_category(:compound, compound_category) do
    compound_category
  end

  defp resolve_derived_category(category, _compound_category) do
    category
  end

  defp times_language(locale) do
    locale
    |> Localize.Locale.data_locale_id()
    |> Atom.to_string()
    |> String.split("-")
    |> hd()
  end

  # ── Custom unit formatting ─────────────────────────────────
  #
  # When a unit is not found in the CLDR locale data, check the
  # custom registry for display patterns before falling back to
  # the bare "value name" format.

  defp format_custom_or_fallback(value, name, locale, number_options, options) do
    style = Keyword.get(options, :format, :long)

    with {:ok, locale_id} <- extract_locale_id(locale) do
      case Localize.Unit.CustomRegistry.get(name) do
        %{display: display} when is_map(display) ->
          locale_display = Map.get(display, locale_id, %{})
          style_display = Map.get(locale_display, style, %{})
          format_custom_display(style_display, value, name, locale, number_options, options)

        _ ->
          format_fallback({:unwritten, value}, name, number_options)
      end
    end
  end

  defp format_custom_display(patterns, value, _name, locale, number_options, options)
       when map_size(patterns) > 0 do
    format_custom_patterns(value, patterns, locale, number_options, options)
  end

  defp format_custom_display(_patterns, value, name, _locale, number_options, _options) do
    format_fallback({:unwritten, value}, name, number_options)
  end

  # Custom display patterns are "{0}"-style strings keyed by plural
  # category, optionally nested under grammatical-case keys. They are
  # normalized to the CLDR pattern shape so case resolution and the
  # `:inflect` engine fallback work exactly as for CLDR units.
  defp format_custom_patterns(value, patterns, locale, number_options, options) do
    {written, plural} = written_plural(value, locale, number_options)
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)
    unit_formats = custom_unit_formats(patterns)

    with {:ok, pattern} <- select_pattern(unit_formats, grammatical_case, plural, locale, options),
         {:ok, number_str} <- number_string(written, number_options) do
      case pattern do
        [0, literal] when is_binary(literal) ->
          {:ok, number_str <> literal}

        [1, literal] when is_binary(literal) ->
          {:ok, literal <> number_str}

        pattern when is_binary(pattern) ->
          {:ok, String.replace(pattern, "{0}", number_str)}

        nil ->
          default = "{0} #{Map.get(patterns, :display_name, "unknown")}"
          {:ok, String.replace(default, "{0}", number_str)}
      end
    end
  end

  # Splits the custom display map into case-keyed submaps (map
  # values) and flat plural patterns (binary values, the original
  # registry shape, which reads as the nominative).
  defp custom_unit_formats(patterns) do
    {cases, plurals} = Enum.split_with(patterns, fn {_key, value} -> is_map(value) end)
    case_formats = Map.new(cases, fn {name, plural_map} -> {name, custom_plurals(plural_map)} end)
    flat = Enum.filter(plurals, fn {_key, value} -> is_binary(value) end)

    if flat == [] do
      case_formats
    else
      Map.put_new(case_formats, :nominative, custom_plurals(Map.new(flat)))
    end
  end

  # "{0} noun" and "noun {0}" convert to the CLDR [position, literal]
  # shape (making them inflectable); patterns with infix "{0}" stay
  # binary and format by substitution.
  defp custom_plurals(plural_map) do
    Map.new(plural_map, fn {plural, pattern} ->
      converted =
        case String.split(pattern, "{0}", parts: 2) do
          ["", literal] -> [0, literal]
          [literal, ""] -> [1, literal]
          _infix_or_absent -> pattern
        end

      {plural, converted}
    end)
  end

  defp extract_locale_id(locale) do
    Localize.Locale.matched_locale_id_from(locale)
  end

  # ── Fallback formatting ────────────────────────────────────

  defp format_fallback({:unwritten, nil}, name, _number_options) do
    {:ok, Kernel.to_string(name)}
  end

  defp format_fallback(written, name, number_options) do
    with {:ok, number_str} <- number_string(written, number_options) do
      {:ok, "#{number_str} #{name}"}
    end
  end

  # ── Helpers ────────────────────────────────────────────────

  defp safe_to_atom(string) when is_binary(string) do
    Helpers.existing_atom(string) || string
  end

  # The NIF backend validates the locale through the same canonical
  # path as the Elixir backend (`Localize.validate_locale/1`) and hands
  # ICU the canonical BCP 47 string, so both backends resolve aliases,
  # likely subtags and `-u-` extensions identically.
  defp validated_locale_string(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      {:ok, Localize.LanguageTag.to_string(language_tag)}
    end
  end
end
