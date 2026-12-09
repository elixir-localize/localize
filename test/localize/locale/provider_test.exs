defmodule Localize.Locale.ProviderTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Localize.Locale.Provider

  doctest Localize.Locale.Provider
  doctest Localize.Locale.Provider.Cache

  describe "locale_file_name/1 — path-component shape guard" do
    test "accepts well-formed locale identifiers" do
      assert Provider.locale_file_name(:en) == "en.etf"
      assert Provider.locale_file_name(:"en-001") == "en-001.etf"
      assert Provider.locale_file_name(:"ca-ES-valencia") == "ca-ES-valencia.etf"
    end

    test "raises on identifiers that could traverse the cache path or URL" do
      assert_raise ArgumentError, fn -> Provider.locale_file_name(:"../../etc/passwd") end
      assert_raise ArgumentError, fn -> Provider.locale_file_name(:"en/../und") end
      assert_raise ArgumentError, fn -> Provider.locale_file_name(:"en?v=1") end
    end
  end

  describe "load_with_fallback/2 — parent-chain walking" do
    # Regression test for infinite recursion reported against v0.15.0.
    #
    # When a consumer's provider could not load the requested locale
    # AND could not load the parent-chain's resolved locale, the
    # walker called `Localize.Locale.parent/1` which returned the root
    # `und` tag. `Localize.Locale.matched_locale_id_from/1` then routed the
    # tag's `nil` matched_locale_id through `validate_locale/1` and
    # likely-subtag resolution, which could map `und` back to the
    # originally-requested locale (or to `:aa` etc. in other
    # environments). The walker then received the same locale_id it
    # had just tried, and looped forever emitting:
    #
    #   Attempting to load locale :ja (parent locale of :ja).
    #   Unable to load locale :ja and …
    #
    # Two guards now prevent this:
    #
    #   1. `Localize.Locale.matched_locale_id_from/1` maps a bare `und` tag
    #      directly to `:und` without going through likely-subtag
    #      resolution.
    #
    #   2. `walk_parent_chain/4` carries a `visited` list and aborts
    #      to the `:en` fallback if it ever revisits a locale_id or
    #      the parent resolves to the current locale_id.

    defmodule AlwaysFailProvider do
      @moduledoc false
      @behaviour Provider
      def load(_) do
        {:error, :missing}
      end

      def available?(_) do
        false
      end

      def available_locales do
        []
      end

      def get(_, _, _) do
        nil
      end

      def loaded?(_) do
        false
      end

      def store(_, _) do
        :ok
      end
    end

    test "terminates when every locale load fails (no infinite recursion)" do
      capture_log(fn ->
        task =
          Task.async(fn ->
            Provider.load_with_fallback(AlwaysFailProvider, :ja)
          end)

        case Task.yield(task, 2_000) || Task.shutdown(task) do
          {:ok, {:error, _}} ->
            :ok

          {:ok, unexpected} ->
            flunk("unexpected result: #{inspect(unexpected)}")

          nil ->
            flunk(
              "load_with_fallback/2 did not terminate within 2 seconds — " <>
                "parent-chain walker is looping. See provider.ex/walk_parent_chain/4."
            )
        end
      end)
    end

    test "terminates for :de when every locale load fails" do
      # Second locale to make sure the guard isn't specific to `:ja`.
      capture_log(fn ->
        task =
          Task.async(fn ->
            Provider.load_with_fallback(AlwaysFailProvider, :de)
          end)

        case Task.yield(task, 2_000) || Task.shutdown(task) do
          {:ok, {:error, _}} -> :ok
          nil -> flunk("load_with_fallback/2 looped for :de")
        end
      end)
    end
  end

  describe "load_with_fallback/2 — the root locale und" do
    # Like a release with downloads off: only the bundled en and und
    # data are in the cache.
    defmodule BundledOnlyProvider do
      @moduledoc false
      def load(locale) when locale in [:en, :und] do
        {:ok, %{data_of: locale}}
      end

      def load(locale) do
        {:error, struct!(Localize.LocaleNotFoundInCacheError, locale_id: locale)}
      end
    end

    defmodule RootOnlyProvider do
      @moduledoc false
      def load(:und) do
        {:ok, %{data_of: :und}}
      end

      def load(locale) do
        {:error, struct!(Localize.LocaleNotFoundInCacheError, locale_id: locale)}
      end
    end

    test "de-CH without data loads en, not the und root" do
      capture_log(fn ->
        assert Provider.load_with_fallback(BundledOnlyProvider, :"de-CH") ==
                 {:ok, %{data_of: :en}, :en}
      end)
    end

    test "an explicit und request loads the und root" do
      assert Provider.load_with_fallback(BundledOnlyProvider, :und) ==
               {:ok, %{data_of: :und}, :und}
    end

    test "de-CH without data and without en returns the de-CH error" do
      capture_log(fn ->
        assert {:error, %Localize.LocaleNotFoundInCacheError{locale_id: :"de-CH"}} =
                 Provider.load_with_fallback(RootOnlyProvider, :"de-CH")
      end)
    end
  end
end
