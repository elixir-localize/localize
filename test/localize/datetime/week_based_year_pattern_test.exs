defmodule Localize.DateTime.WeekBasedYearPatternTest do
  # CLDR 49.1 (CLDR-19873) replaced the week-based year `Y` with the
  # calendar year `y` in twenty patterns of fourteen locales, none of which
  # names the week `w` that gives `Y` its meaning. With `Y`, a date in the
  # last days of December whose ISO week belongs to the next year wrote that
  # year: 29 December 2025 was "29 Dezember 2026 n. Chr., Mo." at `de`'s
  # `GyMMMMEd`. `oc`'s change is to a pattern CLDR marks unconfirmed, which
  # the locale data leaves out, so it is not here.
  #
  # Localize has no calendar but the Gregorian one without Calendrical, so a
  # generic calendar pattern is checked in the data, and a Gregorian one is
  # also formatted.
  use ExUnit.Case, async: true

  @locales [:ak, :de, :"de-CH", :gd, :gl, :kek, :ki, :kok, :ksh, :my, :oc, :pt, :sc, :te]

  @corrected [
    {:ak, :generic, [:interval_formats, :yMMM, :M], "MMM\u2009–\u2009MMM y G"},
    {:ak, :generic, [:interval_formats, :yMMM, :y], "MMM y–\u2009MMM y G"},
    {:de, :gregorian, [:available_formats, :GyMMMMEd], "d MMMM y G, E"},
    {:"de-CH", :gregorian, [:available_formats, :GyMEd], "E, MM.dd.y G"},
    {:gd, :gregorian, [:available_formats, :yMMM], "LLL y"},
    {:gl, :generic, [:date_format_patterns, :full], "EEEE, d 'de' MMMM 'de' y G"},
    {:kek, :generic, [:date_format_patterns, :short], "dd/MM/y G"},
    {:ki, :gregorian, [:available_formats, :yMMMd], "dd-MM-y"},
    {:ki, :gregorian, [:available_formats, :yMMMMd], "dd-MM-y"},
    {:ki, :gregorian, [:available_formats, :yMMMMEd], "dd-MM-y\u2009E"},
    {:kok, :generic, [:interval_formats, :GyMd, :G], "d-M-y GGGGG – d-M-y GGGGG"},
    {:kok, :generic, [:interval_formats, :GyMEd, :d], "E, d-M-y GGGGG – E-d-M-y"},
    {:ksh, :generic, [:available_formats, :yM], "y-MM"},
    {:ksh, :gregorian, [:available_formats, :yM], "y-MM"},
    {:my, :generic, [:available_formats, :yyyyMd], "GGGGG dd/MM/y"},
    {:pt, :gregorian, [:available_formats, :GyMMMM], "MMMM 'de' y G"},
    {:sc, :gregorian, [:available_formats, :yM], "MM/y"},
    {:te, :generic, [:available_formats, :yyyyMMMM], "MMMM y"}
  ]

  @pattern_keys [
    :date_format_patterns,
    :time_format_patterns,
    :available_formats,
    :interval_formats,
    :date_time_formats,
    :date_time_at_formats
  ]

  # 29 December 2025 is a Monday in ISO week 1 of 2026.
  @year_end ~D[2025-12-29]

  describe "the patterns CLDR 49.1 corrected" do
    test "write the calendar year in the locale data" do
      for {locale, calendar, path, pattern} <- @corrected do
        {:ok, language_tag} = Localize.validate_locale(locale)

        assert Localize.Locale.get(language_tag, [:dates, :calendars, calendar | path]) ==
                 {:ok, pattern},
               "#{locale} #{calendar} #{inspect(path)}"
      end
    end

    test "write a Gregorian date's own year at the end of December" do
      for {locale, :gregorian, [:available_formats, format], _pattern} <- @corrected do
        assert {:ok, string} = Localize.Date.to_string(@year_end, locale: locale, format: format)

        assert string =~ "2025" and not (string =~ "2026"),
               "#{locale} #{format}: #{inspect(string)}"
      end
    end

    test "write the dates they wrote with the week-based year before" do
      assert Localize.Date.to_string(@year_end, locale: :de, format: :GyMMMMEd) ==
               {:ok, "29 Dezember 2025 n. Chr., Mo."}

      assert Localize.Date.to_string(@year_end, locale: :pt, format: :GyMMMM) ==
               {:ok, "dezembro de 2025 d.C."}

      assert Localize.Date.to_string(@year_end, locale: :"de-CH", format: :GyMEd) ==
               {:ok, "Mo., 12.29.2025 n. Chr."}

      assert Localize.Date.to_string(@year_end, locale: :ksh, format: :yM) == {:ok, "2025-12"}
    end
  end

  describe "the locales CLDR 49.1 corrected" do
    test "have no pattern that writes the week-based year without the week" do
      failures =
        for locale <- @locales,
            {calendar, pattern_path, pattern} <- calendar_patterns(locale),
            week_based_year_alone?(pattern) do
          {locale, calendar, pattern_path, pattern}
        end

      assert failures == []
    end
  end

  defp calendar_patterns(locale) do
    {:ok, language_tag} = Localize.validate_locale(locale)
    {:ok, calendars} = Localize.Locale.get(language_tag, [:dates, :calendars])

    for {calendar, data} <- calendars,
        is_map(data),
        {pattern_path, pattern} <- strings(Map.take(data, @pattern_keys), []) do
      {calendar, pattern_path, pattern}
    end
  end

  defp strings(value, path) when is_binary(value) do
    [{Enum.reverse(path), value}]
  end

  # The numeric separators of a date-time format are hints for reading a
  # numeric date, such as "DD/MM/YYYY", not patterns.
  defp strings(value, path) when is_map(value) do
    value
    |> Map.delete(:numeric_separators)
    |> Enum.flat_map(fn {key, item} -> strings(item, [key | path]) end)
  end

  defp strings(_value, _path) do
    []
  end

  # `Y` and `w` outside quoted literal text.
  defp week_based_year_alone?(pattern) do
    fields = Regex.replace(~r/'(?:[^']|'')*'/, pattern, "")
    String.contains?(fields, "Y") and not String.contains?(fields, "w")
  end
end
