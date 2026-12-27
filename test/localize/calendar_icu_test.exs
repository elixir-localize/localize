if Localize.Nif.available?() do
  defmodule Localize.CalendarIcuTest do
    @moduledoc """
    The names of months, days, quarters and eras in every CLDR calendar, in each
    context and width, against the names ICU gives.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    # ICU's name for each CLDR calendar.
    @calendars [
      gregorian: "gregory",
      buddhist: "buddhist",
      chinese: "chinese",
      coptic: "coptic",
      dangi: "dangi",
      ethiopic: "ethiopic",
      hebrew: "hebrew",
      indian: "indian",
      islamic: "islamic",
      islamic_civil: "islamic-civil",
      islamic_rgsa: "islamic-rgsa",
      islamic_tbla: "islamic-tbla",
      islamic_umalqura: "islamic-umalqura",
      japanese: "japanese",
      persian: "persian",
      roc: "roc"
    ]

    @islamic [:islamic, :islamic_civil, :islamic_rgsa, :islamic_tbla, :islamic_umalqura]

    # CLDR gives the Chinese and Dangi calendars no eras.
    @eras Keyword.drop(@calendars, [:chinese, :dangi])

    @contexts [format: "format", stand_alone: "standalone"]

    @widths [:wide, :abbreviated, :narrow]

    # ICU's weeks begin with Sunday.
    @days [7, 1, 2, 3, 4, 5, 6]

    test "a month, a day and a quarter have the names ICU gives them" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&name_cases/2)
      |> Icu.assert_explained([&inherited_whole?/1])
    end

    test "an era has the name ICU gives it" do
      ConformanceLocales.icu_locales()
      |> Icu.compare(&era_cases/2)
      |> Icu.assert_explained([&named_by_icu?/1])
    end

    defp name_cases(language_tag, id) do
      for {calendar, icu_calendar} <- @calendars,
          names <- [:months, :days, :quarters],
          {context, icu_context} <- @contexts,
          width <- widths(names) do
        {{calendar, names, context, width},
         ["calendar", "#{id}-u-ca-#{icu_calendar}", "#{names}", icu_context, "#{width}"],
         fn -> names(language_tag, calendar, names, context, width) end}
      end
    end

    defp widths(:days) do
      [:short | @widths]
    end

    defp widths(_names) do
      @widths
    end

    defp names(locale, calendar, names, context, width) do
      with {:ok, data} <- Localize.Calendar.cldr_calendar_data(locale, calendar, names) do
        {:ok, joined(names, data[context][width])}
      end
    end

    defp joined(:days, names) do
      Enum.map_join(@days, "|", &names[&1])
    end

    # A Hebrew leap month is keyed by a name and comes last, as ICU has it.
    # Hindi's other spelling of October is keyed by one too.
    defp joined(_names, names) do
      {numbered, named} = Enum.split_with(names, fn {key, _name} -> is_integer(key) end)
      leap = Enum.filter(named, fn {key, _name} -> Atom.to_string(key) =~ "leap" end)
      Enum.map_join(Enum.sort(numbered) ++ leap, "|", fn {_key, name} -> name end)
    end

    # Two names CLDR inherits whole. The abbreviated Dangi months of `cs` are
    # its Chinese ones, "M01", and Sunday alone in `id`'s Islamic calendar is the
    # Gregorian calendar's, by root's aliases. ICU takes each from another width
    # or context of the same calendar.
    defp inherited_whole?(%{locale: language_tag, label: label, ours: ours}) do
      case {language_tag.matched_locale_id, label} do
        {:cs, {:dangi, :months, context, :abbreviated}} ->
          names(language_tag, :chinese, :months, context, :abbreviated) == {:ok, ours}

        {:id, {calendar, :days, :stand_alone, :wide}} when calendar in @islamic ->
          names(language_tag, :gregorian, :days, :stand_alone, :wide) == {:ok, ours}

        _another ->
          false
      end
    end

    defp era_cases(language_tag, id) do
      for {calendar, icu_calendar} <- @eras, width <- @widths do
        {{calendar, width},
         ["calendar", "#{id}-u-ca-#{icu_calendar}", "eras", "format", "#{width}"],
         fn ->
           {:ok, eras} = Localize.Calendar.cldr_calendar_data(language_tag, calendar, :eras)
           {:ok, joined_eras(eras[width])}
         end}
      end
    end

    # The alternate names ("CE") are keyed below zero.
    defp joined_eras(eras) do
      eras
      |> Enum.filter(fn {index, _name} -> index >= 0 end)
      |> Enum.sort()
      |> Enum.map_join("|", fn {_index, name} -> name end)
    end

    # ICU leaves an era it does not use without a name: the Coptic era before
    # the martyrs, and the Japanese eras before Meiji, two of which it takes
    # from the Gregorian calendar. Every other name is the same.
    defp named_by_icu?(%{label: {calendar, _width}, ours: ours, icu: icu})
         when calendar in [:coptic, :japanese] do
      last =
        icu
        |> String.split("|")
        |> Enum.reverse()
        |> Enum.take_while(&(&1 != ""))

      match?([_ | _], last) and
        Enum.take(Enum.reverse(String.split(ours, "|")), length(last)) == last
    end

    defp named_by_icu?(_difference) do
      false
    end
  end
end
