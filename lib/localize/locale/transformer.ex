defmodule Localize.Locale.Transformer do
  @moduledoc """
  A behaviour for a module that changes locale data as it is read.

  A transformer sits between the locale provider and every caller of
  `Localize.Locale.get/3`. After each read the provider answers with
  `{:ok, value}`, Localize calls the transformer's `c:transform/4` with
  the arguments of that read and the value, and returns what the
  transformer returns. A house rule about CLDR data becomes host code
  this way, in any part of Localize: a no-break space in a unit or
  currency pattern, a preferred quotation mark, a corrected pattern for
  one locale.

  ### Configuration

  A transformer is configured at compile time:

      config :localize, :locale_transformer, MyApp.LocaleTransformer

  Localize reads the setting with `Application.compile_env/3`, so with
  no transformer configured the reads are the same code they are without
  the hook, and cost nothing more. A host that sets, changes or removes
  the setting recompiles Localize:

      mix deps.compile localize --force

  Mix refuses to start a release whose runtime configuration differs from
  the value Localize was compiled with.

  ### The contract

  * **Return every value you do not change, unchanged.** The transformer
    is called for every read, including the reads Localize makes for
    itself, such as `[:name]`. Write a final clause that returns `value`.

  * **The value is Localize's internal data, as the provider returns it.**
    Patterns arrive in their stored, often pre-parsed shapes (a unit
    pattern is `[0, " μg"]`, not CLDR's `{0} μg`) and a subtree arrives as
    the nested map it is stored as. Return a value of the same shape.
    Neither the shape of the data nor the key paths Localize reads are
    public API: either can change with a release or a data version, and
    the changelog records such a change.

  * **The locale is the one the provider read.** It is the locale the
    provider's `get/3` was given: on a direct read, what the caller
    passed, usually a validated `t:Localize.LanguageTag.t/0`; when a read
    falls back to a parent locale or to the default locale, the id atom of
    the locale whose data the value is.

  * **The keys are the path Localize reads**, which may be a whole subtree
    it then picks from: `Localize.quote/2` reads `[:delimiters]`, not
    `[:delimiters, :quotation_start, :default]`.

  * **Only successful reads are transformed.** A read that returns
    `{:error, exception}` is passed to the caller untouched.

  * **Never raise.** A transformer runs on every formatting path; a raise
    there is an exception in the host's render path. Localize does not
    rescue it.

  * **Be pure.** The result must depend only on the arguments. Localize
    caches some data built from locale data, and a transformer whose
    answer changes would leave those caches disagreeing with what the
    formatters read.

  * **Keep the work in proportion to the change.** The cost of a
    transformer is the cost of what it does to the value. Match the paths
    you change precisely, and leave everything else alone.

  ### Example

  A transformer that puts a no-break space inside guillemets, in every
  locale that quotes with them, and returns every other value as it is:

      defmodule MyApp.LocaleTransformer do
        @behaviour Localize.Locale.Transformer

        @impl true
        def transform(_locale, [:delimiters], _options, %{quotation_start: %{default: "«"}} = delimiters) do
          delimiters
          |> put_in([:quotation_start, :default], "«\\u00A0")
          |> put_in([:quotation_end, :default], "\\u00A0»")
        end

        def transform(_locale, _keys, _options, value) do
          value
        end
      end

  The [transforming locale data](transforming_locale_data.html) guide
  describes the data a transformer receives in more detail.

  """

  @doc """
  Returns the value a read of locale data gives its caller.

  ### Arguments

  * `locale` is the locale the provider read, as it was given to the
    provider's `get/3`: a locale id atom or a
    `t:Localize.LanguageTag.t/0`. On a fallback read it is the id of the
    parent or default locale whose data `value` is.

  * `keys` is the key path that was read, such as
    `[:delimiters, :quotation_start, :default]`.

  * `options` is the keyword list the provider was given, without the
    `:provider`, `:fallback` and `:fallback_to_default` options
    `Localize.Locale.get/3` handles itself.

  * `value` is the value the provider returned inside `{:ok, value}`.

  ### Returns

  * The value to return to the caller, in the same shape as `value`.
    For a read the transformer does not handle, `value` itself.

  """
  @callback transform(
              locale :: Localize.Locale.Provider.locale(),
              keys :: [term()],
              options :: Keyword.t(),
              value :: term()
            ) :: term()
end
