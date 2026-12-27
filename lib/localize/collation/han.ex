defmodule Localize.Collation.Han do
  # Han characters in radical-stroke order.
  #
  # The `[radical N=...]` lines of CLDR's `FractionalUCA.txt` list every
  # unified ideograph in the order of UAX #38: by radical, by the strokes
  # beside it, and then by the rest of UAX #38's sorting algorithm. The build
  # pipeline ships each character's place in the whole list, its rank, in
  # `priv/localize/collation_table.etf`, and at runtime the ranks live in
  # `:persistent_term` beside the collation table, which
  # `Localize.Collation.Table` loads.
  #
  @moduledoc false

  import Bitwise
  alias Localize.Collation.Element

  @han_ranks_key {:localize, :collation_han_ranks}

  # The first primary weight of UCA's implicit weights for Han characters,
  # which a character's rank replaces: its high bits here, the rest in the
  # second element.
  @han_base 0xFB40

  @trail_bits 15

  @doc """
  Ensure the radical-stroke order is available.

  It is loaded with the table, by
  `Localize.Collation.Table.ensure_loaded/0`, since both are in one file.

  ### Returns

  * `:ok` when it is loaded.

  """
  @spec ensure_loaded() :: :ok
  def ensure_loaded do
    Localize.Collation.Table.ensure_loaded()
  end

  @doc """
  The collation elements of a Han character in radical-stroke order.

  ### Arguments

  * `codepoint` is the code point of a CJK unified ideograph.

  ### Returns

  * `[element, element]`, which order as the characters' ranks do, or

  * `nil` if the character has no place in the order.

  """
  @spec collation_elements(non_neg_integer()) :: [Element.t()] | nil
  def collation_elements(codepoint) do
    case :persistent_term.get(@han_ranks_key, %{}) do
      %{^codepoint => rank} -> rank_elements(rank)
      _no_rank -> nil
    end
  end

  defp rank_elements(rank) do
    trail = rank &&& (1 <<< @trail_bits) - 1

    [
      Element.new(@han_base + (rank >>> @trail_bits), 0x0020, 0x0002),
      Element.new(trail ||| 1 <<< @trail_bits, 0x0000, 0x0000)
    ]
  end

  @doc """
  Parse a radical's line of `FractionalUCA.txt`, for the build pipeline.

  ### Arguments

  * `line` is a trimmed line of the file.

  ### Returns

  * `{:ok, radical, codepoints}` with the radical's number and its characters
    in order, or

  * `:skip` if the line is not a radical's.

  """
  @spec parse_radical_line(String.t()) :: {:ok, pos_integer(), [non_neg_integer()]} | :skip
  def parse_radical_line(line) do
    case Regex.run(~r/^\[radical (\d+)=.+?:(.+)\]$/u, line) do
      [_line, radical, members] ->
        {:ok, String.to_integer(radical), expand_ranges(String.to_charlist(members))}

      nil ->
        :skip
    end
  end

  defp expand_ranges([first, ?-, last | rest]) do
    Enum.to_list(first..last) ++ expand_ranges(rest)
  end

  defp expand_ranges([codepoint | rest]) do
    [codepoint | expand_ranges(rest)]
  end

  defp expand_ranges([]) do
    []
  end
end
