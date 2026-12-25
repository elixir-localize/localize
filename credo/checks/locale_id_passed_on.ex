defmodule Localize.Credo.LocaleIdPassedOn do
  use Credo.Check,
    base_priority: :high,
    category: :warning,
    explanations: [
      check: """
      A locale is validated once, at the public API, into a
      `%Localize.LanguageTag{}`, and the tag is the locale argument of
      every function below it. The tag's `matched_locale_id` atom is
      pattern matched out only where it is used as a key: a cache key, a
      store lookup, a map or set membership. It is never passed to another
      function as the locale, which then has to resolve it again and
      misses every cache that serves a tag.

      The check reads a function's head and body for a variable bound
      from a `matched_locale_id:` pattern or from `tag.matched_locale_id`,
      and reports a call that takes that variable, or a
      `tag.matched_locale_id` read, as one of its arguments, piped or
      not, and a tuple that carries it without beginning with an atom
      tag, as a lookup pair `{locale_id, calendar}` carries it to another
      function. A key or a result (`{:ok, locale_id}`,
      `{:localize, :skeleton_match, locale_id}`), a list and a keyword
      list are not reported, nor are the key operations of `Map`, `MapSet`,
      `:ets`, `:persistent_term` and `Localize.FormatCache`, comparisons
      and guards are not reported.

      A function whose argument genuinely is the id, such as the
      provider's store read, says why with
      `# credo:disable-for-next-line Localize.Credo.LocaleIdPassedOn`.
      """
    ]

  # The modules whose functions take a locale id as a key.
  @key_modules [Map, MapSet, Localize.FormatCache, :ets, :persistent_term]

  # Operators, special forms and guards, which take a value without
  # resolving it as a locale.
  @not_calls [
    :=,
    :==,
    :!=,
    :===,
    :!==,
    :<,
    :>,
    :<=,
    :>=,
    :in,
    :not,
    :and,
    :or,
    :&&,
    :||,
    :!,
    :|>,
    :<-,
    :->,
    :when,
    :"::",
    :^,
    :|,
    :.,
    :{},
    :%{},
    :%,
    :<<>>,
    :__block__,
    :__aliases__,
    :case,
    :cond,
    :if,
    :unless,
    :with,
    :fn,
    :for,
    :@,
    :is_nil,
    :is_atom,
    :is_map_key,
    :is_struct
  ]

  @definitions [:def, :defp, :defmacro, :defmacrop]

  @doc false
  @impl true
  def run(%SourceFile{} = source_file, params) do
    ctx = Context.build(source_file, params, __MODULE__)

    source_file
    |> SourceFile.source()
    |> Code.string_to_quoted(columns: true, file: source_file.filename)
    |> issues(ctx)
  end

  defp issues({:ok, ast}, ctx) do
    {_ast, ctx} = Macro.prewalk(ast, ctx, &walk/2)
    ctx.issues
  end

  defp issues({:error, _reason}, ctx) do
    ctx.issues
  end

  # A definition's bindings are read from its head and body, and its calls
  # from its body, since a head has the shape of a call.
  defp walk({definition, _meta, [_head, body]} = ast, ctx) when definition in @definitions do
    bound = bound_ids(ast)
    {_ast, ctx} = Macro.prewalk(body, ctx, &call_issue(&1, &2, bound))
    {[], ctx}
  end

  defp walk(ast, ctx) do
    {ast, ctx}
  end

  # The variables a function binds to a matched locale id.
  defp bound_ids(ast) do
    {_ast, bound} = Macro.prewalk(ast, MapSet.new(), &binding/2)
    bound
  end

  defp binding({:matched_locale_id, {name, _meta, context}} = ast, bound)
       when is_atom(name) and is_atom(context) do
    {ast, MapSet.put(bound, name)}
  end

  defp binding({:=, _meta, [{name, _var_meta, context}, value]} = ast, bound)
       when is_atom(name) and is_atom(context) do
    if id_read?(value) do
      {ast, MapSet.put(bound, name)}
    else
      {ast, bound}
    end
  end

  defp binding(ast, bound) do
    {ast, bound}
  end

  # A tuple that carries the id to another function, as a lookup pair
  # `{locale_id, calendar}` does, is the id passed on. A tuple that begins
  # with an atom tag is a key or a result: `{:ok, locale_id}`,
  # `{:localize, :skeleton_match, locale_id, calendar}`.
  defp call_issue({:{}, meta, [first | _rest] = elements} = ast, ctx, bound) do
    tuple_issue(ast, first, elements, meta, ctx, bound)
  end

  defp call_issue({:|>, meta, [left, {_function, _call_meta, args} = call]} = ast, ctx, bound)
       when is_list(args) do
    if call?(call) and passed_id?(left, bound) do
      {ast, report_id(ctx, meta)}
    else
      {ast, ctx}
    end
  end

  defp call_issue({_function, meta, args} = ast, ctx, bound) when is_list(args) do
    if call?(ast) and Enum.any?(args, &passed_id?(&1, bound)) do
      {ast, report_id(ctx, meta)}
    else
      {ast, ctx}
    end
  end

  defp call_issue({first, second} = ast, ctx, bound) do
    tuple_issue(ast, first, [first, second], [], ctx, bound)
  end

  defp call_issue(ast, ctx, _bound) do
    {ast, ctx}
  end

  defp tuple_issue(ast, first, elements, meta, ctx, bound) do
    if not tagged?(first) and Enum.any?(elements, &passed_id?(&1, bound)) do
      {ast, report_id(ctx, Keyword.put_new(meta, :line, tuple_line(elements)))}
    else
      {ast, ctx}
    end
  end

  defp tagged?(first) when is_atom(first) do
    true
  end

  defp tagged?({:__MODULE__, _meta, context}) when is_atom(context) do
    true
  end

  defp tagged?(_first) do
    false
  end

  defp tuple_line(elements) do
    Enum.find_value(elements, fn
      {_form, meta, _args} when is_list(meta) -> meta[:line]
      _other -> nil
    end)
  end

  defp call?({{:., _dot, [module, function]}, _meta, args})
       when is_atom(function) and is_list(args) do
    not key_module?(module) and not (args == [] and function == :matched_locale_id)
  end

  defp call?({function, _meta, args}) when is_atom(function) and is_list(args) do
    function not in @not_calls
  end

  defp call?(_ast) do
    false
  end

  defp key_module?({:__aliases__, _meta, aliases}) do
    Module.concat(aliases) in @key_modules
  end

  defp key_module?(module) do
    module in @key_modules
  end

  defp passed_id?({name, _meta, context}, bound) when is_atom(name) and is_atom(context) do
    MapSet.member?(bound, name)
  end

  defp passed_id?(ast, _bound) do
    id_read?(ast)
  end

  defp id_read?({{:., _dot, [_tag, :matched_locale_id]}, _meta, []}) do
    true
  end

  defp id_read?(_ast) do
    false
  end

  defp report_id(ctx, meta) do
    issue =
      format_issue(ctx,
        message:
          "A matched locale id is passed on as a locale: pass the `%Localize.LanguageTag{}` and match the id out only where it is a key.",
        trigger: "matched_locale_id",
        line_no: meta[:line]
      )

    %{ctx | issues: [issue | ctx.issues]}
  end
end
