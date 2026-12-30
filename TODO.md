# TODO

Outstanding work on Localize. The design detail behind these items lives under [plans/](plans/); the shipped history is in [CHANGELOG.md](CHANGELOG.md), and the release standing is in [STATUS.md](STATUS.md).

## Open

* [ ] **Two gaps in the locale data** — a currency's own pattern and separators (the euro in `en-150`), and the names of old language codes (`sh`, `tw`), which are kept under the code that replaced them. Each needs the locale data generated and published again. [plans/conformance-testing.md](plans/conformance-testing.md).

* [ ] **Reorder each script alone** — `kr` moves scripts that share a lead byte together, such as Khmer with Myanmar and symbols with currencies, where TR35 and ICU move each alone. It needs the first weight of each script in the collation table. Found 2026-12-27.

* [ ] **Compare parsing with ICU** — reading is held to reading back what Localize writes; other text ICU reads is not compared. [plans/conformance-testing.md](plans/conformance-testing.md).

* [ ] **`Localize.Interval.parse/2` reads no interval of times or of dates and times** (found 2026-12-07) — `Localize.Interval.to_string/3` writes "Dec 7, 2026, 2:30 PM – Dec 8, 2026, 9:00 AM" and "10:00 AM – 2:30 PM", and `parse/2` returns a `Date.Range` only, so neither reads back, with a format or without. Needs a return shape for two times or two date-times, and the shared-field interval formats of a time.

* [ ] **Lenient date and time reads a person would not make** (found 2026-12-07 in the 1.12.0 review, all as in 1.11.0) — the default read drops a weekday that contradicts its date ("Tuesday, December 7, 2026" is the 7th, a Monday) where a format refuses it; a bare number is an hour, so "12/7 - 9" and "7 Dec 10" are 09:00 and 10:00 on the 7th; "11:30 noon" is 12:30, "2:30 at night" is 14:30, and a trailing "at" is Atlantic Time.

* [ ] **A public way to read a locale's date format patterns for a calendar module** — localize_inputs_playground calls the internal `Localize.DateTime.Format.date_formats/2` with a CLDR calendar type, since no public function returns a locale's date patterns for a calendar module (rule 9). Found 2026-12-02.

* [ ] **Rewrite the older code to house style** (after the 1.12.0 release, user 2026-12-02) — about 2,300 keyword-form `def` in `lib` and 660 in `test`, 265 keyword-form `if`, about 200 `== nil` or `!= nil`, 250 `== []` or `!= []` and 45 `case` or `if` on a pipeline, none added in 1.12; a mechanical rewrite checked file by file for an unchanged AST, as its own change.

* [ ] **An unregistered variant validates** — `validate_locale("en-US-klingon")` and `LanguageTag.new("en-US-abcdefg")` succeed, though TR35 validity asks every variant to be in `validity/variant.xml`. Found 2026-12-02 while reading POSIX modifiers as variants.

* [ ] **Settle the runtime `:persistent_term` writes under rule 14** — the warn-once flags, the constant tables (built at start) and the literal-memory check are done (2026-11-29); per-locale data and caches and the configuration setters remain, and need a decision; the options and their measured costs are in [plans/persistent-term-writes.md](plans/persistent-term-writes.md).

* [ ] **Two German words, and the indefinite article in the plural** — `Localize.Inflection.inflect/3` reads an adjective and a noun alone as the upstream project does, the number singular unless asked for, so "kleine Häuser" in the dative is "kleinem Häusern", and an adjective form it does not read stays as it is, "alter Mann" in the genitive and "guter Wein" in the dative; and "ein kleines Haus" in the plural keeps "ein", which German drops. Three or more words agree throughout. Found by the 1.7.0 release review, 2026-11-09.

* [ ] **Message resource support** — read and write the Message Resource format of the Unicode message-resource working group, a file of named MessageFormat 2 messages with their comments and metadata, so a set of messages can be kept and loaded as a unit beside Gettext PO files. Scope to be settled before work starts: which draft of the format, and how a resource reaches `Localize.Message` and the `~t` sigil.

## In progress

* [ ] **Two tests fail intermittently in the full suite** — cached values now go through `Localize.LiteralMemory.Writer` and are never replaced (see the persistent-term plan); this item closes once full runs on a quiet machine pass. `IntervalTest` "reads what each locale writes at :MMMd for two months of different years" and `DateTime.HourCycleMatrixTest` "each formatted time parses back to its time" failed in one full run on 2026-12-01 (seed not kept) and passed in the next full run (seed 179551) and three runs of their files alone. Not reproduced since, in 5 more full runs (seeds 581260, 455185, 90920, 930965, 181197, the last under a concurrent release compile and docs build) and 12 seeds of the 27 date, time and interval test files. Ruled out: the literal memory scenarios (they run in a peer VM), and the supported-locale and time zone database tests (`async: false`). Recurred 2026-12-02 in a full run at 5655cc1d (seed 167457, `ERL_FLAGS="+MIscs 8192"`, 384 s): both failed as `ExUnit.TimeoutError` at 60 s, not on an assertion; `HourCycleMatrixTest` stopped in `Date.Parser.day_names/1` building a pattern regex and `IntervalTest` "written without a year, in each locale reads back in each locale at :MMMd" (line 1143) in `LiteralMemory.cache/2` from `Date.Parser.keep_value/2`. Alone they take 3.8 s and 0.4 s (the first variant of line 1143, cold, 15 s), so something slows the parser caches by over a hundred times under load. The log is `localize-1.12.0-full-test-seed-167457.log` in the release-review notes. A second run the same day (seed 679717, `--cover`) timed out `IntervalTest` line 826 (spaces about the dash, `:long`), again inside `LiteralMemory.cache/2` from `Date.Parser.keep_value/2`, and `Collation.NifTest` "concurrent sorts and compares". Measured on OTP 29.1.3: 32 processes each putting 50 copies of a 20,000-entry map into `:persistent_term` take 3.2 s, about 2 ms a put, and the puts serialize; `system_info({:allocator, :erts_mmap})` costs 57 µs and `flat_size` of that map 295 µs. The parser caches write `:persistent_term` at runtime, so this is the first suspect, beside `plans/persistent-term-writes.md`. Landed 2026-12-02: cached values go through `Localize.LiteralMemory.Writer` under a lock on each key and are never replaced; a full run on a quiet machine (seed 557871) passed with no timeout. Recurred once 2026-12-27 in half a run beside the other half (seed 898136, `--max-cases 8`): `HourCycleMatrixTest` timed out in `LiteralMemory.Writer.request/3`, and passed in 2.7 s with the same seed. Later the same day five tests failed in two loaded halves (seeds 697786 and 680554, load 60), four of them timeouts waiting for the writer or `FormatCache`; `RoundingTest` failed again with its seed alone. A full `FormatCache` recompiled some formats on every call, which is fixed, and both seeds then passed at a load of 60. The waits for the literal memory writer are not explained by it, so this stays open.

* [ ] **CLDR 49 upgrade** — the plan's items are closed bar item 11; the data is built from the final `release-49` (below). [plans/cldr-49.md](plans/cldr-49.md).

## Blocked

* [ ] **Interval patterns inherited from a different locale level than the single date** — plan item 35: whether to glue or keep the inherited pattern. Blocked on CLDR-14207.

* [ ] **Report interval patterns that write their differing field once to CLDR** — twenty-two patterns in eighteen locales: `sw` and `rw` write 16 June to 20 August 2026 as "16 – 20 Ago 2026", which no reader can take for that range, `ru`'s `hm` writes 10:30 to 14:30 as "10:30 — 02:30", and fourteen name one era for two. Blocked on the user filing `cldr_issues/interval-patterns-with-the-differing-field-once.md`.

* [ ] **Report `kek`'s latest-first interval fallback pattern to CLDR** — its Gregorian `intervalFormatFallback` is "{1} – {0}", the only one in any locale, which TR35 makes the order of all its interval patterns, so Localize and ICU write 16 to 20 June 2026 as "20 – 16 Xwaq Po, 2026". Blocked on the user filing `cldr_issues/kek-interval-fallback-latest-first.md`.

* [ ] **Report interval items with two field orders to CLDR** — in 57 locales an item orders its year, month and day one way for some differences and another for the rest, 65 Gregorian items and 45 of the generic calendar: `ha` writes "16/06/26 – 20/06/26" for a day's difference and "26-06-16 – 27-08-20" for a year's. Blocked on the user filing `cldr_issues/interval-items-with-two-field-orders.md`.

* [ ] **Report `GyMd` formats in another order than the numeric date to CLDR** — in `af`, `am`, `fa` and `ga` the generic calendar's `GyMd` is month-first with the year last, as English writes it, beside numeric dates in the locale's own order, so `af` writes 7 January 2569 BE as "1-7-2569 BE" at `GyMd` and "7/1/2569 BE" at `yyyyMd`; `en_AE`, `es_PA`, `es_PR`, `en_SE` and `en_ZA` inherit the same. Blocked on the user filing `cldr_issues/gymd-against-the-numeric-date.md`.

* [ ] **Report `ksh`'s 24-hour pattern with a day period to CLDR** — its `Hmsv` is "H:mm:ss a v", which TR35 says a 24-hour pattern should not be, the only one in any locale; it writes "16:05:09 n.M." and has the shape of the 12-hour text for four in the afternoon. Blocked on the user filing `cldr_issues/twenty-four-hour-pattern-with-a-day-period.md`.

* [ ] **Report standard date and time formats whose `datetimeSkeleton` is not the pattern's to CLDR** — 123 Gregorian date formats in 75 locales, where the pattern changed and the skeleton did not (`id`, `te`), or one of the two is inherited and the other the locale's own (`zu`, `en_NZ`, `vi`, `en_CA`), and 61 time formats in 17 locales, 14 of them with a skeleton of another hour cycle than the pattern (`cop`, `syr`, `bo`). Blocked on the user filing `cldr_issues/date-skeletons-not-derived-from-their-patterns.md`.

* [ ] **Report numeric skeletons that contradict the standard date format to CLDR** — `mt`, `sbp`, `vai_Latn`, `ug`, `my` and `sa` write a skeleton's day and month, or day and year, in the other order than the standard format, and `kk_Arab`'s `yMd` "y-d-M" has ISO 8601's shape, so text the skeleton writes reads as another date unless `parse/2` is given its format. Blocked on the user filing `cldr_issues/skeletons-against-the-standard-formats.md`.

* [ ] **Settle the location format of a non-location zone with CLDR** — TR35 49 says a zone with no region (`PST8PDT`, `Etc/GMT+5`) falls back to the offset format, then gives "PST8PDT, generic → Unknown Location Time" as its worked example. Localize follows the first; the conformance data has no case. Blocked on the user filing `cldr_issues/location-format-of-a-non-location-zone.md`.

* [ ] **Settle TR35's `Auto` zone style with CLDR** — TR35 makes it the default but its mapping table gives it no row, so Localize defaults to `:specific`; ICU4X offers no automatic style at all. Blocked on the user filing `cldr_issues/auto-time-zone-style.md`.

* [ ] **Report `hy`'s day-first intervals beside its year-first dates to CLDR** — CLDR 49's Survey Tool import made Armenian's long and medium Gregorian dates year-first, "2026 թ. հնս 16", and left its `yMMMd` and `yMMMEd` interval formats day-first, "16–20 հնս, 2026 թ."; three interval patterns write the year's abbreviation with a one-dot leader after one year and a full stop after the other. Blocked on the user filing `cldr_issues/hy-intervals-day-first-beside-year-first-dates.md`.

* [ ] **Report the Chinese and Dangi interval formats that name no cycle to CLDR** — their interval formats write the cyclic year's name or its place in the cycle and never the related year their date formats write, so `en`'s medium interval is "Mo5 2 – 6, bing-wu" beside the date "Mo5 2, 2026" (TR35 keeps a name a name; ICU4C writes both dates in full), in 488 locales. A name says no cycle: of the standard-format intervals swept at dates thirty years and more from the reference date, 5,567 in 329 locales that read back with the related year in the name's place no longer do. Blocked on the user filing `cldr_issues/chinese-intervals-name-no-cycle.md`.

* [ ] **Report the generic calendar's formats that do not inherit the Gregorian calendar's to CLDR** — TR35 says the generic calendar's date format data "in turn inherits from Gregorian", and `root.xml` has no alias that makes it so, so a Hebrew date's `yw` is the Gregorian "week 39 of 5786" by the specification, which Localize follows, and "5786 (week: 39)" by the data, as ICU4C writes it. Blocked on the user filing `cldr_issues/generic-formats-and-the-gregorian-calendar.md`.

* [ ] **Report TR35's compact-number steps against CLDR's test data to CLDR** — the steps choose a compact number's pattern before it is rounded and give one whose pattern is "0" the locale's normal grouping, where CLDR's own test data has "1M" for 999999.9 and "5000" for German's compact 5000; Localize follows the test data. Blocked on the user filing `cldr_issues/compact-number-steps-against-the-test-data.md`.

* [ ] **Report the stray "nul" of Afrikaans years to CLDR** — `%%2d-year`'s rule for 0 spells 1100 "elf honderd nul" in ICU and CLDR's test data, and TR35 does not say what brackets do in a rule whose base value is 0; Localize omits the text, by TR35. Blocked on the user filing `cldr_issues/rbnf-optional-text-against-the-test-data.md`.

* [ ] **Report interval patterns that write a field three times to CLDR** — ten patterns in eight locales (`sv`, `qu`, `pap`, `tr`, `frr`, `yo`, `yo_BJ`, `en_JP`) write a field a third time, so `sv`'s Buddhist medium interval across a year is "28 dec. 2569 BE – 3 jan. 3 2570", which no reader can take for two dates, and four more in `syr`, `hi_Latn` and `tk` write their second date's day and month in the other order than their first's (`syr`'s generic `MEd` is "E، d/M – E، M/d"); found by batch 18's sweep. Blocked on the user filing `cldr_issues/interval-patterns-with-a-field-three-times.md`.

## Deferred

* [ ] **A day an astronomical calendar cannot hold raises** — for `Calendrical.Islamic.Rgsa`, `Localize.Date.parse/2` of "1500-01-01", the same text as an interval and with a time, and "Muharram 1" with `reference_date: ~D[1500-01-01]` all raise `Calendrical.UnsupportedDateRangeError` out of `Date.convert/2`, the day being outside the ephemeris, where a year typed out of range in the calendar's own fields is an error (the same before batch 17; the default reference date, today, is in range). It is a raise on text a caller typed, Localize may not rescue, and `Date.convert/2` has no error a calendar's conversion can answer. Recommended: an optional callback by which a calendar says which days it holds, asked before every conversion into a calendar, a day it does not hold being an error; Calendrical's session to shape it. Held by the user (2026-10-06: "hold 3 for now"); the callback is Calendrical's session's to shape, and the user's word revives it.

* [ ] **An interval pattern's `latestFirst:` and `earliestFirst:` prefixes are not read** — TR35 lets one pattern override the order its locale's fallback pattern states, and ICU4C reads the prefixes. No pattern of CLDR 49 has one, and one would be taken for pattern letters; reading them needs the data build to keep a prefix apart from its pattern.

* [ ] **Recheck map-order selections that only today's data keeps deterministic** — seven lookups walk a map and never see two candidates in the current CLDR data; recheck them whenever it is regenerated. [plans/map-order.md](plans/map-order.md).

* [ ] **`localize_emoji` sibling library** — plan item 11, a separate package on its own schedule. A Phoenix LiveView picker (`localize_emoji_live`) is out of scope for its 0.1.0.

## Done

* [x] **RBNF's optional text follows TR35 in a rule whose base value is 0** — Afrikaans 1100 as a year is "elf honderd", where ICU and CLDR's test data have "elf honderd nul". 2026-12-31.

* [x] **The secrets of a URL were logged when its download failed** — the query and user info are left out of every message. 2026-12-28, v1.18.0.

* [x] **Unit math as Unity needs it** — `pow/2`, `simplify/1`, `min/2`, `max/2`, `mod/2`, `hypot/2`, `atan2/2`, `dimensionless?/1` and plain numbers in the dimensionless functions. 2026-12-28, v1.18.0.

* [x] **English month-first patterns in day-first locales reported to CLDR** — filed as CLDR-19997. 2026-12-30.

* [x] **Date ranges with the day and month exchanged reported to CLDR** — filed as CLDR-19995. 2026-12-29.

* [x] **12-hour patterns without a day period reported to CLDR** — filed as CLDR-19994. 2026-12-29.

* [x] **`en_CA`'s month-first numeric intervals reported to CLDR** — filed as CLDR-19993. 2026-12-27.

* [x] **The Japanese length units and the Japanese cup reported to CLDR** — filed as CLDR-19991 and CLDR-19992. 2026-12-28.

* [x] **A full format cache kept evicting the same formats** — it evicts its oldest entry, so a format is compiled once and kept. 2026-12-27, v1.17.0.

* [x] **"15th" was read as a Thursday** — an ordinal ending is no weekday name, and ranges are read with ordinals. 2026-12-27, v1.17.0.

* [x] **Mixed units joined with the list for units** — "5 feet, 10 inches", as TR35 and ICU write it, in the width of the units. 2026-12-27, v1.17.0.

* [x] **Units cancel across a rate** — 60 miles per hour for 30 minutes is 30 miles, and a constant such as the 100 of `liter-per-100-kilometer` goes into the value. 2026-12-27, v1.17.0.

* [x] **Times written with a word were read only on the hour** — "18 Uhr 30", "18時半" and "18h30" are read, and the words of dates and times in any case. 2026-12-27, v1.16.4.

* [x] **Parsing as a map lost a weekday that did not fit the current year** — "Monday June 5" keeps its Monday, in dates, dates with times and ranges, and a contradicted weekday is an error. 2026-12-27, v1.16.4.

* [x] **Units with a fourth or higher power were written as "pow4-meter"** — written in superscript, "3 m⁴", in every format. 2026-12-27, v1.16.3.

* [x] **Units lost a minus sign, a fraction or a whole range in some 35 languages** — a plural form with no place for the number is used only for the 0, 1 or 2 it says. 2026-12-27, v1.16.3.

* [x] **Products of units lost their number where the first is written without one, as in Arabic and Slovak** — it is placed by the first unit written with one, as TR35 does. 2026-12-27, v1.16.3.

* [x] **`Localize.Unit.to_parts/2` and the range functions refused composed units** — strings, parts and ranges are written from one template for the unit; in all 657 locales the parts join to the string. 2026-12-26, v1.16.2.

* [x] **`plural_type/2` with `backend: :nif` dropped a Decimal's trailing zeros** — ICU is given the fraction digits shown, floats are rounded as in Elixir and long numbers take the Elixir rules; both backends agree in every locale. 2026-12-26, v1.16.2.

* [x] **`backend: :nif` wrote digits for a number system with rules** — a locale such as `zh-u-nu-hans` is formatted in Elixir; both backends agree in all 97 CLDR number systems. 2026-12-26, v1.16.2.

* [x] **`backend: :nif` wrote up to six fraction digits** — ICU is given the digits of the locale's CLDR pattern, and a message with a longer fraction is formatted in Elixir. 2026-12-26, v1.16.2.

* [x] **`backend: :nif` ignored most number and unit options** — a call with an option ICU is not given is formatted in Elixir, as messages already were. 2026-12-26, v1.16.2.

* [x] **`backend: :nif` returned errors as strings** — units, numbers and plural rules return an exception for every ICU error, and read a number's digits exactly, so large integers and infinities are formatted. 2026-12-26, v1.16.2.

* [x] **Units with a power CLDR has no name for were written in English** — composed from CLDR's `power2` and `power3` patterns as TR35 describes, on both sides of the "per", in products and in display names. A fourth or higher power has no CLDR pattern and is written "pow4 second". 2026-12-26, v1.16.2.

* [x] **A unit per a fourth or higher power raises** — a compound with a power from the fourth up is written on either side of the "per" and in a product, and `pow2` and `pow3` are read as `square` and `cubic`. 2026-12-26, v1.16.2.

* [x] **Calls where ex_cldr was faster** — spelled-out numbers up to the hundreds of millions, date intervals and lists are now faster than ex_cldr on the same text. From the trillions up it is still ahead in most locales (999,999,999,999,999 in `de` 16.5 µs against 12). 2026-12-25, v1.16.2.

* [x] **The rounding paths with tests and no law** — every path that rounds now has a law: the formatter's entry, validated options, compact and scientific notation, currencies, units and the other callers. Only the digits OTP gives for a float are taken on trust. [plans/formal-verification.md](plans/formal-verification.md). 2026-12-24, v1.15.0.

* [x] **Spelled-out numbers and ordinals look their rules up on every call** — the resolved rule set and each parsed rule are cached, and a rule's predecessors are found only where it uses them; `:spellout` 155 µs to 13 µs, `:ordinal` 173 µs to 6 µs. 2026-12-25, for 1.16.1.

* [x] **A regional locale reads its language's month and weekday names** — `Localize.Date.NameSpellings` adds the names of the locales it inherits from, "4 Sep 2020" for `en-GB`. 2026-12-25, for 1.16.1.

* [x] **Read month and weekday names written without their accents** — "4 aout 2020" for `fr`, where the name still means one thing. 2026-12-25, for 1.16.1.

* [x] **Read common spellings CLDR does not list** — English "Sept", "Tues", "Weds", "Thur" and "Thurs", from a table for each language. 2026-12-25, for 1.16.1.

* [x] **Interval and general parsing take seconds on 1 KB of separators** — a range's text is cut only where neither side has more separators than a date can; 2.1 s to 7 ms. 2026-12-25, for 1.16.1.

* [x] **Report the date formats that write the week-based year to CLDR** — CLDR 49.1 (CLDR-19873) writes the calendar year in all of them; tested in `week_based_year_pattern_test.exs`. 2026-12-25, v1.16.0.

* [x] **`Localize.Unit.Math` and `Localize.Unit.convert/2` raise on zero, overflow and negative roots** — each returns an error, or an exact `Decimal` past the float range, and an odd root keeps its sign. 2026-12-10, v1.14.0.

* [x] **An optional locale data transformer** (#73) — `Localize.Locale.Transformer`, configured at compile time as `:locale_transformer`, is given every value a successful read returns; guide `guides/transforming_locale_data.md`. 2026-12-25, for 1.16.0.

* [x] **Unit formatting reads only the units it writes** — the formatter reads `[:units, style, category, unit]` through a category map built from CLDR's unit identifiers, not the whole unit tree. 2026-12-25.

* [x] **Read CLDR's JSON in place of its XML wherever the JSON carries the data** — primary zones, subdivision containment, grammatical derivations, the BCP 47 timezones and measurement systems, and the `-u-` and `-t-` keys are read from the JSON (`cldr-bcp47` added to the build); all 657 locale files and every supplemental ETF but `validity_t.etf` regenerate byte-identical, and that one only sorts its `-t-` type lists. Plural ranges (grouped by locale in the public `plural_ranges/0`), `units.xml` (the JSON sorts `unitQuantities` by name, and their order is the canonical unit order) and root's unit aliases stay XML. 2026-12-24.

* [x] **MessageFormat 2 numeric options** — every option TR35 requires of `:number`, `:percent`, `:currency` and `:unit` is followed, `usage` included, and `Localize.Unit.to_parts/2` writes a mixed unit, a list and `:usage`. 2026-12-24, v1.15.0.

* [x] **The number rounding paths** — fixed, currency, scientific and compact rounding have laws, the formatter's calls are tested against them, and the other callers that round were audited and fixed; the plan's table says which paths have tests and no law. [plans/formal-verification.md](plans/formal-verification.md). 2026-12-24, v1.15.0.

* [x] **POSIX names with a codeset, `C` and `POSIX` validate** — the parser leaves out the codeset, reads `@euro` as `-u-cu-eur`, a script modifier as its script and another as a variant, and `C`/`POSIX` as `en-US-u-va-posix`; `LANG` is validated as it is. 2026-12-02, v1.12.0.

* [x] **A unit name inherited through a root alias** — root's unit aliases are generated into `unit_data.etf` and the formatter fills what a locale leaves out from the alias target; fr, de and es short `energy-foodcalorie` is "kcal". 2026-12-02, v1.12.0.

* [x] **A public map from a Unicode script to a CLDR script subtag** — `Localize.Script.from_unicode_script/1`, non-raising, for localize_person_names in place of the internal bang function. Its UCD oracle test found four scripts (SignWriting, Khitan Small Script, Tulu-Tigalari, Proto-Cuneiform) keyed wrongly by the generator; fixed and the mapping regenerated from `release-49`. 2026-12-01, v1.12.0.

* [x] **`Localize.validate_calendar/1` is `Localize.validate_cldr_calendar_type/1`** — renamed outright in 1.12.0 (user), since it validates a CLDR calendar type, not a calendar; Calendrical's one call moves in its sprint. 2026-12-01, v1.12.0.

* [x] **`Localize.Calendar.validate_calendar/1` is public** — a bare calendar module only; value maps and structs moved to the internal `validate_value_calendar/1`. Its catch-all had returned `:ok` for any bare value, so intl's call validated nothing. Asked for by intl. 2026-12-01, v1.12.0.

* [x] **Validation makes no atom from caller text** — the validity modules hold each code's atom as a compiled literal (two maps, not `{atom, status}` tuples, which took the compiler 98 s); language, script, territory, subdivision, unit, `-t-` and `-u-` values. `qqq` was the case raised by localize_translate. 2026-12-01, v1.12.0.

* [x] **Expose the Unicode version of the collation data** — `Localize.Collation.unicode_version/0`, recorded in the collation table at generation from `FractionalUCA.txt`; the table is otherwise unchanged. For localize_sql. 2026-12-01, v1.12.0.

* [x] **`fallback_chain/2`'s `:supported` refuses an invalid entry** — an `InvalidLocaleError`, where it was silently dropped. Raised by localize_translate. 2026-12-01, v1.12.0.

* [x] **`-u-dx` script lists keep their order** — `en-u-dx-thai-laoo` canonicalized as `en-u-dx-laoo-thai` and flipped again each time it was put back. 2026-12-01, v1.12.0.

* [x] **`LanguageTag.root_locale?/1` is public** — documented, with tests for validated, made and parsed tags; a tag whose data is the root's (`tlh`) counts. Asked for by localize_person_names and intl. 2026-11-30, v1.12.0.

* [x] **A calendar must implement the `Calendar` behaviour** — `validate_calendar/1` asks for the behaviour and `info/0` (user), so `:crypto` is refused; test stand-ins declare `@behaviour Calendar`. 2026-11-30, v1.12.0.

* [x] **`put_locale_keyword/3` is public and validates its value** — a value the key does not take is an `InvalidSubtagError`; `nil` removes the keyword; `from_subtags/1` stays internal. 2026-11-30, v1.12.0.

* [x] **A date or time struct's calendar is not checked again** — formatting checks only a map's calendar and fields (user). 2026-11-30, v1.12.0.

* [x] **Week functions return `{:ok, value}`** — `first_day_for_locale/1`, `min_days_for_locale/1`, `first_day_for_territory/1`, `min_days_for_territory/1`, `weekend/1` and `weekdays/1`; the territory functions validate with `Localize.validate_territory/1`. 2026-11-30, v1.12.0.

* [x] **`Localize.Calendar` name data takes a calendar module** — the seven name functions, `display_name/3`'s `:calendar`, `strftime_options!/1`'s `:calendar` (was `:calendar_type`) and `Localize.DateTime.numeric_separators/2` take a calendar module and refuse a CLDR type; internal callers use `cldr_calendar_data/3`. 2026-11-30, v1.12.0.

* [x] **A position before the first letter of a reordered script** — a primary position before a root weight is ranked above 0x8000, and reordering moves such an element with the group of the weight it comes before (`Element.before_next_primary?/1`, as the numeric lead does), so `bo`'s `&[before 1]ཀ<།…` stays with Tibetan under `[reorder Tibt]`, as ICU 79 orders it. 2026-11-29.

* [x] **`²` under `kr-latn-digit`** — Localize puts ² with the digits, as TR35 has a digit-group character reorder; ICU 79 sorts Latin-1 ² and ³ before `a` while it orders ² equal to 2 at the primary level and 2 after `a`, so its order is not consistent, and ₂ follows the digits there. Nothing to change. 2026-11-29.

* [x] **`-u-rg` and `-u-sd` subdivision aliases replaced** — as TR35 Annex C asks, a subdivision alias in an `rg` or `sd` value is replaced, `zzzz` after a region, the first of several (`en-u-rg-fi01` ⇒ `en-u-rg-axzzzz`, `lud` ⇒ `lucl`, as ICU 79). 292 of the 294 alias values agree with ICU; `cn15` and `cz611` name replacements that are not subdivisions, which Localize does not take (`cldr_issues/subdivision-alias-replacements-not-valid.md`). 2026-11-29.

* [x] **Remaining collation differences from ICU 79** — reordering kept only two bytes of a fractional primary, so letters within a lead byte and tailored weights in a gap collapsed (`kk`, `my`), and Han's implicit weights never moved; it now moves whole blocks of root weights, Han and Tangut included, leaving implicit trails alone. A shifted quaternary weight keeps its primary sub-weight (`th`). The `zh` differences are ICU 79's older rules, which leave out the supplementary Han CLDR 49 tailors (U+3135B, U+2016C, U+2A6D9 among them); `bo` is its own item. 2026-11-29.

* [x] **Key the locale display-name data by the parts of a locale** — `Localize.Language.Names` parses each locale's `languages` codes once into `{language, script, territory, variants}` keys, kept in `Localize.FormatCache`, and `LocaleDisplay` and its `-t-` names look display names up through it, so no locale text is built from a tag's parts. The ETFs are re-keyed when loaded rather than regenerated, so no data-version release was needed. 2026-11-28, in `3bb32c91`.

* [x] **The `cu` collation, and logical reset positions** — a locale with CLDR collation rules but no main data (`cu`, `aa`, `sgs`, `ssy`, `vo`) is found by its requested subtags, as TR35's bundle lookup finds it; the ignorable logical reset positions are the root's elements, and a weight placed after a weight of 0 starts at its level's floor (UCA WF2). Against ICU 79 compiling the same rules the five agree at every strength, and the rule-string sweep lost every `search` collation's pair and `ar`'s 3. 2026-11-29.

* [x] **`-u-` type aliases and `true` values canonicalized** — `Localize.Validity.U` reads a well-formed `bcp47` type alias as its type (`en-u-ms-imperial` ⇒ `en-u-ms-uksystem`, `ks-primary`, `kb-yes`, `ca-ethiopic-amete-alem`), and `LanguageTag.U.to_string/1` drops a value `true` (`en-u-kn-true` ⇒ `en-u-kn`), as TR35 Annex C asks; `U.encode/1` still gives `{"kn", "true"}`. 423 tags over every key and type agree with ICU 79's canonicalization (41 differed). 2026-11-29.

* [x] **`measurement_system_for_territory/2` returns `{:ok, _}`** — a breaking change in 1.12 (user), with its territory validated by `Localize.validate_territory/1`. Callers to update when they move to 1.12: `localize_number_inputs` (briefed), `localize_playground`'s `units_live.ex` and `unity`'s `interpreter.ex`. 2026-11-29.

* [x] **`Options.from_locale/1` and the keyword path share one construction** — `Options.from_language_tag/2` builds the options for both, so `from_locale/1` now forces normalization with a tailoring and takes the type and Han ordering; 46 of 130 tailored locale settings gave other sort keys through `from_locale/1`, and none does. Reported by the localize_web session. 2026-11-29.

* [x] **A locale's measurement system, honouring `-u-mu`, `-u-ms` and `-u-rg`** — `Localize.Unit.measurement_system_from_locale/2` (`:default`, `:temperature`, `:paper_size`) returns `{:ok, :metric | :us | :uk}` or a paper size, in TR35's order; the vocabulary is the canonical `:metric`, `:us`, `:uk`, `-u-ms` values mapped by `validate_measurement_system/1`. Against ICU 79's `ulocdata` 719 of 747 locales agree, the 28 others all `-u-ms`, which ICU ignores and TR35 has override the region. 2026-11-29.

* [x] **Explicit collation options take precedence over the locale** — the options a caller gives, shorthands resolved by `Options.explicit/1`, are laid over the `-u-` keywords and the tailoring's settings by key, so `strength: :tertiary` overrides `-u-ks-level2` and `type:` overrides `-u-co`, as the guide says; a tailoring still forces normalization. Against ICU 79 given the locale with the keyword replaced, 16 cases agree on 70 adjacent pairs at strengths 3 and 4 (1 to 27 differed). 2026-11-29.

* [x] **Numeric collation weights at the start of the digit group** — a numeric segment starts with an element just before the first digit's weight (a sub-weight), after every currency symbol as TR35 `kn` asks, and moves with the digit group when reordered; its length and digits are sub-weights that reordering leaves alone, and runs over 254 digits are split as ICU does. Against ICU 79, 28 locale settings at five strengths agree on 114 adjacent pairs, bar runs mixing digit systems, which ICU's tailored collations split and its root and TR35 do not. 2026-11-29.

* [x] **`-u-va-posix` selects the `en-US-POSIX` collation** — the legacy `POSIX` variant converts to `-u-va-posix` as TR35 Legacy Variants asks, and a tag with the variant takes `en_US_POSIX`'s collation chain. Against ICU 79, 0 of 193 adjacent pairs differ at every strength, bar one under `kn` (the numeric weights item). 2026-11-29.

* [x] **Context before in collation** — TR35's `p|x` prefixes in tailorings (`ja`'s length and iteration marks) and the root's four (`L|·`, `l|·` and the ano teleia), which were contractions and missed after a tailored `ll` in `cy`, `sq` and traditional Spanish. [plans/collation-context-before.md](plans/collation-context-before.md). 2026-11-29.

* [x] **Case values for tailored strings** — computed from the string's root elements as TR35 Case Parameters asks; untailored case values from TR35's list of upper-case tertiary weights; caseFirst and caseLevel as TR35's table. `da`, `mt` and `no` agree with ICU 79. 2026-11-29.

* [x] **A locale's URL form, in lower case** — `Localize.LanguageTag.url_segment/2` writes a validated locale's id, language, script or territory as a lower-case path segment, for `localize_web`. 2026-11-29.

* [x] **A validated tag from subtags** — `Localize.validate_locale/1` takes `{language, script, territory, variants}`, each subtag checked by the parser in its own place, for `localize_web`. 2026-11-29.

* [x] **Tailored collation weights collide with the root's** — a tailored weight is now a position between its root weight and the next, written as the root weight and a sub-weight, on the last element at least as strong as the operator; resets and extensions are mapped with the tailoring's own strings. Against ICU 79, `bn` and `kn` traditional, `ko`, `km`, `th`, `ur`, `is` and `ja` agree on every swept pair, `ar` from 87 to 3, `my` from 341 to 6. 2026-11-29.

* [x] **Build structs with `struct/2`, never a literal** — all 218 struct literals outside patterns fixed, in `lib` with constructors or `struct!/2` and in `test` with `struct!/2`; `Localize.Credo.StructLiteral` enforces it in `mix credo --strict`. 2026-11-29.

* [x] **Locales handled as text** — every `localize` site fixed and `Localize.Credo.LocaleAsText` clean; the re-audit carried it to tag construction, mutation and resolution ([plans/locale-resolution-audit.md](plans/locale-resolution-audit.md)). Sibling libraries track their own. 2026-11-29.

* [x] **Read a `-t-` extension's language into a tag when it is parsed** — the grammar's fields go through the same path as every tag, so the source language is a parsed tag asked with the text the extension gave, and resolved by the constructor's steps; the partial struct and the `[tokenized]` state are gone. 2026-11-29.

* [x] **`Localize.Locale.get/3` follows any key path** — an empty key list is the locale's data and a key below a value that is not a map does not resolve; `get_in/2` raised for both. 2026-11-29.

* [x] **Name a locale in its own language when it is not a supported locale** — display names use a CLDR locale whose data the app has loaded when negotiation would pick another language, and a CLDR locale id now loads its own data rather than English stored under its name. 2026-11-29.

* [x] **Arabic-script separators that mix with Latin ones** — a decimal and group separator of one lenient family (`pa`, `pa-Guru`, `az`: `٫` and `,`; `ur`, `ur-IN`: `،` and `,`) no longer share a set, as TR35 asks. 0 of 7326 round trips across 657 locales fail. 2026-11-28, unreleased.

* [x] **Decimal digits of any number system** — `Localize.Number.Parser` reads every decimal digit, as TR35's Parsing Numbers asks, and the text's digits choose the system whose separators apply, so Arabic-Indic digits parse in `fa` and `ar` and mixed digits read. Reported by the input-libraries session (Mishka gap 33). 2026-11-28, unreleased.

* [x] **Gettext-locale fallback in the interpolator** — closed, won't do: `Localize.get_locale/0` always returns a configured locale, so there is nothing to fall back from; the message formatting guide says to set the Localize locale and derive Gettext's. Mishka gap 23. 2026-11-28.

* [x] **Backend-level bidi option for the Gettext interpolator** — `use Localize.Gettext.Interpolation, bidi: :none` defines a backend's interpolation module; documented in the message formatting guide. Mishka gap 22. 2026-11-28, unreleased.

* [x] **Plural counts without bidi isolates** — `mix localize.gettext.mf2 --plurals` declares `.input {$count :number}`. Mishka gap 21. 2026-11-28, unreleased.

* [x] **`gettext_locale_id/2` matches within the default distance** — validates the locale and the backend's Gettext names, matches tags, and a language with no catalogue is an error (`fa` got `"de"`). 2026-11-28, unreleased.

* [x] **One TR35 implementation of locale inheritance and resolution** — one `parent/2` and `fallback_chain/2` for every consumer, per component, resolution by TR35's bundle lookup and negotiation as ICU's `LocaleMatcher`; inflection follows upstream's own rule. Design in [plans/locale-inheritance.md](plans/locale-inheritance.md). 2026-11-28, unreleased (1.11.0).

* [x] **RBNF rule sets chosen by grammatical features** — `:ordinal`, `:spellout` and family names choose by `:grammatical_gender`, `:grammatical_case`, `:grammatical_number` and `:grammatical_definiteness` rather than alphabetical order; issue 72. 2026-11-27, v1.11.0.

* [x] **A `localize` MF2 namespace** — `:localize:list`, `:localize:relativeTime` and the `:unit` options `localize:grammaticalCase`, `localize:grammaticalGender`, `localize:inflect`; the namespace is reserved; `:list` and the bare options are deprecated aliases until 2.0. 2026-11-25.

* [x] **Migration from Gettext's `%{}` syntax to MF2** — `mix localize.gettext.mf2` (`Localize.Gettext.Migration`): catalogs, literal calls and, with `--plurals`, `ngettext` to `.match`, converting only entries whose every lookup changes with them (`--trust` for noop-fed dynamic lookups). On Mishka with `--trust default --trust mishka_gervaz`: 702 msgids, `errors` and sibling-repository entries kept, no lookup lost its entry; on Timex nothing, as it looks up a variable domain. 2026-11-25.

* [x] **MF2 `:relativeTime` function** — unnamespaced, as `:list` is (user, 2026-11-25), on `Localize.DateTime.Relative`, which now takes a `Decimal`; the NIF backend leaves messages calling a function ICU does not format to the interpreter. 2026-11-25.

* [x] **Public locale fallback chain** — `Localize.Locale.fallback_chain/2`, moved from `localize_translate`'s `locale_chain/2` (same chains on 32 locales checked against it); `localize_translate` is to call it once 1.10 is on hex. 2026-11-25.

* [x] **Parse an MF2 message once** — `Localize.Message.parse/2` returns a `Localize.Message.Parsed` that the format functions take; formatting skips parsing and data-model validation (127 → 67 µs on a plural message). 2026-11-25.

* [x] **CLDR context transforms** — `Localize.ContextTransform.transform/4` from `contextTransforms.json` (supplemental `context_transforms.etf`, 272 locales, resolved JSON), with language casing (Turkic i, Dutch IJ, titlecase digraphs), and a `:capitalization` option on the display names of languages, scripts, locales, calendar names and currencies. Asked for by localize_web's language switcher. 2026-11-25.

* [x] **Tailored collation performance** — the overlay is cached with a contraction index (`Table.contraction_index/1`) and its `[reorder]` mapping, and resolved options carry both; a `zh-Hant` key went from 10 ms to 0.1 ms. The cache is keyed by the source locale and form, so locales that inherit a tailoring share one copy. Numeric collation now reads the tailoring. 2026-11-25.

* [x] **Expansions in collation tailorings** — a relation's extension (`/`) is appended after elements placed from the current position, and resets map by the rules applied so far; tailored positions are fractional paths numbered at the end, so `&虫<重庆/庆` lands between 虫 and 崇. Matches ICU for zh, hu, sv, no, fo, fi traditional and es. 2026-11-25.

* [x] **Collation `alt` forms** — the generator keeps CLDR's `alt="short"` forms beside the full ones and `:prefer` chooses between them; drafts below `contributed` and proposals are left out; `[last regular]` tailorings are written as a lead and a trail between the regular and the implicit weights, so the full zh rules fit 16 bits. 2026-11-25.

* [x] **The default collation type and collation inheritance** — the default type is CLDR's `defaultCollation` (`zh` pinyin, `zh-Hant` stroke), and tailorings follow TR35's collation chain (`zh-Hant` and `yue` to `zh`, `nb` to `no`), both generated into `collation_inheritance.etf`. 2026-11-25.

* [x] **`nil` is not a locale** — `validate_locale/1`, `put_locale/1` and `LanguageTag.best_match/3` return `InvalidLocaleError` for `nil`, which was read as the language code `nil` and resolved to the default locale; the subtag `nil` (Nila) is refused too, since its atom is `nil`. 2026-11-24.

* [x] **A locale's text direction** — `Localize.Locale.direction/1` from CLDR's script metadata (new supplemental `rtl_scripts.etf`), agreeing with the `characterOrder` of all 657 CLDR locales; the MF2 interpreter uses it in place of its own nine-script list, which had Tifinagh as right to left. 2026-11-24.

* [x] **MF2 interchange data model** â `Localize.Message.JSON` audited against TR35's Interchange Data Model and its `message.json` schema: namespaced names, a validating `from_json/1` that never raises, and the parser's `1*name-char` unquoted literal; every parseable conformance message is schema-checked and round-tripped. 2026-11-21.

* [x] **Accept a date or time skeleton given as a string** — `format: {:skeleton, "yMMMd"}` in `Localize.Date`, `Localize.Time` and `Localize.DateTime`, for formatting and parsing, matched as the atom is with no atom made. 2026-11-21.

* [x] **Resolve keyword collation options once, not on every call** — `Localize.Collation.compare/3` and `sort/2` take a keyword list in one clause, which validates it and calls again with the resolved `Localize.Collation.Options` struct, and the struct in another, which is not validated again; the docs say to build the struct once (`Options.from_locale/1`, `Options.new/1`) for repeated calls. No cache, so no `:persistent_term` write. 2026-11-17.

* [x] **Sort with ICU sort keys in one NIF call** — `Localize.Collation.sort/2` with `backend: :nif` makes one `nif_collation_sort` call, sorting 1,000 strings in 1–3 ms where it took 33 ms or more. 2026-11-17, unreleased (1.7.2).

* [x] **Keep the root locale out of language matching** — `en` and `en-US` resolved to `:und` where `:"en-GB"` was the only English locale supported, because `best_match/3` knew the root only as the string `"und"` (#71). 2026-11-13, v1.7.1.

* [x] **Stop caller options growing `:persistent_term`, and keep every custom unit registered** — caller options add no key per value, and `CustomRegistry` is supervised ETS that keeps concurrent registrations. [plans/persistent-term-writes.md](plans/persistent-term-writes.md). 2026-11-10, v1.7.0.

* [x] **Read strftime formats** — `Localize.Date.strptime/3`, `Localize.Time.strptime/3` and `Localize.DateTime.strptime/3` translate a `Calendar.strftime/3` format into the pattern `parse/2` reads with; the strptime guide marks where the reading differs from `strptime(3)`. 2026-11-08, v1.7.0.

* [x] **Tokenise inflection phrases with `unicode_string` when it is installed** — `Localize.Inflection.Tokenizer` segments by UAX #29 first when the optional dependency is present, then scans each segment as before; Chinese, Japanese and Thai phrases break into dictionary words. 2026-11-04, v1.7.0.

* [x] **German and Hebrew phrases misinflect** — a German determiner, adjectives and noun agree throughout, with the declension the determiner selects; a Hebrew word the dictionary knows only as a verb takes the heuristic plural. 2026-11-04, v1.7.0.

* [x] **Convert an angle or a ratio before a dimensionless function** — `Localize.Unit.Math.apply_dimensionless/2` converts an angle to radians and a `part` unit to the plain ratio before applying `sin/1` to `log2/1`, so `sin` of `90 degree` is 1 and `ln` of `100 percent` is 0; the doctests add `90 degree`, `0.5 revolution` and `100 percent`. Found by Unity's 1.2.0 release review, 2026-10-28. 2026-11-02, v1.6.1.

* [x] **Read a `-u-` boolean key with no type as `true`** — `Localize.validate_locale/1` and `Localize.LanguageTag.U.parse/1` read a keyword with no type as the type `true`, as TR35 §3.6.4 does, so `en-u-kn` validates as `en-u-kn-true` does and `-u-ka` stays invalid. Found moving `Localize.Collation.Options.from_locale/1` onto the validated tag. 2026-11-02, v1.6.1.

* [x] **The Indian calendar's era is "Zaka" in `und` and `en`** — not a defect: the data is "Śaka" (bytes `C5 9A`), and a shell whose BEAM stdout is latin1 printed U+015A with its high byte dropped. 2026-11-01.

* [x] **`UnknownRbnfRuleError` names the unlisted parent whose rules the locale takes** — a `:rules_in` field and message, `:no` for `nb` and `:en` for `en-GB`, from new supplemental data `rbnf_locales.etf` (the CLDR locales with RBNF rules of their own, `Localize.SupplementalData.rbnf_locales/0`), so an application learns which parent to list. Follows #68. 2026-10-30, v1.5.0.

* [x] **`:und` is always a supported locale** — `supported_locales/0` and `put_supported_locales/1` add `:und` to any list, so every parent chain ends at root and RBNF returns `UnknownRbnfRuleError` for a rule set the locale lacks instead of English words; `put_supported_locales/1` clears the RBNF locale chains, and the docs say a parent's rules (`nb` in `no`, `en-GB` in `en`) need the parent listed. Issue #68 and PR #69 by MrYawe. 2026-10-30, v1.5.0.

* [x] **Rebuild the number and currency amount parser as a lexer, a grammar and a per-locale lexicon** — same results on 400,000 inputs, three to five times faster, the rules one named function each; `scan/2` moves onto the lexer next. [plans/number-parser-grammar.md](plans/number-parser-grammar.md). 2026-10-29, v1.5.0.

* [x] **`localize_mf1` sibling library** — ICU MessageFormat 1 (`plural`, `select`, `selectordinal`) for applications migrating from `ex_cldr_messages`, as asked in #60; completed, not yet released. Recorded 2026-10-28.

* [x] **An amount that could be two amounts is refused** — `grouping: :sizes` for amounts (`de` "1.23 EUR" was €123), and `:currency` in `de-AT` and `fr-CH` reads with both separator sets and refuses where they differ (user, 2026-10-28: "We can never create a situation where the returned result is incorrect"). 2026-10-28, v1.5.0.

* [x] **A stray space between digits** — refused where the locale does not group with a space, as `scan/2` reads it (user, 2026-10-28), so `en` "1 2" is an error rather than 12; space-grouping locales still take any `[:Zs:]`. 2026-10-28, v1.5.0.

* [x] **A grouping separator after the decimal mark** — refused, so `de` "1,234.56" and `en` "1.234,56" are errors rather than 1.23456. 2026-10-28, v1.5.0.

* [x] **ASCII digits read with the Latin separators** — with no `:number_system`, text in Latin digits alone is read with the locale's `latn` separators, and `scan/2` passes its chosen system to each piece. 2026-10-28, v1.5.0.

* [x] **Lenient grouping accepts a group that is too long** — every group is now at most the locale's longest grouping size, so `de` "1234.56" no longer reads as 123456; found comparing ex_money's old and new readings. 2026-10-28, v1.5.0.

* [x] **A dash after the decimal mark reads as a zero fraction** — one or two dashes after the decimal mark and no digit, read only leniently, in `parse/2`, `scan/2` and `parse_currency_amount/2`; a dash after the fraction digits is still a trailing minus. 2026-10-28, v1.5.0.

* [x] **`Localize.Number.Parser.parse_currency_amount/2`** — reads one currency amount into `{:ok, {currency, decimal}}`: currency either side, a sign before, between or after, accounting parentheses, the currency's separators, `:default_currency` and `:unknown_currency`; reads every case in ex_money's `test/money_parse_test.exs`. 2026-10-28, v1.5.0.

* [x] **A currency symbol ending in a period is matched whole** — the matcher takes the closing period of a string whose CLDR form has one, and the bidi controls after it, so `da` "kr." and `ar` "ج.م.‏" leave nothing over; "100 USD." keeps its period. 2026-10-28, v1.5.0.

* [x] **`scan/2` ignores bidi marks** — Bidi_Control runs before a number or between its sign and digits are part of the number, so `ar-EG` "\u061C-\u200F١٬٢٣٤" reads as negative; marks elsewhere stay in the text. 2026-10-28, v1.5.0.

* [x] **`scan/2` applies the `parseLenients` folds** — the scanner's sign, group and decimal classes take every character `parse/2` folds onto them, so `sv` "−1 234,56" and `de-CH` "1’234.56" read as one number. 2026-10-28, v1.5.0.

* [x] **Compact formats cost ten times a decimal** — a compact 1234 fell from 1,908 to 721 reductions: a `Decimal`'s plural operands are integer arithmetic on its coefficient and exponent, `Formatter.Short` pluralises once after the rounding carry, and reads the formats once. 2026-10-27, v1.4.3.

* [x] **Resolve a locale's number data once per format** — a default `Localize.Number.to_string/2` fell from 786 to 363 reductions: the number system, symbols, standard patterns and minimum grouping digits are kept per locale and number system in `FormatCache`, `Locale.get/3` reads with no options go straight to the provider, and `Format.formats_for/2` reads the number systems once (#67). 2026-10-27, v1.4.3.

* [x] **A non-finite `Decimal` formats everywhere** — NaN and ±Infinity format in every number format and select `other` in plural rules; NaN takes no affix (TR35 Special Values). 2026-10-27, v1.4.1.

* [x] **A fiscal date is written with its fiscal year and its Gregorian month** — `Localize.Date.to_string(Date.new!(2027, 2, 10, Calendrical.FiscalYear.AU))` was "Aug 10, 2027" for 10 August 2026. The year `y` writes is now the calendar's `cardinal_year/3` where it answers one (its `calendar_year/3` otherwise), so it is "Aug 10, 2026"; the parser reads a written date back through the calendar's `date_from_cardinal_date/3`, takes an era as implied only where the year shown is the year of the era, and an interval compares the years its dates are written with. Not the conversion to the CLDR calendar the item proposed, which would write a Julian year-start variant's 25 March 1750 as 5 April 1750. Held by `test/localize/fiscal_calendar_test.exs` against `Localize.Test.FiscalCalendar`, and in Calendrical against its fiscal calendars. Logged from the Calendrical session. 2026-10-16, v1.4.0.

* [x] **A date of the month a year turns in reads back in the year it was written with** — `Localize.Date.parse("March 20, 1700", calendar: Calendrical.Julian.March25, format: :long)` is `1700-13-20`, the date it was written from, where it was `1699-13-20`. The parser took the year from the calendar's `date_from_julian_date/3`, whose argument Calendrical documents as a date of `Calendrical.Julian` — and whose own `date_from_iso_days/1` depends on that — while the written year is the calendar's own label, as `calendar_year/3` wrote it. The two agree for every month the calendar counts inside one Julian year and differ by one for a month running into the next, which is why month 1 and months 2 to 12 read back correctly and only month 13, 1 to 24 March, did not. The month and the day now come from the inversion and the year is taken as written, which is right under either reading of the callback. Localize's comment and its stand-in calendar had both documented the contract the other way, so nothing caught it; the stand-in now shifts the year as Calendrical does, and two of its tests fail without the fix. Measured against the real calendars: all 5,480 dates of 1699 to 1701 across the five Julian year-start calendars read back as written, where 815 of them read a year early. Found from Tempo. 2026-10-15, v1.4.0.

* [x] **A month that begins after its first day writes from its year and month** — `Localize.Date.to_string(%{year: 1751, month: 3, calendar: Calendrical.Reform.England}, format: :yMMM)` is "Mar 1751", where it was an `InvalidValueError`. A year and a month name no day, so what the calendar is asked is now whether it holds that month of that year: the month's 1st is asked about first and answers for the month, and a month that does not hold it is asked for its days (`month/2`). England's 1751 began on 25 March, so that March holds the 25th to the 31st and no 1st; its February holds no day at all — the year ran from March to December when England moved the year's start to January — and is still refused, a month with no days being no month of that year. A reform can leave a gap inside a month too, September 1752 holding the 1st, the 2nd and then the 14th on, so the days are asked for rather than reasoned about. `month/2` is not among the callbacks a calendar must answer, so one that does not answer it keeps the first day's verdict. Found from Tempo. 2026-10-15, v1.4.0.

* [x] **A calendar of weeks is written and read as any calendar** — its dates are a year, a month and a day of the month, so the own notation at standard formats, the week skeletons and the week read from the month field are gone; a week date is the calendar's `date_from_week_date/3`, text its own formats do not read is read in the calendar its `parsing_calendar/0` names, and a day above 31 reads back. 2026-10-13.

* [x] **`Localize.Calendar.ISO` is a full calendar** — it declares the `Calendar` behaviour, answers `year/1`, `month/2`, `week/2` and their kin with dates of itself where they were `Calendar.ISO` dates, and reads a written date as its own (`parsing_calendar/0`); `Localize.Calendar.parsing_calendar/1` and the locale's weeks go through `answering/1`, so a value held in it formats as the `Calendar.ISO` value does (1,390 formats compared, none differs). For Tempo, which holds it inside for `Calendar.ISO` (user, 2026-10-11). `solar_term/2` stays `{:error, :undefined}`. 2026-10-11, v1.4.0.

* [x] **`Localize.Calendar.ISO` answers the behaviour's day arithmetic** — `days_in_week/0`, `date_to_iso_days/3` and `date_from_iso_days/1`, which `Calendrical.Behaviour` now declares and its conformance test holds this module to. Nothing in Localize calls them: the module exists to answer the whole behaviour for `Calendar.ISO`, and the test that requires them lives in Calendrical, which is why they have no caller here and why they were held back until Calendrical confirmed. Two of the three have `@doc false` equivalents in the standard library that give the same answers; these are written over the documented `naive_datetime_to_iso_days/7` rather than depending on them. The module now exports 35 functions beyond the `Calendar` behaviour, so the count of 27 in the 2026-10-02 entry below is of that date and not of the behaviour today. 2026-10-10, v1.4.0.

* [x] **The named day reads back through the calendar's `date_from_julian_date/3`** — one `calendar_date/4` in `Localize.Date.Parser` converts a written date into its calendar's own fields, at each of the three places the named month was placed in its year: the date assembly and both interval paths. Where a calendar exports `date_from_julian_date/3` the year, month and day go through it together; every other calendar keeps the `named_month/3` path untouched, and a calendar answering what is no date of three integers leaves the month `:invalid` for the existing rejection to report. **The callback takes the calendar's own year with the named month and day, not a wholly Julian date**: a date is written with the year it belongs to in that calendar — "January 5, 1750" for the year that began in March 1750, as Old Style numbering has it — so only the month and day arrive renamed. A first version that shifted the year read two of nine dates a year early. **Verified against a stand-in, not against Calendrical**: `Localize.Test.CountedMonthCalendar` models `Calendrical.Julian.March25` — thirteen counted months with March at each end, month 1 day 1 named 25 March — and nine dates round-trip through it, with an interval, a map read and `Calendar.ISO` and `LadyDayCalendar` as guards. Calendrical is not a dependency here, so round-tripping a real `Calendrical.Julian.March25` is unconfirmed, and if its implementation takes the Gregorian year the two sides will disagree in January, February and the March that closes the year. Logged from the Calendrical session, 2026-10-09. 2026-10-10, v1.4.0.

* [x] **Superlinear parsing of long text is bounded rather than made linear** — reading a date and time tries each place the text could divide into a date half and a time half, so the divisions grow with the text and each is read over text that grows with it: the cost is the square of the length, 1,599 divisions and 232 ms at 8,000 bytes against 1.7 ms at 500. Linear reading would mean giving up the exhaustive search that reads ambiguous text at all, so `Localize.DateTime.ParseOptions.validate/2` — the gate every parse function passes through, `Localize.DateTime.Parser.parse/2` among them — now refuses text past `max_parse_length/0` with a `Localize.DateTimeParseLengthError`, 1,024 bytes by default and `config :localize, :max_parse_length` to change it. 8,000 bytes costs 0.02 ms where it cost 232, and 1,024 bounds the worst at 4.8 ms. The bound is measured, not guessed: the longest text any of the 657 locales writes is 666 bytes, a full Dzongkha interval of two zoned date-times, and 329 for one date and time; a test holds the bound above what the locales that write the longest produce. Only `DateTime.parse/2` was superlinear — `Date.parse/2` grows 2.7x for 8x the text, `Time.parse/2` is flat and `Interval.parse/2` 1.8x. Logged from the Calendrical session, 2026-10-09. 2026-10-10, v1.4.0.

* [x] **Calendrical writes and tests a fixed offset as Localize now reads one** — Calendrical reads one as Localize does (`45df1fc`): a fixed offset's zone is the offset itself, so `Calendar.ISO` writes the offset, then the abbreviation and the zone after it, and the `Calendrical.DateTime.parse/2` doctest and the `TimeZone.resolve/3` expectations were moved to that shape rather than Calendrical diverging from the stdlib rendering (user, 2026-10-07: "We need to respect the std lib formats as well"). Two behaviours proved deliberate on reading Localize rather than regressions: an offset is bounded by ISO 8601's 23:59:59 and not the ±14:00 any IANA zone keeps, so `+15:00` is read; and `UTC0` is UTC, TR35 reading a localized GMT format's number with "+, -, or nothing" before it. Six gates green in both. 2026-10-07.

* [x] **Move the CLDR pin to the final release** — `priv/localize/cldr_repo_ref` names `release-49`. Of beta4's data only two things moved: the annotations, reordered but identical in content and not ingested, and `no.xml`'s standard currency pattern, which dropped its explicit negative subpattern. That changes the `no`, `nb`, `nn` and `nb-SJ` ETFs, but none of their output, since the implicit negative renders the same; the other 653 locales are byte-identical. The release notes' new items are covered: `typeValue`, the `scope="core"` menu names (now also through `Localize.Calendar.display_name/3`, BCP 47 values and TR35's `SeparateKeyValue`), and the `numberSystem` attribute on `<currency>`, which no locale uses. 2026-10-22.

* [x] **Move the CLDR pin to beta4** — `priv/localize/cldr_repo_ref` names `release-49-beta4`; the JSON was rebuilt and supplemental and all 657 locales regenerated from it, and **every byte is identical to beta3's** — `priv/localize/locale_hashes.etf`, which covers all 657, did not change — so nothing was republished and the data version stays `49:0`. beta4 is 39 files over beta3 and only two are data: `common/supplemental/windowsZones.xml`, which we do not ingest, and the decimal conformance fixture, regenerated against ICU4J 79.1 (CLDR-19820). The TR35 diff is editorial, renaming “Common Locale Data Repository (CLDR)” to “Unicode Common Locale Data & Rules (CLDR)” across eleven chapters; `tools/pom.xml` moved `icu4j` to `79.1-SNAPSHOT` and left `<java-release>` at 21; and `Ldml2JsonConverter` now copies `pathCoverage` files into cldr-core, which we never read, every supplemental file being named explicitly. The regenerated fixture resolved eight recorded ICU divergences in CLDR's favour — `af` compact short, `gl` grouping and percent, `ig`, `ps` and `ta` compact, and `ur` percent — leaving only the `[#E0]` scientific family and `bn` compact long. Six gates green. 2026-10-13.

* [x] **Move the CLDR pin to beta3** — `priv/localize/cldr_repo_ref` names `release-49-beta3` and the sources, supplemental and all 657 locales were regenerated from it; the data version stays `49:0`, which is not bumped until 49.0 ships to hex. Both commits the old pin carried over beta2 are in the tag (CLDR-19774 `424a011014`, the Manitoba DST change `016a645a70`), so nothing was dropped. 79 locale hashes moved: `en-IN` and `hi-Latn` (whose CLDR parent is `en_IN`) for CLDR-19833 restoring lakh and crore, `fr-CA` for CLDR-19824's `Hv` pattern, and the other 76 — every plural-rich language — for CLDR-19837, a data race in the JSON converter's per-language cache of coverage variables, target plurals among them. Plural rules themselves did not change. Six gates green. 2026-10-08.

* [x] **MF2's `calendar` option reaches into Calendrical** — the option now names the calendar on the message's locale as its `-u-ca-`, the value TR35 has it override, and a locale's `-u-ca-` is honoured generally: a value is converted into the calendar the key names before it is formatted, where the key was read only for the week rules of `-u-ca-iso8601`. The module comes from the value's own calendar through an optional `calendar_from_cldr_calendar_type/1`, answered for every Calendrical calendar (32 of them, by `Calendrical.Behaviour`, the month, week, Julian and composite compilers), so Localize names no package and `Localize.OptionalDependency` is gone with its only call site. 2026-10-07, v1.4.0.

* [x] **A composite calendar's dates of its earlier calendar do not read back** — a calendar names the further calendars its dates are read in with an optional `parsing_calendars/0`, modules and not CLDR types, and a date is read in each, converted, and held to the calendar the composite writes its day in (Localize's side 2026-10-06). `Calendrical.Composite` now answers it from the member calendars its compiler already holds, the base first and the rest in the order they take effect, so every composite answers at once and a member in effect twice is named once: `Localize.Calendar.parsing_calendars(Calendrical.Reform.Japan)` is `[Japan, LunarJapanese, Japanese]`, and "Mo5 11, 1872" reads back, as do a leap month's date whose cyclic year trails its era year and a 1700 one. 2026-10-07, v1.4.0.

* [x] **An inflection file already in the data directory is never checked against the manifest** — artifacts now live under a directory named for `Localize.Inflection.Provider.data_version/0`, mirroring the CDN layout the same version addresses, so a file of an earlier data version is unreachable rather than merely detectable and the `File.exists?/1` skip in the download task and in `Localize.Inflection.Locale.artifact?/1` is correct by construction. Generation, the hash manifest and the R2 upload write and read the same versioned path, and `mix localize.download_inflection --prune` removes superseded version directories. Recording the version inside each artifact, as `Localize.Locale.Provider.Cache.stale?/1` does for locale data, would have meant decoding up to 11 MB to learn whether to read it, on a path that runs for every resolve. 2026-10-07, v1.4.0.

* [x] **The number, unit and RBNF modules are checked against TR35** — the 44 places that gave ICU as the reason for a behaviour stand in [plans/tr35-audit.md](plans/tr35-audit.md): RBNF's rollback is by TR35's sentence, with no text of CLDR 49's rules changed, and three behaviours keep CLDR's own test data where TR35's sentence differs (CLDR draft 16). Held by the conformance suites of the full run, 32,776 tests. 2026-10-06, v1.4.0.

* [x] **An interval is read with its own format** — `Localize.Interval.parse/2` takes `:format` as the interval's format and reads the patterns of its interval item, then two dates written whole, then one date as the range of that date alone (mine), where each end was read with the format and "Jun 16 – 20, 2026" at `:medium` was an error. Of 434,280 intervals written at eight formats in 329 locales and 33 calendars, 423,280 read back as the dates written, 10,857 at `MMMd` across years as the reference year's, the format writing none, and 143 are CLDR's patterns no reader can take for the two dates (drafts 01, 09, 11 and 17). 2026-10-06, v1.4.0.

* [x] **The fourteen choices TR35 is silent on are decided** — on recommendation (user, 2026-10-06), each with its reason in [plans/tr35-audit.md](plans/tr35-audit.md): a relative time's named form is for a whole offset alone, TR35's own rule was in its text for three, and ten stand. In 329 locales and ten units the 10,323 offsets a hundredth from a whole number that were named are the number, and the 29,610 whole offsets are as they were. 2026-10-06, v1.4.0.

* [x] **Two times of a day are written whole where no interval format has their fields** — TR35's last step, where the date was written once beside two times with seconds, the default format among them; it reverses the decision of 2026-09-14. Of 162,915 date and time intervals of one day in 329 locales and 35 calendars the 65,202 at a format with seconds are two whole values about the fallback pattern, and the 65,142 with CLDR's `Hm` or `hm` item keep the date once. 2026-10-06, v1.4.0.

* [x] **An hour is read only in the range TR35 gives its field** — `h` 1 to 12 and `K` 0 to 11, where `h` read 0 and `K` 12. The 102,648 times written at thirteen formats in 329 locales and three calendars read back as they did before. 2026-10-06, v1.4.0.

* [x] **An interval writes the fields its format names and no others** — TR35's steps on both interval paths: two values alike in every field written are one, and where the item has no pattern for their greatest difference each is written whole about the fallback pattern, with no year, month, day or era added; it reverses the decision of 2026-09-14. Of 651,600 date intervals in 329 locales and 35 calendars 139,825 changed, each into one value or two whole ones, and none is one of two unlike values or two of two alike. 2026-10-06, v1.4.0.

* [x] **A fixed offset is a `DateTime` whose time zone is the offset** — `"-05:00"`, where it was `"Etc/UTC"` beside a non-zero offset, with `Localize.TimeZoneDatabase` to know such a zone; TR35 has a parse give "a simple offset from GMT". All 25,333 date-times written with seven offsets at eleven zone symbols in 329 locales read back at the offset written. 2026-10-06, v1.4.0.

* [x] **A locale the VM's literal memory has no room for is refused** — `Localize.LiteralMemory` measures what a `:persistent_term` write needs against the literal area's free space and returns a `Localize.LiteralMemoryError` naming `+MIscs`, where the VM stopped; every other kept term skips the write. Held by its unit tests in a VM of 16 MB, no locale or calendar bearing on it. 2026-10-06, v1.4.0.

* [x] **A skeleton's missing field is appended in every calendar** — a skeleton is matched against the calendar's own formats and then the Gregorian calendar's, as TR35 has a calendar inherit them, and the field no format has is appended. Of 130,364 dates at twelve skeletons in 329 locales and 35 calendars the 28,045 that were errors are written, 2,632 changed, the Chinese and Dangi calendars' `yw` and `MMMMW` as decided, and none is unwritten. 2026-10-06, v1.4.0.

* [x] **A week date in every ISO 8601 form is a calendar of weeks' own** — "2026-W25-2", "2026W252" and a week without its day, alone and before a `T`, and a week the calendar does not have is no date (mine). All 13,818 such texts for the two calendars of weeks in 329 locales read as the calendar's week, and the 5,922 dates at three patterns of `Y`, `w` and `e` read back. 2026-10-06, v1.4.0.

* [x] **A pattern's month and day name no date of a calendar of weeks** — recorded in the guide: a pattern writes the calendar's own answers, its period and day number, which are not read back as a date, and a pattern is read before the calendar's notation (mine). The 1,974 dates at "y-M-d" in 329 locales read as another date, as recorded. 2026-10-06, v1.4.0.

* [x] **`Localize.Calendar.localize/3` returns an error for a value that lacks its part's field** — a `Localize.DateTimeInvalidInputError` naming the field, where a map without a month was January. Of 174,032 values in 329 locales and 35 calendars the 76,139 that lack the field are that error, the 94,274 that hold it are as they were, and 3,619 are the errors they were, an era CLDR does not name and a calendar of weeks' month without its year. 2026-10-06, v1.4.0.

* [x] **A year, and a year and a quarter, are read as a calendar's own fields** — read as a map for a calendar whose dates are read in another they name no day to convert, so a calendar of weeks' "2023 AD" is `%{year: 2023}`, where it was an error, and "Q2 2023 AD" the year and the quarter, where it was the quarter's whole first day (mine). All 7,896 such texts at four skeletons in the two calendars of weeks and 329 locales read back as the fields written. 2026-10-06, v1.4.0.

* [x] **A related year is read as the calendar's year that begins in it** — found by asking the calendar, each candidate's own related year saying how far off it is, and of two years that begin in one Gregorian year the nearer the reference date (mine), where the year was taken as far from the reference date's as the related years are apart: the Islamic calendars' "AH 1699-12-28" was an error read in 2026. In 329 locales the 1,994 dates of the five Islamic calendars at "G r-M-d" that were errors read back, and none that read back is lost. 2026-10-06, v1.4.0.

* [x] **A cyclic year's name beside an era is the year of that name in the era** — `Calendrical.LunarJapanese`'s "Genroku (1688–1704) geng-chen 4 29" is 1700 whatever the reference date, the nearer of two in an era of more than sixty years and an error where the era has none (mine), where it was the year of the name nearest the reference date. In 329 locales the 1,316 such dates at "G U M d" that read as another year read back, and none is lost. 2026-10-06, v1.4.0.

* [x] **A date's ordered patterns are kept for its locale and calendar** — with each pattern's literal text, lax order, day, two-digit year and era, the variants and the mixed years, in `:persistent_term` as the regexes are, up to about 80 KB, where they were worked out on every call: `en`'s "Jun 16, 2026" reads in 0.4 ms where it took 5, and a text nothing reads in 1.3 where it took 7.6. The reader's regression sweeps are the same to the byte: 542,409 standard-format dates and intervals in 33 calendars and 657 locales, 112,189 dates without a year about a dash and 63,072 texts through the date and time reader. 2026-10-06, v1.4.0.

* [x] **An inverted range names its dates in the calendar asked for** — a range read for a calendar whose dates are read in another returned a `Localize.DateRangeParseError` holding the Gregorian dates the text was read as; the two dates, and the input where it is the pair, are converted as a range that is read is. All 5,922 inverted ranges written three ways in the two calendars of weeks and 329 locales name their dates in the calendar. 2026-10-06, v1.4.0.

* [x] **A calendar of weeks' date at a skeleton is its week and its weekday, and reads back** — a skeleton's month is the week and its day the weekday (user, 2026-10-04 and 2026-10-06; `yMMMd` as `ywE` is mine), in the formats of the calendar the dates are read in, where the period and day number were written as a month and a day, "M06 2, 2026 AD", and read as nothing. In the two calendars of weeks and 657 locales all 86,724 dates at eleven skeletons read back with the skeleton and with none where none did, 31,528 of 31,536 dates and times with theirs (the rest `bal-Latn`'s and `fr-CM`'s 12-hour patterns with no day period), all 35,478 intervals with none and 29,565 with theirs (the rest the skeleton widened across years, Open), and two dates and times of a day write the date as the date alone does in all 10,512; the sweep found and fixed a pattern's `''`, a week read without its year, the time's calendar in 26 locales and the date of two times of a day. 2026-10-06, v1.4.0.

* [x] **An interval at a standard format takes the format's numbering** — CLDR states a numbering on a date format's pattern and TR35 has it cover every numeric field, so an interval of two whole dates at the format is written in it and read back (user, 2026-10-06): `he`'s Hebrew medium interval is "א׳–ה׳ בתמוז ה׳תשפ״ו" where it was "1–5 בתמוז 5786", as ICU4C still writes it. Of the 760 intervals in the 17 locales and 35 calendars whose format states one (`hanidays`, `hanidec`, `romanlow`, `hebr`, `jpanyear`), all have the numbers of the date alone where 290 had, and all read back; a year below 1 that `jpanyear` spells "マイナス" is read too. 2026-10-06, v1.4.0.

* [x] **An interval item's year is never changed in kind** — TR35's matching takes the item CLDR keys by `y` for any year symbol and its adjustments never turn a name into a number or a number into a name (user, 2026-10-06: "we follow TR35 - ICU only where it also agrees with TR35"; the recommendation accepted that morning, both dates in full, was ICU's), so `en`'s Chinese medium interval is "Mo5 2 – 6, bing-wu" beside the date "Mo5 2, 2026", and a numbered year takes the numbered year asked for, "5/2/2026 – 5/6/2026". Beside ICU4C's pattern generator in 656 locales (18,368 dates at 14 skeletons) 14,091 are the same where 13,185 were and none that was the same differs. The cost, measured: a name says no cycle, so of 23,688 intervals of the four calendars of cyclic years in 329 locales, at dates thirty years and more from the reference date, 14,133 read back where 19,700 did (Blocked: the report to CLDR). 2026-10-06, v1.4.0.

* [x] **An interval across sixty-year cycles is written with both dates in full** — two dates of different cycles are each written as the format writes a date alone (user, 2026-10-06), TR35 not saying whether the cycle is a field, where the item's year wrote them alike, "5/2/43 – 5/2/43" for `en`'s `yMd`; a skeleton with no year is widened with one first (mine). Of 775,644 intervals in 657 locales and 35 calendars none of a calendar without cycles is written otherwise by it; beside ICU4C, 110,930 of the 124,640 across cycles with a year are the same where 41,855 were, and 59,089 of 67,014 read back where 43,908 did. 164 that read back no longer do: two dates exactly sixty years apart at a format that names the year by its cycle alone are written alike, as ICU4C writes them. 2026-10-06, v1.4.0.

* [x] **`G` for a Chinese or Dangi date is the number of the year's cycle** — CLDR names no era for those calendars and TR35 does not say what `G` writes there, so it writes the number of the sixty-year cycle, counted as ICU counts it (user, 2026-10-06), in the numbering of the date's numbers, and a cycle beside a year's place or name is read as the one year the two name. `G` was an error in 165,564 texts of the Chinese, Dangi and Vietnamese calendars in 657 locales; 108,633 of 110,208 are ICU4C's text, the rest the related year's Latin digits (TR35) and `bn-IN`'s CLDR 49 digits, all 55,188 dates written with it read back, and no other calendar's `G` is written otherwise. 2026-10-06, v1.4.0.

* [x] **An interval's compiled patterns are kept for its locale and calendar** — as a date's are (user, 2026-10-06), in `:persistent_term`, where they were compiled on every call: an `en` interval no early pattern reads is read in about 2 ms where it took 80, at up to 300 KB for a locale and calendar. The reader's regression sweeps read back everything they did: 542,409 standard-format dates and intervals in 33 calendars, 112,189 dates without a year about a dash, 63,072 texts through the date and time reader and 86,724 intervals in full, none read before and not now. 2026-10-06, v1.4.0.

* [x] **An interval typed without years across the new year ends in the year after** — "Dec 28 – Jan 3" was an inverted range of the reference date's year; the later date is of the year after where it would otherwise come before the earlier, by the calendar's own days, less than a year on and never an earlier day of one month (user, 2026-10-06), in an interval pattern, about a separator and as two strings, and a date written without its year beside one written with it is in that year or the one next to it (mine). Swept in 657 locales and 23 calendars (256,887 texts) and in 80 locales and 35 calendars with the reform calendars' earlier regimes (142,240): all read back but `wae`'s (CLDR data), numeric dates read without their format in 13 locales, and the Japan reform calendar's before 1873 (Blocked, the composite calendar); those sweeps and the 176,002 texts of a date beside a dated end are the same on the batch's last state as on the item's own. 2026-10-06, v1.4.0.

* [x] **A zone keeps its metazone from 1970 on** — a first metazone period CLDR gives no beginning begins at 00:00 on 1 January 1970 in UTC, as ICU begins it (user, 2026-10-06), so New York in 1965 is "GMT-05:00" and "New York Time"; a metazone's name is still read with an earlier date. Against ICU4C in 656 locales, 551 zones and six moments (8,674,944 texts): agreement before 1970 rose from 3,659,852 to 5,579,306 of 5,762,304, nothing from 1970 on changed, and every one of 5,402,160 names written at three moments before 1970 reads back. 2026-10-06, v1.4.0.

* [x] **A skeleton is matched against the locale's available formats alone** — decided (user, 2026-10-06): the standard formats' patterns are not added to the patterns a skeleton is matched against, though TR35 names "the predefined patterns" and ICU4C adds them, since CLDR's own conformance data is made without them and 43 of its 279 locales fail with them. Nothing changes in the library; the difference from ICU4C is recorded in `guides/icu_divergences.md` and held by `test/localize/datetime/skeleton_conformance_test.exs`. 2026-10-06, v1.4.0.

* [x] **A year's name beside its number stands when a numbered year is asked for** — a skeleton that asks for the related year (`r`), the extended year or the week's year had its symbol put in the place of every year of the pattern it matched, the name's too, so root's Chinese "r(U)" was "r(r)": the skeleton `r` wrote "2026(2026)" in 543 locales, and `rMMMEd` in `en-CA` "Tue, Mo5 2, 2026(2026)". TR35's adjustments "should never convert a numeric element in the pattern to an alphabetic element, or the opposite", and the name stands, "2026(bing-wu)", as ICU4C writes it; a pattern with the name alone is adjusted as before. Of 15,768 Chinese and Dangi dates at twelve such skeletons in 657 locales 4,708 had a year twice and none has, and 8,597 are ICU4C 78.3's text (5,119 before); 9,152 of 2,645,082 skeleton renderings in 33 calendars change, each a doubled year, and the 256 dates and times of 714,816 that a semantic skeleton wrote so read back. No date, interval or date and time reads otherwise in the other sweeps. 2026-10-06, v1.4.0.

* [x] **A date and time is read with the semantic skeleton it was written with** — `Localize.DateTime.parse/2` ignored a `Localize.DateTime.SemanticSkeleton` given as `:format` and read each half in any of the locale's formats; it reads each half with the skeleton's date fields or its time fields, as it reads with a skeleton or a pattern, so text of another format is refused. A skeleton whose minutes are optional writes a time on the hour without them, "2 PM", which `Localize.Time.parse/2` could not read with it: the reader has no value to choose by as the formatter has, and reads either. Of 714,816 dates and times and times alone written with a semantic skeleton in eleven calendars and 657 locales, 4,812 more read back (714,379) and none fewer; the 437 left are a year's name replaced by the related year, "2026(2026)" (256, a fault of the formatter's own), and CLDR's 12-hour patterns with no day period and `kek`'s week-based year (181). 2026-10-06, v1.4.0.

* [x] **A date and time is written with the numbering its date format states** — CLDR gives a date pattern the numbering of its numeric fields, the `numbers` attribute, which TR35 makes the pattern's, and the date half of a date and time lost it: `he`'s Hebrew date and time was "1 בתמוז 5786, 14:30" beside the date's "א׳ בתמוז ה׳תשפ״ו", `zh`'s Chinese day "2" beside "初二", `ja`'s first year of an era "1" beside "元" and `haw`'s month "6" beside "vi", where ICU4C writes each as the date alone. All 72,270 dates and times at the standard formats in eleven calendars and 657 locales now hold their date as it is written alone (210 did not, in the 17 locales whose formats state a numbering), as the 144,540 date-time intervals do (351 did not), and 142 more read back with the format they were written with; none of 289,080 rows is worse, nor of 714,816 written with a semantic skeleton. 2026-10-06, v1.4.0.

* [x] **An interval whose item names the year is read with the related year written in its place** — the formatter writes the year a format asks for where CLDR's interval item has its year, so `en`'s Chinese medium interval, from the item "MMM d – d, U", is "Mo5 2 – 6, 2026", and the reader offered the related year only for an item's `y`: it reads it for an item's `U` too. 1,979 more of the 195,257 intervals at the standard formats in 35 calendars and 657 locales read back, every lunisolar medium interval among them, and 2,930 more of 183,582 at other dates and formats, 2,073 of which were read as another range; none fewer. The 248 left at the standard formats are written from CLDR patterns that cannot be read back (`sv`'s day written twice, `sw`'s month written once, `om`'s two orders), which the reports to CLDR under Blocked cover. 2026-10-06, v1.4.0.

* [x] **A date two of a locale's formats read is read by the one whose own separators it has** — `af`'s `GyMd` in the generic calendar is "M-d-y G" beside a `yyyyMd` of "d/M/y GGGGG", and its "10-7-2569 BE" was read by the second, a hyphen for its slash, as the tenth of July: a format whose own text is in the input is tried before one that reads it leniently, as an interval's patterns are, and a format's variant is never moved up, the formatter writing it only when asked (`en-CA`'s "5/3" stays the third of May). Of 1,306,116 dates of every month in 657 locales 535 more read back and none fewer, and 16 more of 63,072 read as whichever value the text is; the 1,235 left are in locales whose two formats share their separators (`am`'s "1/7/5785 AM"), which only the data can tell apart. 2026-10-06, v1.4.0.

* [x] **An interval written without a year is of the reference date's year** — two dates an interval format reads with no year, `en`'s "Jun 16 – 20" at `MMMd`, had no year to be dates of and were read only as two partial dates with `as: :map`: each is a date of the reference date's year, as a date alone written without one is. All 57,904 intervals written without a year at eight formats in eleven calendars and 329 locales read back (39,776 before, and 624 of the rest as another range). 2026-10-06, v1.4.0.

* [x] **An interval is read with the spaces beside its dash left out or put in** — an interval's pattern was read only with the spaces it has about its dash, so `en`'s "Jun 16–20, 2026" was an error, as `de`'s "16. – 20.06.2026" was with them: TR35's parsing has spaces "ignored (except to delimit the tokens of the input string)", and a dash delimits without them, so the spaces beside a dash are optional wherever the pattern has it (`fil`'s Hebrew "d – MMM d y" is split at its second day) and the rest of the text between the dates is kept (`hy`'s "dd MMM, y թ․ – dd MMM, y թ."). Of 52,091 intervals with one en or em dash at five formats in eleven calendars and 329 locales, 51,551 read back as written, without the spaces and with them (23,410 before), the other 540 not reading as written either; none of the 195,257 at the standard formats in 35 calendars and 657 locales or the 183,582 with an era reads otherwise, and none of 59,787 single dates is read as a range. 2026-10-06, v1.4.0.

* [x] **An interval in a year two eras share is read** — a date an interval writes without its month asked the calendar which year its year of the era was with no month, and 2019 alone is neither Heisei 31 nor Reiwa 1, so `en`'s "May 1 – 5, 1 Reiwa" and the medium interval of 25 locales in an era's first or last year were errors: each date asks with the month and the day it takes from the other. The 102 such intervals of 105,280 dates and intervals in 329 locales read back, and none of 183,582 intervals with an era or 195,257 at the standard formats reads otherwise. 2026-10-05, v1.4.0.

* [x] **A numbered field takes the abbreviated width of a named format** — TR35 says only that a number and a name are far apart, which left `GyMMMd` and `GyMMMMd` equally near `GyMd` in a calendar with no numbered format beside an era, and the order of the two ids chose the wide month: a name is measured from the abbreviated width and a number by its digits, as CLDR's reference generator and ICU measure them. `GyMd` at every era width in the four lunisolar calendars takes `GyMMMd` (5,096 of 2,645,082 skeleton renderings in 657 locales, and no other changed), and 198 more rows of CLDR's `skeletons.tsv` agree, none fewer; in the 32 locales whose `GyMMMd` names the year by its cyclic name alone, a date more than thirty years from the reference no longer reads back from `GyMd` (744 of 183,582 sample intervals). No row that agreed with ICU4C stopped agreeing. 2026-10-05, v1.4.0.

* [x] **An interval is written and read in the order the locale's fallback pattern states** — TR35 makes the fallback pattern the order of every interval pattern and ICU4C applies it, so `kek`, whose Gregorian pattern is "{1} – {0}", writes its interval formats the later value first, "20/8/2027 – 16/6/2026" and "14:30–10:00", as it joined two dates already, and reads them so; the same dates the other way round are an inverted range there, as the later date first is in `en`. A date written once beside two times stays before them, and an open interval keeps no space where its missing value was. Of `kek`'s 2,970 intervals in 33 calendars the 1,834 that read back still do, 1,120 of them rewritten, and no other locale's fallback pattern is latest first. 2026-10-05, v1.4.0.

* [x] **The first year of a Japanese era is read as `ja` writes it** — its full, long and medium dates take CLDR's `jpanyear` numbering, whose year 1 is 元, and "令和元年5月1日" was an error, where a day in `hanidays` and a month in `romanlow` were read: a year an algorithmic numbering writes otherwise than in digits is read before the digits. The 27 dates of five eras' first years that `ja` writes so, of 105,280 in 329 locales, read back, and none reads otherwise. 2026-10-05, v1.4.0.

* [x] **A year of an era is read where the calendar renumbered its years after the era began** — `Calendrical.Reform.Japan` counts its years from 645 until 1872 and as the Gregorian calendar does from 1873, so Meiji, which begins in its year 1224, was counted on to years it does not have: no date from 1 January 1873 to the end of Meiji in 1912 was read. The year is counted from the year CLDR gives the era's beginning as well, and the calendar is asked whether it writes that year so. Of 105,280 dates and intervals written on each side of the reform and of each era's beginning, in 16 calendars and 329 locales, 11,816 more read back and none fewer; the calendar's lunisolar dates before 1873 are still not read (Open). 2026-10-05, v1.4.0.

* [x] **An interval is read by the pattern whose own separators it has** — `ha`'s `yMd` item writes a year's difference with root's year-first pattern, "26-06-16 – 27-08-20", which its own day-first pattern read through a lenient separator as 26 June 2016 to 27 August 2020: a pattern whose literal text is in the input is tried before one that reads it leniently, and 131 intervals in `ha`, `sah`, `yi`, `kk` and `az-Cyrl` read back as written. With the range fix below, 419 more of the 195,257 intervals at the standard formats in 35 calendars and 657 locales read back and none fewer, and no single date reads otherwise. 2026-10-05, v1.4.0.

* [x] **A range is cut at every place its separator is found** — where a locale's fallback pattern joins two dates with a hyphen, as `da`'s and `el`'s do, a calendar of weeks' "2026-W25-2-2026-W27-1" was cut after "2026" and was no interval: every cut is tried and the first with a date on each side taken, so the 288 intervals of the two calendars of weeks in 16 locales read back, "October 5, 2026 to October 10, 2026" is not cut inside "October", and the text a fallback pattern writes before its first date (`fr-CH`'s "du {0} au {1}") is read. Of 59,787 single dates in 13 calendars and 657 locales none is read as a range, by `Localize.Interval.parse/2` or by `Localize.DateTime.Parser.parse/2`. 2026-10-05, v1.4.0.

* [x] **An interval's date without an era is of the era beside it, and a narrow era is read** — an interval item writes its era once, and the date without it takes the era of the date beside it, where it took the reference date's; a narrow era name is read wherever it names one era, by a format that states it before one that only allows it, as `sv-AX`'s "8-01-07 R" is its `GyMd`'s and not its short date's. Of 183,582 intervals with an era in 31 calendars and 329 locales 23,822 more read back and none fewer, as do 2,077 more of the 195,257 at the standard formats in 657; no single date of 1,306,116 reads otherwise. 2026-10-05, v1.4.0.

* [x] **A Hebrew date in Elul is read beside its era** — the calendar is asked about the month of the year that CLDR's number names, where it was asked about month 13 of a common year of twelve: of 1,306,116 dates of every month in 29 calendars and 657 locales, the 4,726 that were an error or another date, all Hebrew, read back, as do 704 of the 706 intervals ending in Elul; `mn`'s narrow Hebrew "7", Adar's and Adar II's alike, is read too. 2026-10-05, v1.4.0.

* [x] **A narrow month name is read where it names one month** — where a format writes a narrow month and the calendar's narrow names are each one month's, as `mn`'s Roman numerals are and `en`'s "J" is not: `mn` alone writes one, in five formats and 37 interval patterns, so its `yM` "2026 VI" and its numeric intervals read back (52 of its 54 dates that were not, the two left Hebrew), and of 1,486,134 narrow months written in 29 calendars and 657 locales none reads as another month. 2026-10-05, v1.4.0.

* [x] **A format with a variant is read as the formatter writes it** — `en-CA`, the one locale with variants of its date formats, has its standard and default patterns read before their variants: its short date in a calendar it takes from `en` ("5/2/2026", read day first in ten of 173,576 dates) and its numeric intervals, items of two patterns the reader passed over (42 of 195,257 intervals, CLDR's month-first "6/16/2026–6/20/2026" among them, which the formatter writes as ICU4C does). 2026-10-05, v1.4.0.

* [x] **A skeleton's year is a number at every width** — a `y`, `r` or `u` request takes a numbered year's format before the cyclic year's name, `U` being a name at every width, by TR35's larger distance between a numeric and a text field: `en`'s Chinese `yMd` is `yyyyMd`'s "5/2/2026", not `UMd`'s "5/2/bing-wu", and `en-AU`'s Buddhist `yMMMd` "19 Apr 2566 BE", not "19/04/2566"; 21,968 of 1,127,700 dates in 33 calendars and 657 locales changed, none away from ICU4C. 2026-10-05, v1.4.0.

* [x] **A 24-hour hour agrees with a day period beside it** — TR35's parsing checks "the dayperiod … for consistency with the hour", so an `H` or `k` hour its day period does not hold is no reading: `ksh`'s `Hmsv`, "H:mm:ss a v", read "4:00:00 n.M. GMT+5:30", which `hmsz` writes for 16:00, as 04:00. 2026-10-05, v1.4.0.

* [x] **A string with two readings is the zone that writes it at the date** — `resolve/3` takes the first reading whose zone is written as the string then: `it`'s "Ora dell’Europa orientale (Kaliningrad)" is Kaliningrad in 2026 (Minsk before), "Malaysia Time" in 1975 Kuala Lumpur at +07:30 (Kuching in 279 locales), `sv`'s "Kaliningradtid" in a summer Kaliningrad's clock, each the moment ICU4C reads; and a name qualified by a city is that city's zone, "Israel Time (Gaza)" Gaza. 2026-10-05, v1.4.0.

* [x] **A country or city qualifies a zone's name only after a name the locale writes** — TR35's sample parse reads "xxx (Italy)" as Rome whatever xxx is, and with it a 24-hour pattern read a time's day period into its zone, `en-GB`'s "4:00:00 pm (India)" as 04:00 in India, and a time's hour out of its year; "PM (India)" is now no zone. 2026-10-05, v1.4.0.

* [x] **A locale's GMT literal alone is GMT** — the 74 locales with a literal of their own read it with no offset as offset 0, "غرينتش" in `ar` and `ga`'s "MAG", as TR35's parsing has it ("HPG" is `Etc/GMT`) and ICU4C reads it in 647 of 656 locales; only "GMT", "UTC" and "UT" alone were. 2026-10-05, v1.4.0.

* [x] **An offset with no sign is read after the GMT literal** — "GMT 3", "UTC5:30" and "غرينتش ٣" are offsets east to `parse_zone/2`, `parse_offset/2` and `resolve/3`, as TR35's parsing allows "+, -, or nothing"; a zone that is a field of a date or time keeps needing the sign ("12:00:00 UTC 2026" is no offset of 20:26), and so does a number before a literal that follows it ("10:30 GMT"). 2026-10-05, v1.4.0.

* [x] **An offset before standard time is written whole and read back** — the localized GMT format and `Z` write the seconds TR35 gives them an optional field for ("GMT-07:52:58" and "-075258" for Los Angeles' -7:52:58, as ICU4C writes them), and the reader takes seconds after a one-digit hour ("GMT+3:30:45", "33045") and an hour to 23, Juneau's +15:02:19 before 1867. 2026-10-05, v1.4.0.

* [x] **The long localized GMT format has a two-digit hour in every locale** — `cs`, `fi` and `vmw` give their `hourFormat` a one-digit hour, the short format's, and `OOOO` wrote "GMT+5:30" and "UTC+5.30" with it; TR35's long format "always uses 2-digit hours field", so it is "GMT+05:30" and "UTC+05.30", as ICU4C writes them. 2026-10-05, v1.4.0.

* [x] **`Timezone.resolve/3` reads an offset in the digits of any numbering system** — `parse_offset/2`, `parse_zone/2` and `resolve/3` read the localized GMT format with "non-Latin numbers", as TR35's parsing has it: the 154,753 of 3,961,584 zone strings the formatter writes in 67 locales' own digits were an unknown zone, and the digits of all 78 numbering systems are read in any locale. Bytes that are not UTF-8 are an error where they raised. 2026-10-05, v1.4.0.

* [x] **A zone's name is read before a country in its shape, and its qualifier before a country's primary zone** — "Chile Time (Punta Arenas)" is Punta Arenas (Santiago in 289 locales), `ko`'s "사모아 표준시" American Samoa (Apia in nine) and `fo`'s "Vesturevropa tíð (Spania)" the Canary Islands (Madrid), as ICU4C reads each; a country with several zones stands for its primary zone last, after TR35's own steps. 2026-10-05, v1.4.0.

* [x] **A name of standard or daylight time is read with the time its zone keeps at the date** — the reading the formatter names so, by CLDR's `stdOffset` and `dstOffset` where a metazone period gives them, in place of the least and greatest offset within nine months: "Chile Summer Time (Punta Arenas)" in 488 locales, and any name near a change of its zone's offset, 3,366 strings in `en` from 1990 to 2027. 2026-10-05, v1.4.0.

* [x] **The location format writes a country's code where the locale does not name the country** — "CU" for Havana's zone in `su` and "ora de CU" in `oc`, as TR35 composes it and ICU4C writes it, read back only in a locale that writes the country so; a country name in the fallback format's shape, `fr-CA`'s "Saint-Martin (France)", is read whole. 2026-10-05, v1.4.0.

* [x] **An interval's two-digit years beside an era written once read back** — a standard format with `yy` and an era (the short date of `nl`, `de` and `lij` in the era calendars) writes such an interval, and its second year was read as the year itself, "69"; found by running the standard-format intervals through every calendar before and after the change that gave them their pattern's widths. 2026-10-04, v1.4.0.

* [x] **Specific zone names are qualified as CLDR's own formatter qualifies them** — `z` and `zzzz` take TR35's steps for the non-location formats, "Pacific Standard Time (Canada)" for Vancouver in `en`, and read back as their own zone; against `TimezoneFormatter` over 656 locales and 551 zones no name differs but where the tool departs from TR35. 2026-10-04, v1.4.0.

* [x] **Six zones keyed in snake case find their city and names** — Blanc-Sablon, Port-au-Prince, Porto-Novo, Ust-Nera, DumontDUrville and McMurdo were looked up under their lowercase names and never found, so they were written with the city their own name gives and not read from the locale's. 2026-10-04, v1.4.0.

* [x] **`zzzz` keeps the long localized GMT format for a zone with no name** — the user's decision, as ICU4C and ICU4X write it ("GMT+03:00" for Amman), though TR35 49's symbol table says the short one. 2026-10-04, v1.4.0.

* [x] **CI keeps the locales the test helper downloads** — by design (user): a test of every locale walks the locales on the machine, the downloaded ones in CI and all 657 on the maintainer's, where the matrix of the definition of done is run. 2026-10-04.

* [x] **A date-time in another calendar is named with the metazone its zone kept at the instant it names** — its fields are read through its calendar, where they were read as ISO's ("GMT+05:00" for a Persian date in Almaty that is "Kazakhstan Time"); zone names now agree with `Calendar.ISO`'s in 35 of Calendrical's calendars and all 657 locales. 2026-10-04, v1.4.0.

* [x] **`y` in the Chinese and Dangi calendars is the year's place in the sixty-year cycle** — written from the calendar's `cyclic_year/3` where the locale's data names the calendar's years by a cycle, as TR35 has it and ICU4C writes it ("40. 윤2. 29." in `ko`), with `u` for the year's number, and read back as the year of that place nearest the reference date. 2026-10-04, v1.4.0.

* [x] **An interval at a standard format takes the fields of its pattern** — its dates, its times and the times of a date and time are written at the widths, and in the clock, the single value is written with, where CLDR's `datetimeSkeleton` or the region's preferred hour cycle decided (dates in 71 locales, a short time in 5, a date and time's times in 14); a month numbered beside a word stays the named month. 2026-10-04, v1.4.0.

* [x] **A time is read only with an hour its field has** — a 12-hour field took its hour modulo 12 ("45:30 PM" was 21:30 and "13:30 AM" 01:30 in 618 locales, "45:30" 09:30 in `fr-CM` and `bal-Latn`); an hour over 12 there is now no time, as TR35's ranges and ICU's strict parse have it, "13:30 PM" included. 2026-10-04, v1.4.0.

* [x] **`Localize.Time.parse/2` reads ISO 8601's times alone** — after the designator `T` a time without its seconds, minutes or separators ("T10:30", "T10", "T103045"), and a time between colons in every locale ("10:30" in `fi`, whose own format is "H.mm"); digits alone stay unread without the `T`. 2026-10-04, v1.4.0.

* [x] **`Localize.DateTime.parse/2` reads ISO 8601's other dates and times either side of a `T`** — a week date, a day of the year and a date without separators before it, a time without its seconds or minutes or without separators after it ("2026-W25-2T10:30", "20260616T103000Z"), in MessageFormat 2's literals too; a calendar of weeks' own notation before a `T` is its own date. 2026-10-04, v1.4.0.

* [x] **`Localize.DateTime.parse/2` reads a date and time with the format it was written with** — each half is read with its part of `:format` and nothing else: a standard format's and a skeleton's date and time fields, and a pattern split at the text between its date fields and its time fields ("3/4/2024 22:05" with `"d/M/y HH:mm"`, "20240403T220509" with `"yyyyMMdd'T'HHmmss"`), or with `:date_format` and `:time_format`. 2026-10-04, v1.4.0.

* [x] **`Localize.Time.parse/2` takes the format the text was written with** — `:format` is a standard format, a skeleton or a pattern, as `to_string/2` takes it, and the text is read with it alone ("14h30" with `"HH'h'mm"`); a `:long` or a `:full` format reads a time with its zone and one written without it. 2026-10-04, v1.4.0.

* [x] **ISO 8601's remaining date forms are read** — a week without a day ("2026-W25", "2026W25") is the Monday of ISO 8601's week in every locale and calendar, and as a map its week-based year and week, or a calendar of weeks' year and week where it is one of its own; the week date and the day of the year read without separators, and a year and a month or a year as a map in every locale. 2026-10-04, v1.4.0.

* [x] **An interval's skeleton is widened with the month or the year its dates differ in** — `format: :d` is "6/15 – 7/15" across months and "6/15/2026 – 6/15/2027" across years, as ICU4C writes it, where two bare days were written; any skeleton is widened so, with the closest interval item at the widths asked for (`MEd`'s for `Ed`) or with both dates in full (`yQQQ` for `QQQ`). 2026-10-04, v1.4.0.

* [x] **A date and time with no zone reads back at `:long` and `:full`** — its time is the one `Localize.Time.to_string/2` writes for a value with no zone, the format's fields without the zone field, in a `NaiveDateTime` and in a map alike ("2024年4月3日水曜日 10:30:00" in `ja`, no "()" in `fa` or "[]" in `zh-Hant`); every locale reads all four standard formats back, where 24 failed at `:long` and 41 at `:full`. 2026-10-04, v1.4.0.

* [x] **A `Time` at a standard format is written with the locale's standard pattern** — `Localize.Time.to_string/2` resolved CLDR's skeleton for the format in place of its pattern, another pattern in 44 locales at `:short` and 47 at `:medium` ("10:30 ч." in `bg`, a 24-hour clock in `cop`); a format's zone-less fields are now its pattern's own. 2026-10-04, v1.4.0.

* [x] **A week read `as: :map` for a calendar of weeks is its year and week** — `Localize.Date.parse("week 25 of 2026", calendar: Calendrical.ISOWeek, as: :map)` is `%{year: 2026, month: 25}`, the fields the days of the calendar's own week share and the value it was written from, where it carried `day: 1`; each end of an interval and a week beside a time read alike. 2026-10-04, v1.4.0.

* [x] **A date interval compares the fields its format writes** — a week format writes both weeks (`format: :yw` is "week 25 of 2026 – week 30 of 2026", and a pattern of weeks likewise), and a quarter or a calendar of weeks' period is written once for two dates within it, the dates compared in each field written and not in the month and day fields that hold it (TR35's step 4). 2026-10-04, v1.4.0.

* [x] **Numeric widths in interval patterns follow TR35** — an interval item's numeric month and day take the widths of the skeleton requested, as an `availableFormats` pattern does, so `am`'s short interval is "01/04/2023 – 10/04/2023" beside its date "01/04/2023", where ICU4C writes "1/4/2023 – 10/4/2023"; recorded in `guides/icu_divergences.md` (user, 2026-10-04: "Use TR35"). 2026-10-04, v1.4.0.

* [x] **`parse/2` takes the format the text was written with** — `Localize.Date.parse/2` reads text with the `:format` it names and no other, `Localize.DateTime.parse/2` reads its date with `:date_format`, a standard `:format` or a skeleton's date fields, and `Localize.Interval.parse/2` each end, so `mt`'s `:yMd` "4/3/2024", `ug`'s "y-d-M" and `my`'s Japanese `:GyMd` read back (user, 2026-10-04). 2026-10-04, v1.4.0.

* [x] **An ISO 8601 offset written hard against a time is kept** — `Localize.DateTime.parse("11/22/2023 14:30:45+02:00", locale: :en)` is a `DateTime` at +02:00, where `Time.from_iso8601/1` discarded the offset and the value came back naive. 2026-10-04, v1.4.0.

* [x] **An interval of Chinese or Dangi dates reads its related year** — `Localize.Interval.parse/2` takes an interval's year as the related year or the calendar's own, whichever is nearer the reference year, so "11/8/2023 – 11/18/2023" is two days of the Chinese year 4660 and not of the year 2023. 2026-10-04, v1.4.0.

* [x] **A calendar's own formats are read before ISO 8601** — text ISO 8601 reads as a date that any format of the calendar asked for also reads, as leniently as it reads any text (`r-MM-dd`, `y/M/d`), is the calendar's own date, alone or with a time after a space, so the Chinese and Dangi short dates and a Julian date in `sv` read back; `Calendar.ISO`, and text with ISO 8601's `T`, are ISO 8601's (user, 2026-10-04: "Use the broader rule"). 2026-10-04, v1.4.0.

* [x] **`Localize.Nif` loads while Localize is compiled** — its body calls `Code.ensure_compiled!(Localize.Priv)`, so the module its `@on_load` callback calls is compiled and loaded first, and builds on Elixir 1.17 and 1.18 no longer log the callback's `:undef`; a lint test holds every `@on_load` callback to it. 2026-10-04, v1.4.0.

* [x] **An interval of two dates that hold some of their fields** — two months, a month and a day each, or a year and a month take CLDR's interval format for those fields in `Localize.Interval.to_string/3` and `to_parts/3` ("Jun – Aug", "Jun 15 – 20", "Jun – Aug 2026"), open intervals too, and a date and time with no year keeps its date. 2026-10-04, v1.4.0.

* [x] **A year and a week of a calendar of weeks is written as the locale's week of the year** — `Localize.Date.to_string(%{year: 2026, month: 25, calendar: Calendrical.ISOWeek})` is "week 25 of 2026", CLDR's `yw`, the month field read as the week it holds; formatting is Localize's, so the calendar gained no callback (user, 2026-10-04). 2026-10-04, v1.4.0.

* [x] **Standard and daylight time by a metazone's `stdOffset` and `dstOffset`** — the supplemental data keeps TR35's two offsets for each metazone period, and where a period names them the offset picks the specific name: Dublin's summer is "Irish Standard Time" whatever `std_offset` says, Winnipeg's -05:00 "Central Daylight Time". 2026-10-03, v1.4.0.

* [x] **Map-order dependence in the code since the 2026-09-26 audit** — audited; the standard formats come in `standard_formats/0`'s order, and a country or city name of zone parsing that two places share resolves by a fixed rule. [plans/map-order.md](plans/map-order.md). 2026-10-03, v1.4.0.

* [x] **No tag without a CLDR locale id is made by the library** — `Localize.Locale.parent/1` built each parent by clearing the child's subtags and its CLDR locale id, so its nine callers validated every parent again, matching it against all 657 locales (about 20 ms a step); a parent now names its CLDR locale. 2026-10-03, v1.4.0.

* [x] **RBNF formatting takes a fraction of a millisecond** — a rule is looked up along the locale's chain of CLDR locales, found once a locale, where each call revalidated every parent tag: `he`'s Hebrew numerals went from 42 ms a call to 0.4 ms, `en`'s Roman numerals from 54 ms to 0.1 ms. 2026-10-03, v1.4.0.

* [x] **`nnh`'s long and full dates parse** — the date and time parsers read a pattern by code points, so the combining caron after `nnh`'s quoted "lyɛ" no longer swallows the closing quote. 2026-10-03, v1.4.0.

* [x] **`haw`'s Roman-numeral months parse** — a numeric month written in an algorithmic numbering is read as the formatter writes it, as a day already was, so "31/xii/24" is 31 December 2024. 2026-10-03, v1.4.0.

* [x] **`en-ZW` reads "May 2019" as May 2019** — a comma that is a pattern's only separator between two fields stays required, and the comma-stripped month-day swap keeps a space for it, where "dd MMM,y" ran the day and year together. 2026-10-03, v1.4.0.

* [x] **Ambiguous currency text resolves by the nearest locale** — a string several of the locale's currencies share names the currency whose territory's CLDR locale is nearest, within a good fit and untied: "$" is the Canadian dollar in `fr`, and stays unknown in `es`. 2026-10-03, v1.4.0.

* [x] **Hebrew dates in `he` parse** — a year in Hebrew numerals ("ה׳תשפ״ד") is read by its letters' values (`Localize.Number.HebrewNumerals`), and the day was already read as the formatter writes it, so `he`'s Hebrew dates read back. 2026-10-03, v1.4.0.

* [x] **The time parser reads the calendar's time formats** — the `:calendar`'s patterns, then the Gregorian calendar's, so `de`'s Chinese "10 vorm." parses; the compiled patterns are cached per calendar, where the first calendar parsed in a locale kept its patterns for every other. 2026-10-03, v1.4.0.

* [x] **The localized GMT format writes the locale's digits** — "GMT-४" in `ne` and "غرينتش-٤" in `ar-EG`, as TR35 and ICU4C write them, or the digits of `-u-nu-` and `:number_system`, as the date's other fields are. 2026-10-03, v1.4.0.

* [x] **A `-u-rg-` subdivision gives its region as the territory** — `territory_from_locale/1` returns `:GB` for `en-u-rg-gbsct`, where it returned `:gbsct`, so currency, unit preferences and time zone names take the region, as the week data already did. 2026-10-03, v1.4.0.

* [x] **A duration is the span the calendar's own shifting adds** — the years, months and days of `Localize.Duration.new/2` are the most years, then the most months, that the calendar's `shift_date/4` adds without passing the later date, its `diff/3` giving a first count, since a calendar of weeks shifts by its years and then its months: 2026-W53-1 to 2027-W52-1 is a year, where it was a year and 28 days. Found by measuring every calendar's durations against `Date.shift/2`. 2026-10-02, v1.4.0.

* [x] **`Localize.Duration.new/2` measures two date-times in time zones as two moments** — the later is moved to the earlier's time zone, days and longer are counted on that wall clock and the hours, minutes and seconds are the time that passes, as ECMA-262 Temporal and relative time reckon (user, 2026-10-02), so 10:00 UTC to 18:00 in Karachi is 3 hours. A time paired with a naive date-time no longer raises, and no pairing of kinds gives a negative duration. 2026-10-02, v1.4.0.

* [x] **`u` writes the calendar's extended year** — the formatter asks the calendar's `extended_year/3`, so 15 June 1 BC in `Calendrical.Julian`, whose year is -1, is "0". The Buddhist, ROC, Chinese and Dangi calendars keep their own year, where ICU4C writes a Gregorian one (user, 2026-10-02), recorded in the ICU divergences guide. 2026-10-02, v1.4.0.

* [x] **A year or a week alone in a calendar of weeks formats** — a partial date's year and era are asked of its calendar with the fields it has, and a span of days it could be ends on a day the calendar has (`year/1`, `valid_date?/3`), never one composed from `months_in_year/1` and `days_in_month/2`, so a year alone in `Calendrical.ISOWeek` writes "2026 AD", as its whole date does, where it was a `Localize.InvalidValueError`. Found through Tempo. 2026-10-02, v1.4.0.

* [x] **`Localize.Calendar.ISO` answers the whole Calendrical behaviour** — all 27 callbacks in the one module, as `Calendrical.ISO` answers them, held to the behaviour by a Calendrical test, and the calculations Localize made itself come from the calendar: a `W` week's days, a year's days, the years, quarters and months of a relative time and the years, months and days of `Localize.Duration.new/2` (`week/2`, `year/1`, `diff/3`, `plus/6`), with two dates ordered by their days and not by `Date.compare/2` (user, 2026-10-02, point 5). [plans/calendar-callbacks.md](plans/calendar-callbacks.md). 2026-10-02, v1.4.0.

* [x] **A week's month and a week 53 the year lacks stay as they are** — `W` keeps a week in the month that holds the locale's minimum days of it, and a week 53 the year does not have stays an error, where ICU4C keeps a week in its date's month and reads the week 53 as week 1 of the next year (user, 2026-10-02: "keep existing behaviour"); both recorded in the ICU divergences guide. 2026-10-02, v1.4.0.

* [x] **`Calendar.ISO`'s weeks are the locale's** — `w`, `Y` and `W` follow the locale's week data by TR35's rule, in this one case only (user, 2026-10-02), with TR35's first day algorithm in full (`-u-fw-`, `-u-rg-`, `-u-sd-`, `-u-ca-iso8601`) and `e` and `c` honouring it; `Y`, `w` and `e` agree with ICU4C 78.3 on 74,511 locale-days, and `W` gives a week to the month holding the minimum days of it. [plans/calendar-callbacks.md](plans/calendar-callbacks.md). 2026-10-02, v1.4.0.

* [x] **A week calendar's date is written in its own notation** — "2026-W25-2" from the calendar's `date_to_string/3` at every standard format, in a date and time and in an interval, read back through its `parse_date/1`, with a pattern's months named by CLDR's generic calendar ("M06"), replacing `281b9990`'s Gregorian day (user, 2026-10-02). 2026-10-02, v1.4.0.

* [x] **Calendar months through callbacks** — every answer about a date comes from its calendar's callbacks, `Calendar.ISO` answered by Localize, with no probe or identity branch left; the MF2 `calendar` option is deferred. [plans/calendar-callbacks.md](plans/calendar-callbacks.md). 2026-10-02, v1.4.0.

* [x] **An interval joins its date and time with the standard pattern** — as TR35 says, on one day and for whole datetimes across days (user, 2026-10-02), where it took the "at" pattern; ICU4C 78.3 takes "at" for the whole datetimes. `style: :at` keeps it. 2026-10-02, v1.4.0.

* [x] **`Localize.Interval.to_string/3` selects an interval format by its skeleton** — a date interval takes a skeleton or a pattern by `:format` or `:date_format`, and a datetime interval splits a skeleton into its date and time fields (TR35 step 3.2); a time skeleton across days keeps TR35's reading, not ICU's added `yMd` (user). Found through Tempo. 2026-10-01, v1.4.0.

* [x] **An impossible date or time is an error** — every value Localize formats is checked with its calendar's `valid_date?/3` and `valid_time?/4` where it enters (`Localize.Calendar.validate_value/1`), where `E`, `e`, `c`, `D`, `g` and `Q` raised and other fields wrote "Feb 30, 2019". 2026-10-01, v1.4.0.

* [x] **Publish the CLDR 49 locale data** — v49.0.0 published to R2 from this machine with `mix localize.publish_locales`; manifest, all 657 files and a CDN sample verified. 2026-10-01.

* [x] **Menu names for key types** — `type_name/3` with `prefer: :menu` returns CLDR's `scope="core"` names now that the converter keeps them per value (CLDR-19774); all 11,195 in 160 locales reach the data. 2026-09-30, v1.4.0.

* [x] **The CLDR JSON is built by Localize** — `mix localize.build_cldr_json` runs CLDR's converter from the pinned CLDR ref with `fullnumbers`, replacing cldr-json's release, so locales carry every numbering system's data CLDR gives them; nothing is vendored. 2026-09-30, v1.4.0.

* [x] **Locale data is published from the maintainer's machine** — `mix localize.publish_locales` uploads the generated set, purges the Cloudflare cache and records the manifest, refusing a released data version; CI only checks R2 holds the committed data, since the converter needs more memory than a runner has. 2026-09-30.

* [x] **Root's `arab` and `arabext` data reaches every locale** — first read from `root.xml` into `und`, then the same day carried by each locale's own JSON, as ICU gives it (168 ICU4C cases added); the long currency format no longer raises in `sd` and `ckb`. 2026-09-30, v1.4.0.

* [x] **Relative time counts calendar periods** — every unit is counted with the value's calendar arithmetic, never seconds over a mean month or year (user, 2026-09-30), so `:quarter` and the weekday units no longer format seconds; months and years match ICU4C's `fieldDifference` in eight calendars. 2026-09-30, v1.4.0.

* [x] **The generic zone format writes ambiguous names** — `v` and `vvvv` follow TR35's steps as CLDR's own formatter implements them, qualifying a metazone name by country or city ("Mountain Time (Phoenix)") and taking a standard name only for a zone that keeps one offset; every zoned date-time formatted in every locale now reads back but `nnh`'s. 2026-09-30, v1.4.0.

* [x] **Zone names and localized GMT formats parse** — `Localize.DateTime.Timezone.parse_zone/2` reads every form TR35's time zone parsing does and `resolve/3` resolves it through the configured time zone database, no longer through Calendrical; of 52,560 zoned date-times formatted in every locale 14,099 round-tripped and 51,903 now do, the rest `nnh` and the generic format item. 2026-09-30, v1.4.0.

* [x] **Native digits in the time parser** — times, and with them date-times, are read in the digits of the locale's number system, and month, quarter, weekday and era names written in those digits (`dz`, `bn`, `ckb`, `ff-Adlm`) are read too; of 59,787 times and 3,942 short and medium date-times formatted in every locale none in native digits fails to parse, and a zoned one fails only where its Latin-digit form does. 2026-09-30, v1.4.0.

* [x] **The time parser's pattern order** — standard formats first and patterns with a zone or a flexible day period last, and a flexible day period read against every period of its name; of 59,787 times formatted in every locale, every one in Latin digits parses back but 15 from the patterns CLDR gives no day period. 2026-09-30, v1.4.0.

* [x] **Interval formats of non-Gregorian calendars** — intervals, date-times and times take their calendar's formats and date-time pattern, an era change shows both eras, equal endpoints take the standard format, and date-times parse back in every calendar; checked against ICU4C 78.3 and V8 in 17 calendars and 36 locales. 2026-09-29, v1.4.0.

* [x] **Lunisolar dates parse back** — the parsers read `r`, `U`, leap months, traditional month numbers and `hanidays`/`hanidec` numerals, checked against ICU4C 78.3; of 29,640 lunisolar round trips the 701 left are ISO 8601 look-alikes, two-digit years outside the window and era years written without their era. 2026-09-29, v1.4.0.

* [x] **Calendrical's era and year answers reach Localize whole** — Calendrical no longer raises before a first era, and Localize names eras from `era_calendar_type/0`, completes a year-less date in the calendar's own year and reads Amete Alem years. 2026-09-29, v1.4.0.

* [x] **Lunisolar numeric months match ICU4C** — a numeric month is its traditional number, a leap month in CLDR's numeric leap pattern, and a partial date writes its related and cyclic year; every fifth day of 2020–2026 in the Chinese and Dangi calendars formats as ICU4C does (477 differed). 2026-09-29, v1.4.0.

* [x] **The date parser reads a signed year** — the `y` field takes a leading minus, so a calendar without a before era reads back the year below 1 it writes ("Mar 15, -456 BE"); Calendrical's Buddhist and Indian round trips now pass. 2026-09-29, v1.4.0.

* [x] **The date parser reads the era** — a year written with its era is found among the candidates its era could count to, checked through the formatter's own functions, so every date the formatter writes with an era parses back (1,392 across 29 locales); a year its era qualifies is not pivoted. 2026-09-29, v1.4.0.

* [x] **A year before a Calendrical calendar's first era counts back from it** — a year below 1 from `calendar_year/3` is shown as its year of era, so `Calendrical.Gregorian` year 0 is "1 BC"; across Calendrical's 32 calendars only years below 1 change. 2026-09-29, v1.4.0.

* [x] **An era for a partial date** — its era and year of era are those its days agree on, so a year and month take `:Gy`, `year_style: :with_era` and `th`'s long `YM`; a Japanese date spanning two eras names the fields that settle it. 2026-09-29, v1.4.0.

* [x] **`SemanticSkeleton` rejects the field sets and options TR35 does not allow** — `new/2` takes TR35's 34 field sets in any order and refuses an option given without the fields it applies to; the formatters check a struct built by hand rather than raising on it. 2026-09-29, v1.4.0.

* [x] **`SemanticSkeleton` applies `:column` alignment** — a one-letter month, day or hour in the resolved pattern is widened to two, as ICU4X does, on every path through `Localize.Date`, `Localize.Time` and `Localize.DateTime`; the default takes TR35's name, `:inline`. 2026-09-29, v1.4.0.

* [x] **`he`'s short GMT format of a whole hour carries one left-to-right mark** — the short form keeps the offset pattern up to its hour field, as ICU's `truncateOffsetPattern` does, so "GMT-5" no longer repeats the mark its negative pattern ends with. The long form and the short form with minutes keep both marks, as ICU's do. 2026-09-29, v1.4.0.

* [x] **Invalid UTF-8 is an error, not a raise** — number and unit parsing, number, date/time and interval patterns, semantic skeleton codes, territory names, collation and inflection return their errors for a binary that is not UTF-8. A sweep of every documented function, with the text in each argument and in options and MF2 bindings, finds no other raise. 2026-09-29, v1.4.0.

* [x] **MF2 `:date`, `:time` and `:datetime` take TR35's options** — `fields`, `length`, `precision`, `timeZoneStyle`, `dateFields`, `dateLength` and `timePrecision` choose a semantic skeleton, and `timeZone`, `hour12` and `calendar` act on the operand. `en-AU` `fields=month-day` is "14 Jun" at TR35's default medium length; "14 June" is `length=long`. 2026-09-29, v1.4.0.

* [x] **The inflection engine keeps a locale's extensions** — `Localize.Inflection.Locale.normalize/1` drops `-u-`, `-t-` and `-x-` extensions, so quantities, lists and units in `ar-u-nu-arab`, `es-u-co-trad` or `tr-u-ca-gregory` keep their language's rules. 2026-09-29, v1.4.0.

* [x] **`Localize.Locale.parent/1` keeps the child's `cldr_locale_id`** — a parent found by dropping a subtag resolves its own CLDR locale, so regional locales spell numbers out with their language's RBNF rules as ICU does; a validated `und` walks to root, not English. 2026-09-29, v1.4.0.

* [x] **Print and speak output for the `i:` functions** — `output: :ssml` writes a message as SSML with upstream's `<sub alias>` spoken forms, and `:i:quantify` speaks its number in agreement with the noun, as upstream's factories do. 2026-09-29, v1.4.0.

* [x] **Semantic concepts as `i:` operands** — `Localize.Inflection.Concept` takes `:display_data`, forms of its own for sets of constraints as upstream's semantic concepts have, so all 49 upstream MF2 fixtures pass on their print lines. 2026-09-29, v1.4.0.

* [x] **`to=` on `:i:inflect` and `:i:pronoun`** — gives the operand's value for a feature (`to=number` gives `plural`), printing the operand for an unknown feature, as upstream does. 2026-09-29, v1.4.0.

* [x] **`:i:inflect` and `:i:pronoun` as selectors** — `.match` keys match what the function formats, and an unknown `to` feature matches only the catch-all; `:i:quantify`, `:i:list` and `:i:numeral` are not selectors. 2026-09-29, v1.4.0.

* [x] **`withReferent` on `:i:pronoun`** — chooses the pronoun that agrees with a referent string or concept ("mío" with "casas" gives "mías"). 2026-09-29, v1.4.0.

* [x] **Concept and pronoun-concept operands for the `i:` functions** — `:i:inflect` and `:i:quantify` take a `Localize.Inflection.Concept`, `:i:pronoun` a `PronounConcept` with its own pronouns, and either agrees as an option value. 2026-09-29, v1.4.0.

* [x] **Upstream option names, `:i:list` and `:i:numeral`** — the `i:` functions take the Unicode inflection project's option names (`case=`, `withValue=`), reject unknown features, and gain `:i:list` and `:i:numeral`. 2026-09-29, v1.4.0.

* [x] **Move the MF2 inflection functions to the `i` namespace** — `:i:inflect`, `:i:pronoun` and `:i:quantify` replace the `l:` names, and `i` is reserved in place of `l`. 2026-09-29, v1.4.0.

* [x] **Reject an impossible month in the datetime parser's map form** — the map forms of the date, datetime, time and interval parsers reject any field no date or time has, as the struct forms do, instead of dropping or keeping it. 2026-09-29, v1.4.0.

* [x] **Selections that followed map order** — a territory's primary currency, shared narrow currency symbols, the parser's longest and fuzzy matches, territory-name lookup and a locale's number-system order no longer depend on map order. [plans/map-order.md](plans/map-order.md). 2026-09-26, v1.4.0.

* [x] **The pipeline reads the CLDR sources in place** — nothing is copied into `priv/cldr` any more, the cldr-json release and CLDR ref are recorded in `priv/localize`, and `mix localize.fetch_sources` fetches them, so checking out `main` needs no ceremony. Details in [plans/cldr-source-payload.md](plans/cldr-source-payload.md). 2026-09-25.

* [x] **Pattern fields at a width TR35 does not list format as U+FFFD** — `dddd`, `MMMMMM`, `HHH` and the rest follow TR35's Handling Invalid Patterns instead of ICU's padding and clamping; an undefined letter stays an error. 2026-09-25, v1.4.0.

* [x] **Locale downloads retry transient CDN failures** — server errors, timeouts and dropped connections are retried with backoff and jitter, a 404 fails at once, and the address family is configurable. Details in [plans/locale-downloader-resilience.md](plans/locale-downloader-resilience.md). 2026-09-24, v1.4.0.

* [x] **Atom creation audited across the library and tests** — no test mints an atom from a fixture file; `Localize.Utils.Json` lost its atom-key option; `Localize.Inflection` rejects a path-shaped locale. The remaining runtime conversions in `lib/` are bounded and say why. 2026-09-24.

* [x] **CLDR's spec changes since beta1 reviewed** — hour cycle variations, the Date-Timezone and Time-Day-Of-Week glue, `placeholderBoundarySpacing`, plural rules in semantic order and `ha` ≡ `h` implemented; range separator patterns confirmed example-only; pattern-only skeleton symbols are only deprecated for CLDR 50. 2026-09-24.

* [x] **CLDR's full skeleton conformance data** — three further CLDR files wired in, and the matching defects they exposed fixed: weekday and year symbols, text widths, `j`/`C` day periods, lone fields, quoted literals, and skeletons matching `availableFormats` alone. 2026-09-24.

* [x] **Supplemental data regenerated from the beta1 sources** — the committed ETFs predated them: the US POSIX zones, the Eurozone, Breton collation and `u` validity changed. 2026-09-24.

* [x] **Refresh to CLDR 49 beta1** — sources from the cldr-json release zip, a guard against mixing pre-releases in `copy_sources`, and a recorded baseline for curated fixtures. 2026-09-24.

* [x] **Report the cldr-json `scope="core"` defect** — fixed upstream as CLDR-19774, which missed beta1; it arrives with beta2. 2026-09-24.

* [x] **Numeric date and time separators** — `Localize.DateTime.numeric_separators/2`, plus `:numeric_date_separator` and `:numeric_time_separator` on `Localize.Date`, `Localize.Time`, `Localize.DateTime` and `Localize.Interval`. 2026-09-20.

* [x] **Ordinal days (`ddd`) reviewed against the committed CLDR spec** — conforms on every normative point, and ships as a technical preview while CLDR's spec is pre-beta. 2026-09-20.

* [x] **Variant currency symbols** — `Localize.Currency.variant_symbol` and `currency_symbol: :variant`, which pick up the new Unicode 18 currency signs at the next data refresh. 2026-09-20.

* [x] **Public functions return errors instead of raising on wrong-type input** — plan item 41, swept across the public API. 2026-09-20.
