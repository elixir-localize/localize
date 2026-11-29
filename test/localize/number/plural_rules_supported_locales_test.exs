defmodule Localize.Number.PluralRulesSupportedLocalesTest do
  @moduledoc """
  Plural rules are the requested locale's, whatever locales the
  application supports. CLDR has plural rules for every locale, so they
  follow the `plurals` chain of the locale a request resolves to, not the
  configured locale that serves its data: `ru` in an application
  configured for `en` alone took English rules. The expected categories
  are CLDR's (`common/supplemental/plurals.xml` and `ordinals.xml`,
  `release-49`).

  """

  # `put_supported_locales/1` changes the supported locales for the VM.
  use ExUnit.Case, async: false

  alias Localize.Number.PluralRule.{Cardinal, Ordinal}

  setup do
    original = Localize.supported_locales()
    on_exit(fn -> Localize.put_supported_locales(original) end)
    :ok = Localize.put_supported_locales([:en])
  end

  test "Russian takes its own cardinal rules when only en is supported" do
    assert Enum.sort(Keyword.keys(Cardinal.plural_rules_for("ru"))) ==
             Enum.sort([:one, :few, :many, :other])

    assert Cardinal.plural_rule(1, "ru") == :one
    assert Cardinal.plural_rule(3, "ru") == :few
    assert Cardinal.plural_rule(5, "ru") == :many
    assert Cardinal.plural_rule(11, "ru") == :many
  end

  test "Russian takes its own ordinal rules when only en is supported" do
    assert Keyword.keys(Ordinal.plural_rules_for("ru")) == [:other]
    assert Ordinal.plural_rule(2, "ru") == :other
  end

  test "French zero is one when only en is supported" do
    assert Cardinal.plural_rule(0, "fr") == :one
  end

  test "pt-PT takes its own rules, not pt's, when only en is supported" do
    assert Cardinal.plural_rule(0, "pt") == :one
    assert Cardinal.plural_rule(0, "pt-PT") == :other
    assert Cardinal.plural_rule(1, "pt-PT") == :one
  end

  test "a validated tag gives the same rules as its string" do
    {:ok, tag} = Localize.validate_locale("ru")
    assert tag.matched_locale_id == :en
    assert Cardinal.plural_rule(3, tag) == :few
  end

  test "the root takes the root's rules" do
    assert Keyword.keys(Cardinal.plural_rules_for("und")) == [:other]
  end
end
