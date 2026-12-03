defmodule Localize.LiteralMemory.WriterTest do
  # Not async: these tests stop and restart the writer, and erase the keys
  # they write, which makes the VM collect garbage in every process.
  use ExUnit.Case, async: false

  alias Localize.LiteralMemory.Writer

  # A cached value is written once under its key and never replaced:
  # replacing a `:persistent_term` value makes the VM collect garbage in
  # every process, and two processes that build a parser's patterns at once
  # build values that are never equal.

  setup do
    key = {__MODULE__, make_ref()}

    on_exit(fn ->
      ensure_writer_running()
      :persistent_term.erase(key)
    end)

    {:ok, key: key}
  end

  test "the writer runs under Localize.Supervisor" do
    children = Supervisor.which_children(Localize.Supervisor)

    assert Enum.any?(children, fn {id, _pid, _type, _modules} -> id == Writer end)
  end

  test "a key is written by the first cache and kept by every later one", %{key: key} do
    first = make_ref()

    :ok = Localize.LiteralMemory.cache(key, first)
    :ok = Localize.LiteralMemory.cache(key, make_ref())

    assert :persistent_term.get(key) == first
  end

  # Each process reads the key back after its own cache, which returns once
  # the value is written. A read-then-put in each process let about one in
  # eight of 200 replace the key.
  test "of many processes caching one key at once, one value is kept", %{key: key} do
    assert [kept] =
             key
             |> cache_at_once(200)
             |> Enum.uniq()

    assert [^kept] =
             key
             |> cache_at_once(200)
             |> Enum.uniq()
  end

  # Without the writer, each caller writes under a lock on the key.
  test "with the writer stopped, processes caching one key at once write it once", %{key: key} do
    :ok = Supervisor.terminate_child(Localize.Supervisor, Writer)

    tasks =
      for _ <- 1..200 do
        Task.async(fn ->
          value = make_ref()
          await_go()
          :ok = Localize.LiteralMemory.cache(key, value)
          :persistent_term.get(key)
        end)
      end

    Enum.each(tasks, &send(&1.pid, :go))

    seen =
      tasks
      |> Enum.map(&Task.await/1)
      |> Enum.uniq()

    assert [_kept] = seen
  end

  test "a caller is not stopped when the writer stops", %{key: key} do
    tasks =
      for index <- 1..500 do
        Task.async(fn -> Localize.LiteralMemory.cache({key, index}, make_ref()) end)
      end

    Process.exit(GenServer.whereis(Writer), :kill)

    assert Enum.all?(tasks, &(Task.await(&1) == :ok))

    ensure_writer_running()

    for index <- 1..500 do
      :persistent_term.erase({key, index})
    end
  end

  test "the writer keeps no copy of a large value", %{key: key} do
    large = Map.new(1..100_000, &{&1, Integer.to_string(&1)})

    :ok = Localize.LiteralMemory.cache(key, large)

    # Small writes straight after allocate too little to collect the large
    # value by themselves; the writer collects after each write.
    for index <- 1..10 do
      :ok = Localize.LiteralMemory.cache({key, index}, index)
    end

    {:memory, bytes} = Process.info(GenServer.whereis(Writer), :memory)
    assert bytes < 100_000

    for index <- 1..10 do
      :persistent_term.erase({key, index})
    end
  end

  test "a message the writer does not expect leaves it running" do
    writer = GenServer.whereis(Writer)
    send(writer, :unexpected)
    :ok = Localize.LiteralMemory.cache({__MODULE__, make_ref()}, 1)

    assert GenServer.whereis(Writer) == writer
  end

  # `:global`'s own lock retries sleep a random time, seeding `:rand` in the
  # waiting process; the writer's lock waits without it.
  test "with the writer stopped, waiting for the lock leaves a caller's state as it was",
       %{key: key} do
    :ok = Supervisor.terminate_child(Localize.Supervisor, Writer)

    tasks =
      for _ <- 1..100 do
        Task.async(fn ->
          before = Process.get_keys()
          value = make_ref()
          await_go()
          :ok = Localize.LiteralMemory.cache(key, value)
          Process.get_keys() -- before
        end)
      end

    Enum.each(tasks, &send(&1.pid, :go))

    assert Enum.all?(tasks, &(Task.await(&1) == []))
  end

  # Each process builds its own value, then all are released at once to
  # cache it, as processes that each missed the key do, and each reads the
  # key back.
  defp cache_at_once(key, count) do
    tasks =
      for _ <- 1..count do
        Task.async(fn ->
          value = make_ref()
          await_go()
          :ok = Localize.LiteralMemory.cache(key, value)
          :persistent_term.get(key)
        end)
      end

    Enum.each(tasks, &send(&1.pid, :go))
    Enum.map(tasks, &Task.await/1)
  end

  defp await_go do
    receive do
      :go -> :ok
    end
  end

  defp ensure_writer_running do
    if is_nil(GenServer.whereis(Writer)) do
      case Supervisor.restart_child(Localize.Supervisor, Writer) do
        {:ok, _pid} -> :ok
        {:error, :running} -> :ok
        {:error, {:already_started, _pid}} -> :ok
        {:error, :restarting} -> wait_for_writer()
      end
    end
  end

  defp wait_for_writer do
    if is_nil(GenServer.whereis(Writer)) do
      Process.sleep(10)
      wait_for_writer()
    else
      :ok
    end
  end
end
