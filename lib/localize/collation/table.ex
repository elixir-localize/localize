defmodule Localize.Collation.Table do
  # Persistent-term-backed collation element table.
  #
  # Loads the pre-generated collation table from `priv/localize/collation_table.etf`
  # for fast concurrent lookups using `:persistent_term`, which provides
  # zero-copy reads for data that is written once and never modified.
  #
  # The ETF file is generated from `FractionalUCA.txt` during the build
  # pipeline by `Localize.Data.Collation.generate_collation_table/0`.
  #
  # Handles both single codepoint mappings and contractions
  # (multi-codepoint sequences).
  #
  @moduledoc false

  use GenServer

  alias Localize.Collation.Element
  alias Localize.Collation.Han
  alias Localize.Collation.ImplicitWeights
  alias Localize.Collation.Table.Parser

  @table_name {:localize, :collation_table}
  @contractions_table {:localize, :collation_contractions}
  @fast_latin_key {:localize, :collation_fast_latin}
  @contexts_key {:localize, :collation_contexts}
  @unicode_version_key {:localize, :collation_unicode_version}

  @collation_etf "collation_table.etf"

  @doc """
  Ensure the collation table is loaded.

  Loads the pre-generated collation table ETF on first call. Subsequent
  calls are no-ops.

  ### Returns

  * `:ok` - the table is loaded and ready for lookups.

  ### Example

      iex> Localize.Collation.Table.ensure_loaded()
      :ok

  """
  @spec ensure_loaded() :: :ok
  def ensure_loaded do
    table_loaded? = :persistent_term.get(@table_name, nil) != nil
    contractions_loaded? = :persistent_term.get(@contractions_table, nil) != nil
    fast_latin_loaded? = :persistent_term.get(@fast_latin_key, nil) != nil
    contexts_loaded? = :persistent_term.get(@contexts_key, :unset) != :unset

    if table_loaded? and contractions_loaded? and fast_latin_loaded? and contexts_loaded? do
      :ok
    else
      GenServer.call(__MODULE__, :load, :infinity)
    end
  end

  @doc """
  Look up collation elements for a codepoint or codepoint sequence.

  ### Arguments

  * `codepoint` - a single integer codepoint, or a list of integer
    codepoints (contraction).

  ### Returns

  * `{:ok, [element]}` - the collation elements for the entry.

  * `:unmapped` - no entry found in the table.

  ### Examples

      iex> Localize.Collation.Table.ensure_loaded()
      iex> {:ok, elements} = Localize.Collation.Table.lookup(0x0041)
      iex> Localize.Collation.Element.primary(hd(elements)) > 0
      true

      iex> Localize.Collation.Table.ensure_loaded()
      iex> Localize.Collation.Table.lookup(0x10FFFF)
      :unmapped

  """
  @spec lookup(non_neg_integer() | [non_neg_integer()]) :: {:ok, [Element.t()]} | :unmapped
  def lookup(codepoint) when is_integer(codepoint) do
    table = :persistent_term.get(@table_name)

    case Map.get(table, codepoint) do
      nil -> :unmapped
      elements -> {:ok, elements}
    end
  end

  def lookup(codepoints) when is_list(codepoints) do
    table = :persistent_term.get(@table_name)
    key = Parser.codepoints_to_key(codepoints)

    case Map.get(table, key) do
      nil -> :unmapped
      elements -> {:ok, elements}
    end
  end

  @doc """
  Check if a codepoint begins any multi-codepoint contraction.

  ### Arguments

  * `codepoint` - an integer codepoint to check.

  ### Returns

  A list of contraction lengths that start with this codepoint, or `[]` if
  this codepoint does not begin any contractions.

  """
  @spec contraction_starters(non_neg_integer()) :: [pos_integer()]
  def contraction_starters(codepoint) do
    contractions = :persistent_term.get(@contractions_table)
    Map.get(contractions, codepoint, [])
  end

  @doc false
  # The elements of a code point the table does not map: its implicit
  # weights, a Hangul syllable being its jamo. For CJK unified ideographs
  # `:radical_stroke` is the order of UAX #38, which the `-u-co-unihan`
  # collation types have. All others, the root included, have the order of
  # UCA's implicit weights, which TR35 allows as well and CLDR's conformance
  # data is written for.
  @spec unmapped_elements(non_neg_integer(), :implicit | :radical_stroke) :: [Element.t()]
  def unmapped_elements(codepoint, :radical_stroke) do
    if ImplicitWeights.unified_ideograph?(codepoint) do
      Han.collation_elements(codepoint) || ImplicitWeights.compute(codepoint)
    else
      unmapped_elements(codepoint, :implicit)
    end
  end

  def unmapped_elements(codepoint, _han_ordering) do
    case ImplicitWeights.compute(codepoint) do
      {:hangul_decompose, jamo} -> Enum.flat_map(jamo, &jamo_elements/1)
      elements -> elements
    end
  end

  defp jamo_elements(jamo) do
    case lookup(jamo) do
      {:ok, elements} -> elements
      :unmapped -> ImplicitWeights.compute(jamo)
    end
  end

  @doc """
  Find the longest matching entry for the given codepoint sequence.

  Tries contractions from longest to shortest, falling back to a single
  codepoint lookup.

  ### Arguments

  * `codepoints` - a list of integer codepoints to match against.

  ### Returns

  * `{matched_cps, elements, remaining_cps}` - a successful match.

  * `{:unmapped, codepoint, remaining_cps}` - the first codepoint has no table entry.

  * `:done` - the input list is empty.

  """
  @spec longest_match([non_neg_integer()]) ::
          {[non_neg_integer()], [Element.t()], [non_neg_integer()]}
          | {:unmapped, non_neg_integer(), [non_neg_integer()]}
          | :done
  def longest_match([cp | rest] = _codepoints) do
    lengths = contraction_starters(cp)

    if lengths == [] do
      match_single_codepoint(cp, rest)
    else
      max_len = Enum.max(lengths)
      available = [cp | Enum.take(rest, max_len - 1)]

      result =
        max_len..2//-1
        |> Enum.reduce_while(nil, fn len, _acc ->
          match_contraction(len, available, cp, rest)
        end)

      case result do
        nil -> match_single_codepoint(cp, rest)
        match -> match
      end
    end
  end

  def longest_match([]) do
    :done
  end

  defp match_single_codepoint(cp, rest) do
    case lookup(cp) do
      {:ok, elements} -> {[cp], elements, rest}
      :unmapped -> {:unmapped, cp, rest}
    end
  end

  defp match_contraction(len, available, cp, rest) do
    if len <= length(available) do
      candidate = Enum.take(available, len)

      case lookup(candidate) do
        {:ok, elements} ->
          remaining = Enum.drop([cp | rest], len)
          {:halt, {candidate, elements, remaining}}

        :unmapped ->
          {:cont, nil}
      end
    else
      {:cont, nil}
    end
  end

  @doc """
  Look up collation elements with a tailoring overlay checked first.

  ### Arguments

  * `codepoints` - a single integer codepoint, or a list of integer codepoints.

  * `overlay` - a map of tailoring entries, or `nil` for root-only lookups.

  ### Returns

  Same as `lookup/1`, but checks the overlay map before falling back
  to the root table.

  """
  @spec lookup_with_overlay(non_neg_integer() | [non_neg_integer()], map() | nil) ::
          {:ok, [Element.t()]} | :unmapped
  def lookup_with_overlay(codepoint, overlay) when is_integer(codepoint) do
    lookup_with_overlay_key(codepoint, overlay)
  end

  def lookup_with_overlay(codepoints, overlay) when is_list(codepoints) do
    key = Parser.codepoints_to_key(codepoints)
    lookup_with_overlay_key(key, overlay)
  end

  defp lookup_with_overlay_key(key, nil) do
    table = :persistent_term.get(@table_name)

    case Map.get(table, key) do
      nil -> :unmapped
      elements -> {:ok, elements}
    end
  end

  defp lookup_with_overlay_key(key, overlay) when is_map(overlay) do
    case Map.get(overlay, key) do
      nil ->
        table = :persistent_term.get(@table_name)

        case Map.get(table, key) do
          nil -> :unmapped
          elements -> {:ok, elements}
        end

      elements ->
        {:ok, elements}
    end
  end

  @doc """
  Find the longest matching entry, checking a tailoring overlay first.

  ### Arguments

  * `codepoints` - a list of integer codepoints to match.

  * `overlay` - a tailoring overlay map, or `nil` for root-only lookups.

  * `contractions` - the overlay's `contraction_index/1`, or `nil` to build
    it for this call.

  ### Returns

  Same as `longest_match/1`.

  """
  @spec longest_match_with_overlay([non_neg_integer()], map() | nil, map() | nil) ::
          {[non_neg_integer()], [Element.t()], [non_neg_integer()]}
          | {:unmapped, non_neg_integer(), [non_neg_integer()]}
          | :done
  def longest_match_with_overlay(codepoints, overlay, contractions \\ nil)

  def longest_match_with_overlay(codepoints, nil, _contractions) do
    longest_match(codepoints)
  end

  # Without an index, one is built for this call. `Localize.Collation`
  # passes the one built with the tailoring, so a lookup reads one entry.
  def longest_match_with_overlay(codepoints, overlay, nil) when is_map(overlay) do
    longest_match_with_overlay(codepoints, overlay, contraction_index(overlay))
  end

  def longest_match_with_overlay([cp | rest] = _codepoints, overlay, contractions)
      when is_map(overlay) do
    overlay_max_len = Map.get(contractions, cp, 0)

    overlay_result =
      if overlay_max_len > 0 do
        available = [cp | Enum.take(rest, overlay_max_len - 1)]

        overlay_max_len..1//-1
        |> Enum.reduce_while(nil, fn len, _acc ->
          match_overlay_contraction(len, available, cp, rest, overlay)
        end)
      else
        nil
      end

    case overlay_result do
      nil ->
        longest_match([cp | rest])

      match ->
        match
    end
  end

  def longest_match_with_overlay([], _overlay, _contractions) do
    :done
  end

  defp match_overlay_contraction(len, available, cp, rest, overlay) do
    if len <= length(available) do
      candidate = Enum.take(available, len)
      key = Parser.codepoints_to_key(candidate)

      case Map.get(overlay, key) do
        nil ->
          {:cont, nil}

        elements ->
          remaining = Enum.drop([cp | rest], len)
          {:halt, {candidate, elements, remaining}}
      end
    else
      {:cont, nil}
    end
  end

  @doc false
  # For each code point that begins a key of a tailoring overlay, the length
  # of the longest key it begins, so that a longest-match lookup tries only
  # the lengths that can match rather than reading every key of the overlay.
  @spec contraction_index(map()) :: %{non_neg_integer() => pos_integer()}
  def contraction_index(overlay) when is_map(overlay) do
    Enum.reduce(overlay, %{}, fn {key, _elements}, index -> index_key(key, index) end)
  end

  defp index_key(codepoint, index) when is_integer(codepoint) do
    Map.update(index, codepoint, 1, &max(&1, 1))
  end

  defp index_key(key, index) when is_tuple(key) and tuple_size(key) > 0 do
    length = tuple_size(key)
    Map.update(index, elem(key, 0), length, &max(&1, length))
  end

  defp index_key(_key, index) do
    index
  end

  @doc false
  # The root collation's prefix mappings (TR35 "Context Before"), as
  # `context_table/1` makes them: the middle dot and the Greek ano teleia
  # after `L` or `l` are secondary differences, for Catalan `l·l`. `nil`
  # before the table is loaded.
  @spec contexts() :: {pos_integer(), map()} | nil
  def contexts do
    :persistent_term.get(@contexts_key, nil)
  end

  @doc false
  # The Unicode version of the UCA data the table was generated from, such
  # as `"18.0.0"`, or `nil` when the table could not be loaded.
  @spec unicode_version() :: String.t() | nil
  def unicode_version do
    :ok = ensure_loaded()
    :persistent_term.get(@unicode_version_key, nil)
  end

  @doc false
  # The secondary weights of the root's first and last primary ignorable
  # elements, the logical reset positions `[first primary ignorable]` and
  # `[last primary ignorable]` (TR35 Collation, Logical Reset Positions):
  # U+0332's and the middle dot's after `l`, as `FractionalUCA.txt` names
  # them. Only a mapping's first element counts, since the root writes a
  # secondary of a primary element (U+05F4) as a second element with no
  # primary weight, and prefix mappings count too.
  @spec primary_ignorable_secondaries() :: {pos_integer(), pos_integer()}
  def primary_ignorable_secondaries do
    ensure_loaded()

    standalone =
      for {_key, [first | _rest]} <- :persistent_term.get(@table_name),
          Element.primary(first) == 0,
          Element.secondary(first) > 0 do
        Element.secondary(first)
      end

    prefixed =
      case contexts() do
        {_longest, table} ->
          for {_codepoint, mappings} <- table,
              {_prefix, _string, [first | _rest]} <- mappings do
            Element.secondary(first)
          end

        nil ->
          []
      end

    secondaries = standalone ++ prefixed
    {Enum.min(secondaries), Enum.max(secondaries)}
  end

  @doc false
  # Prefix mappings as element production reads them: `{longest_prefix,
  # table}`, where `table` maps the first code point of a mapping's string to
  # its `{reversed_prefix, string, elements}` entries, longest prefix first
  # and then longest string. The prefix is reversed so that it is matched
  # against the reversed history of consumed code points, and the longest
  # prefix bounds that history. `nil` when there are none.
  @spec context_table([{[non_neg_integer()], [non_neg_integer()], [Element.t()]}]) ::
          {pos_integer(), map()} | nil
  def context_table([]) do
    nil
  end

  def context_table(mappings) do
    entries =
      for {prefix, [first | _rest] = string, elements} <- mappings do
        {first, {Enum.reverse(prefix), string, elements}}
      end

    table =
      entries
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Map.new(fn {first, entries} -> {first, Enum.sort_by(entries, &context_order/1)} end)

    longest_prefix =
      entries
      |> Enum.map(fn {_first, {prefix, _string, _elements}} -> length(prefix) end)
      |> Enum.max()

    {longest_prefix, table}
  end

  defp context_order({prefix, string, _elements}) do
    {-length(prefix), -length(string)}
  end

  @doc false
  # A tailoring's prefix mappings with the root's, which a tailoring keeps
  # as it keeps every root mapping it does not change. A tailored mapping of
  # the same prefix and string replaces the root's.
  @spec merge_contexts({pos_integer(), map()} | nil, {pos_integer(), map()} | nil) ::
          {pos_integer(), map()} | nil
  def merge_contexts(nil, root_contexts) do
    root_contexts
  end

  def merge_contexts(contexts, nil) do
    contexts
  end

  def merge_contexts({longest, table}, {root_longest, root_table}) do
    merged =
      Map.merge(root_table, table, fn _first, root_entries, entries ->
        tailored = MapSet.new(entries, fn {prefix, string, _elements} -> {prefix, string} end)

        kept =
          Enum.reject(root_entries, fn {prefix, string, _elements} ->
            MapSet.member?(tailored, {prefix, string})
          end)

        Enum.sort_by(entries ++ kept, &context_order/1)
      end)

    {max(longest, root_longest), merged}
  end

  @doc false
  # TR35 "Context Before": the first prefix mapping, longest prefix first,
  # whose prefix ends the code points already consumed and whose string
  # begins the remaining text, as `{string, elements, remaining}`, or `nil`.
  # The history holds the consumed code points most recent first.
  @spec context_match([non_neg_integer()], {pos_integer(), map()} | nil, [non_neg_integer()]) ::
          {[non_neg_integer()], [Element.t()], [non_neg_integer()]} | nil
  def context_match(_codepoints, nil, _history) do
    nil
  end

  def context_match([], _contexts, _history) do
    nil
  end

  def context_match([first | _rest] = codepoints, {_longest_prefix, table}, history) do
    table
    |> Map.get(first, [])
    |> Enum.find_value(&context_mapping_match(&1, codepoints, history))
  end

  defp context_mapping_match({reversed_prefix, string, elements}, codepoints, history) do
    case {drop_leading(history, reversed_prefix), drop_leading(codepoints, string)} do
      {{:ok, _earlier}, {:ok, remaining}} -> {string, elements, remaining}
      _no_match -> nil
    end
  end

  defp drop_leading(list, []) do
    {:ok, list}
  end

  defp drop_leading([codepoint | list], [codepoint | leading]) do
    drop_leading(list, leading)
  end

  defp drop_leading(_list, _leading) do
    :error
  end

  # GenServer

  def start_link(options \\ []) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    {:ok, %{loaded: false}, {:continue, :load}}
  end

  @impl true
  def handle_continue(:load, state) do
    load_table()
    {:noreply, %{state | loaded: true}}
  end

  @impl true
  def handle_call(:load, _from, state) do
    # Always verify the persistent_term keys are actually present
    # before short-circuiting. The `state.loaded` flag is not
    # authoritative: callers (or hot reloads) may have erased
    # individual keys since the last load.
    if fully_loaded?() do
      {:reply, :ok, %{state | loaded: true}}
    else
      load_table()
      {:reply, :ok, %{state | loaded: true}}
    end
  end

  defp fully_loaded? do
    not is_nil(:persistent_term.get(@table_name, nil)) and
      not is_nil(:persistent_term.get(@contractions_table, nil)) and
      not is_nil(:persistent_term.get(@fast_latin_key, nil)) and
      :persistent_term.get(@contexts_key, :unset) != :unset
  end

  defp load_table do
    etf_path = Localize.Priv.path(Path.join("localize", @collation_etf))

    case File.read(etf_path) do
      {:ok, binary} ->
        binary |> :erlang.binary_to_term() |> keep_table()

      {:error, :enoent} ->
        require Logger

        Logger.warning(
          "Collation table ETF not found at #{etf_path}. " <>
            "Run Localize.Data.Collation.generate_collation_table/0 to generate it.",
          domain: [:localize]
        )

      {:error, reason} ->
        require Logger

        Logger.warning(
          "Collation table ETF at #{etf_path} cannot be read: #{:file.format_error(reason)}.",
          domain: [:localize]
        )
    end
  end

  # The table is about 15 MB of the VM's literal memory, where
  # `:persistent_term` keeps its terms, and a term with no room there stops
  # the VM (`Localize.LiteralMemory`). So with no room it is not kept, and
  # that is reported as a table that cannot be read is.
  defp keep_table(data) do
    case Localize.LiteralMemory.room_for(data) do
      :ok ->
        :persistent_term.put(@table_name, data.entries)
        :persistent_term.put(@contractions_table, data.contractions)
        :persistent_term.put(@fast_latin_key, data.fast_latin)
        :persistent_term.put(@contexts_key, Map.get(data, :contexts))

        # Store reorder data for Localize.Collation.Reorder
        :persistent_term.put({:localize, :collation_primary_to_frac}, data.primary_to_frac)
        :persistent_term.put({:localize, :collation_script_ranges}, data.script_ranges)

        # Store Han radical data for Localize.Collation.Han
        :persistent_term.put({:localize, :collation_han_ranks}, data.han_ranks)

        # The Unicode version the table was generated from, for
        # Localize.Collation.unicode_version/0.
        :persistent_term.put(@unicode_version_key, data.unicode_version)

        # The tables derived from these are built now, at start, rather than
        # by the first comparison (rule 14).
        :ok = Localize.Collation.Variable.warm()
        :ok = Localize.Collation.Reorder.warm()

      {:lacking, needed, free} ->
        require Logger

        error =
          Localize.LiteralMemoryError.exception(
            what: "the collation table",
            needed: needed,
            free: free
          )

        Logger.error(Exception.message(error), domain: [:localize])
    end
  end
end
