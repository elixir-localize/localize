defmodule Localize.Locale.LocaleDisplay.T do
  @moduledoc false

  alias Localize.Language.Names
  alias Localize.Utils.Helpers

  import Localize.Locale.LocaleDisplay,
    only: [get_display_preference: 2, join_field_values: 2, replace_nested_brackets: 2]

  # # display_name/4
  #
  # Returns a display name for the Transform extension (T).
  #
  # ### Arguments
  #
  # * `transform` is the transform extension struct or map.
  #
  # * `locale_id` is a locale identifier atom.
  #
  # * `display_names` is the display names data map.
  #
  # * `options` is a keyword list of options.
  #
  # ### Returns
  #
  # * A formatted display string, or `[]` if empty.
  #
  def display_name(transform, locale_id, display_names, options) do
    prefer = Keyword.get(options, :prefer, :standard)
    language_display = Keyword.get(options, :language_display, :standard)

    # Get T extension fields, excluding h0 (handled specially)
    fields = get_fields(transform)

    for {_key, field} <- fields, !is_nil(value = get_field(transform, field)) do
      format_key_value(
        field,
        value,
        transform,
        locale_id,
        display_names,
        prefer,
        language_display
      )
    end
    |> join_field_values(display_names)
  end

  defp get_fields(%Localize.LanguageTag.T{}) do
    Localize.Validity.T.field_mapping() |> Map.delete("h0") |> Enum.sort()
  end

  defp get_fields(map) when is_map(map) do
    Localize.Validity.T.field_mapping()
    |> Map.delete("h0")
    |> Enum.filter(fn {key, _field} -> Map.has_key?(map, key) end)
    |> Enum.sort()
  end

  # As in `Localize.Locale.LocaleDisplay.U`: a `:transform` that is neither a
  # `Localize.LanguageTag.T` nor the plain map a parsed tag carries names no
  # field, so none is displayed rather than raising.
  defp get_fields(_no_fields) do
    []
  end

  defp get_field(%Localize.LanguageTag.T{} = struct, field) do
    Map.get(struct, field)
  end

  defp get_field(map, field) when is_map(map) do
    inverse = Localize.Validity.T.field_mapping()

    key =
      Enum.find_value(inverse, fn {k, v} ->
        if v == field do
          k
        end
      end)

    Map.get(map, key) || Map.get(map, to_string(field))
  end

  def format_key_value(
        field,
        value,
        transform,
        locale_id,
        display_names,
        prefer,
        language_display \\ :standard
      ) do
    canonical_value = canonicalize_value(field, value)

    if value_name = get_type(field, canonical_value, display_names) do
      replace_nested_brackets(value_name, display_names)
    else
      # CLDR 48.2: fall back to key identifier when translation is missing
      key_name = get_in(display_names, [:keys, field]) || bcp47_key_for(field)

      display_value(
        field,
        key_name,
        canonical_value,
        transform,
        locale_id,
        display_names,
        prefer,
        language_display
      )
    end
  end

  defp canonicalize_value(_field, value) when is_atom(value) do
    value
  end

  defp canonicalize_value(field, value) when is_binary(value) do
    # Try to convert to existing atom for type lookup
    _bcp47_key =
      Enum.find_value(Localize.Validity.T.field_mapping(), fn {k, v} ->
        if v == field do
          k
        end
      end)

    # T extension validity data is a flat list of valid values
    # (no canonical mappings like U extension). Just convert
    # hyphens to underscores and atomize for type key lookup.
    value
    |> String.replace("-", "_")
    |> then(&(Helpers.existing_atom(&1) || &1))
  end

  defp canonicalize_value(_field, value) do
    value
  end

  defp display_value(
         :language,
         _key_name,
         value,
         transform,
         locale_id,
         display_names,
         prefer,
         language_display
       ) do
    h0 = get_field(transform, :h0)

    key_name =
      if h0 == :hybrid do
        get_in(display_names, [:types, :h0, :hybrid])
      else
        nil
      end

    # CLDR 48.2: fall back to key identifier when translation is missing
    key_name = key_name || get_in(display_names, [:keys, :t]) || "t"

    # CLDR 48.2: Flatten the T language — do not use localePattern.
    # Instead, get the language name and append subtag display names
    # directly as a flat list.
    value_parts =
      flatten_t_language(value, locale_id, display_names, prefer, language_display)

    value_name =
      value_parts
      |> join_field_values(display_names)
      |> :erlang.iolist_to_binary()
      |> replace_nested_brackets(display_names)

    display_pattern = get_in(display_names, [:locale_display_pattern, :locale_key_type_pattern])
    Localize.Substitution.substitute([key_name, value_name], display_pattern)
  end

  defp display_value(
         _key,
         nil,
         value,
         _transform,
         _locale_id,
         display_names,
         _prefer,
         _language_display
       )
       when is_binary(value) do
    replace_nested_brackets(value, display_names)
  end

  defp display_value(
         _key,
         nil,
         value,
         _transform,
         _locale_id,
         display_names,
         _prefer,
         _language_display
       )
       when is_atom(value) do
    value |> to_string() |> replace_nested_brackets(display_names)
  end

  defp display_value(
         key,
         key_name,
         value,
         transform,
         locale_id,
         display_names,
         prefer,
         _language_display
       ) do
    value_name =
      key
      |> get_special(key_name, value, transform, locale_id, display_names)
      |> Kernel.||(value)
      |> get_display_preference(prefer)
      |> :erlang.iolist_to_binary()
      |> replace_nested_brackets(display_names)

    display_pattern = get_in(display_names, [:locale_display_pattern, :locale_key_type_pattern])
    Localize.Substitution.substitute([key_name, value_name], display_pattern)
  end

  # Flatten a T language tag into a list of display name parts:
  # [language_name, script_name, region_name, variant1, variant2, ...]
  # CLDR 48.2: Do not use localePattern; append subtag display names directly.
  # Use longest locale name match (e.g., "fr-CA" → "Canadian French"),
  # then only include subtags NOT consumed by the match. The tlang is a tag
  # made by `Localize.LanguageTag.new/1`, so its subtags are read as they
  # were asked for, not maximized: `fr-CA` names no script.
  # CLDR 48.2 T-extension display: dialect vs standard mode plus
  # consumed/unconsumed branching for each of script, territory, variants.
  defp flatten_t_language(
         %Localize.LanguageTag{} = tag,
         _locale_id,
         display_names,
         prefer,
         language_display
       ) do
    {_language, script, territory, variants} = t_language_subtags(tag)
    {language_name, consumed} = t_language_name(language_display, tag, display_names, prefer)

    subtags =
      [
        subtag_name(:script, script, consumed, display_names, prefer),
        subtag_name(:territory, territory, consumed, display_names, prefer)
      ]
      |> Enum.reject(&is_nil/1)

    variant_names =
      Enum.map(variants, fn variant ->
        get_display_preference(get_in(display_names, [:language_variants, variant]), prefer) ||
          variant
      end)

    [language_name | subtags ++ variant_names]
  end

  defp flatten_t_language(value, _locale_id, display_names, prefer, _language_display)
       when is_atom(value) do
    [language_name(display_names, {value, nil, nil}, prefer) || to_string(value)]
  end

  # In dialect mode the longest language match ("fr-CA" → "Canadian French")
  # consumes the subtags it names; in standard mode the language alone is
  # named and every subtag shown.
  defp t_language_name(:dialect, tag, display_names, prefer) do
    find_longest_language_match(tag, display_names, prefer)
  end

  defp t_language_name(_language_display, tag, display_names, prefer) do
    {language, _script, _territory, _variants} = t_language_subtags(tag)
    {language_name(display_names, {language, nil, nil}, prefer) || to_string(language), []}
  end

  defp subtag_name(_field, nil, _consumed, _display_names, _prefer) do
    nil
  end

  defp subtag_name(field, subtag, consumed, display_names, prefer) do
    if field in consumed do
      nil
    else
      get_display_preference(get_in(display_names, [field, subtag]), prefer) ||
        to_string(subtag)
    end
  end

  # The longest of the tlang's language, script and region that has a
  # display name, found by its subtags: "fr-CA" is "Canadian French".
  defp find_longest_language_match(tag, display_names, prefer) do
    {language, script, territory, _variants} = t_language_subtags(tag)

    candidates =
      [
        if script && territory do
          {{language, script, territory}, [:script, :territory]}
        end,
        if territory do
          {{language, nil, territory}, [:territory]}
        end,
        if script do
          {{language, script, nil}, [:script]}
        end,
        {{language, nil, nil}, []}
      ]
      |> Enum.reject(&is_nil/1)

    Enum.find_value(candidates, {to_string(language), []}, fn {subtags, consumed} ->
      case language_name(display_names, subtags, prefer) do
        nil -> nil
        name -> {name, consumed}
      end
    end)
  end

  # The tlang's subtags as they were asked for.
  defp t_language_subtags(tag) do
    case Localize.LanguageTag.requested_subtags(tag) do
      {:ok, subtags} -> subtags
      {:error, _exception} -> {tag.language, nil, nil, []}
    end
  end

  defp language_name(display_names, {language, script, territory}, prefer) do
    key = Names.key(language, script, territory)

    names = Map.get(display_names, :language_by_subtags, {%{}, %{}})

    case Names.fetch(names, key) do
      {:ok, forms} -> get_display_preference(forms, prefer)
      :error -> nil
    end
  end

  defp get_special(:x0, _key_name, values, _transform, _locale_id, display_names)
       when is_list(values) do
    join_field_values(values, display_names)
  end

  defp get_special(:x0, _key_name, value, _transform, _locale_id, _display_names) do
    value
  end

  defp get_special(_key, key_name, value, _transform, _locale_id, display_names) do
    get_in(display_names, [:types, key_name, value])
  end

  defp get_type(field, [value], display_names) do
    get_in(display_names, [:types, field, value])
  end

  defp get_type(field, value, display_names) do
    get_in(display_names, [:types, field, value])
  end

  # CLDR 48.2: when key translation is missing, fall back to the
  # BCP47 key identifier string.
  defp bcp47_key_for(field) do
    mapping = Localize.Validity.T.field_mapping()

    Enum.find_value(mapping, to_string(field), fn {key, f} ->
      if f == field do
        key
      end
    end)
  end
end
