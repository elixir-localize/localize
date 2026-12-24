defmodule Localize.Message.UnitOptionsTest do
  use ExUnit.Case, async: true

  alias Localize.Message.{Interpreter, Parser}

  defp format(source, bindings) do
    {:ok, parsed} = Parser.parse(source)
    options = [locale: "en-US"]

    case Interpreter.format_list(parsed, bindings, options) do
      {:ok, iolist, _, _} -> :erlang.iolist_to_binary(iolist)
      {:error, iolist, _, _} -> :erlang.iolist_to_binary(iolist)
    end
  end

  defp format_with_locale(source, bindings, locale) do
    {:ok, parsed} = Parser.parse(source)
    options = [locale: locale]

    case Interpreter.format_list(parsed, bindings, options) do
      {:ok, iolist, _, _} -> :erlang.iolist_to_binary(iolist)
      {:error, iolist, _, _} -> :erlang.iolist_to_binary(iolist)
    end
  end

  describe "unit formatting" do
    test "basic unit with long display (default)" do
      assert format("{$dist :unit unit=kilometer}", %{"dist" => 3}) == "3 kilometers"
    end

    test "unit with singular value" do
      assert format("{$dist :unit unit=kilometer}", %{"dist" => 1}) == "1 kilometer"
    end

    test "unit with decimal value" do
      assert format("{$weight :unit unit=kilogram}", %{"weight" => 2.5}) == "2.5 kilograms"
    end

    test "unit with string value" do
      assert format("{$dist :unit unit=meter}", %{"dist" => "100"}) == "100 meters"
    end
  end

  describe "unitDisplay option" do
    test "short displays abbreviated unit" do
      assert format(
               "{$dist :unit unit=kilometer unitDisplay=short}",
               %{"dist" => 3}
             ) == "3 km"
    end

    test "narrow displays minimal unit" do
      assert format(
               "{$dist :unit unit=kilometer unitDisplay=narrow}",
               %{"dist" => 3}
             ) == "3km"
    end

    test "long displays full unit name" do
      assert format(
               "{$dist :unit unit=kilometer unitDisplay=long}",
               %{"dist" => 3}
             ) == "3 kilometers"
    end
  end

  describe "digit options" do
    @operands [1234.567, Decimal.new("1234.567"), "1234.567"]

    test "round and pad the number, as they do for :number" do
      for {options, expected} <- [
            {"maximumFractionDigits=0", "1,235 meters"},
            {"maximumFractionDigits=1", "1,234.6 meters"},
            {"minimumFractionDigits=4", "1,234.5670 meters"},
            {"maximumSignificantDigits=2", "1,200 meters"},
            {"minimumSignificantDigits=8", "1,234.5670 meters"}
          ],
          operand <- @operands do
        message = "{$n :unit unit=meter #{options}}"
        assert {message, format(message, %{"n" => operand})} == {message, expected}

        unit = Localize.Unit.new!(operand_number(operand), "meter")
        message = "{$n :unit #{options}}"
        assert {message, format(message, %{"n" => unit})} == {message, expected}
      end
    end

    test "decide the plural form by the digits shown" do
      assert format("{$n :unit unit=meter maximumFractionDigits=0}", %{"n" => 1.4}) == "1 meter"

      assert format("{$n :unit unit=meter minimumFractionDigits=1}", %{"n" => 1}) ==
               "1.0 meters"
    end

    test "are an error when they are not digit sizes" do
      for option <- ["maximumFractionDigits=foo", "minimumSignificantDigits=0"] do
        assert {:error, %Localize.FormatError{reason: :formatter_failed}} =
                 Localize.Message.format("{$n :unit unit=meter #{option}}", %{"n" => 1})
      end
    end

    defp operand_number(operand) when is_binary(operand) do
      Decimal.new(operand)
    end

    defp operand_number(operand) do
      operand
    end
  end

  describe "various units" do
    test "temperature" do
      result = format("{$temp :unit unit=fahrenheit}", %{"temp" => 72})
      assert result =~ "72"
      assert result =~ "Fahrenheit" or result =~ "°F"
    end

    test "volume" do
      assert format(
               "{$vol :unit unit=liter unitDisplay=short}",
               %{"vol" => 2}
             ) == "2 L"
    end

    test "weight" do
      assert format(
               "{$w :unit unit=pound unitDisplay=short}",
               %{"w" => 5}
             ) == "5 lb"
    end
  end

  describe "locale-specific formatting" do
    test "German unit formatting" do
      result =
        format_with_locale(
          "{$dist :unit unit=kilometer}",
          %{"dist" => 3},
          "de"
        )

      assert result == "3 Kilometer"
    end

    test "French unit formatting" do
      result =
        format_with_locale(
          "{$dist :unit unit=kilometer unitDisplay=short}",
          %{"dist" => 3},
          "fr"
        )

      assert result =~ "km"
    end
  end

  describe "unit in message context" do
    test "unit value in a sentence" do
      assert format(
               "The distance is {$dist :unit unit=kilometer unitDisplay=short}.",
               %{"dist" => 42}
             ) == "The distance is 42 km."
    end
  end

  describe "Localize.Unit struct" do
    test "derives unit from struct" do
      unit = Localize.Unit.new!(3, "kilometer")
      assert format("{$dist :unit}", %{"dist" => unit}) == "3 kilometers"
    end

    test "derives unit and value from struct with singular" do
      unit = Localize.Unit.new!(1, "kilometer")
      assert format("{$dist :unit}", %{"dist" => unit}) == "1 kilometer"
    end

    test "a unit option converts the struct, as TR35 requires, rather than relabelling it" do
      unit = Localize.Unit.new!(3, "kilometer")
      assert format("{$dist :unit unit=meter}", %{"dist" => unit}) == "3,000 meters"

      height = Localize.Unit.new!(70, "inch")

      assert format("{$h :unit unit=foot-and-inch}", %{"h" => height}) ==
               "5 feet and 10 inches"
    end

    test "a unit option the struct cannot be converted to is an error" do
      unit = Localize.Unit.new!(3, "kilometer")

      assert {:error, _exception} =
               Localize.Message.format("{$dist :unit unit=liter}", %{"dist" => unit})
    end

    test "unitDisplay option applied to struct" do
      unit = Localize.Unit.new!(3, "kilometer")
      assert format("{$dist :unit unitDisplay=short}", %{"dist" => unit}) == "3 km"
    end

    test "struct in a sentence" do
      unit = Localize.Unit.new!(42, "kilometer")

      assert format("The distance is {$dist :unit unitDisplay=short}.", %{"dist" => unit}) ==
               "The distance is 42 km."
    end
  end

  describe "number options" do
    # The expected values are those of `Intl.NumberFormat` in Node 23, whose
    # unit style has every option but `usage`.
    test "are followed, as they are for :number" do
      for {options, value, expected} <- [
            {"signDisplay=always", 5, "+5 meters"},
            {"signDisplay=exceptZero", 0, "0 meters"},
            {"signDisplay=never", -5, "5 meters"},
            {"signDisplay=negative maximumFractionDigits=0", -0.4, "0 meters"},
            {"useGrouping=never", 12_345, "12345 meters"},
            {"minimumIntegerDigits=3", 7, "007 meters"},
            {"minimumFractionDigits=2 trailingZeroDisplay=stripIfInteger", 7, "7 meters"},
            {"roundingMode=ceil maximumFractionDigits=0", 1.1, "2 meters"},
            {"roundingIncrement=5", 13, "15 meters"},
            {"roundingPriority=morePrecision maximumFractionDigits=0 maximumSignificantDigits=6",
             1234.56, "1,234.56 meters"},
            {"numberingSystem=thai", 5, "๕ meters"}
          ] do
        message = "{$n :unit unit=meter #{options}}"
        assert {message, format(message, %{"n" => value})} == {message, expected}
      end
    end

    test "are inherited from a declaration" do
      message = """
      .local $d = {$n :unit unit=meter useGrouping=never signDisplay=always}
      {{{$d :unit unitDisplay=short}}}
      """

      assert format(message, %{"n" => 12_345}) == "+12345 m"
    end

    test "are errors for a value the specification does not list" do
      for option <- ~w(signDisplay=x useGrouping=x roundingMode=x roundingIncrement=3) do
        assert {:error, %Localize.FormatError{}} =
                 Localize.Message.format("{$n :unit unit=meter #{option}}", %{"n" => 1})
      end
    end
  end

  describe "usage option" do
    test "converts to the units the locale prefers" do
      distance = Localize.Unit.new!(123.5, "meter")

      # The specification's own example.
      message = "You have {$v :unit usage=road maximumFractionDigits=0} to go."
      assert format(message, %{"v" => distance}) == "You have 405 feet to go."

      assert format("{$v :unit usage=road}", %{"v" => distance}) == "400 feet"
      message = "{$v :unit unit=meter usage=road}"
      assert format_with_locale(message, %{"v" => 5000}, "de") == "5 Kilometer"
    end

    test "writes several units, with the sign on the first only" do
      height = Localize.Unit.new!(70, "inch")
      message = "{$h :unit usage=person-height unitDisplay=short signDisplay=always}"
      assert format(message, %{"h" => height}) == "+5 ft and 10 in"
    end

    test "rounds a tie by the sign of the converted value" do
      # -4.72… °C is 23.5 °F, so a tie goes up to 24 and not towards zero.
      temperature = Localize.Unit.new!(Decimal.new("-4.722222222222222222"), "celsius")
      message = "{$t :unit usage=weather maximumFractionDigits=0 roundingMode=halfCeil}"
      assert format(message, %{"t" => temperature}) == "24 degrees Fahrenheit"

      message = "{$t :unit unit=celsius maximumFractionDigits=0 roundingMode=halfCeil}"
      assert format(message, %{"t" => -2.5}) == "-2 degrees Celsius"
    end

    test "is an error where it does not suit the unit" do
      for {unit, usage} <- [{"liter", "road"}, {"meter", "bogus"}, {"candela", "road"}] do
        assert {:error, %Localize.FormatError{} = error} =
                 Localize.Message.format("{$n :unit unit=#{unit} usage=#{usage}}", %{"n" => 1})

        assert Exception.message(error) =~ "usage"
      end
    end
  end
end
