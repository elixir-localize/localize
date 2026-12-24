defmodule Localize.Utils.DecimalLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  # The formats the formatter's calls are checked in: whether the currency's
  # digits fill the fraction digits, the multiplier, the pattern's
  # `{significant, fraction, increment}` and the `{precision, leading,
  # grouping, padding}` of a mantissa. A compact format has no pattern of its
  # own, and "#E0" the default fraction digits of ECMA-402.
  @formats [
    {:standard, false, 1, {{0, 0}, {0, 3}, 0}, nil},
    {:percent, false, 100, {{0, 0}, {0, 0}, 0}, nil},
    {:currency, true, 1, {{0, 0}, {2, 2}, 0}, nil},
    {:accounting, true, 1, {{0, 0}, {2, 2}, 0}, nil},
    {:currency_no_symbol, true, 1, {{0, 0}, {2, 2}, 0}, nil},
    {:currency_long, true, 1, {{0, 0}, {0, 3}, 0}, nil},
    {:currency_long_with_symbol, true, 1, {{0, 0}, {0, 3}, 0}, nil},
    {"#,##0.0#", false, 1, {{0, 0}, {1, 2}, 0}, nil},
    {"#,##0.05", false, 1, {{0, 0}, {2, 2}, Decimal.new(1, 5, -2)}, nil},
    {"#,##0.00¤", true, 1, {{0, 0}, {2, 2}, 0}, nil},
    {"#,##0.#‰", false, 1000, {{0, 0}, {0, 1}, 0}, nil},
    {"@@#", false, 1, {{2, 3}, {0, 0}, 0}, nil},
    {"¤@@#", false, 1, {{2, 3}, {0, 0}, 0}, nil},
    {"@@@@@@@@@@@@@@@@@@@@@@@@@#", false, 1, {{25, 26}, {0, 0}, 0}, nil},
    {:scientific, false, 1, {{0, 0}, {0, 3}, 0}, {0, 1, 0, 1}},
    {"¤#E0", true, 1, {{0, 0}, {0, 3}, 0}, {0, 1, 0, 1}},
    {"0.00E0", false, 1, {{0, 0}, {2, 2}, 0}, {3, 1, 0, 1}},
    {"00.0E0", false, 1, {{0, 0}, {1, 1}, 0}, {3, 2, 0, 2}},
    {"0.05E0", false, 1, {{0, 0}, {2, 2}, Decimal.new(1, 5, -2)}, {3, 1, 0, 1}},
    {:engineering, false, 1, {{0, 0}, {0, 6}, 0}, {7, 1, 3, 1}},
    {"##0.##E0", false, 1, {{0, 0}, {0, 2}, 0}, {3, 1, 3, 1}},
    {:decimal_short, false, 1, :compact, nil},
    {:decimal_long, false, 1, :compact, nil},
    {:currency_short, false, 1, :compact, nil}
  ]

  @traced [written: 5, written_scientific: 6, prioritised_scientific: 6, nearest: 3, compact: 3]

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
      "written_lemmas",
      "formatter_lemmas"
    ]

    cutoff &Decimal.new/2
    # `Math.fraction_digits/5` splits and pads with `Digits.to_tuple/1` and
    # `Digits.pad_fraction/3`; a float reaches the rest of `Digits`.
    cutoff &Localize.Utils.Digits.to_digits/1
    cutoff &Localize.Utils.Digits.to_number/2
    cutoff &:lists.duplicate/2
    cutoff List
    cutoff &Decimal.from_float/1
    # A float's shortest decimal, which the group "shortest decimal" in
    # `float_laws_test.exs` proves.
    cutoff &Localize.Utils.Float.to_decimal/1
    cutoff &Decimal.compare/2
    cutoff &Decimal.to_integer/1
    cutoff &Localize.Utils.Decimal.to_float/1
    # Reached only for a currency code, and for input that is refused.
    cutoff &Localize.Currency.currency_for_code/2
    cutoff &Localize.InvalidValueError.exception/1
    cutoff &Localize.Utils.Helpers.invalid_options/1
    cutoff &Localize.UnitNoValueError.exception/1
    cutoff &Localize.Utils.Helpers.invalid_value/2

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

    # `Localize.Unit.Math.round/3` on a unit whose value is a `Decimal`: the
    # value is rounded as `round_chooses_neighbour/5` specifies, or kept
    # where it has fewer places than are asked for past the most a
    # `Decimal` is padded to, and nothing else of the unit changes.
    law unit_decimal_rounded(parsed, sign, coef, exp, places, mode),
      requires:
        is_atom(parsed) and is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and
          coef >= 0 and is_integer(exp) and is_integer(places) and mode?(mode),
      ensures:
        unit_rounded?(
          Localize.Unit.Math.round(unit_of(parsed, Decimal.new(sign, coef, exp)), places, mode),
          parsed,
          {sign, coef, exp},
          places,
          mode
        ),
      proof: ~LEAN"""
      exact unit_decimal_law _ _ _ _ _ _ requires
      """

    # The same for a unit whose value is an integer, rounded as
    # `integer_round_chooses_neighbour/3` specifies.
    law unit_integer_rounded(parsed, number, places, mode),
      requires: is_atom(parsed) and is_integer(number) and is_integer(places) and mode?(mode),
      ensures:
        integer_unit_rounded?(
          Localize.Unit.Math.round(unit_of(parsed, number), places, mode),
          parsed,
          number,
          places,
          mode
        ),
      proof: ~LEAN"""
      exact unit_integer_law _ _ _ _ requires
      """

    # `Localize.Unit.Math.ceil/1`, `floor/1` and `trunc/1` on a unit whose
    # value is a `Decimal`: the value is the integer of the number rounded to
    # no places by `:ceiling`, `:floor` and `:down`, which is the neighbour
    # `round_chooses_neighbour/5` specifies, or the number itself when it has
    # no fraction past the places a `Decimal` is padded to.
    law unit_ceil_whole(parsed, sign, coef, exp),
      requires:
        is_atom(parsed) and is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and
          coef >= 0 and is_integer(exp),
      ensures:
        whole_rounded?(
          Localize.Unit.Math.ceil(unit_of(parsed, Decimal.new(sign, coef, exp))),
          parsed,
          {sign, coef, exp},
          :ceiling
        ),
      proof: ~LEAN"""
      exact unit_whole_law_ceil _ _ _ _ requires
      """

    law unit_floor_whole(parsed, sign, coef, exp),
      requires:
        is_atom(parsed) and is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and
          coef >= 0 and is_integer(exp),
      ensures:
        whole_rounded?(
          Localize.Unit.Math.floor(unit_of(parsed, Decimal.new(sign, coef, exp))),
          parsed,
          {sign, coef, exp},
          :floor
        ),
      proof: ~LEAN"""
      exact unit_whole_law_floor _ _ _ _ requires
      """

    law unit_trunc_whole(parsed, sign, coef, exp),
      requires:
        is_atom(parsed) and is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and
          coef >= 0 and is_integer(exp),
      ensures:
        whole_rounded?(
          Localize.Unit.Math.trunc(unit_of(parsed, Decimal.new(sign, coef, exp))),
          parsed,
          {sign, coef, exp},
          :down
        ),
      proof: ~LEAN"""
      exact unit_whole_law_trunc _ _ _ _ requires
      """

    # `Localize.Inflection.NumberConcept.whole/1` on a `Decimal`: the integer
    # of the number rounded toward zero, as `unit_trunc_whole/4` says of
    # `Localize.Unit.Math.trunc/1`.
    law concept_whole_truncated(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        whole_rounded?(
          {:ok,
           unit_of(:whole, Localize.Inflection.NumberConcept.whole(Decimal.new(sign, coef, exp)))},
          :whole,
          {sign, coef, exp},
          :down
        ),
      proof: ~LEAN"""
      exact concept_whole_law _ _ _ requires
      """

    # `Math.round_significant/3` on a `Decimal`: the result is reduced (no
    # trailing zero in its coefficient), and scaled to the place that keeps
    # `significant` digits of the coefficient it is the neighbour the mode
    # chooses, by `chosen?/5`. The width it rounds at is checked to be the
    # coefficient's true number of digits.
    law significant_chooses_neighbour(sign, coef, exp, significant, mode),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(significant) and significant >= 1 and mode?(mode),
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
      obtain ⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_significant⟩, least⟩,
        moded⟩ := requires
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
      simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg least
      obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact significant_holds s k e n m least named hs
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
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 6176) and
            bound?(max_fd, 0, 6176) and bound?(both_fd, 0, 6176) and is_integer(default_min) and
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
        obtain ⟨f, rfl, _⟩ := bound_opt _ 0 6176 least_fraction
        obtain ⟨g, rfl, _⟩ := bound_opt _ 0 6176 most_fraction
        obtain ⟨h, rfl, _⟩ := bound_opt _ 0 6176 both_fraction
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
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 6176) and
            bound?(max_fd, 0, 6176) and bound?(both_fd, 0, 6176) and is_integer(default_min) and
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
        obtain ⟨f, rfl, -⟩ := bound_opt _ 0 6176 least_fraction
        obtain ⟨g, rfl, -⟩ := bound_opt _ 0 6176 most_fraction
        obtain ⟨h, rfl, -⟩ := bound_opt _ 0 6176 both_fraction
        exact integer_priority_holds n p hp a b f g h l u m named hb
        """

    # `round_to_increment/3`: at the smaller of the two exponents the value
    # and the increment are integers, and the result is a multiple of the
    # increment whose quotient is the one the mode chooses of the two around
    # the value, by `multiple?/5`, written at the exponent `increment_unit/6`
    # gives.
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
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 6176) and
            bound?(max_fd, 0, 6176) and bound?(both_fd, 0, 6176) and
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
        obtain ⟨f, rfl, _⟩ := bound_opt _ 0 6176 least_fraction
        obtain ⟨g, rfl, _⟩ := bound_opt _ 0 6176 most_fraction
        obtain ⟨h, rfl, _⟩ := bound_opt _ 0 6176 both_fraction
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
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and bound?(min_fd, 0, 6176) and
            bound?(max_fd, 0, 6176) and bound?(both_fd, 0, 6176) and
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
        obtain ⟨f, rfl, -⟩ := bound_opt _ 0 6176 least_fraction
        obtain ⟨g, rfl, -⟩ := bound_opt _ 0 6176 most_fraction
        obtain ⟨h, rfl, -⟩ := bound_opt _ 0 6176 both_fraction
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
            is_boolean(strip) and integer_bounds?(integer_minimum, integer_maximum),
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
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, integer_multiplier⟩, least⟩,
          rounded⟩, stepped⟩, moded⟩, stripped⟩, bounded⟩ := requires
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
        obtain ⟨N, shaped⟩ := digits_of digits rounded
        obtain ⟨i, u, p, stepping⟩ := step_of units place stepped
        obtain ⟨x, y, rfl, rfl, hx, hy, hxy⟩ := integer_bounds_of _ _ bounded
        obtain ⟨w, -, hw⟩ := width_eval (n * k) (Int.mul_nonneg (by omega) (by omega))
        exact number_written_holds s n e k digits N w x y units place i u p m b seven hs least stepping shaped hw hx hy hxy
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
            is_boolean(strip) and integer_bounds?(integer_minimum, integer_maximum),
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
        obtain ⟨⟨⟨⟨⟨⟨⟨integer_number, integer_multiplier⟩, least⟩, rounded⟩, stepped⟩, moded⟩, stripped⟩, bounded⟩ :=
          requires
        obtain ⟨z, rfl⟩ := integer_of _ integer_number
        obtain ⟨k, rfl⟩ := integer_of _ integer_multiplier
        simp [Erlang.erlang.«>=/2», isGE_decide] at least
        obtain ⟨m, rfl, seven⟩ := mode_of mode moded
        obtain ⟨b, rfl⟩ := boolean_of strip stripped
        obtain ⟨N, shaped⟩ := digits_of digits rounded
        obtain ⟨i, u, p, stepping⟩ := step_of units place stepped
        obtain ⟨x, y, rfl, rfl, hx, hy, hxy⟩ := integer_bounds_of _ _ bounded
        obtain ⟨w, -, hw⟩ := width_eval (z.natAbs * k) (Int.mul_nonneg (by omega) (by omega))
        exact integer_written_holds z k digits N w x y units place i u p m b seven least stepping shaped hw hx hy hxy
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

    # The digits the formatter writes for a finite number in a pattern with an
    # exponent, from the resolved rounding: `Rounding.written_scientific/6`.
    # An integer is a number with no exponent. The number is rounded once, by
    # the mode asked for, at the coarsest place its digits ask for
    # (`mantissa_places/5`), after its increment if it has one; the exponent
    # written is the one the rounded number has (`mantissa_exponent?/3`),
    # unless a rounding priority gives it; and the digits written are all of
    # the rounded number's, with trailing zeros to the minimum.
    law scientific_written(
          sign,
          coef,
          exp,
          multiplier,
          digits,
          units,
          place,
          mode,
          strip,
          exponent,
          precision,
          leading,
          grouping,
          padding
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            exponent_or_integer?(exp, sign, coef) and is_integer(multiplier) and multiplier >= 1 and
            rounding_digits?(digits) and step?(units, place) and mode?(mode) and
            is_boolean(strip) and count?(exponent) and
            layout?(precision, leading, grouping, padding),
        ensures:
          scientific_written?(
            Localize.Number.Format.Rounding.written_scientific(
              number(sign, coef, exp),
              multiplier,
              {digits, step(units, place), mode},
              exponent,
              strip,
              {precision, leading, grouping, padding}
            ),
            {sign, coef * multiplier, place_of(exp)},
            {digits, {abs(units), place_of(place)}, mode},
            exponent,
            strip,
            {precision, {leading, grouping}, padding}
          ),
        proof: ~LEAN"""
        simp only [«scientific_written:requires/14», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, numeric⟩, integer_multiplier⟩, least⟩,
          rounded⟩, stepped⟩, moded⟩, stripped⟩, counted⟩, laid⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨c, rfl⟩ := integer_of _ integer_coef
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
        obtain ⟨y, rfl⟩ := count_of exponent counted
        obtain ⟨i, u, p, stepping⟩ := step_of units place stepped
        exact scientific_written_holds s n k exp digits units place i u p y m b precision leading grouping padding seven
          hs least numeric rounded stepping laid
        """

    # In scientific notation a rounding priority compares the digits of the
    # mantissa at the exponent that is written, the exponent of the number
    # as its first choice rounds it: 999 with two significant digits or two
    # fraction digits is compared as 0.999 when the first choice carries it
    # to 1E3. `priority_resolved/19` says which digits each comparison
    # chooses and `scientific_written/14` what is then written.
    law scientific_prioritised(
          sign,
          coef,
          exp,
          multiplier,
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
          pattern_place,
          precision,
          leading,
          grouping,
          padding
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            exponent_or_integer?(exp, sign, coef) and is_integer(multiplier) and multiplier >= 1 and
            bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and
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
            step?(pattern_units, pattern_place) and layout?(precision, leading, grouping, padding),
        ensures:
          scientific_prioritised?(
            prioritised(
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
              number(sign, coef, exp),
              multiplier,
              {precision, leading, grouping, padding}
            ),
            {rounding_options(
               {min_sd, max_sd},
               nearest(nearest_units, nearest_place),
               mode,
               priority
             ), {min_fd, max_fd, both_fd},
             {{pattern_min_sd, pattern_max_sd}, {default_min, default_max},
              step(pattern_units, pattern_place)}, {terms(digits, units), currency_digits?}},
            Decimal.new(sign, coef * multiplier, place_of(exp)),
            increment_given(
              {nearest_units, nearest_place},
              terms(digits, units),
              {pattern_units, pattern_place}
            ),
            precision,
            {leading, grouping}
          ),
        proof: ~LEAN"""
        simp only [«scientific_prioritised:requires/26», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, numeric⟩, integer_multiplier⟩,
          least⟩, least_significant⟩, most_significant⟩, significant_order⟩, least_fraction⟩, most_fraction⟩,
          both_fraction⟩, fraction_order⟩, nearest⟩, moded⟩, prioritised⟩, termed⟩, flagged⟩, patterned⟩,
          integer_low⟩, integer_high⟩, low_nonneg⟩, ordered⟩, stepped⟩, laid⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨c, rfl⟩ := integer_of _ integer_coef
        obtain ⟨k, rfl⟩ := integer_of _ integer_multiplier
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        obtain ⟨l, rfl⟩ := integer_of _ integer_low
        obtain ⟨u, rfl⟩ := integer_of _ integer_high
        simp [Erlang.erlang.«>=/2», Erlang.erlang.«=</2», isGE_decide, isLE_decide] at nonneg least low_nonneg ordered
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨a, rfl, ha⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, hf⟩ := given_of _ least_fraction
        obtain ⟨g, rfl, hg⟩ := given_of _ most_fraction
        obtain ⟨h, rfl, hh⟩ := given_of _ both_fraction
        obtain ⟨near, value, valued⟩ := nearest_of _ _ nearest
        obtain ⟨m, mode_eq, seven⟩ := mode_or_nil mode moded
        obtain ⟨t, terms_eq, terms_in⟩ := terms_of _ _ termed
        obtain ⟨currency, rfl⟩ := flag_of _ flagged
        obtain ⟨p, q, rfl, rfl, hpq⟩ := pattern_digits_of _ _ patterned
        obtain ⟨i, z, j, stepping⟩ := step_of _ _ stepped
        exact scientific_prioritised_holds s n exp k hs least numeric a b f g h _ _ value valued near mode m mode_eq seven
          priority (priority_cases priority prioritised) digits units t terms_eq terms_in currency p q l u hpq low_nonneg
          ordered ha hb (ordered_of a b significant_order) hf hg hh (fraction_order_of a b f g h priority fraction_order)
          _ _ i stepped stepping.given precision leading grouping padding laid
        """

    # `compact/3`, the mantissa of compact notation: the number is rounded
    # once, by the digits its mantissa takes, and written by the greatest rule
    # at or below the rounded number, 999,999.9 as "1M" and not "1000K". The
    # digits returned leave nothing more to round.
    law compact_rounded(
          sign,
          coef,
          exp,
          rules,
          min_sd,
          max_sd,
          min_fd,
          max_fd,
          both_fd,
          nearest,
          mode,
          priority
        ),
        requires:
          is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
            is_integer(exp) and compact_rules?(rules, 1) and bound?(min_sd, 1, 21) and
            bound?(max_sd, 1, 21) and ordered?(min_sd, max_sd) and places_given?(min_fd) and
            places_given?(max_fd) and places_given?(both_fd) and
            (fraction_ignored?(min_sd, max_sd, priority) or
               ordered?(given(min_fd, both_fd), given(max_fd, both_fd))) and
            (is_nil(mode) or mode?(mode)) and
            priority in [nil, :auto, :more_precision, :less_precision],
        ensures:
          compacted?(
            Localize.Number.Format.Rounding.compact(
              Decimal.new(sign, coef, exp),
              rules,
              compact_options(
                {min_sd, max_sd},
                {min_fd, max_fd, both_fd},
                nearest,
                mode,
                priority
              )
            ),
            Decimal.new(sign, coef, exp),
            rules,
            compact_options({min_sd, max_sd}, {min_fd, max_fd, both_fd}, nearest, mode, priority)
          ),
        proof: ~LEAN"""
        simp only [«compact_rounded:requires/12», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
        obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨integer_sign, signed⟩, integer_coef⟩, nonneg⟩, integer_exp⟩, ruled⟩, least_significant⟩,
          most_significant⟩, significant_order⟩, least_fraction⟩, most_fraction⟩, both_fraction⟩, fraction_order⟩,
          moded⟩, prioritised⟩ := requires
        obtain ⟨s, rfl⟩ := integer_of _ integer_sign
        obtain ⟨c, rfl⟩ := integer_of _ integer_coef
        obtain ⟨e, rfl⟩ := integer_of _ integer_exp
        have hs : s = 1 ∨ s = -1 := by
          by_cases one : s = 1
          · exact Or.inl one
          · by_cases minus : s = -1
            · exact Or.inr minus
            · simp [Lynx.Except.orElse, Erlang.erlang.«==/2», one, minus] at signed
        simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
        obtain ⟨n, rfl⟩ := Int.eq_ofNat_of_zero_le nonneg
        obtain ⟨a, rfl, ha⟩ := bound_opt _ 1 21 least_significant
        obtain ⟨b, rfl, hb⟩ := bound_opt _ 1 21 most_significant
        obtain ⟨f, rfl, hf⟩ := given_of _ least_fraction
        obtain ⟨g, rfl, hg⟩ := given_of _ most_fraction
        obtain ⟨h, rfl, hh⟩ := given_of _ both_fraction
        obtain ⟨m, mode_eq, seven⟩ := mode_or_nil mode moded
        exact compact_rounded_holds s n e hs rules ruled a b f g h nearest mode m mode_eq seven priority
          (priority_cases priority prioritised) ha hb (ordered_of a b significant_order) hf hg hh
          (fraction_order_of a b f g h priority fraction_order)
        """

    # `nearest/3`, which compact notation rounds a number with before a rule
    # divides it: to the increment `:round_nearest` gives, or else the
    # currency's terms, or else none, by the mode given or else half even. An
    # increment is rounded to as `increment_chooses_multiple/6` specifies,
    # and no increment leaves the number as it is.
    law nearest_rounded(sign, coef, exp, units, place, mode, digits, terms_units),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and (is_nil(units) or step?(units, place)) and
          (is_nil(mode) or mode?(mode)) and terms?(digits, terms_units),
      ensures:
        nearest_rounded?(
          Localize.Number.Format.Rounding.nearest(
            Decimal.new(sign, coef, exp),
            %{round_nearest: nearest(units, place), rounding_mode: mode},
            terms(digits, terms_units)
          ),
          {sign, coef, exp},
          increment_given({units, place}, terms(digits, terms_units), {0, nil}),
          mode
        ),
      proof: ~LEAN"""
      exact nearest_law _ _ _ _ _ _ _ _ requires
      """

    # `compact_places/2`, the fraction digits compact notation writes its
    # mantissa with once `compact/3` has rounded it by `digits`: those
    # `digits` ask for at the mantissa, by `written_bounds/4`, the fraction
    # digits given with significant digits not read, as `compact/3` does not
    # read them. A mantissa `compact_rounded/12` leaves nothing to round at
    # its digits has nothing to round at these either, so `plain_digits/5`
    # writes it as it is.
    law compact_places_kept(sign, coef, exp, kind, minimum, maximum, given),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and kind in [:fraction, :significant] and is_integer(minimum) and
          is_integer(maximum) and minimum >= 0 and minimum <= maximum,
      ensures:
        places_kept?(
          Localize.Number.Format.Rounding.compact_places(
            {kind, {minimum, maximum}, given},
            Decimal.new(sign, coef, exp)
          ),
          Decimal.new(sign, coef, exp),
          {kind, {minimum, maximum}, given}
        ),
      proof: ~LEAN"""
      exact compact_places_law _ _ _ _ _ _ _ requires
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

    # What the formatter writes for a pattern with no exponent: the digits
    # `Rounding.digit_tuple/3` gives are those `written/5` writes for the
    # number, with the pattern's multiplier, the rounding `resolve/5` gives
    # for the caller's options, the pattern and the currency's terms, the
    # caller's `:trailing_zero_display`, and the integer digits given or else
    # the pattern's (`plain_written/3`). `number_written/11`,
    # `integer_written/9`, `resolved_rounding/21`, `options_resolved/17` and
    # `priority_resolved/19` say what each of those is. `meta` and `options`
    # are any maps holding these fields, as a pattern's
    # `Localize.Number.Format.Meta` and the options `options_validated/13`
    # returns do. Significant digits with no increment that need more than
    # 6176 fraction digits, as they can for a `Decimal` with an exponent
    # below -6150, are refused (`plain_result/3`).
    law plain_digits(sign, coef, exp, meta, options),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          count?(exp) and in_place?(coef, exp) and plain_given?(meta, options),
      ensures:
        Localize.Number.Format.Rounding.digit_tuple(number(sign, coef, exp), meta, options) ==
          plain_result({sign, coef, exp}, meta, options),
      proof: ~LEAN"""
      exact plain_law _ _ _ _ _ requires
      """

    # A number that is not finite, or a string, is written as it is, with no
    # digits, whatever the pattern and the options.
    law not_a_number_passed(sign, meta, options),
      requires: is_integer(sign) and (sign == 1 or sign == -1),
      ensures:
        Localize.Number.Format.Rounding.digit_tuple(Decimal.new(sign, :NaN, 0), meta, options) ==
          {:ok, Decimal.new(sign, :NaN, 0), nil},
      proof: ~LEAN"""
      exact not_a_number_law _ _ _ requires
      """

    law infinity_passed(sign, meta, options),
      requires: is_integer(sign) and (sign == 1 or sign == -1),
      ensures:
        Localize.Number.Format.Rounding.digit_tuple(Decimal.new(sign, :inf, 0), meta, options) ==
          {:ok, Decimal.new(sign, :inf, 0), nil},
      proof: ~LEAN"""
      exact infinity_law _ _ _ requires
      """

    law string_passed(number, meta, options),
      requires: is_binary(number),
      ensures:
        Localize.Number.Format.Rounding.digit_tuple(number, meta, options) == {:ok, number, nil},
      proof: ~LEAN"""
      exact string_law _ _ _ requires
      """

    # A `Decimal` beyond decimal128's largest adjusted exponent, 6144, is the
    # infinity of its sign, as every `Decimal` operation overflows it.
    law overflow_infinite(sign, coef, exp, meta, options),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef > 0 and
          is_integer(exp) and Localize.Utils.Decimal.coefficient_digits(coef) + exp - 1 > 6144,
      ensures:
        Localize.Number.Format.Rounding.digit_tuple(Decimal.new(sign, coef, exp), meta, options) ==
          {:ok, Decimal.new(sign, :inf, 0), nil},
      proof: ~LEAN"""
      exact overflow_law _ _ _ _ _ requires
      """

    # What the formatter writes for a pattern with an exponent:
    # `written_scientific/6` with the pattern's multiplier, the rounding the
    # options, the pattern and the currency resolve to, or the one a
    # rounding priority chooses with its exponent, the caller's
    # `:trailing_zero_display`, and the mantissa layout TR35 gives the
    # pattern and the integer digits given (`scientific_written/3`).
    # `scientific_written/14` and `scientific_prioritised/26` say what each
    # of those is.
    law scientific_digits(sign, coef, exp, meta, options),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          count?(exp) and exponent_or_integer?(exp, sign, coef) and in_place?(coef, exp) and
          scientific_given?(meta, options),
      ensures:
        Localize.Number.Format.Rounding.digit_tuple(number(sign, coef, exp), meta, options) ==
          scientific_written({sign, coef, exp}, meta, options),
      proof: ~LEAN"""
      exact scientific_law _ _ _ _ _ requires
      """
  end

  # `Localize.Number.Format.Options` validates the rounding options with
  # `Rounding.validated_options/2`. It accepts them exactly when each is one
  # ECMA-402 and TR35 allow (`valid_rounding_options?/1`), and then returns
  # them with the currency's digits for the fraction bounds the caller did
  # not give (`defaulted_fields/2`), which are options the rounding laws take
  # (`rounding_fields?/1`). `default` is the currency's digits for a
  # currency format, which `Localize.Currency.rounding_terms/2` holds to 0 to
  # 6143, or `nil`.
  laws "validation" do
    postlude ["validation_lemmas"]

    cutoff &Localize.InvalidValueError.exception/1

    law options_validated(
          mode,
          min_sd,
          max_sd,
          min_int,
          max_int,
          sign_display,
          trailing,
          priority,
          both_fd,
          min_fd,
          max_fd,
          nearest,
          default
        ),
        requires: is_nil(default) or (is_integer(default) and 0 <= default and default <= 6143),
        ensures:
          validation_holds?(
            Localize.Number.Format.Rounding.validated_options(
              given_options(
                {mode, min_sd, max_sd, min_int, max_int, sign_display},
                {trailing, priority, both_fd, min_fd, max_fd, nearest}
              ),
              default
            ),
            {mode, min_sd, max_sd, min_int, max_int, sign_display},
            {trailing, priority, both_fd, min_fd, max_fd, nearest},
            default
          ),
        proof: ~LEAN"""
        exact validated_law _ _ _ _ _ _ _ _ _ _ _ _ _ requires
        """
  end

  # The laws prove functions of `Localize.Number.Format.Rounding` for the
  # arguments they require. These tests format generated numbers with
  # generated options and check every call the formatter makes to those
  # functions: the arguments are ones the laws take, and they say what the
  # caller asked for, with the currency's terms and the format's digits.
  # Options are kept if `Localize.Number.to_string/2` accepts them.
  describe "Localize.Number.to_string/2 and to_parts/2" do
    for {{format, _, _, _, _} = row, index} <- Enum.with_index(@formats) do
      test "#{index} round #{inspect(format)} with arguments the laws take" do
        row = unquote(Macro.escape(row))
        formatted = traced_formats(row, 500)
        assert Enum.count_until(formatted, 201) == 201

        failures =
          for {number, options, string, calls} <- formatted,
              failure <- call_failures(row, number, options, calls) do
            {failure, number, options, string, calls}
          end

        assert Enum.empty?(failures),
               "#{length(failures)} of #{length(formatted)}: " <>
                 inspect(Enum.take(failures, 2), pretty: true, limit: 120)
      end
    end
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
    is_integer(minimum) and is_integer(maximum) and 1 <= minimum and minimum <= maximum
  end

  # The digits of a resolved rounding, as `resolved?/5` and
  # `priority_resolved?/6` specify them: ordered bounds, and with significant
  # digits the fraction digits given, each at least zero.
  def rounding_digits?({:fraction, {minimum, maximum}, {given_minimum, given_maximum, both}}) do
    is_integer(minimum) and is_integer(maximum) and 0 <= minimum and minimum <= maximum and
      given_digits?(given_minimum, given_maximum, both)
  end

  def rounding_digits?({:significant, {minimum, maximum}, {given_minimum, given_maximum, both}}) do
    is_integer(minimum) and is_integer(maximum) and 1 <= minimum and minimum <= maximum and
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

  # Fraction digits given that stop before the last significant digit round
  # the number instead of the significant digits, so that it is rounded once.
  # An integer has no fraction to stop in.
  def significant_value(%Decimal{} = number, {:significant, {_minimum, maximum}, given}, mode) do
    if fraction_first?(given, maximum, number) do
      Localize.Utils.Decimal.round(number, last_given(given), mode)
    else
      Localize.Utils.Math.round_significant(number, maximum, mode)
    end
  end

  def significant_value(number, {:significant, {_minimum, maximum}, _given}, mode) do
    Localize.Utils.Math.round_significant(number, maximum, mode)
  end

  def significant_value(number, _digits, _mode) do
    number
  end

  def significant_rounded?(value, {sign, coef, exp}, {:significant, bounds, given}, mode) do
    {_minimum, maximum} = bounds

    if fraction_first?(given, maximum, Decimal.new(sign, coef, exp)) do
      placed?(value, {sign, coef, exp}, last_given(given), mode)
    else
      significant?(value, sign, coef, exp, maximum, mode)
    end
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

  def fraction_first?(given, significant, number) do
    places = last_given(given)
    is_integer(places) and places < significant - first_place(number)
  end

  def last_given({_minimum, maximum, both}) do
    given(maximum, both)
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
    rounded = placed(multiple, maximum, mode)
    {_integer_minimum, integer_maximum} = integer_digits
    magnitude = %{rounded | sign: 1}

    step_rounded?(multiple, value, units, place, mode) and
      rounded?(rounded, sign, coef, exp, maximum, mode) and
      digit_tuple?(written, 1, magnitude, minimum, maximum, strip, 0, integer_digits) and
      Localize.Number.Format.Rounding.zero?(written) ==
        zero_coefficient?(kept(magnitude, maximum, integer_maximum))
  end

  # A `Decimal` at that many decimal places. `Localize.Utils.Decimal.round/3`
  # pads no number past 6178 places, and one that far has no digit to round.
  def placed(%Decimal{sign: sign, coef: coef, exp: exp} = number, places, mode) do
    if exp + places >= 0 do
      Decimal.new(sign, coef * ten_to(exp + places), -places)
    else
      Localize.Utils.Decimal.round(number, places, mode)
    end
  end

  # A number rounded at a place, a zero being zero at any. One with no digit
  # past the place may be left as it is.
  def placed?(%Decimal{sign: sign, coef: coef}, {number_sign, 0, _exp}, _places, _mode) do
    sign == number_sign and coef == 0
  end

  def placed?(value, {sign, coef, exp}, places, mode) do
    rounded?(value, sign, coef, exp, places, mode) or
      (exp + places >= 0 and value == Decimal.new(sign, coef, exp))
  end

  # A `Decimal`'s exponent, or `nil` for an integer, which has no negative
  # zero.
  def exponent_or_integer?(nil, sign, coef) do
    sign == 1 or coef >= 1
  end

  def exponent_or_integer?(exp, _sign, _coef) do
    is_integer(exp)
  end

  # The layout of a mantissa: its precision, zero for none, its integer
  # digits, what its exponent is a multiple of, zero for any, and the digits
  # its integer is padded to.
  def layout?(precision, leading, grouping, padding) do
    is_integer(precision) and precision >= 0 and is_integer(leading) and leading >= 1 and
      is_integer(grouping) and grouping >= 0 and is_integer(padding) and padding >= 0
  end

  def scientific_written?(
        written,
        {sign, coef, exp},
        {digits, {units, place}, mode},
        given,
        strip,
        {precision, shape, padding}
      ) do
    number = Decimal.new(sign, coef, exp)
    value = stepped(number, digits, units, place, mode)
    first = given_exponent(given, value, shape)
    places = mantissa_places(limiting(digits, units), value, first, precision)
    rounded = once(value, places, mode)
    exponent = given_exponent(given, rounded, shape)

    stepped?(value, {sign, coef, exp}, digits, {units, place}, mode) and
      once?(rounded, value, places, mode) and
      exponent_written?(given, first, value, shape) and
      exponent_written?(given, exponent, rounded, shape) and
      mantissa_written?(written, digits, rounded, exponent, strip, padding)
  end

  # The number rounded to its increment, as `digits_written?/5` rounds it, or
  # the number itself with none.
  def stepped(number, _digits, 0, _place, _mode) do
    number
  end

  def stepped(number, digits, units, place, mode) do
    number
    |> significant_value(digits, mode)
    |> step_value(units, place, mode)
  end

  def stepped?(_value, _number, _digits, {0, _place}, _mode) do
    true
  end

  def stepped?(multiple, {sign, coef, exp}, digits, {units, place}, mode) do
    value = significant_value(Decimal.new(sign, coef, exp), digits, mode)

    significant_rounded?(value, {sign, coef, exp}, digits, mode) and
      step_rounded?(multiple, value, units, place, mode)
  end

  # The digits that still limit the mantissa: significant digits have rounded
  # a number with an increment already.
  def limiting({:significant, bounds, given}, 0) do
    {:significant, bounds, given}
  end

  def limiting({:significant, _bounds, given}, _units) do
    {:rounded, nil, given}
  end

  def limiting(digits, _units) do
    digits
  end

  # The places the mantissa's digits end at, `nil` for no limit: the last
  # significant digit's, or that of the pattern's precision, and the last of
  # the caller's fraction digits, counted from the exponent, whichever comes
  # first. A minimum alone raises the pattern's precision to hold it.
  def mantissa_places({kind, bounds, given}, value, exponent, precision) do
    first = first_place(value)

    fewest(
      less(significant_places(kind, bounds, given, first - exponent, precision), first),
      less(last_given(given), exponent)
    )
  end

  def significant_places(:significant, {_minimum, maximum}, _given, _integer, _precision) do
    maximum
  end

  def significant_places(:fraction, _bounds, {nil, nil, nil}, _integer, precision)
      when precision >= 1 do
    precision
  end

  def significant_places(:fraction, _bounds, {minimum, nil, nil}, integer, precision)
      when precision >= 1 do
    max(precision, integer + minimum)
  end

  def significant_places(_kind, _bounds, _given, _integer, _precision) do
    nil
  end

  def less(nil, _amount) do
    nil
  end

  def less(places, amount) do
    places - amount
  end

  def fewest(nil, places) do
    places
  end

  def fewest(places, nil) do
    places
  end

  def fewest(places, others) do
    min(places, others)
  end

  # Rounded at `places`, when that drops a digit.
  def once(value, places, mode) do
    if drops?(value, places) do
      Localize.Utils.Decimal.round(value, places, mode)
    else
      value
    end
  end

  def once?(rounded, value, places, mode) do
    if drops?(value, places) do
      %Decimal{sign: sign, coef: coef, exp: exp} = value
      rounded?(rounded, sign, coef, exp, places, mode)
    else
      rounded === value
    end
  end

  def drops?(_value, nil) do
    false
  end

  def drops?(%Decimal{exp: exp}, places) do
    places < -exp
  end

  # The exponent a number is written with: its mantissa has the `leading`
  # integer digits, or the exponent is a multiple of `grouping` and the
  # mantissa has from one to `grouping` of them. Zero has the exponent zero.
  def given_exponent(nil, value, shape) do
    mantissa_exponent(value, shape)
  end

  def given_exponent(exponent, _value, _shape) do
    exponent
  end

  def mantissa_exponent(%Decimal{coef: 0}, _shape) do
    0
  end

  def mantissa_exponent(value, {leading, 0}) do
    first_place(value) - leading
  end

  def mantissa_exponent(value, {_leading, grouping}) do
    first = first_place(value) - 1
    first - Integer.mod(first, grouping)
  end

  def exponent_written?(nil, exponent, value, shape) do
    mantissa_exponent?(exponent, value, shape)
  end

  def exponent_written?(_given, _exponent, _value, _shape) do
    true
  end

  def mantissa_exponent?(exponent, %Decimal{coef: 0}, _shape) do
    exponent == 0
  end

  def mantissa_exponent?(exponent, value, {leading, 0}) do
    first_place(value) - exponent == leading
  end

  def mantissa_exponent?(exponent, value, {_leading, grouping}) do
    integer = first_place(value) - exponent
    rem(exponent, grouping) == 0 and 1 <= integer and integer <= grouping
  end

  # The digits of `rounded` at its exponent, all of them, with trailing zeros
  # to the minimum.
  def mantissa_written?(written, digits, rounded, exponent, strip, padding) do
    %Decimal{coef: coef, exp: exp} = rounded
    mantissa = Decimal.new(1, coef, exp - exponent)
    {minimum, _maximum} = written_bounds(digits, mantissa, 0, 0)
    maximum = max(minimum, exponent - exp)
    padded = Decimal.new(1, coef * ten_to(maximum + exp - exponent), -maximum)

    digit_tuple?(written, 1, padded, minimum, maximum, strip, exponent, {padding, 0}) and
      Localize.Number.Format.Rounding.zero?(written) == zero_coefficient?(rounded)
  end

  # The options as `resolve/5` resolves them, given to the function that
  # chooses the digits of a mantissa.
  def prioritised(
        options,
        fraction,
        pattern,
        {terms, currency_digits?},
        number,
        multiplier,
        layout
      ) do
    {minimum, maximum, both} =
      Localize.Number.Format.Rounding.currency_fraction(
        fraction,
        default_digits(terms, currency_digits?)
      )

    options
    |> Map.put(:min_fractional_digits, minimum)
    |> Map.put(:max_fractional_digits, maximum)
    |> Map.put(:fractional_digits, both)
    |> Localize.Number.Format.Rounding.prioritised_scientific(
      pattern,
      terms,
      number,
      multiplier,
      layout
    )
  end

  # The exponent is that of the number rounded by the digits chosen for its
  # mantissa, and the digits are those chosen for its mantissa there.
  def scientific_prioritised?(result, choices, number, {units, place}, precision, shape) do
    {options, fraction, pattern, terms} = choices
    mantissa = mantissa(number, mantissa_exponent(number, shape))
    {digits, _increment, mode} = resolve(options, fraction, pattern, terms, mantissa)
    rounding = {digits, {abs(units), place_of(place)}, mode}
    exponent = mantissa_exponent(mantissa_rounded(number, rounding, precision, shape), shape)

    result == {resolve(options, fraction, pattern, terms, mantissa(number, exponent)), exponent}
  end

  # The number as `scientific_written?/6` has it rounded, with no exponent
  # given.
  def mantissa_rounded(number, {digits, {units, place}, mode}, precision, shape) do
    value = stepped(number, digits, units, place, mode)
    exponent = mantissa_exponent(value, shape)
    places = mantissa_places(limiting(digits, units), value, exponent, precision)
    once(value, places, mode)
  end

  # A number divided by ten to its exponent.
  def mantissa(%Decimal{sign: sign, coef: coef, exp: exp}, exponent) do
    Decimal.new(sign, coef, exp - exponent)
  end

  # The rules of compact notation, in ascending order: each one's number has
  # as many digits as the one before it or more, and its pattern has an
  # integer digit.
  def compact_rules?([], _least) do
    true
  end

  def compact_rules?([[number, %{other: [_format, zeros]}] | rules], least) do
    is_integer(number) and number >= 1 and is_integer(zeros) and zeros >= 1 and
      least <= Localize.Utils.Decimal.coefficient_digits(number) and
      compact_rules?(rules, Localize.Utils.Decimal.coefficient_digits(number))
  end

  def compact_rules?(_rules, _least) do
    false
  end

  # The increment is one `nearest/3` has applied, and is not read again.
  def compact_options(
        {min_significant, max_significant},
        {minimum, maximum, both},
        nearest,
        mode,
        priority
      ) do
    %{
      min_significant_digits: min_significant,
      max_significant_digits: max_significant,
      min_fractional_digits: minimum,
      max_fractional_digits: maximum,
      fractional_digits: both,
      round_nearest: nearest,
      rounding_mode: mode,
      rounding_priority: priority
    }
  end

  # The number in compact notation: divided by its rule, rounded once by the
  # digits chosen for what that leaves, and with the rule chosen again for the
  # rounded number. A zero has no rule.
  def compacted?({mantissa, patterns, digits}, %Decimal{coef: 0} = number, _rules, options) do
    mantissa == number and is_nil(patterns) and digits == compact_digits(options, number) and
      rounding_digits?(digits)
  end

  def compacted?({_mantissa, _patterns, digits} = result, number, rules, options) do
    {exponent, patterns} = rule_at(rules, first_place(number))
    scaled = mantissa(number, exponent)
    asked = compact_digits(options, scaled)
    mode = mode_or_default(options.rounding_mode)
    rounded = once(scaled, asked_places(asked, scaled), mode)

    once?(rounded, scaled, asked_places(asked, scaled), mode) and rounding_digits?(digits) and
      carried?(result, {scaled, patterns, asked}, rounded, exponent, rules, options)
  end

  # A mantissa that rounds to zero keeps its rule and is written as it is.
  # Any other is the rounded number divided by its own rule, with nothing left
  # to round, and has the digits chosen for it where the rule has changed.
  def carried?(result, unrounded, %Decimal{coef: 0}, _exponent, _rules, _options) do
    result == unrounded
  end

  def carried?({mantissa, patterns, digits}, unrounded, rounded, exponent, rules, options) do
    {_scaled, _patterns, asked} = unrounded
    {carried, chosen} = rule_at(rules, first_place(rounded) + exponent)

    patterns == chosen and same_number?(mantissa, mantissa(rounded, carried - exponent)) and
      digits == carried_digits(carried == exponent, asked, options, mantissa) and
      not drops?(mantissa, asked_places(digits, mantissa))
  end

  def carried_digits(true, asked, _options, _mantissa) do
    asked
  end

  def carried_digits(false, _asked, options, mantissa) do
    compact_digits(options, mantissa)
  end

  # The greatest rule at or below a number whose first digit is at `place`: the
  # power of ten that leaves the pattern's integer digits, and its patterns. A
  # pattern of "0" is no compact form, and neither is no rule at all.
  def rule_at(rules, place) do
    rules
    |> greatest_rule(place)
    |> rule_exponent()
  end

  def greatest_rule([], _place) do
    nil
  end

  def greatest_rule([[number, _patterns] = rule | rules], place) do
    later = greatest_rule(rules, place)

    cond do
      not is_nil(later) -> later
      Localize.Utils.Decimal.coefficient_digits(number) <= place -> rule
      true -> nil
    end
  end

  def rule_exponent(nil) do
    {0, nil}
  end

  def rule_exponent([number, %{other: [format, zeros]} = patterns]) do
    if format == "0" do
      {0, nil}
    else
      {Localize.Utils.Decimal.coefficient_digits(number) - zeros, patterns}
    end
  end

  # With no digits given, an integer of no fewer than two significant digits;
  # otherwise the digits the options resolve to, whose default is ECMA-402's
  # of none to three fraction digits.
  def compact_digits(
        %{
          rounding_priority: priority,
          fractional_digits: nil,
          min_fractional_digits: nil,
          max_fractional_digits: nil,
          min_significant_digits: nil,
          max_significant_digits: nil
        },
        number
      )
      when priority not in [:more_precision, :less_precision] do
    {:fraction, {0, second_digit(number)}, {nil, nil, nil}}
  end

  def compact_digits(options, number) do
    {digits, _increment, _mode} =
      Localize.Number.Format.Rounding.parameters(
        options,
        {{0, 0}, {0, 3}, 0},
        nil,
        number
      )

    digits
  end

  def second_digit(%Decimal{coef: 0}) do
    0
  end

  def second_digit(number) do
    max(0, 2 - first_place(number))
  end

  # The fraction digits a number has when it is rounded by `digits`.
  def asked_places({:fraction, {_minimum, maximum}, _given}, _number) do
    maximum
  end

  def asked_places({:significant, {_minimum, maximum}, _given}, number) do
    maximum - first_place(number)
  end

  def same_number?(
        %Decimal{sign: sign, coef: coef, exp: exp},
        %Decimal{sign: other_sign, coef: other_coef, exp: other_exp}
      ) do
    sign == other_sign and coef * ten_to(exp - other_exp) == other_coef * ten_to(other_exp - exp)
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
    step = units * ten_to(-digits - common)
    {_unit, unit_exp} = increment_unit(coef, exp, units, -digits, step, common)
    multiple = Decimal.new(rounded_sign, rounded * ten_to(-digits - unit_exp), unit_exp)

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
    is_integer(minimum) and 1 <= minimum and is_integer(maximum) and 1 <= maximum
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

  # What `nearest_rounded/8` says of the number `nearest/3` gives: the number
  # itself for no increment, and otherwise its multiple of the increment the
  # mode chooses.
  def nearest_rounded?(rounded, {sign, coef, exp}, {units, place}, mode) do
    if units == 0 do
      rounded == Decimal.new(sign, coef, exp)
    else
      increment_rounded?(
        rounded,
        sign,
        coef,
        exp,
        abs(units),
        place_of(place),
        mode_or_default(mode)
      )
    end
  end

  # What `compact_places_kept/7` says of the fraction digits a compact
  # mantissa is written with: the bounds its digits ask for, and nothing to
  # round at the most of them where there is nothing at its digits.
  def places_kept?({_minimum, maximum} = places, mantissa, {kind, bounds, _given} = digits) do
    asked = asked_places(digits, mantissa)

    places == written_bounds({kind, bounds, {nil, nil, nil}}, mantissa, 0, nil) and
      (asked > 6176 or drops?(mantissa, asked) or not drops?(mantissa, maximum))
  end

  def places_kept?(_places, _mantissa, _digits) do
    false
  end

  # A unit that is not a mixed one, with a value.
  def unit_of(parsed, value) do
    %{__struct__: Localize.Unit, parsed: parsed, value: value}
  end

  # What `unit_decimal_rounded/6` says of the unit `Localize.Unit.Math.round/3`
  # gives.
  def unit_rounded?(
        {:ok, %{__struct__: Localize.Unit, parsed: rounded_parsed, value: value}},
        parsed,
        {sign, coef, exp},
        places,
        mode
      ) do
    if exp + places > 6178 do
      rounded_parsed == parsed and value == Decimal.new(sign, coef, exp)
    else
      rounded_parsed == parsed and rounded?(value, sign, coef, exp, places, mode)
    end
  end

  def unit_rounded?(_result, _parsed, _number, _places, _mode) do
    false
  end

  def integer_unit_rounded?(
        {:ok, %{__struct__: Localize.Unit, parsed: rounded_parsed, value: value}},
        parsed,
        number,
        places,
        mode
      ) do
    rounded_parsed == parsed and integer_rounded?(value, number, places, mode)
  end

  def integer_unit_rounded?(_result, _parsed, _number, _places, _mode) do
    false
  end

  # What `unit_ceil_whole/4` and its relatives say of the unit they give.
  def whole_rounded?(
        {:ok, %{__struct__: Localize.Unit, parsed: rounded_parsed, value: value}},
        parsed,
        {sign, coef, exp},
        mode
      ) do
    rounded = Localize.Utils.Decimal.round(Decimal.new(sign, coef, exp), 0, mode)
    %Decimal{sign: rounded_sign, coef: rounded_coef, exp: rounded_exp} = rounded

    if exp > 6178 do
      rounded_parsed == parsed and rounded == Decimal.new(sign, coef, exp) and
        value == rounded_sign * rounded_coef * Integer.pow(10, rounded_exp)
    else
      rounded_parsed == parsed and rounded?(rounded, sign, coef, exp, 0, mode) and
        value == rounded_sign * rounded_coef * Integer.pow(10, rounded_exp)
    end
  end

  def whole_rounded?(_result, _parsed, _number, _mode) do
    false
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
    {unit, unit_exp} = increment_unit(coef, exp, step_coef, step_exp, step, common)

    rounded_sign == sign and rounded_exp == unit_exp and is_integer(rounded) and
      rem(rounded, unit) == 0 and multiple?(div(rounded, unit), value, step, sign == 1, mode)
  end

  def increment_rounded?(_rounded, _sign, _coef, _exp, _step_coef, _step_exp, _mode) do
    false
  end

  # The multiple is written at the smaller of the two exponents, or at the
  # increment's when the number is below a tenth of the increment's place,
  # where it is zero or one increment.
  def increment_unit(coef, exp, step_coef, step_exp, step, common) do
    if Localize.Utils.Decimal.coefficient_digits(coef) + exp < step_exp do
      {step_coef, step_exp}
    else
      {step, common}
    end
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

  # ── Validation ─────────────────────────────────────────────

  def given_options(
        {mode, min_sd, max_sd, min_int, max_int, sign_display},
        {trailing, priority, both_fd, min_fd, max_fd, nearest}
      ) do
    %{
      rounding_mode: mode,
      min_significant_digits: min_sd,
      max_significant_digits: max_sd,
      minimum_integer_digits: min_int,
      maximum_integer_digits: max_int,
      sign_display: sign_display,
      trailing_zero_display: trailing,
      rounding_priority: priority,
      fractional_digits: both_fd,
      min_fractional_digits: min_fd,
      max_fractional_digits: max_fd,
      round_nearest: nearest
    }
  end

  def validation_holds?({:ok, fields}, first, second, default) do
    valid_rounding_options?(first, second) and fields == defaulted_fields(first, second, default) and
      rounding_fields?(fields)
  end

  def validation_holds?({:error, {_option, _value}}, first, second, _default) do
    not valid_rounding_options?(first, second)
  end

  def validation_holds?(_result, _first, _second, _default) do
    false
  end

  # ECMA-402's `SetNumberFormatDigitOptions` and TR35's options: a rounding
  # mode, significant and integer digits from 1 to 21 with the minimum no
  # more than the maximum, a sign and a trailing zero display, a rounding
  # priority, fraction digits from 0 to the 6176 places a `Decimal` has with
  # the minimum no more than the maximum unless significant digits cause them
  # to be ignored, a maximum integer digit count, and an increment that is
  # not negative. Each is `nil` when not given.
  # A conjunction of one condition per option, which the laws unfold whole.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  def valid_rounding_options?(
        {mode, min_sd, max_sd, min_int, max_int, sign_display},
        {trailing, priority, both_fd, min_fd, max_fd, nearest}
      ) do
    (is_nil(mode) or mode in [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]) and
      bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and ordered?(min_sd, max_sd) and
      bound?(min_int, 1, 21) and
      (is_nil(sign_display) or sign_display in [:auto, :always, :except_zero, :negative, :never]) and
      (is_nil(trailing) or trailing in [:auto, :strip_if_integer]) and
      (is_nil(priority) or priority in [:auto, :more_precision, :less_precision]) and
      bound?(both_fd, 0, 6176) and bound?(min_fd, 0, 6176) and bound?(max_fd, 0, 6176) and
      places_given?(max_int) and
      (fraction_ignored?(min_sd, max_sd, priority) or
         ordered?(given(min_fd, both_fd), given(max_fd, both_fd))) and
      increment_given?(nearest)
  end

  # An integer or a `Decimal`, not negative, whose exponent is one a
  # decimal128 has; a zero of either sign at any exponent.
  def increment_given?(nil) do
    true
  end

  def increment_given?(increment) when is_integer(increment) do
    increment >= 0
  end

  def increment_given?(%Decimal{sign: sign, coef: 0, exp: exp}) do
    (sign == 1 or sign == -1) and is_integer(exp)
  end

  def increment_given?(%Decimal{sign: 1, coef: coef, exp: exp}) do
    is_integer(coef) and coef > 0 and is_integer(exp) and -6176 <= exp and
      exp <= 6144
  end

  def increment_given?(_increment) do
    false
  end

  # The options as given, the mode `:half_even` when none is, and the
  # fraction bounds the caller did not give from the currency's digits:
  # ECMA-402 takes `mnfd` as min(mnfdDefault, mxfd) and `mxfd` as
  # max(mxfdDefault, mnfd), and with neither given both are the default.
  def defaulted_fields(
        {mode, min_sd, max_sd, min_int, max_int, sign_display},
        {trailing, priority, both_fd, min_fd, max_fd, nearest},
        default
      ) do
    {minimum, maximum, both} = defaulted_fraction({min_fd, max_fd, both_fd}, default)

    given_options(
      {mode_or_default(mode), min_sd, max_sd, min_int, max_int, sign_display},
      {trailing, priority, both, minimum, maximum, nearest}
    )
  end

  def defaulted_fraction(given, nil) do
    given
  end

  def defaulted_fraction({nil, nil, nil}, default) do
    {nil, nil, default}
  end

  def defaulted_fraction({nil, maximum, nil}, default) do
    {min(default, maximum), maximum, nil}
  end

  def defaulted_fraction({minimum, nil, nil}, default) do
    {minimum, max(default, minimum), nil}
  end

  def defaulted_fraction(given, _default) do
    given
  end

  # What the rounding laws take of the options: a mode, the significant and
  # fraction digits and increment `resolved_rounding/21` requires, a
  # priority, integer digits `integer_bounds?/2` holds once the pattern's
  # fill those not given, and the displays `sign_shown/3` and the digits
  # laws take.
  # A conjunction of one condition per option, which the laws unfold whole.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  def rounding_fields?(%{
        rounding_mode: mode,
        min_significant_digits: min_sd,
        max_significant_digits: max_sd,
        minimum_integer_digits: min_int,
        maximum_integer_digits: max_int,
        sign_display: sign_display,
        trailing_zero_display: trailing,
        rounding_priority: priority,
        fractional_digits: both_fd,
        min_fractional_digits: min_fd,
        max_fractional_digits: max_fd,
        round_nearest: nearest
      }) do
    mode?(mode) and bound?(min_sd, 1, 21) and bound?(max_sd, 1, 21) and ordered?(min_sd, max_sd) and
      bound?(min_fd, 0, 6176) and bound?(max_fd, 0, 6176) and bound?(both_fd, 0, 6176) and
      (fraction_ignored?(min_sd, max_sd, priority) or
         ordered?(given(min_fd, both_fd), given(max_fd, both_fd))) and
      increment_given?(nearest) and
      (is_nil(priority) or priority in [:auto, :more_precision, :less_precision]) and
      bound?(min_int, 1, 21) and places_given?(max_int) and
      (is_nil(trailing) or trailing in [:auto, :strip_if_integer]) and
      (is_nil(sign_display) or sign_display in [:auto, :always, :except_zero, :negative, :never])
  end

  def rounding_fields?(_fields) do
    false
  end

  # ── The formatter's digits ─────────────────────────────────

  # A finite number that does not overflow decimal128: an integer, a zero,
  # or a `Decimal` whose magnitude is at most 6144 (`overflow_infinite/5`).
  def in_place?(coef, exp) do
    is_nil(exp) or coef == 0 or Localize.Utils.Decimal.coefficient_digits(coef) + exp <= 6145
  end

  # A pattern with no exponent, with the digits, increment and multiplier
  # the compiler gives it, and options `options_validated/13` returns, with
  # a currency whose terms are valid or none.
  def plain_given?(%{exponent_digits: 0} = meta, options) do
    pattern_given?(meta, options)
  end

  def plain_given?(_meta, _options) do
    false
  end

  # A pattern with an exponent: its digits and its precision, zero for
  # none, and the rest as `plain_given?/2` has them.
  def scientific_given?(
        %{exponent_digits: exponent_digits, scientific_rounding: precision} = meta,
        options
      ) do
    is_integer(exponent_digits) and exponent_digits > 0 and is_integer(precision) and
      precision >= 0 and pattern_given?(meta, options)
  end

  def scientific_given?(_meta, _options) do
    false
  end

  def pattern_given?(
        %{
          multiplier: multiplier,
          round_nearest: increment,
          significant_digits: %{min: pattern_min_sd, max: pattern_max_sd},
          fractional_digits: %{min: pattern_min_fd, max: pattern_max_fd},
          integer_digits: %{min: pattern_min_int, max: pattern_max_int}
        },
        options
      ) do
    is_integer(multiplier) and multiplier >= 1 and pattern_increment?(increment) and
      pattern_digits?(pattern_min_sd, pattern_max_sd) and
      pattern_bounds?(pattern_min_fd, pattern_max_fd) and
      integer_bounds?(pattern_min_int, pattern_max_int) and rounding_fields?(options) and
      currency_given?(options)
  end

  def pattern_given?(_meta, _options) do
    false
  end

  # The increment a pattern has: none, or a positive `Decimal`.
  def pattern_increment?(0) do
    true
  end

  def pattern_increment?(%Decimal{sign: 1, coef: coef, exp: exp}) do
    is_integer(coef) and coef > 0 and is_integer(exp)
  end

  def pattern_increment?(_increment) do
    false
  end

  def pattern_bounds?(minimum, maximum) do
    is_integer(minimum) and is_integer(maximum) and 0 <= minimum and minimum <= maximum
  end

  # A currency whose terms `Localize.Currency.rounding_terms/2` gives, or
  # none.
  def currency_given?(%{currency: currency, currency_digits: choice}) do
    terms_given?(currency_terms_given(currency, choice))
  end

  def currency_given?(_options) do
    false
  end

  def terms_given?({digits, units}) do
    is_integer(digits) and digits >= 0 and is_integer(units) and units >= 1
  end

  def terms_given?(terms) do
    is_nil(terms)
  end

  # The terms `Localize.Currency.rounding_terms/2` gives a currency, or
  # `nil` for none.
  def currency_terms_given(%Localize.Currency{} = currency, choice) do
    case Localize.Currency.rounding_terms(currency, currency_digits: choice) do
      {:ok, terms} -> terms
      {:error, _exception} -> nil
    end
  end

  def currency_terms_given(_currency, _choice) do
    nil
  end

  # An increment as `step/2` builds it, which is the same value: a zero is
  # none.
  def step_given(%Decimal{coef: 0}) do
    0
  end

  def step_given(%Decimal{sign: sign, coef: coef, exp: exp}) do
    Decimal.new(sign, coef, exp)
  end

  def step_given(increment) do
    increment
  end

  # The integer digits given, or else the pattern's. A maximum of zero is
  # none, and any other holds the minimum below it.
  def integer_given({minimum, maximum}, {pattern_minimum, pattern_maximum}) do
    bounded_integer(minimum || pattern_minimum, maximum || pattern_maximum)
  end

  def bounded_integer(minimum, 0) do
    {minimum, 0}
  end

  def bounded_integer(minimum, maximum) do
    {min(minimum, maximum), maximum}
  end

  # The digits written for a pattern with no exponent, as `plain_digits/5`
  # says: the digits `plain_written/3` gives, or `{:unwritable, number}` for
  # significant digits with no increment that need more fraction digits than
  # are written.
  def plain_result({sign, coef, exp}, meta, options) do
    {:ok, number, _digits} = written = plain_written({sign, coef, exp}, meta, options)
    rounding = plain_rounding({sign, coef, exp}, meta, options)

    if refused?(number, meta.multiplier, rounding) do
      {:unwritable, number}
    else
      written
    end
  end

  def refused?(
        %Decimal{sign: sign, coef: coef, exp: exp},
        multiplier,
        {{:significant, bounds, _given}, increment, _mode}
      )
      when coef > 0 and exp < -6150 do
    no_increment?(increment) and
      Localize.Number.Format.Rounding.places_needed(
        bounds,
        Decimal.new(sign, coef * multiplier, exp)
      ) >
        6176
  end

  def refused?(_number, _multiplier, _rounding) do
    false
  end

  def no_increment?(%Decimal{coef: coef}) do
    coef == 0
  end

  def no_increment?(increment) do
    increment == 0
  end

  # The rounding the options, the pattern and the currency resolve to.
  def plain_rounding(
        {sign, coef, exp},
        %{
          multiplier: multiplier,
          round_nearest: increment,
          significant_digits: %{min: pattern_min_sd, max: pattern_max_sd},
          fractional_digits: %{min: pattern_min_fd, max: pattern_max_fd}
        },
        %{
          min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd,
          fractional_digits: both_fd,
          round_nearest: nearest,
          rounding_mode: mode,
          rounding_priority: priority,
          currency: currency,
          currency_digits: choice
        }
      ) do
    resolve(
      rounding_options({min_sd, max_sd}, step_given(nearest), mode, priority),
      {min_fd, max_fd, both_fd},
      {{pattern_min_sd, pattern_max_sd}, {pattern_min_fd, pattern_max_fd}, step_given(increment)},
      {currency_terms_given(currency, choice), false},
      number(sign, coef * multiplier, exp)
    )
  end

  def plain_written(
        {sign, coef, exp},
        %{
          multiplier: multiplier,
          round_nearest: increment,
          significant_digits: %{min: pattern_min_sd, max: pattern_max_sd},
          fractional_digits: %{min: pattern_min_fd, max: pattern_max_fd},
          integer_digits: %{min: pattern_min_int, max: pattern_max_int}
        },
        %{
          min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd,
          fractional_digits: both_fd,
          round_nearest: nearest,
          rounding_mode: mode,
          rounding_priority: priority,
          minimum_integer_digits: min_int,
          maximum_integer_digits: max_int,
          trailing_zero_display: trailing,
          currency: currency,
          currency_digits: choice
        }
      ) do
    number = number(sign, coef, exp)

    rounding =
      resolve(
        rounding_options({min_sd, max_sd}, step_given(nearest), mode, priority),
        {min_fd, max_fd, both_fd},
        {{pattern_min_sd, pattern_max_sd}, {pattern_min_fd, pattern_max_fd},
         step_given(increment)},
        {currency_terms_given(currency, choice), false},
        number(sign, coef * multiplier, exp)
      )

    {:ok, number,
     Localize.Number.Format.Rounding.written(
       number,
       multiplier,
       rounding,
       trailing == :strip_if_integer,
       integer_given({min_int, max_int}, {pattern_min_int, pattern_max_int})
     )}
  end

  # The digits written for a pattern with an exponent, as
  # `scientific_digits/5` says.
  def scientific_written(
        {sign, coef, exp},
        %{
          multiplier: multiplier,
          round_nearest: increment,
          scientific_rounding: precision,
          significant_digits: %{min: pattern_min_sd, max: pattern_max_sd},
          fractional_digits: %{min: pattern_min_fd, max: pattern_max_fd},
          integer_digits: %{min: pattern_min_int, max: pattern_max_int}
        },
        %{
          min_significant_digits: min_sd,
          max_significant_digits: max_sd,
          min_fractional_digits: min_fd,
          max_fractional_digits: max_fd,
          fractional_digits: both_fd,
          round_nearest: nearest,
          rounding_mode: mode,
          rounding_priority: priority,
          minimum_integer_digits: min_int,
          maximum_integer_digits: max_int,
          trailing_zero_display: trailing,
          currency: currency,
          currency_digits: choice
        }
      ) do
    number = number(sign, coef, exp)
    layout = layout_given(precision, {min_int, max_int}, {pattern_min_int, pattern_max_int})

    {rounding, exponent} =
      scientific_rounding(
        rounding_options({min_sd, max_sd}, step_given(nearest), mode, priority),
        {min_fd, max_fd, both_fd},
        {{pattern_min_sd, pattern_max_sd},
         scientific_fraction(precision, {pattern_min_fd, pattern_max_fd}), step_given(increment)},
        {currency_terms_given(currency, choice), false},
        {number, multiplier, layout}
      )

    {:ok, number,
     Localize.Number.Format.Rounding.written_scientific(
       number,
       multiplier,
       rounding,
       exponent,
       trailing == :strip_if_integer,
       layout
     )}
  end

  # A rounding priority compares the mantissa's digits at the exponent
  # written (`scientific_prioritised/26`); otherwise the options, the
  # pattern and the currency resolve the rounding and the exponent is the
  # rounded number's.
  def scientific_rounding(
        %{rounding_priority: priority} = options,
        fraction,
        pattern,
        terms,
        {number, multiplier, layout}
      )
      when priority in [:more_precision, :less_precision] do
    prioritised(options, fraction, pattern, terms, number, multiplier, layout)
  end

  def scientific_rounding(options, fraction, pattern, terms, {number, _multiplier, _layout}) do
    {resolve(options, fraction, pattern, terms, number), nil}
  end

  # TR35: "#E0" sets no precision, so a rounding priority compares ECMA-402's
  # default of zero to three fraction digits.
  def scientific_fraction(0, {0, 0}) do
    {0, 3}
  end

  def scientific_fraction(_precision, fraction) do
    fraction
  end

  # TR35: "the maximum number of integer digits, if present, specifies the
  # exponent grouping", and then "the minimum number of integer digits is
  # fixed at one". ECMA-402's `minimumIntegerDigits` pads the mantissa. A
  # maximum of zero is none.
  def layout_given(precision, {min_int, max_int}, {pattern_min_int, pattern_max_int}) do
    maximum = maximum_given(max_int, pattern_max_int)
    minimum = min(pattern_min_int, maximum)

    if maximum > minimum do
      {precision, 1, maximum, min_int || min(minimum, 1)}
    else
      {precision, max(minimum, 1), 0, min_int || minimum}
    end
  end

  def maximum_given(maximum, pattern_maximum) when maximum in [nil, 0] do
    pattern_maximum
  end

  def maximum_given(maximum, _pattern_maximum) do
    maximum
  end

  # ── The formatter's calls ──────────────────────────────────

  # `{number, options, string, calls}` for each generated number and options
  # that format, with the calls to `Rounding` as `{name, arguments, result}`.
  # A process cannot trace itself, so another formats.
  defp traced_formats({format, _, _, _, _}, count) do
    parent = self()
    formatter = spawn_link(fn -> format_requests(parent) end)
    Code.ensure_loaded!(Localize.Number.Format.Rounding)
    :erlang.trace(formatter, true, [:call])

    for {name, arity} <- @traced do
      function = {Localize.Number.Format.Rounding, name, arity}
      :erlang.trace_pattern(function, [{:_, [], [{:return_trace}]}], [:local])
    end

    for _ <- 1..count,
        number = generated_number(),
        options = [locale: :en, format: format] ++ generated_options(format),
        {:ok, string, calls} <- [traced_format(formatter, number, options)] do
      {number, options, string, calls}
    end
  end

  defp format_requests(parent) do
    receive do
      {:format, number, options} ->
        format = Enum.random([&Localize.Number.to_string/2, &Localize.Number.to_parts/2])
        send(parent, {:formatted, format.(number, options)})
        format_requests(parent)
    end
  end

  defp traced_format(formatter, number, options) do
    send(formatter, {:format, number, options})

    result =
      receive do
        {:formatted, result} -> result
      end

    reference = :erlang.trace_delivered(formatter)

    receive do
      {:trace_delivered, ^formatter, ^reference} -> :ok
    end

    calls = collected_calls(formatter, [], [])

    case result do
      {:ok, string} -> {:ok, string, calls}
      {:error, _exception} -> :error
    end
  end

  # Calls and their returns nest, so a return is the last open call's.
  defp collected_calls(formatter, open, closed) do
    receive do
      {:trace, ^formatter, :call, {_module, name, arguments}} ->
        collected_calls(formatter, [{name, arguments} | open], closed)

      {:trace, ^formatter, :return_from, _function, result} ->
        [{name, arguments} | open] = open
        collected_calls(formatter, open, [{name, arguments, result} | closed])
    after
      0 -> Enum.reverse(closed)
    end
  end

  defp generated_number do
    coefficient = Enum.random([0, 1, 5, 95, 999, 1250, 99_999, :rand.uniform(1_000_000)])
    sign = Enum.random([1, -1])

    case :rand.uniform(8) do
      1 -> sign * coefficient
      2 -> sign * Integer.pow(10, Enum.random(0..40)) * coefficient
      3 -> sign * coefficient / Enum.random([1, 8, 10, 1000, 1.0e9])
      4 -> sign * :rand.uniform() * Enum.random([1.0, 1.0e6, 1.0e300, 1.0e-300])
      5 -> Decimal.new(sign, coefficient, Enum.random(-9..9))
      6 -> Decimal.new(sign, coefficient, Enum.random([-6170, -6000, -40, 40, 6100, 6130]))
      7 -> Decimal.new(sign, :rand.uniform(Integer.pow(10, 40)), Enum.random(-45..5))
      8 -> Decimal.new(sign, 0, Enum.random([-6170, -3, 0, 7, 6179, 7000]))
    end
  end

  # Each option is given about half of the time, with values from all of its
  # range.
  defp generated_options(format) do
    places = [0, 1, 2, 3, 4, 7, 20, 6176]
    significant = [1, 2, 3, 5, 20, 21]

    [
      min_fractional_digits: places,
      max_fractional_digits: places,
      fractional_digits: places,
      min_significant_digits: significant,
      max_significant_digits: significant,
      minimum_integer_digits: [1, 2, 5, 21],
      maximum_integer_digits: [0, 1, 2, 3, 50],
      round_nearest: [0, 25, 0.05, 0.0, Decimal.new("0.25"), Decimal.new(1, 5, -6176)],
      rounding_mode: [:down, :up, :floor, :ceiling, :half_up, :half_down, :half_even],
      rounding_priority: [:auto, :more_precision, :less_precision],
      trailing_zero_display: [:auto, :strip_if_integer]
    ]
    |> Enum.filter(fn _option -> :rand.uniform(3) == 1 end)
    |> Enum.map(fn {option, values} -> {option, Enum.random([nil | values])} end)
    |> Kernel.++(generated_currency(currency_format?(format)))
  end

  defp generated_currency(true) do
    [
      currency: Enum.random([:USD, :JPY, :CHF, :KWD, :SEK, :HUF]),
      currency_digits: Enum.random([:accounting, :cash, :iso, 0, 1, 4, 6143])
    ]
  end

  defp generated_currency(false) do
    []
  end

  defp currency_format?(format) when is_atom(format) do
    format
    |> Atom.to_string()
    |> String.starts_with?(["currency", "accounting"])
  end

  defp currency_format?(format) do
    String.contains?(format, "¤")
  end

  # What is wrong with the calls that formatted a number: nothing, if every
  # digit written comes from arguments the laws take, resolved as the
  # caller's options, the currency's terms and the format say.
  defp call_failures({_format, _filled, _multiplier, :compact, _layout}, number, options, calls) do
    case Enum.filter(calls, fn {name, _, _} -> name in [:nearest, :compact] end) do
      [
        {:nearest, [decimal, given, terms], stepped},
        {:compact, [stepped, rules, given], {mantissa, _patterns, digits}}
      ] ->
        written = for {:written, arguments, _result} <- calls, do: arguments

        compact_failures({decimal, given, terms, rules}, number, options) ++
          failed(
            written: match?([_ | _], written),
            digits: Enum.all?(written, &compact_written?(&1, mantissa, digits, options))
          )

      other ->
        [{:calls, other}]
    end
  end

  defp call_failures({_format, _filled, _multiplier, _pattern, nil} = row, number, options, calls) do
    written = for {:written, arguments, _result} <- calls, do: arguments

    failed(written: match?([_ | _], written)) ++
      Enum.flat_map(written, &written_failures(row, number, options, &1))
  end

  defp call_failures(row, number, options, calls) do
    written = for {:written_scientific, arguments, _result} <- calls, do: arguments
    chosen = for {:prioritised_scientific, _arguments, result} <- calls, do: result

    failed(written: match?([_ | _], written)) ++
      Enum.flat_map(written, &scientific_failures(row, number, options, chosen, &1))
  end

  defp failed(checks) do
    for {name, false} <- checks do
      name
    end
  end

  defp compact_failures({decimal, given, terms, rules}, number, options) do
    asked = options_with(asked_options(options), asked_fraction(options))

    failed(
      number: same_value?(decimal, number),
      terms: terms == asked_terms(options),
      options:
        Map.take(%{given | round_nearest: step_given(given.round_nearest)}, Map.keys(asked)) ==
          asked,
      rules: compact_rules?(rules, 1),
      bounds: options_bounded?(asked)
    )
  end

  defp written_failures({_format, filled, multiplier, pattern, nil}, number, options, arguments) do
    [given, times, {digits, increment, mode} = rounding, strip, integer_digits] = arguments
    {least, most} = integer_digits
    asked = {asked_options(options), asked_fraction(options)}

    failed(
      number: same_value?(given, number),
      multiplier: times == multiplier,
      digits: rounding_digits?(digits),
      increment: increment?(increment),
      mode: mode?(mode),
      strip: strip == (options[:trailing_zero_display] == :strip_if_integer),
      integer: integer_bounds?(least, most) and integer_asked?(integer_digits, options),
      rounding:
        asked?(rounding, asked, pattern, {asked_terms(options), filled}, times(number, times))
    )
  end

  defp scientific_failures(row, number, options, chosen, arguments) do
    {_format, filled, multiplier, pattern, layout} = row

    [given, times, {digits, increment, mode} = rounding, exponent, strip, given_layout] =
      arguments

    {precision, leading, grouping, padding} = given_layout
    asked = {asked_options(options), asked_fraction(options)}
    terms = {asked_terms(options), filled}

    resolved =
      if options[:rounding_priority] in [:more_precision, :less_precision] do
        chosen == [{rounding, exponent}] and
          chosen == [asked_scientific(asked, pattern, terms, number, multiplier, given_layout)]
      else
        Enum.empty?(chosen) and is_nil(exponent) and asked?(rounding, asked, pattern, terms, nil)
      end

    failed(
      number: same_value?(given, number),
      multiplier: times == multiplier,
      digits: rounding_digits?(digits),
      increment: increment?(increment),
      mode: mode?(mode),
      strip: strip == (options[:trailing_zero_display] == :strip_if_integer),
      layout: layout?(precision, leading, grouping, padding),
      layout_asked: integer_given?(options) or given_layout == layout,
      rounding: resolved
    )
  end

  defp asked_scientific({options, fraction}, pattern, terms, number, multiplier, layout) do
    prioritised(options, fraction, pattern, terms, number, multiplier, layout)
  end

  # The rounding as `resolved_rounding/21` and `priority_resolved/19` say it
  # is resolved, for options they take.
  defp asked?(rounding, {options, fraction}, pattern, terms, value) do
    options_bounded?(options_with(options, fraction)) and
      if options.rounding_priority in [:more_precision, :less_precision] do
        significant = maximum_significant(significant_of(options, pattern))
        rounded = Localize.Utils.Math.round_significant(value, significant, mode_of(options))
        priority_resolved?(rounding, rounded, options, fraction, pattern, terms)
      else
        resolved?(rounding, options, fraction, pattern, terms)
      end
  end

  defp mode_of(options) do
    mode_or_default(options.rounding_mode)
  end

  defp significant_of(options, {significant, _fraction, _increment}) do
    significant_given(
      {options.min_significant_digits, options.max_significant_digits},
      significant
    )
  end

  defp options_with(options, {minimum, maximum, both}) do
    Map.merge(options, %{
      min_fractional_digits: minimum,
      max_fractional_digits: maximum,
      fractional_digits: both
    })
  end

  # What the laws require of the options.
  defp options_bounded?(options) do
    significant_bounded?(options) and fraction_bounded?(options) and
      (is_nil(options.round_nearest) or increment?(options.round_nearest)) and
      (is_nil(options.rounding_mode) or mode?(options.rounding_mode)) and
      options.rounding_priority in [nil, :auto, :more_precision, :less_precision]
  end

  defp significant_bounded?(options) do
    %{min_significant_digits: minimum, max_significant_digits: maximum} = options

    bound?(minimum, 1, 21) and bound?(maximum, 1, 21) and ordered?(minimum, maximum)
  end

  defp fraction_bounded?(options) do
    %{min_fractional_digits: minimum, max_fractional_digits: maximum} = options
    %{fractional_digits: both} = options

    bound?(minimum, 0, 6176) and bound?(maximum, 0, 6176) and bound?(both, 0, 6176) and
      (fraction_ignored?(
         options.min_significant_digits,
         options.max_significant_digits,
         options.rounding_priority
       ) or ordered?(given(minimum, both), given(maximum, both)))
  end

  # An increment `step/2` builds, or a float, which is read as one.
  defp increment?(%Decimal{sign: sign, coef: coef, exp: exp}) do
    step?(sign * coef, exp)
  end

  defp increment?(increment) do
    step?(increment, nil)
  end

  defp compact_written?(arguments, mantissa, digits, options) do
    [given, times, {written_digits, increment, written_mode}, strip, {least, most}] = arguments
    {kind, bounds, _given} = digits
    {written_kind, places, _given} = written_digits

    given == mantissa and times == 1 and increment == 0 and
      written_mode == mode_or_default(options[:rounding_mode]) and
      written_kind == :fraction and
      places == written_bounds({kind, bounds, {nil, nil, nil}}, mantissa, 0, nil) and
      rounding_digits?(written_digits) and
      strip == (options[:trailing_zero_display] == :strip_if_integer) and
      integer_bounds?(least, most)
  end

  defp asked_options(options) do
    rounding_options(
      {options[:min_significant_digits], options[:max_significant_digits]},
      asked_increment(options[:round_nearest]),
      mode_or_default(options[:rounding_mode]),
      options[:rounding_priority]
    )
  end

  # A float increment is the `Decimal` of its shortest digits, as `Options`
  # reads it, and a zero `Decimal` is none, as `step_given/1` has it.
  defp asked_increment(increment) when is_float(increment) do
    increment
    |> Localize.Number.Format.Rounding.to_decimal()
    |> step_given()
  end

  defp asked_increment(increment) do
    step_given(increment)
  end

  defp asked_fraction(options) do
    {options[:min_fractional_digits], options[:max_fractional_digits],
     options[:fractional_digits]}
  end

  defp asked_terms(options) do
    if options[:currency] do
      {:ok, currency} = Localize.Currency.currency_for_code(options[:currency], locale: :en)
      chosen_terms(currency, options[:currency_digits])
    end
  end

  defp integer_given?(options) do
    not is_nil(options[:minimum_integer_digits] || options[:maximum_integer_digits])
  end

  defp integer_asked?(integer_digits, options) do
    integer_given?(options) or integer_digits == {1, 0}
  end

  # The number given, but that one below every place written may stand for a
  # smaller one.
  defp same_value?(%Decimal{coef: 1, exp: -6190} = given, %Decimal{} = number) do
    given.sign == number.sign and first_place(number) < -6189
  end

  defp same_value?(%Decimal{} = given, number) when is_float(number) do
    given == Decimal.from_float(number)
  end

  defp same_value?(%Decimal{} = given, number) when is_integer(number) do
    given == Decimal.new(sign_of(number), abs(number), 0)
  end

  defp same_value?(given, number) do
    given === number
  end

  defp times(%Decimal{coef: coef} = number, multiplier) do
    %{number | coef: coef * multiplier}
  end

  defp times(number, multiplier) when is_integer(number) do
    Decimal.new(sign_of(number), abs(number) * multiplier, 0)
  end

  defp times(number, multiplier) do
    number
    |> Decimal.from_float()
    |> times(multiplier)
  end
end
