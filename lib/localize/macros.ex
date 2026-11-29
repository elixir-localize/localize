defmodule Localize.Macros do
  @moduledoc false

  @doc """
  Guard macro that checks if a value is `nil` or `false`.
  """
  defmacro is_false(value) do
    quote do
      is_nil(unquote(value)) or unquote(value) == false
    end
  end

  @doc """
  Sets `@impl true` for a callback implementation.
  """
  defmacro calendar_impl do
    quote do
      @impl true
    end
  end

  @doc """
  Logs a warning message only once per key per module.

  Uses `Localize.WarnOnce` to record that the message has
  been logged. Subsequent calls with the same key from the
  same module are silently ignored.
  """
  defmacro warn_once(key, message, level \\ :warning) do
    caller = __CALLER__.module

    quote do
      require Logger

      if Localize.WarnOnce.first?({unquote(caller), unquote(key)}) do
        Logger.unquote(level)(unquote(message))
      end
    end
  end
end
