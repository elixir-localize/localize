# Locales handled as text

**Status:** implemented (v1.12.0), 2026-11-29

Every `localize` site is fixed and `Localize.Credo.LocaleAsText` reports none; the remaining disables are the parser, the canonicalizer, a file-name comparison and the deprecated `locale_id_from_posix/1`, each with its reason. The 2026-11-29 re-audit in [locale-resolution-audit.md](locale-resolution-audit.md) carried the work on to tag construction and resolution. The sibling libraries' sites are tracked in their own `TODO.md` files.

An audit of the Localize family against rule 13 of the system `CLAUDE.md`: every locale is resolved with `Localize.validate_locale/1` (or `Localize.LanguageTag.new/1`) and compared as a tag, never replaced, cased, split, concatenated or compared as a string or atom; a Localize locale maps to a Gettext backend's locale with `Localize.Locale.gettext_locale_id/2`. Each line below is a site read in the working tree on 2026-11-28, with the tag-based replacement. Sites in `localize_web`, `ash_localize`, `localize_translate` and the inputs libraries were read while other sessions were working there.

## localize

### Core locale API

* **`available_locale_id?/1`** — `lib/localize.ex:1169`: raw atom `in all_locale_ids()`, raw string in a set of id strings, so `"en_GB"` answers false. Use `LanguageTag.new/1` and test the tag.

* **`locale_from_env_var/1`** — `lib/localize.ex:556`: splits off the codeset and calls `locale_id_from_posix/1`. Pass the value to `validate_locale/1`, and have the parser take a `.codeset@modifier` suffix.

* **`put_supported_locales/1`** — `lib/localize.ex:1070`: stores atoms unvalidated, which every later `in supported` trusts. Validate each and store the `cldr_locale_id`.

* **`locale_id_from_posix/1`** — `lib/localize/locale.ex:714`: public `String.replace(locale_id, "_", "-")`. Deprecate in favour of `validate_locale/1`.

* **`locale_id_from/4`** — `lib/localize/locale.ex:755`: joins subtags with `"-"`. Callers should hold a tag; render with `LanguageTag.to_string/1`.

* **Locale chains** — `lib/localize/locale.ex:487, 514`: a map keyed by `Atom.to_string` ids, looked up with a name built by `locale_id_from/4`. Key by subtag tuple or resolve the parent tag.

* **`supported_locale_id/1`** — `lib/localize/locale.ex:551`: an atom in `:supported` is taken unvalidated. Validate atoms as strings are.

* **`cldr_locale_id_from/1`** — `lib/localize/locale.ex:1457`: `root in [:und, :root, "und", "root"]`. Parse, then test the tag.

* **`gettext_locale_id/2`** — `lib/localize/locale.ex:1513`: **Fixed 2026-11-28 (unreleased).** the locale is never validated, the cache is keyed by its string, and the backend's names are matched as strings. Validate the input and each known Gettext name, match tags, key the cache by `cldr_locale_id`, return the matching Gettext name. It also matches with no threshold: with Gettext locales `de en fr it`, `fa`, `ja`, `pt-BR` and `zh-Hant` all get `"de"` at distance 80 (verified 2026-11-28, reported by the localize_web session, blocking its gap 25). Pass `LanguageTag.default_distance/0` (49) and return `UnknownLocaleError` beyond it.

* **`expand_locale_list/2`** — `lib/localize/locale.ex:1620`: a set of id strings, raw atom `in`, `String.replace(entry, "_", "-")`, and `"en-*"` matched by `String.starts_with?` on `Atom.to_string(id)`. Validate each entry; expand a wildcard by tag fields.

* **`LanguageTag.root?/1`** — `lib/localize/language_tag.ex:1188`: `in [:und, :root, "und", "root"]`, then downcases and splits the caller's string. Parse, then use the tag clauses.

* **`resolve_for_matching`** — `lib/localize/language_tag.ex:1258`: `locale == "und"`. Decide on the parsed tag.

* **`paradigm_locale?/1`** — `lib/localize/language_tag.ex:1337`: a string-keyed set checked with a raw string or `Atom.to_string`. Compare `cldr_locale_id` atoms.

* **`requests_root?/1`** — `lib/localize/number/plural_rules/cardinal.ex:265`, `ordinal.ex:246`: matches `canonical_locale_id: "und-" <> _`. Test the tag fields.

### Collation

* **Locale defaults** — `lib/localize/collation/tailoring/locale_defaults.ex:10, 61, 108`: `@locale_defaults` keyed by `"da"`, `"nb"`, looked up with `Atom.to_string`. Key by atoms.

### Inflection

* **`Inflection.Locale.normalize/1`** — `lib/localize/inflection/locale.ex:28, 38`: a regex decides what a locale is, then split on `-`/`_` and joined with `_`, on raw input. Validate at entry; derive upstream resource names from tag fields.

* **Supported list** — `lib/localize/inflection/locale.ex:21, 124, 195`: `~w(ar bg ...)` with `in`. Hold atoms, compare `tag.language`.

* **`upstream_fallback/1` and `language/1`** — `lib/localize/inflection/locale.ex:206`: split, drop, join. Truncate tag fields; use `tag.language`.

* **Public entry points** — `lib/localize/inflection.ex:187, 237, 271`, `inflection/concept.ex:110`, `inflection/pronoun_concept.ex:162, 188`, `unit/inflection.ex:191, 275`: the raw locale goes to `normalize/1` unvalidated. Validate once and thread the tag.

* **`Quantify`** — `lib/localize/inflection/quantify.ex:29, 69, 124, 222, 234, 255`: factories keyed by `"ru"`, `"zh_HK"`; split, `String.replace("_", "-")`, string `in`. Key by language atom or validated tag.

* **`ConceptList`** — `lib/localize/inflection/concept_list.ex:45, 186, 195, 254, 292`: factories keyed by strings; `String.replace("_", "-")`. Same fix; `zh-Hant-HK` likely misses the `zh_HK` config (not run).

* **`PronounConcept`** — `lib/localize/inflection/pronoun_concept.ex:59, 219, 228, 259`: fallbacks keyed by `"zh_TW"`, string `in`, split. Tag fields.

* **Turkic and French casing** — `lib/localize/inflection/tokenizer.ex:155`, `inflection/phrase_properties.ex:43, 64, 133`: `case Atom.to_string(locale) do "tr" <> _`. Match `tag.language`.

* **Singular after numerals** — `lib/localize/unit/inflection.ex:55, 304`: `~w(az hu kk tr)` with `in`. Compare `tag.language`.

* **`mix localize.download_inflection`** — `lib/mix/tasks/localize.download_inflection.ex:178, 191`: supported ids as strings with `in`, then normalize and split. Compare `tag.language`.

### Parsers

* **Time parser day periods** — `lib/localize/time/parser.ex:444`: `to_string |> String.split("-") |> hd()`. Use `tag.language`, or the `cldr_locale_id` where the data has its own key.

* **Time parser caches** — `lib/localize/time/parser.ex:96, 479, 512`: the raw locale keys `:persistent_term` caches. Validate at entry; key by the tag.

* **Date parser caches** — `lib/localize/date/parser.ex:187, 488, 736, 657, 985, 1172, 2905, 3597, 4788`: `do_parse` never validates; raw locales key six caches, and `ordinal_affixes` caches even an invalid locale, so untrusted strings grow it. Validate once; key by `cldr_locale_id`.

### Display names

* **`Localize.Language`** — `lib/localize/language.ex:345`: candidate codes joined from subtags. Render subsets of a tag, or key the data by subtag tuple.

* **`LocaleDisplay.locale_name_from/4`** — `lib/localize/locale/locale_display.ex:578`: the same, plus variants joined with `"-"`.

* **`-t-` display** — `lib/localize/locale/locale_display/t.ex:291, 318, 349`: interpolated ids, script and territory cased by hand. Canonicalize the tlang with `LanguageTag.canonicalize/1`.

### Not defects

* The tag machinery itself: `validate_locale/1`'s input cache key (`lib/localize.ex:2108`), the parser, canonicaliser, likely-subtag and serialiser internals, and `Inheritance` (which needs an internal equivalent if `locale_id_from/4` goes).

* `LanguageTag.best_match/3` returns the caller's raw supported entry rather than a tag; a contract for the user to decide.

## localize_web

* **`AcceptLanguage.tokenize/1`** — `lib/localize/accept_language.ex:30`: downcases the header and returns `"en-us"`. Match `;q=` without casing the tags.

* **`supported_entry/2`** — `lib/localize/accept_language.ex:226`: returns the caller's raw entry. Return the tag.

* **`Routes.Prefix`** — `lib/localize/routes/prefix.ex:18, 416, 516, 559, 570, 591, 637`: `normalise/1` downcases and replaces `_`; URL segments, the default and entries are matched by that text, and the moduledoc defines the rule as text. Parse segments with `LanguageTag.new/1`, validate entries once, compare tags.

* **`PutLocale`** — `lib/localize/plug/put_locale.ex:681`: `Atom.to_string(locale_id) == locale`. Decide on the tag. `:472` builds `"und-#{territory}"`; needs a tag-from-territory constructor in Localize.

* **`PutSession`** — `lib/localize/plug/put_session.ex:138`: stored string `==` new locale. Validate and compare ids.

* **`Hreflang`** — `lib/localize/html/hreflang.ex:85, 111`: sorts by the raw locale; `canonicalize: false` emits the caller's raw string. Sort and emit by tag.

* **Route link maps** — `lib/localize/routes/verified_routes.ex:313`, `routes/localized_helpers.ex:9, 523`: maps keyed by locale strings (public API). Key by tag or atom.

* **Localized helpers** — `lib/localize/routes/localized_helpers.ex:656, 674, 679, 686`: `gettext_locale_id(locale, nil)` with `rescue`, so the Gettext branch never runs; helper names split and regex-matched to find the locale, which turns `page_pt_BR` into `page_pt` and strips `_de_` from `item_de_luxe_de` (read from code, not run). Store the helper base in route `private` instead of parsing names.

* **Judgement calls** — path segments downcased from `cldr_locale_id` (`lib/localize/routes.ex:1107, 1172`) and helper names built with `<> "_" <> locale` (`:1289`) are output, but become defects where Prefix or the helpers parse them back.

## ash_localize

* **Built-in error catalogue** — `lib/ash_localize/error_message/catalogue/builtin.ex:30, 42, 58, 65, 76`: `to_string(locale)`, a fallback chain by split and interpolation, clauses keyed by file-name strings. Validate at compile time, key by `cldr_locale_id`, use `Localize.Locale.fallback_chain/2`.

* **Catalogue contract** — `lib/ash_localize/error_message/catalogue.ex:37` and `error_message.ex:74`: `fetch/2` takes a locale string. Take a tag.

* **`AshLocalize.Context`** — `lib/ash_localize/context.ex:58, 78`: returns the raw locale. Validate and return the tag.

* **`default_locale/0`** — `lib/ash_localize.ex:20`: the raw config string. Return the tag.

* **Judgement calls** — the `:locale` type (`types/locale.ex:21`, `code_type.ex:86`) uses `parse` + `canonicalize`, holds a string and refuses a tag.

## localize_sql

* **Text search** — `lib/localize/ecto/text_search.ex:17, 94, 97`: splits `canonical_locale_id` on `-`; configs keyed by `"ar"`. Walk the fallback chain against an atom-keyed map.

* **Collation** — `lib/localize/ecto/collation.ex:236, 245`: split, filter, rejoin to strip extensions; `"und"` literal. Use the tag's base; the `:und` tag.

* **Migration tailoring** — `lib/localize/ecto/migration.ex:391`: `-u-` pairs and base joined by text, then validated; drops `-t-` and `-x-`. Merge into the tag's `LanguageTag.U`.

* **Judgement call** — the PostgreSQL collation name (`collation.ex:248`) is output, built by concatenation from the tag.

## localize_translate

* **Embedded store** — `lib/localize/translate/store/embedded.ex:35, 63, 76, 222`: `fetch_translation/4` looks up the raw string, so `"es_ES"` misses `"es"`; `canonical_key/2` compares `Atom.to_string(locale_id) == to_string(key)`. Index stored keys by validated id.

* **`key_error/2`** — `lib/localize/translate.ex:1291`: `to_string(locale) != Atom.to_string(locale_id)`. Goes once reads index by id.

* **Sibling resource** — `lib/localize/translate/store/sibling_resource.ex:253`: `locale == key` picks the winning row (in progress in another session).

## localize_person_names

* **Name order** — `lib/localize/person_name/format_parser.ex:100`: `locale_order` keyed by CLDR's `nameOrderLocales` strings. Key by tag fields.

* **Locale candidates** — `lib/localize/person_name/formatter.ex:832`: `"#{lang}-#{script}-#{territory}"` for lookup. Compare chain tags.

* **Likely locale** — `lib/localize/person_name/formatter.ex:739`: subtags joined then `LanguageTag.parse`. Build a tag; validate.

* **Judgement call** — `formatter.ex:570, 613` test `cldr_locale_id` where `tag.language` is meant, so `az-Cyrl`, `tr-CY`, `el-CY` miss Turkic and Greek casing.

## localize_datetime_inputs

* **Picker locale** — `lib/localize/inputs/date/components.ex:168, 443, 530, 599`: `data-locale={to_string(@locale)}` sends the raw assign to the JavaScript, where `en_GB` makes `Intl.DateTimeFormat` throw. Validate and emit the canonical id, as `localize_number_inputs` does.

## Clean

* `localize_address` (one rule 1 defect: `lib/localize/address/formatter.ex:430` calls `String.to_atom` on address input), `localize_phonenumber`, `localize_mf1`, `localize_inputs_core`, `localize_number_inputs`.

## Tasks

* [x] **A mechanical check** — `Localize.Credo.LocaleAsText` (`credo/checks/locale_as_text.ex`, run by `mix credo --strict`) reports locales put through text operations, compared with string literals, built from parts as text, or used as string keys. Each known site carries `# Known defect, plans/locale-as-text-audit.md: <item>.` above a disable, which fixing the item removes; six tag-machinery sites carry their reason instead. Sites it cannot see, because they are wrong in meaning, not in shape: `expand_locale_list/2`'s `entry`, `put_supported_locales/1` and `supported_locale_id/1` taking atoms unvalidated, and the date parser's raw-keyed caches. 2026-11-28.

* [x] **`gettext_locale_id/2`** — validated tags, matched within the default distance. 2026-11-28.

* [x] **`expand_locale_list/2`** — entries resolve with `LanguageTag.new/1` and keep the CLDR id they name; wildcards expand by written subtags. 50 strings such as `"ar-EG"` had collapsed to their base. 2026-11-28.

* [x] **Locale identity checks** — `available_locale_id?/1`, `put_supported_locales/1` and `:supported` resolve through `Localize.Locale.exact_cldr_locale_id/1`; the matcher's paradigm locales are compared as maximized subtags. 2026-11-28.

* [x] **Root checks** — the root is a parsed tag of language `und` with no script, region or variant (`LanguageTag.root_locale?/1`), in the matcher, `cldr_locale_id_from/1` and the plural rules. 2026-11-28.

* [x] **POSIX names** — `LANG` drops its codeset and modifier as POSIX syntax and is resolved by `validate_locale/1`; `locale_id_from_posix/1` is deprecated, and the parser reads `_` itself. 2026-11-28.

* [x] **Locale ids from parts: tag internals** — the resolver's CLDR id index, `parentLocales` and the locale-chain table are keyed by subtags (`LanguageTag.subtags_key/1`), `territory_language` builds its tag as a struct, and `Inspect` renders with the serializer. Same ids and chains; `new/1` 48 µs, from 52. 2026-11-28.

* [x] **Locale display names** — `Localize.Language`, `LocaleDisplay` and its `-t-` names look language names up by subtags (`Localize.Language.names_by_subtags/1`, cached in `Localize.FormatCache`); `locale_id_from/4` is deprecated. 2026-11-28.

* [x] **Collation locale defaults** — keyed by language atoms, looked up by the tag's language and its collation chain's ids. 2026-11-28.

* [x] **Inflection: language rules** — Turkish and Azeri casing, Turkish final vowels, the French initial h and singular-after-numeral languages match language atoms. 2026-11-28.

* [x] **Inflection: quantify** — `Quantify` validates its locale and keys its factories by language atom or `{language, territory}`; `Numeral` takes the language atom. 2026-11-28.

* [x] **Inflection: concept lists** — `ConceptList` validates its locale once, keeps the tag, keys its factories by language atom or `{language, territory}` and reads list patterns from the tag. 2026-11-28.

* [x] **Inflection: pronouns and the hub** — `Inflection.Locale` validates and reads upstream names as `{language, script, territory}` from the canonical id; `@supported` is language atoms; `PronounConcept` walks subtag tuples and the loaded script tables are keyed by them; the download task compares language atoms. 2026-11-29.

* [x] **Day periods** — `SupplementalData.day_period_rules/1` finds a locale's rules along its plurals-component chain by `cldr_locale_id`; `es-CO` and `hi-Latn` now take their own CLDR rules. 2026-11-28.

* [x] **Parser caches** — the date and time parsers validate the locale where a parse begins, and their eight caches are keyed by `{cldr_locale_id, hour_cycle}` (`Localize.Date.Parser.cache_locale/1`); an invalid locale is not cached. 2026-11-28.

* [x] **validate_locale input cache** — the memo is keyed by the caller's input as given, with no text rewriting; `CacheSweeper` keeps one validated entry per never-evicted `cldr_locale_id` in each sweep, so callers cannot pin entries without bound. 2026-11-28.

* [x] **Sibling libraries** — handed to each repository's own `TODO.md`, by the sessions working there (`localize_web`, `localize_translate`, the inputs libraries); not tracked here. 2026-11-29.
