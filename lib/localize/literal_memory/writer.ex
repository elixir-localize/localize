defmodule Localize.LiteralMemory.Writer do
  @moduledoc """
  Writes the values Localize caches in `:persistent_term` while it serves
  calls, and only under a key that holds none yet.

  A parser builds what it needs for a locale the first time the locale is
  used, its compiled patterns and name indexes, and keeps it in
  `:persistent_term` so that every later call reads it without a copy.
  Several processes that use a locale for the first time at once each
  build the value. Were each to put it, the second and every later put
  would replace the first, since two compiled patterns are never equal,
  and replacing a `:persistent_term` value makes the VM collect garbage in
  every process. A put under a new key costs about a microsecond and
  collects nothing.

  So every such write goes through this process, one at a time, and a
  value is put only where its key holds none: of several processes that
  cache one key at once, exactly one writes it, and it is never replaced.
  A caller waits for the write, so the value is there when it returns.
  This process collects its garbage after each write, so it keeps no copy
  of a large value.

  A caller is never stopped by this process. A caller watches it while it
  waits, and should it stop before it writes, or not be running, as at
  compile time, before a host starts `Localize.Supervisor` or while it
  restarts, the caller writes the value itself. Every write, this
  process's or a caller's, holds a lock on its key that is local to the
  node, so the two never race. A process waiting for the lock tries again
  each millisecond, and the lock leaves the waiting process's state as it
  was.

  A host that owns Localize's supervision starts it with
  `Localize.Supervisor`, which lists it among its children.

  """

  use GenServer

  @doc false
  # Puts `term` under `key` where the key holds nothing and the literal area
  # has room, once of all the processes that try, and never replacing a
  # value. Returns once the value is written or refused.
  @spec put_new(term(), term()) :: :ok
  def put_new(key, term) do
    writer = GenServer.whereis(__MODULE__)

    if is_nil(writer) do
      put_new_locked(key, term)
    else
      request(writer, key, term)
    end
  end

  # A call that a writer stopping cannot raise out of: the caller watches
  # the writer and, told it went down, writes the value itself. The writer
  # replies before it can stop, so no reply follows a `:DOWN`.
  defp request(writer, key, term) do
    monitor = Process.monitor(writer)
    send(writer, {:put_new, {self(), monitor}, key, term})

    receive do
      {^monitor, :ok} ->
        Process.demonitor(monitor, [:flush])
        :ok

      {:DOWN, ^monitor, :process, ^writer, _reason} ->
        put_new_locked(key, term)
    end
  end

  # The value is put under a lock on its key, taken again where another
  # process wrote the key while this one waited. A key already written
  # takes no lock.
  defp put_new_locked(key, term) do
    if Localize.LiteralMemory.absent?(key) do
      lock = {{__MODULE__, key}, self()}
      nodes = [node()]
      take_lock(lock, nodes)
      Localize.LiteralMemory.put_new(key, term)
      :global.del_lock(lock, nodes)
    end

    :ok
  end

  # `:global.set_lock/3` with no retries returns at once, so the wait is
  # this loop's, a millisecond at a time, and not `:global`'s randomised
  # back-off, which seeds `:rand` in the waiting process.
  defp take_lock(lock, nodes) do
    if :global.set_lock(lock, nodes, 0) do
      :ok
    else
      Process.sleep(1)
      take_lock(lock, nodes)
    end
  end

  @doc false
  def start_link(options) do
    GenServer.start_link(__MODULE__, options, name: __MODULE__)
  end

  @impl true
  def init(_options) do
    {:ok, []}
  end

  @impl true
  def handle_info({:put_new, {caller, reference}, key, term}, state) do
    put_new_locked(key, term)
    send(caller, {reference, :ok})
    {:noreply, state, {:continue, :collect}}
  end

  # Any other message is ignored rather than stopping the writer, which
  # would count towards the supervisor's restart limit.
  def handle_info(_message, state) do
    {:noreply, state}
  end

  # Collected once the request has returned, when the value it carried is
  # no longer referenced, so the writer keeps no copy of it.
  @impl true
  def handle_continue(:collect, state) do
    :erlang.garbage_collect()
    {:noreply, state}
  end
end
