defmodule Localize.Unit.MathCoverageTest do
  use ExUnit.Case, async: true

  alias Localize.Unit
  alias Localize.Unit.Math

  defp unit!(value, name) do
    Unit.new!(value, name)
  end

  describe "sqrt/1 and cbrt/1" do
    test "square root of a square unit" do
      {:ok, result} = Math.sqrt(unit!(9, "square-meter"))
      assert result.name == "meter"
      assert result.value == 3.0
    end

    test "cube root of a cubic unit" do
      {:ok, result} = Math.cbrt(unit!(27, "cubic-meter"))
      assert result.name == "meter"
      assert result.value == 3.0
    end

    test "square root of pow6 produces a cubic unit" do
      {:ok, result} = Math.sqrt(unit!(64, "pow6-meter"))
      assert result.name == "cubic-meter"
      assert result.value == 8.0
    end

    test "square root of pow8 produces a pow4 unit" do
      {:ok, result} = Math.sqrt(unit!(16, "pow8-meter"))
      assert result.name == "pow4-meter"
      assert result.value == 4.0
    end

    test "square root of an odd power is an error" do
      assert {:error, %Localize.InvalidValueError{} = error} = Math.sqrt(unit!(9, "meter"))
      assert error.value == "meter"
      assert error.expected == "a unit with a power divisible by 2"
      assert error.context == "square root"
    end

    test "sqrt/1 and cbrt/1 require a value" do
      assert {:error, %Localize.UnitNoValueError{operation: "sqrt"}} =
               Math.sqrt(Unit.new!("meter"))

      assert {:error, %Localize.UnitNoValueError{operation: "cbrt"}} =
               Math.cbrt(Unit.new!("meter"))
    end
  end

  describe "no-value errors" do
    test "each unary function reports its operation" do
      no_value = Unit.new!("meter")

      assert {:error, %Localize.UnitNoValueError{operation: "abs"}} = Math.abs(no_value)
      assert {:error, %Localize.UnitNoValueError{operation: "round"}} = Math.round(no_value)
      assert {:error, %Localize.UnitNoValueError{operation: "ceil"}} = Math.ceil(no_value)
      assert {:error, %Localize.UnitNoValueError{operation: "floor"}} = Math.floor(no_value)
      assert {:error, %Localize.UnitNoValueError{operation: "trunc"}} = Math.trunc(no_value)
    end

    test "sub/2 requires values on both sides" do
      assert {:error, %Localize.UnitNoValueError{operation: :subtract}} =
               Math.sub(Unit.new!("meter"), unit!(1, "meter"))
    end
  end

  describe "rounding, ceiling, floor, and truncation" do
    test "round/3 rounds a Decimal to the given places" do
      {:ok, result} = Math.round(unit!(Decimal.new("2.567"), "meter"), 1)
      assert Decimal.equal?(result.value, Decimal.new("2.6"))
    end

    test "round/3 applies :half_even to floats" do
      {:ok, result} = Math.round(unit!(2.5, "meter"), 0, :half_even)
      assert result.value == 2.0
    end

    test "round/3 passes integers through unchanged" do
      {:ok, result} = Math.round(unit!(7, "meter"))
      assert result.value == 7
    end

    test "ceil/1 for Decimal and integer values" do
      {:ok, decimal_result} = Math.ceil(unit!(Decimal.new("2.1"), "meter"))
      assert decimal_result.value == 3

      {:ok, integer_result} = Math.ceil(unit!(3, "meter"))
      assert integer_result.value == 3
    end

    test "floor/1 for Decimal and integer values" do
      {:ok, decimal_result} = Math.floor(unit!(Decimal.new("2.9"), "meter"))
      assert decimal_result.value == 2

      {:ok, integer_result} = Math.floor(unit!(3, "meter"))
      assert integer_result.value == 3
    end

    test "trunc/1 truncates a negative Decimal toward zero" do
      {:ok, decimal_result} = Math.trunc(unit!(Decimal.new("-2.9"), "meter"))
      assert decimal_result.value == -2

      {:ok, integer_result} = Math.trunc(unit!(3, "meter"))
      assert integer_result.value == 3
    end
  end

  describe "apply_dimensionless/2" do
    test "every function takes a number as it takes the ratio" do
      for name <- ~w(sin cos tan asin acos atan exp sinh cosh tanh asinh acosh atanh ln log log2)a,
          number <- [0, 1, -1, 0.5, 2, Decimal.new("0.5"), Decimal.new("1E-400")] do
        result = apply(Math, name, [number])

        assert {name, number, result} ==
                 {name, number, Math.apply_dimensionless(name, unit!(number, "part"))}

        assert Math.apply_dimensionless(name, number) == result
      end

      assert Math.sin(:math.pi() / 2) == {:ok, 1.0}
      assert Math.log(1000) == {:ok, 3.0}
      assert Math.exp(Decimal.new("0")) == {:ok, 1.0}
    end

    test "takes the number a quotient leaves where every unit cancels" do
      {:ok, ratio} = Unit.div(unit!(1, "kilometer"), unit!(1, "meter"))
      assert Math.log(ratio) == {:ok, 3.0}
    end

    test "NaN, an infinity and a number no float holds are errors" do
      for value <- [
            Decimal.new("NaN"),
            Decimal.new("Infinity"),
            Decimal.new("-Infinity"),
            Decimal.new("1E+400"),
            Integer.pow(10, 400)
          ],
          name <- [:sin, :exp, :tanh, :ln],
          argument <- [value, unit!(value, "part"), unit!(value, "radian")] do
        assert {:error, %Localize.InvalidValueError{context: ^name}} =
                 Math.apply_dimensionless(name, argument)
      end
    end

    test "takes every unit that is dimensionless" do
      for {value, name, expected} <- [
            {1, "meter-per-kilometer", 0.001},
            {3, "meter-per-meter", 3.0},
            {Decimal.new("2"), "liter-per-cubic-meter", 0.002},
            {2, "steradian", 2.0},
            {1, "per-percent", 100.0},
            {50, "percent-radian", 0.5}
          ] do
        assert {name, Math.apply_dimensionless(:log, unit!(value, name))} ==
                 {name, {:ok, :math.log10(expected)}}
      end
    end

    test "trigonometry on a dimensionless (angle) unit" do
      {:ok, result} = Math.apply_dimensionless(:sin, unit!(0.5, "radian"))
      assert_in_delta result, 0.479425538604203, 1.0e-12
    end

    test "logarithm on a radian" do
      assert Math.apply_dimensionless(:ln, unit!(1, "radian")) == {:ok, 0.0}
    end

    test "an angle is taken in radians, whatever unit it is written in" do
      assert Math.apply_dimensionless(:sin, unit!(90, "degree")) == {:ok, 1.0}
      assert Math.apply_dimensionless(:cos, unit!(0.5, "revolution")) == {:ok, -1.0}

      {:ok, tangent} = Math.apply_dimensionless(:tan, unit!(45, "degree"))
      assert_in_delta tangent, 1.0, 1.0e-12

      {:ok, sine} = Math.apply_dimensionless(:sin, unit!(Decimal.new("90"), "degree"))
      assert_in_delta sine, 1.0, 1.0e-12

      {:ok, sine} = Math.apply_dimensionless(:sin, unit!(5400, "arc-minute"))
      assert_in_delta sine, 1.0, 1.0e-12

      {:ok, logarithm} = Math.apply_dimensionless(:ln, unit!(1, "revolution"))
      assert_in_delta logarithm, :math.log(2 * :math.pi()), 1.0e-12
    end

    test "a ratio is taken as the plain ratio, whatever unit it is written in" do
      assert Math.apply_dimensionless(:ln, unit!(100, "percent")) == {:ok, 0.0}
      assert Math.apply_dimensionless(:exp, unit!(0, "percent")) == {:ok, 1.0}

      {:ok, logarithm} = Math.apply_dimensionless(:log, unit!(1000, "permille"))
      assert_in_delta logarithm, 0.0, 1.0e-12

      {:ok, angle} = Math.apply_dimensionless(:asin, unit!(50, "percent"))
      assert_in_delta angle, :math.pi() / 6, 1.0e-12

      {:ok, logarithm} = Math.apply_dimensionless(:log2, unit!(4, "part-per-1e6"))
      assert_in_delta logarithm, :math.log2(4.0e-6), 1.0e-12
    end

    test "a value outside the function's domain is an error, not a raise" do
      assert {:error, %Localize.InvalidValueError{} = error} =
               Math.apply_dimensionless(:ln, unit!(0, "percent"))

      assert error.value == 0.0
      assert error.expected == "a number in the domain of ln"
      assert error.context == :ln

      assert {:error, %Localize.InvalidValueError{context: :asin}} =
               Math.asin(unit!(200, "percent"))

      assert {:error, %Localize.InvalidValueError{context: :acosh}} =
               Math.acosh(unit!(50, "percent"))

      assert {:error, %Localize.InvalidValueError{context: :log}} = Math.log(unit!(-1, "part"))
      assert {:error, %Localize.InvalidValueError{context: :atanh}} = Math.atanh(unit!(1, "part"))

      assert {:error, %Localize.InvalidValueError{context: :exp}} =
               Math.exp(unit!(1000, "radian"))
    end

    test "a dimensioned unit is rejected" do
      assert {:error, %Localize.InvalidValueError{} = error} =
               Math.apply_dimensionless(:cos, unit!(1, "meter"))

      assert error.value == "meter"
      assert error.expected == "a dimensionless unit"
      assert error.context == :cos
    end

    test "a unit without a value is rejected" do
      assert {:error, %Localize.UnitNoValueError{operation: :sin}} =
               Math.apply_dimensionless(:sin, Unit.new!("meter"))
    end

    test "an unknown function name is rejected" do
      assert {:error, %Localize.InvalidValueError{} = error} =
               Math.apply_dimensionless(:bogus, unit!(1, "radian"))

      assert error.value == :bogus
      assert error.expected == :dimensionless_function
      assert :sin in error.allowed_values
    end
  end

  describe "mixed numeric type arithmetic" do
    test "adding a Decimal unit to an integer unit promotes to Decimal" do
      {:ok, result} = Unit.add(unit!(1, "meter"), unit!(Decimal.new("0.5"), "meter"))
      assert Decimal.equal?(result.value, Decimal.new("1.5"))
    end

    test "dividing an integer unit by a Decimal scalar promotes to Decimal" do
      {:ok, result} = Unit.div(unit!(10, "meter"), Decimal.new(4))
      assert Decimal.equal?(result.value, Decimal.new("2.5"))
    end
  end
end
