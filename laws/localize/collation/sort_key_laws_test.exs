defmodule Localize.Collation.SortKeyLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Collation.SortKey

  # UTS #10 compares two sort keys level by level, and each level weight
  # by weight, a level that ends first sorting first. `encode/1` writes
  # the levels as big-endian 16-bit words with the word `0x0000` between
  # them, so that comparing two keys as binaries gives that order. It
  # does when the words of each level come in groups of one size, an
  # element's weight alone or with its sub-weight, and the first word of
  # every group is not zero, since then the end of a level meets a group's
  # first word in the other key.
  laws "byte order" do
    postlude ["sort_key_lemmas"]

    termination_suffix &SortKey.level_runs/1, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.word_runs/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.grouped?/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.groups?/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.compare_levels/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.compare_words/2, ~LEAN"partial_fixpoint"

    law encoded_keys_compare_by_level(left, right, widths),
      requires: grouped?(left, widths) and grouped?(right, widths),
      ensures:
        byte_order(SortKey.encode(left), SortKey.encode(right)) == compare_levels(left, right),
      proof: ~LEAN"""
      exact keys_compare_holds left right widths requires
      """
  end

  # `levels` has one level for each width, and each level's words come in
  # groups of that width whose first word is not zero.
  def grouped?([], []) do
    true
  end

  def grouped?([level | levels], [width | widths]) do
    is_integer(width) and width > 0 and groups?(level, width, 0) and grouped?(levels, widths)
  end

  def grouped?(_levels, _widths) do
    false
  end

  # `left` words remain in the current group; a group starts at zero.
  def groups?([], _width, 0) do
    true
  end

  def groups?([word | words], width, 0) do
    word?(word) and word > 0 and groups?(words, width, width - 1)
  end

  def groups?([word | words], width, left) when left > 0 do
    word?(word) and groups?(words, width, left - 1)
  end

  def groups?(_words, _width, _left) do
    false
  end

  def word?(word) do
    is_integer(word) and word >= 0 and word <= 0xFFFF
  end

  def compare_levels([], []) do
    :eq
  end

  def compare_levels([], _levels) do
    :lt
  end

  def compare_levels(_levels, []) do
    :gt
  end

  def compare_levels([left | lefts], [right | rights]) do
    order = compare_words(left, right)

    if order == :eq do
      compare_levels(lefts, rights)
    else
      order
    end
  end

  def compare_words([], []) do
    :eq
  end

  def compare_words([], _words) do
    :lt
  end

  def compare_words(_words, []) do
    :gt
  end

  def compare_words([left | _lefts], [right | _rights]) when left < right do
    :lt
  end

  def compare_words([left | _lefts], [right | _rights]) when left > right do
    :gt
  end

  def compare_words([_word | lefts], [_same | rights]) do
    compare_words(lefts, rights)
  end

  def byte_order(left, right) when left < right do
    :lt
  end

  def byte_order(left, right) when left > right do
    :gt
  end

  def byte_order(_left, _right) do
    :eq
  end
end
