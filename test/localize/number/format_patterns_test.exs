defmodule Localize.Number.Format.PatternsTest do
  use ExUnit.Case, async: true

  alias Localize.Number.Format.Compiler
  alias Localize.Number.Format.Patterns

  @standard_fields [
    :standard,
    :currency,
    :percent,
    :permille,
    :accounting,
    :scientific,
    :engineering,
    :accounting_alpha_next_to_number,
    :accounting_no_symbol,
    :currency_alpha_next_to_number,
    :currency_no_symbol
  ]

  describe "Localize.Number.Format.Patterns.metadata/1" do
    test "holds what the compiler makes of each pattern" do
      for pattern <- Patterns.patterns() do
        assert Patterns.metadata(pattern) == Compiler.format_to_metadata(pattern)
      end
    end

    test "holds every standard pattern of the locale data" do
      for locale <- [:en, :und, :fr, :de, :ar, :"ar-EG", :fa, :hi, :ja, :"zh-Hant", :bn, :ru] do
        {:ok, tag} = Localize.validate_locale(locale)
        {:ok, systems} = Localize.Locale.get(tag, [:number_formats])

        for {_system, formats} <- systems,
            pattern <- formats |> Map.take(@standard_fields) |> Map.values(),
            is_binary(pattern) do
          assert {:ok, _metadata} = Patterns.metadata(pattern),
                 "#{inspect(locale)} pattern #{inspect(pattern)} is not compiled"
        end
      end
    end

    test "is an error for a pattern the locale data does not hold" do
      assert Patterns.metadata("#,##0.0000 ¤¤¤") == :error
    end
  end

  describe "Localize.Number.Formatter.Decimal.metadata/1" do
    test "compiles a pattern the locale data does not hold" do
      assert Localize.Number.Formatter.Decimal.metadata("#,##0.0000 ¤¤¤") ==
               Compiler.format_to_metadata("#,##0.0000 ¤¤¤")
    end
  end
end
