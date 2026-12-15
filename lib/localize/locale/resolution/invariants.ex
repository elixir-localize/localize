defmodule Localize.Locale.Resolution.Invariants do
  @moduledoc false

  # The invariants the tables of `Localize.Locale.Resolution` must meet for
  # its laws to hold (plans/formal-verification.md, I1 to I3). Each is an
  # Elixir predicate, so the same function is a law's `requires:` and an
  # ExUnit test over the tables Localize ships: the proof covers every
  # table that meets it, and the test shows the shipped one does.
  #
  # Maps are read with `Map.to_list/1` and explicit recursion rather than
  # `Enum`, so a law never reaches the `Enumerable` protocol.

  alias Localize.Locale.Resolution

  @doc false
  # The shape `Resolution` reads a likely subtags table in: a map whose
  # values are maps with a language as text and a script and territory as
  # atoms. `Resolution` makes an atom of a value's language, so the check
  # does too: a table that meets it gives a proof that the conversion
  # succeeds, without stating which text an atom can be made of. Every
  # law that reads the table assumes it.
  @spec likely_shaped?(term()) :: boolean()
  def likely_shaped?(likely_subtags) when is_map(likely_subtags) do
    likely_subtags
    |> Map.to_list()
    |> all_shaped?()
  end

  def likely_shaped?(_likely_subtags) do
    false
  end

  defp all_shaped?([]) do
    true
  end

  defp all_shaped?([{_key, value} | entries]) do
    shaped_value?(value) and all_shaped?(entries)
  end

  defp shaped_value?(%{language: language, script: script, territory: territory})
       when is_binary(language) and is_atom(script) and is_atom(territory) do
    is_atom(String.to_atom(language))
  end

  defp shaped_value?(_value) do
    false
  end

  @doc false
  # Every value of the likely subtags table gives a script and a territory,
  # neither `nil` nor the unknown `Zzzz` and `ZZ`, so a locale the table
  # completes is complete. With a given language that makes it a fixed
  # point of `Resolution.maximize/2` whatever else the table holds, which
  # is the half of L5 that needs no more.
  @spec likely_complete?(term()) :: boolean()
  def likely_complete?(likely_subtags) when is_map(likely_subtags) do
    likely_subtags
    |> Map.to_list()
    |> all_complete?()
  end

  def likely_complete?(_likely_subtags) do
    false
  end

  defp all_complete?([]) do
    true
  end

  defp all_complete?([{_key, value} | entries]) do
    complete_value?(value) and all_complete?(entries)
  end

  defp complete_value?(%{script: script, territory: territory}) do
    script not in [nil, :Zzzz] and territory not in [nil, :ZZ]
  end

  defp complete_value?(_value) do
    false
  end

  @doc false
  # A likely subtags value whose language is `und` is keyed by a script,
  # and when its key has no region, no key adds the value's own territory
  # to that one. CLDR's two such values, `und-Cpmn-CY` and `und-Pcun-IQ`,
  # are keyed by `und` and their own script. With `likely_complete?/1` this
  # makes a locale `Resolution.maximize/2` gives with the language `und` a
  # fixed point of it, the half of L5 that I1 does not give
  # (plans/formal-verification.md has a table that meets I1 and breaks L5).
  @spec und_closed?(term()) :: boolean()
  def und_closed?(likely_subtags) when is_map(likely_subtags) do
    likely_subtags
    |> Map.to_list()
    |> all_und_closed?(likely_subtags)
  end

  def und_closed?(_likely_subtags) do
    false
  end

  defp all_und_closed?([], _likely_subtags) do
    true
  end

  defp all_und_closed?([{key, value} | entries], likely_subtags) do
    und_closed_entry?(key, value, likely_subtags) and all_und_closed?(entries, likely_subtags)
  end

  defp und_closed_entry?(
         {language, script, region},
         %{language: value_language, territory: territory},
         likely_subtags
       )
       when is_binary(value_language) and is_atom(territory) do
    if String.to_atom(value_language) == :und do
      not is_nil(script) and
        (not is_nil(region) or
           not Map.has_key?(likely_subtags, {language, script, Atom.to_string(territory)}))
    else
      true
    end
  end

  defp und_closed_entry?(_key, _value, _likely_subtags) do
    true
  end

  @doc false
  # I1, closure: every value of the likely subtags table is a fixed point
  # of `Resolution.maximize/2`, so maximizing a maximized locale changes
  # nothing.
  #
  # CLDR's Nila entry (`nil` to `nil-Latn-ID`) is left out: its language
  # is Elixir's `nil` as an atom, so no tag can carry it, and
  # `Localize.LanguageTag.parse/1` refuses it as `:not_representable`.
  @spec closed?(Resolution.likely_subtags()) :: boolean()
  def closed?(likely_subtags) when is_map(likely_subtags) do
    likely_subtags
    |> Map.to_list()
    |> all_closed?(likely_subtags)
  end

  defp all_closed?([], _likely_subtags) do
    true
  end

  defp all_closed?([{_key, value} | entries], likely_subtags) do
    fixed_point?(value, likely_subtags) and all_closed?(entries, likely_subtags)
  end

  defp fixed_point?(%{language: "nil"}, _likely_subtags) do
    true
  end

  defp fixed_point?(%{language: language, script: script, territory: territory}, likely_subtags) do
    triple = {String.to_atom(language), script, territory}
    Resolution.maximize(triple, likely_subtags) == {:ok, triple}
  end

  @doc false
  # The shape `Resolution` reads a parent table in: a map whose values are
  # subtags, a language, script and territory as atoms and a list of
  # variants. The bundle walk takes one aliased step from a listed parent
  # and carries its variants into the walk P3 bounds, which counts them,
  # so the laws that walk the table assume it.
  @spec parents_shaped?(term()) :: boolean()
  def parents_shaped?(parent_locales) when is_map(parent_locales) do
    parent_locales
    |> Map.to_list()
    |> all_parents_shaped?()
  end

  def parents_shaped?(_parent_locales) do
    false
  end

  defp all_parents_shaped?([]) do
    true
  end

  defp all_parents_shaped?([{_child, parent} | entries]) do
    shaped_subtags?(parent) and all_parents_shaped?(entries)
  end

  defp shaped_subtags?({language, script, territory, variants})
       when is_atom(language) and is_atom(script) and is_atom(territory) do
    proper_list?(variants)
  end

  defp shaped_subtags?(_subtags) do
    false
  end

  defp proper_list?([]) do
    true
  end

  defp proper_list?([_variant | variants]) do
    proper_list?(variants)
  end

  defp proper_list?(_variants) do
    false
  end

  @doc false
  # I2, the parent walk ends: from every parent the component's table
  # lists, `Resolution.parent/4` reaches the root within `fuel` steps.
  #
  # TR35 asks for no cycles and for every path to end at the root
  # (Parent Locales, invariants 4 and 5). A table without a cycle of its
  # own is not enough, because a listed parent may have more subtags than
  # its child (collation `yue` has the parent `zh-Hant`), and truncation
  # could lead back. Every step that is not a listed parent truncates or
  # reaches the root, so this bounds the walk from any locale `s` at
  # `size(s) + 1 + fuel` steps.
  @spec parent_walks_end?(
          Resolution.parent_locales(),
          atom(),
          Resolution.likely_subtags(),
          non_neg_integer()
        ) :: boolean()
  def parent_walks_end?(parent_locales, component, likely_subtags, fuel)
      when is_map(parent_locales) and is_integer(fuel) and fuel >= 0 do
    parent_locales
    |> Map.to_list()
    |> all_walks_end?(component, parent_locales, likely_subtags, fuel)
  end

  defp all_walks_end?([], _component, _parent_locales, _likely_subtags, _fuel) do
    true
  end

  defp all_walks_end?(
         [{_child, parent} | entries],
         component,
         parent_locales,
         likely_subtags,
         fuel
       ) do
    reaches_root?(parent, component, parent_locales, likely_subtags, fuel) and
      all_walks_end?(entries, component, parent_locales, likely_subtags, fuel)
  end

  @doc false
  # Whether iterating `Resolution.parent/4` from `subtags` reaches the root
  # within `fuel` steps.
  @spec reaches_root?(
          Resolution.subtags(),
          atom(),
          Resolution.parent_locales(),
          Resolution.likely_subtags(),
          non_neg_integer()
        ) :: boolean()
  def reaches_root?({:und, nil, nil, []}, _component, _parent_locales, _likely_subtags, _fuel) do
    true
  end

  def reaches_root?(_subtags, _component, _parent_locales, _likely_subtags, 0) do
    false
  end

  def reaches_root?(subtags, component, parent_locales, likely_subtags, fuel) when fuel > 0 do
    parent = Resolution.parent(subtags, component, parent_locales, likely_subtags)
    reaches_root?(parent, component, parent_locales, likely_subtags, fuel - 1)
  end

  @doc false
  # The number of subtags a locale has, `und` counting as none: the
  # measure truncation decreases.
  @spec size(Resolution.subtags()) :: non_neg_integer()
  def size({language, script, territory, variants}) do
    present(language != :und) + present(not is_nil(script)) +
      present(not is_nil(territory)) + length(variants)
  end

  defp present(true) do
    1
  end

  defp present(false) do
    0
  end

  @doc false
  # I3, index identity: no two subtags name the same CLDR locale id, so the
  # index can be read backwards and resolving the subtags of a resolved
  # locale gives it back. That the keys are the subtags each id parses to
  # is a property of how the index is built, which its data test checks.
  @spec index_injective?(Resolution.index()) :: boolean()
  def index_injective?(index) when is_map(index) do
    index
    |> Map.values()
    |> distinct?()
  end

  defp distinct?([]) do
    true
  end

  defp distinct?([locale_id | locale_ids]) do
    not :lists.member(locale_id, locale_ids) and distinct?(locale_ids)
  end
end
