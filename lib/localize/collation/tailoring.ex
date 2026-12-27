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

  alias Localize.Collation.{Element, Table, Variable}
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

  @first_currency [0xFDD1, 0x20AC]

  # The logical reset positions a reset may name.
  @logical_positions [
    "first tertiary ignorable",
    "last tertiary ignorable",
    "first secondary ignorable",
    "last secondary ignorable",
    "first primary ignorable",
    "last primary ignorable",
    "first regular",
    "last regular"
  ]

  # `FractionalUCA.txt` constructs the secondary ignorable positions as
  # `[,, 3D 02]`, a tertiary weight above that of every primary and secondary
  # element (UCA well-formedness condition 2); the root's tertiary weights
  # end at 0x1F.
  @secondary_ignorable_tertiary 0x0020

  # The highest secondary weight of a primary element (the common weight)
  # and the highest tertiary weight of a primary or secondary element in
  # the root, the floors a weight after a weight of 0 is placed above.
  @secondary_floor 0x0020

  @tertiary_floor 0x001F

  # Added to the rank of a primary position before a root weight; see
  # `before_rank/1`.
  @before_primary_rank 0x8000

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
  # A tag with a `-u-va-` variant whose locale has collation data of its
  # own takes that chain: `en-US-u-va-posix`, and `en-US-POSIX`, which
  # TR35 converts to it, take `en_US_POSIX`'s rules. A tag naming a locale
  # that has collation data but no main data in Localize, such as `cu`,
  # which validates to the root, takes that locale's chain, found by its
  # requested language as TR35's resource bundle lookup finds it.
  @spec collation_chain(Localize.LanguageTag.t()) :: [atom(), ...]
  def collation_chain(%Localize.LanguageTag{} = language_tag) do
    inheritance = inheritance()

    case chain_key(inheritance, language_tag) do
      {:variant, key} -> Map.fetch!(inheritance.variant_chains, key)
      {:language, key} -> Map.fetch!(inheritance.language_chains, key)
      {:locale, locale_id} -> Map.get(inheritance.chains, locale_id, [:und])
    end
  end

  @doc false
  # The collation type CLDR makes a validated tag's default: the
  # `defaultCollation` of the first locale on its collation chain that
  # declares one, such as `:pinyin` for `zh` and `:stroke` for `zh-Hant`.
  @spec default_type(Localize.LanguageTag.t()) :: atom()
  def default_type(%Localize.LanguageTag{} = language_tag) do
    inheritance = inheritance()

    case chain_key(inheritance, language_tag) do
      {:variant, key} -> Map.get(inheritance.variant_default_types, key, :standard)
      {:language, key} -> Map.get(inheritance.language_default_types, key, :standard)
      {:locale, locale_id} -> Map.get(inheritance.default_types, locale_id, :standard)
    end
  end

  @doc false
  # The order of the Han characters a collation type does not list. CLDR's
  # `unihan` types are written for the radical-stroke order (TR35 "Root Data
  # Files"); the root and every other type have UCA's implicit weights.
  @spec han_ordering(atom()) :: :implicit | :radical_stroke
  def han_ordering(:unihan) do
    :radical_stroke
  end

  def han_ordering(_type) do
    :implicit
  end

  @doc false
  # The collation type a request for `type` is answered with, by TR35's
  # "Collation Type Fallback": the type itself where a locale on the tag's
  # collation chain has it, then `:search` for one that starts with "search",
  # then the locale's default type, then `:standard`, which is the root's own
  # order where no locale tailors it. So `da-u-co-phonebk` collates as `da`.
  @spec available_type(Localize.LanguageTag.t(), atom()) :: atom()
  def available_type(%Localize.LanguageTag{}, :standard) do
    :standard
  end

  def available_type(%Localize.LanguageTag{} = language_tag, type) do
    tailorings = tailorings()
    chain = collation_chain(language_tag)

    [type | fallback_types(language_tag, type)]
    |> Enum.take_while(&(&1 != :standard))
    |> Enum.find(:standard, fn type ->
      Enum.any?(chain, &Map.has_key?(tailorings, {&1, type}))
    end)
  end

  defp fallback_types(language_tag, type) do
    default_type = default_type(language_tag)

    if String.starts_with?(Atom.to_string(type), "search") do
      [:search, default_type]
    else
      [default_type]
    end
  end

  defp chain_key(inheritance, %Localize.LanguageTag{matched_locale_id: locale_id} = language_tag) do
    # The variant chains are keyed by the id and the variant.
    # credo:disable-for-next-line Localize.Credo.LocaleIdPassedOn
    variant_key = {locale_id, locale_variant(language_tag)}

    if Map.has_key?(inheritance.variant_chains, variant_key) do
      {:variant, variant_key}
    else
      language_or_locale_key(inheritance.language_chains, language_tag)
    end
  end

  # A locale with collation data but no main data names a language alone,
  # so the data pass keyed its chain by that language: the request's own
  # language, not its likely one, finds it, as TR35's bundle lookup
  # truncates `cu-RU` to `cu` while `und-Glag`, whose likely language is
  # `cu`, truncates to the root.
  defp language_or_locale_key(
         language_chains,
         %Localize.LanguageTag{language: language} = language_tag
       )
       when is_map_key(language_chains, language) do
    case Localize.LanguageTag.requested_subtags(language_tag) do
      {:ok, {^language, _script, _territory, _variants}} -> {:language, language}
      _other -> {:locale, language_tag.matched_locale_id}
    end
  end

  defp language_or_locale_key(_language_chains, %Localize.LanguageTag{} = language_tag) do
    {:locale, language_tag.matched_locale_id}
  end

  defp locale_variant(%Localize.LanguageTag{locale: %Localize.LanguageTag.U{va: variant}}) do
    variant
  end

  defp locale_variant(%Localize.LanguageTag{}) do
    nil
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
  # longest prefix first. They include the root's (`Table.merge_contexts/2`).
  # `nil` when there is no tailoring, where element production reads the
  # root's.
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
      :unset -> cache_tailoring(cache_key, rules, type)
      cached -> cached
    end
  end

  defp cache_tailoring(cache_key, rules, type) do
    result =
      rules
      |> build_tailoring(type)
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
        if String.starts_with?(line, "#") do
          ""
        else
          line
        end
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
  defp accumulate_rule_line(true, line, acc, nil) do
    {acc, line}
  end

  defp accumulate_rule_line(true, line, acc, previous) do
    {acc, previous <> line}
  end

  defp accumulate_rule_line(false, line, acc, nil) do
    {acc, line}
  end

  defp accumulate_rule_line(false, line, acc, previous) do
    {[previous | acc], line}
  end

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

  defp build_tailoring(rules_str, type) do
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
      |> apply_operations(han_ordering(type))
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

  # The tailoring's prefix mappings with the root's, which it keeps as it
  # keeps every root mapping it does not change (`Table.context_table/1`).
  defp context_table(contexts) do
    mappings =
      for {{:context, prefix, string}, elements} <- contexts do
        {prefix, string, elements}
      end

    mappings
    |> Table.context_table()
    |> Table.merge_contexts(Table.contexts())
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

  defp apply_operations(ops, han_ordering) do
    Table.ensure_loaded()

    {overlay, _state} =
      ops
      |> Enum.with_index()
      |> Enum.reduce({%{}, nil}, fn {op, index}, {overlay, state} ->
        apply_operation(op, index, overlay, state, han_ordering)
      end)

    overlay
  end

  # The state is `{:after, elements, insertion}`: the elements of the
  # position the next relation is placed after, and, when that position
  # was set by a reset, the reset's insertion component (see
  # `@last_regular_position`), or `nil` after a relation. A reset is
  # mapped according to the rules applied so far, as TR35 has it, so
  # `&cs<<<ccs/cs` resets to the Hungarian letter cs.
  defp apply_operation({:reset, cps}, index, overlay, _state, han_ordering) do
    {overlay, {:after, current_elements(cps, overlay, han_ordering), -index}}
  end

  defp apply_operation({:reset_before, level, cps}, index, overlay, _state, han_ordering) do
    adjusted = adjust_before(current_elements(cps, overlay, han_ordering), level)
    {overlay, {:after, adjusted, -index}}
  end

  # Positional anchors like `&[last regular]` or `&[first primary
  # ignorable]` insert the rules that follow at a boundary of the primary
  # weights; see `synthetic_anchor_elements/1`.
  defp apply_operation({:reset_special, anchor_str}, index, overlay, _state, _han_ordering) do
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
         {:after, anchor_elements, _insertion} = state,
         han_ordering
       ) do
    key = Parser.codepoints_to_key(target_cps)

    elements =
      cased(anchor_elements, target_cps) ++
        extension_elements(extension_cps, overlay, han_ordering)

    {Map.put(overlay, key, elements), state}
  end

  defp apply_operation(
         {level, target_cps, extension_cps},
         index,
         overlay,
         {:after, anchor_elements, insertion},
         han_ordering
       )
       when level in [:primary, :secondary, :tertiary, :quaternary] do
    regular_elements = compute_tailored_elements(anchor_elements, level, insertion, index)
    key = Parser.codepoints_to_key(target_cps)

    elements =
      cased(regular_elements, target_cps) ++
        extension_elements(extension_cps, overlay, han_ordering)

    {Map.put(overlay, key, elements), {:after, regular_elements, nil}}
  end

  defp apply_operation({level, _target_cps, _extension_cps}, _index, overlay, nil, _han_ordering)
       when level in [:primary, :secondary, :tertiary, :quaternary, :identical] do
    {overlay, nil}
  end

  # Identical (=): the target takes the position's elements, and the
  # position is unchanged for the next relation.
  defp apply_operation(
         {:identical, cps},
         _index,
         overlay,
         {:after, anchor_elements, _} = state,
         _han_ordering
       ) do
    key = Parser.codepoints_to_key(cps)
    {Map.put(overlay, key, cased(anchor_elements, cps)), state}
  end

  defp apply_operation({:identical, _cps}, _index, overlay, nil, _han_ordering) do
    {overlay, nil}
  end

  defp apply_operation(
         {level, cps},
         index,
         overlay,
         {:after, anchor_elements, insertion},
         _han_ordering
       )
       when level in [:primary, :secondary, :tertiary, :quaternary] do
    new_elements = compute_tailored_elements(anchor_elements, level, insertion, index)
    key = Parser.codepoints_to_key(cps)
    {Map.put(overlay, key, cased(new_elements, cps)), {:after, new_elements, nil}}
  end

  defp apply_operation({level, _cps}, _index, overlay, nil, _han_ordering)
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
         {:after, anchor_elements, _insertion} = state,
         han_ordering
       ) do
    elements =
      cased(anchor_elements, target_cps) ++
        optional_extension_elements(extension_cps, overlay, han_ordering)

    {Map.put(overlay, {:context, prefix_cps, target_cps}, elements), state}
  end

  defp apply_operation(
         {:prefix, prefix_cps, level, target_cps, extension_cps},
         index,
         overlay,
         {:after, anchor_elements, insertion},
         han_ordering
       ) do
    regular_elements = compute_tailored_elements(anchor_elements, level, insertion, index)

    elements =
      cased(regular_elements, target_cps) ++
        optional_extension_elements(extension_cps, overlay, han_ordering)

    {Map.put(overlay, {:context, prefix_cps, target_cps}, elements),
     {:after, regular_elements, nil}}
  end

  defp apply_operation(
         {:prefix, _prefix_cps, _level, _target_cps, _extension_cps},
         _index,
         overlay,
         nil,
         _han_ordering
       ) do
    {overlay, nil}
  end

  defp apply_operation(other, _index, overlay, state, _han_ordering) do
    require Logger

    Logger.debug(
      "Unhandled tailoring operation: #{inspect(other, limit: 3, printable_limit: 120)}",
      domain: [:localize]
    )

    {overlay, state}
  end

  # A reset's elements as the rules applied so far map it (TR35 Orderings),
  # read in NFD, the form of the overlay's keys. A relation recomputes the
  # case values of the elements it takes, so they are left off.
  defp current_elements(cps, overlay, han_ordering) do
    cps
    |> nfd_codepoints()
    |> mapped_elements(overlay, han_ordering)
    |> Enum.map(&uncased/1)
  end

  defp nfd_codepoints(cps) do
    cps
    |> List.to_string()
    |> :unicode.characters_to_nfd_binary()
    |> String.to_charlist()
  end

  # TR35 Case Parameters, Tailored Strings: a tailored string's case values
  # come from its root elements, not from its position. Its primary
  # elements take the root primary elements' values in order, the last
  # taking the remaining ones together; secondary elements are uncased and
  # tertiary elements upper case. Each element is held as `{:cased,
  # case_value, element}` until `encode_element/3` writes the value. A
  # continuation element (a primary weight alone) and a completely
  # ignorable one take none.
  defp cased(regular_elements, target_cps) do
    root_cases =
      for element <- mapped_elements(nfd_codepoints(target_cps), %{}, :implicit),
          element_kind(element) == :primary do
        Element.case_value(element)
      end

    primary_count = Enum.count(regular_elements, &(element_kind(&1) == :primary))
    cases = distribute_cases(root_cases, primary_count)

    {elements, _cases} = Enum.map_reduce(regular_elements, cases, &case_element/2)
    elements
  end

  defp element_kind(element) do
    cond do
      elem(element, 0) != 0 and (elem(element, 1) != 0 or elem(element, 2) != 0) -> :primary
      elem(element, 0) != 0 -> :continuation
      elem(element, 1) != 0 -> :secondary
      elem(element, 2) != 0 -> :tertiary
      true -> :ignorable
    end
  end

  defp distribute_cases(root_cases, count) when length(root_cases) <= count do
    root_cases ++ List.duplicate(:lower, count - length(root_cases))
  end

  defp distribute_cases(_root_cases, 0) do
    []
  end

  defp distribute_cases(root_cases, count) do
    {copied, remaining} = Enum.split(root_cases, count - 1)
    copied ++ [combined_case(Enum.uniq(remaining))]
  end

  defp combined_case([:lower]) do
    :lower
  end

  defp combined_case([:upper]) do
    :upper
  end

  defp combined_case(_cases) do
    :mixed
  end

  defp case_element(element, cases) do
    case_element(element_kind(element), element, cases)
  end

  defp case_element(:primary, element, [case_value | cases]) do
    {{:cased, case_value, element}, cases}
  end

  defp case_element(:secondary, element, cases) do
    {{:cased, :lower, element}, cases}
  end

  defp case_element(:tertiary, element, cases) do
    {{:cased, :upper, element}, cases}
  end

  defp case_element(_kind, element, cases) do
    {element, cases}
  end

  defp uncased({:cased, _case_value, element}) do
    element
  end

  defp uncased(element) do
    element
  end

  defp extension_elements(cps, overlay, han_ordering) do
    mapped_elements(cps, overlay, han_ordering)
  end

  # A string's elements as the rules applied so far map it: at each
  # position the longest string the tailoring or the base table maps, so
  # `&ক্অ=ক` finds the tailored ক্ before অ.
  defp mapped_elements(cps, overlay, han_ordering) do
    mapped_elements(cps, overlay, han_ordering, [])
  end

  # A prefix mapping applies before the longest mapping, as it does in
  # element production: in `L·L` the middle dot after `L` is a secondary
  # difference, and in `ko`'s `searchjl` the second ᄀ of `&ᄀᄀ=ᄁ` is by the
  # rule `ᄀ|ᄀ` before it. The history holds the consumed code points most
  # recent first.
  defp mapped_elements([], _overlay, _han_ordering, _history) do
    []
  end

  defp mapped_elements(cps, overlay, han_ordering, history) do
    {length, elements} =
      context_mapping(cps, overlay, history) ||
        longest_mapping(cps, length(cps), overlay, han_ordering)

    {consumed, remaining} = Enum.split(cps, length)
    history = Enum.reverse(consumed, history)
    elements ++ mapped_elements(remaining, overlay, han_ordering, history)
  end

  defp context_mapping(_cps, _overlay, []) do
    nil
  end

  defp context_mapping(cps, overlay, history) do
    tailored_context(cps, overlay, history) || root_context(cps, history)
  end

  defp tailored_context(cps, overlay, history) do
    keys =
      for prefix_length <- length(history)..1//-1, string_length <- length(cps)..1//-1 do
        prefix =
          history
          |> Enum.take(prefix_length)
          |> Enum.reverse()

        {:context, prefix, Enum.take(cps, string_length)}
      end

    case Enum.find(keys, &is_map_key(overlay, &1)) do
      {:context, _prefix, string} = key -> {length(string), Map.fetch!(overlay, key)}
      nil -> nil
    end
  end

  defp root_context(cps, history) do
    case Table.context_match(cps, Table.contexts(), history) do
      {string, elements, _remaining} -> {length(string), elements}
      nil -> nil
    end
  end

  defp longest_mapping([cp | _rest], 1, overlay, han_ordering) do
    case mapping([cp], overlay) do
      {:ok, elements} -> {1, elements}
      :unmapped -> {1, unlisted_elements(cp, han_ordering)}
    end
  end

  defp longest_mapping(cps, length, overlay, han_ordering) do
    case mapping(Enum.take(cps, length), overlay) do
      {:ok, elements} -> {length, elements}
      :unmapped -> longest_mapping(cps, length - 1, overlay, han_ordering)
    end
  end

  # U+FDD1 before the euro sign names the start of the currency symbols
  # (`FractionalUCA.txt`, "CURRENCY first primary"), where CLDR's emoji
  # collation puts the emoji.
  defp mapping(@first_currency, _overlay) do
    {_first_symbol, last_symbol} = Variable.primary_range(:symbol)
    {:ok, [Element.new(last_symbol + 1, 0x0020, 0x0002)]}
  end

  defp mapping(cps, overlay) do
    case Map.get(overlay, Parser.codepoints_to_key(cps)) do
      nil -> Table.lookup(cps)
      elements -> {:ok, elements}
    end
  end

  defp optional_extension_elements(nil, _overlay, _han_ordering) do
    []
  end

  defp optional_extension_elements(cps, overlay, han_ordering) do
    extension_elements(cps, overlay, han_ordering)
  end

  defp unlisted_elements(codepoint, han_ordering) do
    case Table.lookup(codepoint) do
      {:ok, elements} -> elements
      :unmapped -> Table.unmapped_elements(codepoint, han_ordering)
    end
  end

  # A reset before a string modifies its last element at least as strong
  # as the reset, as a relation does (see `modified_element/2`).
  defp adjust_before(elements, level) do
    {init, last} = modified_element(elements, before_level(level))
    init ++ [weight_before(last, level)]
  end

  defp before_level(1) do
    :primary
  end

  defp before_level(2) do
    :secondary
  end

  defp before_level(3) do
    :tertiary
  end

  defp weight_before(element, level) do
    element
    |> weights()
    |> put_elem(level - 1, position_before(elem(element, level - 1)))
  end

  # TR35 Orderings: the element a relation modifies is the last whose
  # strength is at least the operator's, and the elements after it are
  # removed; with no such element the position is a single completely
  # ignorable element. `&ae<x` modifies the element of e, and a relation
  # after a letter with a combining mark drops the mark's element.
  defp modified_element(elements, level) do
    reversed_index =
      elements
      |> Enum.reverse()
      |> Enum.find_index(&at_least?(&1, level))

    if is_nil(reversed_index) do
      {[], Element.new(0, 0, 0)}
    else
      index = length(elements) - 1 - reversed_index
      {Enum.take(elements, index), Enum.at(elements, index)}
    end
  end

  defp at_least?(element, :primary) do
    elem(element, 0) != 0
  end

  defp at_least?(element, :secondary) do
    elem(element, 0) != 0 or elem(element, 1) != 0
  end

  defp at_least?(element, _level) do
    elem(element, 0) != 0 or elem(element, 1) != 0 or elem(element, 2) != 0
  end

  # TR35 Orderings: the weight of the relation's level is incremented, and
  # the weights of the lower levels are reset to common.
  defp compute_tailored_elements(anchor_elements, level, insertion, index) do
    {init, last} = modified_element(anchor_elements, level)
    init ++ [weight_after(last, level, insertion, index)]
  end

  defp weight_after(element, :primary, insertion, index) do
    {p, _s, _t, v} = weights(element)
    {position_after(p, insertion, index), 0x0020, 0x0002, v}
  end

  defp weight_after(element, :secondary, insertion, index) do
    {p, s, _t, v} = weights(element)
    {p, position_after(weight_floor(s, @secondary_floor), insertion, index), 0x0002, v}
  end

  defp weight_after(element, :tertiary, insertion, index) do
    {p, s, t, v} = weights(element)
    {p, s, position_after(weight_floor(t, @tertiary_floor), insertion, index), v}
  end

  defp weight_after(element, :quaternary, _insertion, _index) do
    {p, s, t, v} = weights(element)
    {p, s, t, v, quaternary_steps(element) + 1}
  end

  # UCA well-formedness condition 2: a secondary weight of an element with
  # no primary weight is above that of every primary element, and a
  # tertiary weight of one with no secondary weight above that of every
  # primary and secondary element. So a weight placed after a weight of 0,
  # as after `[first secondary ignorable]` or `[last tertiary ignorable]`,
  # is placed after the floor of its level instead, as ICU places it.
  defp weight_floor(0, floor) do
    floor
  end

  defp weight_floor(weight, _floor) do
    weight
  end

  # An element's weights above the quaternary level, with its quaternary
  # weight reset to common. A weight may be a position (see
  # `position_after/3`), which `Element` does not read.
  defp weights(element) do
    {elem(element, 0), elem(element, 1), elem(element, 2), elem(element, 3)}
  end

  defp quaternary_steps(element) when tuple_size(element) == 5 do
    elem(element, 4)
  end

  defp quaternary_steps(_element) do
    0
  end

  # TR35 Orderings: a new weight lies above its position's and below the
  # next weight at its level. So a weight placed after a root weight `w`
  # is a position `{:sub, w, path}`, which sorts above `w` and below every
  # root weight above it, and `{:tailored, path}` is the same below the
  # first regular primary (see `@last_regular_position`). After a relation
  # the position is the next sibling; after a reset it is a new child,
  # `path ++ [insertion, 1]`; after a root weight it is a child numbered by
  # the reset, or by the relation's own index when no reset set one, so a
  # later insertion at the same place sorts before an earlier one.
  defp position_after({:tailored, path}, nil, _index) do
    {:tailored, next_sibling(path)}
  end

  defp position_after({:tailored, path}, insertion, _index) do
    {:tailored, path ++ [insertion, 1]}
  end

  defp position_after({:sub, base, path}, nil, _index) do
    {:sub, base, next_sibling(path)}
  end

  defp position_after({:sub, base, path}, insertion, _index) do
    {:sub, base, path ++ [insertion, 1]}
  end

  defp position_after(weight, nil, index) do
    {:sub, weight, [-index, 1]}
  end

  defp position_after(weight, insertion, _index) do
    {:sub, weight, [insertion, 1]}
  end

  # The position just before a weight: after every descendant of the
  # previous sibling, which `:infinity`, sorting after every integer, gives.
  # Before a root weight `w` that is a position after `w - 1`.
  defp position_before({:tailored, path}) do
    {:tailored, previous_sibling(path)}
  end

  defp position_before({:sub, base, path}) do
    {:sub, base, previous_sibling(path)}
  end

  defp position_before(weight) do
    {:sub, max(weight - 1, 0), [:infinity]}
  end

  defp next_sibling(path) do
    {init, [last]} = Enum.split(path, -1)
    init ++ [last + 1]
  end

  defp previous_sibling(path) do
    {init, [last]} = Enum.split(path, -1)
    init ++ [last - 1, :infinity]
  end

  # Writes each position as weights: a `{:sub, w, path}` as the root weight
  # `w` with a sub-weight, its rank among the positions after `w` at its
  # level, and a `{:tailored, path}` primary, numbered in order, as a lead
  # and a trail.
  defp encode_positions(overlay) do
    ranks = sub_ranks(overlay)

    numbers =
      for {_key, elements} <- overlay,
          element <- elements,
          {:tailored, path} <- [elem(uncased(element), 0)],
          uniq: true do
        path
      end
      |> Enum.sort()
      |> Enum.with_index()
      |> Map.new()

    Map.new(overlay, fn {key, elements} ->
      {key, Enum.flat_map(elements, &encode_element(&1, ranks, numbers))}
    end)
  end

  # A tailored primary encodes as a lead and a trail; the lead carries the
  # case value.
  defp encode_element({:cased, case_value, element}, ranks, numbers) do
    [lead | trail] = encode_element(element, ranks, numbers)
    [Element.put_case(lead, case_value) | trail]
  end

  # The primary is encoded first: a `{:tailored, path}` primary becomes a
  # lead weight, which carries the sub-weights, and a trail.
  defp encode_element(element, ranks, numbers) do
    [lead | trail] = encode_primary(element, numbers)
    [resolve_subs(lead, ranks) | trail]
  end

  defp sub_ranks(overlay) do
    for {_key, elements} <- overlay,
        element <- Enum.map(elements, &uncased/1),
        level <- 0..2,
        {:sub, base, path} <- [elem(element, level)],
        uniq: true do
      {level, base, path}
    end
    |> Enum.sort()
    |> Enum.chunk_by(fn {level, base, _path} -> {level, base} end)
    |> Enum.flat_map(&Enum.with_index(&1, 1))
    |> Map.new(&before_rank/1)
  end

  # A primary position before a root weight `w` is a position after `w - 1`
  # whose path starts with `:infinity`, so it ranks after every position
  # after `w - 1` itself. Its rank is raised by `@before_primary_rank`, which
  # keeps that order and marks it, so that reordering moves it with `w`'s
  # group, not `w - 1`'s: `&[before 1]ཀ<།` stays with Tibetan when `ཀ` is
  # the first Tibetan weight (see `Localize.Collation.Element.before_next_primary?/1`).
  defp before_rank({{0, _base, [:infinity | _rest]} = key, rank}) do
    {key, rank + @before_primary_rank}
  end

  defp before_rank(key_and_rank) do
    key_and_rank
  end

  defp resolve_subs(element, ranks) do
    {primary, primary_sub} = resolve_sub(elem(element, 0), 0, ranks)
    {secondary, secondary_sub} = resolve_sub(elem(element, 1), 1, ranks)
    {tertiary, tertiary_sub} = resolve_sub(elem(element, 2), 2, ranks)

    element
    |> put_elem(0, primary)
    |> put_elem(1, secondary)
    |> put_elem(2, tertiary)
    |> Element.put_subweights({primary_sub, secondary_sub, tertiary_sub})
  end

  defp resolve_sub({:sub, base, path}, level, ranks) do
    {base, Map.fetch!(ranks, {level, base, path})}
  end

  defp resolve_sub(weight, _level, _ranks) do
    {weight, 0}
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

  # The element a logical reset position stands for (TR35 Collation,
  # Logical Reset Positions: "Each of these special reset positions always
  # maps to a single collation element"). The ignorable positions are the
  # root's: no weights for the tertiary ignorables, a tertiary weight alone
  # for the secondary ignorables, and the first and last primary ignorable
  # elements for those. `[last regular]` is a position below the implicit
  # Han weights; see `@last_regular_position`.
  defp synthetic_anchor_elements(str) do
    position = Enum.find(@logical_positions, &String.contains?(str, "[#{&1}]"))
    logical_position_elements(position)
  end

  defp logical_position_elements("first regular") do
    [Element.new(@synthetic_first_regular, 0x0020, 0x0002)]
  end

  defp logical_position_elements("first primary ignorable") do
    {first, _last} = Table.primary_ignorable_secondaries()
    [Element.new(0, first, 0x0002)]
  end

  defp logical_position_elements("last primary ignorable") do
    {_first, last} = Table.primary_ignorable_secondaries()
    [Element.new(0, last, 0x0002)]
  end

  defp logical_position_elements(position)
       when position in ["first secondary ignorable", "last secondary ignorable"] do
    [Element.new(0, 0, @secondary_ignorable_tertiary)]
  end

  defp logical_position_elements(position)
       when position in ["first tertiary ignorable", "last tertiary ignorable"] do
    [Element.new(0, 0, 0)]
  end

  # A position rather than a weight, which `Element` does not take, as
  # `weight_after/4` writes one.
  defp logical_position_elements(_last_regular_or_unknown) do
    [{@last_regular_position, 0x0020, 0x0002, false}]
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = tailorings()
    _ = inheritance()
    :ok
  end
end
