defmodule Localize.Locale.Inheritance do
  @moduledoc false

  # TR35 locale inheritance over a locale's subtags: one step up, and the
  # resource-bundle lookup that finds the CLDR locale whose data a locale
  # gets. `Localize.Locale.parent/2`, `Localize.Locale.fallback_chain/2` and
  # `Localize.LanguageTag.new/1` all go through here, so a parent, a chain
  # and a resolution never disagree. The algorithms are
  # `Localize.Locale.Resolution`'s, over the tables this module reads.
  #
  # A locale here is its subtags, `{language, script, territory, variants}`
  # as `Localize.LanguageTag.subtags_key/1` shapes them: no tag is made or
  # rewritten, and the root is `{:und, nil, nil, []}`. Every lookup is keyed
  # by subtags or by text CLDR's data is keyed by, so no atom is made.

  alias Localize.LanguageTag
  alias Localize.Locale.Resolution
  alias Localize.SupplementalData

  @typedoc "A locale's subtags, as `Localize.LanguageTag.subtags_key/1` gives them."
  @type subtags :: {atom(), atom() | nil, atom() | nil, [String.t()]}

  @doc false
  # The root's subtags.
  @spec root() :: {:und, nil, nil, []}
  def root do
    Resolution.root()
  end

  @doc false
  # TR35's parent of a locale's subtags: `Localize.Locale.Resolution.parent/4`
  # over the component's `parentLocales` and CLDR's likely subtags.
  @spec parent(subtags(), Localize.Locale.inheritance_component()) :: subtags()
  def parent(subtags, component) do
    Resolution.parent(
      subtags,
      component,
      parent_locales_by_subtags(component),
      SupplementalData.likely_subtags()
    )
  end

  @doc false
  # The CLDR locale whose data a locale gets, or `:und` for the root:
  # `Localize.Locale.Resolution.bundle_locale_id/4` over the main
  # component's `parentLocales` and CLDR's likely subtags. `index` maps
  # each CLDR locale's subtags to its atom.
  @spec bundle_locale_id(subtags(), %{subtags() => atom()}) :: atom()
  def bundle_locale_id(subtags, index) do
    Resolution.bundle_locale_id(
      subtags,
      index,
      parent_locales_by_subtags(:main),
      SupplementalData.likely_subtags()
    )
  end

  @doc false
  # CLDR's `parentLocales`, child and parent each as subtags rather than
  # text, built once per component. Public for the invariant tests of
  # `Localize.Locale.Resolution.Invariants`.
  @spec parent_locales_by_subtags(Localize.Locale.inheritance_component()) ::
          %{subtags() => subtags()}
  def parent_locales_by_subtags(component) do
    key = {__MODULE__, :parent_locales, component}

    case :persistent_term.get(key, nil) do
      nil -> store_parent_locales(key, component)
      parent_locales -> parent_locales
    end
  end

  # The names are CLDR's own data, always valid locale names. They are read
  # with the parser and canonicalizer alone: `Localize.LanguageTag.new/1`
  # resolves through this module, so it cannot be used to read them.
  defp store_parent_locales(key, component) do
    parent_locales =
      Map.new(SupplementalData.parent_locales(component), fn {child, parent} ->
        {data_subtags(child), data_subtags(parent)}
      end)

    :persistent_term.put(key, parent_locales)
    parent_locales
  end

  defp data_subtags(locale_name) do
    locale_name
    |> LanguageTag.parse!()
    |> LanguageTag.canonicalize!()
    |> LanguageTag.subtags_key()
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    for component <- [:main, :collations, :grammatical_features, :plurals, :segmentations] do
      parent_locales_by_subtags(component)
    end

    :ok
  end
end
