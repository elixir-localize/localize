defmodule Localize.Unit.MeasurementSystemTest do
  use ExUnit.Case, async: true

  alias Localize.Unit

  # Expected values from CLDR 49's measurementData, TR35's Unit
  # Preferences table, and ICU 79's `ulocdata_getMeasurementSystem` and
  # `ulocdata_getPaperSize`, which agree on every locale without `-u-ms`
  # (ICU ignores that key; TR35 has it override the region).
  describe "measurement_system_from_locale/2" do
    test "takes the region's system, explicit or likely" do
      assert Unit.measurement_system_from_locale("en") == {:ok, :us}
      assert Unit.measurement_system_from_locale("fr") == {:ok, :metric}
      assert Unit.measurement_system_from_locale("en-GB") == {:ok, :uk}
      assert Unit.measurement_system_from_locale("en-LR") == {:ok, :us}
      assert Unit.measurement_system_from_locale(:"en-AU") == {:ok, :metric}
    end

    test "takes a validated tag" do
      {:ok, language_tag} = Localize.validate_locale("en-GB")
      assert Unit.measurement_system_from_locale(language_tag) == {:ok, :uk}
    end

    test "honours -u-rg over the region" do
      assert Unit.measurement_system_from_locale("en-u-rg-gbzzzz") == {:ok, :uk}
      assert Unit.measurement_system_from_locale("en-GB-u-rg-uszzzz") == {:ok, :us}
      assert Unit.measurement_system_from_locale("fr-u-rg-uszzzz") == {:ok, :us}
    end

    test "honours -u-ms over -u-rg and the region" do
      assert Unit.measurement_system_from_locale("en-u-ms-metric") == {:ok, :metric}
      assert Unit.measurement_system_from_locale("fr-u-ms-ussystem") == {:ok, :us}
      assert Unit.measurement_system_from_locale("en-u-ms-uksystem") == {:ok, :uk}
      assert Unit.measurement_system_from_locale("en-u-rg-uszzzz-ms-metric") == {:ok, :metric}
      assert Unit.measurement_system_from_locale("en-GB-u-rg-gbzzzz-ms-ussystem") == {:ok, :us}
    end

    # TR35 Unit Preferences: "The strongest priority is the mu key, then
    # the ms key, then the rg key."
    test "for temperature, follows TR35's table" do
      assert Unit.measurement_system_from_locale(
               "en-u-rg-uszzzz-ms-ussystem-mu-celsius",
               :temperature
             ) ==
               {:ok, :metric}

      assert Unit.measurement_system_from_locale("en-u-rg-uszzzz-ms-metric", :temperature) ==
               {:ok, :metric}

      assert Unit.measurement_system_from_locale("en-u-rg-dezzzz", :temperature) == {:ok, :metric}
      assert Unit.measurement_system_from_locale("en-DE", :temperature) == {:ok, :metric}
      assert Unit.measurement_system_from_locale("en", :temperature) == {:ok, :us}
    end

    test "for temperature, takes the region's exceptions and -u-mu" do
      assert Unit.measurement_system_from_locale("en-LR", :temperature) == {:ok, :metric}
      assert Unit.measurement_system_from_locale("en-BS", :temperature) == {:ok, :us}
      assert Unit.measurement_system_from_locale("fr-u-mu-fahrenhe", :temperature) == {:ok, :us}
      assert Unit.measurement_system_from_locale("en-u-mu-kelvin", :temperature) == {:ok, :metric}
      assert Unit.measurement_system_from_locale("fr-u-mu-fahrenhe") == {:ok, :metric}
    end

    test "for paper size, takes the region and -u-rg, not -u-ms" do
      assert Unit.measurement_system_from_locale("en-CA", :paper_size) == {:ok, :us_letter}
      assert Unit.measurement_system_from_locale("fr", :paper_size) == {:ok, :a4}
      assert Unit.measurement_system_from_locale("en", :paper_size) == {:ok, :us_letter}

      assert Unit.measurement_system_from_locale("fr-u-rg-cazzzz", :paper_size) ==
               {:ok, :us_letter}

      assert Unit.measurement_system_from_locale("en-u-ms-metric", :paper_size) ==
               {:ok, :us_letter}
    end

    test "returns an error for an invalid locale or category" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Unit.measurement_system_from_locale("xx-garbage!")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Unit.measurement_system_from_locale("en-u-ms-stanford")

      assert {:error, %Localize.InvalidLocaleError{}} = Unit.measurement_system_from_locale(nil)
      assert {:error, %Localize.InvalidLocaleError{}} = Unit.measurement_system_from_locale("")
      assert {:error, %Localize.InvalidLocaleError{}} = Unit.measurement_system_from_locale(:"")
      assert {:error, %Localize.InvalidLocaleError{}} = Unit.measurement_system_from_locale(42)

      assert {:error, %Localize.InvalidValueError{value: :bogus}} =
               Unit.measurement_system_from_locale("en", :bogus)

      assert {:error, %Localize.InvalidValueError{}} =
               Unit.measurement_system_from_locale("en", nil)
    end
  end

  # Expected values from CLDR 49's measurementData.
  describe "measurement_system_for_territory/2" do
    test "returns the territory's system in an ok tuple" do
      assert Unit.measurement_system_for_territory(:US) == {:ok, :us}
      assert Unit.measurement_system_for_territory(:GB) == {:ok, :uk}
      assert Unit.measurement_system_for_territory(:"001") == {:ok, :metric}
      assert Unit.measurement_system_for_territory("fr") == {:ok, :metric}
    end

    test "returns the temperature exceptions and the paper size" do
      assert Unit.measurement_system_for_territory(:LR, :temperature) == {:ok, :metric}
      assert Unit.measurement_system_for_territory(:BS, :temperature) == {:ok, :us}
      assert Unit.measurement_system_for_territory(:CA, :paper_size) == {:ok, :us_letter}
      assert Unit.measurement_system_for_territory(:DE, :paper_size) == {:ok, :a4}
    end

    test "returns an error for an invalid territory or category" do
      for territory <- [nil, :"", "", 42, "not a territory"] do
        assert {:error, %Localize.UnknownTerritoryError{}} =
                 Unit.measurement_system_for_territory(territory)
      end

      assert {:error, %Localize.InvalidValueError{value: :bogus}} =
               Unit.measurement_system_for_territory(:US, :bogus)
    end
  end
end
