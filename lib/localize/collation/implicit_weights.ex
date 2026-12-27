defmodule Localize.Collation.ImplicitWeights do
  # Computes implicit collation elements for codepoints not in the DUCET/CLDR allkeys table.
  #
  # The UCA defines an algorithm for computing implicit weights for:
  #
  # * CJK Unified Ideographs (Han characters).
  #
  # * Hangul syllables (decomposed algorithmically).
  #
  # * Unassigned codepoints.
  #
  # See UTS #10 Section 10.1 for the implicit weight computation.
  #
  @moduledoc false

  import Bitwise
  alias Localize.Collation.Element

  # Unicode's Unified_Ideograph characters, as UTS #10 Implicit Weights has
  # them: those of the CJK Unified Ideographs block and the twelve of the CJK
  # Compatibility Ideographs block, which come first, and the extensions. A
  # range ends with the last character of a block that is assigned, so a new
  # version of Unicode can move one: `implicit_weights_test.exs` compares them
  # with the property.
  @core_han [
    0x4E00..0x9FFF,
    0xFA0E..0xFA0F,
    0xFA11..0xFA11,
    0xFA13..0xFA14,
    0xFA1F..0xFA1F,
    0xFA21..0xFA21,
    0xFA23..0xFA24,
    0xFA27..0xFA29
  ]

  @other_han [
    0x3400..0x4DBF,
    0x20000..0x2A6DF,
    0x2A700..0x2B81E,
    0x2B820..0x2CEAD,
    0x2CEB0..0x2EBE0,
    0x2EBF0..0x2EE5D,
    0x30000..0x3134A,
    0x31350..0x33479
  ]

  @hangul_start 0xAC00
  @hangul_end 0xD7A3

  @sbase 0xAC00
  @lbase 0x1100
  @vbase 0x1161
  @tbase 0x11A7
  @vcount 21
  @tcount 28
  @ncount @vcount * @tcount

  @han_base 0xFB40
  @other_han_base 0xFB80
  @unassigned_base 0xFBC0

  @doc """
  Check if a codepoint is a CJK Unified Ideograph.

  ### Arguments

  * `cp` - an integer codepoint.

  ### Returns

  * `true` if the codepoint is a CJK Unified Ideograph.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.ImplicitWeights.unified_ideograph?(0x4E00)
      true

      iex> Localize.Collation.ImplicitWeights.unified_ideograph?(0x0041)
      false

  """
  @spec unified_ideograph?(non_neg_integer()) :: boolean()
  def unified_ideograph?(cp) do
    not is_nil(han_base(cp))
  end

  @doc """
  Check if a codepoint is a Hangul syllable.

  ### Arguments

  * `cp` - an integer codepoint.

  ### Returns

  * `true` if the codepoint is a Hangul syllable.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.ImplicitWeights.hangul_syllable?(0xAC00)
      true

      iex> Localize.Collation.ImplicitWeights.hangul_syllable?(0x0041)
      false

  """
  @spec hangul_syllable?(non_neg_integer()) :: boolean()
  def hangul_syllable?(cp) do
    cp >= @hangul_start and cp <= @hangul_end
  end

  @doc """
  Compute implicit collation elements for a codepoint not in the allkeys table.

  ### Arguments

  * `cp` - an integer codepoint.

  ### Returns

  * `{:hangul_decompose, jamo}` - for Hangul syllables.

  * `[element, element]` - two implicit CEs for CJK or unassigned codepoints.

  ### Examples

      iex> [ce1, ce2] = Localize.Collation.ImplicitWeights.compute(0x4E00)
      iex> Localize.Collation.Element.primary(ce1) >= 0xFB40
      true
      iex> Localize.Collation.Element.secondary(ce2)
      0

  """
  @spec compute(non_neg_integer()) :: {:hangul_decompose, [non_neg_integer()]} | [Element.t()]
  def compute(cp) do
    if hangul_syllable?(cp) do
      decompose_hangul(cp)
    else
      compute_implicit_pair(cp, han_base(cp) || @unassigned_base)
    end
  end

  @doc """
  Decompose a Hangul syllable into its constituent jamo codepoints.

  ### Arguments

  * `cp` - an integer codepoint for a Hangul syllable (U+AC00..U+D7A3).

  ### Returns

  A list of 2 or 3 jamo codepoints: `[lead, vowel]` or `[lead, vowel, trail]`.

  ### Examples

      iex> Localize.Collation.ImplicitWeights.decompose_hangul_to_jamo(0xAC00)
      [0x1100, 0x1161]

      iex> Localize.Collation.ImplicitWeights.decompose_hangul_to_jamo(0xAC01)
      [0x1100, 0x1161, 0x11A8]

  """
  @spec decompose_hangul_to_jamo(non_neg_integer()) :: [non_neg_integer()]
  def decompose_hangul_to_jamo(cp) do
    sindex = cp - @sbase
    lindex = div(sindex, @ncount)
    vindex = div(rem(sindex, @ncount), @tcount)
    tindex = rem(sindex, @tcount)

    l = @lbase + lindex
    v = @vbase + vindex

    if tindex > 0 do
      t = @tbase + tindex
      [l, v, t]
    else
      [l, v]
    end
  end

  defp decompose_hangul(cp) do
    jamo = decompose_hangul_to_jamo(cp)
    {:hangul_decompose, jamo}
  end

  # The base weight of a Han character, or nil for any other.
  for first..last//1 <- @core_han do
    defp han_base(cp) when cp in unquote(first)..unquote(last) do
      @han_base
    end
  end

  for first..last//1 <- @other_han do
    defp han_base(cp) when cp in unquote(first)..unquote(last) do
      @other_han_base
    end
  end

  defp han_base(_cp) do
    nil
  end

  defp compute_implicit_pair(cp, base) do
    aaaa = base + (cp >>> 15)
    bbbb = (cp &&& 0x7FFF) ||| 0x8000

    [
      Element.new(aaaa, 0x0020, 0x0002),
      Element.new(bbbb, 0x0000, 0x0000)
    ]
  end
end
