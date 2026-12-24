defmodule Localize.Unit.ExactLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Unit.Conversion.Exact

  # A unit conversion is exact rational arithmetic on `{numerator,
  # denominator}` pairs with a positive denominator, rounded once when the
  # quantity becomes a number again. These laws prove the arithmetic exact:
  # each operation's result names the rational number the operation
  # defines, whatever terms its operands are written in.
  laws "ratio arithmetic" do
    postlude ["ratio_lemmas"]

    termination_suffix &Integer.gcd_positive/2, ~LEAN"partial_fixpoint"

    law ratio_sum(numerator_1, denominator_1, numerator_2, denominator_2),
      requires:
        is_integer(numerator_1) and is_integer(denominator_1) and denominator_1 > 0 and
          is_integer(numerator_2) and is_integer(denominator_2) and denominator_2 > 0,
      ensures:
        names?(
          Exact.add({numerator_1, denominator_1}, {numerator_2, denominator_2}),
          numerator_1 * denominator_2 + numerator_2 * denominator_1,
          denominator_1 * denominator_2
        ),
      proof: ~LEAN"""
      simp only [«ratio_sum:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨i1, i2⟩, p1⟩, i3⟩, i4⟩, p2⟩ := requires
      obtain ⟨a, b, c, d, rfl, rfl, rfl, rfl, hb, hd⟩ := ratio_requires i1 i2 p1 i3 i4 p2
      obtain ⟨n', d', h, pos, eq⟩ := add_names a b c d hb hd
      simp [«ratio_sum:ensures/4», h, names_model, pos, eq]
      """

    law ratio_difference(numerator_1, denominator_1, numerator_2, denominator_2),
      requires:
        is_integer(numerator_1) and is_integer(denominator_1) and denominator_1 > 0 and
          is_integer(numerator_2) and is_integer(denominator_2) and denominator_2 > 0,
      ensures:
        names?(
          Exact.subtract({numerator_1, denominator_1}, {numerator_2, denominator_2}),
          numerator_1 * denominator_2 - numerator_2 * denominator_1,
          denominator_1 * denominator_2
        ),
      proof: ~LEAN"""
      simp only [«ratio_difference:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨i1, i2⟩, p1⟩, i3⟩, i4⟩, p2⟩ := requires
      obtain ⟨a, b, c, d, rfl, rfl, rfl, rfl, hb, hd⟩ := ratio_requires i1 i2 p1 i3 i4 p2
      obtain ⟨n', d', h, pos, eq⟩ := add_names a b (-c) d hb hd
      simp [«ratio_difference:ensures/4», Elixir.Localize.Unit.Conversion.Exact.«subtract/2», h, names_model, pos]
      rw [eq, Int.neg_mul, Int.sub_eq_add_neg]
      """

    law ratio_product(numerator_1, denominator_1, numerator_2, denominator_2),
      requires:
        is_integer(numerator_1) and is_integer(denominator_1) and denominator_1 > 0 and
          is_integer(numerator_2) and is_integer(denominator_2) and denominator_2 > 0,
      ensures:
        names?(
          Exact.multiply({numerator_1, denominator_1}, {numerator_2, denominator_2}),
          numerator_1 * numerator_2,
          denominator_1 * denominator_2
        ),
      proof: ~LEAN"""
      simp only [«ratio_product:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨i1, i2⟩, p1⟩, i3⟩, i4⟩, p2⟩ := requires
      obtain ⟨a, b, c, d, rfl, rfl, rfl, rfl, hb, hd⟩ := ratio_requires i1 i2 p1 i3 i4 p2
      simp [«ratio_product:ensures/4», Elixir.Localize.Unit.Conversion.Exact.«multiply/2», names_model,
        Int.mul_pos hb hd]
      """

    # A divisor is a conversion factor, which is positive.
    law ratio_quotient(numerator_1, denominator_1, numerator_2, denominator_2),
      requires:
        is_integer(numerator_1) and is_integer(denominator_1) and denominator_1 > 0 and
          is_integer(numerator_2) and numerator_2 > 0 and is_integer(denominator_2) and
          denominator_2 > 0,
      ensures:
        names?(
          Exact.divide({numerator_1, denominator_1}, {numerator_2, denominator_2}),
          numerator_1 * denominator_2,
          denominator_1 * numerator_2
        ),
      proof: ~LEAN"""
      simp only [«ratio_quotient:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨i1, i2⟩, p1⟩, i3⟩, pc⟩, i4⟩, p2⟩ := requires
      obtain ⟨a, b, c, d, rfl, rfl, rfl, rfl, hb, hd⟩ := ratio_requires i1 i2 p1 i3 i4 p2
      have hc : 0 < c := by simpa [Lynx.Term.true] using pc
      simp [«ratio_quotient:ensures/4», Elixir.Localize.Unit.Conversion.Exact.«divide/2», names_model,
        Int.mul_pos hb hc]
      """

    law ratio_order(numerator_1, denominator_1, numerator_2, denominator_2),
      requires:
        is_integer(numerator_1) and is_integer(denominator_1) and denominator_1 > 0 and
          is_integer(numerator_2) and is_integer(denominator_2) and denominator_2 > 0,
      ensures:
        Exact.compare({numerator_1, denominator_1}, {numerator_2, denominator_2}) ==
          ordered(numerator_1 * denominator_2, numerator_2 * denominator_1),
      proof: ~LEAN"""
      simp only [«ratio_order:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨i1, i2⟩, p1⟩, i3⟩, i4⟩, p2⟩ := requires
      obtain ⟨a, b, c, d, rfl, rfl, rfl, rfl, hb, hd⟩ := ratio_requires i1 i2 p1 i3 i4 p2
      rw [«ratio_order:ensures/4»]
      simp only [bind, Except.bind, Erlang.erlang.«*/2_integers», ordered_model]
      rw [Elixir.Localize.Unit.Conversion.Exact.«compare/2»]
      by_cases h1 : a * d < c * b
      · simp [Erlang.erlang.«</2», h1, Int.compare_eq_lt.mpr h1, Erlang.erlang.«==/2», Lynx.Term.equal]
      · have n1 : ¬ compare (a * d) (c * b) = .lt := by rw [Int.compare_eq_lt]; exact h1
        by_cases h2 : c * b < a * d
        · simp [Erlang.erlang.«</2», h1, h2, n1, Ordering.isLT_iff_eq_lt, Ordering.isGT_iff_eq_gt,
            Int.compare_eq_gt.mpr h2]
        · have n2 : ¬ compare (a * d) (c * b) = .gt := by rw [Int.compare_eq_gt]; exact h2
          simp [Erlang.erlang.«</2», h1, h2, n1, n2, Ordering.isLT_iff_eq_lt, Ordering.isGT_iff_eq_gt]
      """
  end

  # An integer, and a finite `Decimal`, is the ratio it names, exactly. A
  # `Decimal` whose exponent is past 20000 either way is refused, since no
  # conversion brings it back within Decimal's range, and the law does not
  # cover it: the error is built by a function it cuts off.
  laws "decimal ratio" do
    postlude ["decimal_ratio_lemmas"]

    cutoff &Localize.Utils.Helpers.invalid_value/2
    cutoff &Localize.Utils.Float.to_decimal/1

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    # A float is read as the `Decimal` `Localize.Utils.Float.to_decimal/1` gives it.
    termination_suffix &Exact.from_number/1, ~LEAN"partial_fixpoint"

    law integer_ratio(integer),
      requires: is_integer(integer),
      ensures: names?(Exact.from_number(integer), integer, 1),
      proof: ~LEAN"""
      simp only [«integer_ratio:requires/1», Lynx.Term.true] at requires
      obtain ⟨n, rfl⟩ := integer_of requires
      rw [«integer_ratio:ensures/1», Elixir.Localize.Unit.Conversion.Exact.«from_number/1».eq_def]
      simp [«names?/3», names_model]
      """

    law decimal_ratio(sign, coef, exp),
      requires:
        is_integer(sign) and (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and
          is_integer(exp) and exp <= 20_000 and exp >= -20_000,
      ensures: decimal_named?(Exact.from_number(Decimal.new(sign, coef, exp)), sign, coef, exp),
      proof: ~LEAN"""
      simp only [«decimal_ratio:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨i1, unit⟩, i2⟩, nonneg⟩, i3⟩, hi⟩, lo⟩ := requires
      obtain ⟨s, rfl⟩ := integer_of i1
      obtain ⟨c, rfl⟩ := integer_of i2
      obtain ⟨e, rfl⟩ := integer_of i3
      have hs : s = 1 ∨ s = -1 := by
        by_cases h1 : s = 1
        · exact Or.inl h1
        · by_cases h2 : s = -1
          · exact Or.inr h2
          · simp [Lynx.Except.orElse, h1, h2, Lynx.Term.false] at unit
      have hc : 0 ≤ c := by simpa [isGE_decide] using nonneg
      have hhi : e ≤ 20000 := by
        simp [Erlang.erlang.«=</2»] at hi
        rw [Int.compare_eq_gt] at hi; omega
      have hlo : -20000 ≤ e := by simpa [isGE_decide] using lo
      rw [«decimal_ratio:ensures/3»]
      simp only [bind, Except.bind, decimal_new_eval s c e hs hc, from_number_decimal s c e hlo hhi]
      have pe : ∀ k : Int, 0 ≤ k → Integer.«pow/2» (Lynx.Term.integer 10) (Lynx.Term.integer k) = .ok (.integer ((10 : Int) ^ k.toNat)) := by
        intro k hk
        have := pow_ten k.toNat
        rwa [Int.toNat_of_nonneg hk] at this
      have pos : ∀ k : Nat, (0 : Int) < 10 ^ k := fun k => Int.pow_pos (by decide)
      by_cases c0 : c = 0
      · subst c0
        by_cases neg : e < 0
        · have nge : ¬ (0 ≤ e) := by omega
          simp [«decimal_named?/4», Lynx.Except.guard, isGE_decide, nge, pe (-e) (by omega), «names?/3», names_model]
        · have ge : 0 ≤ e := by omega
          simp [«decimal_named?/4», Lynx.Except.guard, isGE_decide, ge, pe e ge, «names?/3», names_model]
      · by_cases neg : e < 0
        · have nge : ¬ (0 ≤ e) := by omega
          simp [c0, neg, «decimal_named?/4», Lynx.Except.guard, isGE_decide, nge, pe (-e) (by omega), «names?/3», names_model, pos]
        · have ge : 0 ≤ e := by omega
          simp [c0, neg, «decimal_named?/4», Lynx.Except.guard, isGE_decide, ge, pe e ge, «names?/3», names_model]
      """
  end

  # A ratio becomes a `Decimal` once, at the end of a conversion. One with a
  # finite decimal expansion is written with every digit. Any other is the
  # nearest decimal of 34 significant digits, whatever the caller's
  # `Decimal.Context`. `Exact.to_decimal/1` returns this `Decimal`, or an
  # error when it is past Decimal's exponent range.
  laws "ratio to decimal" do
    postlude ["ratio_decimal_lemmas"]

    termination_suffix &Integer.gcd_positive/2, ~LEAN"partial_fixpoint"
    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Exact.digits/2, ~LEAN"partial_fixpoint"
    termination_suffix &Exact.strip_factor/3, ~LEAN"partial_fixpoint"

    law decimal_rounded(numerator, denominator),
      requires: is_integer(numerator) and is_integer(denominator) and denominator > 0,
      ensures: rounded?(Exact.rounded_decimal({numerator, denominator}), numerator, denominator),
      proof: ~LEAN"""
      simp only [«decimal_rounded:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨i1, i2⟩, p⟩ := requires
      obtain ⟨n, rfl⟩ := integer_of i1
      obtain ⟨d, rfl⟩ := integer_of i2
      have hd : 0 < d := by simpa using p
      rw [«decimal_rounded:ensures/2»]
      by_cases n0 : n = 0
      · subst n0
        simp only [bind, Except.bind, Elixir.Localize.Unit.Conversion.Exact.«rounded_decimal/1»,
          decimal_new_eval 1 0 0 (Or.inl rfl) (by decide)]
        exact rounded_holds 1 0 0 0 d (Or.inl rfl) (by decide) hd (Or.inl (by simp [exactP]))
      · obtain ⟨g, j, k, hl, rfl, rfl, hg, hk, cop⟩ := lowest_terms_model n d hd
        have hj : j ≠ 0 := by intro h; subst h; simp at n0
        obtain ⟨odd, t, h2, ht, ek, ho, n2⟩ := strip_model _ k 2 0 rfl hk (by decide)
        obtain ⟨R, f, h5, hf, eo, hR, n5⟩ := strip_model _ odd 5 0 rfl ho (by decide)
        rw [show (0 : Int) + t = (t.toNat : Int) by omega] at h2
        rw [show (0 : Int) + f = (f.toNat : Int) by omega] at h5
        have pre : Elixir.Localize.Unit.Conversion.Exact.«rounded_decimal/1» (.tuple #[.integer (g * j), .integer (g * k)]) =
            (if R = 1 then Elixir.Localize.Unit.Conversion.Exact.«finite_decimal/3» (.integer j) (.integer t.toNat) (.integer f.toNat)
             else Elixir.Localize.Unit.Conversion.Exact.«nearest_decimal/2» (.integer j) (.integer k)) := by
          have nz : ∀ x, Lynx.Term.tuple #[.integer (g * j), .integer (g * k)] ≠ Lynx.Term.tuple ⟨[.integer 0, x]⟩ := by
            intro x hx; simp at hx; omega
          rw [Elixir.Localize.Unit.Conversion.Exact.«rounded_decimal/1».eq_2 _ nz]
          simp only [bind, Except.bind, hl, h2, h5, Erlang.erlang.«==/2_integers»]
          by_cases r1 : R = 1
          · simp [r1, Lynx.Term.true]
          · simp [r1, Lynx.Term.false]
        simp only [bind, Except.bind, pre]
        by_cases r1 : R = 1
        · subst r1
          simp only [ite_true, finite_eval]
          refine rounded_holds _ _ _ _ _ (sign_unit j) ?_ (Int.mul_pos hg hk) (Or.inl ?_)
          · exact Int.mul_nonneg (Int.mul_nonneg (Int.natCast_nonneg _) (Int.le_of_lt (Int.pow_pos (by decide))))
              (Int.le_of_lt (Int.pow_pos (by decide)))
          · rw [ek]; exact finite_exact g j t f odd t.toNat f.toNat eo
        · obtain ⟨C, E, hn, c1, c2, near⟩ := nearest_model j k hj hk
          simp only [r1, ite_false, hn]
          refine rounded_holds _ _ _ _ _ (sign_unit j) (by omega) (Int.mul_pos hg hk) (Or.inr ⟨?_, c1, c2, ?_⟩)
          · have n2' : ¬ (2 : Int) ∣ R := fun h => n2 (by rw [eo]; exact Int.dvd_trans h ⟨_, rfl⟩)
            exact not_finite g j k R odd t.toNat f.toNat _ hg hR r1 cop ek eo n2' n5
          · exact near_scale _ _ _ _ _ hg near
      """
  end

  # A ratio becomes a float once, at the end of a conversion. Past the
  # exact integers, where the quotient is a single IEEE division,
  # `Exact.nearest_float/1` writes the float from these fields: the nearest
  # normal float, ties to even, or `:outside` when the ratio rounds below the
  # smallest normal float or to 2^1024 or more.
  laws "ratio to float" do
    postlude ["ratio_float_lemmas"]

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"

    law float_rounded(numerator, denominator),
      requires:
        is_integer(numerator) and is_integer(denominator) and numerator > 0 and denominator > 0,
      ensures:
        float_nearest?(Exact.float_fields({numerator, denominator}), numerator, denominator),
      proof: ~LEAN"""
      simp only [«float_rounded:requires/2», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨i1, i2⟩, p1⟩, p2⟩ := requires
      obtain ⟨n, rfl⟩ := integer_of i1
      obtain ⟨d, rfl⟩ := integer_of i2
      have hn : 0 < n := by simpa using p1
      have hd : 0 < d := by simpa using p2
      obtain ⟨N, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hn)
      obtain ⟨D, rfl⟩ := Int.eq_ofNat_of_zero_le (Int.le_of_lt hd)
      obtain ⟨s, e, hf, s1, s2, hp⟩ := fields_core N D (by omega) (by omega)
      rw [«float_rounded:ensures/2»]
      simp only [bind, Except.bind, hf, normal_eval]
      by_cases r : -1074 ≤ e ∧ e ≤ 971
      · simp only [r, and_self, ↓reduceIte]
        unfold «float_nearest?/3»
        have bn := binary_nearest_eval s e N D (by omega) hp
        simp only [Lynx.Except.guard, Lynx.Except.andAlso, Erlang.erlang.«is_integer/1», pow_52, pow_53, bind,
          Except.bind, Erlang.erlang.«>=/2_integers», Erlang.erlang.«</2_integers», Erlang.erlang.«=</2_integers», s1, s2,
          r.1, r.2, ↓reduceIte, bn]
        rfl
      · simp only [r, ↓reduceIte]
        unfold «float_nearest?/3»
        have oh := outside_holds s e N D hn hd s1 s2 hp r
        simp only [bind, Except.bind, pow_1076, pow_54, pow_1024, pow_970]
        generalize (2 : Int) ^ 1076 = A at oh ⊢
        generalize (2 : Int) ^ 1024 = B at oh ⊢
        generalize (2 : Int) ^ 970 = C at oh ⊢
        generalize (2 : Int) ^ 54 = F at oh ⊢
        simp only [Erlang.erlang.«*/2», Erlang.erlang.«-/2», Erlang.erlang.«</2_integers», Erlang.erlang.«>=/2_integers»]
        simp only [Lynx.Term.true, Lynx.Term.false, Lynx.Except.orElse_ite]
        rcases oh with h | h
        · simp only [h, ↓reduceIte]
        · by_cases h' : (N : Int) * A < D * (F - 1)
          · simp only [h', ↓reduceIte]
          · simp only [h', h, ↓reduceIte]
      """
  end

  # Whether a ratio has a positive denominator and names `numerator /
  # denominator`.
  def names?({:ok, ratio}, numerator, denominator) do
    names?(ratio, numerator, denominator)
  end

  def names?({ratio_numerator, ratio_denominator}, numerator, denominator)
      when is_integer(ratio_numerator) and is_integer(ratio_denominator) do
    ratio_denominator > 0 and ratio_numerator * denominator == numerator * ratio_denominator
  end

  def names?(_ratio, _numerator, _denominator) do
    false
  end

  def ordered(left, right) when left < right do
    :lt
  end

  def ordered(left, right) when left > right do
    :gt
  end

  def ordered(_left, _right) do
    :eq
  end

  # Whether a result is the ratio `sign * coef * 10^exp`.
  def decimal_named?({:ok, ratio}, sign, coef, exp) when exp >= 0 do
    names?(ratio, sign * coef * Integer.pow(10, exp), 1)
  end

  def decimal_named?({:ok, ratio}, sign, coef, exp) do
    names?(ratio, sign * coef, Integer.pow(10, -exp))
  end

  def decimal_named?(_result, _sign, _coef, _exp) do
    false
  end

  # The `Decimal` is the ratio exactly, or the ratio has no finite decimal
  # expansion and the `Decimal` has 34 significant digits and is within half
  # a unit in its last place of it.
  # The specification is one conjunction over the struct's fields, which
  # reads more plainly than its parts split into helpers.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  def rounded?(%Decimal{sign: sign, coef: coef, exp: exp}, numerator, denominator)
      when is_integer(sign) and is_integer(coef) and is_integer(exp) do
    value = sign * coef

    (sign == 1 or sign == -1) and coef >= 0 and
      (decimal_exact?(value, exp, numerator, denominator) or
         (not finite?(numerator, denominator) and coef >= Integer.pow(10, 33) and
            coef < Integer.pow(10, 34) and nearest?(value, exp, numerator, denominator)))
  end

  def rounded?(_result, _numerator, _denominator) do
    false
  end

  def decimal_exact?(value, exp, numerator, denominator) when exp >= 0 do
    value * Integer.pow(10, exp) * denominator == numerator
  end

  def decimal_exact?(value, exp, numerator, denominator) do
    value * denominator == numerator * Integer.pow(10, -exp)
  end

  # Within half of `10^exp` of `numerator / denominator`.
  def nearest?(value, exp, numerator, denominator) when exp >= 0 do
    scale = Integer.pow(10, exp)
    abs(2 * (numerator - value * scale * denominator)) <= denominator * scale
  end

  def nearest?(value, exp, numerator, denominator) do
    abs(2 * (numerator * Integer.pow(10, -exp) - value * denominator)) <= denominator
  end

  # A ratio has a finite decimal expansion when some power of ten times it
  # is an integer. The power of two or five dividing the denominator is
  # below the denominator, so `10^denominator` is enough.
  def finite?(numerator, denominator) do
    rem(numerator * Integer.pow(10, denominator), denominator) == 0
  end

  # `significand * 2^exp` is a normal float, and the nearest one to the ratio:
  # within half its last place, and of an even significand at exactly half.
  # A significand of 2^52 has a float half its last place below it, so the
  # ratio is no more than a quarter of that place below it.
  def float_nearest?({:ok, significand, exp}, numerator, denominator)
      when is_integer(significand) and is_integer(exp) do
    significand >= Integer.pow(2, 52) and significand < Integer.pow(2, 53) and exp >= -1074 and
      exp <= 971 and binary_nearest?(significand, exp, numerator, denominator)
  end

  # Below 2^-1022 - 2^-1076, which rounds to a subnormal, or at least
  # 2^1024 - 2^970, which rounds to 2^1024.
  def float_nearest?(:outside, numerator, denominator) do
    numerator * Integer.pow(2, 1076) < denominator * (Integer.pow(2, 54) - 1) or
      numerator >= denominator * (Integer.pow(2, 1024) - Integer.pow(2, 970))
  end

  def float_nearest?(_result, _numerator, _denominator) do
    false
  end

  def binary_nearest?(significand, exp, numerator, denominator) when exp >= 0 do
    places?(significand, numerator, denominator * Integer.pow(2, exp))
  end

  def binary_nearest?(significand, exp, numerator, denominator) do
    places?(significand, numerator * Integer.pow(2, -exp), denominator)
  end

  # `dividend / divisor` against `significand`, in units of the last place.
  def places?(significand, dividend, divisor) do
    difference = dividend - significand * divisor

    abs(2 * difference) <= divisor and
      (abs(2 * difference) < divisor or rem(significand, 2) == 0) and
      (significand > Integer.pow(2, 52) or 4 * difference >= -divisor)
  end
end
