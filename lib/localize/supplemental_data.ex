defmodule Localize.SupplementalData do
  @moduledoc false

  # The supplemental files read at runtime, which `warm/0` loads at start.
  @supplemental_files [
    "aliases.etf",
    "all_locale_names.etf",
    "calendar_preferences.etf",
    "calendars.etf",
    "context_transforms.etf",
    "coverage_levels.etf",
    "currency_codes.etf",
    "day_periods.etf",
    "known_territories.etf",
    "language_matching.etf",
    "likely_subtags.etf",
    "measurement_data.etf",
    "measurement_systems.etf",
    "metazones.etf",
    "parent_locales.etf",
    "plural_ranges.etf",
    "plural_rules_cardinal.etf",
    "plural_rules_ordinal.etf",
    "primary_zones.etf",
    "rbnf_locales.etf",
    "rtl_scripts.etf",
    "territories.etf",
    "territory_codes.etf",
    "territory_containers.etf",
    "territory_containment.etf",
    "territory_currencies.etf",
    "territory_subdivision_containment.etf",
    "territory_subdivisions.etf",
    "timezones.etf",
    "unicode_script_to_subtag_mapping.etf",
    "unit_grammatical_derivations.etf",
    "weeks.etf"
  ]

  @validity_files ~w(languages scripts territories variants subdivisions units t u)a

  # ── Private helpers ─────────────────────────────────────────────

  defp localize_dir do
    Localize.Priv.path("localize")
  end

  defp load_supplemental(filename) do
    key = {:localize, :supplemental, filename}

    Localize.DataLoader.load(key, fn ->
      localize_dir()
      |> Path.join("supplemental_data")
      |> Path.join(filename)
      |> File.read!()
      |> :erlang.binary_to_term()
    end)
  end

  defp load_validity(filename) do
    key = {:localize, :validity, filename}

    Localize.DataLoader.load(key, fn ->
      localize_dir()
      |> Path.join("validity")
      |> Path.join(filename)
      |> File.read!()
      |> :erlang.binary_to_term()
    end)
  end

  # ── Public API ──────────────────────────────────────────────────

  @doc false
  @spec likely_subtags() :: %{
          {String.t(), String.t() | nil, String.t() | nil} => map()
        }
  def likely_subtags do
    load_supplemental("likely_subtags.etf")
  end

  @doc false
  # The CLDR compound-unit grammatical-derivation table, keyed by base
  # language subtag string (with `"root"` as the default). Read by the
  # unit formatter to derive each component's plural/case when composing
  # a compound unit that has no precomposed pattern.
  @spec unit_grammatical_derivations() :: %{String.t() => map()}
  def unit_grammatical_derivations do
    load_supplemental("unit_grammatical_derivations.etf")
  end

  @doc false
  @spec aliases() :: map()
  def aliases do
    load_supplemental("aliases.etf")
  end

  @doc false
  @spec language_matching() :: map()
  def language_matching do
    load_supplemental("language_matching.etf")
  end

  @doc false
  @spec all_locale_ids() :: [atom()]
  def all_locale_ids do
    load_supplemental("all_locale_names.etf")
  end

  @doc false
  @spec coverage_levels() :: %{basic: [atom()], moderate: [atom()], modern: [atom()]}
  def coverage_levels do
    load_supplemental("coverage_levels.etf")
  end

  @doc false
  @spec validity(atom()) :: map()
  def validity(:u) do
    load_validity("validity_u.etf")
  end

  def validity(:t) do
    load_validity("validity_t.etf")
  end

  def validity(:languages) do
    load_validity("validity_languages.etf")
  end

  def validity(:scripts) do
    load_validity("validity_scripts.etf")
  end

  def validity(:territories) do
    load_validity("validity_territories.etf")
  end

  def validity(:variants) do
    load_validity("validity_variants.etf")
  end

  def validity(:subdivisions) do
    load_validity("validity_subdivisions.etf")
  end

  def validity(:units) do
    load_validity("validity_units.etf")
  end

  # The parents CLDR's `parentLocales` names for a component, as a map of
  # locale strings to parent locale strings: `:main` (the default),
  # `:collations`, `:grammatical_features`, `:plurals` or
  # `:segmentations`. Each component's parents stand alone, as TR35 says;
  # they are not merged with the main ones.
  @doc false
  @spec parent_locales(Localize.Locale.inheritance_component()) :: %{String.t() => String.t()}
  def parent_locales(component \\ :main) do
    "parent_locales.etf"
    |> load_supplemental()
    |> Map.fetch!(component)
  end

  # The CLDR locales with RBNF rules of their own, `und` among them, as a
  # sorted list of locale atoms. A locale absent from it takes its rules
  # from a parent that is in it: `nb` from `no`, `en-GB` from `en`.
  @doc false
  @spec rbnf_locales() :: [atom()]
  def rbnf_locales do
    load_supplemental("rbnf_locales.etf")
  end

  # The scripts CLDR's script metadata records as written right to left,
  # as a sorted list of script subtag atoms such as `:Arab` and `:Hebr`.
  @doc false
  @spec rtl_scripts() :: [atom()]
  def rtl_scripts do
    load_supplemental("rtl_scripts.etf")
  end

  # Every locale's context transforms, from the JSON's resolved
  # `contextTransforms.json`: locale atom to usage to context to
  # `:titlecase_firstword` or `:no_change`. A locale with none is absent.
  @doc false
  @spec context_transforms() :: %{atom() => %{atom() => %{atom() => atom()}}}
  def context_transforms do
    load_supplemental("context_transforms.etf")
  end

  # Day-period rules from CLDR dayPeriods.xml, keyed by rule-set type
  # (:format for the B/b format symbols, :selection for name
  # selection), then by language code string. Times are minutes since
  # midnight; a rule is either %{at: t} or %{from: t, before: t}.
  @doc false
  @spec day_periods() :: %{format: map(), selection: map()}
  def day_periods do
    load_supplemental("day_periods.etf")
  end

  @doc false
  # CLDR's `dayPeriodRules` for a locale: those of the first locale on its
  # fallback chain that has rules of its own, so `es-CO` takes its own and
  # `es-MX` takes `es`'s. TR35 has them work "as with plurals", and rules
  # are not text, so the chain is the plurals component's, in which
  # `zh-Hant`'s parent is `zh` rather than the root. The root's rules serve the root alone; a locale
  # with none of its own on its chain has none, and formats AM and PM.
  @spec day_period_rules(Localize.LanguageTag.t() | atom() | String.t()) :: map() | nil
  def day_period_rules(locale) do
    case Localize.Locale.matched_locale_id_from(locale) do
      {:ok, locale_id} -> day_period_rules_on_chain(locale_id)
      {:error, _exception} -> nil
    end
  end

  defp day_period_rules_on_chain(:und) do
    Map.get(day_period_rules_by_locale(), :und)
  end

  defp day_period_rules_on_chain(locale_id) do
    rules = day_period_rules_by_locale()

    case Localize.Locale.fallback_chain(locale_id, component: :plurals) do
      {:ok, chain} -> Enum.find_value(chain, &Map.get(rules, &1))
      {:error, _exception} -> nil
    end
  end

  # The `format` rules keyed by CLDR locale id rather than CLDR's text,
  # built once. Not through `Localize.DataLoader`, whose load function runs
  # in its own process: resolving a key loads other supplemental data
  # through it.
  @doc false
  # Builds the day period rules keyed by locale id when Localize starts,
  # so that no call writes them. Apart from `warm/0`, since resolving a key
  # reads tables the modules warmed after this one build.
  @spec warm_day_period_rules() :: :ok
  def warm_day_period_rules do
    _rules = day_period_rules_by_locale()
    :ok
  end

  defp day_period_rules_by_locale do
    key = {:localize, :supplemental, :day_period_rules_by_locale}

    case :persistent_term.get(key, nil) do
      nil -> store_day_period_rules(key)
      rules -> rules
    end
  end

  defp store_day_period_rules(key) do
    rules =
      for {locale, rules} <- day_periods().format,
          {:ok, locale_id} <- [Localize.Locale.exact_cldr_locale_id(locale)],
          into: %{} do
        {locale_id, rules}
      end

    :persistent_term.put(key, rules)
    rules
  end

  @doc false
  @spec timezones() :: map()
  def timezones do
    load_supplemental("timezones.etf")
  end

  # Metazone data with :mapzones (metazone → territory → IANA zone)
  # and :metazone_info (IANA zone → metazone usage periods).
  @doc false
  @spec metazones() :: %{mapzones: map(), metazone_info: map()}
  def metazones do
    load_supplemental("metazones.etf")
  end

  # The zone that names its whole territory in the generic location
  # format, keyed by IANA zone name (e.g. "Europe/Berlin" => :DE).
  @doc false
  @spec primary_zones() :: %{String.t() => atom()}
  def primary_zones do
    load_supplemental("primary_zones.etf")
  end

  @doc false
  @spec unicode_script_to_subtag_mapping() :: map()
  def unicode_script_to_subtag_mapping do
    load_supplemental("unicode_script_to_subtag_mapping.etf")
  end

  @doc false
  @spec plural_rules(:cardinal | :ordinal) :: map()
  def plural_rules(:cardinal) do
    load_supplemental("plural_rules_cardinal.etf")
  end

  def plural_rules(:ordinal) do
    load_supplemental("plural_rules_ordinal.etf")
  end

  @doc false
  @spec plural_ranges() :: [map()]
  def plural_ranges do
    load_supplemental("plural_ranges.etf")
  end

  @doc false
  @spec currency_codes() :: [atom()]
  def currency_codes do
    load_supplemental("currency_codes.etf")
  end

  @doc false
  @spec territory_currencies() :: %{atom() => map()}
  def territory_currencies do
    load_supplemental("territory_currencies.etf")
  end

  @doc false
  @spec weeks() :: map()
  def weeks do
    load_supplemental("weeks.etf")
  end

  @doc false
  @spec calendar_preferences() :: %{atom() => [atom()]}
  def calendar_preferences do
    load_supplemental("calendar_preferences.etf")
  end

  @doc false
  @spec calendars() :: map()
  def calendars do
    load_supplemental("calendars.etf")
  end

  @doc false
  @spec known_territories() :: [atom()]
  def known_territories do
    load_supplemental("known_territories.etf")
  end

  @doc false
  @spec territory_containment() :: %{atom() => [atom()]}
  def territory_containment do
    load_supplemental("territory_containment.etf")
  end

  @doc false
  @spec territory_containers() :: %{atom() => [atom()]}
  def territory_containers do
    load_supplemental("territory_containers.etf")
  end

  @doc false
  @spec territory_subdivisions() :: %{atom() => [atom()]}
  def territory_subdivisions do
    load_supplemental("territory_subdivisions.etf")
  end

  @doc false
  @spec territory_subdivision_containment() :: %{atom() => [atom()]}
  def territory_subdivision_containment do
    load_supplemental("territory_subdivision_containment.etf")
  end

  @doc false
  @spec territories() :: %{atom() => map()}
  def territories do
    load_supplemental("territories.etf")
  end

  @doc false
  @spec territory_codes() :: %{atom() => map()}
  def territory_codes do
    load_supplemental("territory_codes.etf")
  end

  @doc false
  @spec measurement_systems() :: %{systems: map(), aliases: map()}
  def measurement_systems do
    load_supplemental("measurement_systems.etf")
  end

  @doc false
  @spec measurement_data() :: %{
          measurement_system: map(),
          measurement_system_temperature: map(),
          paper_size: map()
        }
  def measurement_data do
    load_supplemental("measurement_data.etf")
  end

  # ── Derived supplemental data ──────────────────────────────────

  # Returns a sorted list of locale identifier atoms for which
  # plural rules of the given type are defined.
  #
  # ### Arguments
  #
  # * `type` is either `:cardinal` or `:ordinal`.
  #
  # ### Returns
  #
  # * A sorted list of locale identifier atoms.
  #
  @doc false
  @spec plural_rules_locales(:cardinal | :ordinal) :: [atom()]
  def plural_rules_locales(type) when type in [:cardinal, :ordinal] do
    type
    |> plural_rules()
    |> Map.keys()
    |> Enum.sort()
  end

  @doc false
  # Loads every supplemental and validity file this module reads, at start
  # (`Localize.Supervisor`), so that no call loads one later.
  @spec warm() :: :ok
  def warm do
    Enum.each(@supplemental_files, &load_supplemental/1)
    Enum.each(@validity_files, &validity/1)
    :ok
  end
end
