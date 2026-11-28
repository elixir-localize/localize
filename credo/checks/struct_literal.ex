defmodule Localize.Credo.StructLiteral do
  use Credo.Check,
    base_priority: :high,
    category: :warning,
    explanations: [
      check: """
      A struct is built only with `struct/2` or `struct!/2`, in its own
      module as everywhere else, or by its module's constructor
      (`Localize.LanguageTag.new/1`, `Localize.validate_locale/1`,
      `MyError.exception/1`). A struct literal, `%Module{field: value}` or
      `%Module{struct | field: value}`, belongs only in a pattern: a
      function head, a `case`, `fn`, `receive` or `rescue` clause, the left
      of `=` or `<-`, and the pattern of `match?/2`. That is how a struct is
      read.

      A literal in an expression skips the constructor's validation and its
      derived fields, so it makes a value the rest of the system trusts and
      should not. `Localize.LanguageTag` above all is made only by its
      constructors and changed only through its own functions.

      Typespecs (`@type`, `@spec` and the like) name struct types and are
      not reported.
      """
    ]

  # Attributes that hold typespecs, where a struct literal names a type.
  @typespec_attributes [:type, :typep, :opaque, :spec, :callback, :macrocallback]

  # Definitions whose first argument is a function head, a pattern.
  @definitions [:def, :defp, :defmacro, :defmacrop, :defguard, :defguardp]

  # ExUnit's message assertions, whose first argument is a pattern, as in
  # `receive`.
  @receive_assertions [:assert_receive, :assert_received, :refute_receive, :refute_received]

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
    walk(ast, :expression, ctx).issues
  end

  defp issues({:error, _reason}, ctx) do
    ctx.issues
  end

  # ── The walk ─────────────────────────────────────────────────────
  #
  # Each node is walked as an expression or as a pattern; the constructs
  # that hold patterns hand their pattern side down as one.

  # A typespec names struct types.
  defp walk({:@, _meta, [{attribute, _attribute_meta, _value}]}, _mode, ctx)
       when attribute in @typespec_attributes do
    ctx
  end

  # A function head is a pattern; its body is not.
  defp walk({definition, _meta, [head | body]}, mode, ctx) when definition in @definitions do
    ctx = walk(head, :pattern, ctx)
    walk(body, mode, ctx)
  end

  defp walk({:=, _meta, [left, right]}, mode, ctx) do
    ctx = walk(left, :pattern, ctx)
    walk(right, mode, ctx)
  end

  defp walk({:<-, _meta, [left, right]}, mode, ctx) do
    ctx = walk(left, :pattern, ctx)
    walk(right, mode, ctx)
  end

  # A clause of `case`, `fn`, `receive`, `with`'s and `try`'s blocks.
  defp walk({:->, _meta, [heads, body]}, mode, ctx) do
    ctx = walk(heads, :pattern, ctx)
    walk(body, mode, ctx)
  end

  defp walk({:match?, _meta, [pattern, expression]}, mode, ctx) do
    ctx = walk(pattern, :pattern, ctx)
    walk(expression, mode, ctx)
  end

  defp walk({assertion, _meta, [pattern | rest]}, mode, ctx)
       when assertion in @receive_assertions do
    ctx = walk(pattern, :pattern, ctx)
    walk(rest, mode, ctx)
  end

  # A pinned value in a pattern is an expression.
  defp walk({:^, _meta, [value]}, _mode, ctx) do
    walk(value, :expression, ctx)
  end

  defp walk({:%, meta, [name, fields]}, :expression, ctx) do
    ctx = report(ctx, meta, name)
    walk(fields, :expression, ctx)
  end

  defp walk({form, _meta, arguments}, mode, ctx) when is_list(arguments) do
    ctx = walk(form, mode, ctx)
    walk(arguments, mode, ctx)
  end

  defp walk({left, right}, mode, ctx) do
    ctx = walk(left, mode, ctx)
    walk(right, mode, ctx)
  end

  defp walk(nodes, mode, ctx) when is_list(nodes) do
    Enum.reduce(nodes, ctx, &walk(&1, mode, &2))
  end

  defp walk(_leaf, _mode, ctx) do
    ctx
  end

  # ── Issues ───────────────────────────────────────────────────────

  defp report(ctx, meta, name) do
    put_issue(
      ctx,
      format_issue(ctx,
        message:
          "Build a struct with `struct/2`, `struct!/2` or its module's constructor; " <>
            "a struct literal belongs only in a pattern.",
        trigger: "%" <> struct_name(name),
        line_no: meta[:line],
        column: meta[:column]
      )
    )
  end

  defp struct_name({:__aliases__, _meta, aliases}) do
    Enum.map_join(aliases, ".", &Atom.to_string/1)
  end

  defp struct_name({:__MODULE__, _meta, _context}) do
    "__MODULE__"
  end

  defp struct_name(_other) do
    ""
  end
end
