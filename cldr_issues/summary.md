# CLDR issues

Drafts for the CLDR issue tracker ([unicode-org.atlassian.net, project CLDR](https://unicode-org.atlassian.net/jira/software/c/projects/CLDR/issues)), one issue per file, found in Localize's work on CLDR 49. They are in priority order: wrong output a reader sees, across many locales, first, since a report of one locale gets little attention; then regressions CLDR 49 made; then clear data fixes; then questions about the specification, which need discussion and are best raised one at a time.

File two or three at a time, and wait for the maintainers to respond before filing more. When one is filed, move its file to `posted/` and its entry to `## Filed` with its ticket number and the date, and remove the "Blocked on the user filing" line from the `TODO.md` item it unblocks.

## To file

1. **[date-skeletons-not-derived-from-their-patterns.md](date-skeletons-not-derived-from-their-patterns.md)** — in 75 locales a standard date format's `datetimeSkeleton` is not its pattern's; `id` and `te` changed their patterns in CLDR 49 and kept the old skeletons. Data.

2. **[interval-items-with-two-field-orders.md](interval-items-with-two-field-orders.md)** — in 57 locales an interval item orders its year, month and day one way for some differences and another for the rest. Data. Overlaps the report of ranges with the day and month exchanged: file what is left of it once that is answered.

3. **[skeletons-against-the-standard-formats.md](skeletons-against-the-standard-formats.md)** — six locales give a numeric skeleton the opposite field order to their standard date format, and `kk_Arab`'s `yMd` exchanges the day and the month. Data. `mt` and `kk_Arab` are also in the report of ranges with the day and month exchanged. `sbp` and `vai_Latn` are in the report of English month-first patterns; `ug`, `my` and `sa` are left.

4. **[interval-patterns-with-the-differing-field-once.md](interval-patterns-with-the-differing-field-once.md)** — twenty-two interval patterns in eighteen locales write the field of their greatest difference once: `sw` writes 16 June to 20 August 2026 as "16 – 20 Ago 2026", `ru` 10:30 to 14:30 as "10:30 — 02:30". Data. [CLDR-19912](https://unicode-org.atlassian.net/browse/CLDR-19912) has `sw`, `rw`, `th`, `rm`, `ta`, `az` and `wae`'s Gregorian pattern, and the report of 12-hour patterns has `ru`'s. What is left is `wae`'s generic `MMMd` and thirteen patterns of a range across two eras, which few write: file it with the next three, low priority.

5. **[interval-patterns-with-a-field-three-times.md](interval-patterns-with-a-field-three-times.md)** — ten interval patterns in eight locales write a field a third time, so `sv`'s Buddhist interval across a year is "28 dec. 2569 BE – 3 jan. 3 2570". Data. Trim before filing: [CLDR-19912](https://unicode-org.atlassian.net/browse/CLDR-19912), which someone else filed on 2026-11-14, has some of `sv`, `qu`, `yo` and `en_JP`.

6. **[interval-patterns-with-a-date-missing-or-doubling-a-field.md](interval-patterns-with-a-date-missing-or-doubling-a-field.md)** — interval patterns whose date lacks a field the other has (`en_JP`, `hy`, `pcm`); its doubled fields are in the report of a field three times. Data. Check against [CLDR-19912](https://unicode-org.atlassian.net/browse/CLDR-19912), which someone else filed on 2026-11-14, before filing: it has patterns of all three locales. All of it is in CLDR-19912 but `tr`: nothing left to file apart.

7. **[interval-patterns-whose-two-dates-order-their-fields-differently.md](interval-patterns-whose-two-dates-order-their-fields-differently.md)** — three interval patterns, in `syr`, `hi_Latn` and `tk`, write their second date's day and month in the other order than their first's. Data.

8. **[gymd-against-the-numeric-date.md](gymd-against-the-numeric-date.md)** — `af`, `am`, `fa` and `ga`'s generic `GyMd` is month-first beside numeric dates in the locale's own order. Data. Its inherited cases (`en_AE`, `es_PA`, `es_PR`) are in the report of English month-first patterns.

9. **[hy-intervals-day-first-beside-year-first-dates.md](hy-intervals-day-first-beside-year-first-dates.md)** — CLDR 49 made Armenian's long and medium dates year-first and left its intervals day-first: "16–20 հնս, 2026 թ." beside "2026 թ. հնս 16". A CLDR 49 regression. Data. Checked against `main` and the tracker on 2026-12-29.

10. **[rbnf-lb-years-ending-in-00.md](rbnf-lb-years-ending-in-00.md)** — Luxembourgish spells 1901 in hundreds and 1900 as an ordinary number, as it does 81 years ending in 00. Data. Checked against `main`, ICU 79.1 and the tracker on 2026-12-31.

11. **[kek-interval-fallback-latest-first.md](kek-interval-fallback-latest-first.md)** — `kek`'s interval fallback pattern is "{1} – {0}", the later date first, the only one in any locale. Data.

12. **[twenty-four-hour-pattern-with-a-day-period.md](twenty-four-hour-pattern-with-a-day-period.md)** — `ksh`'s `Hmsv` is a 24-hour pattern with a day period, the only one in any locale. Data.

13. **[chinese-intervals-name-no-cycle.md](chinese-intervals-name-no-cycle.md)** — the Chinese and Dangi interval formats write a year that names no sixty-year cycle, so two dates sixty years apart are written alike. Data, with a question for the specification.

14. **[generic-formats-and-the-gregorian-calendar.md](generic-formats-and-the-gregorian-calendar.md)** — TR35 says the generic calendar's formats inherit the Gregorian calendar's, and `root.xml` does not make it so. Data or specification.

15. **[subdivision-alias-replacements-not-valid.md](subdivision-alias-replacements-not-valid.md)** — `cn15` and `cz611` are replaced by `cnmn` and `cz663`, which are not subdivisions; `cnnm` and `cz631` are meant. Data.

16. **[location-format-of-a-non-location-zone.md](location-format-of-a-non-location-zone.md)** — TR35 gives two answers for the location format of a zone with no region, such as `PST8PDT`. Specification.

17. **[auto-time-zone-style.md](auto-time-zone-style.md)** — TR35's default zone style, Auto, has no row in its mapping table. Specification.

18. **[rbnf-roll-back-with-one-substitution.md](rbnf-roll-back-with-one-substitution.md)** — TR35 goes back from an RBNF rule with two substitutions, ICU from one that writes a remainder. No number formatted with CLDR's rules changes. Specification; could be part of [CLDR-18421](https://unicode-org.atlassian.net/browse/CLDR-18421). Checked against `main`, ICU 79.1 and the tracker on 2026-12-31.

## Filed

* **[CLDR-19933](https://unicode-org.atlassian.net/browse/CLDR-19933)** — [rbnf-ru-digits-ordinal-no-suffix.md](posted/rbnf-ru-digits-ordinal-no-suffix.md): Russian `%digits-ordinal` writes 3 as "3". Filed 2026-11-28.

* **[CLDR-19934](https://unicode-org.atlassian.net/browse/CLDR-19934)** — [rbnf-ru-plural-ordinal-latin-e.md](posted/rbnf-ru-plural-ordinal-latin-e.md): Latin letters in two Russian digits ordinals and Belarusian 1. Filed 2026-11-28.

* **[CLDR-19935](https://unicode-org.atlassian.net/browse/CLDR-19935)** — [collation-parents-nb-nn.md](posted/collation-parents-nb-nn.md): `nb` and `nn` missing from the `collations` component of `parentLocales`, and TR35's contradictory wording. Filed 2026-11-28.

* **[CLDR-19991](https://unicode-org.atlassian.net/browse/CLDR-19991)** — [japanese-length-units-from-an-area-constant.md](posted/japanese-length-units-from-an-area-constant.md): seven Japanese lengths computed from the area 勺. Filed 2026-12-27.

* **[CLDR-19992](https://unicode-org.atlassian.net/browse/CLDR-19992)** — [japanese-cup-is-half-its-size.md](posted/japanese-cup-is-half-its-size.md): `cup-jp` is 100 mL, not 200. Filed 2026-12-27.

* **[CLDR-19993](https://unicode-org.atlassian.net/browse/CLDR-19993)** — [en-ca-numeric-intervals-month-first.md](posted/en-ca-numeric-intervals-month-first.md): `en_CA`'s numeric intervals are month-first beside year-first dates. Filed 2026-12-27.

* **[CLDR-19994](https://unicode-org.atlassian.net/browse/CLDR-19994)** — [twelve-hour-patterns-without-a-day-period.md](posted/twelve-hour-patterns-without-a-day-period.md): twenty-eight 12-hour patterns in eight locales have no day period. Filed 2026-12-29.

* **[CLDR-19995](https://unicode-org.atlassian.net/browse/CLDR-19995)** — [ranges-with-the-day-and-month-exchanged.md](posted/ranges-with-the-day-and-month-exchanged.md): in 26 locales a numeric range has the day and month in the opposite order to a date. Filed 2026-12-29.

* **[CLDR-19997](https://unicode-org.atlassian.net/browse/CLDR-19997)** — [english-month-first-patterns-in-day-first-locales.md](posted/english-month-first-patterns-in-day-first-locales.md): thirty-seven day-first locales have English's `M/d`, `E, M/d` and `E, M/d/y`. Filed 2026-12-30.

* **[CLDR-19999](https://unicode-org.atlassian.net/browse/CLDR-19999)** — [rbnf-optional-text-against-the-test-data.md](posted/rbnf-optional-text-against-the-test-data.md): Afrikaans years ending in 00 are spelled with a stray "nul", and TR35 does not say what brackets do in an RBNF rule for 0. Filed 2026-12-31.

* **[CLDR-20000](https://unicode-org.atlassian.net/browse/CLDR-20000)** — [compact-number-steps-against-the-test-data.md](posted/compact-number-steps-against-the-test-data.md): TR35's compact-number steps give other results than CLDR's test data, ICU and ECMA-402. Filed 2026-12-31.

* **[CLDR-20001](https://unicode-org.atlassian.net/browse/CLDR-20001)** — [person-name-locale-with-a-han-only-name.md](posted/person-name-locale-with-a-han-only-name.md): by TR35's steps a Chinese, Japanese or Korean name with no locale is written given name first. Filed 2026-12-31.
