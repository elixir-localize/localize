defmodule Localize.Number.EveryLocaleTest do
  @moduledoc """
  What must be true of numbers and amounts in every locale, whatever CLDR's
  data says and without ICU to compare with: the parts of a number join to its
  string, and the string is read back as the number it was written from.

  The locales are those the suite installs, or every locale with
  `LOCALIZE_CONFORMANCE=all` (see `Localize.Test.ConformanceLocales`).
  """

  use ExUnit.Case, async: true

  alias Localize.Number.Parser
  alias Localize.Test.ConformanceLocales

  @moduletag :conformance
  @moduletag timeout: 1_800_000

  @numbers ~w(0 1 -1 12 1234 -1234567 1234.5 -0.25 1234567.891)

  @formats [
    [],
    [format: :percent],
    [format: :scientific],
    [format: :decimal_short],
    [format: :decimal_long],
    [currency: :EUR],
    [currency: :EUR, currency_symbol: :iso],
    [currency: :EUR, format: :accounting],
    [currency: :EUR, format: :currency_short],
    [currency: :EUR, format: :currency_long]
  ]

  @amounts [USD: "1234.5", USD: "-3", EUR: "1234567", JPY: "1234567", JPY: "-3", CHF: "21"]

  @amount_formats [
    [],
    [currency_symbol: :iso],
    [format: :accounting],
    [format: :accounting, currency_symbol: :iso],
    [format: :currency_long]
  ]

  test "the parts of a number join to its string" do
    assert_none(fn language_tag ->
      for digits <- @numbers,
          format <- @formats,
          options = [locale: language_tag] ++ format,
          number = Decimal.new(digits),
          string = Localize.Number.to_string!(number, options),
          joined = joined(Localize.Number.to_parts!(number, options)),
          joined != string do
        {digits, format, string, joined}
      end
    end)
  end

  test "the parts of a range join to its string" do
    assert_none(fn language_tag ->
      for {first, last} <- [{"3", "5"}, {"3", "3"}, {"-3", "5"}, {"1000", "1500"}],
          format <- @formats,
          options = [locale: language_tag] ++ format,
          ends = [Decimal.new(first), Decimal.new(last), options],
          string = apply(Localize.Number, :to_range_string!, ends),
          joined = joined(apply(Localize.Number, :to_range_parts!, ends)),
          joined != string do
        {first, last, format, string, joined}
      end
    end)
  end

  test "a number is read back" do
    assert_none(fn language_tag ->
      for digits <- @numbers,
          number = Decimal.new(digits),
          string = Localize.Number.to_string!(number, locale: language_tag),
          read = Parser.parse(string, locale: language_tag, number: :decimal),
          not same?(read, number) do
        {string, read}
      end
    end)
  end

  test "an amount is read back with its currency" do
    assert_none(fn language_tag ->
      for {currency, digits} <- @amounts,
          format <- @amount_formats,
          number = Decimal.new(digits),
          options = [locale: language_tag, currency: currency] ++ format,
          string = Localize.Number.to_string!(number, options),
          read = Parser.parse_currency_amount(string, locale: language_tag),
          not same_amount?(read, currency, number) do
        {currency, string, read}
      end
    end)
  end

  defp assert_none(defects) do
    found =
      ConformanceLocales.all()
      |> Task.async_stream(&{&1.matched_locale_id, defects.(&1)}, timeout: :infinity)
      |> Enum.flat_map(fn {:ok, {locale_id, found}} -> Enum.map(found, &{locale_id, &1}) end)

    assert [] = Enum.take(found, 40)
  end

  defp joined(parts) do
    Enum.map_join(parts, & &1.value)
  end

  defp same?({:ok, read}, number) do
    Decimal.equal?(read, number)
  end

  defp same?({:error, _exception}, _number) do
    false
  end

  defp same_amount?({:ok, {currency, read}}, currency, number) do
    Decimal.equal?(read, number)
  end

  defp same_amount?(_other, _currency, _number) do
    false
  end
end
