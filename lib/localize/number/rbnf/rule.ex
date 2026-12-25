defmodule Localize.Number.Rbnf.Rule do
  @moduledoc false

  # RBNF rule data structure and parser.
  #
  # Each rule has a base_value (the starting number for this rule),
  # a radix (usually 10), a definition string containing the
  # formatting pattern, a range (upper bound), and a divisor.

  defstruct [
    :base_value,
    :radix,
    :definition,
    :range,
    :divisor,
    :fraction_numerator
  ]

  @type t :: %__MODULE__{
          base_value: integer() | String.t(),
          radix: integer(),
          definition: String.t(),
          range: integer() | String.t(),
          divisor: integer() | nil,
          fraction_numerator: integer() | nil
        }

  # A byte of a letter, a space or a hyphen (`words?/1`).
  defguardp is_word_byte(byte)
            when byte in ?a..?z or byte in ?A..?Z or byte in [?\s, ?-] or
                   (byte >= 0x80 and byte != 0xE2)

  # `fraction_numerator` is set only in the fraction-with-rule
  # numerator/denominator algorithm (see
  # `Localize.Number.Rbnf.Processor.format_fraction_via_rule/4`).
  # When a rule is matched against the *denominator* of a
  # fraction (for example ky's `%%z-spellout-fraction` base-10
  # rule firing on `0.5`'s denominator `10`), any `<<` substitution
  # in the rule body must use the *numerator* directly rather
  # than computing `div(denominator, rule.divisor)`. The
  # integer-quotient clause checks this field and short-circuits
  # to the pre-computed numerator.

  # # tokenize/1
  # Tokenizes an RBNF rule definition string.
  #
  # ### Arguments
  # * `definition` is an RBNF rule definition string.
  #
  # ### Returns
  # * `{:ok, tokens, end_line}` or an error.
  @spec tokenize(String.t() | t()) :: {:ok, list(), integer()} | {:error, term(), integer()}
  def tokenize(definition) when is_binary(definition) do
    definition
    |> String.trim_leading("'")
    |> String.to_charlist()
    |> :localize_rbnf_lexer.string()
  end

  def tokenize(%__MODULE__{definition: definition}) do
    tokenize(definition)
  end

  # # parsed/1
  # The AST of a rule's definition, as `parse/1` gives it, kept in the
  # format cache. A rule set applies a rule for each part of a number, and
  # the definitions are the locale data's own, so there are only so many. A
  # rule for a small number is most often a word alone, such as "seven",
  # which is its own AST and is neither parsed nor kept.
  @spec parsed(String.t()) :: {:ok, list()} | {:error, term()}
  def parsed(definition) do
    if words?(definition) do
      {:ok, [literal: definition]}
    else
      cached(definition)
    end
  end

  # Whether a definition is letters, spaces and hyphens alone, which mean
  # nothing in the syntax of a rule. The arrows it may use in place of `<`
  # and `>` begin with the byte 0xE2 in UTF-8, so any character that does is
  # left to the parser.
  defp words?(<<byte, rest::binary>>) when is_word_byte(byte) do
    rest == "" or words?(rest)
  end

  defp words?(_definition) do
    false
  end

  defp cached(definition) do
    key = {:rbnf_rule, definition}

    case Localize.FormatCache.lookup(key) do
      {:ok, parsed} -> {:ok, parsed}
      :miss -> parse_and_keep(definition, key)
    end
  end

  defp parse_and_keep(definition, key) do
    with {:ok, parsed} <- parse(definition) do
      Localize.FormatCache.store(key, parsed)
      {:ok, parsed}
    end
  end

  # # parse/1
  # Parses an RBNF rule definition into an AST.
  #
  # ### Arguments
  # * `definition` is an RBNF rule definition string or token list.
  #
  # ### Returns
  # * `{:ok, parsed}` where parsed is a list of
  #   `{operation, argument}` tuples.
  @spec parse(String.t() | list()) :: {:ok, list()} | {:error, term()}
  def parse(definition) when is_binary(definition) do
    {:ok, tokens, _end_line} = tokenize(definition)
    parse(tokens)
  end

  def parse([]) do
    {:ok, []}
  end

  def parse(tokens) when is_list(tokens) do
    :localize_rbnf_parser.parse(tokens)
  end
end
