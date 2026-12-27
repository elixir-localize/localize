# Unit of measure formatting guide

This guide explains how to use `Localize.Unit` for creating, converting, and formatting units of measure with locale-aware patterns.

## Overview

`Localize.Unit` represents CLDR units of measure and formats them with plural-aware, locale-specific patterns. Units support conversion between compatible types, arithmetic operations, and measurement system preferences.

```elixir
iex> {:ok, unit} = Localize.Unit.new(42, "meter")
iex> Localize.Unit.to_string(unit)
{:ok, "42 meters"}

iex> Localize.Unit.to_string(unit, format: :short)
{:ok, "42 m"}

iex> Localize.Unit.to_string(unit, format: :narrow)
{:ok, "42m"}
```

## Creating units

### With a value

`Localize.Unit.new/2` and `new/3` create a unit with a numeric value. The value can be an integer, float, or `Decimal`:

```elixir
iex> {:ok, unit} = Localize.Unit.new(100, "meter")
iex> unit.value
100

iex> {:ok, unit} = Localize.Unit.new(3.14, "kilogram")
iex> unit.value
3.14

iex> {:ok, unit} = Localize.Unit.new(Decimal.new("99.99"), "liter")
iex> unit.value
Decimal.new("99.99")
```

### Without a value

`Localize.Unit.new/1` creates a unit definition without a numeric value, useful for display names:

```elixir
iex> {:ok, unit} = Localize.Unit.new("meter")
iex> unit.value
nil
```

### Bang variants

`new!/1`, `new!/2`, and `new!/3` return the struct directly or raise on error:

```elixir
iex> unit = Localize.Unit.new!(42, "kilogram")
iex> unit.value
42
```

### Parsing unit strings

`Localize.Unit.parse/2` turns user input like "1kg" back into a unit. The number is parsed with the locale's number symbols and the name is matched case-insensitively against the locale's unit names (display names and the text of the long, short and narrow patterns), the canonical CLDR identifiers, and any custom units. Matching ignores case, but a name that matches as written comes first, so "2w" is weeks and "2W" watts. Then come, in order: a unit whose pattern puts the number where the text has it (in Akan "B 5" is Beaufort and "5 B" bytes); a unit the locale itself gives the name, before one known by it only as an identifier ("1 gallon" is imperial in `en-001`); of units of one category, one in the locale's measurement system ("5 gallons" is imperial in `en-GB`); a unit before its variants (Japanese "5 秒" is seconds, not `arc-second`); a unit of the SI ("5 m" is meters, not minutes or months, and German "5 J" joules); the unit with that name in more of its forms (Irish "5 c" is cups, not centuries); a unit of the locale's measurement system (Ukrainian "5 т" is tonnes, not weeks); a unit CLDR lists in more systems (Japanese "5 分" is minutes, not the mass unit `fun`); and identifier order. Spaces of any kind and the decimal digits of any number system are read alike and bidi controls are ignored, so an Arabic name written with "١٠٠" matches the same name typed with "100". The number's groups must be the size the locale writes, so Russian "5 10-летий" is five decades and English "1,23 kg" is refused. A name that writes its count in words, such as Arabic "ثانيتان" (two seconds), parses with that count; a name whose plural form covers several numbers parses with the one whole number among them, so Danish "mil pr. gallon", written for 1 and for 1.5, is 1 mile per gallon. `:only`/`:except` narrow the candidates by unit name, category or CLDR unit type first. `parse_unit_name/2` resolves a bare name without a value:

```elixir
iex> Localize.Unit.parse("1kg")
Localize.Unit.new(1, "kilogram")

iex> Localize.Unit.parse("2w", only: :duration)
Localize.Unit.new(2, "week")

iex> Localize.Unit.parse("2,5 kg", locale: :de)
Localize.Unit.new(2.5, "kilogram")

iex> Localize.Unit.parse_unit_name("kg")
{:ok, "kilogram"}
```

## Unit naming

Unit identifiers follow CLDR syntax. Names are lowercase, hyphen-separated strings.

### Simple units

Basic unit names from the CLDR unit registry:

```text
meter, kilometer, foot, mile, inch, yard
kilogram, gram, pound, ounce, stone, ton
second, minute, hour, day, week, month, year
celsius, fahrenheit, kelvin
liter, milliliter, gallon, cup, pint
hectare, acre
watt, kilowatt, megawatt
joule, kilowatt-hour
hertz, kilohertz, megahertz
pascal, bar, atmosphere
```

### SI prefixes

Standard SI prefixes are applied automatically: `kilo`, `milli`, `micro`, `nano`, `mega`, `giga`, `tera`, `centi`, `deci`, and others.

```elixir
iex> {:ok, _} = Localize.Unit.new(1, "kilometer")
iex> {:ok, _} = Localize.Unit.new(1, "centimeter")
iex> {:ok, _} = Localize.Unit.new(1, "millisecond")
iex> {:ok, _} = Localize.Unit.new(1, "megawatt")
```

### Powers

Prefix a unit with `square-` or `cubic-` for powers, and with `pow4-` to `pow15-` for higher ones, which are written in superscript where the locale has a name for the unit:

```elixir
iex> {:ok, area} = Localize.Unit.new(100, "square-meter")
iex> Localize.Unit.to_string(area, format: :short)
{:ok, "100 m\u00B2"}

iex> {:ok, vol} = Localize.Unit.new(5, "cubic-meter")
iex> Localize.Unit.to_string(vol, format: :short)
{:ok, "5 m\u00B3"}

iex> {:ok, moment} = Localize.Unit.new(3, "pow4-meter")
iex> Localize.Unit.to_string(moment, format: :short)
{:ok, "3 m\u2074"}
iex> Localize.Unit.to_string(moment)
{:ok, "3 meters\u2074"}
```

### Compound units (per-expressions)

Use `-per-` to create rate units:

```elixir
iex> {:ok, speed} = Localize.Unit.new(60, "mile-per-hour")
iex> Localize.Unit.to_string(speed)
{:ok, "60 miles per hour"}

iex> Localize.Unit.to_string(speed, format: :short)
{:ok, "60 mph"}

iex> {:ok, density} = Localize.Unit.new(1000, "kilogram-per-cubic-meter")
iex> Localize.Unit.to_string(density, format: :short)
{:ok, "1,000 kg/m\u00B3"}
```

Complex compounds with multiple numerator and denominator components are also supported, such as `kilogram-meter-per-square-second` (force).

## Formatting

### Styles

The `:format` option controls the verbosity of the output:

| Style | Description | Example (42 meters) |
|-------|-------------|---------------------|
| `:long` | Full name (default) | 42 meters |
| `:short` | Abbreviated | 42 m |
| `:narrow` | Most compact | 42m |

```elixir
iex> unit = Localize.Unit.new!(42, "meter")
iex> Localize.Unit.to_string(unit, format: :long)
{:ok, "42 meters"}

iex> Localize.Unit.to_string(unit, format: :short)
{:ok, "42 m"}

iex> Localize.Unit.to_string(unit, format: :narrow)
{:ok, "42m"}
```

### Plural-aware patterns

CLDR formatting automatically selects the correct plural form for the locale:

```elixir
iex> Localize.Unit.to_string(Localize.Unit.new!(1, "kilometer"))
{:ok, "1 kilometer"}

iex> Localize.Unit.to_string(Localize.Unit.new!(5.5, "kilometer"))
{:ok, "5.5 kilometers"}
```

### Locale-specific formatting

Different locales produce different unit names, number formatting, and patterns:

```elixir
iex> unit = Localize.Unit.new!(2.5, "kilogram")
iex> Localize.Unit.to_string(unit, locale: :en)
{:ok, "2.5 kilograms"}

iex> Localize.Unit.to_string(unit, locale: :de)
{:ok, "2,5 Kilogramm"}

iex> Localize.Unit.to_string(unit, locale: :fr)
{:ok, "2,5\u00A0kilogrammes"}
```

## Unit conversion

### Basic conversion

`Localize.Unit.convert/2` converts between compatible units. Units are compatible when they reduce to the same base dimensions (e.g. meter and foot are both length):

```elixir
iex> {:ok, km} = Localize.Unit.new(1, "kilometer")
iex> {:ok, m} = Localize.Unit.convert(km, "meter")
iex> m.value
1000.0

iex> {:ok, mi} = Localize.Unit.new(1, "mile")
iex> {:ok, m} = Localize.Unit.convert(mi, "meter")
iex> Float.round(m.value, 1)
1609.3
```

### Temperature conversion

Temperature conversions handle offsets correctly:

```elixir
iex> {:ok, c} = Localize.Unit.new(0, "celsius")
iex> {:ok, f} = Localize.Unit.convert(c, "fahrenheit")
iex> Float.round(f.value, 0)
32.0

iex> {:ok, c100} = Localize.Unit.new(100, "celsius")
iex> {:ok, k} = Localize.Unit.convert(c100, "kelvin")
iex> Float.round(k.value, 2)
373.15
```

### Compound unit conversion

Compound units convert each component independently:

```elixir
iex> {:ok, mph} = Localize.Unit.new(60, "mile-per-hour")
iex> {:ok, mps} = Localize.Unit.convert(mph, "meter-per-second")
iex> Float.round(mps.value, 2)
26.82
```

### Reciprocal units

A unit also converts to one that measures its reciprocal, as fuel is measured by distance in some countries and by consumption in others:

```elixir
iex> {:ok, distance} = Localize.Unit.new(50, "mile-per-gallon")
iex> {:ok, consumption} = Localize.Unit.convert(distance, "liter-per-100-kilometer")
iex> Float.round(consumption.value, 2)
4.7
```

The two are not added or compared.

### Incompatible units

Attempting to convert between incompatible dimensions returns an error:

```elixir
iex> {:ok, m} = Localize.Unit.new(1, "meter")
iex> {:error, _} = Localize.Unit.convert(m, "kilogram")
```

## Humanizing prefix-scaled units

`Localize.Unit.humanize/2` converts a bit-, byte-, hertz- or watt-based unit to the prefixed unit that best fits its magnitude — the conventional way to display file sizes, frequencies and power figures. It selects the largest prefix such that the converted value is at least 1:

```elixir
iex> {:ok, unit} = Localize.Unit.new(1_500_000, "byte")
iex> {:ok, humanized} = Localize.Unit.humanize(unit)
iex> {humanized.name, humanized.value}
{"megabyte", 1.5}

iex> {:ok, unit} = Localize.Unit.new(2_500_000_000, "hertz")
iex> {:ok, humanized} = Localize.Unit.humanize(unit)
iex> {humanized.name, humanized.value}
{"gigahertz", 2.5}
```

Combined with the `:narrow` format width this produces compact file sizes:

```elixir
iex> Localize.Unit.new!(1_500_000, "byte")
...> |> Localize.Unit.humanize!()
...> |> Localize.Unit.to_string!(format: :narrow)
"1.5MB"

iex> Localize.Unit.new!(2_750_000_000, "byte")
...> |> Localize.Unit.humanize!()
...> |> Localize.Unit.to_string!(format: :narrow, fractional_digits: 1)
"2.8GB"
```

The `:system` option selects the prefix ladder: `:si` (powers of 1000 — kilobyte, megabyte, gigabyte, the default) or `:iec` (powers of 1024 — kibibyte, mebibyte, gibibyte). IEC prefixes apply only to bit- and byte-based units:

```elixir
iex> {:ok, unit} = Localize.Unit.new(1_048_576, "byte")
iex> {:ok, humanized} = Localize.Unit.humanize(unit, system: :iec)
iex> {humanized.name, humanized.value}
{"mebibyte", 1.0}
```

Note that CLDR provides display patterns (like `"MB"` in the narrow width) only for SI-prefixed units; IEC units format with their full names in all widths. Values below one kilo-unit (or kibi-unit) are returned unchanged, and already-prefixed units are rescaled from their base value. Units with any other base return an error — physical quantities are covered by usage-based preferences instead (see below):

```elixir
iex> {:ok, meters} = Localize.Unit.new(5, "meter")
iex> {:error, _} = Localize.Unit.humanize(meters)
```

### Humanizing any unit: `humanize: true`

The simplest way to render *any* unit in the unit people expect for its magnitude is the `:humanize` option on `to_string/2`:

```elixir
iex> Localize.Unit.new!(1_500_000, "byte") |> Localize.Unit.to_string(humanize: true, format: :narrow)
{:ok, "1.5MB"}

iex> Localize.Unit.new!(1_500, "meter") |> Localize.Unit.to_string(humanize: true, locale: :de)
{:ok, "1,5 Kilometer"}

iex> Localize.Unit.new!(1_500_000, "gram") |> Localize.Unit.to_string(humanize: true, locale: :en)
{:ok, "1.7 tons"}
```

Underneath, the option dispatches by unit kind. Bit-, byte-, hertz- and watt-based units scale through the `humanize/2` prefix ladder above — the locale-invariant quantities that CLDR's unit-preference data does not cover ("kB", "MHz" and "GW" mean the same thing in every locale). Every other unit is rendered through the usage-based preference pipeline (see [Usage preferences](#usage-preferences) below) with the struct's usage or `:default`. CLDR unit preferences pick the display unit by territory *and* magnitude, which does more than prefix scaling could: grams scale to kilograms and then to tonnes (not to the technically-correct-but-unidiomatic megagram), and a US-locale reader sees miles, tons, feet and inches rather than SI units at all:

```elixir
iex> Localize.Unit.new!(1_500, "meter") |> Localize.Unit.to_string(humanize: true, usage: :road, locale: "en-US")
{:ok, "0.93 miles"}
```

An explicit `:usage` option (as above) takes precedence for preference-scaled units, and is the ICU-compatible precise control — ICU triggers the same behaviour with the `usage()` setting on `NumberFormatter`. Use `humanize/2` directly when you want the scaled `%Localize.Unit{}` itself rather than a formatted string.

## Measurement system preferences

`Localize.Unit.convert_measurement_system/2` converts a unit to the preferred unit for a measurement system. CLDR defines preferences for three systems:

| System | Region | Example preferences |
|--------|--------|-------------------|
| `:metric` | International (001) | kilometer, kilogram, celsius |
| `:us` | United States (US) | mile, pound, fahrenheit |
| `:uk` | United Kingdom (GB) | mile, stone, celsius |

```elixir
iex> {:ok, meters} = Localize.Unit.new(1000, "meter")
iex> {:ok, result} = Localize.Unit.convert_measurement_system(meters, :us)
iex> result.name
"mile"
```

### A locale's measurement system

`Localize.Unit.measurement_system_from_locale/2` returns the system a locale prefers, as TR35 decides it: the `-u-mu` key (for temperature), then `-u-ms`, then the `-u-rg` region override, then the locale's region or its likely region. The category is `:default`, `:temperature` or `:paper_size`; a paper size depends on the region alone.

```elixir
iex> Localize.Unit.measurement_system_from_locale("en")
{:ok, :us}

iex> Localize.Unit.measurement_system_from_locale("en-u-ms-metric")
{:ok, :metric}

iex> Localize.Unit.measurement_system_from_locale("en-u-rg-gbzzzz")
{:ok, :uk}

iex> Localize.Unit.measurement_system_from_locale("en-LR", :temperature)
{:ok, :metric}

iex> Localize.Unit.measurement_system_from_locale("en-CA", :paper_size)
{:ok, :us_letter}
```

### Usage preferences

The optional `:usage` parameter on `new/3` records a unit's *context* (e.g. `"person-height"`, `"road"`, `"food"`) so that conversions can pick a locale-appropriate target. The usage field round-trips on the struct:

```elixir
iex> {:ok, height} = Localize.Unit.new(180, "centimeter", usage: "person-height")
iex> height.usage
"person-height"
```

The mechanism that actually consumes `:usage` is `Localize.Unit.Preference.preferred_units/2`. For each `{usage, territory}` pair, CLDR ships an ordered list of `geq` ("greater-or-equal") thresholds keyed against the unit's value in the category's base unit (metres for length, kilograms for mass, etc.). The first threshold the value clears selects the preferred unit set — so **the same usage in the same territory can resolve to different units depending on the magnitude of the value**.

The canonical demonstration is `:person_height` in the US. Adult-sized values clear the 3-foot threshold and render as feet+inches; smaller values fall through to inches alone:

```elixir
iex> adult = Localize.Unit.new!(180, "centimeter")
iex> Localize.Unit.Preference.preferred_units(adult, usage: :person_height, territory: :US)
{:ok, [:foot, :inch], []}

iex> infant = Localize.Unit.new!(60, "centimeter")
iex> Localize.Unit.Preference.preferred_units(infant, usage: :person_height, territory: :US)
{:ok, [:inch], []}
```

Same locale, same `usage:`, different output — the only thing that changed is the value crossing CLDR's `geq` boundary. This is how CLDR encodes the everyday convention that an adult's height is quoted as `5'11"` while a newborn's is quoted as `20 in`.

The returned unit list is the *target* set; convert the source unit to it (and format with a mixed-unit pattern) to render in the preferred form. Locales without such a threshold simply return the same unit set for every magnitude — `:person_height` in `:AT`, for example, is always `[:meter, :centimeter]`.

The same pattern applies to `:road` distances. In the US, short distances render in feet, longer ones in miles; in Germany, short distances render in metres, longer ones in kilometres:

```elixir
iex> short = Localize.Unit.new!(200, "meter")
iex> long  = Localize.Unit.new!(2_000, "meter")

iex> Localize.Unit.Preference.preferred_units(short, usage: :road, territory: :US)
{:ok, [:foot], [round_nearest: 50]}
iex> Localize.Unit.Preference.preferred_units(long,  usage: :road, territory: :US)
{:ok, [:mile], []}

iex> Localize.Unit.Preference.preferred_units(short, usage: :road, territory: :DE)
{:ok, [:meter], [round_nearest: 10]}
iex> Localize.Unit.Preference.preferred_units(long,  usage: :road, territory: :DE)
{:ok, [:kilometer], []}
```

This example shows both axes of preference resolution at once: territory selects the unit family (imperial vs. metric), and magnitude selects which member of that family applies.

#### Formatting with the resolved preference

`preferred_units/2` returns just the *target* unit set; for end-to-end rendering pass `:usage` directly to `Localize.Unit.to_string/2`. The territory is derived from the `:locale` option via `Localize.Territory.territory_from_locale/1`, so a single locale-aware call resolves the preference, decomposes the value across the preferred unit list, and joins the parts with the locale's list for units:

```elixir
iex> distance = Localize.Unit.new!(2_000, "meter")
iex> Localize.Unit.to_string(distance, usage: :road, locale: "en-US", format: :short)
{:ok, "1.2 mi"}
iex> Localize.Unit.to_string(distance, usage: :road, locale: "de-DE")
{:ok, "2 Kilometer"}
```

Mixed-unit results — the case where preferred_units returns more than one unit, like `[:foot, :inch]` for adult heights in the US — are handled the same way; `to_string/2` decomposes the value across the list and joins the parts:

```elixir
iex> height = Localize.Unit.new!(1.83, "meter")
iex> Localize.Unit.to_string(height, usage: :person_height, locale: "en-US")
{:ok, "6 feet, 0.047 inches"}
iex> Localize.Unit.to_string(height, usage: :person_height, locale: "en-US", fractional_digits: 0)
{:ok, "6 feet"}
```

A usage is written with the rounding CLDR gives it, such as the nearest 50 feet of a road, or to a whole number of at least two significant digits where CLDR gives none. A digit count or `:round_nearest` of your own replaces that.

Only the last unit takes the options for digits and rounding. It is rounded once, a unit that rounds to zero is left out, and one that rounds up to the size of the next unit is carried into it, so the output is never `"5 feet, 12 inches"`. A negative value shows its minus sign on the first unit only.

The units are joined with CLDR's list for units, in the width of `:format`. To use another list, such as the standard one that writes `"6 feet and 0.047 inches"`, pass `list_options: [list_style: :standard]`.

If you need to override the territory independently of the locale (for example showing US units to a German-locale UI), call `Localize.Unit.localize/2` directly with `:territory` and pipe the result back into `to_string/2`:

```elixir
iex> {:ok, parts} = Localize.Unit.localize(height, usage: :person_height, territory: :US)
iex> Localize.Unit.to_string(parts, locale: "de")
{:ok, "6 Fuß, 0,047 Zoll"}
```

The `:usage` option also accepts the CLDR-style hyphenated string (`"person-height"`) for convenience, and `to_string/2` automatically uses the `:usage` field set on the struct at construction time, so `Localize.Unit.new!(1.83, "meter", usage: "person-height") |> Localize.Unit.to_string(locale: "en-US")` works too.

Common usage values: `"default"`, `"person"`, `"person-height"`, `"person-weight"`, `"road"`, `"food"`, `"vehicle-fuel"`, `"cooking-volume"`.

## Arithmetic operations

`Localize.Unit.Math` provides dimensional arithmetic on units.

### Addition and subtraction

Add or subtract units that share the same dimension. The second operand is automatically converted to the first operand's unit before the math, and the result inherits the first operand's unit:

```elixir
iex> a = Localize.Unit.new!(1, "kilometer")
iex> b = Localize.Unit.new!(500, "meter")
iex> {:ok, sum} = Localize.Unit.Math.add(a, b)
iex> {sum.name, sum.value}
{"kilometer", 1.5}
```

```elixir
iex> a = Localize.Unit.new!(2, "millimeter")
iex> b = Localize.Unit.new!(3, "meter")
iex> {:ok, sum} = Localize.Unit.Math.add(a, b)
iex> {sum.name, sum.value}
{"millimeter", 3002.0}
```

Adding units of incompatible dimensions returns `{:error, %Localize.UnitConversionError{}}`.

### Multiplication

Multiply by a scalar or by another unit.

Scalar multiplication:

```elixir
iex> u = Localize.Unit.new!(5, "meter")
iex> {:ok, result} = Localize.Unit.Math.mult(u, 3)
iex> result.value
15
iex> Localize.Unit.Math.mult(3, u) == {:ok, result}
true
```

When multiplying two units of **different** dimensions, a compound unit is produced:

```elixir
iex> m = Localize.Unit.new!(2, "meter")
iex> s = Localize.Unit.new!(3, "second")
iex> {:ok, result} = Localize.Unit.Math.mult(m, s)
iex> result.name
"meter-second"
iex> result.value
6
```

When multiplying two units of the **same** dimension, the second operand is first converted to the first operand's unit, then the result is consolidated into a squared (or higher-power) form. So `millimeter * meter` becomes `square-millimeter` — not `millimeter-meter`:

```elixir
iex> a = Localize.Unit.new!(2, "millimeter")
iex> b = Localize.Unit.new!(3, "meter")
iex> {:ok, result} = Localize.Unit.Math.mult(a, b)
iex> result.name
"square-millimeter"
iex> result.value
6000.0
```

The same applies across different base units in the same category (e.g. `foot * meter` → `square-foot`).

Units of one kind cancel across a rate, in a product and in a quotient:

```elixir
iex> speed = Localize.Unit.new!(60, "mile-per-hour")
iex> {:ok, distance} = Localize.Unit.Math.mult(speed, Localize.Unit.new!(30, "minute"))
iex> {distance.value, distance.name}
{30.0, "mile"}
iex> trip = Localize.Unit.new!(400, "kilometer")
iex> {:ok, fuel} = Localize.Unit.Math.mult(trip, Localize.Unit.new!(7, "liter-per-100-kilometer"))
iex> {fuel.value, fuel.name}
{28.0, "liter"}
```

### Division

Divide a unit by a scalar or by another unit, or a scalar by a unit.

Scalar division:

```elixir
iex> u = Localize.Unit.new!(10, "meter")
iex> {:ok, result} = Localize.Unit.Math.div(u, 2)
iex> result.value
5.0
```

A number divided by a unit is of the inverse unit:

```elixir
iex> spacing = Localize.Unit.new!(6, "meter")
iex> {:ok, result} = Localize.Unit.Math.div(12, spacing)
iex> {result.value, result.name}
{2.0, "per-meter"}
```

When dividing two units of **different** dimensions, a per-expression is produced:

```elixir
iex> distance = Localize.Unit.new!(100, "meter")
iex> time = Localize.Unit.new!(10, "second")
iex> {:ok, speed} = Localize.Unit.Math.div(distance, time)
iex> speed.name
"meter-per-second"
iex> speed.value
10.0
```

When dividing two units of the **same** dimension, the second operand is first converted to the first operand's unit, the values cancel, and the result is returned as a bare dimensionless scalar:

```elixir
iex> km = Localize.Unit.new!(10, "kilometer")
iex> m = Localize.Unit.new!(2, "meter")
iex> {:ok, ratio} = Localize.Unit.Math.div(km, m)
iex> ratio
5000.0
```

### Simplifying a product or quotient

Units of different quantities do not cancel when they are multiplied or divided, even where their parts would. `Localize.Unit.Math.simplify/1` reduces them to SI base units, and to `newton`, `joule`, `watt` and the like for a quantity that has such a unit:

```elixir
iex> energy = Localize.Unit.new!(6, "joule")
iex> force = Localize.Unit.new!(2, "newton")
iex> {:ok, quotient} = Localize.Unit.Math.div(energy, force)
iex> quotient.name
"joule-per-newton"
iex> {:ok, distance} = Localize.Unit.Math.simplify(quotient)
iex> {distance.value, distance.name}
{3.0, "meter"}
```

A unit stays as it is where the result would not have fewer parts, as for `kilometer-per-minute`, and where CLDR lists it as a unit, such as `kilowatt-hour` or `mile-per-gallon`. The exception is `newton-meter`, which becomes `joule`, so do not simplify a torque.

### Powers and roots

`Localize.Unit.Math.pow/2` raises the value and the unit to a whole power, and `sqrt/1` and `cbrt/1` take the root of both. A negative exponent gives the inverse of the power:

```elixir
iex> speed = Localize.Unit.new!(10, "meter-per-second")
iex> {:ok, squared} = Localize.Unit.Math.pow(speed, 2)
iex> {squared.value, squared.name}
{100, "square-meter-per-square-second"}
iex> {:ok, root} = Localize.Unit.Math.sqrt(squared)
iex> {root.value, root.name}
{10.0, "meter-per-second"}
iex> {:ok, inverse} = Localize.Unit.Math.pow(speed, -2)
iex> {inverse.value, inverse.name}
{0.01, "square-second-per-square-meter"}
```

### Comparing and combining two units

`Localize.Unit.Math.min/2` and `max/2` return the smaller and the larger of two units of one quantity, as it was given:

```elixir
iex> mile = Localize.Unit.new!(1, "mile")
iex> kilometer = Localize.Unit.new!(1, "kilometer")
iex> {:ok, longer} = Localize.Unit.Math.max(mile, kilometer)
iex> longer.name
"mile"
```

`mod/2` is what is left after taking the second unit from the first a whole number of times, and `hypot/2` the hypotenuse of a right triangle with the two sides. Both answer in the unit of the first. `atan2/2` is the angle in radians to the point with the second as its x and the first as its y:

```elixir
iex> {:ok, left} = Localize.Unit.Math.mod(Localize.Unit.new!(135, "minute"), Localize.Unit.new!(1, "hour"))
iex> {left.value, left.name}
{15.0, "minute"}
iex> east = Localize.Unit.new!(3, "kilometer")
iex> north = Localize.Unit.new!(4000, "meter")
iex> {:ok, distance} = Localize.Unit.Math.hypot(east, north)
iex> {distance.value, distance.name}
{5.0, "kilometer"}
iex> Localize.Unit.Math.atan2(north, east)
{:ok, 0.9272952180016122}
```

### Trigonometry, exponentials and logarithms

`Localize.Unit.Math` has `sin/1`, `cos/1`, `tan/1` and their inverses, the hyperbolic functions, `exp/1`, `ln/1`, `log/1` and `log2/1`. Each takes a unit without a physical dimension, or a number, and returns a number. An angle is taken in radians whatever unit it is in, and a ratio as the plain ratio:

```elixir
iex> Localize.Unit.Math.sin(Localize.Unit.new!(90, "degree"))
{:ok, 1.0}
iex> Localize.Unit.Math.log(Localize.Unit.new!(1, "meter-per-kilometer"))
{:ok, -3.0}
iex> Localize.Unit.Math.log(1000)
{:ok, 3.0}
```

`Localize.Unit.dimensionless?/1` tells whether a unit is one these functions take:

```elixir
iex> Localize.Unit.dimensionless?("percent")
true
iex> Localize.Unit.dimensionless?("meter")
false
```

### Negation and inversion

```elixir
iex> u = Localize.Unit.new!(5, "meter")
iex> {:ok, neg} = Localize.Unit.Math.negate(u)
iex> neg.value
-5

iex> speed = Localize.Unit.new!(4, "meter-per-second")
iex> {:ok, inv} = Localize.Unit.Math.invert(speed)
iex> inv.name
"second-per-meter"
iex> inv.value
0.25
```

## Operator syntax

`use Localize.Unit.Operators` overrides `+`, `-`, `*`, and `/` within the calling module so that unit arithmetic reads naturally. Standard Elixir operators are preserved for non-unit types.

```elixir
defmodule MyApp.Physics do
  use Localize.Unit.Operators

  def speed(distance, time), do: distance / time

  def momentum(mass, velocity), do: mass * velocity
end

km = Localize.Unit.new!(1, "kilometer")
m  = Localize.Unit.new!(500, "meter")

km + m          #=> %Localize.Unit{value: 1.5, name: "kilometer"}
km - m          #=> %Localize.Unit{value: 0.5, name: "kilometer"}
km * 3          #=> %Localize.Unit{value: 3, name: "kilometer"}
3 * km          #=> %Localize.Unit{value: 3, name: "kilometer"}
km / 2          #=> %Localize.Unit{value: 0.5, name: "kilometer"}
2 / km          #=> %Localize.Unit{value: 2.0, name: "per-kilometer"}

dist = Localize.Unit.new!(100, "meter")
time = Localize.Unit.new!(10, "second")
dist / time     #=> %Localize.Unit{value: 10.0, name: "meter-per-second"}
dist * time     #=> %Localize.Unit{value: 1000, name: "meter-second"}

# Standard operators still work for non-unit types
2 + 3           #=> 5
10 / 2          #=> 5.0
```

The operators raise on error (matching the bang convention) so they can be chained in expressions without unwrapping tuples. Errors from incompatible unit conversions surface as raised exceptions.

## Supported unit categories

Units are organized into the categories CLDR defines, which `Localize.Unit.unit_category/1` returns for a unit and `Localize.Unit.known_categories/0` lists in full. Common categories and representative units:

| Category | Example units |
|---|---|
| `length` | meter, kilometer, foot, mile, inch, yard, nautical-mile |
| `mass` | kilogram, gram, pound, ounce, stone, ton |
| `duration` | second, minute, hour, day, week |
| `year-duration` | month, year, decade, century |
| `temperature` | celsius, fahrenheit, kelvin |
| `area` | square-meter, square-kilometer, hectare, acre |
| `volume` | liter, milliliter, cubic-meter, gallon, cup, pint |
| `speed` | meter-per-second, kilometer-per-hour, mile-per-hour |
| `energy` | joule, kilowatt-hour |
| `power` | watt, kilowatt, megawatt |
| `pressure` | pascal, bar, atmosphere, inch-ofhg |
| `frequency` | hertz, kilohertz, megahertz, gigahertz |
| `force` | newton, kilogram-force, pound-force |
| `portion` | percent, permille, permyriad, part-per-1e6 |
| `concentration` | milligram-ofglucose-per-deciliter |
| `consumption` | liter-per-100-kilometer, liter-per-kilometer |
| `consumption-inverse` | mile-per-gallon, mile-per-gallon-imperial |
| `acceleration` | meter-per-square-second, g-force |

## Custom units

`Localize.Unit.define_unit/2` registers user-defined units at runtime via the `Localize.Unit.CustomRegistry`. Custom units participate in conversion, formatting, arithmetic, and parsing alongside built-in CLDR units. Hyphenated names ("double-cubit") are supported — a registered name matches wholesale before the unit grammar interprets hyphens as compound separators, just as CLDR's own hyphenated identifiers ("g-force", "kilowatt-hour") do.

### Linear custom units

Most custom units are linear conversions of the form `base_value = value * factor + offset`. Register them with a `:base_unit`, `:factor`, and `:category`:

```elixir
iex> Localize.Unit.define_unit("smoot", %{
...>   base_unit: "meter",
...>   factor: 1.7018,
...>   category: "length"
...> })
:ok

iex> {:ok, unit} = Localize.Unit.new(3, "smoot")
iex> {:ok, meters} = Localize.Unit.convert(unit, "meter")
iex> Float.round(meters.value, 4)
5.1054
```

Custom units automatically support SI prefixes (`kilosmoot`, `millismoot`) and power prefixes (`square-smoot`, `cubic-smoot`).

#### Definition fields

* `:base_unit` (required) — the CLDR unit this converts to (e.g., `"meter"`, `"kilogram"`, `"second"`).

* `:factor` (required) — the conversion multiplier: `1 custom_unit = factor × base_unit`.

* `:offset` (optional) — additive offset for the conversion. Defaults to `0.0`.

* `:category` (required) — the unit category (e.g., `"length"`, `"mass"`). Any non-empty string is accepted, allowing domain-specific categories like `"mass-density"` or `"thermal-conductivity"`.

* `:display` (optional) — locale-specific display patterns. A nested map of `locale => style => plural_patterns`:

```elixir
Localize.Unit.define_unit("smoot", %{
  base_unit: "meter",
  factor: 1.7018,
  category: "length",
  display: %{
    en: %{
      long: %{one: "{0} smoot", other: "{0} smoots"}
    }
  }
})
```

### Nonlinear custom units (special conversions)

Some scales cannot be expressed as a linear factor — for example, decibels (logarithmic), wire gauges (exponential), and density hydrometers (reciprocal). These are registered with `factor: :special` and a pair of `{module, function}` tuples that implement the forward and inverse conversions.

#### Building a conversion module

A conversion module provides two public functions of arity 1:

* A **forward** function that converts from the custom scale reading to the base unit value.

* An **inverse** function that converts from the base unit value back to the custom scale reading.

For example, a module for the Baumé hydrometer scale (which measures liquid density):

```elixir
defmodule MyApp.BaumeConversion do
  @baumeconst 145.0
  @g_per_cm3_to_kg_per_m3 1000.0

  @doc "Baumé degrees to kg/m³."
  @spec forward(number()) :: float()
  def forward(degrees) do
    @baumeconst / (@baumeconst - degrees) * @g_per_cm3_to_kg_per_m3
  end

  @doc "kg/m³ to Baumé degrees."
  @spec inverse(number()) :: float()
  def inverse(kg_per_m3) do
    g_cm3 = kg_per_m3 / @g_per_cm3_to_kg_per_m3
    @baumeconst - @baumeconst / g_cm3
  end
end
```

#### Registering a special conversion

Register the unit with `factor: :special` and `:forward` / `:inverse` keys pointing to the conversion functions:

```elixir
iex> Localize.Unit.define_unit("baume", %{
...>   base_unit: "kilogram-per-cubic-meter",
...>   factor: :special,
...>   category: "mass-density",
...>   forward: {MyApp.BaumeConversion, :forward},
...>   inverse: {MyApp.BaumeConversion, :inverse}
...> })
:ok

iex> {:ok, unit} = Localize.Unit.new(10, "baume")
iex> {:ok, density} = Localize.Unit.convert(unit, "kilogram-per-cubic-meter")
iex> Float.round(density.value, 1)
1074.1
```

The conversion pipeline calls the forward function to go from the custom scale to the base unit, then applies standard factor-based conversion to reach the target unit. For the reverse direction, it converts to the base unit first, then calls the inverse function.

#### Definition fields for special conversions

* `:base_unit` (required) — the CLDR unit that the forward function produces (e.g., `"kelvin"` for temperature scales, `"meter"` for wire gauges).

* `:factor` (required) — must be the atom `:special`.

* `:category` (required) — the unit category.

* `:forward` (required) — a `{module, function_name}` tuple. The function must be exported with arity 1, accepting a number and returning the base unit value as a float.

* `:inverse` (required) — a `{module, function_name}` tuple. The function must be exported with arity 1, accepting a base unit value and returning the custom scale reading as a float.

* `:display` (optional) — locale-specific display patterns, same as linear units.

#### Validation

When registering a special conversion, the registry verifies that:

* The module is loaded and the function is exported with arity 1 (for both `:forward` and `:inverse`).

* The `:base_unit` is a valid CLDR base unit.

* The `:category` is a non-empty string.

### Batch registration

For bulk loading, `Localize.Unit.CustomRegistry.register_batch/1` accepts a map of `%{name => definition}` and writes the units together, so a reader sees all of them or none. A definition that fails validation is left out, and `{:ok, count}` counts the units registered. Registrations, single or batched, go through the registry's process, which `Localize.Supervisor` starts, so concurrent ones are all kept:

```elixir
Localize.Unit.CustomRegistry.register_batch(%{
  "smoot" => %{base_unit: "meter", factor: 1.7018, category: "length"},
  "cubit" => %{base_unit: "meter", factor: 0.4572, category: "length"}
})
```

### Loading from files

`Localize.Unit.load_custom_units/1` loads definitions from an `.exs` file that evaluates to a list of definition maps (each with a `:unit` key):

```elixir
Localize.Unit.load_custom_units("priv/custom_units.exs")
```

## Options reference

### `Localize.Unit.to_string/2`

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `:locale` | atom, string, or `LanguageTag` | `Localize.get_locale()` | Locale for unit names and number formatting. |
| `:format` | atom | `:long` | Display format: `:long`, `:short`, or `:narrow`. |

### `Localize.Unit.new/3`

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `:usage` | string | `nil` | Usage context for measurement system preferences (e.g., `"person-height"`, `"road"`). |

### `Localize.Unit.convert_measurement_system/2`

| Argument | Type | Description |
|----------|------|-------------|
| `unit` | `Localize.Unit.t()` | Unit with a value to convert. |
| `system` | atom | Target measurement system: `:metric`, `:us`, or `:uk`. |
