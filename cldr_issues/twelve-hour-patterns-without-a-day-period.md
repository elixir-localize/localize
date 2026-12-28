# Twelve-hour patterns without a day period (fr_CM, ru, hu, es_AR, ia, af, bal_Latn, co)

**Status:** filed as [CLDR-19994](https://unicode-org.atlassian.net/browse/CLDR-19994), 2026-12-29

TR35 (tr35-dates.md, "Time Data") says that a format with `h` or `K` must also have a day period field, `a`, `b` or `B`. Twenty-eight patterns in eight locales have an `h` and none, so each time they write names two: "12:30" is half past midnight or half past noon.

## Data

In CLDR 49.1, and at `main` 3d06507974, `common/main`. These are all such patterns in the standard time formats, `availableFormats` and `intervalFormats` of every calendar.

The date and time formats:

| File | Lines | Calendar | Item | Pattern |
|---|---|---|---|---|
| `fr_CM.xml` | 49 | Gregorian | `Ehm` | `E h:mm` |
| `fr_CM.xml` | 50 | Gregorian | `Ehms` | `E h:mm:ss` |
| `fr_CM.xml` | 51 | Gregorian | `h` | `h` |
| `fr_CM.xml` | 52 | Gregorian | `hm` | `h:mm` |
| `fr_CM.xml` | 53 | Gregorian | `hms` | `h:mm:ss` |
| `fr_CM.xml` | 54 | Gregorian | `hmsv` | `h:mm:ss v` |
| `fr_CM.xml` | 55 | Gregorian | `hmv` | `h:mm v` |
| `es_AR.xml` | 234 | Gregorian | `hms` | `hh:mm:ss` |
| `bal_Latn.xml` | 2490 | Gregorian | `hm` | `h:mm` |
| `hu.xml` | 1823, 1827 | generic | `EBhm`, `Ehm` | `E h:mm` |
| `hu.xml` | 1824, 1829 | generic | `EBhms`, `Ehms` | `E h:mm:ss` |
| `ia.xml` | 1153, 1671 | generic, Gregorian | `hv` | `h v` |
| `co.xml` | 378 | generic | `Eh` | `E h 'ore'` (unconfirmed) |

The interval formats:

| File | Lines | Item | Greatest difference | Pattern |
|---|---|---|---|---|
| `ru.xml` | 2699 | `hm` | `a` | `hh:mm — hh:mm` |
| `fr_CM.xml` | 58 to 61 | `h` | `a`, `h` | `h – h` |
| `fr_CM.xml` | 62 to 66 | `hm` | `a`, `h`, `m` | `h:mm – h:mm` |
| `fr_CM.xml` | 67 to 71 | `hmv` | `a`, `h`, `m` | `h:mm – h:mm v` |
| `fr_CM.xml` | 72 to 75 | `hv` | `a`, `h` | `h – h v` |
| `af.xml` | 1978 | `Bhm` | `m` | `hh:mm–hh:mm` |

## What goes wrong

From ICU4C 79.1:

| Locale | Skeleton | Time | Output |
|---|---|---|---|
| `fr-CM` | `hm` | 00:30 | "12:30" |
| `fr-CM` | `hm` | 12:30 | "12:30" |
| `fr` | `hm` | 00:30 | "12:30 AM" |
| `es-AR` | `hms` | 00:30 | "12:30:00" |
| `es-AR` | `hms` | 12:30 | "12:30:00" |
| `es-AR` | `hm` | 12:30 | "12:30 p. m." |
| `ru` | `hm` | 10:30 to 14:30 | "10:30 — 02:30" |
| `fr-CM` | `hm` | 10:30 to 14:30 | "10:30 – 2:30" |

The Russian pattern is the one for an interval whose day period differs, and it is the one that leaves the day period out.

`fr_CM` has its own day period names, "mat." and "soir", so its data means to write them.

## Suggested fix

The day period where the locale's other twelve-hour formats have it:

* **`fr_CM`** — remove the items, so that they inherit from `fr`, whose patterns have an `a`.

* **`es_AR`** — `hh:mm:ss a`, or remove the item so that it inherits.

* **`ru`** — `h:mm a — h:mm a`, as its `hmv` has.

* **`hu`** — `E B h:mm` and `E B h:mm:ss` for `EBhm` and `EBhms`, and `E h:mm a` and `E h:mm:ss a` for `Ehm` and `Ehms`, as its Gregorian calendar has.

* **`ia`** — `h a v`.

* **`af`** — `hh:mm–hh:mm B`.

* **`bal_Latn`** — `h:mm a`, as its `hms` has.

* **`co`** — `E h a`.

A check in the Survey Tool for an `h` or `K` without an `a`, `b` or `B` would find them all.
