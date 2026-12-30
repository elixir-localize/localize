# Afrikaans years ending in 00 are spelled out with a stray "nul"

**Status:** filed as [CLDR-19999](https://unicode-org.atlassian.net/browse/CLDR-19999), 2026-12-31

The Afrikaans rule set for years, `%spellout-numbering-year`, spells every year from 1100 to 9900 that ends in 00 with "nul" (zero) after it: 1100 is "elf honderd nul", as if it were "eleven hundred zero" in English. The Dutch rule set for years has "elfhonderd".

All references are to CLDR `main` at `10396d06bab94d47ec94e06c95cc5d8f7d38ec24` (2026-12-28).

## The data

`common/rbnf/af.xml`, lines 16 to 24:

```
%%2d-year:
0: honderd[ >%spellout-numbering>];
1: nul =%spellout-numbering=;
10: =%spellout-numbering=;
%spellout-numbering-year:
...
1100/100: << >%%2d-year>;
```

| Year | `common/testData/rbnf` | Line |
|---|---|---|
| 1100 | "elf honderd nul" | `af.ssv` 177 |
| 2000 | "twintig honderd nul" | `af.ssv` 180 |
| 1100 | "elfhonderd" | `nl.ssv` 220 |

The first rule of `%%2d-year` is only ever used for 0, since the next one begins at 1. Its brackets hold the "nul", and mark it as text to leave out when nothing remains to be spelled, which is always the case here.

## Suggested fix to the data

```
0: honderd;
```

With that rule ICU4C 79.1 spells 1100 "elf honderd" and 2000 "twintig honderd", and leaves years that do not end in 00 as they are: 1101 is "elf nul een" either way.

## A gap in the specification

The "nul" is there because TR35 does not say what brackets do in a rule whose base value is 0, and ICU does something its text does not suggest. `docs/ldml/tr35-numbers.md` has two sentences that bear on it:

* **Line 1839**, for brackets in a normal rule: "When the number is an even multiple of the rule's divisor, and no | symbol is used, omit the text."

* **Line 1763**, for the divisor: "The rule's divisor is the highest power of 10 less than or equal to the base value." No power of 10 is less than or equal to 0, so a rule whose base value is 0 has no divisor by this sentence.

ICU4C takes 1 as the divisor (`NFRule::expectedExponent`). Every whole number is a multiple of 1, so by line 1839 the text would never be written. ICU writes it always, because it tests the rule's base value and not the number: `NFRule::makeRules` makes the form without the text only for a base value greater than 0. In ICU4C 79.1:

| Rule | Numbers | ICU | By line 1839, with a divisor of 1 |
|---|---|---|---|
| `0: zero[ opt];` | 0, 1, 5, 10, 20 | "zero opt" | "zero" |
| `0: [A\|B]=0=;` | 0, 1, 5, 10, 20 | "A0", "A1", "A5", "A10", "A20" | "B0", "B1", "B5", "B10", "B20" |

Whichever is meant, brackets in such a rule are either always written or never, so they serve no purpose. TR35 could say that the divisor of a rule whose base value is 0 is 1, and either that its bracketed text is therefore omitted, or that brackets are not to be used there.

One other rule in `common/rbnf` has them: `ga.xml` line 68, `%%is-number-attributive`, `0: [ | is ]=%%spellout-cardinal-attributive=;`. By ICU it always writes " ", and by line 1839 always " is ". No public rule set of `ga` reaches it today, but its author evidently expected the two forms to be chosen between, so it needs a look as well.
