defmodule Localize.Validity.Variant do
  @moduledoc false

  use Localize.Validity, :variants
  @behaviour Localize.Validity

  def validate([]) do
    {:ok, [], nil}
  end

  def validate(list) when is_list(list) do
    list
    |> Enum.reduce_while({:ok, [], nil}, fn elem, {:ok, acc, _status} ->
      case validate(elem) do
        {:ok, variant, status} -> {:cont, {:ok, [variant | acc], status}}
        {:error, elem} -> {:halt, {:error, elem}}
      end
    end)
  end

  # Its not in the validity list but there is a
  # CLDR locale called "en-posix"
  def validate("posix") do
    {:ok, "posix", :obsolete}
  end

  # A variant stays a string in a tag, so the atom the map holds is given
  # back as its text.
  def validate(code) when is_binary(code) or is_nil(code) do
    case valid(normalize(code)) do
      {:ok, atom, status} -> {:ok, Atom.to_string(atom), status}
      {:error, _} -> {:error, code}
    end
  end

  def validate(code) do
    {:error, code}
  end

  def normalize(list) when is_list(list) do
    list
    |> Enum.map(&normalize/1)
    |> Enum.sort()
  end

  def normalize(code) when is_binary(code) do
    String.downcase(code)
  end

  def normalize(nil) do
    nil
  end
end
