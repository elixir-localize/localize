defmodule Localize.Number.Formatter.Range do
  @moduledoc false

  # Formats a range of numbers, and an approximate number, as TR35's "Number
  # Range Formatting" describes: both ends are formatted; ends written the
  # same are one approximate number; what the ends share is written once; and
  # the range pattern takes no-break spaces where a symbol would touch it.
  #
  # TR35 leaves how much to collapse to the implementation and recommends a
  # heuristic, which is the one here: compact and scientific notation and
  # signs are never collapsed, nor is anything of a single code point, so
  # `en` writes "$3 – $5" and "US$3–5".

  alias Localize.Number.Format
  alias Localize.Number.Format.Options
  alias Localize.Number.Formatter
  alias Localize.Number.PluralRule
  alias Localize.Number.Symbol
  alias Localize.Number.System

  @long_formats [:currency_long, :currency_long_with_symbol]

  @unit_types [:currency, :percent_sign, :per_mille]

  @digit_types [:integer, :fraction, :exponent_integer]

  @no_break_space "\u00A0"

  # A string that begins and ends with a digit has nothing to collapse and
  # needs no space beside the range pattern.
  @digits_at_both_ends ~r/\A\p{Nd}(.*\p{Nd})?\z/su

  @ends_with_digit ~r/\p{Nd}\z/u

  @starts_with_digit ~r/\A\p{Nd}/u

  @starts_with_space ~r/\A\s/u

  @ends_with_space ~r/\s\z/u

  # Marks that order text and are not seen: left-to-right, right-to-left and
  # Arabic letter marks.
  @direction_marks ~r/\A[\x{200E}\x{200F}\x{061C}]*\z/u

  @blank ~r/\A[\s\x{200E}\x{200F}\x{061C}]*\z/u

  # A compact form and the spaces and direction marks after it.
  @compact_and_space ~r/\A(.*[^\s\x{200E}\x{200F}\x{061C}])([\s\x{200E}\x{200F}\x{061C}]+)\z/su

  @type range_options :: %{approximate: boolean(), collapse: :auto | :none}

  # # to_string/4
  @spec to_string(
          number() | Decimal.t(),
          number() | Decimal.t(),
          range_options(),
          Options.t()
        ) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(first, last, range_options, options) do
    with {:ok, patterns} <- misc_patterns(options),
         {:ok, first_string} <- Localize.Number.to_string(first, options),
         {:ok, last_string} <- end_string(first, last, first_string, options) do
      ends = {first_string, last_string}
      range_string(ends, {first, last}, range_options, patterns, options)
    end
  end

  # # to_parts/4
  @spec to_parts(
          number() | Decimal.t(),
          number() | Decimal.t(),
          range_options(),
          Options.t()
        ) ::
          {:ok, [%{type: atom(), value: String.t(), source: atom()}]} | {:error, Exception.t()}
  def to_parts(first, last, range_options, options) do
    with {:ok, patterns} <- misc_patterns(options),
         {:ok, first_parts} <- Localize.Number.to_parts(first, options),
         {:ok, last_parts} <- Localize.Number.to_parts(last, options) do
      ends = {first_parts, last_parts}
      range_parts(ends, {first, last}, range_options, patterns, options)
    end
  end

  # # approximate_string/2
  #
  # TR35's "Approximate Number Formatting".
  @spec approximate_string(number() | Decimal.t(), Options.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def approximate_string(number, options) do
    with {:ok, patterns} <- misc_patterns(options),
         {:ok, string} <- Localize.Number.to_string(number, options) do
      approximate_string(string, number, patterns, options)
    end
  end

  # The range and approximately patterns of the locale's own number system,
  # whatever system the numbers are written in.
  defp misc_patterns(%Options{locale: language_tag}) do
    with {:ok, number_system} <- System.number_system_from_locale(language_tag) do
      Format.misc_patterns_for(language_tag, number_system)
    end
  end

  # The same number is written the same, so it is formatted once. Not so a
  # float: before OTP 27, 0.0 matches -0.0, which is written "-0".
  defp end_string(number, number, string, _options) when not is_float(number) do
    {:ok, string}
  end

  defp end_string(_first, last, _string, options) do
    Localize.Number.to_string(last, options)
  end

  # ── Strings ──────────────────────────────────────────────────

  # TR35 formats both ends before it compares them, so whether a range is
  # one approximate number depends on how its ends are written, never on
  # their values: 2.9999 and 3.0001 are both "3".
  defp range_string({string, string}, {first, _last}, _range_options, patterns, options) do
    approximate_string(string, first, patterns, options)
  end

  defp range_string(
         {first_string, last_string} = strings,
         numbers,
         range_options,
         patterns,
         options
       ) do
    if digits_at_both_ends?(first_string) and digits_at_both_ends?(last_string) do
      {:ok,
       wrapped_string(
         substituted([first_string, last_string], patterns.range),
         range_options,
         patterns
       )}
    else
      affixed_string(strings, numbers, range_options, patterns, options)
    end
  end

  # A format that has no parts, such as one spelled out, or whose parts are
  # not the whole of what is written, such as one with a `:wrapper`, has its
  # ends written in full.
  defp affixed_string(
         {first_string, last_string} = strings,
         numbers,
         range_options,
         patterns,
         options
       ) do
    if collapsible?(strings, numbers, options) do
      with {:ok, parts} <- to_parts_of(numbers, range_options, patterns, options) do
        {:ok, joined(parts)}
      end
    else
      touching =
        {Regex.match?(@ends_with_digit, first_string),
         Regex.match?(@starts_with_digit, last_string)}

      pattern = spaced(patterns.range, touching)
      {:ok, wrapped_string(substituted(Tuple.to_list(strings), pattern), range_options, patterns)}
    end
  end

  defp collapsible?({first_string, last_string}, {first, last}, options) do
    written_in_parts?(first_string, first, options) and
      written_in_parts?(last_string, last, options)
  end

  defp written_in_parts?(string, number, options) do
    case Localize.Number.to_parts(number, options) do
      {:ok, parts} -> joined(parts) == string
      {:error, _exception} -> false
    end
  end

  defp to_parts_of({first, last}, range_options, patterns, options) do
    with {:ok, first_parts} <- Localize.Number.to_parts(first, options),
         {:ok, last_parts} <- Localize.Number.to_parts(last, options) do
      range_parts({first_parts, last_parts}, {first, last}, range_options, patterns, options)
    end
  end

  defp wrapped_string(range, %{approximate: true}, patterns) do
    substituted([range], patterns.approximately)
  end

  defp wrapped_string(range, _range_options, _patterns) do
    range
  end

  defp approximate_string(string, number, patterns, options) do
    if written_in_parts?(string, number, options) do
      with {:ok, parts} <- Localize.Number.to_parts(number, options) do
        {:ok, joined(approximate_parts(parts, number, patterns, options))}
      end
    else
      {:ok, substituted([string], patterns.approximately)}
    end
  end

  defp substituted(values, pattern) do
    values
    |> Localize.Substitution.substitute(pattern)
    |> IO.iodata_to_binary()
  end

  defp joined(parts) do
    Enum.map_join(parts, & &1.value)
  end

  defp digits_at_both_ends?(string) do
    Regex.match?(@digits_at_both_ends, string)
  end

  # ── Parts ────────────────────────────────────────────────────

  # Two ends have the same parts when they are written the same, as the parts
  # concatenate to the formatted number.
  defp range_parts({parts, parts}, {first, _last}, _range_options, patterns, options) do
    {:ok, put_source(approximate_parts(parts, first, patterns, options), :shared)}
  end

  # A currency's name follows the plural category of the range and not of
  # either end, "1.00 – 2.00 US dollars", so the range of numbers is written
  # into the pattern for the name, as a range of units is.
  defp range_parts(_ends, numbers, %{collapse: :auto} = range_options, patterns, options)
       when options.format in @long_formats do
    with {:ok, number_options} <- Formatter.Currency.number_options(options),
         {:ok, parts} <- to_parts_of(numbers, range_options, patterns, number_options),
         {:ok, category} <- range_category(numbers, number_options) do
      Formatter.Currency.named_parts(parts, category, options)
    end
  end

  defp range_parts(ends, numbers, range_options, patterns, _options) do
    {first_parts, last_parts} = collapsed(ends, numbers, range_options)

    pattern =
      spaced(patterns.range, {ends_with_digit?(first_parts), starts_with_digit?(last_parts)})

    parts =
      Localize.Substitution.substitute_parts(
        [put_source(first_parts, :start_range), put_source(last_parts, :end_range)],
        pattern
      )

    {:ok, wrapped_parts(parts, range_options, patterns)}
  end

  defp wrapped_parts(parts, %{approximate: true}, patterns) do
    [parts]
    |> Localize.Substitution.substitute_parts(patterns.approximately, :approximately_sign)
    |> put_default_source(:shared)
  end

  defp wrapped_parts(parts, _range_options, _patterns) do
    put_default_source(parts, :shared)
  end

  defp range_category({first, last}, options) do
    PluralRule.Range.plural_rule_for(
      Localize.Number.source_number(first, options),
      Localize.Number.source_number(last, options),
      options.locale
    )
  end

  defp put_source(parts, source) do
    Enum.map(parts, &Map.put(&1, :source, source))
  end

  defp put_default_source(parts, source) do
    Enum.map(parts, &Map.put_new(&1, :source, source))
  end

  # ── Collapsing ───────────────────────────────────────────────

  # A unit both ends begin with is taken from the last, and one both end with
  # from the first, so that what remains is on the outside.
  defp collapsed(ends, _numbers, %{collapse: :none}) do
    ends
  end

  defp collapsed({first_parts, last_parts} = ends, {first, last}, _range_options) do
    if sign_in_literals?(first_parts, first) or sign_in_literals?(last_parts, last) do
      ends
    else
      first_parts = Enum.flat_map(first_parts, &space_apart/1)
      last_parts = Enum.flat_map(last_parts, &space_apart/1)
      prefix = shared_prefix(first_parts, last_parts)
      suffix = shared_suffix(first_parts, last_parts)

      if worth_collapsing?(prefix ++ suffix) do
        {Enum.drop(first_parts, -length(suffix)), Enum.drop(last_parts, length(prefix))}
      else
        ends
      end
    end
  end

  # The space between a compact form and a unit after it belongs to the unit,
  # as the space between a number and its unit does. A compact pattern keeps
  # it: "3" and " k " and "€".
  defp space_apart(%{type: :compact, value: value} = part) do
    case Regex.run(@compact_and_space, value, capture: :all_but_first) do
      [compact, space] -> [%{part | value: compact}, %{part | type: :literal, value: space}]
      nil -> [part]
    end
  end

  defp space_apart(part) do
    [part]
  end

  # An accounting format writes a negative number in parentheses, which are
  # its sign.
  defp sign_in_literals?(parts, number) do
    negative?(number) and not Enum.any?(parts, &(&1.type == :minus_sign))
  end

  defp negative?(%Decimal{sign: sign}) do
    sign == -1
  end

  defp negative?(number) do
    number < 0
  end

  defp shared_prefix(first_parts, last_parts) do
    {prefix, rest} = Enum.split_while(first_parts, &unit_part?/1)
    {last_prefix, last_rest} = Enum.split_while(last_parts, &unit_part?/1)

    cond do
      prefix != last_prefix -> []
      Enum.all?(prefix, &direction_mark?/1) and (signed?(rest) or signed?(last_rest)) -> []
      true -> prefix
    end
  end

  defp shared_suffix(first_parts, last_parts) do
    suffix = trailing_unit(first_parts)

    if suffix == trailing_unit(last_parts) do
      suffix
    else
      []
    end
  end

  defp trailing_unit(parts) do
    parts
    |> Enum.reverse()
    |> Enum.take_while(&unit_part?/1)
    |> Enum.reverse()
  end

  # The space between a number and its unit belongs to the unit. A compact
  # pattern keeps that space, or a direction mark, in a part of its own:
  # "EUR" and "\u00A0" and "5" and "K".
  defp unit_part?(%{type: :literal}) do
    true
  end

  defp unit_part?(%{type: :compact, value: value}) do
    Regex.match?(@blank, value)
  end

  defp unit_part?(%{type: type}) do
    type in @unit_types
  end

  defp direction_mark?(%{value: value}) do
    Regex.match?(@direction_marks, value)
  end

  defp signed?([%{type: type} | _rest]) do
    type in [:minus_sign, :plus_sign]
  end

  defp signed?([]) do
    false
  end

  defp worth_collapsing?(parts) do
    not Enum.all?(parts, &direction_mark?/1) and String.length(joined(parts)) > 1
  end

  # ── Spacing ──────────────────────────────────────────────────

  # TR35 puts a no-break space on both sides of the range pattern where
  # either end meets it with anything but a digit, unless the pattern has
  # its own.
  defp spaced(pattern, {true, true}) do
    pattern
  end

  defp spaced([0, separator, 1], _touching) do
    [0, leading_space(separator) <> separator <> trailing_space(separator), 1]
  end

  defp spaced(pattern, _touching) do
    pattern
  end

  defp leading_space(separator) do
    space_unless(Regex.match?(@starts_with_space, separator))
  end

  defp trailing_space(separator) do
    space_unless(Regex.match?(@ends_with_space, separator))
  end

  defp space_unless(true) do
    ""
  end

  defp space_unless(false) do
    @no_break_space
  end

  defp starts_with_digit?([%{type: type} | _rest]) do
    type in @digit_types
  end

  defp starts_with_digit?([]) do
    false
  end

  defp ends_with_digit?(parts) do
    parts
    |> Enum.take(-1)
    |> starts_with_digit?()
  end

  # ── Approximate numbers ──────────────────────────────────────

  # TR35 writes the approximately sign where the number's minus sign goes,
  # before a sign the number has: "~5", "~-5", and "US$ ~3,00" in Dutch,
  # which writes "US$ -3,00".
  defp approximate_parts(parts, number, patterns, options) do
    case approximately_sign(options) do
      {:ok, sign} ->
        put_approximately_sign(parts, number, sign, options)

      _no_sign ->
        Localize.Substitution.substitute_parts(
          [parts],
          patterns.approximately,
          :approximately_sign
        )
    end
  end

  # CLDR gives Wolof a hyphen for its approximately sign, which would write
  # 5 as "-5": a sign that is also the minus sign is not used.
  defp approximately_sign(%Options{locale: language_tag, symbols: symbols}) do
    with {:ok, %Symbol{approximately_sign: sign, minus_sign: minus_sign}} <-
           number_symbols(symbols, language_tag) do
      if is_binary(sign) and sign != minus_sign do
        {:ok, sign}
      else
        :error
      end
    end
  end

  defp number_symbols(%Symbol{} = symbols, _language_tag) do
    {:ok, symbols}
  end

  # An algorithmic number system has no symbols, and uses those of the
  # locale's own system.
  defp number_symbols(_none, language_tag) do
    with {:ok, number_system} <- System.number_system_from_locale(language_tag) do
      Symbol.number_symbols_for(language_tag, number_system)
    end
  end

  defp put_approximately_sign(parts, number, sign, options) do
    sign_part = %{type: :approximately_sign, value: sign}

    if Enum.any?(parts, &sign_part?/1) do
      Enum.flat_map(parts, &before_sign(&1, sign_part))
    else
      signed_layout(parts, number, sign_part, options)
    end
  end

  defp before_sign(part, approximately_part) do
    if sign_part?(part) do
      [approximately_part, part]
    else
      [part]
    end
  end

  defp sign_part?(%{type: type}) do
    type in [:minus_sign, :plus_sign]
  end

  # The place of the sign is read from the negative number. Its digits are
  # not used, since a rounding mode such as `:ceiling` rounds it otherwise.
  defp signed_layout(parts, number, sign_part, options) do
    layout = negative_layout(number, options)

    if Enum.any?(layout, &(&1.type == :minus_sign)) do
      layout
      |> with_digits_of(parts)
      |> Enum.map(&approximately_for_minus(&1, sign_part))
    else
      [sign_part | parts]
    end
  end

  defp negative_layout(number, options) do
    case Localize.Number.to_parts(negated(number), options) do
      {:ok, parts} -> parts
      {:error, _exception} -> []
    end
  end

  defp approximately_for_minus(%{type: :minus_sign}, sign_part) do
    sign_part
  end

  defp approximately_for_minus(part, _sign_part) do
    part
  end

  defp with_digits_of(layout, parts) do
    {before_number, rest} = Enum.split_while(layout, &affix_part?/1)
    {_layout_number, after_number} = split_after_number(rest)
    {_before, number_and_after} = Enum.split_while(parts, &affix_part?/1)
    {number, _after} = split_after_number(number_and_after)
    before_number ++ number ++ after_number
  end

  defp split_after_number(parts) do
    affix_length =
      parts
      |> Enum.reverse()
      |> Enum.take_while(&affix_part?/1)
      |> length()

    Enum.split(parts, length(parts) - affix_length)
  end

  defp affix_part?(part) do
    unit_part?(part) or sign_part?(part)
  end

  defp negated(%Decimal{} = number) do
    Decimal.negate(number)
  end

  defp negated(0) do
    Decimal.new("-0")
  end

  defp negated(number) do
    -number
  end
end
