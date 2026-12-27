defmodule Localize.Number.RangeTest do
  use ExUnit.Case, async: true

  # Ranges whose ends are written the same, with what
  # `new Intl.NumberFormat(locale, options).formatRange(first, last)` writes
  # in Node 23, given `roundingMode: "halfEven"`. One differs from it: Node
  # scales both ends of a percent range twice ("~2,500%"), so that one is
  # its `format(0.251)`.
  @written_the_same [
    {2.9999, 3.0001, [locale: :en], "~3"},
    {3.0001, 2.9999, [locale: :en], "~3"},
    {5, "5.0", [locale: :en], "~5"},
    {5, 5.0, [locale: :en], "~5"},
    {"5.00", "5.0", [locale: :en], "~5"},
    {-2.9999, -3.0001, [locale: :en], "~-3"},
    {2.999, 3.001, [locale: :en, currency: :USD], "~$3.00"},
    {1.001, 1.002, [locale: :en, currency: :USD, format: :currency_long], "~1.00 US dollars"},
    {1234, 1235, [locale: :en, format: :short], "~1.2K"},
    {"1234", 1235.5, [locale: :en, format: :short], "~1.2K"},
    {1234, 1235, [locale: :de, format: :long], "≈1,2 Tausend"},
    {0.251, 0.252, [locale: :en, format: :percent], "~25%"},
    {2.9999, 3.0001, [locale: :de], "≈3"},
    {2.9999, 3.0001, [locale: :ja], "約3"},
    {"999999999999999999999999.9999", "1000000000000000000000000.0001", [locale: :en],
     "~1,000,000,000,000,000,000,000,000"}
  ]

  # Ranges whose ends are written differently, however close their values.
  # TR35 puts spaces around the dash where the lower number ends or the upper
  # begins with anything but a digit; `formatRange` also does where the lower
  # begins with a sign.
  @written_differently [
    {999, 1000, [locale: :en, format: :short], "999–1K"},
    {5, 3, [locale: :en], "5–3"},
    {2.999, 3.001, [locale: :en], "2.999–3.001"},
    {-0.0, 0.0, [locale: :en], "-0–0"},
    {-0.4, 0.4, [locale: :en, fractional_digits: 0], "-0–0"},
    {-3, 3, [locale: :en], "-3–3"}
  ]

  describe "a range whose ends are written the same" do
    test "is one approximate number, whatever the values" do
      for {first, last, options, expected} <- @written_the_same do
        first = value(first)
        last = value(last)
        context = {first, last, options}

        assert {context, Localize.Number.to_range_string(first, last, options)} ==
                 {context, {:ok, expected}}

        assert {context,
                Localize.Number.to_range_string(first, last, [{:approximate, true} | options])} ==
                 {context, {:ok, expected}}
      end
    end

    test "has the parts of one approximate number" do
      for {first, last, options, expected} <- @written_the_same do
        assert {:ok, [_ | _] = parts} =
                 Localize.Number.to_range_parts(value(first), value(last), options)

        assert Enum.map_join(parts, & &1.value) == expected
        assert Enum.count(parts, &(&1.type == :approximately_sign)) == 1
        assert Enum.all?(parts, &(&1.source == :shared))
      end
    end

    test "is one approximate quantity of a unit" do
      first = Localize.Unit.new!(2.9999, "meter")
      last = Localize.Unit.new!(3.0001, "meter")

      assert Localize.Unit.to_range_string(first, last, locale: :en) == {:ok, "~3 meters"}
    end
  end

  describe "a range whose ends are written differently" do
    test "is a range" do
      for {first, last, options, expected} <- @written_differently do
        context = {first, last, options}

        assert {context, Localize.Number.to_range_string(first, last, options)} ==
                 {context, {:ok, expected}}

        assert {:ok, parts} = Localize.Number.to_range_parts(first, last, options)
        assert {context, Enum.map_join(parts, & &1.value)} == {context, expected}

        assert Enum.uniq(Enum.map(parts, & &1.source)) == [:start_range, :shared, :end_range]
      end
    end

    test "is approximate as a whole with :approximate" do
      for {first, last, options, expected} <- @written_differently do
        options = [{:approximate, true} | options]

        assert Localize.Number.to_range_string(first, last, options) == {:ok, "~" <> expected}

        assert {:ok, [%{type: :approximately_sign, source: :shared} | _rest] = parts} =
                 Localize.Number.to_range_parts(first, last, options)

        assert Enum.map_join(parts, & &1.value) == "~" <> expected
      end
    end

    test "an end that cannot be formatted is an error" do
      for options <- [[locale: :en, currency: :ZZZZ], [locale: :en, format: :bogus]] do
        assert {:error, %{__exception__: true}} =
                 Localize.Number.to_range_string(1, 2, options)

        assert {:error, %{__exception__: true}} =
                 Localize.Number.to_range_parts(1, 1, options)
      end
    end
  end

  # What both ends share is written once, and the dash is spaced where an end
  # meets it with a symbol: TR35, "Collapsing Number Ranges" and "Range
  # Pattern Processing". ICU 79.1 writes the same, with a plain space where
  # TR35 asks for a no-break one, except that it collapses a compact form of
  # more than one character ("1–1,5 Tausend"), which TR35 never does.
  @collapsed [
    {3, 5, [locale: :en, currency: :USD], "$3.00\u00A0–\u00A0$5.00"},
    {3, 5, [locale: :en, currency: :CAD], "CA$3.00–5.00"},
    {3, 5, [locale: :de, currency: :EUR], "3,00–5,00\u00A0€"},
    {3, 5, [locale: :nl, currency: :EUR], "€\u00A03,00-5,00"},
    {-5, -3, [locale: :de, currency: :EUR], "-5,00\u00A0–\u00A0-3,00\u00A0€"},
    {-5, -3, [locale: :en, currency: :CAD, format: :accounting],
     "(CA$5.00)\u00A0–\u00A0(CA$3.00)"},
    {3, 5, [locale: :ar, currency: :USD], "\u200F3.00–5.00\u00A0US$"},
    {3000, 5000, [locale: :en, currency: :CAD, format: :short], "CA$3K\u00A0–\u00A05K"},
    {3000, 5000, [locale: :fr, currency: :EUR, format: :short],
     "3\u00A0k\u00A0–\u00A05\u00A0k\u00A0€"},
    {3000, 5000, [locale: :de, format: :long], "3 Tausend\u00A0–\u00A05 Tausend"},
    {1, 2, [locale: :en, currency: :USD, format: :long], "1.00–2.00 US dollars"},
    {0, 1, [locale: :fr, currency: :USD, format: :long, fractional_digits: 0],
     "0–1 dollar des États-Unis"},
    {3, 5, [locale: :en, currency: :CAD, format: :currency_long_with_symbol],
     "CA$3.00–5.00 Canadian dollars"},
    {"0.03", "0.05", [locale: :en, format: :percent], "3%\u00A0–\u00A05%"},
    {"0.03", "0.05", [locale: :de, format: :percent], "3–5\u00A0%"},
    {3, 5, [locale: :sl, currency: :EUR], "3,00–5,00\u00A0€"},
    {3, 5, [locale: :en, format: "0 'kg'"], "3–5 kg"},
    {3, 5, [locale: :en, format: :ordinal], "3rd\u00A0–\u00A05th"}
  ]

  describe "a range whose ends share a unit" do
    test "writes it once" do
      for {first, last, options, expected} <- @collapsed do
        context = {first, last, options}

        assert {context, Localize.Number.to_range_string(value(first), value(last), options)} ==
                 {context, {:ok, expected}}
      end
    end

    test "has parts that join to the string" do
      for {first, last, options, expected} <- @collapsed, options[:format] != :ordinal do
        {:ok, parts} = Localize.Number.to_range_parts(value(first), value(last), options)

        assert Enum.map_join(parts, & &1.value) == expected
        assert Enum.all?(parts, &(&1.source in [:start_range, :shared, :end_range]))
      end
    end

    test "writes both in full with `collapse: :none`" do
      options = [locale: :de, currency: :EUR, collapse: :none]

      assert Localize.Number.to_range_string(3, 5, options) ==
               {:ok, "3,00\u00A0€\u00A0–\u00A05,00\u00A0€"}

      assert {:ok, parts} = Localize.Number.to_range_parts(3, 5, options)
      assert Enum.count(parts, &(&1.type == :currency)) == 2
    end

    test "refuses any other value of :collapse" do
      for collapse <- [nil, true, "auto", :all] do
        assert {:error, %Localize.InvalidValueError{value: ^collapse}} =
                 Localize.Number.to_range_string(3, 5, locale: :en, collapse: collapse)

        assert {:error, %Localize.InvalidValueError{value: ^collapse}} =
                 Localize.Number.to_range_parts(3, 5, locale: :en, collapse: collapse)
      end
    end
  end

  describe "to_range_string/3" do
    test "formats a basic range in English" do
      assert {:ok, "3" <> _} = Localize.Number.to_range_string(3, 5, locale: :en)
      {:ok, result} = Localize.Number.to_range_string(3, 5, locale: :en)
      assert result =~ "3"
      assert result =~ "5"
    end

    test "formats a range with grouping" do
      {:ok, result} = Localize.Number.to_range_string(1000, 5000, locale: :en)
      assert result =~ "1,000"
      assert result =~ "5,000"
    end

    test "uses approximately pattern when start equals end" do
      {:ok, result} = Localize.Number.to_range_string(5, 5, locale: :en)
      assert result == "~5"
    end

    test "uses approximately pattern with :approximate option" do
      # Regression: the range end used to be silently dropped,
      # producing "~3". The approximately pattern now wraps the
      # formatted range instead.
      {:ok, result} = Localize.Number.to_range_string(3, 5, locale: :en, approximate: true)
      assert result == "~3–5"
    end

    test ":approximate with equal start and end formats a single number" do
      {:ok, result} = Localize.Number.to_range_string(5, 5, locale: :en, approximate: true)
      assert result == "~5"
    end

    test "formats range in Japanese" do
      {:ok, result} = Localize.Number.to_range_string(3, 5, locale: :ja)
      assert result =~ "3"
      assert result =~ "5"
      # Japanese uses fullwidth tilde U+FF5E
      assert String.contains?(result, "\uFF5E")
    end

    test "formats range in German" do
      {:ok, result} = Localize.Number.to_range_string(1000, 5000, locale: :de)
      # German uses . for grouping
      assert result =~ "1.000"
      assert result =~ "5.000"
    end

    test "accepts an Elixir Range" do
      assert Localize.Number.to_range_string(3..5, locale: :en) ==
               Localize.Number.to_range_string(3, 5, locale: :en)
    end

    test "accepts a single-element Range" do
      {:ok, result} = Localize.Number.to_range_string(5..5, locale: :en)
      assert result == "~5"
    end
  end

  describe "to_range_string!/3" do
    test "returns string directly" do
      result = Localize.Number.to_range_string!(3, 5, locale: :en)
      assert is_binary(result)
      assert result =~ "3"
      assert result =~ "5"
    end

    test "accepts an Elixir Range" do
      assert Localize.Number.to_range_string!(3..5, locale: :en) ==
               Localize.Number.to_range_string!(3, 5, locale: :en)
    end
  end

  describe "to_at_least_string/2" do
    test "formats at-least in English" do
      assert {:ok, "5+"} = Localize.Number.to_at_least_string(5, locale: :en)
    end

    test "formats at-least with grouping" do
      {:ok, result} = Localize.Number.to_at_least_string(1000, locale: :en)
      assert result == "1,000+"
    end
  end

  describe "to_at_most_string/2" do
    test "formats at-most in English" do
      {:ok, result} = Localize.Number.to_at_most_string(5, locale: :en)
      assert result == "\u22645"
    end

    test "formats at-most with grouping" do
      {:ok, result} = Localize.Number.to_at_most_string(1000, locale: :en)
      assert result == "\u22641,000"
    end
  end

  describe "to_approximately_string/2" do
    test "formats approximately in English" do
      assert {:ok, "~5"} = Localize.Number.to_approximately_string(5, locale: :en)
    end

    test "formats approximately with grouping" do
      {:ok, result} = Localize.Number.to_approximately_string(1000, locale: :en)
      assert result == "~1,000"
    end
  end

  # The approximately sign is written where the minus sign is, as TR35's
  # "Approximate Number Formatting" says and ICU 79.1 does.
  test "the approximately sign takes the place of the minus sign" do
    for {number, options, expected} <- [
          {5, [locale: :nl, currency: :USD], "US$\u00A0~5,00"},
          {5, [locale: :nl, currency: :USD, format: :short], "US$\u00A0~5"},
          {5, [locale: :"de-CH", currency: :EUR], "EUR≈5.00"},
          {5, [locale: :ar, currency: :USD], "\u200F~5.00\u00A0US$"},
          {5, [locale: :fr], "≃5"},
          {-5, [locale: :en, currency: :USD], "~-$5.00"},
          {-5, [locale: :en, currency: :USD, format: :accounting], "~($5.00)"},
          {0, [locale: :en, currency: :USD], "~$0.00"},
          {"2.341", [locale: :nl, currency: :USD, rounding_mode: :ceiling], "US$\u00A0~2,35"},
          {5, [locale: :en, format: "+0"], "~+5"},
          {5, [locale: :en, format: :ordinal], "~5th"},
          # CLDR's sign for Wolof is a hyphen, which is also its minus sign.
          {5, [locale: :wo], "~5"}
        ] do
      assert {number, options, Localize.Number.to_approximately_string(value(number), options)} ==
               {number, options, {:ok, expected}}

      assert {number, options,
              Localize.Number.to_range_string(value(number), value(number), options)} ==
               {number, options, {:ok, expected}}
    end
  end

  describe "to_range_parts/3" do
    test "tags start, shared, and end sources" do
      assert {:ok,
              [
                %{type: :integer, value: "3", source: :start_range},
                %{type: :literal, value: "–", source: :shared},
                %{type: :integer, value: "5", source: :end_range}
              ]} = Localize.Number.to_range_parts(3, 5, locale: :en)
    end

    test "equal endpoints use the approximately pattern with shared source" do
      assert {:ok,
              [
                %{type: :approximately_sign, value: "~", source: :shared},
                %{type: :integer, value: "5", source: :shared}
              ]} = Localize.Number.to_range_parts(5, 5, locale: :en)
    end

    test "approximate wraps the full range" do
      assert {:ok,
              [
                %{type: :approximately_sign, value: "~", source: :shared},
                %{type: :integer, value: "3", source: :start_range},
                %{type: :literal, value: "–", source: :shared},
                %{type: :integer, value: "5", source: :end_range}
              ]} = Localize.Number.to_range_parts(3, 5, locale: :en, approximate: true)
    end

    test "parts concatenate to the range string" do
      {:ok, parts} = Localize.Number.to_range_parts(100, 200, locale: :en, currency: :USD)
      {:ok, string} = Localize.Number.to_range_string(100, 200, locale: :en, currency: :USD)

      assert Enum.map_join(parts, & &1.value) == string
    end

    test "formats that do not decompose return an error" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Number.to_range_parts(1, 2, locale: :en, format: :spellout)
    end
  end

  # A string is the `Decimal` of its digits.
  defp value(digits) when is_binary(digits) do
    Decimal.new(digits)
  end

  defp value(number) do
    number
  end
end
