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

  describe "signs and large Decimals" do
    test "a negative proper fraction keeps its sign" do
      assert {:ok, "-1⁄2"} = Localize.Number.to_ratio_string(-0.5, locale: :en)
      assert {:ok, "-1⁄4"} = Localize.Number.to_ratio_string(Decimal.new("-0.25"), locale: :en)
    end

    test "a Decimal around 2^53 keeps its integer and its fraction" do
      assert {:ok, "9,007,199,254,740,992\u202F1⁄2"} =
               Localize.Number.to_ratio_string(Decimal.new("9007199254740992.5"), locale: :en)

      assert {:ok, "9,007,199,254,740,991\u202F1⁄2"} =
               Localize.Number.to_ratio_string(Decimal.new("9007199254740991.5"), locale: :en)
    end
  end

  describe "fractions that round to a whole number" do
    # As `Localize.Number.to_string/2` writes a negative that rounds to zero,
    # and ECMA-402 with it.
    test "a negative number nearest zero is a negative zero" do
      for number <- [
            -0.04,
            -0.01,
            -1.0e-9,
            -1.0e-11,
            -0.0,
            Decimal.new("-0.04"),
            Decimal.new("-1e-40")
          ] do
        assert {number, Localize.Number.to_ratio_string(number, locale: :en)} ==
                 {number, {:ok, "-0"}}
      end

      for number <- [0, 0.04, 0.01, 1.0e-11, 0.0, Decimal.new("0.04"), Decimal.new("1e-40")] do
        assert {number, Localize.Number.to_ratio_string(number, locale: :en)} ==
                 {number, {:ok, "0"}}
      end

      assert Localize.Number.to_ratio_string(-5.01, locale: :en) == {:ok, "-5"}

      assert Localize.Number.to_ratio_string(-0.04, locale: :en, sign_display: :negative) ==
               {:ok, "0"}
    end

    test "a fraction nearest 0⁄n or n⁄n formats as the whole number" do
      assert {:ok, "0"} = Localize.Number.to_ratio_string(0.04, locale: :en)
      assert {:ok, "0"} = Localize.Number.to_ratio_string(1.0e-9, locale: :en)
      assert {:ok, "-1"} = Localize.Number.to_ratio_string(-0.9999999, locale: :en)
      assert {:ok, "-4"} = Localize.Number.to_ratio_string(-3.9999999, locale: :en)
      assert {:ok, "1"} = Localize.Number.to_ratio_string(0.9999999, locale: :en)
    end
  end

  describe "a :prefer that is not a list of atoms" do
    test "is an error" do
      for prefer <- [[:default | :super_sub], ["super_sub"], 3] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Localize.Number.to_ratio_string(0.5, prefer: prefer)
      end
    end
  end
end
