# Collation context before

**Status:** implemented (v1.12.0), 2026-11-29

TR35 Collation, *Context-Sensitive Mappings* and *Context Before*: a relation `p|x` maps `x` to its tailored position only where `x` follows `p` in text already consumed. The mapping of `p` is unchanged, and the prefix matches characters a contraction consumed. Matching takes the longest prefix first; where a prefix matches but none of its strings does, it falls back to the next-longest prefix and finally to the mappings with no prefix. Prefixes are matched before contractions (`ぐ|ゞ`), and prefix matching is contiguous.

Localize supported none of it. The tailoring parser read `ぁ|ー` as a three-character contraction that no text contains, so `ja`'s 121 rule lines with prefixes (the length mark ー after each vowel and the iteration marks ゝゞヽヾ, 633 relations once starred ones are expanded) changed nothing. `ja` is the only CLDR 49 tailoring with prefixes. The root's four prefix mappings, `L|·` and `l|·` for the middle dot and the Greek ano teleia, were parsed from `FractionalUCA.txt` into the contractions `L·` and `l·`, which give the same elements except where a tailoring has a mapping of its own beginning with `l`: after a tailored `ll` (`cy`, `sq`, traditional Spanish) the dot kept its primary weight.

## Design

* **Parsing.** `Localize.Collation.Tailoring.Rules` already reads `p|x` as `{:prefix, prefix, level, string, extension}`, the prefix and string in NFD as the engine reads text: `ゞ` is `ゝ` with U+3099, and a prefix such as `が` decomposes too. A prefix may stand beside an extension string (`p|x/e`).

* **Applying a rule.** A prefix relation is placed as any relation is, and the next relation is placed after it; its elements go to a contexts table rather than the overlay, as `%{first codepoint of the string => [{prefix, string, elements}]}`, longest prefix first, then longest string.

* **Carrying it.** The tailoring cache holds the contexts table beside the contraction index, and `Localize.Collation.Options` gains a `:contexts` field filled as `:contractions` is.

* **Producing elements.** Element production carries the codepoints already consumed, bounded by the longest prefix. Before contraction matching, the first context entry whose prefix ends the history and whose string starts the remaining text wins; otherwise matching is as before. The numeric path does the same.

* **The oracle** is ICU 79, through a C++ harness: the NIF never runs a tailored collation, so it cannot check one.

## The quaternary operator, found on the way

`ja` also uses `<<<<` in 116 places, and `parse_operator/1` does not know it. `&ゝ<<<<ヽ` is read as the operator `<<<` and the relation string `<ヽ`, a contraction no text contains, so every quaternary relation is dropped, and `&あ<<<<ア=ｱ` makes ｱ a tertiary variant of あ while ア keeps the root's tertiary difference. ICU 79 orders あ and ア, ゝ and ヽ, かー and カー equal at `ja`'s own `[strength 3]` and apart at strength 4, under both alternate settings; Localize orders あ before ア at strength 3.

TR35 *Orderings*: `<<<<` makes a string sort after its position "as a quaternary difference", and incrementing a weight resets the lower levels to common. So a quaternary relation takes its position's elements and raises the quaternary weight of the last, and a relation at a higher level resets it to common.

* **Elements.** A collation element stays `{primary, secondary, tertiary, variable}`, whose quaternary weight is common, and a tailored one may be `{primary, secondary, tertiary, variable, quaternary}`, where `quaternary` counts the steps above common. `Element.quaternary/1` reads either. Only tailorings make the five-element form, so the root table and its file do not change.

* **Sort keys.** The quaternary level is written at strength `:quaternary` and `:identical` under either alternate setting (today only under `:shifted`). A non-variable element with a primary weight, or with a tailored quaternary weight, writes `0xFF00` plus its steps; a variable element under `:shifted` writes its primary, as now; other elements write nothing. `0xFF00` replaces `0xFFFF` as the common weight so that tailored weights fit above it in 16 bits; every variable primary is far below it, so the order of untailored strings is unchanged.

* **The oracle** is ICU 79, through a C++ harness for the expected values and the NIF for a parity sweep.

## Tasks

* [x] **Quaternary relations and the rule tokenizer** — `Localize.Collation.Tailoring.Rules` reads TR35's rule syntax (quoting, starred ranges, `=*`, `<<<<`, prefixes and extensions), the data pipeline undoes every ICU escape, tailored elements carry quaternary steps, and the quaternary level is written under both alternate settings. Against ICU 79 every tailoring agrees as well or better, `ja` from 849 differing adjacent pairs of 1099 to 56, all of them prefixes; `ur` reads 60 rules it dropped, which meet the weight collisions in `TODO.md`. 2026-11-29.

* [x] **Tailoring prefixes** — prefix relations go to a contexts table cached with the tailoring and carried in `Options`' `:contexts`; element production, the numeric path included, keeps the consumed code points (combining marks a discontiguous match took among them) and matches the longest prefix first, before contractions. A sweep of every kana alone and before each length mark, iteration mark and vowel (2551 adjacent pairs) against ICU 79 went from 331, 627, 2085 and 1127 differing pairs at strengths 1 to 4 to 0, 0, 24 and 24; the 24 are the tertiary collision in `TODO.md` (`&[before 3]か<<<か|ゝ` lands on か's own weight). The rule-string sweep's 56 `ja` differences are gone, and no other tailoring changed. 2026-11-29.

* [x] **Root prefixes** — the parser returns the four mappings apart, `collation_table.etf` carries them as a contexts table (identical apart from that table, the four contractions it replaces, and the fast Latin entries of `L`, `l` and `·`), a tailoring's contexts include them, and element production reads them once per string, the fast Latin path keeping the last code point. A tailoring reads relation strings such as `ca`'s `L·L` through them too. A middle-dot sweep (478 adjacent pairs, 14 locale settings, strengths 1 to 4) against ICU 79 went from 2 to 4 differing pairs in `cy`, `sq` and `es-u-co-trad` to 0; the rule-string and kana sweeps are unchanged. Root sort keys are unchanged. 2026-11-29.
