defmodule Localize.Collation.NumericLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Collation.{Element, Numeric, Options, SortKey}

  # Numeric collation writes a run of digits as a segment's first element,
  # its length and its digits, leading zeros dropped, so that at the
  # primary level a shorter number sorts first and numbers of one length
  # by their digits. For runs of at most 254 significant digits, one
  # segment as ICU makes them, that is the order of their values. Longer
  # runs are split into segments of 254 and compared segment by segment,
  # as ICU does, which is not the order of their values.
  laws "digit runs" do
    postlude ["numeric_lemmas", "numeric_key_lemmas"]
    termination_suffix &Numeric.digit_elements/2, ~LEAN"partial_fixpoint"
    termination_suffix &Numeric.segment_digits/2, ~LEAN"partial_fixpoint"
    termination_suffix &Numeric.strip_leading_zeros/1, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.primary_words/2, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.forwards_secondary_words/2, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.backwards_secondary_words/3, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.tertiary_words/3, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.case_level_words/2, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.quaternary_words/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.digits?/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.significant/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.value/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.processed/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.compare_words/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.weighted/1, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.level_runs/1, ~LEAN"partial_fixpoint"
    termination_suffix &SortKey.word_runs/2, ~LEAN"partial_fixpoint"
    cutoff &:unicode.characters_to_nfd_binary/1

    law runs_compare_by_value(left, right, first_digit_primary, options),
      requires:
        digits?(left) and digits?(right) and significant(left) <= 254 and
          significant(right) <= 254 and is_integer(first_digit_primary) and
          first_digit_primary > 0 and primary_numeric?(options),
      ensures:
        compare_words(
          primary_words(left, first_digit_primary, options),
          primary_words(right, first_digit_primary, options)
        ) == compare_values(value(left, 0), value(right, 0)),
      proof: ~LEAN"""
      exact runs_compare_holds left right first_digit_primary options requires
      """

    # The whole sort key, at any strength: above the primary level only a
    # segment's first element writes, so two runs share every later level
    # and their keys compare as their primary words do.
    law numeric_keys_compare_by_value(left, right, first_digit_primary, options),
      requires:
        digits?(left) and digits?(right) and significant(left) <= 254 and
          significant(right) <= 254 and is_integer(first_digit_primary) and
          first_digit_primary > 0 and first_digit_primary <= 0xFFFF and numeric?(options),
      ensures:
        byte_order(
          run_key(left, first_digit_primary, options),
          run_key(right, first_digit_primary, options)
        ) == compare_values(value(left, 0), value(right, 0)),
      proof: ~LEAN"""
      exact numeric_keys_compare_holds left right first_digit_primary options requires
      """
  end

  # Options for a numeric collation, whatever else they hold.
  def numeric?(%Options{
        numeric: true,
        strength: _strength,
        case_level: _case_level,
        case_first: _case_first,
        backwards: _backwards
      }) do
    true
  end

  def numeric?(_options) do
    false
  end

  # The sort key of a run of digits alone.
  def run_key(digits, first_digit_primary, options) do
    lead = Element.numeric_lead(first_digit_primary)

    digits
    |> Numeric.digit_elements(lead)
    |> weighted()
    |> SortKey.build(options)
  end

  # Each element with the quaternary weight `Localize.Collation.Variable.process/3`
  # gives it in either mode: the common weight where there is a primary
  # weight, as on a segment's first element, and none on a digit.
  def weighted([element | elements]) do
    [{element, quaternary(element)} | weighted(elements)]
  end

  def weighted([]) do
    []
  end

  def quaternary(element) do
    if Element.primary(element) > 0 do
      0xFF00
    else
      0
    end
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

  # Options for a numeric collation at primary strength with no case
  # level, whatever else they hold.
  def primary_numeric?(%Options{strength: :primary, numeric: true, case_level: false}) do
    true
  end

  def primary_numeric?(_options) do
    false
  end

  # The primary level of the sort key of a run of digits alone.
  def primary_words(digits, first_digit_primary, options) do
    lead = Element.numeric_lead(first_digit_primary)
    elements = processed(Numeric.digit_elements(digits, lead))
    [words] = SortKey.levels(elements, options)
    words
  end

  def processed([element | elements]) do
    [{element, 0} | processed(elements)]
  end

  def processed([]) do
    []
  end

  # A non-empty list of decimal digit values.
  def digits?([digit]) do
    digit?(digit)
  end

  def digits?([digit | digits]) do
    digit?(digit) and digits?(digits)
  end

  def digits?(_digits) do
    false
  end

  def digit?(digit) do
    is_integer(digit) and digit >= 0 and digit <= 9
  end

  # How many digits are left once leading zeros are dropped, keeping one.
  def significant([0, digit | digits]) do
    significant([digit | digits])
  end

  def significant(digits) do
    length(digits)
  end

  def value([digit | digits], value) do
    value(digits, value * 10 + digit)
  end

  def value([], value) do
    value
  end

  def compare_values(left, right) when left < right do
    :lt
  end

  def compare_values(left, right) when left > right do
    :gt
  end

  def compare_values(_left, _right) do
    :eq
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
end
