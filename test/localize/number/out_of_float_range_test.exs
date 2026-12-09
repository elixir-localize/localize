defmodule Localize.Number.OutOfFloatRangeTest do
  use ExUnit.Case, async: true

  # Numbers outside the float range reach code that converts to a float for
  # a plural operand or a magnitude. None of them may raise. With them are
  # the other edges of each number type: zero and -0.0, the largest and
  # smallest floats, and the Decimal special values, which format with
  # their CLDR symbols.

  @values [
    {"an integer of 401 digits", Integer.pow(10, 400)},
    {"a Decimal of 401 digits", Decimal.new(1, Integer.pow(10, 400), 0)},
    {"1E+400", Decimal.new(1, 1, 400)},
    {"-1E+400", Decimal.new(-1, 1, 400)},
    {"1E-400", Decimal.new(1, 1, -400)},
    {"a wide Decimal near 100", Decimal.new(1, Integer.pow(10, 400) + 1, -398)},
    {"just above the largest float", Decimal.new(1, 17_976_931_348_623_159, 292)},
    {"zero", 0},
    {"-1", -1},
    {"the float -0.0", -0.0},
    {"the largest float", 1.797_693_134_862_315_7e308},
    {"the smallest float", 5.0e-324},
    {"Decimal NaN", Decimal.new("NaN")},
    {"Decimal infinity", Decimal.new("Infinity")},
    {"Decimal -infinity", Decimal.new("-Infinity")},
    {"Decimal -0", Decimal.new("-0")},
    {"1E+6000", Decimal.new(1, 1, 6000)},
    {"1E-6000", Decimal.new(1, 1, -6000)}
  ]

  @calls [
    {"plural rule", :plural, []},
    {"decimal", :number, [format: :standard]},
    {"long", :number, [format: :long]},
    {"short", :number, [format: :short]},
    {"currency long", :number, [format: :currency_long, currency: :USD]},
    {"spellout", :number, [format: :spellout]},
    {"unit", :unit, []},
    {"message", :message, []},
    {"scientific", :number, [format: :scientific]},
    {"currency", :number, [currency: :USD]},
    {"percent", :number, [format: :percent]},
    {"per mille", :number, [format: :permille]},
    {"range", :range, []},
    {"approximately", :approximately, []},
    {"ratio", :ratio, []},
    {"parts", :parts, []},
    {"plural type", :plural_type, []},
    {"MF2 :integer", :integer_message, []},
    {"unit conversion", :convert, []},
    {"unit arithmetic", :unit_math, []}
  ]

  for {value_label, value} <- @values, {call_label, function, options} <- @calls do
    test "#{call_label} of #{value_label} returns without raising" do
      result = call(unquote(function), unquote(Macro.escape(value)), unquote(options))
      assert returned?(result)
    end
  end

  test "an integer of 401 digits formats as a count of trillions, as 10^20 does" do
    assert {:ok, formatted} = Localize.Number.to_string(Integer.pow(10, 400), format: :long)
    assert formatted == "1" <> String.duplicate("0", 388) <> " trillion"
  end

  test "a value below the smallest float takes the other plural category" do
    assert Localize.Number.PluralRule.Cardinal.plural_rule(Decimal.new(1, 1, -400), :en) == :other
  end

  # A helper rather than `match?/2` in the test: each test calls one
  # function, and Elixir's type checker warns where that function's result
  # can never match an error tuple.
  defp returned?({:ok, _value}) do
    true
  end

  defp returned?({:error, _exception}) do
    true
  end

  defp returned?(result) do
    is_atom(result)
  end

  defp call(:plural, value, _options) do
    plural(value)
  end

  defp call(:number, value, options) do
    number(value, options)
  end

  defp call(:unit, value, _options) do
    unit(value)
  end

  defp call(:message, value, _options) do
    message(value)
  end

  defp call(:range, value, _options) do
    Localize.Number.to_range_string(value, 5, locale: :en)
  end

  defp call(:approximately, value, _options) do
    Localize.Number.to_approximately_string(value, locale: :en)
  end

  defp call(:ratio, value, _options) do
    Localize.Number.to_ratio_string(value, locale: :en)
  end

  defp call(:parts, value, _options) do
    Localize.Number.to_parts(value, locale: :en)
  end

  defp call(:plural_type, value, _options) do
    Localize.Number.PluralRule.plural_type(value, locale: :en)
  end

  defp call(:integer_message, value, _options) do
    Localize.Message.format("{$n :integer}", %{"n" => value}, locale: :en)
  end

  defp call(:convert, value, _options) do
    with {:ok, unit} <- Localize.Unit.new(value, "celsius") do
      Localize.Unit.convert(unit, "fahrenheit")
    end
  end

  # Every arithmetic function, with the value against itself, zero and the
  # largest float, in units that need a conversion.
  defp call(:unit_math, value, _options) do
    {:ok, meters} = Localize.Unit.new(value, "meter")
    {:ok, square_meters} = Localize.Unit.new(value, "square-meter")
    {:ok, cubic_meters} = Localize.Unit.new(value, "cubic-meter")

    others =
      for other <- [value, 0, 1.797_693_134_862_315_7e308] do
        {:ok, feet} = Localize.Unit.new(other, "foot")
        feet
      end

    results =
      [
        Localize.Unit.Math.invert(meters),
        Localize.Unit.Math.sqrt(square_meters),
        Localize.Unit.Math.cbrt(cubic_meters),
        Localize.Unit.Math.mult(meters, value),
        Localize.Unit.Math.div(meters, value)
      ] ++
        for other <- others, operation <- [:add, :sub, :mult, :div] do
          apply(Localize.Unit.Math, operation, [meters, other])
        end

    if Enum.all?(results, &(match?({:ok, _}, &1) or match?({:error, _}, &1))) do
      {:ok, results}
    else
      {:unexpected, results}
    end
  end

  describe "NaN, infinity and exponents beyond the Decimal context" do
    test "significant digits keep NaN and infinity as their symbols" do
      assert Localize.Number.to_string(Decimal.new("NaN"), maximum_significant_digits: 3) ==
               {:ok, "NaN"}

      assert Localize.Number.to_string(Decimal.new("Inf"), maximum_significant_digits: 3) ==
               {:ok, "∞"}

      assert Localize.Number.to_string(Decimal.new("-Inf"), minimum_significant_digits: 3) ==
               {:ok, "-∞"}

      assert Localize.Number.to_string(Decimal.new("NaN"), format: "@@#") == {:ok, "NaN"}
    end

    test "significant digits of a float near the bottom of its range return a result" do
      assert {:ok, _} = Localize.Number.to_string(1.0e-300, minimum_significant_digits: 5)
      assert {:ok, _} = Localize.Number.to_string(5.0e-324, minimum_significant_digits: 5)
    end

    test "a Decimal beyond the context's exponent range formats as infinity" do
      assert Localize.Message.format("{$n :integer}", %{"n" => Decimal.new(1, 1, 2_000_000)}) ==
               {:ok, "∞"}

      assert Localize.Message.format("{$n :integer}", %{"n" => Decimal.new(1, 1, -2_000_000)}) ==
               {:ok, "0"}
    end

    test "a relative time of NaN or infinite seconds is an error" do
      for value <- ["NaN", "Inf", "-Inf"] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Localize.DateTime.Relative.to_string(Decimal.new(value))
      end
    end

    test "ceil, floor and trunc keep a NaN or infinite unit value" do
      for value <- ["NaN", "Inf"], function <- [:ceil, :floor, :trunc] do
        {:ok, unit} = Localize.Unit.new(Decimal.new(value), "meter")
        assert {:ok, %Localize.Unit{value: result}} = apply(Localize.Unit.Math, function, [unit])
        assert result == Decimal.new(value)
      end
    end

    test "decomposing an infinite unit value returns a result" do
      {:ok, unit} = Localize.Unit.new(Decimal.new("Inf"), "meter")
      assert {:ok, [_ | _]} = Localize.Unit.decompose(unit, ["foot", "inch"])
    end
  end

  def plural(value) do
    Localize.Number.PluralRule.Cardinal.plural_rule(value, :en)
  end

  def number(value, options) do
    Localize.Number.to_string(value, options)
  end

  def unit(value) do
    with {:ok, unit} <- Localize.Unit.new(value, "meter") do
      Localize.Unit.to_string(unit, style: :long)
    end
  end

  def message(value) do
    Localize.Message.format(".input {$n :number}\n.match $n one {{one}} * {{other}}", %{
      "n" => value
    })
  end
end
