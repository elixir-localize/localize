defmodule Localize.Utils.HelpersTest do
  use ExUnit.Case, async: true

  alias Localize.Utils.Helpers

  doctest Localize.Utils.Helpers

  describe "existing_atom/1" do
    test "returns the atom when it already exists" do
      assert Helpers.existing_atom("ok") == :ok
    end

    test "returns nil when the atom does not exist" do
      assert Helpers.existing_atom("localize_helpers_test_never_interned") == nil
    end

    test "returns nil for non-binary input" do
      assert Helpers.existing_atom(123) == nil
      assert Helpers.existing_atom(nil) == nil
    end
  end

  describe "validate_date_time_options/1" do
    test "returns the options with the validated locale" do
      assert {:ok, options} =
               Localize.Utils.Helpers.validate_date_time_options(locale: "de", prefer: :ascii)

      assert %Localize.LanguageTag{matched_locale_id: :de} = options[:locale]
    end

    test "is an error for a value an option does not take" do
      for option <- [
            {:prefer, [:ascii | :unicode]},
            {:prefer, "ascii"},
            {:number_system_overrides, 3},
            {:numeric_date_separator, :dash}
          ] do
        assert {:error, %Localize.InvalidValueError{}} =
                 Localize.Utils.Helpers.validate_date_time_options([option])
      end
    end
  end
end
