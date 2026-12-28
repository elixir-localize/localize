# Armenian (hy) date intervals are day-first beside year-first dates

CLDR 49 made Armenian's long and medium Gregorian dates, and its `yMMMd`, year-first (CLDR-19616). The full date and `yMMMEd` were year-first already. The `yMMMd` and `yMMMEd` interval formats were left day-first, so a date range is written in another order than either of its dates is written alone.

## Data

In CLDR 49.1, and at `main` 3d06507974, `common/main/hy.xml`, Gregorian calendar.

The date formats:

| Line | Item | CLDR 48 | CLDR 49 |
|---|---|---|---|
| 1807 | full `dateFormat` | `y թ. MMMM d, EEEE` | the same |
| 1813 | long `dateFormat` | `dd MMMM, y թ.` | `y թ. MMMM d` |
| 1819 | medium `dateFormat` | `dd MMM, y թ.` | `y թ. MMM d` |
| 1958 | `yMMMd` | `d MMM, y թ.` | `y թ. MMM d` |
| 1959 | `yMMMEd` | `y թ. MMM d, E` | the same |

The interval formats, the same in CLDR 48 and 49:

| Line | Item | Greatest difference | Pattern | Order |
|---|---|---|---|---|
| 2021 | `GyMMMd` | `d` | `G y թ. MMM dd–dd` | year first |
| 2108 | `yMMM` | `M` | `y թ. MMM – MMM` | year first |
| 2112 | `yMMMd` | `d` | `dd–dd MMM, y թ.` | day first |
| 2113 | `yMMMd` | `M` | `dd MMM – dd MMM, y թ.` | day first |
| 2114 | `yMMMd` | `y` | `dd MMM, y թ․ – dd MMM, y թ.` | day first |
| 2117 | `yMMMEd` | `d` | `E, d MMM – E, d MMM, y թ.` | day first |
| 2118 | `yMMMEd` | `M` | `E, d MMM – E, d MMM, y թ.` | day first |
| 2119 | `yMMMEd` | `y` | `E, d MMM, y – E, d MMM, y թ.` | day first |

## What goes wrong

From ICU4C 79.1:

| Skeleton | Dates | Output |
|---|---|---|
| `yMMMd` | 16 June 2026 | "2026 թ. հնս 16" |
| `yMMMd` | 16 to 20 June 2026 | "16–20 հնս, 2026 թ." |
| `yMMMd` | 16 June to 20 August 2026 | "16 հնս – 20 օգս, 2026 թ." |
| `yMMMEd` | 16 June 2026 | "2026 թ. հնս 16, երք" |
| `yMMMEd` | 16 to 20 June 2026 | "երք, 16 հնս – շբթ, 20 հնս, 2026 թ." |

## Two marks after the year

The year's abbreviation is written "թ." with a full stop in 27 Gregorian patterns, the standard formats among them, and "թ․" with U+2024 ONE DOT LEADER in 17 (11 in CLDR 48). The two look alike and are different characters. Three interval patterns have one of each: line 2114 above, and lines 2022 and 2024, `G y թ․ MMM dd – G y թ. MMM dd`. The long date is "2026 թ. հունիսի 16" with the full stop, and the skeleton `yMMMMd` writes the same date with the leader.

Line 2119 leaves the abbreviation out after the first year: "երք, 16 հնս, 2026 – ուր, 20 օգս, 2027 թ.".

## Suggested fix

The interval formats in the order of the dates:

* **`yMMMd`, `d`** — `y թ. MMM d–d`.

* **`yMMMd`, `M`** — `y թ. MMM d – MMM d`.

* **`yMMMd`, `y`** — `y թ. MMM d – y թ. MMM d`.

* **`yMMMEd`, `d` and `M`** — `y թ. MMM d, E – MMM d, E`.

* **`yMMMEd`, `y`** — `y թ. MMM d, E – y թ. MMM d, E`.

One mark after "թ" throughout, whichever the Armenian vetters prefer.

[CLDR-19912](https://unicode-org.atlassian.net/browse/CLDR-19912) reports a different fault in `hy`, the second year missing from the `GyMMMEd` interval for `G`.
