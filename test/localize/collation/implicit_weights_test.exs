defmodule Localize.Collation.ImplicitWeightsTest do
  use ExUnit.Case, async: true

  alias Localize.Collation
  alias Localize.Collation.Element
  alias Localize.Collation.ImplicitWeights

  setup_all do
    Collation.ensure_loaded()
    :ok
  end

  # UTS #10 Implicit Weights gives the base of a unified ideograph by its
  # block, and CLDR's conformance data has no extension's character in it.
  test "every code point has the base weight UTS #10 gives it" do
    unified =
      for {first, last} <- Unicode.Property.get(:unified_ideograph),
          codepoint <- first..last,
          into: MapSet.new() do
        codepoint
      end

    wrong =
      for codepoint <- Enum.concat(0..0xABFF, 0xE000..0x10FFFF),
          expected = base(codepoint, MapSet.member?(unified, codepoint)),
          [lead, _trail] = ImplicitWeights.compute(codepoint),
          Element.primary(lead) != expected + div(codepoint, 0x8000) do
        codepoint
      end

    assert wrong == []
  end

  test "the root sorts Han characters by block, and unassigned code points after them" do
    ordered = [
      "一",
      "\u{9FFF}",
      "\u{FA0E}",
      "㐀",
      "\u{20000}",
      "\u{2B81E}",
      "\u{2B820}",
      "\u{0378}"
    ]

    assert Collation.sort(Enum.reverse(ordered), backend: :elixir) == ordered
  end

  test "a unified ideograph is one of Unicode's" do
    assert ImplicitWeights.unified_ideograph?(0x2B81E)
    refute ImplicitWeights.unified_ideograph?(0x2B81F)
    refute ImplicitWeights.unified_ideograph?(0xFA6E)
  end

  defp base(codepoint, true) when codepoint in 0x4E00..0x9FFF or codepoint in 0xF900..0xFAFF do
    0xFB40
  end

  defp base(_codepoint, true) do
    0xFB80
  end

  defp base(_codepoint, false) do
    0xFBC0
  end
end
