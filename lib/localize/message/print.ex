defmodule Localize.Message.Print do
  @moduledoc """
  Converts a MessageFormat 2 AST back to its canonical string form.

  Used by `Localize.Message.canonical_message/2`.

  """
  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  @doc """
  Converts a parsed MF2 AST back to a canonical message string.

  ### Arguments

  * `ast` is a parsed MF2 message AST as returned by
    `Localize.Message.Parser.parse/1`.

  * `options` is a keyword list of options (currently unused
    but reserved for future use).

  ### Returns

  * A canonical message string.

  ### Examples

      iex> {:ok, ast} = Localize.Message.Parser.parse("Hello {$name}!")
      iex> Localize.Message.Print.to_string(ast)
      "Hello {$name}!"

  """
  @spec to_string(list() | tuple(), Keyword.t()) :: String.t() | {:error, Exception.t()}

  def to_string(ast, options \\ [])

  def to_string(ast, options) when is_keyword_list(options) do
    ast
    |> to_iolist(Map.new(options))
    |> :erlang.iolist_to_binary()
  end

  def to_string(_ast, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  # ── Top-level ───────────────────────────────────────────────────

  defp to_iolist(parts, options) when is_list(parts) do
    Enum.map(parts, &to_iolist(&1, options))
  end

  defp to_iolist({:complex, declarations, body}, options) do
    decls = Enum.map(declarations, &to_iolist(&1, options))
    body_io = to_iolist(body, options)
    [decls, body_io]
  end

  defp to_iolist({:quoted_pattern, parts}, options) do
    ["{{", Enum.map(parts, &to_iolist(&1, options)), "}}"]
  end

  defp to_iolist({:match, selectors, variants}, options) do
    sel_io = Enum.map(selectors, fn {:variable, name} -> [" $", name] end)
    var_io = Enum.map(variants, &to_iolist(&1, options))
    [".match", sel_io, "\n", Enum.intersperse(var_io, "\n")]
  end

  defp to_iolist({:variant, keys, pattern}, options) do
    keys_io =
      Enum.map(keys, fn
        :catchall -> "*"
        key -> key_to_iolist(key)
      end)
      |> Enum.intersperse(" ")

    [keys_io, " ", to_iolist(pattern, options)]
  end

  # ── Declarations ────────────────────────────────────────────────

  defp to_iolist({:input, expr}, options) do
    [".input ", expression_to_iolist(expr, options), "\n"]
  end

  defp to_iolist({:local, {:variable, name}, expr}, options) do
    [".local $", name, " = ", expression_to_iolist(expr, options), "\n"]
  end

  # ── Pattern parts ───────────────────────────────────────────────

  defp to_iolist({:text, text}, _options) do
    escape_text(text)
  end

  defp to_iolist({:escape, char}, _options) do
    ["\\", char]
  end

  defp to_iolist({:expression, _, _, _} = expr, options) do
    expression_to_iolist(expr, options)
  end

  defp to_iolist({:markup_open, name, options, attrs}, _options) do
    ["{#", identifier_to_iolist(name), options_to_iolist(options), attrs_to_iolist(attrs), "}"]
  end

  defp to_iolist({:markup_close, name, options, attrs}, _options) do
    ["{/", identifier_to_iolist(name), options_to_iolist(options), attrs_to_iolist(attrs), "}"]
  end

  defp to_iolist({:markup_standalone, name, options, attrs}, _options) do
    ["{#", identifier_to_iolist(name), options_to_iolist(options), attrs_to_iolist(attrs), " /}"]
  end

  defp to_iolist(_node, _options) do
    []
  end

  # ── Expressions ─────────────────────────────────────────────────

  defp expression_to_iolist({:expression, operand, func, attrs}, _options) do
    parts = [
      operand_to_iolist(operand),
      func_to_iolist(func),
      attrs_to_iolist(attrs)
    ]

    ["{", Enum.reject(parts, &(&1 == [])), "}"]
  end

  defp operand_to_iolist(nil) do
    []
  end

  defp operand_to_iolist({:variable, name}) do
    ["$", name]
  end

  defp operand_to_iolist({:literal, value}) do
    ["|", escape_quoted(value), "|"]
  end

  defp operand_to_iolist({:number_literal, value}) do
    [value]
  end

  defp func_to_iolist(nil) do
    []
  end

  defp func_to_iolist({:function, name, options}) do
    [" :", identifier_to_iolist(name), options_to_iolist(options)]
  end

  defp options_to_iolist([]) do
    []
  end

  defp options_to_iolist(options) do
    Enum.map(options, fn {:option, name, value} ->
      [" ", identifier_to_iolist(name), "=", value_to_iolist(value)]
    end)
  end

  defp attrs_to_iolist([]) do
    []
  end

  defp attrs_to_iolist(attrs) do
    Enum.map(attrs, fn
      {:attribute, name, nil} -> [" @", identifier_to_iolist(name)]
      {:attribute, name, value} -> [" @", identifier_to_iolist(name), "=", value_to_iolist(value)]
    end)
  end

  defp value_to_iolist({:variable, name}) do
    ["$", name]
  end

  defp value_to_iolist({:literal, value}) do
    literal_to_iolist(value)
  end

  defp value_to_iolist({:number_literal, value}) do
    [value]
  end

  defp key_to_iolist({:literal, value}) do
    literal_to_iolist(value)
  end

  defp key_to_iolist({:number_literal, value}) do
    [value]
  end

  # Emit unquoted form when the value is a valid unquoted-literal
  # (1*name-char per the MF2 ABNF), otherwise quote with |...|.
  defp literal_to_iolist("") do
    ["||"]
  end

  defp literal_to_iolist(value) do
    if unquoted_literal?(value) do
      [value]
    else
      ["|", escape_quoted(value), "|"]
    end
  end

  # An unquoted literal is a `name`: a name-start character, then name
  # characters.
  defp unquoted_literal?(value) do
    case String.to_charlist(value) do
      [first | rest] -> name_start?(first) and Enum.all?(rest, &name_char?/1)
      [] -> false
    end
  end

  defp name_char?(c) when c in ?0..?9 do
    true
  end

  defp name_char?(c) when c == ?- or c == ?. do
    true
  end

  defp name_char?(c) do
    name_start?(c)
  end

  # MF2's `name-start` ranges from TR35 Part 9, as the parser's
  # `name_start/0` combinator has them. They omit whitespace (U+1680,
  # U+2000–200A, U+2028–2029, U+202F, U+205F, U+3000), bidi controls,
  # surrogates and noncharacters.
  defp name_start?(c) when c in ?a..?z or c in ?A..?Z do
    true
  end

  defp name_start?(c) when c == ?_ or c == ?+ do
    true
  end

  defp name_start?(c) when c in 0xA1..0x61B or c in 0x61D..0x167F or c in 0x1681..0x1FFF do
    true
  end

  defp name_start?(c) when c in 0x200B..0x200D or c in 0x2010..0x2027 do
    true
  end

  defp name_start?(c) when c in 0x2030..0x205E or c in 0x2060..0x2065 do
    true
  end

  defp name_start?(c) when c in 0x206A..0x2FFF or c in 0x3001..0xD7FF do
    true
  end

  defp name_start?(c) when c in 0xE000..0xFDCF or c in 0xFDF0..0xFFFD do
    true
  end

  defp name_start?(c) when c in 0x10000..0x10FFFD and rem(c, 0x10000) <= 0xFFFD do
    true
  end

  defp name_start?(_) do
    false
  end

  defp identifier_to_iolist({:namespace, ns, name}) do
    [ns, ":", name]
  end

  defp identifier_to_iolist(name) when is_binary(name) do
    [name]
  end

  # ── Escaping ────────────────────────────────────────────────────

  defp escape_text(text) do
    text
    |> String.replace("\\", "\\\\")
    |> String.replace("{", "\\{")
    |> String.replace("}", "\\}")
  end

  defp escape_quoted(text) do
    text
    |> String.replace("\\", "\\\\")
    |> String.replace("|", "\\|")
  end
end
