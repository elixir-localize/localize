defmodule Localize.Date.NameSpellingsTest do
  @moduledoc """
  The month and weekday names the date parser reads beside those a locale's
  data lists: the names of the locales it inherits from, common spellings
  CLDR does not list, and names written without their accents.

  """

  use ExUnit.Case, async: true

  alias Localize.Date.NameSpellings

  defp spellings(locale) do
    {:ok, language_tag} = Localize.validate_locale(locale)
    NameSpellings.spellings(language_tag, :gregorian)
  end

  defp folded(spellings) do
    Map.new(spellings, fn {index, name} -> {String.downcase(name), index} end)
  end

  describe "the names of the locales a locale inherits from" do
    test "en-GB and en-AU read September both ways" do
      for locale <- ["en-GB", :"en-AU"], text <- ["4 Sep 2020", "4 Sep. 2020", "4 Sept 2020"] do
        assert Localize.Date.parse(text, locale: locale) == {:ok, ~D[2020-09-04]}
      end
    end

    test "de-AT reads Januar beside its Jänner" do
      assert Localize.Date.parse("4. Januar 2020", locale: :"de-AT") == {:ok, ~D[2020-01-04]}
      assert Localize.Date.parse("4. Jänner 2020", locale: :"de-AT") == {:ok, ~D[2020-01-04]}
    end

    test "a locale does not read the names of a locale it does not inherit from" do
      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("4 September 2020", locale: :fr)

      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("4. Jänner 2020", locale: :de)
    end
  end

  describe "common spellings" do
    test "English months and weekdays are read as people shorten them" do
      assert Localize.Date.parse("Sept 4, 2020", locale: :en) == {:ok, ~D[2020-09-04]}
      assert Localize.Date.parse("Tues, Sept 1, 2020", locale: :en) == {:ok, ~D[2020-09-01]}
      assert Localize.Date.parse("Weds, Sep 2, 2020", locale: :en) == {:ok, ~D[2020-09-02]}
      assert Localize.Date.parse("Thur, Sep 3, 2020", locale: :en) == {:ok, ~D[2020-09-03]}
      assert Localize.Date.parse("thurs. sept. 3, 2020", locale: :en) == {:ok, ~D[2020-09-03]}
    end

    test "a weekday that contradicts its date is refused, as a listed name is" do
      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("Tue, Sep 2, 2020", locale: :en)

      assert {:error, %Localize.DateParseError{}} =
               Localize.Date.parse("Tues, Sep 2, 2020", locale: :en)
    end

    test "they are read in a date and time, a range and a given format" do
      assert Localize.DateTime.parse("Tues, Sept 1, 2020, 3:00 PM", locale: :en) ==
               {:ok, ~N[2020-09-01 15:00:00]}

      assert Localize.Interval.parse("4 Sep – 9 Sep 2020", locale: :"en-GB") ==
               {:ok, Date.range(~D[2020-09-04], ~D[2020-09-09])}

      assert Localize.Date.parse("1 Sept 2020 Tues", locale: :en, format: "d MMM y EEE") ==
               {:ok, ~D[2020-09-01]}
    end
  end

  describe "names without their accents" do
    test "are read in Latin, Greek and Arabic script" do
      assert Localize.Date.parse("4 aout 2020", locale: :fr) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse("4 fevr. 2020", locale: :fr) == {:ok, ~D[2020-02-04]}
      assert Localize.Date.parse("sabado, 5 sept 2020", locale: :es) == {:ok, ~D[2020-09-05]}
      assert Localize.Date.parse("4 thang 9, 2020", locale: :vi) == {:ok, ~D[2020-09-04]}
      assert Localize.Date.parse("4 Αυγουστου 2020", locale: :el) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse("4 ابريل 2020", locale: :ar) == {:ok, ~D[2020-04-04]}
    end

    test "the accented names are read as before" do
      assert Localize.Date.parse("4 août 2020", locale: :fr) == {:ok, ~D[2020-08-04]}
      assert Localize.Date.parse("4 févr. 2020", locale: :fr) == {:ok, ~D[2020-02-04]}
    end
  end

  describe "spellings/2" do
    test "gives each spelling one meaning, and none that the locale's own names have" do
      for locale <- [:en, :"en-GB", :fr, :"fr-CA", :es, :vi, :ar, :"de-AT", :"pt-PT", :yo] do
        %{months: months, days: days} = spellings(locale)
        {:ok, own_months} = Localize.Calendar.cldr_calendar_data(locale, :gregorian, :months)

        assert map_size(folded(months)) == length(months)
        assert map_size(folded(days)) == length(days)
        assert MapSet.disjoint?(MapSet.new(folded(months), &elem(&1, 0)), names(own_months))

        assert MapSet.disjoint?(
                 MapSet.new(folded(months), &elem(&1, 0)),
                 MapSet.new(folded(days), &elem(&1, 0))
               )
      end
    end

    test "a locale with nothing to add has none" do
      assert spellings(:ja) == %{months: [], days: []}
    end
  end

  defp names(months) do
    for {_context, widths} <- months,
        {_width, names} <- widths,
        {index, name} when is_integer(index) <- names || %{},
        into: MapSet.new() do
      String.downcase(name)
    end
  end
end
