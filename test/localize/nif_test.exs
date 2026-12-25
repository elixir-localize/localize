defmodule Localize.NifTest do
  use ExUnit.Case, async: true

  alias Localize.Nif

  doctest Localize.Nif

  # The NIF is optional: these tests assert the pure Elixir paths
  # unconditionally and exercise the ICU-backed paths only when the
  # shared library is loaded, so the suite passes with or without
  # the NIF compiled.

  describe "availability checks" do
    test "available?/0 returns a boolean" do
      assert is_boolean(Nif.available?())
    end

    test "collation_available?/0 returns a boolean" do
      assert is_boolean(Nif.collation_available?())
    end

    # The library is compiled only when `LOCALIZE_NIF=true` or `config
    # :localize, nif: true` asks for it, so one built once stays in `priv`
    # and is loaded for good. Built before its source last changed, it
    # answers as the source used to, and the tests below fail for a reason
    # nothing in them names: one built in May read no `\u` escape, which
    # the source had read since September.
    test "a built library is not older than its source" do
      library = Path.join(:code.priv_dir(:localize), "localize_nif.so")
      source = Path.expand("../../c_src/localize_nif.cpp", __DIR__)

      case {File.stat(library, time: :posix), File.stat(source, time: :posix)} do
        {{:ok, %File.Stat{mtime: built}}, {:ok, %File.Stat{mtime: written}}} ->
          assert built >= written,
                 "priv/localize_nif.so is older than c_src/localize_nif.cpp: " <>
                   "rebuild it with `LOCALIZE_NIF=true mix compile`"

        _no_library_or_no_source ->
          refute Nif.available?()
      end
    end
  end

  describe "mf2_format/3 unbound variable detection (pure Elixir path)" do
    test "returns a BindError when a variable has no binding" do
      assert {:error, %Localize.BindError{unbound: ["name"]}} =
               Nif.mf2_format("Hello {$name}", "en", %{})
    end

    test "accepts JSON string arguments" do
      assert {:error, %Localize.BindError{unbound: ["name"]}} =
               Nif.mf2_format("Hi {$name}", "en", ~s({"other": 1}))
    end

    test "local declarations do not count as unbound" do
      result =
        safe_nif(fn ->
          Nif.mf2_format(".local $x = {1} {{X is {$x}}}", "en", %{}, bidi: :none)
        end)

      if Nif.available?() do
        assert result == {:ok, "X is 1"}
      else
        assert result == :nif_not_loaded
      end
    end
  end

  # These arguments are refused before the NIF is called, so the checks
  # hold whether or not it is loaded.
  describe "mf2_format/3 arguments" do
    test "arguments ICU cannot take are an error, not a raise" do
      for args <- [
            "{not json",
            "[1, 2]",
            ~s({"x": true}),
            [x: 1],
            %{"x" => {1, 2}},
            %{"x" => ~U[2026-09-26 10:30:00Z]},
            %{"x" => <<255>>},
            %{"x" => Bitwise.bsl(1, 70)},
            %{"x" => nil}
          ] do
        assert {:error, %Localize.InvalidValueError{}} = Nif.mf2_format("{$x}", "en", args)
      end
    end

    test "a message or locale that is not a string is an error" do
      assert {:error, %Localize.InvalidValueError{}} = Nif.mf2_format(:hello, "en", %{})
      assert {:error, %Localize.InvalidValueError{}} = Nif.mf2_format("{$x}", :en, %{"x" => 1})
    end
  end

  describe "ICU-backed functions when the NIF is loaded" do
    test "mf2_validate/1 normalizes a valid message and rejects an invalid one" do
      case safe_nif(fn -> Nif.mf2_validate("Hello world") end) do
        :nif_not_loaded ->
          refute Nif.available?()

        result ->
          assert result == {:ok, "{{Hello world}}"}
          assert {:error, reason} = Nif.mf2_validate("{unclosed")
          assert reason =~ "parse error"
      end
    end

    test "mf2_format/4 formats bound variables" do
      case safe_nif(fn ->
             Nif.mf2_format("Hello {$name}", "en", %{"name" => "World"}, bidi: :none)
           end) do
        :nif_not_loaded -> refute Nif.available?()
        result -> assert result == {:ok, "Hello World"}
      end
    end

    test "plural_rule/3 classifies integers, floats and Decimals" do
      case safe_nif(fn -> Nif.plural_rule(1, "en", :cardinal) end) do
        :nif_not_loaded ->
          refute Nif.available?()

        result ->
          assert result == {:ok, :one}
          assert Nif.plural_rule(2, "en", :ordinal) == {:ok, :two}
          assert Nif.plural_rule(1.0, "en") == {:ok, :one}
          assert Nif.plural_rule(Decimal.new("1.5"), "en", :cardinal) == {:ok, :other}

          # A Decimal's trailing zeros are visible digits.
          assert Nif.plural_rule(Decimal.new("1"), "en") == {:ok, :one}
          assert Nif.plural_rule(Decimal.new("1.0"), "en") == {:ok, :other}
          assert Nif.plural_rule(Decimal.new("1E-1200"), "en") == {:ok, :other}
      end
    end

    test "number_format/3 formats currencies and honours options" do
      options = [
        currency: "USD",
        min_fraction_digits: 2,
        max_fraction_digits: 2,
        notation: "standard",
        use_grouping: true
      ]

      case safe_nif(fn -> Nif.number_format(1234.5, "en", options) end) do
        :nif_not_loaded ->
          refute Nif.available?()

        result ->
          assert result == {:ok, "$1,234.50"}
          assert Nif.number_format(1234, "de", use_grouping: false) == {:ok, "1234"}
      end
    end

    test "mf2_format/4 reads JSON escapes and exponent numbers" do
      case safe_nif(fn -> Nif.mf2_format("{$x}", "en", ~s({"x": "a\\u0001b"}), bidi: :none) end) do
        :nif_not_loaded ->
          refute Nif.available?()

        result ->
          assert result == {:ok, "a\u0001b"}
          assert Nif.mf2_format("{$x}", "en", ~s({"x": "\\b\\f"}), bidi: :none) == {:ok, "\b\f"}

          assert Nif.mf2_format("{$x}", "en", ~s({"x": "\\ud83d\\ude00"}), bidi: :none) ==
                   {:ok, "😀"}

          assert Nif.mf2_format("{$x :number}", "en", ~s({"x": 1.0e20}), bidi: :none) ==
                   {:ok, "100,000,000,000,000,000,000"}
      end
    end

    test "unit_format/4 formats units and converts unit names to ICU form" do
      case safe_nif(fn -> Nif.unit_format(5, "meter", "en") end) do
        :nif_not_loaded ->
          refute Nif.available?()

        result ->
          assert result == {:ok, "5 meters"}
          assert Nif.unit_format(5, "mile_per_hour", "en", style: :short) == {:ok, "5 mph"}
      end
    end

    test "a number of any size keeps its digits" do
      if Nif.available?() do
        # Read as a 32-bit integer, 2^32 + 1 is 1.
        assert Nif.plural_rule(4_294_967_297, "en") == {:ok, :other}
        assert Nif.plural_rule(9_007_199_254_740_993, "ru") == {:ok, :few}
        assert Nif.plural_rule(Decimal.new("Infinity"), "en") == {:ok, :other}
        assert Nif.number_format(Decimal.new("Infinity"), "en") == {:ok, "∞"}
        assert Nif.unit_format(Decimal.new("Infinity"), "meter", "en") == {:ok, "∞ meters"}

        assert Nif.number_format(Integer.pow(10, 21) + 1, "en") ==
                 {:ok, "1,000,000,000,000,000,000,001"}
      end
    end

    test "an ICU error is returned as an exception" do
      if Nif.available?() do
        assert {:error, %Localize.UnknownUnitError{unit: "no-such-unit"}} =
                 Nif.unit_format(1, "no-such-unit", "en")

        # ICU 79 cannot format a fourth power. A later one may.
        case Nif.unit_format(1, "pow4-meter", "en") do
          {:error, exception} ->
            assert %Localize.FormatError{value: "pow4-meter", function: :unit} = exception

          {:ok, formatted} ->
            assert is_binary(formatted)
        end

        assert {:error, %Localize.FormatError{value: 1.5, function: :number}} =
                 Nif.number_format(1.5, "en", min_fraction_digits: 3, max_fraction_digits: 1)
      end
    end

    test "a number ICU cannot take is an error" do
      if Nif.available?() do
        for number <- [Integer.pow(10, 1100), nil, "1", :one, {1}],
            result <- [
              Nif.plural_rule(number, "en"),
              Nif.number_format(number, "en"),
              Nif.unit_format(number, "meter", "en")
            ] do
          assert {:error, %Localize.InvalidValueError{value: ^number}} = result
          assert {:error, exception} = result
          assert Exception.message(exception) =~ "a number that ICU can format"
        end
      end
    end

    test "unit_format/4 takes the most fraction digits, and is ICU's own without them" do
      if Nif.available?() do
        assert Nif.unit_format(1.23456, "meter", "en") == {:ok, "1.23456 meters"}

        assert Nif.unit_format(1.23456, "meter", "en", max_fraction_digits: 3) ==
                 {:ok, "1.235 meters"}

        for digits <- [-1, 1000, {1}, "3"],
            result <- [
              Nif.unit_format(1, "meter", "en", max_fraction_digits: digits),
              Nif.number_format(1, "en", max_fraction_digits: digits)
            ] do
          assert {:error, %Localize.InvalidValueError{value: ^digits}} = result
        end
      end
    end

    test "an invalid option is an error" do
      if Nif.available?() do
        for options <- [
              [min_fraction_digits: {1}],
              [max_fraction_digits: -1],
              [notation: {1}]
            ] do
          assert {:error, %Localize.InvalidValueError{}} = Nif.number_format(1, "en", options)
        end

        for currency <- [{1}, "TOOLONG", ~s(U"D)] do
          assert {:error, %Localize.UnknownCurrencyError{currency: ^currency}} =
                   Nif.number_format(1, "en", currency: currency)
        end

        assert {:error, %Localize.InvalidValueError{}} =
                 Nif.unit_format(1, "meter", "en", style: {1})

        assert {:error, %Localize.InvalidValueError{}} = Nif.plural_rule(1, "en", :bogus)
        assert Nif.number_format(1, "en", currency: nil) == {:ok, "1"}
      end
    end
  end

  # Runs an ICU-backed call when the shared library is loaded, and returns a
  # sentinel otherwise, so each test can assert either outcome explicitly.
  # Without the library the call would raise, so it is not made.
  defp safe_nif(function) do
    if Nif.available?() do
      function.()
    else
      :nif_not_loaded
    end
  end
end
