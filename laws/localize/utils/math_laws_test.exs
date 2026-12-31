defmodule Localize.Utils.MathLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Utils.Math

  # The compiled plural rules test `i % m` and `n % m` with
  # `Math.mod/2`, and TR35 reads `%` as the floored remainder. The laws
  # cover the integer clause, which the operands reach for every integer
  # and every `Decimal` without a fraction; the float and `Decimal`
  # clauses are cut off, so a proof must show the integer inputs never
  # reach them.
  laws "integer modulo" do
    postlude ["math_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

    cutoff Decimal
    cutoff Localize.Utils.Decimal
    cutoff Float
    cutoff &Integer.pow/2
    cutoff &Math.power_of_10/1

    # `mod/2` calls itself only from its `Decimal` clauses, through the
    # cut-off `Decimal.new/1` and `Decimal.from_float/1`.
    termination_suffix &Math.mod/2, ~LEAN"partial_fixpoint"

    law integer_remainder_in_range(number, modulus),
      requires: is_integer(number) and is_integer(modulus) and modulus > 0,
      ensures: in_range?(Math.mod(number, modulus), modulus),
      proof: ~LEAN"""
      cases number <;> cases modulus <;>
        simp [«integer_remainder_in_range:requires/2»] at requires
      rename_i a m
      have pos : 0 < m := by simpa using requires
      have nz : m ≠ 0 := by omega
      have notneg : ¬ m < 0 := by omega
      -- `Integer.floor_div/2` is Erlang's truncating `div/2`, less one
      -- when the signs differ and `rem/2` is not zero: Lean's `/`.
      have floorDiv :
          Elixir.Integer.«floor_div/2» (.integer a) (.integer m) =
            .ok (.integer (a / m)) := by
        by_cases neg : a < 0
        · have nonneg : ¬ 0 ≤ a := by omega
          by_cases divides : a % m = 0
          · have dvd : m ∣ a := Int.dvd_iff_emod_eq_zero.mpr divides
            have tmod0 : a.tmod m = 0 := by
              rw [Int.tmod_eq_emod]; simp [dvd, divides]
            simp [Elixir.Integer.«floor_div/2», neg, notneg, nz, Lynx.Except.andAlso,
              Erlang.erlang.«xor/2», tmod0, Int.tdiv_eq_ediv, dvd]
          · have ndvd : ¬ m ∣ a := fun h => divides (Int.dvd_iff_emod_eq_zero.mp h)
            have tmodNz : a.tmod m ≠ 0 := by
              rw [Int.tmod_eq_emod]; simp [ndvd, nonneg]
              have := Int.emod_lt_of_pos a pos
              omega
            simp [Elixir.Integer.«floor_div/2», neg, notneg, nz, Lynx.Except.andAlso,
              Erlang.erlang.«xor/2», tmodNz, Int.tdiv_eq_ediv, ndvd, nonneg,
              Int.sign_eq_one_of_pos pos]
        · simp [Elixir.Integer.«floor_div/2», neg, notneg, nz, Lynx.Except.andAlso,
            Erlang.erlang.«xor/2»]
          have : 0 ≤ a := by omega
          simp [Int.tdiv_eq_ediv, this]
      have lower := Int.emod_nonneg a nz
      have upper := Int.emod_lt_of_pos a pos
      have remainder : a - a / m * m = a % m := by rw [Int.emod_def, Int.mul_comm]
      rw [«integer_remainder_in_range:ensures/2», Elixir.Localize.Utils.Math.«mod/2».eq_def]
      simp [floorDiv, «in_range?/2», remainder, lower, upper, Lynx.Except.andAlso]
      """

    law mod_floors(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: floored_remainder?(Math.mod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«mod_floors:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := mod_floored a m h
      simp [«mod_floors:ensures/2», divided, checked]
      """

    law amod_adjusts(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: adjusted_remainder?(Math.amod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«amod_adjusts:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := amod_adjusted a m h
      simp [«amod_adjusts:ensures/2», divided, checked]
      """

    law div_mod_floors(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: floored?(Math.div_mod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«div_mod_floors:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := div_mod_floored a m h
      simp [«div_mod_floors:ensures/2», divided, checked]
      """

    law div_amod_adjusts(dividend, divisor),
      requires: is_integer(dividend) and is_integer(divisor) and divisor != 0,
      ensures: adjusted?(Math.div_amod(dividend, divisor), dividend, divisor),
      proof: ~LEAN"""
      simp only [«div_amod_adjusts:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, divisible⟩, nonzero⟩ := requires
      obtain ⟨a, rfl⟩ : ∃ n, dividend = .integer n := by
        cases dividend <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨m, rfl⟩ : ∃ n, divisor = .integer n := by
        cases divisor <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at divisible ⊢
      have h : m ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      obtain ⟨r, divided, checked⟩ := div_amod_adjusted a m h
      simp [«div_amod_adjusts:ensures/2», divided, checked]
      """
  end

  # A `Decimal` is within a range exactly when it has no fraction digit
  # other than zero and the integer it names is within the range, for every
  # range of either direction and any step.
  laws "within" do
    postlude ["within_lemmas"]

    cutoff Enum
    # `Range.new/3` builds an error only for a zero step.
    cutoff &Kernel.inspect/1
    cutoff &Kernel.inspect/2
    cutoff ArgumentError

    termination_suffix &Math.ten_to_the/1, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law decimal_within(sign, coef, exp, first, last, step),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and is_integer(first) and is_integer(last) and is_integer(step) and
          step != 0,
      ensures:
        Math.within(Decimal.new(sign, coef, exp), Range.new(first, last, step)) ==
          (whole?(coef, exp) and
             Math.within(named(sign, coef, exp), Range.new(first, last, step))),
      proof: ~LEAN"""
      simp only [«decimal_within:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨signed, unit⟩, integral⟩, nonneg⟩, exponent⟩, starts⟩, ends⟩, stepped⟩, nonzero⟩ :=
        requires
      obtain ⟨s, rfl⟩ : ∃ n, sign = .integer n := by
        cases sign <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at signed ⊢
      obtain ⟨c, rfl⟩ : ∃ n, coef = .integer n := by
        cases coef <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨e, rfl⟩ : ∃ n, exp = .integer n := by
        cases exp <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at exponent ⊢
      obtain ⟨f, rfl⟩ : ∃ n, first = .integer n := by
        cases first <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at starts ⊢
      obtain ⟨l, rfl⟩ : ∃ n, last = .integer n := by
        cases last <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at ends ⊢
      obtain ⟨st, rfl⟩ : ∃ n, step = .integer n := by
        cases step <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at stepped ⊢
      have unit' : s = 1 ∨ s = -1 := by
        simp [Lynx.Except.orElse, Erlang.erlang.«==/2»] at unit
        by_cases one : s = 1
        · exact Or.inl one
        · simp [one] at unit
          exact Or.inr unit
      obtain ⟨m, rfl⟩ : ∃ m : Nat, c = m := by
        simp [Erlang.erlang.«>=/2», isGE_decide] at nonneg
        exact ⟨c.toNat, by omega⟩
      have h : st ≠ 0 := by simpa [Erlang.erlang.«/=/2»] using nonzero
      exact decimal_within_holds s unit' m e f l st h
      """
  end

  # `increment?/5` decides from the digits a rounding discards whether the
  # kept digits move to the neighbour further from zero. Read as an integer,
  # the discarded digits are `discarded` units of `1 / scale` of the kept
  # place, so they are below, at or above one half as `2 * discarded` is
  # below, equal to or above `scale`; each mode is defined on that.
  # `power_of_10/1` is ten to every non-negative power, across its table
  # and the `Integer.pow/2` past it. `power/2` on an integer and a
  # non-negative integer power, which the short formatter scales by, is
  # the product of `power` copies of the base. A negative power is the
  # float `1 / Integer.pow(base, -power)`, which raises past the float
  # range, so it is not covered; nor is a `Decimal` base, which rounds
  # each product to the `Decimal` context Lynx cannot read, or a float.
  laws "power of ten" do
    postlude ["power_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

    cutoff Decimal
    cutoff Localize.Utils.Decimal
    cutoff Float
    # An infinite `Decimal` exponent raises.
    cutoff ArgumentError
    # A `Decimal` base no float holds is split at its exponent.
    cutoff &Math.coef_exponent/1

    termination_suffix &Math.power_of_10/1, ~LEAN"partial_fixpoint"
    termination_suffix &Math.power/2, ~LEAN"partial_fixpoint"
    termination_suffix &Math.do_power/3, ~LEAN"partial_fixpoint"
    termination_suffix &Math.mod/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.product/2, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law power_of_10_is_power(power),
      requires: is_integer(power) and power >= 0,
      ensures: Math.power_of_10(power) == ten_to(power),
      proof: ~LEAN"""
      simp only [«power_of_10_is_power:requires/1», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨integer, nonneg⟩ := requires
      obtain ⟨n, rfl⟩ : ∃ n, power = .integer n := by
        cases power <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer ⊢
      simp [Erlang.erlang.«>=/2»] at nonneg
      have positive_power : 0 ≤ n := by
        rcases Int.lt_or_le n 0 with lt | le
        · exact absurd (Int.compare_eq_lt.mpr lt) nonneg
        · exact le
      obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le positive_power
      simp [«power_of_10_is_power:ensures/1», power_of_10_eval, ten_to_power, Erlang.erlang.«==/2»]
      """

    law integer_power(base, power),
      requires: is_integer(base) and is_integer(power) and power >= 0,
      ensures: Math.power(base, power) == product(base, power),
      proof: ~LEAN"""
      simp only [«integer_power:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨integral, powered⟩, nonneg⟩ := requires
      obtain ⟨b, rfl⟩ : ∃ n, base = .integer n := by
        cases base <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integral ⊢
      obtain ⟨n, rfl⟩ : ∃ n, power = .integer n := by
        cases power <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at powered ⊢
      simp [Erlang.erlang.«>=/2»] at nonneg
      have positive_power : 0 ≤ n := by
        rcases Int.lt_or_le n 0 with lt | le
        · exact absurd (Int.compare_eq_lt.mpr lt) nonneg
        · exact le
      obtain ⟨k, rfl⟩ := Int.eq_ofNat_of_zero_le positive_power
      simp [«integer_power:ensures/2», power_nonneg, product_eval, Erlang.erlang.«==/2»]
      """
  end

  laws "rounding table" do
    postlude ["rounding_lemmas"]

    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"

    law round_digit_list_carries(digits, round_at, positive, mode),
      requires:
        digits?(digits) and is_integer(round_at) and round_at >= 0 and is_boolean(positive) and
          mode?(mode),
      ensures:
        carried?(
          Math.round_digit_list(digits, round_at, positive, mode),
          take(digits, round_at + 1),
          drop(digits, round_at + 1),
          positive,
          mode
        ),
      proof: ~LEAN"""
      simp only [«round_digit_list_carries:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨listed, integer⟩, nonneg⟩, boolean⟩, moded⟩ := requires
      obtain ⟨d, rfl, bounds⟩ := digits_of digits (by simpa [Lynx.Term.true] using listed)
      obtain ⟨n, rfl⟩ : ∃ n, round_at = .integer n := by
        cases round_at <;> simp [Erlang.erlang.«is_integer/1», Lynx.Term.false] at integer ⊢
      simp [Erlang.erlang.«>=/2»] at nonneg
      have positive_place : 0 ≤ n := by
        rcases Int.lt_or_le n 0 with lt | le
        · exact absurd (Int.compare_eq_lt.mpr lt) nonneg
        · exact le
      obtain ⟨c, rfl⟩ := Int.eq_ofNat_of_zero_le positive_place
      obtain ⟨b, rfl⟩ := boolean_of positive (by simpa [Lynx.Term.true] using boolean)
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact carries_holds d c b m bounds named
      """

    law increment_follows_mode(positive, least_sig, tie, rest, mode),
      requires:
        is_boolean(positive) and digit?(least_sig) and digit?(tie) and digits?(rest) and
          mode?(mode),
      ensures:
        Math.increment?(positive, least_sig, tie, rest, mode) ==
          away?(
            mode,
            positive,
            least_sig,
            digits_value([tie | rest], 0),
            ten_to(length(rest) + 1)
          ),
      proof: ~LEAN"""
      simp only [«increment_follows_mode:requires/5», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨boolean, kept⟩, tied⟩, discarded⟩, moded⟩ := requires
      obtain ⟨b, rfl⟩ := boolean_of positive (by simpa [Lynx.Term.true] using boolean)
      obtain ⟨ls, rfl, -, -⟩ := digit_of least_sig (by simpa [Lynx.Term.true] using kept)
      obtain ⟨t, rfl, tlo, thi⟩ := digit_of tie (by simpa [Lynx.Term.true] using tied)
      obtain ⟨r, rfl, bounds⟩ := digits_of rest (by simpa [Lynx.Term.true] using discarded)
      obtain ⟨m, rfl, named⟩ := mode_of mode (by simpa [Lynx.Term.true] using moded)
      exact increment_holds b ls t r m ⟨tlo, thi⟩ bounds named
      """
  end

  # `coef_exponent/1` writes a number as a mantissa and a power of ten,
  # which `log/1` and the scientific formatter read. For every finite
  # `Decimal` other than zero the mantissa keeps the sign, lies in
  # `[1, 10)` and, times ten to the exponent, is the value; zero is a
  # zero mantissa at exponent zero. The values are compared in integers:
  # `same_value?/4` scales the coefficient at the larger exponent down.
  # An integer's mantissa is a float and a float reads its shortest
  # digits through `String`, so neither is covered.
  laws "normal form" do
    postlude ["coef_exponent_lemmas", "maybe_integer_lemmas"]
    # `Localize.Utils.Float.to_decimal/1` is proven in its own group.
    cutoff &Localize.Utils.Float.to_decimal/1

    cutoff Enum
    cutoff String
    cutoff ArgumentError
    cutoff String.Chars
    cutoff &Kernel.inspect/1
    cutoff &Kernel.inspect/2
    cutoff &Localize.Utils.Digits.to_float/1

    termination_suffix &Localize.Utils.Digits.to_digits/1, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.digits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Integer.undigits/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Digits.integer_value/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Utils.Decimal.strip_trailing_zeros/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.ten_to/1, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"

    law decimal_normal_form(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures: normalized?(Math.coef_exponent(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_normal_form:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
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
      exact normal_form_holds s unit' m e
      """

    # `maybe_integer/1` turns a `Decimal` whose value is a whole number into
    # that integer, and returns any other `Decimal` as it is.
    law maybe_integer_value(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp),
      ensures:
        Math.maybe_integer(Decimal.new(sign, coef, exp)) == integral_value(sign, coef, exp),
      proof: ~LEAN"""
      simp only [«maybe_integer_value:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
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
      exact maybe_integer_holds s unit' m e
      """
  end

  # `float_to_ratio/2` expands the float's exact value numerator ⁄
  # denominator as a continued fraction in integers. The expansion stops at
  # a convergent p ⁄ q whose error, rest ⁄ (q · (q · whole + q0 · rest)),
  # is known exactly, and the ratio chosen from it is reduced, within the
  # limit, and no farther from the value than that convergent.
  laws "continued fraction" do
    postlude ["continued_fraction_lemmas"]

    termination_suffix &Math.expand/6, ~LEAN"partial_fixpoint"
    termination_suffix &Math.nearest_semi_convergent/5, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.coprime?/2, ~LEAN"partial_fixpoint"

    law expansion_bounded(
          numerator,
          denominator,
          iterations,
          epsilon_numerator,
          epsilon_denominator,
          limit
        ),
        requires:
          is_integer(numerator) and is_integer(denominator) and denominator > 0 and
            is_integer(iterations) and iterations > 0 and is_integer(epsilon_numerator) and
            is_integer(epsilon_denominator) and epsilon_denominator > 0 and
            (is_nil(limit) or (is_integer(limit) and limit > 0)),
        ensures:
          expansion_bounded?(
            Math.expansion(
              {numerator, denominator},
              iterations,
              {epsilon_numerator, epsilon_denominator},
              limit
            ),
            numerator,
            denominator,
            epsilon_numerator,
            epsilon_denominator,
            limit
          ),
        proof: ~LEAN"""
        exact expansion_law _ _ _ _ _ _ requires
        """

    law ratio_chosen(
          numerator,
          denominator,
          iterations,
          epsilon_numerator,
          epsilon_denominator,
          limit
        ),
        requires:
          is_integer(numerator) and is_integer(denominator) and denominator > 0 and
            is_integer(iterations) and is_integer(epsilon_numerator) and
            is_integer(epsilon_denominator) and epsilon_denominator > 0 and
            (is_nil(limit) or (is_integer(limit) and limit > 0)),
        ensures:
          ratio_chosen?(
            Math.rational_ratio(
              {numerator, denominator},
              iterations,
              {epsilon_numerator, epsilon_denominator},
              limit
            ),
            Math.expansion(
              {numerator, denominator},
              iterations,
              {epsilon_numerator, epsilon_denominator},
              limit
            ),
            numerator,
            denominator,
            iterations,
            epsilon_numerator,
            epsilon_denominator,
            limit
          ),
        proof: ~LEAN"""
        exact ratio_law _ _ _ _ _ _ requires
        """
  end

  def integral_value(sign, coef, exp) when exp >= 0 do
    sign * coef * ten_to(exp)
  end

  def integral_value(sign, coef, exp) do
    if rem(coef, ten_to(-exp)) == 0 do
      sign * div(coef, ten_to(-exp))
    else
      Decimal.new(sign, coef, exp)
    end
  end

  def product(base, count) when count > 0 do
    base * product(base, count - 1)
  end

  def product(_base, _count) do
    1
  end

  def normalized?({%Decimal{sign: mantissa_sign, coef: 0, exp: 0}, 0}, sign, 0, _exp) do
    mantissa_sign == sign
  end

  def normalized?(
        {%Decimal{sign: mantissa_sign, coef: mantissa, exp: shift}, exponent},
        sign,
        coef,
        exp
      )
      when coef > 0 do
    mantissa_sign == sign and unit?(mantissa, shift) and
      same_value?(mantissa, shift + exponent, coef, exp)
  end

  def normalized?(_normal_form, _sign, _coef, _exp) do
    false
  end

  def unit?(mantissa, shift) when shift >= 0 do
    value = mantissa * ten_to(shift)
    1 <= value and value < 10
  end

  def unit?(mantissa, shift) do
    ten_to(-shift) <= mantissa and mantissa < 10 * ten_to(-shift)
  end

  def same_value?(left, left_exp, right, right_exp) when left_exp >= right_exp do
    left * ten_to(left_exp - right_exp) == right
  end

  def same_value?(left, left_exp, right, right_exp) do
    left == right * ten_to(right_exp - left_exp)
  end

  # The kept digits spell the digits up to the rounding position plus one
  # when the mode rounds away from zero, and a carry past the first digit
  # makes them one digit longer, exactly when they reach `10^count`.
  def carried?({rounded, carried}, kept, discarded, positive, mode) do
    value = digits_value(kept, 0) + bump(kept, discarded, positive, mode)

    digits?(rounded) and digits_value(rounded, 0) == value and
      length(rounded) == length(kept) + carry_digit(carried) and
      carried == (value == ten_to(length(kept)))
  end

  def bump(kept, [tie | rest], positive, mode) do
    if Math.increment?(positive, last(kept), tie, rest, mode) do
      1
    else
      0
    end
  end

  def bump(_kept, [], _positive, _mode) do
    0
  end

  def carry_digit(true) do
    1
  end

  def carry_digit(false) do
    0
  end

  def last([digit]) do
    digit
  end

  def last([_digit | digits]) do
    last(digits)
  end

  def take(_digits, count) when count <= 0 do
    []
  end

  def take([], _count) do
    []
  end

  def take([digit | digits], count) do
    [digit | take(digits, count - 1)]
  end

  def drop(digits, count) when count <= 0 do
    digits
  end

  def drop([], _count) do
    []
  end

  def drop([_digit | digits], count) do
    drop(digits, count - 1)
  end

  def digit?(digit) do
    is_integer(digit) and digit >= 0 and digit <= 9
  end

  def digits?([]) do
    true
  end

  def digits?([digit | digits]) do
    digit?(digit) and digits?(digits)
  end

  def digits_value([], value) do
    value
  end

  def digits_value([digit | digits], value) do
    digits_value(digits, value * 10 + digit)
  end

  def mode?(mode) do
    mode == :down or mode == :up or mode == :ceiling or mode == :floor or mode == :half_up or
      mode == :half_down or mode == :half_even
  end

  def away?(:down, _positive, _least_sig, _discarded, _scale) do
    false
  end

  def away?(:up, _positive, _least_sig, discarded, _scale) do
    discarded > 0
  end

  def away?(:ceiling, positive, _least_sig, discarded, _scale) do
    positive and discarded > 0
  end

  def away?(:floor, positive, _least_sig, discarded, _scale) do
    not positive and discarded > 0
  end

  def away?(:half_up, _positive, _least_sig, discarded, scale) do
    2 * discarded >= scale
  end

  def away?(:half_down, _positive, _least_sig, discarded, scale) do
    2 * discarded > scale
  end

  def away?(:half_even, _positive, least_sig, discarded, scale) do
    2 * discarded > scale or (2 * discarded == scale and rem(least_sig, 2) == 1)
  end

  # `coef * 10^exp` has no fraction digit other than zero.
  def whole?(coef, exp) do
    exp >= 0 or rem(coef, ten_to(-exp)) == 0
  end

  # The integer part of `sign * coef * 10^exp`.
  def named(sign, coef, exp) do
    if exp >= 0 do
      sign * coef * ten_to(exp)
    else
      sign * div(coef, ten_to(-exp))
    end
  end

  def ten_to(power) when power > 0 do
    10 * ten_to(power - 1)
  end

  def ten_to(_power) do
    1
  end

  # `div_mod/2` divides with floor: the quotient and remainder rebuild the
  # dividend, and the remainder is `mod/2`'s, so it takes the sign of the
  # divisor.
  def floored?({quotient, remainder}, dividend, divisor) do
    quotient * divisor + remainder == dividend and remainder == Math.mod(dividend, divisor) and
      floored_range?(remainder, divisor)
  end

  def floored_range?(remainder, divisor) when divisor > 0 do
    remainder >= 0 and remainder < divisor
  end

  def floored_range?(remainder, divisor) do
    remainder <= 0 and remainder > divisor
  end

  # A remainder congruent to the dividend in the floored range is the
  # floored remainder: no other value in that range is congruent.
  def floored_remainder?(remainder, dividend, divisor) do
    rem(dividend - remainder, divisor) == 0 and floored_range?(remainder, divisor)
  end

  # The same, in the range `amod/2` uses, where the divisor stands for zero.
  def adjusted_remainder?(remainder, dividend, divisor) do
    rem(dividend - remainder, divisor) == 0 and adjusted_range?(remainder, divisor)
  end

  # `div_amod/2` gives the divisor in place of a zero remainder, and one
  # less in the quotient, so the remainder is `amod/2`'s.
  def adjusted?({quotient, remainder}, dividend, divisor) do
    quotient * divisor + remainder == dividend and remainder == Math.amod(dividend, divisor) and
      adjusted_range?(remainder, divisor)
  end

  def adjusted_range?(remainder, divisor) when divisor > 0 do
    remainder > 0 and remainder <= divisor
  end

  def adjusted_range?(remainder, divisor) do
    remainder < 0 and remainder >= divisor
  end

  def in_range?(remainder, modulus) do
    is_integer(remainder) and remainder >= 0 and remainder < modulus
  end

  # Where the expansion of numerator ⁄ denominator stopped: the last
  # convergent p ⁄ q, the one before it p0 ⁄ q0 and the fraction left
  # rest ⁄ whole, with |numerator ⁄ denominator - p ⁄ q| equal to
  # rest ⁄ (q · (q · whole + q0 · rest)), and why it stopped.
  def expansion_bounded?(
        {:done, p, q, p0, q0, rest, whole, left},
        numerator,
        denominator,
        epsilon_numerator,
        epsilon_denominator,
        limit
      ) do
    convergent_state?({p, q, p0, q0, rest, whole}, numerator, denominator) and
      within?(q, limit) and
      (rest == 0 or left < 1 or rest * epsilon_denominator < epsilon_numerator * whole)
  end

  def expansion_bounded?(
        {:limited, p, q, p0, q0, term, rest, whole},
        numerator,
        denominator,
        _epsilon_numerator,
        _epsilon_denominator,
        limit
      ) do
    convergent_state?({p, q, p0, q0, rest, whole}, numerator, denominator) and rest > 0 and
      term == div(whole, rest) and is_integer(limit) and q <= limit and term * q + q0 > limit
  end

  def expansion_bounded?(
        _expansion,
        _numerator,
        _denominator,
        _epsilon_numerator,
        _epsilon_denominator,
        _limit
      ) do
    false
  end

  def convergent_state?({p, q, p0, q0, rest, whole}, numerator, denominator) do
    q >= 1 and q0 >= 0 and rest >= 0 and rest < whole and abs(p * q0 - p0 * q) == 1 and
      abs(numerator * q - p * denominator) * (q * whole + q0 * rest) == denominator * rest
  end

  # The ratio chosen is reduced, its denominator within the limit, and it
  # is no farther from the fraction than the expansion's last convergent,
  # or it is 0 ⁄ 1 for no iterations or a fraction within the tolerance of
  # zero.
  def ratio_chosen?(
        {p, q},
        expansion,
        numerator,
        denominator,
        iterations,
        epsilon_numerator,
        epsilon_denominator,
        limit
      ) do
    q >= 1 and coprime?(p, q) and within?(q, limit) and
      ((p == 0 and q == 1 and
          (iterations < 1 or
             abs(numerator) * epsilon_denominator < epsilon_numerator * denominator)) or
         no_farther_than_convergent?({p, q}, expansion, numerator, denominator))
  end

  def no_farther_than_convergent?(
        {p, q},
        {:done, convergent_p, convergent_q, _p0, _q0, _rest, _whole, _left},
        numerator,
        denominator
      ) do
    abs(numerator * q - p * denominator) * convergent_q <=
      abs(numerator * convergent_q - convergent_p * denominator) * q
  end

  def no_farther_than_convergent?(
        {p, q},
        {:limited, convergent_p, convergent_q, _p0, _q0, _term, _rest, _whole},
        numerator,
        denominator
      ) do
    abs(numerator * q - p * denominator) * convergent_q <=
      abs(numerator * convergent_q - convergent_p * denominator) * q
  end

  def no_farther_than_convergent?(_ratio, _expansion, _numerator, _denominator) do
    false
  end

  def within?(_denominator, nil) do
    true
  end

  def within?(denominator, limit) do
    denominator <= limit
  end

  # Euclid's algorithm ends in a unit exactly when the two integers share
  # no factor.
  def coprime?(left, 0) do
    abs(left) == 1
  end

  def coprime?(left, right) do
    coprime?(right, rem(left, right))
  end
end
