defmodule Localize.Inflection.LanguageRulesTest do
  @moduledoc """
  Inflection's language-specific rules are chosen by the language atom the
  inflection data is keyed by, never by a prefix of a stringified locale.
  Nonsense words keep any dictionary from deciding the answer.

  """

  use ExUnit.Case, async: true

  alias Localize.Inflection.{PhraseProperties, Tokenizer}

  test "Turkish lowercases with the dotless i, other languages without it" do
    assert ["ışık"] = Enum.map(Tokenizer.word_tokens(:tr, "IŞIK"), & &1.clean)
    assert ["işik"] = Enum.map(Tokenizer.word_tokens(:en, "IŞIK"), & &1.clean)
  end

  test "a final y is vocalic except in Turkish" do
    refute PhraseProperties.ends_with_vowel?(:tr, "qxzy")
    assert PhraseProperties.ends_with_vowel?(:de, "qxzy")
  end

  test "an initial h counts as a vowel in French alone" do
    assert PhraseProperties.starts_with_vowel?(:fr, "hqxz")
    refute PhraseProperties.starts_with_vowel?(:de, "hqxz")
  end
end
