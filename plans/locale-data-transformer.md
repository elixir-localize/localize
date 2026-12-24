# Locale data transformer

**Status:** planning, 2026-12-24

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

* [ ] **Behaviour** — `Localize.Locale.Transformer` with `transform/4` and its moduledoc: the raw value in the internal format, which with the read paths is not public API; identity for unknown paths; must not raise; must be pure; cost scales with the value; compile-time configuration and the recompile it needs.

* [ ] **Dispatch** — the success-return definition generated once with the transformer as a parameter, instantiated in `Localize.Locale` from `Application.compile_env/3`, at all five provider read sites; the test instance and its tests; a benchmark showing the unconfigured `get/3` unchanged.

* [ ] **Derived caches audited** — each cache built from locale data confirmed to read through `get/3`.

* [ ] **Guide** — a "Transforming locale data" section after "Configurable data providers" in `guides/architecture.md`: configuration, the recompile step, the contract and the example; `:locale_transformer` listed beside `:locale_provider` in the README's configuration section.

* [ ] **Shape and path changes recorded** — a line in `CLDR_UPDATE_INTEGRATION.md`'s release checklist: a change to the stored shape of locale data, or to the path a formatter reads, is recorded in the CHANGELOG, because host transformers depend on both.

* [ ] **Release** — CHANGELOG entry; the release is 1.16.0, as the issue was told, so the CLDR 49.1 section now headed `[1.15.1] — Unreleased` becomes `[1.16.0]`.

## Decisions

* 2026-12-24 — Kip: configuration is read at compile time with `Application.compile_env/3`, and a change needs Localize recompiled.

* 2026-12-24 — Kip: the transformer sees the locale that actually returned the data (the parent or default on a fallback).

* 2026-12-24 — Kip: `transform/4` returns the bare value; it cannot fail a read.

* 2026-12-24 — Kip: the transformer receives the provider's raw value in the internal format, and is a general-purpose hook, not a unit-specific one.
