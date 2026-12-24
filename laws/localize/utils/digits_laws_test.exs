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
    postlude ["digits_lemmas", "digit_count_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

    cutoff Enum
    cutoff String

    termination_suffix &Digits.integer_value/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    # The `Decimal` clause calls `to_digits/1` on the reduced coefficient.
    termination_suffix &Digits.to_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.number_of_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.number_of_integer_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.without_zeros/1, ~LEAN"partial_fixpoint"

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

    # Digit counting, which the decimal and short formatters use for the
    # magnitude of a coefficient, for minimum integer digits and for
    # significant digits. An integer `n` other than zero has `d` digits
    # when `10^(d-1) <= |n| < 10^d`, and zero has one, both counted by
    # `number_of_digits/1` and `number_of_integer_digits/1`.
    law integer_digit_count(integer),
      requires: is_integer(integer),
      ensures:
        counted?(abs(integer), Digits.number_of_digits(integer)) and
          Digits.number_of_integer_digits(integer) == Digits.number_of_digits(integer),
      proof: ~LEAN"""
      obtain ⟨n, rfl⟩ : ∃ n, integer = .integer n := by
        cases integer <;>
          simp [«integer_digit_count:requires/1», Erlang.erlang.«is_integer/1», Lynx.Term.false] at requires ⊢
      exact integer_count_holds n
      """

    # A `Decimal` has as many digits as its coefficient once its trailing
    # zeros are gone (its significant digits), and as many integer digits
    # as the `d` with `10^(d-1) <= |value| < 10^d`, or none below one.
    # Zero has one of each. The magnitude is written in integers: with
    # `exp = up - down`, `|value| * 10^down` is `coef * 10^up`.
    law decimal_digit_count(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        counted?(without_zeros(coef), Digits.number_of_digits(Decimal.new(sign, coef, exp))) and
          magnitude?(coef, exp, Digits.number_of_integer_digits(Decimal.new(sign, coef, exp))),
      proof: ~LEAN"""
      simp only [«decimal_digit_count:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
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
      exact decimal_count_holds s unit' m e
      """
  end

  # `remove_trailing_zeros/1` and the two zero counters. A list holds the
  # digits of a number or the characters of a charlist, so 0 and ?0 are
  # both zeros. An integer loses its trailing zeros by division, so it is
  # what is left times a power of ten that `number_of_trailing_zeros/1`
  # counts. The float and `Decimal` clauses reach `to_digits/1`.
  laws "digit list zeros" do
    postlude ["digit_zeros_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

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
    # `to_tuple/1` splits a `Decimal`'s digits at the point with these.
    termination_suffix &Digits.split_digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.zeros/3, ~LEAN"partial_fixpoint"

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
    postlude ["grouping_lemmas", "assembly_lemmas"]

    cutoff Enum
    cutoff String
    cutoff List

    termination_suffix &Digits.place_separators/5, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.integers?/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.separated?/5, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.fraction_separated?/4, ~LEAN"partial_fixpoint"

    # `number_characters/3` pads the exponent with `zeros/3`; the read-back
    # helpers walk the characters it writes.
    termination_suffix &Digits.zeros/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.integer_run/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.exponent_run/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.zero_padded?/3, ~LEAN"partial_fixpoint"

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

    # The characters of a number, from a digit tuple grouped by
    # `group_output/4`: the integer digits grouped as `integer_grouping/4`
    # has them, or a single `0`; the decimal separator and the grouped
    # fraction exactly when there is a fraction; and the exponent when one
    # is shown, its sign and its digits with leading zeros up to `width`.
    law number_assembled(
          sign,
          integer,
          fraction,
          exponent_sign,
          exponent,
          first,
          rest,
          minimum,
          size,
          shown,
          width,
          signed
        ),
        requires:
          integers?(integer) and integers?(fraction) and is_integer(exponent_sign) and
            integers?(exponent) and is_integer(first) and first >= 0 and is_integer(rest) and
            rest >= 0 and is_integer(minimum) and is_integer(size) and size >= 0 and
            is_boolean(shown) and is_integer(width) and is_boolean(signed),
        ensures:
          assembled?(
            Digits.number_characters(
              Digits.group_output(
                {sign, integer, fraction, exponent_sign, exponent},
                {first, rest, minimum},
                size,
                :separator
              ),
              :decimal,
              exponent_format(shown, width, signed)
            ),
            {integer, fraction, exponent_sign, exponent},
            {first, rest, minimum, size},
            exponent_format(shown, width, signed)
          ),
        proof: ~LEAN"""
        simp only [«number_assembled:requires/12», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_list, fraction_list⟩, integer_sign⟩, exponent_list⟩, integer_first⟩,
          first_nonneg⟩, integer_rest⟩, rest_nonneg⟩, integer_minimum⟩, integer_size⟩, size_nonneg⟩,
          boolean_shown⟩, integer_width⟩, boolean_signed⟩ := requires
        obtain ⟨ds, rfl⟩ := integers_of integer (by simpa [Lynx.Term.true] using integer_list)
        obtain ⟨fs, rfl⟩ := integers_of fraction (by simpa [Lynx.Term.true] using fraction_list)
        obtain ⟨e, rfl⟩ := integers_of exponent (by simpa [Lynx.Term.true] using exponent_list)
        obtain ⟨es, rfl⟩ : ∃ n, exponent_sign = .integer n := by
          cases exponent_sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
        obtain ⟨f, rfl⟩ : ∃ n, first = .integer n := by
          cases first <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_first ⊢
        obtain ⟨r, rfl⟩ : ∃ n, rest = .integer n := by
          cases rest <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_rest ⊢
        obtain ⟨m, rfl⟩ : ∃ n, minimum = .integer n := by
          cases minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_minimum ⊢
        obtain ⟨s, rfl⟩ : ∃ n, size = .integer n := by
          cases size <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_size ⊢
        obtain ⟨w, rfl⟩ : ∃ n, width = .integer n := by
          cases width <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_width ⊢
        simp [Erlang.erlang.«>=/2», isGE_decide] at first_nonneg rest_nonneg size_nonneg
        obtain ⟨f, rfl⟩ := Int.eq_ofNat_of_zero_le first_nonneg
        obtain ⟨r, rfl⟩ := Int.eq_ofNat_of_zero_le rest_nonneg
        obtain ⟨s, rfl⟩ := Int.eq_ofNat_of_zero_le size_nonneg
        obtain ⟨shown_value, rfl⟩ := boolean_of shown boolean_shown
        obtain ⟨signed_value, rfl⟩ := boolean_of signed boolean_signed
        exact assembly_holds sign ds fs es e f r m s shown_value signed_value w
        """
  end

  # The fraction digits a formatter shows for a reduced `Decimal` (no
  # trailing zero in a non-zero coefficient, exponent 0 for zero) rounded
  # to at most `maximum` places: `to_tuple/1` splits the digits at the
  # point and `pad_fraction/3` pads up to `minimum`. The digits read back
  # as the value, and a zero ends the fraction only to make up the minimum.
  laws "fraction digits" do
    postlude ["fraction_digits_lemmas", "fraction_integer_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

    cutoff Enum
    cutoff String
    cutoff List

    # The float clause of `to_tuple/1` pads with this.
    cutoff &:lists.duplicate/2

    # `Integer.undigits/1` formats its error message with these.
    cutoff ArgumentError
    cutoff String.Chars
    cutoff &Kernel.inspect/1
    cutoff &Kernel.inspect/2

    termination_suffix &Digits.to_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.split_digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.zeros/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.undigits/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.last_nonzero?/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.undigits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Digits.fraction_as_integer/1, ~LEAN"partial_fixpoint"

    law fraction_digits_bounded(coef, exp, minimum, maximum),
      requires:
        is_integer(coef) and coef >= 0 and is_integer(exp) and reduced?(coef, exp) and
          is_integer(minimum) and minimum >= 0 and is_integer(maximum) and minimum <= maximum and
          exp >= -maximum,
      ensures:
        fraction_bounded?(Digits.to_tuple(Decimal.new(1, coef, exp)), coef, exp, minimum, maximum),
      proof: ~LEAN"""
      simp only [«fraction_digits_bounded:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨coefs, nonneg⟩, exps⟩, reduced⟩, minimums⟩, unsigned⟩, maximums⟩, ordered⟩, bound⟩ := requires
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at coefs ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exps ⊢
      obtain ⟨m, rfl⟩ : ∃ n, minimum = .integer n := by
        cases minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at minimums ⊢
      obtain ⟨x, rfl⟩ : ∃ n, maximum = .integer n := by
        cases maximum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at maximums ⊢
      simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», Erlang.erlang.«-/1», isGE_decide,
        isLE_decide] at nonneg unsigned ordered bound
      obtain ⟨c, rfl⟩ : ∃ k : Nat, c = k := ⟨c.toNat, by omega⟩
      obtain ⟨m, rfl⟩ : ∃ k : Nat, m = k := ⟨m.toNat, by omega⟩
      obtain ⟨x, rfl⟩ : ∃ k : Nat, x = k := ⟨x.toNat, by omega⟩
      have hr : (c = 0 ∧ e = 0) ∨ (0 < c ∧ c % 10 ≠ 0) := by
        by_cases zero : c = 0
        · subst zero
          simp [«reduced?/2», Erlang.erlang.«==/2», Erlang.erlang.«>/2»] at reduced
          exact Or.inl ⟨rfl, reduced⟩
        · have hgt : compare (c : Int) 0 = Ordering.gt := Int.compare_eq_gt.mpr (by omega)
          have hmod : ((c : Int)).tmod 10 = ((c % 10 : Nat) : Int) := by
            rw [Int.tmod_eq_emod_of_nonneg (by omega)]; omega
          simp [«reduced?/2», Erlang.erlang.«==/2», Erlang.erlang.«>/2», Erlang.erlang.«rem/2»,
            Erlang.erlang.«/=/2», hgt, hmod] at reduced
          exact Or.inr ⟨by omega, by omega⟩
      exact fraction_holds c e m x hr (by omega) bound
      """

    # `fraction_as_integer/1` reads a number's fraction digits as one
    # integer, so leading zeros are lost ("1.05" gives 5) and trailing
    # ones kept ("1.50" gives 50): on a `Decimal` it is the part of the
    # coefficient below the point, whatever the sign.
    law fraction_as_integer_below_point(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures: Digits.fraction_as_integer(Decimal.new(sign, coef, exp)) == below_point(coef, exp),
      proof: ~LEAN"""
      simp only [«fraction_as_integer_below_point:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true,
        Lynx.Except.orElse_eq_true] at requires
      obtain ⟨⟨⟨⟨signs, signed⟩, coefs⟩, nonneg⟩, exps⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signs ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at coefs ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exps ⊢
      simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
      obtain ⟨c, rfl⟩ : ∃ k : Nat, c = k := ⟨c.toNat, by omega⟩
      have hs : s = 1 ∨ s = -1 := by
        simp [Erlang.erlang.«==/2»] at signed
        omega
      exact below_point_holds s hs c e
      """
  end

  # `output_tuple/1` writes each integer and fraction digit as its
  # character, and the exponent as its sign and the digits of its
  # magnitude, with no leading zero.
  laws "output tuple" do
    postlude ["output_tuple_lemmas"]

    termination_suffix &Digits.characters/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.integers?/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.uncharacters/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.undigits/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.digits?/1, ~LEAN"partial_fixpoint"

    law output_tuple_reads_back(integer, fraction, sign, exponent),
      requires: integers?(integer) and integers?(fraction) and is_integer(exponent),
      ensures:
        read_back?(
          Digits.output_tuple({{integer, fraction, sign}, exponent}),
          integer,
          fraction,
          sign,
          exponent
        ),
      proof: ~LEAN"""
      simp only [«output_tuple_reads_back:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨listed, fractional⟩, integral⟩ := requires
      obtain ⟨digits, rfl⟩ := integers_of integer listed
      obtain ⟨fraction_digits, rfl⟩ := integers_of fraction fractional
      obtain ⟨e, rfl⟩ : ∃ n, exponent = .integer n := by
        cases exponent <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      exact output_tuple_holds digits fraction_digits sign e
      """
  end

  def read_back?(
        {output_sign, integer_characters, fraction_characters, exponent_sign,
         exponent_characters},
        integer,
        fraction,
        sign,
        exponent
      ) do
    exponent_digits = uncharacters(exponent_characters)

    output_sign == sign and uncharacters(integer_characters) == integer and
      uncharacters(fraction_characters) == fraction and
      exponent_sign == exponent_sign(exponent) and
      exponent_sign * undigits(exponent_digits, 0) == exponent and
      digits?(exponent_digits) and no_leading_zero?(exponent_digits)
  end

  def exponent_sign(exponent) when exponent >= 0 do
    1
  end

  def exponent_sign(_exponent) do
    -1
  end

  def uncharacters([]) do
    []
  end

  def uncharacters([character | characters]) do
    [character - ?0 | uncharacters(characters)]
  end

  def no_leading_zero?([0]) do
    true
  end

  def no_leading_zero?([digit | _digits]) do
    digit != 0
  end

  def no_leading_zero?([]) do
    false
  end

  # `pad_integer/2` puts zeros in front of the integer characters until
  # there are `minimum` of them, and leaves the rest of the tuple alone.
  laws "pad integer" do
    postlude ["pad_integer_lemmas"]

    termination_suffix &Digits.zeros/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.integers?/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.zero_padded?/3, ~LEAN"partial_fixpoint"

    law integer_padded(sign, integer, fraction, exponent_sign, exponent, minimum),
      requires: integers?(integer) and is_integer(minimum),
      ensures:
        padded?(
          Digits.pad_integer({sign, integer, fraction, exponent_sign, exponent}, minimum),
          {sign, integer, fraction, exponent_sign, exponent},
          minimum
        ),
      proof: ~LEAN"""
      simp only [«integer_padded:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨listed, integral⟩ := requires
      obtain ⟨digits, rfl⟩ := integers_of integer listed
      obtain ⟨m, rfl⟩ : ∃ n, minimum = .integer n := by
        cases minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      exact integer_padded_holds sign fraction exponent_sign exponent _ m
      """
  end

  def padded?(
        {sign, padded, fraction, exponent_sign, exponent},
        {input_sign, integer, input_fraction, input_exponent_sign, input_exponent},
        minimum
      ) do
    sign == input_sign and fraction == input_fraction and
      exponent_sign == input_exponent_sign and exponent == input_exponent and
      length(padded) == max(minimum, length(integer)) and
      zero_padded?(padded, integer, length(padded) - length(integer))
  end

  def zero_padded?(padded, integer, 0) do
    padded == integer
  end

  def zero_padded?([?0 | padded], integer, count) when count > 0 do
    zero_padded?(padded, integer, count - 1)
  end

  def zero_padded?(_padded, _integer, _count) do
    false
  end

  # `truncate_integer/2` keeps the last `maximum` integer characters, or
  # all of them when `maximum` is zero, and leaves the rest of the tuple
  # alone.
  laws "truncate integer" do
    postlude ["truncate_integer_lemmas"]

    termination_suffix &Digits.drop_leading/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.integers?/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.dropped?/3, ~LEAN"partial_fixpoint"

    law integer_truncated(sign, integer, fraction, exponent_sign, exponent, maximum),
      requires: integers?(integer) and is_integer(maximum) and maximum >= 0,
      ensures:
        truncated?(
          Digits.truncate_integer({sign, integer, fraction, exponent_sign, exponent}, maximum),
          {sign, integer, fraction, exponent_sign, exponent},
          maximum
        ),
      proof: ~LEAN"""
      simp only [«integer_truncated:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨listed, integral⟩, nonneg⟩ := requires
      obtain ⟨digits, rfl⟩ := integers_of integer listed
      obtain ⟨m, rfl⟩ : ∃ n, maximum = .integer n := by
        cases maximum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      simp [Erlang.erlang.«>=/2»] at nonneg
      have positive : 0 ≤ m := by
        rcases Int.lt_or_le m 0 with lt | le
        · exact absurd (Int.compare_eq_lt.mpr lt) nonneg
        · exact le
      obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le positive
      exact integer_truncated_holds sign fraction exponent_sign exponent _ k
      """
  end

  def truncated?(
        {sign, kept, fraction, exponent_sign, exponent},
        {input_sign, integer, input_fraction, input_exponent_sign, input_exponent},
        maximum
      ) do
    sign == input_sign and fraction == input_fraction and
      exponent_sign == input_exponent_sign and exponent == input_exponent and
      length(kept) == kept_length(length(integer), maximum) and
      dropped?(integer, kept, length(integer) - length(kept))
  end

  def kept_length(length, 0) do
    length
  end

  def kept_length(length, maximum) do
    min(length, maximum)
  end

  def dropped?(integer, kept, 0) do
    integer == kept
  end

  def dropped?([_digit | integer], kept, count) when count > 0 do
    dropped?(integer, kept, count - 1)
  end

  def dropped?(_integer, _kept, _count) do
    false
  end

  def counted?(0, count) do
    count == 1
  end

  def counted?(number, count) do
    count >= 1 and ten_to(count - 1) <= number and number < ten_to(count)
  end

  def magnitude?(0, _exp, count) do
    count == 1
  end

  def magnitude?(coef, exp, count) when exp >= 0 do
    scaled?(coef * ten_to(exp), 0, count)
  end

  def magnitude?(coef, exp, count) do
    scaled?(coef, -exp, count)
  end

  def scaled?(value, down, 0) do
    value < ten_to(down)
  end

  def scaled?(value, down, count) do
    count >= 1 and ten_to(count - 1 + down) <= value and value < ten_to(count + down)
  end

  def without_zeros(coef) when coef > 0 and rem(coef, 10) == 0 do
    without_zeros(div(coef, 10))
  end

  def without_zeros(coef) do
    coef
  end

  def below_point(_coef, exp) when exp >= 0 do
    0
  end

  def below_point(coef, exp) do
    rem(coef, ten_to(-exp))
  end

  def reduced?(coef, exp) do
    (coef == 0 and exp == 0) or (coef > 0 and rem(coef, 10) != 0)
  end

  def fraction_bounded?({integer, fraction, _sign}, coef, exp, minimum, maximum) do
    padded = Digits.pad_fraction(fraction, minimum, 0)
    places = length(padded)

    places >= minimum and places <= maximum and (places == minimum or last_nonzero?(padded)) and
      undigits(integer ++ padded, 0) == coef * ten_to(places + exp)
  end

  def undigits([], value) do
    value
  end

  def undigits([digit | digits], value) do
    undigits(digits, value * 10 + digit)
  end

  def last_nonzero?([digit]) do
    digit != 0
  end

  def last_nonzero?([_digit | digits]) do
    last_nonzero?(digits)
  end

  def last_nonzero?([]) do
    false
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

  # The characters of a number read back: the integer part runs to the
  # first decimal or exponent symbol, the fraction part from a decimal
  # symbol to the exponent symbol, and the exponent part is what is left.
  def assembled?(
        characters,
        {integer, fraction, exponent_sign, exponent},
        {first, rest, minimum, size},
        exponent_format
      ) do
    {integer_part, after_integer} = integer_run(characters)
    {fraction_part, exponent_part} = fraction_run(after_integer)

    integer_shown?(integer_part, integer, first, rest, minimum) and
      fraction_shown?(fraction_part, fraction, size) and
      exponent_shown?(exponent_part, exponent_sign, exponent, exponent_format)
  end

  def integer_run([:decimal | _characters] = characters) do
    {[], characters}
  end

  def integer_run([:exponent | _characters] = characters) do
    {[], characters}
  end

  def integer_run([character | characters]) do
    {run, left} = integer_run(characters)
    {[character | run], left}
  end

  def integer_run(characters) do
    {[], characters}
  end

  def fraction_run([:decimal | characters]) do
    exponent_run(characters)
  end

  def fraction_run(characters) do
    {:none, characters}
  end

  def exponent_run([:exponent | _characters] = characters) do
    {[], characters}
  end

  def exponent_run([character | characters]) do
    {run, left} = exponent_run(characters)
    {[character | run], left}
  end

  def exponent_run(characters) do
    {[], characters}
  end

  def integer_shown?(part, [], _first, _rest, _minimum) do
    part == [?0]
  end

  def integer_shown?(part, integer, first, rest, minimum) do
    integer_grouped?(part, integer, first, rest, minimum)
  end

  def fraction_shown?(:none, [], _size) do
    true
  end

  def fraction_shown?(:none, _fraction, _size) do
    false
  end

  def fraction_shown?(_part, [], _size) do
    false
  end

  def fraction_shown?(part, fraction, size) do
    fraction_grouped?(part, fraction, size)
  end

  def exponent_shown?(part, _exponent_sign, _exponent, nil) do
    part == []
  end

  def exponent_shown?(
        [separator | part],
        exponent_sign,
        exponent,
        {width, separator, minus, plus}
      ) do
    padded_exponent?(unsigned(part, exponent_sign, minus, plus), exponent, width)
  end

  def exponent_shown?(_part, _exponent_sign, _exponent, _exponent_format) do
    false
  end

  # The exponent digits after the sign the exponent calls for: `minus` for
  # a negative exponent, otherwise `plus` unless there is none.
  def unsigned(part, exponent_sign, minus, _plus) when exponent_sign < 0 do
    without_sign(part, minus)
  end

  def unsigned(digits, _exponent_sign, _minus, plus) when is_nil(plus) do
    {:ok, digits}
  end

  def unsigned(part, _exponent_sign, _minus, plus) do
    without_sign(part, plus)
  end

  def without_sign([sign | digits], sign) do
    {:ok, digits}
  end

  def without_sign(_part, _sign) do
    :error
  end

  def padded_exponent?({:ok, padded}, exponent, width) do
    length(padded) == max(width, length(exponent)) and
      zero_padded?(padded, exponent, length(padded) - length(exponent))
  end

  def padded_exponent?(:error, _exponent, _width) do
    false
  end

  def exponent_format(false, _width, _signed) do
    nil
  end

  def exponent_format(true, width, false) do
    {width, :exponent, :minus, nil}
  end

  def exponent_format(true, width, true) do
    {width, :exponent, :minus, :plus}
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
