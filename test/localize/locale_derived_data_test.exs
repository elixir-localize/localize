defmodule Localize.LocaleDerivedDataTest do
  # The data pipeline (`Localize.Data.Locale`) stores values derived from
  # each locale's own data, each by the function of the module that reads
  # it. A change to one of those functions means regenerating the locale
  # data; these tests fail until it is.
  use ExUnit.Case, async: true

  alias Localize.Number.Format.Options

  @locales [:en, :und, :fr, :de, :ja, :ar, :"ar-EG", :fa, :vi, :"zh-Hant", :hi, :th, :my]

  @number_formats [:standard, :currency, :percent, :accounting, :scientific]

  defp locale_data(locale, keys) do
    {:ok, tag} = Localize.validate_locale(locale)
    {:ok, value} = Localize.Locale.get(tag, keys)
    value
  end

  defp assert_system_data(tag, number_system, name) do
    {:ok, symbols} = Localize.Number.Symbol.number_symbols_for(tag, name)
    {:ok, formats} = Localize.Number.Format.formats_for(tag, name)
    context = "#{tag.matched_locale_id} #{number_system}"

    for format <- @number_formats do
      {:ok, options} =
        Options.validate_options(0, locale: tag, number_system: number_system, format: format)

      assert options.number_system == name, context
      assert options.symbols == symbols, context
      # An algorithmic system (`jpanfin`) is written by rules, not a pattern.
      if is_binary(options.format) do
        assert options.format == Map.fetch!(formats, format), "#{context} #{format}"
      end
    end
  end

  describe "number data" do
    test "is what Localize.Number.Format.Options.number_data/4 derives" do
      for locale <- @locales do
        expected =
          Options.number_data(
            locale_data(locale, [:number_systems]),
            locale_data(locale, [:number_symbols]),
            locale_data(locale, [:number_formats]),
            locale_data(locale, [:minimum_grouping_digits])
          )

        assert locale_data(locale, [:number_data]) == expected, inspect(locale)
      end
    end

    test "gives the symbols and patterns the readers of one system give" do
      for locale <- @locales,
          number_system <- [:default, :native, :finance, :traditional, :latn, :arab, :thai] do
        {:ok, tag} = Localize.validate_locale(locale)

        case Localize.Number.System.system_name_from(number_system, tag) do
          {:ok, name} ->
            assert_system_data(tag, number_system, name)

          {:error, %error{}} ->
            assert {:error, %^error{}} =
                     Options.validate_options(0, locale: tag, number_system: number_system)
        end
      end
    end

    test "resolves a -u-nu- number system as the locale's readers do" do
      for locale <- [
            "ar-u-nu-latn",
            "th-u-nu-thai",
            "en-u-nu-arab",
            "zh-u-nu-native",
            "ja-u-nu-traditio"
          ] do
        {:ok, tag} = Localize.validate_locale(locale)
        {:ok, name} = Localize.Number.System.number_system_from_locale(tag)
        {:ok, options} = Options.validate_options(0, locale: tag)

        assert options.number_system == name, locale
      end
    end
  end

  describe "calendar formats" do
    test "hold the skeletons and zoneless formats their readers derive" do
      for locale <- @locales,
          {calendar_type, calendar} <- locale_data(locale, [:dates, :calendars]),
          is_map(calendar) do
        context = "#{locale} #{calendar_type}"

        for {format, {pattern, skeleton}} <- Map.get(calendar, :date_format_skeletons, %{}) do
          cldr_skeleton = Map.get(calendar.date_formats, format)
          assert skeleton == Localize.Interval.date_skeleton(pattern, cldr_skeleton), context
        end

        for {format, zoneless} <- Map.get(calendar, :time_format_zoneless, %{}) do
          assert zoneless == Localize.Time.zoneless_format(format, calendar.time_format_patterns),
                 context
        end
      end
    end
  end
end
