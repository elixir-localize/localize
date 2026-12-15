# Locale validation guide

This guide explains how to turn a locale identifier — a string, an atom, or a `Localize.LanguageTag` — into a validated, canonical form, and which of the several entry points (`Localize.validate_locale/1`, `Localize.LanguageTag.parse/1`, `Localize.LanguageTag.new/1`) you actually want.

## Overview

`Localize.validate_locale/1` is the one canonical path. Every Localize formatting function resolves its `:locale` option through it, and application code that accepts locale identifiers from users, HTTP headers, or configuration should do the same:

```elixir
iex> {:ok, tag} = Localize.validate_locale("en-US")
iex> tag.matched_locale_id
:en
iex> tag.canonical_locale_id
"en-US"

iex> {:ok, tag} = Localize.validate_locale(:"fr-CA")
iex> tag.matched_locale_id
:"fr-CA"
```

Validation performs, in one pass:

* **Parsing** — the identifier is parsed against the BCP 47 grammar, with POSIX-style underscores normalized to hyphens first (`"pt_BR"` is accepted as `"pt-BR"`). A POSIX locale value as `LANG` holds it is read too: its codeset is left out (`"de_DE.UTF-8"`), `@euro` is `-u-cu-eur`, a script's name is its script (`"sr_RS@latin"` is `"sr-Latn-RS"`), another modifier is a variant (`"ca_ES@valencia"`), and the portable locale `"C"` or `"POSIX"` is `"en-US-u-va-posix"`.

* **Alias resolution** — deprecated subtags are replaced by their canonical successors per TR35: `"iw"` becomes `"he"`, `"sr-YU"` becomes `"sr-RS"`. The legacy `POSIX` variant becomes `-u-va-posix` (`"en_US_POSIX"` is `"en-US-u-va-posix"`).

* **Likely-subtag resolution** — the `language`, `script`, and `territory` fields are populated with the maximized form, so downstream code can always read them.

* **`-u-` extension parsing** — Unicode extension keywords are validated and decoded into a `Localize.LanguageTag.U` struct on the tag's `:locale` field. A type alias is read as its type and a subdivision alias replaced (`-u-ms-imperial` is `-u-ms-uksystem`, `-u-rg-fi01` is `-u-rg-axzzzz`), and the canonical name leaves out a value `true` (`"en-u-kn-true"` is `"en-u-kn"`), as TR35 canonicalizes them.

* **Resolved locale** — `:resolved_locale_id` is the CLDR locale the request resolves to, found by TR35's resource-bundle lookup as ICU finds it: the locale itself where CLDR has it, else the first CLDR locale it inherits from (`pt-BR` is `pt`, `zh-TW` is `zh-Hant`, `en-QA` is `en`), else the root `:und`. It does not depend on the locales you configure, and it is what a locale's parent, fallback chain and display names in its own language are found by.

* **Configured locale** — `:matched_locale_id`, the key used for data lookup, is the locale whose data serves the tag. Without `:supported_locales` it is the resolved locale. Where you configure them, the request itself is negotiated against them as ICU's `LocaleMatcher` negotiates: the nearest supported locale, or when none is near the default locale, if you support it, else the first one you list (`pt-BE` takes `pt-PT` over `pt`, the locale it inherits from, since CLDR rates it nearer).

* **Caching** — the result is cached in ETS, so repeated validation of the same identifier costs about a microsecond.

```elixir
iex> {:ok, tag} = Localize.validate_locale("iw")
iex> {tag.language, tag.canonical_locale_id, tag.matched_locale_id}
{:he, "he", :he}

iex> {:ok, tag} = Localize.validate_locale("en")
iex> {tag.language, tag.script, tag.territory}
{:en, :Latn, :US}

iex> {:ok, tag} = Localize.validate_locale("pt_BR")
iex> {tag.canonical_locale_id, tag.resolved_locale_id, tag.matched_locale_id}
{"pt-BR", :pt, :pt}
```

Note the last example: `canonical_locale_id` preserves the caller's request in canonical syntax (`"pt-BR"` stays `"pt-BR"`), while `resolved_locale_id` is the CLDR locale it resolves to (`:pt`, because Brazilian Portuguese is CLDR's base `pt`) and `matched_locale_id` the configured locale that serves it, the same here since every locale is supported. With `:supported_locales` set to `[:en, :de]`, `"fa"` resolves to `:fa` and is served by `:en`. Locale identity keys off `resolved_locale_id`, data lookup off `matched_locale_id`, and display and round-tripping off `canonical_locale_id`.

### The four id fields

| Field | Content | Example for input `"iw-US"` |
|---|---|---|
| `:requested_locale_id` | The input, verbatim. | `"iw-US"` |
| `:canonical_locale_id` | Canonical syntax: aliases resolved, subtags ordered, neither maximized nor minimized. | `"he-US"` |
| `:resolved_locale_id` | The CLDR locale the request resolves to, as an atom. | `:he` |
| `:matched_locale_id` | The configured locale whose data serves the tag, as an atom. | `:he` |

### Locales CLDR has no data for resolve to root

When the language is valid but CLDR has no data for it, or CLDR has no locale for the script it is written in, the tag resolves to the root locale `:und` rather than to another language's or another script's data:

```elixir
iex> {:ok, tag} = Localize.validate_locale("tlh")
iex> {tag.canonical_locale_id, tag.matched_locale_id}
{"tlh", :und}

iex> {:ok, tag} = Localize.validate_locale("ru-Latn")
iex> {tag.canonical_locale_id, tag.matched_locale_id}
{"ru-Latn", :und}
```

A string that is not a well-formed BCP 47 tag, or whose subtags are not in the CLDR validity sets, returns an error:

```elixir
iex> {:error, error} = Localize.validate_locale("xyzzy")
iex> error.__struct__
Localize.InvalidLocaleError
```

## `-u-` extensions

BCP 47 `-u-` extension keywords — calendar, numbering system, hour cycle, collation, region override, and the rest — are decoded into a `Localize.LanguageTag.U` struct during validation. Formatting functions honour them automatically:

```elixir
iex> {:ok, tag} = Localize.validate_locale("th-u-nu-thai-ca-buddhist")
iex> {tag.locale.nu, tag.locale.ca}
{:thai, :buddhist}

iex> {:ok, tag} = Localize.validate_locale("en-u-hc-h23")
iex> tag.locale.hc
:h23
```

`Localize.LanguageTag.to_string/1` re-encodes the whole tag, extensions included, in canonical order:

```elixir
iex> {:ok, tag} = Localize.validate_locale("th-u-nu-thai-ca-buddhist")
iex> Localize.LanguageTag.to_string(tag)
"th-u-ca-buddhist-nu-thai"
```

### Standalone `-u-` strings

Some interchange formats carry the extension subtags without a full locale identifier. `Localize.LanguageTag.U.parse/1` parses such a string on its own, with or without the leading `u-` singleton, applying the same validation and canonicalization as `validate_locale/1`; `Localize.LanguageTag.U.encode/1` goes back to canonical BCP 47 key/value pairs:

```elixir
iex> {:ok, u} = Localize.LanguageTag.U.parse("ca-gregory-hc-h23")
iex> {u.ca, u.hc}
{:gregorian, :h23}

iex> {:ok, u} = Localize.LanguageTag.U.parse("u-nu-thai")
iex> u.nu
:thai

iex> {:ok, u} = Localize.LanguageTag.U.parse("ca-gregory-hc-h23")
iex> Localize.LanguageTag.U.encode(u)
[{"ca", "gregory"}, {"hc", "h23"}]
```

Note that decoding canonicalizes values (`"gregory"` decodes to `:gregorian`) and encoding restores the BCP 47 spelling.

## Which one do I want?

`Localize.LanguageTag` also exposes `parse/1` and `new/1`, which do progressively less than `validate_locale/1`:

| | `LanguageTag.parse/1` | `LanguageTag.new/1` | `Localize.validate_locale/1` |
|---|---|---|---|
| BCP 47 grammar parse | Yes | Yes | Yes |
| Subtag validity check | Yes | Yes | Yes |
| Alias resolution / canonicalization | Partial (subtag aliases) | Yes | Yes |
| Likely-subtag maximization | No | Yes | Yes |
| `-u-` keyword decoding into `LanguageTag.U` | No | Yes | Yes |
| `resolved_locale_id` | No | Yes | Yes |
| `matched_locale_id`, the configured locale | No | No | Yes |
| Respects `:supported_locales` config | No | No | Yes |
| ETS result cache | No | No | Yes |
| Accepts atoms and `LanguageTag` structs | No (binary only) | No (binary only) | Yes |

```elixir
iex> {:ok, parsed} = Localize.LanguageTag.parse("en-US")
iex> {parsed.script, parsed.matched_locale_id}
{nil, nil}

iex> {:ok, tag} = Localize.LanguageTag.new("zh-TW")
iex> {tag.language, tag.script, tag.territory, tag.resolved_locale_id, tag.matched_locale_id}
{:zh, :Hant, :TW, :"zh-Hant", nil}
```

In short: use `validate_locale/1` unless you have a specific reason not to. `parse/1` is the raw syntactic layer, useful when you need to inspect exactly what the caller wrote before any resolution. `new/1` resolves a tag without consulting the supported locales or the cache, and leaves `matched_locale_id` `nil`: it is what `validate_locale/1` builds on, and suits build tooling that must see every CLDR locale. A validated tag already carries the resolved locale, so reach for `new/1` only where nothing may be negotiated.

## Supported vs available vs known

Localize uses a consistent vocabulary for locale (and other) inventories:

* **known** — the locale-independent CLDR universe, e.g. `Localize.all_locale_ids/0` (~657 locales, or filtered by coverage level with `Localize.all_locale_ids(:modern)`).

* **available** — present in the CLDR release: `Localize.available_locale_id?/1` answers whether an identifier is a CLDR locale id.

* **supported** — what *your application* is configured to serve: `Localize.supported_locales/0` reflects `config :localize, supported_locales: [...]`, falling back to all CLDR locales when unset. When configured, `validate_locale/1` matches only against this list.

```elixir
iex> Localize.available_locale_id?(:en)
true

iex> Localize.available_locale_id?("tlh")
false
```

Restricting `:supported_locales` is the recommended production setup — it bounds locale matching to what you can actually serve and makes `validate_locale/1` resolve near-miss identifiers to your supported set, and anything further away to the default locale. See the [README configuration section](https://hexdocs.pm/localize/readme.html#configuration) for the accepted entry forms (atoms, wildcards, coverage levels, Gettext backends).

## Locale matching

`Localize.LanguageTag.best_match/3` implements the CLDR language matching algorithm directly, for cases like negotiating an `Accept-Language` header against the locales your application ships:

```elixir
iex> Localize.LanguageTag.best_match(:"en-AU", [:en, :"en-GB", :fr])
{:ok, :"en-GB", 3}

iex> Localize.LanguageTag.best_match(:"pt-PT", [:"pt-BR", :es, :fr])
{:ok, :"pt-BR", 5}
```

The score is the CLDR match distance — `0` is exact, small values are regional variants, `50` is another script and `80` another language. The default threshold is `49`, below CLDR's default script distance, as ICU's `LocaleMatcher` takes it; when no supported locale is within it, the first supported locale is returned, as ICU returns its default locale, so list the locale to fall back to first. The root, `und`, matches only a root in the list. Pass an explicit threshold below the default for strict matching:

```elixir
iex> Localize.LanguageTag.best_match(:de, [:en, :de, :fr], 0)
{:ok, :de, 0}

iex> {:error, _} = Localize.LanguageTag.best_match(:ja, [:en, :fr], 20)
```

`Localize.LanguageTag.match_distance/2` returns the raw distance between two locales:

```elixir
iex> Localize.LanguageTag.match_distance("en-AU", "en-GB")
3

iex> Localize.LanguageTag.match_distance("en", "fr")
84
```

## Fallback chains

`Localize.Locale.fallback_chain/2` returns the locales to try, nearest first, when an application keeps its own text by locale, such as a table of translations keyed by language. The chain follows CLDR's parent locales, which are not always the identifier with its last subtag removed: `en-AU` falls back to `en-001` before `en`, and `zh-HK` stays in Traditional Chinese rather than falling back to `zh`.

```elixir
iex> Localize.Locale.fallback_chain("fr-CA")
{:ok, [:"fr-CA", :fr]}

iex> Localize.Locale.fallback_chain("en-AU")
{:ok, [:"en-AU", :"en-001", :en]}

iex> Localize.Locale.fallback_chain("zh-HK")
{:ok, [:"zh-Hant-HK", :"zh-Hant"]}
```

The root locale holds no text of its own, so it is left out. The chain is the same whatever `supported_locales` holds: it names the CLDR locales a locale falls back through, where `Localize.validate_locale/1` chooses which configured locale serves a request, which with only `en` configured is `en` even for `pt-BR`. The `:supported` option keeps only the locales text is kept for:

```elixir
iex> Localize.Locale.fallback_chain("en-AU", supported: [:en, :fr])
{:ok, [:en]}
```

Each locale of a chain is a `resolved_locale_id`, the CLDR locale a request resolves to, so a step names one of an application's own locales when it equals the `resolved_locale_id` of that locale's validated tag. Compare with `resolved_locale_id`, never `matched_locale_id`: with only `en` and `fr` configured, `"pt-BR"` is matched to `:en` but resolves to `:pt`, the step its chain names.

```elixir
iex> languages = ["fr", "pt-BR"]
iex> {:ok, chain} = Localize.Locale.fallback_chain("pt-AO", supported: languages)
iex> for step <- chain, language <- languages, {:ok, tag} <- [Localize.validate_locale(language)], tag.resolved_locale_id == step, do: language
["pt-BR"]
```

Some kinds of CLDR data inherit along parents of their own, which TR35 reads apart from the main ones: collations, grammatical features, plurals and segmentations. The `:component` option gives such a chain, and `Localize.Locale.parent/2` takes it too. Traditional Chinese, whose main parent is the root, takes its collation from `zh`:

```elixir
iex> Localize.Locale.fallback_chain("zh-Hant", component: :collations)
{:ok, [:"zh-Hant", :zh]}

iex> Localize.Locale.fallback_chain("zh-Hant")
{:ok, [:"zh-Hant"]}
```

## Text direction

`Localize.Locale.direction/1` returns whether a locale's text runs left to right or right to left, from its script as CLDR's script metadata records it. It answers for a locale whose data is not installed, and it is what MF2's Default Bidi Strategy reads:

```elixir
iex> Localize.Locale.direction("ar")
{:ok, :rtl}

iex> Localize.Locale.direction("pa-Arab")
{:ok, :rtl}

iex> Localize.Locale.direction(:"en-AU")
{:ok, :ltr}
```
