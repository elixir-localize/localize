# Luxembourgish years ending in 00 are not spelled like the years around them

Luxembourgish spells the year 1901 in hundreds, as "nineteen hundred one", but the year 1900 as "thousand nine hundred". The same happens for every year ending in 00 from 1100 to 9900, except the thousands.

All references are to CLDR `main` at `10396d06bab94d47ec94e06c95cc5d8f7d38ec24` (2026-12-28).

## The results

`%spellout-numbering-year` in ICU4J 79.1, with the soft hyphens left out:

| Year | Now | With the fix below |
|---|---|---|
| 1899 | "uechtzénghonnertnéngannonzeg" | The same |
| 1900 | "dausendnénghonnert" | "nonzénghonnert" |
| 1901 | "nonzénghonnerteen" | The same |
| 2100 | "zweedausendhonnert" | "eenanzwanzeghonnert" |
| 2124 | "eenanzwanzeghonnertvéieranzwanzeg" | The same |

`common/testData/rbnf/lb.ssv` has no row for any of these years ending in 00, so the test data does not show it.

## The cause

`common/rbnf/lb.xml`, lines 21 to 23:

```
0: =%spellout-cardinal-neuter=;
1010/100: <%spellout-cardinal-masculine<honnert[>%spellout-cardinal-neuter>];
2000: =%spellout-cardinal-neuter=;
```

The year 1900 selects the rule at 1010. That rule writes a remainder, 1900 has none, and 1010 is not a multiple of 100, so TR35 and ICU both go back to the rule before it. That is the rule at 0, which writes an ordinary number.

The rules at 2010, 3010 and so on up to 9010 have the same problem.

## Suggested fix

Add a rule at the first multiple of 100 after each of them, with the same text:

```
1010/100: <%spellout-cardinal-masculine<honnert[>%spellout-cardinal-neuter>];
1100/100: <%spellout-cardinal-masculine<honnert[>%spellout-cardinal-neuter>];
2000: =%spellout-cardinal-neuter=;
```

and likewise at 2100, 3100 and so on up to 9100. English has this pair of rules, at 1010 and 1100 (`common/rbnf/en.xml`, lines 24 and 25).

With the nine rules added, ICU4J changes the 81 years ending in 00 and nothing else, in any Luxembourgish rule set, for the numbers from 0 to 12,000.

The rules were proposed with both lines in [CLDR-10800](https://unicode-org.atlassian.net/browse/CLDR-10800), in the comment of 2017-12-19. The line at 1100 was lost when they were reworked two days later.
