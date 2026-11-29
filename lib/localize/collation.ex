defmodule Localize.Collation do
  @moduledoc """
  Implements the Unicode Collation Algorithm (UCA) as extended by CLDR.

  Collation is the general term for the process and function of
  determining the sorting order of strings of characters, for example for
  lists of strings presented to users, or in databases for sorting and selecting
  records.

  Collation varies by language, by application (some languages use special
  phonebook sorting), and other criteria (for example, phonetic vs. visual).

  CLDR provides collation data for many languages and styles. The data
  supports not only sorting but also language-sensitive searching and grouping
  under index headers. All CLDR collations are based on the [UCA] default order,
  with common modifications applied in the CLDR root collation, and further
  tailored for language and style as needed.

  ## Basic Usage

      # Compare two strings
      iex> Localize.Collation.compare("café", "cafe")
      :gt

      # Sort a list of strings
      iex> Localize.Collation.sort(["café", "cafe", "Cafe"])
      ["cafe", "Cafe", "café"]

      # Generate a sort key
      iex> key = Localize.Collation.sort_key("hello")
      iex> is_binary(key)
      true

      # With options
      iex> Localize.Collation.compare("a", "A", strength: :secondary)
      :eq

      # From BCP47 locale (ks-level2 = secondary strength, ignores case)
      iex> Localize.Collation.compare("a", "A", locale: "en-u-ks-level2")
      :eq

  ## Collation Options

  All BCP47 -u- extension collation keys are supported:

  * `strength` - `:primary`, `:secondary`, `:tertiary` (default), `:quaternary`, `:identical`.

  * `alternate` - `:non_ignorable` (default), `:shifted`.

  * `backwards` - `false` (default), `true` - reverse secondary weights (French).

  * `normalization` - `false` (default), `true` - NFD normalize input.

  * `case_level` - `false` (default), `true` - insert case-only level.

  * `case_first` - `false` (default), `:upper`, `:lower`.

  * `numeric` - `false` (default), `true` - numeric string comparison.

  * `reorder` - `[]` (default), list of script code atoms.

  * `max_variable` - `:punct` (default), `:space`, `:symbol`, `:currency`.

  * `ignore_accents` - `true` to ignore accent differences (sets strength to primary).

  * `ignore_case` - `true` to ignore case differences (sets strength to secondary).

  * `ignore_punctuation` - `true` to ignore punctuation and whitespace (sets alternate to shifted).

  * `casing` - `:sensitive`, `:insensitive` (convenience alias).

  * `backend` - `:nif` or `:elixir`. The default is `:elixir`.

  ## Return value convention

  Unlike the rest of Localize, the functions in this module return bare values rather than `{:ok, result}` tuples: `compare/3` returns `:lt`, `:eq` or `:gt` (the shape `Enum.sort/2` and friends expect for a comparator), `sort/2` returns the sorted list, and `sort_key/2` returns a binary. This deviation is deliberate — collation functions are designed to be passed directly to `Enum` and used in hot paths, where a wrapping tuple would defeat their purpose. Consistent with that design, unrecognised option values fall back to their defaults rather than producing an error.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.Collation.{
    Element,
    FastLatin,
    Han,
    ImplicitWeights,
    Nif,
    Normalizer,
    Options,
    Reorder,
    SortKey,
    Table,
    Variable
  }

  @doc """
  Compare two strings using the CLDR collation algorithm.

  ### Arguments

  * `string_a` - the first string to compare.

  * `string_b` - the second string to compare.

  * `options` - a keyword list of collation options, or a
    `Localize.Collation.Options` struct. A keyword list is validated on
    every call; to compare many strings, build the struct once with
    `Localize.Collation.Options.from_locale/1` or
    `Localize.Collation.Options.new/1` and pass it instead, which skips
    validation.

  ### Options

  * `:strength` - comparison level: `:primary`, `:secondary`, `:tertiary` (default),
    `:quaternary`, or `:identical`.

  * `:alternate` - variable weight handling: `:non_ignorable` (default) or `:shifted`.

  * `:backwards` - reverse secondary weights for French sorting: `false` (default) or `true`.

  * `:normalization` - NFD normalize input: `false` (default) or `true`.

  * `:case_level` - insert case-only comparison level: `false` (default) or `true`.

  * `:case_first` - case ordering: `false` (default), `:upper`, or `:lower`.

  * `:numeric` - numeric string comparison: `false` (default) or `true`.

  * `:reorder` - list of script code atoms to reorder: `[]` (default).

  * `:max_variable` - variable weight boundary: `:punct` (default), `:space`,
    `:symbol`, or `:currency`.

  * `:ignore_accents` - `true` to ignore accent differences.

  * `:ignore_case` - `true` to ignore case differences.

  * `:ignore_punctuation` - `true` to ignore punctuation and whitespace.

  * `:casing` - `:sensitive` or `:insensitive`.

  * `:locale` - a BCP47 locale string or a `Localize.LanguageTag` struct.

  * `:backend` - `:nif` or `:elixir`. The default is `:elixir`.

  ### Returns

  * `:lt` - if `string_a` sorts before `string_b`.

  * `:eq` - if `string_a` and `string_b` are equal at the given strength.

  * `:gt` - if `string_a` sorts after `string_b`.

  ### Examples

      iex> Localize.Collation.compare("cafe", "café")
      :lt

      iex> Localize.Collation.compare("a", "A", strength: :secondary)
      :eq

      iex> Localize.Collation.compare("a", "A", casing: :insensitive)
      :eq

  """
  @spec compare(String.t(), String.t(), keyword() | Options.t()) ::
          :lt | :eq | :gt | {:error, Exception.t()}
  def compare(string_a, string_b, options \\ [])

  # A keyword list is validated and resolved once, then compared with the
  # resolved struct, which is not validated again.
  def compare(string_a, string_b, options) when is_keyword_list(options) do
    with {:ok, options} <- resolve_options(options) do
      compare(string_a, string_b, options)
    end
  end

  def compare(string_a, string_b, %Options{} = options)
      when is_binary(string_a) and is_binary(string_b) do
    with :ok <- validate_utf8(string_a),
         :ok <- validate_utf8(string_b) do
      compare_strings(string_a, string_b, options)
    end
  end

  def compare(string_a, _string_b, %Options{}) when not is_binary(string_a) do
    {:error, Localize.Utils.Helpers.invalid_value(string_a, "a string")}
  end

  def compare(_string_a, string_b, %Options{}) do
    {:error, Localize.Utils.Helpers.invalid_value(string_b, "a string")}
  end

  def compare(_string_a, _string_b, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp compare_strings(string_a, string_b, options) do
    if use_nif?(options) do
      Nif.nif_compare(string_a, string_b, options)
    else
      key_a = sort_key(string_a, options)
      key_b = sort_key(string_b, options)

      cond do
        key_a < key_b -> :lt
        key_a > key_b -> :gt
        true -> :eq
      end
    end
  end

  @doc """
  Generate a binary sort key for the given input.

  Sort keys can be compared directly with `<`, `>`, `==` for ordering.
  This is efficient when the same strings need to be compared multiple times.

  ### Arguments

  * `input` - a UTF-8 string or a list of integer codepoints.

  * `options` - a keyword list of collation options, or a `t:Localize.Collation.Options.t/0` struct.

  ### Options

  * `:locale` - a BCP47 locale string, atom, or a `Localize.LanguageTag` struct.
    The default is `Localize.get_locale/0`. Collation settings from the locale's
    `-u-` extension (e.g. `-u-ks-level2`) and its CLDR tailoring are combined
    with the explicitly given options.

  * `:strength` - comparison level: `:primary`, `:secondary`, `:tertiary` (default),
    `:quaternary`, or `:identical`.

  * `:alternate` - variable weight handling: `:non_ignorable` (default) or `:shifted`.

  * `:backwards` - reverse secondary weights for French sorting: `false` (default) or `true`.

  * `:normalization` - NFD normalize input: `false` (default) or `true`.

  * `:case_level` - insert case-only comparison level: `false` (default) or `true`.

  * `:case_first` - case ordering: `false` (default), `:upper`, or `:lower`.

  * `:numeric` - numeric string comparison: `false` (default) or `true`.

  * `:reorder` - a script code atom or list of script code atoms to reorder: `[]` (default).

  * `:max_variable` - variable weight boundary: `:punct` (default), `:space`,
    `:symbol`, or `:currency`.

  * `:type` - collation type: `:standard` (default), `:search`, `:phonebook`,
    `:pinyin`, `:stroke`, `:unihan`, `:zhuyin`, `:searchjl`, `:eor`, or `:traditional`.

  * `:prefer` - the form of the type's tailoring when CLDR has alternatives:
    `:standard` (the default) or `:short`. CLDR gives `zh` a short form of its
    pinyin, stroke and zhuyin collations, which orders fewer characters. A type
    with no short form uses its standard form. The NIF backend uses ICU's
    collation data, which has the standard form only.

  * `:ignore_accents` - `true` to ignore accent differences.

  * `:ignore_case` - `true` to ignore case differences.

  * `:ignore_punctuation` - `true` to ignore punctuation and whitespace.

  * `:casing` - `:sensitive` or `:insensitive`.

  * `:backend` - `:nif` or `:elixir`. The default is `:elixir`.

  ### Returns

  A binary sort key that can be compared with standard binary comparison operators,
  or `{:error, exception}` if `input` is not a string or a list of code points, or
  the options are not valid.

  A key is only comparable against keys generated by the same Unicode
  version. UCA reassigns primary weights each release, so a character
  inserted ahead of an existing one shifts every weight after it.
  Regenerate persisted keys when the Unicode version changes, and store
  the version alongside them so a mismatch is detectable. `compare/3` is
  unaffected — it re-derives weights on each call.

  ### Examples

      iex> key_a = Localize.Collation.sort_key("cafe")
      iex> key_b = Localize.Collation.sort_key("café")
      iex> key_a < key_b
      true

      iex> Localize.Collation.sort_key("hello") == Localize.Collation.sort_key("hello")
      true

  """
  @spec sort_key(String.t() | [non_neg_integer()], keyword() | Options.t()) ::
          binary() | {:error, Exception.t()}
  def sort_key(input, options \\ [])

  def sort_key(input, options) when is_keyword_list(options) do
    with {:ok, options} <- resolve_options(options) do
      sort_key(input, options)
    end
  end

  def sort_key(string, %Options{} = options) when is_binary(string) do
    with :ok <- validate_utf8(string) do
      ensure_loaded()
      codepoints = Normalizer.normalize_to_codepoints(string, options.normalization)
      build_sort_key(codepoints, options, string)
    end
  end

  def sort_key(codepoints, %Options{} = options) when is_list(codepoints) do
    with :ok <- validate_codepoints(codepoints) do
      ensure_loaded()

      codepoints =
        if options.normalization do
          codepoints
          |> List.to_string()
          |> Normalizer.normalize_to_codepoints(true)
        else
          codepoints
        end

      build_sort_key(codepoints, options, nil)
    end
  end

  def sort_key(input, %Options{}),
    do: {:error, Localize.Utils.Helpers.invalid_value(input, "a string or a list of code points")}

  def sort_key(_input, options), do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  # Code points must be Unicode scalar values for `List.to_string/1` and the
  # weight tables to accept them.
  defp validate_codepoints([codepoint | rest])
       when is_integer(codepoint) and codepoint in 0..0x10FFFF and
              codepoint not in 0xD800..0xDFFF,
       do: validate_codepoints(rest)

  defp validate_codepoints([]), do: :ok

  defp validate_codepoints(codepoints),
    do: {:error, Localize.Utils.Helpers.invalid_value(codepoints, "a list of code points")}

  defp build_sort_key(codepoints, options, original_string) do
    elements = produce_collation_elements(codepoints, options)

    variable_range = Variable.primary_range(options.max_variable)
    processed = Variable.process(elements, options.alternate, variable_range)

    processed =
      case reorder_mapping(options) do
        nil ->
          processed

        mapping_fn ->
          Enum.map(processed, fn {element, q} ->
            {put_elem(element, 0, mapping_fn.(Element.primary(element))), q}
          end)
      end

    SortKey.build(processed, options, original_string)
  end

  # The mapping resolved with the options, or, for options built by hand,
  # one built from their `:reorder` codes.
  defp reorder_mapping(%Options{reorder: [], reorder_mapping: nil}) do
    nil
  end

  defp reorder_mapping(%Options{reorder: reorder, reorder_mapping: nil}) do
    Reorder.build_mapping(reorder)
  end

  defp reorder_mapping(%Options{reorder_mapping: reorder_mapping}) do
    reorder_mapping
  end

  @doc """
  Sort a list of strings using the CLDR collation algorithm.

  ### Arguments

  * `strings` - a list of UTF-8 strings to sort.

  * `options` - a keyword list of collation options, or a
    `Localize.Collation.Options` struct, which is not validated again. A
    keyword list is validated once for the whole list.

  ### Options

  * `:locale` - a BCP47 locale string, atom, or a `Localize.LanguageTag` struct.
    The default is `Localize.get_locale/0`. Collation settings from the locale's
    `-u-` extension (e.g. `-u-ks-level2`) and its CLDR tailoring are combined
    with the explicitly given options.

  * `:strength` - comparison level: `:primary`, `:secondary`, `:tertiary` (default),
    `:quaternary`, or `:identical`.

  * `:alternate` - variable weight handling: `:non_ignorable` (default) or `:shifted`.

  * `:backwards` - reverse secondary weights for French sorting: `false` (default) or `true`.

  * `:normalization` - NFD normalize input: `false` (default) or `true`.

  * `:case_level` - insert case-only comparison level: `false` (default) or `true`.

  * `:case_first` - case ordering: `false` (default), `:upper`, or `:lower`.

  * `:numeric` - numeric string comparison: `false` (default) or `true`.

  * `:reorder` - a script code atom or list of script code atoms to reorder: `[]` (default).

  * `:max_variable` - variable weight boundary: `:punct` (default), `:space`,
    `:symbol`, or `:currency`.

  * `:type` - collation type: `:standard` (default), `:search`, `:phonebook`,
    `:pinyin`, `:stroke`, `:unihan`, `:zhuyin`, `:searchjl`, `:eor`, or `:traditional`.

  * `:prefer` - the form of the type's tailoring when CLDR has alternatives:
    `:standard` (the default) or `:short`. CLDR gives `zh` a short form of its
    pinyin, stroke and zhuyin collations, which orders fewer characters. A type
    with no short form uses its standard form. The NIF backend uses ICU's
    collation data, which has the standard form only.

  * `:ignore_accents` - `true` to ignore accent differences.

  * `:ignore_case` - `true` to ignore case differences.

  * `:ignore_punctuation` - `true` to ignore punctuation and whitespace.

  * `:casing` - `:sensitive` or `:insensitive`.

  * `:backend` - `:nif` or `:elixir`. The default is `:elixir`. The NIF
    sorts the whole list in one call, by ICU sort keys.

  ### Returns

  A new list of strings sorted according to the CLDR collation rules.
  Strings that collate equal keep their order in `strings`.

  ### Examples

      iex> Localize.Collation.sort(["café", "cafe", "Cafe"])
      ["cafe", "Cafe", "café"]

      iex> Localize.Collation.sort(["б", "а", "в"])
      ["а", "б", "в"]

  """
  @spec sort([String.t()], keyword() | Options.t()) :: [String.t()] | {:error, Exception.t()}
  def sort(strings, options \\ [])

  # A keyword list is validated and resolved once, then sorted with the
  # resolved struct, which is not validated again.
  def sort(strings, options) when is_keyword_list(options) do
    with {:ok, options} <- resolve_options(options) do
      sort(strings, options)
    end
  end

  def sort(strings, %Options{} = options) when is_list(strings) do
    with :ok <- validate_strings(strings) do
      sort_strings(strings, options)
    end
  end

  def sort(strings, %Options{}) do
    {:error, Localize.Utils.Helpers.invalid_value(strings, "a list of strings")}
  end

  def sort(_strings, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp sort_strings(strings, options) do
    if use_nif?(options) do
      nif_sort(strings, options)
    else
      sort_by_keys(strings, options)
    end
  end

  # The NIF sorts in one call by ICU sort keys. When it cannot sort the
  # list (a string over its size cap, an exhausted collator pool) it
  # returns an error rather than a wrong order, and the Elixir sort keys
  # sort it instead.
  defp nif_sort(strings, options) do
    case Nif.nif_sort(strings, options) do
      {:error, _reason} -> sort_by_keys(strings, options)
      sorted -> sorted
    end
  end

  defp sort_by_keys(strings, options) do
    strings
    |> Enum.map(fn s -> {sort_key(s, options), s} end)
    |> Enum.sort_by(fn {key, _s} -> key end)
    |> Enum.map(fn {_key, s} -> s end)
  end

  defp validate_strings([string | rest]) when is_binary(string) do
    with :ok <- validate_utf8(string), do: validate_strings(rest)
  end

  defp validate_strings([]), do: :ok

  defp validate_strings(strings),
    do: {:error, Localize.Utils.Helpers.invalid_value(strings, "a list of strings")}

  # A binary that is not UTF-8 has no code points to weigh, and normalizing
  # it raises.
  defp validate_utf8(string) do
    if String.valid?(string),
      do: :ok,
      else: {:error, Localize.Utils.Helpers.invalid_value(string, "a UTF-8 string")}
  end

  @doc """
  Returns the CLDR collation identifiers.

  These are the BCP 47 `-u-co-` values from the CLDR inventory, the same identifiers accepted by the `-u-co-` locale keyword. The full inventory is returned, including `"standard"` and `"search"` — callers implementing ECMA-402's `Intl.supportedValuesOf("collation")` should exclude those two per that specification. Note that not every identifier has tailoring data in every locale; identifiers without a tailoring for a locale fall back to the root collation.

  ### Returns

  * A sorted list of collation identifier strings.

  ### Examples

      iex> collations = Localize.Collation.known_collations()
      iex> "phonebk" in collations and "pinyin" in collations
      true

      iex> Localize.Collation.known_collations() |> Enum.take(4)
      ["big5han", "compat", "dict", "direct"]

  """
  @spec known_collations() :: [String.t(), ...]
  def known_collations do
    Localize.SupplementalData.validity(:u)
    |> Map.fetch!("co")
    |> Map.keys()
    |> Enum.sort()
  end

  @doc """
  Ensure the collation tables are loaded into persistent term storage.

  ### Returns

  * `:ok` - tables are loaded and ready.

  ### Examples

      iex> Localize.Collation.ensure_loaded()
      :ok

  """
  @spec ensure_loaded() :: :ok
  def ensure_loaded do
    Table.ensure_loaded()
  end

  # Internal: produce collation elements from codepoints

  defp produce_collation_elements(codepoints, options) do
    if options.numeric do
      produce_with_numeric(codepoints, options)
    else
      produce_standard(
        codepoints,
        tailoring_lookup(options),
        options.suppress_contractions,
        options.han_ordering
      )
    end
  end

  # The tailoring as element production reads it: `nil`, or the overlay with
  # its contraction index and its prefix mappings. An overlay given without
  # an index, in options built by hand, has its index built here, once per
  # string.
  defp tailoring_lookup(%Options{tailoring: nil}) do
    nil
  end

  defp tailoring_lookup(%Options{tailoring: overlay, contractions: nil, contexts: contexts}) do
    {overlay, Table.contraction_index(overlay), contexts}
  end

  defp tailoring_lookup(%Options{tailoring: overlay, contractions: contractions} = options) do
    {overlay, contractions, options.contexts}
  end

  defp match_with_tailoring(codepoints, nil) do
    Table.longest_match(codepoints)
  end

  defp match_with_tailoring(codepoints, {overlay, contractions, _contexts}) do
    Table.longest_match_with_overlay(codepoints, overlay, contractions)
  end

  # TR35 "Context Before": the first prefix mapping, longest prefix first,
  # whose prefix ends the code points already consumed and whose string
  # begins the remaining text, as `{string, elements, remaining}`, or `nil`.
  # The history holds the consumed code points most recent first.
  defp context_match(_codepoints, nil, _history) do
    nil
  end

  defp context_match(_codepoints, {_overlay, _contractions, nil}, _history) do
    nil
  end

  defp context_match([first | _rest] = codepoints, {_overlay, _contractions, contexts}, history) do
    {_longest_prefix, table} = contexts

    table
    |> Map.get(first, [])
    |> Enum.find_value(&context_mapping_match(&1, codepoints, history))
  end

  defp context_mapping_match({reversed_prefix, string, elements}, codepoints, history) do
    case {drop_leading(history, reversed_prefix), drop_leading(codepoints, string)} do
      {{:ok, _earlier}, {:ok, remaining}} -> {string, elements, remaining}
      _no_match -> nil
    end
  end

  defp drop_leading(list, []) do
    {:ok, list}
  end

  defp drop_leading([codepoint | list], [codepoint | leading]) do
    drop_leading(list, leading)
  end

  defp drop_leading(_list, _leading) do
    :error
  end

  # The history only a tailoring with prefix mappings reads, bounded by its
  # longest prefix.
  defp remember(history, codepoints, {_overlay, _contractions, {longest_prefix, _table}}) do
    codepoints
    |> Enum.reverse(history)
    |> Enum.take(longest_prefix)
  end

  defp remember(_history, _codepoints, _tailoring) do
    []
  end

  defp produce_standard(codepoints, overlay, suppress, han_ordering) do
    do_produce(codepoints, [], overlay, suppress, han_ordering, [])
  end

  defp do_produce([], acc, _overlay, _suppress, _han_ordering, _history) do
    acc
    |> Enum.reverse()
    |> List.flatten()
  end

  # FastLatin shortcut: only when there is no tailoring overlay,
  # since overlays may remap characters in the Latin range.
  defp do_produce([cp | rest], acc, nil, suppress, han_ordering, history) when cp < 0x0180 do
    case FastLatin.lookup(cp) do
      nil ->
        do_produce_full([cp | rest], acc, nil, suppress, han_ordering, history)

      elements ->
        do_produce(rest, [elements | acc], nil, suppress, han_ordering, history)
    end
  end

  defp do_produce(codepoints, acc, overlay, suppress, han_ordering, history) do
    do_produce_full(codepoints, acc, overlay, suppress, han_ordering, history)
  end

  # A prefix mapping is matched before contractions, as TR35 has it.
  defp do_produce_full(codepoints, acc, overlay, suppress, han_ordering, history) do
    case context_match(codepoints, overlay, history) do
      {matched, elements, remaining} ->
        history = remember(history, matched, overlay)
        do_produce(remaining, [elements | acc], overlay, suppress, han_ordering, history)

      nil ->
        produce_unconditional(codepoints, acc, overlay, suppress, han_ordering, history)
    end
  end

  defp produce_unconditional(
         [cp | rest] = codepoints,
         acc,
         overlay,
         suppress,
         han_ordering,
         history
       ) do
    # When a codepoint is in the suppress list, skip contraction
    # lookup and look up only the single codepoint.
    if suppress != [] and cp in suppress do
      elements = suppressed_elements(cp, han_ordering)
      history = remember(history, [cp], overlay)
      do_produce(rest, [elements | acc], overlay, suppress, han_ordering, history)
    else
      case match_with_tailoring(codepoints, overlay) do
        {matched, elements, remaining} when is_list(elements) ->
          {final_elements, final_remaining, consumed} =
            try_discontiguous_match(matched, elements, remaining)

          history = remember(history, consumed, overlay)

          do_produce(
            final_remaining,
            [final_elements | acc],
            overlay,
            suppress,
            han_ordering,
            history
          )

        {:unmapped, cp, remaining} ->
          elements = resolve_unmapped(cp, han_ordering)

          {final_elements, final_remaining, consumed} =
            try_discontiguous_match([cp], elements, remaining)

          history = remember(history, consumed, overlay)

          do_produce(
            final_remaining,
            [final_elements | acc],
            overlay,
            suppress,
            han_ordering,
            history
          )

        :done ->
          acc
          |> Enum.reverse()
          |> List.flatten()
      end
    end
  end

  defp suppressed_elements(cp, han_ordering) do
    case Table.lookup(cp) do
      {:ok, elements} -> elements
      :unmapped -> resolve_unmapped(cp, han_ordering)
    end
  end

  # Returns the elements, the remaining code points, and the code points
  # consumed, in order, the matched ones and any combining marks the
  # discontiguous match took.
  defp try_discontiguous_match(matched_cps, elements, []) do
    {elements, [], matched_cps}
  end

  defp try_discontiguous_match(matched_cps, elements, remaining) do
    case collect_combining(remaining, []) do
      {[], _rest} ->
        {elements, remaining, matched_cps}

      {combiners, rest} ->
        {new_elements, consumed, unconsumed} =
          extend_with_combiners(matched_cps, elements, combiners)

        {new_elements, unconsumed ++ rest, consumed}
    end
  end

  defp collect_combining([cp | rest], acc) do
    ccc = combining_class(cp)

    if ccc > 0 do
      collect_combining(rest, [{cp, ccc} | acc])
    else
      {Enum.reverse(acc), [cp | rest]}
    end
  end

  defp collect_combining([], acc), do: {Enum.reverse(acc), []}

  defp extend_with_combiners(base_cps, base_elements, combiners) do
    {final_elements, consumed_set, _last_ccc, final_base} =
      Enum.reduce(combiners, {base_elements, MapSet.new(), 0, base_cps}, fn
        {cp, ccc}, {elems, consumed, last_ccc, current_base} ->
          if ccc > 0 and (last_ccc == 0 or ccc > last_ccc) do
            extend_with_combiner(current_base ++ [cp], cp, ccc, elems, consumed, current_base)
          else
            {elems, consumed, last_ccc, current_base}
          end
      end)

    unconsumed =
      Enum.reject(combiners, fn {cp, _ccc} -> MapSet.member?(consumed_set, cp) end)
      |> Enum.map(fn {cp, _ccc} -> cp end)

    {final_elements, final_base, unconsumed}
  end

  defp extend_with_combiner(candidate, cp, ccc, elements, consumed, current_base) do
    case Table.lookup(candidate) do
      {:ok, new_elements} ->
        {new_elements, MapSet.put(consumed, cp), ccc, candidate}

      :unmapped ->
        {elements, consumed, ccc, current_base}
    end
  end

  defp combining_class(cp) do
    Localize.Collation.Unicode.combining_class(cp)
  end

  # Numeric collation reads the tailoring as the standard path does.
  defp produce_with_numeric(codepoints, options) do
    pairs = collect_ce_pairs(codepoints, [], tailoring_lookup(options), options.han_ordering, [])
    Localize.Collation.Numeric.process_elements(pairs)
  end

  defp collect_ce_pairs([], acc, _tailoring, _han_ordering, _history) do
    Enum.reverse(acc)
  end

  defp collect_ce_pairs(codepoints, acc, tailoring, han_ordering, history) do
    case context_match(codepoints, tailoring, history) do
      {matched, elements, remaining} ->
        history = remember(history, matched, tailoring)
        collect_ce_pairs(remaining, [{matched, elements} | acc], tailoring, han_ordering, history)

      nil ->
        collect_unconditional_pairs(codepoints, acc, tailoring, han_ordering, history)
    end
  end

  defp collect_unconditional_pairs(codepoints, acc, tailoring, han_ordering, history) do
    case match_with_tailoring(codepoints, tailoring) do
      {matched, elements, remaining} when is_list(elements) ->
        history = remember(history, matched, tailoring)
        collect_ce_pairs(remaining, [{matched, elements} | acc], tailoring, han_ordering, history)

      {:unmapped, cp, remaining} ->
        elements = resolve_unmapped(cp, han_ordering)
        history = remember(history, [cp], tailoring)
        collect_ce_pairs(remaining, [{[cp], elements} | acc], tailoring, han_ordering, history)

      :done ->
        Enum.reverse(acc)
    end
  end

  defp resolve_unmapped(cp, han_ordering) do
    # For CJK Unified Ideographs, use radical-stroke ordering (UAX #38)
    # when the locale has requested it via the `:han_ordering` option
    # (set for the `-u-co-unihan` collation type). All other locales —
    # including root — use UCA implicit weights, matching the CLDR
    # root collation and the conformance test data.
    if han_ordering == :radical_stroke and ImplicitWeights.unified_ideograph?(cp) do
      case Han.collation_elements(cp) do
        nil -> ImplicitWeights.compute(cp)
        elements -> elements
      end
    else
      resolve_implicit_weights(ImplicitWeights.compute(cp))
    end
  end

  defp resolve_implicit_weights({:hangul_decompose, jamo}) do
    Enum.flat_map(jamo, &jamo_collation_elements/1)
  end

  defp resolve_implicit_weights(elements) when is_list(elements) do
    elements
  end

  defp jamo_collation_elements(jamo) do
    case Table.lookup(jamo) do
      {:ok, elements} -> elements
      :unmapped -> ImplicitWeights.compute(jamo)
    end
  end

  defp resolve_options(options) when is_keyword_list(options) do
    case Keyword.get(options, :locale) do
      nil ->
        # Default to the current process locale so that collation
        # respects `Localize.put_locale/1` the same way every other
        # formatting module does.
        options_from_language_tag(Localize.get_locale(), options)

      locale when is_binary(locale) ->
        rest = Keyword.delete(options, :locale)
        options_from_locale_string(locale, rest)

      %Localize.LanguageTag{} = tag ->
        rest = Keyword.delete(options, :locale)
        options_from_language_tag(tag, rest)

      locale when is_atom(locale) ->
        rest = Keyword.delete(options, :locale)
        options_from_locale_string(Atom.to_string(locale), rest)

      locale ->
        {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
    end
  end

  defp options_from_locale_string(locale, extra_options) do
    # Validate the locale to get a fully canonicalized LanguageTag
    # with the U extension parsed into a LanguageTag.U struct.
    case Localize.validate_locale(locale) do
      {:ok, tag} ->
        options_from_language_tag(tag, extra_options)

      _invalid ->
        # A locale that does not validate collates as root, with the explicit
        # options only: nothing is read from text that did not validate.
        with %Options{} = options <- Options.new(extra_options) do
          {:ok, options}
        end
    end
  end

  defp options_from_language_tag(%Localize.LanguageTag{} = tag, extra_options) do
    alias Localize.Collation.Tailoring
    alias Localize.Collation.Tailoring.LocaleDefaults

    locale_defaults = LocaleDefaults.options_for(tag)
    u_options = Options.u_options(tag.locale)

    # Determine collation type
    type =
      Keyword.get(u_options, :type) ||
        Keyword.get(extra_options, :type) ||
        LocaleDefaults.default_type(tag)

    # Resolve shorthand options (`casing:`, `ignore_accents:`,
    # `ignore_case:`, `ignore_punctuation:`) into their canonical
    # struct fields (`:strength`, `:alternate`, etc.) by running
    # them through `Options.new/1`, which also validates `:prefer`
    # before it chooses a tailoring. Then extract only the fields
    # that differ from the defaults so we don't overwrite locale,
    # U-extension, or tailoring-derived values.
    with %Options{} = resolved_extra <- Options.new(extra_options) do
      # The tailoring is the tag's CLDR locale's — `fr-CA` carries
      # `[backwards 2]` where plain `fr` has no tailoring — or the first
      # on its collation chain, in the preferred form.
      {tailoring_overlay, tailoring_option_overrides} =
        case Tailoring.get_tailoring(tag, type, resolved_extra.prefer) do
          {overlay, overrides} -> {overlay, overrides}
          nil -> {nil, []}
        end

      # When a tailoring overlay is present, normalization must be
      # enabled so input is decomposed to NFD — the form used for
      # overlay keys.
      normalization =
        if tailoring_overlay != nil, do: [normalization: true], else: []

      defaults = Options.new()

      extra_overrides =
        resolved_extra
        |> Map.from_struct()
        |> Enum.reject(fn {key, value} -> Map.get(defaults, key) == value end)

      options =
        defaults
        |> struct(tailoring_option_overrides)
        |> struct(locale_defaults)
        |> struct(normalization)
        |> struct(u_options)
        |> struct(extra_overrides)
        |> Map.put(:type, type)
        |> Map.put(:tailoring, tailoring_overlay)
        |> Map.put(:contractions, Tailoring.contraction_lengths(tag, type, resolved_extra.prefer))
        |> Map.put(:contexts, Tailoring.contexts(tag, type, resolved_extra.prefer))
        |> Map.put(:han_ordering, han_ordering_for(type))

      reorder_mapping =
        Options.resolve_reorder_mapping(options.reorder, tailoring_option_overrides, fn ->
          Tailoring.reorder_mapping(tag, type, resolved_extra.prefer)
        end)

      {:ok, Map.put(options, :reorder_mapping, reorder_mapping)}
    end
  end

  # Radical-stroke ordering for Han characters applies only when the
  # collation type specifically requests it. CLDR's root collation and
  # all other tailored locales use UCA implicit weights (codepoint
  # order) for Han, matching the reference behaviour.
  defp han_ordering_for(:unihan), do: :radical_stroke
  defp han_ordering_for(_type), do: :implicit

  defp use_nif?(%Options{backend: :nif} = options) do
    Nif.available?() and Options.nif_compatible?(options)
  end

  defp use_nif?(_options), do: false
end
