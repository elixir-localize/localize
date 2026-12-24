defmodule Localize.Unit.ConversionLawsTest do
  use ExUnit.Case, async: true
  use Lynx.Case

  alias Localize.Unit.Conversion

  # A linear unit is `factor * value + offset` of its base unit, with the
  # factor and offset exact ratios from CLDR's unit data. A value is
  # converted to the base unit by `Conversion.to_base/3` and from it by
  # `Conversion.scaled/3`, both in exact ratio arithmetic, so the converted
  # quantity is exactly the composition of the two units' factors and
  # offsets. It is rounded once, when `Conversion.to_number/2` makes it a
  # float or a `Decimal`.
  laws "linear conversion" do
    postlude ["conversion_lemmas"]
    termination_suffix &Integer.gcd_positive/2, ~LEAN"partial_fixpoint"

    law composed(numerator, denominator, from_unit, to_unit),
      requires:
        is_integer(numerator) and is_integer(denominator) and denominator > 0 and unit?(from_unit) and
          unit?(to_unit),
      ensures:
        composes?(
          Conversion.scaled(
            Conversion.to_base({numerator, denominator}, from_unit, :offset),
            to_unit.factor,
            to_unit.offset
          ),
          {numerator, denominator},
          from_unit,
          to_unit
        ),
      proof: ~LEAN"""
      simp only [«composed:requires/4», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨⟨i1, i2⟩, p⟩, hf⟩, ht⟩ := requires
      obtain ⟨n, rfl⟩ := integer_of i1
      obtain ⟨d, rfl⟩ := integer_of i2
      have hd : 0 < d := by simpa using p
      obtain ⟨ffn, ffd, fon, fod, -, -, fk, pffn, pffd, pfod⟩ := unit_facts from_unit hf
      obtain ⟨tfn, tfd, ton, tod, tf, to', tk, ptfn, ptfd, ptod⟩ := unit_facts to_unit ht
      obtain ⟨a, b, hadd, pb, eq⟩ := add_names (n * ffn) (d * ffd) fon fod (Int.mul_pos hd pffd) pfod
      obtain ⟨a2, b2, hsub, pb2, eq2⟩ := add_names a b (-ton) tod pb ptod
      rw [«composed:ensures/4»]
      simp [Elixir.Localize.Unit.Conversion.«to_base/3», fk, Elixir.Localize.Unit.Conversion.Exact.«multiply/2», hadd,
        tf, to', Elixir.Localize.Unit.Conversion.«scaled/3», Elixir.Localize.Unit.Conversion.Exact.«subtract/2», hsub,
        Elixir.Localize.Unit.Conversion.Exact.«divide/2», «composes?/4», tk, Int.mul_pos pb2 ptfn]
      have hb : b ≠ 0 := by omega
      have key : b * (a2 * (d * ffd * fod * tod)) =
          b * ((n * ffn * fod * tod + fon * d * ffd * tod - ton * d * ffd * fod) * b2) := by
        calc b * (a2 * (d * ffd * fod * tod)) = (d * ffd * fod) * (a2 * (b * tod)) := by grind
          _ = (d * ffd * fod) * ((a * tod + -ton * b) * b2) := by rw [eq2]
          _ = (a * (d * ffd * fod)) * tod * b2 - ton * b * (d * ffd * fod) * b2 := by grind
          _ = ((n * ffn * fod + fon * (d * ffd)) * b) * tod * b2 - ton * b * (d * ffd * fod) * b2 := by rw [eq]
          _ = b * ((n * ffn * fod * tod + fon * d * ffd * tod - ton * d * ffd * fod) * b2) := by grind
      have h := Int.eq_of_mul_eq_mul_left hb key
      calc a2 * tfd * (d * ffd * fod * tod * tfn) = (a2 * (d * ffd * fod * tod)) * (tfd * tfn) := by grind
        _ = ((n * ffn * fod * tod + fon * d * ffd * tod - ton * d * ffd * fod) * b2) * (tfd * tfn) := by rw [h]
        _ = _ := by grind
      """

    # A lower unit of a mixed unit holds a difference, so its offset does not
    # apply.
    law lower_part(numerator, denominator, unit),
      requires:
        is_integer(numerator) and is_integer(denominator) and denominator > 0 and unit?(unit),
      ensures:
        scales?(
          Conversion.to_base({numerator, denominator}, unit, :no_offset),
          {numerator, denominator},
          unit
        ),
      proof: ~LEAN"""
      simp only [«lower_part:requires/3», Lynx.Term.true, Lynx.Except.andAlso_eq_true] at requires
      obtain ⟨⟨⟨i1, i2⟩, p⟩, hu⟩ := requires
      obtain ⟨n, rfl⟩ := integer_of i1
      obtain ⟨d, rfl⟩ := integer_of i2
      have hd : 0 < d := by simpa using p
      obtain ⟨fn, fd, on, od, hf, -, -, pfn, pfd, pod⟩ := unit_facts unit hu
      rw [«lower_part:ensures/3»]
      simp [Elixir.Localize.Unit.Conversion.«to_base/3», hf, Elixir.Localize.Unit.Conversion.Exact.«multiply/2»,
        «scales?/3»]
      exact ⟨Int.mul_pos hd pfd, by grind⟩
      """
  end

  # A unit with a positive factor and an offset, as ratios.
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

  # The result is `(value * from_factor + from_offset - to_offset) / to_factor`.
  def composes?({result_numerator, result_denominator}, {numerator, denominator}, from, to)
      when is_integer(result_numerator) and is_integer(result_denominator) do
    %{
      factor: {from_factor_numerator, from_factor_denominator},
      offset: {from_offset_numerator, from_offset_denominator}
    } =
      from

    %{
      factor: {to_factor_numerator, to_factor_denominator},
      offset: {to_offset_numerator, to_offset_denominator}
    } = to

    common =
      denominator * from_factor_denominator * from_offset_denominator * to_offset_denominator

    base_numerator =
      numerator * from_factor_numerator * from_offset_denominator * to_offset_denominator +
        from_offset_numerator * denominator * from_factor_denominator * to_offset_denominator -
        to_offset_numerator * denominator * from_factor_denominator * from_offset_denominator

    expected_numerator = base_numerator * to_factor_denominator
    expected_denominator = common * to_factor_numerator

    result_denominator > 0 and
      result_numerator * expected_denominator == expected_numerator * result_denominator
  end

  def composes?(_result, _value, _from, _to) do
    false
  end

  # The result is `value * factor`.
  def scales?({result_numerator, result_denominator}, {numerator, denominator}, unit)
      when is_integer(result_numerator) and is_integer(result_denominator) do
    %{factor: {factor_numerator, factor_denominator}} = unit

    result_denominator > 0 and
      result_numerator * denominator * factor_denominator ==
        numerator * factor_numerator * result_denominator
  end

  def scales?(_result, _value, _unit) do
    false
  end
end
