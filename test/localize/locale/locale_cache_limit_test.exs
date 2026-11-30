defmodule Localize.Locale.LocaleCacheLimitTest do
  @moduledoc """
  The locale-validation cache is keyed by the caller's input as given,
  and variants, private use and extensions make the valid inputs
  unbounded. The sweeper trims it every 10 seconds, but between sweeps a
  stream of distinct locales grew it by about 560 bytes each without
  limit. It now takes no entry once it holds twice the sweeper's limit,
  and a locale past that is validated without being cached.

  """

  # The cache is one table for the VM.
  use ExUnit.Case, async: false

  alias Localize.Locale.CacheSweeper
  alias Localize.Locale.Loader

  # The sweeper is suspended so that only the limit decides the size.
  setup do
    :sys.suspend(CacheSweeper)
    Loader.clear_locale_cache()

    on_exit(fn ->
      Loader.clear_locale_cache()
      :sys.resume(CacheSweeper)
    end)
  end

  # Cache writes are casts to the loader; a call after them waits for
  # them to land.
  defp cache_size do
    :sys.get_state(Loader)
    :ets.info(:localize_locale_cache, :size)
  end

  test "the limit is twice the sweeper's" do
    assert Loader.locale_cache_limit() == 2 * CacheSweeper.max_entries()
  end

  test "distinct inputs fill the cache no further than its limit" do
    limit = Loader.locale_cache_limit()

    for n <- 1..(limit + 500) do
      assert {:ok, _tag} = Localize.validate_locale("en-x-p#{n}")
    end

    assert cache_size() == limit
  end

  test "a locale past the limit still validates" do
    limit = Loader.locale_cache_limit()

    for n <- 1..limit do
      Localize.validate_locale("en-x-q#{n}")
    end

    assert cache_size() == limit
    assert {:ok, tag} = Localize.validate_locale("fr-CA-x-past")
    assert tag.resolved_locale_id == :"fr-CA"
    assert cache_size() == limit
  end

  test "an entry kept before the cache filled is still served" do
    {:ok, kept} = Localize.validate_locale("de-AT")

    for n <- 1..Loader.locale_cache_limit() do
      Localize.validate_locale("en-x-r#{n}")
    end

    assert Loader.cache_lookup("de-AT") == {:ok, {:ok, kept}}
  end
end
