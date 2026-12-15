# Language tags: validate, read, compare and change a locale

A locale in Localize is a `%Localize.LanguageTag{}`. Validate it once where it enters the application, pass the tag around, read its fields, compare its atom ids, and change it only through `Localize.LanguageTag`'s own functions. Code that downcases a locale, replaces `_` with `-`, splits it on `-`, joins subtags with `<>`, or compares two locale strings is wrong, however often it seems to work: `pt_BR`, `pt-br`, `pt-BR` and `pt-Latn-BR` are one locale, and only the tag knows that.

## Validate once, at the boundary

`Localize.validate_locale/1` takes a string, an atom or a tag, in BCP 47 or POSIX form, and returns a canonical tag. It is the only route from a caller's text to a locale, and it is safe on untrusted input. Do it where the locale arrives (a header, a URL segment, a form, a database column, a config entry) and nowhere else.

```elixir
{:ok, tag} = Localize.validate_locale("pt_BR")
{tag.canonical_locale_id, tag.resolved_locale_id, tag.matched_locale_id}
#=> {"pt-BR", :pt, :pt}
Localize.validate_locale("not a locale")
#=> {:error, %Localize.InvalidLocaleError{locale_id: "not a locale"}}
Localize.validate_locale(:"")
#=> {:error, %Localize.InvalidLocaleError{locale_id: ""}}
```

Use the other constructors only for what they are for: `Localize.LanguageTag.new/1` makes a valid tag without negotiating it against `supported_locales` (it leaves `:matched_locale_id` `nil`), and `Localize.LanguageTag.parse/1` checks syntax only. Never build a tag with a struct literal or update one with `%{tag | ...}`: that skips the canonicalization and the derived fields every other function trusts.

## Read a tag, don't parse its text

| Field | Holds | Example for `"zh-TW"`, all locales configured |
|---|---|---|
| `:requested_locale_id` | the text as given | `"zh-TW"` |
| `:canonical_locale_id` | canonical BCP 47, as asked for | `"zh-TW"` |
| `:resolved_locale_id` | the CLDR locale the request resolves to, whatever is configured | `:"zh-Hant"` |
| `:matched_locale_id` | the configured locale whose data serves it | `:"zh-Hant"` |
| `:language`, `:script`, `:territory` | subtags with likely subtags added | `:zh`, `:Hant`, `:TW` |
| `:locale` | the `-u-` keywords, a `Localize.LanguageTag.U` struct | `tag.locale.ca` |

The subtag fields are maximized, so `en` has `:US` as its territory. To know which subtags the caller actually wrote, ask for them; to know the territory a locale means for regional data, ask for that, which honours `-u-rg-`:

```elixir
{tag.language, tag.script, tag.territory}
#=> {:pt, :Latn, :BR}
Localize.LanguageTag.requested_subtags(tag)
#=> {:ok, {:pt, nil, :BR, []}}
Localize.Territory.territory_from_locale(tag)
#=> {:ok, :BR}
Localize.LanguageTag.to_string(tag)
#=> "pt-BR"
```

`to_string/1` is for display and for storage, never for comparing or for taking apart.

A validated root is maximized like any tag, so its fields read `en-Latn-US`. Ask whether a tag is the root rather than comparing a field or an id with `:und`:

```elixir
{:ok, root} = Localize.validate_locale("und")
{root.language, Localize.LanguageTag.root_locale?(root)}
#=> {:en, true}
```

## Compare tags by their atom ids

Two locales are the same when their `:resolved_locale_id` atoms are equal (their identity) or their `:matched_locale_id` atoms are (the data that serves them). Validate both sides first, then compare atoms:

```elixir
{:ok, a} = Localize.validate_locale("en_US")
{:ok, b} = Localize.validate_locale("EN-us")
a.resolved_locale_id == b.resolved_locale_id
#=> true
```

Key a cache, a map or an ETS table by one of those atoms, never by a locale string. A list of supported locales held as strings is validated entry by entry before it is compared with anything. A column that stores locales in its own text form (say lower-case `pt-br`) is read back through `validate_locale/1`; never downcase a tag to match it.

## Change a tag through its API

`Localize.LanguageTag.put_locale_keyword/3` sets a `-u-` keyword (a calendar, hour cycle, numbering system, collation, currency or region override) and rebuilds the canonical id; `nil` removes one. A value the key does not take is an error, not a raise:

```elixir
{:ok, en_us} = Localize.validate_locale("en-US")
{:ok, h23} = Localize.LanguageTag.put_locale_keyword(en_us, :hc, :h23)
Localize.LanguageTag.to_string(h23)
#=> "en-US-u-hc-h23"
Localize.Time.to_string(~T[14:30:00], locale: h23)
#=> {:ok, "14:30:00"}
{:ok, plain} = Localize.LanguageTag.put_locale_keyword(h23, :hc, nil)
Localize.LanguageTag.to_string(plain)
#=> "en-US"
Localize.LanguageTag.put_locale_keyword(en_us, :hc, :h25)
#=> {:error, %Localize.InvalidSubtagError{key: "hc", value: :h25, reason: nil}}
```

A user in the US who wants British regional conventions (week start, measurement, currency) keeps their language and gets a region override, `-u-rg-`:

```elixir
{:ok, gb_region} = Localize.LanguageTag.put_locale_keyword(en_us, :rg, :GB)
Localize.LanguageTag.to_string(gb_region)
#=> "en-US-u-rg-gbzzzz"
Localize.Territory.territory_from_locale(gb_region)
#=> {:ok, :GB}
Localize.Calendar.first_day_for_locale(gb_region)
#=> {:ok, 1}
```

There is no function that swaps a tag's language or territory, by design: a different language is a different locale, so validate the locale the user chose. Do not assemble one from parts (`"#{language}-#{territory}"`).

## Parents and fallback chains

`Localize.Locale.parent/2` returns the parent CLDR gives a locale, which is often not the truncated identifier: `en-AU` falls back to `en-001`, `pt-AO` to `pt-PT`. The parent is a validated tag (its subtag fields are maximized, so read `:resolved_locale_id` or `:canonical_locale_id` for the locale it names), it carries the child's `-u-` keywords, and the root `und` has none:

```elixir
{:ok, parent} = Localize.Locale.parent("en-AU")
parent.resolved_locale_id
#=> :"en-001"
{:ok, parent} = Localize.Locale.parent("pt-AO")
parent.resolved_locale_id
#=> :"pt-PT"
{:ok, parent} = Localize.Locale.parent("fr-CA-u-ca-buddhist")
Localize.LanguageTag.to_string(parent)
#=> "fr-u-ca-buddhist"
Localize.Locale.parent("und")
#=> {:error, %Localize.NoParentError{locale: "und"}}
```

A string is read as written; a validated tag is read as its `:resolved_locale_id`. So the string `"zh-TW"` has the parent `zh`, while a validated `zh-TW`, which resolves to `zh-Hant`, has the root as its parent: Traditional Chinese does not inherit from `zh`, whose script is Simplified.

```elixir
{:ok, parent} = Localize.Locale.parent("zh-TW")
parent.resolved_locale_id
#=> :zh
{:ok, zh_tw} = Localize.validate_locale("zh-TW")
{:ok, parent} = Localize.Locale.parent(zh_tw)
parent.resolved_locale_id
#=> :und
```

`Localize.Locale.fallback_chain/2` is the list of keys to try when an application keeps its own text by locale (translations, content, templates): the locale's CLDR locale and each parent, nearest first, as atoms. It resolves against every CLDR locale, not `supported_locales`, so the chain is a stable set of keys whatever the app is configured for; the root is left out. Pass `:supported` to keep only the locales the app has text for:

```elixir
Localize.Locale.fallback_chain("fr-CA")
#=> {:ok, [:"fr-CA", :fr]}
Localize.Locale.fallback_chain("es-PY")
#=> {:ok, [:"es-PY", :"es-419", :es]}
Localize.Locale.fallback_chain("zh-TW")
#=> {:ok, [:"zh-Hant"]}
Localize.Locale.fallback_chain("en-AU", supported: [:en, :fr])
#=> {:ok, [:en]}
Localize.Locale.fallback_chain("tlh")
#=> {:ok, []}
```

Each step is a `:resolved_locale_id`. To find which of the app's own locale keys a step names, compare it with the key's validated `:resolved_locale_id`, never `:matched_locale_id`: with `supported_locales: [:en, :fr]`, `"pt-BR"` is matched to `:en` but resolves to `:pt`, the step its chain names.

```elixir
languages = ["fr", "pt-BR"]
{:ok, chain} = Localize.Locale.fallback_chain("pt-AO", supported: languages)
for step <- chain, language <- languages, {:ok, tag} <- [Localize.validate_locale(language)], tag.resolved_locale_id == step, do: language
#=> ["pt-BR"]
```

Never build a chain by trimming subtags off a string: that gives `zh-TW` → `zh` (the wrong script) and `pt-AO` → `pt` (skipping `pt-PT`). `:component` gives the chain for a kind of data with parents of its own (`:collations`, `:plurals`, `:segmentations`, `:grammatical_features`).

## Negotiating against the locales you ship

`Localize.LanguageTag.best_match/3` runs CLDR language matching and returns the supported entry in the form you gave it (an atom for atoms, a string for strings, a tag for tags) with its distance:

```elixir
Localize.LanguageTag.best_match("en-AU", [:en, :"en-GB", :fr])
#=> {:ok, :"en-GB", 3}
```

Pass the result straight to `validate_locale/1` or `put_locale/1`; never downcase or rewrite it to match a stored form.

## Gettext locale names

A Gettext backend names its locales POSIX-style (`pt_BR`). Map a Localize locale to the backend's locale with `Localize.Locale.gettext_locale_id/2`, which validates both sides and matches them as tags, and turn a Gettext name into a tag with `validate_locale/1`, which reads POSIX names. Set the Localize locale and derive Gettext's from it, not the other way round:

```elixir
{:ok, locale} = Localize.validate_locale(user_choice)
{:ok, _tag} = Localize.put_locale(locale)
{:ok, gettext_locale} = Localize.Locale.gettext_locale_id(locale, MyApp.Gettext)
Gettext.put_locale(MyApp.Gettext, gettext_locale)
```

## Review checklist: never treat a locale as text

* **`String.downcase/1` or `String.upcase/1` of a locale** — compare `:resolved_locale_id` atoms of validated tags instead.

* **`String.replace(locale, "_", "-")`** — `validate_locale/1` reads POSIX names; `gettext_locale_id/2` maps the other way.

* **`String.split(locale, "-")` or interpolating subtags** — read `:language`, `:script`, `:territory`, `requested_subtags/1` or `territory_from_locale/1`.

* **`locale in ["en", "pt-br"]` or `==` between locale strings** — validate both sides, compare atoms.

* **A map or ETS table keyed by a locale string** — key it by `:resolved_locale_id` or `:matched_locale_id`.

* **`String.to_atom/1` on a locale** — `validate_locale/1` is the only route from text to a locale id.

* **`%Localize.LanguageTag{...}` or `%{tag | ...}`** — use the constructors and `put_locale_keyword/3`.

* **Trimming subtags to fall back** — use `fallback_chain/2` or `parent/2`.
