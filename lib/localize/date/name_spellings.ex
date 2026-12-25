defmodule Localize.Date.NameSpellings do
  @moduledoc false

  # The month and weekday names people write that a locale's own data does
  # not list, which the date parser reads beside those it does:
  #
  # * The names of the locales it inherits from. `en-GB` abbreviates
  #   September "Sept" and `en` "Sep", and both are written in Britain.
  #
  # * Common spellings CLDR lists nowhere, such as `en` "Tues".
  #
  # * Any name without its accents, "aout" for `fr` "août".
  #
  # A spelling is read only where it can mean one thing: one that is
  # already a name of the locale, or that would name two months, two
  # weekdays or a month and a weekday, is left out. No text a locale's own
  # names read is read differently for them.

  alias Localize.Number.LatinDigits

  # The common spellings of a language's names, by the wide name in lower
  # case, so that they are read in every calendar with those months.
  @common_spellings %{
    en: %{
      "september" => ["Sep", "Sept"],
      "tuesday" => ["Tues"],
      "wednesday" => ["Weds"],
      "thursday" => ["Thur", "Thurs"]
    }
  }

  # The accents of the Latin and Greek scripts, and the hamza and madda of
  # Arabic, which are often left off an alef. The marks of other scripts
  # are vowels or make another letter.
  @accents ~r/[\x{0300}-\x{036F}\x{0653}-\x{0655}]/u

  @contexts [:format, :stand_alone]
  @widths [:wide, :abbreviated, :short]

  @type spellings :: [{pos_integer(), String.t()}]

  # The spellings of a calendar's months and weekdays in a locale, each
  # with CLDR's number for what it names and without a closing period.
  @spec spellings(Localize.LanguageTag.t(), atom()) ::
          %{months: spellings(), days: spellings()}
  def spellings(%Localize.LanguageTag{} = language_tag, calendar_type) do
    own = names_in(language_tag, calendar_type, @widths)

    inherited =
      language_tag
      |> parents()
      |> Enum.flat_map(&names_in(&1, calendar_type, @widths))

    listed = own ++ inherited ++ common(language_tag, own ++ inherited)
    all = listed ++ without_accents(listed)

    taken =
      MapSet.new(own ++ names_in(language_tag, calendar_type, [:narrow]), fn
        {_kind, _index, name} -> String.downcase(name)
      end)

    all
    |> Enum.group_by(fn {_kind, _index, name} -> String.downcase(name) end)
    |> Enum.reject(fn {folded, _named} -> MapSet.member?(taken, folded) end)
    |> Enum.flat_map(fn {_folded, named} -> one_meaning(named) end)
    |> by_kind()
  end

  # The names spelled one way, where all of them name the same thing.
  defp one_meaning([{kind, index, _name} = first | rest]) do
    if Enum.all?(rest, &match?({^kind, ^index, _}, &1)) do
      [first]
    else
      []
    end
  end

  defp by_kind(spellings) do
    %{
      months: for({:months, index, name} <- spellings, do: {index, name}),
      days: for({:days, index, name} <- spellings, do: {index, name})
    }
  end

  # The locales whose data the locale's inherits from, without the root,
  # whose names are placeholders ("M09").
  defp parents(language_tag) do
    language_tag
    |> Localize.Locale.data_parents()
    |> Enum.reject(&(&1 == :und))
    |> Enum.flat_map(&installed/1)
  end

  # A parent as a tag, where the data it is served is its own. A locale
  # whose data is not installed is served another's, English in the end.
  defp installed(locale_id) do
    case Localize.validate_locale(locale_id) do
      {:ok, language_tag} -> Enum.filter([language_tag], &own_data?(&1, locale_id))
      {:error, _exception} -> []
    end
  end

  defp own_data?(language_tag, locale_id) do
    Localize.Locale.get(language_tag, [:name]) == {:ok, locale_id}
  end

  defp names_in(language_tag, calendar_type, widths) do
    Enum.flat_map([:months, :days], fn kind ->
      case Localize.Calendar.cldr_calendar_data(language_tag, calendar_type, kind) do
        {:ok, data} -> names(kind, data, widths)
        {:error, _exception} -> []
      end
    end)
  end

  # A name's digits are read as Latin digits, as the text's are.
  defp names(kind, data, widths) do
    for context <- @contexts,
        width <- widths,
        {index, name} when is_integer(index) and is_binary(name) <-
          get_in(data, [context, width]) || %{},
        uniq: true do
      {kind, index, name |> String.trim_trailing(".") |> LatinDigits.latin_decimal_digits()}
    end
  end

  defp common(%Localize.LanguageTag{language: language}, names) do
    spellings = Map.get(@common_spellings, language, %{})

    for {kind, index, name} <- names,
        spelling <- Map.get(spellings, String.downcase(name), []),
        uniq: true do
      {kind, index, spelling}
    end
  end

  defp without_accents(names) do
    for {kind, index, name} <- names,
        bare = bare(name),
        bare != name do
      {kind, index, bare}
    end
  end

  defp bare(name) do
    name
    |> String.normalize(:nfd)
    |> String.replace(@accents, "")
    |> String.normalize(:nfc)
  end
end
