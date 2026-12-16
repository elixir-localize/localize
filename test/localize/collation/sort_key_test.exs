defmodule Localize.Collation.SortKeyTest do
  # `Localize.Collation.SortKey.build/3` writes each element's weight at a
  # level as a 16-bit word, or in a tailored or numeric collation as two
  # words, the weight and its sub-weight, and separates the levels with the
  # word `0x0000`. An element writes its words when the weight or the
  # sub-weight is not zero. Comparing two keys byte by byte orders them
  # level by level only if every weight fits its word and the first word
  # each element writes is not `0x0000`, so that the end of a level sorts
  # before any element that follows it; a sub-weight word may be zero. So
  # a zero weight must have a zero sub-weight. These tests check that of
  # every element the root table, the root contexts and every tailoring
  # hold, and of the implicit weights.
  #
  # Numeric collation's digit elements (`Element.numeric_weight/1`) are
  # the one exception by design: a zero primary weight with a sub-weight.
  # They are made at runtime and only ever follow a numeric segment's
  # first element, so they are not in these tables.
  use ExUnit.Case, async: true

  alias Localize.Collation.{Element, ImplicitWeights, Table, Tailoring}

  @table_key {:localize, :collation_table}
  @word 0xFFFF

  setup_all do
    Localize.Collation.ensure_loaded()
    :ok
  end

  describe "weight words" do
    test "every root table element writes a non-zero first word" do
      elements =
        @table_key
        |> :persistent_term.get()
        |> Map.values()
        |> elements()

      assert Enum.count_until(elements, 30_001) > 30_000
      assert Enum.reject(elements, &writable?/1) == []
    end

    test "every root context element writes a non-zero first word" do
      elements =
        Table.contexts()
        |> context_elements()

      assert [_ | _] = elements
      assert Enum.reject(elements, &writable?/1) == []
    end

    test "every tailored element writes a non-zero first word" do
      elements =
        for {locale, type} <- Tailoring.supported_locales(),
            {:ok, language_tag} = Localize.validate_locale(locale),
            {overlay, _option_overrides} <- [Tailoring.get_tailoring(language_tag, type)],
            contexts = Tailoring.contexts(language_tag, type, :standard),
            element <- elements(Map.values(overlay)) ++ context_elements(contexts) do
          element
        end

      assert Enum.count_until(elements, 15_001) > 15_000
      assert Enum.reject(elements, &writable?/1) == []
    end

    test "every implicit weight fits its word" do
      failures =
        for codepoint <- 0..0x10FFFF,
            elements = ImplicitWeights.compute(codepoint),
            is_list(elements),
            element <- elements,
            not writable?(element) do
          {codepoint, element}
        end

      assert failures == []
    end

    test "a numeric digit element is the exception, with a sub-weight on a zero primary" do
      refute writable?(Element.numeric_weight(3))
      assert writable?(Element.numeric_lead(0x2278))
    end
  end

  # The weights `SortKey.build/3` writes for an element: each level's
  # weight and sub-weight within a word, and a zero weight with a zero
  # sub-weight, so that the first word the element writes is not zero.
  # The tertiary level may carry a case weight in its two highest bits,
  # so the tertiary weight is below `0x4000`; the quaternary level adds a
  # tailoring's steps to `0xFF00`.
  defp writable?(element) do
    {primary_sub, secondary_sub, tertiary_sub} = Element.subweights(element)

    level?(Element.primary(element), primary_sub) and
      level?(Element.secondary(element), secondary_sub) and
      level?(Element.tertiary(element), tertiary_sub) and
      Element.tertiary(element) < 0x4000 and
      Element.quaternary(element) <= 0xFF
  end

  defp level?(weight, sub) do
    weight in 0..@word and sub in 0..@word and (weight > 0 or sub == 0)
  end

  defp elements(values) do
    values
    |> List.flatten()
    |> Enum.filter(&element?/1)
  end

  # A context table maps a code point to `{prefix, string, elements}`
  # entries.
  defp context_elements(nil) do
    []
  end

  defp context_elements({_longest_prefix, table}) do
    for {_first, entries} <- table,
        {_prefix, _string, elements} <- entries,
        element <- elements do
      element
    end
  end

  defp element?(term) do
    is_tuple(term) and tuple_size(term) in [4, 5, 8] and is_integer(elem(term, 0))
  end
end
