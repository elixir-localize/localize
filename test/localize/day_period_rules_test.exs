defmodule Localize.DayPeriodRulesTest do
  @moduledoc """
  A locale's `dayPeriodRules` are found along its fallback chain, as a
  `matched_locale_id`, never by the first subtag of its text. CLDR's
  `common/supplemental/dayPeriods.xml` gives `es` a `morning1`
  (madrugada) from 00:00 to 06:00, and `es_CO` rules of its own in which
  00:00 to 12:00 is `morning2` (mañana).

  """

  use ExUnit.Case, async: true

  describe "Localize.SupplementalData.day_period_rules/1" do
    test "takes a locale's own rules where it has them" do
      refute Localize.SupplementalData.day_period_rules(:"es-CO") ==
               Localize.SupplementalData.day_period_rules(:es)
    end

    test "takes the rules of the nearest locale on its chain that has them" do
      assert Localize.SupplementalData.day_period_rules(:"es-MX") ==
               Localize.SupplementalData.day_period_rules(:es)

      assert Localize.SupplementalData.day_period_rules("es_MX") ==
               Localize.SupplementalData.day_period_rules(:es)

      # The plurals component's chain, in which `zh-Hant`'s parent is `zh`,
      # not the root it has in the main component.
      assert Localize.SupplementalData.day_period_rules(:"zh-Hant") ==
               Localize.SupplementalData.day_period_rules(:zh)

      refute is_nil(Localize.SupplementalData.day_period_rules(:zh))
    end

    test "is nil for a locale that does not validate" do
      assert is_nil(Localize.SupplementalData.day_period_rules("not a locale"))
    end
  end

  describe "the flexible day period" do
    test "formats with the locale's own rules" do
      assert {:ok, "3 de la madrugada"} =
               Localize.Time.to_string(~T[03:00:00], format: "h B", locale: "es")

      assert {:ok, "3 de la mañana"} =
               Localize.Time.to_string(~T[03:00:00], format: "h B", locale: "es-CO")

      assert {:ok, "3 de la madrugada"} =
               Localize.Time.to_string(~T[03:00:00], format: "h B", locale: "es-MX")
    end

    test "parses with the locale's own rules" do
      assert {:ok, ~T[03:00:00]} = Localize.Time.parse("3 de la mañana", locale: "es-CO")
    end
  end
end
