if Localize.Nif.available?() do
  defmodule Localize.Locale.DisplayNamesIcuTest do
    @moduledoc """
    The display names of every language, script and territory against the names
    ICU gives them.
    """

    use ExUnit.Case, async: true

    alias Localize.Test.ConformanceLocales
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif
    @moduletag timeout: 1_800_000

    test "a language, a script and a territory have the names ICU gives them" do
      {:ok, languages} = Localize.Language.languages_for(locale: :en)
      {:ok, scripts} = Localize.Script.scripts_for(locale: :en)
      {:ok, territories} = Localize.Territory.territories_for(locale: :en)

      codes =
        Enum.map(languages, &{"language", Localize.Language, &1}) ++
          Enum.map(scripts, &{"script", Localize.Script, &1}) ++
          Enum.map(territories, &{"region", Localize.Territory, &1})

      ConformanceLocales.icu_locales()
      |> Icu.compare(&cases(&1, &2, codes))
      |> Icu.assert_explained([&name_of_language?/1, &name_of_old_code?/1])
    end

    # ICU answers with the code where a locale has no name for it, which is an
    # error here.
    defp cases(language_tag, id, codes) do
      for {type, module, code} <- codes do
        {{module, code}, ["display", id, type, "#{code}"],
         fn -> name_or_code(module, code, language_tag) end}
      end
    end

    defp name_or_code(module, code, language_tag) do
      case module.display_name(code, locale: language_tag) do
        {:ok, name} -> {:ok, name}
        {:error, _exception} -> {:ok, "#{code}"}
      end
    end

    # Known defect, plans/conformance-testing.md: CLDR names Serbo-Croatian by
    # its old code `sh`, and Localize's locale data keeps the name by the code
    # that replaced it, `sr-Latn`, which is Serbian. So too Twi, `tw`, whose
    # name in Kinyarwanda is kept as that of `ak`.
    defp name_of_old_code?(%{label: {module, code}, icu: icu}) do
      module == Localize.Language and code in ["sr-Latn", "ak"] and icu == code
    end

    # A locale with a name for `sw` and none for `sw-CD` names the language
    # here, where ICU answers with the code.
    defp name_of_language?(%{label: {Localize.Language, code}, locale: language_tag} = difference) do
      [language | subtags] = String.split(code, "-")

      match?([_ | _], subtags) and difference.icu == code and
        Localize.Language.display_name(language, locale: language_tag) == {:ok, difference.ours}
    end

    defp name_of_language?(_difference) do
      false
    end
  end
end
