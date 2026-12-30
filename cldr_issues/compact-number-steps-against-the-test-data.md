# Compact number steps in TR35 give "1000K" for 999999.9, where the test data has "1M"

**Status:** filed as [CLDR-20000](https://unicode-org.atlassian.net/browse/CLDR-20000), 2026-12-31

Followed as they are written, TR35's steps for compact numbers format 999999.9 in English as "1000K". CLDR's own test data has "1M", as do ICU and ECMA-402. There are three such differences: when the pattern is chosen, how the number is rounded, and when it is grouped. In each of them ICU and ECMA-402 agree with the test data, so it seems to be the text that needs to change.

All references are to CLDR `main` at `10396d06bab94d47ec94e06c95cc5d8f7d38ec24` (2026-12-28).

## The results

The test data is `common/testData/decimal/decimals_extended_numbers.tsv`, with the `short` format length.

| Locale | Input | Line | Test data | By the text of TR35 | Difference |
|---|---|---|---|---|---|
| `en` | 999999.9 | 4039 | "1M" | "1000K" | 1 |
| `en` | 999.9 | 4028 | "1K" | "1,000" | 1 |
| `de` | 999999.9 | 2639 | "1 Mio." | "1.000.000" | 1 |
| `en` | 1.5 | 4016 | "1.5" | "2" | 2 |
| `de` | 1234.56 | 2630 | "1235" | "1.200" or "1.230" | 2 and 3 |
| `de` | 5000 | 2632 | "5000" | "5.000" | 3 |

Currencies are the same: `common/testData/currency/currencies_symbol_extended_numbers.tsv` has "$1M" for 999999.9 USD in `en` (line 399) and "$1.5" for 1.5 USD (line 376).

## 1. The pattern is chosen before the number is rounded

Step 1 (`docs/ldml/tr35-numbers.md`, line 477):

> Let P be the pattern element with greatest type less than or equal to N, and any count value.

For 999999.9 that is the type 100000, "000K". Step 7 divides by 1000, and step 10 rounds 999.9999 to 1000, which gives "1000K". No step goes back to choose the pattern for 1000000. The test data has the pattern of the rounded number.

## 2. The rounding of a number whose pattern is "0"

Line 512:

> However, for the “0” case by default the significant digits are adjusted for consistency, typically to 2 or 3 digits, and the maximum fractional digits are set to 0 (for both currencies and plain decimal). Thus the output would be $12, not $12.01.

With no fractional digits 1.5 is "2", and with 2 or 3 significant digits 1234.56 is 1200 or 1230. The test data has "1.5" and "1235": the number is rounded to an integer, or to 2 significant digits where that keeps more of it. That still gives $12 for $12.01. It is the documented default of both implementations, for every compact number and not only for the "0" case:

* **ICU** — "rounded off to the closest integer after scaling the number […], but with a digit shown after the decimal separator if there is only one digit before" it (`Notation.compactShort`), equivalent to `Precision.integer().withMinDigits(2)`.

* **ECMA-402** — at most 0 fraction digits or at most 2 significant digits, whichever is more precise ([SetNumberFormatDigitOptions](https://tc39.es/ecma402/#sec-setnumberformatdigitoptions)).

## 3. The grouping of a number whose pattern is "0"

Line 512 also gives such a number "the normal formatting for the locale (such as the grouping separators)". German has the pattern "0" for 1000 and a `minimumGroupingDigits` of 1, so 5000 would be "5.000". The test data has "5000", and "15.000" for 15000 (line 2634): there is a separator only where at least two digits come before it. The four-digit results of `de`, `de_CH`, `eu`, `gl`, `ja`, `zh` and `zh_Hant` in the test data are all written so.

This too is the default of both implementations: `UNUM_GROUPING_MIN2` in ICU, and `"min2"` in ECMA-402 where the notation is `"compact"`.

## Suggested fix

* **Step 1** — add: "If rounding N according to the numeric precision settings gives a number that reaches the next type, let P be the pattern element for the rounded number instead."

* **Line 512** — replace the sentences on the digits with: "By default a compact number is rounded, after the division of step 7 if there is one, to an integer, or to 2 significant digits if that keeps more digits. Thus the output would be $12, not $12.01, but $1.5 for 1.5. By default a grouping separator is used only where at least 2 digits come before it, whatever the locale's `minimumGroupingDigits`: 5000 but 15.000 in German."

If the present text is what is meant, then the test data needs to change, and ICU with it.

One slip in the same steps: in step 10, 123.456 with one fraction digit is "$CA 123.5K", not "$CA 123.4K" (line 505).

## Related tickets

* **[CLDR-19925](https://unicode-org.atlassian.net/browse/CLDR-19925)** — the test data for currencies. Its draft pull request [6341](https://github.com/unicode-org/cldr/pull/6341) meets differences 2 and 3, and leaves those amounts out as "waiting" (S2.5b, S2.5d and S2.5e, the last as "Spec unclear: 2 or 3 digits"). A decision here would settle them.

* **[CLDR-19633](https://unicode-org.atlassian.net/browse/CLDR-19633)** — adds a paragraph after line 512, on which currency patterns are "0". It does not touch the questions here.
