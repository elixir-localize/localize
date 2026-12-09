defmodule Localize.DateTime.ParseOptions do
  @moduledoc false

  # Argument checks shared by the public parse functions. They take
  # untrusted input, so anything other than a string with a keyword list
  # of well-formed options returns an error rather than raising.

  @as_values [:struct, :map]

  @default_max_parse_length 1_024

  # The options that may hold a pattern, whose literal text is matched
  # against the input and so is normalized as the input is: into NFC here,
  # and its ASCII white space as `Localize.Date.Parser.normalise_input/1`
  # reads the input's.
  @format_options [:format, :date_format, :time_format]

  # Text whose characters all come before U+0300 is in NFC already: every
  # combining mark, every character NFC replaces and every Hangul jamo comes
  # at or after it. Most input is such text and is returned as it is.
  @may_not_be_nfc ~r/[\x{0300}-\x{10FFFF}]/u

  # Erlang/OTP before 28 composes only the first code point of a grapheme
  # cluster with what follows it, so its Form C leaves a pair inside a
  # cluster apart, and takes apart one that was given composed: the two-part
  # vowel signs of Bengali, Odia, Tamil, Kannada, Malayalam and Sinhala after
  # their consonant. A consonant and such a sign, which a VM that composes
  # within a cluster returns as given.
  @consonant_and_vowel_sign <<0x0995::utf8, 0x09CB::utf8>>

  # No character before U+0300 is the second of a composed pair.
  @first_composing_code_point 0x0300

  @doc """
  Validates the input and options passed to a parse function and returns
  them as the parsers read them.

  CLDR's names and patterns are in Unicode Normalization Form C, so the
  input is put into that form, as is a pattern given as `:format`,
  `:date_format` or `:time_format`: "août" typed or stored with a
  combining circumflex is read as the "août" a locale writes.

  The parsers read each run of ASCII white space in the input, and a tab
  or a newline on its own, as one space. A pattern is given the same
  reading here, so the white space between its fields matches the
  input's whichever characters either is written with.

  ### Arguments

  * `input` is the value to be parsed.

  * `options` is the options argument passed to the parse function.

  ### Returns

  * `{:ok, input, options}` with the input and any pattern among the
    options in Normalization Form C, and the pattern's white space as
    single spaces, or

  * `{:error, exception}` as `validate/2` returns it.

  ### Examples

      iex> Localize.DateTime.ParseOptions.prepare("4 aou\u0302t 2020", locale: :fr)
      {:ok, "4 août 2020", [locale: :fr]}

      iex> Localize.DateTime.ParseOptions.prepare("May 5, 2026", format: :medium)
      {:ok, "May 5, 2026", [format: :medium]}

      iex> Localize.DateTime.ParseOptions.prepare("5  May", format: "d  MMM")
      {:ok, "5  May", [format: "d MMM"]}

  """
  @spec prepare(term(), term()) ::
          {:ok, String.t(), Keyword.t()}
          | {:error, Localize.InvalidValueError.t() | Localize.DateTimeParseLengthError.t()}
  def prepare(input, options) do
    with :ok <- validate(input, options) do
      {:ok, nfc(input), Enum.map(options, &prepare_format/1)}
    end
  end

  defp prepare_format({option, format}) when option in @format_options and is_binary(format) do
    pattern =
      format
      |> nfc()
      |> Localize.Date.Parser.normalise_input()

    {option, pattern}
  end

  defp prepare_format(option) do
    option
  end

  @doc false
  # Text in Normalization Form C, for the public parse functions that take
  # no other options through this module, as
  # `Localize.DateTime.Timezone.parse_zone/2` does. Text that is not UTF-8
  # is returned as it is, for its caller to refuse.
  @spec nfc(String.t()) :: String.t()
  def nfc(text) do
    if String.valid?(text) and Regex.match?(@may_not_be_nfc, text) do
      text
      |> String.normalize(:nfc)
      |> composed_within_clusters()
    else
      text
    end
  end

  defp composed_within_clusters(text) do
    if String.normalize(@consonant_and_vowel_sign, :nfc) == @consonant_and_vowel_sign do
      text
    else
      recompose(text)
    end
  end

  @doc false
  # Composes each pair of adjacent code points that has a composed form,
  # wherever in a grapheme cluster it lies, in text the VM has normalized.
  # A pair on its own begins a cluster, where every VM composes it, and
  # nothing lies between adjacent code points to block their composition.
  @spec recompose(String.t()) :: String.t()
  def recompose(text) do
    text
    |> String.to_charlist()
    |> compose_pairs([])
    |> List.to_string()
  end

  defp compose_pairs([first, second | rest], composed)
       when second >= @first_composing_code_point do
    case String.normalize(<<first::utf8, second::utf8>>, :nfc) do
      <<pair::utf8>> -> compose_pairs([pair | rest], composed)
      _apart -> compose_pairs([second | rest], [first | composed])
    end
  end

  defp compose_pairs([first | rest], composed) do
    compose_pairs(rest, [first | composed])
  end

  defp compose_pairs([], composed) do
    Enum.reverse(composed)
  end

  @doc """
  Validates the input and options passed to a parse function.

  ### Arguments

  * `input` is the value to be parsed.

  * `options` is the options argument passed to the parse function.

  ### Returns

  * `:ok` when `input` is a string and the options are well formed.

  * `{:error, exception}`, a `t:Localize.InvalidValueError.t/0`, where `input`
    is no string or the options are not well formed, and a
    `t:Localize.DateTimeParseLengthError.t/0` where the text is longer than
    `max_parse_length/0`.

  ### Examples

      iex> Localize.DateTime.ParseOptions.validate("May 5, 2026", locale: :en)
      :ok

      iex> {:error, %Localize.InvalidValueError{value: :bogus}} =
      ...>   Localize.DateTime.ParseOptions.validate("May 5, 2026", as: :bogus)

  """
  @spec validate(term(), term()) ::
          :ok
          | {:error, Localize.InvalidValueError.t() | Localize.DateTimeParseLengthError.t()}
  def validate(input, options) do
    with :ok <- validate_input(input),
         :ok <- validate_options(options),
         :ok <- validate_as(Keyword.get(options, :as, :struct)) do
      validate_reference_date(Keyword.get(options, :reference_date))
    end
  end

  # A binary that is not UTF-8 is no string at all, and the parsers' Unicode
  # regular expressions raise on it rather than fail to match.
  #
  # Length is checked here because reading a date and time tries each place
  # the text could divide into a date half and a time half: the divisions
  # grow with the text and each is read over text that grows with it too, so
  # the work grows with the square of the length. A date and time is bounded
  # — 329 bytes for the longest any locale writes, 666 for an interval of two
  # — so text past `max_parse_length/0` is refused rather than read.
  defp validate_input(input) when is_binary(input) do
    cond do
      not String.valid?(input) ->
        invalid(input, "a UTF-8 string to parse")

      byte_size(input) > max_parse_length() ->
        {:error,
         Localize.DateTimeParseLengthError.exception(
           input_length: byte_size(input),
           max_length: max_parse_length()
         )}

      true ->
        :ok
    end
  end

  defp validate_input(input) do
    invalid(input, "a string to parse")
  end

  defp validate_options(options) do
    if is_list(options) and Keyword.keyword?(options) do
      :ok
    else
      invalid(options, "a keyword list of options")
    end
  end

  defp validate_as(as) when as in @as_values do
    :ok
  end

  defp validate_as(as) do
    {:error,
     Localize.InvalidValueError.exception(
       value: as,
       expected: :as_option,
       allowed_values: @as_values
     )}
  end

  # Only the year of the reference date is read, so any date-like value
  # carrying an integer year will do.
  defp validate_reference_date(nil) do
    :ok
  end

  defp validate_reference_date(%{year: year}) when is_integer(year) do
    :ok
  end

  defp validate_reference_date(other) do
    invalid(other, "a date for :reference_date")
  end

  defp invalid(value, expected) do
    {:error, Localize.InvalidValueError.exception(value: value, expected: expected)}
  end

  @doc """
  Returns the greatest length of text a parse function reads, in bytes.

  The default is 1,024 bytes, against the 666 bytes of the longest text any
  locale writes for an interval of two zoned date-times. Raise it where
  longer text has to be read, knowing that reading a date and time costs the
  square of the text's length:

      config :localize, :max_parse_length, 4_096

  ### Returns

  * The bound, in bytes.

  ### Examples

      iex> Localize.DateTime.ParseOptions.max_parse_length()
      1024

  """
  @spec max_parse_length() :: pos_integer()
  def max_parse_length do
    Application.get_env(:localize, :max_parse_length, @default_max_parse_length)
  end
end
