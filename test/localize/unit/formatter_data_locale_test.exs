defmodule Localize.Unit.FormatterDataLocaleTest do
  # A unit's plural form is chosen by the plural rules of the locale whose
  # data its patterns are, since they are written in that locale's language.
  # These tests narrow the supported locales, which is global, so they do
  # not run alongside other tests.
  use ExUnit.Case, async: false

  setup do
    original_supported = Localize.supported_locales()

    on_exit(fn ->
      Localize.put_supported_locales(original_supported)
    end)

    :ok
  end

  describe "a locale served by another locale's data" do
    setup do
      Localize.put_supported_locales([:en])
      :ok
    end

    # Russian rules make 21 `one`, which would select "meter".
    test "chooses the plural form by the rules of the data's locale" do
      unit = Localize.Unit.new!(21, "meter")

      assert Localize.Unit.to_string(unit, locale: "ru") == {:ok, "21 meters"}

      assert {:ok, [_number, _space, %{type: :unit, value: "meters"}]} =
               Localize.Unit.to_parts(unit, locale: "ru")
    end

    test "chooses the plural form of a prefixed unit by the rules of the data's locale" do
      unit = Localize.Unit.new!(21, "kilometer")

      assert Localize.Unit.to_string(unit, locale: "ru") == {:ok, "21 kilometers"}
    end
  end

  describe "a locale served by its own data" do
    test "chooses the plural form by its own rules" do
      unit = Localize.Unit.new!(21, "meter")

      assert Localize.Unit.to_string(unit, locale: "ru") == {:ok, "21 метр"}
    end
  end
end
