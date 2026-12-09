defmodule Localize.Validity.Language do
  @moduledoc false

  use Localize.Validity, :languages
  @behaviour Localize.Validity

  def validate(nil) do
    {:ok, nil, nil}
  end

  def validate(code) when is_binary(code) or is_atom(code) do
    normalized =
      code
      |> to_string()
      |> String.downcase()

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
end
