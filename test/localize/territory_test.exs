defmodule Localize.TerritoryTest do
  use ExUnit.Case, async: true

  alias Localize.Territory

  doctest Localize.Territory

  # ── known_styles / known_territories ──────────────────────────

  test "known_territories/0 returns all CLDR territory codes" do
    territories = Territory.known_territories()
    assert :US in territories
    assert :EU in territories
    assert :"001" in territories
  end

  test "known_styles/0 returns the CLDR style set" do
    assert [:short, :standard, :variant] == Territory.known_styles()
  end

  # ── display_name ──────────────────────────────────────────────

  describe "display_name/2" do
    test "returns localized territory name with default style" do
      assert {:ok, "United States"} == Territory.display_name(:US)
      assert {:ok, "United Kingdom"} == Territory.display_name(:GB)
    end

    test "accepts string territory codes" do
      assert {:ok, "United States"} == Territory.display_name("US")
    end

    test "returns short style" do
      assert {:ok, "US"} == Territory.display_name(:US, style: :short)
      assert {:ok, "UK"} == Territory.display_name(:GB, style: :short)
    end

    test "returns name in another locale" do
      assert {:ok, "Reino Unido"} == Territory.display_name(:GB, locale: :pt)
      assert {:ok, "Estados Unidos"} == Territory.display_name(:US, locale: :pt)
    end

    test "returns error for unknown territory" do
      assert {:error, %Localize.UnknownTerritoryError{}} =
               Territory.display_name(:ZZZZ)
    end

    test "returns error for unknown style" do
      assert {:error, %Localize.UnknownStyleError{}} =
               Territory.display_name(:US, style: :zzz)
    end
  end

  describe "display_name!/2" do
    test "returns name on success" do
      assert "United States" == Territory.display_name!(:US)
      assert "UK" == Territory.display_name!(:GB, style: :short)
      assert "Reino Unido" == Territory.display_name!(:GB, locale: :pt)
    end

    test "raises on unknown territory" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.display_name!(:ZZZZ)
      end
    end

    test "raises on unknown style" do
      assert_raise Localize.UnknownStyleError, fn ->
        Territory.display_name!(:US, style: :zzz)
      end
    end
  end

  # ── translate_territory ───────────────────────────────────────

  describe "translate_territory/3" do
    test "translates from one locale to another" do
      assert {:ok, "Reino Unido"} ==
               Territory.translate_territory("United Kingdom", :en, to: :pt)

      assert {:ok, "United Kingdom"} ==
               Territory.translate_territory("Reino Unido", :pt, to: :en)
    end

    test "translates short names" do
      assert {:ok, "Estados Unidos"} ==
               Territory.translate_territory("US", :en, to: :pt)
    end

    test "returns error for unknown territory name" do
      assert {:error, %Localize.UnknownTerritoryError{}} =
               Territory.translate_territory("Unknown Country", :en, to: :pt)
    end
  end

  describe "translate_territory!/3" do
    test "returns translated name on success" do
      assert "Reino Unido" ==
               Territory.translate_territory!("United Kingdom", :en, to: :pt)

      assert "United Kingdom" ==
               Territory.translate_territory!("Reino Unido", :pt, to: :en)
    end

    test "raises on unknown territory name" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.translate_territory!("Unknown Country", :en, to: :pt)
      end
    end
  end

  # ── to_territory_code ─────────────────────────────────────────

  describe "to_territory_code/2" do
    test "finds territory code from display name" do
      assert {:ok, :GB} == Territory.to_territory_code("United Kingdom", :en)
      assert {:ok, :GB} == Territory.to_territory_code("Reino Unido", :pt)
      assert {:ok, :US} == Territory.to_territory_code("United States", :en)
      assert {:ok, :US} == Territory.to_territory_code("Estados Unidos", :pt)
    end

    test "finds territory code from short name" do
      assert {:ok, :GB} == Territory.to_territory_code("UK", :en)
    end

    # Which names collide changes from one CLDR release to the next (CLDR 49
    # has none), so these build the names they need, after CLDR 48's: 003,
    # 018 and 021 are regions containing others, ZA is a country.
    test "a name as written is matched before its normalised form" do
      territories = %{
        "003": %{standard: "America dal Nord"},
        "021": %{standard: "America dal nord"}
      }

      assert Territory.code_for_name(territories, "America dal Nord") == :"003"
      assert Territory.code_for_name(territories, "America dal nord") == :"021"
    end

    test "a country is preferred to a region of the same name" do
      territories = %{
        "018": %{standard: "Àfrica di sciroccu"},
        ZA: %{standard: "Àfrica di sciroccu"}
      }

      assert Territory.code_for_name(territories, "Àfrica di sciroccu") == :ZA
    end

    test "a name is matched ignoring case" do
      assert {:ok, :GB} == Territory.to_territory_code("united kingdom", :en)
    end

    test "returns error for unknown name" do
      assert {:error, %Localize.UnknownTerritoryError{}} =
               Territory.to_territory_code("Unknown Country", :en)
    end
  end

  describe "to_territory_code!/2" do
    test "returns code on success" do
      assert :GB == Territory.to_territory_code!("United Kingdom", :en)
      assert :GB == Territory.to_territory_code!("Reino Unido", :pt)
    end

    test "raises on unknown name" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.to_territory_code!("Unknown Country", :en)
      end
    end
  end

  # ── parent ────────────────────────────────────────────────────

  describe "parent/1" do
    test "returns parent territories" do
      assert {:ok, parents} = Territory.parent(:GB)
      assert :"154" in parents
      assert :UN in parents
    end

    test "returns parents for FR including EU and EZ" do
      assert {:ok, parents} = Territory.parent(:FR)
      assert :"155" in parents
      assert :EU in parents
      assert :EZ in parents
      assert :UN in parents
    end

    test "returns error for unknown territory" do
      assert {:error, %Localize.UnknownTerritoryError{}} = Territory.parent(:ZZZZ)
    end

    test "returns error for territory with no parents" do
      assert {:error, %Localize.NoParentTerritoryError{territory: :"001"}} =
               Territory.parent(:"001")
    end
  end

  describe "parent!/1" do
    test "returns parents on success" do
      parents = Territory.parent!(:DK)
      assert :"154" in parents
      assert :UN in parents
    end

    test "GB is no longer in EU" do
      parents = Territory.parent!(:GB)
      refute :EU in parents
    end

    test "raises on unknown territory" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.parent!(:ZZZZ)
      end
    end
  end

  # ── children ──────────────────────────────────────────────────

  describe "children/1" do
    test "returns child territories" do
      assert {:ok, children} = Territory.children(:EU)
      assert :FR in children
      assert :DE in children
      assert :DK in children
    end

    test "returns error for territory with no children" do
      assert {:error, %Localize.UnknownTerritoryError{}} = Territory.children(:DK)
    end

    test "returns error for unknown territory" do
      assert {:error, %Localize.UnknownTerritoryError{}} = Territory.children(:ZZZZ)
    end
  end

  describe "children!/1" do
    test "returns children on success" do
      children = Territory.children!(:EU)
      assert :FR in children
    end

    test "raises on territory with no children" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.children!(:DK)
      end
    end
  end

  # ── contains? ─────────────────────────────────────────────────

  describe "contains?/2" do
    test "returns true when parent contains child" do
      assert Territory.contains?(:EU, :DK)
      assert Territory.contains?(:"001", :"019")
    end

    test "returns false when not a containment relationship" do
      refute Territory.contains?(:DK, :EU)
      refute Territory.contains?(:US, :GB)
    end

    test "string and atom territories are equivalent" do
      assert Territory.contains?("EU", "DK") == Territory.contains?(:EU, :DK)
      assert Territory.contains?("eu", "dk")
      refute Territory.contains?("DK", "EU")
    end

    test "returns false for an invalid territory instead of raising" do
      refute Territory.contains?("not-a-territory", :DK)
      refute Territory.contains?(:EU, "not-a-territory")
    end
  end

  # ── info ──────────────────────────────────────────────────────

  describe "info/1" do
    test "returns territory metadata" do
      assert {:ok, info} = Territory.info(:US)
      assert info.gdp == 24_660_000_000_000
      assert info.population == 341_963_000
      assert info.literacy_percent == 99
      assert is_list(info.currency)
      assert is_map(info.measurement_system)
      assert is_map(info.language_population)
    end

    test "accepts string territory codes" do
      assert {:ok, info} = Territory.info("US")
      assert info.gdp == 24_660_000_000_000
    end

    test "returns error for unknown territory" do
      assert {:error, %Localize.UnknownTerritoryError{}} = Territory.info(:ZZZZ)
    end

    test "returns error for region without info" do
      assert {:error, %Localize.UnknownTerritoryError{}} = Territory.info(:"155")
    end
  end

  describe "info!/1" do
    test "returns info on success" do
      info = Territory.info!(:US)
      assert info.gdp == 24_660_000_000_000
    end

    test "raises on unknown territory" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.info!(:ZZZZ)
      end
    end
  end

  # ── territory_codes ───────────────────────────────────────────

  describe "territory_codes/1" do
    test "returns map of territory codes with alpha3 and numeric" do
      codes = Territory.territory_codes()
      assert %{alpha3: "USA", numeric: "840"} = Map.get(codes, :US)
      assert %{alpha3: "GBR", numeric: "826"} = Map.get(codes, :GB)
    end

    test "iso_3166: true filters out CLDR-only and exceptional codes" do
      codes = Territory.territory_codes(iso_3166: true)
      assert Map.has_key?(codes, :US)
      assert Map.has_key?(codes, :GB)
      assert Map.has_key?(codes, :DE)
      # CLDR-only / user-assigned codes are excluded.
      refute Map.has_key?(codes, :IC)
      refute Map.has_key?(codes, :EA)
      refute Map.has_key?(codes, :XK)
      # Exceptional reservations are excluded.
      refute Map.has_key?(codes, :AC)
      refute Map.has_key?(codes, :DG)
      refute Map.has_key?(codes, :TA)
    end

    test "the ISO 3166 subset is smaller than the full territory map" do
      assert map_size(Territory.territory_codes(iso_3166: true)) <
               map_size(Territory.territory_codes())
    end
  end

  # ── to_currency_code ──────────────────────────────────────────

  describe "to_currency_code/1" do
    test "returns current currency for territory" do
      assert {:ok, :USD} == Territory.to_currency_code(:US)
      assert {:ok, :GBP} == Territory.to_currency_code(:GB)
    end

    test "accepts string territory codes" do
      assert {:ok, :DKK} == Territory.to_currency_code("DK")
    end

    test "returns error for unknown territory" do
      assert {:error, %Localize.UnknownTerritoryError{}} =
               Territory.to_currency_code(:ZZZZ)
    end
  end

  describe "to_currency_code!/1" do
    test "returns currency code on success" do
      assert :USD == Territory.to_currency_code!(:US)
      assert :GBP == Territory.to_currency_code!(:GB)
    end

    test "raises on unknown territory" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.to_currency_code!(:ZZZZ)
      end
    end
  end

  # ── to_currency_codes ─────────────────────────────────────────

  describe "to_currency_codes/1" do
    test "returns active currency codes sorted by start date" do
      assert {:ok, [:USD]} == Territory.to_currency_codes(:US)
    end

    test "returns error for unknown territory" do
      assert {:error, %Localize.UnknownTerritoryError{}} =
               Territory.to_currency_codes(:ZZZZ)
    end
  end

  describe "to_currency_codes!/1" do
    test "returns codes on success" do
      assert [:USD] == Territory.to_currency_codes!(:US)
    end

    test "raises on unknown territory" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.to_currency_codes!(:ZZZZ)
      end
    end
  end

  # ── individual_territories ────────────────────────────────────

  describe "individual_territories/0" do
    test "returns sorted list of individual territory codes" do
      codes = Territory.individual_territories()
      assert :US in codes
      assert :GB in codes
      assert :FR in codes
    end

    test "does not include region codes" do
      codes = Territory.individual_territories()
      refute :"001" in codes
      refute :"019" in codes
    end
  end

  # ── normalize_name ────────────────────────────────────────────

  describe "normalize_name/1" do
    test "downcases and normalizes" do
      assert "united states" == Territory.normalize_name("United States")
      assert "congo - brazzaville" == Territory.normalize_name("Congo - Brazzaville")
    end

    test "removes & and ." do
      assert "trinidadtobago" == Territory.normalize_name("Trinidad & Tobago")
      assert "st helena" == Territory.normalize_name("St. Helena")
    end
  end

  # ── LanguageTag-accepting heads ────────────────────────────────

  describe "functions accepting a LanguageTag" do
    setup do
      {:ok, tag} = Localize.validate_locale("en-GB")
      %{tag: tag}
    end

    test "parent/1 resolves the tag territory", %{tag: tag} do
      assert Territory.parent(tag) == {:ok, [:"154", :UN]}
    end

    test "children/1 resolves the tag territory", %{tag: tag} do
      assert Territory.children(tag) ==
               {:error, Localize.UnknownTerritoryError.exception(territory: :GB)}
    end

    test "contains?/2 accepts a tag on either side", %{tag: tag} do
      refute Territory.contains?(tag, :GB)
      assert Territory.contains?(:"154", tag)
    end

    test "info/1 resolves the tag territory", %{tag: tag} do
      assert {:ok, info} = Territory.info(tag)
      assert is_map(info)
    end

    test "to_currency_code/1 resolves the tag territory", %{tag: tag} do
      assert Territory.to_currency_code(tag) == {:ok, :GBP}
    end

    test "to_currency_codes/1 resolves the tag territory", %{tag: tag} do
      assert Territory.to_currency_codes(tag) == {:ok, [:GBP]}
    end

    test "default_territory/1 returns the tag territory", %{tag: tag} do
      assert Territory.default_territory(tag) == {:ok, :GB}
    end

    test "territory_from_locale/1 returns the tag territory", %{tag: tag} do
      assert Territory.territory_from_locale(tag) == {:ok, :GB}
    end

    test "territory_from_locale/1 prefers the -u-rg- override" do
      {:ok, tag} = Localize.validate_locale("en-u-rg-eszzzz")
      assert Territory.territory_from_locale(tag) == {:ok, :ES}
    end

    # TR35's region override names a region ("gbzzzz") or one of its
    # subdivisions (ISO 3166-2's GB-SCT, Scotland, and US-CA, California),
    # whose region is the territory.
    test "territory_from_locale/1 takes the region of a -u-rg- subdivision" do
      assert Territory.territory_from_locale("en-u-rg-gbsct") == {:ok, :GB}
      assert Territory.territory_from_locale("en-AU-u-rg-gbsct") == {:ok, :GB}
      assert Territory.territory_from_locale("fr-u-rg-usca") == {:ok, :US}
      assert Territory.territory_from_locale("en-US-u-rg-gbzzzz") == {:ok, :GB}
    end

    test "a -u-rg- subdivision gives its region to the functions of a territory" do
      {:ok, scotland} = Localize.validate_locale("en-u-rg-gbsct")

      assert Localize.Currency.current_currency_from_locale(scotland) == {:ok, :GBP}
      assert {:ok, subdivisions} = Localize.Territory.Subdivision.for_territory(scotland)
      assert :gbsct in subdivisions
    end

    # A struct built by hand can carry an override that names no region,
    # which is reported rather than passed on.
    test "territory_from_locale/1 reports an override that names no region" do
      {:ok, tag} = Localize.validate_locale("en-AU")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Territory.territory_from_locale(%{tag | locale: Map.put(tag.locale, :rg, :x)})
    end

    test "unicode_flag/1 uses the tag territory", %{tag: tag} do
      assert Territory.unicode_flag(tag) == {:ok, "🇬🇧"}
    end

    # `default_territory/1` infers a territory from likely subtags, as for
    # the locale's text.
    test "unicode_flag/1 without a territory takes the likely one" do
      {:ok, parsed} = Localize.LanguageTag.parse("en")
      assert parsed.territory == nil

      assert Territory.unicode_flag(parsed) == {:ok, "🇺🇸"}
    end
  end

  describe "translate_territory/2" do
    test "defaults the target to the current locale" do
      assert Territory.translate_territory("United Kingdom", :en) == {:ok, "United Kingdom"}
    end

    test "translate_territory!/3 returns the translation" do
      assert Territory.translate_territory!("United Kingdom", :en, to: :pt) == "Reino Unido"
    end
  end

  describe "error and edge branches" do
    test "to_currency_code/1 for a territory with no currency" do
      assert Territory.to_currency_code(:AQ) ==
               {:error, Localize.UnknownCurrencyError.exception(currency: :AQ)}
    end

    test "territory_chain/1 for the world root" do
      assert Territory.territory_chain(:"001") == {:ok, [:"001"]}
    end

    test "unicode_flag!/1 raises for an invalid territory" do
      assert_raise Localize.UnknownTerritoryError, fn ->
        Territory.unicode_flag!("not-a-territory")
      end
    end

    test "territory_codes/1 filters to ISO 3166 codes" do
      iso_codes = Territory.territory_codes(iso_3166: true)
      all_codes = Territory.territory_codes()

      assert Map.has_key?(iso_codes, :GB)
      refute Map.has_key?(iso_codes, :"001")
      assert map_size(all_codes) > map_size(iso_codes)
    end
  end
end
