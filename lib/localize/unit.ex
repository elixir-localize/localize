defmodule Localize.Unit do
  @moduledoc """
  Represents and formats CLDR units of measure.

  A `Localize.Unit` struct holds the original unit name string,
  its parsed AST representation, and an optional numeric value.
  Units can be created with `new/3` and formatted with
  `to_string/2`.

  ## Unit names

  Unit names follow the CLDR identifier syntax defined in
  [TR35](https://www.unicode.org/reports/tr35/tr35-general.html#unit-syntax).
  Examples: `"meter"`, `"kilogram"`, `"meter-per-second"`,
  `"square-kilometer"`, `"liter-per-100-kilometer"`.

  ## Formatting

  `to_string/2` produces locale-aware output with plural-sensitive
  patterns (e.g., `"1 kilometer"` vs `"3 kilometers"`) and supports
  `:long`, `:short`, and `:narrow` format styles.

  ## Usage preferences

  CLDR defines measurement usage preferences by territory and
  category (e.g., road distances in the US use miles). The
  `:usage` field on the struct and the `:usage` option on
  `to_string/2` support automatic unit selection based on locale.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.Unit.Conversion
  alias Localize.Unit.Conversion.{Exact, Mixed}

  defstruct name: nil,
            parsed: nil,
            value: nil,
            usage: nil,
            format_options: []

  # Measurement system to CLDR region code mapping.
  @system_regions %{metric: "001", us: "US", uk: "GB"}

  # The categories of CLDR's measurement data.
  @measurement_categories [:default, :temperature, :paper_size]

  # The measurement system of each `-u-mu` temperature unit, as decoded.
  @temperature_unit_systems %{celsius: :metric, kelvin: :metric, fahrenhe: :us}

  # Quantity names that differ between unitQuantity and unitPreferences.
  @quantity_to_preference_category %{
    "length" => "length",
    "mass" => "mass",
    "area" => "area",
    "volume" => "volume",
    "speed" => "speed",
    "temperature" => "temperature",
    "pressure" => "pressure",
    "energy" => "energy",
    "power" => "power",
    "duration" => "duration",
    "acceleration" => "acceleration",
    "force" => "force",
    "consumption" => "consumption",
    "mass-density" => "mass-density",
    "concentration" => "concentration",
    "year-duration" => "year-duration"
  }

  # Base units humanize/2 scales through the prefix ladder: the
  # locale-invariant SI-prefixed quantities that CLDR's unit
  # preference data does not cover. IEC binary prefixes are
  # meaningful only for the digital bases.
  @si_humanize_bases ~w(bit byte hertz watt)

  @iec_humanize_bases ~w(bit byte)

  # What a unit preference without a rounding of its own is rounded to: a
  # whole number, or two significant digits where that is more.
  @preference_rounding [
    max_fractional_digits: 0,
    max_significant_digits: 2,
    rounding_priority: :more_precision
  ]

  # The number options that say what to round to. Given by a caller, they
  # replace the rounding a unit preference comes with.
  @precision_options [
    :fractional_digits,
    :min_fractional_digits,
    :max_fractional_digits,
    :min_significant_digits,
    :minimum_significant_digits,
    :max_significant_digits,
    :maximum_significant_digits,
    :round_nearest
  ]

  # The number options about digits, which apply to the last unit of a mixed
  # unit, the only one with a fraction.
  @digit_options [
                   :minimum_integer_digits,
                   :trailing_zero_display,
                   :rounding_priority
                 ] ++ @precision_options

  # Prefix ladders for humanize/2, largest factor first so the first
  # match is the prefix that scales the value into [1, 1000) or [1, 1024).
  @si_humanize_prefixes ~w(kilo mega giga tera peta exa zetta yotta)

  @iec_humanize_prefixes ~w(kibi mebi gibi tebi pebi exbi zebi yobi)

  @si_humanize_ladder @si_humanize_prefixes
                      |> Enum.with_index(1)
                      |> Enum.map(fn {prefix, index} -> {prefix, Integer.pow(1000, index)} end)
                      |> Enum.reverse()

  @iec_humanize_ladder @iec_humanize_prefixes
                       |> Enum.with_index(1)
                       |> Enum.map(fn {prefix, index} -> {prefix, Integer.pow(1024, index)} end)
                       |> Enum.reverse()

  @type value :: number() | Decimal.t() | [number()] | nil

  @type t :: %__MODULE__{
          name: String.t(),
          parsed: tuple(),
          value: value(),
          usage: String.t() | nil,
          format_options: Keyword.t()
        }

  defp valid_usages do
    cached(:valid_usages, fn ->
      Localize.Unit.Data.unit_preferences()
      |> Enum.map(& &1.usage)
      |> Enum.uniq()
      |> Enum.sort()
    end)
  end

  @compile {:inline, cached: 2}
  defp cached(key, build_fn) do
    pt_key = {__MODULE__, key}

    case :persistent_term.get(pt_key, :__not_loaded__) do
      :__not_loaded__ ->
        value = build_fn.()
        :persistent_term.put(pt_key, value)
        value

      value ->
        value
    end
  end

  @doc """
  Creates a new unit with a value and a CLDR unit identifier string.

  ### Arguments

  * `amount` is the numeric value (integer, float, or Decimal).

  * `unit` is a unit identifier string such as `"meter-per-second"`.

  * `options` is an optional keyword list.

  ### Options

  * `:usage` is a string specifying the intended usage context for
    the unit. Valid values include `"default"`, `"person"`,
    `"person-height"`, `"road"`, `"food"`, `"vehicle-fuel"`,
    and others defined in the CLDR unit preference data. The usage
    affects which target unit is selected when calling
    `convert_measurement_system/2`.

  ### Returns

  * `{:ok, unit}` where `unit` is a `%Localize.Unit{}` struct, or

  * `{:error, reason}` if the value is not a valid number, the
    identifier cannot be parsed, or the usage is invalid.

  ### Examples

      iex> {:ok, unit} = Localize.Unit.new(100, "meter")
      iex> unit.value
      100
      iex> unit.name
      "meter"

      iex> {:ok, unit} = Localize.Unit.new(Decimal.new("3.14"), "kilogram")
      iex> unit.value
      Decimal.new("3.14")

      iex> {:ok, unit} = Localize.Unit.new(180, "centimeter", usage: "person-height")
      iex> unit.usage
      "person-height"

  """
  @spec new(number() | Decimal.t(), String.t(), keyword()) ::
          {:ok, t()} | {:error, Exception.t()}

  def new(amount, unit, options \\ [])

  def new(amount, unit, options) when is_binary(unit) and is_keyword_list(options) do
    with {:ok, _} <- validate_value(amount),
         {:ok, parsed} <- Localize.Unit.Parser.parse(unit),
         :ok <- validate_currency_codes(parsed),
         :ok <- validate_base_names(parsed),
         {:ok, usage} <- validate_usage(Keyword.get(options, :usage)) do
      {canonical_name, normalised_ast} = Localize.Unit.Canonical.canonicalize(parsed)

      {:ok,
       struct!(__MODULE__,
         name: canonical_name,
         parsed: normalised_ast,
         value: amount,
         usage: usage
       )}
    end
  end

  def new(_amount, _unit, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def new(_amount, unit, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(unit, "a unit identifier string")}
  end

  @doc """
  Creates a new unit from a CLDR unit identifier string without a value.

  ### Arguments

  * `name` is a unit identifier string such as `"meter-per-second"`.

  ### Returns

  * `{:ok, unit}` where `unit` is a `%Localize.Unit{}` struct, or

  * `{:error, reason}` if the identifier cannot be parsed.

  ### Examples

      iex> {:ok, unit} = Localize.Unit.new("meter")
      iex> unit.name
      "meter"

  """
  @spec new(String.t()) :: {:ok, t()} | {:error, Exception.t()}
  @dialyzer {:nowarn_function, new: 1}

  def new(name) when is_binary(name) do
    with {:ok, parsed} <- Localize.Unit.Parser.parse(name),
         :ok <- validate_currency_codes(parsed),
         :ok <- validate_base_names(parsed) do
      {canonical_name, normalised_ast} = Localize.Unit.Canonical.canonicalize(parsed)
      {:ok, struct!(__MODULE__, name: canonical_name, parsed: normalised_ast)}
    end
  end

  def new(name) do
    {:error, Localize.Utils.Helpers.invalid_value(name, "a unit identifier string")}
  end

  @doc """
  Creates a new unit with a value and a CLDR unit identifier string,
  raising on error.

  Same as `new/2` but returns the struct directly or raises
  `ArgumentError`.

  ### Arguments

  * `amount` is the numeric value (integer, float, or Decimal).

  * `unit` is a unit identifier string.

  * `options` is a keyword list of options.

  ### Options

  See `new/3` for the supported options.

  ### Returns

  * A `%Localize.Unit{}` struct.

  ### Examples

      iex> unit = Localize.Unit.new!(42, "kilogram")
      iex> unit.value
      42

  """
  @spec new!(number() | Decimal.t(), String.t(), keyword()) :: t() | no_return()
  @dialyzer {:nowarn_function, new!: 3}
  def new!(amount, unit, options \\ []) do
    case new(amount, unit, options) do
      {:ok, result} -> result
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Creates a new unit from a CLDR unit identifier string, raising on error.

  Same as `new/1` but returns the struct directly or raises
  `ArgumentError`.

  ### Arguments

  * `name` is a unit identifier string.

  ### Returns

  * A `%Localize.Unit{}` struct.

  ### Examples

      iex> unit = Localize.Unit.new!("meter")
      iex> unit.name
      "meter"

  """
  @spec new!(String.t()) :: t() | no_return()
  @dialyzer {:nowarn_function, new!: 1}
  def new!(name) do
    case new(name) do
      {:ok, unit} -> unit
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Parses a string containing a number and a unit name into a unit.

  The number is parsed with the locale's number symbols and the unit name is matched against the locale's unit names — display names and the text of the long, short and narrow patterns — as well as the canonical CLDR identifiers and any units registered with `define_unit/2`. Matching ignores case, but a name that matches as written comes first, so "2w" is weeks and "2W" watts. Then come, in order: a unit whose pattern puts the number where the text has it (in Akan "B 5" is Beaufort and "5 B" bytes); a unit the locale itself gives the name, before one known by it only as an identifier ("1 gallon" is imperial in `en-001`); of units of one category, one in the locale's measurement system ("5 gallons" is imperial in `en-GB`); a unit before its variants (Japanese "5 秒" is seconds, not `arc-second`); a unit of the SI ("5 m" is meters, not minutes or months, and German "5 J" joules); the unit with that name in more of its forms (Irish "5 c" is cups, not centuries); a unit of the locale's measurement system (Ukrainian "5 т" is tonnes, not weeks); a unit CLDR lists in more systems (Japanese "5 分" is minutes, not the mass unit `fun`); and identifier order. Spaces of any kind and the decimal digits of any number system are read alike and bidi controls are ignored, so an Arabic name written with "١٠٠" matches the same name typed with "100". The number's groups must be the size the locale writes, so Russian "5 10-летий" is five decades and English "1,23 kg" is refused. A name that writes its count in words, such as Arabic "ثانيتان" (two seconds), parses with that count; a name whose plural form covers several numbers parses with the one whole number among them, so Danish "mil pr. gallon", written for 1 and for 1.5, is 1 mile per gallon. The `:only` and `:except` options filter the candidates first.

  ### Arguments

  * `unit_string` is a string containing a number and a unit name: the number before or after the name (`"1kg"`, `"1 kilogram"`, `"2,5 kg"` in a locale with comma decimals), inside a name that holds a number of its own (`"2 liters per 100 kilometers"`), or written in words by the name itself (Arabic `"ثانيتان"`).

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale()`. Both the number symbols and the unit names follow this locale.

  * `:only` is a unit name, a category from `known_categories/0`, a CLDR unit type such as `:electric`, or a list of them (atoms or strings). Only matching candidates are considered: `only: :duration` resolves `"2w"` to weeks rather than watts.

  * `:except` is the complement of `:only`: matching candidates are excluded.

  ### Returns

  * `{:ok, unit}` where `unit` is a `t:t/0` with the parsed value.

  * `{:error, exception}` if the string holds no number and no name that writes its count, the unit name is unknown, or the filters exclude every candidate.

  ### Examples

      iex> Localize.Unit.parse("1kg")
      Localize.Unit.new(1, "kilogram")

      iex> Localize.Unit.parse("1 kilogram")
      Localize.Unit.new(1, "kilogram")

      iex> Localize.Unit.parse("2w", only: :duration)
      Localize.Unit.new(2, "week")

      iex> Localize.Unit.parse("2 Tage", locale: :de)
      Localize.Unit.new(2, "day")

      iex> {:error, %Localize.UnknownUnitError{}} = Localize.Unit.parse("1 blorb")

  """
  @spec parse(String.t(), Keyword.t()) :: {:ok, t()} | {:error, Exception.t()}
  def parse(unit_string, options \\ [])

  def parse(unit_string, options) when is_binary(unit_string) and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, readings} <- value_and_name_readings(unit_string, language_tag),
         {:ok, value, unit_name} <- resolve_reading(readings, language_tag, options) do
      new(value, unit_name)
    end
  end

  def parse(_unit_string, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def parse(unit_string, _options) do
    {:error,
     Localize.Utils.Helpers.invalid_value(unit_string, "a string with a number and a unit name")}
  end

  @doc """
  Same as `parse/2` but raises on error.

  ### Arguments

  * `unit_string` is a string containing a number and a unit name.

  * `options` is a keyword list of options. See `parse/2`.

  ### Returns

  * A `t:t/0` with the parsed value.

  ### Raises

  * Raises an exception if the string cannot be parsed.

  ### Example

      iex> Localize.Unit.parse!("1kg").name
      "kilogram"

  """
  @spec parse!(String.t(), Keyword.t()) :: t() | no_return()
  def parse!(unit_string, options \\ []) do
    case parse(unit_string, options) do
      {:ok, unit} -> unit
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Parses a unit name string into its canonical unit identifier.

  Like `parse/2` but for a bare unit name with no numeric value: `"kg"` resolves to `"kilogram"`. The same locale-aware matching and `:only`/`:except` disambiguation apply.

  ### Arguments

  * `unit_name_string` is a unit name string (e.g., `"kg"`, `"kilograms"`, `"Tage"`).

  * `options` is a keyword list of options. See `parse/2`.

  ### Returns

  * `{:ok, unit_name}` where `unit_name` is the canonical unit identifier string.

  * `{:error, exception}` if the name is unknown or the filters exclude every candidate.

  ### Examples

      iex> Localize.Unit.parse_unit_name("kg")
      {:ok, "kilogram"}

      iex> Localize.Unit.parse_unit_name("w", only: :duration)
      {:ok, "week"}

      iex> Localize.Unit.parse_unit_name("Tage", locale: :de)
      {:ok, "day"}

  """
  @spec parse_unit_name(String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def parse_unit_name(unit_name_string, options \\ [])

  def parse_unit_name(unit_name_string, options)
      when is_binary(unit_name_string) and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      resolve_unit_name(unit_name_string, language_tag, options)
    end
  end

  def parse_unit_name(_unit_name_string, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def parse_unit_name(unit_name_string, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(unit_name_string, "a unit name string")}
  end

  @doc """
  Same as `parse_unit_name/2` but raises on error.

  ### Arguments

  * `unit_name_string` is a unit name string.

  * `options` is a keyword list of options. See `parse_unit_name/2`.

  ### Returns

  * The canonical unit identifier string.

  ### Raises

  * Raises an exception if the name cannot be resolved.

  ### Example

      iex> Localize.Unit.parse_unit_name!("kg")
      "kilogram"

  """
  @spec parse_unit_name!(String.t(), Keyword.t()) :: String.t() | no_return()
  def parse_unit_name!(unit_name_string, options \\ []) do
    case parse_unit_name(unit_name_string, options) do
      {:ok, unit_name} -> unit_name
      {:error, exception} -> raise exception
    end
  end

  # The scan yields interleaved text and number tokens. A string with
  # one number and one text ("1kg", "kg 1") has one reading. Otherwise
  # the value may sit inside the name (Korean "갤런당 2마일") and the name
  # may hold a number of its own ("2 liters per 100 kilometers",
  # Mongolian "100 километр тутамд 2 литр"), so the string is read with
  # each number in turn as the value and the rest of the string, as
  # written, as the name: the first number, then the last, then those
  # between. Last, the whole string is read as a name that writes its
  # count in words around a number of its own (Arabic "لتران لكل ١٠٠
  # كيلومتر", two liters per 100 kilometers).
  defp value_and_name_readings(unit_string, language_tag) do
    unit_string = Localize.Unit.NameIndex.without_bidi_controls(unit_string)

    case scan_whole_numbers(unit_string, language_tag) do
      {:error, _reason} = error -> error
      {tokens, text} -> readings(tokens, text, language_tag)
    end
  end

  # The scan reads every number in the text in one number system. A
  # locale that writes Latin digits may also be given text in another
  # system's digits: Localize writes an Arabic unit name with its own
  # digits ("١٠٠" in liters per 100 kilometers) beside a Latin value,
  # and a user may type "١٫٥" with the native decimal mark. So the text
  # is scanned as written and with its digits made Latin, and the scan
  # that leaves its numbers whole, with fewer number tokens, is read. On
  # a tie it is the text as written, unless a number written with Latin
  # digits has a separator: the native digits are then only the name's, and
  # the "," of "1,234 لتر/١٠٠ كم" is the Latin one. A locale that writes its
  # own digits reads Latin ones already.
  defp scan_whole_numbers(unit_string, language_tag) do
    latin = latin_digits_for(unit_string, language_tag)

    with tokens when is_list(tokens) <- scan_units(unit_string, language_tag) do
      if latin == unit_string do
        {tokens, unit_string}
      else
        whole_numbers({tokens, unit_string}, {scan_units(latin, language_tag), latin})
      end
    end
  end

  # Groups must be the locale's own size, so Russian "5 10-летий" (five
  # decades) is the value 5 and a name holding 10, not the value 510,
  # and English "1,23 kg" is refused rather than read as 123 kilograms.
  defp scan_units(text, language_tag) do
    Localize.Number.Parser.scan(text, locale: language_tag, lenient: false)
  end

  defp whole_numbers({tokens, text} = as_written, {latin_tokens, _latin} = latin)
       when is_list(latin_tokens) do
    latin_count = Enum.count(latin_tokens, &is_number/1)
    count = Enum.count(tokens, &is_number/1)

    if latin_count < count or (latin_count == count and latin_separator?(text)) do
      latin
    else
      as_written
    end
  end

  defp whole_numbers(as_written, _latin) do
    as_written
  end

  defp latin_separator?(text) do
    String.match?(text, ~r/[0-9][^0-9][0-9]/u)
  end

  defp latin_digits_for(unit_string, language_tag) do
    if latin_digits?(language_tag) do
      Localize.Number.LatinDigits.latin_decimal_digits(unit_string)
    else
      unit_string
    end
  end

  defp latin_digits?(language_tag) do
    case Localize.Number.System.number_system_from_locale(language_tag) do
      {:ok, system} -> Localize.Number.System.number_system_digits(system) == {:ok, "0123456789"}
      {:error, _exception} -> false
    end
  end

  defp readings(tokens, unit_string, language_tag) do
    numbers = Enum.filter(tokens, &is_number/1)

    texts =
      tokens |> Enum.filter(&is_binary/1) |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    case {numbers, texts} do
      {[value], [name]} ->
        {before, [_value | rest]} = Enum.split_while(tokens, &(not is_number(&1)))
        {:ok, [{value, name, placement(before, rest)}]}

      {[], [_text | _texts]} ->
        {:ok, [{:implied, String.trim(unit_string)}]}

      {[_number | _numbers], [_text | _texts]} ->
        embedded_number_readings(tokens, unit_string, language_tag)

      _other ->
        {:error, value_and_name_error(unit_string)}
    end
  end

  # The first reading is the whole text as a name that writes its count
  # in words, its numbers part of the name: Arabic "لتران لكل ١٠٠
  # كيلومتر" is two liters per 100 kilometers, not 100 of something.
  # Each other reading takes one number as the value and the rest of the
  # text as the name. A name longer than any the locale or a custom unit
  # has names no unit, so it is passed over before it is put together,
  # which keeps text with many numbers linear.
  defp embedded_number_readings(tokens, unit_string, language_tag) do
    case token_texts(tokens, unit_string, []) do
      {:ok, pairs} ->
        limit = longest_reading_name(language_tag)
        total = byte_size(unit_string)

        positions =
          for {{token, text}, index} <- Enum.with_index(pairs),
              is_number(token),
              total - byte_size(text) <= limit,
              do: index

        readings = Enum.map(reading_order(positions), &reading_at(pairs, &1))
        {:ok, [{:implied, String.trim(unit_string)} | readings]}

      :error ->
        {:error, value_and_name_error(unit_string)}
    end
  end

  # Pairs each token with the text it was read from: a text token is
  # its own text, and a number's text runs up to the next text token.
  # Twice the longest name, for a compound identifier such as
  # "liter-per-100-kilometer" written beside a value.
  defp longest_reading_name(language_tag) do
    case Localize.Locale.matched_locale_id_from(language_tag) do
      {:ok, locale_id} -> 2 * Localize.Unit.NameIndex.longest_name(locale_id)
      {:error, _exception} -> 0
    end
  end

  defp token_texts([], "", pairs) do
    {:ok, Enum.reverse(pairs)}
  end

  defp token_texts([text | tokens], rest, pairs) when is_binary(text) do
    if String.starts_with?(rest, text) do
      size = byte_size(text)
      remainder = binary_part(rest, size, byte_size(rest) - size)
      token_texts(tokens, remainder, [{text, text} | pairs])
    else
      :error
    end
  end

  # Two numbers with no text between them, as in "1+2 m", are no value and
  # name, wherever the name stands.
  defp token_texts([number, next | _tokens], _rest, _pairs)
       when is_number(number) and is_number(next) do
    :error
  end

  defp token_texts([number | tokens], rest, pairs) when is_number(number) do
    {number_text, remainder} = number_text(tokens, rest)
    token_texts(tokens, remainder, [{number, number_text} | pairs])
  end

  defp token_texts(_tokens, _rest, _pairs) do
    :error
  end

  # The last text ends the string, so a full stop after "1.5" is not taken for
  # the one inside it.
  defp number_text([last], rest) when is_binary(last) do
    if String.ends_with?(rest, last) do
      {binary_part(rest, 0, byte_size(rest) - byte_size(last)), last}
    else
      {rest, ""}
    end
  end

  defp number_text([next | _tokens], rest) when is_binary(next) and next != "" do
    case :binary.match(rest, next) do
      {position, _length} ->
        {binary_part(rest, 0, position), binary_part(rest, position, byte_size(rest) - position)}

      :nomatch ->
        {rest, ""}
    end
  end

  defp number_text(_tokens, rest) do
    {rest, ""}
  end

  defp reading_order([]) do
    []
  end

  defp reading_order([first | rest]) do
    case Enum.reverse(rest) do
      [last | between] -> [first, last | Enum.reverse(between)]
      [] -> [first]
    end
  end

  defp reading_at(pairs, position) do
    {before, [{value, _text} | rest]} = Enum.split(pairs, position)

    name =
      (before ++ rest)
      |> Enum.map_join(fn {_token, text} -> text end)
      |> String.trim()

    texts = fn pieces -> Enum.map(pieces, fn {_token, text} -> text end) end
    {value, name, placement(texts.(before), texts.(rest))}
  end

  # Where the value sits against the name, from the text on either side
  # of it: the name's patterns are ranked by the same placement.
  defp placement(before, rest) do
    case {written_text?(before), written_text?(rest)} do
      {false, _after} -> :before
      {true, false} -> :after
      {true, true} -> :inside
    end
  end

  defp written_text?(tokens) do
    Enum.any?(tokens, &(is_binary(&1) and String.trim(&1) != ""))
  end

  # The first reading whose name is a unit wins; when none is, the
  # error of the first reading with a value is returned.
  defp resolve_reading([{:implied, name}], language_tag, options) do
    resolve_implied_value(name, language_tag, options)
  end

  defp resolve_reading([{:implied, name} | readings], language_tag, options) do
    case resolve_implied_value(name, language_tag, options) do
      {:ok, _value, _unit_name} = reading -> reading
      {:error, _exception} -> resolve_reading(readings, language_tag, options)
    end
  end

  defp resolve_reading([{value, name, placement} | readings], language_tag, options) do
    case resolve_unit_name(name, language_tag, options, placement) do
      {:ok, unit_name} ->
        {:ok, value, unit_name}

      {:error, _exception} = error ->
        resolve_other_reading(readings, error, language_tag, options)
    end
  end

  defp resolve_other_reading([], error, _language_tag, _options) do
    error
  end

  defp resolve_other_reading([{value, name, placement} | readings], error, language_tag, options) do
    case resolve_unit_name(name, language_tag, options, placement) do
      {:ok, unit_name} -> {:ok, value, unit_name}
      {:error, _exception} -> resolve_other_reading(readings, error, language_tag, options)
    end
  end

  # Text with no digits is a unit and its count only when the locale
  # writes that count in words, as in Arabic "ثانيتان" (two seconds).
  defp resolve_implied_value(name, language_tag, options) do
    with {:ok, locale_id} <- Localize.Locale.matched_locale_id_from(language_tag),
         {:ok, only} <- unit_filter(options, :only),
         {:ok, except} <- unit_filter(options, :except) do
      candidates =
        name
        |> Localize.Unit.NameIndex.candidates(locale_id, measurement_system(language_tag), :none)
        |> Enum.filter(&is_integer(&1.value))
        |> apply_unit_filter(only, except)

      case candidates do
        [%{unit: unit, value: value} | _rest] -> {:ok, value, unit}
        [] -> {:error, value_and_name_error(name)}
      end
    end
  end

  defp value_and_name_error(unit_string) do
    Localize.InvalidValueError.exception(
      value: unit_string,
      expected: "a string containing one number and one unit name"
    )
  end

  defp resolve_unit_name(name_token, language_tag, options, placement \\ nil) do
    with {:ok, locale_id} <- Localize.Locale.matched_locale_id_from(language_tag),
         {:ok, only} <- unit_filter(options, :only),
         {:ok, except} <- unit_filter(options, :except) do
      candidates =
        name_token
        |> Localize.Unit.NameIndex.candidates(
          locale_id,
          measurement_system(language_tag),
          placement
        )
        |> apply_unit_filter(only, except)

      case candidates do
        [%{unit: unit} | _rest] ->
          {:ok, unit}

        [] ->
          canonical_fallback(name_token, only, except)
      end
    end
  end

  # The systems of `Localize.Unit.Data.unit_systems/0` the locale
  # measures in rank units that share a name: those of its measurement
  # system, and the Japanese units in Japan, where "カップ" is the
  # Japanese cup.
  defp measurement_system(language_tag) do
    case measurement_system_from_locale(language_tag) do
      {:ok, system} -> unit_systems_for(system) ++ territory_unit_systems(language_tag)
      {:error, _exception} -> []
    end
  end

  defp unit_systems_for(:metric) do
    ["metric", "si"]
  end

  defp unit_systems_for(:us) do
    ["ussystem"]
  end

  defp unit_systems_for(:uk) do
    ["uksystem"]
  end

  defp unit_systems_for(_system) do
    []
  end

  defp territory_unit_systems(%Localize.LanguageTag{territory: :JP}) do
    ["jpsystem"]
  end

  defp territory_unit_systems(_language_tag) do
    []
  end

  # `:only` and `:except` each take a unit name or category, or a list
  # of them, as atoms or strings.
  defp unit_filter(options, key) do
    value = Keyword.get(options, key, [])

    case unit_filter_names(List.wrap(value), []) do
      {:ok, names} ->
        {:ok, names}

      :error ->
        {:error,
         Localize.InvalidValueError.exception(
           value: value,
           expected: "a unit name or category, or a list of them",
           context: "the #{inspect(key)} option"
         )}
    end
  end

  defp unit_filter_names([], names) do
    {:ok, names}
  end

  defp unit_filter_names([name | rest], names) when is_atom(name) or is_binary(name) do
    unit_filter_names(rest, [Kernel.to_string(name) | names])
  end

  defp unit_filter_names(_other, _names) do
    :error
  end

  # A filter names a unit, its category (`voltage`) or the unit type
  # CLDR files it under (`electric`).
  defp apply_unit_filter(candidates, only, except) do
    candidates
    |> Enum.filter(&(only == [] or filtered?(&1, only)))
    |> Enum.reject(&filtered?(&1, except))
  end

  defp filtered?(candidate, names) do
    candidate.unit in names or candidate.category in names or candidate.type in names
  end

  # Compound identifiers such as "kilometer-per-hour" have no single
  # display name; when the index misses, the canonical unit grammar
  # is the fallback, filtered as the index's candidates are.
  defp canonical_fallback(name_token, only, except) do
    trimmed = String.trim(name_token)

    case new(trimmed) do
      {:ok, %__MODULE__{name: name}} -> filtered_fallback(name, trimmed, only, except)
      {:error, _exception} -> {:error, Localize.UnknownUnitError.exception(unit: trimmed)}
    end
  end

  defp filtered_fallback(name, trimmed, only, except) do
    case apply_unit_filter([fallback_candidate(name)], only, except) do
      [_candidate] -> {:ok, name}
      [] -> {:error, Localize.UnknownUnitError.exception(unit: trimmed)}
    end
  end

  defp fallback_candidate(name) do
    category =
      case unit_category(name) do
        {:ok, category} -> category
        {:error, _exception} -> nil
      end

    %{unit: name, category: category, type: Localize.Unit.Category.unit_type(name)}
  end

  @doc """
  Converts a unit to a different target unit.

  The source and target units must be convertible: of the same dimensional
  base unit, or of its reciprocal as `mile-per-gallon` and
  `liter-per-100-kilometer` are. Returns a new unit struct with the
  converted value and the target unit type.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  * `target` is the target unit identifier string (e.g., `"foot"`).

  ### Returns

  * `{:ok, unit}` where `unit` is a new `%Localize.Unit{}` with
    the converted value and target unit type, or

  * `{:error, reason}` if the unit has no value, the target cannot
    be parsed, or the units are not convertible.

  ### Value type

  The converted value is a `Decimal` when the source value is a `Decimal`
  (results stay exact) and a float otherwise. The conversion itself is
  exact, so a float result is the one nearest the converted quantity, and
  one outside the float range is a `Decimal`. Integer and float values
  both yield a float, because unit conversion is real-valued — an integer
  input cannot represent a converted quantity such as `1` mile in
  kilometers, so promoting to float is preferred over integer arithmetic,
  which would silently lose precision. Pass a `Decimal` value when you
  need an exact result.

  ### Mixed units

  The value of a mixed unit such as `"foot-and-inch"` is a list of one
  number for each of its units, all integers but the last, which is of the
  type above. Every number carries the sign of a negative value. A single
  number given to a mixed unit is a number of its first unit. NaN and the
  infinities have no whole part and stay with the first unit.

  Only the first unit of a mixed unit can have an offset, as a temperature
  does: what is left for the units after it is a difference. A unit with
  no conversion factor, such as Beaufort, cannot be part of a mixed unit.

  ### Examples

      iex> {:ok, meters} = Localize.Unit.new(1, "kilometer")
      iex> {:ok, result} = Localize.Unit.convert(meters, "meter")
      iex> result.value
      1000.0
      iex> result.name
      "meter"

      iex> {:ok, tonnes} = Localize.Unit.new(Decimal.new(1), "tonne")
      iex> {:ok, result} = Localize.Unit.convert(tonnes, "kilogram")
      iex> match?(%Decimal{}, result.value)
      true

      iex> {:ok, height} = Localize.Unit.new(5.5, "foot")
      iex> {:ok, result} = Localize.Unit.convert(height, "foot-and-inch")
      iex> result.value
      [5, 6.0]

      iex> {:ok, economy} = Localize.Unit.new(50, "mile-per-gallon")
      iex> {:ok, result} = Localize.Unit.convert(economy, "liter-per-100-kilometer")
      iex> result.value
      4.704291666666666

  """
  @spec convert(t(), String.t()) :: {:ok, t()} | {:error, Exception.t()}

  def convert(%__MODULE__{value: nil}, _target) do
    {:error, Localize.UnitNoValueError.exception(operation: :convert)}
  end

  def convert(%__MODULE__{} = source, target) when is_binary(target) do
    with {:ok, target_parsed} <- Localize.Unit.Parser.parse(target) do
      convert_parsed(source, target, target_parsed)
    end
  end

  def convert(%__MODULE__{}, target) do
    {:error, Localize.Utils.Helpers.invalid_value(target, "a unit identifier string")}
  end

  def convert(unit, _target) do
    {:error, invalid_unit(unit)}
  end

  defp convert_parsed(source, _target, {:mixed_unit, _units} = target_parsed) do
    convert_to_mixed(source, target_parsed)
  end

  defp convert_parsed(source, target, target_parsed) do
    with {:ok, relation} <- relation(source, target, target_parsed),
         {:ok, converted} <-
           Conversion.convert_parsed(source.value, source.parsed, target_parsed, relation) do
      new(converted, target)
    end
  end

  defp relation(source, target, target_parsed) do
    case Conversion.relation(source.parsed, target_parsed) do
      :none -> {:error, Conversion.not_convertible(source.name, target)}
      relation -> {:ok, relation}
    end
  end

  defp check_convertible(source, target, target_parsed) do
    if Conversion.convertible?(source.parsed, target_parsed) do
      :ok
    else
      {:error, Conversion.not_convertible(source.name, target)}
    end
  end

  # Convert to a mixed unit, whose value is a list of one number for each of
  # its units. For example, 180 centimeter → foot-and-inch = [5, 10.866…].
  defp convert_to_mixed(source, target_parsed) do
    {name, {:mixed_unit, units} = parsed} =
      Localize.Unit.Canonical.canonicalize(target_parsed)

    asts = Enum.map(units, &Conversion.single_unit_ast/1)

    with :ok <- check_all_convertible(source, Enum.map(asts, &{Conversion.unit_name(&1), &1})),
         {:ok, {whole_numbers, last, _written}} <- split_value(source, asts, & &1) do
      {:ok, struct!(__MODULE__, name: name, parsed: parsed, value: whole_numbers ++ [last])}
    end
  end

  defp check_all_convertible(source, targets) do
    Enum.reduce_while(targets, :ok, fn {name, parsed}, :ok ->
      case check_convertible(source, name, parsed) do
        :ok -> {:cont, :ok}
        {:error, _exception} = error -> {:halt, error}
      end
    end)
  end

  # Splits a unit's value over several units. `as_written` gives the number
  # the last value is displayed as, which decides whether it carries into
  # the unit above; for values that are not for display it is the identity.
  defp split_value(%__MODULE__{value: value, parsed: parsed}, asts, as_written) do
    with {:ok, units} <- linear_units(asts),
         {:ok, quantity} <- Conversion.quantity(value, parsed),
         {:ok, split} <-
           Mixed.split(quantity, units, Conversion.result_type(value), as_written) do
      {:ok, signed_zero(split, value)}
    end
  end

  defp linear_units(asts) do
    linear =
      Enum.reduce_while(asts, [], fn ast, units ->
        case Exact.linear(ast) do
          {:ok, linear} -> {:cont, [linear | units]}
          {:error, _exception} = error -> {:halt, error}
        end
      end)

    case linear do
      {:error, _exception} = error -> error
      units -> {:ok, Enum.reverse(units)}
    end
  end

  # An exact zero has no sign, so a negative zero gives its own back.
  defp signed_zero({whole_numbers, last, written}, value) do
    if Conversion.negative_zero?(value) and Enum.all?([last | whole_numbers], &(&1 == 0)) do
      {whole_numbers, value, value}
    else
      {whole_numbers, last, written}
    end
  end

  @doc """
  Converts a unit to a different target unit, raising on error.

  Same as `convert/2` but returns the unit struct directly or raises
  `ArgumentError`.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  * `target` is the target unit identifier string.

  ### Returns

  * A `%Localize.Unit{}` struct with the converted value.

  ### Examples

      iex> unit = Localize.Unit.new!(1000, "meter")
      iex> result = Localize.Unit.convert!(unit, "kilometer")
      iex> result.value
      1.0

  """
  @spec convert!(t(), String.t()) :: t() | no_return()
  @dialyzer {:nowarn_function, convert!: 2}
  def convert!(unit, target) do
    case convert(unit, target) do
      {:ok, result} -> result
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Converts a unit to the preferred unit for a given measurement system.

  Looks up the CLDR unit preference data for the unit's quantity
  category and the specified measurement system, then converts to
  the first preferred unit for the "default" usage.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  * `system` is the target measurement system: `:metric`, `:us`, or `:uk`.

  ### Returns

  * `{:ok, unit}` where `unit` is a new `%Localize.Unit{}` with the
    converted value and the preferred unit for that system, or

  * `{:error, reason}` if the unit has no value, the measurement
    system is invalid, or no preference is found.

  ### Examples

      iex> {:ok, meters} = Localize.Unit.new(100, "meter")
      iex> {:ok, result} = Localize.Unit.convert_measurement_system(meters, :us)
      iex> result.name
      "mile"

  """
  @spec convert_measurement_system(t(), :metric | :us | :uk) ::
          {:ok, t()} | {:error, Exception.t()}

  def convert_measurement_system(%__MODULE__{value: nil}, _system) do
    {:error, Localize.UnitNoValueError.exception(operation: :convert)}
  end

  def convert_measurement_system(%__MODULE__{} = unit, system)
      when system in [:metric, :us, :uk] do
    usage = unit.usage || "default"

    with {:ok, target_unit} <- preferred_unit(unit.name, system, usage) do
      convert(unit, target_unit)
    end
  end

  def convert_measurement_system(%__MODULE__{}, system) do
    {:error,
     Localize.InvalidValueError.exception(
       value: system,
       expected: ":metric, :us, or :uk",
       context: "measurement system"
     )}
  end

  def convert_measurement_system(unit, _system) do
    {:error, invalid_unit(unit)}
  end

  defp preferred_unit(unit_name, system, usage) do
    region = Map.fetch!(@system_regions, system)

    with {:ok, base_unit} <- Localize.Unit.BaseUnit.base_unit(unit_name),
         {:ok, quantity} <- lookup_quantity(base_unit),
         {:ok, category} <- lookup_category(quantity) do
      find_preference(category, region, usage)
    end
  end

  defp lookup_quantity(base_unit) do
    case Map.get(Localize.Unit.Data.base_unit_to_quantity(), base_unit) do
      nil ->
        {:error,
         Localize.UnitPreferenceError.exception(
           reason: :unknown_quantity,
           unit: base_unit
         )}

      quantity ->
        {:ok, quantity}
    end
  end

  defp lookup_category(quantity) do
    case Map.get(@quantity_to_preference_category, quantity) do
      nil ->
        {:error,
         Localize.UnitPreferenceError.exception(
           reason: :unknown_category,
           quantity: quantity
         )}

      category ->
        {:ok, category}
    end
  end

  defp find_preference(category, region, usage) do
    # Try the requested usage first, then fall back to "default"
    case find_preference_for_usage(category, region, usage) do
      {:ok, _} = result ->
        result

      {:error, _} when usage != "default" ->
        find_preference_for_usage(category, region, "default")

      error ->
        error
    end
  end

  defp find_preference_for_usage(category, region, usage) do
    case Enum.find(
           Localize.Unit.Data.unit_preferences(),
           &(&1.category == category and &1.usage == usage)
         ) do
      nil ->
        {:error,
         Localize.UnitPreferenceError.exception(
           reason: :no_preference_for_usage,
           category: category,
           usage: usage
         )}

      %{preferences: preferences} ->
        find_preference_for_region(preferences, category, region)
    end
  end

  defp find_preference_for_region(preferences, category, region) do
    case Enum.find(preferences, fn pref -> region in String.split(pref.regions) end) do
      nil ->
        {:error,
         Localize.UnitPreferenceError.exception(
           reason: :no_preference_for_region,
           category: category,
           region: region
         )}

      %{unit: unit} ->
        {:ok, unit}
    end
  end

  @doc """
  Converts a bit-, byte-, hertz- or watt-based unit to the prefixed
  unit that best fits its magnitude — human-readable file sizes,
  frequencies and power figures.

  Selects the largest SI prefix (kilobyte, megahertz, gigawatt, ...)
  or, for bits and bytes, IEC binary prefix (kibibyte, mebibyte, ...)
  such that the converted value is at least `1`. Values smaller than
  one kilo-unit (or kibi-unit) are returned unchanged.

  These bases are the locale-invariant SI-prefixed quantities that
  CLDR's unit preference data does not cover. For physical
  quantities such as length or mass, use the `:usage` option on
  `to_string/2` instead — CLDR preferences pick the display unit by
  territory and magnitude.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value, based on
    `"bit"`, `"byte"`, `"hertz"` or `"watt"` (a bare or
    already-prefixed unit such as `"byte"`, `"kilobyte"` or
    `"megahertz"`).

  * `options` is a keyword list of options.

  ### Options

  * `:system` is the prefix system to scale with: `:si` (powers of
    1000, the default) or `:iec` (powers of 1024, bit- and
    byte-based units only). Note that CLDR provides compact display
    patterns (like `"MB"`) only for SI-prefixed units; IEC units
    format with their full names in all format widths.

  ### Returns

  * `{:ok, unit}` where `unit` is a new `%Localize.Unit{}` with the
    scaled value and prefixed unit name, or

  * `{:error, reason}` if the unit has no value, has an unsupported
    base unit, or the prefix system is invalid or does not apply to
    the base unit.

  ### Examples

      iex> {:ok, unit} = Localize.Unit.new(1_500_000, "byte")
      iex> {:ok, humanized} = Localize.Unit.humanize(unit)
      iex> {humanized.name, humanized.value}
      {"megabyte", 1.5}
      iex> Localize.Unit.to_string(humanized, format: :narrow, locale: :en)
      {:ok, "1.5MB"}

      iex> {:ok, unit} = Localize.Unit.new(2_500_000_000, "hertz")
      iex> {:ok, humanized} = Localize.Unit.humanize(unit)
      iex> {humanized.name, humanized.value}
      {"gigahertz", 2.5}

      iex> {:ok, unit} = Localize.Unit.new(1_048_576, "byte")
      iex> {:ok, humanized} = Localize.Unit.humanize(unit, system: :iec)
      iex> {humanized.name, humanized.value}
      {"mebibyte", 1.0}

  """
  @spec humanize(t(), Keyword.t()) :: {:ok, t()} | {:error, Exception.t()}
  def humanize(unit, options \\ [])

  def humanize(%__MODULE__{value: nil}, options) when is_keyword_list(options) do
    {:error, Localize.UnitNoValueError.exception(operation: :humanize)}
  end

  def humanize(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    system = Keyword.get(options, :system, :si)

    with :ok <- validate_prefix_system(system),
         {:ok, base_name} <- humanizable_base_unit(unit),
         :ok <- validate_system_for_base(system, base_name),
         {:ok, base_unit} <- convert_unless_same(unit, base_name) do
      target_name = humanized_unit_name(base_unit.value, system, base_name)
      convert_unless_same(base_unit, target_name)
    end
  end

  def humanize(_unit, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def humanize(unit, _options) do
    {:error, invalid_unit(unit)}
  end

  defp invalid_unit(value) do
    Localize.Utils.Helpers.invalid_value(value, "a Localize.Unit")
  end

  @doc """
  Converts a bit-, byte-, hertz- or watt-based unit to the prefixed
  unit that best fits its magnitude, raising on error.

  See `humanize/2` for details.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value, based on
    `"bit"`, `"byte"`, `"hertz"` or `"watt"`.

  * `options` is a keyword list of options. See `humanize/2`.

  ### Returns

  * A new `%Localize.Unit{}` with the scaled value and prefixed
    unit name, or

  * raises an exception if the unit has no value, has an unsupported
    base unit, or the prefix system is invalid.

  ### Example

      iex> Localize.Unit.new!(2_750_000_000, "byte")
      ...> |> Localize.Unit.humanize!()
      ...> |> Localize.Unit.to_string!(format: :narrow, fractional_digits: 1, locale: :en)
      "2.8GB"

  """
  @spec humanize!(t(), Keyword.t()) :: t() | no_return()
  def humanize!(unit, options \\ []) do
    case humanize(unit, options) do
      {:ok, result} -> result
      {:error, exception} -> raise exception
    end
  end

  defp validate_prefix_system(system) when system in [:si, :iec] do
    :ok
  end

  defp validate_prefix_system(system) do
    {:error,
     Localize.InvalidValueError.exception(
       value: system,
       expected: ":si or :iec",
       context: "prefix system"
     )}
  end

  defp validate_system_for_base(:iec, base_name) when base_name not in @iec_humanize_bases do
    {:error,
     Localize.InvalidValueError.exception(
       value: base_name,
       expected: "a bit- or byte-based unit when system: :iec"
     )}
  end

  defp validate_system_for_base(_system, _base_name) do
    :ok
  end

  defp humanizable_base_unit(%__MODULE__{parsed: {:unit, parts}} = unit) do
    case {Keyword.get(parts, :numerator), Keyword.get(parts, :denominator)} do
      {[single_unit: single_unit], []} -> humanizable_single_unit(single_unit, unit)
      _not_one_simple_unit -> not_humanizable_error(unit)
    end
  end

  defp humanizable_base_unit(%__MODULE__{} = unit) do
    not_humanizable_error(unit)
  end

  defp humanizable_single_unit(single_unit, unit) do
    case {Keyword.get(single_unit, :base), Keyword.get(single_unit, :power)} do
      {base, power} when base in @si_humanize_bases and power in [nil, 1] -> {:ok, base}
      _not_a_bare_si_base -> not_humanizable_error(unit)
    end
  end

  defp not_humanizable_error(unit) do
    {:error,
     Localize.InvalidValueError.exception(
       value: unit.name,
       expected: "a bit-, byte-, hertz- or watt-based unit",
       context: "humanize"
     )}
  end

  defp convert_unless_same(%__MODULE__{name: name} = unit, name) do
    {:ok, unit}
  end

  defp convert_unless_same(unit, target_name) do
    convert(unit, target_name)
  end

  defp humanized_unit_name(value, system, base_name) do
    ladder =
      if system == :si do
        @si_humanize_ladder
      else
        @iec_humanize_ladder
      end

    case Enum.find(ladder, fn {_prefix, factor} -> value_gte?(value, factor) end) do
      {prefix, _factor} -> prefix <> base_name
      nil -> base_name
    end
  end

  # NaN has no magnitude, so it stays in the base unit.
  defp value_gte?(%Decimal{coef: :NaN}, _factor) do
    false
  end

  defp value_gte?(%Decimal{} = value, factor) do
    Decimal.compare(Decimal.abs(value), Decimal.new(factor)) != :lt
  end

  defp value_gte?(value, factor) when is_number(value) do
    abs(value) >= factor
  end

  @doc false
  @spec from_ast(number() | Decimal.t(), String.t(), tuple()) :: t()
  def from_ast(value, name, parsed) do
    struct!(__MODULE__, name: name, parsed: parsed, value: value)
  end

  # ── Custom unit registration ────────────────────────────────────────

  @doc """
  Registers a custom unit definition at runtime.

  Custom units extend the built-in CLDR unit database with user-defined
  units. Each custom unit must specify a base unit it converts to, a
  conversion factor, and a category.

  ### Arguments

  * `name` is a string unit identifier (e.g., `"smoot"`). Must start with
    a lowercase letter and contain only lowercase letters, digits, and hyphens.

  * `definition` is a map with the following keys:

  ### Options

  * `:base_unit` (required) — the CLDR base unit this custom unit converts
    to (e.g., `"meter"`, `"kilogram"`).

  * `:factor` (required) — conversion multiplier:
    `1 custom_unit = factor * base_unit`.

  * `:offset` (optional) — additive offset for temperature-like conversions.
    Defaults to `0.0`.

  * `:category` (required) — the unit category (e.g., `"length"`, `"mass"`).

  * `:display` (optional) — locale-specific display patterns. A nested map
    of `locale => style => plural_patterns`.

  ### Returns

  * `:ok` on success.

  * `{:error, reason}` if validation fails.

  ### Example

      iex> Localize.Unit.define_unit("smoot", %{
      ...>   base_unit: "meter",
      ...>   factor: 1.7018,
      ...>   category: "length",
      ...>   display: %{en: %{long: %{one: "{0} smoot", other: "{0} smoots"}}}
      ...> })
      :ok

  """
  @spec define_unit(String.t(), map()) :: :ok | {:error, String.t()}
  def define_unit(name, definition) do
    Localize.Unit.CustomRegistry.register(name, definition)
  end

  @doc """
  Loads custom unit definitions from an Elixir term file (`.exs`).

  The file must evaluate to a list of maps, each with a `:unit` key
  and the standard definition fields (`:base_unit`, `:factor`,
  `:category`, and optionally `:display`).

  > #### Security {: .warning}
  >
  > This function uses `Code.eval_file/1` to evaluate the given
  > file, which executes arbitrary Elixir code. Only load files
  > from trusted sources. Never call this function with unsanitised
  > user input or paths derived from external data.

  ### Arguments

  * `path` is the path to the `.exs` file.

  ### Returns

  * `{:ok, count}` with the number of units loaded.

  * `{:error, reason}` on failure.

  ### Examples

      iex> {:error, message} = Localize.Unit.load_custom_units("no/such/file.exs")
      iex> message =~ "file not found"
      true

  """
  @spec load_custom_units(String.t()) :: {:ok, non_neg_integer()} | {:error, String.t()}
  def load_custom_units(path) do
    Localize.Unit.CustomRegistry.load_file(path)
  end

  # ── Private ─────────────────────────────────────────────────────────

  defp validate_value(value) when is_integer(value) do
    {:ok, value}
  end

  defp validate_value(value) when is_float(value) do
    {:ok, value}
  end

  defp validate_value(%Decimal{} = value) do
    {:ok, value}
  end

  defp validate_value(value) do
    {:error,
     Localize.InvalidValueError.exception(
       value: value,
       expected: "a number (integer, float, or Decimal)",
       context: nil
     )}
  end

  defp validate_usage(nil) do
    {:ok, nil}
  end

  defp validate_usage(usage) when is_binary(usage) do
    valid = valid_usages()

    if usage in valid do
      {:ok, usage}
    else
      {:error,
       Localize.InvalidValueError.exception(
         value: usage,
         expected: :usage,
         allowed_values: valid,
         context: "usage"
       )}
    end
  end

  defp validate_usage(usage) do
    {:error,
     Localize.InvalidValueError.exception(
       value: usage,
       expected: "a string or nil",
       context: "usage"
     )}
  end

  defp validate_currency_codes({:unit, keyword}) do
    units = Keyword.get(keyword, :numerator, []) ++ Keyword.get(keyword, :denominator, [])
    validate_currency_codes_in_list(units)
  end

  defp validate_currency_codes({:mixed_unit, units}) do
    validate_currency_codes_in_list(units)
  end

  defp validate_currency_codes_in_list(units) do
    Enum.reduce_while(units, :ok, fn
      {:single_unit, keyword}, :ok ->
        validate_single_unit_currency(Keyword.fetch!(keyword, :base))

      _, :ok ->
        {:cont, :ok}
    end)
  end

  defp validate_single_unit_currency("curr-" <> code) do
    case Localize.Currency.validate_currency(code) do
      {:ok, _} -> {:cont, :ok}
      {:error, _} = error -> {:halt, error}
    end
  end

  defp validate_single_unit_currency(_base) do
    {:cont, :ok}
  end

  defp known_base_units do
    cached(:known_base_units, fn -> MapSet.new(Localize.Unit.Data.base_units()) end)
  end

  defp validate_base_names({:unit, keyword}) do
    units = Keyword.get(keyword, :numerator, []) ++ Keyword.get(keyword, :denominator, [])
    validate_base_names_in_list(units)
  end

  defp validate_base_names({:mixed_unit, units}) do
    validate_base_names_in_list(units)
  end

  defp validate_base_names_in_list(units) do
    Enum.reduce_while(units, :ok, fn
      {:single_unit, kw}, :ok ->
        base = Keyword.fetch!(kw, :base)

        if valid_base_unit?(base) do
          {:cont, :ok}
        else
          {:halt, {:error, Localize.UnknownUnitError.exception(unit: base)}}
        end

      _, :ok ->
        {:cont, :ok}
    end)
  end

  # A base name is valid if it's a currency placeholder, a known CLDR
  # base unit, or a runtime-registered custom unit.
  defp valid_base_unit?(base) do
    String.starts_with?(base, "curr-") or
      MapSet.member?(known_base_units(), base) or
      Localize.Unit.CustomRegistry.registered?(base)
  end

  # ── Formatting ───────────────────────────────────────────────

  @doc """
  Formats a unit together with its value as a localized string.

  Accepts either a single `t:Localize.Unit.t/0` struct or a list of them.
  A single unit is rendered inline with its value using the locale's
  pluralised pattern (e.g., `"5 meters"`). A list is rendered by
  formatting each element and joining via `Localize.List.to_string/2`,
  which is what produces mixed-unit output like `"6 feet, 0.047 inches"`.

  A list that is one quantity in a mixed unit — units of one kind from
  largest to smallest, whole numbers above the last, each smaller than the
  unit above it, all of one sign — is written as TR35 writes a mixed unit.
  The last unit is rounded with the options given and carries into the
  units above it, so 5 feet 11.9999 inches is `"6 feet"`. A unit written
  as zero is left out, unless all are, when the highest is written. The
  options for digits and rounding apply to the last unit only, and only
  the first unit written shows a minus sign. Any other list is written
  unit by unit. A single mixed unit whose value is a list, as `convert/2`
  returns it, is written as the list of its units is.

  When `:usage` is supplied for a *single* unit — or the unit's struct
  carries a non-`nil` `:usage` field set at `new/3` time — this function
  converts the value into the locale-preferred unit set, as `localize/2`
  does, and formats the resulting list. This is the one-call
  shortcut for the
  preference-resolution → conversion → decomposition → format pipeline.

  The territory used for preference resolution is derived from the
  `:locale` option (via `Localize.Territory.territory_from_locale/1`).
  There is no `:territory` option on `to_string/2`; if you need to
  override the territory independently of the locale, call
  `localize/2` directly and pipe the result back into `to_string/2`.

  For the bare stand-alone unit label without a value, use `display_name/2`.

  ### Arguments

  * `unit_or_units` is a `t:Localize.Unit.t/0` struct or a non-empty
    list of `t:Localize.Unit.t/0` structs.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is the current process
    locale.

  * `:format` is `:long`, `:short`, or `:narrow`.
    The default is `:long`.

  * `:humanize` (single unit only) when `true` renders the unit in
    the unit people expect for its magnitude: bit-, byte-, hertz-
    and watt-based units are scaled through `humanize/2` (honouring
    the `:system` option for `:si` or `:iec` prefixes), and all
    other units are rendered through the usage-based preference
    pipeline using the struct's `:usage` field or `:default`. An
    explicit `:usage` option takes precedence for preference-scaled
    units. The default is `false`.

  * `:usage` (single unit only) is the unit's intended usage. When
    given, triggers `localize/2` before formatting. Accepts an atom
    (`:person_height`) or a CLDR-style string (`"person-height"`). If
    the option is omitted but the struct's `:usage` field is set,
    `localize/2` is still triggered using that value.

  * `:list_options` is a keyword list passed to `Localize.List.to_string/2`
    when rendering a unit list. The default `:list_style` is CLDR's list
    for units in the width of `:format`: `:unit`, `:unit_short` or
    `:unit_narrow`. `list_options: [list_style: :standard]` writes
    "6 feet and 2 inches".

  * `:fractional_digits`, `:min_fractional_digits`,
    `:max_fractional_digits`, `:min_significant_digits`,
    `:max_significant_digits`, `:round_nearest`, `:rounding_mode`,
    `:rounding_priority`, `:trailing_zero_display`,
    `:minimum_integer_digits`, `:sign_display`, `:use_grouping` and
    `:number_system` write the number as they do in
    `Localize.Number.to_string/2`. A `:usage` is written with the rounding
    CLDR gives it, or to a whole number of at least two significant digits
    where CLDR gives none. A digit count or `:round_nearest` replaces that:
    123.5 meters for `usage: :road` in the US is "400 feet", and
    "405 feet" with `max_fractional_digits: 0`.

  * `:grammatical_case` selects a case-keyed pattern variant for the
    unit (e.g. `:nominative`, `:dative`, `:genitive`). Defaults to
    `:nominative`.

  * `:grammatical_gender` is accepted on the public API for cldr_units
    parity. Only meaningful for compound-unit patterns
    (`compound_unit_pattern` keyed by gender); for simple units the
    gender is a fixed property of the unit in CLDR data and the option
    has no effect on output.

  * `:backend` is `:nif` or `:elixir`. The default is `:elixir`. With
    `:nif`, ICU4C formats a unit where the NIF is available and no option
    changes how its number or its name is written. A call with an option
    that does, such as `:grammatical_case` or `:fractional_digits`, or in
    a locale whose number system has rules, is formatted in Elixir.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the unit cannot be formatted.

  ### Examples

      iex> {:ok, unit} = Localize.Unit.new(42, "meter")
      iex> Localize.Unit.to_string(unit)
      {:ok, "42 meters"}

      iex> {:ok, unit} = Localize.Unit.new(1, "meter")
      iex> Localize.Unit.to_string(unit)
      {:ok, "1 meter"}

      iex> {:ok, unit} = Localize.Unit.new(42, "meter")
      iex> Localize.Unit.to_string(unit, format: :short)
      {:ok, "42 m"}

      iex> unit = Localize.Unit.new!(1.83, "meter")
      iex> Localize.Unit.to_string(unit, usage: :person_height, locale: "en-US")
      {:ok, "6 feet, 0.047 inches"}

      iex> unit = Localize.Unit.new!(-5.99999, "foot")
      iex> Localize.Unit.to_string(unit, usage: :person_height, locale: "en-US")
      {:ok, "-6 feet"}

      iex> unit = Localize.Unit.new!(2_000, "meter")
      iex> Localize.Unit.to_string(unit, usage: :road, locale: "de-DE")
      {:ok, "2 Kilometer"}

      iex> unit = Localize.Unit.new!(1234.5, "meter")
      iex> Localize.Unit.to_string(unit, use_grouping: :never, sign_display: :always)
      {:ok, "+1234.5 meters"}

      iex> unit = Localize.Unit.new!(5.5, "foot-and-inch")
      iex> Localize.Unit.to_string(unit)
      {:ok, "5 feet, 6 inches"}

      iex> Localize.Unit.new!(1_500_000, "byte")
      ...> |> Localize.Unit.to_string(humanize: true, format: :narrow)
      {:ok, "1.5MB"}

      iex> Localize.Unit.new!(1_500, "meter")
      ...> |> Localize.Unit.to_string(humanize: true, locale: :de)
      {:ok, "1,5 Kilometer"}

  """
  @spec to_string(t() | [t(), ...], Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(unit_or_units, options \\ [])

  def to_string([%__MODULE__{} | _] = units, options) when is_keyword_list(options) do
    with {:ok, written} <- written_units(units, options) do
      format_written(written)
    end
  end

  def to_string(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    with {:ok, written} <- written_units(unit, options) do
      format_written(written)
    end
  end

  def to_string(_unit_or_units, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def to_string(unit_or_units, _options) do
    {:error,
     Localize.Utils.Helpers.invalid_value(unit_or_units, "a Localize.Unit or a list of them")}
  end

  # What a unit, or a list of units, is written as: `{:unit, unit, options}`,
  # or `{:list, parts, list_options}` for units that are joined as a list, each
  # part a unit with the options that write it. The locale is validated here,
  # once, and every function the options reach takes the tag as it stands.
  defp written_units(unit_or_units, options) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_locale_option(options) do
      units_written(unit_or_units, options)
    end
  end

  defp units_written([_ | _] = units, options) do
    written_list(units, options)
  end

  defp units_written(unit, options) do
    with {:ok, unit, options} <- maybe_humanize(unit, options) do
      if Keyword.has_key?(options, :usage) or not is_nil(unit.usage) do
        written_for_usage(unit, options)
      else
        written_value(unit, merge_struct_format_options(unit, options))
      end
    end
  end

  defp written_for_usage(unit, options) do
    preference_options = Keyword.take(options, [:usage, :locale])
    list_options = Keyword.drop(options, [:usage])

    with {:ok, targets, format_options} <- preferred_targets(unit, preference_options),
         {:ok, list_options, element_options} <- list_options(list_options),
         {:ok, parts} <- written_targets(unit, targets, format_options, element_options) do
      {:ok, {:list, parts, list_options}}
    end
  end

  # A mixed unit's value, as `convert/2` returns it, is one number for each of
  # its units, written as the list of those units is.
  defp written_value(
         %__MODULE__{parsed: {:mixed_unit, units}, value: [_ | _] = values},
         options
       ) do
    if length(units) == length(values) do
      with {:ok, components} <- mixed_components(units, values, []) do
        written_list(components, options)
      end
    else
      {:error,
       Localize.Utils.Helpers.invalid_value(values, "one number for each unit of the mixed unit")}
    end
  end

  # A single number of a mixed unit is of its first unit, so 5.5
  # "foot-and-inch" is split over the units and written as 5 feet, 6 inches.
  defp written_value(
         %__MODULE__{parsed: {:mixed_unit, _units} = parsed, value: value} = unit,
         options
       )
       when not is_nil(value) do
    with {:ok, split} <- convert_to_mixed(unit, parsed) do
      written_value(split, options)
    end
  end

  defp written_value(unit, options) do
    {:ok, {:unit, unit, options}}
  end

  defp mixed_components([], [], components) do
    {:ok, Enum.reverse(components)}
  end

  defp mixed_components([unit | units], [value | values], components) do
    name =
      unit
      |> Conversion.single_unit_ast()
      |> Conversion.unit_name()

    with {:ok, component} <- new(value, name) do
      mixed_components(units, values, [component | components])
    end
  end

  # The units of a quantity split over a locale's preferred units, each with
  # the options that write it.
  defp written_targets(unit, [_single] = targets, format_options, options) do
    with {:ok, [converted]} <- decompose(unit, targets, format_options) do
      {:ok, [{converted, merge_struct_format_options(converted, options)}]}
    end
  end

  defp written_targets(unit, targets, format_options, options) do
    last_options = merge_format_options(format_options, options)

    number_options = last_number_options(last_options)

    with {:ok, units} <- target_units(unit, targets),
         {:ok, split} <-
           split_value(unit, Enum.map(units, & &1.parsed), written_with(number_options)) do
      {:ok, written_parts(units, split, last_options, number_options)}
    end
  end

  defp written_with(number_options) do
    fn value -> Localize.Unit.Formatter.written_number(value, number_options) end
  end

  # The last unit's number options, validated once both to split the value
  # and to write the last unit. Options that do not validate are kept as they
  # are, so writing the unit returns the error, as it did before.
  defp last_number_options(last_options) do
    case Localize.Unit.Formatter.number_options(last_options) do
      {:ok, number_options} -> number_options
      {:error, _exception} -> last_options
    end
  end

  # TR35 on writing a mixed unit: only the last unit has a fraction, so only
  # it takes the options about digits; a unit written as zero is left out,
  # and if every unit would be, the highest is written with zero; and "only
  # the highest unit shows the minus sign: eg, “-3 hours 27 minutes”".
  defp written_parts(units, {whole_numbers, last, written}, last_options, number_options) do
    {higher_units, [last_unit]} = Enum.split(units, -1)

    higher_parts =
      for {unit, whole_number} <- Enum.zip(higher_units, whole_numbers), whole_number != 0 do
        whole_part(unit, whole_number, last_options)
      end

    last_parts =
      if zero_value?(written) do
        []
      else
        [last_part(%{last_unit | value: last}, last_options, number_options)]
      end

    case higher_parts ++ last_parts do
      [] -> [whole_part(hd(units), highest_zero(last), last_options)]
      [first | rest] -> [first | Enum.map(rest, &unsigned_part(&1, written))]
    end
  end

  # The last unit carries the number options validated for it, so it is not
  # validated again.
  defp last_part(unit, last_options, %Localize.Number.Format.Options{} = number_options) do
    {unit, last_options, number_options}
  end

  defp last_part(unit, last_options, _not_validated) do
    {unit, last_options}
  end

  defp whole_part(unit, whole_number, options) do
    whole_options =
      unit
      |> merge_struct_format_options(options)
      |> Keyword.drop(@digit_options)

    {%{unit | value: whole_number}, whole_options}
  end

  # A quantity that is negative and rounds to nothing keeps its sign, as a
  # single unit does.
  defp highest_zero(last) do
    if Conversion.negative_zero?(last) or negative_value?(last) do
      -0.0
    else
      0
    end
  end

  # The last value was rounded with its sign, which a mode such as `:floor`
  # needs, so its digits are taken from that and not rounded again without.
  # A unit whose options lose their sign display is validated with them anew.
  defp unsigned_part({unit, options, number_options}, written) do
    case unsigned_part({unit, options}, written) do
      {unsigned_unit, ^options} -> {unsigned_unit, options, number_options}
      unsigned -> unsigned
    end
  end

  defp unsigned_part({%{value: value} = unit, options}, written) do
    options = Keyword.replace(options, :sign_display, :never)

    cond do
      not negative_value?(value) -> {unit, options}
      is_integer(value) -> {%{unit | value: abs(value)}, options}
      true -> {%{unit | value: written}, options}
    end
  end

  defp negative_value?(%Decimal{sign: sign, coef: coef}) do
    sign == -1 and coef != 0
  end

  defp negative_value?(value) do
    value < 0
  end

  defp zero_value?(%Decimal{coef: coef}) do
    coef == 0
  end

  defp zero_value?(value) do
    value == 0
  end

  # `humanize: true` renders the unit the way people expect for its
  # kind: bit-, byte-, hertz- and watt-based units scale through the
  # `humanize/2` prefix ladder, every other unit goes through the
  # usage-based preference pipeline with the struct's usage or
  # `:default`. An explicit `:usage` option still wins for
  # preference-scaled units.
  defp maybe_humanize(unit, options) do
    {humanize?, options} = Keyword.pop(options, :humanize, false)

    cond do
      humanize? != true ->
        {:ok, unit, options}

      match?({:ok, _base}, humanizable_base_unit(unit)) ->
        with {:ok, humanized} <- humanize(unit, Keyword.take(options, [:system])) do
          {:ok, humanized, options}
        end

      true ->
        {:ok, unit, Keyword.put_new(options, :usage, unit.usage || :default)}
    end
  end

  # The unit's struct may carry `:format_options` — typically `[round_nearest: N]`
  # stamped on by `localize/2` from CLDR's unitPreferenceData skeleton. Caller-
  # supplied options on `to_string/2` win, so the struct's options act as a
  # default that the caller can override.
  defp merge_struct_format_options(%__MODULE__{format_options: format_options}, options) do
    merge_format_options(format_options, options)
  end

  # A precision the caller gives replaces the preference's rounding, as in ICU,
  # rather than being applied after it: 405.18 feet at no fraction digits is
  # "405 feet", not the "400 feet" of a road's increment of 50.
  defp merge_format_options([], options) do
    options
  end

  defp merge_format_options(format_options, options) do
    if Enum.any?(@precision_options, &(not is_nil(options[&1]))) do
      format_options
      |> Keyword.drop([:rounding_priority | @precision_options])
      |> Keyword.merge(options)
    else
      Keyword.merge(format_options, options)
    end
  end

  defp written_list(units, options) do
    with {:ok, list_options, element_options} <- list_options(options) do
      {:ok, {:list, list_parts(units, element_options), list_options}}
    end
  end

  # The options for joining the units and those for writing each of them.
  # TR35: "the appropriate width of the unit listPattern can be used to
  # compose the units in a sequence".
  defp list_options(options) do
    {list_options, element_options} = Keyword.pop(options, :list_options, [])
    locale = Keyword.get(element_options, :locale, Localize.get_locale())

    if is_keyword_list(list_options) do
      default_options = [locale: locale, list_style: unit_list_style(element_options[:format])]
      {:ok, Keyword.merge(default_options, list_options), element_options}
    else
      {:error,
       Localize.InvalidValueError.exception(
         value: list_options,
         expected: "a keyword list",
         context: "the :list_options option"
       )}
    end
  end

  defp unit_list_style(:short) do
    :unit_short
  end

  defp unit_list_style(:narrow) do
    :unit_narrow
  end

  defp unit_list_style(_long) do
    :unit
  end

  # A list that is one quantity in a mixed unit, as `localize/2` returns, is
  # written as one. Any other list is written unit by unit, as it is given.
  defp list_parts([_first, _second | _rest] = units, options) do
    case mixed_quantity(units) do
      {:ok, whole_numbers, last, linear_units} ->
        last_options = merge_struct_format_options(List.last(units), options)
        number_options = last_number_options(last_options)
        split = Mixed.carry(whole_numbers, last, linear_units, written_with(number_options))
        written_parts(units, split, last_options, number_options)

      _not_one_quantity ->
        separate_parts(units, options)
    end
  end

  defp list_parts(units, options) do
    separate_parts(units, options)
  end

  # Units written one by one, each with its own options and the number
  # options those validate to, validated once for each distinct set: units
  # that carry no format options of their own share one validation.
  defp separate_parts(units, options) do
    parts =
      Enum.map(units, fn
        %__MODULE__{} = unit -> {unit, merge_struct_format_options(unit, options)}
        other -> {other, options}
      end)

    validated =
      parts
      |> Enum.flat_map(&unit_options/1)
      |> Enum.uniq()
      |> Map.new(&{&1, validated_number_options(&1)})

    Enum.map(parts, fn
      {%__MODULE__{} = unit, unit_options} -> {unit, unit_options, validated[unit_options]}
      other -> other
    end)
  end

  defp unit_options({%__MODULE__{}, unit_options}) do
    [unit_options]
  end

  defp unit_options(_not_a_unit) do
    []
  end

  # Number options that do not validate are left for the formatter to
  # validate again, so writing the unit returns the error.
  defp validated_number_options(unit_options) do
    case Localize.Unit.Formatter.number_options(unit_options) do
      {:ok, number_options} -> number_options
      {:error, _exception} -> nil
    end
  end

  defp mixed_quantity(units) do
    with {:ok, ratios} <- exact_values(units),
         {:ok, linear_units} <- linear_units(Enum.map(units, & &1.parsed)),
         :ok <- one_quantity(units, ratios, linear_units) do
      whole_numbers =
        ratios
        |> Enum.drop(-1)
        |> Enum.map(fn {numerator, denominator} -> Kernel.div(numerator, denominator) end)

      {:ok, whole_numbers, List.last(units).value, linear_units}
    end
  end

  defp one_quantity(units, ratios, linear_units) do
    if Mixed.mixed?(ratios, linear_units) and one_kind?(units) do
      :ok
    else
      :error
    end
  end

  defp exact_values(units) do
    ratios =
      Enum.flat_map(units, fn unit ->
        case exact_value(unit) do
          {:ok, {_numerator, _denominator} = ratio} -> [ratio]
          _no_ratio -> []
        end
      end)

    if length(ratios) == length(units) do
      {:ok, ratios}
    else
      :error
    end
  end

  defp exact_value(%__MODULE__{value: value}) do
    Exact.from_number(value)
  end

  defp exact_value(_not_a_unit) do
    :error
  end

  defp one_kind?([first | rest]) do
    Enum.all?(rest, &Conversion.convertible?(first.parsed, &1.parsed))
  end

  defp format_written({:unit, unit, options}) do
    Localize.Unit.Formatter.to_string(unit, options)
  end

  defp format_written({:list, parts, list_options}) do
    with {:ok, strings} <- format_each(parts, &Localize.Unit.Formatter.to_string/3) do
      Localize.List.to_string(strings, list_options)
    end
  end

  defp written_to_parts({:unit, unit, options}) do
    Localize.Unit.Formatter.to_parts(unit, options)
  end

  defp written_to_parts({:list, parts, list_options}) do
    with {:ok, unit_parts} <- format_each(parts, &Localize.Unit.Formatter.to_parts/3),
         {:ok, joined} <- Localize.List.intersperse(unit_parts, list_options) do
      {:ok, Enum.map(joined, &list_part/1)}
    end
  end

  # The text a list pattern puts between its elements is literal.
  defp list_part(%{type: _type} = part) do
    part
  end

  defp list_part(text) do
    %{type: :literal, value: text}
  end

  defp format_part({%__MODULE__{} = unit, options}, formatter) do
    formatter.(unit, options, nil)
  end

  defp format_part({%__MODULE__{} = unit, options, number_options}, formatter) do
    formatter.(unit, options, number_options)
  end

  defp format_part({not_a_unit, _options}, _formatter) do
    {:error, invalid_unit(not_a_unit)}
  end

  defp format_each(parts, formatter) do
    formatted =
      Enum.reduce_while(parts, {:ok, []}, fn part, {:ok, formatted} ->
        case format_part(part, formatter) do
          {:ok, written} -> {:cont, {:ok, [written | formatted]}}
          {:error, _exception} = error -> {:halt, error}
        end
      end)

    with {:ok, reversed} <- formatted do
      {:ok, Enum.reverse(reversed)}
    end
  end

  @doc """
  Same as `to_string/2` but raises on error.

  ### Arguments

  * `unit_or_units` is a `t:Localize.Unit.t/0` struct or a non-empty
    list of `t:Localize.Unit.t/0` structs.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  ### Raises

  * Raises an exception if the unit cannot be formatted.

  ### Examples

      iex> unit = Localize.Unit.new!(42, "meter")
      iex> Localize.Unit.to_string!(unit)
      "42 meters"

      iex> unit = Localize.Unit.new!(42, "meter")
      iex> Localize.Unit.to_string!(unit, format: :short)
      "42 m"

  """
  @spec to_string!(t() | [t(), ...], Keyword.t()) :: String.t()
  def to_string!(unit_or_units, options \\ []) do
    case to_string(unit_or_units, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats two units of the same kind as a localized range.

  The unit pattern is applied once to the formatted numeric range per TR35: the pattern's plural category comes from the TR35 plural-range rules (`Localize.Number.PluralRule.Range`), so "0–1 jour" is singular in French while "1–2 jours" is plural.

  ### Arguments

  * `unit_start` is a `t:Localize.Unit.t/0` struct for the range start.

  * `unit_end` is a `t:Localize.Unit.t/0` struct for the range end. Must have the same unit name as `unit_start`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is `Localize.get_locale/0`.

  * `:format` is `:long`, `:short`, or `:narrow`. The default is `:long`.

  * The number-formatting options of `to_string/2` (`:fractional_digits`, `:rounding_mode`, and friends) apply to both endpoints.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the units differ, they are a mixed unit such as `foot-and-inch`, or the options are invalid.

  ### Examples

      iex> {:ok, unit_start} = Localize.Unit.new(2, "kilometer")
      iex> {:ok, unit_end} = Localize.Unit.new(5, "kilometer")
      iex> Localize.Unit.to_range_string(unit_start, unit_end, locale: :en)
      {:ok, "2–5 kilometers"}

      iex> {:ok, unit_start} = Localize.Unit.new(2, "kilometer")
      iex> {:ok, unit_end} = Localize.Unit.new(5, "kilometer")
      iex> Localize.Unit.to_range_string(unit_start, unit_end, locale: :en, format: :short)
      {:ok, "2–5 km"}

      iex> {:ok, unit_start} = Localize.Unit.new(2, "megabyte-per-fortnight")
      iex> {:ok, unit_end} = Localize.Unit.new(5, "megabyte-per-fortnight")
      iex> Localize.Unit.to_range_string(unit_start, unit_end, locale: :en)
      {:ok, "2–5 megabytes per fortnight"}

  """
  @spec to_range_string(t(), t(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_range_string(unit_start, unit_end, options \\ [])

  def to_range_string(%__MODULE__{} = unit_start, %__MODULE__{} = unit_end, options)
      when is_keyword_list(options) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_locale_option(options) do
      Localize.Unit.Formatter.to_range_string(unit_start, unit_end, options)
    end
  end

  def to_range_string(unit_start, unit_end, options) do
    invalid_range_arguments(unit_start, unit_end, options)
  end

  # Range arguments of the wrong type, reporting the options first.
  defp invalid_range_arguments(_unit_start, _unit_end, options)
       when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp invalid_range_arguments(%__MODULE__{}, unit_end, _options) do
    {:error, invalid_unit(unit_end)}
  end

  defp invalid_range_arguments(unit_start, _unit_end, _options) do
    {:error, invalid_unit(unit_start)}
  end

  # Single-unit arguments of the wrong type, reporting the options first.
  defp invalid_unit_arguments(_unit, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp invalid_unit_arguments(unit, _options) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Same as `to_range_string/3` but raises on error.

  ### Arguments

  * `unit_start` is a `t:Localize.Unit.t/0` struct for the range start.

  * `unit_end` is a `t:Localize.Unit.t/0` struct for the range end.

  * `options` is a keyword list of options. See `to_range_string/3`.

  ### Returns

  * A formatted string.

  ### Raises

  * Raises an exception if the range cannot be formatted.

  ### Example

      iex> Localize.Unit.to_range_string!(Localize.Unit.new!(2, "kilometer"), Localize.Unit.new!(5, "kilometer"), locale: :en)
      "2–5 kilometers"

  """
  @spec to_range_string!(t(), t(), Keyword.t()) :: String.t()
  def to_range_string!(unit_start, unit_end, options \\ []) do
    case to_range_string(unit_start, unit_end, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats two units of the same kind into typed range parts, mirroring ECMA-402's `formatRangeToParts` for unit style.

  The parts concatenate to exactly the string `to_range_string/3` produces with the same options. The numeric range's parts keep their `:start_range` / `:end_range` / `:shared` sources; the unit pattern's text carries source `:shared` with the unit name tagged `:unit`.

  ### Arguments

  * `unit_start` is a `t:Localize.Unit.t/0` struct for the range start.

  * `unit_end` is a `t:Localize.Unit.t/0` struct for the range end. Must have the same unit name as `unit_start`.

  * `options` is a keyword list of options. See `to_range_string/3`.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t(), source: atom()}` maps.

  * `{:error, exception}` if the units differ, they are a mixed unit such as `foot-and-inch`, or the options are invalid.

  ### Examples

      iex> {:ok, unit_start} = Localize.Unit.new(2, "kilometer")
      iex> {:ok, unit_end} = Localize.Unit.new(5, "kilometer")
      iex> Localize.Unit.to_range_parts(unit_start, unit_end, locale: :en)
      {:ok,
       [
         %{type: :integer, value: "2", source: :start_range},
         %{type: :literal, value: "–", source: :shared},
         %{type: :integer, value: "5", source: :end_range},
         %{type: :literal, value: " ", source: :shared},
         %{type: :unit, value: "kilometers", source: :shared}
       ]}

  """
  @spec to_range_parts(t(), t(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t(), source: atom()}]} | {:error, Exception.t()}
  def to_range_parts(unit_start, unit_end, options \\ [])

  def to_range_parts(%__MODULE__{} = unit_start, %__MODULE__{} = unit_end, options)
      when is_keyword_list(options) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_locale_option(options) do
      Localize.Unit.Formatter.to_range_parts(unit_start, unit_end, options)
    end
  end

  def to_range_parts(unit_start, unit_end, options) do
    invalid_range_arguments(unit_start, unit_end, options)
  end

  @doc """
  Same as `to_range_parts/3` but raises on error.

  ### Arguments

  * `unit_start` is a `t:Localize.Unit.t/0` struct for the range start.

  * `unit_end` is a `t:Localize.Unit.t/0` struct for the range end.

  * `options` is a keyword list of options. See `to_range_parts/3`.

  ### Returns

  * A list of `%{type: atom(), value: String.t(), source: atom()}` maps.

  ### Raises

  * Raises an exception if the range cannot be decomposed into parts.

  ### Example

      iex> Localize.Unit.to_range_parts!(Localize.Unit.new!(2, "kilometer"), Localize.Unit.new!(5, "kilometer"), locale: :en) |> length()
      5

  """
  @spec to_range_parts!(t(), t(), Keyword.t()) ::
          [%{type: atom(), value: String.t(), source: atom()}]
  def to_range_parts!(unit_start, unit_end, options \\ []) do
    case to_range_parts(unit_start, unit_end, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a unit into a list of typed parts, mirroring ECMA-402's `formatToParts` for unit style.

  The parts concatenate to exactly the string `to_string/2` produces with the same options, `:usage` and `:humanize` included. A list of units, and a single unit that is written as several, such as "6 feet and 1 inch", have the parts of each unit with the text that joins them as `:literal` parts. The number's segments come from `Localize.Number.to_parts/2`; the unit pattern text is tagged `:unit` with its surrounding whitespace as `:literal` parts. A unit without a value is its display name, one `:unit` part.

  ### Arguments

  * `unit_or_units` is a `t:Localize.Unit.t/0` struct or a non-empty list of them.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is `Localize.get_locale/0`.

  * `:format` is `:long`, `:short`, or `:narrow`. The default is `:long`.

  * The other options of `to_string/2` apply too, except `:backend`: the parts are produced by the Elixir formatter.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t()}` maps.

  * `{:error, exception}` if the options are invalid, or a currency unit has no value.

  ### Examples

      iex> {:ok, unit} = Localize.Unit.new(42, "meter")
      iex> Localize.Unit.to_parts(unit, locale: :en)
      {:ok,
       [
         %{type: :integer, value: "42"},
         %{type: :literal, value: " "},
         %{type: :unit, value: "meters"}
       ]}

      iex> {:ok, unit} = Localize.Unit.new(70, "inch")
      iex> Localize.Unit.to_parts(unit, usage: :person_height, locale: "en-US")
      {:ok,
       [
         %{type: :integer, value: "5"},
         %{type: :literal, value: " "},
         %{type: :unit, value: "feet"},
         %{type: :literal, value: ", "},
         %{type: :integer, value: "10"},
         %{type: :literal, value: " "},
         %{type: :unit, value: "inches"}
       ]}

  """
  @spec to_parts(t() | [t(), ...], Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(unit_or_units, options \\ [])

  def to_parts([%__MODULE__{} | _] = units, options) when is_keyword_list(options) do
    with {:ok, written} <- written_units(units, options) do
      written_to_parts(written)
    end
  end

  def to_parts(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    with {:ok, written} <- written_units(unit, options) do
      written_to_parts(written)
    end
  end

  def to_parts(unit, options) do
    invalid_unit_arguments(unit, options)
  end

  @doc """
  Same as `to_parts/2` but raises on error.

  ### Arguments

  * `unit_or_units` is a `t:Localize.Unit.t/0` struct or a non-empty list of them.

  * `options` is a keyword list of options. See `to_parts/2`.

  ### Returns

  * A list of `%{type: atom(), value: String.t()}` maps.

  ### Raises

  * Raises an exception if the unit cannot be decomposed into parts.

  ### Example

      iex> Localize.Unit.to_parts!(Localize.Unit.new!(42, "meter"), locale: :en) |> length()
      3

  """
  @spec to_parts!(t() | [t(), ...], Keyword.t()) :: [%{type: atom(), value: String.t()}]
  def to_parts!(unit_or_units, options \\ []) do
    case to_parts(unit_or_units, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a unit as an iolist.

  Same as `to_string/2` but returns an iolist for efficient
  IO operations without an intermediate binary allocation.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct.

  * `options` is a keyword list of formatting options (same as `to_string/2`).

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, iolist}` or `{:error, exception}`.

  ### Examples

      iex> {:ok, unit} = Localize.Unit.new(42, "meter")
      iex> Localize.Unit.to_iolist(unit)
      {:ok, ["42 meters"]}

  """
  @spec to_iolist(t(), Keyword.t()) :: {:ok, iolist()} | {:error, Exception.t()}
  def to_iolist(unit, options \\ [])

  def to_iolist(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    case to_string(unit, options) do
      {:ok, string} -> {:ok, [string]}
      error -> error
    end
  end

  def to_iolist(unit, options) do
    invalid_unit_arguments(unit, options)
  end

  @doc """
  Returns the grammatical gender of a unit in a locale.

  The gender recorded in the CLDR unit data is authoritative when
  present. A unit without one takes the gender of the part TR35 derives
  it from: "meter" for "megameter" and "square-meter", the unit above
  the "per", and in a product the last unit, or in French the first.
  Without that either, the gender is found
  through `Localize.Inflection.feature/3` from the unit's
  nominative singular pattern text, but only when that text is in
  the locale's inflection dictionary — gender is never guessed.

  ### Arguments

  * `unit` is a `t:Localize.Unit.t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is the current process
    locale.

  ### Returns

  * `{:ok, gender}` with a gender atom such as `:masculine`,
    `:feminine`, `:neuter` or `:common`, or

  * `{:error, exception}` when the unit has no CLDR pattern data or
    the gender cannot be determined for the locale.

  ### Examples

      iex> Localize.Unit.grammatical_gender(Localize.Unit.new!(1, "kilometer"), locale: :de)
      {:ok, :masculine}

      iex> Localize.Unit.grammatical_gender(Localize.Unit.new!(1, "hour"), locale: :es)
      {:ok, :feminine}

      iex> {:error, error} = Localize.Unit.grammatical_gender(Localize.Unit.new!(1, "kilometer"), locale: :en)
      iex> error.keys
      [:grammatical_gender, "kilometer"]

  """
  @spec grammatical_gender(t(), Keyword.t()) :: {:ok, atom()} | {:error, Exception.t()}
  def grammatical_gender(unit, options \\ [])

  def grammatical_gender(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    Localize.Unit.Formatter.grammatical_gender(unit, options)
  end

  def grammatical_gender(unit, options) do
    invalid_unit_arguments(unit, options)
  end

  # ── Arithmetic ────────────────────────────────────────────────

  @doc """
  Adds two convertible units.

  The value of `unit_2` is converted to the unit type of `unit_1`
  before addition. The result retains the unit type of `unit_1`.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` or `{:error, exception}`.

  ### Examples

      iex> {:ok, a} = Localize.Unit.new(1, "kilometer")
      iex> {:ok, b} = Localize.Unit.new(500, "meter")
      iex> {:ok, result} = Localize.Unit.add(a, b)
      iex> result.value
      1.5

  """
  @spec add(t(), t()) :: {:ok, t()} | {:error, Exception.t() | String.t()}
  defdelegate add(unit_1, unit_2), to: Localize.Unit.Math

  @doc """
  Subtracts `unit_2` from `unit_1`.

  The value of `unit_2` is converted to the unit type of `unit_1`.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` or `{:error, exception}`.

  ### Examples

      iex> {:ok, a} = Localize.Unit.new(5, "kilometer")
      iex> {:ok, b} = Localize.Unit.new(2000, "meter")
      iex> {:ok, result} = Localize.Unit.sub(a, b)
      iex> result.value
      3.0

  """
  @spec sub(t(), t()) :: {:ok, t()} | {:error, Exception.t() | String.t()}
  defdelegate sub(unit_1, unit_2), to: Localize.Unit.Math

  @doc """
  Multiplies a unit by a scalar or another unit, or a scalar by a
  unit.

  A unit and a number, in either order, scale the unit's value. Two
  units produce a compound unit (e.g., meter × second).

  ### Arguments

  * `multiplicand` and `multiplier` are each a `%Localize.Unit{}`
    struct, a number or a `Decimal`. At least one of them is a unit.

  ### Returns

  * `{:ok, unit}`, or

  * `{:ok, number}` where every unit cancels, or

  * `{:error, exception}`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(5, "meter")
      iex> {:ok, result} = Localize.Unit.mult(m, 3)
      iex> result.value
      15
      iex> Localize.Unit.mult(3, m) == {:ok, result}
      true

  """
  @spec mult(t() | number() | Decimal.t(), t() | number() | Decimal.t()) ::
          {:ok, t() | number() | Decimal.t()} | {:error, Exception.t()}
  defdelegate mult(multiplicand, multiplier), to: Localize.Unit.Math

  @doc """
  Divides a unit by a scalar or another unit, or a scalar by a unit.

  When divided by a number, the value is scaled. When divided by
  another unit, a per-unit compound is produced (e.g., meter ÷ second).
  A number divided by a unit is of the inverse unit.

  ### Arguments

  * `dividend` and `divisor` are each a `%Localize.Unit{}` struct, a
    number or a `Decimal`. At least one of them is a unit.

  ### Returns

  * `{:ok, unit}`, or

  * `{:ok, number}` where every unit cancels, or

  * `{:error, exception}`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(10, "meter")
      iex> {:ok, result} = Localize.Unit.div(m, 2)
      iex> result.value
      5.0
      iex> {:ok, result} = Localize.Unit.div(5, m)
      iex> {result.value, result.name}
      {0.5, "per-meter"}

  """
  @spec div(t() | number() | Decimal.t(), t() | number() | Decimal.t()) ::
          {:ok, t() | number() | Decimal.t()} | {:error, Exception.t()}
  defdelegate div(dividend, divisor), to: Localize.Unit.Math

  @doc """
  Negates a unit's value.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `{:ok, unit}` or `{:error, exception}`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(10, "meter")
      iex> {:ok, negated} = Localize.Unit.negate(m)
      iex> negated.value
      -10

  """
  @spec negate(t()) :: {:ok, t()} | {:error, Exception.t()}
  defdelegate negate(unit), to: Localize.Unit.Math

  @doc """
  Compares two convertible units.

  The quantities are compared exactly, in any mixture of integers, floats
  and `Decimal`s, and in mixed units. A float stands for the shortest
  decimal that names it, so 0.1 meter equals 10 centimeters.

  A float or `Decimal` also equals the quantity it is the rounded
  conversion of, so a unit equals itself converted to any other: one foot
  equals the 0.3333333333333333 yard that `convert/2` gives for it.

  Beaufort has no conversion factor. `unit_2` is converted to the scale of
  `unit_1` when that is in Beaufort, and to a speed when only `unit_2` is.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct with a value.

  * `unit_2` is a `%Localize.Unit{}` struct with a value.

  ### Returns

  * `:lt`, `:eq`, or `:gt`.

  * `{:error, exception}` if the units are not convertible, if either has
    no value, or if either value is NaN, which has no order.

  ### Examples

      iex> {:ok, a} = Localize.Unit.new(1, "kilometer")
      iex> {:ok, b} = Localize.Unit.new(500, "meter")
      iex> Localize.Unit.compare(a, b)
      :gt

      iex> {:ok, a} = Localize.Unit.new(5, "foot")
      iex> {:ok, b} = Localize.Unit.new(60, "inch")
      iex> Localize.Unit.compare(a, b)
      :eq

  """
  @spec compare(t(), t()) :: :lt | :eq | :gt | {:error, Exception.t()}
  def compare(%__MODULE__{value: v1} = _unit_1, %__MODULE__{value: v2} = _unit_2)
      when is_nil(v1) or is_nil(v2) do
    {:error, Localize.UnitNoValueError.exception(operation: :compare)}
  end

  def compare(%__MODULE__{} = unit_1, %__MODULE__{} = unit_2) do
    with :ok <- check_convertible(unit_2, unit_1.name, unit_1.parsed) do
      Conversion.compare(unit_1.value, unit_1.parsed, unit_2.value, unit_2.parsed)
    end
  end

  def compare(%__MODULE__{}, unit_2) do
    {:error, invalid_unit(unit_2)}
  end

  def compare(unit_1, _unit_2) do
    {:error, invalid_unit(unit_1)}
  end

  # ── Localize ──────────────────────────────────────────────────

  @doc """
  Converts a unit into the locale-preferred unit set for a given usage.

  Resolves the preferred unit list with `Localize.Unit.Preference.preferred_units/2`
  (driven by `:usage` and `:territory`), then decomposes the value across
  that list. The result is a list of `t:Localize.Unit.t/0` structs ready
  to be rendered with `to_string/2`.

  This is the convenience wrapper for the common
  preference-resolution → conversion → decomposition pipeline. Pass the
  returned list straight to `Localize.Unit.to_string/2` to render it as
  a localized unit list (e.g. `"6 feet, 0.047 inches"`).

  ### Arguments

  * `unit` is a `t:Localize.Unit.t/0` struct with a value.

  * `options` is a keyword list of options.

  ### Options

  * `:usage` is the unit's intended usage. Accepts an atom
    (`:person_height`) or a CLDR-style string (`"person-height"`).
    If omitted, falls back to the struct's `:usage` field, then to
    `:default`.

  * `:territory` is a territory code atom (e.g. `:US`, `:DE`). If
    omitted, derived from the current locale.

  * `:locale` is a locale identifier used to derive `:territory` when
    `:territory` is not given.

  ### Returns

  * `{:ok, units}` where `units` is a non-empty list of
    `t:Localize.Unit.t/0` structs, in preference order (largest unit
    first). Units with no value are left out, and a zero quantity is zero
    of the largest. The last carries the rounding of its preference, which
    `to_string/2` writes it with unless given a precision; its value is not
    rounded.

  * `{:error, exception}` if preferences cannot be resolved or the
    decomposition fails.

  ### Examples

      iex> unit = Localize.Unit.new!(1.83, "meter")
      iex> {:ok, parts} = Localize.Unit.localize(unit, usage: :person_height, territory: :US)
      iex> Enum.map(parts, fn u -> u.name end)
      ["foot", "inch"]

      iex> unit = Localize.Unit.new!(2_000, "meter")
      iex> {:ok, [km]} = Localize.Unit.localize(unit, usage: :road, territory: :DE)
      iex> {km.name, km.value}
      {"kilometer", 2.0}

  """
  @spec localize(t(), Keyword.t()) :: {:ok, [t()]} | {:error, Exception.t()}
  def localize(unit, options \\ [])

  def localize(%__MODULE__{value: nil}, options) when is_keyword_list(options) do
    {:error, Localize.UnitNoValueError.exception(operation: :localize)}
  end

  def localize(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    with {:ok, targets, format_options} <- preferred_targets(unit, options),
         {:ok, parts} <- decompose(unit, targets, format_options) do
      resolved_usage = resolved_usage_string(options, unit)
      {:ok, Enum.map(parts, &%{&1 | usage: resolved_usage})}
    end
  end

  def localize(unit, options) do
    invalid_unit_arguments(unit, options)
  end

  defp preferred_targets(unit, options) do
    with {:ok, units, format_options} <-
           Localize.Unit.Preference.preferred_units(unit, options) do
      {:ok, Enum.map(units, &unit_name_string/1), preference_rounding(format_options)}
    end
  end

  # TR35 on a preference without a skeleton: "the default is
  # precision-integer/@@* for rounding to the nearest integer while
  # guaranteeing at least 2 significant digits".
  defp preference_rounding([]) do
    @preference_rounding
  end

  defp preference_rounding([_ | _] = format_options) do
    format_options
  end

  # `Localize.Unit.Preference.preferred_units/2` reports units as atoms with
  # underscores (`:cubic_inch`), while every CLDR identifier — and so the
  # parser — spells them with hyphens (`"cubic-inch"`). `Atom.to_string/1`
  # alone leaves the underscores in place, which parses only for the
  # single-word preferences (`:liter`, `:foot`) and fails for the 35 that are
  # not, taking the default usage of speed, volume, area, energy and pressure
  # with it.
  defp unit_name_string(name) when is_atom(name) do
    name |> Atom.to_string() |> String.replace("_", "-")
  end

  # A derived compound base unit — `"candela-per-bit"` — comes back as a
  # string rather than an atom, because the set of compounds a caller can
  # ask for is unbounded and interning them would be an atom-table vector.
  defp unit_name_string(name) when is_binary(name) do
    name
  end

  # Mirror cldr_units: stamp the resolved usage onto each decomposed child so
  # downstream formatting (or struct comparisons in tests) can see it. The
  # struct stores usage as the canonical CLDR-style hyphenated string
  # (e.g. "person-height"), so atoms passed via the options keyword list
  # are converted accordingly.
  defp resolved_usage_string(options, %__MODULE__{usage: struct_usage}) do
    case Keyword.get(options, :usage) do
      nil -> struct_usage
      explicit when is_atom(explicit) -> explicit |> Atom.to_string() |> String.replace("_", "-")
      explicit when is_binary(explicit) -> explicit
      _other -> struct_usage
    end
  end

  # ── Decompose ─────────────────────────────────────────────────

  @doc """
  Decomposes a unit into a list of units with the given target units.

  This is used for mixed-unit formatting, for example converting
  1.75 meters into `[1 meter, 75 centimeters]` or 5.25 feet into
  `[5 feet, 3 inches]`.

  Each target unit receives the integer part of the remaining value,
  except the last unit which receives the remainder.

  The quantity is split exactly, and the last value is then a `Decimal`
  when the input value is one and a float otherwise. For a negative value
  every part is negative. NaN and the infinities have no integer part and
  stay with the first unit.

  Units whose value is zero are skipped (so decomposing 1.5 m into
  `["meter", "kilometer", "centimeter"]` skips the kilometer entry).
  When every value is zero, the first unit is returned with zero.

  When `format_options` is given, those options are attached to the
  final (trailing) unit's `:format_options` field — typically a
  `[round_nearest: N]` skeleton lifted from CLDR's preference data.
  `Localize.Unit.localize/2` uses this to thread CLDR's skeletons
  through to `to_string/2`.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct with a value.

  * `target_units` is a list of unit name strings, ordered from
    largest to smallest (e.g., `["foot", "inch"]`).

  * `format_options` is an optional keyword list attached to the final
    unit's `:format_options`. Defaults to `[]`.

  ### Options

  The options are not interpreted by this function; they are attached
  verbatim to the trailing unit's `:format_options` field and merged
  into any later `to_string/2` call for that unit. The typical content
  is `[round_nearest: n]` lifted from CLDR's unit preference skeletons.
  See `to_string/2` for the options that formatting supports.

  ### Returns

  * `{:ok, units}` where `units` is a list of `%Localize.Unit{}` structs,
    empty only if `target_units` is.

  * `{:error, exception}` if a target unit is not known or not
    convertible, or has no conversion factor, as Beaufort does not.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(1.75, "meter")
      iex> {:ok, parts} = Localize.Unit.decompose(m, ["meter", "centimeter"])
      iex> Enum.map(parts, fn u -> {u.name, u.value} end)
      [{"meter", 1}, {"centimeter", 75.0}]

      iex> {:ok, m} = Localize.Unit.new(Decimal.new("1.75"), "meter")
      iex> {:ok, parts} = Localize.Unit.decompose(m, ["meter", "centimeter"])
      iex> Enum.map(parts, fn u -> {u.name, u.value} end)
      [{"meter", 1}, {"centimeter", Decimal.new("75")}]

      iex> {:ok, m} = Localize.Unit.new(2.0, "meter")
      iex> {:ok, parts} = Localize.Unit.decompose(m, ["meter", "centimeter"])
      iex> Enum.map(parts, fn u -> u.name end)
      ["meter"]

      iex> {:ok, m} = Localize.Unit.new(0.5, "meter")
      iex> {:ok, parts} = Localize.Unit.decompose(m, ["meter", "centimeter"])
      iex> Enum.map(parts, fn u -> u.name end)
      ["centimeter"]

      iex> {:ok, m} = Localize.Unit.new(0, "meter")
      iex> {:ok, parts} = Localize.Unit.decompose(m, ["meter", "centimeter"])
      iex> Enum.map(parts, fn u -> {u.name, u.value} end)
      [{"meter", 0}]

      iex> {:ok, m} = Localize.Unit.new(1.83, "meter")
      iex> {:ok, parts} = Localize.Unit.decompose(m, ["foot", "inch"], round_nearest: 1)
      iex> List.last(parts).format_options
      [round_nearest: 1]

  """
  @spec decompose(t(), [String.t()], Keyword.t()) :: {:ok, [t()]} | {:error, Exception.t()}
  def decompose(unit, target_units, format_options \\ [])

  def decompose(%__MODULE__{value: nil}, _targets, format_options)
      when is_keyword_list(format_options) do
    {:error, Localize.UnitNoValueError.exception(operation: :decompose)}
  end

  def decompose(%__MODULE__{} = unit, [single], format_options)
      when is_keyword_list(format_options) do
    with {:ok, converted} <- convert(unit, single) do
      {:ok, [%{converted | format_options: format_options}]}
    end
  end

  def decompose(%__MODULE__{} = unit, [_target | _rest] = targets, format_options)
      when is_keyword_list(format_options) do
    with {:ok, units} <- target_units(unit, targets),
         {:ok, split} <- split_value(unit, Enum.map(units, & &1.parsed), & &1) do
      {:ok, decomposed_parts(units, split, format_options)}
    end
  end

  def decompose(%__MODULE__{}, [], format_options) when is_keyword_list(format_options) do
    {:ok, []}
  end

  def decompose(_unit, _target_units, format_options) when not is_keyword_list(format_options) do
    {:error, Localize.Utils.Helpers.invalid_options(format_options)}
  end

  def decompose(%__MODULE__{}, target_units, _format_options) do
    {:error, Localize.Utils.Helpers.invalid_value(target_units, "a list of unit names")}
  end

  def decompose(unit, _target_units, _format_options) do
    {:error, invalid_unit(unit)}
  end

  # The target units, each holding zero until it is given its part.
  defp target_units(unit, targets) do
    units =
      Enum.reduce_while(targets, [], fn target, units ->
        case target_unit(unit, target) do
          {:ok, target_unit} -> {:cont, [target_unit | units]}
          {:error, _exception} = error -> {:halt, error}
        end
      end)

    case units do
      {:error, _exception} = error -> error
      units -> {:ok, Enum.reverse(units)}
    end
  end

  defp target_unit(unit, target) do
    with {:ok, target_unit} <- new(0, target),
         :ok <- check_convertible(unit, target, target_unit.parsed) do
      {:ok, target_unit}
    end
  end

  defp decomposed_parts([highest | _rest] = units, {whole_numbers, last, _written}, options) do
    {higher_units, [last_unit]} = Enum.split(units, -1)

    higher_parts =
      for {unit, whole_number} <- Enum.zip(higher_units, whole_numbers), whole_number != 0 do
        %{unit | value: whole_number}
      end

    last_parts =
      if zero_value?(last) do
        []
      else
        [%{last_unit | value: last, format_options: options}]
      end

    case higher_parts ++ last_parts do
      [] -> [%{highest | value: highest_zero(last)}]
      parts -> parts
    end
  end

  # ── Accessors ─────────────────────────────────────────────────

  @doc """
  Returns the numeric value of a unit.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct.

  ### Returns

  * The value (number, Decimal, or nil).

  * `{:error, exception}` if `unit` is not a `%Localize.Unit{}`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(42, "meter")
      iex> Localize.Unit.value(m)
      42

  """
  @spec value(t()) :: value() | {:error, Exception.t()}
  def value(%__MODULE__{value: value}) do
    value
  end

  def value(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Returns a zero-valued unit of the same type.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct.

  ### Returns

  * A new `%Localize.Unit{}` with value `0`.

  * `{:error, exception}` if `unit` is not a `%Localize.Unit{}`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(42, "meter")
      iex> z = Localize.Unit.zero(m)
      iex> z.value
      0

  """
  @spec zero(t()) :: t() | {:error, Exception.t()}
  def zero(%__MODULE__{} = unit) do
    %{unit | value: 0}
  end

  def zero(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Returns true if the unit has a zero value.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct.

  ### Returns

  * `true` or `false`. Anything other than a `%Localize.Unit{}`
    returns `false`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(0, "meter")
      iex> Localize.Unit.zero?(m)
      true

  """
  @spec zero?(t()) :: boolean()
  def zero?(%__MODULE__{value: value}) when is_number(value) and value == 0 do
    true
  end

  def zero?(%__MODULE__{value: %Decimal{coef: 0}}) do
    true
  end

  def zero?(_unit) do
    false
  end

  # ── Introspection ─────────────────────────────────────────────

  @doc """
  Returns the CLDR category for a unit.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct or a unit name string.

  ### Returns

  * `{:ok, category}` where category is a string like `"length"`, or

  * `{:error, exception}`.

  ### Examples

      iex> {:ok, m} = Localize.Unit.new(1, "meter")
      iex> Localize.Unit.unit_category(m)
      {:ok, "length"}

      iex> Localize.Unit.unit_category("kilogram")
      {:ok, "mass"}

  """
  @spec unit_category(t() | String.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def unit_category(%__MODULE__{name: name}) do
    unit_category(name)
  end

  def unit_category(name) when is_binary(name) do
    base_unit_to_quantity = Localize.Unit.Data.base_unit_to_quantity()
    base = conversion_base_unit(name)

    case Map.get(base_unit_to_quantity, base) do
      nil -> derived_unit_category(name, base_unit_to_quantity)
      category -> {:ok, category}
    end
  end

  def unit_category(unit) do
    {:error, Localize.Utils.Helpers.invalid_value(unit, "a Localize.Unit or a unit name string")}
  end

  # A unit CLDR converts has its base unit in the conversion data, read
  # as it stands: `lumen` is `candela-square-meter-per-square-meter`
  # (luminous flux), which reduces to `candela` (luminous intensity).
  defp conversion_base_unit(name) do
    Localize.Unit.Data.Overlay.conversion(name) || name
  end

  # CLDR's category of a compound unit, as its unit test data gives it:
  # the base unit with like units combined only within each side
  # (`liter-per-100-kilometer` is `cubic-meter-per-meter`, consumption),
  # then reduced to lowest terms (`kilowatt-hour` is energy), then the
  # reciprocal of either with `-inverse` added (`mile-per-gallon` is
  # `consumption-inverse`).
  defp derived_unit_category(name, base_unit_to_quantity) do
    with {:ok, parsed} <- Localize.Unit.Parser.parse(name),
         {:ok, unreduced} <- Localize.Unit.BaseUnit.unreduced_base_unit(parsed),
         {:ok, reduced} <- Localize.Unit.BaseUnit.base_unit(parsed) do
      category = find_category([unreduced, reduced], base_unit_to_quantity)

      if is_nil(category) do
        {:error,
         Localize.InvalidValueError.exception(
           value: name,
           expected: "a unit with a known category"
         )}
      else
        {:ok, category}
      end
    end
  end

  defp find_category(base_units, base_unit_to_quantity) do
    Enum.find_value(base_units, &Map.get(base_unit_to_quantity, &1)) ||
      Enum.find_value(base_units, &inverse_category(&1, base_unit_to_quantity))
  end

  defp inverse_category(base_unit, base_unit_to_quantity) do
    category = Map.get(base_unit_to_quantity, reciprocal_base_unit(base_unit))

    if is_nil(category) do
      nil
    else
      category <> "-inverse"
    end
  end

  defp reciprocal_base_unit("per-" <> lower) do
    lower
  end

  defp reciprocal_base_unit(base_unit) do
    case String.split(base_unit, "-per-", parts: 2) do
      [upper] -> "per-" <> upper
      [upper, lower] -> lower <> "-per-" <> upper
    end
  end

  @doc """
  Returns whether `convert/2` converts one unit to the other.

  Two units are compatible when they measure the same quantity, as
  `foot` and `meter` do, or one the reciprocal of the other, as
  `mile-per-gallon` and `liter-per-100-kilometer` do. Units that are
  reciprocals convert, but are not added, subtracted or compared.

  ### Arguments

  * `unit_1` is a `%Localize.Unit{}` struct or a unit name string.

  * `unit_2` is a `%Localize.Unit{}` struct or a unit name string.

  ### Returns

  * `true` or `false`. Anything other than a `%Localize.Unit{}` or
    a unit name string returns `false`.

  ### Examples

      iex> Localize.Unit.compatible?("meter", "foot")
      true

      iex> Localize.Unit.compatible?("mile-per-gallon", "liter-per-100-kilometer")
      true

      iex> Localize.Unit.compatible?("meter", "kilogram")
      false

  """
  @spec compatible?(t() | String.t(), t() | String.t()) :: boolean()
  def compatible?(unit_1, unit_2) do
    case {parsed_unit(unit_1), parsed_unit(unit_2)} do
      {{:ok, parsed_1}, {:ok, parsed_2}} -> Conversion.relation(parsed_1, parsed_2) != :none
      _not_units -> false
    end
  end

  @doc """
  Returns whether a unit has no physical dimension.

  A ratio such as `percent`, an angle such as `degree`, and a unit whose
  parts cancel, such as `meter-per-kilometer`, are dimensionless, as is
  any product or quotient of them. These are the units the functions of
  `Localize.Unit.Math` such as `sin/1` and `exp/1` take. A count, such as
  `item` or `mole`, is not.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct, a unit name string, or a
    number, as `mult/2` and `div/2` return where every unit cancels.

  ### Returns

  * `true` or `false`. Anything other than a `%Localize.Unit{}`, a
    unit name string or a number returns `false`.

  ### Examples

      iex> Localize.Unit.dimensionless?("percent")
      true

      iex> Localize.Unit.dimensionless?("meter-per-kilometer")
      true

      iex> Localize.Unit.dimensionless?("meter")
      false

  """
  @spec dimensionless?(t() | String.t() | number() | Decimal.t()) :: boolean()
  def dimensionless?(number) when is_number(number) or is_struct(number, Decimal) do
    true
  end

  def dimensionless?(unit) do
    case base_powers(unit) do
      {:ok, powers} -> Localize.Unit.BaseUnit.dimensionless?(powers)
      {:error, _exception} -> false
    end
  end

  defp base_powers(unit) do
    with {:ok, parsed} <- parsed_unit(unit) do
      Localize.Unit.BaseUnit.decompose(parsed)
    end
  end

  defp parsed_unit(%__MODULE__{parsed: parsed}) do
    {:ok, parsed}
  end

  defp parsed_unit(name) when is_binary(name) do
    Localize.Unit.Parser.parse(name)
  end

  defp parsed_unit(unit) do
    {:error, invalid_unit(unit)}
  end

  @doc """
  Returns the localized stand-alone display name of a unit.

  This is the CLDR `<displayName>` form — a bare label like
  "meters" or "Meter", suitable for headings, form-field labels,
  or column titles. It is distinct from the value-bearing inline
  forms returned by `to_string/2`, which are pluralised and
  grammatical-case aware (e.g., "5 meters"). If a
  `t:Localize.Unit.t/0` struct carrying a value is passed, the
  value is ignored.

  ### Arguments

  * `unit` is a `%Localize.Unit{}` struct or a unit name string.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is `Localize.get_locale()`.

  * `:style` is `:long`, `:short`, or `:narrow`. The default is `:long`.

  ### Returns

  * `{:ok, name}` or `{:error, exception}`.

  ### Examples

      iex> Localize.Unit.display_name("meter", locale: :en)
      {:ok, "meters"}

      iex> Localize.Unit.display_name("meter", locale: :en, style: :short)
      {:ok, "m"}

  """
  @spec display_name(t() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  @dialyzer {:nowarn_function, display_name: 2}
  def display_name(unit_or_name, options \\ [])

  def display_name(%__MODULE__{} = unit, options) when is_keyword_list(options) do
    display_name(unit.name, options)
  end

  def display_name(name, options) when is_binary(name) and is_keyword_list(options) do
    case new(name) do
      {:ok, unit} ->
        Localize.Unit.Formatter.to_string(unit, translate_style_option(options))

      error ->
        error
    end
  end

  def display_name(_unit_or_name, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def display_name(unit_or_name, _options) do
    {:error,
     Localize.Utils.Helpers.invalid_value(unit_or_name, "a Localize.Unit or a unit name string")}
  end

  @doc """
  Same as `display_name/2` but raises on error.

  ### Arguments

  * `unit_or_name` is a `t:Localize.Unit.t/0` or a unit name string.

  * `options` is a keyword list of options.

  ### Options

  See `display_name/2` for the supported options.

  ### Returns

  * The localized display name string.

  * Raises an exception if the display name cannot be produced.

  ### Examples

      iex> Localize.Unit.display_name!("meter", locale: :en)
      "meters"

      iex> Localize.Unit.display_name!("meter", locale: :en, style: :short)
      "m"

  """
  @spec display_name!(t() | String.t(), Keyword.t()) :: String.t()
  def display_name!(unit_or_name, options \\ []) do
    case display_name(unit_or_name, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  # `display_name` names a thing, so its width option is `:style` in
  # line with the other display-name functions (Territory, Language,
  # Script, Calendar); the underlying formatter takes `:format`. The
  # caller's `:format` (a deprecated alias removed in 1.0) is
  # overwritten so it is an unknown option like any other.
  defp translate_style_option(options) do
    {style, options} = Keyword.pop(options, :style, :long)
    Keyword.put(options, :format, style)
  end

  @doc """
  Returns a list of all known unit categories.

  A category is a CLDR unit quantity, the value `unit_category/1`
  returns: `"length"`, `"voltage"`, `"year-duration"`,
  `"consumption-inverse"` and so on. The list holds every quantity CLDR
  defines and the category of every unit `known_units_by_category/0`
  lists.

  ### Returns

  * A sorted list of category name strings.

  ### Examples

      iex> categories = Localize.Unit.known_categories()
      iex> "length" in categories
      true
      iex> "voltage" in categories
      true

  """
  @spec known_categories() :: [String.t()]
  def known_categories do
    Localize.Unit.Category.categories()
  end

  @doc """
  Returns a map of unit categories to their member units.

  The units are those CLDR converts and those it gives display names to
  (such as `"liter-per-100-kilometer"` and `"mile-per-gallon"`), each
  under the category `unit_category/1` returns for it.

  ### Returns

  * A map of `%{category_string => [unit_name_string]}`, each list sorted.

  ### Examples

      iex> by_category = Localize.Unit.known_units_by_category()
      iex> "meter" in by_category["length"]
      true
      iex> "mile-per-gallon" in by_category["consumption-inverse"]
      true

  """
  @spec known_units_by_category() :: %{String.t() => [String.t()]}
  def known_units_by_category do
    Localize.Unit.Category.units_by_category()
  end

  @doc """
  Returns a list of valid usage types for unit preferences.

  ### Returns

  * A sorted list of usage atoms.

  ### Examples

      iex> usages = Localize.Unit.known_usages()
      iex> "default" in usages
      true

  """
  @spec known_usages() :: [String.t()]
  def known_usages do
    valid_usages()
  end

  @doc """
  Returns the preferred measurement system for a territory.

  ### Arguments

  * `territory` is a territory code atom or string (e.g., `:US`,
    `"GB"`), validated by `Localize.validate_territory/1`.

  * `category` is `:default`, `:temperature` or `:paper_size`. The
    default is `:default`.

  ### Returns

  * `{:ok, system}` where `system` is `:metric`, `:us` or `:uk` for the
    `:default` and `:temperature` categories.

  * `{:ok, paper_size}` where `paper_size` is `:a4` or `:us_letter`
    for the `:paper_size` category.

  * `{:error, exception}` if the territory is not valid or the
    category is not known.

  ### Examples

      iex> Localize.Unit.measurement_system_for_territory(:US)
      {:ok, :us}

      iex> Localize.Unit.measurement_system_for_territory(:FR)
      {:ok, :metric}

      iex> Localize.Unit.measurement_system_for_territory(:US, :temperature)
      {:ok, :us}

      iex> Localize.Unit.measurement_system_for_territory(:LR, :temperature)
      {:ok, :metric}

      iex> Localize.Unit.measurement_system_for_territory(:US, :paper_size)
      {:ok, :us_letter}

      iex> Localize.Unit.measurement_system_for_territory("fr", :paper_size)
      {:ok, :a4}

  """
  @spec measurement_system_for_territory(
          atom() | String.t(),
          :default | :temperature | :paper_size
        ) :: {:ok, :metric | :us | :uk | :a4 | :us_letter} | {:error, Exception.t()}
  def measurement_system_for_territory(territory, category \\ :default)

  def measurement_system_for_territory(territory, category)
      when category in @measurement_categories do
    with {:ok, territory} <- Localize.validate_territory(territory) do
      {:ok, territory_measurement_system(territory, category)}
    end
  end

  def measurement_system_for_territory(_territory, category) do
    {:error, invalid_measurement_category(category)}
  end

  defp territory_measurement_system(territory, :default) do
    default_system_for(territory)
  end

  # Per CLDR's measurementData.json, the category-specific maps list
  # only the *exceptions* — territories whose temperature/paper-size
  # system differs from their default measurement system. So for any
  # territory not in the category map, the answer is the territory's
  # default system (e.g. US/temperature isn't listed because Fahrenheit
  # falls out naturally from US/default = :us).
  defp territory_measurement_system(territory, :temperature) do
    lookup_with_default_fallback(:measurement_system_temperature, territory)
  end

  defp territory_measurement_system(territory, :paper_size) do
    case category_lookup(:paper_size, territory) do
      nil -> Map.get(category_map(:paper_size), :"001", :a4)
      explicit -> explicit
    end
  end

  @doc """
  Returns the measurement system a locale prefers.

  TR35 has a locale's `-u-mu` key, then its `-u-ms` key, then its
  `-u-rg` region override, then its region, and then its likely region
  decide. `-u-ms` overrides the measurement system of the region, for
  temperature too, and `-u-mu` names a temperature unit, so it decides
  the system for temperature alone. A paper size depends on the region
  only.

  ### Arguments

  * `locale` is a locale identifier string or atom, or a
    `t:Localize.LanguageTag.t/0`.

  * `category` is `:default`, `:temperature` or `:paper_size`. The
    default is `:default`.

  ### Returns

  * `{:ok, system}` where `system` is `:metric`, `:us` or `:uk` for the
    `:default` and `:temperature` categories.

  * `{:ok, paper_size}` where `paper_size` is `:a4` or `:us_letter`
    for the `:paper_size` category.

  * `{:error, exception}` if the locale is not valid or the category is
    not known.

  ### Examples

      iex> Localize.Unit.measurement_system_from_locale("en")
      {:ok, :us}

      iex> Localize.Unit.measurement_system_from_locale("en-u-ms-metric")
      {:ok, :metric}

      iex> Localize.Unit.measurement_system_from_locale("en-u-rg-gbzzzz")
      {:ok, :uk}

      iex> Localize.Unit.measurement_system_from_locale("en-u-mu-celsius", :temperature)
      {:ok, :metric}

      iex> Localize.Unit.measurement_system_from_locale("en-CA", :paper_size)
      {:ok, :us_letter}

  """
  @doc since: "1.12.0"
  @spec measurement_system_from_locale(
          Localize.LanguageTag.t() | atom() | String.t(),
          :default | :temperature | :paper_size
        ) :: {:ok, :metric | :us | :uk | :a4 | :us_letter} | {:error, Exception.t()}
  def measurement_system_from_locale(locale, category \\ :default)

  def measurement_system_from_locale(locale, category) when category in @measurement_categories do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, territory} <- Localize.Territory.territory_from_locale(language_tag) do
      {:ok, locale_measurement_system(language_tag, territory, category)}
    end
  end

  def measurement_system_from_locale(_locale, category) do
    {:error, invalid_measurement_category(category)}
  end

  defp locale_measurement_system(language_tag, territory, :default) do
    keyword_measurement_system(language_tag) || territory_measurement_system(territory, :default)
  end

  defp locale_measurement_system(language_tag, territory, :temperature) do
    temperature_unit_system(language_tag) ||
      keyword_measurement_system(language_tag) ||
      territory_measurement_system(territory, :temperature)
  end

  defp locale_measurement_system(_language_tag, territory, :paper_size) do
    territory_measurement_system(territory, :paper_size)
  end

  # `-u-ms` decodes to `:metric`, `:ussystem` or `:imperial` (for
  # `uksystem`), each of which names one of the systems.
  defp keyword_measurement_system(%Localize.LanguageTag{locale: %{ms: system}})
       when not is_nil(system) do
    case Localize.validate_measurement_system(system) do
      {:ok, measurement_system} -> measurement_system
      {:error, _reason} -> nil
    end
  end

  defp keyword_measurement_system(_language_tag) do
    nil
  end

  defp temperature_unit_system(%Localize.LanguageTag{locale: %{mu: unit}}) do
    Map.get(@temperature_unit_systems, unit)
  end

  defp temperature_unit_system(_language_tag) do
    nil
  end

  defp invalid_measurement_category(category) do
    Localize.InvalidValueError.exception(
      value: category,
      expected: :measurement_category,
      allowed_values: @measurement_categories
    )
  end

  defp default_system_for(territory) do
    Map.get(category_map(:measurement_system), territory) ||
      Map.get(category_map(:measurement_system), :"001", :metric)
  end

  defp lookup_with_default_fallback(category_key, territory) do
    case category_lookup(category_key, territory) do
      nil -> default_system_for(territory)
      explicit -> explicit
    end
  end

  defp category_lookup(category_key, territory) do
    Map.get(category_map(category_key), territory)
  end

  defp category_map(key) do
    Map.fetch!(Localize.SupplementalData.measurement_data(), key)
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = valid_usages()
    _ = known_base_units()
    :ok
  end
end
