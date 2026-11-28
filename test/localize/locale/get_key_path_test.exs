defmodule Localize.Locale.GetKeyPathTest do
  @moduledoc """
  `Localize.Locale.get/3` follows any key path without raising. No keys is
  the locale's data itself, and a key below a value that is not a map is a
  path that does not resolve. `get_in/2` raised a `FunctionClauseError` for
  both.

  """

  use ExUnit.Case, async: true

  test "an empty key list is the locale's data" do
    assert {:ok, %{name: :en}} = Localize.Locale.get(:en, [])
    assert {:ok, %{name: :en}} = Localize.Locale.get(:en, [], fallback: true)
  end

  test "a key below a value that is not a map does not resolve" do
    for keys <- [
          [:name, :foo],
          [:languages, "fa", :standard, :x],
          [:delimiters, :quotation_start, :default, 0],
          [:languages, 1]
        ] do
      assert {:error, %Localize.ItemNotFoundError{keys: ^keys}} =
               Localize.Locale.get(:en, keys)
    end
  end

  test "the inflection category takes any key path" do
    assert {:ok, %{}} = Localize.Locale.get(:en, [:inflection])

    assert {:error, %Localize.ItemNotFoundError{}} =
             Localize.Locale.get(:en, [:inflection, :x, :y])
  end

  test "a key list that is not a list is an error" do
    assert {:error, %Localize.InvalidValueError{}} = Localize.Locale.get(:en, :languages)

    assert {:error, %Localize.InvalidValueError{}} =
             Localize.Locale.Provider.PersistentTerm.get(:en, :languages)
  end
end
