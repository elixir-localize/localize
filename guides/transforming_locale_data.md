# Transforming locale data

A locale data transformer lets an application change CLDR data as Localize reads it, without forking the data or adding formatting options. It is a module implementing `Localize.Locale.Transformer`. Localize calls it after every successful read of locale data and returns what it returns, so a house rule applies everywhere that data is used: a no-break space inside guillemets, a preferred quotation mark, a corrected pattern for one locale.

## Configuring a transformer

A transformer is named in the application's configuration:

```elixir
config :localize, :locale_transformer, MyApp.LocaleTransformer
```

Localize reads this setting when it is compiled, not when it runs. With no transformer configured, reading locale data is the same code it is without the hook and costs nothing more; with one, each read makes one call to it. After setting, changing or removing the setting, recompile Localize:

```bash
mix deps.compile localize --force
```

Mix refuses to start a release whose runtime configuration differs from the value Localize was compiled with, so a stale build is caught rather than silently ignoring the change.

Some values the formatters read are derived from a locale's data when the data is generated: each number system's symbols and standard patterns, and the skeletons of the standard date and time formats. With a transformer configured, Localize derives these from transformed reads instead, so a transformer that changes `[:number_symbols]`, `[:number_formats]`, `[:dates, :calendars, calendar, :date_format_patterns]` or `[:dates, :calendars, calendar, :time_format_patterns]` changes what is formatted. The tables used to match a skeleton to an available format and to parse currency names are always the ones generated.

## Writing a transformer

The behaviour has one callback, `c:Localize.Locale.Transformer.transform/4`. It is given the locale and the key path the provider read, the options the provider was given, and the value the provider returned, and it returns the value the caller gets:

```elixir
defmodule MyApp.LocaleTransformer do
  @behaviour Localize.Locale.Transformer

  @impl true
  def transform(_locale, [:delimiters], _options, %{quotation_start: %{default: "«"}} = delimiters) do
    delimiters
    |> put_in([:quotation_start, :default], "«\u00A0")
    |> put_in([:quotation_end, :default], "\u00A0»")
  end

  def transform(_locale, _keys, _options, value) do
    value
  end
end
```

With this transformer configured, French quotations take a no-break space inside the guillemets, and so does every other locale that quotes with them. Without it, the CLDR data has none:

```elixir
iex> Localize.quote("bonjour", locale: :fr)
{:ok, "«bonjour»"}
```

The last clause matters most. The transformer is called for every read Localize makes, including the reads it makes for itself, and every value it does not change must come back unchanged.

## The data a transformer receives

A transformer receives Localize's internal data exactly as the provider returns it, and returns data of the same shape. That data is not the CLDR XML or JSON: it has been normalised and, for patterns, often parsed. The way to see it is to read it:

```elixir
iex> Localize.Locale.get(:fr, [:delimiters])
{:ok, %{quotation_start: %{default: "«", variant: "«"}, quotation_end: %{default: "»", variant: "»"}}}

iex> Localize.Locale.get(:en, [:units, :short, :mass, :microgram])
{:ok, %{display_name: "μg", nominative: %{one: [0, " μg"], other: [0, " μg"]}}}

iex> Localize.Locale.get(:en, [:units, :long, :compound, :per])
{:ok, %{compound_unit_pattern: [0, " per ", 1]}}
```

A unit pattern such as CLDR's `{0} μg` is stored as `[0, " μg"]`, the integer marking where the number goes. A transformer that changes it returns a list of the same form.

Two things decide which clause a transformer needs:

* **The key path is the one Localize reads.** A formatter may read a whole subtree and pick from it: `Localize.quote/2` reads `[:delimiters]`, so a clause for `[:delimiters, :quotation_start, :default]` is never called by it. Unit formatting reads one unit at a time, at `[:units, style, category, unit]`, and a compound pattern at `[:units, style, :compound, key]`.

* **The locale is the id of the locale whose data the value is**, an atom such as `:fr` or `:"en-AU"`, whatever form the caller gave the locale in. When a read falls back to a parent locale or to the default locale, it is that locale's id. A rule for some locales matches their ids; a rule about the data, as the example above is, matches the data instead.

The shape of the data and the paths Localize reads are internal, not public API. Either can change with a release or a CLDR data version, and the changelog records such a change. A transformer is written against them, so test it against each Localize release you adopt.

## Example: keeping a number with its unit

In most locales CLDR separates a number from its unit with an ordinary space, so a browser can wrap "12 µg" across two lines. This transformer writes a narrow no-break space (U+202F) there instead, in the short and long unit formats of every locale:

```elixir
defmodule MyApp.LocaleTransformer do
  @behaviour Localize.Locale.Transformer

  @ascii_space "\u0020"
  @nnbsp "\u202F"

  @impl true
  def transform(_locale, [:units, style, _category, _unit], _options, unit_formats)
      when style in [:short, :long] do
    narrow_unit_spaces(unit_formats)
  end

  def transform(_locale, _keys, _options, value) do
    value
  end

  # A unit's patterns are grouped by grammatical case: `:nominative`, and
  # the other cases in a language that has them. Each case maps a plural
  # category to a pattern such as `[0, " g"]`. A display name, a gender
  # and a compound pattern are not maps of patterns and are left alone.
  defp narrow_unit_spaces(unit_formats) do
    Map.new(unit_formats, fn
      {grammatical_case, %{} = patterns} ->
        {grammatical_case, Map.new(patterns, &narrow_pattern_space/1)}

      other ->
        other
    end)
  end

  defp narrow_pattern_space({plural_category, [0, @ascii_space <> unit]}) do
    {plural_category, [0, @nnbsp <> unit]}
  end

  defp narrow_pattern_space(other) do
    other
  end
end
```

With it configured, "12 µg" is written `"12\u202Fµg"`, and so is every format built from unit patterns: "3\u202Ffeet per second", "1\u202Fhr and 45\u202Fmin", a range, the parts from `Localize.Unit.to_parts/2`, and MessageFormat 2's `:unit`. Three details are worth copying:

* **Every grammatical case is changed**, not only `:nominative`, so German "3 Kilogramm" in the dative gets the same space.

* **Values that are not unit patterns pass through.** The first clause also matches the compound patterns at `[:units, style, :compound, key]`, such as `%{compound_unit_pattern: [0, " per ", 1]}`, which `narrow_unit_spaces/1` leaves alone rather than failing to match.

* **Only a pattern with the number first is changed.** A locale that writes the unit before the number keeps its pattern as CLDR has it.

Rebuilding a unit's patterns on every read costs about half a microsecond per unit format.

## The rules a transformer follows

* **Only successful reads are transformed.** A read that returns `{:error, exception}` reaches the caller untouched, so a transformer never has to recognise a miss.

* **Never raise.** A transformer runs on every formatting path. Localize does not rescue it, so a raise is an exception in the application's render path.

* **Be pure.** The result must depend only on the arguments. Localize caches some data built from locale data, such as the index the unit parser uses, and a transformer whose answer changed would leave those caches disagreeing with what the formatters read.

* **Keep the work in proportion to the change.** The hook itself costs a function call. What the transformer does is its own cost, paid on every read it matches, so match the paths you change precisely and leave everything else alone.
