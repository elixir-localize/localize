# A name written only in Han characters derives a name locale whose data is root

**Component:** specification (TR35 Part 8, Person Names, "Derive the name locale"), with TR35 Part 1, Locale Inheritance.

## Summary

TR35 Person Names builds the name locale by putting the name script into the name's locale: a Japanese name written in kanji has the name script `Hani` and the name locale `ja_Hani`, and a Han-only name with no locale has `zh_Hani`, from the likely subtags `und_Hani` ⇒ `zh_Hani_CN`. TR35's `parentLocale localeRules="nonlikelyScript"` makes root the parent of every `lang_script` whose script is not the likely script for `lang`. `Hani` is not the likely script for `zh` (`Hans`), `ja` (`Jpan`) or `ko` (`Kore`), so these name locales have root's data, and a Chinese or Japanese name is formatted given-name first with root's patterns.

## Details

Checked at `release-49`.

"Derive the name locale" in `tr35-personNames.md`:

* The **name script** is the Script property of the first character of the surname, then the given name, that is not Common, Inherited or Unknown. For 宮崎 駿 it is `Hani`, since the Script property has no `Jpan`.

* The **name locale** is the name's locale "formed from it by replacing its script by the name script", or else the name base language plus the name script: `ja_Hani`, or `zh_Hani` with no locale.

`common/supplemental/supplementalData.xml` has `<parentLocale parent="root" localeRules="nonlikelyScript" …>`, which TR35 Locale Inheritance applies to "**all locales** of the form `lang_script`, wherever the `script` is **not** the likely script for `lang`". `likelySubtags.xml` gives `ja` ⇒ `ja_Jpan_JP`, `ko` ⇒ `ko_Kore_KR` and `zh` ⇒ `zh_Hans_CN`, so `ja_Hani`, `ko_Hani` and `zh_Hani` all inherit from root.

"Switch the formatting locale if necessary" then asks whether the name locale has name formatting data. For `ja_Hani` it has none, since `nameOrderLocales` inherits from root, so the formatting locale becomes the maximal likely locale for `und_Hani` plus the name locale's region: `zh_Hani_CN`, or `ja_Hani_JP`, again with root's data.

The same section has the idea that would answer this: "A few script values represent a set of scripts, such as Jpan = {Hani, Kana, Hira}. Two script codes are said to _match_ when they are either identical, or one represents a set which contains the other". It is used only to compare the name script with the formatting script, never when the name locale is made.

The rationale of `nonlikelyScript` is that "a mixture of child and parent textual data is a mishmash of different scripts". Han text under `ja` (`Jpan`), `ko` (`Kore`) or `zh` (`Hans`, `Hant`) mixes nothing, since each of those scripts contains `Hani`.

## Proposed fix

In "Derive the name locale", when the name script _matches_ the likely script of the name base language (as "match" is defined below it), keep the likely script rather than the name script:

> 1. If the PersonName object can provide a name locale, return a locale formed from it by replacing its script by the name script, unless the name script matches the likely script of the name locale's language, in which case return the name locale with that likely script.

So 宮崎 駿 with the locale `ja` has the name locale `ja_Jpan`, and a Han-only name with no locale has `zh_Hans`. Alternatively, `nonlikelyScript` could exclude a script that the likely script contains.

## Localize

Localize resolves `ja-Hani-JP` and `zh-Hani-CN` to root, as TR35 Locale Inheritance says. `localize_person_names` 1.3.0 applies the match rule above when it derives the name locale.
