defmodule Localize.Collation.HanTest do
  use ExUnit.Case

  doctest Localize.Collation.Han

  alias Localize.Collation

  setup_all do
    Localize.Collation.ensure_loaded()
    :ok
  end

  describe "Han character recognition" do
    test "CJK Unified Ideographs are recognized as unified ideographs" do
      # 一 (U+4E00) - "one", radical 1
      assert Localize.Collation.ImplicitWeights.unified_ideograph?(0x4E00)
      # 龥 (U+9FA5) - last common CJK character
      assert Localize.Collation.ImplicitWeights.unified_ideograph?(0x9FA5)
    end
  end

  describe "parse_radical_line/1" do
    test "gives a radical's characters in order" do
      assert Localize.Collation.Han.parse_radical_line("[radical 1=⼀一:一丁万]") ==
               {:ok, 1, [0x4E00, 0x4E01, 0x4E07]}
    end

    test "expands ranges" do
      assert Localize.Collation.Han.parse_radical_line("[radical 7=⼆二:二a-df-g]") ==
               {:ok, 7, [0x4E8C, ?a, ?b, ?c, ?d, ?f, ?g]}
    end

    test "skips lines that are not radical definitions" do
      assert :skip = Localize.Collation.Han.parse_radical_line("# comment")
      assert :skip = Localize.Collation.Han.parse_radical_line("0041; [2B, 05, 9C]")
      assert :skip = Localize.Collation.Han.parse_radical_line("[radical end]")
      assert :skip = Localize.Collation.Han.parse_radical_line("[UCA version = 17.0.0]")
    end
  end

  describe "missing radical data" do
    test "collation_elements/1 returns nil and ensure_loaded/0 restores the data" do
      # Erase the radical data plus one of the keys Table.ensure_loaded/0
      # checks, so the reload path restores everything from the ETF.
      :persistent_term.erase({:localize, :collation_han_ranks})
      :persistent_term.erase({:localize, :collation_fast_latin})

      assert Localize.Collation.Han.collation_elements(0x4E00) == nil

      assert :ok = Localize.Collation.Han.ensure_loaded()
      assert [_ce1, _ce2] = Localize.Collation.Han.collation_elements(0x4E00)
    end
  end

  describe "collation_elements/1" do
    test "returns collation elements for a loaded core CJK character" do
      assert [_ce1, _ce2] = Localize.Collation.Han.collation_elements(0x4E00)
    end

    test "returns collation elements for a loaded Ext-A character" do
      assert [_ce1, _ce2] = Localize.Collation.Han.collation_elements(0x3400)
    end

    test "returns nil for a non-Han codepoint" do
      assert Localize.Collation.Han.collation_elements(?A) == nil
    end
  end

  describe "radical-stroke ordering vs codepoint ordering" do
    # These are the differential tests — they verify that radical-stroke
    # ordering actually produces DIFFERENT output from codepoint order
    # for pairs where the two orderings disagree. Without this, earlier
    # versions of the Han module were trivially satisfied by codepoint
    # ordering and the feature was broken without any test failing.

    test "Ext-A character sorts AFTER core CJK under radical-stroke ordering" do
      # U+3400 has a lower code point than U+4E00, which has fewer strokes.
      core = <<0x4E00::utf8>>
      ext_a = <<0x3400::utf8>>

      assert Collation.compare(ext_a, core, locale: :root) == :lt
      assert Collation.compare(ext_a, core, locale: "zh-u-co-unihan") == :gt
      assert Collation.sort([ext_a, core], locale: "zh-u-co-unihan") == [core, ext_a]
    end

    test "root collation of Han characters is unchanged (UCA implicit weights)" do
      chars = 0x4E00..0x4E10 |> Enum.map(&<<&1::utf8>>)
      # Under root, Han characters sort by codepoint (implicit weights).
      # This invariant must hold because CLDR's reference root collation
      # does not use radical-stroke ordering.
      assert Collation.sort(chars, locale: :root) == chars
    end
  end

  describe "zh-u-co-unihan locale" do
    # Radicals 1, 2, 7, 9, 85, 113, 209, 210 and 212. Their order repeated
    # after sixteen radicals where the weights did not fit a sort key.
    test "sorts by radical, over all of them, and after the letters" do
      radicals = ~w(一 丨 二 人 水 示 鼻 齊 龍)

      for locale <- ["zh-u-co-unihan", "ko-u-co-unihan"] do
        assert Collation.sort(Enum.reverse(radicals), locale: locale) == radicals
      end

      assert Collation.sort(Enum.reverse(["a" | radicals]), locale: "ja-u-co-unihan") ==
               ["a" | radicals]
    end

    test "sorts core CJK characters using radical-stroke ordering" do
      # Within radical 1, member list order matches character position:
      # 一 (rank 0) < 丁 (rank 2) — agrees with codepoint too, but
      # confirms radical-stroke is active.
      assert Collation.compare("一", "丁", locale: "zh-u-co-unihan") == :lt
    end

    test "Ext-A ideographs sort after core ideographs of the same radical" do
      # Radical 1 contains both core (U+4E00..) and Ext-A (U+3400..) chars.
      # Radical-stroke puts core block first regardless of codepoint.
      assert Collation.compare("一", <<0x3400::utf8>>, locale: "zh-u-co-unihan") == :lt
    end

    test "compare is transitive for multiple characters" do
      # A < B and B < C should imply A < C.
      chars = ["一", "丁", <<0x3400::utf8>>]

      [a, b, c] = chars

      ab = Collation.compare(a, b, locale: "zh-u-co-unihan")
      bc = Collation.compare(b, c, locale: "zh-u-co-unihan")
      ac = Collation.compare(a, c, locale: "zh-u-co-unihan")

      assert ab == :lt
      assert bc == :lt
      assert ac == :lt
    end

    test "unihan and root produce different output for block-inverted pairs" do
      pair = [<<0x3400::utf8>>, <<0x4E00::utf8>>]
      refute Collation.sort(pair, locale: "zh-u-co-unihan") == Collation.sort(pair, locale: :root)
    end
  end
end
