defmodule Localize.Number.FormatTest do
  use ExUnit.Case, async: true

  doctest Localize.Number.Format

  alias Localize.Number.Format

  describe "all_formats_for/1" do
    test "returns formats keyed by number system" do
      {:ok, formats} = Format.all_formats_for(:en)
      assert is_map(formats)
      assert Map.has_key?(formats, :latn)
      assert %Format{} = formats[:latn]
    end

    test "format struct has standard field" do
      {:ok, formats} = Format.all_formats_for(:en)
      latn = formats[:latn]
      assert is_binary(latn.standard)
    end

    test "derives the per mille pattern from the percent pattern" do
      {:ok, formats} = Format.all_formats_for(:en)
      assert "#,##0\u2030" == formats[:latn].permille

      {:ok, formats} = Format.all_formats_for(:tr)
      assert "\u2030#,##0" == formats[:latn].permille
    end
  end

  describe "formats_for/2" do
    test "returns formats for default number system" do
      {:ok, format} = Format.formats_for(:en, :default)
      assert %Format{} = format
      assert is_binary(format.standard)
    end

    test "returns formats for latn" do
      {:ok, format} = Format.formats_for(:en, :latn)
      assert %Format{} = format
    end
  end

  describe "minimum_grouping_digits_for/1" do
    test "returns minimum grouping digits for English" do
      {:ok, digits} = Format.minimum_grouping_digits_for(:en)
      assert is_integer(digits)
      assert digits >= 1
    end
  end

  describe "default_grouping_for/1" do
    test "returns grouping for English" do
      {:ok, grouping} = Format.default_grouping_for(:en)
      assert %{integer: %{first: 3, rest: 3}} = grouping
      assert %{fraction: %{first: 0, rest: 0}} = grouping
    end
  end

  describe "format_styles_for/2" do
    test "returns available format styles" do
      {:ok, styles} = Format.format_styles_for(:en, :latn)
      assert :standard in styles
      assert :currency in styles
      assert :percent in styles
    end
  end

  describe "format_system_types_for/1" do
    test "returns system types for a locale" do
      {:ok, types} = Format.format_system_types_for(:en)
      assert :default in types
      assert :native in types
    end

    # Regression: the types came back in the atom-creation order of the
    # locale's number-systems map, which differs between VMs.
    test "returns the types in known_number_system_types/0 order" do
      assert Format.format_system_types_for(:ja) ==
               {:ok, [:default, :native, :traditional, :finance]}
    end
  end

  describe "very long numbers" do
    test "a 20,000-digit integer and a 6,000-digit Decimal group every three digits" do
      integer = Integer.pow(10, 20_000)
      assert {:ok, integer_string} = Localize.Number.to_string(integer, locale: :en)
      assert_grouped(integer_string, integer)

      # 10^6002 is within decimal128's exponent range; a Decimal past it
      # formats as infinity.
      decimal = Integer.pow(10, 6_002)
      assert {:ok, decimal_string} = Localize.Number.to_string(Decimal.new(decimal), locale: :en)
      assert_grouped(decimal_string, decimal)
    end
  end

  defp assert_grouped(string, integer) do
    assert Regex.match?(~r/\A\d{1,3}(,\d{3})*\z/, string)
    assert String.replace(string, ",", "") == Integer.to_string(integer)
  end

  describe "every digit of a float or a long Decimal" do
    test "a float keeps all of its shortest digits" do
      assert {:ok, "123,456,789.12345679"} =
               Localize.Number.to_string(123_456_789.123_456_79,
                 locale: :en,
                 max_fractional_digits: 8
               )

      assert {:ok, "1,000,000,000,000,000.2"} =
               Localize.Number.to_string(1_000_000_000_000_000.2, locale: :en)
    end

    test "a Decimal of more than 34 digits keeps every digit" do
      value = Decimal.new(1, Integer.pow(10, 35) + 1, -35)

      assert {:ok, "1.00000000000000000000000000000000001"} =
               Localize.Number.to_string(value, locale: :en, max_fractional_digits: 35)

      long = Decimal.new(-1, 123_456_789_012_345_678_901_234_567_890_123_456_789, 0)

      assert {:ok, "-123,456,789,012,345,678,901,234,567,890,123,456,789"} =
               Localize.Number.to_string(long, locale: :en)
    end
  end

  describe "rounding a negative number toward an infinity" do
    test ":floor rounds the magnitude up and :ceiling rounds it down" do
      for value <- [-1.25, Decimal.new("-1.25")] do
        assert {:ok, "-1.3"} =
                 Localize.Number.to_string(value,
                   locale: :en,
                   fractional_digits: 1,
                   rounding_mode: :floor
                 )

        assert {:ok, "-1.2"} =
                 Localize.Number.to_string(value,
                   locale: :en,
                   fractional_digits: 1,
                   rounding_mode: :ceiling
                 )

        assert {:ok, "-1.3"} =
                 Localize.Number.to_string(value,
                   locale: :en,
                   maximum_significant_digits: 2,
                   rounding_mode: :floor
                 )
      end

      assert {:ok, "1.2"} =
               Localize.Number.to_string(1.25,
                 locale: :en,
                 fractional_digits: 1,
                 rounding_mode: :floor
               )

      assert {:ok, "-5"} =
               Localize.Number.to_string(-1.25,
                 locale: :en,
                 round_nearest: 5,
                 rounding_mode: :floor
               )
    end
  end

  describe "rounding to an increment" do
    test "an integer past the float range and a long Decimal round exactly" do
      assert {:ok, formatted} =
               Localize.Number.to_string(Integer.pow(10, 309) + 3, locale: :en, round_nearest: 5)

      assert String.ends_with?(formatted, ",005")

      value = Decimal.new(1, 123_456_789_012_345_678_901_234_567_890_123_456_703, -2)

      assert {:ok, "1,234,567,890,123,456,789,012,345,678,901,234,567.05"} =
               Localize.Number.to_string(value,
                 locale: :en,
                 round_nearest: 0.05,
                 fractional_digits: 2
               )
    end

    test "ordinary values round as before" do
      assert {:ok, "1.15"} = Localize.Number.to_string(1.17, locale: :en, round_nearest: 0.05)
      assert {:ok, "15"} = Localize.Number.to_string(17, locale: :en, round_nearest: 5)
      assert {:ok, "-15"} = Localize.Number.to_string(-17, locale: :en, round_nearest: 5)
    end
  end

  describe "values at the edges of the float and Decimal ranges" do
    test "format without raising" do
      assert {:ok, "180,000,000" <> _rest} =
               Localize.Number.to_string(1.797_693_134_862_315_7e308,
                 locale: :en,
                 maximum_significant_digits: 2
               )

      assert {:ok, _formatted} =
               Localize.Number.to_string(Decimal.new(1, 1, -6176),
                 locale: :en,
                 maximum_significant_digits: 2
               )

      for format <- [:short, :long] do
        assert {:ok, positive} =
                 Localize.Number.to_string(Integer.pow(10, 300), locale: :en, format: format)

        assert {:ok, negative} =
                 Localize.Number.to_string(-Integer.pow(10, 300), locale: :en, format: format)

        assert negative == "-" <> positive
      end
    end
  end
end
