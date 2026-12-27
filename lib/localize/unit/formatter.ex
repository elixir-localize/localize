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

  # The number a plural form stands for where its pattern has no place for one,
  # as "ثانيتان" is two seconds.
  @form_numbers %{zero: 0, one: 1, two: 2}

  # The superscript digits, each at the index of its value.
  @superscript_digits {"⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"}

  # Formats a Localize.Unit struct into a localized string, or parts.
  #
  # The formatter:
  # 1. Writes the number with Localize.Number, and its plural form with it
  # 2. Finds the tokens of the unit for that plural form ([0, " meters"]),
  #    CLDR's own pattern or one composed from those of its parts
  # 3. Substitutes the number, a range of numbers, or their parts, for the 0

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
      case nif_string(unit, language_tag, format, options) do
        {:ok, string} -> {:ok, string}
        :elixir -> format_unit(unit, locale_units, language_tag, options, number_options)
      end
    end
  end

  # The unit as ICU writes it, or `:elixir` where the Elixir formatter is to
  # write it: ICU is not asked for, cannot format the unit, as with a currency
  # ("curr-usd-per-gallon") or a fourth power, or has left the number out. ICU
  # takes the pattern CLDR has for exactly one, "caballo de fuerza", for -1,
  # and in a product loses any number ("متر مربّع⋅درجة كلفن" for 101).
  defp nif_string(unit, language_tag, format, options) do
    with {:nif, digits} <- unit_backend(unit, language_tag, options) do
      icu_options = [style: format, max_fraction_digits: digits]

      case format_with_nif(unit, language_tag, icu_options) do
        {:ok, string} -> with_a_number(string)
        {:error, _exception} -> :elixir
      end
    end
  end

  defp with_a_number(string) do
    if String.match?(string, ~r/\p{Nd}/u) do
      {:ok, string}
    else
      :elixir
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
  # number in a system with rules and no pattern. So is a unit with a number
  # in its name, "liter-per-100-kilometer", whose digits would pass for those
  # of its value.
  defp unit_backend(%Localize.Unit{value: nil}, _language_tag, _options) do
    :elixir
  end

  defp unit_backend(%Localize.Unit{name: name}, language_tag, options) do
    with :nif <- Localize.Backend.resolve(options, &given_to_icu?/1) do
      if String.match?(name, ~r/[0-9]/) do
        :elixir
      else
        nif_or_elixir(Localize.Backend.max_fraction_digits(language_tag))
      end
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
         {:ok, number_options} <- unit_number_options(unit_1, nil, language_tag, options),
         {:ok, range_string} <-
           Localize.Number.to_range_string(unit_1.value, unit_2.value, number_options),
         {:ok, tokens} <-
           range_tokens(unit_1, unit_2, locale_units, language_tag, number_options, options) do
      {:ok, substituted(range_string, tokens)}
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

  # A mixed unit is several numbers with a unit each, and has no one place to
  # write a range of numbers in.
  defp range_tokens(
         %Localize.Unit{parsed: {:mixed_unit, _units}, name: name},
         _unit_2,
         _locale_units,
         _language_tag,
         _number_options,
         _options
       ) do
    {:error,
     Localize.InvalidValueError.exception(
       value: name,
       expected: "a unit that is not a mixed unit",
       context: "a range of units"
     )}
  end

  # The range's category comes from the categories of its two numbers, and
  # those, as for a single unit, from the numbers as they are displayed:
  # with no fraction digits 1.4–1.9 is "1–2".
  defp range_tokens(unit_1, unit_2, locale_units, language_tag, number_options, options) do
    with {:ok, range_category} <-
           Localize.Number.PluralRule.Range.plural_rule_for(
             written_number(unit_1.value, number_options),
             written_number(unit_2.value, number_options),
             plural_locale(language_tag)
           ) do
      number_tokens(unit_1, range_category, :range, locale_units, language_tag, options)
    end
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
         {:ok, number_options} <- unit_number_options(unit_1, nil, language_tag, options),
         {:ok, range_parts} <-
           Localize.Number.to_range_parts(unit_1.value, unit_2.value, number_options),
         {:ok, tokens} <-
           range_tokens(unit_1, unit_2, locale_units, language_tag, number_options, options) do
      parts =
        range_parts
        |> substituted_parts(tokens)
        |> Enum.map(&Map.put_new(&1, :source, :shared))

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

  # The number, or range of numbers, written into the tokens of its unit.
  defp substituted(number_string, tokens) do
    number_string
    |> Localize.Substitution.substitute(tokens)
    |> :erlang.iolist_to_binary()
    |> String.trim()
  end

  # As `substituted/2`, for the parts of a number.
  defp substituted_parts(number_parts, tokens) do
    [number_parts]
    |> Localize.Substitution.substitute_parts(joined_tokens(tokens), :unit)
    |> split_unit_whitespace()
    |> trim_edge_whitespace()
  end

  # Text a composed unit writes in pieces, " meters" and " per fortnight", is
  # one `:unit` part, as it is in CLDR's own pattern for a compound.
  defp joined_tokens([first, second | rest]) when is_binary(first) and is_binary(second) do
    joined_tokens([first <> second | rest])
  end

  defp joined_tokens([first | rest]) do
    [first | joined_tokens(rest)]
  end

  defp joined_tokens([]) do
    []
  end

  # `substituted/2` trims outer whitespace from the result; drop the
  # equivalent whitespace-only edge literals so the parts concatenate to the
  # same string.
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
  def to_parts(%Localize.Unit{} = unit, options, given_number_options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, format),
         {:ok, number_options} <-
           unit_number_options(unit, given_number_options, language_tag, options),
         {:ok, number_parts, form, source} <- written_parts(unit, language_tag, number_options),
         written = {source, number_options},
         {:ok, tokens} <-
           number_tokens(unit, form, written, locale_units, language_tag, options) do
      {:ok, substituted_parts(number_parts, tokens)}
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

  # The gender of a unit is the one CLDR's data gives it, else the one TR35
  # derives from its parts ("Grammatical Derivations"), else the lexicon's (see
  # `Localize.Unit.Inflection.gender/3`).
  def grammatical_gender(%Localize.Unit{name: name}, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, locale_units} <- units_source(language_tag, :long) do
      unit_name = normalize_unit_name(name)

      formats =
        for head <- head_units(name, language_tag),
            %{} = unit_formats <- [find_unit_formats(locale_units, normalize_unit_name(head))] do
          unit_formats
        end

      formats_gender(formats, language_tag, unit_name)
    end
  end

  defp formats_gender([], _language_tag, unit_name) do
    {:error,
     Localize.InvalidValueError.exception(
       value: unit_name,
       expected: "a unit with a CLDR pattern",
       context: "Localize.Unit.grammatical_gender/2"
     )}
  end

  defp formats_gender(formats, language_tag, unit_name) do
    Localize.Unit.Inflection.gender(formats, language_tag, unit_name)
  end

  # A unit, the unit within it that its gender derives from, the one within
  # that, and so on: `square-kilometer-per-second`, `square-kilometer`,
  # `kilometer`, `meter`.
  defp head_units(name, language_tag) do
    case Localize.Unit.Parser.parse(name) do
      {:ok, {:unit, keyword}} ->
        numerator = Keyword.get_values(Keyword.fetch!(keyword, :numerator), :single_unit)
        Enum.uniq([name | part_names(gender_unit(numerator, language_tag))])

      _mixed_or_custom ->
        [name]
    end
  end

  # A `per` unit's gender is its numerator's in every locale, and a product's
  # that of its first or of its last unit.
  defp gender_unit([], _language_tag) do
    nil
  end

  defp gender_unit([single_unit], _language_tag) do
    single_unit
  end

  defp gender_unit(single_units, language_tag) do
    case get_in(derivation_table(language_tag), [:gender, :times]) do
      0 -> List.first(single_units)
      _last -> List.last(single_units)
    end
  end

  defp part_names(nil) do
    []
  end

  defp part_names(keyword) do
    case outer_part(keyword) do
      {nil, _keyword} -> [single_unit_name(keyword)]
      {_part, base_keyword} -> [single_unit_name(keyword) | part_names(base_keyword)]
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

  defp format_unit(unit, locale_units, language_tag, options, given_number_options) do
    with {:ok, number_options} <-
           unit_number_options(unit, given_number_options, language_tag, options),
         {:ok, number_string, form, source} <- written_string(unit, language_tag, number_options),
         written = {source, number_options},
         {:ok, tokens} <-
           number_tokens(unit, form, written, locale_units, language_tag, options) do
      {:ok, substituted(number_string, tokens)}
    end
  end

  # The tokens of a unit, with a place for its number unless its form says the
  # number itself. CLDR's patterns for one and two have no place for it in some
  # languages, "ثانية" and "ثانيتان" for seconds in Arabic, and are chosen for
  # numbers they do not say: -1, and in Hebrew 0.5. TR35 allows such a pattern
  # only for "the corresponding exact numeric values", so these are written in
  # the `:other` form, which has a place for the number. ICU leaves the number
  # out.
  #
  # `written` is the number as it is displayed, with its options, or `:range`.
  defp number_tokens(unit, form, written, locale_units, language_tag, options) do
    with {:ok, tokens} <- unit_tokens(unit, form, locale_units, language_tag, options) do
      if 0 in tokens or form_says_number?(form, written, unit) do
        {:ok, tokens}
      else
        other_tokens(unit, locale_units, language_tag, options)
      end
    end
  end

  # A unit with no place for a number in any of its forms, such as light in
  # Welsh, is written after it.
  defp other_tokens(unit, locale_units, language_tag, options) do
    with {:ok, tokens} <- unit_tokens(unit, :other, locale_units, language_tag, options) do
      if 0 in tokens do
        {:ok, tokens}
      else
        {:ok, [0, " " | tokens]}
      end
    end
  end

  # Whether a form without a place for its number leaves nothing unsaid: the
  # number is written as the 0, 1 or 2 the form stands for, with no sign. No
  # form says a range, and a unit without a value has no number to say.
  defp form_says_number?(:display_name, _written, _unit) do
    true
  end

  defp form_says_number?(_form, :range, _unit) do
    false
  end

  defp form_says_number?(form, {source, number_options}, %Localize.Unit{value: value}) do
    same_number?(source, Map.get(@form_numbers, form)) and not signed?(value, number_options)
  end

  defp same_number?(_source, nil) do
    false
  end

  defp same_number?(%Decimal{} = source, number) do
    Decimal.equal?(source, number)
  end

  defp same_number?(source, number) do
    source == number
  end

  defp signed?(value, number_options) do
    case Localize.Number.to_parts(value, number_options) do
      {:ok, parts} -> Enum.any?(parts, &(&1.type in [:minus_sign, :plus_sign]))
      {:error, _exception} -> false
    end
  end

  # The tokens a unit's number is written into, `[0, " meters"]`, for the
  # plural category of the number, or `:display_name` for a unit without one,
  # whose tokens are only text. Every string, list of parts and range is
  # written from these.
  defp unit_tokens(
         %Localize.Unit{name: name, parsed: parsed},
         form,
         locale_units,
         language_tag,
         options
       ) do
    case currency_unit_parts(parsed) do
      {:ok, _currency_code, denominator} ->
        with_denominator([0], denominator, locale_units, options)

      :not_currency ->
        measure_tokens(name, parsed, form, locale_units, language_tag, options)
    end
  end

  # `:grammatical_gender` is accepted on the public API but only meaningful
  # for compound-unit patterns (`compound_unit_pattern` keyed by gender). For
  # simple units the gender of the unit itself is fixed by CLDR data and the
  # option has no effect.
  defp measure_tokens(name, parsed, form, locale_units, language_tag, options) do
    tokens =
      case find_unit_formats(locale_units, normalize_unit_name(name)) do
        nil -> composed_tokens(parsed, form, locale_units, language_tag, options)
        unit_formats -> formats_tokens(unit_formats, form, language_tag, options)
      end

    case tokens do
      {:ok, tokens} -> {:ok, tokens}
      {:error, exception} -> {:error, exception}
      :not_composed -> custom_tokens(name, form, language_tag, options)
    end
  end

  # The number options of a unit, those given or else those of `options`. A
  # currency unit writes its number as an amount of the currency.
  defp unit_number_options(%Localize.Unit{parsed: parsed}, given, language_tag, options) do
    case currency_unit_parts(parsed) do
      {:ok, currency_code, _denominator} ->
        currency_number_options(currency_code, language_tag, options)

      :not_currency ->
        given_number_options(given, options)
    end
  end

  # `currency_code` arrives upper-cased and validated by
  # `Localize.Unit.validate_currency_codes/1` before parsing reaches the
  # formatter, so the atom is guaranteed to exist. `existing_atom/1` keeps
  # this function safe against any future caller that bypasses validation.
  defp currency_number_options(currency_code, language_tag, options) do
    case Helpers.existing_atom(currency_code) do
      nil ->
        {:error, Localize.UnknownCurrencyError.exception(currency: currency_code)}

      currency ->
        options
        |> Keyword.merge(currency: currency, locale: language_tag)
        |> number_options()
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

  # Composes the tokens of a numerator (`[0, " feet"]`, or `[0]` for an amount
  # of a currency) with its denominator. A single unit CLDR writes a
  # `per_unit_pattern` for ("{0} per second") takes it. That pattern states
  # "per one X" (TR35), so it cannot carry a denominator count: "{0}/d" has
  # nowhere to put the "30" of "per-30-day". A counted denominator, a product
  # and a unit without the pattern are composed through the locale's
  # `compound.per` pattern (`{0} per {1}`, `{0} par {1}`, `{0} na {1}`).
  defp with_denominator(numerator_tokens, [], _locale_units, _options) do
    {:ok, numerator_tokens}
  end

  defp with_denominator(numerator_tokens, denominator, locale_units, options) do
    {constants, units} = Enum.split_with(denominator, &match?({:constant, _value}, &1))

    case per_unit_pattern(constants, units, locale_units) do
      nil ->
        with {:ok, denominator_string} <-
               format_denominator(constants, units, locale_units, options) do
          per_tokens = per_compound_pattern_tokens(locale_units) || [0, " per ", 1]
          {:ok, compound_tokens(per_tokens, numerator_tokens, denominator_string)}
        end

      per_unit_tokens ->
        {:ok, compound_tokens(per_unit_tokens, numerator_tokens, "")}
    end
  end

  # A "per" pattern with the numerator's tokens for its 0 and the
  # denominator's text for its 1. The name of a unit with nothing above the
  # "per" has nothing for the 0, and the words on either side of it, as in
  # "po {0} je {1}", are left a single space apart.
  defp compound_tokens(per_tokens, [], denominator_string) do
    name =
      per_tokens
      |> Enum.map_join(fn
        0 -> ""
        1 -> denominator_string
        literal -> literal
      end)
      |> String.replace(~r/(\s)\s+/u, "\\1")

    [name]
  end

  defp compound_tokens(per_tokens, numerator_tokens, denominator_string) do
    Enum.flat_map(per_tokens, fn
      0 -> numerator_tokens
      1 -> [denominator_string]
      literal -> [literal]
    end)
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

    with {:ok, number_options} <- number_options(options),
         {:ok, count_string, plural, _source} <-
           written_count(count, language_tag, number_options) do
      case numerator_tokens(units, plural, locale_units, language_tag, options) do
        :not_composed -> {:ok, "#{count_string} #{identifier_nouns(units, locale_units)}"}
        {:ok, tokens} -> {:ok, substituted(count_string, tokens)}
        {:error, _exception} = error -> error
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
    pattern_noun(times_component(keyword, {unit_case, plural}, locale_units)) ||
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

  # The words of a pattern without its number. A pattern with words on both
  # sides of the number, "sekend {0} wo", gives both, "sekend wo".
  defp pattern_noun(pattern) when is_list(pattern) do
    case Enum.filter(pattern, &noun_token?/1) do
      [] -> nil
      words -> Enum.map_join(words, " ", &String.trim/1)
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

  # The tokens of a unit from its formats: the pattern of its plural category,
  # or the display name after the number where the locale has no pattern. With
  # neither the locale cannot name the unit.
  defp formats_tokens(unit_formats, :display_name, _language_tag, _options) do
    case unit_formats do
      %{display_name: name} -> {:ok, [name]}
      _no_name -> :not_composed
    end
  end

  defp formats_tokens(unit_formats, plural, language_tag, options) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    with {:ok, pattern} <-
           select_pattern(unit_formats, grammatical_case, plural, language_tag, options) do
      pattern_or_name(pattern_tokens(pattern), unit_formats)
    end
  end

  defp pattern_or_name(tokens, _unit_formats) when is_list(tokens) do
    {:ok, tokens}
  end

  defp pattern_or_name(_no_pattern, %{display_name: name}) do
    {:ok, [0, " ", name]}
  end

  defp pattern_or_name(_no_pattern, _unnamed) do
    :not_composed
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

  # The pattern for a grammatical case and plural category, by TR35 "Lateral
  # Inheritance": at each plural the case and then the nominative, and only
  # after both the plural `:other`. Polish has no dative of "1,5 dnia" and
  # writes the nominative's, not the dative plural.
  defp resolve_pattern(unit_formats, grammatical_case, plural) do
    forms = [Map.get(unit_formats, grammatical_case), Map.get(unit_formats, :nominative)]

    plural_form(forms, plural) || plural_form(forms, :other) ||
      without_plurals(Map.get(unit_formats, :other), plural)
  end

  defp plural_form(forms, plural) do
    Enum.find_value(forms, fn
      %{} = plurals -> Map.get(plurals, plural)
      _no_plurals -> nil
    end)
  end

  # A format with no cases, whose patterns are under `:other`.
  defp without_plurals(%{} = plurals, plural) do
    Map.get(plurals, plural) || Map.get(plurals, :other)
  end

  defp without_plurals(pattern, _plural) do
    pattern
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
  # A unit's number is written once with its options, and its digits choose
  # its plural category, so the two share one rounding, and are returned with
  # them. A unit without a value writes no number, and its form is its
  # `:display_name`.
  defp written_string(%Localize.Unit{value: value} = unit, language_tag, number_options) do
    case number_role(unit) do
      :count ->
        written_count(value, language_tag, number_options)

      :amount ->
        with {:ok, string} <- Localize.Number.to_string(value, number_options) do
          {:ok, string, :other, value}
        end

      :none ->
        {:ok, "", :display_name, nil}
    end
  end

  defp written_count(count, language_tag, %Options{} = number_options) do
    with {:ok, string, source} <- Localize.Number.to_string_with_source(count, number_options) do
      {:ok, string, plural_category(source, plural_locale(language_tag)), source}
    end
  end

  # As `written_string/3`, for the parts of the number.
  defp written_parts(%Localize.Unit{value: value} = unit, language_tag, number_options) do
    case number_role(unit) do
      :count ->
        with {:ok, parts, source} <- Localize.Number.to_parts_with_source(value, number_options) do
          {:ok, parts, plural_category(source, plural_locale(language_tag)), source}
        end

      :amount ->
        with {:ok, parts} <- Localize.Number.to_parts(value, number_options) do
          {:ok, parts, :other, value}
        end

      :none ->
        {:ok, [], :display_name, nil}
    end
  end

  # A number counts its unit, or is the amount of a currency unit, whose
  # tokens have no plural. An amount cannot be left out.
  defp number_role(%Localize.Unit{value: value, parsed: parsed}) do
    cond do
      match?({:ok, _currency_code, _denominator}, currency_unit_parts(parsed)) -> :amount
      is_nil(value) -> :none
      true -> :count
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

  # The nominative of a unit the locale names itself stands for the cases it
  # does not give: TR35 looks within the locale before it follows an alias of
  # root's, so the accusative of `de`'s "Dot" is "Dot" and not the "Pixel" of
  # the alias. A nominative that is the alias's is there by inheritance, and
  # so are its cases: `day-person`'s in Ukrainian are those of `day`.
  defp with_alias_formats(
         %{nominative: %{other: _pattern} = own_name} = own,
         %{nominative: alias_name} = target
       )
       when own_name != alias_name do
    target
    |> Map.reject(fn {_key, value} -> is_map(value) end)
    |> Map.merge(own)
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

  # A constant is composed only below the "per", before the units it counts.
  defp composed_tokens({:unit, keyword}, form, locale_units, language_tag, options) do
    numerator = Keyword.get(keyword, :numerator, [])
    denominator = Keyword.get(keyword, :denominator, [])

    if Enum.all?(numerator, &match?({:single_unit, _keyword}, &1)) do
      with {:ok, tokens} <-
             numerator_tokens(numerator, form, locale_units, language_tag, options) do
        with_denominator(tokens, denominator, locale_units, options)
      end
    else
      :not_composed
    end
  end

  defp composed_tokens(_mixed_unit, _form, _locale_units, _language_tag, _options) do
    :not_composed
  end

  # What stands before the "per": the number alone ("1 per second"), one
  # unit, or a product of units. Without a value it is their display name.
  defp numerator_tokens([], :display_name, _locale_units, _language_tag, _options) do
    {:ok, []}
  end

  defp numerator_tokens([], _plural, _locale_units, _language_tag, _options) do
    {:ok, [0]}
  end

  defp numerator_tokens([{:single_unit, keyword}], form, locale_units, language_tag, options) do
    case component_formats(keyword, locale_units, component_form(form, options)) do
      nil -> :not_composed
      formats -> formats_tokens(formats, form, language_tag, options)
    end
  end

  defp numerator_tokens(units, form, locale_units, language_tag, options) do
    product_tokens(units, form, locale_units, language_tag, options)
  end

  defp component_form(:display_name, _options) do
    :display_name
  end

  defp component_form(plural, options) do
    {Keyword.get(options, :grammatical_case, :nominative), plural}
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
  # plural and case. CLDR has none for a power above the third, which is
  # written in superscript digits after the noun ("m⁴"), as every locale
  # writes "m²" and "m³" in its short and narrow forms. The long form does the
  # same ("meters⁴"), as CLDR's root does where a locale has no word for a
  # power.
  defp part_patterns({:power, :square}, locale_units) do
    power_patterns(locale_units, :power2)
  end

  defp part_patterns({:power, :cubic}, locale_units) do
    power_patterns(locale_units, :power3)
  end

  defp part_patterns({:power, {:pow, power}}, _locale_units) do
    [0, superscript(power)]
  end

  defp part_patterns({:prefix, prefix}, locale_units) do
    si_prefix_pattern_tokens(locale_units, prefix)
  end

  defp part_patterns(_no_pattern, _locale_units) do
    nil
  end

  defp superscript(power) do
    power
    |> Integer.digits()
    |> Enum.map_join(&elem(@superscript_digits, &1))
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
        {plural, applied_pattern(patterns, base, gender, :nominative, plural, locale_units)}
      end)

    base
    |> Map.take([:gender])
    |> Map.put(:nominative, plurals)
    |> put_display_name(patterns, base, gender, locale_units)
  end

  defp apply_part(patterns, %{nominative: %{}} = base, {grammatical_case, plural}, locale_units) do
    gender = unit_gender(base)

    # Only the cases the unit has, so that `:inflect` sees which it lacks.
    for unit_case <- Enum.uniq([:nominative, grammatical_case]),
        is_map_key(base, unit_case),
        into: Map.take(base, [:gender]) do
      pattern = applied_pattern(patterns, base, gender, unit_case, plural, locale_units)
      {unit_case, %{plural => pattern}}
    end
  end

  defp apply_part(_patterns, _unnamed_base, _form, _locale_units) do
    nil
  end

  defp applied_pattern(patterns, base, gender, unit_case, plural, locale_units) do
    base_pattern = resolve_pattern(base, unit_case, plural)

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

  # Spaces and marks of direction are not words: Persian writes kelvins as
  # "{0} K" after a left-to-right mark.
  defp noun_token?(token) do
    is_binary(token) and String.match?(token, ~r/[^\s\p{Z}\p{Cf}]/u)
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
    by_gender = [Map.get(patterns, gender), patterns]

    gender_pattern(by_gender, plural, unit_case) ||
      gender_pattern(by_gender, :other, unit_case) ||
      Map.get(patterns, :nominative)
  end

  defp gender_pattern(by_gender, plural, unit_case) do
    Enum.find_value(by_gender, fn
      %{} = patterns -> case_pattern(Map.get(patterns, plural), unit_case)
      _no_patterns -> nil
    end)
  end

  defp case_pattern(%{} = cases, unit_case) do
    Map.get(cases, unit_case) || Map.get(cases, :nominative)
  end

  defp case_pattern(tokens, _unit_case) do
    tokens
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
  # placed as in the first component whose pattern has a place for it, so its
  # position and spacing match a simple unit in that locale. The leading
  # component may have none: the singular is written without a number in
  # Arabic, and for some units in Slovak and Hebrew.

  defp product_tokens(single_units, form, locale_units, language_tag, options) do
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)
    specs = product_specs(single_units, product_plural(form), grammatical_case, language_tag)

    with {:ok, patterns} <- times_components(specs, locale_units),
         {:ok, nouns} <- every_noun(patterns) do
      if form == :display_name do
        {:ok, [product_display_name(nouns, List.last(single_units), locale_units)]}
      else
        {pattern, noun} = number_carrier(patterns, nouns)
        {:ok, splice_combined_noun(pattern, noun, join_times(nouns, locale_units))}
      end
    end
  end

  # The pattern, and its noun, that places the number of a product. Where no
  # pattern has a place for it the forms say the number themselves, as the
  # singular and the dual do in Arabic. A dual after a unit that has a place
  # is written with the number as well ("2 מטר⋅שתי שניות"), as TR35's
  # `patternTimes` (step 8) and ICU write it.
  defp number_carrier([first_pattern | _] = patterns, [first_noun | _] = nouns) do
    patterns
    |> Enum.zip(nouns)
    |> Enum.find({first_pattern, first_noun}, fn {pattern, _noun} -> 0 in pattern end)
  end

  # The units of a product without a value are named in the plural, `:other`.
  defp product_plural(:display_name) do
    :other
  end

  defp product_plural(plural) do
    plural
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
        times_component(keyword, {grammatical_case, plural}, locale_units)
      end)

    if Enum.all?(patterns, &is_list/1) do
      {:ok, patterns}
    else
      :not_composed
    end
  end

  # The locale's own pattern for a unit may have its number inside the name,
  # as "mita {0} za mraba" does for square meters in Swahili, and has then no
  # noun to join to another unit. The unit is composed from its parts, as one
  # the locale has no pattern for is: "mita" and "{0} mraba".
  defp times_component(keyword, form, locale_units) do
    tokens =
      keyword
      |> component_formats(locale_units, form)
      |> form_tokens(form)

    if is_list(tokens) and is_nil(one_noun(tokens)) do
      keyword
      |> composed_formats(locale_units, form)
      |> form_tokens(form) || tokens
    else
      tokens
    end
  end

  defp form_tokens(nil, _form) do
    nil
  end

  defp form_tokens(formats, {grammatical_case, plural}) do
    pattern_tokens(resolve_pattern(formats, grammatical_case, plural))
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
    language = derivation_table(locale)
    {get_in(language, [:plural, structure]), get_in(language, [:case, structure])}
  end

  defp derivation_table(locale) do
    table = Localize.SupplementalData.unit_grammatical_derivations()
    Map.get(table, derivation_language(locale)) || Map.fetch!(table, "root")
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

  defp custom_tokens(name, form, language_tag, options) do
    style = Keyword.get(options, :format, :long)

    with {:ok, locale_id} <- Localize.Locale.matched_locale_id_from(language_tag),
         {:ok, patterns} <- custom_patterns(name, locale_id, style) do
      custom_display_tokens(patterns, name, form, language_tag, options)
    end
  end

  # The display patterns registered for a custom unit in a locale and style,
  # an empty map where there are none.
  defp custom_patterns(name, locale_id, style) do
    case Localize.Unit.CustomRegistry.get(name) do
      %{display: %{^locale_id => %{^style => %{} = patterns}}} -> {:ok, patterns}
      _no_patterns -> {:ok, %{}}
    end
  end

  # A unit with no name in the locale is written by its identifier.
  defp custom_display_tokens(patterns, name, :display_name, _language_tag, _options) do
    {:ok, [Map.get(patterns, :display_name, Kernel.to_string(name))]}
  end

  defp custom_display_tokens(patterns, name, _plural, _language_tag, _options)
       when map_size(patterns) == 0 do
    {:ok, [0, " ", Kernel.to_string(name)]}
  end

  # Custom display patterns are "{0}"-style strings keyed by plural
  # category, optionally nested under grammatical-case keys. They are
  # normalized to the CLDR pattern shape so case resolution and the
  # `:inflect` engine fallback work exactly as for CLDR units.
  defp custom_display_tokens(patterns, _name, plural, language_tag, options) do
    unit_formats = custom_unit_formats(patterns)
    grammatical_case = Keyword.get(options, :grammatical_case, :nominative)

    with {:ok, pattern} <-
           select_pattern(unit_formats, grammatical_case, plural, language_tag, options) do
      {:ok, pattern_tokens(pattern) || [0, " ", Map.get(patterns, :display_name, "unknown")]}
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
  # shape (making them inflectable); any other pattern becomes tokens.
  defp custom_plurals(plural_map) do
    Map.new(plural_map, fn {plural, pattern} ->
      converted =
        case String.split(pattern, "{0}") do
          ["", literal] -> [0, literal]
          [literal, ""] -> [1, literal]
          pieces -> Enum.intersperse(pieces, 0)
        end

      {plural, converted}
    end)
  end

  # ── Helpers ────────────────────────────────────────────────

  defp safe_to_atom(string) when is_binary(string) do
    Helpers.existing_atom(string) || string
  end
end
