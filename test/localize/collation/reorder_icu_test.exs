if Localize.Nif.available?() do
  defmodule Localize.Collation.ReorderIcuTest do
    @moduledoc """
    Where a script stands among the others when a locale's `kr` names it first,
    after every other script and before them all, against ICU's order.
    """

    use ExUnit.Case, async: true

    alias Localize.Collation
    alias Localize.Collation.Reorder
    alias Localize.Test.Icu

    @moduletag :conformance
    @moduletag :nif

    # A character of each group `kr` can name.
    @groups [
      space: " ",
      punct: "!",
      symbol: "`",
      currency: "$",
      digit: "1",
      latn: "a",
      grek: "α",
      copt: "ⲁ",
      cyrl: "я",
      glag: "ⰰ",
      geor: "ა",
      armn: "ա",
      hebr: "א",
      samr: "ࠀ",
      arab: "ب",
      syrc: "ܐ",
      thaa: "ހ",
      nkoo: "ߊ",
      ethi: "ሀ",
      tfng: "ⴰ",
      deva: "क",
      beng: "ক",
      guru: "ਕ",
      gujr: "ક",
      orya: "କ",
      taml: "க",
      telu: "క",
      knda: "ಕ",
      mlym: "ക",
      sinh: "ක",
      thai: "ก",
      laoo: "ກ",
      tibt: "ཀ",
      mymr: "က",
      khmr: "ក",
      mong: "ᠠ",
      cher: "Ꭰ",
      ogam: "ᚁ",
      runr: "ᚠ",
      hang: "가",
      hira: "あ",
      bopo: "ㄅ",
      yiii: "ꀀ",
      hani: "一"
    ]

    @unassigned "\u{0378}"

    test "every script is reordered as ICU has it" do
      {:ok, root} = Localize.validate_locale(:und)

      [root]
      |> Icu.compare(&cases/2)
      |> Icu.assert_explained([&share_a_lead_byte?/1])
    end

    defp cases(_language_tag, id) do
      for {group, character} <- @groups,
          codes <- ["#{group}", "zzzz-#{group}", "#{group}-zzzz"],
          {other, other_character} <- [{:unassigned, @unassigned} | @groups],
          other != group do
        locale = "#{id}-u-ka-noignore-kr-#{codes}"

        {{codes, group, other}, ["collate", locale, character, other_character],
         fn -> {:ok, order(character, other_character, locale)} end}
      end
    end

    defp order(string, other, locale) do
      case Collation.compare(string, other, locale: locale, backend: :elixir) do
        :lt -> "-1"
        :eq -> "0"
        :gt -> "1"
      end
    end

    # Localize moves the scripts whose weights begin with the same byte in the
    # root together (TODO.md).
    defp share_a_lead_byte?(%{label: {_codes, group, other}}) do
      lead_bytes(group) == lead_bytes(other)
    end

    defp lead_bytes(:unassigned) do
      :unassigned
    end

    defp lead_bytes(:punct) do
      lead_bytes(:punctuation)
    end

    defp lead_bytes(group) do
      Map.fetch!(Reorder.load_script_ranges(), Atom.to_string(group))
    end
  end
end
