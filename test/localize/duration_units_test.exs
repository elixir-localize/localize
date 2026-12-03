defmodule Localize.DurationUnitsTest do
  use ExUnit.Case, async: true

  # `Localize.Duration.new/1` given calendar units: each is checked, and a
  # duration is built only through the constructor, never as a struct with
  # unchecked fields.

  describe "new/1 with units" do
    test "a keyword list and a map give the same duration" do
      assert {:ok, from_list} = Localize.Duration.new(year: 1, hour: 2, minute: 30)
      assert {:ok, from_map} = Localize.Duration.new(%{year: 1, hour: 2, minute: 30})
      assert from_list == from_map

      assert {from_list.year, from_list.month, from_list.hour, from_list.minute} ==
               {1, 0, 2, 30}
    end

    test "no units is a zero duration" do
      assert {:ok, zero} = Localize.Duration.new([])
      assert {:ok, ^zero} = Localize.Duration.new(%{})
      assert {zero.year, zero.second, zero.microsecond} == {0, 0, {0, 6}}
    end

    test "microseconds are an integer or a tuple with a precision" do
      assert {:ok, %{microsecond: {500, 6}}} = Localize.Duration.new(microsecond: 500)
      assert {:ok, %{microsecond: {500, 3}}} = Localize.Duration.new(microsecond: {500, 3})
    end

    test "a duration from units formats as one measured does" do
      {:ok, measured} = Localize.Duration.new(~T[10:00:00], ~T[12:30:00])
      {:ok, given} = Localize.Duration.new(hour: 2, minute: 30)

      assert Localize.Duration.to_string(given, locale: :en) ==
               Localize.Duration.to_string(measured, locale: :en)
    end

    for bad <- [
          [hour: -1],
          [hour: 1.5],
          [hour: "2"],
          [hours: 2],
          [{"hour", 2}],
          [microsecond: -1],
          [microsecond: {1, 7}],
          [microsecond: {1, 0}],
          [microsecond: :none],
          [1, 2],
          [nil]
        ] do
      test "#{inspect(bad)} is an InvalidValueError" do
        assert {:error, %Localize.InvalidValueError{}} = Localize.Duration.new(unquote(bad))
      end
    end

    for bad <- [nil, "", :"", 42, {1, 2}, %{"hour" => 2}] do
      test "#{inspect(bad)} is an InvalidValueError" do
        assert {:error, %Localize.InvalidValueError{}} =
                 Localize.Duration.new(unquote(Macro.escape(bad)))
      end
    end

    test "an improper list is an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Duration.new([{:hour, 1} | :tail])
    end

    test "a unit given twice is an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} = Localize.Duration.new(hour: 1, hour: 2)
    end

    # Neither formatter writes microseconds, so a second or more of them
    # would be written as nothing.
    test "microseconds of a second or more are an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Duration.new(microsecond: 1_000_000)

      assert {:error, %Localize.InvalidValueError{}} =
               Localize.Duration.new(microsecond: {1_500_000, 6})

      assert {:ok, %{microsecond: {999_999, 6}}} = Localize.Duration.new(microsecond: 999_999)
    end

    test "a struct other than a Date.Range is an InvalidValueError" do
      assert {:error, %Localize.InvalidValueError{}} = Localize.Duration.new(~D[2026-01-01])
    end
  end
end
