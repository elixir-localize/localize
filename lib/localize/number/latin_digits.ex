defmodule Localize.Number.LatinDigits do
  @moduledoc false

  # Reads each decimal digit of any number system as the Latin digit of
  # its value, as TR35's Parsing Numbers asks ("Any character with the
  # decimal digit property is unambiguous and should be accepted"). The
  # date and time parsers read their input this way, and unit parsing
  # reads a unit name this way, so "١٠٠" in an Arabic unit name and the
  # "100" a user types for it are the same name.

  # Every decimal digit, Unicode's `Nd`, of CLDR's numeric number systems
  # but the Latin one, with the Latin digit of its value. CLDR's systems
  # cover every `Nd` character. The table is built when the module
  # compiles, and each digit becomes a clause that matches its bytes, so
  # reading the text builds no table and walks no graphemes.
  @latin_decimal_digits (for {_system, %{digits: digits}} <-
                               Localize.Number.System.numeric_systems(),
                             {<<codepoint::utf8>> = digit, value} <-
                               Enum.with_index(String.graphemes(digits)),
                             codepoint > 0x7F,
                             Localize.Number.Lexer.Categories.digit?(codepoint),
                             into: %{} do
                           {digit, ?0 + value}
                         end)

  @doc false
  # The text with each decimal digit of another number system as the
  # Latin digit of its value. Text that is all ASCII holds none and is
  # returned as it is, without being copied.
  @spec latin_decimal_digits(String.t()) :: String.t()
  def latin_decimal_digits(text) do
    if ascii?(text) do
      text
    else
      latin_decimal_digits(text, <<>>)
    end
  end

  defp ascii?(<<byte, rest::binary>>) when byte < 0x80 do
    ascii?(rest)
  end

  defp ascii?(<<>>) do
    true
  end

  defp ascii?(_text) do
    false
  end

  # One clause for each digit, matching its bytes at the head of the text.
  # UTF-8 is self-synchronizing, so a digit's bytes are found only where a
  # character begins, and every other byte is copied as it is.
  for {digit, latin} <- @latin_decimal_digits do
    defp latin_decimal_digits(<<unquote(digit), rest::binary>>, acc) do
      latin_decimal_digits(rest, <<acc::binary, unquote(latin)>>)
    end
  end

  defp latin_decimal_digits(<<byte, rest::binary>>, acc) do
    latin_decimal_digits(rest, <<acc::binary, byte>>)
  end

  defp latin_decimal_digits(<<>>, acc) do
    acc
  end
end
