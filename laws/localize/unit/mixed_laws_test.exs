defmodule Localize.Unit.MixedLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Unit.Conversion.Mixed

  # TR35 writes a quantity in a mixed unit such as "foot-and-inch" as a
  # whole number of each unit but the last, and the rest in the last.
  # `Mixed.parts/2` makes that split exactly: each whole number is the
  # number of its unit that fits in what the units above leave, with the
  # quantity's sign, so what is left after it is below one of that unit,
  # and the whole numbers and the rest add up to the quantity exactly.
  # Only the last value is rounded, by `Localize.Unit.Conversion.to_number/2`.
  laws "mixed split" do
    postlude ["mixed_split_lemmas"]

    termination_suffix &Integer.gcd_positive/2, ~LEAN"partial_fixpoint"

    law exact_split(numerator, denominator, units),
      requires:
        is_integer(numerator) and is_integer(denominator) and denominator > 0 and units?(units),
      ensures:
        split_takes?(
          Mixed.parts({numerator, denominator}, units),
          {numerator, denominator},
          units
        ),
      proof: ~LEAN"""
      simp only [«exact_split:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨i1, i2⟩, p⟩, hu⟩ := requires
      obtain ⟨n, rfl⟩ := integer_of i1
      obtain ⟨d, rfl⟩ := integer_of i2
      have hd : 0 < d := by simpa using p
      obtain ⟨first, rest, rfl, hu1, -⟩ := units_facts units hu
      obtain ⟨fn, fd, on, od, -, go, -, -, pod⟩ := unit_facts first hu1
      obtain ⟨a, b, hadd, pb, eq⟩ := add_names n d (-on) od hd pod
      obtain ⟨ws, r, hws, ht⟩ := whole_takes (.cons first rest) hu a b (n * od - on * d) (d * od) pb
        (Int.mul_pos hd pod) (by grind)
      rw [«exact_split:ensures/3»]
      simp [Elixir.Localize.Unit.Conversion.Mixed.«parts/2», go, Elixir.Localize.Unit.Conversion.Exact.«subtract/2»,
        hadd, hws, «split_takes?/3», ht]
      """
  end

  # The last value is rounded, and when the number it is written as fills
  # one of the unit above it, TR35 rounds the unit above instead: the last
  # value is zero and one is added to the whole number above, carried up
  # through every whole number that then fills one of its own unit above.
  # So the carry lands on exactly one whole number, every one above it is
  # unchanged, and every one below it is zero. A written value that does not
  # fill the unit above leaves everything as it is.
  laws "mixed carry" do
    postlude ["mixed_carry_lemmas"]

    cutoff &Localize.Utils.Helpers.invalid_value/2
    cutoff &Localize.Utils.Float.to_decimal/1

    termination_suffix &Kernel.integer_pow/3, ~LEAN"partial_fixpoint"
    termination_suffix &Localize.Unit.Conversion.Exact.from_number/1, ~LEAN"partial_fixpoint"

    law carry_lands(whole_numbers, units, last, sign, coef, exp),
      requires:
        units?(units) and aligned?(whole_numbers, units) and signed?(last) and is_integer(sign) and
          (sign == 1 or sign == -1) and is_integer(coef) and coef >= 0 and is_integer(exp) and
          exp <= 20_000 and exp >= -20_000,
      ensures:
        carried?(
          Mixed.carry_written(whole_numbers, last, Decimal.new(sign, coef, exp), units),
          whole_numbers,
          last,
          {Decimal.new(sign, coef, exp), coef, exp},
          units
        ),
      proof: ~LEAN"""
      simp only [«carry_lands:requires/6», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨hu, ha⟩, hl⟩, i1⟩, unit⟩, i2⟩, nonneg⟩, i3⟩, hi⟩, lo⟩ := requires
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
      obtain ⟨one, h1, ks, k1⟩ := signed_facts last hl
      rw [«carry_lands:ensures/6»]
      simp only [bind, Except.bind, decimal_new_eval s c e hs hc]
      obtain ⟨u, rest, rfl, hu1, hrest⟩ := units_facts units hu
      rcases aligned_facts whole_numbers u rest ha with ⟨rfl, rfl⟩ | ⟨w, ws', rfl, ha'⟩
      · rw [Elixir.Localize.Unit.Conversion.Mixed.«carry_written/4».eq_def]
        simp [«carried?/5», ks, Lynx.Except.guard, Lynx.Term.isMember, written_fills_single]
      · have hne : rest ≠ .nil := by
          rintro rfl
          rw [aligned_any_nil] at ha'
          simp at ha'
        obtain ⟨nn, nd, ln, ld, pnn, pnd, pln, pld, hlf, hwf⟩ := last_two (.cons u rest) hu u rest rfl hne c e
        have hfills := fills_written s c e ln ld nn nd hs hc hlo hhi pnn pld
        have hdir : Elixir.Localize.Unit.Conversion.Mixed.«direction/1» last = .ok (.integer one) := by
          simp [Elixir.Localize.Unit.Conversion.Mixed.«direction/1», ks]
        have hzero : Elixir.Localize.Unit.Conversion.Mixed.«zero_like/1» last = .ok (decimalMap 1 0 0) := by
          simp [Elixir.Localize.Unit.Conversion.Mixed.«zero_like/1», k1, decimal_new_eval 1 0 0 (Or.inl rfl) (by omega)]
        rw [Elixir.Localize.Unit.Conversion.Mixed.«carry_written/4».eq_def]
        by_cases f : fillsP c e nn nd ln ld
        · obtain ⟨cs, c', hcarry, hc'⟩ := carry_one_lands (.cons u rest) hu (.cons (.integer w) ws') ha (by simp)
            (.atom "nil") (Or.inl rfl) one (by omega)
          have hland : «landed?/5» (.cons (.integer w) ws') cs (.cons u rest) (.atom "nil") (.integer one) = .ok (.atom "true") := by
            rcases hc' with ⟨-, hl⟩ | ⟨-, hz⟩
            · exact hl
            · rw [zeroed_nil_above] at hz
              simp at hz
          simp [hlf, hfills, f, Lynx.Except.guard, Lynx.Term.isMember, hdir, hcarry, hzero, «carried?/5», ks, hwf,
            zero_decimal, hland]
        · simp [hlf, hfills, f, Lynx.Except.guard, Lynx.Term.isMember, «carried?/5», ks, hwf]
      """
  end

  # A list of one or more units, each with a positive factor and an offset,
  # as ratios.
  def units?([unit]) do
    unit?(unit)
  end

  def units?([unit | units]) do
    unit?(unit) and units?(units)
  end

  def units?(_units) do
    false
  end

  def unit?(%{
        factor: {factor_numerator, factor_denominator},
        offset: {offset_numerator, offset_denominator}
      })
      when is_integer(factor_numerator) and is_integer(factor_denominator) and
             is_integer(offset_numerator) and is_integer(offset_denominator) do
    factor_numerator > 0 and factor_denominator > 0 and offset_denominator > 0
  end

  def unit?(_unit) do
    false
  end

  # The quantity less the first unit's offset is split.
  def split_takes?({whole_numbers, remainder}, {numerator, denominator}, [unit | _units] = units) do
    %{offset: {offset_numerator, offset_denominator}} = unit

    left =
      {numerator * offset_denominator - offset_numerator * denominator,
       denominator * offset_denominator}

    takes?(whole_numbers, units, left, remainder)
  end

  def split_takes?(_split, _quantity, _units) do
    false
  end

  # Each whole number has the sign of what it was taken from and is no more
  # than it, and leaves less than one of its unit, of the same sign. The last
  # unit has the rest.
  def takes?([], [_last_unit], left, remainder) do
    same?(left, remainder)
  end

  def takes?([whole_number | whole_numbers], [unit | units], {numerator, denominator}, remainder)
      when is_integer(whole_number) do
    %{factor: {factor_numerator, factor_denominator}} = unit

    next =
      {numerator * factor_denominator - whole_number * factor_numerator * denominator,
       denominator * factor_denominator}

    within?(whole_number, factor_numerator, factor_denominator, {numerator, denominator}) and
      below?(next, factor_numerator, factor_denominator) and same_sign?(next, numerator) and
      takes?(whole_numbers, units, next, remainder)
  end

  def takes?(_whole_numbers, _units, _left, _remainder) do
    false
  end

  # A whole number for each unit but the last.
  def aligned?([], [_last_unit]) do
    true
  end

  def aligned?([whole_number | whole_numbers], [_unit | units]) when is_integer(whole_number) do
    aligned?(whole_numbers, units)
  end

  def aligned?(_whole_numbers, _units) do
    false
  end

  def signed?(%Decimal{sign: sign}) when is_integer(sign) do
    sign == 1 or sign == -1
  end

  def signed?(_last) do
    false
  end

  # What the carry gives for a written value of magnitude `coef * 10^exp`.
  def carried?({carried, last_out, written_out}, whole_numbers, last, {written, coef, exp}, units) do
    %Decimal{sign: one} = last

    if written_fills?(coef, exp, units) do
      zero?(last_out) and zero?(written_out) and landed?(whole_numbers, carried, units, nil, one)
    else
      carried == whole_numbers and last_out == last and written_out == written
    end
  end

  def zero?(%Decimal{sign: 1, coef: 0, exp: 0}) do
    true
  end

  def zero?(_value) do
    false
  end

  # The written value is at least one of the unit above the last.
  def written_fills?(coef, exp, [
        %{factor: {next_numerator, next_denominator}},
        %{factor: {last_numerator, last_denominator}}
      ])
      when exp >= 0 do
    coef * Integer.pow(10, exp) * last_numerator * next_denominator >=
      next_numerator * last_denominator
  end

  def written_fills?(coef, exp, [
        %{factor: {next_numerator, next_denominator}},
        %{factor: {last_numerator, last_denominator}}
      ]) do
    coef * last_numerator * next_denominator >=
      next_numerator * last_denominator * Integer.pow(10, -exp)
  end

  def written_fills?(coef, exp, [_unit | units]) do
    written_fills?(coef, exp, units)
  end

  def written_fills?(_coef, _exp, _units) do
    false
  end

  # The carry lands on the first whole number that changes: it takes the
  # one, without filling the unit above it, and every whole number below it
  # is zero.
  def landed?(
        [whole_number | whole_numbers],
        [new | carried],
        [%{factor: factor} | units],
        _above,
        one
      )
      when new == whole_number do
    landed?(whole_numbers, carried, units, factor, one)
  end

  def landed?(
        [whole_number | whole_numbers],
        [new | carried],
        [%{factor: factor} | units],
        above,
        one
      )
      when new == whole_number + one do
    under?(new, factor, above) and zeroed?(whole_numbers, carried, units, factor, one)
  end

  def landed?(_whole_numbers, _carried, _units, _above, _one) do
    false
  end

  # `number` of the unit `factor` is below one of the unit above, if any.
  def under?(_number, _factor, nil) do
    true
  end

  def under?(number, {numerator, denominator}, {above_numerator, above_denominator}) do
    abs(number) * numerator * above_denominator < above_numerator * denominator
  end

  # Each whole number below the one the carry lands on filled the unit
  # above it once the carry reached it, and is zero.
  def zeroed?([], [], [_last_unit], _above, _one) do
    true
  end

  def zeroed?(
        [whole_number | whole_numbers],
        [0 | carried],
        [%{factor: {numerator, denominator} = factor} | units],
        {above_numerator, above_denominator},
        one
      ) do
    abs(whole_number + one) * numerator * above_denominator >= above_numerator * denominator and
      zeroed?(whole_numbers, carried, units, factor, one)
  end

  def zeroed?(_whole_numbers, _carried, _units, _above, _one) do
    false
  end

  def same?({numerator_1, denominator_1}, {numerator_2, denominator_2})
      when is_integer(numerator_2) and is_integer(denominator_2) do
    denominator_2 > 0 and numerator_1 * denominator_2 == numerator_2 * denominator_1
  end

  def same?(_ratio_1, _ratio_2) do
    false
  end

  # `whole_number` of the unit `factor_numerator / factor_denominator` has
  # the sign of `numerator / denominator` and is no larger in magnitude.
  def within?(whole_number, factor_numerator, factor_denominator, {numerator, denominator}) do
    whole_number * numerator >= 0 and
      abs(whole_number) * factor_numerator * denominator <= abs(numerator) * factor_denominator
  end

  # `numerator / denominator`, with a positive denominator, is below
  # `factor_numerator / factor_denominator` in magnitude.
  def below?({numerator, denominator}, factor_numerator, factor_denominator) do
    abs(numerator) * factor_denominator < factor_numerator * denominator
  end

  def same_sign?({numerator, _denominator}, other) do
    numerator * other >= 0
  end
end
