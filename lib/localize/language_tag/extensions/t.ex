defmodule Localize.LanguageTag.T do
  @moduledoc """
  Defines the struct for the BCP 47 `t`
  extension.

  """

  import Localize.LanguageTag, only: [empty?: 1]

  @fields Localize.Validity.T.Fields.fields()

  # The source language is a tag made by `Localize.LanguageTag`'s
  # constructors; every other field is an atom.
  field_type = fn
    :language -> {:language, quote(do: Localize.LanguageTag.t() | nil)}
    field -> {field, {:atom, [], []}}
  end

  typespec =
    {:%, [],
     [
       {:__MODULE__, [], Localize.LanguageTag.T},
       {:%{}, [], Enum.map(@fields, field_type)}
     ]}

  defstruct @fields

  @typedoc """
  Defines the [BCP 47 `t` extension](https://unicode-org.github.io/cldr/ldml/tr35.html#t_Extension)
  of a `t:Localize.LanguageTag`.

  """
  @type t :: unquote(typespec)

  @doc false
  def canonicalize_transform_keys(%Localize.LanguageTag{transform: transform} = language_tag)
      when transform == %{} do
    {:ok, language_tag}
  end

  def canonicalize_transform_keys(%Localize.LanguageTag{transform: transform} = language_tag) do
    with {:ok, transform} <- validate_keys(transform) do
      {:ok, Map.put(language_tag, :transform, struct(__MODULE__, transform))}
    end
  end

  # Standalone attributes are not supported
  # in this implementation and they are ignored
  defp validate_keys(locale) do
    Enum.reduce_while(locale, {:ok, %{}}, fn
      {:attributes, _value}, {:ok, acc} ->
        {:cont, {:ok, acc}}

      {"language", %Localize.LanguageTag{} = parsed}, {:ok, acc} ->
        # TR35: the source language is a languageId, replaced by its
        # canonicalization. The parser has read it into a tag, which is
        # resolved by the same path as every other.
        case Localize.Validity.T.decode("language", Localize.LanguageTag.from_parsed(parsed)) do
          {:ok, {key, value}} -> {:cont, {:ok, Map.put(acc, key, value)}}
          other -> {:halt, other}
        end

      {key, value}, {:ok, acc} ->
        case Localize.Validity.T.decode(key, value) do
          {:ok, {key, value}} -> {:cont, {:ok, Map.put(acc, key, value)}}
          other -> {:halt, other}
        end
    end)
  end

  @doc false
  def encode(%__MODULE__{} = t_extension) do
    for field <- @fields -- [:language], value = Map.get(t_extension, field), !is_nil(value) do
      Localize.Validity.T.encode(field, value)
    end
    |> Enum.sort()
  end

  @doc false
  def to_string(%__MODULE__{} = t_extension) do
    {_, language} = Localize.Validity.T.encode(:language, t_extension.language)

    params =
      t_extension
      |> encode()
      |> Enum.map_join("-", fn {k, v} -> "#{k}-#{v}" end)

    [language, params]
    |> Enum.reject(&empty?/1)
    |> Enum.join("-")
  end

  @doc false
  def to_string(locale) when locale == %{} do
    ""
  end

  defimpl String.Chars do
    def to_string(locale) do
      Localize.LanguageTag.T.to_string(locale)
    end
  end

  defimpl Localize.LanguageTag.Chars do
    def to_string(locale) do
      Localize.LanguageTag.T.to_string(locale)
    end
  end
end
