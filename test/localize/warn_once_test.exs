defmodule Localize.WarnOnceTest do
  use ExUnit.Case, async: true

  alias Localize.WarnOnce

  describe "first?/1" do
    test "is true once for a key, and false after" do
      key = {__MODULE__, make_ref()}

      assert WarnOnce.first?(key)
      refute WarnOnce.first?(key)
      refute WarnOnce.first?(key)
    end

    test "is true for exactly one of many processes that warn at once" do
      key = {__MODULE__, make_ref()}

      firsts =
        1..200
        |> Task.async_stream(fn _index -> WarnOnce.first?(key) end, max_concurrency: 50)
        |> Enum.count(fn {:ok, first?} -> first? end)

      assert firsts == 1
    end

    test "is true again for a key that is forgotten" do
      key = {__MODULE__, make_ref()}

      assert WarnOnce.first?(key)
      assert WarnOnce.forget(key) == :ok
      assert WarnOnce.first?(key)
    end

    test "writes no persistent term" do
      key = {__MODULE__, make_ref()}

      assert WarnOnce.first?(key)
      assert :persistent_term.get(key, :absent) == :absent
    end
  end
end
