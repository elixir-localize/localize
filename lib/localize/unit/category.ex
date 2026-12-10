defmodule Localize.Unit.Category do
  @moduledoc false

  # The categories of CLDR's units, worked out once at compile time: the
  # category `Localize.Unit.unit_category/1` gives each unit CLDR converts
  # or displays, and the unit type CLDR files its display data under
  # (`electric` for `volt`, whose category is `voltage`).
  #
  # The custom unit registry has no table while this module compiles, so
  # `unit_category/1` reads CLDR's data alone here.

  # The units CLDR converts and those it gives display names to, without
  # the unit type that prefixes their long identifiers
  # (`"consumption-mile-per-gallon"`).
  @type_by_unit Localize.Unit.Data.valid_unit_identifiers()
                |> Map.new(fn identifier ->
                  [type, unit] = String.split(identifier, "-", parts: 2)
                  {unit, type}
                end)

  @category_by_unit Localize.Unit.Data.conversions()
                    |> Map.keys()
                    |> Enum.concat(Map.keys(@type_by_unit))
                    |> Enum.uniq()
                    |> Enum.flat_map(fn unit ->
                      case Localize.Unit.unit_category(unit) do
                        {:ok, category} -> [{unit, category}]
                        {:error, _exception} -> []
                      end
                    end)
                    |> Map.new()

  @units_by_category @category_by_unit
                     |> Enum.group_by(fn {_unit, category} -> category end, fn {unit, _category} ->
                       unit
                     end)
                     |> Map.new(fn {category, units} -> {category, Enum.sort(units)} end)

  @categories Localize.Unit.Data.base_unit_to_quantity()
              |> Map.values()
              |> Enum.concat(Map.keys(@units_by_category))
              |> Enum.uniq()
              |> Enum.sort()

  @doc false
  # The category of a CLDR unit, or `nil` for a unit CLDR neither
  # converts nor displays.
  @spec category(String.t()) :: String.t() | nil
  def category(unit) do
    Map.get(@category_by_unit, unit)
  end

  @doc false
  # The unit type CLDR files a unit's display data under, or `nil`.
  @spec unit_type(String.t()) :: String.t() | nil
  def unit_type(unit) do
    Map.get(@type_by_unit, unit)
  end

  @doc false
  @spec units_by_category() :: %{String.t() => [String.t()]}
  def units_by_category do
    @units_by_category
  end

  @doc false
  @spec categories() :: [String.t()]
  def categories do
    @categories
  end
end
