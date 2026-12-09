defmodule Localize.Inflection.PhraseProperties do
  @moduledoc false

  # Phonetic phrase properties used for article selection, ported
  # from the upstream `PhraseProperties`.
  #
  # A word's sound may be recorded in the dictionary with the
  # `vowel-start` / `consonant-start` grammemes; otherwise the first
  # letter or digit is tested against the default vowel set
  # (NFKD-decomposed so accented vowels match).

  alias Localize.Inflection.Dictionary

  import Bitwise

  @default_vowels ~c"aeiouıæœøаеиоуыэюя" ++ Enum.to_list(0x1161..0x1175)

  @doc """
  Returns true when the phrase phonetically starts with a vowel for
  article-selection purposes.

  """
  def starts_with_vowel?(locale, phrase) do
    case dictionary_sound(locale, phrase, "vowel-start", "consonant-start") do
      :vowel ->
        true

      :consonant ->
        false

      :unknown ->
        # French: a known word starting with a capital H (often a
        # proper noun) does not elide — "le Havre", not "l’Havre".
        if french?(locale) and String.starts_with?(phrase, "H") and
             Dictionary.combined_grammemes(locale, phrase) != nil do
          false
        else
          first_letter_vowel?(phrase, vowels(locale))
        end
    end
  end

  # The locale is the language atom the inflection data is keyed by, as
  # in `vowels/1`, so it is matched as an atom: a prefix of its text also
  # took `frr`, `frp` and `fro` for French.
  defp french?(:fr) do
    true
  end

  defp french?(_locale) do
    false
  end

  @doc """
  Returns true when the codepoint is in the default vowel set.

  """
  def default_vowel?(codepoint) when is_integer(codepoint) do
    codepoint in @default_vowels or
      (codepoint >= ?A and codepoint <= ?Z and (codepoint + 32) in @default_vowels)
  end

  @doc """
  Returns true when the phrase phonetically ends with a vowel.

  """
  def ends_with_vowel?(locale, phrase) do
    stripped = String.replace(phrase, ~r/(?!&)[\p{P}\p{S}]/u, "")

    # Turkish uses the plain vowel set; other languages also count
    # a final y as vocalic. The locale is the language atom the
    # inflection data is keyed by.
    vowels = final_vowels(locale)

    case dictionary_sound(locale, stripped, "vowel-end", "consonant-end") do
      :vowel -> true
      :consonant -> false
      :unknown -> last_letter_vowel?(stripped, vowels)
    end
  end

  defp last_letter_vowel?(phrase, vowels) do
    case last_matchable(phrase) do
      nil ->
        false

      codepoint ->
        decomposed =
          <<codepoint::utf8>>
          |> :unicode.characters_to_nfkd_binary()
          |> String.downcase()

        case decomposed do
          <<first::utf8, _rest::binary>> -> first in vowels
          _other -> false
        end
    end
  end

  defp last_matchable(phrase) do
    phrase
    |> String.reverse()
    |> first_matchable_string()
  end

  defp first_matchable_string(<<codepoint::utf8, rest::binary>>) do
    if <<codepoint::utf8>> =~ ~r/[[:alpha:][:digit:]]/u do
      codepoint
    else
      first_matchable_string(rest)
    end
  end

  defp first_matchable_string(<<_byte, rest::binary>>) do
    first_matchable_string(rest)
  end

  defp first_matchable_string(<<>>) do
    nil
  end

  defp dictionary_sound(locale, phrase, vowel_tag, consonant_tag) do
    sound_of(
      Dictionary.combined_grammemes(locale, phrase),
      Dictionary.binary_properties(locale, [vowel_tag]),
      Dictionary.binary_properties(locale, [consonant_tag])
    )
  end

  # A phrase the dictionary does not know, or whose locale names neither
  # sound, sounds unknown — as does one tagged both ways or neither.
  defp sound_of(mask, vowel, consonant)
       when is_integer(mask) and is_integer(vowel) and is_integer(consonant) do
    cond do
      (mask &&& vowel) != 0 and (mask &&& consonant) == 0 -> :vowel
      (mask &&& vowel) == 0 and (mask &&& consonant) != 0 -> :consonant
      true -> :unknown
    end
  end

  defp sound_of(_mask, _vowel, _consonant) do
    :unknown
  end

  defp vowels(:fr) do
    [?h | @default_vowels]
  end

  defp vowels(_locale) do
    @default_vowels
  end

  defp final_vowels(:tr) do
    @default_vowels
  end

  defp final_vowels(_locale) do
    [?y | @default_vowels]
  end

  defp first_letter_vowel?(phrase, vowels) do
    case first_matchable(phrase) do
      nil ->
        false

      codepoint ->
        decomposed =
          <<codepoint::utf8>>
          |> :unicode.characters_to_nfkd_binary()
          |> String.downcase()

        case decomposed do
          <<first::utf8, _rest::binary>> -> first in vowels
          _other -> false
        end
    end
  end

  # The first letter or decimal digit in the phrase, skipping
  # punctuation and whitespace.
  defp first_matchable(<<codepoint::utf8, rest::binary>>) do
    char = <<codepoint::utf8>>

    if char =~ ~r/[[:alpha:][:digit:]]/u do
      codepoint
    else
      first_matchable(rest)
    end
  end

  defp first_matchable(<<_byte, rest::binary>>) do
    first_matchable(rest)
  end

  defp first_matchable(<<>>) do
    nil
  end
end
