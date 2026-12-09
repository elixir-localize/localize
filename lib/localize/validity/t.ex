defmodule Localize.Validity.T do
  @moduledoc false

  alias Localize.Validity.T.Fields
  alias Localize.Validity.U

  @field_mapping Fields.field_mapping()
  @inverse_field_mapping Fields.inverse_field_mapping()

  # The validity data is embedded at compile time, so an ETF
  # regeneration must trigger recompilation of this module.
  @external_resource Application.app_dir(:localize, "priv/localize/validity/validity_t.etf")
  @validity_data Localize.SupplementalData.validity(:t)
  @dont_process_keys ["language"]
  @valid_keys Map.keys(@validity_data) ++ @dont_process_keys
  @process_keys @valid_keys -- @dont_process_keys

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
  def decode("language" = key, {:ok, language_tag}) do
    {:ok, {map(key), language_tag}}
  end

  def decode("language", {:error, error_language_tag}) do
    {:error, error_language_tag}
  end

  def decode("x0" = key, private_use) do
    {:ok, {map(key), private_use}}
  end

  def decode(key, value) do
    case valid(key, value) do
      {:ok, value} ->
        {:ok, {map(key), value}}

      {:error, _value} ->
        {:error, U.invalid_value_error(key, value)}
    end
  end

  @doc """
  Encodes a key and value into the
  form required for a string version
  of a language tag.

  """

  def encode(key, value) do
    unmapped_key = unmap(key)
    {unmapped_key, encode_key(unmapped_key, value)}
  end

  # Encode key functions take the form that is
  # in the language tag locale struct and encodes it
  # back to what is required in a textual form of
  # the locale.

  for {key, values} <- @validity_data, key in @process_keys do
    inverted_values = Enum.map(values, &String.to_atom/1)

    defp encode_key(unquote(key), value) when value in unquote(inverted_values) do
      Atom.to_string(value)
    end
  end

  defp encode_key("x0", private_use) when is_list(private_use) do
    Enum.join(private_use, "-")
  end

  defp encode_key(key, values) when is_list(values) do
    values
    |> Enum.map_join("-", &encode_key(key, &1))
  end

  defp encode_key(_key, {year}) do
    to_string(year)
  end

  defp encode_key(_key, {year, month}) do
    to_string(year) <> pad(month) <> to_string(month)
  end

  defp encode_key(_key, {year, month, day}) do
    to_string(year) <> pad(month) <> to_string(month) <> pad(day) <> to_string(day)
  end

  defp encode_key("language", nil) do
    nil
  end

  defp encode_key("language", %{canonical_locale_id: name}) when is_binary(name) do
    String.downcase(name)
  end

  defp encode_key("x0", private_use) do
    private_use
  end

  # Check that the value provided
  # is acceptable for the given key.

  # Each value maps to its atom, made here at compile time from the validity
  # data, so no atom is made from a caller's text at runtime (rule 1).
  for {key, values} <- @validity_data, key in @process_keys do
    atoms = Map.new(values, &{&1, String.to_atom(&1)})

    defp valid(unquote(key), value) when is_map_key(unquote(Macro.escape(atoms)), value) do
      {:ok, Map.fetch!(unquote(Macro.escape(atoms)), value)}
    end
  end

  defp valid(key, values) when is_list(values) do
    case valid_list(key, values) do
      {:ok, values} ->
        # Dates sort to the end
        Enum.sort(values, fn
          <<digit_1::utf8, _rest_1::binary>>, <<digit_2::utf8, _rest_2::binary>>
          when digit_1 >= ?0 and digit_1 <= ?9 and digit_2 >= ?0 and digit_2 <= ?9 ->
            digit_1 < digit_2

          <<digit_1::utf8, _rest::binary>>, _date_2 when digit_1 >= ?0 and digit_1 <= ?9 ->
            false

          _date_1, <<digit_1::utf8, _rest::binary>> when digit_1 >= ?0 and digit_1 <= ?9 ->
            true

          value_1, value_2 ->
            value_1 < value_2
        end)
        |> wrap(:ok)

      other ->
        other
    end
  end

  # A keyword given without a value parses as nil.
  defp valid(key, nil) when key in @valid_keys do
    {:error, U.invalid_value_error(key, nil)}
  end

  # A `-t-` field value is a date of 4, 6 or 8 digits; any other run of digits
  # is not one, and `make_date_tuple/1` has no clause for it.
  defp valid(key, value) when key in @valid_keys do
    case Integer.parse(value) do
      {_integer, ""} when byte_size(value) in [4, 6, 8] -> {:ok, make_date_tuple(value)}
      _other -> {:error, U.invalid_value_error(key, value)}
    end
  end

  defp valid("language", language) do
    language
  end

  defp valid("x0", private_use) do
    private_use
  end

  defp valid(key, _value) do
    {:error, U.invalid_key_error(key)}
  end

  def valid_list(key, values) do
    Enum.reduce_while(values, {:ok, []}, fn value, {:ok, acc} ->
      # if we push a date tuple on a prior round then the
      # date tuple isn't in last place which it is required to
      # be so we return an error
      if acc != [] && is_tuple(hd(acc)) do
        {:halt, {:error, invalid_date_order(key, hd(acc))}}
      else
        accumulate_valid_value(key, value, acc)
      end
    end)
  end

  defp accumulate_valid_value(key, value, acc) do
    case valid(key, value) do
      {:ok, valid_value} -> {:cont, {:ok, [valid_value | acc]}}
      {:error, _value} -> {:halt, {:error, U.invalid_value_error(key, value)}}
    end
  end

  def wrap(term, atom) do
    {atom, term}
  end

  def pad(number) when number < 10 do
    "0"
  end

  def pad(_number) do
    ""
  end

  defp make_date_tuple(<<year::binary-4, month::binary-2, day::binary-2>>) do
    {String.to_integer(year), String.to_integer(month), String.to_integer(day)}
  end

  defp make_date_tuple(<<year::binary-4, month::binary-2>>) do
    {String.to_integer(year), String.to_integer(month)}
  end

  defp make_date_tuple(<<year::binary-4>>) do
    {String.to_integer(year)}
  end

  defp map(key) do
    Map.fetch!(@field_mapping, key)
  end

  defp unmap(key) do
    Map.fetch!(@inverse_field_mapping, key)
  end

  defp invalid_date_order(key, value) do
    encoded = encode_key(key, value)

    Localize.InvalidSubtagError.exception(
      key: key,
      value: encoded,
      reason: :date_not_last
    )
  end
end
