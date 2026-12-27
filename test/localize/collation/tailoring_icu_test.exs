if Localize.Nif.available?() do
  defmodule Localize.Collation.TailoringIcuTest do
    @moduledoc """
    Every collation CLDR tailors, sorted as ICU sorts it.

    The strings are those the tailoring names, with a sample of the letters of
    several scripts. ICU has no data for a few of CLDR's collations, and for
    Chinese it has the short forms alone, so for those it is given CLDR's rules
    and collates by them.
    """

    use ExUnit.Case, async: true

    alias Localize.Collation
    alias Localize.Collation.{Options, Tailoring}
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag timeout: 1_800_000
    @moduletag :nif

    # As many as show an order that is wrong, of the thousands Chinese has.
    @most_strings 800

    # Han characters are here by one of them alone: where a tailoring does not
    # list them their order is UCA's implicit one, and in ICU the radical-stroke
    # one, either of which TR35 allows ("Root Data Files").
    @letters ~w(a b c d e f g h i j k l m n o p q r s t u v w x y z A B C D E Z aa ab ch Ch CH
                cs dz gy ll lj nj ny rr sh ss sz zh zs ä ö ü å æ ø ß é è ê ñ ł š č ž đ ı İ
                я а б в α β ω א ב ا ب ก ข 一 あ ア 가 나 까 ᄀ ᄁ 1 2 10 - _ . , $ €)

    @bcp47_types %{phonebook: "phonebk", traditional: "trad", dictionary: "dict"}

    setup_all do
      Collation.ensure_loaded()

      path = Localize.Priv.path("localize/supplemental_data/collation_tailoring.etf")
      %{tailorings: :erlang.binary_to_term(File.read!(path))}
    end

    test "ICU orders every tailoring's strings the same", %{tailorings: tailorings} do
      cases =
        for {{locale, type}, forms} <- tailorings, {form, rules} <- forms, not private?(type) do
          {locale, type, form, rules}
        end

      assert Enum.count_until(cases, 141) == 141

      differences =
        cases
        |> Task.async_stream(&differences/1, timeout: :infinity, ordered: false)
        |> Enum.flat_map(fn {:ok, differences} -> differences end)

      assert [] = differences
    end

    # The rules the `private` types hold are for others to import.
    defp private?(type) do
      type
      |> Atom.to_string()
      |> String.starts_with?("private")
    end

    defp differences({locale, type, form, rules}) do
      {:ok, language_tag} = Localize.validate_locale(Atom.to_string(locale))
      {:ok, options} = Options.from_language_tag(language_tag, type: type, prefer: form)

      sorted =
        language_tag
        |> strings(type, form)
        |> Collation.sort(options)

      pairs = Enum.zip(sorted, tl(sorted))

      answers = icu_orders(pairs, {locale, type, form, rules})

      for {{first, second}, icu} <- Enum.zip(pairs, answers),
          ours = order(Collation.compare(first, second, options)),
          icu != {:ok, ours} do
        {locale, type, form, first, second, ours, icu}
      end
    end

    defp order(:lt) do
      "-1"
    end

    defp order(:eq) do
      "0"
    end

    defp order(:gt) do
      "1"
    end

    defp strings(language_tag, type, form) do
      {overlay, _options} = Tailoring.get_tailoring(language_tag, type, form)

      tailored =
        overlay
        |> Map.keys()
        |> Enum.map(&string/1)
        |> Enum.reject(&String.match?(&1, ~r/[\t\n\r\0]/))
        |> Enum.sort()

      every = max(div(length(tailored), @most_strings), 1)
      Enum.uniq(Enum.take_every(tailored, every) ++ @letters)
    end

    defp string(codepoint) when is_integer(codepoint) do
      <<codepoint::utf8>>
    end

    defp string(codepoints) when is_tuple(codepoints) do
      codepoints
      |> Tuple.to_list()
      |> List.to_string()
    end

    defp icu_orders(pairs, {locale, type, form, rules}) do
      id = "#{locale}-u-co-#{Map.get(@bcp47_types, type, type)}"

      if icu_data?(id, locale, form) do
        Icu.answers(Enum.map(pairs, fn {first, second} -> ["collate", id, first, second] end))
      else
        file = Path.join(Mix.Project.build_path(), "rules-#{locale}-#{type}-#{form}.txt")
        File.write!(file, rules)

        answers =
          Icu.answers(Enum.map(pairs, fn {first, second} -> ["ruled", file, first, second] end))

        File.rm!(file)
        answers
      end
    end

    # The form a collation has beside its short one is not in ICU's data.
    defp icu_data?(_id, :zh, :standard) do
      false
    end

    defp icu_data?(id, locale, _form) do
      Icu.answers([["collation", id]]) != [{:ok, ""}] or locale == :und
    end

    # TR35 "Collation Type Fallback", in the locales whose request ICU answers
    # with other rules than those it asks for.
    test "ICU falls back from a type a locale does not have as TR35 does" do
      strings = ~w(aa ab ch cz h ä ae af åben zebra øl ost ss ß 北京 上海 广州 天津)

      for request <- ~w(da-u-co-phonebk da-u-co-searchjl el-u-co-search el-u-co-searchjl
                        es-u-co-phonebk ko-u-co-searchjl zh-Hant-u-co-phonebk
                        cs-u-co-trad de-u-co-dict en-u-co-trad) do
        sorted = Collation.sort(strings, locale: request, prefer: :short)

        orders =
          sorted
          |> Enum.zip(tl(sorted))
          |> Enum.map(fn {first, second} -> ["collate", request, first, second] end)
          |> Icu.answers()

        assert {request, Enum.reject(orders, &(&1 in [{:ok, "-1"}, {:ok, "0"}]))} == {request, []}
      end
    end
  end
end
