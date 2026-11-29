defmodule Localize.Collation.Tailoring do
  # CLDR locale-specific collation tailoring.
  #
  # Parses and applies CLDR tailoring rules that modify the root collation order
  # for specific locales. Rules use the ICU/CLDR syntax defined in UTS #35:
  #
  # * `&X` - reset position to after character X.
  #
  # * `&[before N]X` - reset to just before X at level N.
  #
  # * `<` - primary difference (new letter).
  #
  # * `<<` - secondary difference (accent variant).
  #
  # * `<<<` - tertiary difference (case variant).
  #
  # * `[caseFirst upper]` - option overrides.
  #
  # Tailoring data is embedded directly from CLDR XML sources, covering common
  # European and Asian locales.
  #
  @moduledoc false

  alias Localize.Collation.{Element, Table}
  alias Localize.Collation.Table.Parser
  alias Localize.Collation.Tailoring.Rules

  @bidi_lrm <<0x200E::utf8>>

  @bidi_rlm <<0x200F::utf8>>

  # The forms a collation type's rules may take: `:standard`, the
  # collation with no `alt`, and CLDR's `alt="short"` alternative.
  @forms [:standard, :short]

  # Synthetic primary weights for the CLDR positional anchors.
  #
  # Rules after `&[last regular]` place characters after every regular
  # primary and before the implicit weights of the Han characters they do
  # not name, which begin at 0xFB40. The table's regular primaries end at
  # 0xFB20, so there is no room for the 102,615 entries of zh stroke as
  # single 16-bit primaries.
  #
  # Such a rule is given a position rather than a weight while the rules
  # are applied: `{:tailored, path}`, where paths compare as lists. A
  # relation after a relation increments the last component; a relation
  # after a reset to a position inserts below it, `path ++ [-index, 1]`, so
  # that `&虫<重庆` falls between 虫 and the character after it, and a later
  # insertion at the same place sorts before an earlier one, as TR35 has
  # it. Once every rule is applied the positions are numbered in order and
  # each is written as two elements, as UTS #10 writes an implicit weight:
  # a lead in 0xFB21..0xFB3F carrying the secondary and tertiary weights,
  # then a trail in 0x8000..0xFFFF. The 31 leads give 1,015,808 places, so
  # the pairs sort after every regular character and before the untailored
  # Han.
  @last_regular_position {:tailored, [0]}

  @tailored_first_lead 0xFB21

  @tailored_last_lead 0xFB3F

  @tailored_trail_base 0x8000

  @tailored_trail_span 0x8000

  @synthetic_first_regular 0x0300

  @synthetic_last_primary_ignorable 0x02FF

  @synthetic_first_primary_ignorable 0x0100

  @synthetic_last_secondary_ignorable 0x00

  @synthetic_first_secondary_ignorable 0x00

  @synthetic_last_tertiary_ignorable 0x00

  @synthetic_first_tertiary_ignorable 0x00

  # The tailoring table (~500KB of rule strings) is loaded at runtime
  # on first use rather than embedded at compile time — embedding it
  # made this the largest beam in the library (~1.7MB) for data that
  # many applications never touch. `Localize.DataLoader` deduplicates
  # concurrent first loads; per-{language, type} results are then
  # cached in `:persistent_term` by `get_tailoring/2`.
  defp tailorings do
    Localize.DataLoader.load({:localize, :collation_tailorings}, fn ->
      "localize/supplemental_data/collation_tailoring.etf"
      |> Localize.Priv.path()
      |> File.read!()
      |> :erlang.binary_to_term()
    end)
  end

  # Collation data inherits along its own chain (TR35): a locale's parent
  # drops its last subtag unless the `collations` component of
  # `parentLocales` names another, so `zh-Hant` takes `zh`'s data although
  # its main parent is the root. The chains, and each locale's default
  # collation type, are built from CLDR by the data pass, so a lookup is a
  # map read that walks no parents and builds no identifier.
  defp inheritance do
    Localize.DataLoader.load({:localize, :collation_inheritance}, fn ->
      "localize/supplemental_data/collation_inheritance.etf"
      |> Localize.Priv.path()
      |> File.read!()
      |> :erlang.binary_to_term()
    end)
  end

  @doc false
  # The locales whose collation data a validated tag inherits, nearest
  # first and ending with the root, `:und`.
  @spec collation_chain(Localize.LanguageTag.t()) :: [atom(), ...]
  def collation_chain(%Localize.LanguageTag{matched_locale_id: locale_id}) do
    Map.get(inheritance().chains, locale_id, [:und])
  end

  @doc false
  # The collation type CLDR makes a validated tag's default: the
  # `defaultCollation` of the first locale on its collation chain that
  # declares one, such as `:pinyin` for `zh` and `:stroke` for `zh-Hant`.
  @spec default_type(Localize.LanguageTag.t()) :: atom()
  def default_type(%Localize.LanguageTag{matched_locale_id: locale_id}) do
    Map.get(inheritance().default_types, locale_id, :standard)
  end

  @doc """
  Get a tailoring overlay for the given locale and collation type.

  ### Arguments

  * `locale` - a `t:Localize.LanguageTag.t/0`, or a locale name as an atom
    or a binary, which is validated first.

  * `type` - collation type atom (e.g., `:standard`, `:phonebook`, `:traditional`).

  * `prefer` - the form of the type's rules: `:standard` (the default) or
    `:short`, CLDR's `alt="short"` alternative. A locale whose type has no
    such form takes its `:standard` form.

  ### Returns

  * `{overlay, option_overrides}` - a map of overlay entries and a keyword list of option overrides.

  * `nil` - if no tailoring of that type exists for the locale or any locale on its collation chain, the root included, or `prefer` is not a form.

  """
  @spec get_tailoring(Localize.LanguageTag.t() | atom() | String.t(), atom(), atom()) ::
          {map(), keyword()} | nil
  def get_tailoring(locale, type, prefer \\ :standard)

  def get_tailoring(%Localize.LanguageTag{} = language_tag, type, prefer) when prefer in @forms do
    case cached_tailoring(language_tag, type, prefer) do
      {overlay, option_overrides, _contractions, _reorder_mapping, _contexts} ->
        {overlay, option_overrides}

      nil ->
        nil
    end
  end

  def get_tailoring(%Localize.LanguageTag{}, _type, _prefer) do
    nil
  end

  def get_tailoring(locale, type, prefer) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> get_tailoring(language_tag, type, prefer)
      {:error, _reason} -> nil
    end
  end

  @doc false
  # The `Localize.Collation.Table.contraction_index/1` of the overlay
  # `get_tailoring/3` returns, built once with it, or `nil` when there is
  # no tailoring.
  @spec contraction_lengths(Localize.LanguageTag.t(), atom(), atom()) :: map() | nil
  def contraction_lengths(%Localize.LanguageTag{} = language_tag, type, prefer)
      when prefer in @forms do
    case cached_tailoring(language_tag, type, prefer) do
      {_overlay, _option_overrides, contractions, _reorder_mapping, _contexts} -> contractions
      nil -> nil
    end
  end

  def contraction_lengths(_language_tag, _type, _prefer) do
    nil
  end

  @doc false
  # The `Localize.Collation.Reorder.build_mapping/1` of the tailoring's own
  # `[reorder]` codes, built once with it, or `nil` when it has none.
  @spec reorder_mapping(Localize.LanguageTag.t(), atom(), atom()) :: function() | nil
  def reorder_mapping(%Localize.LanguageTag{} = language_tag, type, prefer)
      when prefer in @forms do
    case cached_tailoring(language_tag, type, prefer) do
      {_overlay, _option_overrides, _contractions, reorder_mapping, _contexts} -> reorder_mapping
      nil -> nil
    end
  end

  def reorder_mapping(_language_tag, _type, _prefer) do
    nil
  end

  @doc false
  # The tailoring's prefix mappings (TR35 "Context Before"), built once with
  # it: `{longest_prefix, table}`, where `table` maps the first code point
  # of a mapping's string to `{reversed_prefix, string, elements}` entries,
  # longest prefix first. `nil` when the tailoring has none, or there is no
  # tailoring.
  @spec contexts(Localize.LanguageTag.t(), atom(), atom()) :: {pos_integer(), map()} | nil
  def contexts(%Localize.LanguageTag{} = language_tag, type, prefer) when prefer in @forms do
    case cached_tailoring(language_tag, type, prefer) do
      {_overlay, _option_overrides, _contractions, _reorder_mapping, contexts} -> contexts
      nil -> nil
    end
  end

  def contexts(_language_tag, _type, _prefer) do
    nil
  end

  # The cache is keyed by the source of the rules: the first locale on the
  # collation chain with a tailoring of the type, and the form found there.
  # So every locale that inherits a tailoring shares one entry (zh-Hant,
  # zh-Hant-HK and yue share zh's stroke rules, 13 MB built), a preference
  # a type has no form for shares the standard entry, and a type no
  # tailoring has makes no key at all. The keys are CLDR's closed set. An
  # entry holds the overlay with its contraction index, so a lookup never
  # reads every key, and with the mapping of its `[reorder]` codes, so a
  # sort key does not build it again.
  defp cached_tailoring(language_tag, type, prefer) do
    case tailoring_source(language_tag, type, prefer) do
      nil -> nil
      {locale_id, form, rules} -> cached_tailoring(locale_id, type, form, rules)
    end
  end

  defp cached_tailoring(locale_id, type, form, rules) do
    cache_key = {:localize, :collation_tailoring, locale_id, type, form}

    case :persistent_term.get(cache_key, :unset) do
      :unset -> cache_tailoring(cache_key, rules)
      cached -> cached
    end
  end

  defp cache_tailoring(cache_key, rules) do
    result =
      rules
      |> build_tailoring()
      |> with_contraction_index()

    Localize.LiteralMemory.cache(cache_key, result)
    result
  end

  defp with_contraction_index({overlay, option_overrides, contexts}) do
    reorder = Keyword.get(option_overrides, :reorder, [])

    {overlay, option_overrides, Table.contraction_index(overlay),
     Localize.Collation.Reorder.build_mapping(reorder), contexts}
  end

  # The data is keyed by the CLDR locale a tailoring file is for, and holds
  # each type's rules by form. A locale takes the tailoring of the first
  # locale on its collation chain that has one of the type, in the preferred
  # form, or in its `:standard` form when it has no preferred one.
  defp tailoring_source(language_tag, type, prefer) do
    tailorings = tailorings()

    language_tag
    |> collation_chain()
    |> Enum.find_value(&source_form(&1, Map.get(tailorings, {&1, type}), prefer))
  end

  defp source_form(_locale_id, nil, _prefer) do
    nil
  end

  defp source_form(locale_id, forms, prefer) do
    cond do
      Map.has_key?(forms, prefer) -> {locale_id, prefer, Map.fetch!(forms, prefer)}
      Map.has_key?(forms, :standard) -> {locale_id, :standard, Map.fetch!(forms, :standard)}
      true -> nil
    end
  end

  @doc """
  List all supported locale/type combinations.

  ### Returns

  A list of `{cldr_locale_id, type}` tuples.

  ### Examples

      iex> locales = Localize.Collation.Tailoring.supported_locales()
      iex> {:es, :standard} in locales
      true

  """
  @spec supported_locales() :: [{atom(), atom()}]
  def supported_locales do
    Map.keys(tailorings())
  end

  @doc """
  Parse a CLDR tailoring rule string into a list of operations.

  ### Arguments

  * `rules_str` - a CLDR/ICU tailoring rule string.

  ### Returns

  A list of operation tuples.

  ### Examples

      iex> ops = Localize.Collation.Tailoring.parse_rules("&N<ñ<<<Ñ")
      iex> length(ops)
      3

  """
  @spec parse_rules(String.t()) :: [tuple()]
  def parse_rules(rules_str) do
    rules_str
    |> String.split("\n", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    # Strip `# ...` inline comments PER LINE, before line-continuation
    # joining. If we left them in, the relation parser would read the
    # rest of the joined string (no newlines present after join) as
    # rules, and silently eat thousands of CJK ordering rules. This bug
    # hid the fact that large CJK tailorings (zh-pinyin, zh-stroke,
    # zh-zhuyin) weren't producing overlay entries for Han characters.
    |> Enum.map(&strip_inline_comment/1)
    |> Enum.reject(&(&1 == ""))
    |> join_continuation_lines()
    |> Enum.flat_map(&parse_rule_line/1)
  end

  defp strip_inline_comment(line) do
    # Match `<whitespace>#<whitespace>rest` or a line starting with `#`.
    # The space before `#` matters: CLDR allows `#` inside quoted
    # character data, but always has a separating space for comments.
    case Regex.run(~r/^(.*?)\s+#\s/, line) do
      [_, before] ->
        String.trim_trailing(before)

      nil ->
        if String.starts_with?(line, "#"), do: "", else: line
    end
  end

  # Join continuation lines onto the previous line. A continuation
  # is any line that starts with an ordering operator (<, <<, <<<,
  # <*, <<*, <<<*, =) without a preceding & reset. These occur when
  # CLDR wraps long rules across multiple lines.
  defp join_continuation_lines(lines) do
    {result, current} =
      Enum.reduce(lines, {[], nil}, fn line, {acc, current} ->
        stripped = strip_bidi_marks(line)
        accumulate_rule_line(continuation_line?(stripped), line, acc, current)
      end)

    result =
      case current do
        nil -> result
        last -> [last | result]
      end

    Enum.reverse(result)
  end

  # A continuation line is appended to the current rule; any other
  # line flushes the current rule and starts a new one.
  defp accumulate_rule_line(true, line, acc, nil), do: {acc, line}
  defp accumulate_rule_line(true, line, acc, previous), do: {acc, previous <> line}
  defp accumulate_rule_line(false, line, acc, nil), do: {acc, line}
  defp accumulate_rule_line(false, line, acc, previous), do: {[previous | acc], line}

  defp continuation_line?(line) do
    String.starts_with?(line, "<<<*") or
      String.starts_with?(line, "<<<") or
      String.starts_with?(line, "<<*") or
      String.starts_with?(line, "<<") or
      String.starts_with?(line, "<*") or
      String.starts_with?(line, "<") or
      String.starts_with?(line, "=")
  end

  defp strip_bidi_marks(str) do
    str
    |> String.replace(@bidi_lrm, "")
    |> String.replace(@bidi_rlm, "")
  end

  defp build_tailoring(rules_str) do
    ops = parse_rules(rules_str)

    {option_ops, ordering_ops} =
      Enum.split_with(ops, fn
        {:option, _, _} -> true
        _ -> false
      end)

    option_overrides =
      Enum.map(option_ops, fn {:option, key, value} -> {key, value} end)

    {contexts, overlay} =
      ordering_ops
      |> apply_operations()
      |> encode_positions()
      |> Map.split_with(&context_entry?/1)

    {overlay, option_overrides, context_table(contexts)}
  end

  defp context_entry?({{:context, _prefix, _string}, _elements}) do
    true
  end

  defp context_entry?(_entry) do
    false
  end

  # The prefix mappings by the first code point of their string, each with
  # its prefix reversed so that it is matched against the reversed history
  # of consumed code points, longest prefix first and then longest string,
  # beside the length of the longest prefix, which bounds the history.
  # `nil` when there are none.
  defp context_table(contexts) when map_size(contexts) == 0 do
    nil
  end

  defp context_table(contexts) do
    entries =
      for {{:context, prefix, [first | _rest] = string}, elements} <- contexts do
        {first, {Enum.reverse(prefix), string, elements}}
      end

    table =
      entries
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Map.new(fn {first, mappings} -> {first, Enum.sort_by(mappings, &context_order/1)} end)

    longest_prefix =
      entries
      |> Enum.map(fn {_first, {prefix, _string, _elements}} -> length(prefix) end)
      |> Enum.max()

    {longest_prefix, table}
  end

  defp context_order({prefix, string, _elements}) do
    {-length(prefix), -length(string)}
  end

  # CLDR collation rule dispatch: one branch per [option] directive
  # plus the ordering-rule and comment line shapes.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  defp parse_rule_line(line) do
    line = String.trim(line)

    cond do
      # Option directives
      String.starts_with?(line, "[caseFirst ") ->
        value = line |> String.trim_leading("[caseFirst ") |> String.trim_trailing("]")

        case value do
          "upper" -> [{:option, :case_first, :upper}]
          "lower" -> [{:option, :case_first, :lower}]
          "off" -> [{:option, :case_first, false}]
          _ -> []
        end

      String.starts_with?(line, "[caseLevel on]") ->
        [{:option, :case_level, true}]

      String.starts_with?(line, "[backwards 2]") ->
        [{:option, :backwards, true}]

      String.starts_with?(line, "[alternate shifted]") ->
        [{:option, :alternate, :shifted}]

      String.starts_with?(line, "[normalization on]") ->
        [{:option, :normalization, true}]

      String.starts_with?(line, "[strength ") ->
        value =
          line
          |> String.trim_leading("[strength ")
          |> String.trim_trailing("]")
          |> String.trim()

        case value do
          "1" -> [{:option, :strength, :primary}]
          "2" -> [{:option, :strength, :secondary}]
          "3" -> [{:option, :strength, :tertiary}]
          "4" -> [{:option, :strength, :quaternary}]
          _ -> []
        end

      String.starts_with?(line, "[reorder ") ->
        codes =
          line
          |> String.trim_leading("[reorder ")
          |> String.trim_trailing("]")
          |> String.split()
          |> Enum.map(&String.to_atom/1)

        [{:option, :reorder, codes}]

      String.starts_with?(line, "[suppressContractions") ->
        chars = parse_suppress_contractions(line)
        [{:option, :suppress_contractions, chars}]

      # Ordering rules — strip bidi marks before checking
      String.starts_with?(line, "&") or String.starts_with?(strip_bidi_marks(line), "&") ->
        Rules.parse_chain(line)

      true ->
        []
    end
  end

  defp parse_suppress_contractions(line) do
    # Format: [suppressContractions [chars-or-ranges]]
    # Extract the content between the inner brackets
    case Regex.run(~r/\[suppressContractions\s+\[(.+)\]\]/, line) do
      [_, content] ->
        content
        |> decode_unicode_escapes()
        |> expand_ranges()

      nil ->
        []
    end
  end

  defp decode_unicode_escapes(str) do
    Regex.replace(~r/\\u([0-9A-Fa-f]{4})/, str, fn _full, hex ->
      <<String.to_integer(hex, 16)::utf8>>
    end)
  end

  defp expand_ranges(str) do
    # Split by spaces, then expand any X-Y ranges into individual codepoints
    str
    |> String.split(~r/\s+/, trim: true)
    |> Enum.flat_map(fn token ->
      case String.split(token, "-", parts: 2) do
        [from, to] -> expand_range_token(token, from, to)
        [single] -> String.to_charlist(single)
      end
    end)
  end

  defp expand_range_token(token, from, to) do
    from_cp = from |> String.to_charlist() |> List.first()
    to_cp = to |> String.to_charlist() |> List.first()

    if from_cp && to_cp && to_cp >= from_cp do
      Enum.to_list(from_cp..to_cp)
    else
      String.to_charlist(token)
    end
  end

  defp apply_operations(ops) do
    Table.ensure_loaded()

    {overlay, _state} =
      ops
      |> Enum.with_index()
      |> Enum.reduce({%{}, nil}, fn {op, index}, {overlay, state} ->
        apply_operation(op, index, overlay, state)
      end)

    overlay
  end

  # The state is `{:after, elements, insertion}`: the elements of the
  # position the next relation is placed after, and, when that position
  # was set by a reset, the reset's insertion component (see
  # `@last_regular_position`), or `nil` after a relation. A reset is
  # mapped according to the rules applied so far, as TR35 has it, so
  # `&cs<<<ccs/cs` resets to the Hungarian letter cs.
  defp apply_operation({:reset, cps}, index, overlay, _state) do
    {overlay, {:after, current_elements(cps, overlay), -index}}
  end

  defp apply_operation({:reset_before, level, cps}, index, overlay, _state) do
    adjusted = adjust_before(current_elements(cps, overlay), level)
    {overlay, {:after, adjusted, -index}}
  end

  # Positional anchors like `&[last regular]` or `&[first primary
  # ignorable]` insert the rules that follow at a boundary of the primary
  # weights; see `synthetic_anchor_elements/1`.
  defp apply_operation({:reset_special, anchor_str}, index, overlay, _state) do
    {overlay, {:after, synthetic_anchor_elements(anchor_str), -index}}
  end

  # A relation with an extension string (TR35 "Expansions"): the relation
  # string's elements are placed at `level` after the current position, as
  # for any relation, and the extension's elements, as they are mapped so
  # far, are appended unchanged. Only the regular elements are the position
  # for the next relation. `&虫<重庆/庆` places 重庆 primary-after 虫,
  # followed by the elements of 庆, and `&cs<<<ccs/cs` makes Hungarian ccs a
  # tertiary variant of cs followed by cs.
  defp apply_operation(
         {:identical, target_cps, extension_cps},
         _index,
         overlay,
         {:after, anchor_elements, _insertion} = state
       ) do
    key = Parser.codepoints_to_key(target_cps)
    elements = anchor_elements ++ extension_elements(extension_cps, overlay)

    {Map.put(overlay, key, elements), state}
  end

  defp apply_operation(
         {level, target_cps, extension_cps},
         _index,
         overlay,
         {:after, anchor_elements, insertion}
       )
       when level in [:primary, :secondary, :tertiary, :quaternary] do
    regular_elements = compute_tailored_elements(anchor_elements, level, insertion)
    key = Parser.codepoints_to_key(target_cps)
    elements = regular_elements ++ extension_elements(extension_cps, overlay)

    {Map.put(overlay, key, elements), {:after, regular_elements, nil}}
  end

  defp apply_operation({level, _target_cps, _extension_cps}, _index, overlay, nil)
       when level in [:primary, :secondary, :tertiary, :quaternary, :identical] do
    {overlay, nil}
  end

  # Identical (=): the target takes the position's elements, and the
  # position is unchanged for the next relation.
  defp apply_operation({:identical, cps}, _index, overlay, {:after, anchor_elements, _} = state) do
    key = Parser.codepoints_to_key(cps)
    {Map.put(overlay, key, anchor_elements), state}
  end

  defp apply_operation({:identical, _cps}, _index, overlay, nil) do
    {overlay, nil}
  end

  defp apply_operation({level, cps}, _index, overlay, {:after, anchor_elements, insertion})
       when level in [:primary, :secondary, :tertiary, :quaternary] do
    new_elements = compute_tailored_elements(anchor_elements, level, insertion)
    key = Parser.codepoints_to_key(cps)
    {Map.put(overlay, key, new_elements), {:after, new_elements, nil}}
  end

  defp apply_operation({level, _cps}, _index, overlay, nil)
       when level in [:primary, :secondary, :tertiary, :quaternary] do
    {overlay, nil}
  end

  # A relation with a prefix (TR35 "Context Before") is placed as any
  # relation is, and the next relation is placed after it, but its mapping
  # holds only after the prefix, so it is written under a context key that
  # `build_tailoring/1` moves to the contexts table once positions are
  # encoded.
  defp apply_operation(
         {:prefix, prefix_cps, :identical, target_cps, extension_cps},
         _index,
         overlay,
         {:after, anchor_elements, _insertion} = state
       ) do
    elements = anchor_elements ++ optional_extension_elements(extension_cps, overlay)

    {Map.put(overlay, {:context, prefix_cps, target_cps}, elements), state}
  end

  defp apply_operation(
         {:prefix, prefix_cps, level, target_cps, extension_cps},
         _index,
         overlay,
         {:after, anchor_elements, insertion}
       ) do
    regular_elements = compute_tailored_elements(anchor_elements, level, insertion)
    elements = regular_elements ++ optional_extension_elements(extension_cps, overlay)

    {Map.put(overlay, {:context, prefix_cps, target_cps}, elements),
     {:after, regular_elements, nil}}
  end

  defp apply_operation(
         {:prefix, _prefix_cps, _level, _target_cps, _extension_cps},
         _index,
         overlay,
         nil
       ) do
    {overlay, nil}
  end

  defp apply_operation(other, _index, overlay, state) do
    require Logger

    Logger.debug(
      "Unhandled tailoring operation: #{inspect(other, limit: 3, printable_limit: 120)}",
      domain: [:localize]
    )

    {overlay, state}
  end

  # A reset's elements as the rules applied so far map it: the tailored
  # elements of the string, whose overlay key is its NFD form, or else
  # those of the base table.
  defp current_elements(cps, overlay) do
    key =
      cps
      |> List.to_string()
      |> :unicode.characters_to_nfd_binary()
      |> String.to_charlist()
      |> Parser.codepoints_to_key()

    case Map.get(overlay, key) do
      nil -> lookup_elements(cps)
      elements -> elements
    end
  end

  # The extension's elements as the tailoring maps them so far: the whole
  # extension if it is tailored, else each code point's tailored or base
  # elements.
  defp extension_elements(cps, overlay) do
    case Map.get(overlay, Parser.codepoints_to_key(cps)) do
      nil -> Enum.flat_map(cps, &codepoint_elements(&1, overlay))
      elements -> elements
    end
  end

  defp optional_extension_elements(nil, _overlay) do
    []
  end

  defp optional_extension_elements(cps, overlay) do
    extension_elements(cps, overlay)
  end

  defp codepoint_elements(cp, overlay) do
    case Map.get(overlay, Parser.codepoints_to_key([cp])) do
      nil -> lookup_elements([cp])
      elements -> elements
    end
  end

  defp lookup_elements(cps) do
    case Table.lookup(cps) do
      {:ok, elements} ->
        elements

      :unmapped ->
        Enum.flat_map(cps, &lookup_single_codepoint/1)
    end
  end

  defp lookup_single_codepoint(cp) do
    case Table.lookup(cp) do
      {:ok, elements} -> elements
      :unmapped -> [Element.new(0, 0x0020, 0x0002)]
    end
  end

  defp adjust_before([], _level), do: [Element.new(0, 0x0020, 0x0002)]

  defp adjust_before(elements, level) do
    {init, [last]} = Enum.split(elements, -1)
    init ++ [weight_before(last, level)]
  end

  defp weight_before(element, 1) do
    {p, s, t, v} = weights(element)
    {primary_before(p), s, t, v}
  end

  defp weight_before(element, 2) do
    {p, s, t, v} = weights(element)
    {p, s - 1, t, v}
  end

  defp weight_before(element, 3) do
    {p, s, t, v} = weights(element)
    {p, s, t - 1, v}
  end

  defp compute_tailored_elements([], level, _insertion) do
    # Fallback for unmapped anchors — use a synthetic element
    case level do
      :primary -> [Element.new(1, 0x0020, 0x0002)]
      :secondary -> [Element.new(0, 0x0021, 0x0002)]
      :tertiary -> [Element.new(0, 0x0020, 0x0003)]
      :quaternary -> [Element.put_quaternary(Element.new(0, 0x0020, 0x0002), 1)]
    end
  end

  # TR35 Orderings: the weight of the relation's level is incremented, and
  # the weights of the lower levels are reset to common.
  defp compute_tailored_elements(anchor_elements, level, insertion) do
    {init, [last]} = Enum.split(anchor_elements, -1)
    init ++ [weight_after(last, level, insertion)]
  end

  defp weight_after(element, :primary, insertion) do
    {p, _s, _t, v} = weights(element)
    {primary_after(p, insertion), 0x0020, 0x0002, v}
  end

  defp weight_after(element, :secondary, _insertion) do
    {p, s, _t, v} = weights(element)
    {p, s + 1, 0x0002, v}
  end

  defp weight_after(element, :tertiary, _insertion) do
    {p, s, t, v} = weights(element)
    {p, s, t + 1, v}
  end

  defp weight_after(element, :quaternary, _insertion) do
    {p, s, t, v} = weights(element)
    {p, s, t, v, quaternary_steps(element) + 1}
  end

  # An element's weights above the quaternary level, with its quaternary
  # weight reset to common. The primary may be a `{:tailored, path}`
  # position, which `Element` does not read.
  defp weights(element) do
    {elem(element, 0), elem(element, 1), elem(element, 2), elem(element, 3)}
  end

  defp quaternary_steps(element) when tuple_size(element) == 5 do
    elem(element, 4)
  end

  defp quaternary_steps(_element) do
    0
  end

  # The primary after a position: the next sibling after a relation, a new
  # child below it after a reset. A base weight is followed by the next.
  defp primary_after({:tailored, path}, nil) do
    {init, [last]} = Enum.split(path, -1)
    {:tailored, init ++ [last + 1]}
  end

  defp primary_after({:tailored, path}, insertion) do
    {:tailored, path ++ [insertion, 1]}
  end

  defp primary_after(primary, _insertion) do
    primary + 1
  end

  # The primary just before a position: after every descendant of the
  # previous sibling, which `:infinity`, sorting after every integer, gives.
  defp primary_before({:tailored, path}) do
    {init, [last]} = Enum.split(path, -1)
    {:tailored, init ++ [last - 1, :infinity]}
  end

  defp primary_before(primary) do
    primary - 1
  end

  # Numbers the positions in order and writes each as a lead and a trail.
  defp encode_positions(overlay) do
    numbers =
      for {_key, elements} <- overlay,
          element <- elements,
          {:tailored, path} <- [elem(element, 0)],
          uniq: true do
        path
      end
      |> Enum.sort()
      |> Enum.with_index()
      |> Map.new()

    Map.new(overlay, fn {key, elements} ->
      {key, Enum.flat_map(elements, &encode_primary(&1, numbers))}
    end)
  end

  # The lead is bounded so that the pair never reaches the implicit Han
  # weights. The lead carries the secondary, tertiary and quaternary
  # weights.
  defp encode_primary(element, numbers) do
    encode_primary(elem(element, 0), element, numbers)
  end

  defp encode_primary({:tailored, path}, element, numbers) do
    number = Map.fetch!(numbers, path)
    lead = min(@tailored_first_lead + div(number, @tailored_trail_span), @tailored_last_lead)
    trail = @tailored_trail_base + rem(number, @tailored_trail_span)
    variable = elem(element, 3)

    [put_elem(element, 0, lead), {trail, 0, 0, variable}]
  end

  defp encode_primary(_primary, element, _numbers) do
    [element]
  end

  # One branch per CLDR logical-position anchor ([first/last regular,
  # primary/secondary/tertiary ignorable]).
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  defp synthetic_anchor_elements(str) do
    primary =
      cond do
        String.contains?(str, "[last regular]") ->
          @last_regular_position

        String.contains?(str, "[first regular]") ->
          @synthetic_first_regular

        String.contains?(str, "[last primary ignorable]") ->
          @synthetic_last_primary_ignorable

        String.contains?(str, "[first primary ignorable]") ->
          @synthetic_first_primary_ignorable

        String.contains?(str, "[last secondary ignorable]") ->
          @synthetic_last_secondary_ignorable

        String.contains?(str, "[first secondary ignorable]") ->
          @synthetic_first_secondary_ignorable

        String.contains?(str, "[last tertiary ignorable]") ->
          @synthetic_last_tertiary_ignorable

        String.contains?(str, "[first tertiary ignorable]") ->
          @synthetic_first_tertiary_ignorable

        true ->
          @last_regular_position
      end

    [Element.new(primary, 0x0020, 0x0002)]
  end
end
