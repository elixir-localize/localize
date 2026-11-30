defmodule Localize.Credo.CldrCalendarType do
  use Credo.Check,
    base_priority: :high,
    category: :warning,
    param_defaults: [calendar_functions: []],
    explanations: [
      check: """
      A calendar supplied by a caller is a calendar module, never a CLDR
      calendar type (rule 10): `Calendar.ISO` or `Calendrical.Hebrew`, not
      `:gregorian`, `:hebrew` or `"islamic-umalqura"`. The CLDR type is
      derived inside Localize from the module, with
      `Localize.Calendar.cldr_calendar_type/1`; several calendars share one
      type, so a type names no calendar.

      Since a calendar module is written as an alias, any atom or string
      literal in a calendar slot is reported, without a list of CLDR type
      names to keep current. A slot is:

      * a `calendar:` keyword or map key, in options, a date map or a
        struct, other than the binding of an exception
        (`%UnknownCalendarError{calendar: :bogus}`);

      * the calendar argument of a function that takes one, named in the
        `:calendar_functions` param as `{module_alias, function, index}`;

      * a `calendar \\\\ default` in a function head;

      * any of these in an `iex>` example in a `@doc` or `@moduledoc`.

      `nil`, `true` and `false` are not reported. Where Localize itself
      must hold a CLDR type (the derivation from a module, the `-u-ca-`
      resolver, CLDR data lookup), the value is not in a calendar slot, so
      it is not reported; a site that must be says why with
      `# credo:disable-for-next-line Localize.Credo.CldrCalendarType`.
      """,
      params: [
        calendar_functions:
          "Functions that take a calendar, as `{module_alias, function, index}`."
      ]
    ]

  # A literal that cannot be a calendar module: a calendar module is an
  # alias, so these name a CLDR type or nothing.
  @not_literals [nil, true, false]

  @doc false
  @impl true
  def run(%SourceFile{} = source_file, params) do
    ctx = Context.build(source_file, params, __MODULE__)
    functions = Params.get(params, :calendar_functions, __MODULE__)

    source_file
    |> SourceFile.source()
    |> quoted(source_file.filename)
    |> issues(ctx, functions, 0)
  end

  # Literals are wrapped with their metadata, so an atom or a string in a
  # calendar slot has the line it is on.
  defp quoted(source, file) do
    Code.string_to_quoted(source,
      columns: true,
      file: file,
      literal_encoder: &{:ok, {:__block__, &2, [&1]}}
    )
  end

  defp issues({:ok, ast}, ctx, functions, line_offset) do
    {_ast, {ctx, _functions, _offset}} =
      Macro.prewalk(ast, {ctx, functions, line_offset}, &walk/2)

    ctx.issues
  end

  defp issues({:error, _reason}, ctx, _functions, _line_offset) do
    ctx.issues
  end

  # An exception's `calendar:` binding names what was refused; it is no slot.
  defp walk({:%, _meta, [{:__aliases__, _alias_meta, parts}, _fields]} = node, state)
       when is_list(parts) do
    if exception_alias?(parts) do
      {:skipped, state}
    else
      {node, state}
    end
  end

  defp walk({{:__block__, _meta, [:calendar]}, value} = node, state) do
    {node, report_literal(value, state, "a `calendar:` option or field")}
  end

  defp walk({:\\, _meta, [{:calendar, _var_meta, context}, value]} = node, state)
       when is_atom(context) do
    {node, report_literal(value, state, "the default of a `calendar` argument")}
  end

  # An exception built with its bindings, or raised with them, likewise.
  defp walk(
         {{:., _dot, [{:__aliases__, _alias, parts}, :exception]}, _meta, _arguments} = node,
         state
       )
       when is_list(parts) do
    if exception_alias?(parts) do
      {:skipped, state}
    else
      {node, state}
    end
  end

  defp walk({:raise, _meta, [{:__aliases__, _alias, _parts}, _bindings]}, state) do
    {:skipped, state}
  end

  defp walk({{:., _dot, [{:__aliases__, _alias, parts}, name]}, _meta, arguments} = node, state)
       when is_list(arguments) do
    {node, report_argument(Enum.join(parts, "."), name, arguments, state)}
  end

  defp walk({:@, _meta, [{doc, _doc_meta, [{:__block__, text_meta, [text]}]}]} = node, state)
       when doc in [:doc, :moduledoc] and is_binary(text) do
    {node, report_examples(text, text_meta[:line] || 0, state)}
  end

  defp walk(node, state) do
    {node, state}
  end

  defp exception_alias?(parts) do
    parts
    |> List.last()
    |> Atom.to_string()
    |> String.ends_with?("Error")
  end

  defp report_argument(module, name, arguments, {_ctx, functions, _offset} = state) do
    case Enum.find(functions, &match?({^module, ^name, _index}, &1)) do
      {_module, _name, index} ->
        report_literal(
          Enum.at(arguments, index),
          state,
          "the calendar argument of #{module}.#{name}"
        )

      nil ->
        state
    end
  end

  defp report_literal({:__block__, meta, [literal]}, {ctx, functions, offset}, slot)
       when (is_atom(literal) and literal not in @not_literals) or is_binary(literal) do
    issue =
      format_issue(ctx,
        message:
          "A calendar is a calendar module, never a CLDR calendar type: " <>
            "#{inspect(literal)} is given as #{slot}.",
        trigger: inspect(literal),
        line_no: (meta[:line] || 0) + offset
      )

    {put_issue(ctx, issue), functions, offset}
  end

  defp report_literal(_value, state, _slot) do
    state
  end

  # The `iex>` examples of a doc, each parsed and walked as code, with the
  # lines counted from the doc's opening line. An example that does not
  # parse is left to the doctests.
  defp report_examples(text, doc_line, {ctx, functions, offset}) do
    ctx =
      text
      |> String.split("\n")
      |> Enum.with_index(doc_line + 1)
      |> examples()
      |> Enum.reduce(ctx, fn {code, line}, ctx ->
        code
        |> quoted("doc")
        |> issues_in_example(ctx, functions, line - 1)
      end)

    {ctx, functions, offset}
  end

  defp issues_in_example({:ok, _ast} = quoted, ctx, functions, line_offset) do
    %{ctx | issues: issues(quoted, ctx, functions, line_offset)}
  end

  defp issues_in_example({:error, _reason}, ctx, _functions, _line_offset) do
    ctx
  end

  # Joins each `iex>` line with the `...>` lines that continue it.
  defp examples(numbered_lines) do
    numbered_lines
    |> Enum.flat_map(&prompt_line/1)
    |> Enum.chunk_while([], &chunk_example/2, &finish_example/1)
    |> Enum.map(fn [{_kind, _code, line} | _rest] = chunk ->
      {Enum.map_join(chunk, "\n", &elem(&1, 1)), line}
    end)
  end

  defp prompt_line({line, number}) do
    case Regex.run(~r/^\s*(iex|\.\.\.)(?:\(\d+\))?>\s?(.*)$/, line) do
      [_line, "iex", code] -> [{:start, code, number}]
      [_line, "...", code] -> [{:continue, code, number}]
      nil -> []
    end
  end

  defp chunk_example({:start, _code, _number} = line, []) do
    {:cont, [line]}
  end

  defp chunk_example({:start, _code, _number} = line, chunk) do
    {:cont, Enum.reverse(chunk), [line]}
  end

  defp chunk_example({:continue, _code, _number} = line, chunk) do
    {:cont, [line | chunk]}
  end

  defp finish_example([]) do
    {:cont, []}
  end

  defp finish_example(chunk) do
    {:cont, Enum.reverse(chunk), []}
  end
end
