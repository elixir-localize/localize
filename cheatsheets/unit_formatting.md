# Unit formatting cheatsheet

## Creating units

```elixir
{:ok, unit} = Localize.Unit.new(42, "meter")
unit = Localize.Unit.new!(42, "meter")          # bang variant

{:ok, unit} = Localize.Unit.new(3.14, "kilogram")
{:ok, unit} = Localize.Unit.new(Decimal.new("99.99"), "liter")
{:ok, unit} = Localize.Unit.new("meter")         # no value (for display names)
```

## Unit naming

### Simple units

```text
meter, kilometer, foot, mile, inch, yard
kilogram, gram, pound, ounce, stone
second, minute, hour, day, week, month, year
celsius, fahrenheit, kelvin
liter, milliliter, gallon, cup, pint
```

### SI prefixes

```elixir
Localize.Unit.new!(1, "kilometer")      # kilo-
Localize.Unit.new!(1, "centimeter")     # centi-
Localize.Unit.new!(1, "millisecond")    # milli-
Localize.Unit.new!(1, "megawatt")       # mega-
```

### Powers

```elixir
Localize.Unit.new!(100, "square-meter")
Localize.Unit.new!(5, "cubic-meter")
```

### Compound units (per-expressions)

```elixir
Localize.Unit.new!(60, "mile-per-hour")
Localize.Unit.new!(1000, "kilogram-per-cubic-meter")
```

## Formatting

### Format styles

| Style | Example (42 meters, `:en`) | Example (100 km, `:de`) |
|---|---|---|
| `:long` (default) | `"42 meters"` | `"100 Kilometer"` |
| `:short` | `"42 m"` | `"100 km"` |
| `:narrow` | `"42m"` | `"100 km"` |

```elixir
unit = Localize.Unit.new!(42, "meter")
Localize.Unit.to_string(unit, format: :long)    #=> {:ok, "42 meters"}
Localize.Unit.to_string(unit, format: :short)   #=> {:ok, "42 m"}
Localize.Unit.to_string(unit, format: :narrow)  #=> {:ok, "42m"}
```

### Locale-specific output

```elixir
unit = Localize.Unit.new!(2.5, "kilogram")
Localize.Unit.to_string(unit, locale: :en)   #=> {:ok, "2.5 kilograms"}
Localize.Unit.to_string(unit, locale: :de)   #=> {:ok, "2,5 Kilogramm"}
Localize.Unit.to_string(unit, locale: :fr)   #=> {:ok, "2,5 kilogrammes"}
```

### Plural-aware patterns

```elixir
Localize.Unit.to_string(Localize.Unit.new!(1, "kilometer"))
#=> {:ok, "1 kilometer"}

Localize.Unit.to_string(Localize.Unit.new!(5.5, "kilometer"))
#=> {:ok, "5.5 kilometers"}
```

### Compound unit formatting

```elixir
speed = Localize.Unit.new!(60, "mile-per-hour")
Localize.Unit.to_string(speed)                   #=> {:ok, "60 miles per hour"}
Localize.Unit.to_string(speed, format: :short)   #=> {:ok, "60 mph"}

density = Localize.Unit.new!(1000, "kilogram-per-cubic-meter")
Localize.Unit.to_string(density, format: :short) #=> {:ok, "1,000 kg/m³"}
```

## Conversion

```elixir
{:ok, km} = Localize.Unit.new(1, "kilometer")
{:ok, m} = Localize.Unit.convert(km, "meter")
m.value  #=> 1000.0

{:ok, c} = Localize.Unit.new(100, "celsius")
{:ok, f} = Localize.Unit.convert(c, "fahrenheit")
Float.round(f.value, 1)  #=> 212.0

{:ok, mph} = Localize.Unit.new(60, "mile-per-hour")
{:ok, mps} = Localize.Unit.convert(mph, "meter-per-second")
Float.round(mps.value, 2)  #=> 26.82
```

### Measurement system conversion

```elixir
{:ok, meters} = Localize.Unit.new(1000, "meter")
{:ok, result} = Localize.Unit.convert_measurement_system(meters, :us)
result.name  #=> "mile"
```

| System | Region | Example preferences |
|---|---|---|
| `:metric` | International | kilometer, kilogram, celsius |
| `:us` | United States | mile, pound, fahrenheit |
| `:uk` | United Kingdom | mile, stone, celsius |

### Humanizing (auto-scaling to the expected unit)

```elixir
# One call for any unit kind
Localize.Unit.new!(1_500_000, "byte")
|> Localize.Unit.to_string!(humanize: true, format: :narrow)
#=> "1.5MB"

Localize.Unit.new!(2_500_000, "hertz")
|> Localize.Unit.to_string!(humanize: true, format: :narrow)
#=> "2.5MHz"

Localize.Unit.new!(1_500, "meter")
|> Localize.Unit.to_string!(humanize: true, locale: :de)
#=> "1,5 Kilometer"

# Struct-level scaling for bit/byte/hertz/watt units
{:ok, unit} = Localize.Unit.new(1_048_576, "byte")
{:ok, humanized} = Localize.Unit.humanize(unit, system: :iec)
{humanized.name, humanized.value}  #=> {"mebibyte", 1.0}
```

| Option | Values | Notes |
|---|---|---|
| `:humanize` | `true`, `false` (default) | On `to_string/2`: bit/byte/hertz/watt units scale through the prefix ladder, all others use usage-based preferences |
| `:system` | `:si` (default), `:iec` | `:si` scales by 1000 (kilobyte, megahertz, ...); `:iec` by 1024 (kibibyte, mebibyte, ...) — bits and bytes only |

## Arithmetic

### Addition and subtraction

```elixir
a = Localize.Unit.new!(1, "kilometer")
b = Localize.Unit.new!(500, "meter")
{:ok, sum} = Localize.Unit.Math.add(a, b)
{sum.name, sum.value}  #=> {"kilometer", 1.5}
```

### Multiplication

```elixir
# Scalar
u = Localize.Unit.new!(5, "meter")
{:ok, result} = Localize.Unit.Math.mult(u, 3)
result.value  #=> 15

# Different dimensions produce a compound unit
m = Localize.Unit.new!(2, "meter")
s = Localize.Unit.new!(3, "second")
{:ok, compound} = Localize.Unit.Math.mult(m, s)
compound.name  #=> "meter-second"

# Same dimension: operand 2 is aligned to operand 1, then squared
a = Localize.Unit.new!(2, "millimeter")
b = Localize.Unit.new!(3, "meter")
{:ok, area} = Localize.Unit.Math.mult(a, b)
area.name   #=> "square-millimeter"
area.value  #=> 6000.0
```

### Division

```elixir
# Different dimensions produce a per-expression
distance = Localize.Unit.new!(100, "meter")
time = Localize.Unit.new!(10, "second")
{:ok, speed} = Localize.Unit.Math.div(distance, time)
speed.name   #=> "meter-per-second"
speed.value  #=> 10.0

# Same dimension: cancels to a bare dimensionless scalar
km = Localize.Unit.new!(10, "kilometer")
m = Localize.Unit.new!(2, "meter")
{:ok, ratio} = Localize.Unit.Math.div(km, m)
ratio  #=> 5000.0

# A number divided by a unit is of the inverse unit
{:ok, inverse} = Localize.Unit.Math.div(12, Localize.Unit.new!(6, "meter"))
inverse.name   #=> "per-meter"
inverse.value  #=> 2.0
```

### Powers and roots

```elixir
speed = Localize.Unit.new!(10, "meter-per-second")
{:ok, squared} = Localize.Unit.Math.pow(speed, 2)
{squared.name, squared.value}  #=> {"square-meter-per-square-second", 100}

{:ok, root} = Localize.Unit.Math.sqrt(squared)
{root.name, root.value}  #=> {"meter-per-second", 10.0}
```

### Simplifying

```elixir
{:ok, quotient} = Localize.Unit.Math.div(Localize.Unit.new!(6, "joule"), Localize.Unit.new!(2, "newton"))
quotient.name  #=> "joule-per-newton"

{:ok, distance} = Localize.Unit.Math.simplify(quotient)
{distance.name, distance.value}  #=> {"meter", 3.0}
```

### Two units of one quantity

```elixir
{:ok, left} = Localize.Unit.Math.mod(Localize.Unit.new!(135, "minute"), Localize.Unit.new!(1, "hour"))
{left.name, left.value}  #=> {"minute", 15.0}

{:ok, side} = Localize.Unit.Math.hypot(Localize.Unit.new!(3, "kilometer"), Localize.Unit.new!(4000, "meter"))
{side.name, side.value}  #=> {"kilometer", 5.0}
```

### Negation and inversion

```elixir
u = Localize.Unit.new!(5, "meter")
{:ok, neg} = Localize.Unit.Math.negate(u)
neg.value  #=> -5

speed = Localize.Unit.new!(4, "meter-per-second")
{:ok, inv} = Localize.Unit.Math.invert(speed)
inv.name   #=> "second-per-meter"
inv.value  #=> 0.25
```

## Operator syntax

`use Localize.Unit.Operators` overrides `+`, `-`, `*`, `/` for units within the calling module:

```elixir
defmodule MyApp.Example do
  use Localize.Unit.Operators

  def run do
    km = Localize.Unit.new!(1, "kilometer")
    m  = Localize.Unit.new!(500, "meter")

    km + m       #=> %Unit{value: 1.5, name: "kilometer"}
    km - m       #=> %Unit{value: 0.5, name: "kilometer"}
    km * 3       #=> %Unit{value: 3, name: "kilometer"}
    3 * km       #=> %Unit{value: 3, name: "kilometer"}
    km / 2       #=> %Unit{value: 0.5, name: "kilometer"}
    2 / km       #=> %Unit{value: 2.0, name: "per-kilometer"}

    dist = Localize.Unit.new!(100, "meter")
    time = Localize.Unit.new!(10, "second")
    dist / time  #=> %Unit{value: 10.0, name: "meter-per-second"}

    # Standard operators still work
    2 + 3        #=> 5
  end
end
```

## Common options

| Option | Values | Default |
|---|---|---|
| `:locale` | atom, string, `LanguageTag` | `Localize.get_locale()` |
| `:format` | `:long`, `:short`, `:narrow` | `:long` |

## Unit categories

| Category | Example units |
|---|---|
| Length | meter, kilometer, foot, mile, inch, yard |
| Mass | kilogram, gram, pound, ounce, stone |
| Duration | second, minute, hour, day, week, month, year |
| Temperature | celsius, fahrenheit, kelvin |
| Area | square-meter, hectare, acre |
| Volume | liter, milliliter, cubic-meter, gallon, cup |
| Speed | meter-per-second, kilometer-per-hour, mile-per-hour |
| Energy | joule, kilowatt-hour |
| Power | watt, kilowatt, megawatt |
| Pressure | pascal, bar, atmosphere |
| Frequency | hertz, kilohertz, megahertz |
