defmodule Localize.Collation.Reorder do
  # Script reordering for collation (kr= / reorder option).
  #
  # Remaps primary weights to change the relative order of scripts.
  # For example, `reorder: [:Grek, :Latn]` would sort Greek characters
  # before Latin characters.
  #
  @moduledoc false

  # UTS #10 Implicit Weights writes Tangut, Nushu, Khitan and the Han
  # characters as a lead 0xFB00..0xFBFF and a trail; `Localize.Collation.Tailoring`
  # writes its `[last regular]` positions with the leads 0xFB21..0xFB3F,
  # which Han tailorings use.
  @first_implicit_lead 0xFB00

  @first_tailored_lead 0xFB21

  # The leads of unassigned code points, which follow Han's.
  @first_unassigned_lead 0xFBC0

  @last_implicit_lead 0xFBFF

  # Unassigned code points have no lead byte in `FractionalUCA.txt`, so they
  # are given one past every byte.
  @unassigned_lead_byte 0x100

  @non_reorderable_groups MapSet.new([
                            "terminator",
                            "level-separator",
                            "field-separator",
                            "compress",
                            "implicit",
                            "trailing",
                            "special",
                            "reorder_reserved_before_latin",
                            "reorder_reserved_after_latin"
                          ])

  @doc """
  Build a reorder mapping function from the given script codes.

  ### Arguments

  * `reorder_codes` - a list of script code atoms (e.g., `[:Grek, :Latn]`).

  ### Returns

  * A function `(primary :: integer()) -> integer()` that remaps primary weights.

  * `nil` if the list is empty or no valid mappings were found.

  """
  @spec build_mapping([atom()]) :: (non_neg_integer() -> non_neg_integer()) | nil
  def build_mapping([]) do
    nil
  end

  def build_mapping(reorder_codes) do
    script_ranges = load_script_ranges()
    lead_byte_remap = build_lead_byte_permutation(reorder_codes, script_ranges)

    if is_nil(lead_byte_remap) do
      nil
    else
      blocks = block_layout(lead_byte_remap, script_ranges)
      fn primary -> remap_primary(primary, blocks) end
    end
  end

  @doc false
  # Whether a primary weight is the first of the two elements an implicit
  # weight is written as (UTS #10 Implicit Weights): Tangut, Nushu, Khitan
  # and the Han characters, and the tailored positions of
  # `Localize.Collation.Tailoring`'s `[last regular]`. The element after
  # one is its trail, which is never remapped.
  @spec implicit_lead?(non_neg_integer()) :: boolean()
  def implicit_lead?(primary) do
    primary >= @first_implicit_lead and primary <= @last_implicit_lead
  end

  # Reordering moves whole groups and keeps every primary weight's place
  # within its group (TR35 Collation Reordering). Each lead byte's root
  # primaries are a block, from its first primary to the one before the
  # next lead byte's, so a tailored weight in a gap moves with the weights
  # around it; the implicit leads of Tangut and of Han are a block each.
  # The blocks are laid out again, in the permuted order of their lead
  # bytes, from the first one's weight, so a weight keeps its offset in its
  # block and the layout is a permutation of the weights below 0xFC00. A
  # trail is never passed through it (see `implicit_lead?/1`).
  defp block_layout(lead_byte_remap, script_ranges) do
    blocks =
      script_ranges
      |> root_blocks()
      |> Enum.filter(fn {lead, _low, _high} -> Map.has_key?(lead_byte_remap, lead) end)

    start = blocks |> Enum.map(&elem(&1, 1)) |> Enum.min()

    {laid_out, _next} =
      blocks
      |> Enum.sort_by(fn {lead, _low, _high} -> Map.fetch!(lead_byte_remap, lead) end)
      |> Enum.map_reduce(start, fn {_lead, low, high}, next ->
        {{low, high, next - low}, next + high - low + 1}
      end)

    laid_out
    |> Enum.sort()
    |> List.to_tuple()
  end

  # The regular blocks from the root's primaries, each up to the next lead
  # byte's first primary, then the implicit blocks: Tangut's group, whose
  # lead byte the root gives the leads 0xFB00.., Han's, by the first lead
  # byte of its script range, and that of the unassigned code points.
  # The blocks depend only on the root, so they are built once and kept by
  # `Localize.DataLoader`; a mapping is built for every call that names its
  # own `:reorder` codes.
  defp root_blocks(script_ranges) do
    Localize.DataLoader.load({:localize, :collation_reorder_blocks}, fn ->
      build_root_blocks(script_ranges)
    end)
  end

  defp build_root_blocks(script_ranges) do
    lows_and_highs =
      for {primary, lead} <- load_primary_to_fractional_lead(),
          is_integer(primary),
          primary < @first_implicit_lead,
          reduce: %{} do
        acc -> Map.update(acc, lead, {primary, primary}, &widen(&1, primary))
      end

    regular =
      lows_and_highs
      |> Enum.sort_by(fn {_lead, {low, _high}} -> low end)
      |> Enum.chunk_every(2, 1)
      |> Enum.map(&regular_block/1)

    regular ++ implicit_blocks(script_ranges)
  end

  defp widen({low, high}, primary) do
    {min(low, primary), max(high, primary)}
  end

  defp regular_block([{lead, {low, _high}}, {_next_lead, {next_low, _next_high}}]) do
    {lead, low, next_low - 1}
  end

  # The last regular block reaches the implicit leads, so the layout is a
  # permutation of every weight below them.
  defp regular_block([{lead, {low, _high}}]) do
    {lead, low, @first_implicit_lead - 1}
  end

  defp implicit_blocks(script_ranges) do
    implicit_lead_block = Map.get(load_primary_to_fractional_lead(), @first_implicit_lead)

    tangut =
      if is_nil(implicit_lead_block) do
        []
      else
        [{implicit_lead_block, @first_implicit_lead, @first_tailored_lead - 1}]
      end

    han =
      case Map.get(script_ranges, "hani") do
        {first_lead, _last_lead} ->
          [{first_lead, @first_tailored_lead, @first_unassigned_lead - 1}]

        nil ->
          []
      end

    tangut ++ han ++ [{@unassigned_lead_byte, @first_unassigned_lead, @last_implicit_lead}]
  end

  defp remap_primary(0, _blocks) do
    0
  end

  defp remap_primary(primary, blocks) do
    case find_block(blocks, primary, 0, tuple_size(blocks) - 1) do
      {_low, _high, delta} -> primary + delta
      nil -> primary
    end
  end

  # A binary search of the blocks, sorted by their first weight.
  defp find_block(_blocks, _primary, first, last) when first > last do
    nil
  end

  defp find_block(blocks, primary, first, last) do
    middle = div(first + last, 2)
    {low, high, _delta} = block = elem(blocks, middle)

    cond do
      primary < low -> find_block(blocks, primary, first, middle - 1)
      primary > high -> find_block(blocks, primary, middle + 1, last)
      true -> block
    end
  end

  defp build_lead_byte_permutation(reorder_codes, script_ranges) do
    {ordered_ranges, remaining} =
      Enum.reduce(reorder_codes, {[], script_ranges}, &collect_reorder_code/2)

    ordered_ranges = Enum.reverse(ordered_ranges)

    # Scripts that share a lead byte move together, and where one of them is
    # named: Greek takes Coptic with it, wherever `:others` stands.
    named = for {_code, range} <- ordered_ranges, into: MapSet.new(), do: range

    core_codes = ["space", "punctuation", "symbol", "currency", "digit"]

    missing_core =
      Enum.filter(core_codes, fn c ->
        not Enum.any?(reorder_codes, &(normalize_code(&1) == c))
      end)

    core_entries =
      missing_core
      |> Enum.flat_map(fn c ->
        case Map.get(script_ranges, c) do
          nil -> []
          range -> [{c, range}]
        end
      end)
      |> Enum.reject(fn {_code, range} -> MapSet.member?(named, range) end)
      |> dedup_by_range()

    # All scripts not explicitly mentioned, in their default order.
    # Per TR35 these splice in at the position of the :others code,
    # or append after the mentioned scripts when :others is absent, and
    # unassigned code points are the last of them.
    others_entries =
      remaining
      |> Map.drop(core_codes)
      |> Map.put("unassigned", {@unassigned_lead_byte, @unassigned_lead_byte})
      |> Enum.reject(fn {_code, range} -> MapSet.member?(named, range) end)
      |> Enum.sort_by(fn {_k, {start, _end}} -> start end)
      |> dedup_by_range()

    ordered_with_others =
      if :others in ordered_ranges do
        Enum.flat_map(ordered_ranges, fn
          :others -> others_entries
          entry -> [entry]
        end)
      else
        ordered_ranges ++ others_entries
      end

    all_entries =
      (core_entries ++ ordered_with_others)
      |> dedup_by_range()

    build_lead_byte_remap(all_entries)
  end

  defp collect_reorder_code(code, {ordered, remaining}) when code in [:others, :Zzzz] do
    {[:others | ordered], remaining}
  end

  defp collect_reorder_code(code, {ordered, remaining}) do
    case Map.pop(remaining, normalize_code(code)) do
      {nil, remaining} ->
        {ordered, remaining}

      {range, remaining} ->
        {[{normalize_code(code), range} | ordered], remaining}
    end
  end

  defp dedup_by_range(entries) do
    {deduped, _seen} =
      Enum.reduce(entries, {[], MapSet.new()}, fn {name, range}, {acc, seen} ->
        if MapSet.member?(seen, range) do
          {acc, seen}
        else
          {[{name, range} | acc], MapSet.put(seen, range)}
        end
      end)

    Enum.reverse(deduped)
  end

  defp build_lead_byte_remap(entries) do
    {remap, _next} =
      Enum.reduce(entries, {%{}, 0x03}, fn {_code, {range_start, range_end}}, {remap, next} ->
        count = range_end - range_start + 1

        new_mappings =
          Enum.zip(range_start..range_end, next..(next + count - 1))
          |> Map.new()

        {Map.merge(remap, new_mappings), next + count}
      end)

    if map_size(remap) == 0 do
      nil
    else
      remap
    end
  end

  @doc """
  Load a mapping from allkeys integer primary weights to their
  fractional lead bytes and sub-bytes.

  ### Returns

  A map `%{integer() | {:sub, integer()} => non_neg_integer()}`.

  """
  @spec load_primary_to_fractional_lead() :: %{
          (integer() | {:sub, integer()}) => non_neg_integer()
        }
  def load_primary_to_fractional_lead do
    Localize.Collation.Table.ensure_loaded()
    :persistent_term.get({:localize, :collation_primary_to_frac}, %{})
  end

  @doc false
  def parse_primary_to_frac(path) do
    path
    |> File.stream!()
    |> Enum.reduce(%{}, fn line, acc ->
      line = String.trim(line)

      cond do
        line == "" or String.starts_with?(line, "#") or
          String.starts_with?(line, "[") or String.starts_with?(line, "FDD") ->
          acc

        String.contains?(line, ";") ->
          parse_frac_line_for_lead(line, acc)

        true ->
          acc
      end
    end)
  end

  defp parse_frac_line_for_lead(line, acc) do
    case String.split(line, ";", parts: 2) do
      [_cp_part, rest] -> frac_weights(rest, acc)
      _not_a_weight_line -> acc
    end
  end

  defp frac_weights(rest, acc) do
    frac = Regex.run(~r/\[([0-9A-Fa-f ]+),/, rest)
    allkeys = Regex.run(~r/\[([0-9A-Fa-f]+)\.[0-9A-Fa-f]+\.[0-9A-Fa-f]+\]/, rest)

    case {frac, allkeys} do
      {[_, frac_hex], [_, allkeys_hex]} -> frac_lead(frac_bytes(frac_hex), allkeys_hex, acc)
      _no_weights -> acc
    end
  end

  defp frac_lead([frac_lead | sub_bytes], allkeys_hex, acc) do
    put_frac_lead(String.to_integer(allkeys_hex, 16), frac_lead, List.first(sub_bytes, 0), acc)
  end

  defp frac_lead([], _allkeys_hex, acc) do
    acc
  end

  # The implicit primary weight 0 belongs to no lead byte.
  defp put_frac_lead(allkeys_primary, frac_lead, frac_sub, acc) when allkeys_primary > 0 do
    acc
    |> Map.put_new(allkeys_primary, frac_lead)
    |> Map.put_new({:sub, allkeys_primary}, frac_sub)
  end

  defp put_frac_lead(_allkeys_primary, _frac_lead, _frac_sub, acc) do
    acc
  end

  defp frac_bytes(frac_hex) do
    frac_hex
    |> String.trim()
    |> String.split()
    |> Enum.map(&String.to_integer(&1, 16))
  end

  defp normalize_code(code) when is_atom(code) do
    normalize_code(Atom.to_string(code))
  end

  defp normalize_code(code) when is_binary(code) do
    code
    |> String.downcase()
    |> case do
      "punct" -> "punctuation"
      other -> other
    end
  end

  @doc """
  Load the script-to-lead-byte-range mapping from FractionalUCA.txt.

  ### Returns

  A map `%{String.t() => {start_byte, end_byte}}`.

  """
  @spec load_script_ranges() :: %{String.t() => {non_neg_integer(), non_neg_integer()}}
  def load_script_ranges do
    Localize.Collation.Table.ensure_loaded()

    case :persistent_term.get({:localize, :collation_script_ranges}, nil) do
      nil -> default_script_ranges()
      ranges -> ranges
    end
  end

  @doc false
  def parse_top_bytes(path) do
    path
    |> File.stream!()
    |> Enum.reduce(%{}, fn line, acc ->
      case Regex.run(~r/^\[top_byte\s+([0-9A-Fa-f]+)\s+(.+?)\s*\]/, line) do
        [_, hex, group_name] ->
          add_top_byte_groups(acc, String.to_integer(hex, 16), group_name)

        _ ->
          acc
      end
    end)
  end

  defp add_top_byte_groups(acc, byte, group_name) do
    group_name
    |> String.downcase()
    |> String.split()
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&MapSet.member?(@non_reorderable_groups, &1))
    |> Enum.reduce(acc, fn group, inner_acc ->
      case Map.get(inner_acc, group) do
        nil -> Map.put(inner_acc, group, {byte, byte})
        {start, _end} -> Map.put(inner_acc, group, {start, byte})
      end
    end)
  end

  defp default_script_ranges do
    %{
      "space" => {0x03, 0x0B},
      "punctuation" => {0x03, 0x0B},
      "symbol" => {0x0C, 0x0E},
      "currency" => {0x0C, 0x0E},
      "digit" => {0x0F, 0x27},
      "latn" => {0x2A, 0x5E},
      "grek" => {0x61, 0x61},
      "cyrl" => {0x62, 0x62},
      "hani" => {0x81, 0xDF},
      "hang" => {0x7C, 0x7C}
    }
  end

  @doc """
  Apply a reorder mapping to a primary weight.

  ### Arguments

  * `mapping_fn` - a reorder mapping function from `build_mapping/1`, or `nil`.

  * `primary` - the primary weight to remap.

  ### Returns

  The remapped primary weight, or the original if `mapping_fn` is `nil`.

  """
  @spec apply_mapping((non_neg_integer() -> non_neg_integer()) | nil, non_neg_integer()) ::
          non_neg_integer()
  def apply_mapping(nil, primary) do
    primary
  end

  def apply_mapping(mapping_fn, primary) do
    mapping_fn.(primary)
  end

  @doc false
  # Builds the tables this module keeps from the collation table, which
  # `Localize.Collation.Table` calls once it has loaded, at start.
  @spec warm() :: :ok
  def warm do
    _ = root_blocks(load_script_ranges())
    :ok
  end
end
