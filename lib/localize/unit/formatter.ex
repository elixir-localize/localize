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

  # The components CLDR marks as suffixes of a unit's name ("person"), as the
  # end of a normalized name.
  @unit_suffixes Enum.map(Localize.Unit.Data.suffix_components(), &("_" <> &1))

  # The plural forms a unit's display name may be, most likely first. Some
  # Slavic languages write the few and the other form alike and the name is
  # the few.
  @display_plurals [:few, :other, :many, :two, :one, :zero]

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

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, format) do
      case unit_backend(unit, language_tag, options) do
        {:nif, digits} ->
          format_with_nif(unit, language_tag, style: format, max_fraction_digits: digits)

        :elixir ->
          format_unit(unit, locale_units, language_tag, options, number_options)
      end
    end
  end

  # ICU is given the canonical BCP 47 string of the validated locale.
  defp format_with_nif(%Localize.Unit{value: value, name: name}, language_tag, icu_options) do
    locale_string = Localize.LanguageTag.to_string(language_tag)
    Localize.Nif.unit_format(value, name, locale_string, icu_options)
  end

  # `{:nif, digits}` with the most fraction digits ICU is to write, or
  # `:elixir`. ICU formats a number with a unit, so the display name written
  # for a unit without a value is always the Elixir formatter's, as is a
  # number in a system with rules and no pattern.
  defp unit_backend(%Localize.Unit{value: nil}, _language_tag, _options) do
    :elixir
  end

  defp unit_backend(_unit, language_tag, options) do
    with :nif <- Localize.Backend.resolve(options, &given_to_icu?/1) do
      nif_or_elixir(Localize.Backend.max_fraction_digits(language_tag))
    end
  end

  defp nif_or_elixir({:ok, digits}) when is_integer(digits) do
    {:nif, digits}
  end

  # The Elixir formatter reports an error of the locale's number data.
  defp nif_or_elixir(_rules_or_error) do
    :elixir
  end

  # ICU is given the format. The list options are those of the list a unit is
  # part of, and do not change the unit.
  defp given_to_icu?({option, _value}) do
    option in [:format, :list_options]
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
      if Enum.empty?(denominator_units) do
        {:ok, currency_string}
      else
        format_per_denominator(currency_string, denominator_units, locale_units, options)
      end
    end
  end

  # Composes a formatted numerator string ("$2.00", "2 feet") with its
  # denominator. A single unit CLDR writes a `per_unit_pattern` for ("{0} per
  # second") takes it. That pattern states "per one X" (TR35), so it cannot
  # carry a denominator count: "{0}/d" has nowhere to put the "30" of
  # "per-30-day". A counted denominator, a product and a unit without the
  # pattern are composed through the locale's `compound.per` pattern
  # (`{0} per {1}`, `{0} par {1}`, `{0} na {1}`).
  defp format_per_denominator(numerator_string, denominator, locale_units, options) do
    {constants, units} = Enum.split_with(denominator, &match?({:constant, _value}, &1))

    case per_unit_pattern(constants, units, locale_units) do
      nil ->
        with {:ok, denominator_string} <-
               format_denominator(constants, units, locale_units, options) do
          {:ok, compose_per_compound(numerator_string, denominator_string, locale_units)}
        end

      pattern ->
        format_per_unit(numerator_string, pattern)
    end
  end

  defp compose_per_compound(numerator_string, denominator_string, locale_units) do
    per_tokens = per_compound_pattern_tokens(locale_units) || [0, " per ", 1]

    numerator_string
    |> apply_compound_pattern(denominator_string, per_tokens)
    |> String.trim()
  end

  # The denominator as TR35's `pattern` writes it, in the plural and case the
  # locale derives for what follows a "per" (German has the accusative): the
  # name of its units for one of them, or its constant formatted as a number
  # with the units it counts, "100 kilometers".
  defp format_denominator([], units, {language_tag, _style} = locale_units, _options) do
    {plural, unit_case} = denominator_forms(language_tag)

    names =
      units
      |> product_specs(plural, unit_case, language_tag)
      |> Enum.map(&denominator_noun(&1, locale_units))

    {:ok, join_times(names, locale_units)}
  end

  defp format_denominator([{:constant, digits} | _], units, locale_units, options) do
    case constant_value(digits) do
      {:ok, count} -> format_counted(count, units, locale_units, options)
      :error -> {:ok, String.trim("#{digits} #{identifier_nouns(units, locale_units)}")}
    end
  end

  defp format_counted(count, units, {language_tag, _style} = locale_units, options) do
    {_plural, unit_case} = denominator_forms(language_tag)
    options = [locale: language_tag, grammatical_case: unit_case] ++ number_system(options)

    with {:ok, number_options} <- number_options(options) do
      case format_numerator(count, units, locale_units, language_tag, number_options, options) do
        :not_composed ->
          names = identifier_nouns(units, locale_units)
          format_fallback({:unwritten, count}, names, number_options)

        formatted ->
          formatted
      end
    end
  end

  # The units of a counted denominator with one the locale cannot name.
  defp identifier_nouns(units, locale_units) do
    units
    |> Enum.map(fn {:single_unit, keyword} -> identifier_noun(keyword) end)
    |> join_times(locale_units)
  end

  defp denominator_forms(language_tag) do
    {{_numerator_plural, plural}, {_numerator_case, unit_case}} = derivations(language_tag, :per)
    {resolve_derived_category(plural, :one), resolve_derived_category(unit_case, :nominative)}
  end

  defp number_system(options) do
    Keyword.take(options, [:number_system])
  end

  # A constant is digits, or a power of ten such as `1e6`, whose exponent may
  # be larger than a `Decimal` holds.
  defp constant_value(digits) do
    case Decimal.parse(digits) do
      {%Decimal{} = value, ""} -> {:ok, value}
      _too_large -> :error
    end
  end

  # The noun of one unit of a denominator, or its identifier where the
  # locale cannot name it.
  defp denominator_noun({{:single_unit, keyword}, unit_case, plural}, locale_units) do
    formats = component_formats(keyword, locale_units, {unit_case, plural}) || %{}

    pattern_noun(pattern_tokens(resolve_pattern(formats, unit_case, plural))) ||
      identifier_noun(keyword)
  end

  defp identifier_noun(keyword) do
    keyword
    |> single_unit_name()
    |> String.replace("-", " ")
  end

  defp join_times([], _locale_units) do
    ""
  end

  defp join_times(nouns, locale_units) do
    case times_pattern_tokens(locale_units) do
      tokens when is_list(tokens) -> combine_times_nouns(nouns, tokens)
      _no_times_pattern -> Enum.join(nouns, " ")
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

  # The full name of one unit of a compound, on either side of the "per",
  # with its SI prefix (kilo + meter → "kilometer") and its power (square +
  # kilometer → "square-kilometer", the fourth power of second →
  # "pow4-second"), so CLDR data lookups resolve the actual unit rather than
  # only its base.
  defp single_unit_name(keyword) do
    Localize.Unit.Canonical.format_name([{:single_unit, keyword}], [])
  end

  # CLDR's own pattern for "per" this one unit, or nil.
  defp per_unit_pattern([], [{:single_unit, keyword}], locale_units) do
    unit_name = normalize_unit_name(single_unit_name(keyword))

    case direct_unit_formats(locale_units, unit_name) do
      %{per_unit_pattern: pattern} when is_list(pattern) -> pattern_tokens(pattern)
      _no_per_unit_pattern -> nil
    end
  end

  defp per_unit_pattern(_constants, _units, _locale_units) do
    nil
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
    written_plural = written_plural(value, plural_locale(locale), number_options)

    format_written(
      written_plural,
      unit_formats,
      locale,
      grammatical_case,
      number_options,
      options
    )
  end

  defp format_written(
         {written, plural},
         unit_formats,
         locale,
         grammatical_case,
         number_options,
         options
       ) do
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
    if String.ends_with?(unit_name, @unit_suffixes) do
      Enum.find_value(@unit_suffixes, &without_suffix(unit_name, &1))
    end
  end

  defp without_suffix(unit_name, suffix) do
    if unit_name != suffix and String.ends_with?(unit_name, suffix) do
      String.replace_suffix(unit_name, suffix, "")
    end
  end

  defp normalize_unit_name(name) when is_binary(name) do
    name
    |> String.replace("-", "_")
    |> String.downcase()
  end

  defp normalize_unit_name(name) when is_atom(name) do
    Atom.to_string(name)
  end

  # ── Composed units ─────────────────────────────────────────
  #
  # CLDR has patterns of their own only for some units with a prefix or a
  # power ("kilometer", "square-meter") and for some compounds
  # ("meter-per-second"). Any other is composed as TR35's "Compound Units"
  # does: the units above the "per", each named by `component_formats/3` and
  # joined by the locale's `compound.times` pattern, then the units below it.
  # A unit the locale cannot name leaves nothing to compose, and is written
  # as a custom unit or by its identifier.

  defp format_compound_or_fallback(
         value,
         name,
         parsed,
         locale_units,
         locale,
         number_options,
         options
       ) do
    case composed_unit(value, parsed, locale_units, locale, number_options, options) do
      :not_composed -> format_custom_or_fallback(value, name, locale, number_options, options)
      formatted -> formatted
    end
  end

  # A constant is composed only below the "per", before the units it counts.
  defp composed_unit(value, {:unit, keyword}, locale_units, locale, number_options, options) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    if Enum.all?(numerator, &match?({:single_unit, _keyword}, &1)) do
      with {:ok, numerator_string} <-
             format_numerator(value, numerator, locale_units, locale, number_options, options) do
        with_denominator(numerator_string, denominator, locale_units, options)
      end
    else
      :not_composed
    end
  end

  defp composed_unit(_value, _mixed_unit, _locale_units, _locale, _number_options, _options) do
    :not_composed
  end

  # What stands before the "per": the number alone ("1 per second"), one
  # unit, or a product of units. Without a value it is their display name.
  defp format_numerator(nil, [], _locale_units, _locale, _number_options, _options) do
    {:ok, ""}
  end

  defp format_numerator(value, [], _locale_units, _locale, number_options, _options) do
    format_number(value, number_options)
  end

  defp format_numerator(
         nil,
         [{:single_unit, keyword}],
         locale_units,
         _locale,
         _number_options,
         _options
       ) do
    case component_formats(keyword, locale_units, :display_name) do
      %{display_name: name} -> {:ok, name}
      _no_display_name -> :not_composed
    end
  end

  defp format_numerator(
         value,
         [{:single_unit, keyword}],
         locale_units,
         locale,
         number_options,
         options
       ) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)
    {_written, plural} = written = written_plural(value, plural_locale(locale), number_options)

    case component_formats(keyword, locale_units, {grammatical_case, plural}) do
      nil ->
        :not_composed

      formats ->
        format_written(written, formats, locale, grammatical_case, number_options, options)
    end
  end

  defp format_numerator(value, units, locale_units, locale, number_options, options) do
    format_times_compound(value, units, locale_units, locale, number_options, options)
  end

  defp with_denominator(numerator_string, [], _locale_units, _options) do
    {:ok, numerator_string}
  end

  defp with_denominator(numerator_string, denominator, locale_units, options) do
    format_per_denominator(numerator_string, denominator, locale_units, options)
  end

  # ── One unit of a compound ─────────────────────────────────

  # The formats of one unit with its prefix and power, in the shape of a CLDR
  # unit's formats: the locale's own where it has them ("square kilometer"),
  # and otherwise those of the unit without its power, or without its prefix,
  # with the pattern of the power or prefix applied (TR35 `patternTimes`, 4.3
  # to 4.10). Composed formats hold only the form asked for, a
  # `{case, plural}` or the `:display_name`. They are nil for a unit the
  # locale cannot name.
  #
  # TR35 is of two minds about a power: its pseudocode gives the unit the
  # plural its derivation data gives the power, the singular in most
  # languages ("5 square kelvin"). Here both take the plural of the compound,
  # as CLDR's own "5 square meters" and "5 metros cuadrados" do.
  defp component_formats(keyword, locale_units, form) do
    unit_name = normalize_unit_name(single_unit_name(keyword))
    own_formats = find_unit_formats(locale_units, unit_name)

    if formattable_unit_formats?(own_formats) do
      own_formats
    else
      composed_formats(keyword, locale_units, form) || own_formats
    end
  end

  defp composed_formats(keyword, locale_units, form) do
    {part, base_keyword} = outer_part(keyword)

    case part_patterns(part, locale_units) do
      nil ->
        nil

      patterns ->
        base_formats = component_formats(base_keyword, locale_units, form)
        apply_part(patterns, base_formats, form, locale_units)
    end
  end

  # The part of a unit applied last, its power or else its prefix, and the
  # unit without it.
  defp outer_part(keyword) do
    power = Keyword.get(keyword, :power)
    prefix = Keyword.get(keyword, :prefix)

    cond do
      not is_nil(power) -> {{:power, power}, Keyword.put(keyword, :power, nil)}
      not is_nil(prefix) -> {{:prefix, prefix}, Keyword.put(keyword, :prefix, nil)}
      true -> {nil, keyword}
    end
  end

  # The locale's pattern for a prefix, or its patterns for a power by gender,
  # plural and case. CLDR has none for a power above the third.
  defp part_patterns({:power, :square}, locale_units) do
    power_patterns(locale_units, :power2)
  end

  defp part_patterns({:power, :cubic}, locale_units) do
    power_patterns(locale_units, :power3)
  end

  defp part_patterns({:prefix, prefix}, locale_units) do
    si_prefix_pattern_tokens(locale_units, prefix)
  end

  defp part_patterns(_no_pattern, _locale_units) do
    nil
  end

  defp power_patterns(locale_units, key) do
    case units_item(locale_units, [:compound, key]) do
      %{compound_unit_pattern: %{} = patterns} -> patterns
      _no_patterns -> nil
    end
  end

  defp apply_part(patterns, %{nominative: %{} = nominative} = base, :display_name, locale_units) do
    gender = unit_gender(base)

    plurals =
      Map.new(nominative, fn {plural, _pattern} ->
        {plural, applied_pattern(patterns, nominative, gender, :nominative, plural, locale_units)}
      end)

    base
    |> Map.take([:gender])
    |> Map.put(:nominative, plurals)
    |> put_display_name(patterns, base, gender, locale_units)
  end

  defp apply_part(patterns, %{nominative: %{}} = base, {grammatical_case, plural}, locale_units) do
    gender = unit_gender(base)

    for unit_case <- Enum.uniq([:nominative, grammatical_case]),
        %{} = plurals <- [Map.get(base, unit_case)],
        into: Map.take(base, [:gender]) do
      pattern = applied_pattern(patterns, plurals, gender, unit_case, plural, locale_units)
      {unit_case, %{plural => pattern}}
    end
  end

  defp apply_part(_patterns, _unnamed_base, _form, _locale_units) do
    nil
  end

  defp applied_pattern(patterns, plurals, gender, unit_case, plural, locale_units) do
    base_pattern = Map.get(plurals, plural) || Map.get(plurals, :other)

    patterns
    |> part_pattern(gender, plural, unit_case)
    |> apply_to_pattern(pattern_tokens(base_pattern), locale_units)
  end

  # The noun of a unit pattern is replaced by the noun with its prefix or
  # power, so the number keeps its place and spacing: "{0} Sekunden" becomes
  # "{0} Kubiksekunden". A pattern with text on both sides of the number has
  # no one noun, and TR35 has it fail.
  defp apply_to_pattern(tokens, base_tokens, locale_units) when is_list(base_tokens) do
    case one_noun(base_tokens) do
      nil ->
        nil

      noun ->
        applied = apply_noun_pattern(tokens, noun, locale_units)
        splice_combined_noun(base_tokens, noun, applied)
    end
  end

  defp apply_to_pattern(_tokens, _no_pattern, _locale_units) do
    nil
  end

  # The noun of a pattern with text on one side of its number, or nil.
  defp one_noun(tokens) do
    case Enum.filter(tokens, &noun_token?/1) do
      [token] -> String.trim(token)
      _no_one_noun -> nil
    end
  end

  defp noun_token?(token) do
    is_binary(token) and String.trim(token) != ""
  end

  # A display name is written as one of the unit's plural forms in most
  # locales ("segundos" is the `:other` form in Spanish, "sekundy" the `:few`
  # form in Polish), and the power agrees with that form: "segundos
  # cúbicos". Where it is none of them the power's pattern with no plural is
  # taken.
  defp put_display_name(formats, patterns, %{display_name: name} = base, gender, locale_units)
       when is_binary(name) do
    tokens =
      case Enum.find(@display_plurals, &(plural_noun(base.nominative, &1) == name)) do
        nil -> countless_pattern(patterns)
        plural -> part_pattern(patterns, gender, plural, :nominative)
      end

    Map.put(formats, :display_name, apply_noun_pattern(tokens, name, locale_units))
  end

  defp put_display_name(formats, _patterns, _base, _gender, _locale_units) do
    formats
  end

  defp plural_noun(nominative, plural) do
    pattern_noun(pattern_tokens(Map.get(nominative, plural)))
  end

  defp countless_pattern(%{nominative: tokens}) do
    tokens
  end

  defp countless_pattern(tokens) do
    tokens
  end

  defp unit_gender(%{gender: gender}) when is_binary(gender) do
    Helpers.existing_atom(gender)
  end

  defp unit_gender(_no_gender) do
    nil
  end

  # A prefix has one pattern. A power has one for each plural, and in some
  # locales for each case, of each gender that differs from the locale's
  # default; its pattern with no plural, stored as `:nominative`, is the last
  # resort (TR35 lateral inheritance).
  defp part_pattern(tokens, _gender, _plural, _unit_case) when is_list(tokens) do
    tokens
  end

  defp part_pattern(%{} = patterns, gender, plural, unit_case) do
    gender_patterns = Map.get(patterns, gender)

    plural_pattern(gender_patterns, plural, unit_case) ||
      plural_pattern(patterns, plural, unit_case) ||
      Map.get(patterns, :nominative)
  end

  defp plural_pattern(%{} = patterns, plural, unit_case) do
    case_pattern(Map.get(patterns, plural) || Map.get(patterns, :other), unit_case)
  end

  defp plural_pattern(_no_patterns, _plural, _unit_case) do
    nil
  end

  defp case_pattern(%{} = cases, unit_case) do
    Map.get(cases, unit_case) || Map.get(cases, :nominative)
  end

  defp case_pattern(tokens, _unit_case) do
    tokens
  end

  defp substituted(written, final_tokens, number_options) do
    with {:ok, number_str} <- number_string(written, number_options) do
      result = Localize.Substitution.substitute(number_str, final_tokens)
      {:ok, result |> :erlang.iolist_to_binary() |> String.trim()}
    end
  end

  # Writes a noun in the pattern of a prefix or a power (`["M", 0]`,
  # `[0, " cuadrado"]`). TR35's `combineLowercasing`: in the long form a
  # noun joined to its prefix without a space is lowercased by the locale's
  # rules, so a capitalising language composes correctly ("Mega" + "Joule" →
  # "Megajoule", not "MegaJoule"). A noun the pattern puts first keeps its
  # case: lowercased, the "Mm²" of a locale without long names, a square
  # megameter, would be "mm²", a square millimeter.
  defp apply_noun_pattern([prefix | _noun_and_rest] = tokens, noun, {language_tag, :long})
       when is_binary(prefix) do
    if String.contains?(prefix, " ") do
      substitute_noun(tokens, noun)
    else
      substitute_noun(tokens, String.downcase(noun, casing_mode(language_tag)))
    end
  end

  defp apply_noun_pattern(tokens, noun, _locale_units) do
    substitute_noun(tokens, noun)
  end

  defp casing_mode(%Localize.LanguageTag{language: language}) when language in [:tr, :az] do
    :turkic
  end

  defp casing_mode(_language_tag) do
    :default
  end

  defp substitute_noun(tokens, noun) do
    Enum.map_join(tokens, fn
      0 -> noun
      literal -> literal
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

  # Maps a prefix atom (`:mega`, `:nano`, `:kibi`) to the CLDR `compound` key
  # that holds its `unit_prefix_pattern`: the power of ten, with a leading
  # `_` for a negative exponent (`10p6` for mega, `10p_9` for nano), or the
  # power of 1024 for a binary prefix (`1024p1` for kibi, 2^10).
  defp si_prefix_compound_key(prefix) do
    prefix_string = Atom.to_string(prefix)

    Enum.find_value(Localize.Unit.Data.si_prefix_data(), fn
      %{type: ^prefix_string, power10: "-" <> magnitude} -> "10p_" <> magnitude
      %{type: ^prefix_string, power10: ""} = binary -> "1024p" <> power_of_1024(binary)
      %{type: ^prefix_string, power10: power10} -> "10p" <> power10
      _other -> nil
    end)
  end

  defp power_of_1024(%{power2: power2}) do
    power2
    |> String.to_integer()
    |> div(10)
    |> Integer.to_string()
  end

  # ── Products of units ──────────────────────────────────────
  #
  # Composes the localized name of a product unit ("tonne-kilometer")
  # per the CLDR algorithm (TR35 "Compound Units", `patternTimes`):
  # each component is formatted to its noun in the grammatically-derived
  # plural/case, and the nouns are joined with the locale's
  # `compound.times` pattern. The count is carried by the trailing
  # component (and, in French, by every component); the number is then
  # placed using the leading component's own pattern so its position and
  # spacing match a simple unit in that locale.

  defp format_times_compound(value, single_units, locale_units, locale, number_options, options) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    {written, count_plural} =
      written_plural(value, plural_locale(locale), number_options)

    specs = product_specs(single_units, count_plural, grammatical_case, locale)

    with {:ok, [leading_pattern | _] = patterns} <- times_components(specs, locale_units),
         {:ok, nouns} <- every_noun(patterns) do
      if is_nil(value) do
        {:ok, product_display_name(nouns, List.last(single_units), locale_units)}
      else
        combined_noun = join_times(nouns, locale_units)
        final_tokens = splice_combined_noun(leading_pattern, hd(nouns), combined_noun)
        substituted(written, final_tokens, number_options)
      end
    end
  end

  # Each unit of a product with the case and plural it is written in.
  #
  # CLDR derives each component's plural and case from the compound as a
  # whole (grammaticalFeatures.xml `deriveComponent structure="times"`):
  # value0 governs every component but the last, value1 the last, and a
  # `:compound` derivation means "carry the compound's own category". The
  # root default renders leading components singular so the trailing one
  # carries the count ("5 newton-meters"); French pluralizes every
  # component ("5 tonnes-kilomètres"). The table is loaded from CLDR data.
  defp product_specs([single_unit], plural, unit_case, _locale) do
    [{single_unit, unit_case, plural}]
  end

  defp product_specs(single_units, plural, unit_case, locale) do
    {{plural0, plural1}, {case0, case1}} = derivations(locale, :times)
    {leading_units, [trailing_unit]} = Enum.split(single_units, -1)

    leading_case = resolve_derived_category(case0, unit_case)
    leading_plural = resolve_derived_category(plural0, plural)
    trailing_case = resolve_derived_category(case1, unit_case)
    trailing_plural = resolve_derived_category(plural1, plural)

    Enum.map(leading_units, &{&1, leading_case, leading_plural}) ++
      [{trailing_unit, trailing_case, trailing_plural}]
  end

  # The name of a product without a value: the last unit, which carries the
  # count, takes its display name.
  defp product_display_name(nouns, {:single_unit, keyword}, locale_units) do
    {leading, [trailing]} = Enum.split(nouns, -1)
    formats = component_formats(keyword, locale_units, :display_name)
    join_times(leading ++ [Map.get(formats, :display_name, trailing)], locale_units)
  end

  # The noun of each component's pattern, or `:not_composed` when one has
  # none, or has text on both sides of its number.
  defp every_noun(patterns) do
    nouns = Enum.map(patterns, &one_noun/1)

    if Enum.all?(nouns, &is_binary/1) do
      {:ok, nouns}
    else
      :not_composed
    end
  end

  # Resolves each `{single_unit, case, plural}` spec to the tokens of its
  # pattern, or `:not_composed` if the locale cannot name a component.
  defp times_components(specs, locale_units) do
    patterns =
      Enum.map(specs, fn {{:single_unit, keyword}, grammatical_case, plural} ->
        case component_formats(keyword, locale_units, {grammatical_case, plural}) do
          nil -> nil
          formats -> pattern_tokens(resolve_pattern(formats, grammatical_case, plural))
        end
      end)

    if Enum.all?(patterns, &is_list/1) do
      {:ok, patterns}
    else
      :not_composed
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

  # The `{plural, case}` derivations of a compound's structure, `:times` or
  # `:per`, in the given locale, each a `{value0, value1}` tuple. Looks up
  # the locale's language in the CLDR derivation table, then `"root"`.
  defp derivations(locale, structure) do
    table = Localize.SupplementalData.unit_grammatical_derivations()
    language = Map.get(table, derivation_language(locale)) || Map.fetch!(table, "root")

    {get_in(language, [:plural, structure]), get_in(language, [:case, structure])}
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

  defp derivation_language(locale) do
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
end
