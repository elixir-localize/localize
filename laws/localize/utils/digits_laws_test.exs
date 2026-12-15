defmodule Localize.Utils.DigitsLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Utils.Digits

  # A digit tuple `{digits, place, sign}` names `sign * N * 10^(place - k)`,
  # where `N` is the number the `k` digits spell. `to_integer/1` returns
  # its integer part, truncated towards zero. The sign is 1 or -1 in a
  # tuple `to_digits/1` returns; the law holds for any integer sign.
  #
  # `to_digits/1` reads a float's shortest digits through `Enum` and
  # `String`, which an integer and a `Decimal` never reach.
  laws "digit tuple to integer" do
    postlude ["digits_lemmas"]

    cutoff Enum
    cutoff String

    termination_suffix &Digits.integer_value/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    # The `Decimal` clause calls `to_digits/1` on the reduced coefficient.
    termination_suffix &Digits.to_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"

    law to_integer_is_integer_part(digits, place, sign),
      requires: digits?(digits) and is_integer(place) and is_integer(sign),
      ensures: Digits.to_integer({digits, place, sign}) == integer_part(digits, place, sign),
      proof: ~LEAN"""
      simp only [«to_integer_is_integer_part:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨listed, integral⟩, signed⟩ := requires
      obtain ⟨list, rfl, bounds⟩ := digits_of digits (by simpa [Lynx.Term.true] using listed)
      obtain ⟨p, rfl⟩ : ∃ n, place = .integer n := by
        cases place <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨r, implemented, specified⟩ := to_integer_integer_part list bounds p s
      simp [«to_integer_is_integer_part:ensures/3», implemented, specified, Erlang.erlang.«==/2»]
      """

    law integer_round_trip(integer),
      requires: is_integer(integer),
      ensures: Digits.to_integer(Digits.to_digits(integer)) == integer,
      proof: ~LEAN"""
      obtain ⟨n, rfl⟩ : ∃ n, integer = .integer n := by
        cases integer <;>
          simp [«integer_round_trip:requires/1», Erlang.erlang.«is_integer/1», Lynx.Term.false] at requires ⊢
      obtain ⟨r, digits, read⟩ := to_digits_round_trip n
      simp [«integer_round_trip:ensures/1», digits, read, Erlang.erlang.«==/2»]
      """

    law decimal_round_trip(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        Digits.to_integer(Digits.to_digits(Decimal.new(sign, coef, exp))) ==
          truncated(sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_round_trip:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      have unit' : s = 1 ∨ s = -1 := by
        simp [Lynx.Except.orElse, Erlang.erlang.«==/2»] at unit
        by_cases one : s = 1
        · exact Or.inl one
        · simp [one] at unit
          exact Or.inr unit
      obtain ⟨m, rfl⟩ : ∃ m : Nat, c = m := by
        simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
        exact ⟨c.toNat, by omega⟩
      obtain ⟨r, v, digits, read, truncation⟩ := decimal_round_trip_value s m e
      simp [«decimal_round_trip:ensures/3», decimal_new_integer s unit' m e, digits, read, truncation,
        Erlang.erlang.«==/2»]
      """
  end

  # `remove_trailing_zeros/1` and the two zero counters. A list holds the
  # digits of a number or the characters of a charlist, so 0 and ?0 are
  # both zeros. An integer loses its trailing zeros by division, so it is
  # what is left times a power of ten that `number_of_trailing_zeros/1`
  # counts. The float and `Decimal` clauses reach `to_digits/1`.
  laws "digit list zeros" do
    postlude ["digit_zeros_lemmas"]

    cutoff Enum
    cutoff String
    cutoff List
    cutoff &:lists.duplicate/2

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.to_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.integer_value/3, ~LEAN"partial_fixpoint"
    # The number clauses of these call them on the digits `to_tuple/1` returns.
    termination_suffix &Digits.remove_trailing_zeros/1, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.number_of_leading_zeros/1, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.strip_trailing_zeros/1, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.count_trailing_zeros/2, ~LEAN"partial_fixpoint"

    law trailing_zeros_dropped(list),
      requires: integers?(list),
      ensures:
        trailing_split?(list, Digits.remove_trailing_zeros(list)) and
          ends_in_non_zero?(Digits.remove_trailing_zeros(list)) and
          Digits.number_of_trailing_zeros(list) ==
            length(list) - length(Digits.remove_trailing_zeros(list)),
      proof: ~LEAN"""
      obtain ⟨l, rfl⟩ := integers_of list (by simpa [«trailing_zeros_dropped:requires/1»] using requires)
      exact trailing_dropped l
      """

    law leading_zeros_counted(list),
      requires: integers?(list),
      ensures: leading_split?(list, Digits.number_of_leading_zeros(list)),
      proof: ~LEAN"""
      obtain ⟨l, rfl⟩ := integers_of list (by simpa [«leading_zeros_counted:requires/1»] using requires)
      simp [«leading_zeros_counted:ensures/1», leading_count_list, leading_split_eval]
      """

    law trailing_zeros_factor(integer),
      requires: is_integer(integer) and integer != 0,
      ensures:
        factored?(
          integer,
          Digits.remove_trailing_zeros(integer),
          Digits.number_of_trailing_zeros(integer)
        ),
      proof: ~LEAN"""
      simp only [«trailing_zeros_factor:requires/1», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨integral, nonzero⟩ := requires
      obtain ⟨n, rfl⟩ : ∃ n, integer = .integer n := by
        cases integer <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      exact trailing_factor n (by simpa [Erlang.erlang.«/=/2»] using nonzero)
      """
  end

  # TR35 integer grouping, read from the left: a separator follows a
  # digit exactly when the digits to its right number the primary size
  # `first`, or `first` plus a multiple of the secondary size `rest`.
  # Nothing is grouped when the pattern has no grouping (`first` of zero)
  # or the number has fewer than `minimum` digits.
  laws "grouping" do
    postlude ["grouping_lemmas"]

    cutoff Enum
    cutoff String
    cutoff List

    termination_suffix &Digits.place_separators/5, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.integers?/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.separated?/5, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.fraction_separated?/4, ~LEAN"partial_fixpoint"

    law integer_grouping(digits, first, rest, minimum),
      requires:
        integers?(digits) and is_integer(first) and first >= 0 and is_integer(rest) and rest >= 0 and
          is_integer(minimum),
      ensures:
        integer_grouped?(
          Digits.group_integer(digits, first, rest, minimum, :separator),
          digits,
          first,
          rest,
          minimum
        ),
      proof: ~LEAN"""
      simp only [«integer_grouping:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨listed, integer_first⟩, first_nonneg⟩, integer_rest⟩, rest_nonneg⟩, integer_minimum⟩ := requires
      obtain ⟨ds, rfl⟩ := integers_of digits (by simpa [Lynx.Term.true] using listed)
      obtain ⟨f, rfl⟩ : ∃ f, first = .integer f := by
        cases first <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_first ⊢
      obtain ⟨r, rfl⟩ : ∃ r, rest = .integer r := by
        cases rest <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_rest ⊢
      obtain ⟨m, rfl⟩ : ∃ m, minimum = .integer m := by
        cases minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_minimum ⊢
      simp [Erlang.erlang.«>=/2», isGE_decide] at first_nonneg rest_nonneg
      obtain ⟨f, rfl⟩ := Int.eq_ofNat_of_zero_le first_nonneg
      obtain ⟨r, rfl⟩ := Int.eq_ofNat_of_zero_le rest_nonneg
      exact grouping_holds ds f r m
      """

    law fraction_grouping(digits, size),
      requires: integers?(digits) and is_integer(size) and size >= 0,
      ensures: fraction_grouped?(Digits.group_fraction(digits, size, :separator), digits, size),
      proof: ~LEAN"""
      simp only [«fraction_grouping:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨listed, integer_size⟩, size_nonneg⟩ := requires
      obtain ⟨ds, rfl⟩ := integers_of digits (by simpa [Lynx.Term.true] using listed)
      obtain ⟨s, rfl⟩ : ∃ s, size = .integer s := by
        cases size <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_size ⊢
      simp [Erlang.erlang.«>=/2», isGE_decide] at size_nonneg
      obtain ⟨s, rfl⟩ := Int.eq_ofNat_of_zero_le size_nonneg
      exact fraction_grouping_holds ds s
      """
  end

  def integer_grouped?(grouped, digits, first, rest, minimum) do
    if first == 0 or length(digits) < minimum do
      grouped == digits
    else
      separated?(grouped, digits, length(digits), first, rest)
    end
  end

  # `grouped` is `digits`, `right` of them, with a separator after each
  # digit that has a boundary count of digits to its right.
  def separated?([], [], _right, _first, _rest) do
    true
  end

  def separated?([digit, :separator | grouped], [digit | digits], right, first, rest) do
    boundary?(right - 1, first, rest) and separated?(grouped, digits, right - 1, first, rest)
  end

  def separated?([digit | grouped], [digit | digits], right, first, rest) do
    not boundary?(right - 1, first, rest) and separated?(grouped, digits, right - 1, first, rest)
  end

  def separated?(_grouped, _digits, _right, _first, _rest) do
    false
  end

  def boundary?(right, first, rest) do
    right >= first and (right == first or (rest > 0 and rem(right - first, rest) == 0))
  end

  def fraction_grouped?(grouped, digits, size) do
    if size == 0 do
      grouped == digits
    else
      fraction_separated?(grouped, digits, 0, size)
    end
  end

  # `grouped` is `digits` with a separator before each digit that has a
  # positive multiple of `size` digits to its left, `left` of them read.
  def fraction_separated?([], [], _left, _size) do
    true
  end

  def fraction_separated?([:separator, digit | grouped], [digit | digits], left, size) do
    fraction_boundary?(left, size) and fraction_separated?(grouped, digits, left + 1, size)
  end

  def fraction_separated?([digit | grouped], [digit | digits], left, size) do
    not fraction_boundary?(left, size) and fraction_separated?(grouped, digits, left + 1, size)
  end

  def fraction_separated?(_grouped, _digits, _left, _size) do
    false
  end

  def fraction_boundary?(left, size) do
    left > 0 and rem(left, size) == 0
  end

  def integers?([]) do
    true
  end

  def integers?([value | values]) do
    is_integer(value) and integers?(values)
  end

  def zero?(digit) do
    digit == 0 or digit == ?0
  end

  def zeros?([]) do
    true
  end

  def zeros?([digit | digits]) do
    zero?(digit) and zeros?(digits)
  end

  # `list` is `kept` followed by nothing but zeros.
  def trailing_split?(list, []) do
    zeros?(list)
  end

  def trailing_split?([digit | digits], [kept | rest]) do
    digit == kept and trailing_split?(digits, rest)
  end

  def trailing_split?([], [_kept | _rest]) do
    false
  end

  def ends_in_non_zero?([]) do
    true
  end

  def ends_in_non_zero?([digit]) do
    not zero?(digit)
  end

  def ends_in_non_zero?([_digit | digits]) do
    ends_in_non_zero?(digits)
  end

  # `list` starts with `count` zeros, and no more.
  def leading_split?([], count) do
    count == 0
  end

  def leading_split?([digit | digits], count) when count > 0 do
    zero?(digit) and leading_split?(digits, count - 1)
  end

  def leading_split?([digit | _digits], count) do
    count == 0 and not zero?(digit)
  end

  # `integer` is `kept` times ten to the `count`, and `kept` ends in a
  # digit other than zero.
  def factored?(integer, kept, count) do
    kept * ten_to(count) == integer and rem(kept, 10) != 0
  end

  # The integer part of `sign * coef * 10^exp`, truncated towards zero.
  def truncated(sign, coef, exp) do
    if exp >= 0 do
      sign * coef * ten_to(exp)
    else
      sign * div(coef, ten_to(-exp))
    end
  end

  # The integer part of the number a digit tuple names.
  def integer_part(digits, place, sign) do
    number = digits_value(digits, 0)
    count = length(digits)

    if place >= count do
      sign * number * ten_to(place - count)
    else
      sign * div(number, ten_to(count - place))
    end
  end

  def digits?([]) do
    true
  end

  def digits?([digit | digits]) do
    is_integer(digit) and digit >= 0 and digit <= 9 and digits?(digits)
  end

  def digits_value([], value) do
    value
  end

  def digits_value([digit | digits], value) do
    digits_value(digits, value * 10 + digit)
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end
end
