# Conformance testing

**Status:** in progress, 2026-12-27

Localize 1.16.0 to 1.16.4 were five releases in three days of December 2026, several of them to correct output that TR35 states. CLDR's conformance suites passed all the while: they sample a few locales and options, and parts of them were left out for reasons nobody had checked again. This plan replaces that with every locale compared with ICU, every difference explained, and no release with one that is not.

## The rule

* TR35 is the specification, and CLDR's data what it is applied to. ICU is the check. Where ICU and TR35 do not agree, Localize follows TR35, and the difference is recorded in [guides/icu_divergences.md](../guides/icu_divergences.md).

* A test never skips a case. It proves the reason a difference is allowed from the two strings, the locale's data or TR35's rule, and fails for a difference with no reason. A reason has to be narrow enough to fail for a real defect: `dot` in German was "1 Dot" but "1 Pixel" in the accusative, and a reason that said "`dot` is an alias" hid it.

* Every "Implemented" row of [guides/conformance.md](../guides/conformance.md) names the tests that prove it and what they are checked against, and `test/guides_conformance_test.exs` fails for one that does not.

## What is compared

ICU4C 79.1 answers through the NIF and through `icu_format`, a program the tests build from `test/support/icu/icu_format.cpp`.

| Area | Test |
|---|---|
| Numbers, compact forms, currencies, ranges, plurals | `number/formatter_icu_test.exs`, `number/formatter_range_icu_test.exs`, `number/plural_rule_icu_test.exs`, `currency_icu_test.exs` |
| Units, their cases and genders, and those a region prefers | `unit/formatter_icu_test.exs`, `unit/grammar_icu_test.exs`, `unit/preference_icu_test.exs` |
| Dates, times, skeletons, intervals, relative times | `datetime/format_icu_test.exs`, `datetime/relative_icu_test.exs`, `interval_icu_test.exs`, `calendar_icu_test.exs` |
| Lists | `list_icu_test.exs` |
| Names, territories, week and measurement data | `locale/display_names_icu_test.exs`, `locale/locale_data_icu_test.exs`, `territory_icu_test.exs` |
| Collation | `collation/tailoring_icu_test.exs`, `collation/nif_test.exs`, `collation_options_test.exs` |

Four suites need no ICU and cover the locales it has no data for: `unit/every_unit_test.exs`, `number/every_locale_test.exs`, `datetime/every_locale_test.exs` and `interval_every_locale_test.exs`. They hold what is true of any output: the number is there with its sign, no space is doubled, the parts join to the string, and the text reads back.

## Running it

The tests run in the ordinary suite over the locales it installs, wherever the NIF is loaded. Over every locale they run on their own, since all of them need more literal memory than the rest of the suite leaves:

```bash
LOCALIZE_CONFORMANCE=all ELIXIR_ERL_OPTIONS="+MIscs 3072 +pc unicode" mix test --only conformance
```

The `conformance` row of CI's NIF job runs the same.

## Release policy

* No release has a difference from ICU without a reason, in any locale: the run above passes on the code to be released.

* Fixes are collected and released together. A release for one fix is for a crash, a security problem, or data that is lost or misread.

* What is known and not fixed is in the release report before the release is made, never after.

* A fix comes with the test that would have found it, over every locale it can occur in, not the one reported.

## Known defects

Each is allowed by its evidence in the test named, and each needs new locale data to be generated and published.

### Patterns of a single currency

CLDR gives the euro a pattern and separators of its own in `en-150` and the locales that inherit from it, which the locale data does not keep. Allowed by `currency_pattern?/1` in `number/formatter_icu_test.exs`.

### Old language codes

CLDR names Serbo-Croatian by its old code `sh`, and the locale data keeps the name by the code that replaced it, `sr-Latn`, so `Localize.Language.display_name("sr-Latn")` is "Serbo-Croatian". Twi, `tw`, is kept as `ak` in Kinyarwanda. Allowed by `name_of_old_code?/1` in `locale/display_names_icu_test.exs`; the cause is in `data/normalize/language_names.ex`.

## Tasks

* [ ] **Keep a currency's own pattern and separators** — `<pattern>`, `decimal` and `group` of a `<currency>`, in the locale data and the currency formatter.

* [ ] **Keep the names of old language codes by their own code** — `sh` and `tw`, in the language name normaliser.

* [ ] **Compare parsing with ICU** — Localize's parsing is held to reading back what it writes; what ICU reads of other text is compared for dates and times by hand only.

### Done

* [x] **Mixed units joined with the unit list by default** — decided by the user, 2026-12-27.

* [x] **Units, numbers, currencies, dates, times, intervals, lists, relative times, names, territories and collation compared with ICU in every locale** — 2026-12-27.

* [x] **CLDR's own suites run without silent skips** — skeletons in all 16 calendars, locale matching, RBNF, bidi and MessageFormat 2. 2026-12-27.
