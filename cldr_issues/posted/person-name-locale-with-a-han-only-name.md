# Chinese, Japanese and Korean names with no locale are formatted given name first, by TR35's steps

**Status:** filed as [CLDR-20001](https://unicode-org.atlassian.net/browse/CLDR-20001), 2026-12-31

A person name does not have to say what locale it is in. When it doesn't, TR35 works the locale out from the script of the name. For Chinese, Japanese and Korean names the steps arrive at a locale that has no data, so the name is written in the wrong order, even by a formatter for its own language.

ICU4J gets these names right, because it corrects the script first. TR35 does not mention that correction.

All references are to CLDR `main` at `10396d06bab94d47ec94e06c95cc5d8f7d38ec24` (2026-12-28).

## The results

Format: medium, referring, formal. None of the names has a locale.

| Formatter | Surname | Given name | By TR35's steps | ICU4J 79.1 |
|---|---|---|---|---|
| `zh` | 张 | 安怡 | 安怡张 | 张安怡 |
| `ja` | 宮崎 | 駿 | 駿宮崎 | 宮崎駿 |
| `ja` | いとう | あさこ | あさこいとう | いとうあさこ |
| `ko` | 강 | 유미 | 유미강 | 강유미 |

The surname should come first in all four.

## Why it happens

Take 宮崎 駿 in the `ja` formatter. The steps are in `docs/ldml/tr35-personNames.md`, "Derive the name locale" (line 561) and "Derive the name order" (line 602).

1. The name script is `Hani`, the script of the first character.

2. The name ordering locale is the maximal likely locale for `und_Hani`, which is `zh_Hani_CN`.

3. The name order is found by looking up that locale and its parents in `nameOrderLocales`. The parent of `zh_Hani` is root, not `zh`, because `Hani` is not the likely script of `zh` (the `nonlikelyScript` rule, `docs/ldml/tr35.md` line 2142). The locales tried are `zh_Hani_CN`, `zh_Hani` and root.

4. `ja.xml` lists `zh` as surname first, but `zh` is never tried. Root is looked up as `und`, which is listed as given name first.

The same happens with `ja_Hira`, `ja_Kana` and `ko_Hang`. These are scripts of characters. CLDR's locales use scripts of writing systems: `Hans`, `Hant`, `Jpan` and `Kore`.

## Names that do have a locale

With the locale `ja`, 宮崎 駿 gets the name locale `ja_Hani`, which inherits from root too. An English formatter, which switches to the name's locale because the name is not in Latin script, then uses root's patterns and writes "宮崎 駿" with a space. ICU4J writes "宮崎駿".

## What ICU4J does

`PersonNameFormatterImpl` changes the script to the locale's default one, such as `Hani` to `Jpan` for `ja`, before it looks for data. It does so in `newLocaleWithScript`, and again in `nameIsGnFirst`, where the comment calls it "a hack".

## Suggested fix

Put that correction in "Derive the name locale":

* **Name locale** — add a step 3: "If the name script matches the script of the maximal likely locale for the PersonName object's own locale, or for the name base language if it has none, use that script instead of the name script." So a name in `Hani` has the name locale `ja_Jpan` where its own locale is `ja`, `zh_Hant_TW` where it is `zh_TW`, and `zh_Hans` where it has none.

* **Name ordering locale** — change step 2 to: "Otherwise, return the maximal likely locale for the name locale." For 宮崎 駿 that is `zh_Hans_CN`, whose parents are `zh_Hans` and `zh`.

* **Matching scripts** — the text gives only `Jpan` = {`Hani`, `Kana`, `Hira`} as an example. List the others as well: `Kore` = {`Hang`, `Hani`}, `Hans` = {`Hani`} and `Hant` = {`Hani`}.

The test data in `common/testData/personNameTest` does not show the problem, since every one of its names has a locale. A name with no locale in each of `zh`, `ja` and `ko` would cover it.

## Related tickets

* **[CLDR-16623](https://unicode-org.atlassian.net/browse/CLDR-16623)** — revised these steps, for CLDR 43.1. ICU's side of it was [ICU-22379](https://unicode-org.atlassian.net/browse/ICU-22379).

* **[CLDR-17032](https://unicode-org.atlassian.net/browse/CLDR-17032)** — open, on more test data for person names.
