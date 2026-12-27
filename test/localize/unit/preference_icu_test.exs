if Localize.Nif.available?() do
  defmodule Localize.Unit.PreferenceIcuTest do
    @moduledoc """
    The unit a region prefers for a usage, and the number written in it,
    against ICU's, from every unit of a category CLDR has preferences for.

    CLDR's own test data gives each quantity in its base unit, so it says
    nothing of a unit that has to be brought to one first:
    `liter-per-100-kilometer` was read as an area, and written as "0 square
    inches" in the United States.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.Icu
    alias Localize.Unit
    alias Localize.Unit.Data

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    # All of them over every locale, and three in the ordinary suite, which
    # they would keep for a minute.
    @numbers [0, 0.003, 0.7, 1, 2.5, 40, 1234, 2_500_000, -40]
    @few_numbers [0.7, 1234, -40]

    @max_int64 0x7FFFFFFFFFFFFFFF

    # The system, the unit and the region a locale can ask for.
    @keyed ~w(en-US-u-ms-metric en-DE-u-ms-ussystem en-US-u-ms-uksystem en-GB-u-ms-metric
              en-GB-u-ms-ussystem en-SE-u-ms-metric en-JP-u-ms-uksystem en-BR-u-ms-metric
              en-US-u-rg-dezzzz en-DE-u-mu-fahrenhe en-US-u-mu-celsius)

    # Units CLDR does not list: the reciprocal of one it has preferences for,
    # and units with a prefix or a power.
    @composed ~w(liter-per-kilometer kilometer-per-liter meter-per-cubic-meter megameter
                 square-megameter foot-per-minute kilometer-per-second)

    test "a region prefers the unit ICU gives it" do
      language_tags()
      |> Icu.compare(&preferred/2)
      |> Icu.assert_explained([&other_system_preferred?/1])
    end

    test "a quantity is written in the preferred unit as ICU writes it" do
      language_tags()
      |> Icu.compare(&used/2)
      |> Icu.assert_explained([&written_otherwise?/1, &other_system_written?/1])
    end

    defp language_tags do
      regions =
        for %{preferences: preferences} <- Data.unit_preferences(),
            %{regions: regions} <- preferences,
            region <- String.split(regions) do
          "en-" <> region
        end

      for id <- Enum.uniq(regions ++ @keyed) do
        {:ok, language_tag} = Localize.validate_locale(id)
        language_tag
      end
    end

    defp preferred(language_tag, id) do
      for {unit, usage, number} = label <- cases() do
        {label, ["preferred", id, unit, usage, to_string(number)],
         fn -> preferred_unit(label, language_tag) end}
      end
    end

    defp preferred_unit({unit, usage, number}, language_tag) do
      with {:ok, units, _options} <-
             number
             |> Unit.new!(unit)
             |> Unit.Preference.preferred_units(usage: usage, locale: language_tag) do
        {:ok, Enum.map_join(units, "-and-", &identifier/1)}
      end
    end

    defp used(language_tag, id) do
      for {unit, usage, number} = label <- cases() do
        {label, ["used", id, unit, usage, to_string(number)],
         fn -> string(label, language_tag) end}
      end
    end

    defp string({unit, usage, number}, language_tag) do
      number
      |> Unit.new!(unit)
      |> Unit.to_string(usage: usage, locale: language_tag)
    end

    # Every usage a unit's category has, for every number.
    defp cases do
      usages = Enum.group_by(Data.unit_preferences(), & &1.category, & &1.usage)

      for unit <- units(),
          usage <- Map.get(usages, category(unit), []),
          number <- numbers() do
        {unit, usage, number}
      end
    end

    defp numbers do
      if System.get_env("LOCALIZE_CONFORMANCE") == "all" do
        @numbers
      else
        @few_numbers
      end
    end

    defp units do
      Unit.known_units_by_category()
      |> Enum.flat_map(fn {_category, units} -> units end)
      |> Enum.map(&identifier/1)
      |> Enum.concat(@composed)
      |> Enum.reject(&(&1 in unknown_to_icu()))
    end

    # ICU cannot parse the substance in it.
    defp unknown_to_icu do
      ["milligram-ofglucose-per-deciliter"]
    end

    defp category(unit) do
      case Unit.unit_category(unit) do
        {:ok, category} -> String.replace_suffix(category, "-inverse", "")
        {:error, _no_category} -> nil
      end
    end

    defp identifier(unit) do
      String.replace(to_string(unit), "_", "-")
    end

    defp other_system_preferred?(%{icu: icu} = found) do
      other_system?(found) and
        preferred_unit(found.label, without_system(found.locale)) == {:ok, icu}
    end

    defp other_system_written?(%{icu: icu} = found) do
      other_system?(found) and region_written(found) == icu
    end

    # What Localize writes for the region alone, or ICU's string where that
    # differs from it for a reason of its own.
    defp region_written(%{label: label, icu: icu} = found) do
      region_alone = without_system(found.locale)
      {:ok, ours} = string(label, region_alone)

      if written_otherwise?(%{found | locale: region_alone, ours: ours}) do
        icu
      else
        ours
      end
    end

    # TR35: where "any of the ranked units don't match" the system a locale
    # asks for, they are those of the system's region. ICU never does so for
    # `uksystem`, against CLDR's own test data ("ms-uksystem should behave like
    # GB"), nor for a unit CLDR calls `metric_adjacent`, such as the
    # kilocalorie. ICU's answer is then the one for the region alone. A
    # validated tag holds `uksystem` by its older name, `:imperial`.
    defp other_system?(%{locale: language_tag, label: {_unit, usage, _number}}) do
      system = Map.get(language_tag.locale, :ms)
      system == :imperial or (system == :ussystem and usage == "food")
    end

    defp without_system(language_tag) do
      id = String.replace(Localize.LanguageTag.to_string(language_tag), ~r/-u-ms-\w+/, "")
      {:ok, region_alone} = Localize.validate_locale(id)
      region_alone
    end

    defp written_otherwise?(found) do
      zero_left_out?(found) or past_a_double?(found) or past_an_integer?(found) or
        tie?(found) or between_forces?(found)
    end

    # TR35 leaves the units of zero in a mixed unit to the implementation. The
    # sign is of the whole, so it is on the first unit written, where ICU loses
    # it with a first unit of zero.
    defp zero_left_out?(%{label: {_unit, _usage, number}, ours: ours, icu: icu}) do
      parts = String.split(String.replace_prefix(icu, "-", ""), ", ")

      sign =
        if number < 0 do
          "-"
        else
          ""
        end

      match?([_, _ | _], parts) and
        ours in [sign <> Enum.join(Enum.reject(parts, &zero?/1), ", "), sign <> hd(parts)]
    end

    defp zero?(part) do
      String.starts_with?(part, "0 ")
    end

    # Localize converts exactly, and ICU in a double, which holds 15 digits.
    defp past_a_double?(%{ours: ours, icu: icu}) do
      String.length(digits(ours)) > 15 and abs(leading(ours) - leading(icu)) < 100_000
    end

    # ICU takes the first of two units as a 64-bit integer. What it writes for
    # one past that depends on the processor ("2 pounds" on ARM and
    # "-9,223,372,036,854,775,808 pounds" on x86, for the same mass), and it
    # leaves to the second unit all but the one or two times 2^63 it took for
    # the first, as far as a double holds it.
    defp past_an_integer?(%{locale: language_tag, label: label, ours: ours, icu: icu}) do
      {:ok, preferred} = preferred_unit(label, language_tag)

      case String.split(preferred, "-and-") do
        [first, second] ->
          whole = whole(hd(String.split(ours, ", ")))
          in_second = whole * per(first, second)
          left = whole(List.last(String.split(icu, ", ")))

          taken = 2 * (@max_int64 + 1) * per(first, second)

          whole > @max_int64 and abs(in_second - left) <= taken + div(in_second, 1_000_000)

        _one_unit ->
          false
      end
    end

    defp whole(part) do
      case digits(part) do
        "" -> 0
        digits -> String.to_integer(digits)
      end
    end

    # How many of the second unit one of the first is: 16 ounces to a pound.
    defp per(first, second) do
      {:ok, %{value: value}} = Unit.convert(Unit.new!(1, first), second)
      round(value)
    end

    # The first 17 digits of a string's numbers, as an integer.
    defp leading(string) do
      string
      |> digits()
      |> String.pad_trailing(17, "0")
      |> String.slice(0, 17)
      |> String.to_integer()
    end

    defp digits(string) do
      String.replace(string, ~r/\D/u, "")
    end

    # An exact half goes to the even digit, where ICU's double falls to one
    # side of it.
    defp tie?(%{locale: language_tag, label: {unit, usage, number}, icu: icu}) do
      [up, down] =
        for rounding_mode <- [:half_up, :half_down] do
          number
          |> Unit.new!(unit)
          |> Unit.to_string!(
            usage: usage,
            locale: language_tag,
            rounding_mode: rounding_mode
          )
        end

      up != down and icu in [up, down]
    end

    # TR35 does not define the conversion. ICU takes a force of 2.5 as 3, where
    # Localize takes it as half way from 2 to 3, and one of -40 as 40, where
    # Localize takes it as 0.
    defp between_forces?(%{label: {unit, _usage, number}}) do
      unit == "beaufort" and (is_float(number) or number < 0)
    end
  end
end
