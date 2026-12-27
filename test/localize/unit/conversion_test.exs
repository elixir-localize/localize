defmodule Localize.Unit.ConversionTest do
  use ExUnit.Case, async: true

  doctest Localize.Unit.Conversion
  doctest Localize.Unit.Conversion.Beaufort

  alias Localize.Unit.Conversion

  # ── convertible?/2 ──────────────────────────────────────────────────

  describe "convertible?/2" do
    test "same-category units are convertible" do
      assert Conversion.convertible?("foot", "meter")
      assert Conversion.convertible?("mile-per-hour", "meter-per-second")
      assert Conversion.convertible?("celsius", "fahrenheit")
      assert Conversion.convertible?("kilogram", "pound")
    end

    test "different-category units are not convertible" do
      refute Conversion.convertible?("foot", "kilogram")
      refute Conversion.convertible?("meter", "second")
      refute Conversion.convertible?("watt", "joule")
    end

    test "unit is convertible with itself" do
      assert Conversion.convertible?("meter", "meter")
    end
  end

  # ── convert/3 ───────────────────────────────────────────────────────

  describe "convert/3 basic" do
    test "identity conversion" do
      assert {:ok, 1000.0} = Conversion.convert(1000, "meter", "meter")
    end

    test "returns error for incompatible units" do
      assert {:error, _} = Conversion.convert(1, "meter", "kilogram")
    end

    test "returns error for unknown units" do
      assert {:error, _} = Conversion.convert(1, "foobar", "meter")
    end

    test "accepts integer input" do
      assert {:ok, _} = Conversion.convert(100, "foot", "meter")
    end

    test "accepts float input" do
      assert {:ok, _} = Conversion.convert(100.0, "foot", "meter")
    end
  end

  describe "convert/3 temperature" do
    test "32 fahrenheit → 0 celsius" do
      assert {:ok, result} = Conversion.convert(32, "fahrenheit", "celsius")
      assert_in_delta result, 0.0, 0.001
    end

    test "212 fahrenheit → 100 celsius" do
      assert {:ok, result} = Conversion.convert(212, "fahrenheit", "celsius")
      assert_in_delta result, 100.0, 0.001
    end

    test "0 celsius → 273.15 kelvin" do
      assert {:ok, result} = Conversion.convert(0, "celsius", "kelvin")
      assert_in_delta result, 273.15, 0.001
    end

    test "100 celsius → 373.15 kelvin" do
      assert {:ok, result} = Conversion.convert(100, "celsius", "kelvin")
      assert_in_delta result, 373.15, 0.001
    end
  end

  describe "convert!/3" do
    test "returns value directly on success" do
      assert 304.8 = Conversion.convert!(1000, "foot", "meter")
    end

    test "raises on error" do
      assert_raise Localize.UnitConversionError, fn ->
        Conversion.convert!(1, "meter", "kilogram")
      end
    end
  end

  # ── CLDR unitsTest.txt validation ───────────────────────────────────
  #
  # The test data format is:
  #   quantity ; source_unit ; target_unit ; conversion_expression ; expected_result_for_1000
  #
  # We convert 1000 of the source unit to the target unit and compare
  # against the expected value at the precision indicated by the test data.

  @test_data_path Path.join(
                    File.cwd!(),
                    "test/support/data/conversion_test_data.txt"
                  )

  @external_resource @test_data_path

  @test_cases File.read!(@test_data_path)
              |> String.split("\n")
              |> Enum.reject(fn line ->
                String.starts_with?(line, "#") or String.trim(line) == ""
              end)
              |> Enum.map(fn line ->
                [_quantity, source, target, _expression, expected] =
                  String.split(line, "\t;\t")

                source = String.trim(source)
                target = String.trim(target)
                expected = String.trim(expected) |> String.replace(",", "")

                {source, target, expected}
              end)

  describe "CLDR unitsTest.txt conversions (1000 x → y)" do
    for {source, target, expected_str} <- @test_cases do
      @source source
      @target target
      @expected_str expected_str

      test "#{source} → #{target} (expected #{expected_str})" do
        expected = parse_test_number(@expected_str)

        case Conversion.convert(1000, @source, @target) do
          {:ok, result} ->
            precision = determine_precision(@expected_str)

            assert_in_delta result,
                            expected,
                            precision,
                            "Converting 1000 #{@source} → #{@target}: expected #{expected}, got #{result}"

          {:error, reason} ->
            flunk("Failed to convert #{@source} → #{@target}: #{reason}")
        end
      end
    end
  end

  # ── Helpers ─────────────────────────────────────────────────────────

  defp parse_test_number(string) do
    cleaned = String.replace(string, ",", "")

    cond do
      String.contains?(cleaned, "E") ->
        {value, ""} = Float.parse(cleaned)
        value

      String.contains?(cleaned, ".") ->
        {value, ""} = Float.parse(cleaned)
        value

      true ->
        String.to_integer(cleaned) * 1.0
    end
  end

  # Determine acceptable precision based on the expected value's
  # significant digits in the test data.
  defp determine_precision(expected_str) do
    cleaned = String.replace(expected_str, ",", "")

    cond do
      String.contains?(cleaned, "E") ->
        # Scientific notation: precision is relative
        {value, ""} = Float.parse(cleaned)
        abs(value) * 1.0e-4

      String.contains?(cleaned, ".") ->
        # Count decimal places
        [_int, frac] = String.split(cleaned, ".")
        decimal_places = String.length(frac)
        :math.pow(10, -decimal_places) * 5

      true ->
        0.5
    end
  end

  describe "convert/3 rounds once" do
    test "a whole number of units converts to a whole number" do
      for {many, from, to} <- [
            {12, "inch", "foot"},
            {3, "foot", "yard"},
            {60, "arc-minute", "degree"},
            {3_600, "arc-second", "degree"},
            {14, "pound", "stone"},
            {16, "ounce", "pound"},
            {5_280, "foot", "mile"}
          ],
          count <- 1..200 do
        assert Conversion.convert(count * many, from, to) == {:ok, count * 1.0}
        assert Conversion.convert(count, to, from) == {:ok, count * many * 1.0}

        assert Conversion.convert(Decimal.new(count * many), from, to) ==
                 {:ok, Decimal.new(count)}
      end
    end

    test "an angle in radians is exact in terms of CLDR's ratio for pi" do
      # A full turn is 2 * 411557987/131002976 radians.
      assert Conversion.convert(1, "revolution", "radian") ==
               {:ok, 2 * 411_557_987 / 131_002_976}

      assert Conversion.convert(411_557_987, "radian", "degree") ==
               {:ok, 180.0 * 131_002_976}
    end

    test "a Decimal converted to its own unit keeps its digits" do
      assert Conversion.convert(Decimal.new("1.50"), "foot", "foot") ==
               {:ok, Decimal.new("1.50")}
    end

    test "zero keeps its sign, except across an offset" do
      assert {:ok, zero} = Conversion.convert(-0.0, "foot", "meter")
      assert zero === -0.0

      assert {:ok, %Decimal{sign: -1, coef: 0}} =
               Conversion.convert(Decimal.new("-0"), "foot", "meter")

      assert {:ok, 273.15} = Conversion.convert(-0.0, "celsius", "kelvin")
    end
  end

  describe "convert/3 past the float range" do
    test "a linear conversion whose float result would overflow is the exact Decimal" do
      expected = Decimal.div(Decimal.from_float(1.0e308), Decimal.from_float(0.3048))
      assert {:ok, %Decimal{} = feet} = Conversion.convert(1.0e308, "meter", "foot")
      assert Decimal.equal?(feet, expected)

      assert {:ok, %Decimal{}} = Conversion.convert(Integer.pow(10, 400), "meter", "foot")
      assert {:ok, %Decimal{}} = Conversion.convert(1.0e308, "celsius", "fahrenheit")
      assert {:ok, %Decimal{}} = Conversion.convert(-1.0e308, "kelvin", "fahrenheit")
    end

    test "a conversion within the float range is a float, as before" do
      assert {:ok, feet} = Conversion.convert(1.5, "meter", "foot")
      assert_in_delta feet, 4.921259842519685, 1.0e-12
      assert {:ok, 700.0} = Conversion.convert(7, "meter", "centimeter")
    end

    test "a special conversion clamps a base past the float range" do
      assert {:ok, 17.0} = Conversion.convert(1.0e308, "kilometer-per-hour", "beaufort")
    end
  end

  describe "convert/3 past the Decimal exponent range" do
    test "a finite value is never converted to infinity" do
      assert {:error, %Localize.InvalidValueError{}} =
               Conversion.convert(Integer.pow(10, 6200), "meter", "kilometer")

      assert {:error, %Localize.InvalidValueError{}} =
               Conversion.convert(Integer.pow(10, 6100), "quettameter", "quectometer")
    end

    test "Decimal NaN converted to Beaufort stays NaN" do
      assert {:ok, %Decimal{coef: :NaN}} =
               Conversion.convert(Decimal.new("NaN"), "kilometer-per-hour", "beaufort")
    end
  end

  describe "convert/3 with unit factors outside the float range" do
    test "a factor past the float range converts in Decimal" do
      assert {:ok, %Decimal{} = result} =
               Conversion.convert(1, "pow11-quettameter", "pow11-meter")

      assert Decimal.compare(result, Decimal.new("9.9E+329")) == :gt
      assert Decimal.compare(result, Decimal.new("1.1E+330")) == :lt
    end

    test "a factor below the float range is not read as zero" do
      assert {:ok, %Decimal{} = result} =
               Conversion.convert(1, "pow15-meter", "pow15-quectometer")

      assert Decimal.compare(result, Decimal.new("9.9E+449")) == :gt

      assert {:ok, %Decimal{coef: :inf}} =
               Conversion.convert(Decimal.new("Infinity"), "pow15-quectometer", "pow15-meter")
    end

    test "a constant past the float range is a factor, not a raise" do
      assert {:ok, %Decimal{} = result} = Conversion.convert(1, "meter-per-1e400", "meter")
      assert Decimal.equal?(result, Decimal.new("1E-400"))
    end

    test "a float result inside the float range stays a float" do
      assert {:ok, 2.5} = Conversion.convert(2.5, "pow11-quettameter", "pow11-quettameter")
      assert {:ok, 1.0} = Conversion.convert(1000, "meter", "kilometer")
    end

    test "Beaufort has nothing below force 0" do
      for speed <- [0, -0.0, 0.1, 0.15] do
        assert {:ok, +0.0} = Conversion.convert(speed, "meter-per-second", "beaufort")
      end
    end
  end

  # TR35 "Conversion Mechanisms": "one can convert from any unit to related
  # reciprocals". The first two are its worked examples.
  describe "convert/3 to a unit of the reciprocal" do
    test "the examples of TR35" do
      assert Conversion.convert(50, "mile-per-gallon", "liter-per-100-kilometer") ==
               {:ok, 112_903 / 24_000}

      assert Conversion.convert(50, "foot-per-minute", "hour-per-mile") == {:ok, 1.76}
    end

    test "there and back is the same value" do
      for {name, reciprocal} <- [
            {"mile-per-gallon", "liter-per-100-kilometer"},
            {"meter-per-second", "minute-per-kilometer"},
            {"kilogram-per-cubic-meter", "liter-per-pound"}
          ] do
        {:ok, there} = Conversion.convert(Decimal.new("7.25"), name, reciprocal)
        {:ok, back} = Conversion.convert(there, reciprocal, name)

        assert {name, Decimal.equal?(Decimal.round(back, 12), Decimal.new("7.25"))} ==
                 {name, true}
      end
    end

    test "a negative value stays negative" do
      assert Conversion.convert(-50, "foot-per-minute", "hour-per-mile") == {:ok, -1.76}
    end

    test "zero, the infinities and NaN" do
      for {value, expected} <- [
            {0, "Infinity"},
            {0.0, "Infinity"},
            {Decimal.new("Infinity"), "0"},
            {Decimal.new("-Infinity"), "0"},
            {Decimal.new("NaN"), "NaN"}
          ] do
        assert {:ok, converted} =
                 Conversion.convert(value, "mile-per-gallon", "liter-per-100-kilometer")

        assert {value, to_string(decimal(converted))} == {value, expected}
      end
    end

    test "a unit of neither the quantity nor its reciprocal is an error" do
      assert {:error, %Localize.UnitConversionError{}} =
               Conversion.convert(1, "mile-per-gallon", "meter")
    end

    test "is not a sum, a difference or a comparison" do
      distance = Localize.Unit.new!(30, "mile-per-gallon")
      consumption = Localize.Unit.new!(7, "liter-per-100-kilometer")

      refute Conversion.convertible?("mile-per-gallon", "liter-per-100-kilometer")

      for function <- [&Localize.Unit.add/2, &Localize.Unit.sub/2, &Localize.Unit.compare/2] do
        assert {:error, %{__exception__: true}} = function.(distance, consumption)
      end
    end

    defp decimal(%Decimal{} = value) do
      Decimal.normalize(value)
    end

    defp decimal(value) when is_float(value) do
      value
      |> Decimal.from_float()
      |> Decimal.normalize()
    end
  end

  describe "negative_zero?/1" do
    # `0.0 === -0.0` is true before OTP 27, where every float zero was taken
    # for a negative one and 0 feet was written "-0 feet".
    test "tells the two float zeros apart by their sign" do
      <<negative_zero::float>> = <<1::1, 0::63>>
      <<zero::float>> = <<0::64>>

      assert Conversion.negative_zero?(negative_zero)
      refute Conversion.negative_zero?(zero)
      refute Conversion.negative_zero?(-1.0)
      refute Conversion.negative_zero?(0)
      assert Conversion.negative_zero?(Decimal.new("-0"))
      refute Conversion.negative_zero?(Decimal.new("0"))
    end
  end
end
