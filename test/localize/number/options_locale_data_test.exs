defmodule Localize.Number.OptionsLocaleDataTest do
  # `Localize.Number.Format.Options.validate_options/2` reads a locale's
  # number system, symbols, formats and minimum grouping digits from the
  # number data the data pipeline stores with each locale (#67), and keeps
  # nothing in `Localize.FormatCache` for them. The data must be the same
  # as the lookups it replaces.
  #
  # async: false because these tests assert what the global cache holds,
  # which other tests fill, evict from and clear while they run, as
  # `format_cache_test.exs` does.
  use ExUnit.Case, async: false

  alias Localize.FormatCache
  alias Localize.Number.Format
  alias Localize.Number.Format.Options
  alias Localize.Number.Symbol

  defp key(locale_id, system) do
    {:localize, :number_locale_data, locale_id, system}
  end

  describe "the resolved locale data" do
    test "is read from the locale's number data, not kept in the format cache" do
      FormatCache.clear()
      assert {:ok, %Options{}} = Options.validate_options(0, locale: :en)
      assert FormatCache.lookup(key(:en, :default)) == :miss

      {:ok, language_tag} = Localize.validate_locale(:en)

      {:ok, %{by_system: %{latn: locale_data}}} =
        Localize.Locale.get(language_tag, [:number_data])

      assert locale_data.system_name == :latn
      assert locale_data.minimum_grouping_digits == 1
      assert %{standard: "#,##0.###", currency_spacing: %{}} = locale_data.formats
      refute Map.has_key?(locale_data.formats, :decimal_short)
      assert %Symbol{decimal: %{standard: "."}} = locale_data.symbols
    end

    test "is the same on every validation" do
      assert {:ok, first} = Options.validate_options(0, locale: :es, currency: :EUR)
      assert {:ok, second} = Options.validate_options(0, locale: :es, currency: :EUR)
      assert second == first
    end

    test "matches the lookups it replaces" do
      {:ok, language_tag} = Localize.validate_locale(:de)
      assert {:ok, options} = Options.validate_options(0, locale: language_tag)

      assert options.number_system == :latn
      assert {:ok, options.symbols} == Symbol.number_symbols_for(language_tag, :latn)
      assert {:ok, %Format{standard: standard}} = Format.formats_for(language_tag, :latn)
      assert options.format == standard

      assert {:ok, options.locale_minimum_grouping_digits} ==
               Format.minimum_grouping_digits_for(language_tag)
    end

    test "carries the locale's minimum grouping digits apart from the option" do
      assert {:ok, options} = Options.validate_options(0, locale: :es)
      assert options.locale_minimum_grouping_digits == 2
      assert is_nil(options.minimum_grouping_digits)

      assert {:ok, options} = Options.validate_options(0, locale: :es, minimum_grouping_digits: 1)
      assert options.locale_minimum_grouping_digits == 2
      assert options.minimum_grouping_digits == 1
    end
  end

  describe "the number system" do
    test "is the system named, or the one a system type names" do
      assert {:ok, %Options{number_system: :latn}} = Options.validate_options(0, locale: :ar)

      assert {:ok, %Options{number_system: :arab}} =
               Options.validate_options(0, locale: :ar, number_system: :native)

      assert {:ok, %Options{number_system: :arab}} =
               Options.validate_options(0, locale: :ar, number_system: :arab)
    end

    test "is a tag's -u-nu- system" do
      assert {:ok, options} = Options.validate_options(0, locale: "en-u-nu-thai")
      assert options.number_system == :thai
      assert options.format == "#,##0.###"
      assert Localize.Number.to_string(1234.5, options) == {:ok, "๑,๒๓๔.๕"}
    end

    test "named by a tag's -u-nu- is apart from the same name given as an option" do
      for _round <- 1..2 do
        assert {:error, %Localize.UnknownNumberSystemError{}} =
                 Localize.Number.to_string(1234, locale: :en, number_system: :finance)

        assert Localize.Number.to_string(1234, locale: "en-u-nu-finance") == {:ok, "1,234"}

        assert {:error, %Localize.UnknownNumberSystemError{}} =
                 Localize.Number.to_string(1234, locale: "en-u-nu-hebr", number_system: :finance)
      end
    end

    test "is an error when unknown" do
      assert {:error, %Localize.UnknownNumberSystemError{}} =
               Options.validate_options(0, locale: :en, number_system: :nonesuch)
    end
  end

  describe "formatting with the number data" do
    test "writes the same string as the readers it replaces" do
      assert Localize.Number.to_string(1234.5, locale: :en) == {:ok, "1,234.5"}
      assert Localize.Number.to_string(1234.5, locale: :es) == {:ok, "1234,5"}
      assert Localize.Number.to_string(12_345.5, locale: :es) == {:ok, "12.345,5"}

      assert Localize.Number.to_string(1234.5, locale: :de, currency: :EUR) ==
               {:ok, "1.234,50\u00A0€"}

      assert Localize.Number.to_string(1234.5, locale: :ar, number_system: :arab) ==
               {:ok, "١٬٢٣٤٫٥"}

      assert Localize.Number.to_string(1234, locale: :en, format: :short) == {:ok, "1.2K"}

      assert Localize.Number.to_string(1234, locale: :en, number_system: :roman) ==
               {:ok, "MCCXXXIV"}
    end
  end
end
