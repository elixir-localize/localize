defmodule Localize.Unit.Preference do
  @moduledoc """
  Returns the preferred units for a given unit, territory, and usage.

  In many cultures, the common unit of measure for some unit categories
  varies based upon the usage. For example, when describing length in
  the US, the units vary by context:

  * road distance — miles for larger distances, feet for smaller
  * person height — feet and inches
  * snowfall — inches

  This module provides functions to look up CLDR preference data for
  different use cases in different territories.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.Unit
  alias Localize.Unit.{BaseUnit, Conversion, Data, Parser}
  alias Localize.Unit.Conversion.Exact

  # A preference's threshold is its `geq` in the preference's first unit,
  # converted exactly to base units; `nil` when it has none or it is zero,
  # where the size cascade applies. Its first unit's conversion is kept for
  # the size cascade, so both comparisons are exact.
  @unit_preferences (
                      first_unit_linear = fn unit_name ->
                        primary = unit_name |> String.split("-and-") |> hd()

                        case Parser.parse(primary) do
                          {:ok, parsed} ->
                            case Exact.linear(parsed) do
                              {:ok, linear} -> linear
                              _not_linear -> nil
                            end

                          _not_a_unit ->
                            nil
                        end
                      end

                      geq_to_base = fn linear, geq_string ->
                        parsed =
                          if is_binary(geq_string) and not is_nil(linear) do
                            Decimal.parse(geq_string)
                          else
                            :error
                          end

                        case parsed do
                          {geq_value, ""} ->
                            case Exact.from_number(geq_value) do
                              {:ok, {0, _denominator}} ->
                                nil

                              {:ok, {_numerator, _} = geq} ->
                                Conversion.to_base(geq, linear, :offset)

                              _not_finite ->
                                nil
                            end

                          _no_threshold ->
                            nil
                        end
                      end

                      Data.unit_preferences()
                      |> Enum.group_by(& &1.category)
                      |> Map.new(fn {category, entries} ->
                        by_usage =
                          entries
                          |> Enum.group_by(& &1.usage)
                          |> Map.new(fn {usage, usage_entries} ->
                            prefs =
                              usage_entries
                              |> Enum.flat_map(fn entry ->
                                Enum.map(entry.preferences, fn p ->
                                  linear = first_unit_linear.(p.unit)

                                  %{
                                    unit: p.unit,
                                    geq: geq_to_base.(linear, p[:geq]),
                                    first_unit: linear,
                                    regions: String.split(p.regions, " ", trim: true),
                                    skeleton: p[:skeleton] || ""
                                  }
                                end)
                              end)

                            {usage, prefs}
                          end)

                        {category, by_usage}
                      end)
                    )

  # The CLDR units that the BCP-47 `mu` values name. The three values are
  # the `type` names of key `mu` in CLDR's `common/bcp47/measure.xml`, and
  # a BCP-47 key value is at most eight characters, so Fahrenheit is
  # `fahrenhe` there and has to be named in full here (TR35, "Measurement
  # Unit Preference Override"). CLDR gives no machine-readable link between
  # the two — its `alias` attribute names a measurement *system*, not a
  # unit — so the mapping is written out, as `-u-ms`'s `uksystem` is in
  # `Localize.Data.Normalize.LocaleDisplayNames`. The validity data rejects
  # any other value, so a value CLDR adds later overrides nothing until it
  # is added here.
  @measurement_units %{
    celsius: :celsius,
    fahrenhe: :fahrenheit,
    kelvin: :kelvin
  }

  # Intern an atom for every usage the preference data defines. The data is
  # keyed by usage *string*, so nothing else creates these atoms, and
  # `normalize_usage/1` would then fail `String.to_existing_atom/1` for a
  # perfectly valid usage and silently fall back to `:default` — CLDR's
  # `fluid` usage returned cubic inches for `en-GB` instead of imperial
  # gallons. `String.to_atom/1` is safe here: it runs at compile time over
  # a closed set from CLDR data, never over caller input.
  @known_usages @unit_preferences
                |> Enum.flat_map(fn {_category, by_usage} -> Map.keys(by_usage) end)
                |> Enum.uniq()
                |> Enum.map(&(&1 |> String.replace("-", "_") |> String.to_atom()))
                |> Enum.sort()

  @doc """
  Returns the preferred units for a given unit, territory, and usage.

  The unit's value is converted to the base unit for its category and
  compared against the `geq` (greater-than-or-equal) thresholds in the
  preference data to select the appropriate unit set.

  ### Arguments

  * `unit` is a `t:Localize.Unit.t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:usage` is the unit usage context as an atom (e.g., `:person_height`,
    `:road`). The default is `:default`.

  * `:territory` is a territory code atom (e.g., `:US`, `:GB`). The
    default is derived from the current locale.

  * `:locale` is a locale identifier. Its territory is used when
    `:territory` is not given, and its `u` extension keywords are honoured
    in TR35's order `mu > ms > rg > territory`: `-u-mu` names the unit
    outright, `-u-ms` a measurement system and `-u-rg` a region to take
    preferences from. CLDR supports `-u-mu` for temperature only, and its
    three values are `celsius`, `kelvin` and `fahrenhe` — BCP-47 caps a
    key's value at eight characters, so Fahrenheit is spelled `fahrenhe`.
    A `-u-mu` unit that is not convertible from the unit given is ignored.

  * `:scope` is `:small` or `nil`. Forward-compatible placeholder for
    CLDR's planned scope-keyed preferences (small-quantity contexts);
    accepted but currently has no effect because no `<unitPreference>`
    in the shipped CLDR data carries a `scope` attribute. Same shape
    as `Cldr.Unit.Preference.preferred_units/3`.

  * `:alt` is `:informal` or `nil`. Forward-compatible placeholder for
    CLDR's planned alt-keyed preferences (informal-context units);
    accepted but currently has no effect because no `<unitPreference>`
    in the shipped CLDR data carries an `alt` attribute.

  ### Returns

  * `{:ok, units, options}` where `units` is a list of unit name atoms
    and `options` is a keyword list of formatting hints (e.g.,
    `[round_nearest: 1]`).

  * `{:error, exception}` if preferences cannot be resolved.

  ### Examples

      iex> meter = Localize.Unit.new!(1, "meter")
      iex> {:ok, units, _opts} = Localize.Unit.Preference.preferred_units(meter, usage: :person, territory: :US)
      iex> units
      [:inch]

      iex> many_meters = Localize.Unit.new!(10_000, "meter")
      iex> {:ok, units, _opts} = Localize.Unit.Preference.preferred_units(many_meters, usage: :road, territory: :US)
      iex> units
      [:mile]

      iex> warm = Localize.Unit.new!(20, "celsius")
      iex> {:ok, units, _opts} = Localize.Unit.Preference.preferred_units(warm, locale: "de-u-mu-fahrenhe")
      iex> units
      [:fahrenheit]

  """
  @spec preferred_units(Unit.t(), Keyword.t()) ::
          {:ok, [atom()], Keyword.t()} | {:error, Exception.t()}
  def preferred_units(unit, options \\ [])

  def preferred_units(%Unit{} = unit, options) when is_keyword_list(options) do
    # TR35 orders the sources `mu > ms > rg > (likely) region`, and leaves a
    # unit with no preferences at all in its base units. `-u-ms` and `-u-rg`
    # are folded into the territory, so the three that remain are ordered
    # here: each returns `nil` when it has nothing to say, so the next one
    # is asked.
    measurement_unit_override(options, unit) ||
      locale_preference(unit, options) ||
      base_units(unit)
  end

  def preferred_units(_unit, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def preferred_units(unit, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(unit, "a Localize.Unit")}
  end

  defp locale_preference(%Unit{} = unit, options) do
    with category when not is_nil(category) <- unit_category(unit),
         {:ok, base_value} <- base_unit_value(unit),
         {:ok, territory_chain} <-
           Localize.Territory.territory_chain(resolve_territory(options)) do
      usage_chain = build_usage_chain(resolve_usage(options, unit))
      find_preference(category, usage_chain, territory_chain, base_value)
    end
  end

  # The base unit of a unit named as CLDR names it.
  defp parsed_base_unit(name) do
    with {:ok, parsed} <- Parser.parse(name) do
      BaseUnit.base_unit(parsed)
    end
  end

  # The unit expressed in its base units — `kilocandela` is `candela`,
  # `candela-per-cubic-foot` is `candela-per-cubic-meter`.
  defp base_units(%Unit{name: name}) do
    case parsed_base_unit(name) do
      {:ok, base} ->
        {:ok, [unit_name(base)], []}

      {:error, _no_base_unit} ->
        {:error,
         Localize.InvalidValueError.exception(
           value: name,
           expected: "a unit with a known category or resolvable base units"
         )}
    end
  end

  # A simple base unit — `candela`, `meter` — has an interned atom, and
  # returning it keeps the shape callers expect. A *compound* base unit is
  # derived from whatever the caller asked for, so the set is unbounded and
  # `String.to_atom/1` would be an atom-table exhaustion vector; those come
  # back as the CLDR identifier string instead.
  defp unit_name(base) do
    base
    |> String.replace("-", "_")
    |> Localize.Utils.Helpers.existing_atom()
    |> Kernel.||(base)
  end

  @doc """
  Returns the unit usages CLDR defines preferences for.

  A usage names the context a quantity is being measured in — `:person_height`
  and `:road` are both lengths, but a locale prefers different units for them.

  ### Returns

  * A sorted list of usage atoms.

  ### Examples

      iex> usages = Localize.Unit.Preference.known_usages()
      iex> :fluid in usages
      true

      iex> :person_height in Localize.Unit.Preference.known_usages()
      true

  """
  @spec known_usages() :: [atom(), ...]
  def known_usages do
    @known_usages
  end

  # Whether CLDR has preferences for the usage, or for one it is a kind of
  # (`person` for `person-height`), among units of this unit's category.
  # `preferred_units/2` takes the default preferences where it has none.
  @doc false
  @spec usage_for_unit?(Unit.t(), term()) :: boolean()
  def usage_for_unit?(%Unit{} = unit, usage) do
    usage = normalize_usage(usage)
    by_usage = Map.get(@unit_preferences, unit_category(unit), %{})

    usage in [:default | @known_usages] and
      Enum.any?(build_usage_chain(usage), &defined_usage?(by_usage, &1, usage))
  end

  defp defined_usage?(_by_usage, :default, usage) do
    usage == :default
  end

  defp defined_usage?(by_usage, candidate, _usage) do
    Map.has_key?(by_usage, usage_string(candidate))
  end

  # Usage may be supplied via the options keyword list (atom or string) or
  # carried on the struct's `:usage` field (set at `Localize.Unit.new/3` time
  # as a CLDR-style hyphenated string, e.g. `"person-height"`). Options win;
  # the struct field is the fallback; `:default` covers the no-info case.
  defp resolve_usage(options, %Unit{usage: struct_usage}) do
    case Keyword.get(options, :usage) do
      nil -> normalize_usage(struct_usage) || :default
      explicit -> normalize_usage(explicit) || :default
    end
  end

  defp normalize_usage(nil) do
    nil
  end

  defp normalize_usage(usage) when is_atom(usage) do
    usage
  end

  # `@known_usages` interns every valid CLDR usage, so an unknown string
  # must not create a new atom — `:usage` may carry user input and
  # unbounded `String.to_atom/1` is an atom-table exhaustion vector.
  # Unknown usages resolve to `nil` and the caller falls back to `:default`
  # per TR35.
  defp normalize_usage(usage) when is_binary(usage) do
    usage
    |> String.replace("-", "_")
    |> Localize.Utils.Helpers.existing_atom()
  end

  defp normalize_usage(_usage) do
    nil
  end

  @doc """
  Same as `preferred_units/2` but raises on error.

  ### Arguments

  * `unit` is a `t:Localize.Unit.t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  See `preferred_units/2` for the supported options.

  ### Returns

  * A list of unit name atoms.

  ### Examples

      iex> meter = Localize.Unit.new!(1, "meter")
      iex> Localize.Unit.Preference.preferred_units!(meter, usage: :person, territory: :US)
      [:inch]

      iex> many_meters = Localize.Unit.new!(10_000, "meter")
      iex> Localize.Unit.Preference.preferred_units!(many_meters, usage: :road, territory: :US)
      [:mile]

  """
  @spec preferred_units!(Unit.t(), Keyword.t()) :: [atom()] | no_return()
  def preferred_units!(unit, options \\ []) do
    case preferred_units(unit, options) do
      {:ok, units, _opts} -> units
      {:error, exception} -> raise exception
    end
  end

  # ── Category resolution ─────────────────────────────────────

  # The unit's CLDR quantity, or `nil` when it has none. A unit outside
  # every quantity — `candela-per-byte` — is not an error: it simply has no
  # preferences, and the caller falls back to base units.
  defp unit_category(%Unit{name: name}) do
    case parsed_base_unit(name) do
      {:ok, base} -> quantity_of(name, base)
      {:error, _unparseable} -> nil
    end
  end

  # The original unit name first, which handles compound units like
  # `cubic-meter-per-meter` → `consumption`, then the base unit.
  defp quantity_of(name, base) do
    btq = Data.base_unit_to_quantity()
    Map.get(btq, name) || Map.get(btq, base)
  end

  # ── Base unit value ─────────────────────────────────────────

  defp base_unit_value(%Unit{value: nil}) do
    {:ok, {0, 1}}
  end

  # The magnitude of the quantity in base units, exactly. TR35: "If the input
  # measure is NaN, let V be infinity", and an infinity is past every
  # threshold.
  defp base_unit_value(%Unit{value: value, parsed: parsed}) do
    with {:ok, quantity} <- Conversion.quantity(value, parsed) do
      {:ok, magnitude(quantity)}
    end
  end

  defp magnitude({numerator, denominator}) do
    {abs(numerator), denominator}
  end

  defp magnitude(_non_finite) do
    :infinity
  end

  # ── Territory resolution ────────────────────────────────────

  defp resolve_territory(options) do
    case Keyword.get(options, :territory) do
      nil ->
        locale = Keyword.get(options, :locale, Localize.get_locale())

        # TR35 orders the overrides `mu > ms > rg > (likely) region`. `rg`
        # is already folded into the locale's territory, so `ms` is applied
        # over the top of it: a measurement system stands for the
        # preferences of a territory that uses it.
        measurement_system_territory(locale) || territory_from(locale)

      territory ->
        territory
    end
  end

  defp territory_from(locale) do
    case Localize.Territory.territory_from_locale(locale) do
      {:ok, territory} -> territory
      _no_territory -> :US
    end
  end

  # `-u-ms` names a measurement system, and preferences are keyed by
  # territory, so each system is represented by a territory that uses it.
  # `001` is CLDR's own fallback and is metric throughout.
  defp measurement_system_territory(locale) do
    case measurement_system(locale) do
      :metric -> :"001"
      :ussystem -> :US
      :imperial -> :GB
      :uksystem -> :GB
      _none_or_unknown -> nil
    end
  end

  defp measurement_system(locale) do
    case Localize.validate_locale(locale) do
      {:ok, %{locale: %{ms: ms}}} -> ms
      _no_measurement_system -> nil
    end
  end

  # `-u-mu` overrides the unit itself, above every other preference. CLDR
  # supports it for temperature only, and TR35 says an override that is not
  # convertible from the input unit is ignored — `de-u-mu-celsius` asking
  # for a length still gets centimetres.
  defp measurement_unit_override(options, %Unit{} = unit) do
    case locale_measurement_unit(Keyword.get(options, :locale)) do
      {:ok, override} -> convertible_override(unit, override)
      :none -> nil
    end
  end

  # `:none` where no locale was given, the locale does not validate, or it
  # carries no `-u-mu`. A locale with no `-u-` extension at all carries no
  # `:mu` key, which the last clause answers for.
  defp locale_measurement_unit(nil) do
    :none
  end

  defp locale_measurement_unit(locale) do
    case Localize.validate_locale(locale) do
      {:ok, %{locale: %{mu: mu}}} -> named_measurement_unit(mu)
      _no_measurement_unit -> :none
    end
  end

  defp named_measurement_unit(mu) do
    case Map.fetch(@measurement_units, mu) do
      {:ok, unit} -> {:ok, unit}
      :error -> :none
    end
  end

  defp convertible_override(unit, override) do
    if convertible_from?(unit, override) do
      {:ok, [override], []}
    else
      nil
    end
  end

  defp convertible_from?(%Unit{name: name}, target) do
    target_name = target |> Atom.to_string() |> String.replace("_", "-")

    Localize.Unit.Conversion.convertible?(name, target_name)
  end

  # ── Usage chain ─────────────────────────────────────────────

  # Build a chain of usages to try, from most specific to least.
  # For example, :person_height → [:person_height, :person, :default].
  # A prefix that is not already an atom names no usage in the data, so it
  # is skipped rather than created from the caller's usage.
  defp build_usage_chain(:default) do
    [:default]
  end

  defp build_usage_chain(usage) when is_atom(usage) do
    parts = usage |> Atom.to_string() |> String.split("_")

    chain =
      parts
      |> Enum.scan(fn part, acc -> acc <> "_" <> part end)
      |> Enum.reverse()
      |> Enum.map(&Localize.Utils.Helpers.existing_atom/1)
      |> Enum.reject(&is_nil/1)

    chain ++ [:default]
  end

  # ── Preference lookup ───────────────────────────────────────

  # `nil` when no usage in the chain has preferences for this category in
  # any territory in the chain.
  defp find_preference(category, usage_chain, territory_chain, base_value) do
    Enum.find_value(usage_chain, fn usage ->
      find_for_usage(category, usage, territory_chain, base_value)
    end)
  end

  defp find_for_usage(category, usage, territory_chain, base_value) do
    case get_in(@unit_preferences, [category, usage_string(usage)]) do
      nil -> nil
      preferences -> find_for_territory(preferences, territory_chain, base_value)
    end
  end

  defp usage_string(usage) do
    usage
    |> Atom.to_string()
    |> String.replace("_", "-")
  end

  defp find_for_territory(preferences, territory_chain, base_value) do
    Enum.find_value(territory_chain, fn territory ->
      territory_str = Atom.to_string(territory)
      matching = Enum.filter(preferences, fn p -> territory_str in p.regions end)

      find_by_geq(matching, base_value)
    end)
  end

  defp find_by_geq([], _value) do
    nil
  end

  defp find_by_geq(preferences, base_value) do
    # Process preferences in order; the first whose threshold the value meets
    # wins, and with none the last (smallest) preference applies.
    case Enum.find(preferences, &meets_threshold?(&1, base_value)) do
      nil ->
        case List.last(preferences) do
          nil -> nil
          pref -> format_result(pref)
        end

      pref ->
        format_result(pref)
    end
  end

  # CLDR's `geq` is "greater than or equal", compared exactly in base units.
  # With no threshold the size cascade applies: the value is at least one of
  # the preference's first unit.
  defp meets_threshold?(%{geq: nil, first_unit: nil}, _quantity) do
    false
  end

  defp meets_threshold?(%{geq: nil, first_unit: %{factor: factor, offset: offset}}, quantity) do
    quantity
    |> Conversion.scaled(factor, offset)
    |> magnitude()
    |> at_least?({1, 1})
  end

  defp meets_threshold?(%{geq: geq}, quantity) do
    at_least?(quantity, geq)
  end

  defp at_least?(:infinity, _threshold) do
    true
  end

  defp at_least?(quantity, threshold) do
    Exact.compare(quantity, threshold) != :lt
  end

  defp format_result(pref) do
    units =
      pref.unit
      |> String.split("-and-")
      |> Enum.map(fn u -> u |> String.replace("-", "_") |> String.to_atom() end)

    skeleton = parse_skeleton(pref)
    {:ok, units, skeleton}
  end

  defp parse_skeleton(%{skeleton: skeleton}) when is_binary(skeleton) and skeleton != "" do
    skeleton
    |> String.split("/")
    |> Enum.flat_map(fn part ->
      case part do
        "1" -> [round_nearest: 1]
        "5" -> [round_nearest: 5]
        "10" -> [round_nearest: 10]
        "50" -> [round_nearest: 50]
        "100" -> [round_nearest: 100]
        _ -> []
      end
    end)
  end

  defp parse_skeleton(_) do
    []
  end
end
