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

  describe "simplify/1" do
    defp simplified(value, name) do
      with {:ok, %Unit{value: value, name: name}} <- Math.simplify(unit!(value, name)) do
        {value, name}
      end
    end

    test "a quotient whose parts cancel is a single unit" do
      {:ok, quotient} = Math.div(unit!(6, "joule"), unit!(2, "newton"))

      assert {:ok, %Unit{value: 3.0, name: "meter"}} = Math.simplify(quotient)
      assert simplified(3, "kilojoule-per-newton") == {3000.0, "meter"}
      assert simplified(5, "joule-per-100-newton") == {0.05, "meter"}
      assert simplified(36, "kilometer-per-hour-second") == {10.0, "meter-per-square-second"}
    end

    test "a quantity with an SI unit of its own is written in it" do
      for {name, simplified_name} <- [
            {"kilogram-meter-per-square-second", "newton"},
            {"newton-per-square-meter", "pascal"},
            {"newton-meter", "joule"},
            {"watt-second", "joule"},
            {"joule-per-second", "watt"},
            {"ampere-second", "coulomb"},
            {"watt-per-ampere", "volt"},
            {"volt-per-ampere", "ohm"},
            {"ampere-per-volt", "siemens"},
            {"coulomb-per-volt", "farad"},
            {"volt-second", "weber"},
            {"weber-per-ampere", "henry"},
            {"weber-per-square-meter", "tesla"}
          ] do
        assert simplified(4, name) == {4.0, simplified_name}
      end
    end

    test "a unit that would not have fewer parts stays as it is" do
      for name <- [
            "mile",
            "square-foot",
            "per-second",
            "kilometer-per-minute",
            "watt-per-square-meter",
            "newton-per-meter",
            "joule-per-kilogram",
            "candela-per-square-meter",
            "radian-per-second"
          ] do
        assert simplified(4, name) == {4, name}
      end
    end

    test "a compound CLDR lists, and a rate of consumption, stay as they are" do
      for name <- [
            "kilowatt-hour",
            "acre-foot",
            "pound-force-foot",
            "pound-force-per-square-inch",
            "mile-per-gallon",
            "liter-per-100-kilometer",
            "liter-per-mile",
            "kilometer-per-liter"
          ] do
        assert simplified(4, name) == {4, name}
      end
    end

    test "a ratio is taken as its number" do
      assert simplified(50, "percent-meter") == {0.5, "meter"}
      assert Math.simplify(unit!(5, "meter-per-kilometer")) == {:ok, 0.005}
    end

    test "a number and a mixed unit have nothing to simplify" do
      {:ok, mixed} = Unit.convert(unit!(70, "inch"), "foot-and-inch")

      assert Math.simplify(5) == {:ok, 5}
      assert Math.simplify(Decimal.new("0.5")) == {:ok, Decimal.new("0.5")}
      assert Math.simplify(mixed) == {:ok, mixed}
    end

    test "a Decimal stays a Decimal" do
      assert simplified(Decimal.new("0.1"), "kilojoule-per-newton") == {Decimal.new(100), "meter"}
      assert {%Decimal{coef: :NaN}, "meter"} = simplified(Decimal.new("NaN"), "joule-per-newton")
    end

    test "a part on a scale without a factor is an error" do
      assert {:error, %Localize.UnitConversionError{}} =
               Math.simplify(unit!(5, "beaufort-second"))
    end
  end

  describe "simplify/1 of a luminous flux" do
    test "does not write a flux as an intensity" do
      for name <- ["lux-square-meter", "lumen-per-square-meter"] do
        unit = Localize.Unit.new!(5, name)
        assert Localize.Unit.Math.simplify(unit) == {:ok, unit}
      end

      intensity = Localize.Unit.new!(60, "candela-second-per-minute")
      assert {:ok, %{name: "candela", value: 1.0}} = Localize.Unit.Math.simplify(intensity)
    end
  end

  describe "a float result" do
    test "does not depend on the precision of the Decimal context" do
      sides = {Localize.Unit.new!(1.1, "meter"), Localize.Unit.new!(2.2, "meter")}
      area = Localize.Unit.new!(2 * Integer.pow(10, 400), "square-meter")

      results = fn ->
        {:ok, side} = Localize.Unit.Math.hypot(elem(sides, 0), elem(sides, 1))
        {:ok, root} = Localize.Unit.Math.sqrt(area)
        {side.value, root.value}
      end

      context = %{Decimal.Context.get() | precision: 5}
      assert Decimal.Context.with(context, results) == results.()
      assert results.() == {2.459_674_775_249_768_5, 1.414_213_562_373_095e200}
    end

    test "of a number below the smallest normal float is not taken as zero" do
      assert Localize.Unit.Math.ln(1.0e-310) == {:ok, :math.log(1.0e-310)}
      assert Localize.Unit.Math.sin(1.0e-310) == {:ok, 1.0e-310}
      assert Localize.Unit.Math.atan2(1.0e-310, 1.0) == {:ok, 1.0e-310}
    end

    test "of the root of negative zero is negative zero" do
      for {name, root} <- [
            {"square-meter", &Localize.Unit.Math.sqrt/1},
            {"cubic-meter", &Localize.Unit.Math.cbrt/1}
          ] do
        assert {:ok, %{value: value}} = root.(Localize.Unit.new!(-0.0, name))
        assert Float.to_string(value) == "-0.0"
      end
    end
  end

  describe "a power or root that leaves no unit" do
    test "is a number of the value's type" do
      two = Localize.Unit.new!(Decimal.new(4), "square-meter-per-square-meter")
      assert Localize.Unit.Math.sqrt(two) == {:ok, Decimal.new(2)}
      assert Localize.Unit.Math.pow(two, 2) == {:ok, Decimal.new(16)}

      eight = Localize.Unit.new!(8, "cubic-meter-per-cubic-meter")
      assert Localize.Unit.Math.cbrt(eight) == {:ok, 2.0}
    end
  end

  describe "min/2 and max/2" do
    test "the quantities are compared and a unit is returned as it was given" do
      mile = unit!(1, "mile")
      kilometer = unit!(1, "kilometer")

      assert Math.min(mile, kilometer) == {:ok, kilometer}
      assert Math.min(kilometer, mile) == {:ok, kilometer}
      assert Math.max(mile, kilometer) == {:ok, mile}
      assert Math.max(kilometer, mile) == {:ok, mile}
    end

    test "the first of two equal units is returned" do
      foot = unit!(1, "foot")
      inches = unit!(12, "inch")

      assert Math.min(foot, inches) == {:ok, foot}
      assert Math.max(foot, inches) == {:ok, foot}
      assert Math.max(inches, foot) == {:ok, inches}
    end

    test "temperatures are compared by how hot they are" do
      celsius = unit!(25, "celsius")
      fahrenheit = unit!(50, "fahrenheit")

      assert Math.min(celsius, fahrenheit) == {:ok, fahrenheit}
      assert Math.max(celsius, fahrenheit) == {:ok, celsius}
    end

    test "a mixed unit is compared as a whole" do
      {:ok, mixed} = Unit.convert(unit!(70, "inch"), "foot-and-inch")
      five_feet = unit!(5, "foot")

      assert Math.min(mixed, five_feet) == {:ok, five_feet}
      assert Math.max(mixed, five_feet) == {:ok, mixed}
    end

    test "units of other quantities and NaN have no order" do
      for function <- [&Math.min/2, &Math.max/2] do
        assert {:error, %Localize.UnitConversionError{}} =
                 function.(unit!(1, "meter"), unit!(1, "kilogram"))

        assert {:error, %Localize.InvalidValueError{}} =
                 function.(unit!(Decimal.new("NaN"), "meter"), unit!(1, "meter"))
      end
    end
  end

  describe "mod/2" do
    test "has the sign of the divisor, as Integer.mod/2 has" do
      for dividend <- -12..12, divisor <- [-7, -3, -1, 1, 3, 7] do
        assert {:ok, %Unit{value: value, name: "meter"}} =
                 Math.mod(unit!(dividend, "meter"), unit!(divisor, "meter"))

        assert value == Integer.mod(dividend, divisor)
      end
    end

    test "is exact where a division of floats is not" do
      assert {:ok, %Unit{value: +0.0}} = Math.mod(unit!(1, "meter"), unit!(10, "centimeter"))
      assert {:ok, %Unit{value: +0.0}} = Math.mod(unit!(1, "foot"), unit!(1, "inch"))
      assert {:ok, %Unit{value: +0.0}} = Math.mod(unit!(0.3, "meter"), unit!(0.1, "meter"))

      assert {:ok, %Unit{value: 4.0}} =
               Math.mod(unit!(Integer.pow(10, 400), "meter"), unit!(7, "meter"))
    end

    test "a Decimal gives a Decimal" do
      assert {:ok, %Unit{value: value}} =
               Math.mod(unit!(Decimal.new("7.5"), "meter"), unit!(2, "meter"))

      assert value == Decimal.new("1.5")
    end

    test "scales are taken by their numbers in the first unit" do
      assert {:ok, %Unit{value: 5.0, name: "celsius"}} =
               Math.mod(unit!(25, "celsius"), unit!(50, "fahrenheit"))

      assert {:ok, %Unit{value: 1.0, name: "beaufort"}} =
               Math.mod(unit!(7, "beaufort"), unit!(3, "beaufort"))
    end

    test "zero, an infinity, another quantity and a mixed unit are errors" do
      meter = unit!(1, "meter")
      infinity = unit!(Decimal.new("Infinity"), "meter")
      {:ok, mixed} = Unit.convert(unit!(70, "inch"), "foot-and-inch")

      assert {:error, %Localize.InvalidValueError{}} = Math.mod(meter, unit!(0, "meter"))
      assert {:error, %Localize.InvalidValueError{}} = Math.mod(meter, infinity)
      assert {:error, %Localize.InvalidValueError{}} = Math.mod(infinity, meter)
      assert {:error, %Localize.InvalidValueError{}} = Math.mod(mixed, meter)

      assert {:error, %Localize.UnitConversionError{}} =
               Math.mod(meter, unit!(1, "kilogram"))
    end

    test "NaN stays NaN" do
      assert {:ok, %Unit{value: value}} =
               Math.mod(unit!(Decimal.new("NaN"), "meter"), unit!(1, "meter"))

      assert Decimal.nan?(value)
    end
  end

  describe "hypot/2" do
    test "is the root of the sum of the squares in the first unit" do
      assert {:ok, %Unit{value: 5.0, name: "kilometer"}} =
               Math.hypot(unit!(3, "kilometer"), unit!(4000, "meter"))

      assert {:ok, %Unit{value: 5.0}} = Math.hypot(unit!(-3, "meter"), unit!(4, "meter"))
      assert {:ok, %Unit{value: +0.0}} = Math.hypot(unit!(0, "meter"), unit!(0, "meter"))
    end

    test "the squares do not leave the float range" do
      assert {:ok, %Unit{value: 5.0e200}} =
               Math.hypot(unit!(3.0e200, "meter"), unit!(4.0e200, "meter"))

      assert {:ok, %Unit{value: 5.0e-200}} =
               Math.hypot(unit!(3.0e-200, "meter"), unit!(4.0e-200, "meter"))
    end

    test "a Decimal gives a Decimal" do
      assert {:ok, %Unit{value: value}} =
               Math.hypot(unit!(Decimal.new(1), "meter"), unit!(1, "meter"))

      assert value == Decimal.new("1.414213562373095048801688724209698")
    end

    test "NaN stays NaN and an infinite side has an infinite hypotenuse" do
      meter = unit!(1, "meter")

      assert {:ok, %Unit{value: nan}} = Math.hypot(meter, unit!(Decimal.new("NaN"), "meter"))
      assert Decimal.nan?(nan)

      assert {:ok, %Unit{value: infinity}} =
               Math.hypot(meter, unit!(Decimal.new("-Infinity"), "meter"))

      assert infinity == Decimal.new("Infinity")
    end
  end

  describe "atan2/2" do
    test "the signs of both decide the quadrant" do
      for y <- [-2, 0, 2, 0.5], x <- [-2, 2, 0, 0.5] do
        assert {:ok, angle} = Math.atan2(unit!(y, "meter"), unit!(x, "meter"))
        assert_in_delta angle, :math.atan2(y, x), 1.0e-15
        assert Math.atan2(y, x) == {:ok, angle}
      end
    end

    test "the units need not be the same" do
      assert {:ok, angle} = Math.atan2(unit!(1, "kilometer"), unit!(1000, "meter"))
      assert_in_delta angle, :math.pi() / 4, 1.0e-15
    end

    test "numbers beyond the float range have an angle" do
      huge = Decimal.new("1E+400")
      assert {:ok, angle} = Math.atan2(huge, huge)
      assert_in_delta angle, :math.pi() / 4, 1.0e-15
    end

    test "a number with a unit, NaN and an infinity are errors" do
      assert {:error, %Localize.InvalidValueError{}} = Math.atan2(unit!(1, "meter"), 1)
      assert {:error, %Localize.InvalidValueError{}} = Math.atan2(1, unit!(1, "meter"))

      for value <- ["NaN", "Infinity", "-Infinity"] do
        assert {:error, %Localize.InvalidValueError{}} = Math.atan2(Decimal.new(value), 1)
        assert {:error, %Localize.InvalidValueError{}} = Math.atan2(1, Decimal.new(value))
      end
    end
  end

  describe "the digits of a root" do
    test "the root of a whole square or cube is whole" do
      for side <- 1..200 do
        assert {:ok, %Unit{value: square_root}} = Math.sqrt(unit!(side ** 2, "square-meter"))
        assert {:ok, %Unit{value: cube_root}} = Math.cbrt(unit!(side ** 3, "cubic-meter"))
        assert {square_root, cube_root} == {side / 1, side / 1}
      end
    end

    test "the root of a Decimal is a Decimal" do
      assert {:ok, %Unit{value: root}} = Math.sqrt(unit!(Decimal.new(2), "square-meter"))
      assert root == Decimal.new("1.414213562373095048801688724209698")

      assert {:ok, %Unit{value: root}} = Math.cbrt(unit!(Decimal.new(-8), "cubic-meter"))
      assert root == Decimal.new(-2)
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
