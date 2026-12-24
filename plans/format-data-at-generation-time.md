# Format data at generation time

**Status:** in progress, 2026-12-25

All tasks but the publish are done; the regenerated data waits on Kip's publish of `v49.1.0`.

A review of the number, date, time and interval formats (2026-12-25) found locale-derived work done on every call, or cached at runtime, that depends on nothing but the locale data. Work of that kind belongs in the data pipeline, where it is done once per locale, and the runtime cache that held it can go. Work that depends on a caller's input (a pattern string, a skeleton, an `-u-hc-` override, a width adjustment) stays at runtime.

## Findings

Measured on `en`, Elixir 1.20.5, OTP 29.2.1.

| What | Today | Decision |
|---|---|---|
| Locale number data (system name, symbols, standard formats, minimum grouping) | `FormatCache` entry per locale and system; a hit is 369 ns, the cost of copying the entry out of ETS | Generated per locale and number system; read from the locale data, which copies nothing. The cache remains only for data generated before, and while a locale transformer is configured. |
| Number pattern metadata | `FormatCache`; 10.7 µs to compile, 278 ns from the cache | All locales hold 63 distinct patterns, 77 KB compiled. Generated into a supplemental table read once; the cache stays for patterns a caller writes. |
| Date-time pattern tokens | `FormatCache`; 0.4 to 1.4 µs to tokenize, 152 ns from the cache | Kept. 6,518 distinct strings, 4.3 MB tokenized, for about 150 ns, and patterns adjusted at runtime need the cache anyway. |
| Matching a skeleton absent from `availableFormats` | Not cached: 28 to 81 µs a match, 38 to 107 µs for `Localize.DateTime.to_string/2` | Results cached in `FormatCache` per locale data, calendar and skeleton. An index of the candidates by field set was tried and dropped: it added 465 KB, about a fifth, to every loaded locale, which the test suite's literal memory could not hold, to speed only a first match. |
| The skeleton of a standard date format (`Localize.Interval`) | Derived from the pattern on every interval | Generated beside `date_formats`. |
| The zone fields of a standard time format (`Localize.Time`) | Two regexes over the pattern on every `Localize.Time.to_string/2`, about 12% of it | Generated beside `time_formats`. |

## Shape of the work

A configured `Localize.Locale.Transformer` sees reads, not generated data, so with one configured the readers of the number data and the standard format skeletons derive them from reads, as before.

Each generated value has a runtime fallback that computes it, as `available_format_tokens` has, so code and data can be read in either order during development, and a change to the derivation is a change to one function that both the pipeline and the fallback call.

All the locale data changes land in one data regeneration, in the release that adopts CLDR 49.1.

## Tasks

* [ ] **Publish the regenerated locale data** — `mix localize.publish_locales` replaces the unreleased `v49.1.0`; CI compares the committed hash manifest with the published one until then.

### Abandoned

* [x] **Skeleton candidate index** — tried and dropped: it grew every loaded locale by about a fifth to speed only the first match of a skeleton, which the match cache already keeps.

### Done

* [x] **Skeleton match cache** — `Match.best_match/3`, `best_interval_match/3` and `subset_match/3` keep their result in `FormatCache`, keyed by the locale data's id, the calendar and the skeleton after `j`, `J` and `C` are replaced.

* [x] **Number pattern table** — the metadata of every pattern in the locale data, generated into a supplemental file; `Formatter.Decimal.metadata/1` reads it before the cache.

* [x] **Number data per system** — each locale's resolved number data per number system, generated into the locale data; `Options` reads it in place of `FormatCache`.

* [x] **Standard format skeletons** — the derived skeleton of each standard date format and the zoneless skeleton of each standard time format, generated beside `date_formats` and `time_formats`.

* [x] **Regenerate the locale data** — all 657 locales and the hash manifest.
