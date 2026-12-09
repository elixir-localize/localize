defmodule Localize.Number.RatioFormatterTest do
  use ExUnit.Case, async: true

  # A number with no fraction to show formats as `Localize.Number.to_string/2`
  # formats it, exactly: an integer of any size, a Decimal NaN or infinity,
  # and any number from 2^53 up.

  @whole_numbers [
    7,
    Integer.pow(10, 400),
    9.0e15,
    1.797_693_134_862_315_7e308,
    Decimal.new("NaN"),
    Decimal.new("Infinity"),
    Decimal.new("-Infinity"),
    Decimal.new("1E+20"),
    Decimal.new("1E+6000")
  ]

  test "a number with no fraction formats as itself" do
    for number <- @whole_numbers do
      assert Localize.Number.to_ratio_string(number, locale: :en) ==
               Localize.Number.to_string(number, locale: :en)
    end
  end

  test "infinity formats as the infinity sign, not the largest float" do
    assert {:ok, "-∞"} = Localize.Number.to_ratio_string(Decimal.new("-Infinity"), locale: :en)
  end

  test "a fraction still formats as a ratio" do
    assert {:ok, "1⁄2"} = Localize.Number.to_ratio_string(0.5, locale: :en)
    assert {:ok, "2\u202F1⁄2"} = Localize.Number.to_ratio_string(Decimal.new("2.5"), locale: :en)
  end
end
