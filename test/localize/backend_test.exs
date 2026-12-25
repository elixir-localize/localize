defmodule Localize.BackendTest do
  use ExUnit.Case, async: true

  alias Localize.Backend

  describe "resolve/1 with a keyword list" do
    test "returns :elixir when no backend is requested" do
      assert Backend.resolve([]) == :elixir
    end

    test "returns :elixir when :elixir is requested" do
      assert Backend.resolve(backend: :elixir) == :elixir
    end

    test "returns :elixir for an unrecognised backend" do
      assert Backend.resolve(backend: :fortran) == :elixir
    end

    test ":nif resolves to :nif only when the NIF is available" do
      expected =
        if Localize.Nif.available?() do
          :nif
        else
          :elixir
        end

      assert Backend.resolve(backend: :nif) == expected
    end
  end

  describe "resolve/2" do
    test "resolves to :elixir for an option ICU is not given" do
      given_to_icu? = fn {option, _value} -> option == :currency end
      nif = Backend.resolve(backend: :nif)

      assert Backend.resolve([backend: :nif, locale: :en], given_to_icu?) == nif
      assert Backend.resolve([backend: :nif, currency: :USD], given_to_icu?) == nif
      assert Backend.resolve([backend: :nif, format: nil], given_to_icu?) == :elixir
      assert Backend.resolve([backend: :nif, format: :percent], given_to_icu?) == :elixir
      assert Backend.resolve([currency: :USD], given_to_icu?) == :elixir
    end
  end

  describe "max_fraction_digits/1" do
    test "is that of the locale's pattern, or nil for a system with rules" do
      for {locale, digits} <- [{"en", 3}, {"hi", 3}, {"zh-u-nu-hans", nil}] do
        {:ok, language_tag} = Localize.validate_locale(locale)
        assert Backend.max_fraction_digits(language_tag) == {:ok, digits}
      end
    end
  end

  describe "resolve/1 with a map" do
    test "returns :elixir when no backend is requested" do
      assert Backend.resolve(%{}) == :elixir
    end

    test "returns :elixir when :elixir is requested" do
      assert Backend.resolve(%{backend: :elixir}) == :elixir
    end

    test "returns :elixir for an unrecognised backend" do
      assert Backend.resolve(%{backend: "nif"}) == :elixir
    end

    test ":nif resolves to :nif only when the NIF is available" do
      expected =
        if Localize.Nif.available?() do
          :nif
        else
          :elixir
        end

      assert Backend.resolve(%{backend: :nif}) == expected
    end
  end
end
