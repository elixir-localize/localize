# Struct literals

**Status:** implemented (v1.12.0), 2026-11-29

Rule 15 of the system `CLAUDE.md`: a struct is built with `struct/2`, `struct!/2` or its module's constructor, and `%Module{…}` appears only in a pattern. `Localize.Credo.StructLiteral` (`credo/checks/struct_literal.ex`) reports every literal outside a pattern; it found 218 on 2026-11-29, 73 in `lib` and 145 in `test`; 216 after the parent walk and the mutation work (71 and 145), and joins `mix credo --strict` in `.credo.exs` once they are fixed. `struct!/2` costs about 130 ns more than a literal, which no call site notices.

## Tasks

* [x] **`Localize.LanguageTag` sites** — the hand-built root in `Inheritance` and the rewritten parents went with the parent walk on subtags, and the interpreter's `LanguageTag.U` with `put_locale_keyword/3`. 2026-11-29.

* [x] **`lib` inflection, 44 sites** — the synthesizers and displays build with `DisplayValue.new/2`, whose own two literals and those of `Concept`, `ConceptList`, `PronounConcept` and `Lexicon` are `struct!/2`; the check finds none left in inflection. 2026-11-29.

* [x] **`lib` number, 8 sites** — `Decimal.new/3` for the plural rules' and `Utils.Digits`'s decimals (whose signs come from existing decimals), `struct!/2` for `Meta`, the number `Lexicon` and RBNF's `Rule`; the check finds none left in number or utils. 2026-11-29.

* [x] **`lib` the rest, 18 sites** — `struct!/2` for `Unit`, `Duration`, `List.Pattern`, `SemanticSkeleton`, `Collation.Options`, `Number.Format.Options`, `Message.Parsed` and Expo's `Message.Singular`; the date-time parser joins a date and a time with `NaiveDateTime.new/8` in the date's calendar, an error read as text not read. The check finds no literal left in `lib`. 2026-11-29.

* [x] **`test`, 145 sites** — `struct!/2` with the same fields, so no test changed what it checks; the one update-form literal is `struct!(current, …)`. Tests that corrupt a valid struct do so with `Map.put/3`, which says what they do. 2026-11-29.

* [x] **Wire the check** — `Localize.Credo.StructLiteral` runs in `mix credo --strict` over every included tree, with a policy note in `.credo.exs`. 2026-11-29.

## Sites in lib

| Site | Literal |
|---|---|
| `lib/localize/collation/insensitive.ex:46` | `%Localize.Collation.Options{` |
| `lib/localize/collation/sensitive.ex:45` | `%Localize.Collation.Options{` |
| `lib/localize/datetime/parser.ex:755` | `%NaiveDateTime{` |
| `lib/localize/datetime/semantic_skeleton.ex:746` | `%__MODULE__{` |
| `lib/localize/duration.ex:144` | `%__MODULE__{` |
| `lib/localize/duration.ex:252` | `%__MODULE__{` |
| `lib/localize/duration.ex:949` | `%__MODULE__{` |
| `lib/localize/gettext/migration.ex:916` | `%Message.Singular{` |
| `lib/localize/inflection/articles.ex:133` | `%DisplayValue{` |
| `lib/localize/inflection/articles.ex:183` | `%DisplayValue{` |
| `lib/localize/inflection/concept.ex:113` | `%__MODULE__{` |
| `lib/localize/inflection/concept_list.ex:194` | `%__MODULE__{` |
| `lib/localize/inflection/concept_list.ex:233` | `%__MODULE__{` |
| `lib/localize/inflection/concept_list.ex:246` | `%__MODULE__{` |
| `lib/localize/inflection/concept_list.ex:248` | `%__MODULE__{` |
| `lib/localize/inflection/display_value.ex:32` | `%__MODULE__{` |
| `lib/localize/inflection/display_value.ex:70` | `%__MODULE__{` |
| `lib/localize/inflection/lexicon.ex:82` | `%__MODULE__{` |
| `lib/localize/inflection/phrase_display.ex:63` | `%DisplayValue{` |
| `lib/localize/inflection/phrase_display.ex:66` | `%DisplayValue{` |
| `lib/localize/inflection/prefixed_display.ex:75` | `%DisplayValue{` |
| `lib/localize/inflection/pronoun_concept.ex:124` | `%__MODULE__{` |
| `lib/localize/inflection/synthesizer/ar.ex:300` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/ar.ex:310` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/da.ex:151` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/da.ex:155` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/da.ex:158` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/de.ex:447` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/de.ex:517` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/de.ex:528` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/en.ex:244` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/es.ex:263` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/es.ex:301` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/fi.ex:139` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/fi.ex:141` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/fr.ex:322` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/he.ex:159` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/hi.ex:101` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/hi.ex:105` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/it.ex:401` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/ko.ex:77` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/ko.ex:83` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/ml.ex:137` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/ml.ex:145` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/nb.ex:134` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/nl.ex:576` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/pl.ex:234` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/pt.ex:184` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/ru.ex:216` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/sr.ex:76` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/sv.ex:150` | `%DisplayValue{` |
| `lib/localize/inflection/synthesizer/tr.ex:103` | `%DisplayValue{` |
| `lib/localize/list/pattern.ex:90` | `%__MODULE__{` |
| `lib/localize/list/pattern.ex:134` | `%__MODULE__{` |
| `lib/localize/locale/inheritance.ex:328` | `%LanguageTag{` |
| `lib/localize/message/interpreter.ex:1971` | `%NumberOptions{` |
| `lib/localize/message/interpreter.ex:2064` | `%NumberOptions{` |
| `lib/localize/message/interpreter.ex:2458` | `%Localize.LanguageTag.U{` |
| `lib/localize/message/message.ex:337` | `%Parsed{` |
| `lib/localize/message/message.ex:495` | `%Parsed{` |
| `lib/localize/number/format/compiler.ex:341` | `%Meta{` |
| `lib/localize/number/format/meta.ex:77` | `%__MODULE__{` |
| `lib/localize/number/lexicon.ex:761` | `%__MODULE__{` |
| `lib/localize/number/plural_rules/cardinal.ex:154` | `%Decimal{` |
| `lib/localize/number/plural_rules/cardinal.ex:160` | `%Decimal{` |
| `lib/localize/number/plural_rules/ordinal.ex:154` | `%Decimal{` |
| `lib/localize/number/plural_rules/ordinal.ex:160` | `%Decimal{` |
| `lib/localize/number/rbnf/processor.ex:945` | `%Rule{` |
| `lib/localize/unit.ex:179` | `%__MODULE__{` |
| `lib/localize/unit.ex:222` | `%__MODULE__{` |
| `lib/localize/unit.ex:697` | `%__MODULE__{` |
| `lib/localize/unit.ex:1127` | `%__MODULE__{` |
| `lib/localize/utils/digits.ex:638` | `%Decimal{` |

## Sites in test, by file

| File | Sites |
|---|---|
| `test/localize/calendar_callbacks_test.exs` | 28 |
| `test/localize/datetime/semantic_skeleton_test.exs` | 15 |
| `test/localize/collation/nif_test.exs` | 14 |
| `test/localize/duration_formatting_test.exs` | 10 |
| `test/localize/duration_test.exs` | 7 |
| `test/localize/currency_test.exs` | 5 |
| `test/localize/impossible_values_test.exs` | 4 |
| `test/support/week_months_calendar.ex` | 3 |
| `test/localize/wrong_type_fallback_test.exs` | 3 |
| `test/localize/interval_calendar_test.exs` | 3 |
| `test/localize/datetime/zone_symbol_test.exs` | 3 |
| `test/localize/datetime/symbol_matrix_test.exs` | 3 |
| `test/localize/datetime/formatter_symbol_test.exs` | 3 |
| `test/localize/date_calendar_type_test.exs` | 3 |
| `test/support/year_style_calendars.ex` | 2 |
| `test/support/stand_in_calendar.ex` | 2 |
| `test/localize/wrong_type_input_test.exs` | 2 |
| `test/localize/unit/formatter_coverage_test.exs` | 2 |
| `test/localize/public_api_oracle_test.exs` | 2 |
| `test/localize/locale/provider_test.exs` | 2 |
| `test/localize/exception_rendering_test.exs` | 2 |
| `test/localize/datetime/relative_test.exs` | 2 |
| `test/localize/date_test.exs` | 2 |
| `test/localize/counted_month_calendar_test.exs` | 2 |
| `test/localize/number/rbnf_rule_processor_test.exs` | 1 |
| `test/localize/number/compact_plural_test.exs` | 1 |
| `test/localize/locale/direction_test.exs` | 1 |
| `test/localize/locale/cache_robustness_test.exs` | 1 |
| `test/localize/language_tag_fields_test.exs` | 1 |
| `test/localize/language_tag/protocols_test.exs` | 1 |
| `test/localize/inflection/inflection_test.exs` | 1 |
| `test/localize/exception/structural_test.exs` | 1 |
| `test/localize/datetime/timezone_format_test.exs` | 1 |
| `test/localize/datetime/strptime_test.exs` | 1 |
| `test/localize/datetime/string_skeleton_test.exs` | 1 |
| `test/localize/datetime/skeleton_matching_test.exs` | 1 |
| `test/localize/datetime/skeleton_conformance_test.exs` | 1 |
| `test/localize/datetime/formatter_edge_test.exs` | 1 |
| `test/localize/datetime/extended_year_symbol_test.exs` | 1 |
| `test/localize/date_parse_lunisolar_test.exs` | 1 |
| `test/localize/date_parse_format_test.exs` | 1 |
| `test/localize/collation/options_test.exs` | 1 |
| `test/localize/calendar_test.exs` | 1 |
| `test/localize/calendar_month_name_test.exs` | 1 |
| `test/localize/calendar_iso_weeks_test.exs` | 1 |
