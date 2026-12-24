# Locale data transformer

**Status:** implemented (v1.16.0), 2026-12-25

Implemented; only the release task is open. The status becomes implemented when 1.16.0 ships.

Localize gains one optional, general-purpose hook: a host-supplied transformer module that sits between the configured locale provider and the callers of `Localize.Locale.get/3`. It is called after every successful provider read, with the provider's arguments and the raw value it returned, and the value it returns is what the caller gets. Any house rule about CLDR data, in any subsystem, becomes host code instead of a formatting option or a configuration flag: no-break spaces in unit, currency or interval patterns, a preferred quotation mark, a replaced display name, a corrected pattern for one locale. [Issue #73](https://github.com/elixir-localize/localize/issues/73), the space between a number and its unit, is the first use and serves below as an example only; nothing in the design is specific to it.

## The contract

* **One behaviour, one callback.** `Localize.Locale.Transformer` declares `@callback transform(locale, keys, options, value) :: term()`. The first three arguments are those the provider's `get/3` was called with; `value` is what it returned inside `{:ok, value}`. The callback returns the value to give the caller, unwrapped.

* **The raw value, in Localize's internal format** (Kip, 2026-12-24). The transformer receives the value exactly as the provider returns it: no conversion, normalisation or public view is put between them. Patterns arrive in their stored, often pre-parsed, shapes (a unit pattern is `[0, " μg"]`, not CLDR's `{0} μg`), and a subtree arrives as the nested map it is stored as. A transformer is therefore written against the internal data format and the key paths Localize reads, and is coupled to both. Neither is public API: either can change with any release or data version. The moduledoc says so, and a release that changes the shape of stored data or the path a formatter reads records it in the CHANGELOG. The transformer returns a value in the same shape, since Localize reads it as if it came from the provider.

* **Success only.** The transformer runs when the provider returns `{:ok, value}`, and never on `{:error, _}`. An error passes through untouched, so the transformer never has to tell a miss from a hit.

* **After every successful provider read.** `get/3` reaches the provider at five sites in `lib/localize/locale.ex`: the hot no-options clause, the options clause, the retry after a load, the parent walk of `:fallback`, and `:fallback_to_default`. Each success return gets the call, and only those; `get!/3` inherits it through `get/3`. `load/2`, `loaded?/1` and `store/2` are not reads and are not transformed.

* **Identity by default.** The transformer is called for every path, including Localize's own internal reads such as `[:name]` in `Localize.Locale.data_locale_id/1`. It must return the value unchanged for a path it does not handle. The behaviour's moduledoc says so first, and the example shows the catch-all clause.

* **It must not raise and must be pure.** A transformer runs on every formatting path, so a raise is a 500 in the host's render path, and a result that depends on anything but its arguments breaks the caches Localize keeps of data derived from locale data (below). Localize does not wrap the call in a `try`; the moduledoc states the obligation.

## Dispatch and its cost

Measured on the mise toolchain (OTP 29.2.1), one million calls each, warm `:en`:

| Operation | Time per call |
|---|---|
| `Localize.Locale.get/2`, any path | 150 ns |
| `Application.get_env(:localize, key)` | 38 ns |
| `:persistent_term.get(key, nil)` | 25 ns |

A read is about 150 ns, so a runtime check of the configuration on every read is a 17% (`:persistent_term`) to 25% (`Application.get_env`) tax on the path #67 made fast, paid by every host that never configures a transformer. The options:

* **Compile-time configuration (decided, Kip 2026-12-24).** `config :localize, :locale_transformer, MyApp.LocaleTransformer`, read once with `Application.compile_env(:localize, :locale_transformer)`. With no transformer the five success returns compile to exactly today's code, `{:ok, _} = ok -> ok`, so the unconfigured cost is zero by construction, not by measurement. With one, each becomes `{:ok, value} -> {:ok, Transformer.transform(locale, keys, options, value)}` against a literal module: a remote call of a few nanoseconds plus the transformer's own work. Mix records the value and refuses to boot a release whose runtime configuration differs from what Localize was compiled with, so a stale build cannot silently ignore a changed transformer. A host that changes it runs `mix deps.compile localize --force`; the moduledoc and the guide say so.

* **Runtime configuration, read from `:persistent_term`.** Written once when the application starts, never rewritten (rule 14 allows write-once static data). It costs 25 ns per read when unconfigured, and can be changed without recompiling Localize. Rejected for the cost, which falls on every host.

* **`Application.get_env/3` per read.** 38 ns per read. Rejected.

So that the suite can prove the configured path without a second build of Localize, the success-return code is generated from one quoted definition that takes the transformer module as a parameter. `Localize.Locale` instantiates it with the compile-time value; a test module instantiates it with a test transformer and runs the same `get/3` cases through both, checking that each of the five sites calls the transformer with the arguments its provider read received, that an error is never passed to it, and that the unconfigured instance's success clause is the bare `ok` return.

## Which locale the transformer sees

On the parent walk and on `:fallback_to_default`, the provider is called with a parent or default locale id, not the caller's locale. "The same arguments as the access module" then means the transformer sees the id of the locale whose data it is transforming. Decided (Kip, 2026-12-24): the transformer sees the locale that actually returned the data. The value it is given is that locale's data, and a host rule keyed by language follows the data, not the request.

## What a transformer costs

The hook costs nothing when unconfigured and a few nanoseconds to call when configured. What the transformer does with the value is the host's cost, and it scales with the size of the value, which is whatever path the calling formatter reads. Some reads are single strings (`[:delimiters, :quotation_start, :default]`); some are large subtrees read whole and picked from, such as `[:units]` (705 strings in `en`, read today on every `Localize.Unit.to_string/2`, which takes about 10 µs; [plans/unit-data-reads.md](unit-data-reads.md) narrows that read to the units a format writes, in the same release). A transformer that rewrites every string of a large subtree on every read will dominate the format that triggered it. The moduledoc says so, and advises transformers to match the paths they change precisely, to return any other value untouched, and to keep the work on a matched value proportional to what they change.

Narrowing a read is an internal change like any other, made where it pays for itself in the unconfigured path, and recorded in the CHANGELOG because transformers match on paths. The unit reads are narrowed for their own sake (Kip, 2026-12-24), before this hook ships.

## Derived caches

Localize caches some data computed from locale data, for example the unit name index in `Localize.Unit.NameIndex`. With a compile-time transformer the configuration cannot change while the system runs, so a cache built from transformed values stays correct. Each such cache is still audited, to confirm it is built from `get/3` and not from a direct read of the provider's store, which would bypass the transformer and leave the cache disagreeing with what the formatters read.

## Example

The guide shows the shape of a transformer with one worked case, the no-break space of issue #73, written against the narrowed unit read of [plans/unit-data-reads.md](unit-data-reads.md):

```elixir
defmodule MyApp.LocaleTransformer do
  @behaviour Localize.Locale.Transformer

  @impl true
  def transform(_locale, [:units, style, _category, _unit], _options, unit_formats)
      when style in [:short, :long] do
    narrow_unit_spaces(unit_formats)
  end

  def transform(_locale, _keys, _options, value) do
    value
  end
end
```

`narrow_unit_spaces/1` maps each stored plural pattern `[0, " μg"]` to `[0, "\u202Fμg"]`, touching only the space after the placeholder, and leaves `:display_name` alone. The guide uses the example to show the identity clause and the internal format, not as a recommended fix to ship.

## Tasks

* [ ] **Release** — 1.16.0: `mix.exs`, the CHANGELOG date and the release checks. The CHANGELOG section is already retitled `[1.16.0] — Unreleased` with the entry.

### Done

* [x] **Behaviour** — `Localize.Locale.Transformer` (`lib/localize/locale/transformer.ex`) with `transform/4` and the contract in its moduledoc. 2026-12-25.

* [x] **Dispatch** — `Localize.Locale.Reads.define/1` generates `get/3` and its read chain with the transformer as a parameter; `Localize.Locale` passes `Application.compile_env(:localize, :locale_transformer)`, and with none the success return is an inlined identity. `test/localize/locale/transformer_test.exs` instantiates it with recording and example transformers; removing the call at any one of the five sites fails a test. Unconfigured `get/3` unchanged within noise (110–121 ns before, 110–118 after). A scratch build configured with the unit example formats every unit path through the real `Localize.Locale.get/3`. 2026-12-25.

* [x] **Derived caches audited** — the unit name index, language names by subtags, the lexicon's currency strings and the decimal and date-time pattern caches all read through `get/3`; nothing reads the provider's store directly. One edge: when a locale cannot be loaded, the loader stores a parent's data under the requested id, so the transformer sees the requested id with the parent's data. 2026-12-25.

* [x] **Guide** — its own guide, `guides/transforming_locale_data.md` (Kip called it "the new transformer guide"), in the Advanced group, with the guillemet example and Kip's unit-space example corrected (below); a paragraph in `guides/architecture.md`; `:locale_transformer` in the README configuration. 2026-12-25.

* [x] **Shape and path changes recorded** — Phase 5 step 1 of `CLDR_UPDATE_INTEGRATION.md`. 2026-12-25.

## Decisions

* 2026-12-24 — Kip: configuration is read at compile time with `Application.compile_env/3`, and a change needs Localize recompiled.

* 2026-12-24 — Kip: the transformer sees the locale that actually returned the data (the parent or default on a fallback).

* 2026-12-24 — Kip: `transform/4` returns the bare value; it cannot fail a read.

* 2026-12-24 — Kip: the transformer receives the provider's raw value in the internal format, and is a general-purpose hook, not a unit-specific one.

* 2026-12-25 — Kip: the `locale` argument is always the id atom of the locale whose data the value is (a tag's `matched_locale_id`, a name resolved as the provider resolved it), not the form the provider was given, so a rule for one locale matches one value.

* 2026-12-25 — Kip's unit-space example raised on every short and long unit format (`fn … end |> Map.new()` pipes the function into `Map.new/1`) and on compound patterns, which `[:units, style, _category, _unit]` also matches, for want of a clause without `:nominative`; it changed the nominative case only and set an unused `@nnbsp`. The guide's version maps every case, passes other values through and uses U+202F, which the issue asked for.

* 2026-12-25 — Kip: read time only, no load-time transformer for now. A read-time transformer costs a function call where it does not match and its own work where it does (the unit-space example is 0.3–1 µs on a unit format of about 5 µs, which calls it on every format; cached formats call it once per cache fill); memoising transformed values is ruled out, since locale × unit path is no small fixed key set for `:persistent_term` and an ETS read copies the value out at about the cost it saves. A load-time transformer would run once per locale and see the whole tree, but it makes the entire stored shape a contract that every internal reshaping breaks, a mistake fails or corrupts the whole locale rather than one value, and a wrong string traces back to a transform that ran long before on thousands of keys. If a need appears, add an optional `transform_locale/2` callback to the same behaviour, called in `load_and_store` after the hash check and before storing, so it works with every provider, documented as transforming a stored shape that changes between releases.
