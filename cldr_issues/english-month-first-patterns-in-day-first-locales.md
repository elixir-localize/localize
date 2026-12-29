# English month-first patterns (M/d) in 37 day-first locales

**Status:** filed as [CLDR-19997](https://unicode-org.atlassian.net/browse/CLDR-19997), 2026-12-30

Thirty-seven locales write their numeric dates day first and have the same English month-first patterns for a date without a year or with a weekday: `Md` is `M/d`, `MEd` is `E, M/d` and `yMEd` is `E, M/d/y`. So in Bemba 5 June 2026 is "05/06/2026", and the same day without its year is "6/5", which a reader of the first takes for 6 May. Whenever the day is 12 or less nothing in the text shows it.

Most are languages of East Africa: Kikuyu, Ganda, Luo, Maasai, Meru, Kalenjin and Luyia among them. Swahili, and English in Kenya, Tanzania and Uganda, are day first in all of these patterns.

## What goes wrong

5 June 2026, a Friday, from ICU4C 79.1:

| Locale | Short date | `Md` | `yMEd` |
|---|---|---|---|
| `bem` | "05/06/2026" | "6/5" | "Palichisano, 6/5/2026" |
| `ki` | "05/06/2026" | "6/5" | "WETO, 6/5/2026" |
| `lg` | "05/06/2026" | "6/5" | "Lw5, 6/5/2026" |
| `luo` | "05/06/2026" | "6/5" | "TAB, 6/5/2026" |
| `mas` | "05/06/2026" | "6/5" | "Iju, 6/5/2026" |
| `nd` | "05/06/2026" | "6/5" | "Sih, 6/5/2026" |
| `ak` | "5/6/26" | "6/5" | "Fia, 6/5/2026" |

Adding the weekday is enough to exchange the day and the month. In `bem` the `yMd` skeleton gives "5/6/2026" and `yMEd` gives "Palichisano, 6/5/2026".

With their regional locales, 80 locales in ICU have this fault.

## Data

At `main` 10396d06ba, `common/main`, Gregorian calendar. The numbers are the lines of each pattern in the locale's own file. Every pattern in a column is the same: `Md` is `M/d`, `MEd` is `E, M/d`, `yMEd` is `E, M/d/y`, `MMMEd` is `E, MMM d` and `yMMMEd` is `E, MMM d, y`.

The last two spell the month out, so they are not misread, but they are English's too: 36 of the 37 long dates are day first, and `so`'s is the exception.

| Locale | Short date (line) | `Md` | `MEd` | `yMEd` | `MMMEd` | `yMMMEd` |
|---|---|---|---|---|---|---|
| `ak` | `d/M/yy` (1414) | 1532 | 1533 | 1545 | 1536 | 1548 |
| `asa` | `dd/MM/y` (494) | 532 | 533 | 543 | 536 | 546 |
| `bem` | `dd/MM/y` (238) | 276 | 277 | 287 | 280 | 290 |
| `bez` | `dd/MM/y` (496) | 534 | 535 | 545 | 538 | 548 |
| `brx` | `dd-MM-y` (1652) | 1749 | 1750 | 1762 | 1753 | 1765 |
| `cgg` | `dd/MM/y` (481) | 519 | 520 | 530 | 523 | 533 |
| `dav` | `dd/MM/y` (496) | 534 | 535 | 545 | 538 | 548 |
| `ebu` | `dd/MM/y` (495) | 533 | 534 | 544 | 537 | 547 |
| `guz` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `ha` | `d/M/yy` (1683) | 1801 | 1802 | 1814 | 1805 | inherited |
| `ha_NE` | `d/M/yy` (1684) | 1802 | 1803 | 1815 | 1806 | inherited |
| `jmc` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `kam` | `dd/MM/y` (493) | 531 | 532 | 541 | 535 | 543 |
| `kde` | `dd/MM/y` (493) | 531 | 532 | 541 | 535 | 543 |
| `ki` | `dd/MM/y` (607) | 648 | 649 | 659 | 652 | 662 |
| `kln` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `ksb` | `dd/MM/y` (493) | 531 | 532 | 541 | 535 | 543 |
| `lag` | `dd/MM/y` (493) | 531 | 532 | 541 | 535 | 543 |
| `lg` | `dd/MM/y` (482) | 520 | 521 | 530 | 524 | 532 |
| `luo` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `luy` | `dd/MM/y` (496) | 534 | 535 | 544 | 538 | 546 |
| `mas` | `dd/MM/y` (481) | 519 | 520 | 529 | 523 | 531 |
| `mer` | `dd/MM/y` (487) | 525 | 526 | 535 | 529 | 537 |
| `naq` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `nd` | `dd/MM/y` (482) | 520 | 521 | 530 | 524 | 532 |
| `nyn` | `dd/MM/y` (481) | 519 | 520 | 529 | 523 | 531 |
| `rof` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `rwk` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `saq` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `sbp` | `dd/MM/y` (480) | 520 | 521 | 529 | 524 | 532 |
| `so` | `dd/MM/yy` (3670) | 3788 | 3789 | 3801 | 3792 | 3804 |
| `teo` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `tzm` | `dd/MM/y` (495) | 507 | 508 | 517 | 511 | 519 |
| `vai` | `dd/MM/y` (483) | 521 | 522 | 531 | 525 | 533 |
| `vai_Latn` | `dd/MM/y` (389) | 429 | 430 | 438 | 433 | 441 |
| `vun` | `dd/MM/y` (494) | 532 | 533 | 542 | 536 | 544 |
| `xog` | `dd/MM/y` (492) | 530 | 531 | 540 | 534 | 542 |

In all but `brx` the generic calendar has the same `Md` and `MEd`.

## Where they come from

They are `en.xml`'s patterns. Thirty of the 37 locales have had `M/d` since the Survey Tool data of CLDR 1.8 was merged in February 2010 (commit 3b78ecdc85), so they look like seed data that was never localized.

## Suggested fix

The locale's own order, as `sw` has it:

| Item | Now | Suggested |
|---|---|---|
| `Md` | `M/d` | `d/M` |
| `MEd` | `E, M/d` | `E, d/M` |
| `yMEd` | `E, M/d/y` | `E, d/M/y` |
| `MMMEd` | `E, MMM d` | `E, d MMM` |
| `yMMMEd` | `E, MMM d, y` | `E, d MMM y` |

`brx` writes its dates with hyphens, so `d-M` there. `sbp`, `so` and `vai_Latn` also have `M/d/y` for `yMd` (lines 528, 3800 and 437), and `ak` has `M/d – M/d` for its `Md` ranges, which should change with them. `so` needs a vetter: its long date is month first and its short date day first.

## The same fault in single patterns

These locales have one to three such patterns and not the whole set:

| Locale | Short date (line) | Pattern in the other order (line) |
|---|---|---|
| `pt` | `dd/MM/y` (2462) | `GyMEd` `E, MM/dd/y G` (2560) |
| `mgh` | `dd/MM/y` (386) | `MEd` `E, M/d` (427), `yMEd` `E, M/d/y` (435) |
| `kk` | `dd.MM.yy` (2286) | `GyMEd` `E, MM-dd-G y` (2384) |
| `ks_Deva` | `d/M/yy` (476) | `yMd` `M/d/y` (576) |
| `quc` | `d/M/yy` (194) | `yMd` `M/d/y` (210) |
| `or` | `M/d/yy` (1890) | `GyMEd` `G dd-MM-y, E` (1988) |
| `ti` | `M/d/yy` (1805) | `Md` `d/M` (1923), `MEd` `E፣ d/M` (1924), `yMEd` `E፣ d/M/y` (1938) |
| `en_AE` | `dd/MM/y` (229) | `GyMd` `M/d/y G`, `GyMEd` `E, M/d/y G`, inherited from `en` |
| `es_PA`, `es_PR` | `MM/dd/yy` (173, 151) | `GyMd` `d/M/y G`, `GyMEd` `E, d/M/y G`, inherited from `es` |

In Brazilian Portuguese 5 June 2026 is "05/06/2026 d.C." at `GyMd` and "sex., 06/05/2026 d.C." at `GyMEd`.

## Related

* **[CLDR-19995](https://unicode-org.atlassian.net/browse/CLDR-19995)** — date ranges in the opposite order to single dates. `brx`, `ha` and `so` are in both, because their ranges are day first already: the fix here is the fix there.

* **[CLDR-18944](https://unicode-org.atlassian.net/browse/CLDR-18944)** — the Survey Tool's `DateOrder` check, which looks for conflicts of this kind and is switched off.

* **[CLDR-3856](https://unicode-org.atlassian.net/browse/CLDR-3856)** — a test for one order across the standard, available and interval formats.

* **[CLDR-19980](https://unicode-org.atlassian.net/browse/CLDR-19980)** — `de_CH`'s `GyMEd`, the same fault as `pt`'s.

* **[CLDR-19944](https://unicode-org.atlassian.net/browse/CLDR-19944)** — ranges inherited from root. Most of the 37 have root's "06-05 – 08-07" for a range, which is month first as well.
