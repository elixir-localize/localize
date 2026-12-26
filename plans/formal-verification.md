# Formal verification with Lynx

**Status:** implemented (v1.15.0), 2026-12-24

This plan looks at where formal verification with José Valim's Lynx would pay off in Localize, read against TR35. It ranks the candidates by how much of Localize rests on them, then picks two. The first is locale identity: likely subtags and locale inheritance. Every locale passed to the public API is resolved through it. The second is plural operands and rule selection. Every plural choice, in numbers, units, currencies and MF2, rests on it. While surveying the second, I found three defects in the plural operands, two of which change a category through the public API. They are listed under pick 2 and were fixed in 1.14.2, together with the float reading below.

## What Lynx is

Lynx is a library for proving properties of Erlang and Elixir programs in Lean 4. Version 0.3.1 is on hex (published 2026-12-13), and the repository is [josevalim/lynx](https://github.com/josevalim/lynx), read here at commit `668f2343`. The files read were `README.md`, the `Lynx` moduledoc in `lib/lynx.ex`, `CHANGELOG.md`, `Lean/modules.json`, `Lean/Lynx/Modules/Erlang/persistent_term.lean`, and the examples `examples/deps/decimal.exs`, `examples/elixir/string.exs`, `examples/elixir/calendar_iso.exs` and `examples/otp/lookup_tables/LookupTables.lean`.

* **What it checks** — the compiled code itself, not a model or a specification written beside it. Lynx translates the BEAM debug information of the functions a law reaches, with every dependency including Elixir's and Erlang's standard library, into Lean definitions (`lib/lynx.ex`, "Writing proofs"). It is neither a property tester nor an SMT backend. It is a proof system, and Lean's kernel checks every proof.

* **How a property is written** — a `law` inside a `laws` block, in a test module that `use`s `Lynx.Case`. `requires:` is an Elixir expression for the input domain, `ensures:` is an Elixir expression that must return `true`, and `proof:` is a `~LEAN` sigil. Each law becomes a theorem whose hypothesis is `requires` and whose goal is `ensures` (`README.md`, "Examples"). Each `laws` block is one ExUnit test, tagged so `mix test --only laws` runs them all.

* **Who writes what** — people write the laws, and proofs can be left to a coding agent. Lynx rejects `sorry` and every axiom beyond Lean's standard three, so an agent cannot prove a false law (`README.md`, "Using it with coding agents").

* **Totality comes free** — a law can only be proven when the computation returns, so every `ensures:` law also proves that the function returns, without raising or looping, for every input that `requires:` admits. Exceptions are part of a function's result (`lib/lynx.ex`, "Embedding levels model").

* **Embedding levels** — a function is `pure`, `apply` (calls function values), `sequential` (uses the process dictionary, references or `self()`), or `concurrent` (processes, ETS, `:persistent_term`). A law is stated in the simplest form its level allows. Laws about sequential and concurrent code run from a fresh runtime with an empty process dictionary, and the `:persistent_term` model starts empty (`Lean/Lynx/Modules/Erlang/persistent_term.lean`).

* **Tools for existing code** — `cutoff &M.f/a` and `cutoff Module` replace functions that the inputs must never reach. `cutoff_impls Enumerable, except: [List, Map]` does the same for protocol implementations. `termination_suffix` explains termination to Lean when it cannot see it, and `chunk_clauses:` splits functions with many clauses. `options: [maxHeartbeats: …, maxRecDepth: …]` raises Lean's budgets (`lib/lynx.ex`, "Guidelines"; `CHANGELOG.md`, v0.3.0).

The limits that matter for Localize:

* **No I/O** — Lynx cannot prove anything that reads a file or a port. Localize's data comes from ETF files in `priv/` and from `:persistent_term`, so a law cannot reach Localize's tables as they are loaded today.

* **No cycles between modules** — a cycle of calls between modules fails with `cyclic module call` (`lib/lynx.ex`, "Limitations"). Recursion inside a module is fine.

* **Exported functions only** — a call by module name reaches only exported functions (`CHANGELOG.md`, v0.3.0), so a law cannot call a `defp`.

* **Not every built-in is modelled** — `Lean/modules.json` lists what is: 134 `:erlang` functions (among them `binary_to_atom/2`, `atom_to_binary/1` and integer arithmetic), nine in `:binary`, and parts of `:lists`, `:maps` and `:math`. There is nothing from `:re` or `:unicode`, ETS only for tables with the default options, and no `term_to_binary/1` or `binary_to_term/1`. A missing built-in is a translation error, not a silent gap.

* **Proofs follow the compiled code** — an Elixir, OTP or dependency upgrade can change the translated code and break a proof that held, even where the behaviour is unchanged (`lib/lynx.ex`, "Proofs and versions").

* **Early software** — 0.3.0 renamed `expects:` to `ensures:` and changed several proof-facing definitions. Its README says to expect bugs in the translation and in the runtime model. Lynx needs Elixir 1.18 or later and Lean 4.36 through Elan, while Localize's floor is Elixir 1.17.

## When a proof beats a test

Localize already runs CLDR's conformance data: `test/support/data/likely_subtags_test_data.txt` (1,877 lines), CLDR's plural rule samples, locale canonicalization and collation tests. Where the input domain is finite and small, an exhaustive ExUnit test already is a proof by enumeration, and Lynx adds nothing. The 657 CLDR locale ids, the 7,868 keys of the likely subtags table, and every pair of plural categories in `pluralRanges` are all finite and small.

Lynx earns its cost on statements about every value of an unbounded domain: every language tag a caller can write, every `Decimal`, every table that meets a stated invariant. That is where conformance samples thin out. CLDR's plural samples stop at `1c6`-sized numbers, and the likely subtags tests list known tags, not every tag.

This gives the pattern both picks use. The algorithm takes its data table as an argument. Lynx proves the algorithm correct for every table that meets an invariant, and the invariant is an ordinary Elixir predicate. An ordinary ExUnit test then runs the same predicate over the table Localize ships, which is finite. Together the two cover every input against the real data, and a CLDR update that breaks the invariant fails the test at generation time, not in a user's request.

## The candidates

| Candidate | What rests on it | TR35 precision | Defect history |
|---|---|---|---|
| Likely subtags and inheritance | Every validated locale, every chain | Exact algorithms | High: about 19 changelog fixes |
| Plural operands and rules | Numbers, units, currencies, MF2, inflection | Exact operand table | Medium, and three open defects |
| `validate_locale/1` matching | Every public call with supported locales | Data-driven distances | Medium: #71 and the ICU matcher work |
| Number patterns and rounding | All number, currency and unit formatting | Precise but very wide | Medium: Decimal 3.2, increments, carries |
| Tag parsing and canonicalization | Everything, through the parser | Exact grammar, Annex C | Low: a few edge cases, such as repeated extension keys |

`Localize.validate_locale/1` is called from 60 files under `lib/`. It reaches `Localize.LanguageTag.from_parsed/1`, which canonicalizes, maximizes and minimizes through likely subtags, then sets `resolved_locale_id` through `Localize.Locale.Inheritance.bundle_locale_id/2`. Plural rules sit one layer up. `Localize.Number.PluralRule.Cardinal.rules_locale/1` finds a locale's rules on the plurals chain of its `resolved_locale_id`, so defects in resolution showed up as wrong plural rules in `0bbf7754`, `ba2ca4ea` and `e5a5a36f`. That dependency is why resolution ranks first and plurals second.

Matching to `matched_locale_id` is a weaker candidate. TR35's language matching is a scoring algorithm over data-driven distances with a threshold, so few of its properties are both precise and useful. The ones that are, such as "a root matches only a root" (#71), are cheap regression tests. Number formatting has the widest surface and real rounding defects, but its specification is spread across TR35 and ECMA-402 option interactions. It is a good third target once the infrastructure exists, starting with rounding to an increment. Parsing is generated NimbleParsec code, the most expensive thing to translate and prove. It is already well covered by conformance data, so the language tag's syntax stays out of the first two picks while its semantics are pick 1.

Kip took matching and parsing out of consideration on 2026-12-16: matching's useful properties are regression tests, and parsing is covered by conformance data at the highest translation cost. The formatter's sign display (`sign_display_pattern/3`) is a finite table, so an exhaustive test covers it and it needs no law.

## Pick 1: locale identity — likely subtags and inheritance

### TR35 sections

* **Likely Subtags** — `tr35.md`, "Likely Subtags", around line 2521: *Add Likely Subtags* (canonicalize, the four-step lookup, the return rule that keeps non-empty source subtags), *Remove Likely Subtags* and its favor-script variant, and the stated goal that when X ⇒ Y, any X' made by filling an empty subtag of X from Y also gives X' ⇒ Y.

* **Lookup** — `tr35.md`, "Lookup" and "Bundle vs Item Lookup", around line 1876: `lang_region` aliases to `lang_script_region`, and the initial bundle drops a script that likely subtags imply.

* **Parent Locales** — `tr35.md`, "Parent Locales", around line 2102: truncation, `localeRules="nonlikelyScript"` for the main component only, component-specific parents read on their own, and invariants 4 ("there must never be cycles") and 5 ("following the inheritance path … must always lead eventually to the root locale").

### Localize code

* `Localize.LanguageTag.maximized_subtags/1`, `minimized_subtags/2` and the private `lookup_likely_subtags/3`, `likely_subtags_for/3` and `strip_sentinel/2` in `lib/localize/language_tag.ex`.

* `Localize.Locale.Inheritance.parent/2`, `bundle_locale_id/2`, `likely_script/2` and their private helpers in `lib/localize/locale/inheritance.ex`.

* `Localize.Locale.parent/2` and `fallback_chain/2` in `lib/localize/locale.ex`, which call `Inheritance.parent/2`.

The tables are `Localize.SupplementalData.likely_subtags/0` (7,868 entries keyed by `{language, script, region}` strings), `parent_locales/1` per component, and the index from each CLDR locale's subtags to its id.

### Properties

Write `max_T(s)` for `maximized_subtags/1` over a likely subtags table `T` and a triple `s = {l, sc, r}`, `min_T(s, favor)` for `minimized_subtags/2`, `parent_P(s, c)` for `Inheritance.parent/2` over parent tables `P` and component `c`, and `B(s)` for `bundle_locale_id/2`.

These hold for every triple, and every table in the shape `Resolution` reads (a value without a language, script and territory makes the lookup raise):

* **L1, preservation** — if `max_T(s) = {:ok, {l', sc', r'}}`, then `l ≠ :und` implies `l' = l`, `sc ∉ {nil, :Zzzz}` implies `sc' = sc`, and `r ∉ {nil, :ZZ}` implies `r' = r`. This is TR35's Return step 3, and its sentence that only empty, `und`, `Zzzz` and `ZZ` subtags are replaced.

* **L2, language-only lookup** — for `l ≠ :und`, `max_T(s)` equals `max_T'(s)`, where `T'` keeps only the keys whose language is `l`. This is the rule in the comment on `lookup_likely_subtags/3`: an unmatched `qaa-Cyrl` must not borrow `und-Cyrl`'s answer.

* **L3, complete input** — if `l ≠ :und` and `sc` and `r` are both set, then `max_T(s) = {:ok, s}`.

* **L4, error shapes** — `max_T(s)` is `:error` only when `l` is `und` and none of the four candidates is a key, and `:no_data` only when `l ≠ :und` and none is.

* **P1, truncation** — when `s` and its implied-script short form are not keys of `P[c]`, and the nonlikely-script rule does not apply, `parent_P(s, c)` removes exactly the last of the variants, the territory and the script.

* **P2, component rule** — for `c ≠ :main`, `parent_P(s, c)` never reaches the root through the nonlikely-script rule.

These hold for every table that meets an invariant:

* **I1, likely subtags closure** — every value `v` of `T` gives `max_T(v) = {:ok, v}`. A value whose language is not `und` and whose script and territory are set is complete, so L3 makes it a fixed point whatever `T` holds: I1 has content only for values whose language is `und`, as CLDR's `und-Cpmn-CY` and `und-Pcun-IQ` are.

* **I2, the parent walk ends** — from every parent `P[c]` lists, iterating `parent_P(·, c)` reaches the root within `fuel` steps. TR35's invariant 4, no cycle in `P[c]`, is not enough on its own: a listed parent may have more subtags than its child (collation `yue` has the parent `zh-Hant`), so truncation could lead back to a listed child without a cycle in the table. In CLDR 49 the longest such walk is three steps, in the main component.

* **I3, index identity** — the index maps the subtags of each CLDR locale id to that id. The laws can use only the part a predicate states over the table alone, that no two keys share a value; that the keys are the subtags each id parses to is checked by the data test.

* **L5, idempotence** — `max_T(s) = {:ok, m}` implies `max_T(m) = {:ok, m}`. I1 alone does not give it: with `und-Cpmn → und-Cpmn-CY`, `und-Abcd → und-Cpmn-CY` and `und-Abcd-CY → fr-Latn-FR`, every value is a fixed point, yet `und-Abcd` maximizes to `und-Abcd-CY`, which maximizes to `fr-Abcd-CY`. It holds in two halves. **L5a**: when every value gives a script and a territory (`Invariants.likely_complete?/1`), a result whose language is given is complete, so L3 makes it a fixed point. **L5b**: a result whose language is `und` needs CLDR's arrangement of its two `und` values as well (`Invariants.und_closed?/1`): each is keyed by a script, and when its key has no region, no key adds the value's territory to it. A result whose language is `nil` or `false` is no tag's, and is left out. Both halves are proven (`maximized_language_fixed/4`, `maximized_und_fixed/4`).

* **L6, round trip** — under L5's hypotheses, `min_T(s, favor) = {:ok, m'}` implies `max_T(m') = max_T(s)`, and `m'` is the first of TR35's trials, in `favor`'s order, for which that holds, or the maximized triple when none does. The round trip is proven (`minimized_round_trip/5`): a trial `minimize/3` returns passed that test, and the maximized triple is a fixed point by L5. The order half is how `first_round_trip/3` is written, so a law would restate the code.

* **P3, termination** — under I2 with `fuel`, for every subtags `s` and component `c`, iterating `parent_P(·, c)` reaches the root in at most `size(s) + 1 + fuel` steps, where `size(s)` counts the subtags truncation removes: every step before the walk reaches a listed parent truncates or goes to the root. This is TR35's invariant 5 as a theorem about the code for every tag a caller can write. Proven (`parent_walk_ends/5`, lemmas in `resolution_lemmas/walk`): `reaches_root?/5` recurses on an integer, so it is translated as a `partial_fixpoint`, and the proof inducts on the size with its unfolding equations. Today it is only known for the 657 CLDR locale ids, and the gotcha in `CLAUDE.local.md` ("bound walks by depth, never by ids seen") exists because it has not been shown.

* **B1, totality and range** — under I2, for every subtags `s`, `B(s)` returns `:und` or a value of the index, and the walk through `walk/3` and `walk_up/3`, including its one aliased step from `lang-Region` to `lang-Script-Region`, terminates. Proven (`bundle_in_index/5`, lemmas in `resolution_lemmas/bundle`), with one more assumption, `Invariants.parents_shaped?/1`: every listed parent is subtags, since the aliased step carries a listed parent's variants into the walk P3 bounds, and a value that is not a list would leave that bound. Before the aliased step the walk is bounded by the fuel of the parent walk from where it stands, and after it by P3.

* **B2, exact hit and stability** — under I3, `B(s) = index[s]` when `s` is a key, so resolving the subtags of a resolved locale gives it back. Proven for a key whose language is not `und` (`bundle_exact_hit/4`); the root is the only `und` key in CLDR 49, and `B` gives `:und` for it by its first clause. The exact hit needs no invariant; I3 is what makes the key of a resolved id unique, so that "the subtags of a resolved locale" names one key.

I ran these checks over the shipped data on 2026-12-14. Over all 7,868 keys, L5 and L6 hold with no exception, and every value is a fixed point of `max_T`, so I1 holds. The two values whose language is `und`, `und-Cpmn-CY` and `und-Pcun-IQ`, are CLDR's own and are fixed points. One entry, Nila (`nil` → `nil-Latn-ID`), cannot be stated over atoms, because its language atom is `nil`. Localize refuses that subtag at validation, so the predicate has to skip the entry by name. Over the 657 CLDR locale ids, the parent walk reaches the root in every component in at most four steps. No fallback chain repeats an id, and every parent's chain is the tail of its child's chain. So these properties describe the current behaviour, and the proofs make it permanent for tags outside the tables.

### How Lynx would express them

A law takes the table as a parameter, and `requires:` states its shape and invariant with predicates written in Elixir:

```elixir
laws "likely subtags" do
  law maximize_idempotent(table, subtags),
    requires: LikelySubtags.closed?(table) and LikelySubtags.subtags?(subtags),
    ensures: LikelySubtags.idempotent?(table, subtags),
    proof: ~LEAN"""
    …
    """
end
```

`Invariants.closed?/1` is I1. An ordinary ExUnit test runs it over `Localize.SupplementalData.likely_subtags/0`, so the theorem and the shipped data meet in one predicate. L1 to L4 need no invariant and are case analysis over the four candidates, the right size for a first law. P3 and B1 need a measure that Lean accepts: either a `termination_suffix` on the walk, or a fuel argument with the proof that the fuel suffices.

### What it catches that the conformance tests do not

CLDR's `likelySubtags.txt` lists tags CLDR chose. The properties above cover every triple and every subtag list, so they catch the shape of defect the changelog keeps recording:

* A fallback that fabricates subtags for an unknown language, which L2 rules out.

* A walk that names a child as its parent, `az` to `az-Latn` in 21 locales, fixed in 1.11.0, which P1 and B2 rule out.

* A resolution that loops or overflows on a tag CLDR never lists, which P3 and B1 rule out.

* A CLDR update that adds a parent cycle or an unclosed likely subtag, which the I1 and I2 tests catch when the data is generated.

### Cost and code changes

* **Pure core module** — move the algorithms into one module that takes its tables as arguments. A name such as `Localize.Locale.Resolution` would do. `maximized_subtags/1`, `minimized_subtags/2`, `parent/2` and `bundle_locale_id/2` become thin wrappers that read the tables and call it. This also breaks today's module cycle, which Lynx refuses: `LanguageTag.from_parsed/1` calls `Inheritance.bundle_locale_id/2`, and `Inheritance` calls `LanguageTag.maximized_subtags/1`, `minimized_subtags/2` and `parse!/1`. Done: the core calls neither module, so a law reaching it never meets the cycle. The cycle itself remains, because `Inheritance` builds the parent tables with `LanguageTag.parse!/1` and `LanguageTag.from_parsed/1` resolves through `Inheritance.bundle_locale_id/2`; Lynx only refuses it if a law reaches both.

* **No caching in the core** — `Inheritance.parent_locales_by_subtags/1` and `Localize.Locale.locale_chains/1` cache with `:persistent_term.put/2` on a miss. Both are warmed at start, as tracked in `plans/persistent-term-writes.md`, but the code paths make the functions `concurrent` in Lynx's model, where the table starts empty. The core module takes the built tables as arguments and never caches.

* **Invariant predicates** — `closed?/1`, `parent_walks_end?/4` and `index_injective?/1` in `Localize.Locale.Resolution.Invariants` are ordinary public functions with `@doc false`, used by the laws and by the data tests.

* **Proof effort** — L1 to L4 and P1 and P2 are a few dozen lines of Lean each. L5 and L6 follow from L3 for a result whose language is given, and need the arrangement of the `und` values for the rest. P3 and B1 are the real work: a well-founded measure over a parent graph given as a map, and lemmas about `:maps` lookups over a table that is a law parameter.

## Pick 2: plural operands and rule selection

### TR35 sections

`tr35-numbers.md`, "Language Plural Rules" (around line 1217), and within it "Plural rules syntax", "Operands" (around line 1414, with the "Plural Operand Examples" table) and "Relations" (around line 1457). The operands `n`, `i`, `v`, `w`, `f`, `t` and `c` are defined exactly, and so are relations, ranges as integers, and modulus. The Relations table states that `n % 10 = 1` "uses the decimal remainder" and is "equivalent to `i % 10 = 1 and f = 0`".

Formalising the section turns up one error in TR35 itself. Step 4 of the relation algorithm reads "let BV be BV - floor(BV/MV)", which is not a remainder. The Java remainder that the paragraph above it names is BV − MV × floor(BV/MV). The laws use the remainder.

### Localize code

* `Localize.Number.PluralRule.Cardinal.plural_rule/3` and `Localize.Number.PluralRule.Ordinal.plural_rule/3`, which compute the operands per input type (integer, float, `Decimal`, and `{mantissa, c}` for compact numbers).

* The private `decimal_operands/1` and `integer_and_fraction/2`, which compute the operands of a `Decimal` by integer arithmetic on its coefficient and exponent (`e1aaef1d`).

* `Localize.Number.PluralRule.Transformer.rules_to_condition_statement/2`, which compiles each locale's rules into a `cond` in TR35's semantic order. The output is one clause per rule set of the private `locale_plural_rule/8`.

* `Localize.Utils.Math.mod/2` and `within/2`, which the compiled rules called until task 7 compiled them to `rem/2` and comparisons. `Localize.Utils.Digits.remove_trailing_zeros/1`, `number_of_integer_digits/1` and `fraction_as_integer/2` compute `t`, `w` and the float path's `t`.

### Three defects found while surveying

All three were reproduced on `main` at `1626920d`, with Elixir 1.20.5 on OTP 29.2.

* **`n` is a float for a `Decimal`** — `decimal_operands/1` sets `n` to `abs(Math.to_float(number))`. From 2^53 up, `n % 10` and `n % 100` read the float's digits, not the number's. `Localize.Number.PluralRule.plural_type(Decimal.new("12345678901234567891"), locale: :en, type: :ordinal)` is `:other`, while the same integer is `:one`. MF2 formats `.match` on that `Decimal` as "12,345,678,901,234,567,891th". In CLDR 49 the rules that read `n %` are the cardinal rules of `lv`, `prg`, `mo`, `ro`, `be`, `lt`, `sgs`, `br`, `mt`, `kw`, `ar` and `ars`, and the ordinal rules of `sv`, `es`, `be`, `uk`, `tk`, `kk`, `sq`, `kw` and `en`. Latvian `Decimal.new("12345678901234567891")` is `:zero` where the integer is `:one`, and Arabic `Decimal.new("100000000000000000003")` is `:other` where the integer is `:few`.

* **The float path's `f` is wrong when the fraction starts with a zero** — a float has `v` set to the rounding (3), `t` from its fraction digits, `w` set to the digit count of `t`, and `f = t × 10^(v − w)`. For 1.001 that gives `t = 1`, `w = 1` and `f = 100`, where TR35 gives `f = 1` for "1.001". So `plural_type(1.001, locale: :hr)` is `:other`, where `Decimal.from_float(1.001)` is `:one`, and `sr` 0.001 and `lv` 1.001 behave the same way.

* **`w` is the digit count of `t`** — this is TR35's `w` only when the visible fraction has no leading zero. `Decimal.new("1.03")` gets `w = 1`, where TR35's own operand table gives `w = 2`. No CLDR 49 rule reads `w`, so no category changes today. It is a latent defect that a future rule or the public operands would expose.

A fourth, latent, was found while exposing the rule sets: the parser compiled the `within` relation as `in`, though TR35 says "in only includes integers in the specified range, while within includes all values". No CLDR 49 rule uses `within`, which TR35 keeps for backwards compatibility, so the compiler now refuses it rather than compile it wrong.

A fifth turned up while preparing O2: `t` was cut at the first zero of the fraction digits, not at the trailing zeros, because `Localize.Utils.Digits.remove_trailing_zeros/1` kept digits while they were non-zero. "1.1201" had `t = 12` and `w = 2`, where TR35 gives 1201 and 4, so Icelandic selected `:other` for it, not `:one`. Danish reads `t` only as `t != 0`, which the cut kept. `Operands` now strips one trailing zero at a time, and computes its powers of ten by squaring with `div/2` and `rem/2` in place of the 327 clauses of `Math.power_of_10/1`, so a law can unfold both. Fixed for 1.14.3.

One more point needed a decision rather than a fix. A float took `v = 3` whatever its digits, so `plural_type(1.0, locale: :en)` was `:other` (as for "1.000"), where ICU and ECMA-402 give "one". Kip chose ICU's reading, shipped in 1.14.2: `Localize.Number.PluralRule.Operands.from_float/2` rounds a float to the rounding (3 fraction digits), takes its shortest round-trip digits through `Decimal.from_float/1`, and reads those, so `v = w` and `f = t`. A float's source number is therefore the shortest decimal string that round-trips to the rounded float: 1.0 is "1" and `:one` in English, 1.5 is "1.5", and 1.001 is "1.001" (`:one` in `hr`). A `Decimal` keeps its visible digits, so `Decimal.new("1.0")` stays `:other`.

### Properties

Write `ops(d, c)` for the operands of a finite `Decimal` `d = {sign, coef, exp}` under compact exponent `c ≥ 0`, and `sel_R(x)` for the category that rule set `R` selects for input `x`.

* **O1, decomposition** — with `v = max(0, −(exp + c))`: `i × 10^v + f = coef × 10^max(0, exp + c)` and `0 ≤ f < 10^v`. These are TR35's `i`, `v` and `f`, with the shift by `c` done first.

* **O2, trailing zeros** — `t × 10^(v − w) = f`, `0 ≤ w ≤ v`, and either `t = 0` and `w = 0`, or `t` is not divisible by 10. This was false before 1.14.2, when `1.03` gave `w = 1`.

* **O3, exact `n`** — `n × 10^v = i × 10^v + f`, so `n` is the number's absolute value, not a float near it. This was false from 2^53 before 1.14.2. Since the rule set functions were exposed, `n` is no operand at all: every relation on it compiles to `i` and `f` (O5), so O3 holds by construction and has nothing left to prove.

* **O4, representation independence** — for every integer `k` and every rule set `R`, `sel_R(k) = sel_R(Decimal.new(k)) = sel_R({k, 0})`. This was false before 1.14.2 in the 21 rule sets listed above.

* **O5, TR35's `n` equivalence** — for every relation over `n` with modulus `m` and ranges `ρ`, the compiled test is true exactly when `f = 0` and `i mod m ∈ ρ`. This is the equivalence TR35 states, and it lets the compiled rules avoid `n` as a fraction altogether. `Transformer` now compiles every relation on `n` this way, so O5 is checked as part of O7: the evaluator reads `n` as TR35 defines it, and the compiled rules read `i` and `f`.

* **O6, totality and range** — for every rule set `R` and every operand tuple that meets O1 to O3, `sel_R` returns one of `R`'s categories, never an error, and `other` exactly when no earlier rule in semantic order holds. NaN and ±Infinity give `:other`.

* **O7, compiled equals specified** — for every rule set `R`, the generated `cond` agrees with a small evaluator of TR35's rule syntax over `R`'s parsed rules, for every operand tuple. This is the "equivalence" law pattern from Lynx's README. It catches defects in the yecc parser's output, in `Transformer`'s ordering, and in its compilation of `%` and ranges.

### How Lynx would express them

O1 to O4 are pure integer arithmetic once `n` is exact, as the Decimal example in Lynx proves for `Decimal.compare/2` (`examples/deps/decimal.exs`). Once `n` relations are rewritten through O5, every relation is linear integer arithmetic with constant moduli. Lean's `omega` decides that, so O6 and O7 can be proven per rule set by one tactic script that unfolds and splits, then calls `omega`. A sketch of the headline law:

```elixir
laws "plural operands" do
  law integer_and_decimal_agree(rule_set, integer),
    requires: PluralRule.rule_set?(rule_set) and is_integer(integer),
    ensures: PluralRule.same_category?(rule_set, integer),
    proof: ~LEAN"""
    …
    """
end
```

Here `same_category?/2` compares `sel_R` on `integer` and on `Decimal.new(integer)`. Against 1.14.1 this law fails, which is the point: it is the law that would have caught the first defect.

### What it catches that the conformance tests do not

CLDR's samples (`@integer 0~15, 100, 1000, 10000, 100000, 1000000, …`, `@decimal 0.0~1.5, …`) are small numbers with few fraction digits. None reaches 2^53, and none checks `w` against the operand table. All three defects above sit outside the samples, and a law over every `Decimal` meets each of them on the first attempt. O7 also guards the compiler: a `Transformer` change that reorders categories or confuses `in` with `within` changes some rule set's answer somewhere, and the law names which one.

### Cost and code changes

* **Exact `n`** — compile `n` relations through TR35's equivalence to tests on `i` and `f`. Within `n` itself, either drop it from the operand tuple or carry it as `{i, f, v}`. This fixes the first defect and makes O3 trivial.

* **Exact `w` and float `f`** — `w` is `v` minus the number of trailing zeros of `f`, and the float path takes its fraction digits from the rounded float's digit string, as `Decimal.from_float/1` does. A float's `v` is the count of its shortest round-trip fraction digits after rounding, as decided above. Done in 1.14.2.

* **Exported pure entry points** — `operands/2` and one function per rule set, `@doc false` and public, because laws reach exported functions only. Generating one function per rule set, rather than one `locale_plural_rule/8` with a clause per locale, keeps each proof small and avoids `chunk_clauses`. Done: CLDR 49 has 39 distinct cardinal rule sets for 225 locales and 28 ordinal ones for 109. Each is a function of `i`, `v`, `w`, `f`, `t` and `e`, named for the first locale that has it (`Cardinal.ast/6` serves `en` and `de`), and `rule_sets/0` lists the locales of each. The operands come from `Operands.from_integer/1`, `from_coefficient/2`, `from_decimal/1` and `from_float/2`.

* **Small helpers** — `Localize.Utils.Math.power_of_10/1` is 327 literal clauses. A law about it needs the lemma `power_of_10(k) = 10^k` for `k ≥ 0`, which is cheapest if the operands call `Integer.pow/2` instead. `Localize.Utils.Digits.number_of_integer_digits/1` goes through `to_digits/1`, which is heavier than an operand needs, and the new `w` avoids it.

* **Selection stays apart from resolution** — `rules_locale/1` reads the locale chain, so it is outside the laws. The laws take a rule-set id, and pick 1 covers how a locale reaches it.

## Pick 3: the integer core of `Math` and `Digits`

Kip asked on 2026-12-15 for the core functions of `Localize.Utils.Math` and `Localize.Utils.Digits` to be proven. Number formatting, rounding, plural operands and Calendrical's date arithmetic all rest on them.

### Two defects found while surveying

* **`Math.div_mod/2` and `div_amod/2` truncated.** They used `Kernel.div/2` while `mod/2` and `amod/2` divide with floor, so `div_mod(-7, 3)` was `{-2, -1}` and `mod(-7, 3)` is 2. `Calendrical.Julian.shift/6` carries a workaround with the comment that subtracting months could give `{2025, -2, 1}`; the workaround stays correct and is no longer taken. Kip chose floored division. Fixed for 1.14.3.

* **`Digits.to_integer/1` ignored the decimal point of a compact tuple.** `{[1, 2], 4, 1}`, which `to_digits/1` gives for `Decimal.new(1200)` and `1.2e3`, was 12, and `{[1, 2, 3], -1, 1}` (0.000123) was 12 because `Enum.split/2` counts a negative position from the end. `to_number/2` with an integer target goes through it. Fixed for 1.14.3.

### Scope

The laws cover the integer functions and the digit lists. The float functions (`log/1`, `sqrt/1`, `root/2`, `float_to_ratio/2`, and `to_digits/1` on a float through `:erlang.float_to_binary/2`) are out of scope: a law can only treat float arithmetic as opaque.

## Pick 8: number and currency rounding from the options

Kip asked on 2026-12-24 for number rounding to be verified, currency rounding included, over the options that affect it. The kernels are proven (Picks 3 to 5). The step before them was not: in [#74](https://github.com/elixir-localize/localize/issues/74) the formatter passed a currency's ISO digit count where its rounding increment belonged, and every kernel then rounded correctly to the wrong step.

### The specification

* **Currency terms** — `:accounting` (and `nil`) uses `digits` and `rounding`, `:cash` uses `cash_digits` and `cash_rounding`, `:iso` uses `iso_digits`, or `digits` when that is `nil`, with no increment, and an integer is that many digits with no increment. A rounding of zero or `nil` is no increment.

* **Fraction digits** — the currency's digits fill the bounds the caller did not give, as ECMA-402's `SetNumberFormatDigitOptions` does. `:cash` with an explicit `:fractional_digits` keeps the cash increment.

* **Increment** — `:round_nearest`, or else the currency's, or else the pattern's.

* **Significant digits** — a bound the caller gives causes the fraction digits to be ignored, unless `:rounding_priority` compares the two. The fraction digits written are those the significant digits need (TR35, "Significant Digits").

* **Sign** — the magnitude is rounded with `:floor` and `:ceiling` swapped for a negative number, and under `sign_display: :auto` a negative number that rounds to zero keeps its sign.

### Where it is written

`Localize.Number.Format.Rounding` holds the whole resolution as functions of their arguments. `currency_fraction/2` is applied by `Options`, once for a set of options. `parameters/4` and `fraction_bounds/4` are applied by the decimal formatter, for each number. They stay two stages because validated options are public, are reused for many numbers, and are changed by the compact formatter in between. The laws are therefore stated about the two composed.

### Defects found while surveying

All were fixed on 2026-12-24 for 1.15.0. The corrected strings match JavaScript's `Intl.NumberFormat`.

* **Significant digits** — the digits were counted on a half-up rounding whatever the mode (99.91 rounded up to three was "100.0"), at most ten fraction digits were written (1.23E-11 was "0.0"), and zeros after the point counted towards the minimum (0.05 at three was "0.050").

* **`:round_nearest` on a float** — it was divided and multiplied as a float, so 1.15 to the nearest 0.05 rounded down was "1.1".

* **Scientific notation** — a mantissa that rounds up to ten lost its digit (95 at no fraction digits was "0E1"), significant digits did not set its minimum, fraction digits still cut it, and `:rounding_priority` compared the digits of the whole number.

* **Percent of a float** — it was multiplied as a float, so 9.995 was "999%".

* **Digit counts** — a negative count rounded a float or a `Decimal` to tens or hundreds and left an integer alone, and a minimum above the maximum was accepted (1234.57 with five to two was "1,234.57000"). Both now return `Localize.InvalidValueError`; `Intl` raises for both.

### Known differences from `Intl`

* **`#E0`** — `Intl` writes at most three fraction digits by default. TR35 gives the pattern infinite precision, which is followed.

* **"@@##E0" with a rounding priority** — the pattern's own mantissa precision still rounds when the fraction digits are chosen. `Intl` has no such patterns.

### What the 1.15.0 release review found

Every path that rounds a number now has a law, listed in the table below, with one thing taken on trust: the digits OTP gives for a float. This was not so at first. When the laws of this pick were first called done, a release review on 2026-12-24 found four rounding defects that none of them could see, and the reference model and comparisons written in answer found five more. All nine are fixed in 1.15.0, as are the ones the later work on the open paths found, listed after them.

Found by the review:

* **The long currency formats ignored a rounding increment** — `:currency_long` passed the formatter no currency, so CHF 1.23 `:cash` was "1.23 Swiss francs". Compact formats rounded the abbreviated mantissa to the increment.

* **A rounding priority on a float below the smallest normal float** — its rounded digits underflowed.

* **`:round_nearest` took a negative or malformed increment**.

* **A `Decimal` below 1E-6176 with significant digits** was written as thousands of zeros, and fraction digits had no upper bound.

Found in answer to it:

* **Compact arithmetic on floats** — 1,400,000 rounded `:up` at no fraction digits was three million, and digits past a float's precision appeared.

* **Compact formats lost the minus sign** of a number that rounds to zero.

* **A pattern's own precision and the caller's digits rounded in turn** — 1.2451 half up in "0.00E0" at one fraction digit was "1.3E0", and "@@#" the same.

* **A rounding priority was compared at the exponent before a carry**.

* **A long currency's plural was not that of the digits displayed** — one dollar at one significant digit was "1 US dollars".

Found while the scientific and compact paths were proven, and the other callers audited:

* **The integer digits of a mantissa** — `:minimum_integer_digits` and `:maximum_integer_digits` with a pattern such as "0.00E0" cut or lost digits (12345 at a minimum of three was "3.00E2"), a zero in "00.0E0" had the exponent -1, and an engineering pattern rounded before the caller's minimum fraction digits were read.

* **Twenty-one defects in the callers that round for themselves** — ranges that print alike, a unit range's plural, mixed units, `Unit.compare/2`, zero with a `:usage`, seconds in durations and relative times, plural operands of a float, quantified nouns, Turkish suffixes and MessageFormat functions. Each is in the CHANGELOG under 1.15.0.

Why the laws did not find them:

* **A law's `requires` was never checked against what the public API accepts.** This plan said the priority laws took fraction digits from 0 to 100 "as the options are validated", and the options had no upper bound. It said the join held "for every option `Options` accepts", which was false of a malformed increment. An input outside `requires` is one the law says nothing about.

* **The laws are about `Rounding`, not about its callers.** That the formatter passes both stages the same currency was "read from the code, not proven". `:currency_long` passed none, and no test looked.

* **Gaps were written down and left.** "A float's magnitude is not covered", and "scientific notation's exponent steps" not covered, were each a sentence in a done task, not an open one. Each held a defect. The compact steps were not mentioned at all.

* **The specification was partly read off the code.** The laws specify a negative increment as its magnitude and cap places at 6176 because the code did, and a unit test asserted the thousands of zeros. A law can only show that the code does what the specification says.

The rules that follow from it: a gap is an open task, never a sentence in a done one; a `requires` that claims to match validation has a test at its bounds; and nothing here or in a report says rounding is verified while a row below has no law.

### What covers each path

Three kinds of evidence, which are not the same:

* **A law** — proven for every input its `requires` admits. No law of the formatter's rounding limits the size of a number, its exponent, its digits or its increment; the caller's options are bounded as `Options` validates them.

* **The call test** — "Localize.Number.to_string/2 and to_parts/2" in `laws/localize/utils/decimal_laws_test.exs` formats generated numbers with generated options in 24 formats, traces every call to `Rounding`, and checks with the laws' own predicates that the arguments are ones the laws take and say what the caller, the currency and the pattern asked for. It is a test over random inputs, not a proof. Each of four wrong calls put in a copy of `lib/` fails it.

* **The reference model** — `test/localize/number/rounding_test.exs`: ECMA-402 and TR35 rounding in integer arithmetic, calling nothing in Localize or `Decimal`, against `to_string/2` and `to_parts/2` for 26 formats, 18 sets of digit options, all seven modes, and integers, floats and `Decimal`s of both signs. It is a test over chosen inputs.

| Path | Law | Tests | Status |
|---|---|---|---|
| Digits and sign from a resolved rounding, no exponent | `number_written/11`, `integer_written/9`, `sign_shown/3` | call test, model | Proven |
| Options and currency to a resolved rounding | `options_resolved/17`, `priority_resolved/19`, `integer_priority_resolved/17`, `resolved_rounding/21` | call test, model | Proven |
| The formatter's entry, `Rounding.digit_tuple/3`, for any number, pattern and options | `plain_digits/5`, `scientific_digits/5`, `not_a_number_passed/3`, `infinity_passed/3`, `string_passed/3`, `overflow_infinite/5` | call test, model | Proven |
| Options `Options` accepts meet each law's `requires` | `options_validated/13` | call test | Proven |
| `Localize.Currency.round/3` | `currency_amount_rounded/12`, `currency_integer_rounded/10` | unit tests | Proven |
| Scientific and engineering mantissa and exponent | `scientific_written/14`, `scientific_prioritised/26` | call test, model | Proven |
| Compact: increment, one rounding and the rule, places written | `nearest_rounded/8`, `compact_rounded/12`, `compact_places_kept/7`, then `plain_digits/5` | call test, model, rules of all 657 locales | Proven |
| A float's shortest decimal | `shortest_decimal/2`, `presented_value/3` | unit tests | Proven but for OTP's candidate digits |
| `Localize.Unit.Math.round/3`, `ceil/1`, `floor/1`, `trunc/1` | `unit_decimal_rounded/6`, `unit_integer_rounded/4`, `unit_ceil_whole/4`, `unit_floor_whole/4`, `unit_trunc_whole/4` | unit tests | Proven for `Decimal` and integer values |
| Exact unit conversion, mixed units, preferences | `laws/localize/unit` (13 laws) | unit tests | Proven |
| Ratios, RBNF, MessageFormat numbers, durations, relative times, plural operands, Turkish fractions, inflection's whole part | the laws under `laws/localize/number`, `message`, `datetime`, `inflection` and `duration_laws_test.exs`, and `concept_whole_truncated/3` | unit tests | Proven |
| Pattern text to metadata, and the format and options a locale and style choose | none | call test, model | Tested, no law |

`Formatter.Decimal` passes the options it is given and the compiled pattern's metadata to `Rounding.digit_tuple/3` unchanged, so every digit it writes is one `plain_digits/5` or `scientific_digits/5` specifies for them. Compact notation passes the mantissa `compact/3` rounded with the places `compact_places/2` gives, at which `plain_digits/5` rounds nothing more. What no law covers is the pattern compiler (pattern text to metadata) and which format and options a locale and style choose; neither rounds.

## Infrastructure both picks need

* **A separate `laws` Mix environment** — `{:lynx, "~> 0.4", only: :laws}`, declared only when `Mix.env()` is `:laws` (as the `:bench` dependencies are), with the laws in a top-level `laws/` directory that `test_paths` names for that environment alone. Under `test/` they would be loaded by `mix test` in `:test`, where Lynx is absent. `mix test` and the Elixir 1.17 matrix rows then never fetch Lynx or need Lean. Lynx's own floor is Elixir 1.18. Lynx builds its Lean library with `lake` when it compiles, so even `MIX_ENV=laws mix compile` needs Elan.

* **A `laws` CI job** — on the lint toolchain only, installing Elan with `leanprover/lean-action` (as Lynx's own CI does) from the `lean-toolchain` file, and caching `deps` and `_build`, which hold Lake's build of Lynx. It runs `mix test`, not `mix test --only laws`: every test in `laws/` is a law, and `--only` fails while there are none. Proofs follow the compiled code, so they are tied to one Elixir and OTP pair. The latest-dependencies job does not run them, and a `decimal` release that changes the translated code breaks a proof rather than a test. That is a signal to re-prove, not a regression.

* **A repository `lean-toolchain`** — Lynx needs it at the project root (`README.md`, "Installation"). It names the Lean version, not the Elixir one, so it does not conflict with `mise`.

* **Laws callable as tests** — Lynx laws remain ordinary functions. The `requires:` and `ensures:` predicates can run under `stream_data`, already a test dependency, as a fast check between proofs.

### What the first law showed

* **Lynx translates every function a law can reach.** Reachability is by call, not by input: `Math.mod/2`'s `Decimal` clauses reach `Math.power_of_10/1` and, through `Integer.pow/2`, `Kernel.integer_pow/3`, so Lean must accept those although no integer input calls them, and neither terminates structurally. Both are cut off, which is sound because the proof must then show the law's inputs never reach them. A function no law reaches is not translated, and a `termination_suffix` on it is an error.

* **Recursion through a cut-off needs a suffix.** `Math.mod/2` calls itself from its `Decimal` clauses, through `Decimal.new/1`; `termination_suffix &Math.mod/2, ~LEAN"partial_fixpoint"` lets Lean accept it, and the proof unfolds it with `«mod/2».eq_def`.

* **Truncating division is the only arithmetic work.** Erlang's `div` and `rem` are Lean's `Int.tdiv` and `Int.tmod`; core's `Int.tdiv_eq_ediv` and `Int.tmod_eq_emod` turn them into `/` and `%`, after which `omega` and `Int.emod_nonneg` / `Int.emod_lt_of_pos` finish. The plural laws O1 to O7 will need the same step for `Operands.integer_and_fraction/2`.

* **Iterating outside ExUnit is quick.** `LYNX_DEBUG=olean` writes compiled modules to `tmp/<test module>/<group>/`, and `lean` with `LEAN_PATH` set to that directory and `deps/lynx/Lean/.lake/build/lib/lean` checks a scratch file against the translation in seconds.

## Open questions

* Settled in practice: Localize carries the root `lean-toolchain` file and the `laws` job in `.github/workflows/ci.yml`, which proves every law on the lint row's toolchain. The laws stay in this repository rather than one that depends on Localize, as `lynx_stt` does for Elixir's type system, because they call `@doc false` entry points that move with the code.

## Tasks

### Deferred

* [ ] **A float's candidate digits** — `Localize.Utils.Float.to_decimal/1` takes its candidate from `:erlang.float_to_binary/2` and converts back with `:erlang.binary_to_float/1`, which Lynx cannot translate. `shortest/2` is proven for every candidate and `present/3` for every value, so only OTP's own digits are taken on trust; a float rounded by `Unit.Math.round/3` rests on the same two functions. Revived if Lynx models those built-ins.

* [ ] **Float built-ins outside the formatter** — `Kernel.trunc/1`, `ceil/1` and `floor/1` on a float in `Unit.Math`, `NumberConcept.whole/1`, the MessageFormat interpreter (below 2^53, where they are exact) and the Beaufort scale, and float arithmetic in `Unit.Arithmetic` and the special conversions. Each is a BEAM instruction Lynx cannot see into; the `Decimal` and integer clauses beside them have laws.

* [ ] **The pattern compiler** — that `Compiler.format_to_metadata/1` reads a pattern's digits and increment as TR35 says. It parses and does not round; the call test checks 24 formats.

### Done

* [x] **The formatter's calls, compact notation and unit rounding** — `plain_digits/5` and `scientific_digits/5` cover `Rounding.digit_tuple/3` for every exponent, refusing significant digits that need more than 6176 places; compact notation is `nearest_rounded/8`, `compact_rounded/12` and `compact_places_kept/7`; `Unit.Math.round/3`, `ceil/1`, `floor/1` and `trunc/1` have laws. 2026-12-24.

* [x] **Validation, a float's shortest decimal, and the other callers** — `options_validated/13`; `shortest_decimal/2` and `presented_value/3`; laws for exact unit conversion and mixed units, ratios, the RBNF processor, MessageFormat numbers, durations, relative times, plural operands and Turkish fractions. 2026-12-24.

* [x] **Pick 8: the other callers that round, audited** — ranges, units, ratios, the RBNF processor, MessageFormat functions, relative times, durations, plural operands and inflection were each read against their specification and compared with `Intl` or exact arithmetic. Twenty-one defects were found and fixed, with tests. 2026-12-24.

* [x] **Pick 8: the formatter's calls checked against the laws** — the call test above, which needed the laws' limits on size removed, since `Options` and a pattern accept numbers and digits past them. It found the minimum integer digits passed above the maximum. The compact rules of all 657 locales are ones `compact_rounded/12` takes. 2026-12-24.

* [x] **Pick 8: compact rounding proven** — `compact_rounded/12`: the mantissa in its unit is the number rounded once at the place its digits ask for, and the unit is the largest the rounded number reaches, through a carry and a rounding priority. 2026-12-24.

* [x] **Pick 8: scientific and engineering rounding proven** — `scientific_written/14` and `scientific_prioritised/26`: the mantissa times ten to the exponent is the number rounded once at the coarsest place asked for, with its integer digits in the layout's range. The specification refused the integer digit defects above, which are fixed. 2026-12-24.

* [x] **Pick 8: the laws checked by mutation** — three defects, each put in a scratch copy of `lib/`, make the laws of group "round" fail, and each makes a law false, proven in Lean from a counterexample that satisfies the law's requirements. `:iso` passing `iso_digits` as the increment, which was [the original currency rounding bug](https://github.com/elixir-localize/localize/issues/74): `currency_terms_chosen/2` for USD, and `currency_amount_rounded/12` for 19.99 USD by evaluation. `Rounding.increment/3` taking the digits for the units: `options_resolved/17` for the terms `{2, 5}`, and `currency_amount_rounded/12` for 1.23 CHF `:cash` by evaluation. No fallback to CLDR's digits for a currency with no ISO digits: `currency_terms_chosen/2` for ADP. On the code as it is, the same counterexamples hold. 2026-12-24.

* [x] **Pick 8: an integer under a rounding priority** — `integer_priority_chosen/10` and `integer_priority_resolved/17`, group "round" of `laws/localize/utils/decimal_laws_test.exs`, postlude `written_lemmas` (`IntegerPriorityLemmas`): for any integer, `Rounding.priority_digits/6` on its own, and the options and the currency resolved under `:more_precision` and `:less_precision`, choose the bounds `priority_chosen?/6` specifies for the integer's rounded magnitude, for fraction digits from 0 to 6176. That is the specification `priority_chooses_bounds/12` and `priority_resolved/19` give a `Decimal`; that an integer and its `Decimal` choose alike is therefore by one specification, and tested directly, not a law of its own. The two `Decimal` proofs and the two integer ones share `priority_chosen_holds` and `priority_resolved_steps`. 2026-12-24.

* [x] **Pick 8: `Localize.Currency.round/3` agrees with the formatter** — `currency_amount_rounded/12` for a finite `Decimal` and `currency_integer_rounded/10` for an integer, group "round" of `laws/localize/utils/decimal_laws_test.exs`, postlude `written_lemmas` (`AmountLemmas`, `AgreementLemmas`): for any currency, any `:currency_digits` and any rounding mode or none, the rounded amount has the amount's sign, the places of the terms chosen, and the multiple of their increment the mode chooses; the digits the formatter writes for the amount in a currency format are those of the rounded amount; and a rounded `Decimal` is written the same as the amount it came from. The exponent bounds are those `round/3` checks. A float is covered from `Decimal.from_float/1` on, and that `Options` takes its fraction digits from the same terms is read from the code and tested. 2026-12-24.

* [x] **Pick 8: the two halves joined** — `resolved_rounding/21`, group "round" of `laws/localize/utils/decimal_laws_test.exs`, postlude `written_lemmas` (`JoinLemmas`): for every set of options that meets its `requires` (written to match what `Options` accepts, not proven to), any currency terms or none, any pattern and any finite `Decimal` or integer, with a rounding priority or without, the options resolve to digits `rounding_digits?/1` accepts, one of the seven modes, and the increment given (the caller's, the currency's or the pattern's), which is what `number_written/11` and `integer_written/9` require. `number_written/11` first took only a zero, an integer or a positive `Decimal` as its increment, so not the float 0.0 of "#,##0.00". `Rounding.magnitude_rounding/2` now makes the increment exact once, zero or a positive `Decimal`, and the laws take zero in any form and either sign. A float increment other than zero is covered from `Decimal.from_float/1` on, as a float number is. 2026-12-24.

* [x] **Pick 8: the digits** — three laws in group "round" of `laws/localize/utils/decimal_laws_test.exs`, postlude `written_lemmas`. `number_written/11` (any finite `Decimal`) and `integer_written/9` (any integer): `Rounding.written/5` writes the number, times the pattern's multiplier, rounded to its significant digits (or to the fraction digits given, where they stop first), then to its increment, then to its fraction digits, each by the mode asked for on the signed number, for all seven modes, any increment, `:strip_if_integer` and any integer digits; and `Rounding.zero?/1` holds exactly when the digits kept are zero. `sign_shown/3`: `Rounding.sign_pattern/3` gives the specified sign for every `:sign_display`. The steps moved from the formatter's private functions into `Rounding`. Not covered: a float beyond `Decimal.from_float/1`, which it is read with; a number whose digits and fraction digits pass Decimal's 6178 places; and scientific notation's exponent steps, which are open above. 2026-12-24.

* [x] **Pick 8: the resolution** — three laws in group "round" of `laws/localize/utils/decimal_laws_test.exs`, postlude `resolution_lemmas`. `currency_terms_chosen/2`: `Localize.Currency.rounding_terms/2` gives the digits and the increment `:currency_digits` chooses, for any currency whose digits are 0 to 6143 and whose rounding is `nil` or not negative, a custom one with no ISO digits included. `options_resolved/17`: with no rounding priority, `Rounding.currency_fraction/2` and then `Rounding.parameters/4` give the specified digits, increment and mode, for every combination of the fraction, significant and rounding options, any currency terms or none, and any pattern. `priority_resolved/19`: the same under `:more_precision` and `:less_precision`, where the digits are those `priority_chosen?/6` specifies for the caller's bounds with the currency's or the pattern's as defaults. It takes significant digits from 1 to 21 and fraction digits from 0 to 6176, the bounds `Options` enforces since the release review (it had none for fraction digits, and the law stopped at 100). That `Options` and the formatter pass both stages the same currency was read from the code, not proven, and was false of `:currency_long`: open above. 2026-12-24.

* [x] **Pick 8: one pure resolution** — `Localize.Number.Format.Rounding` replaces the resolution spread over `Options`, `Formatter.Decimal` and `Formatter.Short`. Outputs with no significant digits and no float increment are unchanged over 80,766 combinations apart from the defects listed under the pick, and no format is slower. `priority_chooses_bounds/12` holds of the function in its new place. 2026-12-24.

* [x] **Pick 7: collation sort keys** — in three steps. `test/localize/collation/sort_key_test.exs` checks that every element of the root table, the root contexts and every tailoring, and every implicit weight, fits its words and has no sub-weight on a zero weight, so the first word each element writes is never the `0x0000` separator. `encoded_keys_compare_by_level/3` (`laws/localize/collation/sort_key_laws_test.exs`, postlude `sort_key_lemmas`) proves that levels whose words come in groups of one width, each starting with a non-zero word, encode to keys that compare as binaries as the levels compare one by one; that `levels/2` writes such groups rests on that test, not on a proof. `SortKey.build/3` is now `levels/2` and `encode/1`, the same keys on 90,720 strings, locales and options, with `sort_key/2` 27–35% faster. Numeric collation breaks the grouping condition by design, a sub-weight on a zero primary, so it has its own laws in `laws/localize/collation/numeric_laws_test.exs`, for runs of at most 254 significant digits, since ICU's segments do not order longer runs by value: `runs_compare_by_value/4` on the primary words (postlude `numeric_lemmas`), and `numeric_keys_compare_by_value/4` on the bytes `SortKey.build/2` writes for a run alone, at any strength, case level, case first and backwards secondary (postlude `numeric_key_lemmas`). Above the primary level only a run's first element writes, so two keys part at the digit count or at a digit. `Variable.process/3`'s quaternary weights are restated by the law, not taken from it, and a run inside a longer string is not covered. 2026-12-22.

* [x] **Pick 6: assembling the formatted string** — `number_assembled/12`, group "grouping" in `laws/localize/utils/digits_laws_test.exs`, postlude `assembly_lemmas`: for every digit tuple, grouping sizes and exponent format, the characters `Digits.number_characters/3` writes for the tuple `Digits.group_output/4` groups read back, split at the decimal and exponent symbols, as the integer digits grouped as `integer_grouping/4` proves (or a single `0`), the decimal symbol and the fraction grouped as `fraction_grouping/2` proves exactly when there is a fraction, and the exponent symbol, its sign and its digits padded with zeros to the width. The formatter's `apply_grouping/3` and `reassemble_number_string/3` now call those two functions (same strings and parts on 23,664 inputs); transliteration, the superscript exponent and the pattern's affixes are not covered. 2026-12-16.

* [x] **Pick 5: rounding priority** — `priority_chooses_bounds/12`, group "round" in `laws/localize/utils/decimal_laws_test.exs`, postlude `priority_lemmas`: for every finite `Decimal`, every rounding mode and every significant and fraction bound given or not, `:more_precision` and `:less_precision` default the missing bounds as ECMA-402's `SetNumberFormatDigitOptions` does and take the fraction digits exactly when `FormatNumericToString` does, comparing `ToRawFixed`'s rounding magnitude with `ToRawPrecision`'s for the value rounded to the maximum significant digits. The choice moved from the formatter's private `resolve_rounding_priority/3` into `Formatter.Decimal.priority_digits/6`, and `magnitude/1` counts an integer's or a coefficient's digits with `Localize.Utils.Decimal.coefficient_digits/1`; a float's magnitude is not covered, and was wrong below the smallest normal float (fixed 2026-12-24). 2026-12-16.

* [x] **Pick 4: the decimal formatter's digit pipeline** — move `output_to_tuple/1`, `adjust_leading_zeros/2` (minimum integer digits) and `set_max_integer_digits/2` from `Formatter.Decimal.do_to_string/3` into `Digits`, as the fraction step became `Math.fraction_digits/5`, and prove each; then prove the composed chain: for every `Decimal` and every set of format options, the digit tuple reads back as the rounded value with integer and fraction lengths within their minimums and maximums. Landed: `output_tuple/1` is now `Digits.output_tuple/1`, proven by `output_tuple_reads_back/4` (group "output tuple" in `laws/localize/utils/digits_laws_test.exs`, postlude `output_tuple_lemmas`). `adjust_leading_zeros/2` is now `Digits.pad_integer/2`, proven by `integer_padded/6` (group "pad integer", postlude `pad_integer_lemmas`). `set_max_integer_digits/2` is now `Digits.truncate_integer/2`, proven by `integer_truncated/6` (group "truncate integer", postlude `truncate_integer_lemmas`). The chain is proven by `digit_tuple_rounded/10` (group "round" in `laws/localize/utils/decimal_laws_test.exs`, postlude `digit_tuple_lemmas`): for every `Decimal` and every set of fraction and integer digit options, the tuple holds digits only, has at least the minimum and at most the maximum integer digits, carries the exponent and its sign, and reads back as the coefficient `round/3` gives, kept to its last integer maximum digits when that is not zero. 2026-12-16.

* [x] **Prove `Math.maybe_integer/1`** — `maybe_integer_value/3`, group "normal form" in `laws/localize/utils/math_laws_test.exs`, postlude `maybe_integer_lemmas`: for every finite `Decimal`, a whole value becomes that integer and any other comes back unchanged. The `Decimal` clause now reduces with `Localize.Utils.Decimal.reduce/1` and reads the result with `whole_number/1` instead of `Decimal.integer?/1` and `Decimal.to_integer/1`, with the same results; this closes Pick 3. 2026-12-15.

* [x] **Prove `Math.power/2` and `Digits.fraction_as_integer/1`** — `integer_power/2` (group "power of ten", postlude `power_lemmas`): an integer to a non-negative integer power is the product of that many copies of the base; the integer clauses now call `Integer.pow/2` rather than recursing through the float `n / 2`, and a negative power is its float reciprocal, not covered. `fraction_as_integer_below_point/3` (group "fraction digits" in `digits_laws_test.exs`, postlude `fraction_integer_lemmas`): on a `Decimal` of either sign it is the coefficient's remainder by ten to the places below the point, so leading zeros are lost. A `Decimal` base and a float are not covered. The doc's claim that a `Decimal` power of ten shifts the exponent was wrong and is gone. 2026-12-15.

* [x] **Prove `Math.coef_exponent/1`** — `decimal_normal_form/3`, group "normal form" in `laws/localize/utils/math_laws_test.exs`, postlude `coef_exponent_lemmas`: for every finite `Decimal` other than zero the mantissa keeps the sign, lies in `[1, 10)` and, times ten to the exponent, is the value; zero is a zero mantissa at exponent zero. The scientific formatter promotes every number to a `Decimal` first, so it is covered; an integer's float mantissa and a float are not. The doc claimed `0 < m < 10`, and now states the sign and `1 <= |m| < 10`. 2026-12-15.

* [x] **Prove digit counting** — `integer_digit_count/1` and `decimal_digit_count/3`, group "digit tuple to integer" in `laws/localize/utils/digits_laws_test.exs`, postlude `digit_count_lemmas`: for every integer, `Digits.number_of_digits/1` and `number_of_integer_digits/1` agree and give the `d` with `10^(d-1) <= |n| < 10^d` (one for zero); for every finite `Decimal`, `number_of_digits/1` counts the coefficient's digits once its trailing zeros are gone, and `number_of_integer_digits/1` is the `d` with `10^(d-1) <= |value| < 10^d`, or none below one. Floats read their shortest digits through `String` and are not covered; the digit-tuple clauses are covered through the `Decimal` law. 2026-12-15.

* [x] **Prove the formatter's fraction digit step as one function** — `fraction_digits_rounded/7`, group "round" in `laws/localize/utils/decimal_laws_test.exs`, postlude `decimal_fraction_lemmas`: for every finite `Decimal`, place bounds and mode, `Localize.Utils.Math.fraction_digits/5` gives between `minimum` and `maximum` fraction digits (none for a whole number under `:strip_if_integer`, which strips nothing else), ending in a zero only to make up the minimum, that with the integer digits spell `round/3`'s coefficient at `maximum` places. The formatter's private chain (`round_fractional_digits/3`, the reduce, `Digits.to_tuple/1`, `adjust_trailing_zeros/3`) is now that one function, so the composition the two earlier laws left out is covered for a `Decimal`. 2026-12-15.

* [x] **Prove fraction digit padding and cutting** — `fraction_digits_bounded/4` (group "fraction digits" in `laws/localize/utils/digits_laws_test.exs`, postlude `fraction_digits_lemmas`) and `round_then_reduce_bounded/5` (group "round" in `decimal_laws_test.exs`): rounded to `maximum` places and reduced, a `Decimal` has no trailing zero and at most `maximum` places, and then `Digits.to_tuple/1` and `Digits.pad_fraction/3` give between `minimum` and `maximum` fraction digits, ending in a zero only to make up the minimum, that read back as the value. The laws cover the steps the formatter runs, not its private composition of them, and only a `Decimal`. 2026-12-15.

* [x] **Prove digit grouping** — `integer_grouping/4` and `fraction_grouping/2`, group "grouping" in `laws/localize/utils/digits_laws_test.exs`, postlude `grouping_lemmas`: for every digit list, both sizes and any minimum, an integer separator follows a digit exactly when the digits to its right number the primary size or the primary size plus a multiple of the secondary size, a fraction separator precedes a digit exactly when a positive multiple of the size stands to its left, the digits come back in order, and below the minimum or with a size of zero nothing is grouped. Grouping moved out of the formatter's `do_grouping/5` into `Localize.Utils.Digits.group_integer/5` and `group_fraction/3`. 2026-12-15.

* [x] **Prove rounding to an increment** — `increment_chooses_multiple/6`, group "round" in `laws/localize/utils/decimal_laws_test.exs`: at the smaller of the two exponents, the result's coefficient is a multiple of the increment whose quotient is the floor or ceiling of the value's the mode chooses, keeping the sign and that exponent. The exact rounding moved from the formatter's private `round_to_multiple/3` to `Localize.Utils.Decimal.round_to_increment/3`, which `round_to_nearest/3` calls for a `Decimal`, an integer to an integer increment, and a float past 2^53. A float below 2^53 is still rounded with float division and is not covered. 2026-12-15.

* [x] **Prove `round_significant/3` on `Decimal`s and integers** — `significant_chooses_neighbour/5` and `integer_significant_chooses_neighbour/3`, group "round" in `laws/localize/utils/decimal_laws_test.exs`: on a `Decimal` the result has no trailing zero in its coefficient and, scaled to the place that keeps `n` digits, is the neighbour the mode chooses; on an integer it is `round/3` at that place, by the integer law. Both check the width they round at against the powers of ten the coefficient lies between. `round_significant/3` now counts digits with `Localize.Utils.Decimal.coefficient_digits/1`, not `Digits.number_of_digits/1`, and rounds an integer with `round/3` rather than through `Decimal.to_integer/1`. `round_scientific/3` takes only floats and stays out of scope, as does `round_significant/2` on a float. 2026-12-15.

* [x] **Prove `round/3` on integers and `Decimal`s** — both reach `Localize.Utils.Decimal.round/3`, not the digit lists, which only floats use. `round_chooses_neighbour/5` in `laws/localize/utils/decimal_laws_test.exs` (postlude `decimal_round_lemmas`) proves it for every finite `Decimal` within the padding limit and every place count and mode: the coefficient at exponent `-places` is the scaled value when that is whole, and otherwise its floor or ceiling as the mode chooses, by the rounding table law's definition. `integer_round_chooses_neighbour/3`, in the same group, proves `Math.round/3` on any integer: unchanged at zero or more places, and otherwise the neighbouring multiple of ten to the places the mode chooses, with the number's sign. The integer clause now reads the rounded struct back with a private `whole_number/1` rather than `Decimal.to_integer/1`, and returns an integer at zero or more places without building a `Decimal`. 2026-12-15.

* [x] **Prove `power_of_10/1` is `10^k`** — `power_of_10_is_power/1`, group "power of ten", postlude `power_lemmas`: ten to every non-negative power, from the table and from `Integer.pow/2` past 326. Lean could not elaborate the 327 clauses (maximum recursion depth), so the table is now one tuple read with `elem/2`, as fast as the clauses (3 to 5 ns a call; `Integer.pow/2` takes 16 to 130). 2026-12-15, branch `formal-verification`.

* [x] **Prove the carry in `do_round/3`** — `round_digit_list_carries/4`, group "rounding table": `round_digit_list/4` (`@doc false` public) keeps the digits up to the rounding position, and they spell the kept value plus one exactly when `increment?/5` chooses it, one digit longer exactly when that sum is a power of ten. The carry now runs on the kept digits in reverse (`split_digits/3`, `increment_reversed/1`, `reverse_digits/2`) in place of `Enum.split/2`, nested lists and `List.flatten/1`. 2026-12-15, branch `formal-verification`.

* [x] **Prove the rounding table** — `increment_follows_mode/5`, group "rounding table" in `laws/localize/utils/math_laws_test.exs`: for every mode, sign, kept digit and list of discarded digits, `increment?/5` (now `@doc false` public) chooses the neighbour away from zero exactly as the mode's numeric definition does, reading the discarded digits as a fraction compared with one half. Found and fixed: `do_round/3` passed a tie of 0 for a single kept digit with nothing discarded, so `round(5.0, 0, :up)` was 6.0; `increment?/5` is now the standard table over the class of the discarded digits. 2026-12-15, branch `formal-verification`.

* [x] **Prove `within/2` agrees across types** — `decimal_within/6`, group "within" in `laws/localize/utils/math_laws_test.exs`: for every `Decimal` and every range of either direction and any non-zero step, `within/2` is true exactly when no fraction digit is non-zero and the integer the `Decimal` names is within the range. Found and fixed: a float ignored the step and assumed an ascending range. Membership is now `Range`'s arithmetic in a private `member?/2`, and `decimal_integer/3` uses a squaring `ten_to_the/1`; floats are covered by an exhaustive unit test, not a law. 2026-12-15, branch `formal-verification`.

* [x] **Prove the digit-list helpers** — group "digit list zeros" in `laws/localize/utils/digits_laws_test.exs`: on any list of integers, `remove_trailing_zeros/1` keeps a prefix followed only by zeros (0 or `?0`) that ends in a non-zero, `number_of_trailing_zeros/1` counts the zeros dropped, and `number_of_leading_zeros/1` counts the zeros before the first non-zero; for every non-zero integer, `remove_trailing_zeros(n) * 10^number_of_trailing_zeros(n) == n` and the result does not end in zero. The list clauses are now plain recursion in place of `Enum`, and an integer's zeros are always counted by division (no slower than the digit list by more than twice, and far faster when few digits are zero). 2026-12-15, branch `formal-verification`.

* [x] **Prove `mod/2` and `amod/2` on integers** — `mod_floors/2` and `amod_adjusts/2`: for every integer and non-zero divisor, the remainder differs from the dividend by a multiple of the divisor and lies in the floored range (`mod/2`) or the range with the divisor in place of zero (`amod/2`), which fixes it uniquely, without reference to `Integer.floor_div/2`. 2026-12-15, branch `formal-verification`.

* [x] **Prove `div_mod/2` and `div_amod/2`** — `div_mod_floors/2` and `div_amod_adjusts/2` in `laws/localize/utils/math_laws_test.exs`: for every integer and non-zero divisor of either sign, the quotient and remainder rebuild the dividend, the remainders are `mod/2`'s and `amod/2`'s, and they lie in `[0, m)` and `(0, m]` (mirrored for a negative divisor); lemmas in `math_lemmas`. Both fail with the truncating `Kernel.div/2` the fix replaced. 2026-12-15, branch `formal-verification`.

* [x] **Prove `Digits.to_digits/1` on a `Decimal`** — `decimal_round_trip/3`: for every finite `Decimal.new(sign, coef, exp)`, `to_integer(to_digits(d))` is its value truncated towards zero, so a `Decimal` with no fraction digits comes back whole. `Localize.Utils.Decimal.reduce/1` now strips trailing zeros in one `rem`/`div` loop, in place of `number_of_trailing_zeros/1`, which reads a coefficient of 10^64 or more through `Enum`, and `Integer.pow/2`. 2026-12-15, branch `formal-verification`.

* [x] **Prove `Digits.to_integer/1` reverses `to_digits/1` on integers** — `integer_round_trip/1` in `laws/localize/utils/digits_laws_test.exs`, built on `to_integer_is_integer_part/3`. `to_digits/1` now reads an integer's digits with `Integer.digits/1`, which a proof follows by `div` and `rem`, in place of a binary comprehension over `Integer.to_string/1`; it is about seven times faster. 2026-12-15, branch `formal-verification`.

* [x] **Prove `Digits.to_integer/1` is the integer part** — `to_integer_is_integer_part/3` in `laws/localize/utils/digits_laws_test.exs`: for any list of digits, integer place and integer sign, `to_integer/1` is the number the tuple names truncated towards zero, written in the law as plain integer arithmetic; lemmas in `digits_lemmas`. `to_integer/1` now reads its digits in one loop, since `Enum.take/2` dispatches through a protocol Lynx cannot translate. 2026-12-15, branch `formal-verification`.

* [x] **Prove L4's candidate half** — `failure_only_without_key/4` in `laws/localize/locale/resolution_laws_test.exs`: on a shaped table `maximize/2` returns `:error` or `:no_data` only when none of TR35's four lookup keys for the triple, written out in the law's `lookup_keys/3`, is a key of the table, with lemmas in `resolution_lemmas/candidates`. Kip chose to prove it, since the four keys are TR35's own lookup list. 2026-12-15, branch `formal-verification`.

* [x] **Prove O1 to O7** — in `laws/localize/number/plural_rule_laws_test.exs`: O1 `decomposition/2` and O2 `trailing_zeros/2` over `Operands.from_coefficient/2`, O4 `integer_and_decimal_agree/1`, O6 `cardinal_total/7` and `ordinal_total/7`, and O7 with O5 inside it, `cardinal_specified/7` and `ordinal_specified/7`: every compiled rule set selects what a TR35 evaluator of its parsed rules selects, reading `n` as the exact decimal, for every operand tuple meeting O1. All 39 cardinal and 28 ordinal sets at once, with lemmas in `plural_lemmas/` that name no rule set; O3 holds by construction, and NaN and ±Infinity giving `:other` is a clause of `plural_rule/3`, covered by tests. `Transformer` now compiles `%` to `rem/2` and ranges to comparisons; the work found the `t` defect fixed in 1.14.3. 2026-12-15, branch `formal-verification`.

* [x] **Expose the plural operands and per-rule-set functions** — one public `@doc false` function per distinct rule set (39 cardinal, 28 ordinal), of the integer operands `i`, `v`, `w`, `f`, `t` and `e`; `Transformer` compiles a relation on `n` to TR35's equivalent on `i` and `f`, so `n` is no operand, and refuses `within`. `laws/localize/number/plural_rule_laws_test.exs` proves the English cardinal rule set total, as the first rule set law. 2026-12-15, branch `formal-verification`.

* [x] **Prove L5, L6, P3, B1 and B2** — L5 `maximized_language_fixed/4` and `maximized_und_fixed/4`, L6 `minimized_round_trip/5`, P3 `parent_walk_ends/5`, B1 `bundle_in_index/5` and B2 `bundle_exact_hit/4`, with lemmas in `resolution_lemmas/closure`, `minimize`, `walk` and `bundle`. `reaches_root?/5`, `walk/3` with `walk_up/3`, and `bundle_locale_id/4` are partial fixpoints whose returns the laws prove; B1 also assumes `Invariants.parents_shaped?/1`, every listed parent given as subtags. 2026-12-15, branch `formal-verification`.

* [x] **Prove L1 to L4, P1 and P2** — in `laws/localize/locale/resolution_laws_test.exs`: L1 `given_subtags_kept/4`, L2 `other_language_entry_ignored/6` (an entry for another language changes nothing, which gives the filtered-table form by induction), L3 `complete_input_kept/4`, L4's language half `failure_follows_language/4`, P1 `unlisted_parent_truncates/4` and P2 `component_parent_keeps_language/5`. The likely subtags laws assume `Invariants.likely_shaped?/1`, and `false` counts as absent with `nil` because `maximize/2` uses `||`. Lemmas sit in three postlude modules under `laws/localize/locale/resolution_lemmas/`, since a group may mention only what its laws reach. `truncated/1` now drops the last variant by explicit recursion instead of `List.delete_at/2`. 2026-12-14, branch `formal-verification`.

* [x] **Write the invariant predicates and data tests** — `Localize.Locale.Resolution.Invariants` states I1 (`closed?/1`), I2 (`parent_walks_end?/4`, restated as a bounded walk from every listed parent, since an acyclic table is not enough) and I3 (`index_injective?/1`), with `Map.to_list/1` and recursion so no law meets `Enumerable`. `test/localize/locale/resolution_invariants_test.exs` checks them over the shipped tables (I2 at fuel 3) and shows each refuses a bad table. All three translate in Lynx; `reaches_root?/5` counts down an integer and needs a suffix or measure. 2026-12-14, branch `formal-verification`.

* [x] **Extract the pure resolution core** — `Localize.Locale.Resolution` holds `maximize/2`, `minimize/3`, `likely_script/3`, `territory_language/2`, `parent/4` and `bundle_locale_id/4` over tables passed as arguments, with no data reads, caching or `Enum`; `LanguageTag.maximized_subtags/1`, `minimized_subtags/2`, `Inheritance.parent/2` and `bundle_locale_id/2` are wrappers. Lynx translates the whole module; `walk/3` with `walk_up/3`, and `bundle_locale_id/4`'s one re-entry for `und`, need a termination suffix or measure, which is the P3 and B1 work. 2026-12-14, branch `formal-verification`.

* [x] **Set up the laws environment and CI job** — Lynx `only: :laws`, `laws/`, `lean-toolchain` (Lean 4.36.0), Lynx's macros in `.formatter.exs`, and a `laws` CI job with `leanprover/lean-action`. The first law, `integer_remainder_in_range/2` in `laws/localize/utils/math_laws_test.exs`, proves `Math.mod/2` on integers returns an integer in `0..m-1` for every positive `m`, the floored remainder TR35's `%` names. 2026-12-14, branch `formal-verification`.

* [x] **Fix the plural operand defects** — `n` is exact (an integer, or the `Decimal` when it has a fraction), `f` and `w` follow TR35, and the operands are computed once in `Localize.Number.PluralRule.Operands`. 2026-12-14, v1.14.2.

* [x] **Decide the float source number** — Kip chose ICU's reading: a float is rounded to three fraction digits and read by its shortest digits, so `1.0` is "1". 2026-12-14, v1.14.2.
