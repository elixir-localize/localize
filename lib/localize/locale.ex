defmodule Localize.Locale do
  @moduledoc """
  Locale utility functions for resolution, validation, and
  per-locale data access.

  ## Locale data

  Per-locale CLDR data (number formats, calendar patterns,
  territory names, etc.) is loaded on demand via a configurable
  data provider and cached in `:persistent_term`. The default
  provider is `Localize.Locale.Provider.PersistentTerm`.

  * `load/2` — loads raw locale data from the provider.

  * `get/2` — retrieves a specific data key for a locale.

  ## Locale resolution

  * `parent/2` — returns the TR35 parent locale (e.g.,
    `:"en-AU"` → `:"en-001"`, `:en` → `:und`), for main data or for
    a component with parents of its own, such as collations.

  * `matched_locale_id_from/1` — resolves a language tag, atom, or string
    to its canonical CLDR locale identifier atom, returning an error
    for inputs that are not valid CLDR locales.

  * `gettext_locale_id/2` — finds the best matching locale among
    a Gettext backend's known locales.

  * `direction/1` — the direction a locale's text is written in,
    `:ltr` or `:rtl`, from its script.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.LanguageTag
  alias Localize.Locale.Inheritance
  alias Localize.Locale.Provider
  alias Localize.SupplementalData

  # The coverage levels CLDR ranks locales by, lowest first.
  @coverage_levels [:basic, :moderate, :modern]

  # The kinds of data CLDR's `parentLocales` gives parents of their own,
  # `:main` being every kind without parents of its own.
  @inheritance_components [:main, :collations, :grammatical_features, :plurals, :segmentations]

  @typedoc "A BCP 47 language subtag as an atom."
  @type language :: atom() | nil

  @typedoc "A BCP 47 script subtag as an atom."
  @type script :: atom() | nil

  @typedoc "A BCP 47 region/territory subtag as an atom."
  @type territory :: atom() | nil

  @typedoc "A locale identifier as an atom."
  @type locale_id :: atom()

  @typedoc """
  A kind of locale data with parents of its own in CLDR's
  `parentLocales`, or `:main` for every other kind.
  """
  @type inheritance_component ::
          :main | :collations | :grammatical_features | :plurals | :segmentations

  # ── Display names ────────────────────────────────────────────

  @doc """
  Returns the localized display name for a locale identifier.

  Formats a locale identifier or language tag into a
  human-readable display name using the CLDR locale display
  name algorithm (e.g., `"en-AU"` → `"English (Australia)"`).

  ### Arguments

  * `locale` is a locale identifier string, atom, or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is the locale to use for formatting. The default
    is `Localize.get_locale()`.

  * `:prefer` is `:standard` or `:short`. The default is
    `:standard`.

  ### Returns

  * `{:ok, name}` where `name` is the localized display name.

  * `{:error, exception}` if the locale cannot be resolved.

  ### Examples

      iex> Localize.Locale.display_name("en-AU")
      {:ok, "English (Australia)"}

      iex> Localize.Locale.display_name("zh-Hant")
      {:ok, "Chinese (Traditional)"}

  """
  @spec display_name(LanguageTag.t() | String.t() | atom(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  defdelegate display_name(locale, options \\ []), to: Localize.Locale.LocaleDisplay

  @doc """
  Same as `display_name/2` but raises on error.

  ### Arguments

  * `locale` is a locale identifier string, atom, or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * See `display_name/2` for the supported options.

  ### Returns

  * The localized display name as a string.

  * Raises an exception if the locale cannot be resolved.

  ### Examples

      iex> Localize.Locale.display_name!("en-AU")
      "English (Australia)"

  """
  @spec display_name!(LanguageTag.t() | String.t() | atom(), Keyword.t()) :: String.t()
  defdelegate display_name!(locale, options \\ []), to: Localize.Locale.LocaleDisplay

  # ── Locale inheritance ────────────────────────────────────────

  @doc """
  Return the parent locale of the given locale.

  Implements locale inheritance as
  [TR35](https://www.unicode.org/reports/tr35/tr35.html#Parent_Locales)
  defines it, in this order:

  * CLDR's `parentLocales` names the parent where it is not the
    truncation: `en-AU` → `en-001`, `pt-AO` → `pt-PT`, `nb` → `no`.

  * A language and a script that is not the language's likely script,
    with no territory or variant, has the root as its parent: `sr-Latn`,
    `zh-Hant` and `ru-Latn`. TR35 applies this rule to every such
    locale, not only to the ones CLDR lists.

  * Otherwise the last subtag is removed: `fr-CA` → `fr`,
    `zh-Hant-TW` → `zh-Hant`, `en` → `und`.

  A string, an atom or a parsed tag is read as written, never with the
  likely subtags added. A tag made by `Localize.validate_locale/1` or
  `Localize.LanguageTag.new/1` is read as its `:resolved_locale_id`, the
  CLDR locale its request resolves to whatever `supported_locales` holds, so a
  validated `zh-TW` falls back from `zh-Hant`, whose data it uses, not
  from `zh`. A tag whose data is the root's has the root as its parent.

  Extensions (`-u-` and `-t-`) are transferred from the child to the
  parent so that calendar, numbering system, and other preferences are
  preserved across the inheritance chain. The parent carries the CLDR
  locale its own subtags resolve to, never the child's.

  ### Arguments

  * `locale` is a `%Localize.LanguageTag{}` struct, or a BCP 47
    locale identifier string or atom.

  * `options` is a keyword list of options.

  ### Options

  * `:component` is the kind of data whose parent is wanted. CLDR gives
    `:collations`, `:grammatical_features`, `:plurals` and
    `:segmentations` parents of their own, read on their own and
    without the non-likely-script rule, as TR35 says: `zh-Hant` takes
    its collation data from `zh` although its main parent is the root.
    The default is `:main`, for every other kind of data.

  ### Returns

  * `{:ok, parent_tag}` where `parent_tag` is a
    `%Localize.LanguageTag{}` struct representing the parent locale, or

  * `{:error, Localize.NoParentError.exception(locale: locale)}` if the locale
    is the root locale (`und`) which has no parent, or

  * `{:error, Localize.InvalidLocaleError.exception(locale_id: locale)}` if
    the locale is not a valid locale identifier, or

  * `{:error, Localize.InvalidValueError.exception(value: component)}` if
    `:component` is not one of the components.

  ### Examples

      iex> {:ok, parent} = Localize.Locale.parent("en-AU")
      iex> parent.language
      :en
      iex> parent.territory
      :"001"

      iex> {:ok, parent} = Localize.Locale.parent("en")
      iex> parent.language
      :und

      iex> {:ok, parent} = Localize.Locale.parent("ru-Latn")
      iex> parent.language
      :und

      iex> {:ok, parent} = Localize.Locale.parent("zh-Hant", component: :collations)
      iex> Localize.LanguageTag.to_string(parent)
      "zh"

  """
  @spec parent(LanguageTag.t() | String.t() | atom(), Keyword.t()) ::
          {:ok, LanguageTag.t()} | {:error, Exception.t()}
  def parent(locale, options \\ [])

  # A struct built by hand can carry fields of the wrong shape, which are
  # reported as an invalid locale rather than raised on.
  def parent(%LanguageTag{} = language_tag, options) when is_keyword_list(options) do
    with {:ok, component} <- inheritance_component(options),
         {:ok, tag} <- LanguageTag.validate_fields(language_tag) do
      tag_parent(tag, component)
    end
  end

  def parent(locale_id, options) when is_binary(locale_id) and is_keyword_list(options) do
    with {:ok, canonical} <- canonical_tag(locale_id) do
      parent(canonical, options)
    end
  end

  def parent(locale_id, options)
      when is_atom(locale_id) and not is_nil(locale_id) and is_keyword_list(options) do
    parent(Atom.to_string(locale_id), options)
  end

  def parent(_locale, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def parent(locale, _options) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  # A locale that does not parse is an invalid locale, as
  # `Localize.validate_locale/1` reports it, whatever the parser's reason.
  defp canonical_tag(locale_id) do
    case LanguageTag.parse(locale_id) do
      {:ok, parsed} -> canonicalized(parsed, locale_id)
      {:error, _reason} -> invalid_locale(locale_id)
    end
  end

  defp canonicalized(parsed, locale_id) do
    case LanguageTag.canonicalize(parsed) do
      {:ok, canonical} -> {:ok, canonical}
      {:error, _reason} -> invalid_locale(locale_id)
    end
  end

  defp invalid_locale(locale_id) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale_id)}
  end

  defp inheritance_component(options) do
    component = Keyword.get(options, :component, :main)

    if component in @inheritance_components do
      {:ok, component}
    else
      {:error,
       Localize.InvalidValueError.exception(
         value: component,
         expected: :component,
         allowed_values: @inheritance_components
       )}
    end
  end

  defp tag_parent(
         %LanguageTag{language: :und, script: nil, territory: nil, language_variants: []} = _tag,
         _component
       ) do
    {:error, Localize.NoParentError.exception(locale: "und")}
  end

  # A tag whose data is root's but whose subtags are not has root as its
  # parent. A validated `und` carries the subtags likely-subtag
  # resolution gives it, `en-Latn-US`, so dropping them would walk
  # English data from the root locale.
  defp tag_parent(%LanguageTag{matched_locale_id: :und} = tag, _component) do
    {:ok, transfer_extensions(root_tag(), tag)}
  end

  defp tag_parent(%LanguageTag{} = tag, component) do
    with {:ok, identity} <- inherited_identity(tag) do
      parent =
        identity
        |> Inheritance.parent(component)
        |> with_matched_locale_id()
        |> transfer_extensions(tag)

      {:ok, parent}
    end
  end

  # The locale a tag inherits as. A validated tag's subtags are the
  # maximized request, `az-Latn-AZ` for `az`, and truncating them named
  # `az`'s own child `az-Latn` as its parent, so a validated tag is read
  # as the CLDR locale its request resolves to: its `resolved_locale_id`,
  # or, for a tag that carries a configured locale but no resolved one,
  # the locale resolved again. It is never read from `:matched_locale_id`,
  # which can name a configured locale (`en` for `pt-BR`); reading it sent a
  # walk through `supported_locales` round in a cycle. Each step goes up the
  # CLDR chain, so a walk ends. A parsed tag is read as written.
  defp inherited_identity(%LanguageTag{resolved_locale_id: locale_id})
       when not is_nil(locale_id) do
    identity_of(locale_id)
  end

  defp inherited_identity(%LanguageTag{matched_locale_id: nil} = tag) do
    {:ok, tag}
  end

  defp inherited_identity(%LanguageTag{} = tag) do
    with {:ok, %LanguageTag{resolved_locale_id: locale_id}} <- cldr_tag(tag) do
      identity_of(locale_id)
    end
  end

  defp identity_of(locale_id) do
    with {:ok, parsed} <- LanguageTag.parse(Atom.to_string(locale_id)) do
      LanguageTag.canonicalize(parsed)
    end
  end

  # A parent names the CLDR locale its subtags resolve to, found through
  # the cached validation of its canonical string, so that no caller has to
  # validate the tag itself, which matches it against every CLDR locale and
  # took about 20 ms a step.
  defp with_matched_locale_id(%LanguageTag{} = parent) do
    case parent |> LanguageTag.to_string() |> Localize.validate_locale() do
      {:ok, %LanguageTag{matched_locale_id: matched_locale_id}} ->
        %{parent | matched_locale_id: matched_locale_id}

      {:error, _unknown} ->
        parent
    end
  end

  @doc """
  Return the parent locale of the given language tag, or raise.

  Same as `parent/2` but returns the parent `t:Localize.LanguageTag.t/0`
  directly on success or raises the error exception on failure.

  ### Arguments

  * `locale` is a `%Localize.LanguageTag{}` struct, or a BCP 47
    locale identifier string or atom.

  * `options` is a keyword list of options.

  ### Options

  * `:component` is the kind of data whose parent is wanted, as for
    `parent/2`. The default is `:main`.

  ### Returns

  * A `%Localize.LanguageTag{}` representing the parent locale.

  * Raises the error `parent/2` returns.

  ### Examples

      iex> parent = Localize.Locale.parent!("en-AU")
      iex> parent.language
      :en

  """
  @spec parent!(LanguageTag.t() | String.t() | atom(), Keyword.t()) ::
          LanguageTag.t() | no_return()
  def parent!(locale, options \\ []) do
    case parent(locale, options) do
      {:ok, tag} -> tag
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Returns a locale's fallback chain: the CLDR locale and each of its parents, in the order to try them.

  An application that keeps text by locale, such as a table of translations keyed by language, looks a key up in each locale of the chain until one has it: `fr-CA` then `fr`, or `en-AU` then `en-001` then `en`. The chain follows CLDR's parent locales, which are not always the truncation of the identifier: `pt-AO` falls back to `pt-PT` before `pt`, and `zh-Hant-HK` to `zh-Hant`, never to `zh`, whose script differs.

  The locale is resolved against every CLDR locale, and its chain is that CLDR locale's: `es-PY` and `es-Latn-PY` both resolve to `es-PY` and give `[:"es-PY", :"es-419", :es]`. So the chain is the same whatever Localize is configured for: `pt-BR` gives `[:pt]` even where `Localize.validate_locale/1`, which chooses the configured locale to serve a request from, would answer `en`. A chain is therefore a stable set of keys to store and look up text by; use `:supported` to keep only the locales text is kept for. The root locale, `und`, holds no text of its own and is left out, so a locale that resolves to it gives an empty chain.

  Each step up is `parent/2`'s. The chains of all CLDR locales are built once for each component, on first use, and kept in `:persistent_term` (about 40 KiB each). A CLDR locale id atom is then looked up directly; any other locale is resolved first.

  ### Arguments

  * `locale` is a locale identifier string or atom, or a `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:component` is the kind of data the chain is for, as `parent/2` takes it: `:collations`, `:grammatical_features`, `:plurals` or `:segmentations` follow the parents CLDR gives that kind of data, on their own, so `yue`'s collation chain is `[:yue, :"zh-Hant", :zh]`. The default is `:main`.

  * `:supported` is a list of locales to keep, as locale identifier atoms or strings or `t:Localize.LanguageTag.t/0`, so a chain lists only the locales text is kept for. Each entry is resolved as the locale is, an atom as much as a string, so `:en_GB` keeps `:"en-GB"` and `:"pt-BR"` keeps `:pt`. An entry that is not a valid locale is ignored. The default is `nil`, which keeps the whole chain.

  ### Returns

  * `{:ok, chain}`, where `chain` is a list of CLDR locale id atoms, nearest first, or

  * `{:error, Localize.InvalidLocaleError.t()}` when `locale` is not a valid locale, or

  * `{:error, exception}` when an option is not valid.

  ### Examples

      iex> Localize.Locale.fallback_chain("fr-CA")
      {:ok, [:"fr-CA", :fr]}

      iex> Localize.Locale.fallback_chain("en-AU")
      {:ok, [:"en-AU", :"en-001", :en]}

      iex> Localize.Locale.fallback_chain("zh-HK")
      {:ok, [:"zh-Hant-HK", :"zh-Hant"]}

      iex> Localize.Locale.fallback_chain("en-AU", supported: [:en, :fr])
      {:ok, [:en]}

  """
  @doc since: "1.10.0"
  @spec fallback_chain(LanguageTag.t() | String.t() | atom(), Keyword.t()) ::
          {:ok, [atom()]} | {:error, Exception.t()}
  def fallback_chain(locale, options \\ [])

  def fallback_chain(nil, options) when is_list(options) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: "nil")}
  end

  def fallback_chain(locale, options) when is_list(options) do
    with {:ok, component} <- inheritance_component(options),
         {:ok, supported} <- chain_supported(Keyword.get(options, :supported)),
         chains = locale_chains(component),
         {:ok, locale_id} <- chain_locale_id(locale, chains) do
      chain = Map.get(chains, locale_id, [locale_id])
      {:ok, keep_supported(chain, supported)}
    end
  end

  def fallback_chain(_locale, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  # A CLDR locale id atom is its own chain's key; anything else is
  # resolved to the CLDR locale it names.
  defp chain_locale_id(locale, chains) when is_map_key(chains, locale) do
    {:ok, locale}
  end

  defp chain_locale_id(locale, _chains) do
    with {:ok, tag} <- cldr_tag(locale) do
      {:ok, tag.resolved_locale_id}
    end
  end

  # The chain of every CLDR locale for a component, built on first use by
  # walking `Localize.Locale.Inheritance.parent/2` from each CLDR locale, as
  # `parent/2` does, and keeping the steps that are CLDR locales. A chain is
  # walked from the locale id, never from a tag's maximized subtags: that
  # walk took `az` (`az-Latn-AZ`) to its child `az-Latn`. Every atom in it is
  # a CLDR locale id, so no atom is made.
  defp locale_chains(component) do
    key = {__MODULE__, :locale_chains, component}

    case :persistent_term.get(key, nil) do
      nil -> store_locale_chains(key, component)
      chains -> chains
    end
  end

  defp store_locale_chains(key, component) do
    tags = Map.new(SupplementalData.all_locale_ids(), &{&1, id_tag(&1)})

    by_subtags =
      Map.new(tags, fn {locale_id, tag} -> {LanguageTag.subtags_key(tag), locale_id} end)

    chains =
      Map.new(tags, fn {locale_id, tag} ->
        {locale_id, id_chain(locale_id, tag, component, by_subtags)}
      end)

    :persistent_term.put(key, chains)
    chains
  end

  # A CLDR locale id is CLDR's own, always a valid locale name.
  defp id_tag(locale_id) do
    locale_id
    |> Atom.to_string()
    |> LanguageTag.parse!()
    |> LanguageTag.canonicalize!()
  end

  defp id_chain(:und, _tag, _component, _by_subtags) do
    []
  end

  defp id_chain(locale_id, tag, component, by_subtags) do
    [locale_id | parent_ids(Inheritance.parent(tag, component), component, by_subtags)]
  end

  # The CLDR locales on the way up from a parent, the root left out.
  defp parent_ids(
         %LanguageTag{language: :und, script: nil, territory: nil},
         _component,
         _by_subtags
       ) do
    []
  end

  defp parent_ids(%LanguageTag{} = parent, component, by_subtags) do
    above = parent_ids(Inheritance.parent(parent, component), component, by_subtags)

    case Map.fetch(by_subtags, LanguageTag.subtags_key(parent)) do
      {:ok, locale_id} -> [locale_id | above]
      :error -> above
    end
  end

  defp keep_supported(chain, nil) do
    chain
  end

  defp keep_supported(chain, supported) do
    Enum.filter(chain, &MapSet.member?(supported, &1))
  end

  defp chain_supported(nil) do
    {:ok, nil}
  end

  defp chain_supported(supported) when is_list(supported) do
    ids =
      Enum.flat_map(supported, fn locale ->
        case supported_locale_id(locale) do
          {:ok, locale_id} -> [locale_id]
          {:error, _exception} -> []
        end
      end)

    {:ok, MapSet.new(ids)}
  end

  defp chain_supported(supported) do
    {:error,
     Localize.InvalidValueError.exception(
       value: supported,
       expected: "a list of locales for the :supported option"
     )}
  end

  # A supported entry is compared by the CLDR locale it names, an atom as
  # much as a string: `:en_GB` is `:"en-GB"` and `:"pt-BR"` is `:pt`.
  defp supported_locale_id(nil) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: "nil")}
  end

  defp supported_locale_id(locale) do
    with {:ok, tag} <- cldr_tag(locale) do
      {:ok, tag.resolved_locale_id}
    end
  end

  @doc false
  # The CLDR locale whose data a provider loads, stores and reads for a
  # locale. A CLDR locale id names its own data, supported or not, so
  # `load_and_store(:fa)` loads Persian; anything else is resolved by
  # `matched_locale_id_from/1` to the locale that serves it. Resolving `:fa`
  # that way, when `fa` was not a supported locale, loaded the default
  # locale's data and stored it as `:fa`'s.
  @spec data_load_locale_id(term()) :: {:ok, atom()} | {:error, Exception.t()}
  def data_load_locale_id(locale) do
    if LanguageTag.cldr_locale_id?(locale) do
      {:ok, locale}
    else
      matched_locale_id_from(locale)
    end
  end

  @doc false
  # The locale names are written in. It is validated, and where negotiation
  # chose another language's locale because the language asked for is not a
  # supported locale, the CLDR locale it names is used instead if its data
  # has been loaded (`load_and_store/2`), so a language switcher can name
  # each language in itself. Nothing is loaded here: a locale chosen by a
  # caller never brings new data into memory. The validated tag carries the
  # locale its request resolves to, so nothing is resolved again.
  @spec display_locale(LanguageTag.t() | atom() | String.t()) ::
          {:ok, LanguageTag.t()} | {:error, Exception.t()}
  def display_locale(locale) do
    with {:ok, validated} <- Localize.validate_locale(locale) do
      {:ok, served_display_locale(validated)}
    end
  end

  defp served_display_locale(
         %LanguageTag{matched_locale_id: served, resolved_locale_id: resolved} = validated
       )
       when served != resolved and not is_nil(resolved) do
    if loaded?(resolved) do
      LanguageTag.put_matched_locale_id(validated, resolved)
    else
      validated
    end
  end

  defp served_display_locale(%LanguageTag{} = validated) do
    validated
  end

  # The tag of a locale with the CLDR locale it names, resolved against
  # every CLDR locale rather than the ones Localize is configured for, so a
  # chain and its keys are the same whatever `supported_locales` holds.
  # `Localize.validate_locale/1` answers which configured locale should
  # serve a request, which may be another language's (`pt-BR` is `en` with
  # only `en` and `fr` configured), so it is not used here. A validated tag
  # is resolved again from the locale it was asked for.
  @doc false
  @spec cldr_tag(term()) :: {:ok, LanguageTag.t()} | {:error, Exception.t()}
  def cldr_tag(%LanguageTag{canonical_locale_id: canonical}) when is_binary(canonical) do
    new_cldr_tag(canonical)
  end

  def cldr_tag(%LanguageTag{} = tag) do
    tag
    |> Map.put(:matched_locale_id, nil)
    |> LanguageTag.to_string()
    |> new_cldr_tag()
  end

  def cldr_tag(locale) when is_atom(locale) and not is_nil(locale) do
    locale
    |> Atom.to_string()
    |> new_cldr_tag()
  end

  def cldr_tag(locale) when is_binary(locale) do
    new_cldr_tag(locale)
  end

  def cldr_tag(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: inspect(locale))}
  end

  # A locale that does not parse is an invalid locale, as
  # `Localize.validate_locale/1` reports it, whatever the parser's reason.
  defp new_cldr_tag(locale_id) do
    case LanguageTag.new(locale_id) do
      {:ok, tag} -> {:ok, tag}
      {:error, _reason} -> invalid_locale(locale_id)
    end
  end

  @doc """
  Returns the direction in which a locale's text is written.

  The direction is that of the locale's script, as CLDR's script
  metadata records it. A locale that names no script takes the one
  CLDR's likely subtags give it, so `ar`, `ur` and `pa-Arab` are
  right to left and `pa` is left to right. The answer does not depend
  on which locales are configured, so it is given for a locale whose
  data is not installed. A language CLDR has no script for, such as
  `tlh`, is left to right.

  ### Arguments

  * `locale` is a locale identifier string or atom, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, :ltr}` or `{:ok, :rtl}`, or

  * `{:error, exception}` when `locale` is not a valid locale.

  ### Examples

      iex> Localize.Locale.direction("ar")
      {:ok, :rtl}

      iex> Localize.Locale.direction(:"en-AU")
      {:ok, :ltr}

      iex> Localize.Locale.direction("pa-Arab")
      {:ok, :rtl}

  """
  @spec direction(LanguageTag.t() | String.t() | atom()) ::
          {:ok, :ltr | :rtl} | {:error, Exception.t()}
  def direction(locale) do
    with {:ok, tag} <- Localize.validate_locale(locale),
         {:ok, expanded} <- LanguageTag.add_likely_subtags(tag) do
      {:ok, script_direction(expanded.script)}
    end
  end

  defp script_direction(script) do
    if script in SupplementalData.rtl_scripts() do
      :rtl
    else
      :ltr
    end
  end

  # The root locale, as a tag that names itself.
  defp root_tag do
    {:ok, parsed} = LanguageTag.parse("und")
    {:ok, canonical} = LanguageTag.canonicalize(parsed)
    %{canonical | matched_locale_id: :und}
  end

  # Transfer extensions from child to parent so that preferences like
  # calendar, numbering system, etc. are preserved.
  defp transfer_extensions(%LanguageTag{} = parent, %LanguageTag{} = child) do
    updated = %{
      parent
      | locale: child.locale,
        transform: child.transform,
        canonical_locale_id: nil
    }

    canonical_id = LanguageTag.to_string(updated)
    %{updated | canonical_locale_id: canonical_id}
  end

  # ── Utility functions ─────────────────────────────────────────

  @doc """
  Convert a POSIX locale identifier to a BCP 47 locale identifier
  by replacing underscores with hyphens.

  Deprecated: a locale is resolved as a language tag, never rewritten
  as text. `Localize.validate_locale/1` and
  `Localize.LanguageTag.new/1` take a POSIX name such as `"pt_BR"` as
  it is.

  ### Arguments

  * `locale_id` is a string locale identifier, potentially
    in POSIX format using underscores.

  ### Returns

  * A string with underscores replaced by hyphens.

  ### Examples

  Resolve the POSIX name instead:

      iex> {:ok, tag} = Localize.validate_locale("en_AU")
      iex> tag.matched_locale_id
      :"en-AU"

  """
  @deprecated "Use Localize.validate_locale/1, which takes a POSIX name such as \"pt_BR\" as it is"
  @spec locale_id_from_posix(String.t()) :: String.t() | {:error, Exception.t()}
  def locale_id_from_posix(locale_id) when is_binary(locale_id) do
    # Deprecated, and kept as it was for existing callers until 2.0.
    # credo:disable-for-next-line Localize.Credo.LocaleAsText
    String.replace(locale_id, "_", "-")
  end

  def locale_id_from_posix(locale_id),
    do: {:error, Localize.InvalidLocaleError.exception(locale_id: locale_id)}

  @doc """
  Build a locale identifier string from its component parts.

  Assembles a BCP 47 locale identifier from language, script,
  territory, and variant subtags, omitting nil components.

  Deprecated: a locale is never built or looked up as text. Resolve the
  identifier with `Localize.validate_locale/1` or
  `Localize.LanguageTag.new/1` and work with the tag's subtags;
  `Localize.LanguageTag.to_string/1` gives a tag's text where text is the
  output.

  ### Arguments

  * `language` is a language subtag (string or atom).

  * `script` is an optional script subtag (string, atom, or nil).

  * `territory` is an optional territory subtag (string, atom, or nil).

  * `variants` is a list of variant subtag strings.

  ### Returns

  * A BCP 47 locale identifier string.

  ### Examples

  Resolve the identifier as a tag instead:

      iex> {:ok, tag} = Localize.LanguageTag.new("zh-Hant-TW")
      iex> {tag.language, tag.script, tag.territory}
      {:zh, :Hant, :TW}

  """
  @deprecated "Resolve the locale with Localize.validate_locale/1 or Localize.LanguageTag.new/1 and use its subtags"
  @spec locale_id_from(language(), script(), territory(), [String.t()]) ::
          String.t() | {:error, Exception.t()}
  def locale_id_from(language, script, territory, variants)
      when (is_atom(language) or is_binary(language)) and (is_atom(script) or is_binary(script)) and
             (is_atom(territory) or is_binary(territory)) do
    with {:ok, variants} <- variant_strings(variants, []) do
      [to_string(language)]
      |> maybe_append(script)
      |> maybe_append(territory)
      |> Kernel.++(variants)
      |> Enum.join("-")
    end
  end

  def locale_id_from(language, script, territory, variants) do
    {:error,
     Localize.InvalidValueError.exception(
       value: [language, script, territory, variants],
       expected: "language, script and territory subtags and a list of variants"
     )}
  end

  defp maybe_append(parts, nil), do: parts
  defp maybe_append(parts, value), do: parts ++ [to_string(value)]

  defp variant_strings([], strings), do: {:ok, Enum.reverse(strings)}

  defp variant_strings([variant | rest], strings) when is_atom(variant) or is_binary(variant),
    do: variant_strings(rest, [to_string(variant) | strings])

  defp variant_strings(variants, _strings),
    do: {:error, Localize.Utils.Helpers.invalid_value(variants, "a list of variant subtags")}

  # ── Provider API ───────────────────────────────────────────────

  @doc """
  Returns the default locale data provider module.

  ### Returns

  * The module implementing `Localize.Locale.Provider`.

  ### Examples

      iex> Localize.Locale.default_provider()
      Localize.Locale.Provider.PersistentTerm

  """
  @spec default_provider() :: module()
  def default_provider do
    Application.get_env(:localize, :locale_provider, Localize.Locale.Provider.PersistentTerm)
  end

  @doc """
  Loads locale data for the given locale.

  Delegates to the configured provider module to find and retrieve
  locale data.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:provider` is the module implementing `Localize.Locale.Provider`
    to use. The default is `default_provider/0`.

  ### Returns

  * `{:ok, locale_data}` where `locale_data` is a map of the locale's
    CLDR data.

  * `{:error, Localize.UnknownLocaleError.t()}` if the locale is not
    recognized.

  * `{:error, Localize.InvalidValueError.t()}` if `options` is not a
    keyword list or `:provider` is not a provider module.

  ### Examples

      iex> {:ok, locale_data} = Localize.Locale.load(:en)
      iex> is_map(locale_data)
      true

  """
  @spec load(Provider.locale(), Keyword.t()) ::
          {:ok, map()} | {:error, Exception.t()}
  def load(locale, options \\ [])

  def load(locale, options) when is_keyword_list(options) do
    provider = Keyword.get(options, :provider, default_provider())

    with :ok <- validate_provider(provider) do
      provider.load(locale)
    end
  end

  def load(_locale, options), do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  @doc """
  Stores locale data in the provider's backing store.

  Delegates to the configured provider module to persist locale data.

  ### Arguments

  * `locale_id` is a locale identifier atom.

  * `locale_data` is a map of locale data to store.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:provider` is the module implementing `Localize.Locale.Provider`
    to use. The default is `default_provider/0`.

  ### Returns

  * `:ok` on success.

  * `{:error, reason}` on failure, including a `locale_id` that is not
    an atom or `locale_data` that is not a map.

  ### Examples

      iex> {:ok, locale_data} = Localize.Locale.load(:en)
      iex> Localize.Locale.store(:en, locale_data)
      :ok

  """
  @spec store(locale_id(), map(), Keyword.t()) ::
          :ok | {:error, term()}
  def store(locale_id, locale_data, options \\ [])

  def store(locale_id, locale_data, options)
      when is_atom(locale_id) and is_map(locale_data) and is_keyword_list(options) do
    provider = Keyword.get(options, :provider, default_provider())

    with :ok <- validate_provider(provider) do
      provider.store(locale_id, locale_data)
    end
  end

  def store(_locale_id, _locale_data, options) when not is_keyword_list(options),
    do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  def store(locale_id, locale_data, _options) when is_atom(locale_id),
    do: {:error, Localize.Utils.Helpers.invalid_value(locale_data, "a map of locale data")}

  def store(locale_id, _locale_data, _options),
    do: {:error, Localize.Utils.Helpers.invalid_value(locale_id, "a locale identifier atom")}

  @doc """
  Loads and stores locale data if it has not already been loaded.

  This is a convenience function that checks whether the locale
  data is already available and, if not, delegates to the configured
  provider to load and store it. Subsequent calls for the same
  locale are no-ops.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:provider` is the module implementing `Localize.Locale.Provider`
    to use. The default is `default_provider/0`.

  ### Returns

  * `:ok` if the locale data is already loaded or was successfully
    loaded and stored.

  * `{:error, Localize.UnknownLocaleError.t()}` if the locale data
    could not be loaded.

  ### Examples

      iex> Localize.Locale.load_and_store(:en)
      :ok

  """
  @spec load_and_store(Provider.locale(), Keyword.t()) ::
          :ok | {:error, Exception.t()}
  def load_and_store(locale, options \\ [])

  def load_and_store(locale, options) when is_keyword_list(options) do
    Localize.Locale.Loader.load_and_store(locale, options)
  end

  def load_and_store(_locale, options),
    do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  @doc """
  Returns whether locale data has been loaded and is available.

  Delegates to the configured provider module to check availability.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:provider` is the module implementing `Localize.Locale.Provider`
    to use. The default is `default_provider/0`.

  ### Returns

  * `true` if the locale data has been loaded and stored.

  * `false` otherwise.

  ### Examples

      iex> Localize.Locale.load_and_store(:en)
      :ok
      iex> Localize.Locale.loaded?(:en)
      true

  """
  @spec loaded?(Provider.locale(), Keyword.t()) :: boolean()
  def loaded?(locale, options \\ [])

  def loaded?(locale, options) when is_keyword_list(options) do
    provider = Keyword.get(options, :provider, default_provider())
    validate_provider(provider) == :ok and provider.loaded?(locale)
  end

  def loaded?(_locale, _options), do: false

  @doc false
  # A `:provider` option must name a module implementing
  # `Localize.Locale.Provider`. The exported-function check is a BIF, so
  # the per-call cost is negligible; a module not loaded yet is loaded first.
  @spec validate_provider(term()) :: :ok | {:error, Exception.t()}
  def validate_provider(provider) when is_atom(provider) do
    if function_exported?(provider, :loaded?, 1) or
         (Code.ensure_loaded?(provider) and function_exported?(provider, :loaded?, 1)) do
      :ok
    else
      {:error, invalid_provider(provider)}
    end
  end

  def validate_provider(provider), do: {:error, invalid_provider(provider)}

  defp invalid_provider(provider) do
    Localize.InvalidValueError.exception(
      value: provider,
      expected: "a module implementing Localize.Locale.Provider",
      context: "the :provider option"
    )
  end

  @doc """
  Retrieves a value from locale data by following a list of access keys.

  Delegates to the configured provider module to navigate the locale
  data map.

  The provider is read first and the locale is loaded only if that read
  does not resolve, since an already-loaded locale is by far the common
  case and confirming that it is loaded costs more than the read. A
  locale that is not yet loaded therefore pays one extra read, as does a
  key path that is genuinely absent.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  * `keys` is a list of keys to traverse in the locale data map. An
    empty list is the locale's data itself, and a key below a value that
    is not a map is a path that does not resolve.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:provider` is the module implementing `Localize.Locale.Provider`
    to use. The default is `default_provider/0`.

  * `:fallback` is a boolean. When `true`, if the requested key path
    is not found in the given locale, parent locales are searched
    according to the CLDR locale inheritance chain. The default is
    `false`.

  * `:fallback_to_default` controls a final-step fallback after any
    `:fallback` parent walk. Accepts:

    * `false` (the default) — disabled.

    * `true` — use the application default locale
      (`Localize.default_locale/0`).

    * an atom, string, or `t:Localize.LanguageTag.t/0` — use that
      specific locale. The value is resolved through
      `Localize.validate_locale/1`; an invalid value returns
      `{:error, exception}` immediately.

    Composes with `:fallback` — set both to walk parents and then
    try the chosen locale.

  ### Returns

  * `{:ok, value}` if the key path resolves to a value.

  * `{:error, reason}` if the key path cannot be resolved, or `keys`,
    `options` or `:provider` is not valid.

  ### Examples

      iex> {:ok, names} = Localize.Locale.get(:en, [:locale_display_names])
      iex> is_map(names)
      true

      iex> Localize.Locale.get(:en, [:delimiters, :quotation_start, :default])
      {:ok, "“"}

  """
  @spec get(Provider.locale(), list(), Keyword.t()) ::
          {:ok, term()} | {:error, term()}
  def get(locale, keys, options \\ [])

  # A read with no options is the common one and every formatter's hot
  # path (#67): it goes straight to the default provider, with no option
  # handling and no fallback to resolve, and loads the locale only on a
  # miss.
  def get(locale, keys, []) when is_list(keys) do
    provider = default_provider()

    with :ok <- validate_provider(provider) do
      case provider.get(locale, keys, []) do
        {:ok, _} = ok -> ok
        {:error, _} -> load_and_retry(locale, keys, provider, [], false, nil)
      end
    end
  end

  def get(locale, keys, options) when is_list(keys) and is_keyword_list(options) do
    {provider, options} = Keyword.pop_lazy(options, :provider, &default_provider/0)
    {fallback?, options} = Keyword.pop(options, :fallback, false)
    {fallback_to_default, options} = Keyword.pop(options, :fallback_to_default, false)

    with {:ok, default_fallback_id} <- resolve_default_fallback(fallback_to_default),
         :ok <- validate_provider(provider) do
      # Read first and load only on a miss. The overwhelmingly common
      # case is a locale that is already loaded, and checking that it is
      # loaded costs more than the read itself.
      case provider.get(locale, keys, options) do
        # Hot path: a successful lookup returns directly, paying neither
        # the load check nor the fallback dispatch.
        {:ok, _} = ok ->
          ok

        {:error, _} ->
          load_and_retry(locale, keys, provider, options, fallback?, default_fallback_id)
      end
    end
  end

  def get(_locale, _keys, options) when not is_keyword_list(options),
    do: {:error, Localize.Utils.Helpers.invalid_options(options)}

  def get(_locale, keys, _options),
    do: {:error, Localize.Utils.Helpers.invalid_value(keys, "a list of keys")}

  @doc """
  Retrieves a value from locale data, raising on error.

  Same as `get/3` but returns the value directly on success or raises
  the error exception on failure.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  * `keys` is a list of keys to traverse in the locale data map.

  * `options` is a keyword list of options. See `get/3` for supported
    options.

  ### Options

  * See `get/3` for the supported options.

  ### Returns

  * The value at the requested key path.

  ### Examples

      iex> Localize.Locale.get!(:en, [:delimiters, :quotation_start, :default])
      "“"

  """
  @spec get!(Provider.locale(), list(), Keyword.t()) :: term() | no_return()
  def get!(locale, keys, options \\ []) do
    case get(locale, keys, options) do
      {:ok, value} ->
        value

      {:error, %_{} = exception} ->
        raise exception

      {:error, other} ->
        raise ArgumentError, inspect(other)
    end
  end

  @doc """
  Returns the id of the locale whose data is loaded for a locale.

  When a locale has no data, the loader stores the data of a parent locale or
  of `:en` in its place (see
  `Localize.Locale.Provider.load_with_fallback/2`). Language rules, such as
  plural rules and day period rules, must then come from the locale of that
  data, so that they agree with its text. Territory preferences, such as the
  currency and the first day of the week, still come from the requested
  locale.

  ### Arguments

  * `locale` is a locale identifier atom or a `t:Localize.LanguageTag.t/0`.

  ### Returns

  * The locale identifier atom of the loaded data. It is the CLDR locale id
    of `locale` unless its data came from a fallback.

  * Raises if the locale data cannot be loaded.

  ### Examples

      iex> Localize.Locale.data_locale_id(:"de-CH")
      :"de-CH"

  """
  @spec data_locale_id(Provider.locale()) :: locale_id()
  def data_locale_id(locale), do: get!(locale, [:name])

  # An error from the optimistic read in `get/3` is ambiguous: a provider
  # reports a locale that is not loaded and a key path that is absent as
  # the same `ItemNotFoundError`. Load the locale and read again before
  # conceding the miss to the fallbacks. A locale that was already loaded
  # makes the load a no-op and the second read returns the same error,
  # which is the price of the cheaper hit path.
  @spec load_and_retry(Provider.locale(), list(), module(), Keyword.t(), boolean(), atom() | nil) ::
          {:ok, term()} | {:error, term()}
  defp load_and_retry(locale, keys, provider, options, fallback?, default_fallback_id) do
    with :ok <- load_and_store(locale, provider: provider) do
      case provider.get(locale, keys, options) do
        {:ok, _} = ok ->
          ok

        {:error, _} = error ->
          try_fallbacks(error, locale, keys, provider, options, fallback?, default_fallback_id)
      end
    end
  end

  # Dispatch table for the `:fallback` and `:fallback_to_default`
  # option combinations. The clause heads encode the policy so the
  # bodies stay one or two lines each; the hot success path in `get/3`
  # never reaches this function.

  # Parent-chain walk requested. Walk, then maybe try the default
  # locale if the walk also misses.
  defp try_fallbacks(
         {:error, %Localize.ItemNotFoundError{}},
         locale,
         keys,
         provider,
         options,
         true,
         default_fallback_id
       ) do
    locale
    |> fallback_through_parents(keys, provider, options)
    |> maybe_fallback_to_default(locale, default_fallback_id, keys, provider, options)
  end

  # No parent walk, but `:fallback_to_default` is set — try the
  # default locale directly.
  defp try_fallbacks(
         {:error, %Localize.ItemNotFoundError{}},
         locale,
         keys,
         provider,
         options,
         false,
         default_fallback_id
       )
       when not is_nil(default_fallback_id) do
    try_default_locale(locale, default_fallback_id, keys, provider, options)
  end

  # Either a non-`ItemNotFoundError` (load failure, etc.) or
  # `ItemNotFoundError` with no fallback options enabled — propagate
  # the error unchanged.
  defp try_fallbacks({:error, _} = error, _locale, _keys, _provider, _options, _fb, _df_id),
    do: error

  # Final step after a parent-chain walk: only try the default locale
  # when the walk produced a not-found AND a default-fallback id is
  # set. Any other walk outcome (success, load error) propagates.
  defp maybe_fallback_to_default(
         {:error, %Localize.ItemNotFoundError{}},
         locale,
         default_fallback_id,
         keys,
         provider,
         options
       )
       when not is_nil(default_fallback_id) do
    try_default_locale(locale, default_fallback_id, keys, provider, options)
  end

  defp maybe_fallback_to_default(result, _locale, _df_id, _keys, _provider, _options),
    do: result

  # Resolve the `:fallback_to_default` option to a locale id atom (or
  # nil when the option is disabled). Strings and atoms are run through
  # `Localize.validate_locale/1`, which performs no provider key-path
  # lookups, so this cannot recurse back into `get/3`.
  @spec resolve_default_fallback(boolean() | atom() | String.t() | Localize.LanguageTag.t()) ::
          {:ok, atom() | nil} | {:error, Exception.t()}
  defp resolve_default_fallback(false), do: {:ok, nil}
  defp resolve_default_fallback(true), do: matched_locale_id_from(Localize.default_locale())

  defp resolve_default_fallback(locale) do
    with {:ok, tag} <- Localize.validate_locale(locale) do
      matched_locale_id_from(tag)
    end
  end

  # Try the resolved fallback locale as a final step. Returns an
  # ItemNotFoundError referencing the *original* locale so callers see a
  # consistent error identity regardless of which locale was actually
  # visited last. Load errors against the fallback locale propagate.
  @spec try_default_locale(Provider.locale(), atom(), list(), module(), Keyword.t()) ::
          {:ok, term()} | {:error, term()}
  defp try_default_locale(original_locale, fallback_id, keys, provider, options) do
    with {:ok, original_id} <- data_load_locale_id(original_locale) do
      if fallback_id == original_id do
        {:error, Localize.ItemNotFoundError.exception(locale: original_id, keys: keys)}
      else
        get_from_default_locale(fallback_id, original_id, keys, provider, options)
      end
    end
  end

  # Load the fallback locale and read `keys` from it, rewriting any
  # not-found error to reference the originally requested locale.
  @spec get_from_default_locale(atom(), atom(), list(), module(), Keyword.t()) ::
          {:ok, term()} | {:error, term()}
  defp get_from_default_locale(fallback_id, original_id, keys, provider, options) do
    with :ok <- load_and_store(fallback_id, provider: provider) do
      default_locale_result(provider.get(fallback_id, keys, options), original_id, keys)
    end
  end

  defp default_locale_result({:ok, _} = ok, _original_id, _keys), do: ok

  defp default_locale_result({:error, %Localize.ItemNotFoundError{}}, original_id, keys) do
    {:error, Localize.ItemNotFoundError.exception(locale: original_id, keys: keys)}
  end

  defp default_locale_result({:error, _} = error, _original_id, _keys), do: error

  # Look `keys` up in each locale the data inherits from, nearest first.
  # Each is loaded through the same provider before being read. The
  # not-found error returned at the end references the originally requested
  # locale, not the deepest parent walked.
  @spec fallback_through_parents(Provider.locale(), list(), module(), Keyword.t()) ::
          {:ok, term()} | {:error, term()}
  defp fallback_through_parents(original_locale, keys, provider, options) do
    with {:ok, original_id} <- data_load_locale_id(original_locale) do
      original_id
      |> data_parents()
      |> find_in_parents(original_id, keys, provider, options)
    end
  end

  # The locales a locale's data inherits from: its fallback chain without
  # itself, kept to the supported locales, whose data is the data installed,
  # then the root, which is always supported. Each parent is named by the
  # chain, never validated against `supported_locales`, which negotiates
  # it, so a parent the application does not support is skipped rather than
  # replaced by a neighbour.
  @doc false
  @spec data_parents(locale_id()) :: [locale_id()]
  def data_parents(:und) do
    []
  end

  def data_parents(locale_id) do
    supported = Localize.supported_locales()

    parents =
      case fallback_chain(locale_id) do
        {:ok, [^locale_id | parents]} -> parents
        _other -> []
      end

    Enum.filter(parents, &(&1 in supported)) ++ [:und]
  end

  defp find_in_parents([], original_id, keys, _provider, _options) do
    {:error, Localize.ItemNotFoundError.exception(locale: original_id, keys: keys)}
  end

  defp find_in_parents([parent_id | rest], original_id, keys, provider, options) do
    with :ok <- load_and_store(parent_id, provider: provider) do
      case provider.get(parent_id, keys, options) do
        {:error, %Localize.ItemNotFoundError{}} ->
          find_in_parents(rest, original_id, keys, provider, options)

        result ->
          result
      end
    end
  end

  # ── CLDR Locale ID resolution ────────────────────────────────────────

  @doc """
  Returns the matched locale id of any locale input: the configured
  locale whose data serves it, as `Localize.validate_locale/1` matches it
  against the supported locales.

  A `locale_id` is by definition a valid CLDR locale, so any input
  that cannot be resolved via `Localize.validate_locale/1` is
  returned as an error rather than coerced to a fresh atom. This
  is the boundary that bounds atom-table growth from untrusted
  locale inputs.

  Pre-validated `t:Localize.LanguageTag.t/0` structs — those whose
  `:matched_locale_id` is already populated — take a fast path that
  skips re-validation. Everything else routes through
  `Localize.validate_locale/1`.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, locale_id}` where `locale_id` is the validated tag's
    `matched_locale_id`, an atom.

  * `{:error, exception}` if the locale cannot be validated.

  ### Examples

      iex> Localize.Locale.matched_locale_id_from(:en)
      {:ok, :en}

      iex> Localize.Locale.matched_locale_id_from("en-AU")
      {:ok, :"en-AU"}

      iex> {:ok, parsed} = Localize.LanguageTag.parse("fr")
      iex> Localize.Locale.matched_locale_id_from(parsed)
      {:ok, :fr}

  """
  @spec matched_locale_id_from(LanguageTag.t() | atom() | String.t() | term()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def matched_locale_id_from(%LanguageTag{matched_locale_id: locale_id})
      when not is_nil(locale_id) do
    {:ok, locale_id}
  end

  # A root tag (`und` with no script/territory/variants) maps to `:und`
  # unconditionally. Running it through likely-subtag resolution via
  # `validate_locale/1` would maximize it back to e.g. `en-Latn-US` or,
  # if the tag carries `-u-` extensions copied from a child during
  # parent-chain walking, to whichever locale the extensions bias it
  # toward — creating a cycle where the parent chain never terminates.
  def matched_locale_id_from(%LanguageTag{
        language: :und,
        script: nil,
        territory: nil,
        language_variants: []
      }) do
    {:ok, :und}
  end

  # Same reasoning for the bare root locale however it is spelled. `root` is
  # BCP-47's legacy identifier for `und` and CLDR treats the two as the same
  # locale, so both resolve here rather than through `validate_locale/1`,
  # which would maximize them.
  #
  # The string forms matter as much as the atoms. `matched_locale_id_from("und")`
  # used to fall through to `validate_locale/1` and come back `:en`, while
  # `matched_locale_id_from(:und)` returned `:und` — the same locale resolving two
  # ways depending on whether the caller happened to hold an atom. Anything
  # asking for root explicitly wants root's own (empty) data, not English.
  def matched_locale_id_from(input) do
    if LanguageTag.root_locale?(input) do
      {:ok, :und}
    else
      validated_matched_locale_id(input)
    end
  end

  defp validated_matched_locale_id(input) do
    case Localize.validate_locale(input) do
      {:ok, %LanguageTag{matched_locale_id: matched}} when not is_nil(matched) ->
        {:ok, matched}

      {:ok, %LanguageTag{}} ->
        {:error, Localize.InvalidLocaleError.exception(locale_id: inspect(input))}

      {:error, _} = error ->
        error
    end
  end

  @doc """
  Returns the matched locale id of any locale input.

  Deprecated: this is the earlier name of `matched_locale_id_from/1`,
  which it calls, and is removed in Localize 2.0.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * What `matched_locale_id_from/1` returns.

  ### Examples

      iex> Localize.Locale.cldr_locale_id_from(:en)
      {:ok, :en}

  """
  @spec cldr_locale_id_from(LanguageTag.t() | atom() | String.t() | term()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def cldr_locale_id_from(locale) do
    matched_locale_id_from(locale)
  end

  # ── Gettext integration ────────────────────────────────────────

  @doc """
  Returns the best-matching Gettext locale for a given locale
  identifier.

  The locale and each of the backend's Gettext locale names (such as
  `"pt_BR"`) are validated with `Localize.validate_locale/1`, and the
  locale is matched against those tags by
  `Localize.LanguageTag.best_match/3` within
  `Localize.LanguageTag.default_distance/0`. So `:"en-AU"` matches a
  Gettext locale `"en"`, while a language the backend has no catalogue
  for matches none, rather than the backend's first locale.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  * `gettext_backend` is a module that uses `Gettext` (e.g.,
    `MyApp.Gettext`). It must respond to
    `Gettext.known_locales/1`.

  ### Returns

  * `{:ok, gettext_locale}` where `gettext_locale` is a string
    from the Gettext backend's known locales.

  * `{:error, exception}` if the locale is not valid, or no Gettext
    locale of the backend is within the default distance of it.

  ### Examples

      iex> Localize.Locale.gettext_locale_id(:en, Localize.Gettext)
      {:error,
       %Localize.UnknownLocaleError{
         locale_id: "en"
       }}

  """
  @spec gettext_locale_id(LanguageTag.t() | atom() | String.t(), module()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def gettext_locale_id(locale, gettext_backend) when is_atom(gettext_backend) do
    with {:ok, known} <- known_gettext_locales(gettext_backend),
         {:ok, tag} <- Localize.validate_locale(locale) do
      cached_gettext_locale_id(tag, known)
    end
  end

  def gettext_locale_id(_locale, gettext_backend), do: invalid_gettext_backend(gettext_backend)

  # A web application calls this on every request and matching costs about
  # 18 µs, so a match is cached. The key is the requested locale's canonical
  # tag and the backend's known locales, not the backend module, so a backend
  # recompiled with other locales cannot be served a stale match.
  defp cached_gettext_locale_id(%LanguageTag{canonical_locale_id: canonical} = tag, known) do
    key = {:localize, :gettext_locale_id, canonical, known}

    case Localize.FormatCache.lookup(key) do
      {:ok, cached} -> cached
      :miss -> match_gettext_locale_id(key, tag, known)
    end
  end

  # Each Gettext locale name (`pt_BR`) is validated, and the requested tag
  # is matched against those tags within `LanguageTag.default_distance/0`,
  # so a language with no catalogue matches none rather than the first.
  # The answer is the Gettext name of the matched tag. Only a match is
  # cached, so locales from a request header that match nothing cannot
  # grow the cache.
  defp match_gettext_locale_id(key, tag, known) do
    gettext_tags = gettext_tags(known)
    supported = Enum.map(gettext_tags, &elem(&1, 0))

    case LanguageTag.best_match(tag, supported, LanguageTag.default_distance()) do
      {:ok, matched_tag, _score} ->
        result = {:ok, gettext_name(gettext_tags, matched_tag)}
        Localize.FormatCache.store(key, result)
        result

      {:error, _exception} ->
        {:error, Localize.UnknownLocaleError.exception(locale_id: tag.canonical_locale_id)}
    end
  end

  defp gettext_tags(known) do
    for name <- known, {:ok, tag} <- [Localize.validate_locale(name)] do
      {tag, name}
    end
  end

  defp gettext_name(gettext_tags, matched_tag) do
    {_tag, name} = List.keyfind(gettext_tags, matched_tag, 0)
    name
  end

  defp known_gettext_locales(gettext_backend) do
    if gettext_backend?(gettext_backend) do
      {:ok, Gettext.known_locales(gettext_backend)}
    else
      invalid_gettext_backend(gettext_backend)
    end
  end

  defp invalid_gettext_backend(gettext_backend) do
    {:error, Localize.Utils.Helpers.invalid_value(gettext_backend, "a Gettext backend module")}
  end

  @doc """
  Expands a list of locale identifiers into a list of known CLDR
  locale ID atoms.

  Each entry can be:

  * A **CLDR locale ID atom** like `:en`, `:"fr-CA"`.

  * A **coverage-level keyword** — `:basic`, `:moderate`, or
    `:modern` — that expands to all locales at or above that
    level.

  * A **Gettext backend module** (a module that has called
    `use Gettext.Backend` or `use Gettext, otp_app: ...`) which
    expands to the backend's `Gettext.known_locales/1`. Each
    returned string is re-expanded as a locale ID, so a POSIX name
    like `"pt_BR"` resolves to the CLDR locale it names, `:pt`.

  * A **locale ID string or atom** like `"en"`, `"pt_BR"`,
    `:"sr-Cyrl"` or `:en_GB`, resolved as a language tag with
    `Localize.LanguageTag.new/1`, which takes POSIX names. It is
    the tag's CLDR locale where the two are no distance apart:
    `"pt_BR"` is `:pt` and `"ar-EG"` is `:"ar-EG"`, while `"de-JP"`,
    which only inherits from `:de`, is refused.

  * A **wildcard string** like `"en-*"` or `"zh-Hant-*"` that expands
    to every CLDR locale whose subtags extend the prefix's, compared
    as tag subtags: `"en-*"` holds `:"en-GB"` and `:"en-001"` but not
    `:en`. `"*"` alone is every CLDR locale.

  Invalid entries log a warning and are skipped.

  ### Arguments

  * `entries` is a list of atoms (locale IDs, coverage keywords,
    or Gettext backend modules) and/or strings (locale IDs or
    wildcards).

  * `context` is an atom or string used in warning messages to
    identify where the entry came from (e.g. `:supported_locales`).

  ### Returns

  * A deduplicated list of locale ID atoms.

  ### Examples

      iex> Localize.Locale.expand_locale_list([:en, :"fr-CA"])
      [:en, :"fr-CA"]

      iex> Localize.Locale.expand_locale_list(["en_AU"])
      [:"en-AU"]

  """

  @spec expand_locale_list([atom() | String.t()], atom() | String.t()) ::
          [atom()] | {:error, Exception.t()}
  def expand_locale_list(entries, context \\ :locales)

  def expand_locale_list(entries, context) when is_list(entries) do
    all_ids = Localize.SupplementalData.all_locale_ids()

    entries
    |> Enum.flat_map(fn entry -> expand_locale_entry(entry, all_ids, context) end)
    |> Enum.uniq()
  end

  def expand_locale_list(entries, _context),
    do: {:error, Localize.Utils.Helpers.invalid_value(entries, "a list of locale ids")}

  # Coverage-level keywords expand to all locales at or above that level.
  defp expand_locale_entry(level, _all_ids, _context) when level in @coverage_levels do
    Localize.all_locale_ids(level)
  end

  defp expand_locale_entry(entry, all_ids, context) when is_atom(entry) and not is_nil(entry) do
    if gettext_backend?(entry) do
      entry
      |> Gettext.known_locales()
      |> Enum.flat_map(&expand_locale_entry(&1, all_ids, context))
    else
      atom_locale_id(entry, context)
    end
  end

  # "*" alone is every CLDR locale.
  defp expand_locale_entry("*", all_ids, _context) do
    all_ids
  end

  defp expand_locale_entry(entry, all_ids, context) when is_binary(entry) do
    case wildcard_prefix(entry) do
      {:ok, prefix} -> wildcard_locale_ids(prefix, all_ids, entry, context)
      :error -> exact_locale_id(entry, context)
    end
  end

  defp expand_locale_entry(entry, _all_ids, context) do
    warn_unknown_locale(entry, context)
    []
  end

  # The CLDR locale an entry names, as a tag: `LanguageTag.new/1` takes a
  # POSIX name ("pt_BR") as it is, and its `resolved_locale_id` is the entry's
  # when the two are no distance apart, so "pt_BR" is `:pt` and `:"sr-Cyrl"`
  # stays `:"sr-Cyrl"`, while "de-JP", which only inherits from `:de`, is
  # refused. Not `Localize.validate_locale/1`, which negotiates against the
  # supported locales this list becomes.
  defp atom_locale_id(entry, context) do
    case exact_cldr_locale_id(entry) do
      {:ok, cldr_locale_id} ->
        [cldr_locale_id]

      {:error, _reason} ->
        warn_unknown_atom(entry, context)
        []
    end
  end

  defp exact_locale_id(entry, context) do
    case exact_cldr_locale_id(entry) do
      {:ok, cldr_locale_id} ->
        [cldr_locale_id]

      {:error, _reason} ->
        warn_unknown_locale(entry, context)
        []
    end
  end

  @doc false
  # The CLDR locale an identifier names exactly: its tag's `resolved_locale_id`
  # where the two are no distance apart, resolved against every CLDR
  # locale, not negotiated against the supported ones. "pt_BR" and
  # `:"en-US"` name `:pt` and `:en`; "de-JP", which only inherits from
  # `:de`, names none.
  @spec exact_cldr_locale_id(atom() | String.t() | term()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def exact_cldr_locale_id(locale) when is_atom(locale) and not is_nil(locale) do
    entry_locale_id(Atom.to_string(locale))
  end

  def exact_cldr_locale_id(locale) when is_binary(locale) do
    entry_locale_id(locale)
  end

  def exact_cldr_locale_id(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: inspect(locale))}
  end

  defp entry_locale_id(locale_id) do
    case LanguageTag.new(locale_id) do
      {:ok, tag} -> zero_distance_locale_id(tag, locale_id)
      {:error, _reason} -> {:error, Localize.InvalidLocaleError.exception(locale_id: locale_id)}
    end
  end

  # A valid tag that only inherits from a CLDR locale names none.
  defp zero_distance_locale_id(
         %LanguageTag{resolved_locale_id: resolved_locale_id} = tag,
         locale_id
       ) do
    case LanguageTag.best_match(tag, [resolved_locale_id], 0) do
      {:ok, ^resolved_locale_id, 0} ->
        {:ok, resolved_locale_id}

      {:error, _exception} ->
        {:error, Localize.UnknownLocaleError.exception(locale_id: locale_id)}
    end
  end

  # A wildcard entry is a locale followed by "-*" (or "_*"): the config
  # syntax, read before the locale is.
  defp wildcard_prefix(entry) do
    size = byte_size(entry) - 2

    if size > 0 and String.ends_with?(entry, ["-*", "_*"]) do
      {:ok, binary_part(entry, 0, size)}
    else
      :error
    end
  end

  # The CLDR locales whose written subtags extend the prefix's: "en-*" is
  # every `en` locale with a script, region or variant, and not `:en`;
  # "zh-Hant-*" is `:"zh-Hant-HK"`, `:"zh-Hant-MO"` and `:"zh-Hant-MY"`.
  defp wildcard_locale_ids(prefix, all_ids, entry, context) do
    case written_subtags(prefix) do
      {:ok, prefix_subtags} ->
        Enum.filter(all_ids, &extends?(&1, prefix_subtags))

      {:error, _reason} ->
        warn_unknown_locale(entry, context)
        []
    end
  end

  defp extends?(locale_id, prefix_subtags) do
    case written_subtags(Atom.to_string(locale_id)) do
      {:ok, subtags} -> subtags != prefix_subtags and within?(subtags, prefix_subtags)
      {:error, _reason} -> false
    end
  end

  defp within?(
         {language, script, territory, variants},
         {language, prefix_script, prefix_territory, prefix_variants}
       ) do
    written_match?(script, prefix_script) and written_match?(territory, prefix_territory) and
      List.starts_with?(variants, prefix_variants)
  end

  defp within?(_subtags, _prefix_subtags) do
    false
  end

  defp written_match?(_subtag, nil) do
    true
  end

  defp written_match?(subtag, prefix_subtag) do
    subtag == prefix_subtag
  end

  # A locale's subtags as written, canonicalized but not maximized.
  defp written_subtags(locale_id) do
    with {:ok, parsed} <- LanguageTag.parse(locale_id),
         {:ok, %LanguageTag{} = tag} <- LanguageTag.canonicalize(parsed) do
      {:ok, {tag.language, tag.script, tag.territory, tag.language_variants}}
    end
  end

  defp warn_unknown_atom(entry, context) do
    require Logger

    Logger.warning(
      "Ignoring unknown locale #{inspect(entry)} in #{inspect(context)} " <>
        "configuration. Not a known CLDR locale, coverage-level keyword, " <>
        "or Gettext backend module.",
      domain: [:localize]
    )
  end

  defp warn_unknown_locale(entry, context) do
    require Logger

    Logger.warning(
      "Ignoring unknown locale #{inspect(entry)} in #{inspect(context)} configuration. " <>
        "Could not be resolved to a known CLDR locale.",
      domain: [:localize]
    )
  end

  # `Code.ensure_compiled/1` (not `Code.ensure_loaded/1`) so this is
  # safe to call from either compile-time contexts (where the host
  # app's `MyApp.Gettext` may not yet exist as a BEAM file) or runtime
  # contexts (where the module exists but may not yet be loaded).
  # Returns `false` for unavailable modules so an unresolvable backend
  # entry falls through to the existing `warn_unknown_locale` path.
  defp gettext_backend?(module) when is_atom(module) do
    case Code.ensure_compiled(module) do
      {:module, _} -> function_exported?(module, :__gettext__, 1)
      {:error, _} -> false
    end
  end
end
