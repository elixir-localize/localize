defmodule Localize.Unit.MathTest do
  use ExUnit.Case, async: true

  doctest Localize.Unit.Math

  alias Localize.Unit
  alias Localize.Unit.Math

  defp unit!(value, name) do
    Unit.new!(value, name)
  end

  # ── negate/1 ────────────────────────────────────────────────────────

  describe "negate/1" do
    test "negates a positive integer" do
      assert {:ok, result} = Math.negate(unit!(5, "meter"))
      assert result.value == -5
      assert result.name == "meter"
    end

    test "negates a negative float" do
      assert {:ok, result} = Math.negate(unit!(-3.5, "kilogram"))
      assert result.value == 3.5
    end

    test "negates a Decimal" do
      assert {:ok, result} = Math.negate(unit!(Decimal.new("7"), "second"))
      assert result.value == Decimal.new("-7")
    end

    test "negates zero" do
      assert {:ok, result} = Math.negate(unit!(0, "meter"))
      assert result.value == 0
    end

    test "returns error for unit without value" do
      {:ok, no_value} = Unit.new("meter")
      assert {:error, _} = Math.negate(no_value)
    end
  end

  # ── a mixed unit ────────────────────────────────────────────────────

  describe "arithmetic on a mixed unit's value" do
    test "returns an error, as add/2 and sub/2 do, rather than raising" do
      {:ok, height} = Unit.convert(unit!(70, "inch"), "foot-and-inch")

      results = [
        Math.negate(height),
        Math.abs(height),
        Math.mult(height, 2),
        Math.div(height, 2),
        Math.round(height),
        Math.round(height, 1, :half_even),
        Math.ceil(height),
        Math.floor(height),
        Math.trunc(height),
        Unit.negate(height),
        Unit.mult(height, 2),
        Unit.div(height, 2)
      ]

      for result <- results do
        assert {:error, %Localize.InvalidValueError{value: %Unit{name: "foot-and-inch"}}} =
                 result
      end
    end
  end

  # ── add/2 ───────────────────────────────────────────────────────────

  describe "add/2" do
    test "adds same units" do
      assert {:ok, result} = Math.add(unit!(3, "meter"), unit!(2, "meter"))
      assert result.value == 5.0
      assert result.name == "meter"
    end

    test "adds convertible units, result in unit_1's type" do
      assert {:ok, result} = Math.add(unit!(1, "kilometer"), unit!(500, "meter"))
      assert_in_delta result.value, 1.5, 0.0001
      assert result.name == "kilometer"
    end

    test "adds with Decimal value in unit_1" do
      assert {:ok, result} = Math.add(unit!(Decimal.new("10"), "meter"), unit!(5, "meter"))
      assert Decimal.equal?(result.value, Decimal.from_float(15.0))
    end

    test "returns error for incompatible units" do
      assert {:error, _} = Math.add(unit!(1, "meter"), unit!(1, "kilogram"))
    end

    test "returns error when unit has no value" do
      {:ok, no_value} = Unit.new("meter")
      assert {:error, _} = Math.add(no_value, unit!(1, "meter"))
    end
  end

  # ── sub/2 ───────────────────────────────────────────────────────────

  describe "sub/2" do
    test "subtracts same units" do
      assert {:ok, result} = Math.sub(unit!(10, "meter"), unit!(3, "meter"))
      assert result.value == 7.0
      assert result.name == "meter"
    end

    test "subtracts convertible units, result in unit_1's type" do
      assert {:ok, result} = Math.sub(unit!(1, "kilometer"), unit!(200, "meter"))
      assert_in_delta result.value, 0.8, 0.0001
      assert result.name == "kilometer"
    end

    test "can produce negative result" do
      assert {:ok, result} = Math.sub(unit!(1, "meter"), unit!(3, "meter"))
      assert result.value == -2.0
    end

    test "returns error for incompatible units" do
      assert {:error, _} = Math.sub(unit!(1, "meter"), unit!(1, "second"))
    end
  end

  # ── invert/1 ────────────────────────────────────────────────────────

  describe "invert/1" do
    test "inverts a simple unit" do
      assert {:ok, result} = Math.invert(unit!(4, "meter"))
      assert result.name == "per-meter"
      assert result.value == 0.25
    end

    test "inverts a per-unit (swaps numerator and denominator)" do
      assert {:ok, result} = Math.invert(unit!(4, "meter-per-second"))
      assert result.name == "second-per-meter"
      assert result.value == 0.25
    end

    test "inverts a per-only unit" do
      assert {:ok, result} = Math.invert(unit!(2, "per-second"))
      assert result.name == "second"
      assert result.value == 0.5
    end

    test "inverts a Decimal value" do
      assert {:ok, result} = Math.invert(unit!(Decimal.new("5"), "meter"))
      assert Decimal.equal?(result.value, Decimal.from_float(0.2))
    end

    test "returns error for unit without value" do
      {:ok, no_value} = Unit.new("meter")
      assert {:error, _} = Math.invert(no_value)
    end
  end

  # ── mult/2 with scalar ─────────────────────────────────────────────

  describe "mult/2 with scalar" do
    test "multiplies by integer" do
      assert {:ok, result} = Math.mult(unit!(5, "meter"), 3)
      assert result.value == 15
      assert result.name == "meter"
    end

    test "multiplies by float" do
      assert {:ok, result} = Math.mult(unit!(10, "kilogram"), 0.5)
      assert result.value == 5.0
    end

    test "multiplies by Decimal" do
      assert {:ok, result} = Math.mult(unit!(4, "second"), Decimal.new("2.5"))
      assert result.value == Decimal.new("10.0")
    end

    test "multiplies Decimal value by integer" do
      assert {:ok, result} = Math.mult(unit!(Decimal.new("3"), "meter"), 4)
      assert Decimal.equal?(result.value, Decimal.new("12"))
    end

    test "multiplies by zero" do
      assert {:ok, result} = Math.mult(unit!(5, "meter"), 0)
      assert result.value == 0
    end
  end

  # ── mult/2 with unit ───────────────────────────────────────────────

  describe "mult/2 with a number first" do
    test "is the unit multiplied by the number" do
      for number <- [3, 0, -2, 0.5, Decimal.new("2.5")],
          value <- [4, 1.5, Decimal.new("3")],
          name <- ["meter", "meter-per-second", "liter-per-100-kilometer", "celsius"] do
        unit = unit!(value, name)

        assert {:ok, %Unit{name: ^name}} = Math.mult(number, unit)
        assert Math.mult(number, unit) == Math.mult(unit, number)
        assert Unit.mult(number, unit) == Math.mult(unit, number)
      end
    end

    test "is an error for what cannot be multiplied" do
      {:ok, no_value} = Unit.new("meter")
      assert {:error, %Localize.UnitNoValueError{}} = Math.mult(12, no_value)

      assert {:error, %Localize.InvalidValueError{}} = Math.mult(12, unit!(5.5, "foot-and-inch"))

      assert {:error, %Localize.InvalidValueError{value: "12"} = error} =
               Math.mult("12", unit!(6, "meter"))

      assert Exception.message(error) =~ "a number, a Decimal or a Localize.Unit"
      assert {:error, %Localize.InvalidValueError{}} = Math.mult(3, 4)
    end
  end

  describe "mult/2 with unit" do
    test "multiplies different-dimension units to create compound unit" do
      assert {:ok, result} = Math.mult(unit!(10, "meter"), unit!(5, "second"))
      assert result.value == 50
      assert result.name == "meter-second"
    end

    test "multiplies same units consolidates to square" do
      assert {:ok, result} = Math.mult(unit!(3, "meter"), unit!(4, "meter"))
      assert result.value == 12
      assert result.name == "square-meter"
    end

    test "multiplies per-unit by simple unit cross-cancels" do
      # (meter / second) * second → meter (seconds cancel)
      assert {:ok, result} = Math.mult(unit!(10, "meter-per-second"), unit!(5, "second"))
      assert result.value == 50
      assert result.name == "meter"
    end

    test "multiplies two per-units consolidates repeated denominators" do
      assert {:ok, result} =
               Math.mult(unit!(6, "meter-per-second"), unit!(2, "kilogram-per-second"))

      assert result.value == 12
      assert result.name == "kilogram-meter-per-square-second"
    end

    test "multiplies with SI-prefixed unit" do
      assert {:ok, result} = Math.mult(unit!(5, "kilogram"), unit!(3, "meter"))
      assert result.value == 15
      assert result.name == "kilogram-meter"
    end
  end

  # ── div/2 with scalar ──────────────────────────────────────────────

  describe "div/2 with scalar" do
    test "divides by integer" do
      assert {:ok, result} = Math.div(unit!(10, "meter"), 2)
      assert result.value == 5.0
      assert result.name == "meter"
    end

    test "divides by float" do
      assert {:ok, result} = Math.div(unit!(9, "kilogram"), 0.5)
      assert result.value == 18.0
    end

    test "divides by Decimal" do
      assert {:ok, result} = Math.div(unit!(Decimal.new("10"), "meter"), Decimal.new("4"))
      assert Decimal.equal?(result.value, Decimal.new("2.5"))
    end
  end

  # ── div/2 with unit ────────────────────────────────────────────────

  describe "div/2 with a number first" do
    test "is of the inverse unit" do
      for {name, inverse} <- [
            {"meter", "per-meter"},
            {"square-meter", "per-square-meter"},
            {"per-meter", "meter"},
            {"meter-per-second", "second-per-meter"},
            {"mile-per-gallon", "gallon-per-mile"},
            {"kilowatt-hour", "per-kilowatt-hour"},
            {"percent", "per-percent"}
          ] do
        assert {:ok, %Unit{value: 2.0, name: ^inverse}} = Math.div(12, unit!(6, name))
        assert {:ok, %Unit{value: 2.0, name: ^inverse}} = Unit.div(12, unit!(6, name))
      end
    end

    test "takes an integer, a float or a Decimal on either side" do
      assert {:ok, %Unit{value: 2.4}} = Math.div(12.0, unit!(5, "meter"))
      assert {:ok, %Unit{value: 2.4}} = Math.div(12, unit!(5.0, "meter"))
      assert {:ok, %Unit{value: +0.0}} = Math.div(0, unit!(5, "meter"))

      for {number, value} <- [{Decimal.new(12), 5}, {12, Decimal.new(5)}, {12.0, Decimal.new(5)}] do
        assert {:ok, %Unit{value: quotient}} = Math.div(number, unit!(value, "meter"))
        assert Decimal.equal?(quotient, Decimal.new("2.4"))
      end
    end

    # 49 times the float nearest 1/49 is 0.9999999999999999.
    test "is rounded once, not inverted and then multiplied" do
      assert {:ok, %Unit{value: 1.0}} = Math.div(49, unit!(49, "meter"))
    end

    test "writes a unit twice as its square and takes a constant into the value" do
      assert {:ok, %Unit{value: 2.0, name: "per-square-meter"}} =
               Math.div(12, unit!(6, "meter-meter"))

      assert {:ok, %Unit{value: 200.0, name: "kilometer-per-liter"}} =
               Math.div(12, unit!(6, "liter-per-100-kilometer"))
    end

    test "is undone by multiplying by the unit" do
      for name <- ["meter", "meter-per-second", "liter-per-100-kilometer", "square-foot"] do
        unit = unit!(6, name)
        {:ok, quotient} = Math.div(12, unit)

        assert {:ok, 12.0} = Math.mult(quotient, unit)
      end
    end

    test "past the float range is a Decimal" do
      assert {:ok, %Unit{value: %Decimal{} = value, name: "per-meter"}} =
               Math.div(1.0e308, unit!(0.01, "meter"))

      assert Decimal.equal?(value, Decimal.new("1E+310"))
    end

    test "is an error for what cannot be divided" do
      for zero <- [0, 0.0, Decimal.new(0)] do
        assert {:error, %Localize.InvalidValueError{}} = Math.div(12, unit!(zero, "meter"))
      end

      {:ok, no_value} = Unit.new("meter")
      assert {:error, %Localize.UnitNoValueError{}} = Math.div(12, no_value)

      assert {:error, %Localize.InvalidValueError{}} = Math.div(12, unit!(5.5, "foot-and-inch"))

      infinity = Decimal.new("Infinity")

      assert {:error, %Localize.InvalidValueError{}} =
               Math.div(infinity, unit!(infinity, "meter"))

      for not_a_number <- [nil, "12", :twelve, %{}, [12]] do
        assert {:error, %Localize.InvalidValueError{} = error} =
                 Math.div(not_a_number, unit!(6, "meter"))

        assert Exception.message(error) =~ "a number, a Decimal or a Localize.Unit"
      end

      assert {:error, %Localize.InvalidValueError{}} = Math.div(12, 6)
    end
  end

  describe "div/2 with unit" do
    test "divides different-dimension units to create per-unit" do
      assert {:ok, result} = Math.div(unit!(100, "meter"), unit!(10, "second"))
      assert result.value == 10.0
      assert result.name == "meter-per-second"
    end

    test "divides same units returns scalar" do
      assert {:ok, 2.0} = Math.div(unit!(10, "meter"), unit!(5, "meter"))
    end

    test "divides per-unit by simple unit cross-cancels numerator" do
      # (meter / second) / meter → per-second (meters cancel)
      assert {:ok, result} = Math.div(unit!(10, "meter-per-second"), unit!(2, "meter"))
      assert result.value == 5.0
      assert result.name == "per-second"
    end

    test "divides simple unit by per-unit cross-cancels" do
      # meter / (meter / second) = meter * (second / meter) = second (meters cancel)
      assert {:ok, result} = Math.div(unit!(10, "meter"), unit!(2, "meter-per-second"))
      assert result.value == 5.0
      assert result.name == "second"
    end

    test "divides with SI-prefixed units" do
      assert {:ok, result} = Math.div(unit!(10, "kilogram"), unit!(2, "second"))
      assert result.value == 5.0
      assert result.name == "kilogram-per-second"
    end
  end

  # ── same-dimension factoring ────────────────────────────────────────
  #
  # When two operands share the same base dimension but differ in
  # prefix or base unit, the second operand is aligned to the first's
  # unit before the math. The existing consolidation then correctly
  # produces a squared/cubed form for mult or cancels for div.

  describe "mult/2 with same-dimension units (different prefix or base)" do
    test "mm * m produces square-millimeter with converted value" do
      assert {:ok, result} = Math.mult(unit!(2, "millimeter"), unit!(3, "meter"))
      assert result.name == "square-millimeter"
      assert_in_delta result.value, 6000.0, 0.0001
    end

    test "m * mm produces square-meter with converted value" do
      assert {:ok, result} = Math.mult(unit!(2, "meter"), unit!(3, "millimeter"))
      assert result.name == "square-meter"
      assert_in_delta result.value, 0.006, 1.0e-6
    end

    test "foot * meter produces square-foot with converted value" do
      assert {:ok, result} = Math.mult(unit!(2, "foot"), unit!(3, "meter"))
      assert result.name == "square-foot"
      # 3 m ≈ 9.8425 ft; 2 * 9.8425 ≈ 19.685
      assert_in_delta result.value, 19.685, 0.01
    end

    test "km * mile produces square-kilometer with converted value" do
      assert {:ok, result} = Math.mult(unit!(2, "kilometer"), unit!(3, "mile"))
      assert result.name == "square-kilometer"
      # 3 mile ≈ 4.8280 km; 2 * 4.8280 ≈ 9.656
      assert_in_delta result.value, 9.656, 0.01
    end
  end

  describe "div/2 with same-dimension units (different prefix or base)" do
    test "mm / m reduces to a dimensionless scalar" do
      assert {:ok, value} = Math.div(unit!(2, "millimeter"), unit!(3, "meter"))
      assert is_number(value)
      # 2 mm / 3000 mm = 0.000666...
      assert_in_delta value, 0.000666, 1.0e-5
    end

    test "km / mile reduces to a dimensionless scalar" do
      assert {:ok, value} = Math.div(unit!(10, "kilometer"), unit!(5, "mile"))
      assert is_number(value)
      # 5 mile ≈ 8.0467 km; 10 / 8.0467 ≈ 1.2427
      assert_in_delta value, 1.2427, 0.001
    end
  end

  # ── power consolidation ──────────────────────────────────────────────

  describe "power consolidation" do
    test "meter * meter = square-meter" do
      assert {:ok, result} = Math.mult(unit!(2, "meter"), unit!(3, "meter"))
      assert result.name == "square-meter"
      assert result.value == 6
    end

    test "square-meter * meter = cubic-meter" do
      assert {:ok, result} = Math.mult(unit!(2, "square-meter"), unit!(3, "meter"))
      assert result.name == "cubic-meter"
      assert result.value == 6
    end

    test "cubic-meter * meter = pow4-meter" do
      assert {:ok, result} = Math.mult(unit!(2, "cubic-meter"), unit!(3, "meter"))
      assert result.name == "pow4-meter"
      assert result.value == 6
    end

    test "square-meter * square-meter = pow4-meter" do
      assert {:ok, result} = Math.mult(unit!(2, "square-meter"), unit!(3, "square-meter"))
      assert result.name == "pow4-meter"
      assert result.value == 6
    end

    test "consolidation in denominator: second * second = square-second" do
      assert {:ok, result} =
               Math.div(unit!(10, "meter"), unit!(2, "second"))
               |> elem(1)
               |> Math.div(unit!(1, "second"))

      assert result.name == "meter-per-square-second"
    end

    test "different units are not consolidated" do
      assert {:ok, result} = Math.mult(unit!(2, "meter"), unit!(3, "kilogram"))
      assert result.name == "kilogram-meter"
    end

    test "SI-prefixed units of the same dimension are aligned to the first operand's unit and consolidated" do
      # kilometer * meter: meter is aligned to kilometer (3 m = 0.003 km),
      # then consolidated into square-kilometer with value 2 * 0.003 = 0.006.
      assert {:ok, result} = Math.mult(unit!(2, "kilometer"), unit!(3, "meter"))
      assert result.name == "square-kilometer"
      assert_in_delta result.value, 0.006, 1.0e-6
    end

    test "same SI-prefixed units consolidate" do
      assert {:ok, result} = Math.mult(unit!(2, "kilometer"), unit!(3, "kilometer"))
      assert result.name == "square-kilometer"
    end
  end

  # ── cross-cancellation ──────────────────────────────────────────────

  describe "cross-cancellation" do
    test "complete cancellation: meter / meter = scalar" do
      assert {:ok, 2.0} = Math.div(unit!(10, "meter"), unit!(5, "meter"))
    end

    test "partial cancellation: square-meter / meter = meter" do
      assert {:ok, result} = Math.div(unit!(12, "square-meter"), unit!(3, "meter"))
      assert result.name == "meter"
      assert result.value == 4.0
    end

    test "partial cancellation: cubic-meter / square-meter = meter" do
      assert {:ok, result} = Math.div(unit!(24, "cubic-meter"), unit!(4, "square-meter"))
      assert result.name == "meter"
      assert result.value == 6.0
    end

    test "cancellation with remainder in denominator: meter / square-meter = per-meter" do
      assert {:ok, result} = Math.div(unit!(10, "meter"), unit!(2, "square-meter"))
      assert result.name == "per-meter"
      assert result.value == 5.0
    end

    test "mult cancels across: (meter-per-second) * (second-per-kilogram) = meter-per-kilogram" do
      assert {:ok, result} =
               Math.mult(unit!(6, "meter-per-second"), unit!(2, "second-per-kilogram"))

      assert result.name == "meter-per-kilogram"
      assert result.value == 12
    end

    test "compound cancellation: (meter-kilogram-per-second) * (second-per-kilogram) = meter" do
      assert {:ok, result} =
               Math.mult(
                 unit!(4, "meter-kilogram-per-second"),
                 unit!(3, "second-per-kilogram")
               )

      assert result.name == "meter"
      assert result.value == 12
    end

    test "full cancellation via mult returns scalar" do
      # (meter / second) * (second / meter) = dimensionless
      assert {:ok, 6} =
               Math.mult(unit!(3, "meter-per-second"), unit!(2, "second-per-meter"))
    end

    test "same-dimension units with different prefixes cancel: kilometer / meter" do
      # meter is aligned to kilometer (2 m = 0.002 km), then 10 km / 0.002 km
      # cancels entirely and yields a dimensionless scalar.
      assert {:ok, value} = Math.div(unit!(10, "kilometer"), unit!(2, "meter"))
      assert is_number(value)
      assert_in_delta value, 5000.0, 1.0e-6
    end

    test "chained div produces correct cancellation" do
      # (meter / second) / second = meter / square-second
      {:ok, step1} = Math.div(unit!(10, "meter"), unit!(2, "second"))
      assert {:ok, result} = Math.div(step1, unit!(1, "second"))
      assert result.name == "meter-per-square-second"
    end
  end

  # ── canonical ordering ──────────────────────────────────────────────

  describe "canonical ordering" do
    test "kilogram sorts before meter" do
      assert {:ok, result} = Math.mult(unit!(2, "meter"), unit!(3, "kilogram"))
      assert result.name == "kilogram-meter"
    end

    test "kilogram-meter-per-square-second (force)" do
      assert {:ok, result} =
               Math.mult(unit!(6, "meter-per-second"), unit!(2, "kilogram-per-second"))

      assert result.name == "kilogram-meter-per-square-second"
    end

    test "meter sorts before second" do
      assert {:ok, result} = Math.mult(unit!(2, "second"), unit!(3, "meter"))
      assert result.name == "meter-second"
    end

    test "second sorts before ampere in denominator" do
      assert {:ok, result} = Math.div(unit!(10, "kilogram"), unit!(2, "ampere-second"))
      assert result.name == "kilogram-per-second-ampere"
    end

    test "candela sorts before everything" do
      assert {:ok, result} = Math.mult(unit!(2, "meter"), unit!(3, "candela"))
      assert result.name == "candela-meter"
    end
  end

  # ── round-trip consistency ──────────────────────────────────────────

  describe "units of one kind on opposite sides of a rate" do
    test "cancel" do
      for {function, {value_1, name_1}, {value_2, name_2}, expected} <- [
            {:mult, {60, "mile-per-hour"}, {30, "minute"}, {30.0, "mile"}},
            {:mult, {30, "minute"}, {60, "mile-per-hour"}, {30.0, "mile"}},
            {:div, {120, "mile"}, {48, "mile-per-hour"}, {2.5, "hour"}},
            {:div, {8, "gigabyte"}, {100, "megabit-per-second"}, {640.0, "second"}},
            {:div, {12, "kilowatt-hour"}, {30, "minute"}, {24.0, "kilowatt"}},
            {:mult, {5, "gram-per-square-meter"}, {1, "hectare"}, {50_000.0, "gram"}},
            {:mult, {1000, "kilogram-per-cubic-meter"}, {2, "liter"}, {2.0, "kilogram"}},
            {:mult, {60_000, "curr-usd-per-year"}, {6, "month"}, {30_000.0, "curr-USD"}}
          ] do
        assert {:ok, result} =
                 apply(Math, function, [unit!(value_1, name_1), unit!(value_2, name_2)])

        assert {name_1, name_2, {result.value, result.name}} == {name_1, name_2, expected}
      end
    end

    test "keep the form of a unit where nothing cancels" do
      for {function, name_1, name_2, expected} <- [
            {:div, "mile", "gallon", "mile-per-gallon"},
            {:div, "gallon", "acre", "gallon-per-acre"},
            {:div, "kilometer-per-hour", "second", "kilometer-per-hour-second"},
            {:mult, "kilowatt", "hour", "kilowatt-hour"},
            {:mult, "acre", "foot", "acre-foot"}
          ] do
        assert {:ok, result} = apply(Math, function, [unit!(6, name_1), unit!(2, name_2)])
        assert result.name == expected
      end
    end

    # A rate per degree Celsius is one per kelvin, but 3 degrees Celsius is a
    # reading of a scale and not 3 kelvins.
    test "are left where one has an offset or no factor" do
      assert {:ok, %{value: 15, name: "watt-celsius-per-kelvin"}} =
               Math.mult(unit!(5, "watt-per-kelvin"), unit!(3, "celsius"))

      assert {:ok, %{value: 15, name: "joule"}} =
               Math.mult(unit!(5, "joule-per-celsius"), unit!(3, "celsius"))

      assert {:ok, %{name: "meter-per-beaufort"}} =
               Math.div(unit!(1, "meter"), unit!(2, "beaufort"))
    end

    test "leave a constant in the name only with the units it counts" do
      consumption = unit!(7, "liter-per-100-kilometer")

      assert {:ok, %{value: 28.0, name: "liter"}} =
               Math.mult(unit!(400, "kilometer"), consumption)

      assert {:ok, %{value: 28.0, name: "liter"}} =
               Math.mult(consumption, unit!(400, "kilometer"))

      assert {:ok, %{value: 200.0, name: "kilometer"}} = Math.div(unit!(14, "liter"), consumption)
      assert {:ok, 1.0} = Math.div(consumption, consumption)

      assert {:ok, %{value: 14, name: "kilogram-liter-per-100-kilometer"}} =
               Math.mult(consumption, unit!(2, "kilogram"))

      assert {:ok, %{name: "square-liter-per-square-kilometer"}} =
               Math.mult(consumption, consumption)
    end

    # Whatever the result is written in, it is the product or the quotient of
    # the two quantities in their base units.
    test "never change the quantity" do
      names =
        ~w(mile minute liter kilogram foot-per-second mile-per-hour liter-per-100-kilometer
           mile-per-gallon kilogram-per-cubic-meter per-second square-foot kilowatt-hour watt
           megabit-per-second gigabyte acre newton-meter meter-per-square-second)

      for name_1 <- names, name_2 <- names, function <- [:mult, :div] do
        {unit_1, unit_2} = {unit!(3, name_1), unit!(7, name_2)}
        {:ok, result} = apply(Math, function, [unit_1, unit_2])
        expected = apply(Kernel, operator(function), [base(unit_1), base(unit_2)])

        assert_in_delta base(result) / expected, 1.0, 1.0e-12, "#{function} #{name_1} #{name_2}"
      end
    end

    defp operator(:mult) do
      :*
    end

    defp operator(:div) do
      :/
    end

    defp base(%Unit{value: value, parsed: parsed}) do
      {:ok, {numerator, denominator}} = Localize.Unit.Conversion.quantity(value, parsed)
      numerator / denominator
    end

    defp base(number) do
      number
    end
  end

  describe "pow/2" do
    test "raises the value and every part of the unit" do
      for {value, name, exponent, expected_value, expected_name} <- [
            {3, "meter", 2, 9, "square-meter"},
            {2, "meter", 3, 8, "cubic-meter"},
            {2, "meter", 5, 32, "pow5-meter"},
            {3, "square-meter", 2, 9, "pow4-meter"},
            {2, "cubic-meter", 3, 8, "pow9-meter"},
            {-2, "meter", 3, -8, "cubic-meter"},
            {10, "meter-per-second", 2, 100, "square-meter-per-square-second"},
            {3, "curr-usd-per-meter", 2, 9, "square-curr-USD-per-square-meter"},
            {2, "meter-square-meter", 2, 4, "pow6-meter"},
            {0, "meter", 2, 0, "square-meter"}
          ] do
        assert {:ok, %Unit{value: ^expected_value, name: ^expected_name}} =
                 Math.pow(unit!(value, name), exponent)
      end
    end

    test "inverts the power for a negative exponent" do
      for {value, name, exponent, expected_value, expected_name} <- [
            {4, "meter", -1, 0.25, "per-meter"},
            {2, "meter", -2, 0.25, "per-square-meter"},
            {-2, "meter", -3, -0.125, "per-cubic-meter"},
            {0.1, "meter", -2, 100.0, "per-square-meter"},
            {4, "per-second", -2, 0.0625, "square-second"},
            {10, "meter-per-second", -2, 0.01, "square-second-per-square-meter"}
          ] do
        assert {:ok, %Unit{value: ^expected_value, name: ^expected_name}} =
                 Math.pow(unit!(value, name), exponent)
      end

      speed = unit!(7, "liter-per-100-kilometer")
      assert Math.pow(speed, -1) == Math.invert(speed)
      assert {:error, %Localize.InvalidValueError{}} = Math.pow(unit!(0, "meter"), -2)
    end

    test "is what multiplying the unit by itself gives" do
      for name <- ["meter", "mile-per-hour", "joule", "liter-per-100-kilometer", "celsius"] do
        unit = unit!(2.5, name)
        {:ok, square} = Math.mult(unit, unit)
        {:ok, cube} = Math.mult(square, unit)

        assert {:ok, %Unit{} = raised} = Math.pow(unit, 2)
        assert raised.name == square.name
        assert_in_delta raised.value, square.value, 1.0e-12

        # The product may keep the 100 of `liter-per-100-kilometer` in its
        # name, where the power takes it into the value.
        assert {:ok, %Unit{} = raised} = Math.pow(unit, 3)
        assert {:ok, %Unit{value: value}} = Unit.convert(cube, raised.name)
        assert_in_delta raised.value, value, 1.0e-12
      end
    end

    test "is undone by the root" do
      speed = unit!(3.0, "meter-per-second")
      {:ok, square} = Math.pow(speed, 2)
      {:ok, cube} = Math.pow(speed, 3)

      assert {:ok, %Unit{value: 3.0, name: "meter-per-second"}} = Math.sqrt(square)
      assert {:ok, %Unit{value: root, name: "meter-per-second"}} = Math.cbrt(cube)
      assert_in_delta root, 3.0, 1.0e-12
    end

    test "an exponent of 1 is the unit and of 0 the number 1" do
      unit = unit!(3, "meter")
      assert Math.pow(unit, 1) == {:ok, unit}
      assert Math.pow(unit, 0) == {:ok, 1}
      assert Math.pow(unit!(2, "meter-per-meter"), 2) == {:ok, 4}
    end

    test "takes a value past the float range as a Decimal" do
      for {value, exponent, expected} <- [
            {1.0e200, 2, "1E+400"},
            {1.0e200, -2, "1E-400"},
            {1.0e-200, -2, "1E+400"},
            {Decimal.new("1.1"), 2, "1.21"},
            {Decimal.new("0.5"), -2, "4"},
            {Decimal.new("Infinity"), 2, "Infinity"}
          ] do
        assert {:ok, %Unit{value: %Decimal{} = raised}} =
                 Math.pow(unit!(value, "meter"), exponent)

        assert Decimal.equal?(raised, Decimal.new(expected))
      end

      assert {:ok, %Unit{value: %Decimal{coef: :NaN}}} =
               Math.pow(unit!(Decimal.new("NaN"), "meter"), -2)

      assert {:error, %Localize.InvalidValueError{}} =
               Math.pow(unit!(Decimal.new("1E+4000"), "meter"), 2)
    end

    test "gives no power above the highest a unit name is read with" do
      assert {:ok, %Unit{name: "pow99-meter"} = raised} = Math.pow(unit!(1, "meter"), 99)
      assert {:ok, %Unit{}} = Unit.new(raised.name)

      for {name, exponent} <- [
            {"meter", 100},
            {"meter", -100},
            {"square-meter", 50},
            {"meter-meter", 60},
            {"meter", 1_000_000_000_000}
          ] do
        assert {:error, %Localize.InvalidValueError{value: ^exponent}} =
                 Math.pow(unit!(2, name), exponent)
      end
    end

    test "returns an error for what it cannot raise" do
      for exponent <- [2.0, 0.5, nil, "2", Decimal.new(2)] do
        assert {:error, %Localize.InvalidValueError{value: ^exponent}} =
                 Math.pow(unit!(2, "meter"), exponent)
      end

      {:ok, no_value} = Unit.new("meter")
      assert {:error, %Localize.UnitNoValueError{operation: :pow}} = Math.pow(no_value, 2)

      for not_a_unit <- [12, nil, "", %{}] do
        assert {:error, %Localize.InvalidValueError{}} = Math.pow(not_a_unit, 2)
      end

      assert {:error, %Localize.InvalidValueError{}} = Math.pow(unit!(1.5, "foot-and-inch"), 2)
    end
  end

  describe "roots of a unit with a constant" do
    test "take the constant into the value" do
      assert {:ok, %Unit{value: value, name: "meter-per-kilometer"}} =
               Math.sqrt(unit!(4, "square-meter-per-100-square-kilometer"))

      assert_in_delta value, 0.2, 1.0e-12

      assert {:ok, %Unit{value: value, name: "meter-per-kilometer"}} =
               Math.cbrt(unit!(8, "cubic-meter-per-1000-cubic-kilometer"))

      assert_in_delta value, 0.2, 1.0e-12

      assert {:error, %Localize.InvalidValueError{value: "liter"}} =
               Math.sqrt(unit!(4, "liter-per-100-kilometer"))
    end
  end

  describe "round-trip consistency" do
    test "add then sub returns original value" do
      a = unit!(10, "meter")
      b = unit!(3, "meter")
      {:ok, added} = Math.add(a, b)
      {:ok, result} = Math.sub(added, b)
      assert_in_delta result.value, 10.0, 0.0001
    end

    test "mult then div by scalar returns original value" do
      u = unit!(7, "kilogram")
      {:ok, multiplied} = Math.mult(u, 3)
      {:ok, result} = Math.div(multiplied, 3)
      assert_in_delta result.value, 7.0, 0.0001
    end

    test "double invert returns same unit type" do
      u = unit!(4, "meter-per-second")
      {:ok, inv1} = Math.invert(u)
      {:ok, inv2} = Math.invert(inv1)
      assert inv2.name == "meter-per-second"
      assert_in_delta inv2.value, 4.0, 0.0001
    end
  end

  describe "arithmetic at the edges of each number type" do
    test "division by zero is an error for every type, as divisor or inversion" do
      for zero <- [0, 0.0, -0.0, Decimal.new(0)] do
        assert {:error, %Localize.InvalidValueError{}} = Math.div(unit!(5, "meter"), zero)
        assert {:error, %Localize.InvalidValueError{}} = Math.invert(unit!(zero, "meter"))
      end

      assert {:error, %Localize.InvalidValueError{}} =
               Math.div(unit!(5, "meter"), unit!(0, "second"))
    end

    test "a result past the float range is the exact Decimal" do
      assert {:ok, %Unit{value: product}} = Math.mult(unit!(1.0e308, "meter"), 10)
      assert Decimal.equal?(product, Decimal.new("1E+309"))

      big = Integer.pow(10, 400)
      assert {:ok, %Unit{value: sum}} = Math.add(unit!(big, "meter"), unit!(0, "meter"))
      assert Decimal.equal?(sum, Decimal.new(big))

      assert {:ok, %Unit{value: inverse}} = Math.invert(unit!(5.0e-324, "meter"))
      assert Decimal.equal?(inverse, Decimal.new("2E+323"))
    end

    test "a result within the float range stays a float" do
      assert {:ok, %Unit{value: 3.0}} = Math.mult(unit!(1.5, "meter"), 2)
      assert {:ok, %Unit{value: 12}} = Math.mult(unit!(3, "meter"), 4)
      assert {:ok, %Unit{value: 0.25}} = Math.invert(unit!(4, "meter"))
    end

    test "infinity less infinity, infinity times zero and infinity over infinity are errors" do
      infinity = Decimal.new("Infinity")

      assert {:error, %Localize.InvalidValueError{}} =
               Math.sub(unit!(infinity, "meter"), unit!(infinity, "meter"))

      assert {:error, %Localize.InvalidValueError{}} = Math.mult(unit!(infinity, "meter"), 0)

      assert {:error, %Localize.InvalidValueError{}} =
               Math.div(unit!(infinity, "meter"), infinity)
    end

    test "an odd root keeps the sign and an even root of a negative number is an error" do
      assert {:ok, %Unit{value: -2.0, name: "meter"}} = Math.cbrt(unit!(-8, "cubic-meter"))
      assert {:error, %Localize.InvalidValueError{}} = Math.sqrt(unit!(-1, "square-meter"))

      assert {:error, %Localize.InvalidValueError{}} =
               Math.sqrt(unit!(Decimal.new("-Infinity"), "square-meter"))
    end

    test "the root of a number past the float range is read from its digits" do
      assert {:ok, %Unit{value: 1.0e200}} = Math.sqrt(unit!(Integer.pow(10, 400), "square-meter"))

      assert {:ok, %Unit{value: root}} = Math.sqrt(unit!(Decimal.new("1E+6000"), "square-meter"))
      assert Decimal.equal?(root, Decimal.new("1E+3000"))

      assert {:ok, %Unit{value: nan}} = Math.sqrt(unit!(Decimal.new("NaN"), "square-meter"))
      assert Decimal.nan?(nan)
    end
  end

  describe "arithmetic past the Decimal exponent range" do
    test "a square or cube root of a value past 10^6144 is a Decimal" do
      {:ok, area} = Unit.new(Integer.pow(10, 6145), "pow2-meter")
      assert {:ok, %Unit{value: %Decimal{} = side}} = Math.sqrt(area)
      assert Decimal.compare(side, Decimal.new("3.16E+3072")) == :gt
      assert Decimal.compare(side, Decimal.new("3.17E+3072")) == :lt

      {:ok, volume} = Unit.new(Decimal.new(-1, 1, 6201), "pow3-meter")
      assert {:ok, %Unit{value: %Decimal{sign: -1}}} = Math.cbrt(volume)
    end

    test "a finite sum past the range is an error, never infinity" do
      {:ok, length} = Unit.new(Decimal.new(1, 1, 6200), "meter")
      assert {:error, %Localize.InvalidValueError{}} = Math.add(length, length)
      assert {:error, %Localize.InvalidValueError{}} = Math.mult(length, length)
    end

    test "floats of opposite sign near the limit sum to a float" do
      {:ok, a} = Unit.new(1.7e308, "meter")
      {:ok, b} = Unit.new(-1.7e308, "meter")
      {:ok, c} = Unit.new(1.0e308, "meter")
      assert {:ok, %Unit{value: +0.0}} = Math.add(a, b)
      assert {:ok, %Unit{value: value}} = Math.sub(a, c)
      assert is_float(value)
    end
  end

  describe "arithmetic on units whose factor is outside the float range" do
    test "adding and multiplying such units does not raise" do
      {:ok, volume} = Unit.new(1, "pow11-quettameter")
      assert {:ok, %Unit{value: value}} = Math.add(volume, volume)
      assert value == 2 or value == 2.0
      assert {:ok, %Unit{}} = Math.mult(volume, 3)
    end
  end
end
