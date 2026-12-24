defmodule Localize.Message.CurrencyOptionsTest do
  use ExUnit.Case, async: true

  alias Localize.Message.{Interpreter, Parser}

  test ":currency formats a currency the locale has no data for" do
    assert Localize.Message.format("{$amount :currency currency=KWD}", %{"amount" => 1234.5},
             locale: :ady
           ) == {:ok, "KWD\u00A01\u00A0234,500"}
  end

  defp format(source, bindings) do
    {:ok, parsed} = Parser.parse(source)
    options = [locale: "en-US"]

    case Interpreter.format_list(parsed, bindings, options) do
      {:ok, iolist, _, _} -> :erlang.iolist_to_binary(iolist)
      {:error, iolist, _, _} -> :erlang.iolist_to_binary(iolist)
    end
  end

  describe "currency formatting" do
    test "basic currency with currency code" do
      assert format("{$amount :currency currency=USD}", %{"amount" => 42.50}) == "$42.50"
    end

    test "currency with integer value" do
      assert format("{$amount :currency currency=EUR}", %{"amount" => 100}) == "€100.00"
    end

    test "currency with string value" do
      assert format("{$amount :currency currency=USD}", %{"amount" => "42.50"}) == "$42.50"
    end
  end

  describe "currencyDisplay option" do
    test "narrowSymbol displays narrow currency symbol" do
      assert format(
               "{$amount :currency currency=USD currencyDisplay=narrowSymbol}",
               %{"amount" => 42.50}
             ) == "$42.50"
    end

    test "code displays ISO currency code" do
      result =
        format(
          "{$amount :currency currency=USD currencyDisplay=code}",
          %{"amount" => 42.50}
        )

      # CLDR uses non-breaking space (U+00A0) between ISO code and number
      assert result == "USD\u00A042.50"
    end

    test "default displays standard currency symbol" do
      assert format("{$amount :currency currency=EUR}", %{"amount" => 42.50}) == "€42.50"
    end
  end

  describe "currencySign option" do
    test "accounting wraps negative values in parentheses" do
      assert format(
               "{$amount :currency currency=USD currencySign=accounting}",
               %{"amount" => -42.50}
             ) == "($42.50)"
    end

    test "standard uses minus sign for negative values" do
      result = format("{$amount :currency currency=USD}", %{"amount" => -42.50})
      assert result =~ "-"
      assert result =~ "42.50"
    end

    test "accounting with positive value formats normally" do
      assert format(
               "{$amount :currency currency=USD currencySign=accounting}",
               %{"amount" => 42.50}
             ) == "$42.50"
    end
  end

  describe "combined options" do
    test "currencyDisplay=code with currencySign=accounting" do
      result =
        format(
          "{$amount :currency currency=USD currencyDisplay=code currencySign=accounting}",
          %{"amount" => -42.50}
        )

      assert result =~ "USD"
      assert result =~ "42.50"
      # Accounting format wraps in parentheses
      assert result =~ "("
    end

    test "currency with minimumFractionDigits" do
      assert format(
               "{$amount :currency currency=USD minimumFractionDigits=0}",
               %{"amount" => 42}
             ) == "$42"
    end
  end

  describe "options the specification requires" do
    defp currency(options, value, locale \\ "en") do
      message = "{$n :currency #{options}}"
      {:ok, formatted} = Localize.Message.format(message, %{"n" => value}, locale: locale)
      String.replace(formatted, ["\u2066", "\u2067", "\u2068", "\u2069"], "")
    end

    test "fractionDigits sets the digits, and auto is the currency's own" do
      assert currency("currency=USD fractionDigits=0", 1234.56) == "$1,235"
      assert currency("currency=USD fractionDigits=3", 1234.56) == "$1,234.560"
      assert currency("currency=JPY fractionDigits=auto", 1234.56) == "¥1,235"

      assert {:error, %Localize.FormatError{}} =
               Localize.Message.format("{$n :currency currency=USD fractionDigits=x}", %{"n" => 1})
    end

    test "currencyDisplay=name writes the currency's name in the plural of the number" do
      assert currency("currency=USD currencyDisplay=name", 1234.5) == "1,234.50 US dollars"
      assert currency("currency=USD currencyDisplay=name fractionDigits=0", 1) == "1 US dollar"
      assert currency("currency=EUR currencyDisplay=name", 2, "de") == "2,00 Euro"
    end

    test "currencyDisplay=never writes the number alone, in its currency's digits" do
      assert currency("currency=USD currencyDisplay=never", 1234.5) == "1,234.50"

      assert currency("currency=USD currencyDisplay=never currencySign=accounting", -1234.5) ==
               "(1,234.50)"
    end

    test "a digit option given alone keeps the currency's other digits" do
      assert currency("currency=JPY maximumFractionDigits=2", 5) == "¥5"
      assert currency("currency=JPY minimumFractionDigits=1", 1234.56) == "¥1,234.6"
    end
  end
end
