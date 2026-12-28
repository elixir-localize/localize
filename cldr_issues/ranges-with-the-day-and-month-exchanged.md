# Date ranges put the day and month in the opposite order to single dates (26 locales)

**Status:** filed as [CLDR-19995](https://unicode-org.atlassian.net/browse/CLDR-19995), 2026-12-29

In 26 locales a numeric date is day-month and a numeric date range is month-day, or the reverse. Whenever both days are 12 or less the range reads as two other valid dates, and nothing in the text shows it. In Kannada 5 June 2026 is "5/6/2026", and 5 June to 7 August 2026 is "6/5/2026 – 8/7/2026", which a Kannada reader takes for 6 May to 8 July.

The Survey Tool has a check for this, `DateOrder`, but it has been switched off since [CLDR-18718](https://unicode-org.atlassian.net/browse/CLDR-18718) (June 2025). [CLDR-18944](https://unicode-org.atlassian.net/browse/CLDR-18944) is the open ticket to turn it on again.

## What goes wrong

5 June 2026, and 5 June to 7 August 2026, from ICU4C 79.1:

| Locale | Skeleton | Date | Range | The range reads as |
|---|---|---|---|---|
| `kn` | `yMd` | "5/6/2026" | "6/5/2026 – 8/7/2026" | 6 May to 8 July |
| `doi` | `yMd` | "5/6/2026" | "6/5/2026 – 8/7/2026" | 6 May to 8 July |
| `tg` | `yMd` | "5.6.2026" | "6/5/2026 – 8/7/2026" | 6 May to 8 July |
| `es_PR` | `yMd` | "06/05/2026" | "5/6/2026–7/8/2026" | 6 May to 8 July |
| `so` | `yMd` | "6/5/2026" | "05/06/2026 – 07/08/2026" | 6 May to 8 July |
| `mt` | `yMd` | "6/5/2026" | "05/06/2026 – 07/08/2026" | 6 May to 8 July |
| `ig` | `Md` | "5/6" | "6/5 – 8/7" | 6 May to 8 July |
| `scn` | `Md` | "5/6" | "6/5 – 8/7" | 6 May to 8 July |
| `en_ZA` | `Md` | "06/05" | "05/06 – 07/08" | 6 May to 8 July |
| `zh_Hans_HK` | `Md` | "5/6" | "6/5 – 8/7" | 6 May to 8 July |

The last column reads the range in the order of the date beside it.

## Data

In CLDR 49.1, and at `main` 3d06507974, `common/main`, Gregorian calendar: 60 items. Line numbers are in the locale's own file unless another is named. The last column is the pattern that disagrees with the locale's standard date formats, and so the likely one to change.

| Locale | Item | Date pattern (line) | Range pattern (lines) | Likely wrong |
|---|---|---|---|---|
| `as` | `MEd` | `MM-dd, E` (root) | `E, dd-MM – E, dd-MM` (1930) | date |
| `brx` | `Md` | `M/d` (1749) | `d/M – d/M` (1870 to 1871) | date |
| `brx` | `MEd` | `E, M/d` (1750) | `d/M, E –d/M, E`, `d/M, E – d/M, E` (1874 to 1875) | date |
| `brx` | `yMEd` | `E, M/d/y` (1762) | `d/M/y, E – d/M/y, E` (1901 to 1903) | date |
| `doi` | `Md` | `d/M` (534) | `M/d – M/d` (654 to 655) | range |
| `doi` | `MEd` | `E, d/M` (535) | `E, M/d – E, M/d` (658 to 659) | range |
| `doi` | `yMd` | `d/M/y` (545) | `M/d/y – M/d/y` (680 to 682) | range |
| `doi` | `yMEd` | `E, d/M/y` (546) | `E, M/d/y – E, M/d/y` (685 to 687) | range |
| `en_ZA` | `Md` | `MM/dd` (160) | `dd/MM – dd/MM` (`en_001.xml` 523 to 524) | range |
| `en_ZA` | `MEd` | `E, MM/dd` (161) | `E dd/MM – E dd/MM` (`en_001.xml` 527 to 528) | range |
| `es_PA` | `Md` | `MM/dd` (180) | `d/M–d/M` (`es_419.xml` 2209 to 2210) | range |
| `es_PA` | `MEd` | `E, MM/dd` (181) | `E, d/M–E, d/M` (`es_419.xml` 2213 to 2214) | range |
| `es_PA` | `yMd` | `MM/dd/y` (183) | `d/M/y–d/M/y` (`es_419.xml` 2243 to 2245) | range |
| `es_PA` | `yMEd` | `E MM/dd/y` (184) | `E, d/M/y–E, d/M/y` (`es_419.xml` 2248 to 2250) | range |
| `es_PR` | `Md` | `MM/dd` (158) | `d/M–d/M` (`es_419.xml` 2209 to 2210) | range |
| `es_PR` | `MEd` | `E, MM/dd` (159) | `E, d/M–E, d/M` (`es_419.xml` 2213 to 2214) | range |
| `es_PR` | `yMd` | `MM/dd/y` (161) | `d/M/y–d/M/y` (`es_419.xml` 2243 to 2245) | range |
| `es_PR` | `yMEd` | `E MM/dd/y` (162) | `E, d/M/y–E, d/M/y` (`es_419.xml` 2248 to 2250) | range |
| `ha` | `MEd` | `E, M/d` (1802) | `E, dd/M – E, dd/M` (1930) | date |
| `haw` | `Md` | `d/M` (463) | `MM-dd – MM-dd` (530 to 531) | range |
| `haw` | `MEd` | `E, d/M` (464) | `MM-dd, E – MM-dd, E` (534 to 535) | range |
| `ia` | `Md` | `dd-MM` (1674) | `MM-dd – MM-dd` (1794 to 1795) | range |
| `ia` | `MEd` | `E dd-MM` (1675) | `E MM-dd – E MM-dd` (1798 to 1799) | range |
| `ig` | `Md` | `d/M` (2010) | `M/d – M/d` (2133 to 2134) | range |
| `ig` | `MEd` | `E, d/M` (2011) | `E, M/d – E, M/d` (2137) | range |
| `kk_Arab` | `Md` | `d-M` (2401) | `M-d – M-d` (2524 to 2525) | range |
| `kk_Arab` | `MEd` | `d-M، E` (2402) | `M-d، E – M-d، E` (2528 to 2529) | range |
| `kk_Arab` | `yMd` | `y-d-M` (2413) | `y-M-d – y-M-d` (2554 to 2556) | date |
| `kk_Arab` | `yMEd` | `y-d-M، E` (2414) | `y-M-d، E – y-M-d، E` (2559 to 2561) | date |
| `kn` | `Md` | `d/M` (2328) | `M/d – M/d` (2455 to 2456) | range |
| `kn` | `MEd` | `d/M, E` (2329) | `E, M/d – E, M/d` (2459 to 2460) | range |
| `kn` | `yMd` | `d/M/y` (2341) | `M/d/y – M/d/y` (2485 to 2487) | range |
| `kn` | `yMEd` | `E, M/d/y` (2342) | `d/M/y,E – d/M/y,E,` (2490) | date |
| `ksh` | `Md` | `MM-dd` (root) | `dd. – dd. MM.` (1235) | date |
| `mg` | `Md` | `d/M` (701) | `MM-dd – MM-dd` (782 to 783) | range |
| `mg` | `MEd` | `E d/M` (702) | `MM-dd, E – MM-dd, E` (786 to 787) | range |
| `mt` | `Md` | `MM-dd` (root) | `dd/MM – dd/MM` (1513 to 1514) | date |
| `mt` | `MEd` | `E, M-d` (1434) | `E, dd/MM – E, dd/MM` (1517 to 1518) | date |
| `mt` | `yMd` | `M/d/y` (1447) | `dd/MM/y – dd/MM/y` (1539 to 1541) | date |
| `om` | `yMd` | `d/M/y` (1234) | `M/d/y – M/d/y` (1371 to 1372) | date |
| `pcm` | `MEd` | `E, M/d` (1782) | `E, dd/MM – E, dd/MM`, `E, dd-MM – E, dd/MM` (1910 to 1911) | date |
| `scn` | `Md` | `d/M` (1384) | `M/d – M/d` (1502 to 1503) | range |
| `scn` | `MEd` | `E d/M` (1385) | `E M/d – E M/d` (1506 to 1507) | range |
| `so` | `Md` | `M/d` (3788) | `dd/MM – dd/MM` (3913 to 3914) | date |
| `so` | `MEd` | `E, M/d` (3789) | `E, dd/MM – E, dd/MM` (3917 to 3918) | date |
| `so` | `yMd` | `M/d/y` (3800) | `dd/MM/y – dd/MM/y` (3943 to 3945) | date |
| `so` | `yMEd` | `E, M/d/y` (3801) | `E, dd/MM/y – E, dd/MM/y` (3948 to 3950) | date |
| `tg` | `Md` | `dd-MM` (1391) | `M/d – M/d` (1509 to 1510) | range |
| `tg` | `MEd` | `E, dd-MM` (1392) | `E, M/d – E, M/d` (1513 to 1514) | range |
| `tg` | `yMd` | `d.M.y` (1401) | `M/d/y – M/d/y` (1535 to 1537) | range |
| `tg` | `yMEd` | `E, d/M/y` (1402) | `E, M/d/y – E, M/d/y` (1540 to 1542) | range |
| `ti` | `yMd` | `M/d/y` (1937) | `d/M/y – d/M/y` (2081 to 2083) | range |
| `ug` | `Md` | `d-M` (1735) | `M/d – M/d` (1806 to 1807) | range |
| `ug` | `MEd` | `d-M، E` (1736) | `E، M/d – E، M/d` (1810 to 1811) | range |
| `yi` | `Md` | `MM-dd` (root) | `dd/MM – dd/MM` (912 to 913) | date |
| `yue` | `MEd` | `M/d（E）` (3173) | `d/M (E) 至 d/M (E)` (3301 to 3302) | range |
| `zh_Hans_HK` | `Md` | `d/M` (151) | `M/d – M/d` (`zh.xml` 3811 to 3812) | range |
| `zh_Hans_HK` | `MEd` | `E, d/M` (152) | `M/dE至M/dE` (`zh.xml` 3815 to 3816) | range |
| `zh_Hans_MO` | `Md` | `d/M` (143) | `M-d至M-d` (163 to 164) | range |
| `zh_Hans_MO` | `MEd` | `E, d/M` (144) | `M-dE至M-dE` (167 to 168) | range |

The regional locales that inherit from these are the same, 59 locales in all in ICU.

## Three causes

* **The locale's own two patterns disagree** — most of the table. `kn`, `ig`, `tg`, `doi` and `scn` have English's `M/d` in the range and their own `d/M` in the date.

* **The locale changed its dates and inherits its ranges** — `en_ZA`, `es_PA`, `es_PR` and `zh_Hans_HK`. `en_ZA` and `es_PR` have range patterns in the right order, but at `draft="unconfirmed"`, so ICU does not have them (`en_ZA.xml` 174 to 181, `es_PR.xml` 184 to 212).

* **One pattern of an item was changed and the rest were not** — `om`'s `yMd` range is `d/M/y` for a difference of the day and `M/d/y` for the month and the year.

## Suggested fix

* **The tool** — turn `DateOrder` on again (CLDR-18944), as an error where a numeric day and month change places between an `availableFormats` item and the `intervalFormatItem` of the same skeleton.

* **The data** — for each row, the date pattern on both sides of the range, in the order of the locale's standard dates. For `en_ZA` and `es_PR`, confirm the unconfirmed patterns.

If the order of `en_ZA` or `es_PA`'s dates is itself changed ([CLDR-17796](https://unicode-org.atlassian.net/browse/CLDR-17796), [CLDR-17928](https://unicode-org.atlassian.net/browse/CLDR-17928)), their inherited ranges are right as they are.

## Related

* **[CLDR-19944](https://unicode-org.atlassian.net/browse/CLDR-19944)** — ranges inherited from root. A hundred more locales in ICU, `ln`, `mi`, `wo` and `yo` among them, have the same fault for that reason alone: a day-first date of their own beside root's "06-05 – 08-07". They are not in the table.

* **[CLDR-19846](https://unicode-org.atlassian.net/browse/CLDR-19846)** — the consistency check of interval and available formats, whose remaining work is field widths. This report is about field order.

* **[CLDR-19993](https://unicode-org.atlassian.net/browse/CLDR-19993)** — `en_CA`, whose ranges are month-first beside year-first dates.
