defmodule Localize.WarnOnce do
  @moduledoc """
  Records which one-time warnings Localize has logged, so that each is
  logged once for the life of the VM: a stale cached locale, a missing
  hash manifest, disabled HTTPS verification.

  The record is a protected ETS table this process owns, started by
  `Localize.Supervisor`, rather than `:persistent_term` keys written while
  Localize serves calls. A warning already recorded is a direct read of
  the table. The first sighting of a warning is recorded through this
  process with `:ets.insert_new/2`, which is atomic, so of several
  processes that warn at once exactly one logs it. Before the process has
  started, every sighting is a first one and is logged.

  A host that owns Localize's supervision starts it with
  `Localize.Supervisor`, which lists it among its children.

  """

  use GenServer

  @table :localize_warned

  @doc false
  # Whether `key` is seen for the first time, recording it: `true` exactly
  # once for each key while this process runs.
  @spec first?(term()) :: boolean()
  def first?(key) do
    cond do
      :ets.whereis(@table) == :undefined -> true
      :ets.member(@table, key) -> false
      true -> record(key)
    end
  end

  @doc false
  # Forgets that `key` was warned about, for the tests that reset what a
  # warning depends on.
  @spec forget(term()) :: :ok
  def forget(key) do
    if is_nil(GenServer.whereis(__MODULE__)) do
      :ok
    else
      GenServer.call(__MODULE__, {:forget, key})
    end
  end

  defp record(key) do
    if is_nil(GenServer.whereis(__MODULE__)) do
      true
    else
      GenServer.call(__MODULE__, {:record, key})
    end
  end

  @doc false
  def start_link(options) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:set, :protected, :named_table, read_concurrency: true])
    end

    {:ok, []}
  end

  @impl true
  def handle_call({:record, key}, _from, state) do
    {:reply, :ets.insert_new(@table, {key}), state}
  end

  def handle_call({:forget, key}, _from, state) do
    :ets.delete(@table, key)
    {:reply, :ok, state}
  end
end
