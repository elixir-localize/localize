defmodule Localize.FormatCache do
  # An ETS-backed cache for compiled format patterns.
  #
  # Number format metadata and datetime format tokens are cached
  # here after first compilation, as are the currency strings a
  # parser reads under a filter that names currency codes, whose
  # every subset is another key. The cache is hard-bounded: when
  # inserting an entry would exceed the configured maximum, the
  # entry stored first is evicted synchronously, keeping the cache at
  # or below the cap at all times. An entry so stays for as many new
  # entries as the cache holds. `:ets.first/1`, which chose the entry
  # before, always gives the lowest slot of the table: once the cache was
  # full, a key that hashes there went with the next entry stored, and
  # its format was compiled again on every call.
  #
  # The maximum number of entries defaults to 10,000, about 3 MB, and
  # can be overridden with:
  #
  #     config :localize, :format_cache_max_entries, 20_000
  #
  # A locale keeps some 25 entries for six formats of dates, times and
  # intervals. A cache too small for the locales and formats in use is
  # slow, since every miss is then a write through the one owner.
  #
  # ## Trust model
  #
  # The ETS table is `:protected` — only the cache GenServer can
  # write to it; any process can read directly. This keeps the
  # cache from being polluted by other libraries running in the
  # same BEAM, and ensures the size invariant cannot be violated
  # by a non-owner write.
  #
  # Writes go through `store/2`, which is a `GenServer.call` to the
  # owner. A miss-then-store pattern from a hot path therefore pays
  # one gen-server round-trip per *first-time* format compilation;
  # subsequent lookups are direct ETS reads with no synchronisation
  # cost.
  #
  @moduledoc false

  use GenServer

  @table :localize_format_cache
  @default_max_entries 10_000

  # ── Client API ──────────────────────────────────────────────

  @doc """
  Look up a compiled format pattern by its cache key.

  ### Arguments

  * `key` is the cache key, typically a tuple like
    `{:localize, :number_format_meta, format_string}`.

  ### Returns

  * `{:ok, value}` if the key is present.

  * `:miss` if not cached or the table does not exist.

  """
  @spec lookup(term()) :: {:ok, term()} | :miss
  def lookup(key) do
    if :ets.whereis(@table) == :undefined do
      :miss
    else
      # `:ets.lookup/2` would copy the key out with the value.
      found(:ets.lookup_element(@table, key, 2, :miss))
    end
  end

  defp found(:miss) do
    :miss
  end

  defp found(value) do
    {:ok, value}
  end

  @doc """
  Store a compiled format pattern in the cache.

  Routed through the cache GenServer so the size cap can be
  enforced synchronously. If the table doesn't exist (e.g. during
  a bare unit test), the call is a no-op.

  ### Arguments

  * `key` is the cache key.

  * `value` is the compiled artifact to cache.

  ### Returns

  * `:ok`.

  """
  @spec store(term(), term()) :: :ok
  def store(key, value) do
    if Process.whereis(__MODULE__) do
      GenServer.call(__MODULE__, {:store, key, value})
    else
      :ok
    end
  end

  @doc """
  Returns the current number of entries in the cache.

  Primarily useful in tests; production callers should not need
  to inspect the size directly.

  """
  @spec size() :: non_neg_integer()
  def size do
    if :ets.whereis(@table) != :undefined do
      :ets.info(@table, :size)
    else
      0
    end
  end

  @doc """
  Returns the configured maximum number of cache entries.

  """
  @spec max_entries() :: pos_integer()
  def max_entries do
    Application.get_env(:localize, :format_cache_max_entries, @default_max_entries)
  end

  @doc """
  Clears all entries from the cache.

  Routed through the GenServer so the operation respects the
  table's `:protected` ownership. Intended for tests and
  maintenance; production callers should not need this.

  """
  @spec clear() :: :ok
  def clear do
    if Process.whereis(__MODULE__) do
      GenServer.call(__MODULE__, :clear)
    else
      :ok
    end
  end

  # ── GenServer ──────────────────────────────────────────────

  @doc false
  def start_link(options) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    ensure_table()

    # The keys in the order they were stored, each by its number.
    {:ok, {:ets.new(:localize_format_cache_order, [:ordered_set, :private]), 0}}
  end

  @impl true
  def handle_call({:store, key, value}, _from, {order, count} = state) do
    if :ets.member(@table, key) do
      :ets.insert(@table, {key, value})
      {:reply, :ok, state}
    else
      evict(order, :ets.info(@table, :size) - max_entries() + 1)
      :ets.insert(@table, {key, value})
      :ets.insert(order, {count, key})
      {:reply, :ok, {order, count + 1}}
    end
  end

  @impl true
  def handle_call(:clear, _from, {order, _count} = state) do
    :ets.delete_all_objects(order)

    if :ets.whereis(@table) != :undefined do
      :ets.delete_all_objects(@table)
    end

    {:reply, :ok, state}
  end

  defp ensure_table do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [
        :set,
        :protected,
        :named_table,
        read_concurrency: true
      ])
    end
  end

  # Removes the `count` entries stored first. The order entries were last
  # read in would keep the busiest ones, but every read would then be a
  # write.
  defp evict(_order, count) when count <= 0 do
    :ok
  end

  defp evict(order, count) do
    case :ets.first(order) do
      :"$end_of_table" ->
        :ok

      number ->
        [{_number, key}] = :ets.take(order, number)
        :ets.delete(@table, key)
        evict(order, count - 1)
    end
  end
end
