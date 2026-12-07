# Status

**Status:** active, 2026-12-07

**Next release:** 1.12.0

Localize 1.11.0 is on hex. 1.12.0 has passed its release review: TR35's `-u-` canonicalization (type aliases, `true` values, subdivision aliases), `Localize.Unit.measurement_system_from_locale/2`, explicit collation options over the locale, and collation brought into line with ICU 79 on every tailoring CLDR 49 ships (prefixes, logical positions, reordering by whole groups, numeric weights, the POSIX and no-main-data collations), with the locale ids renamed `matched_locale_id` and `resolved_locale_id`, and date and time parsing made lenient as TR35 asks (any decimal digits, Unicode NFD, tabs and newlines, optional spaces beside punctuation and between a number and a word, a time between the fields of a date). The work planned next is in `TODO.md`: reading CLDR's JSON in place of its XML wherever the JSON carries the data, and deciding how per-locale data and caches meet rule 14 (`plans/persistent-term-writes.md`). Calendrical, Tempo and the other Localize libraries publish against it.
