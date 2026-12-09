defmodule Localize.Message.Formatter.Plain do
  @moduledoc """
  Plain-text formatter for MF2 highlight tokens.

  Concatenates every token's text and discards the class. The output
  equals the canonical MF2 string produced by
  `Localize.Message.Print.to_string/1` — this property is verified
  in the highlighter test suite.

  """

  alias Localize.Message.Highlighter

  @doc """
  Concatenates the text of every token into a single string.

  ### Arguments

  * `tokens` is a list of `t:Highlighter.token/0` tuples.

  ### Returns

  * A plain string — the canonical MF2 message.

  ### Examples

      iex> {:ok, ast} = Localize.Message.Parser.parse("Hello {$name}!")
      iex> tokens = Localize.Message.Highlighter.to_tokens(ast)
      iex> Localize.Message.Formatter.Plain.render(tokens)
      "Hello {$name}!"

  """
  @spec render([Highlighter.token()]) :: String.t() | {:error, Exception.t()}
  def render(tokens) when is_list(tokens) do
    for {_class, text} when is_binary(text) <- tokens, into: "", do: text
  end

  def render(tokens) do
    {:error, Localize.Utils.Helpers.invalid_value(tokens, "a list of highlighter tokens")}
  end
end
