# TR35 conformance

This document maps the features defined in [Unicode Technical Standard #35 (LDML)](https://www.unicode.org/reports/tr35/) version 49 against the implementation status of the Localize library.

Two areas are explicitly out of scope:

* **Part 7 — Keyboards.** Not relevant to a formatting library.

* **Part 8 — Person Names.** Implemented as the separate [localize_person_names](https://hex.pm/packages/localize_person_names) package, which uses Localize's person-name locale data (stored under the `:person_names` key in each locale ETF) and implements the full TR35 Part 8 formatting algorithm.

## Legend

* **Implemented** — feature is present, and the tests in the last column check it.

* **Partial** — core functionality exists but some sub-features are missing.

* **Not implemented** — feature is absent.

The last column says where the expected values come from, and names the test files, which are in `test/localize`:

* **ICU** — the values are ICU's. The files ending in `_icu_test.exs` ask ICU 79.1 for them in every locale both libraries know, and the others hold values recorded from it.

* **CLDR** — the values are CLDR's own test data, or the samples in its data.

* **By hand** — the values were worked out from the text of the specification, with no second implementation to confirm them.

Where ICU and TR35 do not agree, Localize follows TR35, and [Where Localize differs from ICU](icu_divergences.md) records the difference.

---

## Part 1 — Core (tr35.html)

### Unicode Language and Locale Identifiers

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| BCP 47 / RFC 5646 language tag parsing | Implemented | `Localize.Rfc5646.Parser`, pre-compiled NimbleParsec grammar. | CLDR: `locale_canonicalization_test.exs`; By hand: `language_tag/rfc5646_parser_test.exs` |
| Unicode locale extensions (`-u-`) | Implemented | Calendar (`ca`), collation (`co`), currency (`cu`), number system (`nu`), hour cycle (`hc`), first day (`fw`), region override (`rg`), measurement system (`ms`), and others. | By hand: `language_tag/u_extension_test.exs`, `validity/u_test.exs` |
| Transformed extensions (`-t-`) | Implemented | Parser and struct support in `Localize.LanguageTag`. | By hand: `language_tag/t_extension_test.exs`, `validity/t_test.exs` |
| Private use subtags (`-x-`) | Implemented | | By hand: `language_tag/rfc5646_parser_test.exs`, `language_tag/parser_test.exs` |
| Grandfathered and irregular tags | Implemented | | By hand: `language_tag/rfc5646_parser_test.exs`, `language_tag/parser_test.exs` |
| Locale ID canonicalization | Implemented | Alias resolution via supplemental data, on every case of CLDR's canonicalization suite. | CLDR: `locale_canonicalization_test.exs` |

### Locale Inheritance and Matching

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Parent locale chain | Implemented | `Localize.Locale.parent/2` follows TR35: CLDR parent locales by component, the non-likely-script rule, and truncation. | By hand: `locale_inheritance_test.exs` |
| Likely subtags | Implemented | `Localize.LanguageTag.add_likely_subtags/1` and `remove_likely_subtags/2`, including both the favor-script (default) and favor-region removal variants, verified against the CLDR likely-subtags test data. | CLDR: `language_tag/likely_subtags_test.exs` |
| Locale matching / best match | Implemented | `Localize.LanguageTag.best_match/3` using CLDR language matching data. | CLDR: `locale_matching_test.exs`, `locale_distance_test.exs`; By hand: `best_match_test.exs` |
| Default content locales | Not implemented | |  |
| Locale inheritance for data lookup | Partial | A locale's data is generated with what it inherits. A currency or a time zone name the locale leaves out is found in its parents by formatting, but by the accessors only with `fallback: true`. | By hand: `locale/fallback_chain_test.exs` |

### Validity Data

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Language validity | Implemented | Subtags are checked against the CLDR validity data by `Localize.validate_locale/1` and the other `Localize.validate_*` functions. | By hand: `validity/language_test.exs` |
| Script validity | Implemented | | By hand: `validity/script_test.exs` |
| Territory validity | Implemented | | By hand: `atom_interning_test.exs`, `option_edge_oracle_test.exs` |
| Variant validity | Implemented | | By hand: `validity/variant_test.exs` |
| Unit validity | Implemented | | By hand: `validity/unit_test.exs` |
| Subdivision validity | Implemented | | By hand: `validity/subdivision_test.exs` |
| U and T extension validity | Implemented | | By hand: `validity/u_test.exs`, `validity/t_test.exs` |

---

## Part 2 — General (tr35-general.html)

### Display Names

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Language display names | Implemented | `Localize.Language.display_name/2` with `:standard`, `:short`, `:long`, `:menu`, and `:variant` styles. | ICU: `locale/display_names_icu_test.exs` |
| Script display names | Implemented | `Localize.Script.display_name/2` with `:prefer` values `:standard`, `:short`, `:stand_alone`, `:variant`. | ICU: `locale/display_names_icu_test.exs` |
| Territory display names | Implemented | `Localize.Territory.display_name/2` with `:prefer` values `:standard`, `:short`, `:variant`. | ICU: `locale/display_names_icu_test.exs` |
| Variant display names | Implemented | Rendered as a subtag by `Localize.Locale.LocaleDisplay.display_name/2` — `de-1901` is "German (Traditional German orthography)", `en-US-POSIX`, which TR35 converts to `en-US-u-va-posix`, is "English (United States, POSIX Compliant Locale)". | CLDR: `locale/locale_display_test.exs` |
| Key/type display names | Implemented | Drives `Localize.Locale.LocaleDisplay.display_name/2` — `en-u-kn-true` renders "English (Sort Digits Numerically)". `type_value_name/2` returns the localized name of a boolean keyword value ("On"/"Off"), and `key_name/2` and `type_name/3` return the key and type names on their own for menu use. | CLDR: `locale/locale_display_test.exs`; By hand: `locale/locale_display_u_test.exs` |
| Locale display names | Implemented | `Localize.Locale.LocaleDisplay.display_name/2` implements the CLDR locale display name algorithm. | CLDR: `locale/locale_display_test.exs` |

### Layout

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Character order (LTR/RTL) | Implemented | `Localize.Locale.direction/1` returns `{:ok, :ltr}` or `{:ok, :rtl}` from the locale's script, as CLDR's script metadata records it, and MF2's Default Bidi Strategy reads it. The `:layout` map, `Localize.Locale.get(:ar, [:layout])`, carries the same answer for locales CLDR records. | ICU: `locale/locale_data_icu_test.exs` |
| Line order | Partial | The `:layout` map alone, with no dedicated accessor; `:ttb` for every locale CLDR records. | |

### Character Elements

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Exemplar characters | Not implemented | |  |
| Ellipsis patterns | Implemented | `Localize.ellipsis/2` with `:initial`, `:medial`, `:final`, `:word_initial`, `:word_medial`, `:word_final` styles. | By hand: `core_text_api_test.exs`, `public_api_oracle_test.exs` |
| Parse lenient characters | Implemented | Consumed by `Localize.Number.Parser`, which accepts the locale's lenient sets for the date, general and number scopes when parsing. | By hand: `number/lexicon_test.exs`, `number/grammar_test.exs` |

### Delimiters

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Quotation marks | Implemented | `Localize.quote/2` with locale-appropriate primary and alternate quotation marks. | ICU: `locale/locale_data_icu_test.exs` |

### Measurement System Data

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Measurement system per territory | Implemented | `Localize.validate_measurement_system/1` and supplemental data. | ICU: `locale/locale_data_icu_test.exs`; By hand: `unit/measurement_system_test.exs` |
| Measurement system per locale | Implemented | `Localize.Unit.measurement_system_from_locale/2` honours `-u-mu`, `-u-ms` and `-u-rg` in TR35's order. | ICU: `locale/locale_data_icu_test.exs`; By hand: `unit/measurement_system_test.exs` |
| Paper size per territory | Implemented | `Localize.Unit.measurement_system_for_territory(:US, :paper_size)` returns `{:ok, :us_letter}`, `:FR` returns `{:ok, :a4}`. | ICU: `locale/locale_data_icu_test.exs`; By hand: `unit/measurement_system_test.exs` |

### Unit Elements

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Unit identifiers (simple, compound) | Implemented | `Localize.Unit.Parser` parses full CLDR unit identifier syntax including SI prefixes, powers, per-units. | CLDR: `unit/conversion_test.exs`; By hand: `unit/parser_test.exs` |
| Unit formatting with plural patterns | Implemented | `Localize.Unit.to_string/2` with `:long`, `:short`, `:narrow` styles. | ICU: `unit/formatter_icu_test.exs`; By hand: `unit/every_unit_test.exs` |
| Compound unit formatting | Implemented | Multiplication, division, and power patterns. | ICU: `unit/formatter_icu_test.exs`; By hand: `unit/every_unit_test.exs` |
| Mixed/sequence units | Implemented | `foot-and-inch` and the like, with their numbers and their list. They are joined with the unit list in the width of the units, as TR35 has it. | ICU: `unit/formatter_icu_test.exs`; By hand: `unit/formatter_test.exs` |
| Duration unit patterns (hms) | Implemented | `Localize.Duration.to_time_string/2` formats durations as `"hh:mm:ss"` with unbounded hours. `to_string/2` formats as localized unit list (e.g., "11 months, 30 days"). | ICU: `duration_formatting_test.exs`; By hand: `duration_test.exs` |
| Coordinate units (N/S/E/W) | Not implemented | |  |
| Unit conversion | Implemented | `Localize.Unit.Conversion` with factor/offset mappings to base units, and to a unit of the reciprocal (`mile-per-gallon` to `liter-per-100-kilometer`). | CLDR: `unit/conversion_test.exs`; ICU: `unit/preference_icu_test.exs` |
| Unit preferences by territory | Implemented | Territory and usage-based unit selection from supplemental data, with the `-u-ms-`, `-u-mu-` and `-u-rg-` keywords and the rounding of a preference. | CLDR: `unit/preference_test.exs`, `unit/locale_preference_test.exs`; ICU: `unit/preference_icu_test.exs` |
| Grammatical case in units | Implemented | The `:grammatical_case` option, nominative by default. A plural form the case does not have is the nominative's, by TR35's lateral inheritance. | ICU: `unit/grammar_icu_test.exs`; By hand: `unit/unit_inflection_test.exs` |
| Grammatical gender in units | Implemented | `Localize.Unit.grammatical_gender/2`, from CLDR's data or derived from the unit's parts as TR35 has it. A unit with neither has its gender from the inflection dictionary, which TR35 does not describe. | ICU: `unit/grammar_icu_test.exs`; By hand: `unit/unit_inflection_test.exs` |

### Transforms

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| General character transforms | Separate library | [unicode_transform](https://github.com/elixir-unicode/unicode_transform) implements the CLDR transform rules engine. | |
| Script-to-script transliteration | Separate library | Provided by `unicode_transform`. | |
| Number digit transliteration | Implemented | `Localize.Number.Transliterate` for numeric digit systems (e.g., Latin → Arabic-Indic). | ICU: `number_system_matrix_test.exs`; By hand: `number/transliterate_test.exs` |

### List Patterns

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Conjunction lists ("a, b, and c") | Implemented | `Localize.List.to_string/2` with the `:standard`, `:standard_short` and `:standard_narrow` styles. | ICU: `list_icu_test.exs` |
| Disjunction lists ("a, b, or c") | Implemented | `:or`, `:or_short` and `:or_narrow` styles. | ICU: `list_icu_test.exs` |
| Unit lists ("3 ft, 7 in") | Implemented | `:unit`, `:unit_short`, `:unit_narrow` styles. | ICU: `list_icu_test.exs` |

### Context Transforms

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Capitalization by context | Implemented | `Localize.ContextTransform.transform/4`, and the `:capitalization` option of the language, script, locale, calendar and currency display names. | By hand: `context_transform_test.exs` |

### Segmentation

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Grapheme cluster boundaries | Separate library | [unicode_string](https://github.com/elixir-unicode/unicode_string) implements Unicode text segmentation. | |
| Word boundaries | Separate library | Provided by `unicode_string`. | |
| Sentence boundaries | Separate library | Provided by `unicode_string`. | |
| Line break boundaries | Separate library | Provided by `unicode_string`. | |

### Annotations

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Character/emoji labels | Not implemented | |  |
| Typographic names | Not implemented | |  |

### POSIX Elements

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Yes/no strings | Implemented | `Localize.affirmative_responses/1` and `negative_responses/1` return CLDR's POSIX `yesstr` / `nostr` forms; `affirmative?/2` and `negative?/2` match a response, folding case. | By hand: `posix_responses_test.exs` |
| POSIX locale identifier conversion | Implemented | `Localize.Locale` handles POSIX-style identifiers (e.g., `en_US.UTF-8`). | By hand: `language_tag/posix_locale_name_test.exs` |

---

## Part 3 — Numbers (tr35-numbers.html)

### Number Systems

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Numeric systems (digit mapping) | Implemented | `Localize.Number.System` with 97 systems loaded from ETF. | ICU: `number_system_matrix_test.exs` |
| Algorithmic systems (RBNF) | Implemented | `Localize.Number.Rbnf` for Roman numerals, CJK, spellout, etc. | CLDR: `number/rbnf_conformance_test.exs` |
| Number system per locale | Implemented | `:default`, `:native`, `:traditional`, `:finance` types resolved per locale. | ICU: `number/formatter_icu_test.exs`; By hand: `number/system_test.exs` |

### Number Formatting

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Decimal format patterns | Implemented | `Localize.Number.to_string/2` with full pattern support. | ICU: `number/formatter_icu_test.exs`, `number_pattern_features_test.exs`; CLDR: `number/decimal_conformance_test.exs` |
| Percent formatting | Implemented | `format: :percent` option. | ICU: `number/formatter_icu_test.exs`; By hand: `number/every_locale_test.exs` |
| Currency formatting | Implemented | `format: :currency` with symbol placement, spacing. | ICU: `number/formatter_icu_test.exs`; By hand: `number/every_locale_test.exs` |
| Accounting format | Implemented | `format: :accounting` for parenthesized negatives. | ICU: `number/formatter_icu_test.exs`; By hand: `number/every_locale_test.exs` |
| Compact/short formats ("1.2M") | Implemented | `format: :decimal_short`, `:decimal_long`, `:currency_short`, `:currency_long`. | ICU: `number/formatter_icu_test.exs`; CLDR: `number/decimal_conformance_test.exs` |
| Scientific notation | Implemented | Exponent formatting with configurable digits. | ICU: `number_pattern_features_test.exs`, `number/formatter_icu_test.exs`; By hand: `number/exponent_test.exs` |
| Significant digits | Implemented | `@` pattern character for significant digit control. | ICU: `number_pattern_features_test.exs` |
| Number padding | Implemented | `*` pattern character for fixed-width padding. | ICU: `number_pattern_features_test.exs` |
| Grouping separators | Implemented | Primary and secondary grouping sizes. | ICU: `number/formatter_icu_test.exs`, `number_pattern_features_test.exs` |
| Rounding | Implemented | Pattern-specified increments, half-even default. | ICU: `number_pattern_features_test.exs`; By hand: `number/rounding_test.exs` |
| Special values (NaN, Infinity) | Implemented | | ICU: `number/formatter_icu_test.exs` |
| Number symbols per locale | Implemented | Decimal, grouping, percent, minus, plus, exponential, etc. | ICU: `number/formatter_icu_test.exs`; By hand: `number/every_locale_test.exs` |

### Number Parsing

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| String to number parsing | Implemented | `Localize.Number.Parser` with locale-aware digit transliteration. | By hand: `number/every_locale_test.exs`, `number/parser_test.exs` |
| Lenient parsing | Implemented | CLDR's `parseLenients` folds on both the input and the locale's symbols, format and bidi characters ignored, and any `[:Zs:]` character grouping where the locale groups with a space. A space between digits is refused where the locale does not group with one, which TR35's loose matching would ignore, so that `parse/2` and `scan/2` read a number the same way. | By hand: `number/grammar_test.exs`, `number/parser_test.exs` |
| Currency amount parsing | Implemented | `Localize.Number.Parser.parse_currency_amount/2`, with the currency's own separators and an amount that could be read two ways refused. | By hand: `number/every_locale_test.exs`, `number/currency_amount_test.exs`, `number/currency_amount_corpus_test.exs` |

### Number Ranges

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Number range formatting | Implemented | `Localize.Number.to_range_string/3` in the locale's range pattern, with what both ends share written once and spaces where TR35 asks for them. | ICU: `number/formatter_range_icu_test.exs`; By hand: `number/range_test.exs` |
| Approximate number formatting | Implemented | `Localize.Number.to_approximately_string/2`, also `to_at_least_string/2` and `to_at_most_string/2`. | ICU: `number/formatter_range_icu_test.exs`; By hand: `number/range_test.exs` |

### Rational Numbers

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Fraction formatting | Implemented | `Localize.Number.to_ratio_string/2`. | By hand: `number/ratio_formatter_test.exs` |

### Currencies

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Currency codes and validation | Implemented | `Localize.Currency.validate_currency/1` with ISO 4217. | By hand: `currency_test.exs` |
| Currency display names (plural) | Implemented | `Localize.Currency.display_name/2`, `pluralize/3`. | ICU: `currency_icu_test.exs` |
| Currency symbols | Implemented | Via locale data. | ICU: `currency_icu_test.exs` |
| Currency digits/rounding | Implemented | Supplemental currency data. | ICU: `number/formatter_icu_test.exs`, `number_currency_pattern_test.exs`; By hand: `number/currency_format_test.exs` |
| Territory currency history | Implemented | `Localize.Currency.territory_currencies/1` with date ranges. | By hand: `currency_test.exs` |
| Current currency for territory | Implemented | `Localize.Currency.current_currency_for_territory/1`. | By hand: `currency_test.exs` |

### Plural Rules

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Cardinal plural rules | Implemented | `Localize.Number.PluralRule.Cardinal` with all CLDR operands (n, i, f, t, v, w, c, e). | ICU: `number/plural_rule_icu_test.exs`, `plural_rules/nif_cross_validation_test.exs`; CLDR: `plural_rules/integer_sample_test.exs`, `plural_rules/decimal_sample_test.exs` |
| Ordinal plural rules | Implemented | `Localize.Number.PluralRule.Ordinal`. | ICU: `number/plural_rule_icu_test.exs`, `plural_rules/nif_cross_validation_test.exs`; CLDR: `plural_rules/integer_sample_test.exs`, `plural_rules/decimal_sample_test.exs` |
| Plural ranges | Implemented | `Localize.Number.PluralRule.Range`. | ICU: `number/plural_rule_icu_test.exs`, `number/formatter_range_icu_test.exs` |
| Minimal pairs | Implemented | `Localize.MinimalPairs` exposes the short phrases that demonstrate a locale's plural, ordinal, case and gender forms; `format/3` picks the one a number selects. | By hand: `minimal_pairs_test.exs` |
| Explicit 0 and 1 | Implemented | CLDR 49.1 has one, French "mille" for exactly one thousand. | ICU: `number/formatter_icu_test.exs`; By hand: `number/compact_plural_test.exs` |

### Rule-Based Number Formatting (RBNF)

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Spellout rules | Implemented | `Localize.Number.Rbnf` with locale-specific rule sets. | CLDR: `number/rbnf_conformance_test.exs` |
| Ordinal rules | Implemented | | CLDR: `number/rbnf_conformance_test.exs` |
| Numbering system rules | Implemented | Roman numerals, CJK, etc. via algorithmic number systems. | CLDR: `number/rbnf_conformance_test.exs` |

---

## Part 4 — Dates (tr35-dates.html)

### Calendar Elements

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Month names (format/standalone, wide/abbreviated/narrow) | Implemented | `Localize.Calendar.months/2`. | ICU: `calendar_icu_test.exs` |
| Day names (format/standalone, wide/abbreviated/narrow) | Implemented | `Localize.Calendar.days/2`. | ICU: `calendar_icu_test.exs` |
| Quarter names | Implemented | `Localize.Calendar.quarters/2`. | ICU: `calendar_icu_test.exs` |
| Era names | Implemented | `Localize.Calendar.eras/2`. | ICU: `calendar_icu_test.exs` |
| Day period names (AM/PM, flexible) | Implemented | `Localize.Calendar.day_periods/2`. | ICU: `datetime/time_skeleton_matrix_test.exs`; By hand: `day_period_rules_test.exs` |
| Cyclic name sets (Chinese/Dangi) | Implemented | `Localize.Calendar.cyclic_years/2`; `U` formats and parses the cyclic year name, `y` the year's place in the sixty-year cycle and `G` the cycle's number, which TR35 leaves open and ICU writes. | ICU: `date_parse_lunisolar_test.exs`; By hand: `datetime/cyclic_year_symbol_test.exs` |
| Month patterns (leap months) | Implemented | `Localize.Calendar.month_patterns/2`; a leap month formats and parses in the locale's pattern. | ICU: `date_parse_lunisolar_test.exs` |

### Date/Time Formatting

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Date format patterns (:short/:medium/:long/:full) | Implemented | `Localize.Date.to_string/2`. | ICU: `datetime/format_icu_test.exs`; CLDR: `datetime/conformance_test.exs`; By hand: `datetime/every_locale_test.exs` |
| Time format patterns (:short/:medium/:long/:full) | Implemented | `Localize.Time.to_string/2`. | ICU: `datetime/format_icu_test.exs`; CLDR: `datetime/conformance_test.exs`; By hand: `datetime/every_locale_test.exs` |
| DateTime combined patterns | Implemented | `Localize.DateTime.to_string/2`. | ICU: `datetime/format_icu_test.exs`; CLDR: `datetime/conformance_test.exs`; By hand: `datetime/every_locale_test.exs` |
| All date format pattern symbols (y, M, d, E, G, etc.) | Implemented | Full symbol set in `Localize.DateTime.Formatter`. | ICU: `datetime/symbol_matrix_test.exs`, `datetime/format_icu_test.exs` |
| Invalid pattern fields | Implemented | A symbol at a width the Date Field Symbol Table does not list formats as U+FFFD; an undefined letter is an error. | By hand: `datetime/invalid_field_length_test.exs`, `datetime/symbol_matrix_test.exs` |
| Hour cycle (h, H, k, K) | Implemented | Including territory and locale preferences (`hi_IN` allows `hB`), the `-u-hc-` override, and the skeleton symbols `j`, `J` and `C`. | ICU: `datetime/hour_cycle_matrix_test.exs`, `datetime/time_skeleton_matrix_test.exs` |
| Day periods (a, b, B) | Implemented | `a` renders AM/PM; `b` renders noon/midnight at the exact points and AM/PM otherwise; `B` selects flexible day periods ("in the morning", "mittags") from the CLDR day-period rules, falling back to AM/PM for languages without rules. Noon and midnight are judged at the precision the pattern shows, so "h B" renders 12:05 as "12 noon". | ICU: `datetime/time_skeleton_matrix_test.exs`; By hand: `day_period_rules_test.exs` |
| Available formats (skeletons) | Implemented | `Localize.DateTime.Format.Match` for skeleton matching. | ICU: `datetime/format_icu_test.exs`; CLDR: `datetime/skeleton_conformance_test.exs` |
| Interval formats | Implemented | `Localize.Interval.to_string/3` for date/time/datetime intervals, in the formats of the endpoints' calendar, with an era difference shown as ICU shows it. | ICU: `interval_icu_test.exs`, `interval_matrix_test.exs`; By hand: `interval_every_locale_test.exs` |
| Append items (missing fields) | Implemented | `Localize.DateTime.Format.AppendItems` matches the closest format that is a subset of the request and appends the fields it lacks, so `en` renders `:yMMMdQ` as "Jul 6, 2024 (quarter: 3)". | ICU: `datetime/format_icu_test.exs`; By hand: `datetime/append_items_test.exs` |

### Date/Time Parsing

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| String to date/time parsing | Implemented | `Localize.Date.parse/2`, `Localize.Time.parse/2`, `Localize.DateTime.parse/2` and `Localize.Interval.parse/2` read the locale's patterns in any calendar module, and ISO 8601. A week 53 the year does not have is an error, where TR35's note on week data recommends reading it as week 1 of the next year; see [ICU divergences](icu_divergences.md#date-parsing). | ICU: `date_parse_matrix_test.exs`; By hand: `datetime/every_locale_test.exs`, `interval_every_locale_test.exs` |

### Calendar Fields

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Relative date/time formatting | Implemented | `Localize.DateTime.Relative` — "yesterday", "in 3 days", etc. | ICU: `datetime/relative_icu_test.exs`, `datetime/relative_matrix_test.exs` |
| Calendar field display names | Partial | Data accessible via locale data; no dedicated public function for field names. | |

### Supplemental Date Data

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Calendar preferences per territory | Partial | The data is loaded, with no public function that reads it. | |
| Week data (firstDay, minDays) | Implemented | `Localize.Calendar.first_day_for_locale/1` and `Localize.Calendar.min_days_for_locale/1`, by TR35's first day algorithm: `-u-fw-`, `-u-rg-`, `-u-ca-iso8601`, the region, `-u-sd-`, likely subtags, the world. | ICU: `locale/locale_data_icu_test.exs`; By hand: `calendar_test.exs` |
| Weekend data | Implemented | Via week data. | ICU: `locale/locale_data_icu_test.exs` |
| Time data (preferred hour cycle) | Implemented | Time preferences data from ETF. | ICU: `datetime/hour_cycle_matrix_test.exs` |
| Day period rules | Implemented | The CLDR day-period rule sets (format and selection) are part of the supplemental data pipeline; the `b` and `B` format symbols select periods from them. | ICU: `datetime/time_skeleton_matrix_test.exs`; By hand: `day_period_rules_test.exs` |

### Time Zones

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Timezone format symbols (z, Z, O, v, V, X, x) | Implemented | `Localize.DateTime.Formatter` handles all timezone symbols. | ICU: `datetime/zone_skeleton_matrix_test.exs`, `datetime/symbol_matrix_test.exs`; By hand: `datetime/zone_symbol_test.exs` |
| GMT offset formatting | Implemented | `gmtFormat` with `hourFormat` for every known offset, zero included ("GMT+00:00", "GMT+0"), with a two-digit hour in the long format and the seconds of an offset that has them ("GMT-07:52:58"), and `gmtUnknownFormat` ("GMT+?") when the offset is unknown — the two styles TR35 defines. `gmtZeroFormat` is still in the data but no TR35 formatting rule uses it. | ICU: `datetime/zone_skeleton_matrix_test.exs`; By hand: `datetime/timezone_format_test.exs` |
| UTC designation (CLDR 49) | Implemented | CLDR 49's `gmtFormat` and `gmtUnknownFormat` `alt="utc"` forms, which spell the unambiguous designation for Coordinated Universal Time where `gmtFormat` may spell the London zone's "GMT". `designation: :utc` on `Localize.DateTime.Timezone.gmt_format/3` writes them — "UTC+01:00" and "UTC+?" in `en`, "التوقيت العالمي+1:00" in `ar` against its "غرينتش+1:00" — and `non_location_format/3` passes it to its GMT fallback. Both spellings read back through `parse_offset/2`. The pattern symbols (`O`, `OOOO`, `ZZZZ`) write the locale's `gmtFormat`, which is the designation TR35 gives them. | By hand: `datetime/timezone_format_test.exs` |
| Dual offset format (CLDR 49) | Implemented | CLDR 49's `dualOffsetFormat`, joining the two offsets a zone keeps so the localized GMT format describes a zone that moves between them: `offsets: :dual` on `Localize.DateTime.Timezone.gmt_format/3` writes Los Angeles as "GMT-8/-7" and Denver as "GMT-7/-6", where Phoenix keeps one offset and stays "GMT-7". The pair comes from the configured time zone database, sampled across the year around the value's time, so a value with no zone writes its single offset. It names a zone rather than a time, so it does not read back through `parse_offset/2` and no pattern symbol writes it — TR35 defines none. | By hand: `datetime/timezone_format_test.exs` |
| Metazone names | Implemented | The `z` and `v` symbols render the metazone's names — "Eastern Daylight Time" and "EDT", "Eastern Time" and "ET". Both formats qualify a metazone name with the zone's country or city unless the zone is the metazone's preferred zone for the locale's country, as TR35's steps for the non-location formats give it: "Pacific Time (Canada)" and "Pacific Standard Time (Canada)" for Vancouver in `en`. A zone's first metazone period that CLDR gives no beginning begins with 1970, as ICU begins it, and a zone is written by its offset and its location before it. | ICU: `datetime/zone_skeleton_matrix_test.exs`; By hand: `datetime/specific_zone_format_test.exs`, `datetime/generic_zone_format_test.exs` |
| Exemplar cities | Implemented | `VVV` renders the exemplar city ("New York") and `VVVV` the generic location format ("New York Time"), which names the country of a zone that is the only one, or the primary one, in its country ("Italy Time"): by its short name where the locale has one, and by its code where the locale does not name it ("CU"). | ICU: `datetime/zone_skeleton_matrix_test.exs`; By hand: `datetime/location_zone_format_test.exs` |
| Timezone fallback formatting | Implemented | The generic format falls back from the zone's or metazone's name to the generic location format and then the localized GMT format, taking a standard name for a zone that keeps one offset for 184 days either side; the specific format falls back to the localized GMT format. | ICU: `datetime/zone_skeleton_matrix_test.exs`; By hand: `datetime/generic_zone_format_test.exs`, `datetime/specific_zone_format_test.exs` |
| Time zone parsing | Implemented | `Localize.DateTime.Timezone.parse_zone/2` and `resolve/3` read every form TR35's parsing lists, in the order of its sample process, with the GMT format matched as leniently as it asks. Two departures from the sample, which TR35 calls only a sample: a country or city in parentheses is read only after a name the locale writes, where the sample reads "xxx (Italy)" as Rome whatever xxx is, and a country with several zones stands for its primary zone, which the sample leaves out. | By hand: `zone_parse_test.exs` |

### Semantic Skeletons

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Semantic skeleton support | Partial | `Localize.DateTime.SemanticSkeleton` builds a skeleton from meaning (`"YMDE"`, `"MDTZ"`) with `:length`, `:year_style`, `:zone_style`, `:hour_cycle`, `:time_precision` and `:alignment`, taking the widths from the locale's date formats. It matches CLDR on all 240 conformance cases and rejects the field sets, and the options without their fields, that TR35 rules out; TR35's `Auto` zone style, which its mapping table leaves undefined, is not offered. | CLDR: `datetime/semantic_skeleton_test.exs` |

### Supported Calendars

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Gregorian | Implemented | Primary calendar. | ICU: `calendar_icu_test.exs`, `datetime/format_icu_test.exs` |
| Japanese | Implemented | Era data and formatting. | ICU: `calendar_icu_test.exs` |
| Chinese | Implemented | Calendar data present. | ICU: `calendar_icu_test.exs` |
| Persian | Implemented | Calendar data present. | ICU: `calendar_icu_test.exs` |
| Coptic | Implemented | Calendar data present. | ICU: `calendar_icu_test.exs` |
| Ethiopic | Implemented | Including Amete Alem variant. | ICU: `calendar_icu_test.exs` |
| Dangi (Korean) | Implemented | Calendar data present. | ICU: `calendar_icu_test.exs` |
| Buddhist | Implemented | Era (BE), month, and day data tested. | ICU: `calendar_icu_test.exs` |
| Hebrew | Implemented | Era (AM), 13-month calendar with leap year variant tested. | ICU: `calendar_icu_test.exs` |
| Islamic variants | Implemented | `:islamic`, `:islamic_civil`, `:islamic_rgsa`, `:islamic_tbla`, `:islamic_umalqura` — eras (AH) and month names (Muharram, Ramadan, etc.) tested. | ICU: `calendar_icu_test.exs` |
| ROC (Minguo) | Implemented | Era names (B.R.O.C., Minguo) tested. | ICU: `calendar_icu_test.exs` |
| Indian (Saka) | Implemented | Calendar data present and included in `known_calendars/0`. | ICU: `calendar_icu_test.exs` |

---

## Part 5 — Collation (tr35-collation.html)

### Core Collation

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| UCA (Unicode Collation Algorithm) | Implemented | `Localize.Collation` with DUCET-based sort key generation. | CLDR: `collation/conformance_test.exs`; ICU: `collation/nif_test.exs` |
| CLDR root collation | Implemented | Uses `allkeys_CLDR` data. | CLDR: `collation/conformance_test.exs`; ICU: `collation/nif_test.exs` |
| Multi-level comparison (L1-L4) | Implemented | Primary through quaternary levels. | CLDR: `collation/conformance_test.exs`; ICU: `collation/nif_test.exs` |
| Variable weighting (shifted) | Implemented | `alternate: :shifted` option. | CLDR: `collation/conformance_test.exs`; ICU: `collation/nif_test.exs` |
| Normalization (NFD) | Implemented | Automatic NFD when tailoring requires it. | ICU: `collation/nif_test.exs`; By hand: `collation/normalizer_numeric_test.exs` |
| French secondary sorting | Implemented | `backwards: :level2` / `[backwards 2]` directive. | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |

### Collation Options (BCP 47 keys)

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Strength (ks) | Implemented | Levels 1-4 and identical. | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |
| Alternate (ka) | Implemented | `noignore` and `shifted`. | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |
| Backwards (kb) | Implemented | Level 2 reversal. | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |
| Normalization (kk) | Implemented | | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |
| Case level (kc) | Implemented | | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |
| Case first (kf) | Implemented | `upper` and `lower`. | ICU: `collation/nif_test.exs`, `collation_options_test.exs` |
| Numeric collation (kn) | Implemented | Number-aware sorting via the `:numeric` option to `Localize.Collation.sort/2` and `compare/3`, or the `-u-kn` locale extension. | ICU: `collation/nif_test.exs`, `collation_options_test.exs`; By hand: `collation/normalizer_numeric_test.exs` |
| Reorder (kr) | Implemented | Script reordering by whole groups of root weights, Han's implicit weights included. | ICU: `collation_options_test.exs`, `collation/nif_test.exs`; By hand: `collation/reorder_test.exs` |
| Max variable (kv) | Implemented | `space`, `punct`, `symbol`, `currency`. | By hand: `collation/options_test.exs`, `collation/normalizer_numeric_test.exs` |
| Hiragana quaternary (kh) | Not implemented | Deprecated in recent UCA. | |

### Collation Tailoring

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Locale-specific tailoring rules | Implemented | 150 locale/type pairs (three private) extracted from CLDR XML, read with TR35's full rule syntax. Provisional and unconfirmed tailorings are left out. A locale with collation rules but no main data (`cu`, `aa`, `sgs`, `ssy`, `vo`) is found by its subtags, and `-u-va-posix` selects `en_US_POSIX`. | ICU: `collation/locale_specific_test.exs` |
| Relation operators (`<`, `<<`, `<<<`, `<<<<`, `=`) | Implemented | | ICU: `collation/locale_specific_test.exs`; By hand: `collation/tailoring_test.exs` |
| Contractions (multi-character) | Implemented | | ICU: `collation/locale_specific_test.exs`; By hand: `collation/tailoring_test.exs` |
| Expansions (slash notation) | Implemented | e.g., `ccs/cs` in Hungarian. | ICU: `collation/locale_specific_test.exs`; By hand: `collation/tailoring_test.exs` |
| Star syntax (`<*`) | Implemented | Used for CJK and other large character sets. | ICU: `collation/tailoring_icu_test.exs`; By hand: `collation/tailoring_test.exs` |
| Context before (`\|`) | Implemented | Tailoring prefixes (`ja`'s length and iteration marks) and the root's middle dot after `l`. | ICU: `collation/locale_specific_test.exs`; By hand: `collation/tailoring_test.exs` |
| `[before N]` positioning | Implemented | A position before the first letter of a script moves with that script under reordering. | ICU: `collation/locale_specific_test.exs`; By hand: `collation/tailoring_test.exs` |
| `[suppressContractions]` | Implemented | Used by cu, sr, mk. | ICU: `collation/tailoring_icu_test.exs`; By hand: `collation/tailoring_test.exs` |
| `[optimize]` | Not applicable | Advisory hint; intentionally ignored. | |
| `[import]` | Implemented | Resolved at extraction time — imported rules are inlined into the ETF. Supports BCP47 tags (e.g., `und-u-co-search`, `de-u-co-phonebk`) and short locale tags (e.g., `hr`). | ICU: `collation/tailoring_icu_test.exs`; By hand: `collation/tailoring_test.exs` |
| `[strength]` directive | Implemented | Used by `ja`'s private-kana only. | By hand: `collation/tailoring_test.exs` |

### Collation Types

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Standard collation | Implemented | Default type for all locales. | ICU: `collation/locale_specific_test.exs`, `collation_options_test.exs` |
| Search collation | Implemented | Root search rules (Arabic form equivalences, Korean jamo decomposition, `[suppressContractions]`) extracted from CLDR XML. 20 locale-specific search types with resolved imports. Accessed via `type: :search` option. | ICU: `collation/tailoring_icu_test.exs`; By hand: `collation/tailoring_test.exs` |
| Phonebook (de), Pinyin (zh), etc. | Implemented | Every type of every locale agrees with ICU 79 on the strings its rules name. ICU has the short forms of `zh` alone and no data for five of CLDR's locales, so for those ICU collates by CLDR's rules. | ICU: `collation/tailoring_icu_test.exs`, `collation/locale_specific_test.exs` |

### Collation Features

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Alphabetic index characters | Not implemented | No UI bucketing support. | |
| Collation type fallback chain | Implemented | The seven steps of TR35, and every example in its table. | ICU: `collation/tailoring_icu_test.exs`; By hand: `collation/inheritance_test.exs` |
| Collation inheritance | Implemented | Tailorings and the default type follow TR35's stand-alone `collations` parents, then truncation: `zh-Hant` and `yue` take `zh`'s, `hi-Latn` takes `hi`'s. `nb` and `nn` take `no`'s through a marked correction of a CLDR data gap ([CLDR-19935](https://unicode-org.atlassian.net/browse/CLDR-19935)), as ICU collates them. | By hand: `collation/inheritance_test.exs` |

---

## Part 6 — Supplemental (tr35-info.html)

### Territory Data

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Territory containment | Implemented | `Localize.Territory.children/1`, `parent/1` and `contains?/2`. | ICU: `territory_icu_test.exs` |
| Subdivision containment | Implemented | `Localize.Territory.Subdivision.for_territory/1`. | By hand: `territory/subdivision_test.exs` |
| Territory information (GDP, population) | Implemented | `Localize.Territory.info/1`. | By hand: `territory_test.exs` |
| Language population data | Implemented | Via territory info. | By hand: `territory_test.exs` |
| Emoji flags | Implemented | `Localize.Territory.unicode_flag/1`. | By hand: `territory_test.exs` |

### Supplemental Language Data

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Scripts per language | Not implemented | Data not exposed as a public API. | |
| Language grouping (families) | Not implemented | |  |

### Code Mappings

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Territory code mappings (alpha-2/3, FIPS, numeric) | Implemented | `Localize.Territory.territory_codes/1`. | ICU: `territory_icu_test.exs` |
| Currency code mappings | Implemented | ISO 4217 via `Localize.Currency`. | By hand: `currency_test.exs` |

### Aliases

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Language aliases | Implemented | Supplemental alias data loaded from ETF. | CLDR: `locale_canonicalization_test.exs` |
| Territory aliases | Implemented | | CLDR: `locale_canonicalization_test.exs` |
| Script aliases | Implemented | | CLDR: `locale_canonicalization_test.exs` |
| Variant aliases | Implemented | | CLDR: `locale_canonicalization_test.exs` |

### Parent Locales

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| CLDR parent locale data | Implemented | `Localize.Locale.parent/2`, the main component and each component's own. | By hand: `locale_inheritance_test.exs` |

### Unit Data (Supplemental)

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Unit conversion factors | Implemented | Extracted from CLDR XML via `scripts/extract_unit_data.exs`. | CLDR: `unit/conversion_test.exs` |
| Unit preferences per territory | Implemented | | CLDR: `unit/preference_test.exs`, `unit/locale_preference_test.exs`; ICU: `unit/preference_icu_test.exs` |
| Unit quantities and base units | Implemented | | CLDR: `unit/conversion_test.exs`; By hand: `unit/base_unit_test.exs` |
| SI and binary prefixes | Implemented | `Localize.Unit.Parser` handles all CLDR prefixes. | By hand: `unit/data_test.exs`, `unit/parser_test.exs` |

### Coverage Levels

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Coverage level assessment | Not implemented | |  |

---

## Part 9 — MessageFormat (tr35-messageFormat.html)

### MF2 Syntax

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Simple messages | Implemented | `Localize.Message.Parser` with pre-compiled NimbleParsec grammar. | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Complex messages | Implemented | | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Quoted patterns (`{{...}}`) | Implemented | | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Text and escape sequences | Implemented | | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Declarations (`.input`, `.local`) | Implemented | All declaration types are handled by `Localize.Message.format/3`. | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Pattern selection (`.match`) | Implemented | With selector resolution and variant ranking. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/plural_selection_test.exs`, `message/multi_value_matching_test.exs` |
| Expressions (literal, variable, function) | Implemented | | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Options on functions | Implemented | | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Markup (open, close, standalone) | Implemented | Parsed and emitted in interpreter output. | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |
| Attributes | Implemented | Parsed; treated as metadata per spec. | CLDR: `message/conformance_test.exs`, `message/formatter_conformance_test.exs` |

### MF2 Default Functions

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| `:string` | Implemented | | CLDR: `message/formatter_conformance_test.exs` |
| `:number` | Implemented | Delegates to `Localize.Number.to_string/2`. All numeric functions support `useGrouping`, `signDisplay`, `minimumIntegerDigits`, the significant-digit options, `trailingZeroDisplay`, `roundingPriority` and `roundingMode`, whose default is `halfEven` rather than `halfExpand`, and all but `:integer` and `:percent` support `roundingIncrement`; an unannotated numeric operand formats with the locale-aware `:number` default. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/number_options_test.exs` |
| `:integer` | Implemented | | CLDR: `message/formatter_conformance_test.exs` |
| `:percent` | Implemented | | CLDR: `message/formatter_conformance_test.exs` |
| `:currency` | Implemented | `fractionDigits` and every `currencyDisplay` are supported. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/currency_options_test.exs` |
| `:unit` | Implemented | Delegates to `Localize.Unit.to_string/2`. The number options and `usage` are supported. `unitDisplay` defaults to `long` rather than `short`. | By hand: `message/unit_options_test.exs` |
| `:date` | Implemented | Draft. `fields` and `length` choose a semantic skeleton; the override options `timeZone` and `calendar` are supported, `calendar` through `calendrical`. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/datetime_options_test.exs` |
| `:time` | Implemented | Draft. `precision` and `timeZoneStyle` choose a semantic skeleton; the override options `timeZone`, `hour12` and `calendar` are supported. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/datetime_options_test.exs` |
| `:datetime` | Implemented | Draft. `dateFields`, `dateLength`, `timePrecision` and `timeZoneStyle` choose a semantic skeleton; the override options are supported and inherited on re-annotation. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/datetime_options_test.exs` |
| `:offset` | Implemented | Adjusts a numeric operand with the required `add` or `subtract` option (a non-negative integer) for both formatting and selection, per the MF2 `:offset` function. Used for patterns like "you and N other people". | CLDR: `message/formatter_conformance_test.exs` |

### Localize-specific MF2 functions (not in the spec)

Localize's own functions and options are in the `localize` namespace, which is reserved. `:list` and the `:unit` options `grammaticalCase`, `grammaticalGender` and `inflect` are still read without it, deprecated until 2.0.

| Function | Notes |
|----------|-------|
| `:localize:relativeTime` | Formats a relative time, "in 3 days" or "yesterday", from a number with a `unit` or from a date or time against `relativeTo`, as `Localize.DateTime.Relative.to_string/2` does. |
| `:localize:list` | Formats a list operand by delegating to `Localize.List.to_string/2`. Each element is itself formatted via `Localize.Chars`, so a list of dates, numbers, units, etc. picks up the message's locale and forwarded options. Supports a `style` (or `type`) option whose values map to CLDR list styles: `"and"`, `"and-short"`, `"and-narrow"`, `"or"`, `"or-short"`, `"or-narrow"`, `"unit"`, `"unit-short"`, `"unit-narrow"`. Default is `"and"`. |

### MF2 Error Handling

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| Syntax errors | Implemented | Parser returns `{:error, reason}`. | CLDR: `message/conformance_test.exs` |
| Resolution errors (unknown function, unresolved variable) | Implemented | Unresolved variables error per spec; an unknown function is a `Localize.FormatError` with reason `:unknown_function`. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/format_error_test.exs` |
| Data model errors | Implemented | All six rules are checked by `Localize.Message.Validator.validate/1`: duplicate declarations (including implicit-use-then-declare and self-reference), duplicate option names, duplicate variants (NFC-normalized keys), missing selector annotation, variant key mismatch, and missing fallback variant. `Localize.Message.Parser.parse/1` checks syntax only; everything that formats or serializes a message runs both passes, reporting syntax errors first. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/validator_test.exs` |
| Function option and operand validation | Implemented | The `select` option must be a literal set directly on the expression; digit size options must be non-negative integers; string operands of the numeric functions must match the `number-literal` production; `:currency`, `:unit` and the date/time functions are rejected as selectors. | CLDR: `message/formatter_conformance_test.exs`; By hand: `message/interpreter_edge_test.exs` |

### MF2 Data Model

| Feature | Status | Notes | Checked against |
|---|---|---|---|
| JSON interchange format | Implemented | `Localize.Message.JSON.to_json/2` and `from_json/1` convert a message to and from TR35's [Interchange Data Model](https://www.unicode.org/reports/tr35/tr35-messageFormat.html#interchange-data-model) in its `message.json` form; every conformance message that parses is checked against the schema and round-tripped. | CLDR: `message/json_data_model_test.exs` |
| Literal code points and key normalization | Implemented | Literals keep all their code points; keys and a `:string` selector's value are compared in NFC (TR35 NormalizeKey), and names are compared as if normalized. | By hand: `message/literal_code_points_test.exs` |
| Bidirectional text handling | Implemented | The `:bidi` option: `:default`, TR35's Default Bidi Strategy, `:none`, and the simpler `:isolate` and `:auto`. The `u:dir` and `u:id` options are read, and `u:dir` overrides the direction of one expression. | CLDR: `message/formatter_conformance_test.exs`; ICU: `message/bidi_test.exs` |

### MF2 conformance suite

The MessageFormat working group's conformance suite, with the `:test:function`, `:test:format` and `:test:select` functions it uses to exercise selection, runs against the parser (`test/localize/message/conformance_test.exs`) and the formatter (`test/localize/message/formatter_conformance_test.exs`). No case is excluded.

---

## Summary

### Implemented (core functionality present and tested)

* Language tag parsing and validation (BCP 47 / RFC 5646).

* Locale management (get/put/default/with_locale).

* Likely subtags and locale matching.

* Number formatting (decimal, percent, currency, accounting, compact, scientific, RBNF).

* Number parsing.

* Date, time, and datetime formatting.

* Date, time, datetime and interval parsing.

* Interval formatting.

* Relative date/time formatting.

* Unit formatting, conversion, and preferences (also include basic math functions).

* List formatting.

* Currency data and validation.

* Territory data and display names.

* Language display names.

* Locale display names.

* Plural rules (cardinal, ordinal, ranges).

* Collation with locale tailoring (150 pairs of locale and collation type).

* MessageFormat 2 parsing and interpretation.

* Quotation marks and ellipsis formatting.

* Context-dependent capitalization.

* Character order (LTR/RTL) by locale.

### Separate libraries

* General character transforms/transliteration — [unicode_transform](https://github.com/elixir-unicode/unicode_transform).

* Text segmentation (grapheme/word/sentence/line) — [unicode_string](https://github.com/elixir-unicode/unicode_string).

### Not implemented

* Collation alphabetic index (UI bucketing).

* Coordinate unit formatting (N/S/E/W).

* Coverage level assessment.

### Not in scope for Localize

* Emoji/character annotations and labels.

* Keyboards.

