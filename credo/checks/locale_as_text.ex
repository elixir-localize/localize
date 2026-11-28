defmodule Localize.Credo.LocaleAsText do
  use Credo.Check,
    base_priority: :high,
    category: :warning,
    explanations: [
      check: """
      A locale is validated with `Localize.validate_locale/1` (or
      `Localize.LanguageTag.new/1`) and compared as a language tag: its
      `resolved_locale_id` or `matched_locale_id` atom, or its canonical tag. It is never cased,
      replaced, split, joined, prefix-matched or compared as a string,
      and data is never keyed by locale strings. A Localize locale maps
      to a Gettext backend's locale with
      `Localize.Locale.gettext_locale_id/2`, and a Gettext name such as
      `"pt_BR"` becomes a tag through `Localize.validate_locale/1`, which
      takes POSIX names.

      The check reads a value as a locale by its name: a variable or
      field called `locale`, `locales`, `posix` or containing one of them
      between underscores (`locale_id`, `matched_locale_id`,
      `canonical_locale_id`, `desired_locale`), or `language_tag`; and
      the subtags of one (`language`, `script`, `territory`, `region`,
      `variants`, `subtags`) where a locale is built from them. It
      reports:

      * `String.downcase/1`, `String.replace/3`, `String.split/2`,
        `String.starts_with?/2` and the other text operations on a
        locale, and a regular expression matched against one.

      * A locale compared with `==`, `!=` or `in` against a string
        literal, any comparison or pattern with the root's `"und"` or
        `"root"`, and a `case` on a stringified locale with string
        patterns.

      * A locale built from parts with interpolation, `<>` or
        `Enum.join/2` around `"-"` or `"_"`.

      * Data keyed by locale strings: a module attribute named for
        locales whose map keys or list items are locale strings, a map
        or list whose keys are locale strings with a script or region
        (`"zh_HK"`, `"pt-BR"`), and a lookup by a stringified locale.

      The language tag parser, canonicaliser and serialiser work on the
      text of a tag by definition; a site there says why with
      `# credo:disable-for-next-line Localize.Credo.LocaleAsText`.
      """
    ]

  # A name that marks a value as a locale.
  @locale_name ~r/(^|_)(locale|locales|posix)(_|$)/
  @locale_names [:language_tag]

  # The names of a locale's subtags, which mark a value as part of a
  # locale where one is built from them.
  @subtag_names [:language, :script, :territory, :region, :variant, :variants, :subtags, :lang]

  # The text operations a locale is never put through.
  @text_operations [
    :replace,
    :split,
    :downcase,
    :upcase,
    :capitalize,
    :trim,
    :trim_leading,
    :trim_trailing,
    :starts_with?,
    :ends_with?,
    :contains?,
    :slice
  ]

  @regex_operations [:match?, :run, :scan, :split]

  @comparisons [:==, :!=, :===, :!==]

  @stringify [{[:Atom], :to_string}, {[:Kernel], :to_string}]

  @root_literals ["und", "root"]

  # A string that starts or ends with a subtag separator, as the pieces a
  # locale is built from do: "-", "_", "-u-".
  @separator_piece ~r/\A[-_]|[-_]\z/

  @join_functions [:join, :map_join]

  @lookups [
    {[:Map], :get},
    {[:Map], :fetch},
    {[:Map], :fetch!},
    {[:Map], :has_key?},
    {[:MapSet], :member?},
    {[:Enum], :member?},
    {[:Keyword], :get}
  ]

  @collectors [{[:Enum], :map}, {[:MapSet], :new}, {[:Map], :new}, {[:Enum], :into}]

  # Functions that turn a locale's text into another locale's text.
  @text_builders [:locale_id_from_posix, :locale_id_from]

  # A locale string: a language subtag, then script, region or numeric
  # region subtags joined by "-" or "_".
  @locale_string ~r/\A([a-z]{2,3})(?:[-_](?:[A-Z][a-z]{3}|[A-Z]{2}|[0-9]{3}))*\z/

  # The language subtags of CLDR's locales, from
  # `Localize.SupplementalData.all_locale_ids/0` (CLDR 49, 2026-11-28). A
  # map or list of strings shaped as locales, three or more of them among
  # these, is data keyed by locale strings; "ms" or "am" alone is not.
  @languages ~w(ady af agq ak am ar as asa ast az ba bal bas be bem bez bg bgc bho blo bm bn
                bo br brx bs bua ca ccp ce ceb cgg chr ckb cop cs csw cv cy da dav de dje doi
                dsb dua dyo dz ebu ee el en eo es et eu ewo fa ff fi fil fo fr fur fy ga gaa
                gd gl gsw gu guz gv ha haw he hi hr hsb hu hy ia id ie ig ii is it ja jgo jmc
                jv ka kab kam kbd kde kea kek kgp khq ki kk kkj kl kln km kn ko kok ks ksb ksf
                ksh ku kw kxv ky lag lb lg lij lkt lld lmo ln lo lrc lt lu luo luy lv mai mas
                mer mfe mg mgh mgo mi mk ml mn mni mr ms mt mua my mzn naq nb nd nds ne nl nmg
                nn nnh no nqo nso nus nyn oc om or os pa pcm pl pms prg ps pt qu quc raj rm rn
                ro rof ru rw rwk sa sah saq sat sbp sc scn sd se seh ses sg shi shn si sk sl
                smn sn so sq sr st su suz sv sw syr szl ta te teo tg th ti tk tn to tok tr tt
                twq tyv tzm ug uk und ur uz vai vec vi vmw vun wae wo xh xnr xog yav yi yo yrl
                yue za zgh zh zu)

  @minimum_locale_strings 3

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

  # Documentation is text, not code, and a declaration makes no call.
  defp walk({:@, meta, [{doc, _meta, _args}]}, ctx)
       when doc in [
              :doc,
              :moduledoc,
              :typedoc,
              :spec,
              :type,
              :typep,
              :opaque,
              :callback,
              :macrocallback
            ] do
    {{:@, meta, [nil]}, ctx}
  end

  # A definition's head names the function, which is no call; its
  # argument patterns and guard are read.
  defp walk({definition, meta, [{:when, _when, [call, guard]}, body]}, ctx)
       when definition in [:def, :defp, :defmacro, :defmacrop] do
    {{definition, meta, [{head_arguments(call), guard}, body]}, ctx}
  end

  defp walk({definition, meta, [call, body]}, ctx)
       when definition in [:def, :defp, :defmacro, :defmacrop] do
    {{definition, meta, [head_arguments(call), body]}, ctx}
  end

  # `String.downcase(locale)` and the other text operations.
  defp walk(
         {{:., _dot, [{:__aliases__, _, [:String]}, operation]}, meta, [subject | rest]} = ast,
         ctx
       )
       when operation in @text_operations do
    reported? = text_on_locale?(operation, subject, rest)
    {ast, report_if(ctx, reported?, meta, "String.#{operation}", :text)}
  end

  # `locale |> String.downcase()` and the other text operations.
  defp walk(
         {:|>, meta, [subject, {{:., _dot, [{:__aliases__, _, [:String]}, operation]}, _, rest}]} =
           ast,
         ctx
       )
       when operation in @text_operations do
    reported? = text_on_locale?(operation, subject, rest)
    {ast, report_if(ctx, reported?, meta, "String.#{operation}", :text)}
  end

  # A regular expression matched against a locale.
  defp walk(
         {{:., _dot, [{:__aliases__, _, [:Regex]}, operation]}, meta, [_regex, subject | _]} = ast,
         ctx
       )
       when operation in @regex_operations do
    {ast, report_if(ctx, locale?(subject), meta, "Regex.#{operation}", :text)}
  end

  defp walk({:=~, meta, [subject, _regex]} = ast, ctx) do
    {ast, report_if(ctx, locale?(subject), meta, "=~", :text)}
  end

  # `locale == "en"`, and any comparison with the root's name.
  defp walk({operator, meta, [left, right]} = ast, ctx) when operator in @comparisons do
    {ast, report_if(ctx, compared?(left, right), meta, Atom.to_string(operator), :compare)}
  end

  # `locale in ["en", "fr"]`.
  defp walk({:in, meta, [left, right]} = ast, ctx) when is_list(right) do
    compared? =
      (locale?(left) and Enum.any?(right, &is_binary/1)) or Enum.any?(right, &root_literal?/1) or
        stringified?(left)

    {ast, report_if(ctx, compared?, meta, "in", :compare)}
  end

  # `case Atom.to_string(locale) do "tr" <> _ -> …`.
  defp walk({:case, meta, [subject, [do: clauses]]} = ast, ctx) when is_list(clauses) do
    reported? = locale?(subject) and Enum.any?(clauses, &string_clause?/1)
    {ast, report_if(ctx, reported?, meta, "case", :compare)}
  end

  # `"und-" <> _`, and a locale built with `<>` around a separator.
  defp walk({:<>, meta, [left, right]} = ast, ctx) do
    {ast, report_if(ctx, concatenated?(left, right), meta, "<>", :build)}
  end

  # `"#{language}-#{territory}"`.
  defp walk({:<<>>, meta, parts} = ast, ctx) when is_list(parts) do
    {ast, report_if(ctx, interpolated?(parts), meta, "interpolation", :build)}
  end

  # `Enum.join([language, script], "-")`, called or piped.
  defp walk(
         {{:., _dot, [{:__aliases__, _, [:Enum]}, function]}, meta, [list, separator | _]} = ast,
         ctx
       )
       when function in @join_functions do
    {ast, report_if(ctx, joined?(list, separator), meta, "Enum.#{function}", :build)}
  end

  defp walk(
         {:|>, meta,
          [list, {{:., _dot, [{:__aliases__, _, [:Enum]}, function]}, _, [separator | _]}]} = ast,
         ctx
       )
       when function in @join_functions do
    {ast, report_if(ctx, joined?(list, separator), meta, "Enum.#{function}", :build)}
  end

  # A remote call: a function that builds a locale from text, a lookup by
  # a stringified locale, or a collection of stringified locales.
  defp walk({{:., _dot, [{:__aliases__, _, aliases}, function]}, meta, args} = ast, ctx)
       when is_atom(function) and is_list(args) do
    {ast, remote_call(ctx, {aliases, function}, meta, args)}
  end

  defp walk({function, meta, args} = ast, ctx)
       when function in @text_builders and is_list(args) do
    {ast, report_if(ctx, true, meta, Atom.to_string(function), :build)}
  end

  # `%{canonical_locale_id: "und-" <> _}` and a map keyed by locale strings.
  defp walk({:%{}, meta, pairs} = ast, ctx) when is_list(pairs) do
    {ast, report_if(ctx, prefix_pattern?(pairs) or locale_keys?(pairs), meta, "%{}", :data)}
  end

  # `~w(ar bg)` is a list of locale strings; `~w(ar bg)a` is language atoms.
  defp walk({:sigil_w, meta, [{:<<>>, _, [words]}, modifiers]} = ast, ctx)
       when is_binary(words) do
    strings? = ?a not in modifiers and locale_strings?(String.split(words))
    {ast, report_if(ctx, strings?, meta, "~w", :data)}
  end

  # `@never_evict MapSet.new(["zh", "es", "en"])`: a list of locale strings
  # held by a module attribute, where it has a line to report.
  defp walk({:@, meta, [{name, _meta, [value]}]} = ast, ctx) when is_atom(name) do
    {ast, report_if(ctx, attribute_strings?(value), meta, "@#{name}", :data)}
  end

  defp walk(ast, ctx) do
    {ast, ctx}
  end

  defp head_arguments({_name, _meta, arguments}) when is_list(arguments) do
    {:__block__, [], arguments}
  end

  defp head_arguments(_call) do
    nil
  end

  defp remote_call(ctx, {_aliases, function} = call, meta, args) do
    cond do
      function in @text_builders ->
        report_if(ctx, true, meta, Atom.to_string(function), :build)

      call in @lookups ->
        report_if(ctx, stringified_lookup?(args), meta, call_name(call), :data)

      call in @collectors ->
        report_if(ctx, stringified_collection?(args), meta, call_name(call), :data)

      true ->
        ctx
    end
  end

  # ── The shapes reported ──────────────────────────────────────────

  defp text_on_locale?(_operation, subject, _rest) do
    locale?(subject)
  end

  defp compared?(left, right) do
    (locale?(left) and is_binary(right)) or (locale?(right) and is_binary(left)) or
      root_literal?(left) or root_literal?(right) or stringified?(left) or stringified?(right)
  end

  defp string_clause?({:->, _meta, [[pattern], _body]}) do
    is_binary(pattern) or literal_prefix?(pattern)
  end

  defp string_clause?(_clause) do
    false
  end

  defp literal_prefix?({:<>, _meta, [prefix, _rest]}) do
    is_binary(prefix)
  end

  defp literal_prefix?(_ast) do
    false
  end

  defp concatenated?(left, right) do
    root_prefix?(left) or (separator_piece?(left) and part?(right)) or
      (separator_piece?(right) and part?(left))
  end

  defp root_prefix?(literal) when is_binary(literal) do
    String.starts_with?(literal, ["und-", "und_", "root_"])
  end

  defp root_prefix?(_ast) do
    false
  end

  defp separator_piece?(literal) when is_binary(literal) do
    byte_size(literal) <= 8 and Regex.match?(@separator_piece, literal)
  end

  defp separator_piece?(_ast) do
    false
  end

  defp interpolated?(parts) do
    Enum.any?(parts, &separator_piece?/1) and Enum.any?(parts, &interpolated_part?/1)
  end

  defp interpolated_part?({:"::", _meta, [{{:., _dot, [Kernel, :to_string]}, _, [value]}, _type]}) do
    part?(value)
  end

  defp interpolated_part?(_part) do
    false
  end

  defp joined?(list, separator) when separator in ["-", "_"] do
    part?(list) or (is_list(list) and Enum.any?(list, &part?/1))
  end

  defp joined?(_list, _separator) do
    false
  end

  defp prefix_pattern?(pairs) do
    Enum.any?(pairs, fn
      {key, {:<>, _meta, [prefix, _rest]}} when is_atom(key) and is_binary(prefix) ->
        locale_name?(key) and not root_prefix?(prefix)

      _pair ->
        false
    end)
  end

  defp attribute_strings?(list) when is_list(list) do
    locale_strings?(list)
  end

  defp attribute_strings?({_call, _meta, [list | _rest]}) when is_list(list) do
    locale_strings?(list)
  end

  defp attribute_strings?(_value) do
    false
  end

  defp locale_keys?(pairs) do
    keys = Enum.map(pairs, &pair_key/1)
    Enum.all?(keys, &is_binary/1) and locale_strings?(keys)
  end

  defp pair_key({key, _value}) do
    key
  end

  defp pair_key(_entry) do
    nil
  end

  # Every item shaped as a locale, and at least three and two-thirds of
  # them of a CLDR language: `cu` (Church Slavonic) is no CLDR locale but
  # is keyed beside `da`, while the `-u-` keys (`ca`, `co`, `nu`, `hc`) are
  # mostly not languages.
  defp locale_strings?(items) when is_list(items) do
    languages = Enum.map(items, &string_language/1)

    known = Enum.count(languages, &(&1 in @languages))

    Enum.all?(languages, &is_binary/1) and known >= @minimum_locale_strings and
      known * 3 >= length(languages) * 2
  end

  defp string_language(item) when is_binary(item) do
    case Regex.run(@locale_string, item) do
      [_whole, language] -> language
      _no_match -> nil
    end
  end

  defp string_language(_item) do
    nil
  end

  defp stringified_lookup?([collection, key | _]) do
    stringified?(key) or (locale?(key) and strings_collection?(collection))
  end

  defp stringified_lookup?(_args) do
    false
  end

  # A collection named for strings of locales: `all_locale_id_strings()`.
  defp strings_collection?({name, _meta, _args}) when is_atom(name) do
    String.ends_with?(Atom.to_string(name), "_strings")
  end

  defp strings_collection?(_ast) do
    false
  end

  defp stringified_collection?([collection, function | _]) do
    locale?(collection) and stringifying?(function)
  end

  defp stringified_collection?(_args) do
    false
  end

  # `&Atom.to_string/1`, `&to_string/1`, or a capture that stringifies `&1`.
  defp stringifying?(
         {:&, _meta, [{:/, _, [{{:., _, [{:__aliases__, _, [:Atom]}, :to_string]}, _, []}, 1]}]}
       ) do
    true
  end

  defp stringifying?({:&, _meta, [{:/, _, [{:to_string, _, _context}, 1]}]}) do
    true
  end

  defp stringifying?({:&, _meta, [body]}) do
    {_ast, found?} =
      Macro.prewalk(body, false, fn node, found? ->
        {node, found? or stringifies_capture?(node)}
      end)

    found?
  end

  defp stringifying?(_ast) do
    false
  end

  defp stringifies_capture?(
         {{:., _, [{:__aliases__, _, [:Atom]}, :to_string]}, _, [{:&, _, [1]}]}
       ) do
    true
  end

  defp stringifies_capture?({:to_string, _, [{:&, _, [1]}]}) do
    true
  end

  defp stringifies_capture?(_node) do
    false
  end

  # ── What a locale is ─────────────────────────────────────────────

  # A variable, field or call named for a locale, or one stringified or
  # piped into a stringifying call.
  defp locale?({name, _meta, context}) when is_atom(name) and is_atom(context) do
    locale_name?(name)
  end

  defp locale?({name, _meta, args}) when is_atom(name) and is_list(args) do
    locale_name?(name) or stringified?({name, [], args})
  end

  defp locale?({{:., _dot, [_target, field]}, _meta, _args} = ast) when is_atom(field) do
    locale_name?(field) or stringified?(ast)
  end

  defp locale?(ast) do
    stringified?(ast)
  end

  defp locale_name?(name) do
    name in @locale_names or Regex.match?(@locale_name, Atom.to_string(name))
  end

  # A locale or one of its subtags, where a locale is built from parts.
  defp part?({name, _meta, context}) when is_atom(name) and is_atom(context) do
    name in @subtag_names or locale_name?(name)
  end

  defp part?({{:., _dot, [_target, field]}, _meta, []}) when is_atom(field) do
    field in @subtag_names or locale_name?(field)
  end

  defp part?(ast) do
    locale?(ast)
  end

  # `Atom.to_string(locale)`, `to_string(locale)` or a pipe into either.
  defp stringified?({{:., _dot, [{:__aliases__, _, aliases}, function]}, _meta, [value]}) do
    {aliases, function} in @stringify and locale?(value)
  end

  defp stringified?({:to_string, _meta, [value]}) do
    locale?(value)
  end

  defp stringified?(
         {:|>, _meta, [value, {{:., _dot, [{:__aliases__, _, aliases}, function]}, _, []}]}
       ) do
    {aliases, function} in @stringify and locale?(value)
  end

  defp stringified?({:|>, _meta, [value, {:to_string, _, []}]}) do
    locale?(value)
  end

  defp stringified?(_ast) do
    false
  end

  defp root_literal?(literal) when is_binary(literal) do
    literal in @root_literals
  end

  defp root_literal?(_ast) do
    false
  end

  defp call_name({aliases, function}) do
    Enum.map_join(aliases, ".", &Atom.to_string/1) <> "." <> Atom.to_string(function)
  end

  # ── Issues ───────────────────────────────────────────────────────

  defp report_if(ctx, false, _meta, _trigger, _kind) do
    ctx
  end

  defp report_if(ctx, true, meta, trigger, kind) do
    put_issue(
      ctx,
      format_issue(ctx,
        message: message(kind),
        trigger: trigger,
        line_no: meta[:line],
        column: meta[:column]
      )
    )
  end

  defp message(:text) do
    "Validate a locale and work with its tag rather than put it through text operations."
  end

  defp message(:compare) do
    "Compare locales as validated tags (their `resolved_locale_id` or `matched_locale_id` atoms), never as strings."
  end

  defp message(:build) do
    "Build and take apart locales as language tags, never by joining or splitting text."
  end

  defp message(:data) do
    "Key locale data by locale id atoms or language-subtag atoms, never by locale strings."
  end
end
