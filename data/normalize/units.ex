defmodule Localize.Data.Normalize.Units do
  @moduledoc false

  alias Localize.Utils.Map, as: LMap

  @unit_types ["short", "long", "narrow"]

  # Grammatical cases that appear as "<case>-count-<plural>" unit
  # pattern keys in the CLDR source data. Nominative patterns arrive
  # as "unit_pattern_count_<plural>" and are handled separately.
  @grammatical_cases %{
    "ablative" => :ablative,
    "accusative" => :accusative,
    "dative" => :dative,
    "elative" => :elative,
    "ergative" => :ergative,
    "genitive" => :genitive,
    "illative" => :illative,
    "instrumental" => :instrumental,
    "locative" => :locative,
    "oblique" => :oblique,
    "partitive" => :partitive,
    "prepositional" => :prepositional,
    "sociative" => :sociative,
    "terminative" => :terminative,
    "translative" => :translative,
    "vocative" => :vocative
  }

  def normalize(content, locale) do
    normalize_units(content, locale, units_for_locale(locale))
  end

  # Normalizes an already-decoded cldr-units-full JSON document, so the
  # transformation can be exercised without the CLDR sources on disk.
  @doc false
  def normalize_units(content, locale, units_json) do
    units =
      units_json
      |> get_in(["main", locale, "units"])
      |> LMap.underscore_keys()

    normalized_units =
      units
      |> Enum.filter(fn {k, _v} -> k in @unit_types end)
      |> Map.new()
      |> process_unit_types(@unit_types)
      |> Enum.map(fn {style, units_data} -> {style, group_units(units_data)} end)
      |> Map.new()
      |> deep_atomize_unit_keys()

    Map.put(content, "units", normalized_units)
  end

  defp process_unit_types(%{} = content, unit_types) do
    Enum.reduce(unit_types, content, &process_unit_type(&1, &2))
  end

  defp process_unit_type(type, %{} = content) do
    updated_format =
      get_in(content, [type])
      |> Enum.map(&process_formats/1)
      |> LMap.merge_map_list()

    put_in(content, [type], updated_format)
  end

  defp process_formats({unit, formats}) do
    parsed_formats =
      Enum.map(formats, fn
        {"unit_pattern_count_" <> count, template} ->
          {:nominative, {count, Localize.Substitution.parse(template)}}

        {"display_name", display_name} ->
          {"display_name", display_name}

        {"gender", gender} ->
          {"gender", gender}

        {"compound_unit_pattern1" <> rest, template} ->
          {"compound_unit_pattern", compound_unit(rest, template)}

        {type, template} ->
          case grammatical_case_count(type) do
            {grammatical_case, count} ->
              {grammatical_case, {count, Localize.Substitution.parse(template)}}

            nil ->
              {type, Localize.Substitution.parse(template)}
          end
      end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.map(fn
        {k, v} when is_atom(k) ->
          {k, Map.new(v)}

        {k, [v]} ->
          {k, v}

        {k, v} when is_list(v) ->
          {k, map_nested_compounds(v)}
      end)
      |> Map.new()

    %{unit => parsed_formats}
  end

  # Splits a "<case>_count_<plural>" format key into its grammatical
  # case atom and plural category, or returns nil for keys that are
  # not case-keyed unit patterns.
  defp grammatical_case_count(key) do
    case String.split(key, "_count_", parts: 2) do
      [case_name, count] -> named_case_count(case_name, count)
      _not_a_case_key -> nil
    end
  end

  defp named_case_count(case_name, count) do
    case Map.fetch(@grammatical_cases, case_name) do
      {:ok, grammatical_case} -> {grammatical_case, count}
      :error -> nil
    end
  end

  def compound_unit("_" <> rest, template) do
    compound_unit(rest, template)
  end

  def compound_unit("", template) do
    {:nominative, template}
  end

  def compound_unit("count_" <> rest, template) do
    case String.split(rest, "_", parts: 2) do
      [count] -> {count, template}
      [count, rest] -> {count, compound_unit(rest, template)}
    end
  end

  def compound_unit("case_" <> grammatical_case, template) do
    {grammatical_case, template}
  end

  def compound_unit("gender_" <> rest, template) do
    [gender, rest] = String.split(rest, "_", parts: 2)
    {gender, compound_unit(rest, template)}
  end

  def map_nested_compounds(list, acc \\ Map.new())

  def map_nested_compounds([], acc) do
    acc
  end

  def map_nested_compounds(value, %{} = _acc) when is_binary(value) do
    Localize.Substitution.parse(value)
  end

  def map_nested_compounds({key, value}, acc) do
    Map.put(acc, key, map_nested_compounds(value))
  end

  def map_nested_compounds([{key, value} | rest], acc) do
    mapped_value = map_nested_compounds(value)
    acc = Map.update(acc, key, mapped_value, &merge_compound_values(&1, mapped_value))
    map_nested_compounds(rest, acc)
  end

  # Merges two values arriving under the same compound pattern key.
  # Maps merge recursively, and a bare pattern colliding with a map
  # of variants becomes that map's :nominative entry, so the result
  # does not depend on the order entries arrive in. The previous
  # shallow merge silently dropped case entries in gender-nested
  # compounds, with the surviving subset determined by map iteration
  # order (which differs across OTP releases).
  defp merge_compound_values(%{} = current, %{} = incoming) do
    Map.merge(current, incoming, fn _key, left, right ->
      merge_compound_values(left, right)
    end)
  end

  defp merge_compound_values(%{} = current, incoming) do
    Map.put_new(current, :nominative, incoming)
  end

  defp merge_compound_values(current, %{} = incoming) do
    Map.put_new(incoming, :nominative, current)
  end

  defp merge_compound_values(_current, incoming) do
    incoming
  end

  defp units_for_locale(locale) do
    path = units_locale_path(locale)

    if File.exists?(path) do
      path |> File.read!() |> :json.decode()
    else
      %{}
    end
  end

  defp units_locale_path(locale) do
    Localize.Data.locale_source_path(locale, "cldr-units-full", "units.json")
  end

  defp group_units(units) do
    units
    |> Enum.map(fn {k, v} ->
      [group | key] =
        cond do
          String.starts_with?(k, "10p") -> [k | []]
          String.starts_with?(k, "1024p") -> [k | []]
          true -> String.split(k, "_", parts: 2)
        end

      if key == [] do
        {"compound", group, v}
      else
        [key] = key
        {group, key, v}
      end
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.group_by(
      fn {group, _key, _value} -> group end,
      fn {_group, key, value} -> {key, atomize_gender(value)} end
    )
    |> Enum.map(fn {k, v} -> {k, Map.new(v)} end)
    |> Map.new()
  end

  defp atomize_gender(map) when is_map(map) do
    map
    |> Enum.map(&atomize_gender/1)
    |> Map.new()
  end

  defp atomize_gender({"gender" = key, [gender]}) do
    {key, gender}
  end

  defp atomize_gender({"gender" = key, gender}) do
    {key, gender}
  end

  defp atomize_gender(other) do
    other
  end

  defp deep_atomize_unit_keys(map) when is_map(map) do
    Enum.map(map, fn {k, v} ->
      key =
        if is_binary(k) do
          String.to_atom(k)
        else
          k
        end

      {key, deep_atomize_unit_keys(v)}
    end)
    |> Map.new()
  end

  defp deep_atomize_unit_keys(list) when is_list(list) do
    list
  end

  defp deep_atomize_unit_keys(other) do
    other
  end
end
