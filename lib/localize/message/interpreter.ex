defmodule Localize.Message.Interpreter do
  # Interprets a MessageFormat 2 AST and produces formatted output.
  #
  # The AST is produced by `Localize.Message.Parser` and uses tuples like
  # `{:text, "..."}`, `{:expression, operand, function, attrs}`,
  # `{:complex, declarations, body}`, `{:match, selectors, variants}`, etc.
  #
  # ## Supported MF2 Functions
  #
  # The following functions are available in MF2 expressions:
  #
  # ### Stable (per MF2 specification)
  #
  # * `:number` — format a number using locale-aware decimal formatting.
  #
  # * `:integer` — format a number as an integer (truncates fractional part).
  #
  # * `:string` — format a value as a string (identity for strings).
  #
  # * `:currency` — format a number as a currency amount. Requires a
  #   `currency` option (ISO 4217 code).
  #
  # * `:percent` — format a number as a percentage.
  #
  # ### Draft
  #
  # * `:date` — format a date from TR35's semantic skeleton options,
  #   `fields` and `length`.
  #
  # * `:time` — format a time, with `precision` and `timeZoneStyle`.
  #
  # * `:datetime` — format a date and time, with `dateFields`,
  #   `dateLength`, `timePrecision` and `timeZoneStyle`. All three take
  #   the override options `timeZone`, `hour12` and `calendar`.
  #
  # * `:unit` — format a number with a unit of measure.
  #
  # ### Localize extensions (not in the MF2 specification)
  #
  # Localize's own functions and options are in the `localize`
  # namespace, as TR35 asks of an implementation's additions. `:list`
  # and the `:unit` options `grammaticalCase`, `grammaticalGender` and
  # `inflect` shipped without it and are still read, deprecated.
  #
  # * `:localize:list` — format a list operand as a locale-aware
  #   conjunction or disjunction by delegating to
  #   `Localize.List.to_string/2`. Each element is itself
  #   formatted via `Localize.Chars`, so a list of dates,
  #   numbers, units, etc. picks up the message's locale and
  #   any forwarded options. Accepts a `style` (or `type`)
  #   option whose value is one of `"and"`, `"and-short"`,
  #   `"and-narrow"`, `"or"`, `"or-short"`, `"or-narrow"`,
  #   `"unit"`, `"unit-short"`, `"unit-narrow"`. The default
  #   is `"and"` (the CLDR `:standard` list style).
  #
  # ## Custom function registry
  #
  # When a function name is not matched by any built-in function
  # above, the interpreter looks for a custom function module in
  # two places (in order of precedence):
  #
  # 1. The per-call `:functions` option on `Localize.Message.format/3`.
  # 2. The application-level `config :localize, :mf2_functions` map.
  #
  # Custom function modules must implement the
  # `Localize.Message.Function` behaviour. See that module's
  # documentation for details and examples.
  #
  # If no custom function is found, the interpreter falls back to
  # `Kernel.to_string/1` on the operand value.
  @moduledoc false

  # MF2 `signDisplay` values mapped to the `:sign_display` option of
  # `Localize.Number.to_string/2`.
  @mf2_sign_displays %{
    "auto" => :auto,
    "always" => :always,
    "exceptZero" => :except_zero,
    "negative" => :negative,
    "never" => :never
  }

  # MF2 `trailingZeroDisplay` and `roundingPriority` values mapped to
  # the corresponding `Localize.Number.to_string/2` options.
  @mf2_trailing_zero_displays %{
    "auto" => :auto,
    "stripIfInteger" => :strip_if_integer
  }

  @mf2_rounding_priorities %{
    "auto" => :auto,
    "morePrecision" => :more_precision,
    "lessPrecision" => :less_precision
  }

  # TR35's `:date`, `:time` and `:datetime` options choose a semantic
  # skeleton: the date fields `fields` and `dateFields` name, and the
  # lengths, time precisions and zone forms.
  @mf2_date_fields %{
    "weekday" => [:weekday],
    "day-weekday" => [:day, :weekday],
    "month-day" => [:month, :day],
    "month-day-weekday" => [:month, :day, :weekday],
    "year-month-day" => [:year, :month, :day],
    "year-month-day-weekday" => [:year, :month, :day, :weekday]
  }

  @mf2_date_lengths %{"long" => :long, "medium" => :medium, "short" => :short}
  @mf2_time_precisions %{"hour" => :hour, "minute" => :minute, "second" => :second}
  @mf2_time_zone_styles %{"long" => :long, "short" => :short}

  @date_time_functions ["date", "time", "datetime"]

  # The numeric functions that select, and all of those whose resolved
  # value is a number with options, which another of them inherits.
  @numeric_selectors ["number", "integer", "offset", "percent"]
  @numeric_functions ["number", "integer", "offset", "percent", "currency", "unit"]
  @test_functions ["test:select", "test:function", "test:format"]
  @list_functions ["localize:list", "list"]

  # The functions whose resolved value `resolved_value/4` knows. Any other,
  # such as a custom function, returns nothing but the text it prints.
  @resolved_functions @numeric_functions ++
                        @date_time_functions ++
                        @test_functions ++
                        @list_functions ++
                        ["localize:relativeTime", "i:numeral", "string", "i:inflect", "i:pronoun"]

  # The operand options TR35 has a numeric function discard rather than
  # inherit. The options of `:offset` are never part of its resolved value.
  @offset_options ["add", "subtract"]
  @discarded_options %{
    "integer" => ["minimumFractionDigits", "maximumFractionDigits", "minimumSignificantDigits"],
    "percent" => ["minimumIntegerDigits", "roundingIncrement", "select"]
  }

  @plural_categories ["zero", "one", "two", "few", "many", "other"]

  # Below this magnitude `trunc/1` of a float is the whole part of the
  # digits the float is written with. Above it the float's binary value has
  # digits that are never shown: 1.0e23 is 99999999999999991611392.
  @exact_float_integer 9_007_199_254_740_992

  # The largest exponent of a decimal128 number. A number written in a
  # message or passed as a string is untrusted, and `1e999999999` is short
  # to write and enormous to expand.
  @largest_exponent 6_144

  # TR35's Default Bidi Strategy isolates a placeholder by the
  # directionality of its resolved value. As in ICU 79, the values of
  # these functions have the locale's directionality; any other value,
  # a `:string`, an unannotated variable or literal, or another function,
  # has unknown directionality.
  @locale_direction_functions [
    "number",
    "integer",
    "offset",
    "percent",
    "currency",
    "unit",
    "date",
    "time",
    "datetime",
    "localize:relativeTime"
  ]

  # `:localize:relativeTime`'s option values, as `Localize.DateTime.Relative` takes
  # them. The unit names are its `known_units/0`; the styles are
  # ECMA-402's, `long` being Localize's `:standard`.
  @relative_time_units Map.new(
                         Localize.DateTime.Relative.known_units(),
                         &{Atom.to_string(&1), &1}
                       )
  @relative_time_styles %{"long" => :standard, "short" => :short, "narrow" => :narrow}
  @relative_time_numeric %{"auto" => :auto, "always" => :always}

  # The `u:dir` values TR35 defines; any other is ignored, as `inherit`.
  @u_dir_values ["ltr", "rtl", "auto", "inherit"]

  # TR35 §Date and Time Override Options: the only options a variable may
  # set, and the only ones an expression inherits from a date/time operand.
  @date_time_override_options ["timeZone", "hour12", "calendar"]

  # The `style`, `dateStyle` and `timeStyle` options of earlier drafts, and
  # the `full` length and style-word precisions that went with them, choose
  # the locale's standard formats.
  @standard_format_styles ["short", "medium", "long", "full"]

  @list_separator_options %{
    "withBeforeFirst" => :before_first,
    "withAfterFirst" => :after_first,
    "withItemDelimiter" => :item_delimiter,
    "withBeforeLast" => :before_last,
    "withAfterLast" => :after_last,
    "withItemPrefix" => :item_prefix,
    "withItemSuffix" => :item_suffix
  }

  @list_control_options [
    "withType",
    "withAvoidItemAffixRedundancy" | Map.keys(@list_separator_options)
  ]

  # Unicode bidi isolate characters
  @lri "\u2066"

  @rli "\u2067"

  @fsi "\u2068"

  @pdi "\u2069"

  # ── Public API ─────────────────────────────────────────────────

  @doc """
  Formats a parsed MF2 AST with the given bindings.

  ### Arguments

  * `ast` is a parsed MF2 message AST as returned by
    `Localize.Message.Parser.parse/1`.

  * `bindings` is a map or keyword list of variable bindings.
    String keys are NFC-normalized to match parser output.

  * `options` is a keyword list of options including `:locale`.

  ### Returns

  * `{:ok, iolist, bound, unbound}` on success, where `bound` is
    the list of variable names that were resolved and `unbound` is
    empty.

  * `{:error, iolist, bound, unbound}` when one or more variables
    could not be resolved. The `iolist` contains a partial result.

  """
  @typedoc """
  Structured payload carried inside a `{:format_error, payload}` tuple.

  * `{:unbalanced_markup, sub}` where `sub` is `:unclosed` or
    `{:mismatched_close, name}` — markup nesting violation.

  * `{:formatter_failed, term()}` — a function formatter raised or
    returned an error. The term is the original exception or string
    detail produced by the formatter.

  """
  @type format_error_payload ::
          {:unbalanced_markup, :unclosed | {:mismatched_close, String.t()}}
          | {:formatter_failed, Exception.t() | String.t()}
          | {:data_model, Localize.Message.Validator.error()}
          | {:unknown_function, String.t()}

  @spec format_list(term(), map() | list(), Keyword.t()) ::
          {:ok, list(), list(), list()}
          | {:error, list(), list(), list()}
          | {:format_error, format_error_payload()}
  def format_list(ast, bindings \\ %{}, options \\ [])

  def format_list(ast, bindings, options) when is_list(bindings) do
    format_list(ast, bindings_map(bindings), options)
  end

  # Data-model validation is the caller's job: `Localize.Message`
  # composes `Parser.parse/1` with `Validator.validate/1` before it gets
  # here, so this accepts an already-validated AST — including the
  # hand-built fragments the interpreter is expected to tolerate.
  def format_list(ast, bindings, options) when is_map(bindings) do
    bindings = normalize_binding_keys(bindings)
    do_format_list(ast, bindings, Keyword.put_new(options, :bidi, default_bidi(options)))
  end

  # ── Top-level AST dispatch ────────────────────────────────────

  defp do_format_list([{:complex, _, _} = complex], bindings, options) do
    do_format_list(complex, bindings, options)
  end

  defp do_format_list([{:match, _, _} = match], bindings, options) do
    do_format_list(match, bindings, options)
  end

  defp do_format_list([{:quoted_pattern, _} = qp], bindings, options) do
    do_format_list(qp, bindings, options)
  end

  defp do_format_list(ast, bindings, options) when is_list(ast) do
    case format_pattern(ast, bindings, options) do
      {:ok, iolist, bound, unbound} -> {:ok, iolist, bound, unbound}
      {:error, _, _, _} = err -> err
      {:format_error, _} = err -> err
    end
  end

  defp do_format_list({:complex, declarations, body}, bindings, options) do
    case resolve_declarations(declarations, bindings, options) do
      {:format_error, _} = err ->
        err

      {:unbound_declaration, var_name} ->
        {:error, [], [], [var_name]}

      {bindings, bound, selector_meta} ->
        options = Keyword.put(options, :declaration_meta, selector_meta)
        format_complex_body(body, bindings, options, bound, selector_meta)
    end
  end

  defp do_format_list({:quoted_pattern, parts}, bindings, options) do
    format_pattern(parts, bindings, options)
  end

  defp do_format_list({:match, selectors, variants}, bindings, options) do
    evaluate_match(selectors, variants, bindings, options, [], %{})
  end

  defp format_complex_body({:quoted_pattern, parts}, bindings, options, bound, _selector_meta) do
    case format_pattern(parts, bindings, options) do
      {:ok, iolist, more_bound, unbound} ->
        {:ok, iolist, bound ++ more_bound, unbound}

      {:error, iolist, more_bound, unbound} ->
        {:error, iolist, bound ++ more_bound, unbound}

      {:format_error, _} = err ->
        err
    end
  end

  defp format_complex_body({:match, selectors, variants}, bindings, options, bound, sel_meta) do
    evaluate_match(selectors, variants, bindings, options, bound, sel_meta)
  end

  # ── Declaration resolution ───────────────────────────────────

  defp resolve_declarations(declarations, bindings, options) do
    Enum.reduce_while(declarations, {bindings, [], %{}}, fn declaration, accumulator ->
      resolve_declaration(declaration, accumulator, options)
    end)
  end

  defp resolve_declaration(
         {:input, {:expression, {:variable, name}, func, _attrs}},
         {bindings_acc, _bound_acc, _declared_acc} = accumulator,
         options
       ) do
    case resolve_variable(name, bindings_acc) do
      {:ok, value} ->
        bind_declaration(name, value, normalize_function(func), accumulator, options)

      :error ->
        {:cont, accumulator}
    end
  end

  # `.local $b = {$a}` gives `$b` the whole resolved value of `$a`: what it
  # prints and speaks, its value, its function and its options.
  defp resolve_declaration(
         {:local, {:variable, name}, {:expression, {:variable, operand}, nil, _attrs}},
         {bindings, bound, declared},
         _options
       )
       when is_map_key(declared, operand) do
    bindings = copy_output(bindings, operand, name)
    {:cont, {bindings, [name | bound], Map.put(declared, name, declared[operand])}}
  end

  defp resolve_declaration(
         {:local, {:variable, name}, {:expression, operand, func, _attrs}},
         {bindings_acc, _bound_acc, declared} = accumulator,
         options
       ) do
    options = Keyword.merge(options, bindings: bindings_acc, declaration_meta: declared)

    case resolve_operand(operand, bindings_acc) do
      {:ok, value, _} ->
        func = normalize_function(func)

        case operand_select_conflict(operand, func, declared) do
          :ok ->
            {_operand_value, func} = reannotate_from_declaration(operand, value, func, options)
            value = declaration_operand(operand, value, options)
            bind_declaration(name, value, func, accumulator, options)

          {:error, reason} ->
            {:halt, {:format_error, {:formatter_failed, reason}}}
        end

      {:unbound, _} ->
        {:cont, accumulator}
    end
  end

  # TR35: "if the `select` option is set by an implementation-defined
  # type used as an operand, a Bad Option error is emitted and the
  # resolved value MUST NOT support selection" — re-annotating a
  # variable whose declaration carried a `select` option cannot carry
  # that option through the resolved operand. `:percent` discards it.
  defp operand_select_conflict({:variable, operand_name}, {:function, name, _options}, declared)
       when name in ["number", "integer", "offset"] do
    case Map.get(declared, operand_name) do
      %{func: {:function, _declared_name, declared_options}} ->
        if Enum.any?(declared_options, &match?({:option, "select", _}, &1)) do
          {:error,
           "the select option of :#{name} cannot be set through the resolved value " <>
             "of the operand ${#{operand_name}}"}
        else
          :ok
        end

      _other ->
        :ok
    end
  end

  defp operand_select_conflict(_operand, _func, _declared) do
    :ok
  end

  defp bind_declaration(name, value, func, {bindings, bound, declared}, options) do
    options = Keyword.merge(options, bindings: bindings, declaration_meta: declared)

    case format_and_resolve(value, func, options) do
      {:ok, formatted, resolved} ->
        bindings = bind_output(bindings, name, formatted)
        {:cont, {bindings, [name | bound], Map.put(declared, name, resolved)}}

      {:unbound, var_name} ->
        {:halt, {:unbound_declaration, var_name}}

      {:error, {:unknown_function, _} = payload} ->
        {:halt, {:format_error, payload}}

      {:error, reason} ->
        {:halt, {:format_error, {:formatter_failed, reason}}}
    end
  end

  defp format_and_resolve(value, func, options) do
    with {:ok, formatted} <- apply_function(value, func, options),
         {:ok, resolved} <- resolved_value(value, func, formatted, options) do
      {:ok, formatted, resolved}
    end
  end

  # TR35's resolved value of a declaration: the value a later expression or
  # option that names the variable reads, never the text it prints, with the
  # function and the options that go with it. `:selector` is what `.match`
  # compares with a key. An `:integer` or `:offset` resolves to the adjusted
  # number, so its adjustment is not among the options, and a `:percent` to
  # its operand, which is not multiplied by 100.
  defp resolved_value(value, {:function, name, func_options} = func, _formatted, options)
       when name in ["integer", "offset"] do
    with {:ok, func_opts} <- resolve_func_options(func_options, options),
         {:ok, number} <- ensure_number(value),
         {:ok, number} <- adjust_number(name, number, func_opts) do
      {:ok, declared(number, without_options(func, @offset_options), number)}
    end
  end

  defp resolved_value(_value, {:function, "string", _func_options} = func, formatted, _options) do
    {:ok, declared(formatted, func, formatted)}
  end

  # The `i:` selectors match the function's projection rather than its
  # operand (see `inflect_projection/4`), as upstream's selectors do.
  defp resolved_value(value, {:function, name, func_options} = func, formatted, options)
       when name in ["i:inflect", "i:pronoun"] do
    selector = projected_selector(name, value, func_options, options)
    {:ok, declared(printed(formatted), func, selector)}
  end

  defp resolved_value(value, func, _formatted, _options) do
    {:ok, declared(value, func, value)}
  end

  defp declared(value, func, selector) do
    %{value: value, func: func, selector: selector}
  end

  defp printed({print, _speak}) do
    print
  end

  defp printed(print) do
    print
  end

  defp without_options({:function, name, options}, discarded) do
    {:function, name, Enum.reject(options, fn {:option, key, _value} -> key in discarded end)}
  end

  # The value a declaration's operand or an option has when it names a
  # variable: its resolved value, or the text printed by a function that
  # gives nothing else.
  defp declaration_operand({:variable, name}, value, options) do
    case declared_variable(name, options) do
      %{func: {:function, function, _func_options}, value: declared_value} ->
        if function in @resolved_functions do
          declared_value
        else
          value
        end

      %{value: declared_value} ->
        declared_value

      nil ->
        value
    end
  end

  defp declaration_operand(_operand, value, _options) do
    value
  end

  defp declared_variable(name, options) do
    options
    |> Keyword.get(:declaration_meta, %{})
    |> Map.get(name)
  end

  # A declaration binds the printed form, as in plain output, so the
  # expressions and selectors that use it see the same value; in SSML
  # output it also keeps its speakable result for a placeholder that
  # names it (see `output_value/5`). No binding name is a tuple.
  defp bind_output(bindings, name, {print, _speak} = speakable) when is_binary(print) do
    bindings
    |> Map.put(name, print)
    |> Map.put({:spoken, name}, speakable)
  end

  defp bind_output(bindings, name, formatted) do
    Map.put(bindings, name, formatted)
  end

  # `.local $b = {$a}` prints and speaks as `$a` does.
  defp copy_output(bindings, operand, name) do
    copied = Map.put(bindings, name, Map.get(bindings, operand))

    case Map.fetch(bindings, {:spoken, operand}) do
      {:ok, speakable} -> Map.put(copied, {:spoken, name}, speakable)
      :error -> copied
    end
  end

  # ── Pattern formatting ──────────────────────────────────────────

  defp format_pattern(parts, bindings, options) do
    result =
      Enum.reduce_while(parts, {[], [], []}, fn part, {io_acc, bound_acc, unbound_acc} ->
        case format_part(part, bindings, options) do
          {:ok, result, new_bound} ->
            {:cont, {[result | io_acc], new_bound ++ bound_acc, unbound_acc}}

          {:unbound, var_name} ->
            {:cont, {io_acc, bound_acc, [var_name | unbound_acc]}}

          {:format_error, reason} ->
            {:halt, {:format_error, reason}}
        end
      end)

    case result do
      {:format_error, reason} ->
        {:format_error, reason}

      {iolist, bound, unbound} ->
        iolist = iolist |> Enum.reverse()

        case unbound do
          [] -> {:ok, iolist, Enum.uniq(bound), []}
          _ -> {:error, iolist, Enum.uniq(bound), Enum.uniq(unbound)}
        end
    end
  end

  # ── Structured formatting (preserves markup as nested nodes) ────

  @doc """
  Format an AST into a list of `safe_node()` tuples that preserve
  markup structure as nested regions.

  Unlike `format_list/3` which drops markup, this function produces
  a flat list of `{:text, String.t()}` and `{:markup, name, options,
  children}` tuples. This is the foundation for HTML/HEEX renderers
  in companion packages.

  ### Returns

  * `{:ok, nodes, bound, unbound}` on success.

  * `{:error, nodes, bound, unbound}` when one or more variables
    could not be resolved (partial result in `nodes`).

  * `{:format_error, reason}` on formatting error (including
    unbalanced markup).

  """
  @spec format_structured(term(), map() | list(), Keyword.t()) ::
          {:ok, list(), list(), list()}
          | {:error, list(), list(), list()}
          | {:format_error, format_error_payload()}
  def format_structured(ast, bindings \\ %{}, options \\ [])

  def format_structured(ast, bindings, options) when is_list(bindings) do
    format_structured(ast, bindings_map(bindings), options)
  end

  # Structured output is plain text nodes; SSML is a string format. TR35's
  # Default Bidi Strategy is the default for a message formatted as a
  # single string, so structured output isolates nothing unless asked.
  def format_structured(ast, bindings, options) when is_map(bindings) do
    bindings = normalize_binding_keys(bindings)

    options =
      options
      |> Keyword.delete(:output)
      |> Keyword.put_new(:bidi, :none)

    do_format_structured(ast, bindings, options)
  end

  defp do_format_structured([{:complex, _, _} = complex], bindings, options) do
    do_format_structured(complex, bindings, options)
  end

  defp do_format_structured([{:match, _, _} = match], bindings, options) do
    do_format_structured(match, bindings, options)
  end

  defp do_format_structured([{:quoted_pattern, _} = qp], bindings, options) do
    do_format_structured(qp, bindings, options)
  end

  defp do_format_structured(ast, bindings, options) when is_list(ast) do
    structured_pattern(ast, bindings, options, [])
  end

  defp do_format_structured({:complex, declarations, body}, bindings, options) do
    case resolve_declarations(declarations, bindings, options) do
      {:format_error, _} = err ->
        err

      {:unbound_declaration, var_name} ->
        {:error, [], [], [var_name]}

      {bindings, bound, selector_meta} ->
        options = Keyword.put(options, :declaration_meta, selector_meta)

        case body do
          {:quoted_pattern, parts} ->
            structured_pattern(parts, bindings, options, bound)

          {:match, selectors, variants} ->
            structured_match(selectors, variants, bindings, options, bound, selector_meta)
        end
    end
  end

  defp do_format_structured({:quoted_pattern, parts}, bindings, options) do
    structured_pattern(parts, bindings, options, [])
  end

  defp do_format_structured({:match, selectors, variants}, bindings, options) do
    structured_match(selectors, variants, bindings, options, [], %{})
  end

  # MF2 selector resolution: per-selector formatted/original/function
  # fallbacks plus each variant-formatting outcome.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  defp structured_match(selectors, variants, bindings, options, bound, selector_meta) do
    {selector_info, unbound_selectors} =
      resolve_selector_info(selectors, variants, bindings, selector_meta, options)

    selector_names = for info <- selector_info, not info.unbound, do: info.name

    with :ok <- selectable_selectors(selector_info) do
      structured_matched_variant(
        selector_info,
        variants,
        bindings,
        options,
        {bound, selector_names, unbound_selectors}
      )
    end
  end

  defp structured_matched_variant(selector_info, variants, bindings, options, names) do
    {bound, selector_names, unbound_selectors} = names

    case find_best_variant(selector_info, variants) do
      {:ok, {:variant, _keys, {:quoted_pattern, parts}}} ->
        case structured_pattern(parts, bindings, options, bound ++ selector_names) do
          {:ok, nodes, more_bound, unbound} ->
            match_result(nodes, more_bound, unbound ++ unbound_selectors)

          {:error, nodes, more_bound, unbound} ->
            {:error, nodes, Enum.uniq(more_bound), Enum.uniq(unbound ++ unbound_selectors)}

          {:format_error, _} = err ->
            err
        end

      :error ->
        {:error, [], Enum.uniq(bound ++ selector_names),
         ["no matching variant" | unbound_selectors]}
    end
  end

  # TR35 Bad Selector: functions whose resolved values do not support
  # selection cannot be used as `.match` selectors, and a `:test:*`
  # selector with fails=select|always fails selection by design.
  defp selectable_selectors(selector_info) do
    Enum.find_value(selector_info, :ok, fn
      %{func: {:function, name, _options}}
      when name in [
             "currency",
             "unit",
             "date",
             "time",
             "datetime",
             "test:format",
             "i:quantify",
             "i:list",
             "i:numeral"
           ] ->
        {:format_error, {:formatter_failed, "the :#{name} function does not support selection"}}

      %{func: {:function, name, options}} when name in ["test:select", "test:function"] ->
        case raw_option_value(options, "fails") do
          fails when fails in ["select", "always"] ->
            {:format_error,
             {:formatter_failed, "the :#{name} selector failed to select (fails=#{fails})"}}

          _other ->
            nil
        end

      _info ->
        nil
    end)
  end

  defp raw_option_value(options, name) do
    Enum.find_value(options, fn
      {:option, ^name, {:literal, value}} -> value
      {:option, ^name, {:number_literal, value}} -> value
      _other -> nil
    end)
  end

  # Resolves each `.match` selector variable against the current
  # bindings. Selectors that cannot be resolved are reported in the
  # second element so the caller can surface an unresolved-variable
  # error alongside the fallback variant, as MF2 requires.
  defp resolve_selector_info(selectors, variants, bindings, declared, options) do
    options = Keyword.merge(options, bindings: bindings, declaration_meta: declared)
    category? = category_keys?(variants)

    selector_info =
      Enum.map(selectors, fn {:variable, name} ->
        case Map.fetch(declared, name) do
          {:ok, resolved} -> declared_selector(name, resolved, category?, options)
          :error -> external_selector(name, bindings)
        end
      end)

    unbound = for info <- selector_info, info.unbound, do: info.name
    {selector_info, unbound}
  end

  defp declared_selector(name, %{func: func, selector: selector}, category?, options) do
    category =
      if category? do
        selector_category(selector, func, options)
      end

    %{
      name: name,
      value: selector_value(selector, func),
      category: category,
      func: func,
      unbound: false
    }
  end

  defp external_selector(name, bindings) do
    case resolve_variable(name, bindings) do
      {:ok, value} -> %{name: name, value: value, category: nil, func: nil, unbound: false}
      :error -> %{name: name, value: nil, category: nil, func: nil, unbound: true}
    end
  end

  # A plural category takes formatting the number to find, so one is found
  # only for variants that have a key to compare with it.
  defp category_keys?(variants) do
    Enum.any?(variants, fn {:variant, keys, _pattern} ->
      Enum.any?(keys, &(key_literal(&1) in @plural_categories))
    end)
  end

  defp match_result(output, bound, []) do
    {:ok, output, Enum.uniq(bound), []}
  end

  defp match_result(output, bound, unbound) do
    {:error, output, Enum.uniq(bound), Enum.uniq(unbound)}
  end

  # Walk the parts list pairing markup open/close tags into nested nodes.
  # The stack holds in-progress markup frames: each frame is
  # {name, options, accumulated_children, bound_acc, unbound_acc}.
  defp structured_pattern(parts, bindings, options, bound_initial) do
    do_structured_pattern(parts, bindings, options, [], [], bound_initial, [])
  end

  defp do_structured_pattern([], _bindings, _options, [_ | _], _acc, _bound, _unbound) do
    # Stack non-empty at end of pattern = unbalanced open markup
    {:format_error, {:unbalanced_markup, :unclosed}}
  end

  defp do_structured_pattern([], _bindings, _options, [], acc, bound, unbound) do
    nodes = acc |> Enum.reverse() |> merge_adjacent_text()

    case unbound do
      [] -> {:ok, nodes, Enum.uniq(bound), []}
      _ -> {:error, nodes, Enum.uniq(bound), Enum.uniq(unbound)}
    end
  end

  defp do_structured_pattern([part | rest], bindings, options, stack, acc, bound, unbound) do
    case structured_part(part, bindings, options) do
      {:text, text, new_bound} ->
        do_structured_pattern(
          rest,
          bindings,
          options,
          stack,
          [{:text, text} | acc],
          new_bound ++ bound,
          unbound
        )

      {:standalone, name, resolved_options, new_bound} ->
        do_structured_pattern(
          rest,
          bindings,
          options,
          stack,
          [{:markup, name, resolved_options, []} | acc],
          new_bound ++ bound,
          unbound
        )

      {:open, name, resolved_options, new_bound} ->
        # Push current acc onto the stack and start a new children list.
        frame = {name, resolved_options, acc}

        do_structured_pattern(
          rest,
          bindings,
          options,
          [frame | stack],
          [],
          new_bound ++ bound,
          unbound
        )

      {:close, name, _new_bound} ->
        case stack do
          [{^name, opts, parent_acc} | rest_stack] ->
            children = acc |> Enum.reverse() |> merge_adjacent_text()
            node = {:markup, name, opts, children}

            do_structured_pattern(
              rest,
              bindings,
              options,
              rest_stack,
              [node | parent_acc],
              bound,
              unbound
            )

          _ ->
            {:format_error, {:unbalanced_markup, {:mismatched_close, name}}}
        end

      {:unbound, var_name} ->
        do_structured_pattern(rest, bindings, options, stack, acc, bound, [var_name | unbound])

      {:format_error, _} = err ->
        err
    end
  end

  defp structured_part({:text, text}, _bindings, _options) do
    {:text, text, []}
  end

  defp structured_part({:escape, char}, _bindings, _options) do
    {:text, char, []}
  end

  defp structured_part({:expression, operand, func, attrs}, bindings, options) do
    case format_expression(operand, func, bindings, options) do
      {:ok, formatted, bound_names} ->
        bidi_mode = Keyword.get(options, :bidi, :none)
        dir_override = extract_u_dir({operand, func}, attrs, bindings, options)

        wrapped =
          apply_bidi_isolation(formatted, bidi_mode, dir_override, {operand, func}, options)

        {:text, IO.iodata_to_binary(wrapped), bound_names}

      {:unbound, name} ->
        {:unbound, name}

      {:format_error, _} = err ->
        err
    end
  end

  defp structured_part({:markup_open, name, opts, _attrs}, bindings, _options) do
    {resolved, bound} = resolve_markup_options(opts, bindings)
    {:open, name, resolved, bound}
  end

  defp structured_part({:markup_close, name, _opts, _attrs}, _bindings, _options) do
    {:close, name, []}
  end

  defp structured_part({:markup_standalone, name, opts, _attrs}, bindings, _options) do
    {resolved, bound} = resolve_markup_options(opts, bindings)
    {:standalone, name, resolved, bound}
  end

  defp resolve_markup_options(opts, bindings) do
    Enum.reduce(opts, {%{}, []}, fn
      {:option, name, {:literal, value}}, {acc, bound} ->
        {Map.put(acc, name, value), bound}

      {:option, name, {:number_literal, value}}, {acc, bound} ->
        {Map.put(acc, name, parse_number(value)), bound}

      {:option, name, {:variable, var_name}}, {acc, bound} ->
        case resolve_variable(var_name, bindings) do
          {:ok, value} -> {Map.put(acc, name, value), [var_name | bound]}
          :error -> {acc, bound}
        end
    end)
  end

  # Coalesce consecutive {:text, _} nodes into one. Expression
  # interpolation produces a {:text, _} node, and adjacent static
  # text also produces one — combining them keeps the output tidy.
  defp merge_adjacent_text(nodes) do
    Enum.reduce(nodes, [], fn
      {:text, t1}, [{:text, t2} | rest] -> [{:text, t2 <> t1} | rest]
      node, acc -> [node | acc]
    end)
    |> Enum.reverse()
  end

  defp format_part({:text, text}, _bindings, options) do
    {:ok, output_text(text, options), []}
  end

  defp format_part({:escape, char}, _bindings, options) do
    {:ok, output_text(char, options), []}
  end

  defp format_part({:expression, operand, func, attrs}, bindings, options) do
    case format_expression(operand, func, bindings, options) do
      {:ok, formatted, bound_names} ->
        formatted = output_value(formatted, operand, func, bindings, options)
        bidi_mode = Keyword.get(options, :bidi, :none)
        dir_override = extract_u_dir({operand, func}, attrs, bindings, options)

        wrapped =
          apply_bidi_isolation(formatted, bidi_mode, dir_override, {operand, func}, options)

        {:ok, wrapped, bound_names}

      other ->
        other
    end
  end

  defp format_part({:markup_open, _name, markup_options, _attrs}, _bindings, _options_kw) do
    markup_part(markup_options)
  end

  defp format_part({:markup_close, _name, markup_options, _attrs}, _bindings, _options_kw) do
    markup_part(markup_options)
  end

  defp format_part({:markup_standalone, _name, markup_options, _attrs}, _bindings, _options_kw) do
    markup_part(markup_options)
  end

  # Markup formats to nothing in a string. TR35 makes a `u:dir` option on
  # markup a Bad Option error.
  defp markup_part(markup_options) do
    if Enum.any?(List.wrap(markup_options), &u_dir_option?/1) do
      {:format_error, {:formatter_failed, "the u:dir option is not allowed on markup"}}
    else
      {:ok, "", []}
    end
  end

  # ── SSML output ──────────────────────────────────────────────
  #
  # With `output: :ssml` the message is written as SSML, as upstream's
  # SSML output mode writes the `i:` functions' results: a result whose
  # spoken form differs from its printed one becomes
  # `<sub alias="spoken">printed</sub>`, and all other text is escaped,
  # which upstream leaves to the message, so the output is well formed.
  # The `i:` functions give their speakable results in this mode (see
  # `emit/2`).

  defp output_text(text, options) do
    if ssml?(options) do
      xml_escape(text, false)
    else
      text
    end
  end

  defp output_value(formatted, operand, func, bindings, options) do
    if ssml?(options) do
      formatted |> spoken_declaration(operand, func, bindings) |> ssml()
    else
      formatted
    end
  end

  # A placeholder that names a declaration speaks as the declaration does.
  defp spoken_declaration(formatted, {:variable, name}, nil, bindings) do
    Map.get(bindings, {:spoken, name}, formatted)
  end

  defp spoken_declaration(formatted, _operand, _func, _bindings) do
    formatted
  end

  defp ssml({print, speak}) when is_binary(print) and is_binary(speak) and print != speak do
    ["<sub alias=\"", xml_escape(speak, true), "\">", xml_escape(print, false), "</sub>"]
  end

  defp ssml({print, _speak}) when is_binary(print) do
    xml_escape(print, false)
  end

  defp ssml(text) do
    text |> IO.iodata_to_binary() |> xml_escape(false)
  end

  defp xml_escape(text, attribute?) do
    escaped =
      text
      |> String.replace("&", "&amp;")
      |> String.replace("<", "&lt;")
      |> String.replace(">", "&gt;")

    if attribute? do
      String.replace(escaped, "\"", "&quot;")
    else
      escaped
    end
  end

  defp ssml?(options) do
    Keyword.get(options, :output) == :ssml
  end

  # An `i:` function's speakable result: its printed form, or in SSML
  # output the speakable itself.
  defp emit(speakable, options) do
    if ssml?(options) do
      {:ok, speakable}
    else
      {:ok, Localize.Inflection.SpeakableString.print(speakable)}
    end
  end

  # ── Expression formatting ───────────────────────────────────────

  defp format_expression(operand, func, bindings, options) do
    case resolve_operand(operand, bindings) do
      {:ok, value, bound_names} ->
        {value, func} = reannotate_from_declaration(operand, value, func, options)

        case apply_function(value, func, Keyword.put(options, :bindings, bindings)) do
          {:ok, formatted} -> {:ok, formatted, bound_names}
          {:unbound, var_name} -> {:unbound, var_name}
          {:error, {:unknown_function, _} = payload} -> {:format_error, payload}
          {:error, reason} -> {:format_error, {:formatter_failed, reason}}
        end

      {:unbound, name} ->
        {:unbound, name}
    end
  end

  # An expression that re-annotates a declared variable operates on the
  # variable's resolved value — not the formatted string the declaration
  # bound — and inherits unset options from it as TR35 has each function
  # do, so `.local $x = {41 :integer signDisplay=always}` rendered with
  # `{$x :offset add=1}` produces "+42".
  defp reannotate_from_declaration({:variable, name}, value, {:function, _, _} = func, options) do
    case declared_variable(name, options) do
      %{value: declared_value, func: declared_func} ->
        {declared_value, merge_declared_options(normalize_function(func), declared_func)}

      nil ->
        {value, func}
    end
  end

  defp reannotate_from_declaration(_operand, value, func, _options) do
    {value, func}
  end

  defp merge_declared_options(
         {:function, name, options},
         {:function, declared_name, _} = declared
       )
       when name in @numeric_functions and declared_name in @numeric_functions do
    discarded = @offset_options ++ Map.get(@discarded_options, name, [])
    {:function, _declared_name, inherited} = without_options(declared, discarded)
    {:function, name, inherit_options(options, inherited)}
  end

  # Each WG `:test:*` function takes the options of another it operates on,
  # and so does each of Localize's own functions of an operand it formatted
  # itself, without which a count of days would be read as seconds.
  defp merge_declared_options({:function, name, options}, {:function, declared_name, inherited})
       when (name in @test_functions and declared_name in @test_functions) or
              (name in @list_functions and declared_name in @list_functions) or
              (name == "localize:relativeTime" and declared_name == name) do
    {:function, name, inherit_options(options, inherited)}
  end

  # A date/time expression on a date/time operand inherits the operand's
  # override options and no others, as TR35 specifies, so `{$d :time}` on
  # `.local $d = {|…| :datetime timeZone=UTC dateLength=long}` keeps UTC.
  defp merge_declared_options(
         {:function, name, options},
         {:function, declared_name, declared_options}
       )
       when name in @date_time_functions and declared_name in @date_time_functions do
    inherited =
      Enum.filter(declared_options, fn {:option, key, _value} ->
        key in @date_time_override_options
      end)

    {:function, name, inherit_options(options, inherited)}
  end

  defp merge_declared_options(func, _declared_func) do
    func
  end

  # The expression's own options come first, so they win over the operand's.
  # A `u:` option is about the expression it is written on.
  defp inherit_options(options, inherited) do
    inherited = Enum.reject(inherited, &u_option?/1)
    Enum.uniq_by(options ++ inherited, fn {:option, key, _value} -> key end)
  end

  defp u_option?({:option, {:namespace, "u", _name}, _value}) do
    true
  end

  defp u_option?({:option, "u:" <> _name, _value}) do
    true
  end

  defp u_option?(_option) do
    false
  end

  defp resolve_operand(nil, _bindings) do
    {:ok, nil, []}
  end

  defp resolve_operand({:variable, name}, bindings) do
    case resolve_variable(name, bindings) do
      {:ok, value} -> {:ok, value, [name]}
      :error -> {:unbound, name}
    end
  end

  defp resolve_operand({:literal, value}, _bindings) do
    {:ok, value, []}
  end

  defp resolve_operand({:number_literal, value}, _bindings) do
    {:ok, value, []}
  end

  # ── Function dispatch ──────────────────────────────────────────

  defp apply_function(value, nil, options) when is_number(value) do
    # An unannotated placeholder with a numeric operand formats with
    # the locale-aware default, as if annotated with `:number`.
    Localize.Number.to_string(value, resolve_locale_options(options))
  end

  defp apply_function(%Decimal{} = value, nil, options) do
    Localize.Number.to_string(value, resolve_locale_options(options))
  end

  defp apply_function(value, nil, _options) do
    to_string_value(value)
  end

  defp apply_function(value, {:function, raw_name, func_options}, options) do
    name = function_name(raw_name)

    case validate_literal_options(name, func_options) do
      :ok ->
        case resolve_func_options(func_options, options) do
          {:ok, func_opts} -> format_with_function(name, value, func_opts, options)
          {:unbound, var_name} -> {:unbound, var_name}
        end

      {:error, _} = error ->
        error
    end
  end

  # The parser represents a namespaced function name (`:ns:name`) as
  # `{:namespace, ns, name}`; everywhere downstream works with the
  # flat "ns:name" string form.
  defp function_name({:namespace, namespace, name}) do
    namespace <> ":" <> name
  end

  defp function_name(name) when is_binary(name) do
    name
  end

  defp normalize_function({:function, raw_name, options}) do
    {:function, function_name(raw_name), options}
  end

  defp normalize_function(func) do
    func
  end

  # TR35 requires some options to be set by a literal, since a variable
  # could change what the expression means, and a variable in one is a Bad
  # Option error: `select` on the numeric functions, as the set of variant
  # keys is tied to the selection mode chosen, and every option of the
  # date/time functions but the override options.
  defp validate_literal_options(name, func_options)
       when name in ["number", "integer", "offset", "percent"] do
    Enum.find_value(func_options, :ok, fn
      {:option, "select", {:variable, _var_name}} ->
        {:error, "the select option of :#{name} must be set by a literal value"}

      _other ->
        nil
    end)
  end

  defp validate_literal_options(name, func_options) when name in @date_time_functions do
    Enum.find_value(func_options, :ok, fn
      {:option, option, {:variable, _var_name}}
      when is_binary(option) and option not in @date_time_override_options ->
        {:error, "the #{option} option of :#{name} must be set by a literal value"}

      _other ->
        nil
    end)
  end

  defp validate_literal_options(_name, _func_options) do
    :ok
  end

  # ── Number formatting ──────────────────────────────────────────
  #
  # MF2 function stability levels (per Unicode MessageFormat 2.0):
  #
  #   Stable:  :number, :integer, :string, :currency, :percent
  #   Draft:   :date, :time, :datetime, :unit
  #
  # Stable functions have fixed signatures and behaviour across
  # MF2 specification versions. Draft functions may change in
  # future specification releases.

  defp format_with_function(name, value, func_opts, options)
       when name in ["number", "integer", "offset", "percent"] do
    with {:ok, number, options_struct} <- prepare_number(name, value, func_opts, options) do
      format_number_result(number, options_struct, func_opts)
    end
  end

  defp format_with_function("currency", value, func_opts, options) do
    with {:ok, number} <- ensure_number(value),
         {:ok, options_struct} <- build_currency_options(options, func_opts) do
      format_number_result(number, options_struct, func_opts)
    end
  end

  # ── String formatting ──────────────────────────────────────────

  defp format_with_function("string", value, _func_opts, _options) do
    to_string_value(value)
  end

  # ── Date/time formatting ───────────────────────────────────────
  #
  # TR35's `:date`, `:time` and `:datetime` options are semantic skeleton
  # choices, so `{$d :date}` is `YMD` at medium length, `{$t :time}` a time
  # to the minute and `{$d :datetime}` both. The override options act on the
  # operand first: `timeZone` converts it, `calendar` moves it into another
  # calendar, and `hour12` chooses the clock.

  defp format_with_function(name, value, func_opts, options)
       when name in @date_time_functions do
    with {:ok, operand} <- date_time_operand(name, value),
         {:ok, operand} <- convert_time_zone(operand, Map.get(func_opts, :timeZone)),
         {:ok, options} <- put_locale_calendar(options, Map.get(func_opts, :calendar)),
         {:ok, hour_cycle} <- hour_cycle_option(Map.get(func_opts, :hour12)),
         {:ok, format_options} <- date_time_format(name, func_opts, hour_cycle, options) do
      format_date_time(name, operand, format_options)
    end
  end

  # ── Unit formatting ────────────────────────────────────────────

  # A `unit` option on a unit value converts it: TR35 forbids substituting a
  # unit without the conversion, and a unit it cannot convert to is an error.
  defp format_with_function("unit", %Localize.Unit{} = unit_struct, func_opts, options) do
    unit_result =
      if func_opts[:unit] do
        Localize.Unit.convert(unit_struct, func_opts[:unit])
      else
        {:ok, unit_struct}
      end

    with {:ok, unit} <- unit_result do
      format_unit(unit, func_opts, options)
    end
  end

  defp format_with_function("unit", value, func_opts, options) do
    with {:ok, number} <- ensure_number(value) do
      format_number_as_unit(number, func_opts[:unit], func_opts, options)
    end
  end

  # ── List formatting ────────────────────────────────────────────

  defp format_with_function("localize:list", value, func_opts, options) when is_list(value) do
    localize_opts = resolve_locale_options(options)
    localize_opts = map_list_options(localize_opts, func_opts)
    Localize.List.to_string(value, localize_opts)
  end

  defp format_with_function("localize:list", value, _func_opts, _options) do
    {:error, "the :localize:list function requires a list operand, got #{inspect(value)}"}
  end

  # `:list` shipped before the `localize` namespace, and is deprecated.
  defp format_with_function("list", value, func_opts, options) do
    format_with_function("localize:list", value, func_opts, options)
  end

  # ── Relative time formatting ──────────────────────────────────────
  #
  # `:localize:relativeTime` is Localize's own, not a function of TR35: "in 3 days",
  # "yesterday". Its operand is a number of `unit`s, or of seconds with no
  # unit, or a date or time whose difference from `relativeTo` (the
  # current time by default) is formatted, as `Localize.DateTime.Relative`
  # formats them.

  defp format_with_function("localize:relativeTime", value, func_opts, options) do
    with {:ok, operand} <- relative_time_operand(value),
         {:ok, relative_options} <- relative_time_options(func_opts, options) do
      Localize.DateTime.Relative.to_string(operand, relative_options)
    end
  end

  # ── Inflection (`i:` namespace) ──────────────────────────────────
  #
  # `i:` is the namespace the Unicode inflection project gives its MF2
  # functions (unicode-org/inflection#209), and they take its option
  # names (see `inflection_constraints/5`). `:i:inflect` inflects its
  # phrase operand; `:i:pronoun` selects a pronoun (or re-inflects the
  # operand pronoun); `:i:quantify` joins the `withValue` number with
  # the noun operand so the noun agrees with it (Slavic numeral
  # government, the Arabic counted-noun cases, and so on); `:i:list`
  # joins its list operand as a plain, and or or list; and `:i:numeral`
  # writes its number operand in digits or words. A phrase or noun
  # operand may also be a `Localize.Inflection.Concept`, and a pronoun
  # operand a `Localize.Inflection.PronounConcept`, as upstream's
  # concept arguments may; `:i:inflect` and `:i:pronoun` are selectors
  # as well (see `inflect_projection/4`). They wrap the in-tree
  # `Localize.Inflection` engine, and `:i:numeral` the locale's RBNF
  # rules; a missing locale or absent data resolves to a clean error
  # tuple, never a crash.

  defp format_with_function("i:inflect", value, func_opts, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, projected} <- inflect_projection(value, func_opts, locale, :format) do
      emit(projected, options)
    end
  end

  defp format_with_function("i:pronoun", value, func_opts, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, projected} <- pronoun_projection(value, func_opts, locale) do
      emit(projected, options)
    end
  end

  defp format_with_function("i:quantify", value, func_opts, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    # The number is written as the language writes the number of a
    # quantity (in the locale's digits, spoken in agreement with the
    # noun) and selects the plural category.
    with {:ok, number} <- quantify_value(func_opts),
         {:ok, constraints} <-
           inflection_constraints("quantify", func_opts, ["withValue"], locale, :direct),
         {:ok, concept} <- inflection_concept("quantify", value, locale),
         {:ok, concept} <-
           put_concept_constraints(Localize.Inflection.Concept, concept, constraints),
         {:ok, quantified} <- Localize.Inflection.Quantify.quantify(locale, number, concept) do
      emit(quantified, options)
    end
  end

  defp format_with_function("i:list", items, func_opts, options) when is_list(items) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, speakable} <- format_inflection_list(items, func_opts, locale) do
      emit(speakable, options)
    end
  end

  defp format_with_function("i:list", value, _func_opts, _options) do
    {:error, "the :i:list function requires a list operand, got #{inspect(value)}"}
  end

  defp format_with_function("i:numeral", value, func_opts, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, speakable} <- format_numeral(value, func_opts, locale) do
      emit(speakable, options)
    end
  end

  # ── MF2 WG test registry functions ───────────────────────────────
  #
  # The `:test:function`, `:test:format` and `:test:select` functions
  # are defined by the MessageFormat working group solely so its
  # conformance suite can exercise selection and formatting mechanics.
  # Operand: a number or number-literal string. Options:
  # `decimalPlaces` (0 or 1) and `fails` (never | select | format |
  # always). Formatting truncates toward zero to the requested number
  # of decimal places. Deviation: this implementation resolves
  # declarations eagerly, so `:test:select` formats like
  # `:test:function` instead of emitting a not-formattable error, and
  # its `fails=format` mode is ignored — selection is its only
  # observable behaviour in the suite.

  defp format_with_function(name, value, func_opts, _options)
       when name in ["test:function", "test:format", "test:select"] do
    with {:ok, number} <- ensure_number(value),
         {:ok, decimal_places} <- test_decimal_places(func_opts),
         {:ok, fails} <- test_fails(func_opts) do
      if name != "test:select" and fails in ["format", "always"] do
        {:error, "the :#{name} function failed to format (fails=#{fails})"}
      else
        test_format_number(number, decimal_places)
      end
    end
  end

  # ── Custom function registry ─────────────────────────────────────
  #
  # When a function name is not matched by any built-in clause
  # above, look for a custom function module in two places:
  #
  #   1. The per-call `:functions` option (takes precedence).
  #   2. The application-level `:mf2_functions` config.
  #
  # If found, the module must implement the
  # `Localize.Message.Function` behaviour. If no custom function
  # is registered for the name, the reference is an Unknown
  # Function resolution error per TR35.

  defp format_with_function(name, value, func_opts, options) do
    case resolve_custom_function(name, options) do
      {:ok, module} ->
        module.format(value, stringify_option_keys(func_opts), options)

      :not_found ->
        case resolve_namespace_handler(name, options) do
          {:ok, module, local_name} ->
            module.format(local_name, value, stringify_option_keys(func_opts), options)

          :not_found ->
            # TR35 resolution error: a function that cannot be resolved
            # is an Unknown Function error, not a pass-through format of
            # the operand.
            {:error, {:unknown_function, ":" <> name}}
        end
    end
  end

  defp format_number_as_unit(_number, nil, _func_opts, _options) do
    {:error, "the :unit function requires a `unit` option"}
  end

  defp format_number_as_unit(number, unit_name, func_opts, options) do
    with {:ok, unit} <- Localize.Unit.new(number, unit_name) do
      format_unit(unit, func_opts, options)
    end
  end

  defp format_unit(unit, func_opts, options) do
    localize_options = resolve_locale_options(options)

    with {:ok, unit_options} <- map_unit_options(localize_options, func_opts) do
      Localize.Unit.to_string(unit, unit_options)
    end
  end

  defp test_decimal_places(func_opts) do
    case func_opts[:decimalPlaces] do
      nil ->
        {:ok, 0}

      value when value in [0, 1] ->
        {:ok, value}

      value ->
        {:error,
         "the decimalPlaces option of the :test functions must be 0 or 1, got #{inspect(value)}"}
    end
  end

  defp test_fails(func_opts) do
    case func_opts[:fails] do
      nil ->
        {:ok, "never"}

      value when value in ["never", "select", "format", "always"] ->
        {:ok, value}

      value ->
        {:error,
         "the fails option of the :test functions must be one of never, select, format or always, got #{inspect(value)}"}
    end
  end

  # The suite's README: a minus sign for a number below zero, then its
  # magnitude truncated to the decimal places asked for.
  defp test_format_number(number, decimal_places) do
    %Decimal{coef: coef} = decimal = to_decimal(number)
    truncated = Localize.Utils.Decimal.round(decimal, decimal_places, :down)

    if is_integer(coef) and truncated.exp == -decimal_places do
      sign =
        if decimal.sign == -1 and coef != 0 do
          "-"
        else
          ""
        end

      {:ok, sign <> Decimal.to_string(Decimal.abs(truncated), :normal)}
    else
      {:error, "the :test functions cannot format #{inspect(number)}"}
    end
  end

  # A float as the decimal it is written as, so 0.29 is twenty-nine
  # hundredths and arithmetic on it is exact.
  defp to_decimal(%Decimal{} = number) do
    number
  end

  defp to_decimal(number) when is_integer(number) do
    Decimal.new(number)
  end

  defp to_decimal(number) when is_float(number) do
    Localize.Utils.Float.to_decimal(number)
  end

  # Formats a resolved numeric value honouring the MF2 `signDisplay`
  # option (auto | always | exceptZero | negative | never) by mapping
  # it to the `:sign_display` option of `Localize.Number.to_string/2`.
  # All sign handling — pattern selection, plus-sign placement, zero
  # and NaN semantics — is done by the number formatter, never here.
  # The number a numeric function formats, and the options it formats it
  # with. Selection takes its plural operand from the same pair, so the two
  # cannot disagree about the digits displayed.
  defp prepare_number(name, value, func_opts, options) do
    with {:ok, number} <- ensure_number(value),
         {:ok, number} <- adjust_number(name, number, func_opts),
         {:ok, options_struct} <- numeric_options(name, options, func_opts) do
      {:ok, number, options_struct}
    end
  end

  # The whole part, and an offset number, are found in decimal arithmetic,
  # so an integer, a float and a `Decimal` of one value give one result.
  defp adjust_number("integer", number, _func_opts) when is_integer(number) do
    {:ok, number}
  end

  defp adjust_number("integer", number, _func_opts)
       when is_float(number) and abs(number) < @exact_float_integer do
    {:ok, trunc(number)}
  end

  defp adjust_number("integer", number, _func_opts) do
    whole =
      number
      |> to_decimal()
      |> whole_part()

    {:ok, whole}
  end

  defp adjust_number("offset", number, func_opts) do
    with {:ok, adjustment} <- offset_adjustment(func_opts) do
      {:ok, apply_offset(number, adjustment)}
    end
  end

  defp adjust_number(_name, number, _func_opts) do
    {:ok, number}
  end

  defp numeric_options("percent", options, func_opts) do
    build_number_options(options, func_opts, format: :percent)
  end

  defp numeric_options(_name, options, func_opts) do
    build_number_options(options, func_opts)
  end

  defp format_number_result(number, options_struct, func_opts) do
    with {:ok, sign_display} <- sign_display_option(func_opts) do
      Localize.Number.to_string(number, %{options_struct | sign_display: sign_display})
    end
  end

  defp sign_display_option(func_opts) do
    case func_opts[:signDisplay] do
      nil ->
        {:ok, nil}

      value when is_map_key(@mf2_sign_displays, value) ->
        {:ok, Map.fetch!(@mf2_sign_displays, value)}

      value ->
        {:error,
         "the signDisplay option must be one of auto, always, exceptZero, negative " <>
           "or never, got #{inspect(value)}"}
    end
  end

  # TR35 MF2 `minimumIntegerDigits` is a digit size option with a
  # default of 1. Zero is rejected: the underlying ECMA-402 range is
  # 1..21 and a zero minimum would let the integer part vanish.
  defp minimum_integer_digits_option(func_opts) do
    case digit_size_option(func_opts, :minimumIntegerDigits) do
      {:ok, nil} ->
        {:ok, nil}

      {:ok, value} when value >= 1 ->
        {:ok, value}

      {:ok, value} ->
        {:error, "the minimumIntegerDigits option must be a positive integer, got #{value}"}

      error ->
        error
    end
  end

  # TR35 MF2 `minimumSignificantDigits` / `maximumSignificantDigits`
  # are digit size options; the ECMA-402 range they map onto is 1..21,
  # so an explicit zero is a bad option value.
  defp significant_digits_option(func_opts, key) do
    case digit_size_option(func_opts, key) do
      {:ok, 0} -> {:error, "the #{key} option must be a positive integer, got 0"}
      other -> other
    end
  end

  defp trailing_zero_display_option(func_opts) do
    case func_opts[:trailingZeroDisplay] do
      nil ->
        {:ok, nil}

      value when is_map_key(@mf2_trailing_zero_displays, value) ->
        {:ok, Map.fetch!(@mf2_trailing_zero_displays, value)}

      value ->
        {:error,
         "the trailingZeroDisplay option must be auto or stripIfInteger, got #{inspect(value)}"}
    end
  end

  defp rounding_priority_option(func_opts) do
    case func_opts[:roundingPriority] do
      nil ->
        {:ok, nil}

      value when is_map_key(@mf2_rounding_priorities, value) ->
        {:ok, Map.fetch!(@mf2_rounding_priorities, value)}

      value ->
        {:error,
         "the roundingPriority option must be one of auto, morePrecision or lessPrecision, " <>
           "got #{inspect(value)}"}
    end
  end

  # A custom function or a namespace handler is third-party code, so it
  # receives option names as strings — the documented contract — even
  # though the built-in clauses read them as atoms.
  defp stringify_option_keys(func_opts) do
    Map.new(func_opts, fn {key, value} -> {to_string(key), value} end)
  end

  defp resolve_namespace_handler(name, options) do
    case String.split(name, ":", parts: 2) do
      [namespace, local_name]
      when namespace not in ["i", "u", "localize"] and local_name != "" ->
        case lookup_namespace(namespace, options) do
          {:ok, module} -> {:ok, module, local_name}
          :not_found -> :not_found
        end

      _other ->
        :not_found
    end
  end

  # Per-call `:namespaces` handlers take precedence over the
  # application-level `:mf2_namespaces` config, mirroring the custom
  # function registry.
  defp lookup_namespace(namespace, options) do
    per_call = Keyword.get(options, :namespaces, %{})

    case Map.get(per_call, namespace) do
      nil ->
        app_namespaces = Application.get_env(:localize, :mf2_namespaces, %{})

        case Map.get(app_namespaces, namespace) do
          nil -> :not_found
          module -> {:ok, module}
        end

      module ->
        {:ok, module}
    end
  end

  defp resolve_custom_function(name, options) do
    per_call = Keyword.get(options, :functions, %{})

    case Map.get(per_call, name) do
      nil ->
        app_functions = Application.get_env(:localize, :mf2_functions, %{})

        case Map.get(app_functions, name) do
          nil -> :not_found
          module -> {:ok, module}
        end

      module ->
        {:ok, module}
    end
  end

  # ── Match evaluation ───────────────────────────────────────────

  # MF2 match evaluation: per-selector formatted/original/function
  # fallbacks plus each variant-formatting outcome.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  defp evaluate_match(selectors, variants, bindings, options, bound, selector_meta) do
    {selector_info, unbound_selectors} =
      resolve_selector_info(selectors, variants, bindings, selector_meta, options)

    selector_names = for info <- selector_info, not info.unbound, do: info.name

    with :ok <- selectable_selectors(selector_info) do
      evaluate_matched_variant(
        selector_info,
        variants,
        bindings,
        options,
        {bound, selector_names, unbound_selectors}
      )
    end
  end

  defp evaluate_matched_variant(selector_info, variants, bindings, options, names) do
    {bound, selector_names, unbound_selectors} = names

    case find_best_variant(selector_info, variants) do
      {:ok, {:variant, _keys, {:quoted_pattern, parts}}} ->
        case format_pattern(parts, bindings, options) do
          {:ok, iolist, more_bound, unbound} ->
            match_result(
              iolist,
              bound ++ selector_names ++ more_bound,
              unbound ++ unbound_selectors
            )

          {:error, iolist, more_bound, unbound} ->
            {:error, iolist, Enum.uniq(bound ++ selector_names ++ more_bound),
             Enum.uniq(unbound ++ unbound_selectors)}

          {:format_error, _} = err ->
            err
        end

      :error ->
        {:error, [], Enum.uniq(bound ++ selector_names),
         ["no matching variant" | unbound_selectors]}
    end
  end

  # TR35's SelectorsCompare: of two variants that match, the first selector
  # whose keys differ in rank decides, and source order decides a tie.
  # Comparing lists of ranks does the same.
  defp find_best_variant(selector_info, variants) do
    matching =
      Enum.filter(variants, fn {:variant, keys, _pattern} ->
        match_keys?(selector_info, keys)
      end)

    case matching do
      [] -> :error
      [_ | _] -> {:ok, Enum.min_by(matching, &variant_rank(selector_info, &1))}
    end
  end

  defp variant_rank(selector_info, {:variant, keys, _pattern}) do
    selector_info
    |> Enum.zip(keys)
    |> Enum.map(fn {info, key} -> key_rank(info, key) end)
  end

  # TR35's BetterThan, 0 the best: a number key is better than a plural
  # category, any key is better than the catch-all, and the WG
  # `:test:select` prefers `1.0` to `1`.
  defp key_rank(_info, :catchall) do
    2
  end

  defp key_rank(%{func: {:function, name, _options}}, key) when name in @numeric_selectors do
    if key_literal(key) in @plural_categories do
      1
    else
      0
    end
  end

  defp key_rank(%{func: {:function, name, _options}}, key) when name in @test_functions do
    if key_literal(key) == "1.0" do
      0
    else
      1
    end
  end

  defp key_rank(_info, _key) do
    0
  end

  defp key_literal({:literal, value}) do
    value
  end

  defp key_literal({:number_literal, value}) do
    value
  end

  defp key_literal(:catchall) do
    "*"
  end

  defp match_keys?(selector_info, keys) do
    if length(selector_info) != length(keys) do
      false
    else
      Enum.zip(selector_info, keys)
      |> Enum.all?(fn
        {_info, :catchall} -> true
        {info, key} -> match_selector?(info, key)
      end)
    end
  end

  # WG `:test:select` / `:test:function` selection: the value matches
  # only when it is exactly 1 — key `1` always, key `1.0` only when
  # decimalPlaces=1. Any other value matches only the catch-all.
  defp match_selector?(%{func: {:function, name, options}} = info, key)
       when name in ["test:select", "test:function"] do
    decimal_places = raw_option_value(options, "decimalPlaces")

    cond do
      not numeric_key?(info.value, "1") -> false
      decimal_places == "1" -> key_literal(key) in ["1.0", "1"]
      true -> key_literal(key) == "1"
    end
  end

  # TR35 Number Selection: a key that is a number matches the number itself,
  # and a plural category the category of the number as it is displayed.
  defp match_selector?(%{func: {:function, name, _options}} = info, key)
       when name in @numeric_selectors do
    key = key_literal(key)

    if key in @plural_categories do
      info.category == key
    else
      numeric_key?(info.value, key)
    end
  end

  # TR35 compares a `:string` with a key by code points, so 1.0 is not 1.
  defp match_selector?(%{func: {:function, "string", _options}} = info, key) do
    match_string?(info.value, key_literal(key))
  end

  defp match_selector?(%{value: value}, key) when is_number(value) or is_struct(value, Decimal) do
    numeric_key?(value, key_literal(key))
  end

  defp match_selector?(info, key) do
    match_string?(info.value, key_literal(key))
  end

  # ── Selector helpers ───────────────────────────────────────────

  # The value a selector compares with a key that is a number. TR35 has
  # `:percent` multiply it by 100, which is done on the exponent, as a float
  # multiplication makes 0.07 seven and a bit.
  defp selector_value(value, {:function, name, _options})
       when name in @numeric_selectors or name in @test_functions do
    case ensure_number(value) do
      {:ok, number} when name == "percent" -> hundredfold(to_decimal(number))
      {:ok, number} -> number
      {:error, _not_a_number} -> value
    end
  end

  defp selector_value(value, _func) do
    value
  end

  defp hundredfold(%Decimal{coef: coef, exp: exp} = number) when is_integer(coef) do
    %{number | exp: exp + 2}
  end

  defp hundredfold(number) do
    number
  end

  defp projected_selector(name, value, func_options, options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    projection =
      with {:ok, func_opts} <- resolve_func_options(func_options, options) do
        inflection_selection(name, value, func_opts, locale)
      end

    case projection do
      {:ok, projected} -> Localize.Inflection.SpeakableString.print(projected)
      {:error, _no_projection} -> ""
    end
  end

  defp inflection_selection("i:inflect", value, func_opts, locale) do
    inflect_projection(value, func_opts, locale, :select)
  end

  defp inflection_selection("i:pronoun", value, func_opts, locale) do
    pronoun_projection(value, func_opts, locale)
  end

  # The MF2 `:offset` function requires exactly one of the `add` or
  # `subtract` options, each a digit size option (a non-negative
  # integer). See "The `:offset` function" in tr35-messageFormat.md.

  defp offset_adjustment(%{add: add, subtract: subtract})
       when not is_nil(add) and not is_nil(subtract) do
    {:error,
     "the :offset function requires exactly one of `add` or `subtract` " <>
       "as a non-negative integer, got add=#{inspect(add)} subtract=#{inspect(subtract)}"}
  end

  defp offset_adjustment(func_opts) do
    with {:ok, add} <- digit_size_option(func_opts, :add),
         {:ok, subtract} <- digit_size_option(func_opts, :subtract) do
      if is_nil(add) and is_nil(subtract) do
        {:error, "the :offset function requires one of the `add` or `subtract` options"}
      else
        {:ok, (add || 0) - (subtract || 0)}
      end
    end
  end

  defp apply_offset(number, adjustment) when is_integer(number) do
    number + adjustment
  end

  defp apply_offset(number, adjustment) do
    number
    |> to_decimal()
    |> offset_number(adjustment)
  end

  @doc false
  # A `Decimal` with an integer added, exactly, as an integer when it is
  # one: the value `:offset` resolves to.
  @spec offset_number(Decimal.t(), integer()) :: integer() | Decimal.t()
  def offset_number(number, adjustment) do
    number
    |> add_integer(adjustment)
    |> whole_number()
  end

  @doc false
  # The whole part of a `Decimal`, toward zero, as an integer when it can
  # be written out: the value `:integer` resolves to.
  @spec whole_part(Decimal.t()) :: integer() | Decimal.t()
  def whole_part(number) do
    number
    |> Localize.Utils.Decimal.round(0, :down)
    |> whole_number()
  end

  # `Decimal.add/2` rounds to the context's precision; this does not.
  defp add_integer(%Decimal{sign: sign, coef: coef, exp: exp}, integer)
       when is_integer(coef) and exp in -@largest_exponent..@largest_exponent do
    scale = min(exp, 0)
    sum = sign * coef * Integer.pow(10, exp - scale) + integer * Integer.pow(10, -scale)
    signed_decimal(sum, scale)
  end

  # An infinity, a NaN, or a number so large that the integer is far below
  # its last digit. One as far below the integer is cut to fit.
  defp add_integer(%Decimal{coef: coef, exp: exp} = number, integer)
       when is_integer(coef) and exp < 0 do
    number
    |> Localize.Utils.Decimal.round(@largest_exponent, :half_even)
    |> add_integer(integer)
  end

  defp add_integer(number, _integer) do
    number
  end

  defp signed_decimal(coefficient, exponent) when coefficient < 0 do
    Decimal.new(-1, -coefficient, exponent)
  end

  defp signed_decimal(coefficient, exponent) do
    Decimal.new(1, coefficient, exponent)
  end

  # A `Decimal` with no fraction as an integer. One too long to write out
  # stays as it is, as do an infinity and a NaN.
  defp whole_number(%Decimal{coef: coef} = number) when is_integer(coef) do
    %Decimal{sign: sign, coef: coef, exp: exp} = reduced = Localize.Utils.Decimal.reduce(number)

    if exp in 0..@largest_exponent do
      sign * coef * Integer.pow(10, exp)
    else
      reduced
    end
  end

  defp whole_number(number) do
    number
  end

  # ── Plural category resolution ────────────────────────────────

  defp plural_match_type(func_options) do
    case raw_option_value(func_options, "select") do
      "exact" -> :exact
      "ordinal" -> :ordinal
      _plural -> :cardinal
    end
  end

  # MF2 rule selection applies the plural rules to the operand "as modified
  # by function options" (tr35-messageFormat.md, Rule Selection), and TR35
  # takes the plural operands from the digits displayed, so a numeric
  # declaration selects by the number as it formats: under
  # `minimumFractionDigits=1` Russian 2 is "2,0" and `other`, not `few`, and
  # 100.0 is "100" and `many`. The value is already adjusted, so only the
  # options are read here.
  defp selector_category(value, {:function, name, func_options}, options)
       when name in @numeric_selectors do
    plural_type = plural_match_type(func_options)

    if plural_type == :exact do
      nil
    else
      displayed_category(value, {:function, name, func_options}, plural_type, options)
    end
  end

  defp selector_category(_value, _func, _options) do
    nil
  end

  # The options and the number are ones the declaration has formatted with,
  # so an error has already been reported.
  defp displayed_category(value, {:function, name, func_options}, plural_type, options) do
    prepared =
      with {:ok, func_opts} <- resolve_func_options(func_options, options),
           {:ok, number} <- ensure_number(value),
           {:ok, number_options} <- numeric_options(name, options, func_opts) do
        {:ok, Localize.Number.source_number(number, number_options)}
      end

    case prepared do
      {:ok, number} -> plural_category(number, plural_type, options)
      _error -> nil
    end
  end

  defp plural_category(number, plural_type, options) do
    locale = Keyword.get(options, :locale) || Localize.get_locale()

    plural_options =
      [locale: locale, type: plural_type]
      |> maybe_add_backend(options)

    case Localize.Number.PluralRule.plural_type(number, plural_options) do
      category when is_atom(category) -> Atom.to_string(category)
      _no_category -> nil
    end
  end

  # ── Value comparison ───────────────────────────────────────────

  # A key that is a number matches a number of the same value, whatever the
  # type that holds it. Both are compared as exact decimals: as floats,
  # 0.1 matches a key it does not equal.
  defp numeric_key?(value, key)
       when is_integer(value) or (is_float(value) and abs(value) < @exact_float_integer) do
    case Integer.parse(key) do
      {integer, ""} -> integer == value and number_literal?(key)
      _not_an_integer -> equal_decimal?(to_decimal(value), key)
    end
  end

  defp numeric_key?(value, key) when is_float(value) do
    equal_decimal?(Localize.Utils.Float.to_decimal(value), key)
  end

  defp numeric_key?(%Decimal{} = value, key) do
    equal_decimal?(value, key)
  end

  defp numeric_key?(_not_a_number, _key) do
    false
  end

  defp equal_decimal?(%Decimal{coef: coef} = value, key) when is_integer(coef) do
    case parse_decimal_literal(key) do
      {:ok, key} -> same_value?(value, key)
      :error -> false
    end
  end

  defp equal_decimal?(_infinity_or_nan, _key) do
    false
  end

  @doc false
  # Whether two finite `Decimal`s are the same number, whatever digits and
  # exponent each is written with.
  @spec same_value?(Decimal.t(), Decimal.t()) :: boolean()
  def same_value?(left, right) do
    canonical(left) == canonical(right)
  end

  # Equal numbers have equal canonical forms, found without expanding an
  # exponent. Zero has no sign here.
  defp canonical(number) do
    case Localize.Utils.Decimal.reduce(number) do
      %Decimal{coef: 0} -> 0
      %Decimal{sign: sign, coef: coef, exp: exp} -> {sign * coef, exp}
    end
  end

  # TR35 Part 9 compares a key and a selector's string value in Unicode
  # Normalization Form C (NormalizeKey, and selection with `:string`),
  # while the parser keeps each literal's own code points.
  # A value with no string form matches no key.
  defp match_string?(value, key) do
    case to_string_value(value) do
      {:ok, string} -> nfc(string) == nfc(key)
      {:error, _no_string_form} -> false
    end
  end

  defp nfc(string) do
    :unicode.characters_to_nfc_binary(string)
  end

  # ── Number option mapping ──────────────────────────────────────

  alias Localize.Number.Format.Options, as: NumberOptions
  alias Localize.Utils.Helpers

  defp build_number_options(options, func_opts, overrides \\ []) do
    with {:ok, locale} <- resolve_locale(options),
         {:ok, number_system} <- resolve_number_system(locale, func_opts),
         {:ok, symbols} <- number_symbols_with_fallback(locale, number_system),
         {:ok, min_fd} <- digit_size_option(func_opts, :minimumFractionDigits),
         {:ok, max_fd} <- digit_size_option(func_opts, :maximumFractionDigits),
         {:ok, min_sd} <- significant_digits_option(func_opts, :minimumSignificantDigits),
         {:ok, max_sd} <- significant_digits_option(func_opts, :maximumSignificantDigits),
         {:ok, min_id} <- minimum_integer_digits_option(func_opts),
         {:ok, trailing_zero} <- trailing_zero_display_option(func_opts),
         {:ok, rounding_priority} <- rounding_priority_option(func_opts) do
      use_grouping = Map.get(func_opts, :useGrouping)

      {format, minimum_grouping_digits} =
        resolve_format_and_grouping(use_grouping, overrides)

      pattern = Keyword.get(overrides, :pattern, :positive)

      raw_format = Keyword.get(overrides, :format, format)

      # An algorithmic numbering system (`hans`, `roman`, …) defines no
      # decimal patterns — plain `:number`/`:integer` formatting uses the
      # system's RBNF rules, as `Localize.Number.to_string/2` does and
      # TR35 has it. Grouping options don't apply to rule-based output. Explicit
      # format overrides (`:percent`) degrade to the default system's
      # pattern, as in `Localize.Number.Format.Options.resolve_format/3`.
      resolved_format =
        if Keyword.get(overrides, :format) == nil and algorithmic_system?(number_system) do
          :standard
        else
          resolve_number_format(raw_format, locale, number_system)
        end

      options_struct =
        struct!(NumberOptions,
          locale: locale,
          number_system: number_system,
          format: resolved_format,
          symbols: symbols,
          rounding_mode: :half_even,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd,
          minimum_integer_digits: min_id,
          min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          trailing_zero_display: trailing_zero,
          rounding_priority: rounding_priority,
          minimum_grouping_digits: minimum_grouping_digits,
          pattern: pattern,
          currency: Keyword.get(overrides, :currency),
          currency_symbol: Keyword.get(overrides, :currency_symbol),
          currency_digits: :accounting
        )

      {:ok, options_struct}
    end
  end

  defp algorithmic_system?(system_name) do
    Map.has_key?(Localize.Number.System.algorithmic_systems(), system_name)
  end

  defp resolve_number_format(format, _locale, _number_system) when is_binary(format) do
    format
  end

  defp resolve_number_format(format_atom, locale, number_system) when is_atom(format_atom) do
    case formats_with_fallback(locale, number_system) do
      {:ok, formats} ->
        case Map.get(formats, format_atom) do
          nil -> "#,##0.###"
          resolved -> resolved
        end

      _ ->
        "#,##0.###"
    end
  end

  # The MF2 `numberingSystem` option may name a system the locale carries
  # no symbol or format data for (any CLDR system is honoured, as
  # ECMA-402's `numberingSystem` is, from whose options TR35 has
  # `:number`'s derived). `Symbol.number_symbols_for/2` and `Format.formats_for/2`
  # fall back to the locale's default-system data themselves — digit
  # transliteration still uses the requested system.
  defp number_symbols_with_fallback(locale, number_system) do
    Localize.Number.Symbol.number_symbols_for(locale, number_system)
  end

  defp formats_with_fallback(locale, number_system) do
    Localize.Number.Format.formats_for(locale, number_system)
  end

  defp build_currency_options(options, func_opts) do
    currency_code = func_opts[:currency]
    currency_sign = func_opts[:currencySign]

    format =
      case currency_sign do
        "accounting" -> :accounting
        _ -> :currency
      end

    currency_symbol =
      case func_opts[:currencyDisplay] do
        "narrowSymbol" -> :narrow
        "code" -> :iso
        _ -> nil
      end

    with {:ok, locale} <- resolve_locale(options),
         {:ok, number_system} <- resolve_number_system(locale, func_opts),
         {:ok, symbols} <- number_symbols_with_fallback(locale, number_system),
         {:ok, format_string} <- resolve_currency_format(locale, number_system, format),
         {:ok, currency_struct} <- resolve_currency_struct(currency_code, locale),
         {:ok, min_fd} <- digit_size_option(func_opts, :minimumFractionDigits),
         {:ok, max_fd} <- digit_size_option(func_opts, :maximumFractionDigits),
         {:ok, min_sd} <- significant_digits_option(func_opts, :minimumSignificantDigits),
         {:ok, max_sd} <- significant_digits_option(func_opts, :maximumSignificantDigits),
         {:ok, min_id} <- minimum_integer_digits_option(func_opts),
         {:ok, trailing_zero} <- trailing_zero_display_option(func_opts),
         {:ok, rounding_priority} <- rounding_priority_option(func_opts) do
      actual_symbol = resolve_currency_symbol(currency_struct, currency_symbol)

      # Default fractional digits from currency when not explicitly set
      default_fd = currency_struct.digits

      fractional_digits =
        if is_nil(min_fd) and is_nil(max_fd) do
          default_fd
        else
          nil
        end

      options_struct =
        struct!(NumberOptions,
          locale: locale,
          number_system: number_system,
          format: format_string,
          symbols: Localize.Number.Symbol.for_currency(symbols, currency_struct),
          rounding_mode: :half_even,
          fractional_digits: fractional_digits,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd,
          minimum_integer_digits: min_id,
          min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          trailing_zero_display: trailing_zero,
          rounding_priority: rounding_priority,
          minimum_grouping_digits: nil,
          pattern: :positive,
          currency: currency_struct,
          currency_symbol: actual_symbol,
          currency_spacing: resolve_currency_spacing(locale, number_system),
          currency_digits: :accounting
        )

      {:ok, options_struct}
    end
  end

  defp resolve_locale(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    Localize.validate_locale(locale)
  end

  defp resolve_number_system(locale, func_opts) do
    case Map.get(func_opts, :numberingSystem) do
      nil ->
        Localize.Number.System.number_system_from_locale(locale)

      system when is_binary(system) or is_atom(system) ->
        # `system_name_from/2` accepts strings or atoms and validates
        # against the full numbering system table. We deliberately
        # avoid `String.to_existing_atom/1` here because the atom
        # may not yet have been created on this BEAM instance —
        # numbering system atoms are created lazily when the
        # supplemental data is first read.
        #
        # The MF2 `numberingSystem` option has ECMA-402's semantics:
        # any numbering system in the CLDR inventory is honoured even
        # when the locale does not list it, so `numberingSystem=thai`
        # renders Thai digits in an `en` locale. Genuinely unknown
        # system names are still an error.
        case Localize.Number.System.system_name_from(system, locale) do
          {:ok, _} = ok ->
            ok

          {:error, _exception} ->
            {:error, "unknown numbering system #{inspect(system)}"}
        end
    end
  end

  defp resolve_format_and_grouping(use_grouping, overrides) do
    base_format = Keyword.get(overrides, :format)

    cond do
      # Explicit format override (like :percent)
      base_format != nil and is_atom(base_format) ->
        {base_format, nil}

      # useGrouping=never
      use_grouping == "never" ->
        {"##0.###", nil}

      # useGrouping=min2
      use_grouping == "min2" ->
        {:standard, 2}

      # Default
      true ->
        {:standard, nil}
    end
  end

  defp resolve_currency_format(locale, number_system, format_atom) do
    with {:ok, formats} <- formats_with_fallback(locale, number_system) do
      case Map.get(formats, format_atom) do
        nil -> {:ok, Map.get(formats, :currency) || "¤#,##0.00"}
        format -> {:ok, format}
      end
    end
  end

  defp resolve_currency_struct(nil, _locale) do
    {:error, "currency option is required for :currency format"}
  end

  defp resolve_currency_struct(currency_code, locale) when is_binary(currency_code) do
    with {:ok, code} <- Localize.Currency.validate_currency(currency_code) do
      locale_id =
        case locale do
          %Localize.LanguageTag{matched_locale_id: id} when not is_nil(id) -> id
          _ -> :en
        end

      # Like the number formatter, use the parent locale's data for a
      # currency this locale does not name.
      Localize.Currency.currency_for_code(code, locale: locale_id, fallback: true)
    end
  end

  defp resolve_currency_struct(currency_code, locale) when is_atom(currency_code) do
    resolve_currency_struct(Atom.to_string(currency_code), locale)
  end

  @dialyzer {:nowarn_function, resolve_currency_symbol: 2}
  defp resolve_currency_symbol(currency_struct, nil) do
    currency_struct.symbol
  end

  defp resolve_currency_symbol(currency_struct, :narrow) do
    currency_struct.narrow_symbol || currency_struct.symbol
  end

  defp resolve_currency_symbol(currency_struct, :iso) do
    to_string(currency_struct.code)
  end

  defp resolve_currency_spacing(locale, number_system) do
    case Localize.Number.Format.currency_spacing(locale, number_system) do
      {:error, _} ->
        case Localize.Number.System.number_system_from_locale(locale) do
          {:ok, default_system} when default_system != number_system ->
            Localize.Number.Format.currency_spacing(locale, default_system)

          _ ->
            nil
        end

      spacing ->
        spacing
    end
  end

  # ── Date/time option mapping ───────────────────────────────────

  defp format_date_time("date", operand, format_options) do
    Localize.Date.to_string(to_date(operand), format_options)
  end

  defp format_date_time("time", operand, format_options) do
    Localize.Time.to_string(operand, format_options)
  end

  defp format_date_time("datetime", operand, format_options) do
    Localize.DateTime.to_string(operand, format_options)
  end

  defp to_date(%NaiveDateTime{} = datetime) do
    NaiveDateTime.to_date(datetime)
  end

  defp to_date(%DateTime{} = datetime) do
    DateTime.to_date(datetime)
  end

  defp to_date(date) do
    date
  end

  # TR35 §Date and Time Override Options. `input` keeps the operand's own
  # zone, which a floating value lacks; `UTC` or an IANA zone converts a
  # zoned value into that zone and places a floating one in it. A date or a
  # time alone has no instant to convert. A conversion the time zone
  # database cannot make is a Bad Option error.
  defp convert_time_zone(operand, nil) do
    {:ok, operand}
  end

  defp convert_time_zone(%DateTime{} = operand, "input") do
    {:ok, operand}
  end

  defp convert_time_zone(operand, "input") do
    {:error,
     "the timeZone option input needs an operand with a time zone or offset, " <>
       "got #{inspect(operand)}"}
  end

  defp convert_time_zone(operand, "UTC") do
    convert_time_zone(operand, "Etc/UTC")
  end

  defp convert_time_zone(%DateTime{} = operand, zone) when is_binary(zone) do
    case DateTime.shift_zone(utc_instant(operand), zone) do
      {:ok, datetime} -> {:ok, datetime}
      {:error, reason} -> {:error, time_zone_error(zone, reason)}
    end
  end

  defp convert_time_zone(%NaiveDateTime{} = operand, zone) when is_binary(zone) do
    place_in_time_zone(operand, zone)
  end

  defp convert_time_zone(operand, zone) when is_binary(zone) do
    {:ok, operand}
  end

  defp convert_time_zone(_operand, zone) do
    {:error, "the timeZone option must be a time zone identifier, got #{inspect(zone)}"}
  end

  # A floating time placed in a zone. An ambiguous wall time takes the
  # earlier of its instants, and one a transition skips is read with the
  # offset before it, so 02:30 on a spring-forward night is 03:30:
  # Temporal's `compatible` disambiguation.
  defp place_in_time_zone(naive_datetime, zone) do
    case DateTime.from_naive(naive_datetime, zone) do
      {:ok, datetime} ->
        {:ok, datetime}

      {:ambiguous, earlier, _later} ->
        {:ok, earlier}

      {:gap, just_before, _just_after} ->
        skipped = NaiveDateTime.diff(naive_datetime, DateTime.to_naive(just_before), :microsecond)
        {:ok, DateTime.add(just_before, skipped, :microsecond)}

      {:error, reason} ->
        {:error, time_zone_error(zone, reason)}
    end
  end

  defp time_zone_error(zone, reason) do
    "cannot convert to the time zone #{inspect(zone)}: #{inspect(reason)}"
  end

  # A fixed offset such as an ISO 8601 `-05:00` was carried under the
  # `Etc/UTC` identifier with its own offset, and a caller may still give
  # one so, which `DateTime.shift_zone/2` takes for UTC already and returns
  # unchanged. A conversion starts from its instant in UTC instead. A fixed
  # offset whose zone is the offset itself, as Localize reads one now, is
  # converted as it is.
  defp utc_instant(%DateTime{time_zone: "Etc/UTC", utc_offset: utc, std_offset: std} = datetime)
       when is_integer(utc) and is_integer(std) and utc + std != 0 do
    DateTime.add(%{datetime | utc_offset: 0, std_offset: 0, zone_abbr: "UTC"}, -(utc + std))
  end

  defp utc_instant(datetime) do
    datetime
  end

  # TR35 names a calendar by its Unicode identifier (`hebrew`,
  # `islamic-umalqura`), and the option overrides the calendar the locale's
  # `-u-ca-` names, so the identifier is put on the message's locale and the
  # value is written in that calendar when it is formatted. The calendars
  # themselves come from the library that supplies them, which answers for
  # its own family: Localize names none of them.
  defp put_locale_calendar(options, nil) do
    {:ok, options}
  end

  defp put_locale_calendar(options, identifier) when is_binary(identifier) do
    # The `-u-` parser canonicalizes the identifier and its aliases, so
    # `gregory` is `:gregorian` and `islamic-umalqura` `:islamic_umalqura`.
    case Localize.LanguageTag.U.parse("ca-" <> identifier) do
      {:ok, %Localize.LanguageTag.U{ca: calendar_type}} when not is_nil(calendar_type) ->
        {:ok, Keyword.put(options, :locale, locale_with_calendar(options, calendar_type))}

      _no_calendar ->
        bad_calendar_option(identifier)
    end
  end

  defp put_locale_calendar(_options, identifier) do
    bad_calendar_option(identifier)
  end

  defp bad_calendar_option(identifier) do
    {:error,
     "the calendar option must be a Unicode calendar identifier, got #{inspect(identifier)}"}
  end

  defp locale_with_calendar(options, calendar_type) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    # The formatter resolves the locale itself and reports what is wrong
    # with it, so one it cannot use is passed on as it was given.
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> tag_with_calendar(language_tag, calendar_type, locale)
      {:error, _exception} -> locale
    end
  end

  defp tag_with_calendar(language_tag, calendar_type, locale) do
    case Localize.LanguageTag.put_locale_keyword(language_tag, :ca, calendar_type) do
      {:ok, with_calendar} -> with_calendar
      {:error, _exception} -> locale
    end
  end

  # `hour12` asks for a 12- or 24-hour clock in the locale's own style,
  # TR35's Clock12 and Clock24.
  defp hour_cycle_option(nil) do
    {:ok, nil}
  end

  defp hour_cycle_option(value) when value in [true, "true"] do
    {:ok, :clock12}
  end

  defp hour_cycle_option(value) when value in [false, "false"] do
    {:ok, :clock24}
  end

  defp hour_cycle_option(value) do
    {:error, "the hour12 option must be true or false, got #{inspect(value)}"}
  end

  defp date_time_format(name, func_opts, hour_cycle, options) do
    localize_options = resolve_locale_options(options)

    if standard_format_options?(func_opts) do
      standard_format(name, func_opts, hour_cycle, localize_options)
    else
      with {:ok, skeleton} <- semantic_skeleton(name, func_opts, hour_cycle) do
        {:ok, Keyword.put(localize_options, :format, skeleton)}
      end
    end
  end

  defp standard_format_options?(func_opts) do
    Enum.any?([:style, :dateStyle, :timeStyle], &Map.has_key?(func_opts, &1)) or
      Enum.any?([:length, :dateLength], &(Map.get(func_opts, &1) == "full")) or
      Enum.any?(
        [:precision, :timePrecision],
        &(Map.get(func_opts, &1) in @standard_format_styles)
      )
  end

  defp semantic_skeleton("date", func_opts, _hour_cycle) do
    with {:ok, fields} <-
           mf2_option(func_opts, :fields, "date", @mf2_date_fields, "year-month-day"),
         {:ok, length} <- mf2_option(func_opts, :length, "date", @mf2_date_lengths, "medium") do
      Localize.DateTime.SemanticSkeleton.new(fields, length: length)
    end
  end

  defp semantic_skeleton("time", func_opts, hour_cycle) do
    with {:ok, precision} <-
           mf2_option(func_opts, :precision, "time", @mf2_time_precisions, "minute"),
         {:ok, zone_length} <-
           mf2_option(func_opts, :timeZoneStyle, "time", @mf2_time_zone_styles, nil) do
      time_skeleton([:time], precision, zone_length, hour_cycle, [])
    end
  end

  defp semantic_skeleton("datetime", func_opts, hour_cycle) do
    with {:ok, fields} <-
           mf2_option(func_opts, :dateFields, "datetime", @mf2_date_fields, "year-month-day"),
         {:ok, length} <-
           mf2_option(func_opts, :dateLength, "datetime", @mf2_date_lengths, "medium"),
         {:ok, precision} <-
           mf2_option(func_opts, :timePrecision, "datetime", @mf2_time_precisions, "minute"),
         {:ok, zone_length} <-
           mf2_option(func_opts, :timeZoneStyle, "datetime", @mf2_time_zone_styles, nil) do
      time_skeleton(fields ++ [:time], precision, zone_length, hour_cycle, length: length)
    end
  end

  # A zone is shown only when `timeZoneStyle` asks for one, as the specific
  # zone name in the form it names: `zzzz` long, `z` short. TR35 makes an
  # option given without its field an error, so the zone's form goes with
  # the zone.
  defp time_skeleton(fields, precision, zone_length, hour_cycle, options) do
    {fields, zone_options} =
      if zone_length do
        {fields ++ [:zone], [zone_length: zone_length]}
      else
        {fields, []}
      end

    options =
      [time_precision: precision, hour_cycle: hour_cycle || :auto] ++ zone_options ++ options

    Localize.DateTime.SemanticSkeleton.new(fields, options)
  end

  # An MF2 option's value from its table, its default when it is absent, and
  # a Bad Option error for any other value.
  defp mf2_option(func_opts, key, function, table, default) do
    case Map.get(func_opts, key, default) do
      nil ->
        {:ok, nil}

      value when is_binary(value) and is_map_key(table, value) ->
        {:ok, Map.get(table, value)}

      value ->
        {:error,
         "the #{key} option of :#{function} must be one of " <>
           "#{Enum.join(Map.keys(table), ", ")}, got #{inspect(value)}"}
    end
  end

  # A standard format takes `hour12` as the locale's `-u-hc-` keyword, which
  # the standard formats honor.
  defp standard_format(name, func_opts, hour_cycle, localize_options) do
    with {:ok, localize_options} <- put_hour_cycle(localize_options, hour_cycle) do
      {:ok, standard_format_options(name, localize_options, func_opts)}
    end
  end

  defp standard_format_options("date", localize_options, func_opts) do
    map_date_options(localize_options, func_opts, :format)
  end

  defp standard_format_options("time", localize_options, func_opts) do
    map_time_options(localize_options, func_opts, :format)
  end

  defp standard_format_options("datetime", localize_options, func_opts) do
    map_datetime_options(localize_options, func_opts)
  end

  defp put_hour_cycle(localize_options, nil) do
    {:ok, localize_options}
  end

  defp put_hour_cycle(localize_options, hour_cycle) do
    with {:ok, language_tag} <- Localize.validate_locale(Keyword.get(localize_options, :locale)),
         {:ok, with_hour_cycle} <-
           Localize.LanguageTag.put_locale_keyword(
             language_tag,
             :hc,
             hour_cycle_keyword(hour_cycle)
           ) do
      {:ok, Keyword.put(localize_options, :locale, with_hour_cycle)}
    end
  end

  defp hour_cycle_keyword(:clock12) do
    :h12
  end

  defp hour_cycle_keyword(_clock24) do
    :h23
  end

  defp map_date_options(localize_opts, func_opts, format_key) do
    style =
      func_opts[:style] || func_opts[:length] || func_opts[:dateStyle] || func_opts[:dateLength]

    if style do
      Keyword.put(localize_opts, format_key, parse_date_style(style))
    else
      localize_opts
    end
  end

  defp map_time_options(localize_opts, func_opts, format_key) do
    style =
      func_opts[:style] || func_opts[:precision] || func_opts[:timeStyle] ||
        func_opts[:timePrecision]

    if style do
      Keyword.put(localize_opts, format_key, parse_time_style(style))
    else
      localize_opts
    end
  end

  defp map_datetime_options(localize_opts, func_opts) do
    if style = func_opts[:style] do
      parsed = parse_date_style(style)
      localize_opts |> Keyword.put(:date_format, parsed) |> Keyword.put(:time_format, parsed)
    else
      localize_opts
      |> map_date_options(func_opts, :date_format)
      |> map_time_options(func_opts, :time_format)
    end
  end

  defp parse_date_style(style) do
    case style do
      "short" -> :short
      "medium" -> :medium
      "long" -> :long
      "full" -> :full
      other -> other
    end
  end

  defp parse_time_style(style) do
    case style do
      "short" -> :short
      "medium" -> :medium
      "long" -> :long
      "full" -> :full
      "second" -> :medium
      "minute" -> :short
      other -> other
    end
  end

  # ── Unit option mapping ────────────────────────────────────────

  defp map_unit_options(localize_opts, func_opts) do
    with {:ok, digit_options} <- unit_digit_options(func_opts) do
      unit_options =
        localize_opts
        |> Keyword.merge(digit_options)
        |> add_unit_display(func_opts[:unitDisplay])
        |> add_unit_grammar(:grammatical_case, localize_option(func_opts, :grammaticalCase))
        |> add_unit_grammar(:grammatical_gender, localize_option(func_opts, :grammaticalGender))
        |> add_unit_inflect(localize_option(func_opts, :inflect))

      {:ok, unit_options}
    end
  end

  # An option left out stays out: the unit may carry a rounding of its own,
  # which any digit option given overrides.
  defp unit_digit_options(func_opts) do
    with {:ok, min_fd} <- digit_size_option(func_opts, :minimumFractionDigits),
         {:ok, max_fd} <- digit_size_option(func_opts, :maximumFractionDigits),
         {:ok, min_sd} <- significant_digits_option(func_opts, :minimumSignificantDigits),
         {:ok, max_sd} <- significant_digits_option(func_opts, :maximumSignificantDigits) do
      digit_options =
        []
        |> put_present(:min_fractional_digits, min_fd)
        |> put_present(:max_fractional_digits, max_fd)
        |> put_present(:min_significant_digits, min_sd)
        |> put_present(:max_significant_digits, max_sd)

      {:ok, digit_options}
    end
  end

  defp add_unit_display(opts, "long") do
    Keyword.put(opts, :format, :long)
  end

  defp add_unit_display(opts, "short") do
    Keyword.put(opts, :format, :short)
  end

  defp add_unit_display(opts, "narrow") do
    Keyword.put(opts, :format, :narrow)
  end

  defp add_unit_display(opts, _other) do
    opts
  end

  # MF2 `grammaticalCase`/`grammaticalGender` values for the `:unit`
  # function, read through `Localize.GrammaticalFeature`'s compiled tables
  # rather than String.to_existing_atom: no atom is made from a message,
  # and the values are the same ones every other grammatical option takes.
  # A value that is not one of them leaves the option unset.
  defp add_unit_grammar(opts, key, value) when is_binary(value) do
    case Localize.GrammaticalFeature.cast(key, value) do
      {:ok, atom} when not is_nil(atom) -> Keyword.put(opts, key, atom)
      _invalid -> opts
    end
  end

  defp add_unit_grammar(opts, _key, _value) do
    opts
  end

  # Localize's own option on a standard function, written in the
  # `localize` namespace, or deprecated, without it, as it shipped.
  defp localize_option(func_opts, :grammaticalCase) do
    Map.get(func_opts, :"localize:grammaticalCase", func_opts[:grammaticalCase])
  end

  defp localize_option(func_opts, :grammaticalGender) do
    Map.get(func_opts, :"localize:grammaticalGender", func_opts[:grammaticalGender])
  end

  defp localize_option(func_opts, :inflect) do
    Map.get(func_opts, :"localize:inflect", func_opts[:inflect])
  end

  # `:safe` inflects only through attested dictionary paths; `:always`
  # also enables suffix-exemplar guessing. Anything else leaves the
  # nominative fallback in place.
  defp add_unit_inflect(opts, "safe") do
    Keyword.put(opts, :inflect, :safe)
  end

  defp add_unit_inflect(opts, "always") do
    Keyword.put(opts, :inflect, :always)
  end

  defp add_unit_inflect(opts, _other) do
    opts
  end

  # ── Inflection options (`i:` functions) ───────────────────────
  #
  # An `i:` function's options are the upstream ones: the function's
  # control options (`withValue`, `withType`, `withStyle`, ...) and,
  # for any other option, a grammatical feature of the locale named by
  # the option (`case=genitive`). An option that is neither is an
  # error, not ignored. Option names arrive as atoms or strings (see
  # `option_key/1`) and are compared as strings, so no atom is made
  # from a message.

  # The grammatical constraints the options give. With `:agree`
  # (`:i:inflect`, `:i:pronoun`) a value that is not one of the
  # feature's values is a word or phrase to agree with, so
  # `number=$object` takes the number of `$object`; with `:direct`
  # (`:i:quantify`, `:i:list`) the value passes to the engine as it is,
  # as upstream does.
  defp inflection_constraints(function, func_opts, control_options, locale, resolution) do
    options =
      for {key, value} <- func_opts,
          name = to_string(key),
          name not in control_options,
          do: {name, value}

    with {:ok, features} <- locale_features(options, locale) do
      context = {function, features, locale, resolution}
      Enum.reduce_while(options, {:ok, %{}}, &put_constraint_value(&1, &2, context))
    end
  end

  # The locale's features by name, loaded only when an option needs
  # them.
  defp locale_features([], _locale) do
    {:ok, %{}}
  end

  defp locale_features(_options, locale) do
    with {:ok, features} <- Localize.Inflection.features(locale) do
      {:ok, Map.new(features, fn {name, definition} -> {Atom.to_string(name), definition} end)}
    end
  end

  defp put_constraint_value({name, value}, {:ok, constraints}, context) do
    case constraint_value(name, value, context) do
      {:ok, nil} -> {:cont, {:ok, constraints}}
      {:ok, constraint} -> {:cont, {:ok, Map.put(constraints, name, constraint)}}
      {:error, _reason} = error -> {:halt, error}
    end
  end

  defp constraint_value(name, value, {function, features, locale, resolution}) do
    case Map.fetch(features, name) do
      {:ok, feature} ->
        feature_value(name, value, feature, {function, locale, resolution})

      :error ->
        {:error,
         "the :i:#{function} function has no option #{name}, which is not a grammatical feature of the locale"}
    end
  end

  # A concept given for agreement (`gender=$p` with a pronoun concept)
  # gives its own value for the feature.
  defp feature_value(name, %module{} = concept, _feature, {_function, _locale, :agree})
       when module in [Localize.Inflection.Concept, Localize.Inflection.PronounConcept] do
    case feature_projection(module.feature_value(concept, name)) do
      nil -> {:ok, nil}
      value -> {:ok, Localize.Inflection.SpeakableString.print(value)}
    end
  end

  defp feature_value(name, value, feature, context) when is_atom(value) and not is_nil(value) do
    feature_value(name, Atom.to_string(value), feature, context)
  end

  defp feature_value(name, value, feature, {_function, locale, resolution})
       when is_binary(value) do
    cond do
      feature.type != :bounded -> {:ok, value}
      value in Enum.map(feature.values, &Atom.to_string/1) -> {:ok, value}
      resolution == :agree -> agreement_value(value, locale, name)
      true -> {:ok, value}
    end
  end

  defp feature_value(name, value, _feature, {function, _locale, _resolution}) do
    {:error, "the :i:#{function} option #{name} requires a string value, got #{inspect(value)}"}
  end

  # The value a word or phrase has for a feature, for an option such as
  # `number=$object`; one it has no value for leaves the feature
  # unconstrained.
  defp agreement_value(phrase, locale, feature) do
    case Localize.Inflection.feature(phrase, locale, feature) do
      {:ok, value} when is_atom(value) and not is_nil(value) -> {:ok, Atom.to_string(value)}
      {:ok, value} -> {:ok, value}
      {:error, _reason} = error -> error
    end
  end

  # `{:ok, value}` for the option `name`, or nil when it is absent.
  defp option_value(func_opts, name) do
    Enum.find_value(func_opts, fn {key, value} ->
      if to_string(key) == name do
        {:ok, value}
      end
    end)
  end

  defp string_option(func_opts, name) do
    case option_value(func_opts, name) do
      nil ->
        {:ok, nil}

      {:ok, value} when is_binary(value) ->
        {:ok, value}

      {:ok, value} when is_atom(value) and not is_nil(value) ->
        {:ok, Atom.to_string(value)}

      {:ok, value} ->
        {:error, "the option #{name} requires a string value, got #{inspect(value)}"}
    end
  end

  # `withValue` is required and numeric: it is both the number joined
  # to the noun and the value the plural category is selected from.
  # Upstream reserves `withStyle` and `withVariant` on `:i:quantify`.
  defp quantify_value(func_opts) do
    reserved? = Enum.any?(["withStyle", "withVariant"], &option_value(func_opts, &1))

    case option_value(func_opts, "withValue") do
      _value when reserved? ->
        {:error, "the :i:quantify options withStyle and withVariant are reserved"}

      nil ->
        {:error, "the :i:quantify function requires a withValue option"}

      {:ok, value} ->
        ensure_number(value)
    end
  end

  # A plain list without `withType`, else an and or an or list, with
  # the separators and constraints the options give.
  defp format_inflection_list(items, func_opts, locale) do
    with {:ok, type} <- string_option(func_opts, "withType"),
         {:ok, concepts} <- list_concepts(items, locale),
         {:ok, list} <- new_concept_list(type, locale, concepts),
         {:ok, list} <- put_list_settings(list, func_opts),
         {:ok, constraints} <-
           inflection_constraints("list", func_opts, @list_control_options, locale, :direct),
         {:ok, list} <-
           put_concept_constraints(Localize.Inflection.ConceptList, list, constraints) do
      case Localize.Inflection.ConceptList.to_speakable_string(list) do
        nil -> {:error, "the :i:list function requires at least one item"}
        speakable -> {:ok, speakable}
      end
    end
  end

  defp list_concepts(items, locale) do
    items
    |> Enum.reduce_while({:ok, []}, fn item, {:ok, concepts} ->
      case list_concept(item, locale) do
        {:ok, concept} -> {:cont, {:ok, [concept | concepts]}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, concepts} -> {:ok, Enum.reverse(concepts)}
      {:error, _reason} = error -> error
    end
  end

  defp list_concept(item, locale) when is_binary(item) do
    Localize.Inflection.Concept.new(locale, item)
  end

  defp list_concept(item, _locale) do
    {:error, "the :i:list function requires a list of strings, got the item #{inspect(item)}"}
  end

  defp new_concept_list(nil, locale, concepts) do
    Localize.Inflection.ConceptList.plain_list(locale, concepts)
  end

  defp new_concept_list("and", locale, concepts) do
    Localize.Inflection.ConceptList.and_list(locale, concepts)
  end

  defp new_concept_list("or", locale, concepts) do
    Localize.Inflection.ConceptList.or_list(locale, concepts)
  end

  defp new_concept_list(type, _locale, _concepts) do
    {:error, "the :i:list function has no type #{inspect(type)}"}
  end

  defp put_list_settings(list, func_opts) do
    Enum.reduce_while(func_opts, {:ok, list}, fn {key, value}, {:ok, list} ->
      case list_setting(list, to_string(key), value) do
        {:ok, list} -> {:cont, {:ok, list}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp list_setting(list, "withAvoidItemAffixRedundancy", value) do
    {:ok,
     Localize.Inflection.ConceptList.put_avoid_affix_redundancy(list, value in ["true", true])}
  end

  defp list_setting(list, name, value) do
    case Map.fetch(@list_separator_options, name) do
      {:ok, field} when is_binary(value) ->
        {:ok, Localize.Inflection.ConceptList.put_separator(list, field, value)}

      {:ok, _field} ->
        {:error, "the :i:list option #{name} requires a string value, got #{inspect(value)}"}

      :error ->
        {:ok, list}
    end
  end

  # Puts each constraint on a concept, pronoun concept or concept list.
  defp put_concept_constraints(module, concept, constraints) do
    Enum.reduce_while(constraints, {:ok, concept}, fn {name, value}, {:ok, concept} ->
      case module.put_constraint(concept, name, value) do
        {:ok, concept} -> {:cont, {:ok, concept}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  # ── `:i:inflect` and `:i:pronoun` projections ─────────────────
  #
  # Each function projects its operand to a speakable string: the
  # inflected phrase or the selected pronoun; the value of the feature
  # `to=` names; or, for `:i:pronoun` with `withReferent=`, the pronoun
  # that agrees with the referent. Formatting prints the projection and
  # a selector matches `.match` keys against it, as upstream's do. With
  # nothing to project, `:i:inflect` formats as its string operand but
  # selects only the catch-all, and `:i:pronoun` gives the empty string.

  defp inflect_projection(value, func_opts, locale, mode) do
    with {:ok, to} <- string_option(func_opts, "to"),
         {:ok, constraints} <-
           inflection_constraints("inflect", func_opts, ["to"], locale, :agree),
         {:ok, concept} <- inflection_concept("inflect", value, locale),
         {:ok, concept} <-
           put_concept_constraints(Localize.Inflection.Concept, concept, constraints) do
      projected =
        if to do
          feature_projection(Localize.Inflection.Concept.feature_value(concept, to))
        else
          Localize.Inflection.Concept.to_speakable_string(concept)
        end

      {:ok, projected || unprojected(value, mode)}
    end
  end

  defp unprojected(value, :format) when is_binary(value) do
    value
  end

  defp unprojected(_value, _mode) do
    ""
  end

  defp pronoun_projection(value, func_opts, locale) do
    with {:ok, to} <- string_option(func_opts, "to"),
         {:ok, referent} <- referent_option(func_opts, to, locale),
         {:ok, constraints} <-
           inflection_constraints("pronoun", func_opts, ["to", "withReferent"], locale, :agree),
         {:ok, pronoun} <- pronoun_concept(value, locale),
         {:ok, pronoun} <-
           put_concept_constraints(Localize.Inflection.PronounConcept, pronoun, constraints) do
      projected =
        if to do
          feature_projection(Localize.Inflection.PronounConcept.feature_value(pronoun, to))
        else
          Localize.Inflection.PronounConcept.to_speakable_string(pronoun, referent)
        end

      {:ok, projected || ""}
    end
  end

  # `withReferent` names the concept the pronoun agrees with; upstream
  # does not allow it together with `to`.
  defp referent_option(func_opts, to, locale) do
    case option_value(func_opts, "withReferent") do
      nil ->
        {:ok, nil}

      {:ok, _referent} when is_binary(to) ->
        {:error, "the :i:pronoun options to and withReferent cannot be used together"}

      {:ok, referent}
      when is_binary(referent) or is_struct(referent, Localize.Inflection.Concept) ->
        inflection_concept("pronoun", referent, locale)

      {:ok, referent} ->
        {:error,
         "the :i:pronoun option withReferent requires a string or concept, got #{inspect(referent)}"}
    end
  end

  # A string operand becomes a concept; a concept is used as it is.
  defp inflection_concept(_function, %Localize.Inflection.Concept{} = concept, _locale) do
    {:ok, concept}
  end

  defp inflection_concept(_function, value, locale) when is_binary(value) do
    Localize.Inflection.Concept.new(locale, value)
  end

  defp inflection_concept(function, value, _locale) do
    {:error,
     "the :i:#{function} function requires a string or concept operand, got #{inspect(value)}"}
  end

  # A pronoun concept is used as it is and a string seeds one; with no
  # operand the locale's default pronoun is the starting point.
  defp pronoun_concept(%Localize.Inflection.PronounConcept{} = pronoun, _locale) do
    {:ok, pronoun}
  end

  defp pronoun_concept(value, locale) when value in [nil, ""] do
    Localize.Inflection.PronounConcept.new(locale)
  end

  defp pronoun_concept(seed, locale) when is_binary(seed) do
    Localize.Inflection.PronounConcept.new(locale, initial_pronoun: seed)
  end

  defp pronoun_concept(value, _locale) do
    {:error,
     "the :i:pronoun function requires a pronoun string or pronoun concept operand, got #{inspect(value)}"}
  end

  # A feature value as a string or speakable; grammemes come as atoms.
  defp feature_projection(nil) do
    nil
  end

  defp feature_projection(value) when is_atom(value) do
    Atom.to_string(value)
  end

  defp feature_projection(value) do
    value
  end

  defp format_numeral(value, func_opts, locale) do
    with {:ok, number} <- ensure_number(value),
         {:ok, style} <- string_option(func_opts, "withStyle"),
         {:ok, variant} <- string_option(func_opts, "withVariant") do
      numeral(number, style, variant, locale)
    end
  end

  # A number as the upstream `NumberConcept` writes it for a style, as a
  # speakable string: the locale's digits by default and as `asDigits`;
  # digits spoken as words as `asSpokenWords`; words from a `spellout-`
  # rule set as `asWords`; and ordinal digits from a `digits-` rule set
  # as `asOrdinalDigits`, or `asDigits` with a variant. The variant
  # names the rule set; one the locale lacks falls back to the default,
  # `spellout-numbering` or `digits-ordinal`, and that to the
  # locale's best available rules.
  defp numeral(number, nil, _variant, locale) do
    Localize.Inflection.NumberConcept.digits(number, locale)
  end

  defp numeral(number, "asDigits", nil, locale) do
    Localize.Inflection.NumberConcept.digits(number, locale)
  end

  defp numeral(number, "asSpokenWords", variant, locale) do
    Localize.Inflection.NumberConcept.spoken_words(number, locale, variant)
  end

  defp numeral(number, "asWords", variant, locale) do
    Localize.Inflection.NumberConcept.words(number, locale, variant)
  end

  defp numeral(number, style, variant, locale) when style in ["asDigits", "asOrdinalDigits"] do
    Localize.Inflection.NumberConcept.ordinal_digits(number, locale, variant)
  end

  defp numeral(_number, style, _variant, _locale) do
    {:error, "the :i:numeral function has no style #{inspect(style)}"}
  end

  # ── List option mapping ────────────────────────────────────────
  #
  # Maps the MF2 `:localize:list` function options onto the keyword
  # arguments expected by `Localize.List.to_string/2`. Recognised
  # MF2 option names:
  #
  #   * `style` — short for `:list_style`. Accepts any of the atoms
  #     returned by `Localize.List.known_list_styles/0` (`"and"`,
  #     `"or"`, `"unit"`, etc., plus the `"_short"`/`"_narrow"`
  #     variants). Maps to the corresponding `:standard`/`:or`/
  #     `:unit*` CLDR list style. The shorthands `"and"`, `"or"`,
  #     and `"unit"` are translated to `:standard`, `:or`, and
  #     `:unit` respectively.
  #
  #   * `type` — alias for `style`, accepted for symmetry with
  #     other MF2 functions that use `type` to switch presentation
  #     mode.
  defp map_list_options(localize_opts, func_opts) do
    style = func_opts[:style] || func_opts[:type]
    add_list_style(localize_opts, style)
  end

  defp add_list_style(opts, nil) do
    opts
  end

  defp add_list_style(opts, "and") do
    Keyword.put(opts, :list_style, :standard)
  end

  defp add_list_style(opts, "and-short") do
    Keyword.put(opts, :list_style, :standard_short)
  end

  defp add_list_style(opts, "and-narrow") do
    Keyword.put(opts, :list_style, :standard_narrow)
  end

  defp add_list_style(opts, "or") do
    Keyword.put(opts, :list_style, :or)
  end

  defp add_list_style(opts, "or-short") do
    Keyword.put(opts, :list_style, :or_short)
  end

  defp add_list_style(opts, "or-narrow") do
    Keyword.put(opts, :list_style, :or_narrow)
  end

  defp add_list_style(opts, "unit") do
    Keyword.put(opts, :list_style, :unit)
  end

  defp add_list_style(opts, "unit-short") do
    Keyword.put(opts, :list_style, :unit_short)
  end

  defp add_list_style(opts, "unit-narrow") do
    Keyword.put(opts, :list_style, :unit_narrow)
  end

  defp add_list_style(opts, value) when is_binary(value) do
    # Surface unknown MF2 style names as an invalid value so messages
    # with typos or attacker-supplied junk fail loudly rather than
    # silently formatting with the default style. Previously this
    # clause called `String.to_atom/1` on the raw binary, which grew
    # the atom table for every distinct unknown string before the
    # downstream `Localize.List` rejected it.
    #
    # The "invalid" sentinel is an atom that's guaranteed not to be
    # a valid list style; `Localize.List.to_string/2` rejects it via
    # its existing `InvalidValueError` path.
    Keyword.put(opts, :list_style, :__invalid_mf2_list_style__)
  end

  # A date or time operand, or an ISO 8601 literal of one, is measured
  # against `relativeTo`; anything else is a number.
  defp relative_time_operand(%struct{} = value)
       when struct in [Date, Time, NaiveDateTime, DateTime] do
    {:ok, value}
  end

  defp relative_time_operand(value) when is_binary(value) do
    case date_time_literal(value) do
      {:ok, date_or_datetime} -> {:ok, date_or_datetime}
      :error -> ensure_number(value)
    end
  end

  defp relative_time_operand(value) do
    ensure_number(value)
  end

  defp relative_time_options(func_opts, options) do
    with {:ok, unit} <- relative_time_choice(func_opts, :unit, @relative_time_units),
         {:ok, style} <- relative_time_choice(func_opts, :style, @relative_time_styles),
         {:ok, numeric} <- relative_time_choice(func_opts, :numeric, @relative_time_numeric),
         {:ok, relative_to} <- relative_time_baseline(Map.get(func_opts, :relativeTo)) do
      relative_options =
        [locale: Keyword.get(options, :locale, Localize.get_locale())]
        |> put_present(:unit, unit)
        |> put_present(:format, style)
        |> put_present(:numeric, numeric)
        |> put_present(:relative_to, relative_to)

      {:ok, relative_options}
    end
  end

  # An option's value is one of a known set of names, never made an atom.
  defp relative_time_choice(func_opts, option, choices) do
    case Map.get(func_opts, option) do
      nil ->
        {:ok, nil}

      value ->
        case Map.fetch(choices, choice_name(value)) do
          {:ok, choice} ->
            {:ok, choice}

          :error ->
            {:error,
             "the #{option} option of :localize:relativeTime must be one of " <>
               "#{Enum.join(Enum.sort(Map.keys(choices)), ", ")}, got #{inspect(value)}"}
        end
    end
  end

  defp choice_name(value) when is_binary(value) do
    value
  end

  defp choice_name(value) when is_atom(value) do
    Atom.to_string(value)
  end

  defp choice_name(_value) do
    nil
  end

  defp relative_time_baseline(nil) do
    {:ok, nil}
  end

  defp relative_time_baseline(%struct{} = value)
       when struct in [Date, Time, NaiveDateTime, DateTime] do
    {:ok, value}
  end

  defp relative_time_baseline(value) when is_binary(value) do
    case date_time_literal(value) do
      {:ok, date_or_datetime} ->
        {:ok, date_or_datetime}

      :error ->
        {:error,
         "the relativeTo option of :localize:relativeTime must be a date or time, got #{inspect(value)}"}
    end
  end

  defp relative_time_baseline(value) do
    {:error,
     "the relativeTo option of :localize:relativeTime must be a date or time, got #{inspect(value)}"}
  end

  defp put_present(options, _key, nil) do
    options
  end

  defp put_present(options, key, value) do
    Keyword.put(options, key, value)
  end

  # ── Type coercion and validation ───────────────────────────────

  defp ensure_number(value) when is_number(value) do
    {:ok, value}
  end

  defp ensure_number(%Decimal{} = value) do
    {:ok, value}
  end

  defp ensure_number(value) when is_binary(value) do
    # TR35 Bad Operand: a string operand must match the MF2
    # `number-literal` production — no leading zeros, no leading
    # plus sign, no grouping separators.
    if number_literal?(value) do
      parse_number_literal(value)
    else
      {:error, "#{inspect(value)} is not a valid number-literal operand."}
    end
  end

  defp ensure_number(value) do
    {:error,
     "cannot format #{inspect(value)} as a number. " <>
       "Expected a number or a numeric string."}
  end

  defp number_literal?(string) do
    String.match?(string, ~r/\A-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?\z/)
  end

  defp parse_number_literal(string) do
    case Integer.parse(string) do
      {integer, ""} -> {:ok, integer}
      _fraction_or_exponent -> parse_fraction_literal(string)
    end
  end

  # A float where it is the number written, else a `Decimal`, which holds
  # the digits a float has no room for.
  defp parse_fraction_literal(string) do
    case {Float.parse(string), parse_decimal_literal(string)} do
      {{float, ""}, {:ok, decimal}} -> {:ok, exact_number(float, decimal)}
      {{float, ""}, :error} -> {:ok, float}
      {_out_of_range, {:ok, decimal}} -> {:ok, decimal}
      {_out_of_range, :error} -> {:error, "#{inspect(string)} is too large a number."}
    end
  end

  defp exact_number(float, decimal) do
    if same_value?(Localize.Utils.Float.to_decimal(float), decimal) do
      float
    else
      decimal
    end
  end

  defp parse_decimal_literal(string) do
    parsed =
      if number_literal?(string) do
        Localize.Utils.Decimal.parse(string)
      end

    case parsed do
      {%Decimal{exp: exp} = decimal, ""} when abs(exp) <= @largest_exponent -> {:ok, decimal}
      _not_a_number_or_out_of_range -> :error
    end
  end

  # TR35 §Date and Time Operands: a date/time value, or a string holding an
  # ISO 8601 date, or a datetime whose offset, if it has one, is kept. A
  # datetime without an offset is a floating time, and `:time` and
  # `:datetime` read a date as its midnight.
  defp date_time_operand("time", %Time{} = time) do
    {:ok, time}
  end

  defp date_time_operand("date", %Date{} = date) do
    {:ok, date}
  end

  defp date_time_operand(_name, %Date{} = date) do
    at_midnight(date)
  end

  defp date_time_operand(_name, %NaiveDateTime{} = datetime) do
    {:ok, datetime}
  end

  defp date_time_operand(_name, %DateTime{} = datetime) do
    {:ok, datetime}
  end

  defp date_time_operand(name, value) when is_binary(value) do
    case date_time_literal(value) do
      {:ok, %Date{} = date} ->
        date_time_operand(name, date)

      {:ok, datetime} ->
        {:ok, datetime}

      :error ->
        {:error,
         "cannot parse #{inspect(value)} as #{operand_kind(name)}. " <>
           "Expected an ISO 8601 date or datetime string."}
    end
  end

  defp date_time_operand(name, value) do
    {:error,
     "cannot format #{inspect(value)} as #{operand_kind(name)}. " <>
       "Expected a Date, Time, NaiveDateTime, DateTime, or ISO 8601 string."}
  end

  # A date/time literal is an ISO 8601 date or an ISO 8601 date and time, in
  # any of the forms `Localize.Date.parse/2` and `Localize.DateTime.parse/2`
  # read as ISO 8601: the specification's regular expression takes a
  # calendar date between hyphens and a time between colons, and says that
  # other ISO 8601 values "MAY also be supported".
  defp date_time_literal(string) do
    case Localize.Date.Parser.from_iso8601(string) do
      {:ok, date} -> {:ok, date}
      :error -> Localize.DateTime.Parser.from_iso8601(string)
    end
  end

  defp at_midnight(%Date{calendar: calendar} = date) do
    case midnight_datetime(date, calendar) do
      {:ok, _datetime} = ok ->
        ok

      {:error, reason} ->
        {:error, "cannot read #{inspect(date)} as a datetime: #{inspect(reason)}"}
    end
  end

  defp midnight_datetime(date, calendar) do
    with {:ok, midnight} <- Time.new(0, 0, 0, {0, 0}, calendar) do
      NaiveDateTime.new(date, midnight)
    end
  end

  defp operand_kind("date") do
    "a date"
  end

  defp operand_kind(_name) do
    "a datetime"
  end

  # ── Variable and binding helpers ───────────────────────────────

  defp resolve_variable(name, bindings) when is_map(bindings) do
    cond do
      Map.has_key?(bindings, name) ->
        {:ok, Map.get(bindings, name)}

      atom_key_exists?(name) && Map.has_key?(bindings, String.to_existing_atom(name)) ->
        {:ok, Map.get(bindings, String.to_existing_atom(name))}

      true ->
        :error
    end
  end

  # TR35's Default Bidi Strategy is the default for a message formatted as
  # a single plain string; SSML output is markup for a speech synthesizer,
  # which has no use for isolating controls.
  defp default_bidi(options) do
    if Keyword.get(options, :output) == :ssml do
      :none
    else
      :default
    end
  end

  # A list of `{name, value}` bindings as a map. An entry that is not a pair
  # is ignored rather than raised on.
  defp bindings_map(bindings) do
    for({name, value} <- bindings, into: %{}, do: {name, value})
  end

  defp normalize_binding_keys(bindings) when is_map(bindings) do
    Map.new(bindings, fn
      {key, value} when is_binary(key) ->
        {:unicode.characters_to_nfc_binary(key), value}

      {key, value} ->
        {key, value}
    end)
  end

  # Resolves function option values against the bindings. An option
  # whose value is an unbound variable is an MF2 resolution error
  # (see "Unresolved Variable" in tr35-messageFormat.md), surfaced
  # as `{:unbound, var_name}` so callers report it like an unbound
  # operand rather than silently dropping the option.
  # A variable a declaration binds gives its resolved value.
  defp resolve_func_options(func_options, options) do
    bindings = Keyword.get(options, :bindings, %{})

    Enum.reduce_while(func_options, {:ok, %{}}, fn
      {:option, name, {:literal, value}}, {:ok, acc} ->
        {:cont, {:ok, Map.put(acc, option_key(name), value)}}

      {:option, name, {:number_literal, value}}, {:ok, acc} ->
        {:cont, {:ok, Map.put(acc, option_key(name), parse_number(value))}}

      {:option, name, {:variable, var_name} = variable}, {:ok, acc} ->
        case resolve_variable(var_name, bindings) do
          {:ok, value} ->
            value = declaration_operand(variable, value, options)
            {:cont, {:ok, Map.put(acc, option_key(name), value)}}

          :error ->
            {:halt, {:unbound, var_name}}
        end
    end)
  end

  defp resolve_locale_options(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    opts = [locale: locale]
    maybe_add_backend(opts, options)
  end

  defp maybe_add_backend(opts, options) do
    case Keyword.get(options, :backend) do
      nil ->
        opts

      backend ->
        Keyword.put(opts, :backend, backend)
    end
  end

  # ── General utilities ──────────────────────────────────────────

  # An option's name is its atom where that atom exists, and else the
  # string as written, so that no message can add an atom. Every name a
  # built-in clause reads is an atom in this module, so exists: the
  # built-in clauses read atoms and nothing else.
  # A namespaced name, `{:namespace, "localize", "inflect"}` from the
  # parser, is written as it reads, `localize:inflect`, as a function's is.
  defp option_key({:namespace, namespace, name}) do
    option_key(namespace <> ":" <> name)
  end

  defp option_key(name) do
    Helpers.existing_atom(name) || name
  end

  # TR35 Bad Option: a digit size option must be a non-negative
  # integer (the `digit-size-option` production).
  defp digit_size_option(func_opts, key) do
    case Map.get(func_opts, key) do
      nil ->
        {:ok, nil}

      value when is_integer(value) and value >= 0 ->
        {:ok, value}

      value when is_binary(value) ->
        case Integer.parse(value) do
          {int, ""} when int >= 0 -> {:ok, int}
          _ -> digit_size_error(key, value)
        end

      value ->
        digit_size_error(key, value)
    end
  end

  defp digit_size_error(key, value) do
    {:error, "the #{key} option must be a non-negative integer, got #{inspect(value)}"}
  end

  defp atom_key_exists?(name) do
    Helpers.existing_atom(name) != nil
  end

  defp parse_number(str) when is_binary(str) do
    case Integer.parse(str) do
      {int, ""} ->
        int

      {_, _} ->
        case Float.parse(str) do
          {float, ""} -> float
          _ -> str
        end

      :error ->
        case Float.parse(str) do
          {float, ""} -> float
          _ -> str
        end
    end
  end

  # The string form `Kernel.to_string/1` gives an operand or a key, or an
  # error for a value that has none — a tuple, map, pid, function, a struct
  # without a `String.Chars` implementation, a bitstring that is not whole
  # bytes, or a list that is not chardata — where `Kernel.to_string/1` would
  # raise.
  defp to_string_value(nil) do
    {:ok, ""}
  end

  defp to_string_value(value) when is_binary(value) do
    {:ok, value}
  end

  defp to_string_value(value) when is_bitstring(value) do
    {:error, no_string_form(value)}
  end

  defp to_string_value(value) when is_integer(value) do
    {:ok, Integer.to_string(value)}
  end

  defp to_string_value(value) when is_float(value) do
    {:ok, Float.to_string(value)}
  end

  defp to_string_value(value) when is_list(value) do
    if chardata?(value) do
      binary_chardata(value)
    else
      {:error, no_string_form(value)}
    end
  end

  defp to_string_value(value) do
    case String.Chars.impl_for(value) do
      nil -> {:error, no_string_form(value)}
      impl -> {:ok, impl.to_string(value)}
    end
  end

  # Chardata whose encoding is incomplete or invalid has no string form, so
  # the conversion answers a tuple rather than a binary.
  defp binary_chardata(value) do
    case :unicode.characters_to_binary(value) do
      string when is_binary(string) -> {:ok, string}
      _not_encodable -> {:error, no_string_form(value)}
    end
  end

  # `:unicode.characters_to_binary/1` raises unless every element is an
  # integer, a binary or a list of them, and the tail is `[]` or a binary. An
  # integer that is not a code point is an error it returns, not a raise.
  defp chardata?([]) do
    true
  end

  defp chardata?([head | tail]) when is_integer(head) or is_binary(head) do
    chardata?(tail)
  end

  defp chardata?([head | tail]) when is_list(head) do
    chardata?(head) and chardata?(tail)
  end

  defp chardata?(tail) do
    is_binary(tail)
  end

  defp no_string_form(value) do
    Helpers.invalid_value(value, "a value that can be converted to a string")
  end

  # ── Bidirectional text isolation ─────────────────────────────────

  # The `u:dir` value of an expression, or nil: TR35's `u:dir` option,
  # set by a literal or a variable, or a `u:dir` attribute, or, for a bare
  # variable, the `u:dir` of the declaration that bound it, whose resolved
  # value keeps it. A value TR35 does not define is ignored, as `inherit`
  # is.
  defp extract_u_dir({operand, func}, attrs, bindings, options) do
    own_u_dir(func, bindings) || extract_dir_attribute(attrs) ||
      declared_u_dir(operand, func, bindings, options)
  end

  defp own_u_dir(func, bindings) do
    func
    |> function_options()
    |> Enum.find_value(fn option -> u_dir_option(option, bindings) end)
  end

  defp declared_u_dir({:variable, name}, nil, bindings, options) do
    case declared_variable(name, options) do
      %{func: declared_func} -> own_u_dir(declared_func, bindings)
      nil -> nil
    end
  end

  defp declared_u_dir(_operand, _func, _bindings, _options) do
    nil
  end

  defp function_options({:function, _name, options}) when is_list(options) do
    options
  end

  defp function_options(_func) do
    []
  end

  defp u_dir_option({:option, name, value}, bindings)
       when name in [{:namespace, "u", "dir"}, "u:dir"] do
    u_dir_value(value, bindings)
  end

  defp u_dir_option(_option, _bindings) do
    nil
  end

  defp u_dir_option?({:option, name, _value}) when name in [{:namespace, "u", "dir"}, "u:dir"] do
    true
  end

  defp u_dir_option?(_option) do
    false
  end

  defp u_dir_value({:literal, dir}, _bindings) when dir in @u_dir_values do
    dir
  end

  defp u_dir_value({:variable, name}, bindings) do
    case Map.get(bindings, name) do
      dir when dir in @u_dir_values -> dir
      _other -> nil
    end
  end

  defp u_dir_value(_value, _bindings) do
    nil
  end

  defp extract_dir_attribute(attrs) do
    Enum.find_value(attrs, nil, fn
      {:attribute, {:namespace, "u", "dir"}, {:literal, dir}} when dir in @u_dir_values -> dir
      {:attribute, "u:dir", {:literal, dir}} when dir in @u_dir_values -> dir
      _ -> nil
    end)
  end

  # TR35's Default Bidi Strategy: a value of the message's directionality
  # stands as it is unless `u:dir` asks for isolation; any other value is
  # isolated, with LRI, RLI or FSI by its own directionality.
  defp apply_bidi_isolation(value, :default, u_dir, expression, options) do
    isolate? = u_dir in ["ltr", "rtl", "auto"]

    case value_direction(expression, u_dir, options) do
      :ltr -> isolate_ltr(value, message_direction(options), isolate?)
      :rtl -> [@rli, value, @pdi]
      :unknown -> [@fsi, value, @pdi]
    end
  end

  # TR35's strategy that performs no processing, as ICU's: nothing is
  # isolated, whatever `u:dir` says.
  defp apply_bidi_isolation(value, :none, _u_dir, _expression, _options) do
    value
  end

  defp apply_bidi_isolation(value, _mode, u_dir, _expression, _options)
       when u_dir in ["ltr", "rtl", "auto"] do
    {open, close} = bidi_marks_for_dir(u_dir)
    [open, value, close]
  end

  defp apply_bidi_isolation(value, :isolate, _u_dir, _expression, _options) do
    [@fsi, value, @pdi]
  end

  defp apply_bidi_isolation(value, :auto, _u_dir, _expression, options) do
    if locale_is_rtl?(options) do
      [@fsi, value, @pdi]
    else
      value
    end
  end

  defp isolate_ltr(value, :ltr, false) do
    value
  end

  defp isolate_ltr(value, _message_direction, _isolate?) do
    [@lri, value, @pdi]
  end

  # As ICU 79 resolves it: the message has its locale's directionality.
  defp message_direction(options) do
    if locale_is_rtl?(options) do
      :rtl
    else
      :ltr
    end
  end

  # A `u:dir` of `ltr` or `rtl` sets the value's directionality. Otherwise
  # a value of a locale-formatting function has the locale's
  # directionality, and any other value an unknown one.
  defp value_direction(_expression, "ltr", _options) do
    :ltr
  end

  defp value_direction(_expression, "rtl", _options) do
    :rtl
  end

  defp value_direction(expression, _u_dir, options) do
    if expression_function(expression, options) in @locale_direction_functions do
      message_direction(options)
    else
      :unknown
    end
  end

  # The function an expression is formatted with: its own annotation, or,
  # for a bare variable, the annotation of the declaration that bound it.
  defp expression_function({_operand, {:function, raw_name, _options}}, _options_kw) do
    function_name(raw_name)
  end

  defp expression_function({{:variable, name}, nil}, options) do
    case declared_variable(name, options) do
      %{func: {:function, raw_name, _func_options}} ->
        function_name(raw_name)

      _no_function ->
        nil
    end
  end

  defp expression_function(_expression, _options) do
    nil
  end

  defp bidi_marks_for_dir("ltr") do
    {@lri, @pdi}
  end

  defp bidi_marks_for_dir("rtl") do
    {@rli, @pdi}
  end

  defp bidi_marks_for_dir("auto") do
    {@fsi, @pdi}
  end

  defp bidi_marks_for_dir(_) do
    {@fsi, @pdi}
  end

  # A locale that does not validate is not right-to-left.
  defp locale_is_rtl?(options) do
    locale = Keyword.get(options, :locale)

    if is_nil(locale) do
      false
    else
      Localize.Locale.direction(locale) == {:ok, :rtl}
    end
  end
end
