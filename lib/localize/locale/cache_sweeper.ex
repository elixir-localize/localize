defmodule Localize.Locale.CacheSweeper do
  @moduledoc false

  use GenServer

  @table :localize_locale_cache
  @sweep_interval_ms 10_000

  # The top 50 languages by native speaker population, as the `cldr_locale_id`
  # of their CLDR locale. One validated entry of each is kept in a sweep, so
  # however many spellings of a locale callers send, at most 50 entries are
  # kept by this.
  @never_evict MapSet.new([
                 :zh,
                 :es,
                 :en,
                 :hi,
                 :ar,
                 :bn,
                 :pt,
                 :ru,
                 :ja,
                 :pa,
                 :de,
                 :jv,
                 :ko,
                 :fr,
                 :te,
                 :mr,
                 :tr,
                 :ta,
                 :vi,
                 :ur,
                 :it,
                 :th,
                 :gu,
                 :pl,
                 :uk,
                 :ml,
                 :kn,
                 :or,
                 :my,
                 :sw,
                 :su,
                 :ro,
                 :nl,
                 :ha,
                 :az,
                 :si,
                 :hu,
                 :zu,
                 :cs,
                 :el,
                 :sv,
                 :be,
                 :da,
                 :fi,
                 :sk,
                 :no,
                 :he,
                 :id,
                 :ms,
                 :fil
               ])

  def start_link(_options) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  @impl true
  def init([]) do
    schedule_sweep()
    {:ok, []}
  end

  @impl true
  def handle_info(:sweep, state) do
    sweep()
    schedule_sweep()
    {:noreply, state}
  end

  defp schedule_sweep do
    Process.send_after(self(), :sweep, @sweep_interval_ms)
  end

  defp sweep do
    if :ets.whereis(@table) != :undefined do
      max_entries = Application.get_env(:localize, :locale_cache_max_entries, 1_000)
      size = :ets.info(@table, :size)

      if size > max_entries do
        evict_random(size - max_entries)
      end
    end
  end

  defp evict_random(count) when count <= 0, do: :ok

  defp evict_random(count) do
    key = :ets.first(@table)
    evict_random(key, count, MapSet.new())
  end

  defp evict_random(:"$end_of_table", _remaining, _kept), do: :ok

  defp evict_random(_key, 0, _kept), do: :ok

  defp evict_random(key, remaining, kept) do
    next_key = :ets.next(@table, key)

    case pinned_locale(key, kept) do
      {:pin, locale_id} -> evict_random(next_key, remaining, MapSet.put(kept, locale_id))
      :evictable -> maybe_evict(key, next_key, remaining, kept)
    end
  end

  # A validated entry of a never-evicted locale, the first of its locale in
  # this sweep. Other entries, including other spellings of the same
  # locale, may be evicted.
  defp pinned_locale(key, kept) do
    case :ets.lookup(@table, key) do
      [{^key, {:ok, %Localize.LanguageTag{cldr_locale_id: locale_id}}}] ->
        pin_once(locale_id, kept)

      _other ->
        :evictable
    end
  end

  defp pin_once(locale_id, kept) do
    if MapSet.member?(@never_evict, locale_id) and not MapSet.member?(kept, locale_id) do
      {:pin, locale_id}
    else
      :evictable
    end
  end

  defp maybe_evict(key, next_key, remaining, kept) do
    if :rand.uniform() < 0.5 do
      # Table is `:protected` and owned by `Localize.Locale.Loader`;
      # delete via the owner. Cast (not call) so the sweeper never
      # blocks the owner's load_and_store handler.
      GenServer.cast(Localize.Locale.Loader, {:cache_evict, key})
      evict_random(next_key, remaining - 1, kept)
    else
      evict_random(next_key, remaining, kept)
    end
  end
end
