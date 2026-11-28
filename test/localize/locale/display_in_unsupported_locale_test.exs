defmodule Localize.Locale.DisplayInUnsupportedLocaleTest do
  @moduledoc """
  A language switcher names each language in itself, including languages
  that are not supported locales. A CLDR locale id names its own data, so
  `Localize.Locale.load_and_store(:fa)` loads Persian whatever the supported
  locales are, and names are then written in Persian when it is asked for.
  The expected names are CLDR's, from `common/main/fa.xml`: language `fa`
  "فارسی", territory `IR` "ایران", script `Arab` "عربی", and from
  `common/main/de.xml` language `de` "Deutsch", and from
  `common/subdivisions/fr.xml` subdivision `gbsct` "Écosse".

  """

  # `put_supported_locales/1` changes the supported locales for the VM.
  use ExUnit.Case, async: false

  alias Localize.Locale.LocaleDisplay

  setup do
    original = Localize.supported_locales()
    :ok = Localize.put_supported_locales([:en, :de])
    on_exit(fn -> Localize.put_supported_locales(original) end)
  end

  test "a CLDR locale id loads its own data, not the locale that would serve it" do
    assert :ok = Localize.Locale.load_and_store(:fa)
    assert {:ok, :fa} = Localize.Locale.get(:fa, [:name])
    assert {:ok, %{standard: "فارسی"}} = Localize.Locale.get(:fa, [:languages, "fa"])
    assert {:ok, :en} = Localize.Locale.get(:en, [:name])
  end

  test "names are written in an unsupported locale once its data is loaded" do
    :ok = Localize.Locale.load_and_store(:fa)
    {:ok, built} = Localize.LanguageTag.new("fa")

    for locale <- ["fa", :fa, "fa-IR", built] do
      assert {:ok, "فارسی"} = LocaleDisplay.display_name("fa", locale: locale)
      assert {:ok, "فارسی"} = Localize.Language.display_name("fa", locale: locale)
    end

    assert {:ok, "ایران"} = Localize.Territory.display_name(:IR, locale: "fa")
    assert {:ok, "عربی"} = Localize.Script.display_name(:Arab, locale: "fa")

    :ok = Localize.Locale.load_and_store(:fr)
    assert {:ok, "Écosse"} = Localize.Territory.Subdivision.display_name(:gbsct, locale: "fr")
  end

  test "a supported locale is used as before" do
    assert {:ok, "Deutsch"} = LocaleDisplay.display_name("de", locale: "de")
  end

  test "naming in a locale loads nothing" do
    loaded? = Localize.Locale.loaded?(:sw)
    assert {:ok, _name} = LocaleDisplay.display_name("sw", locale: "sw")
    assert Localize.Locale.loaded?(:sw) == loaded?
  end

  test "formatting still uses the negotiated locale" do
    :ok = Localize.Locale.load_and_store(:fa)
    assert {:ok, "1,234"} = Localize.Number.to_string(1234, locale: "fa")
  end
end
