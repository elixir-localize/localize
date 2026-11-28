# Locale resolution audit

**Status:** implemented (v1.12.0), 2026-11-29

The user's three rules, checked across `lib` on 2026-11-29 with every site read, not inferred: (1) `Localize.validate_locale/1` where a tag must name a valid, configured locale; (2) `Localize.LanguageTag.new/1` where it must be valid but not necessarily configured; (3) one implementation of `parent` and of `fallback_chain` that every part of the system uses. Rule 15 of the system `CLAUDE.md` adds a fourth: a `Localize.LanguageTag` is made only by those constructors and changed only through `Localize.LanguageTag`'s own functions.

## Findings

### A design gap underneath most of them

A validated tag carries one `cldr_locale_id`: the configured locale that serves it, which with `:supported_locales` restricted can be another language's (`fa` → `:en`). The CLDR locale the request names, which `LanguageTag.new/1` finds, is not kept. So every place that needs a locale's identity rather than its server (a parent, a fallback chain, display names in the locale itself, a download, the cache) resolves the tag again: `Localize.Locale.cldr_tag/1` re-parses its `canonical_locale_id` through `new/1` (about 40 µs), and several places took the shortcut of `validate_locale/1` instead and got the configured locale. If the tag kept both ids, set by the constructors, none of that would be needed. Changing the struct is the user's decision.

### Rule 2 broken: `validate_locale/1` where identity is wanted

* **`Localize.Locale.Provider.download_locale/1`** (`provider.ex:347`, `resolve_canonical_locale_id/1`) names the CDN file by `validate_locale/1`. With `fa` not supported and downloads on, `download_locale(:fa)` fetches `en.etf` and the cache stores it as `fa`'s. The disk-cache twin of the in-memory defect fixed in `88e46738`.

* **`Localize.Locale.parent/2`** (`locale.ex:342`, `with_cldr_locale_id/1`) gives a parent the `cldr_locale_id` `validate_locale/1` negotiates, so with `fa` unsupported a parent can name `:en`; `fallback_chain/2` names CLDR locales. The two disagree.

* **`Localize.Locale.gettext_locale_id/2`** (`locale.ex:1598`, `1640`) validates a backend's Gettext names, which are catalogue locales, not configured ones.

* **`Localize.Gettext.Migration`** (`migration.ex:998`, `language_rules/1`) reads a catalogue's plural rules through `validate_locale/1`, so converting `fr` catalogues in an application configured for `en` alone takes English rules.

* **The locale being named** in `Localize.Language.display_name/2` (`language.ex:126`) and `Localize.Locale.LocaleDisplay.display_name/2` (`locale_display.ex:112`) is validated, then re-parsed to undo the maximizing.

* **`Localize.Locale.direction/1`** (`locale.ex:716`) documents that its answer does not depend on the configured locales, and validates.

* **`Localize.Inflection.Locale.requested_subtags/1`** (`inflection/locale.ex:45`) validates, then re-parses the canonical id.

### Rule 1 gap: a display function missed

* **`Localize.Territory.Subdivision.display_name/2` and `subdivision_names_for/1`** (`subdivision.ex:85`, `190`) resolve their display locale with `validate_locale/1`, while `Language`, `Script`, `Territory` and `LocaleDisplay` use `Localize.Locale.display_locale/1` since `88e46738`.

### Rule 3: one parent, one chain

* Every chain walk outside `Localize.Locale` builds on `fallback_chain/2` or `data_parents/1`, which is built on it: RBNF (`rbnf.ex:233`, `390`), day periods (`supplemental_data.ex:157`), collation (chains generated from it, `data/collation.ex:194`), the provider's parent loading (`provider.ex:281`) and `Localize.Locale.get/3`'s fallback (`locale.ex:1427`). Inflection's `upstream_fallback/1` follows upstream's naming rule by the user's decision of 2026-11-28 and is not a locale parent.

* **`parent/2` and `fallback_chain/2` are two paths over `Localize.Locale.Inheritance.parent/2`**, not one: `fallback_chain/2` maps each step's subtags to a CLDR locale id, while `parent/2` returns the step as a tag with a negotiated id (above) and the child's extensions copied in by field surgery (`transfer_extensions/2`). One implementation means `parent/2` is the first step of `fallback_chain/2`'s answer.

* **`Inheritance.parent/2` returns tags it has rewritten**: `truncated/1` sets `%{tag | territory: nil}` and the like (`inheritance.ex:312`–`320`), `bundle_locale_id/2` and `walk/3` rewrite language and script (`65`, `145`, `165`, `214`), and the root is a struct literal with no canonical or CLDR id (`328`). The walk needs subtags, not tags.

### Rule 15: tags made or changed outside `Localize.LanguageTag`

* **`Localize.validate_locale/1`** sets `cldr_locale_id` itself (`localize.ex:2174`, `2177`, `2203`), and resolves a parsed tag by turning it into text and back through `new/1` (`2202`) where `LanguageTag.from_parsed/1` now exists.

* **`Localize.Locale`**: `cldr_tag/1` clears `cldr_locale_id` to re-render a tag (`651`); `root_tag/0` sets it on a parsed `und` (`734`); `transfer_extensions/2` swaps a parent's extensions and canonical id (`741`–`749`).

* **`Localize.Locale.LocaleDisplay`**: `canonical_display_tag/1` overwrites a validated tag's subtags with its requested ones (`135`); `merge_extensions_and_private_use/1` puts private use into its extensions (`733`).

* **`Localize.Message.Interpreter`** rewrites a tag's `-u-` keywords (`2323`, `2461`) and builds a `LanguageTag.U` (`2336` by `struct/2`, `2458` by a literal).

### One function, many copies

The subtags of a tag as requested (canonical, not maximized) are read by re-parsing `canonical_locale_id` in seven places: `Inheritance.minimized_name/1` (`125`), `LocaleDisplay.canonical_display_tag/1` (`127`), `Language.display_subtags/1` (`384`), `Calendar.explicit_region/1` (`1432`), `Locale.written_subtags/1` (`1885`), `Inflection.Locale.requested_subtags/1` (`46`) and `LocaleDisplay.T`. `LanguageTag.requested_subtags/1` (hidden, added with the `-t-` fix) is the one function they should call.

## Tasks

* [x] **Rename `cldr_locale_id` to `matched_locale_id`** — the field, its setter (`put_matched_locale_id/2`) and `Localize.Locale.matched_locale_id_from/1`, with `cldr_locale_id_from/1` kept as a soft-deprecated delegation to 2.0 (user, 2026-11-29). The findings above use the old name.

* [x] **A validated tag keeps both ids** — the user decided 2026-11-29: `cldr_locale_id` stays the configured locale whose data serves the tag, and a new `resolved_locale_id` is the CLDR locale its request resolves to. `LanguageTag.new/1` sets only `resolved_locale_id` and leaves `cldr_locale_id` `nil`, since it consults no configuration; only `validate_locale/1` sets `cldr_locale_id`, through `Localize.LanguageTag.put_cldr_locale_id/2`, so its fast path (a tag with a `cldr_locale_id` is returned as it stands) is right by construction (user, 2026-11-29). Identity sites validate and read `resolved_locale_id` rather than call `new/1` or re-resolve; `new/1` stays for code that must not negotiate (user, 2026-11-29).

* [x] **Download by the resolved locale** — `Provider.download_locale/1` and `mix localize.download_locales` name the file by the CLDR locale id given, or by the validated tag's `resolved_locale_id`; tests run both with only `en` supported. 2026-11-29.

* [x] **The parent walk on subtags** — `Inheritance` takes and returns `{language, script, territory, variants}`, with no tag rewritten and no root literal; likely subtags on tuples (`LanguageTag.maximized_subtags/1`, `minimized_subtags/2`) are the one implementation `add_likely_subtags/1` and `remove_likely_subtags/2` use; a parent is validated (by its CLDR id where it is one, else a tag from `LanguageTag.from_subtags/1`), carries both ids, and keeps the child's extensions through `LanguageTag.put_extensions_of/2`; `cldr_tag/1` is gone. `LanguageTag.new/1` is left in `validate_locale/1`, the provisional default, `exact_cldr_locale_id/1` and the `~l` sigil. 2026-11-29.

* [x] **One mutation API on `Localize.LanguageTag`** — tags are changed only by `LanguageTag`'s own functions: `put_matched_locale_id/2` (negotiation), `put_extensions_of/2` (a parent keeps its child's extensions) and `put_locale_keyword/3` (an MF2 calendar or hour cycle); `LocaleDisplay` writes names from a plain map of the requested subtags and extensions instead of rewriting a tag. A scan finds no field update, `Map.put` or hand-built `U`/`T` on a tag outside `Localize.LanguageTag`. 2026-11-29.

* [x] **Identity sites read `resolved_locale_id`** — the Gettext migration serves a catalogue's tag by its resolved locale for plural rules, with a test that conversion does not depend on the supported locales. Checked and left as they are, since none reads `matched_locale_id`: `gettext_locale_id/2` matches request subtags and canonical ids, `Language.display_name/2` names the requested subtags, and `direction/1` reads the request's maximized script. The remaining `cldr_tag/1` callers went with the parent walk. 2026-11-29.

* [x] **Subdivision display names** through `Localize.Locale.display_locale/1`, tested. 2026-11-29.

* [x] **The requested-subtags copies** replaced by `LanguageTag.requested_subtags/1` in `Language`, `Calendar`, `Inflection.Locale` and `LocaleDisplay`; `Inheritance`'s went with the parent walk. `Locale.written_subtags/1` stays: it reads `:supported_locales` entries before validation can run. Public since 2026-11-29 (user), with a parsed tag returning its own subtags. 2026-11-29.
