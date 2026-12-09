defmodule Localize.Validity.Unit do
  @moduledoc false

  use Localize.Validity, :units
  @behaviour Localize.Validity

  def validate(nil) do
    {:ok, nil, nil}
  end

  def validate(code) when is_binary(code) or is_atom(code) do
    normalized =
      code
      |> to_string()
      |> normalize()

    case valid(normalized) do
      {:ok, _atom, _status} = found -> found
      {:error, _} -> {:error, code}
    end
  end

  def validate(code) do
    {:error, code}
  end

  def normalize(code) when is_binary(code) do
    String.downcase(code)
  end

  def normalize(nil) do
    nil
  end

  def normalize(code) when is_atom(code) do
    code
    |> Atom.to_string()
    |> normalize()
  end
end
