defmodule Localize.Rfc5646.Helpers do
  @moduledoc false

  @doc false
  def combine_attributes_and_keywords([{:attributes, attributes}, %{} = keywords]) do
    Map.put(keywords, :attributes, attributes)
  end

  def combine_attributes_and_keywords([%{} = other]) do
    other
  end

  @doc false
  def collapse_extension(args) do
    type = args[:type]

    attributes =
      args
      |> Keyword.delete(:type)
      |> Keyword.values()

    %{type => attributes}
  end

  # The source language of a `-t-` extension, as `tlang_text/5` gives it;
  # `Localize.LanguageTag.parse/1` makes it a tag.
  def merge_langtag_and_transform([{:tlang, _fields, _requested} = tlang, %{} = subtags]) do
    Map.put(subtags, "language", tlang)
  end

  def merge_langtag_and_transform([{:tlang, _fields, _requested} = tlang]) do
    %{"language" => tlang}
  end

  def merge_langtag_and_transform([subtags]) do
    subtags
  end

  # Transform keywords to a map. Note that not
  # all keywords have a parameter so we set the
  # param to nil in those cases. A key given more than once keeps its
  # first value, as ICU reads it: `en-u-ms-metric-ms-ussystem` is
  # `en-u-ms-metric`.
  @doc false
  def collapse_keywords(list) do
    list
    |> combine_multiple_types
    |> do_collapse_keywords
    |> Enum.reduce(%{}, fn {key, type}, keywords -> Map.put_new(keywords, key, type) end)
  end

  @doc false
  def combine_multiple_types([{:type, type_1}, {:type, type_2} | rest]) when is_list(type_1) do
    combine_multiple_types([{:type, type_1 ++ [type_2]} | rest])
  end

  def combine_multiple_types([{:type, type_1}, {:type, type_2} | rest]) do
    combine_multiple_types([{:type, [type_1, type_2]} | rest])
  end

  def combine_multiple_types([other | rest]) do
    [other | combine_multiple_types(rest)]
  end

  def combine_multiple_types([]) do
    []
  end

  @doc false
  def do_collapse_keywords([{:key, key}, {:type, type} | rest]) do
    [{key, type} | do_collapse_keywords(rest)]
  end

  def do_collapse_keywords([{:key, key}, {:key, _key2} = other | rest]) do
    [{key, nil} | do_collapse_keywords([other | rest])]
  end

  def do_collapse_keywords([{:key, key}]) do
    [{key, nil}]
  end

  def do_collapse_keywords([]) do
    []
  end

  def flatten(rest, args, context, _line, _offset) when is_list(args) do
    {rest, List.flatten(args), context}
  end

  # Unreachable, and here to keep dialyzer quiet: `flatten/5` is a
  # NimbleParsec `post_traverse/2` callback, whose spec declares
  # `reason: String.t()`, so a stopped parse carries a binary and not the
  # exception the house rule asks for.
  def flatten(_rest, _args, _context, _line, _offset) do
    # credo:disable-for-next-line Localize.Credo.ErrorTuple
    {:error, "Can't flatten a non-list"}
  end

  # `pre_traverse/2` callback: the offset at which a `-t-` source language
  # begins, so `tlang_text/5` can take the text it spans.
  def mark_tlang_start(rest, args, context, _line, offset) do
    {rest, args, Map.put(context, :tlang_start, offset)}
  end

  # `post_traverse/2` callback: the `-t-` source language as the grammar
  # parsed it, its fields, with the text the caller wrote for it, which
  # becomes the tag's `requested_locale_id` and is not parsed again.
  def tlang_text(
        rest,
        [fields],
        %{tlang_start: start, original: original} = context,
        _line,
        offset
      ) do
    requested = binary_part(original, start, offset - start)
    {rest, [{:tlang, fields, requested}], Map.delete(context, :tlang_start)}
  end

  def collapse_extensions([]) do
    []
  end

  def collapse_extensions(list) do
    list
    |> Enum.sort()
    |> do_collapse_extensions()
  end

  def do_collapse_extensions([]) do
    []
  end

  # When two extension maps share a singleton key the input carried a
  # duplicate singleton subtag (e.g. "en-a-foo-a-bar"), which RFC 5646
  # forbids. A blind `Map.merge/2` would silently drop one occurrence,
  # so the collision is recorded as a `:duplicate_singleton` entry that
  # `Localize.Rfc5646.Parser` turns into a parse error.
  def do_collapse_extensions([{:extensions, var1}, {:extension, var2} | rest]) do
    duplicate_singletons(var1, var2) ++
      do_collapse_extensions([{:extensions, Map.merge(var1, var2)} | rest])
  end

  def do_collapse_extensions([{:extension, var1}, {:extension, var2} | rest]) do
    duplicate_singletons(var1, var2) ++
      do_collapse_extensions([{:extensions, Map.merge(var1, var2)} | rest])
  end

  def do_collapse_extensions([{:extension, var1} | rest]) when is_map(var1) do
    [{:extensions, var1} | do_collapse_extensions(rest)]
  end

  def do_collapse_extensions([head | rest]) do
    [head | do_collapse_extensions(rest)]
  end

  defp duplicate_singletons(extension_map_1, extension_map_2) do
    for singleton <- Map.keys(extension_map_2),
        Map.has_key?(extension_map_1, singleton) do
      {:duplicate_singleton, singleton}
    end
  end

  def collapse_variants([]) do
    []
  end

  def collapse_variants([{:language_variants, var1}, {:language_variant, var2} | rest]) do
    collapse_variants([{:language_variants, [var2 | var1]} | rest])
  end

  def collapse_variants([{:language_variant, var1}, {:language_variant, var2} | rest]) do
    collapse_variants([{:language_variants, [var1, var2]} | rest])
  end

  def collapse_variants([{:language_variant, var1} | rest]) when is_binary(var1) do
    [{:language_variants, [var1]} | collapse_variants(rest)]
  end

  def collapse_variants([head | rest]) do
    [head | collapse_variants(rest)]
  end
end
