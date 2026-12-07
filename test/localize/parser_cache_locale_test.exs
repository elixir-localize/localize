defmodule Localize.ParserCacheLocaleTest do
  @moduledoc """
  The date and time parsers validate the locale where a parse begins and
  key their caches by its `matched_locale_id`, hour cycle and numbering
  system, so every spelling of a locale shares one entry and a caller's
  text cannot grow them.

  """

  # Counts the VM's `:persistent_term` entries, which async tests also add.
  use ExUnit.Case, async: false

  defp parser_cache_size do
    :persistent_term.get()
    |> Enum.count(fn
      {{module, _name, _locale, _rest}, _value} ->
        module in [Localize.Date.Parser, Localize.Time.Parser]

      _other ->
        false
    end)
  end

  describe "a locale that does not validate" do
    test "is an error" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Date.parse("June 16, 2026", locale: "zz-not-a-locale")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Time.parse("3:00 PM", locale: "zz-not-a-locale")
    end

    test "is an error from the date and time parsers too" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.DateTime.parse("June 16, 2026, 3:00 PM", locale: "zz-not-a-locale")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.DateTime.Parser.parse("June 16, 2026", locale: "zz-not-a-locale")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.DateTime.strptime("Jun 16 2026 15:00", "%b %d %Y %H:%M",
                 locale: "zz-not-a-locale"
               )

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.Interval.parse("June 16 – 18, 2026", locale: "zz-not-a-locale")
    end

    test "adds nothing to the parser caches" do
      Localize.Date.parse("June 16, 2026", locale: :en)
      before = parser_cache_size()

      for n <- 1..20 do
        Localize.Date.parse("June 16, 2026", locale: "zz-not-a-locale-#{n}")
        Localize.Time.parse("3:00 PM", locale: "zz-not-a-locale-#{n}")
      end

      assert parser_cache_size() == before
    end
  end

  describe "a locale written another way" do
    test "reads the same and shares its cache entries" do
      assert {:ok, ~D[2026-06-16]} = Localize.Date.parse("June 16, 2026", locale: :en)
      assert {:ok, ~T[15:00:00]} = Localize.Time.parse("3:00 PM", locale: :en)
      before = parser_cache_size()

      for locale <- ["en", "EN", "en_US", "en-US"] do
        assert {:ok, ~D[2026-06-16]} = Localize.Date.parse("June 16, 2026", locale: locale)
        assert {:ok, ~T[15:00:00]} = Localize.Time.parse("3:00 PM", locale: locale)
      end

      assert parser_cache_size() == before
    end

    test "with its own hour cycle keeps its own time patterns" do
      assert Localize.Date.Parser.cache_locale("en-u-hc-h23") == {:ok, {:en, :h23, nil}}
      assert Localize.Date.Parser.cache_locale("en") == {:ok, {:en, nil, nil}}
      assert Localize.Date.Parser.cache_locale("zz-not-a-locale") == :error
    end

    # The numbering system chooses the digits names are read with, so
    # `zh-u-nu-hanidec` reads "初一" as "初1"; sharing an entry with plain
    # `zh` left `zh` unable to read its Chinese-numeral days once a
    # `hanidec` date had been parsed first.
    test "with its own numbering system keeps its own patterns" do
      assert Localize.Date.Parser.cache_locale("zh-u-nu-hanidec") == {:ok, {:zh, nil, :hanidec}}
      assert Localize.Date.Parser.cache_locale("zh") == {:ok, {:zh, nil, nil}}
    end
  end
end
