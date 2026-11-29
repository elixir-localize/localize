defmodule Localize.StartTablesTest do
  use ExUnit.Case, async: true

  # Rule 14: the tables Localize builds from its bundled data are built when
  # it starts, so no call writes `:persistent_term` for them later. Each key
  # below is present once Localize has started, before any call reaches it.
  @start_keys [
    {:localize, :version},
    {:localize, :default_locale},
    {:localize, :distance_trie},
    {:localize, :supplemental, "likely_subtags.etf"},
    {:localize, :supplemental, "weeks.etf"},
    {:localize, :validity, "validity_u.etf"},
    {Localize.LanguageTag, :language_aliases},
    {Localize.LanguageTag, :supported_tag_index},
    {Localize.Locale, :locale_chains, :main},
    {Localize.Locale, :locale_chains, :plurals},
    {Localize.Locale.Inheritance, :parent_locales, :collations},
    {Localize.Number.Lexicon, :decimal_digits},
    {Localize.Unit, :known_base_units},
    {:localize, :currency, :known_code_strings},
    {:localize, :combining_classes},
    {:localize, :collation_tailorings}
  ]

  # Built by `Localize.Collation.Table` once its table has loaded.
  @collation_keys [
    {Localize.Collation.Variable, :primary_range, :space},
    {Localize.Collation.Variable, :primary_range, :currency},
    {:localize, :collation_reorder_blocks}
  ]

  test "the constant tables are built at start" do
    for key <- @start_keys do
      assert {key, :persistent_term.get(key, :absent) != :absent} == {key, true}
    end
  end

  test "the tables derived from the collation table are built when it loads" do
    :ok = Localize.Collation.Table.ensure_loaded()

    for key <- @collation_keys do
      assert {key, :persistent_term.get(key, :absent) != :absent} == {key, true}
    end
  end
end
