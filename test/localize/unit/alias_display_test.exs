defmodule Localize.Unit.AliasDisplayTest do
  use ExUnit.Case, async: true

  # CLDR root names some units only by an alias to another unit of the same
  # locale and length (`energy-foodcalorie` is `energy-kilocalorie`, `dot`
  # is `pixel`, `year-person` is `year`). What a locale leaves out of the
  # first, a display name marked `↑↑↑` or the whole entry, it inherits from
  # the second. fr, de and es mark the short `energy-foodcalorie` display
  # name `↑↑↑`, and their short `energy-kilocalorie` inherits root's "kcal"
  # (`common/main/root.xml`), so each is "kcal". It was "" in fr and de and
  # "foodcalorie" in es.

  @aliased_units ~w(energy-foodcalorie graphics-dot graphics-dot-per-centimeter
    graphics-dot-per-inch duration-day-person duration-week-person
    duration-month-person duration-year-person)

  describe "a display name a locale inherits through a root alias" do
    for locale <- [:fr, :de, :es], style <- [:short, :narrow] do
      test "#{locale} #{style} energy-foodcalorie is kcal" do
        assert {:ok, "kcal"} =
                 Localize.Unit.display_name("energy-foodcalorie",
                   locale: unquote(locale),
                   style: unquote(style)
                 )
      end
    end

    test "a locale's own display name is kept" do
      # en's short `energy-foodcalorie` display name is its own, "Cal".
      assert {:ok, "Cal"} =
               Localize.Unit.display_name("energy-foodcalorie", locale: :en, style: :short)
    end

    test "a value takes the alias target's pattern where the locale has none" do
      # es has no short `energy-foodcalorie` patterns of its own.
      {:ok, unit} = Localize.Unit.new(3, "energy-foodcalorie")
      assert {:ok, "3 kcal"} = Localize.Unit.to_string(unit, locale: :es, format: :short)
    end

    test "a unit the locale names keeps its name in every case" do
      {:ok, dots} = Localize.Unit.new(3, "dot")

      for {locale, unit_case, expected} <- [
            {:de, :nominative, "3 Dots"},
            {:de, :dative, "3 Dots"},
            {:cs, :instrumental, "3 obrazové body"},
            # Marathi has no name for it.
            {:mr, :ergative, "३ पिक्सेल्सनी"}
          ] do
        assert Localize.Unit.to_string(dots, locale: locale, grammatical_case: unit_case) ==
                 {:ok, expected}
      end
    end

    test "every aliased unit has a display name in every installed locale and length" do
      for locale <- Localize.Test.InstalledLocales.all(),
          style <- [:long, :short, :narrow],
          unit <- @aliased_units do
        assert {:ok, name} = Localize.Unit.display_name(unit, locale: locale, style: style)

        assert name != "",
               "#{unit} has an empty #{style} display name in #{locale}"

        refute String.contains?(name, ["foodcalorie", "_person", "-person"]),
               "#{unit} shows its identifier #{inspect(name)} as its #{style} display name in #{locale}"
      end
    end
  end
end
