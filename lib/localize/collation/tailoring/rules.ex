defmodule Localize.Collation.Tailoring.Rules do
  # Tokenizes a collation rule chain, a reset and the relations that follow
  # it, as TR35 Collation Rule Syntax writes them:
  #
  # * Pattern_White_Space between tokens is ignored, and unquoted white
  #   space ends a reset or relation string.
  #
  # * A pair of apostrophes encloses quoted text, and two adjacent
  #   apostrophes are one apostrophe, quoted or not.
  #
  # * The relation operators are `<`, `<<`, `<<<`, `<<<<` and `=`, and each
  #   has a starred form whose characters are separate relations, with `-`
  #   between two of them standing for the code point range they bound.
  #
  # * A relation string may carry a prefix, `p|x` (Context Before), and an
  #   extension, `x/e` (Expansions).
  #
  # * A reset may be `[before n]` a string, or a logical position such as
  #   `[last regular]`.
  #
  # Escapes are undone when the rules are extracted from CLDR, as TR35 has
  # it, so none are read here.
  @moduledoc false

  # Unicode Pattern_White_Space.
  @white_space [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0x200E, 0x200F, 0x2028, 0x2029]

  # The syntax characters that end an unquoted reset or relation string.
  @string_terminators [?&, ?<, ?=, ?|, ?/]

  @doc """
  Parses a rule chain into reset and relation operations.

  ### Arguments

  * `text` is a rule chain beginning with `&`.

  ### Returns

  * A list of operations: `{:reset, codepoints}`,
    `{:reset_before, level, codepoints}`, `{:reset_special, position}`,
    then for each relation `{level, codepoints}`,
    `{level, codepoints, extension}`, or
    `{:prefix, prefix, level, codepoints, extension}` where `extension` may
    be `nil`. A level is `:primary`, `:secondary`, `:tertiary`,
    `:quaternary` or `:identical`.

  ### Examples

      iex> Localize.Collation.Tailoring.Rules.parse_chain("&a<<<<b")
      [{:reset, ~c"a"}, {:quaternary, ~c"b"}]

      iex> Localize.Collation.Tailoring.Rules.parse_chain("&'='<'≠'")
      [{:reset, ~c"="}, {:primary, [?=, 0x0338]}]

  """
  @spec parse_chain(String.t()) :: [tuple()]
  def parse_chain(text) do
    text
    |> skip_white_space()
    |> parse_reset()
  end

  defp parse_reset(<<"&", rest::binary>>) do
    {reset, rest} =
      rest
      |> skip_white_space()
      |> reset_position()

    [reset | parse_relations(skip_white_space(rest))]
  end

  defp parse_reset(_text) do
    []
  end

  defp reset_position(<<"[before ", level, "]", rest::binary>>) when level in ?1..?3 do
    {items, rest} = read_string(skip_white_space(rest), false)
    {{:reset_before, level - ?0, anchor_codepoints(items)}, rest}
  end

  defp reset_position(<<"[", _rest::binary>> = text) do
    case :binary.split(text, "]") do
      [position, rest] -> {{:reset_special, position <> "]"}, rest}
      [position] -> {{:reset_special, position}, ""}
    end
  end

  defp reset_position(text) do
    {items, rest} = read_string(text, false)
    {{:reset, anchor_codepoints(items)}, rest}
  end

  defp parse_relations("") do
    []
  end

  defp parse_relations(<<"&", _rest::binary>> = text) do
    parse_reset(text)
  end

  defp parse_relations(text) do
    case operator(text) do
      {level, true, rest} -> starred_relations(level, rest)
      {level, false, rest} -> relation(level, rest)
      :error -> parse_relations(skip_codepoint(text))
    end
  end

  defp operator(<<"<<<<*", rest::binary>>) do
    {:quaternary, true, rest}
  end

  defp operator(<<"<<<*", rest::binary>>) do
    {:tertiary, true, rest}
  end

  defp operator(<<"<<*", rest::binary>>) do
    {:secondary, true, rest}
  end

  defp operator(<<"<*", rest::binary>>) do
    {:primary, true, rest}
  end

  defp operator(<<"=*", rest::binary>>) do
    {:identical, true, rest}
  end

  defp operator(<<"<<<<", rest::binary>>) do
    {:quaternary, false, rest}
  end

  defp operator(<<"<<<", rest::binary>>) do
    {:tertiary, false, rest}
  end

  defp operator(<<"<<", rest::binary>>) do
    {:secondary, false, rest}
  end

  defp operator(<<"<", rest::binary>>) do
    {:primary, false, rest}
  end

  defp operator(<<"=", rest::binary>>) do
    {:identical, false, rest}
  end

  defp operator(_text) do
    :error
  end

  defp skip_codepoint(text) do
    case String.next_codepoint(text) do
      {_codepoint, rest} -> skip_white_space(rest)
      nil -> ""
    end
  end

  defp relation(level, text) do
    {first, rest} = read_string(skip_white_space(text), false)
    {prefix, string, rest} = split_prefix(first, skip_white_space(rest))
    {extension, rest} = read_extension(skip_white_space(rest))
    operation = relation_operation(level, prefix, string, extension)

    [operation | parse_relations(skip_white_space(rest))]
  end

  defp split_prefix(prefix, <<"|", rest::binary>>) do
    {string, rest} = read_string(skip_white_space(rest), false)
    {prefix, string, rest}
  end

  defp split_prefix(string, rest) do
    {nil, string, rest}
  end

  defp read_extension(<<"/", rest::binary>>) do
    read_string(skip_white_space(rest), false)
  end

  defp read_extension(rest) do
    {nil, rest}
  end

  defp relation_operation(level, nil, string, nil) do
    {level, target_codepoints(string)}
  end

  defp relation_operation(level, nil, string, extension) do
    {level, target_codepoints(string), target_codepoints(extension)}
  end

  defp relation_operation(level, prefix, string, nil) do
    {:prefix, target_codepoints(prefix), level, target_codepoints(string), nil}
  end

  defp relation_operation(level, prefix, string, extension) do
    {:prefix, target_codepoints(prefix), level, target_codepoints(string),
     target_codepoints(extension)}
  end

  # Each character of a starred relation is a relation of its own, and `-`
  # between two characters stands for the range they bound.
  defp starred_relations(level, text) do
    {items, rest} = read_string(skip_white_space(text), true)

    relations =
      items
      |> expand_ranges()
      |> Enum.map(&{level, target_codepoints([{:char, &1}])})

    relations ++ parse_relations(skip_white_space(rest))
  end

  defp expand_ranges([{:char, first}, :dash, {:char, last} | rest]) when last >= first do
    Enum.to_list(first..last) ++ expand_ranges(rest)
  end

  defp expand_ranges([{:char, codepoint} | rest]) do
    [codepoint | expand_ranges(rest)]
  end

  defp expand_ranges([:dash | rest]) do
    [?- | expand_ranges(rest)]
  end

  defp expand_ranges([]) do
    []
  end

  # Reads a reset or relation string up to unquoted white space or a syntax
  # character. In a starred relation an unquoted `-` is a range marker.
  defp read_string(text, starred?) do
    read_string(text, starred?, [])
  end

  defp read_string(<<"''", rest::binary>>, starred?, acc) do
    read_string(rest, starred?, [{:char, ?'} | acc])
  end

  defp read_string(<<"'", rest::binary>>, starred?, acc) do
    {acc, rest} = read_quoted(rest, acc)
    read_string(rest, starred?, acc)
  end

  defp read_string(<<"-", rest::binary>>, true, acc) do
    read_string(rest, true, [:dash | acc])
  end

  defp read_string(<<codepoint::utf8, rest::binary>> = text, starred?, acc) do
    if codepoint in @white_space or codepoint in @string_terminators do
      {Enum.reverse(acc), text}
    else
      read_string(rest, starred?, [{:char, codepoint} | acc])
    end
  end

  defp read_string(text, _starred?, acc) do
    {Enum.reverse(acc), skip_codepoint(text)}
  end

  defp read_quoted(<<"''", rest::binary>>, acc) do
    read_quoted(rest, [{:char, ?'} | acc])
  end

  defp read_quoted(<<"'", rest::binary>>, acc) do
    {acc, rest}
  end

  defp read_quoted(<<codepoint::utf8, rest::binary>>, acc) do
    read_quoted(rest, [{:char, codepoint} | acc])
  end

  defp read_quoted(text, acc) do
    {acc, skip_codepoint(text)}
  end

  defp skip_white_space(<<codepoint::utf8, rest::binary>>) when codepoint in @white_space do
    skip_white_space(rest)
  end

  defp skip_white_space(text) do
    text
  end

  # A reset string is looked up in the base table, whose entries are keyed
  # by precomposed characters, so it is composed. A relation string is
  # matched against text the engine has decomposed, so it is decomposed.
  defp anchor_codepoints(items) do
    items
    |> items_to_string()
    |> :unicode.characters_to_nfc_binary()
    |> String.to_charlist()
  end

  defp target_codepoints(items) do
    items
    |> items_to_string()
    |> :unicode.characters_to_nfd_binary()
    |> String.to_charlist()
  end

  defp items_to_string(items) do
    for {:char, codepoint} <- items, into: "" do
      <<codepoint::utf8>>
    end
  end
end
