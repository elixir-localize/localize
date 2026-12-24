defmodule Localize.Number.Format.Compiler do
  @moduledoc """
  Compiles number format patterns into metadata for fast runtime
  interpretation.

  Number format patterns like `"#,##0.###"` or `"¤#,##0.00"` are
  parsed using a leex/yecc lexer-parser and then analysed to
  extract formatting metadata (digit counts, grouping, rounding,
  etc.) into a `Localize.Number.Format.Meta` struct.

  """

  import Kernel, except: [length: 1]
  alias Localize.Number.Format.Meta

  @decimal_separator "."
  @grouping_separator ","
  @significant_digit "@"
  @digit_omit_zeroes "#"
  @digits "[0-9]"
  @default_pad_char " "
  @default_round_nearest 0
  @max_integer_digits 0
  @min_integer_digits 1
  @min_fraction_digits 0

  @rounding_pattern "[" <> @digit_omit_zeroes <> @significant_digit <> @grouping_separator <> "]"

  @integer_digits "(?<integer>[@#0-9,]+)"

  @fraction_digits "([.](?<fraction>[#0-9,]+))?"

  @exponent "([Ee](?<exponent_sign>[+-])?(?<exponent_digits>[0-9]+))?"

  @format_regex @integer_digits <> @fraction_digits <> @exponent

  @digits_match "(?<digits>" <> @digits <> "+)"

  @hashes_match "(?<hashes>[" <> @digit_omit_zeroes <> "]+)"

  @min_significant_digits "(?<ats>" <> @significant_digit <> "+)"

  @max_significant_digits "(?<hashes>" <> @digit_omit_zeroes <> "*)?"

  @leading_digits "([" <> @digit_omit_zeroes <> @grouping_separator <> "]*)?"

  @significant_digits_match @leading_digits <> @min_significant_digits <> @max_significant_digits

  # ── Compiled regexes ────────────────────────────────────────
  #
  # These patterns are composed from module attributes, so they cannot
  # be written as `~r//` sigil literals, and on OTP 29 a compiled regex
  # cannot be stored as a module-attribute constant either. The
  # interpolating sigil `~r/#{@attr}/` recompiles the pattern on every
  # call, which dominated `format_to_metadata/1` (Regex.compile is
  # ~1-2us each, and `analyse/2` runs eight of them). They are instead
  # compiled once into `:persistent_term` — at supervisor start via
  # `precompile_regexes/0`, while the term table is still small — and
  # read on every use. A direct caller that skips application start
  # falls back to a one-time lazy compile.
  @regex_sources %{
    format: @format_regex,
    digits: @digits_match,
    hashes: @hashes_match,
    significant: @significant_digits_match,
    rounding: @rounding_pattern
  }

  # ── Placeholder symbols ──────────────────────────────────────

  @doc false
  def placeholder(:decimal) do
    "."
  end

  def placeholder(:group) do
    ","
  end

  def placeholder(:exponent) do
    "E"
  end

  def placeholder(:plus) do
    "+"
  end

  def placeholder(:minus) do
    "-"
  end

  def placeholder(:currency) do
    "¤"
  end

  def placeholder(:exponent_sign) do
    "+"
  end

  # ── Tokenize and parse ──────────────────────────────────────

  @doc """
  Tokenizes a number format definition string.

  ### Arguments

  * `definition` is a number format pattern string.

  ### Returns

  * `{:ok, tokens, end_line}` or an error tuple.

  ### Examples

      iex> Localize.Number.Format.Compiler.tokenize("0.00")
      {:ok, [{:format, 1, ~c"0.00"}], 1}

  """
  @spec tokenize(String.t()) :: {:ok, list(), integer()} | {:error, term(), integer()}
  def tokenize(definition) when is_binary(definition) do
    if String.valid?(definition) do
      definition
      |> String.to_charlist()
      |> :localize_decimal_formats_lexer.string()
    else
      {:error, Localize.Utils.Helpers.invalid_value(definition, "a UTF-8 number format string"),
       1}
    end
  end

  def tokenize(definition) do
    {:error, Localize.Utils.Helpers.invalid_value(definition, "a number format string"), 1}
  end

  @doc """
  Parses a number format definition into a keyword list of
  positive and negative format elements.

  ### Arguments

  * `definition` is a number format pattern string or a
    list of tokens from `tokenize/1`.

  ### Returns

  * `{:ok, format}` where `format` is a keyword list with
    `:positive` and `:negative` keys.

  * `{:error, reason}` if parsing fails.

  ### Examples

      iex> {:ok, parsed} = Localize.Number.Format.Compiler.parse("#,##0.###")
      iex> parsed[:positive]
      [format: "#,##0.###"]

  """
  @spec parse(String.t() | list()) :: {:ok, Keyword.t()} | {:error, term()}
  def parse(tokens) when tokens == [] or (is_list(tokens) and is_tuple(hd(tokens))) do
    :localize_decimal_formats_parser.parse(tokens)
  end

  def parse("") do
    {:error, invalid_value("", "a number format pattern that is not empty")}
  end

  # A pattern with characters no lexer rule accepts, such as a lone quote or
  # a trailing pad marker, is an error rather than a raised MatchError.
  def parse(definition) when is_binary(definition) do
    case tokenize(definition) do
      {:ok, tokens, _end_line} ->
        :localize_decimal_formats_parser.parse(tokens)

      {:error, %{__exception__: true} = exception, _end_line} ->
        {:error, exception}

      {:error, descriptor, _end_line} ->
        {:error, descriptor}
    end
  end

  def parse(nil) do
    {:error, invalid_value(nil, "a format string or token list")}
  end

  def parse(definition) do
    {:error, invalid_value(definition, "a format string or token list")}
  end

  # ── Compile ──────────────────────────────────────────────────

  @doc """
  Compiles a number format definition into metadata.

  Parses the format string, analyses it, and returns the
  metadata struct used to drive number formatting.

  ### Arguments

  * `definition` is a number format pattern string.

  ### Returns

  * `{:ok, meta}` where `meta` is a `Localize.Number.Format.Meta.t()`.

  * `{:error, reason}` if parsing fails.

  ### Examples

      iex> {:ok, meta} = Localize.Number.Format.Compiler.compile("#,##0.###")
      iex> meta.fractional_digits
      %{min: 0, max: 3}
      iex> meta.grouping
      %{integer: %{first: 3, rest: 3}, fraction: %{first: 0, rest: 0}}

  """
  @spec compile(String.t()) :: {:ok, Meta.t()} | {:error, Exception.t()}
  def compile(definition) when is_binary(definition) do
    with {:ok, format} <- parsed_format(definition) do
      format_to_metadata(format)
    end
  end

  def compile(definition) do
    {:error, invalid_value(definition, "a format string")}
  end

  # The parser reports a position and a token list, which reads as a message
  # naming the compiler.
  defp parsed_format(definition) do
    case parse(definition) do
      {:ok, format} ->
        {:ok, format}

      {:error, {_line, _parser, [message, context]}} ->
        {:error, unparseable(definition, "#{message}#{Enum.join(context)}")}

      {:error, exception} ->
        {:error, exception}
    end
  end

  @doc """
  Extracts metadata from a parsed format.

  ### Arguments

  * `format` is either a format pattern string or a parsed
    keyword list from `parse/1`.

  ### Returns

  * `{:ok, meta}` where `meta` is a `Localize.Number.Format.Meta.t()`.

  ### Examples

      iex> {:ok, meta} = Localize.Number.Format.Compiler.format_to_metadata("0.00")
      iex> meta.fractional_digits
      %{min: 2, max: 2}

  """
  @spec format_to_metadata(String.t() | Keyword.t()) :: {:ok, Meta.t()} | {:error, Exception.t()}
  def format_to_metadata(format) when is_binary(format) do
    case parse(format) do
      {:ok, parsed} ->
        format_to_metadata(parsed)

      {:error, {_line, :localize_decimal_formats_lexer, {:illegal, chars}}} ->
        {:error, unparseable(format, "illegal characters #{inspect(List.to_string(chars))}")}

      {:error, {_line, _parser, [message, context]}} ->
        {:error, unparseable(format, "#{message}#{Enum.join(context)}")}

      {:error, %{__exception__: true} = exception} ->
        {:error, exception}

      {:error, descriptor} ->
        {:error, unparseable(format, inspect(descriptor))}
    end
  end

  def format_to_metadata(format) when is_list(format) do
    with {:ok, positive_format} <- positive_format(format),
         metadata = analyse(format, positive_format),
         :ok <- validate_scientific_constraints(metadata) do
      {:ok, metadata}
    end
  end

  def format_to_metadata(format) do
    {:error, invalid_value(format, "a format string or parsed format")}
  end

  # A literal-only format such as "mille" has no `:format` placeholder, so
  # only the `:positive` list itself is required.
  defp positive_format(format) do
    case Keyword.get(format, :positive) do
      positive when is_list(positive) -> {:ok, Keyword.get(positive, :format)}
      _other -> {:error, invalid_value(format, "a parsed format")}
    end
  end

  @doc """
  Same as `format_to_metadata/1` but raises on error.

  ### Arguments

  * `format` is either a format pattern string or a parsed
    keyword list.

  ### Returns

  * A `Localize.Number.Format.Meta.t()` struct.

  ### Raises

  * Raises `ArgumentError` if the format cannot be parsed.

  ### Examples

      iex> meta = Localize.Number.Format.Compiler.format_to_metadata!("#,##0.###")
      iex> meta.integer_digits
      %{min: 1, max: 0}

  """
  @spec format_to_metadata!(String.t() | Keyword.t()) :: Meta.t()
  def format_to_metadata!(format) do
    case format_to_metadata(format) do
      {:ok, metadata} -> metadata
      {:error, reason} -> raise ArgumentError, Exception.message(reason)
    end
  end

  @doc """
  Returns a regex that can be used to split a number format
  or number string into integer, fraction, and exponent parts.

  ### Returns

  * A `t:Regex.t/0` with the named captures `integer`, `fraction`,
    `exponent_sign`, and `exponent_digits`.

  ### Examples

      iex> regex = Localize.Number.Format.Compiler.number_match_regex()
      iex> Regex.named_captures(regex, "1234.567")["fraction"]
      "567"

  """

  @spec number_match_regex() :: Regex.t()
  def number_match_regex do
    format_re()
  end

  # ── Analysis ─────────────────────────────────────────────────

  defp analyse(format, positive_format) do
    format_parts = split_format(positive_format)

    min_int = required_integer_digits(format_parts)
    max_int = max_integer_digits(format_parts)

    meta =
      struct!(Meta,
        integer_digits: %{min: min_int, max: max_int},
        fractional_digits: %{
          min: required_fraction_digits(format_parts),
          max: optional_fraction_digits(format_parts) + required_fraction_digits(format_parts)
        },
        significant_digits: significant_digits(format_parts),
        exponent_digits: exponent_digits(format_parts),
        exponent_sign: exponent_sign(format_parts),
        engineering_grouping: engineering_grouping(format_parts, min_int, max_int),
        scientific_rounding: scientific_rounding(format_parts),
        grouping: grouping(format_parts),
        round_nearest: round_nearest(format_parts),
        padding_length: padding_length(format[:positive][:pad], format),
        padding_char: padding_char(format),
        multiplier: multiplier(format),
        currency: currency_location(format[:positive]),
        format: format
      )

    reconcile_significant_and_scientific_digits(meta)
  end

  # ── Format splitting ─────────────────────────────────────────

  defp split_format(nil) do
    %{}
  end

  defp split_format(format) do
    parts = Regex.named_captures(format_re(), format)

    parts
    |> Map.put("compact_integer", String.replace(parts["integer"], @grouping_separator, ""))
    |> Map.put("compact_fraction", String.replace(parts["fraction"], @grouping_separator, ""))
  end

  # ── Integer digit extraction ────────────────────────────────

  defp required_integer_digits(%{"compact_integer" => integer_format}) do
    if captures = Regex.named_captures(digits_re(), integer_format) do
      String.length(captures["digits"])
    else
      @min_integer_digits
    end
  end

  defp required_integer_digits(_) do
    @min_integer_digits
  end

  # For non-scientific patterns we leave `max_integer_digits` at 0 — the
  # sentinel meaning "no upper limit", consumed by
  # `Localize.Utils.Digits.truncate_integer/2` in the decimal formatter.
  #
  # For scientific patterns (`E` present) TR35 uses the count of integer
  # placeholders in the pattern to drive both the mantissa width and the
  # engineering grouping. For `0.###E0` it is 1 (scientific); for
  # `##0.###E0` it is 3 (engineering with exponent ≡ 0 mod 3); for
  # `00.###E0` it is 2 (fixed-width mantissa, exponent shift = min - 1).
  #
  # Significant-digit patterns (`@@##E0`) are handled by
  # `reconcile_significant_and_scientific_digits/1` after analysis; we do
  # not count `@` placeholders here because TR35 forces those to a
  # 1-integer-digit mantissa regardless of the `@` count.
  defp max_integer_digits(format_parts) do
    cond do
      exponent_digits(format_parts) == 0 -> @max_integer_digits
      has_significant_placeholder?(format_parts) -> @max_integer_digits
      true -> pattern_integer_placeholder_count(format_parts)
    end
  end

  defp has_significant_placeholder?(%{"compact_integer" => integer_format})
       when is_binary(integer_format) do
    String.contains?(integer_format, @significant_digit)
  end

  defp has_significant_placeholder?(_) do
    false
  end

  defp pattern_integer_placeholder_count(%{"compact_integer" => integer_format})
       when is_binary(integer_format) do
    String.length(integer_format)
  end

  defp pattern_integer_placeholder_count(_) do
    0
  end

  # TR35 engineering rule (one sentence): when `maxIntegerDigits >
  # minIntegerDigits`, the exponent is forced to a multiple of
  # `maxIntegerDigits`. Otherwise the format is pure scientific (mantissa
  # has exactly `minIntegerDigits` integer digits) and no grouping
  # constraint applies, so we return 0.
  defp engineering_grouping(format_parts, min_int, max_int) do
    cond do
      exponent_digits(format_parts) == 0 -> 0
      max_int > min_int -> max_int
      true -> 0
    end
  end

  # ── Fraction digit extraction ───────────────────────────────

  defp required_fraction_digits(%{"compact_fraction" => nil}) do
    0
  end

  defp required_fraction_digits(%{"compact_fraction" => fraction_format}) do
    if captures = Regex.named_captures(digits_re(), fraction_format) do
      String.length(captures["digits"])
    else
      @min_fraction_digits
    end
  end

  defp required_fraction_digits(_) do
    @min_fraction_digits
  end

  defp optional_fraction_digits(%{"compact_fraction" => ""}) do
    0
  end

  defp optional_fraction_digits(%{"compact_fraction" => fraction_format}) do
    if captures = Regex.named_captures(hashes_re(), fraction_format) do
      String.length(captures["hashes"])
    else
      0
    end
  end

  defp optional_fraction_digits(_) do
    0
  end

  # ── Exponent extraction ────────────────────────────────────

  defp exponent_digits(%{"exponent_digits" => ""}) do
    0
  end

  defp exponent_digits(%{"exponent_digits" => exp}) do
    String.length(exp)
  end

  defp exponent_digits(_) do
    0
  end

  @doc false
  def exponent_sign(%{"exponent_sign" => ""}) do
    false
  end

  def exponent_sign(%{"exponent_sign" => _}) do
    true
  end

  def exponent_sign(_) do
    false
  end

  # ── Scientific rounding ────────────────────────────────────

  defp scientific_rounding(%{"exponent_digits" => ""}) do
    0
  end

  # TR35 §Scientific Notation: the most significant digits a mantissa shows.
  # With a decimal point, the zeros before it plus the digits after it, or
  # one plus the digits after it when the mantissa has no zero at all;
  # without a point, the zeros, or no limit when there are none. So `0.##E0`
  # and `#.##E0` show three, `#.0#E0` two, `##0.##E0` three and `#E0` any
  # number. Zero stands for no limit.
  defp scientific_rounding(%{
         "compact_integer" => integer_format,
         "compact_fraction" => fraction_format
       }) do
    zeros_before_point = count_zeros(integer_format)
    digits_after_point = String.length(fraction_format)
    mantissa_has_zero? = zeros_before_point > 0 or String.contains?(fraction_format, "0")

    cond do
      digits_after_point > 0 and mantissa_has_zero? -> zeros_before_point + digits_after_point
      digits_after_point > 0 -> 1 + digits_after_point
      true -> zeros_before_point
    end
  end

  defp scientific_rounding(_) do
    0
  end

  defp count_zeros(format) do
    for <<byte <- format>>, byte == ?0, reduce: 0 do
      count -> count + 1
    end
  end

  # ── Grouping extraction ────────────────────────────────────

  defp grouping(%{"integer" => integer_format, "fraction" => fraction_format}) do
    %{integer: integer_grouping(integer_format), fraction: fraction_grouping(fraction_format)}
  end

  defp grouping(_) do
    %{
      integer: %{first: @max_integer_digits, rest: @max_integer_digits},
      fraction: %{first: @max_integer_digits, rest: @max_integer_digits}
    }
  end

  defp integer_grouping(format) do
    [_drop | groups] = String.split(format, @grouping_separator)

    grouping =
      groups
      |> Enum.reverse()
      |> Enum.slice(0..1)
      |> Enum.map(&String.length/1)

    case grouping do
      [first, rest] -> %{first: first, rest: rest}
      [first] -> %{first: first, rest: first}
      _ -> %{first: @max_integer_digits, rest: @max_integer_digits}
    end
  end

  defp fraction_grouping(format) do
    case String.split(format, @grouping_separator) do
      [_] -> %{first: @max_integer_digits, rest: @max_integer_digits}
      [group | _] -> %{first: String.length(group), rest: String.length(group)}
    end
  end

  # ── Significant digits ─────────────────────────────────────

  defp significant_digits(%{
         "compact_integer" => integer_format,
         "compact_fraction" => fraction_format
       }) do
    format = integer_format <> fraction_format

    if captures = Regex.named_captures(significant_re(), format) do
      minimum = String.length(captures["ats"])
      maximum = minimum + String.length(captures["hashes"])
      %{min: minimum, max: maximum}
    else
      %{min: 0, max: 0}
    end
  end

  defp significant_digits(_) do
    %{min: 0, max: 0}
  end

  # ── Rounding ───────────────────────────────────────────────

  defp round_nearest(%{"integer" => integer_format, "fraction" => fraction_format}) do
    format =
      (integer_format <> @decimal_separator <> fraction_format)
      |> String.replace(rounding_re(), "")
      |> String.trim_trailing(@decimal_separator)

    increment(Decimal.parse(format))
  end

  defp round_nearest(_) do
    @default_round_nearest
  end

  # A pattern's increment is read exactly, as the `Decimal` its digits write,
  # so "#,##0.05" rounds to 0.05 itself, not to the float nearest it. Zero is
  # none.
  defp increment({%Decimal{coef: coef} = increment, ""}) when is_integer(coef) and coef > 0 do
    increment
  end

  defp increment(_parsed) do
    @default_round_nearest
  end

  # ── Padding ────────────────────────────────────────────────

  defp padding_length(nil, _format) do
    0
  end

  defp padding_length(_pad, format) do
    pattern_length(format[:positive][:format])
  end

  # A literal-only pattern such as "*xa" has a pad and no digits, so there
  # is nothing to pad to.
  defp pattern_length(nil) do
    0
  end

  defp pattern_length(pattern) do
    String.length(pattern)
  end

  @doc false
  def padding_char(format) do
    format[:positive][:pad] || @default_pad_char
  end

  # ── Multiplier ─────────────────────────────────────────────

  defp multiplier(format) do
    cond do
      Keyword.has_key?(format[:positive], :percent) -> 100
      Keyword.has_key?(format[:positive], :permille) -> 1000
      true -> 1
    end
  end

  # ── Currency location ──────────────────────────────────────

  defp currency_location([{:currency, count} | _rest]) do
    %{location: :first, symbol_count: count}
  end

  defp currency_location(parts) do
    location =
      Enum.reduce_while(parts, 0, fn
        {:currency, count}, offset -> {:halt, %{location: offset, symbol_count: count}}
        _other, offset -> {:cont, offset + 1}
      end)

    if location == 0 do
      nil
    else
      adjust_location(location, Kernel.length(parts))
    end
  end

  defp adjust_location(%{location: offset} = location, count) when count == offset + 1 do
    %{location | location: :last}
  end

  defp adjust_location(location, _count) do
    location
  end

  # ── Scientific-pattern validation ──────────────────────────

  # TR35 forbids grouping separators in scientific patterns:
  # `#,##0.###E0` is a malformed format. The grouping decision is
  # made on the mantissa (which has only `min..max` integer digits,
  # at most), so the comma is silently ignored at output time and the
  # result is misleading. Reject these patterns at compile time with a
  # clear error so the caller can fix the pattern rather than
  # debugging a wrong value at runtime.
  #
  # **Breaking change in 0.41.0.** Patterns like `#,##0.###E0` that
  # previously silently round-tripped to the no-grouping form will now
  # return `{:error, …}` from `Localize.Number.to_string/2`.
  defp validate_scientific_constraints(%Meta{exponent_digits: 0}) do
    :ok
  end

  defp validate_scientific_constraints(%Meta{
         exponent_digits: e,
         grouping: %{integer: %{first: first}}
       })
       when e > 0 and first > 0 do
    {:error,
     Localize.FormatError.exception(
       reason: :invalid_number_pattern,
       detail:
         "scientific number patterns must not contain a grouping separator. " <>
           "TR35 disallows grouping in scientific patterns because the mantissa " <>
           "never has enough integer digits to trigger a group; the separator is " <>
           "silently ignored at output time and the result is misleading. " <>
           "Remove the comma from the pattern, or use a non-scientific pattern."
     )}
  end

  defp validate_scientific_constraints(_meta) do
    :ok
  end

  # ── Reconciliation ──────────────────────────────────────────

  # TR35 significant-digit scientific patterns. Per the spec, `@@###E0`
  # is equivalent to `0.0###E0` with the integer part fixed at 1 digit
  # and the fraction width = (max_sig - 1). Apply the canonical
  # transformation here so the runtime formatter — which already
  # handles `integer_digits`, `fractional_digits`, and
  # `scientific_rounding` — does not need a separate `@`-aware branch.
  #
  #   integer_digits       → %{min: 1, max: 1}
  #   fractional_digits    → %{min: min_sig - 1, max: max_sig - 1}
  #   significant_digits   → cleared (so `round_to_significant_digits/2`
  #                          is a no-op; mantissa rounding flows via
  #                          `scientific_rounding`)
  #   engineering_grouping → 0 (max == min, no engineering shift)
  #   scientific_rounding  → max_sig (the TR35 "n+1 significant digits"
  #                          rule, where n is max fraction = max_sig - 1)
  defp reconcile_significant_and_scientific_digits(%Meta{} = meta) do
    if meta.significant_digits[:min] > 0 && meta.exponent_digits > 0 do
      min_sig = meta.significant_digits[:min]
      max_sig = meta.significant_digits[:max]

      %{
        meta
        | integer_digits: %{min: 1, max: 1},
          fractional_digits: %{min: max(min_sig - 1, 0), max: max(max_sig - 1, 0)},
          significant_digits: %{min: 0, max: 0},
          engineering_grouping: 0,
          scientific_rounding: max_sig
      }
    else
      meta
    end
  end

  @doc false
  defp invalid_value(value, expected) do
    Localize.Utils.Helpers.invalid_value(value, expected)
  end

  # The yecc parser and the leex lexer report a position and a token list
  # rather than an exception, which reads as a message naming the compiler.
  defp unparseable(definition, detail) do
    Localize.ParseError.exception(
      input: definition,
      reason: :unexpected_input,
      detail: "Decimal format compiler: #{detail}"
    )
  end

  @doc false
  @spec precompile_regexes() :: :ok
  def precompile_regexes do
    Enum.each(@regex_sources, fn {key, source} ->
      :persistent_term.put({__MODULE__, :regex, key}, Regex.compile!(source))
    end)
  end

  defp format_re do
    regex(:format)
  end

  defp digits_re do
    regex(:digits)
  end

  defp hashes_re do
    regex(:hashes)
  end

  defp significant_re do
    regex(:significant)
  end

  defp rounding_re do
    regex(:rounding)
  end

  defp regex(key) do
    case :persistent_term.get({__MODULE__, :regex, key}, nil) do
      nil ->
        compiled = Regex.compile!(Map.fetch!(@regex_sources, key))
        :persistent_term.put({__MODULE__, :regex, key}, compiled)
        compiled

      compiled ->
        compiled
    end
  end
end
