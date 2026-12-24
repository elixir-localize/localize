# Unit data reads

**Status:** implemented (v1.16.0), 2026-12-25

All three tasks are done; the change ships in 1.16.0 with `plans/locale-data-transformer.md`, and the status becomes implemented then.

`Localize.Unit.to_string/2`, `to_parts/2`, `to_range_string/3`, `to_range_parts/3` and `grammatical_gender/2` all start from `load_unit_data/2` in `Localize.Unit.Formatter`, which reads the locale's whole `[:units]` tree (all three styles, 705 strings in `en`) and keeps one style of it. A format needs only the patterns of the units it writes and, for a compound, a few compound patterns. Kip asked (2026-12-24) why the whole tree is read; this is the answer and the change.

## Why the whole tree is read

* **Reading `[:units]` and not `[:units, style]` has no reason.** The function picks the style out with `Map.get/2` straight after the read.

* **Reading a whole style has one: the formatter does not know a unit's category.** Locale data keys a unit under its CLDR category, `[:units, :short, :mass, :microgram]`, and the formatter has only the unit's name. Every lookup (`direct_unit_formats/2`, `find_per_unit_pattern/4`) therefore scans the style's 24 categories with `Enum.find_value/2` until one holds the name. One lookup is a call to `find_unit_formats/2`, which looks up the unit, then the unit a display alias names and the base of a suffixed unit (`year-person` to `year`); a per compound adds the denominator and its per-unit pattern, a product adds each factor. A plain `12 µg` makes 21 category probes.

* **The category is static.** Across all 657 locales, each of the 272 unit keys sits under the same category in every locale and every style, and no key sits under two. The category is CLDR's unit type prefix (`mass-microgram`), not locale data.

## Cost today

Warm `:en`, short style, OTP 29.2.1:

| Measure | Time |
|---|---|
| `Localize.Locale.get/2` of one path | 150–160 ns |
| one scan for `:microgram` / `:second` | 165 / 327 ns |
| `to_string` of `12 µg` | 9.7 µs |
| `to_string` of `3 m/s` | 9.6 µs |
| `to_string` of `3 ft/s` (composed per) | 16.1 µs |
| `to_string` of `3 kWh` | 10.5 µs |

The scans are about 5–8% of a plain format (`mix profile.tprof`: `direct_unit_formats/2` and its `Enum.find_value/3` callback 42,021 calls in 2,001 formats). Most of the time was number formatting, where the options were validated twice per unit format (`validate_options/2` 4,002 calls, about 2.5 µs each); that is fixed (below).

## The change

* **A static unit-to-category map.** `Localize.Unit.Data.unit_category/1` maps each unit key to its category. A CLDR unit identifier is `category-unit` (`energy-kilowatt-hour`), so the map is built at compile time from the valid identifiers `unit_data.etf` already holds, and no new data file is needed (the plan first proposed `unit_categories.etf`). A test checks that every unit in every available locale is filed under the category the map gives; 657 locales agree, `:compound` and `:coordinate` (compass directions) aside.

* **One read per thing needed.** The formatter stops carrying a style tree. `units_item/2` reads `[:units, style, category, unit]`; the compound patterns read `[:units, style, :compound, key]` (`:per`, `:times`, the prefix and power keys), so every read has the same shape. `find_unit_formats/2`, `find_per_unit_pattern/4`, `denominator_nouns/2`, `product_nouns/2` and the compound helpers take the tag and style instead of `unit_data`. A unit with no category in the map has no locale data and is the same miss it is today.

* **What it costs.** One narrow read (about 160 ns) replaces one scan (165–327 ns), and the initial whole-tree read goes, so a plain format makes one or two reads where it made one read and 21 probes. The four formats above are benchmarked before and after; the change is kept only if none is slower (formatting is a hotspot).

* **What it does for a transformer.** With `plans/locale-data-transformer.md`, a transformer sees `[:units, :short, :mass, :microgram]` and its handful of patterns instead of the whole tree on every format. Both land in the same release, so no host transformer is written against the `[:units]` read.

* **Not changed.** `Localize.Unit.NameIndex` keeps reading the whole tree: it builds the parser's name index from every unit, once per locale, and caches it in `:persistent_term`. The stored shape of `:units` is unchanged, so no data version changes; flattening the category level out of the data was considered and rejected, because NameIndex reports a unit's category and the map gives the formatter direct reads without it.

## Tasks

### Done

* [x] **Category map** — `Localize.Unit.Data.unit_category/1`, built from the valid unit identifiers, with a test against every available locale. 2026-12-25.

* [x] **Narrow reads** — the formatter reads per unit and per compound pattern; `load_unit_data/2` became `units_source/2`, which reads nothing. Same output; 12 µg 6.8 to 6.2 µs, 3 ft/s 12.2 to 8.8, 3 kWh 7.3 to 6.2, 3 MJ 12.3 to 9.2, fr narrow 7.1 to 7.0. 2026-12-25.

* [x] **Number options validated once** — a unit format validated its number options twice, a unit range four times and a number range once per end; each now validates once and passes the `Localize.Number.Format.Options` struct on, and a mixed unit validates each distinct set of options once. 2026-12-25.
