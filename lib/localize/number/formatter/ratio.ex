defmodule Localize.Number.Formatter.Ratio do
  @moduledoc """
  Formats numbers as rational fractions using CLDR rational format patterns.

  Rational fractions contain a numerator and denominator (e.g., ½) and
  may also have an integer part (e.g., 5½). The formatter supports
  three rendering preferences:

  * `:default` — fraction slash with visible space between integer
    and fraction (e.g., "5 1⁄2").

  * `:super_sub` — superscript numerator and subscript denominator
    with zero-width joiner (e.g., "5⁠¹⁄₂").

  * `:precomposed` — Unicode vulgar fraction characters when
    available (e.g., "5½").

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.Substitution

  # From 2^53 up a float has no fraction, so neither has a number that size.
  @whole_float 9_007_199_254_740_992

  @superscript_map %{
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

  @subscript_map %{
    "0" => "₀",
    "1" => "₁",
    "2" => "₂",
    "3" => "₃",
    "4" => "₄",
    "5" => "₅",
    "6" => "₆",
    "7" => "₇",
    "8" => "₈",
    "9" => "₉"
  }

  @precomposed_map %{
    {1, 4} => "¼",
    {1, 2} => "½",
    {1, 7} => "⅐",
    {1, 9} => "⅑",
    {1, 10} => "⅒",
    {1, 3} => "⅓",
    {2, 3} => "⅔",
    {1, 5} => "⅕",
    {2, 5} => "⅖",
    {3, 5} => "⅗",
    {4, 5} => "⅘",
    {1, 6} => "⅙",
    {5, 6} => "⅚",
    {1, 8} => "⅛",
    {3, 8} => "⅜",
    {5, 8} => "⅝",
    {7, 8} => "⅞",
    {3, 4} => "¾"
  }

  @doc """
  Formats a number as a rational fraction string.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  * `:prefer` is a list of rendering preferences. Valid values
    are `:default`, `:super_sub`, and `:precomposed`. The default
    is `[:default]`.

  * `:max_denominator` is the largest permitted denominator.
    The default is `10`.

  * `:max_iterations` is the maximum number of continued fraction
    iterations. The default is `20`.

  * `:epsilon` is the tolerance, a number between 0 and 1, below
    which a fraction is treated as zero. The default is `1.0e-10`.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the number or an option is not valid,
    the number cannot be converted to a ratio, or locale data is
    unavailable.

  ### Examples

      iex> Localize.Number.Formatter.Ratio.to_ratio_string(0.5, locale: :en)
      {:ok, "1⁄2"}

      iex> Localize.Number.Formatter.Ratio.to_ratio_string(3.25, locale: :en)
      {:ok, "3\u202F1⁄4"}

  """
  @spec to_ratio_string(number() | Decimal.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_ratio_string(number, options \\ [])

  def to_ratio_string(number, options)
      when (is_number(number) or is_struct(number, Decimal)) and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    prefer = List.wrap(Keyword.get(options, :prefer, [:default]))
    epsilon = Keyword.get(options, :epsilon, 1.0e-10)

    ratio_options = [
      max_denominator: Keyword.get(options, :max_denominator, 10),
      max_iterations: Keyword.get(options, :max_iterations, 20),
      epsilon: epsilon
    ]

    number_options = Keyword.put_new(options, :locale, locale)

    with :ok <- validate_ratio_options(ratio_options),
         {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, number_system} <- Localize.Number.System.number_system_from_locale(language_tag),
         {:ok, formats} <- Localize.Number.Format.formats_for(language_tag, number_system),
         {:ok, rational_formats} <- extract_rational_formats(formats, language_tag),
         {:ok, symbols} <- Localize.Number.Symbol.number_symbols_for(language_tag, number_system) do
      # A number with no fraction to show formats as itself, exactly: an
      # integer of any size, a Decimal NaN or infinity or with no digits
      # after the point, and a float from 2^53 up, which has no fraction.
      if fractionless?(number) do
        Localize.Number.to_string(number, number_options)
      else
        rational_formats = Map.put(rational_formats, :minus_sign, symbols.minus_sign)
        ratio_string(number, rational_formats, prefer, ratio_options, number_options)
      end
    end
  end

  def to_ratio_string(_number, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def to_ratio_string(number, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(number, "a number or a Decimal")}
  end

  # `:max_denominator` and `:max_iterations` bound the continued-fraction
  # search, and `:epsilon` is the tolerance below which a fraction is zero.
  defp validate_ratio_options([]) do
    :ok
  end

  defp validate_ratio_options([{key, value} | rest])
       when key in [:max_denominator, :max_iterations] and is_integer(value) and value > 0 do
    validate_ratio_options(rest)
  end

  defp validate_ratio_options([{:epsilon, value} | rest])
       when is_number(value) and value > 0 and value < 1 do
    validate_ratio_options(rest)
  end

  defp validate_ratio_options([{:epsilon, value} | _rest]) do
    {:error,
     Localize.InvalidValueError.exception(
       value: value,
       expected: "a number between 0 and 1",
       context: "the :epsilon option"
     )}
  end

  defp validate_ratio_options([{key, value} | _rest]) do
    {:error,
     Localize.InvalidValueError.exception(
       value: value,
       expected: "a positive integer",
       context: "the #{inspect(key)} option"
     )}
  end

  # ── Private helpers ──────────────────────────────────────────

  defp extract_rational_formats(%{rational: nil}, language_tag) do
    {:error,
     Localize.ItemNotFoundError.exception(
       locale: language_tag,
       keys: [:rational]
     )}
  end

  defp extract_rational_formats(%{rational: rational}, _language_tag) do
    {:ok, rational}
  end

  defp fractionless?(number) when is_integer(number) do
    true
  end

  defp fractionless?(number) when is_float(number) do
    abs(number) >= @whole_float
  end

  defp fractionless?(%Decimal{coef: coef}) when coef in [:NaN, :inf] do
    true
  end

  defp fractionless?(%Decimal{exp: exp}) do
    exp >= 0
  end

  # A fraction within `:epsilon` of zero has no continued fraction to
  # render, so the number formats without one.
  defp ratio_string(number, rational_formats, prefer, ratio_options, number_options) do
    epsilon = ratio_options[:epsilon]

    case integer_and_fraction(number) do
      {0, fraction} when abs(fraction) < epsilon ->
        Localize.Number.to_string(number, number_options)

      {integer, fraction} when abs(fraction) < epsilon ->
        Localize.Number.to_string(integer, number_options)

      {integer, fraction} ->
        case whole_ratio(integer, fraction, ratio_options) do
          {:whole, whole} ->
            Localize.Number.to_string(whole, number_options)

          :fraction ->
            fraction_string(
              integer,
              fraction,
              rational_formats,
              prefer,
              ratio_options,
              number_options
            )
        end
    end
  end

  # A fraction whose nearest ratio is 0⁄n or n⁄n is no fraction: the number
  # is its integer, or the next integer away from zero. A negative number
  # nearest zero is a negative zero, which keeps its sign as it does in
  # `Localize.Number.to_string/2`.
  defp whole_ratio(integer, fraction, ratio_options) do
    ratio = Localize.Utils.Math.float_to_ratio(abs(fraction), ratio_options)
    ratio_whole(integer, fraction < 0, ratio)
  end

  @doc false
  # The number an integer and the nearest ratio to its fraction's magnitude
  # make when that ratio is 0⁄n or n⁄n, or `:fraction` when it is neither.
  @spec ratio_whole(integer(), boolean(), {non_neg_integer(), pos_integer()}) ::
          {:whole, integer() | Decimal.t()} | :fraction
  def ratio_whole(0, true, {0, _denominator}) do
    {:whole, Decimal.new(-1, 0, 0)}
  end

  def ratio_whole(integer, _negative, {0, _denominator}) do
    {:whole, integer}
  end

  def ratio_whole(integer, true, {denominator, denominator}) do
    {:whole, integer - 1}
  end

  def ratio_whole(integer, false, {denominator, denominator}) do
    {:whole, integer + 1}
  end

  def ratio_whole(_integer, _negative, _ratio) do
    :fraction
  end

  defp fraction_string(0, fraction, formats, prefer, ratio_options, number_options) do
    with {:ok, fraction_string} <-
           format_fraction(fraction, formats, prefer, ratio_options, number_options) do
      {:ok, signed_fraction(fraction, fraction_string, formats)}
    end
  end

  defp fraction_string(integer, fraction, formats, prefer, ratio_options, number_options) do
    format_integer_and_fraction(integer, fraction, formats, prefer, ratio_options, number_options)
  end

  # The integer and the fraction of a number that has a fraction to show.
  # A Decimal is split on its own digits, so its integer is exact at any
  # size and only the fraction, less than one, becomes a float.
  defp integer_and_fraction(number) when is_float(number) do
    integer = trunc(number)
    {integer, number - integer}
  end

  defp integer_and_fraction(%Decimal{coef: coef, exp: exp} = decimal) do
    if -exp > Localize.Utils.Digits.number_of_digits(coef) do
      {0, Localize.Utils.Decimal.to_float(decimal)}
    else
      split_decimal(decimal)
    end
  end

  defp split_decimal(decimal) do
    {integer, fraction} = decimal_parts(decimal)
    {integer, Localize.Utils.Decimal.to_float(fraction)}
  end

  @doc false
  # The integer of a `Decimal` with a negative exponent, toward zero, and
  # the fraction that remains, exactly and with the number's sign.
  @spec decimal_parts(Decimal.t()) :: {integer(), Decimal.t()}
  def decimal_parts(%Decimal{sign: sign, coef: coef, exp: exp}) do
    scale = Integer.pow(10, -exp)
    {sign * div(coef, scale), Decimal.new(sign, rem(coef, scale), exp)}
  end

  # A fraction with no integer before it carries the sign itself.
  defp signed_fraction(fraction, fraction_string, formats) when fraction < 0 do
    formats.minus_sign <> fraction_string
  end

  defp signed_fraction(_fraction, fraction_string, _formats) do
    fraction_string
  end

  defp format_integer_and_fraction(
         integer,
         fraction,
         formats,
         prefer,
         ratio_options,
         number_options
       ) do
    # The integer carries the sign, so the fraction is shown positive.
    with {:ok, integer_string} <- Localize.Number.to_string(integer, number_options),
         {:ok, fraction_string} <-
           format_fraction(abs(fraction), formats, prefer, ratio_options, number_options) do
      pattern =
        if :super_sub in prefer do
          formats.integer_and_rational_pattern.super_sub
        else
          formats.integer_and_rational_pattern.default
        end

      result = Substitution.substitute([integer_string, fraction_string], pattern)
      {:ok, IO.iodata_to_binary(result)}
    end
  end

  defp format_fraction(fraction, formats, prefer, ratio_options, number_options) do
    case Localize.Utils.Math.float_to_ratio(abs(fraction), ratio_options) do
      {numerator, denominator} ->
        prefer_precomposed? = :precomposed in prefer

        format_ratio(
          {numerator, denominator},
          formats,
          prefer,
          number_options,
          prefer_precomposed?
        )

      _other ->
        {:error,
         Localize.InvalidValueError.exception(
           value: fraction,
           expected: "a number convertible to a ratio",
           context: "Localize.Number.Formatter.Ratio.to_ratio_string/2"
         )}
    end
  end

  defp format_ratio({numerator, denominator}, _formats, _prefer, _number_options, true)
       when is_map_key(@precomposed_map, {numerator, denominator}) do
    {:ok, Map.fetch!(@precomposed_map, {numerator, denominator})}
  end

  defp format_ratio({numerator, denominator}, formats, prefer, number_options, _precomposed?) do
    with {:ok, numerator_string} <- Localize.Number.to_string(numerator, number_options),
         {:ok, denominator_string} <- Localize.Number.to_string(abs(denominator), number_options) do
      fraction_parts =
        [numerator_string, denominator_string]
        |> maybe_apply_super_subscript(:super_sub in prefer)

      pattern = formats.rational_pattern.default
      result = Substitution.substitute(fraction_parts, pattern)
      {:ok, IO.iodata_to_binary(result)}
    end
  end

  defp maybe_apply_super_subscript(parts, false) do
    parts
  end

  defp maybe_apply_super_subscript([numerator, denominator], true) do
    [map_superscript(numerator), map_subscript(denominator)]
  end

  defp map_superscript(string) do
    string
    |> String.graphemes()
    |> Enum.map(fn grapheme -> Map.get(@superscript_map, grapheme, grapheme) end)
    |> IO.iodata_to_binary()
  end

  defp map_subscript(string) do
    string
    |> String.graphemes()
    |> Enum.map(fn grapheme -> Map.get(@subscript_map, grapheme, grapheme) end)
    |> IO.iodata_to_binary()
  end
end
