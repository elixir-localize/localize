defmodule Localize.UnitApiCoverageTest do
  use ExUnit.Case, async: true

  alias Localize.Unit

  # Mixed units and how many of the smallest unit each of their units is,
  # with the names en writes them by. The tests of splitting and comparing
  # count quantities in whole thousandths of the smallest unit, so what they
  # expect comes from integer arithmetic and no conversion factor.
  @ladders [
    [{"foot", 12, "foot", "feet"}, {"inch", 1, "inch", "inches"}],
    [{"stone", 14, "stone", "stones"}, {"pound", 1, "pound", "pounds"}],
    [{"pound", 16, "pound", "pounds"}, {"ounce", 1, "ounce", "ounces"}],
    [{"meter", 100, "meter", "meters"}, {"centimeter", 1, "centimeter", "centimeters"}],
    [
      {"degree", 3_600, "degree", "degrees"},
      {"arc-minute", 60, "arcminute", "arcminutes"},
      {"arc-second", 1, "arcsecond", "arcseconds"}
    ],
    [
      {"day", 86_400, "day", "days"},
      {"hour", 3_600, "hour", "hours"},
      {"minute", 60, "minute", "minutes"},
      {"second", 1, "second", "seconds"}
    ],
    [
      {"mile", 63_360, "mile", "miles"},
      {"yard", 36, "yard", "yards"},
      {"foot", 12, "foot", "feet"},
      {"inch", 1, "inch", "inches"}
    ]
  ]

  defp unit!(value, name) do
    Unit.new!(value, name)
  end

  # Quantities in thousandths of the smallest unit: every one near a
  # multiple of a unit, where rounding carries, and others at random.
  defp quantities(ladder) do
    :rand.seed(:exsss, {4, 5, 6})

    near =
      for {_name, size, _one, _other} <- ladder,
          count <- [0, 1, 2, 5, 59],
          offset <- [-501, -500, -499, -50, -1, 0, 1, 49, 50, 500, 501] do
        abs(count * size * 1_000 + offset)
      end

    [{_name, largest, _one, _other} | _rest] = ladder
    random = for _count <- 1..60, do: :rand.uniform(largest * 5_000)

    Enum.uniq(near ++ random)
  end

  # The number `thousandths / 1000`, as each type that can hold it.
  defp values(thousandths) do
    whole =
      if rem(thousandths, 1_000) == 0 do
        [div(thousandths, 1_000)]
      else
        []
      end

    [decimal(thousandths), thousandths / 1_000 | whole]
  end

  defp decimal(thousandths) do
    sign =
      if thousandths < 0 do
        -1
      else
        1
      end

    Decimal.new(sign, abs(thousandths), -3)
  end

  # Whole numbers of each unit but the last, and thousandths of the last.
  defp split(thousandths, ladder) do
    {higher, [_last]} = Enum.split(ladder, -1)

    Enum.map_reduce(higher, thousandths, fn {_name, size, _one, _other}, rest ->
      {div(rest, size * 1_000), rem(rest, size * 1_000)}
    end)
  end

  # Half to even, the default mode, to a number of fraction digits.
  defp rounded(thousandths, digits) do
    step = Integer.pow(10, 3 - digits)
    quotient = div(thousandths, step)
    twice = 2 * rem(thousandths, step)

    if twice > step or (twice == step and rem(quotient, 2) == 1) do
      (quotient + 1) * step
    else
      quotient * step
    end
  end

  # What a mixed unit is written as, by TR35: rounded once, in the last
  # unit; zeros left out, or the highest unit written if there is nothing
  # else; and the minus sign on the first unit only.
  defp expected_text(thousandths, ladder, digits, sign) do
    {whole_numbers, last} =
      thousandths
      |> rounded(digits)
      |> split(ladder)

    numbers = Enum.map(whole_numbers, &(&1 * 1_000)) ++ [last]
    parts = for {number, unit} <- Enum.zip(numbers, ladder), number != 0, do: {number, unit}

    parts =
      if Enum.empty?(parts) do
        [{0, hd(ladder)}]
      else
        parts
      end

    sign <> joined(Enum.map(parts, &expected_part/1))
  end

  defp expected_part({1_000, {_name, _size, one, _other}}) do
    "1 " <> one
  end

  defp expected_part({number, {_name, _size, _one, other}}) do
    number_text(number) <> " " <> other
  end

  defp number_text(thousandths) do
    whole = grouped(div(thousandths, 1_000))

    fraction =
      thousandths
      |> rem(1_000)
      |> Integer.to_string()
      |> String.pad_leading(3, "0")
      |> String.trim_trailing("0")

    if fraction == "" do
      whole
    else
      whole <> "." <> fraction
    end
  end

  defp grouped(whole) when whole < 1_000 do
    Integer.to_string(whole)
  end

  defp grouped(whole) do
    "#{div(whole, 1_000)}," <> String.pad_leading("#{rem(whole, 1_000)}", 3, "0")
  end

  defp joined(parts) do
    Enum.join(parts, ", ")
  end

  defp names(ladder) do
    Enum.map(ladder, fn {name, _size, _one, _other} -> name end)
  end

  describe "convert/2 error and mixed-unit paths" do
    test "a unit without a value cannot be converted" do
      assert {:error, %Localize.UnitNoValueError{operation: :convert}} =
               Unit.convert(Unit.new!("meter"), "foot")
    end

    test "converts a scalar unit to a mixed unit" do
      {:ok, mixed} = Unit.convert(unit!(180, "centimeter"), "foot-and-inch")

      assert mixed.name == "foot-and-inch"
      assert [5, inches] = mixed.value
      assert_in_delta inches, 10.866141732283467, 1.0e-9
    end

    test "converts a mixed unit back to a scalar unit" do
      {:ok, mixed} = Unit.convert(unit!(180, "centimeter"), "foot-and-inch")
      {:ok, back} = Unit.convert(mixed, "centimeter")

      assert back.name == "centimeter"
      assert_in_delta back.value, 180.0, 1.0e-9
    end

    test "converts a mixed unit to another mixed unit" do
      # Regression: convert_to_mixed/3 used to pass the mixed source name
      # ("foot-and-inch") to Conversion.convert/3 instead of the effective
      # first-component name, so mixed → mixed conversion always failed
      # with {:error, %UnitConversionError{reason: :mixed_units}}.
      #
      # 5 feet 10 inches = 70 inches = 1 yard 2 feet 10 inches.
      {:ok, mixed} = Unit.convert(unit!(70, "inch"), "foot-and-inch")
      assert [5, source_inches] = mixed.value
      assert_in_delta source_inches, 10.0, 1.0e-9

      {:ok, remixed} = Unit.convert(mixed, "yard-and-foot-and-inch")

      assert remixed.name == "yard-and-foot-and-inch"
      assert [1, 2, inches] = remixed.value
      assert_in_delta inches, 10.0, 1.0e-9
    end

    test "converts a mixed unit with a fractional component to another mixed unit" do
      # 180 centimeters = 70.8661... inches = 1 yard 2 feet 10.8661... inches.
      {:ok, mixed} = Unit.convert(unit!(180, "centimeter"), "foot-and-inch")
      {:ok, remixed} = Unit.convert(mixed, "yard-and-foot-and-inch")

      assert remixed.name == "yard-and-foot-and-inch"
      assert [1, 2, inches] = remixed.value
      assert_in_delta inches, 10.866141732283467, 1.0e-9
    end

    test "a mixed unit holds exactly the quantity it was converted from" do
      for ladder <- @ladders,
          mixed_name = Enum.join(names(ladder), "-and-"),
          smallest = List.last(names(ladder)),
          quantity <- quantities(ladder),
          thousandths <- [quantity, -quantity],
          value <- values(thousandths) do
        {whole_numbers, last} = split(thousandths, ladder)

        assert {:ok, %{value: converted} = mixed} =
                 Unit.convert(unit!(value, smallest), mixed_name)

        assert {^whole_numbers, [converted_last]} = Enum.split(converted, -1)
        assert is_struct(converted_last, Decimal) == is_struct(value, Decimal)

        if is_float(converted_last) do
          assert converted_last == last / 1_000
        else
          assert Decimal.equal?(converted_last, decimal(last))
        end

        assert {:ok, %{value: back}} = Unit.convert(mixed, smallest)
        assert back == value or Decimal.equal?(back, value)
      end
    end

    test "a single number of a mixed unit is of its first unit" do
      assert {:ok, %{value: 66.0}} = Unit.convert(unit!(5.5, "foot-and-inch"), "inch")

      assert {:ok, %{value: [5, 6.0]}} =
               Unit.convert(unit!(5.5, "foot-and-inch"), "foot-and-inch")
    end

    test "a mixed unit with a power" do
      assert {:ok, %{value: [2, 72.0]}} =
               Unit.convert(unit!(2.5, "square-foot"), "square-foot-and-square-inch")
    end

    test "a rounded remainder that fills the unit above is carried into it" do
      # One quectometer, 10^-30 meters, short of a foot. The remainder is
      # nearer to 12.0 than to any other float.
      almost = 3_048 * Integer.pow(10, 26) - 1

      assert {:ok, %{value: [1, +0.0]}} =
               Unit.convert(unit!(almost, "quectometer"), "foot-and-inch")

      assert {:ok, %{value: [-1, zero]}} =
               Unit.convert(unit!(-almost, "quectometer"), "foot-and-inch")

      assert zero == 0

      # Two boundaries are crossed at once.
      assert {:ok, %{value: [1, 0, +0.0]}} =
               Unit.convert(unit!(3 * almost + 2, "quectometer"), "yard-and-foot-and-inch")

      # A `Decimal` can hold it.
      assert {:ok, %{value: [0, inches]}} =
               Unit.convert(unit!(Decimal.new(almost), "quectometer"), "foot-and-inch")

      assert Decimal.compare(inches, 12) == :lt
    end

    test "values with no whole part, and those no float holds" do
      infinity = Decimal.new("Infinity")
      huge = Integer.pow(10, 400)

      assert {:ok, %{value: [^infinity, 0]}} =
               Unit.convert(unit!(infinity, "foot"), "foot-and-inch")

      assert {:ok, %{value: [%Decimal{coef: :NaN}, 0]}} =
               Unit.convert(unit!(Decimal.new("NaN"), "foot"), "foot-and-inch")

      assert {:ok, %{value: [^huge, +0.0]}} = Unit.convert(unit!(huge, "foot"), "foot-and-inch")

      assert {:ok, %{value: [9_007_199_254_740_993, inches]}} =
               Unit.convert(unit!(Decimal.new("9007199254740993.5"), "foot"), "foot-and-inch")

      assert Decimal.equal?(inches, 6)
    end

    test "a value past Decimal's exponent range is an error" do
      assert {:error, %Localize.InvalidValueError{}} =
               Unit.convert(unit!(Decimal.new(1, 1, 999_999_999), "foot"), "foot-and-inch")
    end

    test "only the first unit of a mixed unit has an offset" do
      # Half a degree Celsius is nine tenths of a degree Fahrenheit.
      assert {:ok, %{value: [66, 0.9]} = mixed} =
               Unit.convert(unit!(66.5, "celsius"), "celsius-and-fahrenheit")

      assert {:ok, %{value: 66.5}} = Unit.convert(mixed, "celsius")
    end

    test "units that no mixed unit can hold are errors" do
      assert {:error, %Localize.UnitConversionError{reason: :not_convertible}} =
               Unit.convert(unit!(5.5, "foot"), "foot-and-pound")

      assert {:error, %Localize.UnitConversionError{reason: :not_convertible}} =
               Unit.convert(unit!(5.5, "foot-and-pound"), "foot")

      assert {:error, %Localize.UnitConversionError{reason: :special_conversion}} =
               Unit.convert(unit!(5.5, "meter-per-second"), "beaufort-and-knot")
    end

    test "convert!/2 raises when units are not convertible" do
      assert_raise Localize.UnitConversionError, fn ->
        Unit.convert!(unit!(1, "meter"), "kilogram")
      end
    end
  end

  describe "convert_measurement_system/2" do
    test "converts to the UK preference" do
      {:ok, converted} = Unit.convert_measurement_system(unit!(100, "meter"), :uk)

      assert converted.name == "mile"
      assert_in_delta converted.value, 0.0621371192237334, 1.0e-12
    end

    test "converts to the metric preference" do
      {:ok, converted} = Unit.convert_measurement_system(unit!(5000, "meter"), :metric)

      assert converted.name == "kilometer"
      assert converted.value == 5.0
    end

    test "converts temperature to the US preference" do
      {:ok, converted} = Unit.convert_measurement_system(unit!(30, "celsius"), :us)

      assert converted.name == "fahrenheit"
      assert_in_delta converted.value, 86.0, 1.0e-9
    end

    test "an invalid system returns an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{value: :bogus}} =
               Unit.convert_measurement_system(unit!(100, "meter"), :bogus)
    end

    test "a unit without a value returns a UnitNoValueError" do
      assert {:error, %Localize.UnitNoValueError{}} =
               Unit.convert_measurement_system(Unit.new!("meter"), :us)
    end
  end

  describe "compare/2" do
    test "equal values across unit scales" do
      assert Unit.compare(unit!(1, "kilometer"), unit!(1000, "meter")) == :eq
    end

    test "quantities compare as their whole numbers of thousandths do" do
      for ladder <- @ladders,
          {name_1, size_1, _one, _other} <- ladder,
          {name_2, size_2, _one, _other} <- ladder,
          count <- [0, 1, 7, 1_001, 123_456],
          difference <- [-1, 0, 1],
          sign <- [1, -1] do
        # The two quantities differ by a thousandth of the second unit.
        thousandths_1 = sign * count * size_2 * 1_000
        thousandths_2 = sign * count * size_1 * 1_000 + difference

        expected =
          cond do
            difference > 0 -> :lt
            difference < 0 -> :gt
            true -> :eq
          end

        for value_1 <- values(thousandths_1), value_2 <- values(thousandths_2) do
          unit_1 = unit!(value_1, name_1)
          unit_2 = unit!(value_2, name_2)

          assert Unit.compare(unit_1, unit_2) == expected,
                 "#{inspect(value_1)} #{name_1} and #{inspect(value_2)} #{name_2}"

          assert Unit.compare(unit_2, unit_1) == opposite(expected)
        end
      end
    end

    test "a unit equals itself converted, though the conversion is rounded" do
      for {from, to} <- [
            {"foot", "yard"},
            {"kilometer-per-hour", "mile-per-hour"},
            {"celsius", "fahrenheit"},
            {"kilogram", "stone-and-pound"},
            {"centimeter", "yard-and-foot-and-inch"},
            {"radian", "degree-and-arc-minute-and-arc-second"}
          ],
          count <- -100..100,
          value <- [count, count / 7, Decimal.div(count, 7)] do
        unit = unit!(value, from)
        converted = Unit.convert!(unit, to)

        assert Unit.compare(unit, converted) == :eq, "#{value} #{from}"
        assert Unit.compare(converted, unit) == :eq, "#{value} #{from}"
      end

      # The next float is another quantity, and an integer is not rounded.
      assert Unit.compare(unit!(1, "foot"), unit!(0.33333333333333337, "yard")) == :lt
      assert Unit.compare(unit!(0.33333333333333326, "yard"), unit!(1, "foot")) == :lt

      almost = 3_048 * Integer.pow(10, 26) - 1
      assert Unit.compare(unit!(almost, "quectometer"), unit!(1, "foot")) == :lt
    end

    test "a mixed unit compares by its whole quantity" do
      {:ok, mixed} = Unit.convert(unit!(66, "inch"), "foot-and-inch")

      assert Unit.compare(mixed, unit!(5.5, "foot")) == :eq
      assert Unit.compare(unit!(65, "inch"), mixed) == :lt
      assert Unit.compare(unit!(5.5, "foot-and-inch"), mixed) == :eq

      assert {:error, %Localize.UnitConversionError{}} =
               Unit.compare(unit!(1, "foot-and-pound"), unit!(1, "foot"))
    end

    test "temperatures compare across their offsets" do
      assert Unit.compare(unit!(-40, "celsius"), unit!(-40, "fahrenheit")) == :eq
      assert Unit.compare(unit!(37, "celsius"), unit!(98.6, "fahrenheit")) == :eq
      assert Unit.compare(unit!(0, "kelvin"), unit!(-273.15, "celsius")) == :eq
      assert Unit.compare(unit!(37, "celsius"), unit!(98.61, "fahrenheit")) == :lt
    end

    test "Beaufort compares on its own scale" do
      assert Unit.compare(unit!(5, "beaufort"), unit!(5, "beaufort")) == :eq
      assert Unit.compare(unit!(5, "beaufort"), unit!(9.4, "meter-per-second")) == :eq
      assert Unit.compare(unit!(9.4, "meter-per-second"), unit!(5, "beaufort")) == :eq
      assert Unit.compare(unit!(6, "beaufort"), unit!(9.4, "meter-per-second")) == :gt
      assert Unit.compare(unit!(5, "beaufort"), unit!(5.0, "meter-per-second")) == :gt
    end

    test "values past the float range, the infinities and NaN" do
      huge = Integer.pow(10, 400)
      infinity = Decimal.new("Infinity")
      negative_infinity = Decimal.new("-Infinity")
      not_a_number = Decimal.new("NaN")

      assert Unit.compare(unit!(huge, "meter"), unit!(1, "meter")) == :gt
      assert Unit.compare(unit!(huge, "meter"), unit!(huge * 100, "centimeter")) == :eq
      assert Unit.compare(unit!(huge, "meter"), unit!(huge * 100 + 1, "centimeter")) == :lt
      assert Unit.compare(unit!(infinity, "inch"), unit!(huge, "foot")) == :gt
      assert Unit.compare(unit!(infinity, "inch"), unit!(infinity, "foot")) == :eq
      assert Unit.compare(unit!(negative_infinity, "inch"), unit!(-huge, "foot")) == :lt

      for other <- [1, infinity, not_a_number] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Unit.compare(unit!(not_a_number, "inch"), unit!(other, "foot"))

        assert {:error, %Localize.InvalidValueError{}} =
                 Unit.compare(unit!(other, "inch"), unit!(not_a_number, "foot"))
      end
    end

    test "less than and greater than" do
      assert Unit.compare(unit!(1, "meter"), unit!(2, "meter")) == :lt
      assert Unit.compare(unit!(3, "meter"), unit!(2, "meter")) == :gt
    end

    test "Decimal values are compared numerically" do
      assert Unit.compare(unit!(Decimal.new("1.5"), "meter"), unit!(150, "centimeter")) == :eq
    end

    test "incompatible units return a conversion error" do
      assert {:error, %Localize.UnitConversionError{reason: :not_convertible}} =
               Unit.compare(unit!(1, "meter"), unit!(1, "kilogram"))
    end

    test "a unit without a value returns a UnitNoValueError" do
      assert {:error, %Localize.UnitNoValueError{operation: :compare}} =
               Unit.compare(Unit.new!("meter"), unit!(1, "meter"))
    end
  end

  defp opposite(:lt) do
    :gt
  end

  defp opposite(:gt) do
    :lt
  end

  defp opposite(:eq) do
    :eq
  end

  describe "to_string/2 with a mixed unit" do
    test "a list of units is rounded once and written as TR35 says" do
      for ladder <- @ladders,
          quantity <- quantities(ladder),
          {sign, text_sign} <- [{1, ""}, {-1, "-"}],
          digits <- 0..3 do
        {whole_numbers, last} = split(quantity, ladder)

        for last_value <- values(sign * last), sign == 1 or quantity != 0 do
          units =
            whole_numbers
            |> Enum.map(&(sign * &1))
            |> Kernel.++([last_value])
            |> Enum.zip(names(ladder))
            |> Enum.map(fn {value, name} -> unit!(value, name) end)

          assert Unit.to_string(units, max_fractional_digits: digits, locale: :en) ==
                   {:ok, expected_text(quantity, ladder, digits, text_sign)}
        end
      end
    end

    test "a usage is split from the exact quantity" do
      usages = [
        {:person_height, "en-US", Enum.at(@ladders, 0), 36_000},
        {:person, "en-GB", Enum.at(@ladders, 1), 14_000}
      ]

      for {usage, locale, ladder, smallest_quantity} <- usages,
          quantity <- quantities(ladder),
          quantity >= smallest_quantity,
          {sign, text_sign} <- [{1, ""}, {-1, "-"}],
          value <- values(sign * quantity) do
        unit = unit!(value, List.last(names(ladder)))
        options = [usage: usage, locale: locale]

        expected = expected_text(quantity, ladder, 3, text_sign)
        exact = [max_fractional_digits: 3] ++ options
        assert written(unit, exact) == without_stones(expected)

        expected = expected_text(quantity, ladder, 0, text_sign)
        whole = [max_fractional_digits: 0] ++ options
        assert written(unit, whole) == without_stones(expected)
      end
    end

    test "a quantity below the unit above it is written in full" do
      height = [usage: :person_height, locale: "en-US"]

      assert Unit.to_string(unit!(60, "inch"), height) == {:ok, "5 feet"}
      assert Unit.to_string(unit!(1.83, "meter"), height) == {:ok, "6 feet, 0.047 inches"}
      assert Unit.to_string(unit!(-1.83, "meter"), height) == {:ok, "-6 feet, 0.047 inches"}

      assert Unit.to_string(unit!(3_599.9999, "second"), usage: :media, locale: :en) ==
               {:ok, "60 minutes"}
    end

    test "the rounding mode sees the sign of the quantity" do
      height = [usage: :person_height, locale: "en-US", max_fractional_digits: 0]

      for {mode, positive, negative} <- [
            {:floor, "5 feet, 6 inches", "-5 feet, 7 inches"},
            {:ceiling, "5 feet, 7 inches", "-5 feet, 6 inches"},
            {:down, "5 feet, 6 inches", "-5 feet, 6 inches"},
            {:up, "5 feet, 7 inches", "-5 feet, 7 inches"}
          ] do
        options = [rounding_mode: mode] ++ height
        assert Unit.to_string(unit!(66.5, "inch"), options) == {:ok, positive}
        assert Unit.to_string(unit!(-66.5, "inch"), options) == {:ok, negative}
      end
    end

    test "the options for digits and rounding apply to the last unit only" do
      units = [unit!(5, "foot"), unit!(6.6, "inch")]

      for {options, expected} <- [
            {[fractional_digits: 2], "5 feet, 6.60 inches"},
            {[max_significant_digits: 1], "5 feet, 7 inches"},
            {[round_nearest: 2], "5 feet, 6 inches"},
            {[round_nearest: 5], "5 feet, 5 inches"},
            {[round_nearest: 12], "6 feet"}
          ] do
        assert Unit.to_string(units, [locale: :en] ++ options) == {:ok, expected}
      end
    end

    test "nothing at all is zero of the highest unit" do
      assert Unit.to_string([unit!(0, "foot"), unit!(0.2, "inch")],
               fractional_digits: 0,
               locale: :en
             ) == {:ok, "0 feet"}

      assert Unit.to_string([unit!(0, "foot"), unit!(-0.2, "inch")],
               fractional_digits: 0,
               locale: :en
             ) == {:ok, "-0 feet"}

      assert Unit.to_string(unit!(0, "foot"), usage: :person_height, locale: "en-US") ==
               {:ok, "0 inches"}

      assert Unit.to_string(unit!(0, "meter"), usage: :road, locale: "en-US") == {:ok, "0 feet"}
      assert Unit.to_string(unit!(0, "second"), usage: :media, locale: :en) == {:ok, "0 seconds"}
    end

    test "NaN, the infinities and values past the float range are written" do
      height = [usage: :person_height, locale: "en-US"]

      assert Unit.to_string(unit!(Decimal.new("Infinity"), "meter"), height) == {:ok, "∞ feet"}
      assert Unit.to_string(unit!(Decimal.new("-Infinity"), "meter"), height) == {:ok, "-∞ feet"}
      assert Unit.to_string(unit!(Decimal.new("NaN"), "meter"), height) == {:ok, "NaN feet"}

      assert {:ok, "1" <> zeros} = Unit.to_string(unit!(Integer.pow(10, 400), "foot"), height)
      assert String.ends_with?(zeros, ",000 feet")
    end

    test "a mixed unit with a usage is written in the units of the usage" do
      {:ok, mixed} = Unit.convert(unit!(66, "inch"), "foot-and-inch")

      assert Unit.to_string(mixed, usage: :person_height, locale: "en-US") ==
               {:ok, "5 feet, 6 inches"}
    end

    test "a list that is not one quantity is written unit by unit" do
      for {units, expected} <- [
            {[{5, "foot"}, {14, "inch"}], "5 feet, 14 inches"},
            {[{5.5, "foot"}, {0, "inch"}], "5.5 feet, 0 inches"},
            {[{5, "foot"}, {-6, "inch"}], "5 feet, -6 inches"},
            {[{6, "inch"}, {0, "foot"}], "6 inches, 0 feet"},
            {[{5, "foot"}, {0, "pound"}], "5 feet, 0 pounds"},
            {[{5, "foot"}, {0, "foot"}], "5 feet, 0 feet"}
          ] do
        list = Enum.map(units, fn {value, name} -> unit!(value, name) end)
        assert Unit.to_string(list, locale: :en) == {:ok, expected}
      end
    end

    defp written(unit, options) do
      {:ok, text} = Unit.to_string(unit, options)
      text
    end

    # British English has "stone" for the plural too.
    defp without_stones(text) do
      String.replace(text, "stones", "stone")
    end
  end

  describe "to_iolist/2 and to_string!/2" do
    test "to_iolist/2 wraps the formatted string" do
      assert Unit.to_iolist(unit!(42, "meter")) == {:ok, ["42 meters"]}
    end

    test "to_iolist/2 propagates errors" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Unit.to_iolist(unit!(42, "meter"), locale: "xx")
    end

    test "to_string!/2 raises on an invalid locale" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Unit.to_string!(unit!(1, "meter"), locale: "xx")
      end
    end

    test "formatting a list passes list_options to the list formatter" do
      units = [unit!(1, "foot"), unit!(3, "inch")]

      assert Unit.to_string(units, list_options: [list_style: :unit_narrow], format: :narrow) ==
               {:ok, "1′ 3″"}
    end

    test "formatting a list halts on the first element error" do
      units = [unit!(1, "foot"), unit!(3, "inch")]

      assert {:error, %Localize.InvalidLocaleError{}} = Unit.to_string(units, locale: "xx")
    end
  end

  describe "new!/1 and usage validation" do
    test "new!/1 raises on an unknown unit" do
      assert_raise Localize.UnknownUnitError, fn ->
        Unit.new!("bogus-unit-name")
      end
    end

    test "an unknown usage string is rejected with the allowed values" do
      assert {:error, %Localize.InvalidValueError{value: "bogus-usage", context: "usage"}} =
               Unit.new(5, "meter", usage: "bogus-usage")
    end

    test "a non-string usage is rejected" do
      assert {:error, %Localize.InvalidValueError{value: :person_height, context: "usage"}} =
               Unit.new(5, "meter", usage: :person_height)
    end

    test "an unknown base name inside a mixed unit is rejected" do
      assert {:error, %Localize.UnknownUnitError{unit: "floop"}} =
               Unit.new(1, "foot-and-floop")
    end

    test "an unknown currency code inside a mixed unit is rejected" do
      assert {:error, %Localize.UnknownCurrencyError{currency: "ZZZ"}} =
               Unit.new(1, "curr-zzz-and-inch")
    end

    test "an unknown currency code in a compound unit is rejected" do
      assert {:error, %Localize.UnknownCurrencyError{}} = Unit.new(5, "curr-xyz-per-hour")
    end
  end

  describe "localize/2 and decompose/3 edge cases" do
    test "localize/2 requires a value" do
      assert {:error, %Localize.UnitNoValueError{operation: :localize}} =
               Unit.localize(Unit.new!("meter"))
    end

    test "decompose/3 requires a value" do
      assert {:error, %Localize.UnitNoValueError{operation: :decompose}} =
               Unit.decompose(Unit.new!("meter"), ["foot"])
    end

    test "decompose/3 with an empty target list returns an empty list" do
      assert Unit.decompose(unit!(1, "meter"), []) == {:ok, []}
    end

    test "decompose/3 propagates conversion errors" do
      assert {:error, %Localize.UnitConversionError{}} =
               Unit.decompose(unit!(1, "meter"), ["kilogram"])
    end

    test "decompose/3 of a zero quantity is zero of the first target" do
      assert {:ok, [%Unit{name: "centimeter", value: +0.0}]} =
               Unit.decompose(unit!(0, "meter"), ["centimeter"])

      assert {:ok, [%Unit{name: "meter", value: 0}]} =
               Unit.decompose(unit!(0, "meter"), ["meter", "centimeter"])

      assert {:ok, [%Unit{name: "foot", value: -0.0}]} =
               Unit.decompose(unit!(-0.0, "meter"), ["foot", "inch"])
    end

    test "decompose/3 splits the exact quantity and leaves out zeros" do
      for ladder <- @ladders,
          quantity <- quantities(ladder),
          quantity != 0,
          thousandths <- [quantity, -quantity],
          value <- values(thousandths) do
        {whole_numbers, last} = split(thousandths, ladder)

        expected =
          for {number, name} <-
                Enum.zip(Enum.map(whole_numbers, &(&1 * 1_000)) ++ [last], names(ladder)),
              number != 0 do
            {name, number}
          end

        {:ok, parts} = Unit.decompose(unit!(value, List.last(names(ladder))), names(ladder))

        assert Enum.map(parts, &{&1.name, thousandths(&1.value)}) == expected
      end
    end

    test "decompose/3 of NaN and the infinities keeps them in the first unit" do
      for value <- ["NaN", "Infinity", "-Infinity"] do
        decimal = Decimal.new(value)

        assert {:ok, [%Unit{name: "foot", value: ^decimal}]} =
                 Unit.decompose(unit!(decimal, "foot"), ["foot", "inch"])
      end
    end

    defp thousandths(value) when is_integer(value) do
      value * 1_000
    end

    defp thousandths(value) when is_float(value) do
      thousandths(Decimal.from_float(value))
    end

    defp thousandths(value) do
      value
      |> Decimal.mult(1_000)
      |> Decimal.to_integer()
    end
  end

  describe "introspection" do
    test "zero?/1 with Decimal values" do
      assert Unit.zero?(unit!(Decimal.new(0), "meter"))
      refute Unit.zero?(unit!(Decimal.new("1.5"), "meter"))
    end

    test "unit_category/1 derives the category of compound units" do
      assert Unit.unit_category("mile-per-hour") == {:ok, "speed"}
      assert Unit.unit_category(unit!(1, "meter-per-second")) == {:ok, "speed"}
    end

    test "unit_category/1 returns an error for an unknown unit" do
      assert {:error, %Localize.UnknownUnitError{unit: "bogus"}} = Unit.unit_category("bogus")
    end

    test "compatible?/2 accepts structs on either side" do
      assert Unit.compatible?(unit!(1, "meter"), "foot")
      assert Unit.compatible?("meter", unit!(1, "foot"))
      refute Unit.compatible?(unit!(1, "meter"), unit!(1, "kilogram"))
    end

    test "compatible?/2 is what convert/2 converts" do
      names =
        ~w(meter foot kilogram celsius beaufort meter-per-second second-per-foot percent part
           mile-per-gallon liter-per-100-kilometer hertz second meter-per-kilometer
           foot-and-inch curr-usd curr-eur)

      for from <- names, to <- names do
        converts? = match?({:ok, _unit}, Unit.convert(unit!(1, from), to))
        assert {from, to, Unit.compatible?(from, to)} == {from, to, converts?}
      end
    end

    test "dimensionless?/1 is true of ratios, angles and what they make up" do
      for name <- ~w(percent permille part part-per-1e6 karat radian degree revolution steradian
                     square-degree per-percent percent-radian meter-per-kilometer
                     liter-per-cubic-meter degree-and-arc-minute) do
        assert {name, Unit.dimensionless?(name)} == {name, true}
        assert {name, Unit.dimensionless?(unit!(2, name))} == {name, true}
      end

      assert Unit.dimensionless?(Unit.new!("percent"))
      assert Unit.dimensionless?(2)
      assert Unit.dimensionless?(Decimal.new("0.5"))
    end

    test "dimensionless?/1 is false of a dimension, a count and a currency" do
      for name <- ~w(meter radian-per-second hertz item mole pixel bit celsius curr-usd
                     foot-and-inch bogus) do
        assert {name, Unit.dimensionless?(name)} == {name, false}
      end
    end
  end

  describe "display_name/2" do
    test "accepts a unit struct and ignores its value" do
      assert Unit.display_name(unit!(5, "meter")) == {:ok, "meters"}
    end

    test "returns an error for an unknown unit" do
      assert {:error, %Localize.UnknownUnitError{unit: "bogus"}} = Unit.display_name("bogus")
    end

    test "display_name!/2 returns the name directly" do
      assert Unit.display_name!("second", style: :narrow) == "sec"
    end

    test "display_name!/2 raises on an unknown unit" do
      assert_raise Localize.UnknownUnitError, fn ->
        Unit.display_name!("bogus")
      end
    end
  end
end
