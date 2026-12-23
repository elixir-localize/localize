defmodule Localize.Utils.DecimalLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # `Localize.Utils.Decimal.round/3` keeps `places` decimal places of a
  # finite `Decimal` with integer arithmetic. The value `coef * 10^exp`,
  # scaled to the kept place, is `coef * 10^(exp + places)`; when that is
  # not whole, the rounded coefficient is its floor or its ceiling, and the
  # mode chooses between them by the discarded fraction, its sign and, for
  # `:half_even`, the parity of the floor. `away?/5` defines each mode on
  # the discarded amount and its scale, as the rounding table law in
  # `math_laws_test.exs` does for digit lists.
  laws "round" do
    postlude [
      "decimal_round_lemmas",
      "decimal_fraction_lemmas",
      "digit_tuple_lemmas",
      "priority_lemmas",
      "resolution_lemmas",
      "written_lemmas"
    ]

    cutoff &Decimal.new/2
    # `Math.fraction_digits/5` splits and pads with `Digits.to_tuple/1` and
    # `Digits.pad_fraction/3`; a float reaches the rest of `Digits`.
    cutoff &Localize.Utils.Digits.to_digits/1
    cutoff &Localize.Utils.Digits.to_number/2
    cutoff &:lists.duplicate/2
    cutoff List
    cutoff &Decimal.from_float/1
    cutoff &Decimal.compare/2
    cutoff &Decimal.to_integer/1
    cutoff &Localize.Utils.Decimal.to_float/1
    # Reached only for a currency code, and for input that is refused.
    cutoff &Localize.Currency.currency_for_code/2
    cutoff &Localize.InvalidValueError.exception/1
    cutoff &Localize.Utils.Helpers.invalid_options/1

    termination_suffix &Localize.Utils.Decimal.round/3, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.digit_count/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Math.round_significant/3, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Digits.split_digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Digits.zeros/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.undigits/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.last_nonzero?/1, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Digits.characters/1, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Digits.drop_leading/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.uncharacters/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.digits?/1, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Number.Format.Rounding.zeros?/1, ~LEAN"partial_fixpoint"

    law round_chooses_neighbour(sign, coef, exp, places, mode),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and
          is_integer(places) and exp + places <= 6178 and mode?(mode),
      ensures:
        rounded?(
          Localize.Utils.Decimal.round(Decimal.new(sign, coef, exp), places, mode),
          sign,
          coef,
          exp,
          places,
          mode
        ),
      proof: ~LEAN"""
      simp only [«round_chooses_neighbour:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_places⟩, padded⟩,
        moded⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
      obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
      obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
      obtain ⟨p, rfl⟩ : ∃ p, places = .integer p := by
        cases places <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_places ⊢
      have hs : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · by_cases minus : s = -1
          · exact Or.inr minus
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
      simp [Erlang.erlang.«>=/2»] at nonneg
      have positive_coef : 0 ≤ c := by
        rcases Int.lt_or_le c 0 with lt | le
        · exact absurd (Int.compare_eq_lt.mpr lt) nonneg
        · exact le
      obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le positive_coef
      simp [Erlang.erlang.«=</2»] at padded
      have bounded : e + p ≤ 6178 := by
        rcases Int.lt_or_le 6178 (e + p) with lt | le
        · exact absurd (Int.compare_eq_gt.mpr lt) padded
        · exact le
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact round_holds s n e p m named hs bounded
      """

    # `Math.round/3` on an integer: unchanged at zero or more places, and
    # otherwise a multiple of the scale with the number's sign whose
    # magnitude is the floor or ceiling `chosen?/5` allows.
    law integer_round_chooses_neighbour(number, places, mode),
      requires: is_integer(number) and is_integer(places) and mode?(mode),
      ensures:
        integer_rounded?(Localize.Utils.Math.round(number, places, mode), number, places, mode),
      proof: ~LEAN"""
      simp only [«integer_round_chooses_neighbour:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
        at requires
      obtain ⟨⟨integer_number, integer_places⟩, moded⟩ := requires
      obtain ⟨z, rfl⟩ : ∃ z, number = .integer z := by
        cases number <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_number ⊢
      obtain ⟨p, rfl⟩ : ∃ p, places = .integer p := by
        cases places <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_places ⊢
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact integer_round_holds z p m named
      """

    # `Math.round_significant/3` on a `Decimal`: the result is reduced (no
    # trailing zero in its coefficient), and scaled to the place that keeps
    # `significant` digits of the coefficient it is the neighbour the mode
    # chooses, by `chosen?/5`. The width it rounds at is checked to be the
    # coefficient's true number of digits.
    law significant_chooses_neighbour(sign, coef, exp, significant, mode),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(significant) and significant >= 1 and
          significant <= 6178 and mode?(mode),
      ensures:
        significant?(
          Localize.Utils.Math.round_significant(Decimal.new(sign, coef, exp), significant, mode),
          sign,
          coef,
          exp,
          significant,
          mode
        ),
      proof: ~LEAN"""
      simp only [«significant_chooses_neighbour:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
        at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_significant⟩, least⟩,
        most⟩, moded⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
      obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
      obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
      obtain ⟨n, rfl⟩ : ∃ n, significant = .integer n := by
        cases significant <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_significant ⊢
      have hs : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · by_cases minus : s = -1
          · exact Or.inr minus
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
      simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg least most
      obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact significant_holds s k e n m least most named hs
      """

    # `Math.round_significant/3` on an integer rounds it, by the integer law
    # above, at the place that keeps `significant` of its digits. The width is
    # checked to be the number of digits of its magnitude.
    law integer_significant_chooses_neighbour(number, significant, mode),
      requires:
        is_integer(number) and is_integer(significant) and significant >= 1 and mode?(mode),
      ensures:
        integer_significant?(
          Localize.Utils.Math.round_significant(number, significant, mode),
          number,
          significant,
          mode
        ),
      proof: ~LEAN"""
      simp only [«integer_significant_chooses_neighbour:requires/3», Lynx.Term.true,
        Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨integer_number, integer_significant⟩, least⟩, moded⟩ := requires
      obtain ⟨z, rfl⟩ : ∃ z, number = .integer z := by
        cases number <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_number ⊢
      obtain ⟨n, rfl⟩ : ∃ n, significant = .integer n := by
        cases significant <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_significant ⊢
      simp [Erlang.erlang.«>=/2», isGE_decide] at least
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact integer_significant_holds z n m least named
      """

    # ECMA-402 `roundingPriority`. `priority_digits/6` defaults the bounds not
    # given as `SetNumberFormatDigitOptions` does, written out in
    # `fraction_bounds/2`, `minimum_significant/1` and `maximum_significant/1`,
    # and takes the fraction digits exactly when `FormatNumericToString` does:
    # under `:more_precision` when `ToRawFixed`'s rounding magnitude
    # (`-maximum`) is less than `ToRawPrecision`'s, and under
    # `:less_precision` when it is not. `ToRawPrecision`'s is that of the value
    # rounded to the maximum significant digits, by `precision_magnitude/2`.
    law priority_chooses_bounds(
          sign,
          coef,
          exp,
          priority,
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          default_min,
          default_max,
          mode
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            is_integer(exp) and (priority == :more_precision or priority == :less_precision) and
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 100) and
            bound?(max_fd, 0, 100) and bound?(both_fd, 0, 100) and is_integer(default_min) and
            is_integer(default_max) and 0 <= default_min and default_min <= default_max and
            mode?(mode),
        ensures:
          priority_chosen?(
            Localize.Number.Format.Rounding.priority_digits(
              priority,
              {min_sd, max_sd},
              {min_fd, max_fd, both_fd},
              {default_min, default_max},
              Decimal.new(sign, coef, exp),
              mode
            ),
            Localize.Utils.Math.round_significant(
              Decimal.new(sign, coef, exp),
              maximum_significant({min_sd, max_sd}),
              mode
            ),
            priority,
            {min_sd, max_sd},
            {min_fd, max_fd, both_fd},
            {default_min, default_max}
          ),
        proof: ~LEAN"""
        simp only [«priority_chooses_bounds:requires/12», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
          at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, prioritised⟩,
          least_significant⟩, most_significant⟩, least_fraction⟩, most_fraction⟩, both_fraction⟩,
          integer_low⟩, integer_high⟩, low_nonneg⟩, ordered⟩, moded⟩ := requires
        obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
          cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
        obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
          cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
        obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
          cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
        obtain ⟨l, rfl⟩ : ∃ l, default_min = .integer l := by
          cases default_min <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_low ⊢
        obtain ⟨u, rfl⟩ : ∃ u, default_max = .integer u := by
          cases default_max <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_high ⊢
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        obtain ⟨p, rfl, hp⟩ := priority_of priority prioritised
        simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg low_nonneg ordered
        obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
        obtain ⟨a, rfl, _⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, _⟩ := bound_opt _ 0 100 least_fraction
        obtain ⟨g, rfl, _⟩ := bound_opt _ 0 100 most_fraction
        obtain ⟨h, rfl, _⟩ := bound_opt _ 0 100 both_fraction
        exact priority_holds s k e p hp a b f g h l u m named hs hb
        """

    # The same for an integer, whose rounding magnitude is that of the integer
    # it rounds to.
    law integer_priority_chosen(
          number,
          priority,
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          default_min,
          default_max,
          mode
        ),
        requires:
          is_integer(number) and (priority == :more_precision or priority == :less_precision) and
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 100) and
            bound?(max_fd, 0, 100) and bound?(both_fd, 0, 100) and is_integer(default_min) and
            is_integer(default_max) and 0 <= default_min and default_min <= default_max and
            mode?(mode),
        ensures:
          priority_chosen?(
            Localize.Number.Format.Rounding.priority_digits(
              priority,
              {min_sd, max_sd},
              {min_fd, max_fd, both_fd},
              {default_min, default_max},
              number,
              mode
            ),
            rounded_magnitude(number, {min_sd, max_sd}, mode),
            priority,
            {min_sd, max_sd},
            {min_fd, max_fd, both_fd},
            {default_min, default_max}
          ),
        proof: ~LEAN"""
        simp only [«integer_priority_chosen:requires/10», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
          at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_number, prioritised⟩, least_significant⟩, most_significant⟩,
          least_fraction⟩, most_fraction⟩, both_fraction⟩, integer_low⟩, integer_high⟩, -⟩, -⟩, moded⟩ := requires
        obtain ⟨n, rfl⟩ := integer_of _ integer_number
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨u, rfl⟩ := integer_of _ integer_high
        obtain ⟨p, rfl, hp⟩ := priority_of priority prioritised
        obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
        obtain ⟨a, rfl, -⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, -⟩ := bound_opt _ 0 100 least_fraction
        obtain ⟨g, rfl, -⟩ := bound_opt _ 0 100 most_fraction
        obtain ⟨h, rfl, -⟩ := bound_opt _ 0 100 both_fraction
        exact integer_priority_holds n p hp a b f g h l u m named hb
        """

    # `round_to_increment/3`: at the smaller of the two exponents the value
    # and the increment are integers, and the result's coefficient is a
    # multiple of the increment whose quotient is the one the mode chooses
    # of the two around the value, by `multiple?/5`.
    law increment_chooses_multiple(sign, coef, exp, step_coef, step_exp, mode),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(step_coef) and step_coef >= 1 and is_integer(step_exp) and
          mode?(mode),
      ensures:
        increment_rounded?(
          Localize.Utils.Decimal.round_to_increment(
            Decimal.new(sign, coef, exp),
            Decimal.new(1, step_coef, step_exp),
            mode
          ),
          sign,
          coef,
          exp,
          step_coef,
          step_exp,
          mode
        ),
      proof: ~LEAN"""
      simp only [«increment_chooses_multiple:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
        at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_step⟩, positive⟩,
        integer_step_exp⟩, moded⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
      obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
      obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
      obtain ⟨d, rfl⟩ : ∃ d, step_coef = .integer d := by
        cases step_coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_step ⊢
      obtain ⟨f, rfl⟩ : ∃ f, step_exp = .integer f := by
        cases step_exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_step_exp ⊢
      have hs : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · by_cases minus : s = -1
          · exact Or.inr minus
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
      simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg positive
      obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact increment_holds s k e d f m positive named hs
      """

    # What the formatter does before it splits the digits: rounded to
    # `places` and reduced, a `Decimal` has no trailing zero in its
    # coefficient (or is zero with exponent 0) and at most `places` decimal
    # places, which is what `fraction_digits_bounded/4` in
    # `digits_laws_test.exs` requires.
    law round_then_reduce_bounded(sign, coef, exp, places, mode),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(places) and places >= 0 and exp + places <= 6178 and
          mode?(mode),
      ensures:
        reduced_within?(
          Localize.Utils.Decimal.reduce(
            Localize.Utils.Decimal.round(Decimal.new(sign, coef, exp), places, mode)
          ),
          places
        ),
      proof: ~LEAN"""
      simp only [«round_then_reduce_bounded:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
        at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_places⟩,
        unsigned⟩, padded⟩, moded⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
      obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
      obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
      obtain ⟨p, rfl⟩ : ∃ p, places = .integer p := by
        cases places <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_places ⊢
      have hs : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · by_cases minus : s = -1
          · exact Or.inr minus
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
      simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg unsigned padded
      obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact round_reduce_holds s n e p m named hs padded unsigned
      """

    # The formatter's fraction digit step, `Math.fraction_digits/5` on a
    # `Decimal`: at most `maximum` fraction digits, at least `minimum`
    # unless an integer's are stripped (and with `strip` an integer has
    # none), ending in a zero only to make up the minimum, and the digits,
    # followed by zeros to `maximum` places, spell the coefficient
    # `round/3` gives at `maximum` places.
    law fraction_digits_rounded(sign, coef, exp, minimum, maximum, mode, strip),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(minimum) and minimum >= 0 and is_integer(maximum) and
          minimum <= maximum and exp + maximum <= 6178 and mode?(mode) and is_boolean(strip),
      ensures:
        fraction_padded?(
          Localize.Utils.Math.fraction_digits(
            Decimal.new(sign, coef, exp),
            maximum,
            minimum,
            mode,
            strip
          ),
          Localize.Utils.Decimal.round(Decimal.new(sign, coef, exp), maximum, mode),
          minimum,
          maximum,
          strip
        ),
      proof: ~LEAN"""
      simp only [«fraction_digits_rounded:requires/7», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
        at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_minimum⟩,
        unsigned⟩, integer_maximum⟩, ordered⟩, padded⟩, moded⟩, boolean⟩ := requires
      obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
      obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
      obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
      obtain ⟨m, rfl⟩ : ∃ m, minimum = .integer m := by
        cases minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_minimum ⊢
      obtain ⟨x, rfl⟩ : ∃ x, maximum = .integer x := by
        cases maximum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_maximum ⊢
      have hs : s = 1 ∨ s = -1 := by
        by_cases one : s = 1
        · exact Or.inl one
        · by_cases minus : s = -1
          · exact Or.inr minus
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
      simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide,
        isLE_decide] at nonneg unsigned ordered padded
      obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
      obtain ⟨mo, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      obtain ⟨b, rfl⟩ := boolean_of strip (by simpa [Lynx.Term.true] using boolean)
      exact fraction_digits_holds s n e m x mo b named hs padded unsigned ordered
      """

    # The decimal formatter's digit pipeline from the fraction step on:
    # `Math.fraction_digits/5`, `Digits.output_tuple/1`,
    # `Digits.pad_integer/2` and `Digits.truncate_integer/2`, in the order
    # `Localize.Number.Formatter.Decimal` applies them.
    # The tuple reads back as the coefficient `round/3` gives at `maximum`
    # places, kept to its last `integer_maximum` integer digits when that
    # is not zero: the fraction as `fraction_digits_rounded/7` has it, at
    # least `integer_minimum` integer digits and at most
    # `integer_maximum`, every one a digit, and the exponent with its
    # sign.
    law digit_tuple_rounded(
          sign,
          coef,
          exp,
          minimum,
          maximum,
          mode,
          strip,
          exponent,
          integer_minimum,
          integer_maximum
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            is_integer(exp) and is_integer(minimum) and minimum >= 0 and is_integer(maximum) and
            minimum <= maximum and exp + maximum <= 6178 and mode?(mode) and is_boolean(strip) and
            is_integer(exponent) and is_integer(integer_minimum) and integer_minimum >= 0 and
            is_integer(integer_maximum) and integer_maximum >= 0 and
            (integer_maximum == 0 or integer_minimum <= integer_maximum),
        ensures:
          digit_tuple?(
            Localize.Utils.Digits.truncate_integer(
              Localize.Utils.Digits.pad_integer(
                Localize.Utils.Digits.output_tuple(
                  {Localize.Utils.Math.fraction_digits(
                     Decimal.new(sign, coef, exp),
                     maximum,
                     minimum,
                     mode,
                     strip
                   ), exponent}
                ),
                integer_minimum
              ),
              integer_maximum
            ),
            sign,
            Localize.Utils.Decimal.round(Decimal.new(sign, coef, exp), maximum, mode),
            minimum,
            maximum,
            strip,
            exponent,
            {integer_minimum, integer_maximum}
          ),
        proof: ~LEAN"""
        simp only [«digit_tuple_rounded:requires/10», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
          at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩,
          minimum_integer⟩, unsigned⟩, maximum_integer⟩, ordered⟩, padded⟩, moded⟩, boolean⟩,
          integer_exponent⟩, integer_imin⟩, imin_nonneg⟩, integer_imax⟩, imax_nonneg⟩, bounded⟩ := requires
        obtain ⟨s, rfl⟩ : ∃ s, sign = .integer s := by
          cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_sign ⊢
        obtain ⟨c, rfl⟩ : ∃ c, coef = .integer c := by
          cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_coef ⊢
        obtain ⟨e, rfl⟩ : ∃ e, exp = .integer e := by
          cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exp ⊢
        obtain ⟨m, rfl⟩ : ∃ m, minimum = .integer m := by
          cases minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at minimum_integer ⊢
        obtain ⟨x, rfl⟩ : ∃ x, maximum = .integer x := by
          cases maximum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at maximum_integer ⊢
        obtain ⟨k, rfl⟩ : ∃ k, exponent = .integer k := by
          cases exponent <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_exponent ⊢
        obtain ⟨i, rfl⟩ : ∃ i, integer_minimum = .integer i := by
          cases integer_minimum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_imin ⊢
        obtain ⟨j, rfl⟩ : ∃ j, integer_maximum = .integer j := by
          cases integer_maximum <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer_imax ⊢
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide,
          isLE_decide] at nonneg unsigned ordered padded imin_nonneg imax_nonneg
        have hle : j = 0 ∨ i ≤ j := by
          by_cases zero : j = 0
          · exact Or.inl zero
          · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», Erlang.erlang.«=</2», isLE_decide, zero]
              at bounded
            exact Or.inr bounded
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨mo, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
        obtain ⟨b, rfl⟩ := boolean_of strip (by simpa [Lynx.Term.true] using boolean)
        exact digit_tuple_holds s n e m x mo b k i j named hs padded unsigned ordered imin_nonneg
          imax_nonneg hle
        """

    # `Localize.Currency.rounding_terms/2` for any currency, a custom one
    # included: the fraction digits and the increment, in units of the last
    # digit, that `:currency_digits` chooses, by `chosen_terms/2`.
    law currency_terms_chosen(currency, choice),
      requires: currency?(currency) and currency_choice?(choice),
      ensures:
        Localize.Currency.rounding_terms(currency, currency_digits: choice) ==
          {:ok, chosen_terms(currency, choice)},
      proof: ~LEAN"""
      simp only [«currency_terms_chosen:requires/2»] at requires
      obtain ⟨is_currency, is_choice⟩ := andAlso_true requires
      exact currency_terms_hold currency choice is_currency is_choice
      """

    # What the formatter rounds with when no `:rounding_priority` compares
    # the digits: `Rounding.currency_fraction/2`, which `Options` applies,
    # then `Rounding.parameters/4`. `terms` are those of the currency, or
    # `nil`, and `currency_digits?` is whether they are the format's default
    # digits too, as they are for a currency format. The specification is
    # `resolved?/4`; the number is not read.
    law options_resolved(
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          nearest,
          mode,
          priority,
          digits,
          units,
          currency_digits?,
          pattern_min_sd,
          pattern_max_sd,
          default_min,
          default_max,
          pattern_increment,
          number
        ),
        requires:
          count?(min_sd) and count?(max_sd) and count?(min_fd) and count?(max_fd) and
            count?(both_fd) and (is_nil(mode) or mode?(mode)) and priority in [nil, :auto] and
            terms?(digits, units) and is_boolean(currency_digits?) and
            is_integer(pattern_min_sd) and is_integer(pattern_max_sd) and
            pattern_max_sd >= pattern_min_sd and pattern_min_sd >= 0 and
            (pattern_max_sd == 0 or not currency_digits?) and is_integer(default_min) and
            is_integer(default_max) and default_min <= default_max,
        ensures:
          resolved?(
            resolve(
              rounding_options({min_sd, max_sd}, nearest, mode, priority),
              {min_fd, max_fd, both_fd},
              {{pattern_min_sd, pattern_max_sd}, {default_min, default_max}, pattern_increment},
              {terms(digits, units), currency_digits?},
              number
            ),
            rounding_options({min_sd, max_sd}, nearest, mode, priority),
            {min_fd, max_fd, both_fd},
            {{pattern_min_sd, pattern_max_sd}, {default_min, default_max}, pattern_increment},
            {terms(digits, units), currency_digits?}
          ),
        proof: ~LEAN"""
        simp only [«options_resolved:requires/17», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨least_significant, most_significant⟩, least_fraction⟩, most_fraction⟩,
          both_fraction⟩, moded⟩, prioritised⟩, termed⟩, flagged⟩, integer_least⟩, integer_most⟩, ordered⟩,
          nonneg⟩, separate⟩, integer_low⟩, integer_high⟩, _⟩ := requires
        obtain ⟨a, rfl⟩ := count_of _ least_significant
        obtain ⟨b, rfl⟩ := count_of _ most_significant
        obtain ⟨f, rfl⟩ := count_of _ least_fraction
        obtain ⟨g, rfl⟩ := count_of _ most_fraction
        obtain ⟨h, rfl⟩ := count_of _ both_fraction
        obtain ⟨t, terms_eq, terms_in⟩ := terms_of _ _ termed
        obtain ⟨c, rfl⟩ := flag_of _ flagged
        obtain ⟨p, rfl⟩ := integer_of _ integer_least
        obtain ⟨q, rfl⟩ := integer_of _ integer_most
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨u, rfl⟩ := integer_of _ integer_high
        simp [Erlang.erlang.«>=/2», isGE_decide] at ordered nonneg
        have hp : priority = .atom "nil" ∨ priority = .atom "auto" := by
          cases priority <;> simp [Lynx.Term.isMember] at prioritised ⊢
          exact Classical.or_iff_not_imp_left.mpr prioritised
        have hc : q = 0 ∨ c = false := by
          cases c
          · exact Or.inr rfl
          · left
            by_cases zero : q = 0
            · exact zero
            · simp [flagT, Erlang.erlang.«==/2», Erlang.erlang.«not/1», Lynx.Except.orElse, zero] at separate
        exact options_hold a b f g h t c nearest mode priority digits units p q l u pattern_increment number
          terms_eq (fun d n e => (terms_in d n e).2) hp nonneg ordered hc
        """

    # The same under `:more_precision` and `:less_precision`: the digits are
    # those `priority_chosen?/6` specifies for the bounds as the caller gave
    # them: for the fraction digits not given, the currency's digits or else
    # the pattern's, and for no significant digits given, the pattern's.
    law priority_resolved(
          sign,
          coef,
          exp,
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          nearest,
          mode,
          priority,
          digits,
          units,
          currency_digits?,
          pattern_min_sd,
          pattern_max_sd,
          default_min,
          default_max,
          pattern_increment
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            is_integer(exp) and (priority == :more_precision or priority == :less_precision) and
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 100) and
            bound?(max_fd, 0, 100) and bound?(both_fd, 0, 100) and
            (is_nil(mode) or mode?(mode)) and terms?(digits, units) and
            is_boolean(currency_digits?) and pattern_significant?(pattern_min_sd, pattern_max_sd) and
            is_integer(default_min) and
            is_integer(default_max) and 0 <= default_min and default_min <= default_max,
        ensures:
          priority_resolved?(
            resolve(
              rounding_options({min_sd, max_sd}, nearest, mode, priority),
              {min_fd, max_fd, both_fd},
              {{pattern_min_sd, pattern_max_sd}, {default_min, default_max}, pattern_increment},
              {terms(digits, units), currency_digits?},
              Decimal.new(sign, coef, exp)
            ),
            Localize.Utils.Math.round_significant(
              Decimal.new(sign, coef, exp),
              maximum_significant(
                significant_given({min_sd, max_sd}, {pattern_min_sd, pattern_max_sd})
              ),
              mode_or_default(mode)
            ),
            rounding_options({min_sd, max_sd}, nearest, mode, priority),
            {min_fd, max_fd, both_fd},
            {{pattern_min_sd, pattern_max_sd}, {default_min, default_max}, pattern_increment},
            {terms(digits, units), currency_digits?}
          ),
        proof: ~LEAN"""
        simp only [«priority_resolved:requires/19», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, prioritised⟩,
          least_significant⟩, most_significant⟩, least_fraction⟩, most_fraction⟩, both_fraction⟩, moded⟩,
          termed⟩, flagged⟩, patterned⟩, integer_low⟩, integer_high⟩, low_nonneg⟩, ordered⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨n, rfl⟩ := integer_of _ integer_coef
        obtain ⟨x, rfl⟩ := integer_of _ integer_exp
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨u, rfl⟩ := integer_of _ integer_high
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg low_nonneg ordered
        obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨name, rfl, named⟩ := priority_of priority prioritised
        obtain ⟨m, mode_eq, seven⟩ := mode_or_nil mode moded
        obtain ⟨a, rfl, _⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, _⟩ := bound_opt _ 0 100 least_fraction
        obtain ⟨g, rfl, _⟩ := bound_opt _ 0 100 most_fraction
        obtain ⟨h, rfl, _⟩ := bound_opt _ 0 100 both_fraction
        obtain ⟨t, terms_eq, terms_in⟩ := terms_of _ _ termed
        obtain ⟨c, rfl⟩ := flag_of _ flagged
        obtain ⟨p, q, rfl, rfl, hq⟩ := pattern_of _ _ patterned
        exact priority_resolved_holds s k x a b f g h t c nearest mode digits units name m p q l u
          pattern_increment hs terms_eq terms_in named mode_eq seven hb hq
        """

    # The same for an integer.
    law integer_priority_resolved(
          number,
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          nearest,
          mode,
          priority,
          digits,
          units,
          currency_digits?,
          pattern_min_sd,
          pattern_max_sd,
          default_min,
          default_max,
          pattern_increment
        ),
        requires:
          is_integer(number) and (priority == :more_precision or priority == :less_precision) and
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 100) and
            bound?(max_fd, 0, 100) and bound?(both_fd, 0, 100) and
            (is_nil(mode) or mode?(mode)) and terms?(digits, units) and
            is_boolean(currency_digits?) and pattern_significant?(pattern_min_sd, pattern_max_sd) and
            is_integer(default_min) and
            is_integer(default_max) and 0 <= default_min and default_min <= default_max,
        ensures:
          priority_resolved?(
            resolve(
              rounding_options({min_sd, max_sd}, nearest, mode, priority),
              {min_fd, max_fd, both_fd},
              {{pattern_min_sd, pattern_max_sd}, {default_min, default_max}, pattern_increment},
              {terms(digits, units), currency_digits?},
              number
            ),
            rounded_magnitude(
              number,
              significant_given({min_sd, max_sd}, {pattern_min_sd, pattern_max_sd}),
              mode_or_default(mode)
            ),
            rounding_options({min_sd, max_sd}, nearest, mode, priority),
            {min_fd, max_fd, both_fd},
            {{pattern_min_sd, pattern_max_sd}, {default_min, default_max}, pattern_increment},
            {terms(digits, units), currency_digits?}
          ),
        proof: ~LEAN"""
        simp only [«integer_priority_resolved:requires/17», Lynx.Term.true, Lynx.Except.andAlso_eq_true]
          at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_number, prioritised⟩, least_significant⟩, most_significant⟩,
          least_fraction⟩, most_fraction⟩, both_fraction⟩, moded⟩, termed⟩, flagged⟩, patterned⟩,
          integer_low⟩, integer_high⟩, -⟩, -⟩ := requires
        obtain ⟨n, rfl⟩ := integer_of _ integer_number
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨u, rfl⟩ := integer_of _ integer_high
        obtain ⟨name, rfl, named⟩ := priority_of priority prioritised
        obtain ⟨m, mode_eq, seven⟩ := mode_or_nil mode moded
        obtain ⟨a, rfl, -⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, -⟩ := bound_opt _ 0 100 least_fraction
        obtain ⟨g, rfl, -⟩ := bound_opt _ 0 100 most_fraction
        obtain ⟨h, rfl, -⟩ := bound_opt _ 0 100 both_fraction
        obtain ⟨t, terms_eq, terms_in⟩ := terms_of _ _ termed
        obtain ⟨c, rfl⟩ := flag_of _ flagged
        obtain ⟨p, q, rfl, rfl, hq⟩ := pattern_of _ _ patterned
        exact integer_priority_resolved_holds n a b f g h t c nearest mode digits units name m p q l u
          pattern_increment terms_eq terms_in named mode_eq seven hb hq
        """

    # The digits the formatter writes for a finite `Decimal` in a pattern
    # with no exponent, from the resolved rounding: `Rounding.written/5`. The
    # specification rounds the number itself, sign and all, by the mode asked
    # for, where the code rounds its magnitude. `significant_rounded?/4` says
    # what the significant digits leave, and `digits_written?/5` what is
    # written of that. A float is read as `Decimal.from_float/1` gives it.
    law number_written(
          sign,
          coef,
          exp,
          multiplier,
          digits,
          units,
          place,
          mode,
          strip,
          integer_minimum,
          integer_maximum
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            is_integer(exp) and is_integer(multiplier) and multiplier >= 1 and
            rounding_digits?(digits) and step?(units, place) and mode?(mode) and
            is_boolean(strip) and integer_bounds?(integer_minimum, integer_maximum) and
            room?(coef * multiplier, exp, digits),
        ensures:
          decimal_written?(
            Localize.Number.Format.Rounding.written(
              Decimal.new(sign, coef, exp),
              multiplier,
              {digits, step(units, place), mode},
              strip,
              {integer_minimum, integer_maximum}
            ),
            {sign, coef * multiplier, exp},
            {digits, {abs(units), place_of(place)}, mode},
            strip,
            {integer_minimum, integer_maximum}
          ),
        proof: ~LEAN"""
        simp only [«number_written:requires/11», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_multiplier⟩, least⟩,
          rounded⟩, stepped⟩, moded⟩, stripped⟩, bounded⟩, roomy⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨c, rfl⟩ := integer_of _ integer_coef
        obtain ⟨e, rfl⟩ := integer_of _ integer_exp
        obtain ⟨k, rfl⟩ := integer_of _ integer_multiplier
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg least
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨m, rfl, seven⟩ := mode_of mode moded
        obtain ⟨b, rfl⟩ := boolean_of strip stripped
        obtain ⟨N, shaped, places⟩ := digits_of digits rounded
        obtain ⟨i, u, p, stepping⟩ := step_of units place stepped
        obtain ⟨x, y, rfl, rfl, hx, hy, hxy⟩ := integer_bounds_of _ _ bounded
        simp only [Erlang.erlang.«*/2», bind, Except.bind] at roomy
        obtain ⟨w, w1, hw, room⟩ := room_of _ e N digits (Int.mul_nonneg (by omega) (by omega)) places roomy
        exact number_written_holds s n e k digits N w x y units place i u p m b seven hs least stepping shaped hw w1 room hx hy hxy
        """

    # The same for an integer, which is rounded as one until an increment
    # needs a `Decimal`.
    law integer_written(
          number,
          multiplier,
          digits,
          units,
          place,
          mode,
          strip,
          integer_minimum,
          integer_maximum
        ),
        requires:
          is_integer(number) and is_integer(multiplier) and multiplier >= 1 and
            rounding_digits?(digits) and step?(units, place) and mode?(mode) and
            is_boolean(strip) and integer_bounds?(integer_minimum, integer_maximum) and
            room?(abs(number) * multiplier, 0, digits),
        ensures:
          integer_written?(
            Localize.Number.Format.Rounding.written(
              number,
              multiplier,
              {digits, step(units, place), mode},
              strip,
              {integer_minimum, integer_maximum}
            ),
            number * multiplier,
            {digits, {abs(units), place_of(place)}, mode},
            strip,
            {integer_minimum, integer_maximum}
          ),
        proof: ~LEAN"""
        simp only [«integer_written:requires/9», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨integer_number, integer_multiplier⟩, least⟩, rounded⟩, stepped⟩, moded⟩, stripped⟩, bounded⟩,
          roomy⟩ := requires
        obtain ⟨z, rfl⟩ := integer_of _ integer_number
        obtain ⟨k, rfl⟩ := integer_of _ integer_multiplier
        simp [Erlang.erlang.«>=/2», isGE_decide] at least
        obtain ⟨m, rfl, seven⟩ := mode_of mode moded
        obtain ⟨b, rfl⟩ := boolean_of strip stripped
        obtain ⟨N, shaped, places⟩ := digits_of digits rounded
        obtain ⟨i, u, p, stepping⟩ := step_of units place stepped
        obtain ⟨x, y, rfl, rfl, hx, hy, hxy⟩ := integer_bounds_of _ _ bounded
        simp only [Erlang.erlang.«abs/1», Erlang.erlang.«*/2», bind, Except.bind] at roomy
        obtain ⟨w, w1, hw, room⟩ := room_of _ 0 N digits (Int.mul_nonneg (by omega) (by omega)) places roomy
        exact integer_written_holds z k digits N w x y units place i u p m b seven least stepping shaped hw w1 room hx hy hxy
        """

    # What the options resolve to is a rounding `number_written/11` and
    # `integer_written/9` take: digits `rounding_digits?/1` accepts, one of
    # the increments given and one of the seven modes. The preconditions are
    # what `Options` validates and a pattern holds. A `nil` exponent is an
    # integer, and `nil` units are no `:round_nearest`.
    law resolved_rounding(
          sign,
          coef,
          exp,
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          nearest_units,
          nearest_place,
          mode,
          priority,
          digits,
          units,
          currency_digits?,
          pattern_min_sd,
          pattern_max_sd,
          default_min,
          default_max,
          pattern_units,
          pattern_place
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            count?(exp) and bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and
            ordered?(min_sd, max_sd) and places_given?(min_fd) and places_given?(max_fd) and
            places_given?(both_fd) and
            (fraction_ignored?(min_sd, max_sd, priority) or
               ordered?(given(min_fd, both_fd), given(max_fd, both_fd))) and
            (is_nil(nearest_units) or step?(nearest_units, nearest_place)) and
            (is_nil(mode) or mode?(mode)) and
            priority in [nil, :auto, :more_precision, :less_precision] and
            terms?(digits, units) and is_boolean(currency_digits?) and
            pattern_digits?(pattern_min_sd, pattern_max_sd) and is_integer(default_min) and
            is_integer(default_max) and 0 <= default_min and default_min <= default_max and
            step?(pattern_units, pattern_place),
        ensures:
          rounding?(
            resolve(
              rounding_options(
                {min_sd, max_sd},
                nearest(nearest_units, nearest_place),
                mode,
                priority
              ),
              {min_fd, max_fd, both_fd},
              {{pattern_min_sd, pattern_max_sd}, {default_min, default_max},
               step(pattern_units, pattern_place)},
              {terms(digits, units), currency_digits?},
              number(sign, coef, exp)
            ),
            increment_given(
              {nearest_units, nearest_place},
              terms(digits, units),
              {pattern_units, pattern_place}
            )
          ),
        proof: ~LEAN"""
        simp only [«resolved_rounding:requires/21», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, counted⟩, least_significant⟩,
          most_significant⟩, significant_order⟩, least_fraction⟩, most_fraction⟩, both_fraction⟩, fraction_order⟩,
          nearest⟩, moded⟩, prioritised⟩, termed⟩, flagged⟩, patterned⟩, integer_low⟩, integer_high⟩, low_nonneg⟩,
          ordered⟩, stepped⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨c, rfl⟩ := integer_of _ integer_coef
        obtain ⟨x, rfl⟩ := count_of _ counted
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨u, rfl⟩ := integer_of _ integer_high
        simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg low_nonneg ordered
        obtain ⟨n, numbered, placed⟩ := number_of s c x hs nonneg
        obtain ⟨a, rfl, ha⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, hf⟩ := given_of _ least_fraction
        obtain ⟨g, rfl, hg⟩ := given_of _ most_fraction
        obtain ⟨h, rfl, hh⟩ := given_of _ both_fraction
        obtain ⟨near, value, valued⟩ := nearest_of _ _ nearest
        obtain ⟨m, mode_eq, seven⟩ := mode_or_nil mode moded
        obtain ⟨t, terms_eq, terms_in⟩ := terms_of _ _ termed
        obtain ⟨k, rfl⟩ := flag_of _ flagged
        obtain ⟨p, q, rfl, rfl, hpq⟩ := pattern_digits_of _ _ patterned
        obtain ⟨i, z, j, stepping⟩ := step_of _ _ stepped
        exact resolved_rounding_holds _ _ _ n numbered placed a b f g h _ _ value valued near mode m mode_eq seven
          priority (priority_cases priority prioritised) digits units t terms_eq terms_in k p q l u hpq low_nonneg
          ordered ha hb (ordered_of a b significant_order) hf hg hh (fraction_order_of a b f g h priority fraction_order)
          _ _ i stepped stepping.given
        """

    # `Localize.Currency.round/3` and the formatter agree: the digits written
    # for an amount in a currency format, with the currency's own fraction
    # digits, are those of the rounded amount, and the rounded amount is
    # written the same. The rounded amount has as many places as the terms
    # chosen give, the amount's sign, and is the multiple of their increment
    # the mode chooses. The pattern's own digits and increment play no part.
    law currency_amount_rounded(
          sign,
          coef,
          exp,
          currency,
          choice,
          mode,
          default_min,
          default_max,
          pattern_increment,
          strip,
          integer_minimum,
          integer_maximum
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            is_integer(exp) and exp >= -6176 and exp <= 6144 and currency?(currency) and
            currency_choice?(choice) and widened?(exp, chosen_terms(currency, choice)) and
            (is_nil(mode) or mode?(mode)) and is_integer(default_min) and
            is_integer(default_max) and is_boolean(strip) and
            integer_bounds?(integer_minimum, integer_maximum),
        ensures:
          amount_agrees?(
            Localize.Currency.round(Decimal.new(sign, coef, exp), currency,
              currency_digits: choice,
              rounding_mode: mode
            ),
            {sign, coef, exp},
            {chosen_terms(currency, choice), mode},
            {{default_min, default_max}, pattern_increment},
            {strip, {integer_minimum, integer_maximum}}
          ),
        proof: ~LEAN"""
        simp only [«currency_amount_rounded:requires/12», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, low⟩, high⟩, is_currency⟩,
          is_choice⟩, wide⟩, moded⟩, integer_low⟩, integer_high⟩, stripped⟩, bounded⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨c, rfl⟩ := integer_of _ integer_coef
        obtain ⟨e, rfl⟩ := integer_of _ integer_exp
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg low high
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨d, u, d0, d1, u1, chosen, terms⟩ := amount_terms currency choice mode is_currency is_choice
        simp [chosen, «widened?/2», Erlang.erlang.«=</2», isLE_decide] at wide
        obtain ⟨m, mode_eq, seven⟩ := amount_mode_of mode moded
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨h, rfl⟩ := integer_of _ integer_high
        obtain ⟨b, rfl⟩ := boolean_of strip stripped
        obtain ⟨x, y, rfl, rfl, hx, hy, hxy⟩ := integer_bounds_of _ _ bounded
        exact amount_agrees currency choice mode pattern_increment s n e d u l h x y m b seven hs u1 d0 low high wide
          mode_eq chosen terms hx hy hxy
        """

    # The same for an integer amount.
    law currency_integer_rounded(
          number,
          currency,
          choice,
          mode,
          default_min,
          default_max,
          pattern_increment,
          strip,
          integer_minimum,
          integer_maximum
        ),
        requires:
          is_integer(number) and currency?(currency) and currency_choice?(choice) and
            (is_nil(mode) or mode?(mode)) and is_integer(default_min) and
            is_integer(default_max) and is_boolean(strip) and
            integer_bounds?(integer_minimum, integer_maximum),
        ensures:
          integer_agrees?(
            Localize.Currency.round(number, currency,
              currency_digits: choice,
              rounding_mode: mode
            ),
            number,
            {chosen_terms(currency, choice), mode},
            {{default_min, default_max}, pattern_increment},
            {strip, {integer_minimum, integer_maximum}}
          ),
        proof: ~LEAN"""
        simp only [«currency_integer_rounded:requires/10», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨integer_number, is_currency⟩, is_choice⟩, moded⟩, integer_low⟩, integer_high⟩, stripped⟩,
          bounded⟩ := requires
        obtain ⟨z, rfl⟩ := integer_of _ integer_number
        obtain ⟨d, u, d0, d1, u1, chosen, terms⟩ := amount_terms currency choice mode is_currency is_choice
        obtain ⟨m, mode_eq, seven⟩ := amount_mode_of mode moded
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨h, rfl⟩ := integer_of _ integer_high
        obtain ⟨b, rfl⟩ := boolean_of strip stripped
        obtain ⟨x, y, rfl, rfl, hx, hy, hxy⟩ := integer_bounds_of _ _ bounded
        exact integer_agrees currency choice mode pattern_increment z d u l h x y m b seven u1 d0 d1 mode_eq chosen
          terms hx hy hxy
        """

    # The sign shown, from whether the number is negative and whether every
    # digit written is zero, for each `:sign_display`.
    law sign_shown(display, negative, zero),
      requires:
        display in [nil, :auto, :always, :never, :except_zero, :negative] and
          is_boolean(negative) and is_boolean(zero),
      ensures:
        Localize.Number.Format.Rounding.sign_pattern(display, negative, zero) ==
          shown_sign(display, negative, zero),
      proof: ~LEAN"""
      simp only [«sign_shown:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨displayed, signed⟩, zeroed⟩ := requires
      obtain ⟨n, rfl⟩ := boolean_of negative signed
      obtain ⟨z, rfl⟩ := boolean_of zero zeroed
      exact sign_shown_holds display n z (by simpa using displayed)
      """
  end

  # The rounding `number_written/11` takes, with the increment given.
  def rounding?({digits, increment, mode}, {units, place}) do
    rounding_digits?(digits) and mode?(mode) and step?(units, place) and
      increment === step(units, place)
  end

  # The caller's increment, or else the currency's, or else the pattern's,
  # as `increment_of/3` specifies it.
  def increment_given({nil, _place}, nil, pattern) do
    pattern
  end

  def increment_given({nil, _place}, {_digits, 1}, _pattern) do
    {0, nil}
  end

  def increment_given({nil, _place}, {digits, units}, _pattern) do
    {units, -digits}
  end

  def increment_given(nearest, _terms, _pattern) do
    nearest
  end

  def nearest(nil, _place) do
    nil
  end

  def nearest(units, place) do
    step(units, place)
  end

  def number(sign, coef, nil) do
    sign * coef
  end

  def number(sign, coef, exp) do
    Decimal.new(sign, coef, exp)
  end

  # Significant digits cause the fraction digits to be ignored, so `Options`
  # does not compare them.
  def fraction_ignored?(min_sd, max_sd, priority) do
    priority in [nil, :auto] and not (is_nil(min_sd) and is_nil(max_sd))
  end

  # A pattern's significant digits: none, or a minimum no more than its
  # maximum.
  def pattern_digits?(0, 0) do
    true
  end

  def pattern_digits?(minimum, maximum) do
    is_integer(minimum) and is_integer(maximum) and 1 <= minimum and minimum <= maximum and
      maximum <= 21
  end

  # The digits of a resolved rounding, as `resolved?/5` and
  # `priority_resolved?/6` specify them: ordered bounds, and with significant
  # digits the fraction digits given, each at least zero.
  def rounding_digits?({:fraction, {minimum, maximum}, _given}) do
    is_integer(minimum) and is_integer(maximum) and 0 <= minimum and minimum <= maximum
  end

  def rounding_digits?({:significant, {minimum, maximum}, {given_minimum, given_maximum, both}}) do
    is_integer(minimum) and is_integer(maximum) and 1 <= minimum and minimum <= maximum and
      maximum <= 6178 and
      given_digits?(given_minimum, given_maximum, both)
  end

  def rounding_digits?(_digits) do
    false
  end

  def given_digits?(minimum, maximum, both) do
    places_given?(minimum) and places_given?(maximum) and places_given?(both) and
      ordered?(given(minimum, both), given(maximum, both))
  end

  def places_given?(places) do
    is_nil(places) or (is_integer(places) and places >= 0)
  end

  def ordered?(minimum, maximum) do
    is_nil(minimum) or is_nil(maximum) or minimum <= maximum
  end

  # An increment a caller, a currency or a pattern gives: an integer with no
  # place, a `Decimal` of either sign with one, or a pattern's 0.0. A float
  # other than zero is read as `Decimal.from_float/1` gives it.
  def step?(units, place) do
    is_integer(units) and
      (is_nil(place) or is_integer(place) or (place == :float and units == 0))
  end

  def step(units, nil) do
    units
  end

  def step(_units, :float) do
    0.0
  end

  def step(units, place) when units < 0 do
    Decimal.new(-1, -units, place)
  end

  def step(units, place) do
    Decimal.new(1, units, place)
  end

  def place_of(place) when is_integer(place) do
    place
  end

  def place_of(_place) do
    0
  end

  # A maximum of zero is none.
  def integer_bounds?(minimum, maximum) do
    is_integer(minimum) and minimum >= 0 and is_integer(maximum) and maximum >= 0 and
      (maximum == 0 or minimum <= maximum)
  end

  # `Localize.Utils.Decimal.round/3` pads no number past 6178 places, so the
  # number is below ten to 6178 less the most digits asked for.
  def room?(coef, exp, digits) do
    exp + Localize.Utils.Decimal.coefficient_digits(coef) + most_places(digits) <= 6178
  end

  def most_places({:fraction, {_minimum, maximum}, _given}) do
    maximum
  end

  def most_places({:significant, {_minimum, significant}, {minimum, maximum, both}}) do
    max(
      significant,
      max(places_or_none(minimum), max(places_or_none(maximum), places_or_none(both)))
    )
  end

  def places_or_none(nil) do
    0
  end

  def places_or_none(places) do
    places
  end

  def decimal_written?(written, {sign, coef, exp}, {digits, step, mode}, strip, integer_digits) do
    value = significant_value(Decimal.new(sign, coef, exp), digits, mode)

    significant_rounded?(value, {sign, coef, exp}, digits, mode) and
      digits_written?(written, value, {digits, step, mode}, strip, integer_digits)
  end

  def integer_written?(written, number, {digits, step, mode}, strip, integer_digits) do
    value = significant_value(number, digits, mode)

    integer_significant_rounded?(value, number, digits, mode) and
      digits_written?(
        written,
        Decimal.new(sign_of(number), abs(value), 0),
        {digits, step, mode},
        strip,
        integer_digits
      )
  end

  def significant_value(number, {:significant, {_minimum, maximum}, _given}, mode) do
    Localize.Utils.Math.round_significant(number, maximum, mode)
  end

  def significant_value(number, _digits, _mode) do
    number
  end

  def significant_rounded?(value, {sign, coef, exp}, {:significant, bounds, _given}, mode) do
    {_minimum, maximum} = bounds
    significant?(value, sign, coef, exp, maximum, mode)
  end

  def significant_rounded?(_value, _number, _digits, _mode) do
    true
  end

  def integer_significant_rounded?(value, number, {:significant, bounds, _given}, mode) do
    {_minimum, maximum} = bounds
    integer_significant?(value, number, maximum, mode)
  end

  def integer_significant_rounded?(_value, _number, _digits, _mode) do
    true
  end

  # What is written of a value rounded to its significant digits: the value
  # is rounded to a multiple of the increment, and that to the maximum
  # fraction digits, and the digits are those of the result, with trailing
  # zeros to the minimum. They are all zero exactly when the result is.
  def digits_written?(written, value, {digits, {units, place}, mode}, strip, integer_digits) do
    %Decimal{sign: sign} = value
    multiple = step_value(value, units, place, mode)
    {minimum, maximum} = written_bounds(digits, multiple, units, place)
    %Decimal{coef: coef, exp: exp} = multiple
    rounded = Localize.Utils.Decimal.round(multiple, maximum, mode)
    {_integer_minimum, integer_maximum} = integer_digits
    magnitude = %{rounded | sign: 1}

    step_rounded?(multiple, value, units, place, mode) and
      rounded?(rounded, sign, coef, exp, maximum, mode) and
      digit_tuple?(written, 1, magnitude, minimum, maximum, strip, 0, integer_digits) and
      Localize.Number.Format.Rounding.zero?(written) ==
        zero_coefficient?(kept(magnitude, maximum, integer_maximum))
  end

  def widened?(exp, {digits, _units}) do
    exp + digits <= 6178
  end

  # A currency amount as `Localize.Currency.round/3` rounds it and as the
  # formatter writes it, in a currency format with no digits given.
  def amount_agrees?({:ok, rounded}, {sign, coef, exp}, {terms, mode}, defaults, shown) do
    rounding = currency_rounding(terms, mode, defaults, Decimal.new(sign, coef, exp))
    written = currency_written(Decimal.new(sign, coef, exp), rounding, shown)

    amount_rounded?(rounded, {sign, coef, exp}, terms, rounding) and
      amount_written?(written, rounded, terms, shown) and
      written === currency_written(rounded, rounding, shown)
  end

  def amount_agrees?(_error, _amount, _choices, _defaults, _shown) do
    false
  end

  def integer_agrees?({:ok, rounded}, number, {terms, mode}, defaults, shown) do
    rounding = currency_rounding(terms, mode, defaults, number)

    amount_rounded?(rounded, {sign_of(number), abs(number), 0}, terms, rounding) and
      amount_written?(currency_written(number, rounding, shown), rounded, terms, shown)
  end

  def integer_agrees?(_error, _number, _choices, _defaults, _shown) do
    false
  end

  def currency_rounding(terms, mode, {defaults, pattern_increment}, number) do
    {nil, nil}
    |> rounding_options(nil, mode, nil)
    |> resolve({nil, nil, nil}, {{0, 0}, defaults, pattern_increment}, {terms, true}, number)
  end

  def currency_written(number, rounding, {strip, integer_digits}) do
    Localize.Number.Format.Rounding.written(number, 1, rounding, strip, integer_digits)
  end

  # `rounded` at the exponent `increment_rounded?/7` gives a multiple.
  def amount_rounded?(
        %Decimal{sign: rounded_sign, coef: rounded, exp: rounded_exp},
        {sign, coef, exp},
        {digits, units},
        {_digits, _increment, mode}
      ) do
    common = min(exp, -digits)
    multiple = Decimal.new(rounded_sign, rounded * ten_to(-digits - common), common)

    rounded_exp == -digits and
      increment_rounded?(multiple, sign, coef, exp, units, -digits, mode)
  end

  def amount_written?(written, rounded, {digits, _units}, {strip, integer_digits}) do
    %Decimal{coef: coef, exp: exp} = rounded
    {_integer_minimum, integer_maximum} = integer_digits
    magnitude = Decimal.new(1, coef, exp)

    digit_tuple?(written, 1, magnitude, digits, digits, strip, 0, integer_digits) and
      Localize.Number.Format.Rounding.zero?(written) ==
        zero_coefficient?(kept(magnitude, digits, integer_maximum))
  end

  def step_value(value, 0, _place, _mode) do
    value
  end

  def step_value(value, units, place, mode) do
    Localize.Utils.Decimal.round_to_increment(value, Decimal.new(1, units, place), mode)
  end

  def step_rounded?(_multiple, _value, 0, _place, _mode) do
    true
  end

  def step_rounded?(multiple, %Decimal{sign: sign, coef: coef, exp: exp}, units, place, mode) do
    increment_rounded?(multiple, sign, coef, exp, units, place, mode)
  end

  # The fraction digits written. Significant digits need those from the first
  # digit's place down, and an increment those it has; the fraction digits
  # given still apply, with these for their defaults.
  def written_bounds({:fraction, bounds, _given}, _multiple, _units, _place) do
    bounds
  end

  def written_bounds({:significant, {minimum, maximum}, given}, multiple, units, place) do
    first = first_place(multiple)
    most = max(maximum - first, step_places(units, place))
    fraction_bounds(given, {held_places(minimum - first), held_places(most)})
  end

  # The digits before the decimal point, zero having one.
  def first_place(%Decimal{coef: 0}) do
    1
  end

  def first_place(%Decimal{coef: coef, exp: exp}) do
    Localize.Utils.Decimal.coefficient_digits(coef) + exp
  end

  def step_places(0, _place) do
    0
  end

  def step_places(_units, place) do
    -place
  end

  def held_places(places) do
    min(max(places, 0), 6176)
  end

  def zero_coefficient?(%Decimal{coef: coef}) do
    coef == 0
  end

  # ECMA-402's `signDisplay`, as the pattern that shows the sign. `:auto`
  # signs a negative zero.
  def shown_sign(:never, _negative, _zero) do
    :positive
  end

  def shown_sign(:always, negative, _zero) do
    either_sign(negative)
  end

  def shown_sign(:except_zero, negative, zero) do
    if zero do
      :positive
    else
      either_sign(negative)
    end
  end

  def shown_sign(:negative, negative, zero) do
    minus_sign(negative and not zero)
  end

  def shown_sign(_auto, negative, _zero) do
    minus_sign(negative)
  end

  def either_sign(negative) do
    if negative do
      :negative
    else
      :positive_plus
    end
  end

  def minus_sign(negative) do
    if negative do
      :negative
    else
      :positive
    end
  end

  # A currency whose fields are in range, whatever its other fields are.
  def currency?(%Localize.Currency{
        digits: digits,
        rounding: rounding,
        cash_digits: cash_digits,
        cash_rounding: cash_rounding,
        iso_digits: iso_digits
      }) do
    places?(digits) and units?(rounding) and places?(cash_digits) and units?(cash_rounding) and
      (is_nil(iso_digits) or places?(iso_digits))
  end

  def currency?(_currency) do
    false
  end

  def places?(digits) do
    is_integer(digits) and digits >= 0 and digits <= 6143
  end

  def units?(units) do
    is_nil(units) or (is_integer(units) and units >= 0)
  end

  def currency_choice?(choice) do
    choice in [nil, :accounting, :cash, :iso] or places?(choice)
  end

  # `:accounting`, the default, takes CLDR's digits and rounding, `:cash` its
  # cash digits and cash rounding, `:iso` the ISO 4217 digits, or CLDR's for
  # a currency with none, and an integer that many digits. Neither of the
  # last two has an increment, which is an increment of one, as a rounding
  # of zero or `nil` is.
  def chosen_terms(%{digits: digits, rounding: rounding}, choice)
      when choice in [nil, :accounting] do
    {digits, increment_units(rounding)}
  end

  def chosen_terms(%{cash_digits: digits, cash_rounding: rounding}, :cash) do
    {digits, increment_units(rounding)}
  end

  def chosen_terms(%{iso_digits: nil, digits: digits}, :iso) do
    {digits, 1}
  end

  def chosen_terms(%{iso_digits: digits}, :iso) do
    {digits, 1}
  end

  def chosen_terms(_currency, digits) do
    {digits, 1}
  end

  def increment_units(rounding) when rounding in [0, nil] do
    1
  end

  def increment_units(rounding) do
    rounding
  end

  def count?(value) do
    is_nil(value) or is_integer(value)
  end

  # No currency, or the digits and the increment of one.
  def terms?(digits, units) do
    is_nil(units) or (is_integer(units) and units >= 1 and is_integer(digits) and digits >= 0)
  end

  def terms(_digits, nil) do
    nil
  end

  def terms(digits, units) do
    {digits, units}
  end

  def rounding_options({min_significant, max_significant}, nearest, mode, priority) do
    %{
      min_significant_digits: min_significant,
      max_significant_digits: max_significant,
      round_nearest: nearest,
      rounding_mode: mode,
      rounding_priority: priority
    }
  end

  # The two stages, as `Options.validate_options/2` and the formatter apply
  # them: the currency's digits fill the fraction bounds held in the
  # options, which `parameters/4` then reads.
  def resolve(options, fraction, pattern, {terms, currency_digits?}, number) do
    {minimum, maximum, both} =
      Localize.Number.Format.Rounding.currency_fraction(
        fraction,
        default_digits(terms, currency_digits?)
      )

    options
    |> Map.put(:min_fractional_digits, minimum)
    |> Map.put(:max_fractional_digits, maximum)
    |> Map.put(:fractional_digits, both)
    |> Localize.Number.Format.Rounding.parameters(pattern, terms, number)
  end

  def default_digits({digits, _units}, true) do
    digits
  end

  def default_digits(_terms, _currency_digits?) do
    nil
  end

  def resolved?(
        {digits, increment, mode},
        options,
        fraction,
        {significant, defaults, pattern_increment},
        {terms, currency_digits?}
      ) do
    mode == mode_or_default(options.rounding_mode) and
      increment == increment_of(options.round_nearest, terms, pattern_increment) and
      digits_resolved?(
        digits,
        {options.min_significant_digits, options.max_significant_digits},
        significant,
        fraction,
        defaults,
        default_digits(terms, currency_digits?)
      )
  end

  # The caller's significant digits are the only ones that apply. With none,
  # the pattern's round and the caller's fraction digits apply to the
  # result. With neither, the fraction digits are ECMA-402's, with the
  # currency's digits for its default ones; the maximum for the mantissa of
  # scientific notation, last, is only one the caller or the currency gives.
  def digits_resolved?(digits, {nil, nil}, {_, 0}, fraction, defaults, nil) do
    {minimum, maximum} = fraction_bounds(fraction, defaults)
    {_minimum, given_maximum, both} = fraction
    fraction_digits?(digits, minimum, maximum, given(given_maximum, both))
  end

  def digits_resolved?(digits, {nil, nil}, {_, 0}, fraction, _defaults, currency) do
    {minimum, maximum} = fraction_bounds(fraction, {currency, currency})
    fraction_digits?(digits, minimum, maximum, maximum)
  end

  def digits_resolved?(digits, {nil, nil}, significant, fraction, _defaults, _currency) do
    digits == {:significant, significant, fraction}
  end

  def digits_resolved?(digits, significant, _pattern, _fraction, _defaults, _currency) do
    digits ==
      {:significant, {minimum_significant(significant), maximum_significant(significant)},
       {nil, nil, nil}}
  end

  def fraction_digits?(
        {:fraction, {minimum, maximum}, {_minimum, given_maximum, both}},
        expected_minimum,
        expected_maximum,
        mantissa_maximum
      ) do
    minimum == expected_minimum and maximum == expected_maximum and
      given(given_maximum, both) == mantissa_maximum
  end

  def fraction_digits?(_digits, _minimum, _maximum, _mantissa_maximum) do
    false
  end

  def priority_resolved?(
        {digits, increment, mode},
        rounded,
        options,
        fraction,
        {significant, defaults, pattern_increment},
        {terms, currency_digits?}
      ) do
    mode == mode_or_default(options.rounding_mode) and
      increment == increment_of(options.round_nearest, terms, pattern_increment) and
      priority_chosen?(
        chosen_bounds(digits),
        rounded,
        options.rounding_priority,
        significant_given(
          {options.min_significant_digits, options.max_significant_digits},
          significant
        ),
        fraction,
        priority_defaults(default_digits(terms, currency_digits?), defaults)
      )
  end

  # The caller's significant digits, or else the pattern's, or else none.
  def significant_given({nil, nil}, {0, 0}) do
    {nil, nil}
  end

  def significant_given({nil, nil}, pattern) do
    pattern
  end

  def significant_given(significant, _pattern) do
    significant
  end

  # A pattern without significant digits has zero of each.
  def pattern_significant?(0, 0) do
    true
  end

  def pattern_significant?(minimum, maximum) do
    is_integer(minimum) and 1 <= minimum and minimum <= 21 and is_integer(maximum) and
      1 <= maximum and maximum <= 21
  end

  # The bound chosen is the only one that applies, to a mantissa as well.
  def chosen_bounds({:significant, {minimum, maximum}, {nil, nil, nil}}) do
    {:significant, minimum, maximum}
  end

  def chosen_bounds({:fraction, {minimum, maximum}, {minimum, maximum, nil}}) do
    {:fraction, minimum, maximum}
  end

  def chosen_bounds(digits) do
    digits
  end

  def priority_defaults(nil, defaults) do
    defaults
  end

  def priority_defaults(currency, _defaults) do
    {currency, currency}
  end

  def mode_or_default(nil) do
    :half_even
  end

  def mode_or_default(mode) do
    mode
  end

  # `:round_nearest`, or else the currency's, or else the pattern's. An
  # increment of one unit of the last digit is none.
  def increment_of(nil, nil, pattern_increment) do
    pattern_increment
  end

  def increment_of(nil, {_digits, 1}, _pattern_increment) do
    0
  end

  def increment_of(nil, {digits, units}, _pattern_increment) do
    Decimal.new(1, units, -digits)
  end

  def increment_of(nearest, _terms, _pattern_increment) do
    nearest
  end

  def digit_tuple?(
        {output_sign, integer_characters, fraction_characters, exponent_sign,
         exponent_characters},
        sign,
        rounded,
        minimum,
        maximum,
        strip,
        exponent,
        {integer_minimum, integer_maximum}
      ) do
    integer = uncharacters(integer_characters)
    fraction = uncharacters(fraction_characters)

    output_sign == sign and digits?(integer) and digits?(fraction) and
      integer_bounded?(length(integer), integer_minimum, integer_maximum) and
      fraction_padded?(
        {integer, fraction, sign},
        kept(rounded, maximum, integer_maximum),
        minimum,
        maximum,
        strip
      ) and
      exponent_sign * undigits(uncharacters(exponent_characters), 0) == exponent
  end

  def integer_bounded?(count, minimum, 0) do
    count >= minimum
  end

  def integer_bounded?(count, minimum, maximum) do
    count >= minimum and count <= maximum
  end

  def kept(rounded, _maximum, 0) do
    rounded
  end

  def kept(%Decimal{coef: coef} = rounded, maximum, integer_maximum) do
    %{rounded | coef: rem(coef, ten_to(integer_maximum + maximum))}
  end

  def uncharacters([]) do
    []
  end

  def uncharacters([character | characters]) do
    [character - ?0 | uncharacters(characters)]
  end

  def digits?([]) do
    true
  end

  def digits?([digit | digits]) do
    is_integer(digit) and digit >= 0 and digit <= 9 and digits?(digits)
  end

  # The magnitude of an integer rounded to the maximum significant digits.
  def rounded_magnitude(number, significant, mode) do
    rounded =
      Localize.Utils.Math.round_significant(number, maximum_significant(significant), mode)

    Decimal.new(1, abs(rounded), 0)
  end

  def priority_chosen?(
        result,
        %Decimal{coef: coef} = rounded,
        priority,
        significant,
        fraction,
        defaults
      )
      when is_integer(coef) do
    {minimum, maximum} = fraction_bounds(fraction, defaults)
    precision = maximum_significant(significant)
    fixed_more_precise = -maximum < precision_magnitude(rounded, precision)

    if fixed_chosen?(priority, fixed_more_precise) do
      width?(coef, Localize.Utils.Decimal.coefficient_digits(coef)) and
        result == {:fraction, minimum, maximum}
    else
      width?(coef, Localize.Utils.Decimal.coefficient_digits(coef)) and
        result == {:significant, minimum_significant(significant), precision}
    end
  end

  def priority_chosen?(_result, _rounded, _priority, _significant, _fraction, _defaults) do
    false
  end

  # `ToRawPrecision`'s rounding magnitude `e - p + 1`, where `10^e` is the
  # power of ten at or below the rounded value, and `e` is 0 for zero.
  def precision_magnitude(%Decimal{coef: 0}, precision) do
    1 - precision
  end

  def precision_magnitude(%Decimal{coef: coef, exp: exp}, precision) do
    Localize.Utils.Decimal.coefficient_digits(coef) - 1 + exp - precision + 1
  end

  def fixed_chosen?(:more_precision, fixed_more_precise) do
    fixed_more_precise
  end

  def fixed_chosen?(:less_precision, fixed_more_precise) do
    not fixed_more_precise
  end

  # `SetNumberFormatDigitOptions`: with neither fraction bound given both
  # take the defaults; with one given, a missing minimum is the lesser of its
  # default and the maximum, and a missing maximum the greater of its default
  # and the minimum. `:fractional_digits` gives both bounds where they are
  # not given themselves.
  def fraction_bounds({minimum, maximum, both}, {default_minimum, default_maximum}) do
    fraction_defaults(
      given(minimum, both),
      given(maximum, both),
      default_minimum,
      default_maximum
    )
  end

  def fraction_defaults(nil, nil, default_minimum, default_maximum) do
    {default_minimum, default_maximum}
  end

  def fraction_defaults(nil, maximum, default_minimum, _default_maximum) do
    if default_minimum < maximum do
      {default_minimum, maximum}
    else
      {maximum, maximum}
    end
  end

  def fraction_defaults(minimum, nil, _default_minimum, default_maximum) do
    if default_maximum < minimum do
      {minimum, minimum}
    else
      {minimum, default_maximum}
    end
  end

  def fraction_defaults(minimum, maximum, _default_minimum, _default_maximum) do
    {minimum, maximum}
  end

  def given(nil, both) do
    both
  end

  def given(value, _both) do
    value
  end

  def minimum_significant({nil, _maximum}) do
    1
  end

  def minimum_significant({minimum, _maximum}) do
    minimum
  end

  def maximum_significant({_minimum, nil}) do
    21
  end

  def maximum_significant({_minimum, maximum}) do
    maximum
  end

  def bound?(value, low, high) do
    is_nil(value) or (is_integer(value) and low <= value and value <= high)
  end

  def increment_rounded?(
        %Decimal{sign: rounded_sign, coef: rounded, exp: rounded_exp},
        sign,
        coef,
        exp,
        step_coef,
        step_exp,
        mode
      ) do
    common = min(exp, step_exp)
    value = coef * ten_to(exp - common)
    step = step_coef * ten_to(step_exp - common)

    rounded_sign == sign and rounded_exp == common and is_integer(rounded) and
      rem(rounded, step) == 0 and multiple?(div(rounded, step), value, step, sign == 1, mode)
  end

  def increment_rounded?(_rounded, _sign, _coef, _exp, _step_coef, _step_exp, _mode) do
    false
  end

  # `multiple` times `step` is the floor of `value` to a multiple of `step`
  # when the mode keeps it, and the ceiling when the mode rounds away.
  def multiple?(multiple, value, step, positive, mode) do
    floor = multiple * step

    (floor <= value and value < floor + step and
       not away?(mode, positive, multiple, value - floor, step)) or
      (multiple >= 1 and floor - step < value and value < floor and
         away?(mode, positive, multiple - 1, value - (floor - step), step))
  end

  # The number of digits of a magnitude: it lies between ten to one less
  # and ten to the width.
  def width?(magnitude, width) do
    magnitude == 0 or (ten_to(width - 1) <= magnitude and magnitude < ten_to(width))
  end

  def integer_significant?(rounded, number, significant, mode) do
    width = Localize.Utils.Decimal.coefficient_digits(abs(number))

    width?(abs(number), width) and
      integer_rounded?(rounded, number, significant - width, mode)
  end

  def significant?(
        %Decimal{sign: rounded_sign, coef: rounded, exp: rounded_exp},
        sign,
        coef,
        exp,
        significant,
        mode
      ) do
    width = Localize.Utils.Decimal.coefficient_digits(coef)
    places = significant - width - exp

    rounded_sign == sign and is_integer(rounded) and is_integer(rounded_exp) and
      rounded_exp + places >= 0 and
      width?(coef, width) and
      (rounded == 0 or rem(rounded, 10) != 0) and
      chosen?(rounded * ten_to(rounded_exp + places), coef, significant - width, sign == 1, mode)
  end

  def significant?(_rounded, _sign, _coef, _exp, _significant, _mode) do
    false
  end

  def integer_rounded?(rounded, number, places, _mode) when places >= 0 do
    rounded == number
  end

  def integer_rounded?(rounded, number, places, mode) do
    scale = ten_to(-places)
    magnitude = abs(rounded)

    is_integer(rounded) and rem(magnitude, scale) == 0 and rounded == sign_of(number) * magnitude and
      chosen?(div(magnitude, scale), abs(number), places, number >= 0, mode)
  end

  def sign_of(number) when number < 0 do
    -1
  end

  def sign_of(_number) do
    1
  end

  def rounded?(
        %Decimal{sign: rounded_sign, coef: rounded, exp: rounded_exp},
        sign,
        coef,
        exp,
        places,
        mode
      ) do
    rounded_sign == sign and rounded_exp == -places and is_integer(rounded) and
      chosen?(rounded, coef, exp + places, sign == 1, mode)
  end

  def rounded?(_rounded, _sign, _coef, _exp, _places, _mode) do
    false
  end

  def reduced_within?(%Decimal{coef: coef, exp: exp}, places) do
    ((coef == 0 and exp == 0) or (coef > 0 and rem(coef, 10) != 0)) and exp >= -places
  end

  def reduced_within?(_decimal, _places) do
    false
  end

  def fraction_padded?(
        {integer, fraction, _sign},
        %Decimal{coef: rounded},
        minimum,
        maximum,
        strip
      ) do
    places = length(fraction)

    places_bounded?(fraction, places, minimum, maximum, strip) and
      (not strip or rem(rounded, ten_to(maximum)) != 0 or places == 0) and
      undigits(integer ++ fraction, 0) * ten_to(maximum - places) == rounded
  end

  def fraction_padded?(_digits, _rounded, _minimum, _maximum, _strip) do
    false
  end

  def places_bounded?(fraction, places, minimum, maximum, strip) do
    places <= maximum and (places >= minimum or (strip and places == 0)) and
      (places <= minimum or last_nonzero?(fraction))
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

  # A whole scaled value is kept exactly.
  def chosen?(rounded, coef, lift, _positive, _mode) when lift >= 0 do
    rounded == coef * ten_to(lift)
  end

  # Otherwise `rounded` is the floor, and the mode keeps it, or the
  # ceiling of a value that is not a multiple, and the mode moves to it.
  def chosen?(rounded, coef, lift, positive, mode) do
    scale = ten_to(-lift)

    (rounded * scale <= coef and coef < rounded * scale + scale and
       not away?(mode, positive, rounded, coef - rounded * scale, scale)) or
      (rounded >= 1 and (rounded - 1) * scale < coef and coef < rounded * scale and
         away?(mode, positive, rounded - 1, coef - (rounded - 1) * scale, scale))
  end

  def away?(:down, _positive, _floor, _discarded, _scale) do
    false
  end

  def away?(:up, _positive, _floor, discarded, _scale) do
    discarded > 0
  end

  def away?(:ceiling, positive, _floor, discarded, _scale) do
    positive and discarded > 0
  end

  def away?(:floor, positive, _floor, discarded, _scale) do
    not positive and discarded > 0
  end

  def away?(:half_up, _positive, _floor, discarded, scale) do
    2 * discarded >= scale
  end

  def away?(:half_down, _positive, _floor, discarded, scale) do
    2 * discarded > scale
  end

  def away?(:half_even, _positive, floor, discarded, scale) do
    2 * discarded > scale or (2 * discarded == scale and rem(floor, 2) == 1)
  end

  def mode?(mode) do
    mode == :down or mode == :up or mode == :ceiling or mode == :floor or mode == :half_up or
      mode == :half_down or mode == :half_even
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end
end
