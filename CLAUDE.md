## Module structure

Every value attribute goes in one block before the first function definition, after any `use`, `import`, `alias` or `require`. A value attribute is a constant the module defines and reads — `@default_timeout 5_000`, `@known_usages [...]`, `@pattern ~r/.../`. Never define one between functions, and keep the comment explaining it with it.

Elixir reads an attribute at the point of use, so a constant defined at line 500 does not exist for any function above it — the compiler rejects `@foo` used before `@foo` is set. A mid-file constant partitions the module invisibly, and moving a function upward later breaks the build with an `undefined module attribute` pointing nowhere near the edit.

Attributes that describe a single definition stay with it and are not covered: `@doc`, `@moduledoc`, `@typedoc`, `@spec`, `@impl`, `@deprecated`, `@dialyzer {:nowarn_function, f: 1}`, `@compile {:inline, f: 1}`. `@type`, `@typep`, `@opaque`, `@callback` and `@enforce_keys` are declarations; keep them near the top unless they read better beside related code.

## Error returns from public API functions

Our objective is to return error tuples that can be both machine readable and can also produce localized human-readable messages.

* The standard non-error return is {:ok, return_value}

* An error return is {:error, MyAppError.exception(bindings)}

* bindings is a keyword list representing the data that will be used to form the exception message

## `with` expressions have no `else` clause

Every function in a `with` pipeline returns `{:ok, value}` or `{:error, exception}` of its own, so an unmatched value falls out of the `with` as the caller's return. An `else` clause means something in the chain returns the wrong shape — a bare `false`, a `nil`, a `:miss`, or an error the caller has to re-tag. Fix the callee, not the call site.

An `else` is also a latent crash: any value no clause matches raises `WithClauseError`. `Localize.Message.format_to_safe_list/3` matched only `ParseError` in its `else` while `parse_and_validate/2` also returned a `FormatError` for a data-model violation, so a duplicate `.local` declaration raised out of a function whose `@spec` promises an error tuple.

The codebase carries none: all 241 pre-existing `else` clauses were removed on 2026-10-11, across `lib`, `data` and `test`. So any `else` is new, and adding one needs agreement for that specific site plus an inline comment giving the reason.

## Exceptions

* Exceptions are stored in the lib/localize/exception directoy

* One exception is defined in one file

### Exception definition

An exception is defined as follows

```elixir
defmodule MyAppError do
  defexception [binding names]

  @impl true
  def exception(bindings) do
    %MyAppError{bindings}
  end
  
  @impl true
  def message(exception struct) do
    Gettext.dpgettext(Localize.Gettext, domain, msgctxt, msgid, bindings)  
  end
end
````

In the example above:

* domain - is always "localize"
* msgctxt - is a string representing which module of Localize we are working on. The main modules are "language_tag", "locale", "number", "datetime", "currency", "unit"
* msgid is the message string in Unicode Message Format 2 format with interpolation of the struct bindings
* bindings - the bindings derived from the struct

### Gettext extraction

Exception modules use `Gettext.dpgettext/5` (the runtime function) because they compile before the Gettext backend is available. This runtime function is invisible to `mix gettext.extract`. To ensure all exception messages appear in `.pot` files for translation, every message string must also be declared in `lib/localize/gettext/messages.ex` using `Gettext.Macros.dpgettext_noop_with_backend/4`. When adding or editing an exception file, always update `messages.ex` to match.

## Data pipeline

When changing the locale data generation pipeline (normalizers in `data/normalize/`, `@required_modules` in `data/locale.ex`, or any transform in `Localize.Data.Locale`), regenerate all locale ETF files to keep them up-to-date:

```bash
mix localize.generate_locales
```

The `:en` and `:und` locale ETFs are the only locales committed to the repository. Other locales are generated on-the-fly in `:dev` and `:test` environments.

The complete CLDR update process — source refresh, generation, conformance review, verification gates, CDN upload, hash manifest, release ordering — is documented in `CLDR_UPDATE_INTEGRATION.md` (the CLDR Update Guide). Consult it before any CLDR-version or data-pipeline work.

## Locales: validate at the public API, thread the `%Localize.LanguageTag{}`, and its locale ids are atoms

A public function takes a locale as a string, an atom or a `%Localize.LanguageTag{}`; all three are fine, in the API and in its docs and tests. What happens next is fixed:

* **The public API validates the locale, once, at entry,** with `Localize.validate_locale/1`. An invalid locale returns `{:error, exception}` there.

* **The `%Localize.LanguageTag{}` is what is threaded through.** Every internal function below the public entry takes the validated tag, trusts it, and passes it on. Internal code never carries a locale as a string, never re-parses or re-validates one, and never builds a string identifier from a tag's parts to look something up.

* **The tag is ALWAYS the argument; the atom is only ever a key.** Pattern match `matched_locale_id` out of the tag only at the exact point the atom is used as a key: a cache key, a store lookup. Never bind it to a variable that is then passed to another function, put in a tuple or put in an options map. `%{matched_locale_id: locale_id} = language_tag` followed by `some_call(..., locale_id, ...)` is the defect, every time: below the public API every locale argument, and every options `:locale`, is the tag. A public function validates its options' `:locale` with `Localize.Utils.Helpers.validate_locale_option/1`, which returns the error at the boundary or the options with the tag in place, so the caller's atom or string never travels down. The skeleton match cache, the plan caches and the locale data reads serve only a tag: on 2026-12-25 five interval paths passed the atom on, and a `ja` `:medium` interval re-ranked every format on each call (82 µs, 13 µs once fixed).

* **`matched_locale_id` and `resolved_locale_id` are always atoms:** `:en`, `:"en-GB"`, `:und`, `:"zh-Hant"`. `matched_locale_id` (named `cldr_locale_id` before 1.12) is the identifier locale data is keyed by, and what `Localize.supported_locales/0` holds; `resolved_locale_id` is the CLDR locale a request resolves to. Internal code that tests for a locale, keys a cache or table by one, or compares two, uses that atom: `:und`, never `"und"`.

* **A check written against the string form silently misses the canonical one.** `best_match/3` kept the root out of matching only as `"und"`, so the `:und` in the supported locales was matched as `en-Latn-US` and `en` resolved to `:und` (#71). Where a function does take a caller's list of locales in more than one form, test every form in one place, the atom first.

* **A string is never made into an atom with `String.to_atom/1`.** `Localize.validate_locale/1` is the only route from a caller's string to a locale id.

* **`mix credo --strict` enforces this** with `Localize.Credo.LocaleAsText` (`credo/checks/locale_as_text.ex`). A site marked `# Known defect, plans/locale-as-text-audit.md: <item>.` is work listed in that plan: fix it and remove the marker, never copy the pattern. Never add a disable for a new site; only the tag parser, canonicaliser and serialiser may carry one, with the reason above it.

## Locale parsing

* When we need to parse or resolve a locale identifier, prefer `Localize.validate_locale/1` over `Localize.LanguageTag.parse/1`. Validation canonicalizes the tag, populates the `LanguageTag.U` struct for `-u-` extensions, resolves likely subtags, and caches the result.

* **`Localize.validate_locale/1` is the resolver; `Localize.LanguageTag.new/1` is called by it and by the constructor chain that must not negotiate, and almost nowhere else.** A validated tag carries both answers: `matched_locale_id` is the configured locale whose data serves it, and `resolved_locale_id` is the CLDR locale its request resolves to, whatever is configured. Code that needs a locale's identity (a parent, a fallback chain, a download, display names in the locale itself) validates and reads `resolved_locale_id`; it does not call `new/1` or re-resolve. `new/1` sets `resolved_locale_id` only and leaves `matched_locale_id` `nil`, which only `validate_locale/1` sets (decided 2026-11-29; the field was `cldr_locale_id` until the rename the same day).

## MessageFormat 2 (MF2) specification

The authoritative, up-to-date MF2 specification for this project is the CLDR repository checkout at:

```
../../cldr/cldr_repo/docs/ldml/tr35-messageFormat.md
```

(Absolute path on Kip's workstation: `/Users/kip/Development/cldr/cldr_repo/docs/ldml/tr35-messageFormat.md`.)

Always consult that file when auditing or extending the MF2 parser, the tree-sitter grammar, or any MF2-related feature — not a web-fetched copy, which may be stale. The `## message.abnf` section (around line 1398) contains the complete formal grammar. The `## Formatting`, `## Errors`, and `## Default Functions` sections are the reference for runtime behaviour.


