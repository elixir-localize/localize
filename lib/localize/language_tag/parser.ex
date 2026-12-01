defmodule Localize.LanguageTag.Parser do
  # Parses a CLDR language tag (also referred to as locale string).
  #
  # The applicable specification is from [CLDR](http://unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers)
  # which is similar based upon [RFC5646](https://tools.ietf.org/html/rfc5646) with some variations.
  #
  # This module performs grammar-level parsing only. It returns a bare
  # map with `language`, `script`, and `territory` as **strings** (no
  # atomization). Validity checking and atomization happen in
  # `Localize.LanguageTag.parse/1`, which gates atomization behind the
  # bounded validity sets so untrusted input cannot exhaust the atom
  # table.
  #
  @moduledoc false

  # The POSIX portable locale, named `C` or `POSIX`, is CLDR's `en_US_POSIX`,
  # which TR35's Legacy Variants convert to `en-US-u-va-posix`; ICU reads it
  # the same way.
  @posix_portable_locales ["c", "posix"]
  @posix_portable_locale_id "en-us-u-va-posix"

  # A POSIX modifier that names a Unicode script (`sr_RS@latin`,
  # `uz_UZ@cyrillic`) is that script's subtag, keyed as the parser reads a
  # locale: in lower case.
  @posix_script_modifiers Map.new(
                            Localize.Validity.Script.unicode_to_subtag_map(),
                            fn {unicode_script, subtag} ->
                              {Atom.to_string(unicode_script),
                               subtag
                               |> Atom.to_string()
                               |> String.downcase()}
                            end
                          )

  @doc """
  Parse a locale identifier into a bare map of subtag fields.

  * `locale_id` is a string representation of a language tag
    as defined by [RFC5646](https://tools.ietf.org/html/rfc5646).

  Returns

  * `{:ok, map}` where `map` carries the parsed subtags. The
    `:language`, `:script`, and `:territory` values are
    normalised strings (not atoms); the caller is responsible for
    validating and atomising them.

  * `{:error, exception}` if the grammar parse fails.

  """
  @dialyzer {:nowarn_function, parse: 1}
  def parse(locale) do
    case Localize.Rfc5646.Parser.parse(:language_tag, normalize_locale_id(locale),
           original: locale
         ) do
      {:ok, fields} ->
        {:ok, fields_map(fields, locale)}

      {:error, %Localize.ParseError{}} = error ->
        error
    end
  end

  @doc false
  # The bare map of a tag the grammar has read: its fields and the text it
  # was asked with. A top-level tag and the source language of a `-t-`
  # extension are both made from it.
  def fields_map(fields, requested_locale_id) do
    fields
    |> Keyword.put(:requested_locale_id, requested_locale_id)
    |> Enum.map(&normalize_field/1)
    |> Map.new()
    |> default_optional_fields()
  end

  @doc """
  Parse a locale identifier into a bare map, raising on error.

  See `parse/1` for the return shape.

  """
  def parse!(locale) do
    case parse(locale) do
      {:ok, map} -> map
      {:error, exception} -> raise exception
    end
  end

  def normalize_field({:language = field, language}) do
    {field, Localize.Validity.Language.normalize(language)}
  end

  def normalize_field({:script = field, script}) do
    {field, Localize.Validity.Script.normalize(script)}
  end

  def normalize_field({:territory = field, territory}) do
    {field, Localize.Validity.Territory.normalize(territory)}
  end

  def normalize_field({:language_variants = field, variants}) do
    {field, Localize.Validity.Variant.normalize(variants)}
  end

  # Everything is downcased before parsing
  # and that's the canonical form so no need to
  # do it again, just return the value

  def normalize_field(other) do
    other
  end

  defp normalize_locale_id(locale_id) do
    locale_id
    # The parser reads a locale's text, which is case-insensitive.
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    |> String.downcase()
    |> posix_locale_id()
    # The parser reads a POSIX name's `_` as `-`.
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    |> String.replace("_", "-")
  end

  # A POSIX locale name is `language[_territory][.codeset][@modifier]`, as a
  # `LANG` value has it ("de_DE.UTF-8", "sr_RS@latin"). The codeset names an
  # encoding, not a locale, and is left out. The modifier `euro` is the
  # currency `-u-cu-eur`, a script's name is its script subtag, and any
  # other modifier is read as a variant (`ca_ES@valencia`), as the same
  # subtag in a BCP 47 tag would be. A BCP 47 tag has neither `.` nor
  # `@`, so it passes through unchanged. Only the parser takes a locale's
  # text apart.
  defp posix_locale_id(locale_id) do
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    [name_and_codeset | modifier] = String.split(locale_id, "@", parts: 2)
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    [name | _codeset] = String.split(name_and_codeset, ".", parts: 2)
    posix_locale_id(name, modifier)
  end

  defp posix_locale_id(name, _modifier) when name in @posix_portable_locales do
    @posix_portable_locale_id
  end

  defp posix_locale_id(name, []) do
    name
  end

  defp posix_locale_id(name, ["euro"]) do
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    name <> "-u-cu-eur"
  end

  defp posix_locale_id(name, [modifier]) do
    case Map.fetch(@posix_script_modifiers, modifier) do
      {:ok, script} -> with_posix_script(name, script)
      # credo:disable-for-next-line Localize.Credo.LocaleAsText
      :error -> name <> "_" <> modifier
    end
  end

  defp with_posix_script(name, script) do
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    [language | rest] = String.split(name, "_", parts: 2)
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    Enum.join([language, script | rest], "_")
  end

  # The grammar emits subtags only when present in the input. Downstream
  # code (alias resolution, struct lifting) is simpler if the map always
  # carries the optional subtag keys with predictable empty defaults.
  defp default_optional_fields(map) do
    Map.merge(
      %{
        language: nil,
        script: nil,
        territory: nil,
        language_variants: [],
        language_subtags: [],
        locale: %{},
        transform: %{},
        extensions: %{},
        private_use: []
      },
      map
    )
  end
end
