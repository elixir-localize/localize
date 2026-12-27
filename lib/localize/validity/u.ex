defmodule Localize.Validity.U do
  @moduledoc false

  alias Localize.Validity.U.Fields

  # Map BCP47 string keys to their atom equivalents.
  # The struct fields use the original BCP47 key names.
  @field_mapping Fields.field_mapping()

  # The validity data is embedded at compile time, so an ETF
  # regeneration must trigger recompilation of this module.
  @external_resource Application.app_dir(:localize, "priv/localize/validity/validity_u.etf")
  @validity_data Localize.SupplementalData.validity(:u)
  @dont_process_keys ["vt", "rg", "sd", "dx", "kr"]
  @valid_keys Map.keys(@validity_data)
  @process_keys @valid_keys -- @dont_process_keys

  @region_subtag_filler "zzzz"

  @dont_atomize ["tz", "rg", "sd", "kr", "vt"]

  # For timezones a nil value means its an acceptable
  # time zone name but it needs to be resolved to its
  # canonical version. For example, camtr becomes cator
  @tz_values @validity_data["tz"]

  # CLDR's data names a script or `others` as "REORDER_CODE" alone (TR35 Key
  # And Type Definitions).
  @kr_valid_values @validity_data["kr"]
                   |> Map.delete("REORDER_CODE")
                   |> Map.put("others", "others")

  # The atom of every string the validity data holds for a key whose value
  # decodes to an atom, made here at compile time, so a decoded value is
  # looked up and no atom is made from a caller's text at runtime (rule 1).
  @value_atoms (for {key, values} <- @validity_data,
                    key in @process_keys,
                    key not in ["cu" | @dont_atomize],
                    string <- Localize.Validity.strings_in(values),
                    into: %{} do
                  {string, String.to_atom(string)}
                end)
               |> Map.merge(Map.new(Map.keys(@kr_valid_values), &{&1, String.to_atom(&1)}))
               |> Map.merge(
                 # A currency decodes upper case (`get_value/3`).
                 for string <- Localize.Validity.strings_in(@validity_data["cu"]),
                     upcased = String.upcase(string),
                     into: %{} do
                   {upcased, String.to_atom(upcased)}
                 end
               )

  # The text each value of a processed key is written as, keyed by the value
  # in the form `Localize.LanguageTag.U` holds it. Deprecated spellings
  # decode (see `get_value/3`) but are never written: `:islamic_civil` is
  # written "islamic-civil", not the deprecated "islamicc".
  @encodings (for {key, values} <- @validity_data, key in @process_keys, into: %{} do
                values
                |> Enum.map(fn
                  {_k, {:deprecated, _preferred}} -> []
                  {k, v} when is_list(v) -> Enum.map(v, fn tz -> {tz, k} end)
                  {k, nil} -> {String.to_atom(k), k}
                  {k, v} -> {String.to_atom(v), k}
                end)
                |> Elixir.List.flatten()
                |> Map.new()
                |> then(&{key, &1})
              end)

  @doc false
  def fields do
    Fields.fields()
  end

  def field_mapping do
    Fields.field_mapping()
  end

  @doc """
  Decodes and validates that a given value is valid
  for a given key.

  Returns both the canonical key
  and the canonical value or an error.

  """
  # Struct-field atom keys (`:ca`) are accepted alongside the BCP 47
  # string keys (`"ca"`) so consumers of `Localize.LanguageTag.U`
  # can decode with the same keys the struct uses.
  def decode(key, value) when is_atom(key) do
    decode(unmap(key), value)
  end

  def decode(key, value) when key in @dont_atomize do
    case valid(key, value) do
      {:ok, value} ->
        {:ok, {map(key), value}}

      {:error, _value} ->
        {:error, invalid_value_error(key, value)}
    end
  end

  def decode(key, value) do
    case valid(key, value) do
      {:ok, valid_value} ->
        decoded(key, valid_value)

      {:error, _value} ->
        {:error, invalid_value_error(key, value)}
    end
  end

  @doc """
  Encodes a key and value into the
  form required for a string version
  of a language tag.

  """

  def encode(key, value) when is_binary(key) do
    encode(map(key), value)
  end

  # Calendar names may be compound like
  # islamic-rgsa
  def encode(:ca = key, value) do
    unmapped_key = unmap(key)

    value =
      unmapped_key
      |> encode_key(value)
      |> String.replace("_", "-")

    {unmapped_key, value}
  end

  def encode(key, value) do
    unmapped_key = unmap(key)
    {unmapped_key, encode_key(unmapped_key, value)}
  end

  # Encode key functions take the form that is
  # in the language tag locale struct and encodes it
  # back to what is required in a textual form of
  # the locale.

  for {key, inverted_values} <- @encodings do
    defp encode_key(unquote(key), value) when value in unquote(Map.keys(inverted_values)) do
      unquote(Macro.escape(inverted_values))
      |> Map.fetch!(value)
    end
  end

  defp encode_key("cu", value) do
    value
    |> Atom.to_string()
    |> String.downcase()
  end

  # An `rg` region override is a 2-letter region suffixed with "zzzz"
  # (e.g. `:US` → "uszzzz"). A subdivision override (e.g. `:gbeng` for
  # GB-ENG) is emitted as-is — appending the filler would corrupt it into
  # an unresolvable value like "gbengzzzz".
  defp encode_key("rg", value) when is_atom(value) do
    encoded =
      value
      |> Atom.to_string()
      |> String.downcase()

    if String.length(encoded) == 2 do
      encoded <> @region_subtag_filler
    else
      encoded
    end
  end

  defp encode_key("rg", value) do
    value
  end

  defp encode_key("sd", value) do
    to_string(value)
  end

  # A `-u-vt-` value may name several codepoints, which arrive as a list.
  defp encode_key("vt", values) when is_list(values) do
    Enum.map_join(values, "-", &String.downcase/1)
  end

  defp encode_key("vt", value) do
    value
    |> String.downcase()
  end

  defp encode_key("kr", values) when is_list(values) do
    values
    |> Enum.map(&to_string/1)
    |> Enum.map_join("-", &String.downcase/1)
  end

  defp encode_key("dx", value) when is_atom(value) do
    value
    |> Atom.to_string()
    |> String.downcase()
  end

  defp encode_key("dx", values) when is_list(values) do
    values
    |> Enum.map(&to_string/1)
    |> Enum.map_join("-", &String.downcase/1)
  end

  @doc false
  # A value in the form `Localize.LanguageTag.U` holds it (`:primary` for
  # `-u-ks-level1`), checked for its key: its text, as `encode/2` writes it,
  # is decoded again, so `{:ok, value}` is the canonical value of text the
  # key's validity data accepts, and anything else is an
  # `InvalidSubtagError`. `encode/2` writes only values it knows, so a value
  # is checked here before a tag holding it is encoded.
  def validate_value(key, value) when is_atom(key) do
    unmapped_key = unmap(key)

    case encodable(unmapped_key, value) do
      {:ok, text} -> decoded_value(decode(unmapped_key, text))
      :error -> {:error, invalid_value_error(unmapped_key, value)}
    end
  end

  defp decoded_value({:ok, {_key, value}}) do
    {:ok, value}
  end

  defp decoded_value({:error, _exception} = error) do
    error
  end

  # The text `encode_key/2` writes for a value, where it can write it: the
  # subtags of a value of several, as the parser decodes them.
  defp encodable(key, value) do
    case @encodings do
      %{^key => %{^value => text}} -> {:ok, text}
      _not_a_known_value -> encodable_text(key, value)
    end
  end

  defp encodable_text(key, value)
       when key in ["cu", "rg", "dx"] and is_atom(value) and not is_nil(value) and
              not is_boolean(value) do
    {:ok, encode_key(key, value)}
  end

  defp encodable_text(key, value) when key in ["rg", "sd", "vt"] and is_binary(value) do
    {:ok, encode_key(key, value)}
  end

  defp encodable_text("sd", value) when is_atom(value) and not is_nil(value) do
    {:ok, encode_key("sd", value)}
  end

  defp encodable_text(key, [_ | _] = values) when key in ["vt", "kr", "dx"] do
    if Enum.all?(values, &(is_binary(&1) or (is_atom(&1) and not is_nil(&1)))) do
      {:ok, Enum.map(values, &String.downcase(to_string(&1)))}
    else
      :error
    end
  end

  defp encodable_text(_key, _value) do
    :error
  end

  # valid function check that the value provided
  # is acceptable for the given key.

  for {key, values} <- @validity_data, key in (@process_keys -- ["tz"]) do
    defp valid(unquote(key), value) when value in unquote(Map.keys(values)) do
      unquote(Macro.escape(values))
      |> get_value(unquote(key), value)
      |> maybe_get_list_head()
      |> wrap(:ok)
    end
  end

  # TR35 Annex C replaces a type alias by its type, "the matches are in the
  # `alias` attribute value": `en-u-ms-imperial` is `en-u-ms-uksystem`. A
  # type decodes to its alias, so an alias decodes to itself and encodes as
  # the type. A multi-subtag alias is stored underscored, as `ca` values
  # are read (`ethiopic-amete-alem`).
  for {key, values} <- @validity_data,
      key in (@process_keys -- ["tz"]),
      aliases =
        for(
          {_type, type_alias} <- values,
          alias_name <- List.wrap(type_alias),
          is_binary(alias_name),
          into: %{},
          do: {alias_name, type_alias |> List.wrap() |> hd()}
        ),
      aliases != %{} do
    defp valid(unquote(key), value) when is_map_key(unquote(Macro.escape(aliases)), value) do
      {:ok, Map.fetch!(unquote(Macro.escape(aliases)), value)}
    end
  end

  # Guarded on the value being a known id so that an unknown one falls through
  # to the error clause below rather than failing the `case`.
  defp valid("tz", value) when is_map_key(@tz_values, value) do
    case Map.fetch!(@tz_values, value) do
      # A deprecated timezone id carries its preferred replacement
      # directly; resolve through the replacement's alias list.
      {:deprecated, preferred} ->
        case Map.fetch(@tz_values, preferred) do
          {:ok, values} when is_list(values) -> {:ok, hd(values)}
          _ -> {:ok, preferred}
        end

      values when is_list(values) ->
        {:ok, hd(values)}
    end
  end

  # Calendar names may be compound like
  # islamic-rgsa
  defp valid("ca", values) when is_list(values) do
    valid("ca", Enum.join(values, "_"))
  end

  # The canonical BCP 47 spelling of compound calendar values is
  # hyphenated ("islamic-civil"); the validity data stores them
  # underscored. Accept the hyphenated form directly so decode/2
  # round-trips encode/2 output.
  defp valid("ca", value) when is_binary(value) do
    case String.replace(value, "-", "_") do
      ^value -> {:error, value}
      underscored -> valid("ca", underscored)
    end
  end

  # Codepoints?
  defp valid("vt", value) do
    {:ok, value}
  end

  defp valid("rg", <<value::binary-size(2), "#{@region_subtag_filler}">>) do
    case Localize.Validity.Territory.validate(value) do
      {:ok, territory, _status} -> {:ok, territory}
      other -> other
    end
  end

  defp valid("rg", value) do
    case Localize.Validity.Subdivision.validate(value) do
      {:ok, subdivision, _status} -> {:ok, rg_value(subdivision_replacement(subdivision))}
      other -> other
    end
  end

  defp valid("sd", value) do
    case Localize.Validity.Subdivision.validate(value) do
      {:ok, subdivision, _status} -> {:ok, sd_value(subdivision_replacement(subdivision))}
      other -> other
    end
  end

  # dx can be more than one script
  defp valid("dx", value) when is_binary(value) do
    case Localize.Validity.Script.validate(value) do
      {:ok, script, _status} -> {:ok, script}
      other -> other
    end
  end

  defp valid("dx" = key, values) when is_list(values) do
    values
    |> Enum.reduce_while({:ok, []}, fn value, {:ok, acc} ->
      case Localize.Validity.Script.validate(value) do
        {:ok, script, _status} -> {:cont, {:ok, [script | acc]}}
        {:error, _script} -> {:halt, {:error, invalid_value_error(key, value)}}
      end
    end)
    |> in_given_order()
  end

  defp valid("kr", value) when is_binary(value) do
    if Map.has_key?(@kr_valid_values, value) do
      {:ok, [Map.fetch!(@value_atoms, value)]}
    else
      case Localize.Validity.Script.validate(value) do
        {:ok, script, _status} -> {:ok, [script]}
        other -> other
      end
    end
  end

  defp valid("kr" = key, values) when is_list(values) do
    values
    |> Enum.reduce_while({:ok, []}, fn value, {:ok, acc} ->
      case valid("kr", value) do
        {:ok, [reorder_code]} -> {:cont, {:ok, [reorder_code | acc]}}
        {:error, _reorder_code} -> {:halt, {:error, invalid_value_error(key, value)}}
      end
    end)
    |> in_given_order()
  end

  defp valid(key, value) when key in @valid_keys do
    {:error, invalid_value_error(key, value)}
  end

  defp valid(key, _value) do
    {:error, invalid_key_error(key)}
  end

  # A list value (`dx`, `kr`) is validated by prepending each part, so it is
  # reversed once at the end to keep the order the tag gave.
  defp in_given_order({:ok, list}) do
    {:ok, Enum.reverse(list)}
  end

  defp in_given_order({:error, _reason} = error) do
    error
  end

  # TR35 Annex C replaces a subdivision alias in an `rg` or `sd` value by
  # its replacement, "where the replacement value is a two-letter region
  # code, also append zzzz": `en-u-rg-fi01` is `en-u-rg-axzzzz`. Of several
  # replacements the first is taken, as ICU takes it (`lud` is `lucl`).
  defp subdivision_replacement(subdivision) do
    aliases = Localize.SupplementalData.aliases()[:subdivision] || %{}

    case Map.get(aliases, Atom.to_string(subdivision)) do
      nil -> {:subdivision, subdivision}
      replacement -> replacement_value(replacement, subdivision)
    end
  end

  defp replacement_value([first | _rest], subdivision) do
    replacement_value(first, subdivision)
  end

  defp replacement_value(region, _subdivision) when is_atom(region) do
    {:region, region}
  end

  defp replacement_value(replacement, subdivision) when is_binary(replacement) do
    case Localize.Validity.Subdivision.validate(replacement) do
      {:ok, replacement_subdivision, _status} -> {:subdivision, replacement_subdivision}
      {:error, _replacement} -> {:subdivision, subdivision}
    end
  end

  # An `rg` value holds a region as its atom, which encodes with `zzzz`.
  defp rg_value({:region, region}) do
    region
  end

  defp rg_value({:subdivision, subdivision}) do
    subdivision
  end

  # An `sd` value is always a subdivision id; a region's is the region and
  # `zzzz`, which the validity data holds.
  defp sd_value({:subdivision, subdivision}) do
    subdivision
  end

  defp sd_value({:region, region}) do
    region_subdivision = String.downcase(Atom.to_string(region)) <> @region_subtag_filler

    case Localize.Validity.Subdivision.validate(region_subdivision) do
      {:ok, subdivision, _status} -> subdivision
      {:error, _code} -> region
    end
  end

  defp get_value(values_map, "cu", value) do
    case Map.get(values_map, value) do
      {:deprecated, preferred} -> String.upcase(preferred)
      nil -> String.upcase(value)
      other -> String.upcase(other)
    end
  end

  defp get_value(map, _key, value) do
    case Map.get(map, value) do
      {:deprecated, preferred} -> preferred
      nil -> value
      other -> other
    end
  end

  defp map(key) do
    Map.fetch!(@field_mapping, key)
  end

  defp unmap(key) when is_atom(key) do
    Atom.to_string(key)
  end

  defp wrap(term, atom) do
    {atom, term}
  end

  defp maybe_get_list_head([head | _rest]) do
    head
  end

  defp maybe_get_list_head(other) do
    other
  end

  # A valid value the validity data spells as text is its compiled atom; one
  # already an atom or a list (`dx`) is kept. Text with no atom here would
  # be a value the data does not hold, so it is an error, never a new atom.
  defp decoded(key, value) when is_map_key(@value_atoms, value) do
    {:ok, {map(key), Map.fetch!(@value_atoms, value)}}
  end

  defp decoded(key, value) when is_binary(value) do
    {:error, invalid_value_error(key, value)}
  end

  defp decoded(key, value) do
    {:ok, {map(key), value}}
  end

  @doc false
  def invalid_value_error(key, value) do
    Localize.InvalidSubtagError.exception(key: key, value: value, reason: nil)
  end

  @doc false
  def invalid_key_error(key) do
    Localize.InvalidSubtagError.exception(
      key: key,
      value: nil,
      reason: :invalid_key
    )
  end
end
