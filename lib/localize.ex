defmodule Localize do
  @moduledoc """
  Locale-aware formatting, validation, and data access built on the
  Unicode CLDR repository.

  Localize consolidates the functionality of the `ex_cldr_*` library
  family into a single package with no compile-time backend
  configuration. All CLDR data is loaded at runtime from ETF and JSON
  files and cached in `:persistent_term` on first access.

  ## Primary usage modules

  * `Localize.Number` — format numbers, decimals, percentages, and
    currencies.

  * `Localize.Date` — format dates using CLDR calendar patterns.

  * `Localize.Time` — format times using CLDR calendar patterns.

  * `Localize.DateTime` — format date-times with combined date and
    time patterns.

  * `Localize.Interval` — format date, time, and datetime intervals.

  * `Localize.Unit` — format units of measure with plural-aware
    patterns (e.g., "3 kilometers", "1.5 hours").

  * `Localize.List` — format lists with locale-appropriate
    conjunctions and disjunctions (e.g., "a, b, and c").

  * `Localize.Currency` — currency metadata, validation, and
    territory-to-currency mapping.

  * `Localize.Territory` — territory display names, containment,
    subdivisions, and emoji flags.

  * `Localize.Language` — language display names.

  * `Localize.Collation` — locale-sensitive string sorting using the
    Unicode Collation Algorithm.

  * `Localize.Locale.LocaleDisplay` — full locale display names
    (e.g., "English (United States)").

  * `Localize.Calendar` — calendar era names, day/month names, and
    day period names.

  ## Locale management

  Localize maintains a per-process current locale and an
  application-wide default locale:

  * `get_locale/0` — returns the current process locale, falling
    back to `default_locale/0`.

  * `put_locale/1` — sets the current process locale.

  * `with_locale/2` — executes a function with a temporary locale.

  * `default_locale/0` — returns the application-wide default,
    resolved from environment variables and application config.

  * `put_default_locale/1` — overrides the application-wide default.

  All formatting functions default their `:locale` option to
  `get_locale/0` when no locale is explicitly provided.

  ## This module

  This module also provides text formatting helpers (`quote/2`,
  `ellipsis/2`), validators for locales, territories, scripts,
  calendars, number systems, currencies, and measurement systems,
  and accessors for known locale names and territory lists.

  ## Optional NIF

  An optional NIF-based implementation of selected algorithms
  (currently Unicode normalisation and collation sort-key generation)
  can be enabled by setting `LOCALIZE_NIF=true` at compile time. See
  `Localize.Nif` for details.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]
  require Logger

  @typedoc "A locale identifier. That is, known to CLDR"
  @type locale_id :: atom()

  @typedoc "A locale identifier atom or a language tag struct."
  @type locale :: locale_id | Localize.LanguageTag.t()

  @locale_key :localize_locale
  @default_locale_key {:localize, :default_locale}

  @coverage_levels [:basic, :moderate, :modern]
  @locale_cache_table :localize_locale_cache

  @version_key {:localize, :version}
  @cldr_repo_ref_key {:localize, :cldr_repo_ref}

  @calendar_aliases %{
    "gregory" => :gregorian,
    "ethioaa" => :ethiopic_amete_alem,
    "islamicc" => :islamic_civil
  }

  # Lazily-built string→atom maps cached in `:persistent_term` so
  # that validating a caller-supplied string never interns a new atom
  # and never scans linearly over the known-values list at runtime.
  # Built on first call (cost: a single small Map.new) and reused
  # thereafter via persistent_term — keeps Localize free of compile-
  # time dependencies on Calendar / Number.System / SupplementalData.
  defp known_calendar_strings do
    cached(:known_calendar_strings, fn ->
      Map.new(Localize.Calendar.known_calendars(), fn atom -> {Atom.to_string(atom), atom} end)
    end)
  end

  defp known_number_system_strings do
    cached(:known_number_system_strings, fn ->
      Map.new(Localize.Number.System.known_number_systems(), fn atom ->
        {Atom.to_string(atom), atom}
      end)
    end)
  end

  @compile {:inline, cached: 2}
  defp cached(key, build_fn) do
    pt_key = {__MODULE__, key}

    case :persistent_term.get(pt_key, :__not_loaded__) do
      :__not_loaded__ ->
        value = build_fn.()
        :persistent_term.put(pt_key, value)
        value

      value ->
        value
    end
  end

  @doc """
  Returns the CLDR version this build of Localize targets.

  The version is a `t:Version.t/0` whose major and minor components
  come from `priv/localize/version` (the CLDR release version) and
  whose patch component comes from `priv/localize/localize_patch_version`
  (Localize's per-release patch counter).

  The value is read once on first access and cached in
  `:persistent_term`.

  ### Returns

  * A `t:Version.t/0` representing the CLDR version.

  ### Examples

      iex> %Version{} = Localize.version()

  """
  @spec version() :: Version.t()
  def version do
    case :persistent_term.get(@version_key, :not_set) do
      :not_set ->
        version = read_version()
        :persistent_term.put(@version_key, version)
        version

      version ->
        version
    end
  end

  defp read_version do
    cldr_version = "localize/version" |> Localize.Priv.path() |> read_trimmed("0.0")
    patch_raw = "localize/localize_patch_version" |> Localize.Priv.path() |> read_trimmed("0")

    patch =
      case String.split(patch_raw, ":", parts: 2) do
        [^cldr_version, patch] -> patch
        [patch_only] -> patch_only
        _ -> "0"
      end

    # CLDR sometimes records only the major version (e.g. `"48"`)
    # in `aliases.json`, so the on-disk version file may be either
    # `"48"` or `"48.2"`. `Version.parse/1` requires three
    # components, so pad missing minor/patch components with `0`.
    case Version.parse(normalize_semver(cldr_version, patch)) do
      {:ok, version} -> version
      :error -> Version.parse!("0.0.0")
    end
  end

  defp normalize_semver(cldr_version, patch) do
    case String.split(cldr_version, ".") do
      [major] -> "#{major}.0.#{patch}"
      [major, minor] -> "#{major}.#{minor}.#{patch}"
      [major, minor, _existing_patch | _rest] -> "#{major}.#{minor}.#{patch}"
    end
  end

  defp read_trimmed(path, default) do
    case File.read(path) do
      {:ok, content} -> String.trim(content)
      {:error, _} -> default
    end
  end

  @doc """
  Returns the CLDR repository tag the bundled locale data was generated from.

  The tag is read from `priv/localize/cldr_repo_ref`, written by
  `mix localize.update_cldr` when the data pipeline last ran. It names the
  `unicode-org/cldr` ref — a release tag such as `"release-49"`, or a
  commit SHA when the checkout was not on a tag — that produced both the
  bundled data and the locale files published to the CDN.

  Together with `version/0` it identifies the data this build was made from,
  so a locale file can be traced to the source it came from. The value is read
  once on first access and cached in `:persistent_term`.

  ### Returns

  * The ref as a string.

  * `nil` when the ref was not recorded, which is the case for a build from a
    source tree whose pipeline has not been run.

  ### Examples

      iex> ref = Localize.cldr_repo_ref()
      iex> is_nil(ref) or is_binary(ref)
      true

  """
  @spec cldr_repo_ref() :: String.t() | nil
  def cldr_repo_ref do
    case :persistent_term.get(@cldr_repo_ref_key, :not_set) do
      :not_set ->
        ref = read_cldr_repo_ref()
        :persistent_term.put(@cldr_repo_ref_key, ref)
        ref

      ref ->
        ref
    end
  end

  defp read_cldr_repo_ref do
    case "localize/cldr_repo_ref" |> Localize.Priv.path() |> read_trimmed(nil) do
      "" -> nil
      ref -> ref
    end
  end

  @doc """
  Returns the application-wide default locale as a
  `t:Localize.LanguageTag.t/0`.

  The default locale is resolved once on first access using the
  following precedence chain:

  1. A value previously set via `put_default_locale/1`.

  2. The `LOCALIZE_DEFAULT_LOCALE` environment variable.

  3. The `:default_locale` key in the `:localize` application
     environment (e.g., `config :localize, default_locale: :fr`).

  4. The `LANG` environment variable (e.g., `"en_US.UTF-8"`),
     with the charset suffix stripped.

  5. `:en` as a final fallback.

  The resolved locale is validated via `validate_locale/1` and
  cached in `:persistent_term` so subsequent calls are free. If
  any source provides an invalid locale, a warning is logged and
  the next source in the chain is tried.

  ### Returns

  * A `t:Localize.LanguageTag.t/0`.

  ### Examples

      iex> %Localize.LanguageTag{} = Localize.default_locale()
      iex> Localize.default_locale().matched_locale_id
      :en

  """
  @spec default_locale() :: Localize.LanguageTag.t()
  def default_locale do
    case :persistent_term.get(@default_locale_key, :not_set) do
      :not_set -> resolve_and_cache_default_locale()
      language_tag -> language_tag
    end
  end

  @doc """
  Sets the application-wide default locale.

  The locale is validated via `validate_locale/1` and the
  resulting `t:Localize.LanguageTag.t/0` is cached in
  `:persistent_term`. This value is used as the fallback when
  no process-level locale has been set via `put_locale/1`.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, language_tag}` on success.

  * `{:error, exception}` if the locale is not valid.

  ### Examples

      iex> {:ok, tag} = Localize.put_default_locale(:fr)
      iex> tag.matched_locale_id
      :fr
      iex> Localize.default_locale().matched_locale_id
      :fr
      iex> {:ok, _} = Localize.put_default_locale(:en)

  """
  @spec put_default_locale(Localize.LanguageTag.t() | atom() | String.t()) ::
          {:ok, Localize.LanguageTag.t()} | {:error, Exception.t()}
  def put_default_locale(%Localize.LanguageTag{} = language_tag) do
    store_default_locale(language_tag)
    {:ok, language_tag}
  end

  def put_default_locale(locale) do
    with {:ok, language_tag} <- validate_locale(locale) do
      store_default_locale(language_tag)
      {:ok, language_tag}
    end
  end

  # A locale that matches none of the supported locales is validated to
  # the default locale, so validations cached before it changed are
  # cleared with it.
  defp store_default_locale(language_tag) do
    :persistent_term.put(@default_locale_key, language_tag)
    Localize.Locale.Loader.clear_cache()
  end

  @doc """
  Returns the locale for the current process as a
  `t:Localize.LanguageTag.t/0`.

  If no locale has been set for the current process via
  `put_locale/1`, returns `default_locale/0`.

  ### Returns

  * A `t:Localize.LanguageTag.t/0`.

  ### Examples

      iex> %Localize.LanguageTag{} = Localize.get_locale()
      iex> Localize.get_locale().matched_locale_id
      :en

  """
  @spec get_locale() :: Localize.LanguageTag.t()
  def get_locale do
    Process.get(@locale_key) || default_locale()
  end

  @doc """
  Sets the locale for the current process.

  The locale is validated via `validate_locale/1` and stored
  in the process dictionary as a `t:Localize.LanguageTag.t/0`.
  It is used as the default by all formatting functions in this
  process. It does not propagate to spawned processes — use
  `with_locale/2` or explicitly pass the locale when spawning
  tasks.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, language_tag}` on success. The previous locale (or
    `nil`) can be retrieved from the process dictionary before
    calling this function if needed.

  * `{:error, exception}` if the locale is not valid.

  ### Examples

      iex> {:ok, _} = Localize.put_locale(:de)
      iex> Localize.get_locale().matched_locale_id
      :de
      iex> {:ok, _} = Localize.put_locale(:en)

  """
  @spec put_locale(Localize.LanguageTag.t() | atom() | String.t()) ::
          {:ok, Localize.LanguageTag.t()} | {:error, Exception.t()}
  def put_locale(%Localize.LanguageTag{} = language_tag) do
    Process.put(@locale_key, language_tag)
    {:ok, language_tag}
  end

  def put_locale(locale) do
    with {:ok, language_tag} <- validate_locale(locale) do
      Process.put(@locale_key, language_tag)
      {:ok, language_tag}
    end
  end

  @doc """
  Executes a function with a temporary process locale.

  Sets the process locale to `locale`, executes `fun`, then
  restores the previous locale regardless of whether `fun`
  raises or throws.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  * `fun` is a zero-arity function to execute.

  ### Returns

  * The return value of `fun`, or

  * `{:error, exception}` if the locale is not valid.

  ### Examples

      iex> Localize.with_locale(:ja, fn -> Localize.get_locale().matched_locale_id end)
      :ja

      iex> Localize.get_locale().matched_locale_id
      :en

  A process starts with no locale of its own, so a task carries
  its caller's by reading it before the task starts:

      iex> {:ok, _} = Localize.put_locale(:fr)
      iex> locale = Localize.get_locale()
      iex> task = Task.async(fn ->
      ...>   Localize.with_locale(locale, fn -> Localize.get_locale().matched_locale_id end)
      ...> end)
      iex> Task.await(task)
      :fr
      iex> {:ok, _} = Localize.put_locale(:en)

  """
  @spec with_locale(Localize.LanguageTag.t() | atom() | String.t(), (-> result)) ::
          result
        when result: any()
  def with_locale(locale, fun) when is_function(fun, 0) do
    previous = Process.get(@locale_key)

    case put_locale(locale) do
      {:ok, _} ->
        try do
          fun.()
        after
          if previous do
            Process.put(@locale_key, previous)
          else
            Process.delete(@locale_key)
          end
        end

      other ->
        other
    end
  end

  def with_locale(_locale, fun) do
    {:error, Localize.Utils.Helpers.invalid_value(fun, "a function of arity 0")}
  end

  defp resolve_and_cache_default_locale do
    # Pre-seed the cache with `:en` so a recursive lookup during resolution sees a
    # usable value instead of looping back here. The cache is overwritten below
    # with the resolved default; concurrent callers will at worst see `:en`
    # briefly before the real value lands. `validate_locale(:en)` itself does
    # not depend on the default locale.
    #
    # Without this pre-seed, a hostile `LANG` (e.g. `POSIX` or `C` on minimal
    # CI runners) causes `try_locale_from_env/1` to format a warning containing
    # `Exception.message/1`, which routes through the Localize Gettext backend,
    # which needs the default locale, which is what we're in the middle of
    # resolving — manifesting as a 60-second hang behind the Gettext gen_server.
    #
    # The pre-seed is `en` as `Localize.LanguageTag.new/1` resolves it, which
    # reads no configuration, so that validating a locale while the default
    # is resolved, which negotiation against the supported locales does for
    # a locale that matches none of them, sees it rather than resolving
    # again. Storing the resolved default clears what was validated meanwhile.
    provisional_tag =
      "en"
      |> Localize.LanguageTag.new!()
      |> Localize.LanguageTag.put_matched_locale_id(:en)

    :persistent_term.put(@default_locale_key, provisional_tag)
    {:ok, en_tag} = validate_locale(:en)

    language_tag =
      try_locale_from_env("LOCALIZE_DEFAULT_LOCALE") ||
        try_locale_from_app_config() ||
        try_locale_from_env("LANG") ||
        en_tag

    store_default_locale(language_tag)
    language_tag
  end

  # Warnings emitted from inside locale resolution must not depend on having a
  # resolved locale. We avoid `Exception.message/1` here because the exception's
  # `message/1` callback routes through the Localize Gettext backend, which
  # itself calls `get_locale/0`. A non-localised warning is fine — anyone
  # reading these messages has access to logs anyway, and the bound values
  # (env var name, raw value) carry the diagnostic content.
  defp try_locale_from_env(var_name) do
    if raw = System.get_env(var_name) do
      case validate_locale(raw) do
        {:ok, tag} ->
          tag

        {:error, _exception} ->
          Logger.warning(
            "#{var_name}=#{inspect(raw)} is not a valid CLDR locale; ignoring",
            domain: :localize
          )

          nil
      end
    end
  end

  defp try_locale_from_app_config do
    if locale = Application.get_env(:localize, :default_locale) do
      case validate_locale(locale) do
        {:ok, tag} ->
          tag

        {:error, _exception} ->
          Logger.warning(
            "config :localize, default_locale: #{inspect(locale)} is not a valid CLDR locale; ignoring",
            domain: :localize
          )

          nil
      end
    end
  end

  @doc """
  Formats `value` as a localized string.

  Delegates to `Localize.Chars.to_string/1`. Equivalent to
  calling `Localize.to_string(value, [])`.

  Built-in locale-aware implementations exist for `Integer`,
  `Float`, `Decimal`, `Date`, `Time`, `DateTime`, `NaiveDateTime`,
  `Range`, `BitString`, `List`, `Localize.Unit`, `Localize.Duration`,
  `Localize.LanguageTag`, and `Localize.Currency`. Any other type
  falls through to `Kernel.to_string/1`, so atoms, charlists,
  booleans, and `nil` produce the same output they would from
  `Kernel.to_string/1`. Types with no `String.Chars` implementation
  either (tuples, plain maps, PIDs, references, anonymous functions)
  return `{:error, %Localize.InvalidValueError{}}`.

  See `Localize.Chars` for the full list and instructions on
  adding implementations for your own types.

  > #### `Kernel.to_string/1` shadowing {: .info}
  >
  > `Kernel.to_string/1` is auto-imported into every module. If
  > you `import Localize` in your own code, the import shadows
  > the kernel function inside that module. Use the qualified
  > form `Localize.to_string/1` (recommended) or
  > `import Localize, except: [to_string: 1, to_string: 2]`.

  ### Arguments

  * `value` is any term that has a `Localize.Chars` implementation.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` on failure.

  ### Examples

      iex> Localize.to_string(1234.5, locale: :de)
      {:ok, "1.234,5"}

      iex> Localize.to_string(~D[2025-07-10], locale: :en)
      {:ok, "Jul 10, 2025"}

  """
  @spec to_string(term()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(value) do
    Localize.Chars.to_string(value)
  end

  @doc """
  Formats `value` as a localized string with the given options.

  Delegates to `Localize.Chars.to_string/2`. See `to_string/1`
  for the list of supported types and the `Kernel.to_string/1`
  shadowing note.

  ### Arguments

  * `value` is any term that has a `Localize.Chars` implementation.

  * `options` is a keyword list of options forwarded to the
    underlying formatter. Every implementation accepts at least
    `:locale`.

  ### Options

  * The options are forwarded unchanged to the type-specific
    formatter for `value`: `Localize.Number.to_string/2` for
    `Integer`, `Float`, and `Decimal`; `Localize.Date.to_string/2`
    for `Date`; `Localize.Time.to_string/2` for `Time`;
    `Localize.DateTime.to_string/2` for `DateTime` and
    `NaiveDateTime`; `Localize.List.to_string/2` for `List`;
    `Localize.Unit.to_string/2` for `Localize.Unit`;
    `Localize.Duration.to_string/2` for `Localize.Duration`;
    `Localize.Locale.LocaleDisplay.display_name/2` for
    `Localize.LanguageTag`; and `Localize.Currency.display_name/2`
    for `Localize.Currency`. See those functions for the option
    set each one supports.

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0` and is accepted by every
    implementation. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` on failure.

  ### Examples

      iex> Localize.to_string(1234.5, locale: :en)
      {:ok, "1,234.5"}

      iex> {:ok, unit} = Localize.Unit.new(42, "kilometer")
      iex> Localize.to_string(unit, format: :short, locale: :en)
      {:ok, "42 km"}

  """
  @spec to_string(term(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(value, options) do
    Localize.Chars.to_string(value, options)
  end

  @doc """
  Same as `to_string/1` but returns the formatted string directly
  or raises on error.

  ### Arguments

  * `value` is any term that has a `Localize.Chars` implementation.

  ### Returns

  * The formatted string.

  * Raises an exception if formatting fails.

  ### Examples

      iex> Localize.to_string!(1234.5, locale: :de)
      "1.234,5"

  """
  @spec to_string!(term()) :: String.t()
  def to_string!(value) do
    unwrap_chars!(Localize.Chars.to_string(value))
  end

  @doc """
  Same as `to_string/2` but returns the formatted string directly
  or raises on error.

  ### Arguments

  * `value` is any term that has a `Localize.Chars` implementation.

  * `options` is a keyword list of options forwarded to the
    underlying formatter. Every implementation accepts at least
    `:locale`.

  ### Options

  * See `to_string/2` for the supported options. They are forwarded
    unchanged to the type-specific formatter for `value`.

  ### Returns

  * The formatted string.

  * Raises an exception if formatting fails.

  ### Examples

      iex> Localize.to_string!(~D[2025-07-10], locale: :de, format: :long)
      "10. Juli 2025"

  """
  @spec to_string!(term(), Keyword.t()) :: String.t()
  def to_string!(value, options) do
    unwrap_chars!(Localize.Chars.to_string(value, options))
  end

  defp unwrap_chars!({:ok, string}) do
    string
  end

  defp unwrap_chars!({:error, exception}) do
    raise(exception)
  end

  @doc """
  Wraps a string in locale-specific quotation marks.

  Uses the CLDR delimiters data for the given locale to apply
  the appropriate opening and closing quotation marks.

  ### Arguments

  * `string` is the text to quote.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  * `:format` is either `:default` or `:variant`. The default
    format uses the primary quotation marks for the locale. The
    `:variant` format uses the alternate (nested) quotation marks.

  ### Returns

  * `{:ok, quoted_string}` where `quoted_string` has locale-specific
    quotation marks added.

  * `{:error, exception}` if the format is invalid or the locale
    data cannot be loaded.

  ### Examples

      iex> Localize.quote("Hello")
      {:ok, "\u201CHello\u201D"}

      iex> Localize.quote("Hello", format: :variant)
      {:ok, "\u2018Hello\u2019"}

  """
  @spec quote(String.t(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def quote(string, options \\ [])

  def quote(string, options) when is_binary(string) and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, get_locale())
    format = Keyword.get(options, :format, :default)

    with {:ok, format} <- validate_quote_format(format),
         {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, delimiters} <- Localize.Locale.get(language_tag, [:delimiters]) do
      open = get_in(delimiters, [:quotation_start, format]) || ""
      close = get_in(delimiters, [:quotation_end, format]) || ""
      {:ok, open <> string <> close}
    end
  end

  def quote(_string, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def quote(string, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(string, "a string")}
  end

  # An unknown format previously fell through to empty delimiters and
  # returned the input unchanged with `{:ok, _}` \u2014 a typo in the option
  # produced wrong output with no signal.
  defp validate_quote_format(format) when format in [:default, :variant] do
    {:ok, format}
  end

  defp validate_quote_format(format) do
    {:error,
     Localize.InvalidValueError.exception(
       value: format,
       expected: :format,
       allowed_values: [:default, :variant]
     )}
  end

  @doc """
  Adds locale-specific ellipsis characters to a string or between
  two strings.

  Uses the CLDR ellipsis patterns for the given locale.

  ### Arguments

  * `string` is either a single string or a list of two strings
    to join with an ellipsis between them.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  * `:location` determines where the ellipsis is placed. Valid
    values are `:after` (append), `:before` (prepend), and
    `:between` (medial, requires a two-element list). The default
    is `:after` for a single string and `:between` for a list.

  * `:format` is either `:sentence` or `:word`. The `:word` format
    includes a space between the text and the ellipsis. The default
    is `:sentence`.

  ### Returns

  * `{:ok, ellipsized_string}` with locale-specific ellipsis applied.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> Localize.ellipsis("And so on")
      {:ok, "And so on\u2026"}

      iex> Localize.ellipsis("And so on", location: :before)
      {:ok, "\u2026And so on"}

      iex> Localize.ellipsis(["start", "end"])
      {:ok, "start\u2026end"}

      iex> Localize.ellipsis("And so on", format: :word)
      {:ok, "And so on \u2026"}

  """
  @spec ellipsis(String.t() | [String.t()], Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def ellipsis(string, options \\ [])

  def ellipsis(string, options) when is_binary(string) and is_keyword_list(options) do
    ellipsis_in_locale(string, options)
  end

  def ellipsis([string_1, string_2] = strings, options)
      when is_binary(string_1) and is_binary(string_2) and is_keyword_list(options) do
    ellipsis_in_locale(strings, options)
  end

  def ellipsis(_string, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def ellipsis(string, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(string, "a string or a list of two strings")}
  end

  defp ellipsis_in_locale(string, options) do
    locale = Keyword.get(options, :locale, get_locale())
    format = Keyword.get(options, :format, :sentence)
    location = Keyword.get(options, :location, default_ellipsis_location(string))

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, ellipsis_chars} <- Localize.Locale.get(language_tag, [:ellipsis]) do
      apply_ellipsis(string, ellipsis_chars, location, format)
    end
  end

  defp default_ellipsis_location(list) when is_list(list) do
    :between
  end

  defp default_ellipsis_location(_string) do
    :after
  end

  defp apply_ellipsis(strings, chars, :between, :word) when is_list(strings) do
    {:ok, substitute_ellipsis(strings, chars.word_medial)}
  end

  defp apply_ellipsis(strings, chars, :between, :sentence) when is_list(strings) do
    {:ok, substitute_ellipsis(strings, chars.medial)}
  end

  defp apply_ellipsis(string, chars, :after, :word) when is_binary(string) do
    {:ok, substitute_ellipsis(string, chars.word_final)}
  end

  defp apply_ellipsis(string, chars, :after, :sentence) when is_binary(string) do
    {:ok, substitute_ellipsis(string, chars.final)}
  end

  defp apply_ellipsis(string, chars, :before, :word) when is_binary(string) do
    {:ok, substitute_ellipsis(string, chars.word_initial)}
  end

  defp apply_ellipsis(string, chars, :before, :sentence) when is_binary(string) do
    {:ok, substitute_ellipsis(string, chars.initial)}
  end

  defp apply_ellipsis(_string, _chars, _location, format) when format not in [:sentence, :word] do
    {:error, ellipsis_option_error(format, :ellipsis_format, [:sentence, :word])}
  end

  defp apply_ellipsis(strings, _chars, location, _format) when is_list(strings) do
    {:error, ellipsis_option_error(location, :ellipsis_location, [:between])}
  end

  defp apply_ellipsis(_string, _chars, location, _format) do
    {:error, ellipsis_option_error(location, :ellipsis_location, [:after, :before])}
  end

  defp substitute_ellipsis(value, pattern) do
    value
    |> Localize.Substitution.substitute(pattern)
    |> :erlang.iolist_to_binary()
  end

  defp ellipsis_option_error(value, expected, allowed_values) do
    Localize.InvalidValueError.exception(
      value: value,
      expected: expected,
      allowed_values: allowed_values
    )
  end

  @doc """
  Returns the list of supported locales.

  Resolution follows a three-step priority chain:

  1. The cached list in `:persistent_term`, populated either by
     the application's boot callback or by step 2 below.

  2. `Application.get_env(:localize, :supported_locales)`, if it
     is set to a list. The list is expanded through
     `Localize.Locale.expand_locale_list/2` (so wildcards like
     `"en-*"`, coverage-level keywords like `:modern`, POSIX-form
     aliases like `"pt_BR"`, and **Gettext backend modules** like
     `MyApp.Gettext` resolve identically to the boot path) and
     the result is cached in `:persistent_term` for subsequent
     calls.

  3. `Localize.all_locale_ids/0` — the full set of CLDR locales,
     used when no `supported_locales` configuration exists. This
     result is **not** cached, so a later boot-time put can still
     install the configured list.

  ### Compile-time vs runtime resolution

  Step 2 makes this function safe to call from compile-time
  contexts (notably macro expansion in dependent applications,
  such as `localize_web`'s `~q` sigil) before the `:localize`
  application has started. Without it, compile-time callers
  would fall through to the full CLDR list and bake the wrong
  `matched_locale_id` into generated code (e.g.
  `Localize.validate_locale("de")` resolving to `:de` rather
  than the configured `:"de-CH"`), producing `CaseClauseError`
  at runtime.

  Compile-time resolution writes the expanded list to
  `:persistent_term` as a side effect. This is intentional and
  safe: when the application boot callback later runs (in the
  same OS process, e.g. under `iex -S mix`) it computes the
  same list from the same `Application.get_env/2` value and
  re-puts it. `:persistent_term.put/2` is cheap when the value
  is unchanged, so the boot-time put becomes a no-op.

  ### Configuration sources

  Compile-time resolution can only see configuration that Mix
  has loaded by the time macros expand — that is, `config.exs`
  and any environment-specific config file (`dev.exs`,
  `test.exs`, `prod.exs`). Configuration set in
  `config/runtime.exs` is **not** visible at compile time and
  is also not seen by macros that ran during the build. If
  `supported_locales` must be tunable at runtime, either:

  * declare a sensible default in `config.exs` (so compile-time
    macros see the right set) and override at runtime in
    `runtime.exs`, or

  * avoid macros that resolve locales at compile time and rely
    on runtime resolution instead.

  ### Returns

  * A list of locale ID atoms. The list is the configured
    supported set when `:supported_locales` is configured, or
    the full CLDR locale list otherwise. The root locale `:und`
    is always in it, configured or not: its data ships with
    Localize and every locale's parent chain ends at it.

  ### Examples

      iex> locales = Localize.supported_locales()
      iex> is_list(locales) and Enum.all?(locales, &is_atom/1)
      true

      iex> :und in Localize.supported_locales()
      true

  """
  @spec supported_locales() :: [atom()]
  def supported_locales do
    :persistent_term.get({:localize, :supported_locales}, nil) ||
      load_supported_locales_from_env() ||
      Localize.SupplementalData.all_locale_ids()
  end

  # Reads `:supported_locales` from the application environment,
  # expands it through `expand_locale_list/2` and caches the
  # result in `:persistent_term`. Returns the expanded list, or
  # `nil` when the env key is unset so the caller's `||` chain
  # falls through to the full-CLDR default without caching it.
  defp load_supported_locales_from_env do
    locales = Application.get_env(:localize, :supported_locales)

    if is_list(locales) do
      expanded = with_root(Localize.Locale.expand_locale_list(locales, :supported_locales))
      :persistent_term.put({:localize, :supported_locales}, expanded)
      expanded
    end
  end

  # The root locale `und` is in every supported list, whether or not it is
  # configured: its data ships with Localize, every parent chain ends at it
  # and the defaults of a locale CLDR has no data for are its. Without it,
  # validating `und` gave the default locale, so a parent chain ended in
  # that locale's data and RBNF spelled a number in English words where the
  # locale had no rules (#68).
  defp with_root(locales) do
    if :und in locales do
      locales
    else
      locales ++ [:und]
    end
  end

  @doc """
  Sets the list of supported locales in `:persistent_term`.

  This function does not modify the application configuration.
  It directly updates the runtime cache that `supported_locales/0`
  reads from, and clears the cache that depends on the supported
  set, the validated locales.

  ### Arguments

  * `locales` is a list of locale ID atoms. Each is stored as the
    CLDR locale its language tag names, so `:en_GB` is stored as
    `:"en-GB"`. The root locale `:und` is added when the list does
    not name it.

  ### Returns

  * `:ok`.

  * `{:error, exception}` if `locales` is not a list of atoms, or an
    entry names no CLDR locale, in which case nothing is stored.

  ### Examples

      iex> original = Localize.supported_locales()
      iex> Localize.put_supported_locales([:en, :fr, :de])
      :ok
      iex> Localize.put_supported_locales(original)
      :ok

      iex> original = Localize.supported_locales()
      iex> Localize.put_supported_locales([:en, :fr, :de])
      :ok
      iex> Localize.supported_locales()
      [:en, :fr, :de, :und]
      iex> Localize.put_supported_locales(original)
      :ok

  """
  @spec put_supported_locales([atom()]) :: :ok | {:error, Exception.t()}
  def put_supported_locales(locales)
      when locales == [] or (is_list(locales) and is_atom(hd(locales))) do
    with {:ok, locale_ids} <- exact_locale_ids(locales) do
      :persistent_term.put({:localize, :supported_locales}, with_root(locale_ids))

      # The cache holds the validated locales, negotiated among the supported
      # locales.
      Localize.Locale.Loader.clear_cache()
    end
  end

  def put_supported_locales(locales) do
    {:error, Localize.Utils.Helpers.invalid_value(locales, "a list of locale ids")}
  end

  # Each entry's CLDR locale, as a tag names it: `:en_GB` is `:"en-GB"`.
  # An entry that names no CLDR locale is an error, and nothing is stored.
  defp exact_locale_ids(locales) do
    results = Enum.map(locales, &Localize.Locale.exact_cldr_locale_id/1)

    error = Enum.find(results, &match?({:error, _exception}, &1))

    if is_nil(error) do
      {:ok, results |> Enum.map(fn {:ok, locale_id} -> locale_id end) |> Enum.uniq()}
    else
      error
    end
  end

  @doc """
  Returns a list of all known CLDR locale name atoms.

  ### Returns

  * A list of locale name atoms.

  ### Examples

      iex> locales = Localize.all_locale_ids()
      iex> :en in locales
      true

  """
  @spec all_locale_ids() :: [atom()]
  def all_locale_ids do
    Localize.SupplementalData.all_locale_ids()
  end

  @doc """
  Returns a list of all known CLDR locale ID atoms at or above the
  given coverage level.

  CLDR assigns each locale a coverage level of `:basic`,
  `:moderate`, or `:modern`. A locale at the `:modern` level is
  also included when requesting `:moderate` or `:basic`. A locale
  at `:moderate` is also included when requesting `:basic`.

  ### Arguments

  * `level` is one of `:basic`, `:moderate`, or `:modern`.

  ### Returns

  * A sorted list of locale ID atoms.

  * `{:error, exception}` if `level` is not a coverage level.

  ### Examples

      iex> locales = Localize.all_locale_ids(:modern)
      iex> :en in locales
      true

      iex> length(Localize.all_locale_ids(:basic)) >= length(Localize.all_locale_ids(:modern))
      true

  """
  @spec all_locale_ids(:basic | :moderate | :modern) :: [atom()] | {:error, Exception.t()}
  def all_locale_ids(level) when level in @coverage_levels do
    Localize.SupplementalData.coverage_levels()
    |> Map.fetch!(level)
  end

  def all_locale_ids(level) do
    {:error,
     Localize.InvalidValueError.exception(
       value: level,
       expected: :coverage_level,
       allowed_values: @coverage_levels
     )}
  end

  @doc """
  Returns whether a locale name is available in the CLDR
  repository.

  The name is resolved as a language tag, so its case and a POSIX `_`
  do not matter, and it is available when it names a CLDR locale
  exactly: `"en_GB"` and `"en-US"` (which is `en`) are, `"de-JP"`, which
  only inherits from `de`, is not.

  ### Arguments

  * `locale_name` is a locale identifier atom or string.

  ### Returns

  * `true` if the locale is available in CLDR.

  * `false` otherwise.

  ### Examples

      iex> Localize.available_locale_id?(:en)
      true

      iex> Localize.available_locale_id?("en_GB")
      true

      iex> Localize.available_locale_id?(:zzzz)
      false

  """
  @spec available_locale_id?(atom() | String.t()) :: boolean()
  def available_locale_id?(locale_name) do
    match?({:ok, _locale_id}, Localize.Locale.exact_cldr_locale_id(locale_name))
  end

  @doc """
  Returns a list of all known CLDR calendar types
  as atoms.

  The calendar types are internal CLDR values to
  identify localized month and day names, era names
  and other calendarical data.

  The calendars defined in the [localzie_calendars](https://hex.pm/packages/localize_calendars)
  embed the appropriate CLDR calendar type to support
  localization.

  ### Returns

  * A list of calendar type atoms.

  ### Examples

      iex> Localize.known_calendars()
      [:gregorian, :buddhist, :chinese, :coptic, :dangi, :ethiopic,
       :ethiopic_amete_alem, :hebrew, :indian, :islamic, :islamic_civil,
       :islamic_rgsa, :islamic_tbla, :islamic_umalqura, :japanese, :persian, :roc]

  """
  @spec known_calendars() :: [atom(), ...]
  def known_calendars do
    Localize.Calendar.known_calendars()
  end

  @doc """
  Returns a list of all known CLDR number system atoms.

  ### Returns

  * A list of number system atoms.

  ### Examples

      iex> systems = Localize.known_number_systems()
      iex> :latn in systems
      true

  """
  @spec known_number_systems() :: [atom()]
  def known_number_systems do
    Localize.Number.System.known_number_systems()
  end

  @doc """
  Returns the CLDR collation identifiers.

  See `Localize.Collation.known_collations/0` for details.

  ### Returns

  * A sorted list of collation identifier strings.

  ### Examples

      iex> "phonebk" in Localize.known_collations()
      true

  """
  @spec known_collations() :: [String.t(), ...]
  def known_collations do
    Localize.Collation.known_collations()
  end

  @doc """
  Returns the canonical IANA time zone names known to CLDR.

  See `Localize.DateTime.Timezone.known_timezones/0` for details.

  ### Returns

  * A sorted list of IANA time zone name strings.

  ### Examples

      iex> "Australia/Sydney" in Localize.known_timezones()
      true

  """
  @spec known_timezones() :: [String.t(), ...]
  def known_timezones do
    Localize.DateTime.Timezone.known_timezones()
  end

  @doc """
  Validates a territory code.

  Normalises the territory code and checks it against the CLDR
  validity data. Integer codes are zero-padded (e.g., `1` becomes
  `"001"`). String codes are uppercased.

  The returned code is canonical. CLDR deprecates and replaces some
  territory codes, and both the deprecated code and its replacement
  may be recognisable: `"UK"` is an alias for `"GB"`, as are the
  alpha-3 and numeric forms `"GBR"` and `"826"`, and `"AN"` (the
  former Netherlands Antilles) resolves to `"CW"`. Whichever form is
  supplied, the canonical code is returned.

  This matches `validate_locale/1`, which canonicalises the same
  aliases when they appear in a language tag, so the two functions
  agree on the territory for any given input.

  ### Arguments

  * `territory` is a territory code atom, string, or integer.

  ### Returns

  * `{:ok, territory_atom}` where `territory_atom` is the
    normalised territory atom.

  * `{:error, exception}` if the territory is not known.

  ### Examples

      iex> Localize.validate_territory(:US)
      {:ok, :US}

      iex> Localize.validate_territory("us")
      {:ok, :US}

      iex> Localize.validate_territory(1)
      {:ok, :"001"}

      iex> Localize.validate_territory("UK")
      {:ok, :GB}

      iex> Localize.validate_territory("GBR")
      {:ok, :GB}

      iex> Localize.validate_territory("AN")
      {:ok, :CW}

      iex> Localize.validate_territory(:ZZZZ)
      {:error, %Localize.UnknownTerritoryError{territory: :ZZZZ}}

  """
  @spec validate_territory(atom() | String.t() | integer()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def validate_territory(territory) do
    case Localize.Validity.Territory.validate(territory) do
      {:ok, nil, _status} ->
        validate_territory_alias(territory)

      {:ok, territory_atom, _status} ->
        {:ok, canonical_territory(territory_atom)}

      {:error, _reason} ->
        validate_territory_alias(territory)
    end
  end

  # Some codes CLDR replaces rather than lists — "UK" for "GB", "GBR" and
  # "826" likewise — so validation alone rejects them. Reached only after
  # validation has failed.
  defp validate_territory_alias(territory) do
    case aliased_territory(territory) do
      {:ok, territory_atom} -> {:ok, canonical_territory(territory_atom)}
      :none -> {:error, Localize.UnknownTerritoryError.exception(territory: territory)}
    end
  end

  # The territory a deprecated code is replaced by. The code may be of no
  # shape CLDR aliases, may have no replacement, and the replacement may be
  # no territory itself.
  defp aliased_territory(territory) do
    with {:ok, key} <- alias_key_of(territory),
         {:ok, replacement} <- replacement_of(key) do
      validated_territory(replacement)
    end
  end

  defp alias_key_of(territory) do
    case alias_key(territory) do
      key when is_binary(key) -> {:ok, key}
      _no_key -> :none
    end
  end

  defp replacement_of(key) do
    case territory_alias(key) do
      nil -> :none
      replacement -> {:ok, replacement}
    end
  end

  defp validated_territory(replacement) do
    case Localize.Validity.Territory.validate(replacement) do
      {:ok, territory_atom, _status} when not is_nil(territory_atom) -> {:ok, territory_atom}
      _not_a_territory -> :none
    end
  end

  # Other codes CLDR both lists and deprecates: "AN", "SU" and "DD" all
  # validate, and all have successors. Returning the code as supplied would
  # leave this function disagreeing with `validate_locale/1`, which resolves
  # `en-AN` to a territory of `:CW`. A single hop is enough — CLDR's
  # replacements are themselves current codes.
  defp canonical_territory(territory_atom) do
    case canonical_alias_of(territory_atom) do
      {:ok, canonical} -> canonical
      :none -> territory_atom
    end
  end

  defp canonical_alias_of(territory_atom) do
    with {:ok, replacement} <- replacement_of(Atom.to_string(territory_atom)) do
      validated_territory(replacement)
    end
  end

  # Numeric codes are three digits in the alias data, matching the zero
  # padding that validation itself applies.
  defp alias_key(territory) when is_integer(territory) do
    territory |> Integer.to_string() |> String.pad_leading(3, "0")
  end

  defp alias_key(territory) when is_atom(territory) or is_binary(territory) do
    # Kernel.to_string/1 explicitly: this module defines its own to_string/1
    # for localized formatting, which is not what is wanted here.
    territory |> Kernel.to_string() |> String.upcase()
  end

  defp alias_key(_territory) do
    nil
  end

  # A territory that was split has several replacements listed in CLDR's own
  # order — "AN" became CW, SX and BQ — and the first is the conventional
  # choice, which is what `validate_locale/1` also resolves to.
  defp territory_alias(key) do
    Localize.SupplementalData.aliases()
    |> Map.get(:region, %{})
    |> Map.get(key)
    |> case do
      nil -> nil
      replacement when is_binary(replacement) -> replacement
      [first | _rest] -> first
      _other -> nil
    end
  end

  @doc """
  Validates a currency code.

  Delegates to `Localize.Currency.validate_currency/1` so that all
  of the `validate_*` functions are available on the top-level
  module.

  ### Arguments

  * `currency` is a currency code atom or string (e.g., `:USD` or
    `"usd"`).

  ### Returns

  * `{:ok, currency_atom}` where `currency_atom` is the normalised
    upper-case currency atom.

  * `{:error, exception}` if the currency is not known.

  ### Examples

      iex> Localize.validate_currency(:USD)
      {:ok, :USD}

      iex> Localize.validate_currency("usd")
      {:ok, :USD}

  """
  @spec validate_currency(atom() | String.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  defdelegate validate_currency(currency), to: Localize.Currency

  @doc """
  Validates a script code.

  Normalises the script code (capitalised form, e.g., `"Latn"`)
  and checks it against the CLDR validity data.

  ### Arguments

  * `script` is a script code atom or string.

  ### Returns

  * `{:ok, script_atom}` where `script_atom` is the normalised
    script atom.

  * `{:error, exception}` if the script is not known.

  ### Examples

      iex> Localize.validate_script(:Latn)
      {:ok, :Latn}

      iex> Localize.validate_script("latn")
      {:ok, :Latn}

      iex> Localize.validate_script(:Xyzq)
      {:error, %Localize.UnknownScriptError{script: :Xyzq}}

  """
  @spec validate_script(atom() | String.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def validate_script(script) do
    case Localize.Validity.Script.validate(script) do
      {:ok, nil, _status} ->
        {:error, Localize.UnknownScriptError.exception(script: script)}

      {:ok, script_atom, _status} ->
        {:ok, script_atom}

      {:error, _} ->
        {:error, Localize.UnknownScriptError.exception(script: script)}
    end
  end

  @doc """
  Validates a CLDR calendar type.

  A CLDR calendar type names a calendar's data, as the IXDTF suffix
  `[u-ca=hebrew]` and a language tag's `-u-ca-` extension write it. It is
  not a calendar: a function that takes a calendar takes a module, which
  `Localize.Calendar.validate_calendar/1` checks. Use this where a CLDR
  calendar name is read, to resolve it before choosing the module.

  The type is checked against the list of known CLDR calendar types.
  BCP 47 short forms are accepted as aliases: `"gregory"` for
  `:gregorian`, `"ethioaa"` for `:ethiopic_amete_alem`, and
  `"islamicc"` for `:islamic_civil`. Dash-separated identifiers
  (e.g., `"islamic-umalqura"`) are normalised to underscore form.

  ### Arguments

  * `calendar_type` is a CLDR calendar type, an atom or a string.

  ### Returns

  * `{:ok, calendar_type}` where `calendar_type` is the
    canonical CLDR calendar type atom, or

  * `{:error, Localize.UnknownCalendarError.t()}` when it is not a
    known CLDR calendar type.

  ### Examples

      iex> Localize.validate_cldr_calendar_type(:gregorian)
      {:ok, :gregorian}

      iex> Localize.validate_cldr_calendar_type("persian")
      {:ok, :persian}

      iex> Localize.validate_cldr_calendar_type("islamic-umalqura")
      {:ok, :islamic_umalqura}

      iex> Localize.validate_cldr_calendar_type(:"islamic-umalqura")
      {:ok, :islamic_umalqura}

      iex> Localize.validate_cldr_calendar_type("ethioaa")
      {:ok, :ethiopic_amete_alem}

      iex> Localize.validate_cldr_calendar_type(:unknown)
      {:error, %Localize.UnknownCalendarError{calendar: :unknown}}

  """
  @doc since: "1.12.0"
  @spec validate_cldr_calendar_type(atom() | String.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def validate_cldr_calendar_type(calendar_type) when is_binary(calendar_type) do
    calendar_type
    |> normalize_calendar()
    |> known_calendar_type(calendar_type)
  end

  def validate_cldr_calendar_type(calendar_type) when is_atom(calendar_type) do
    # Fast path: the atom is already a canonical CLDR calendar type.
    # Slow path: the atom is a BCP 47 short form like `:"islamic-umalqura"`
    # — fall through to string normalization without interning anything new.
    if calendar_type in Localize.Calendar.known_calendars() do
      {:ok, calendar_type}
    else
      calendar_type
      |> Atom.to_string()
      |> normalize_calendar()
      |> known_calendar_type(calendar_type)
    end
  end

  def validate_cldr_calendar_type(calendar_type) do
    known_calendar_type(nil, calendar_type)
  end

  # The canonical type `normalize_calendar/1` found, or the error naming
  # what was given.
  defp known_calendar_type(nil, calendar_type) do
    {:error, Localize.UnknownCalendarError.exception(calendar: calendar_type)}
  end

  defp known_calendar_type(canonical_type, _calendar_type) do
    {:ok, canonical_type}
  end

  # Returns a known-calendar atom for the given string, or nil when the
  # string does not name a known calendar. Never interns a new atom.
  defp normalize_calendar(name) when is_binary(name) do
    normalised = name |> String.downcase() |> String.replace("-", "_")

    Map.get(@calendar_aliases, normalised) ||
      Map.get(known_calendar_strings(), normalised)
  end

  @doc """
  Validates a number system name.

  Checks the number system against the list of known CLDR
  number systems.

  ### Arguments

  * `number_system` is a number system name atom or string.

  ### Returns

  * `{:ok, number_system_atom}` where `number_system_atom` is the
    normalised number system atom.

  * `{:error, exception}` if the number system is not known.

  ### Examples

      iex> Localize.validate_number_system(:latn)
      {:ok, :latn}

      iex> Localize.validate_number_system("arab")
      {:ok, :arab}

      iex> Localize.validate_number_system(:unknown)
      {:error, %Localize.UnknownNumberSystemError{number_system: :unknown}}

  """
  @spec validate_number_system(atom() | String.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def validate_number_system(number_system) when is_binary(number_system) do
    case Map.get(known_number_system_strings(), number_system) do
      nil ->
        {:error, Localize.UnknownNumberSystemError.exception(number_system: number_system)}

      atom ->
        {:ok, atom}
    end
  end

  def validate_number_system(number_system) when is_atom(number_system) do
    if number_system in Localize.Number.System.known_number_systems() do
      {:ok, number_system}
    else
      {:error, Localize.UnknownNumberSystemError.exception(number_system: number_system)}
    end
  end

  def validate_number_system(number_system) do
    {:error, Localize.UnknownNumberSystemError.exception(number_system: number_system)}
  end

  @doc """
  Validates a territory subdivision code.

  > #### Iranian codes are known to be stale {: .warning}
  >
  > CLDR records under Known Issues that the ISO 3166-2 subdivision codes
  > for Iran changed in 2020 and that no equivalent stable codes yet exist
  > ([CLDR-19060](https://unicode-org.atlassian.net/browse/CLDR-19060)). The
  > `ir*` codes CLDR ships — and therefore the ones validated here — are the
  > pre-2020 set. An application storing an Iranian subdivision code should
  > expect to migrate it when CLDR settles on replacements.

  Normalises the subdivision code (lowercased) and checks it
  against the CLDR validity data.

  ### Arguments

  * `subdivision` is a subdivision code atom or string.

  ### Returns

  * `{:ok, subdivision_atom}` where `subdivision_atom` is the
    normalised subdivision atom.

  * `{:error, exception}` if the subdivision is not known.

  ### Examples

      iex> Localize.validate_territory_subdivision(:usca)
      {:ok, :usca}

      iex> Localize.validate_territory_subdivision("gbeng")
      {:ok, :gbeng}

      iex> Localize.validate_territory_subdivision(:zzzzz)
      {:error, %Localize.UnknownSubdivisionError{subdivision: :zzzzz}}

  """
  @spec validate_territory_subdivision(atom() | String.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def validate_territory_subdivision(subdivision) do
    case Localize.Validity.Subdivision.validate(subdivision) do
      {:ok, nil, _status} ->
        {:error, Localize.UnknownSubdivisionError.exception(subdivision: subdivision)}

      {:ok, subdivision_atom, _status} ->
        {:ok, subdivision_atom}

      {:error, _} ->
        {:error, Localize.UnknownSubdivisionError.exception(subdivision: subdivision)}
    end
  end

  @doc """
  Returns the affirmative responses a locale accepts.

  These are CLDR's POSIX `yesstr` messages: the forms a locale would
  accept as "yes" at a prompt. TR35 stores only the lower-case forms and
  leaves a consumer to derive the upper-case and abbreviated variants, so
  use `affirmative?/2` rather than comparing against this list directly.

  ### Arguments

  * `locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, responses}` where `responses` is a list of strings, most
    complete form first.

  * `{:error, exception}` if the locale is unknown.

  ### Examples

      iex> Localize.affirmative_responses(:en)
      {:ok, ["yes", "y"]}

      iex> Localize.affirmative_responses(:de)
      {:ok, ["ja", "j"]}

  """
  @spec affirmative_responses(locale()) :: {:ok, [String.t()]} | {:error, Exception.t()}
  def affirmative_responses(locale \\ get_locale()) do
    posix_responses(locale, :yes)
  end

  @doc """
  Returns the negative responses a locale accepts.

  These are CLDR's POSIX `nostr` messages. See `affirmative_responses/1`.

  ### Arguments

  * `locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, responses}` where `responses` is a list of strings, most
    complete form first.

  * `{:error, exception}` if the locale is unknown.

  ### Examples

      iex> Localize.negative_responses(:fr)
      {:ok, ["non", "n"]}

      iex> Localize.negative_responses(:ja)
      {:ok, ["いいえ", "n"]}

  """
  @spec negative_responses(locale()) :: {:ok, [String.t()]} | {:error, Exception.t()}
  def negative_responses(locale \\ get_locale()) do
    posix_responses(locale, :no)
  end

  @doc """
  Returns whether a response is affirmative in a locale.

  Matching folds case, since CLDR stores only the lower-case forms, and
  ignores surrounding whitespace. An unknown locale is not affirmative
  rather than an error — this sits on the input path, where a prompt needs
  an answer rather than an exception.

  ### Arguments

  * `response` is the string to test.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `true` if the response is one of the locale's affirmative forms.

  * `false` otherwise.

  ### Examples

      iex> Localize.affirmative?("Ja", locale: :de)
      true

      iex> Localize.affirmative?("y", locale: :de)
      false

      iex> Localize.affirmative?("oui", locale: :fr)
      true

  """
  @spec affirmative?(term(), Keyword.t()) :: boolean()
  def affirmative?(response, options \\ []) do
    matches_response?(response, options, &affirmative_responses/1)
  end

  @doc """
  Returns whether a response is negative in a locale.

  See `affirmative?/2` for the matching rules.

  ### Arguments

  * `response` is the string to test.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `true` if the response is one of the locale's negative forms.

  * `false` otherwise.

  ### Examples

      iex> Localize.negative?("NEIN", locale: :de)
      true

      iex> Localize.negative?("no", locale: :de)
      false

  """
  @spec negative?(term(), Keyword.t()) :: boolean()
  def negative?(response, options \\ []) do
    matches_response?(response, options, &negative_responses/1)
  end

  defp posix_responses(locale, key) do
    with {:ok, language_tag} <- validate_locale(locale),
         {:ok, posix} <- Localize.Locale.get(language_tag, [:posix]) do
      {:ok, Map.get(posix, key, [])}
    end
  end

  defp matches_response?(response, options, reader)
       when is_binary(response) and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, get_locale())

    case reader.(locale) do
      {:ok, responses} ->
        folded = response |> String.trim() |> String.downcase()
        Enum.any?(responses, &(String.downcase(&1) == folded))

      {:error, _unknown_locale} ->
        false
    end
  end

  defp matches_response?(_response, _options, _reader) do
    false
  end

  @doc """
  Returns the list of canonical measurement system atoms.

  The canonical names are derived from `bcp47/measure.xml` and
  mapped to the short forms `:metric`, `:us`, and `:uk`.

  ### Returns

  * A list of measurement system atoms.

  ### Examples

      iex> Localize.measurement_systems()
      [:metric, :uk, :us]

  """
  @spec measurement_systems() :: [atom()]
  def measurement_systems do
    Localize.SupplementalData.measurement_systems()
    |> Map.fetch!(:systems)
    |> Map.keys()
    |> Enum.sort()
  end

  @doc """
  Validates a measurement system type.

  Accepts canonical names (`:metric`, `:us`, `:uk`) as well as
  aliases defined in CLDR (`:imperial`, `:ussystem`, `:uksystem`).
  Aliases are resolved to the canonical short name.

  ### Arguments

  * `system` is a measurement system atom or string.

  ### Returns

  * `{:ok, canonical_atom}` where `canonical_atom` is the
    canonical measurement system atom.

  * `{:error, exception}` if the measurement system is not known.

  ### Examples

      iex> Localize.validate_measurement_system(:metric)
      {:ok, :metric}

      iex> Localize.validate_measurement_system("us")
      {:ok, :us}

      iex> Localize.validate_measurement_system(:imperial)
      {:ok, :uk}

      iex> Localize.validate_measurement_system(:ussystem)
      {:ok, :us}

      iex> Localize.validate_measurement_system(:klingon)
      {:error, %Localize.UnknownMeasurementSystemError{measurement_system: :klingon}}

  """
  @spec validate_measurement_system(atom() | String.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  # The systems and their aliases are read first and the binary is matched
  # against their names, rather than against whichever of their atoms the VM
  # happens to have seen: an `existing_atom/1` gate refused "ussystem" and
  # "imperial" until something else had loaded the data, the shape of #70.
  # No atom is made from the input.
  def validate_measurement_system(system) when is_binary(system) do
    %{systems: systems, aliases: aliases} = Localize.SupplementalData.measurement_systems()
    name = String.downcase(system)
    known = Enum.find(Map.keys(systems) ++ Map.keys(aliases), &(Atom.to_string(&1) == name))

    if is_nil(known) do
      {:error, Localize.UnknownMeasurementSystemError.exception(measurement_system: system)}
    else
      validate_measurement_system(known)
    end
  end

  def validate_measurement_system(system) when is_atom(system) do
    %{systems: systems, aliases: aliases} = Localize.SupplementalData.measurement_systems()

    cond do
      Map.has_key?(systems, system) ->
        {:ok, system}

      Map.has_key?(aliases, system) ->
        {:ok, Map.fetch!(aliases, system)}

      true ->
        {:error, Localize.UnknownMeasurementSystemError.exception(measurement_system: system)}
    end
  end

  def validate_measurement_system(system) do
    {:error, Localize.UnknownMeasurementSystemError.exception(measurement_system: system)}
  end

  @doc """
  Validates a locale identifier or language tag.

  Ensures that the given locale can be resolved to a known CLDR
  locale. When given a binary locale identifier, it is parsed into
  a `t:Localize.LanguageTag.t/0`. When given an existing language tag
  whose `:matched_locale_id` is not yet populated, a best-match
  resolution is attempted using `Localize.LanguageTag.best_match/3`.

  POSIX-style locale names (e.g. `"pt_BR"`, `"zh_Hans"`) are
  accepted — underscores are normalized to hyphens before parsing.
  A POSIX locale value as `LANG` holds it is accepted too: the
  codeset is left out (`"de_DE.UTF-8"` is `de-DE`), the modifier
  `@euro` is `-u-cu-eur`, a script's name is its script
  (`"sr_RS@latin"` is `sr-Latn-RS`), another modifier is a variant
  (`"ca_ES@valencia"`), and the portable locale `"C"` or `"POSIX"`
  is `en-US-u-va-posix`.

  ## Locale resolution

  The `:matched_locale_id` field on the returned language tag is the
  CLDR locale whose data the tag gets, found in two steps:

  * `Localize.LanguageTag.new/1` finds the CLDR locale by TR35's
    resource-bundle lookup over every CLDR locale: the locale itself
    where CLDR has it, else the first CLDR locale it inherits from,
    else the root, `:und`.

  * If `config :localize, supported_locales: [...]` is configured, the
    request itself is negotiated against them as ICU's `LocaleMatcher`
    negotiates: the nearest supported locale within
    `Localize.LanguageTag.best_match/3`'s default distance, below CLDR's
    default script distance, and when none is, the default locale
    (`default_locale/0`) where it is supported, else the first supported
    locale, as ICU takes the default locale set for it. Supporting every
    CLDR locale negotiates nothing. The request is negotiated rather than the locale it
    inherits from: `pt-BE` inherits from `pt`, but CLDR rates it nearer
    `pt-PT`. A request for the root locale resolves to the root, which
    is always supported.

  Validated locale results are cached in an ETS table so
  repeated calls with the same identifier are fast (~1µs).

  > #### Valid tags always resolve {: .warning}
  >
  > A syntactically valid language tag always resolves, even when
  > CLDR has no data for the language. For example,
  > `validate_locale("tlh")` (Klingon, a valid ISO 639 code with no
  > CLDR data) succeeds with a `:matched_locale_id` of `:und`, not an
  > error, and `validate_locale("ru-Latn")`, a script CLDR has no
  > Russian locale for, does too. With `:supported_locales`
  > configured, a locale that matches none of them, these included,
  > resolves to the default locale, which may not be what the caller
  > expected.
  >
  > Identifiers that do not parse as a valid language tag —
  > including unknown language subtags such as `"xyzzy"` — are
  > rejected with `Localize.InvalidLocaleError` before matching.
  >
  > For strict validation (e.g. resolving configuration values),
  > use `Localize.LanguageTag.best_match/3` with a threshold of
  > `0` to accept only exact matches after likely-subtag
  > resolution.

  ### Arguments

  * `locale` is a locale identifier binary, an atom, a
    `t:Localize.LanguageTag.t/0`, or the subtags of a locale as
    `{language, script, territory, variants}`: canonical language,
    script and territory atoms such as `:und`, `:Latn` and `:BR`, `nil`
    for a script or territory not named, and a list of variant strings.
    The subtags form lets a caller that holds subtags, such as a
    territory read from a host name, resolve a locale without
    assembling its text.

  ### Returns

  * `{:ok, language_tag}` where `language_tag` is a
    `t:Localize.LanguageTag.t/0` with a populated `:matched_locale_id`.

  * `{:error, Localize.InvalidLocaleError.t()}` if the locale
    identifier cannot be parsed into a valid language tag, or is
    `nil`. The language code `nil` (Nila) is refused too, since its
    atom is `nil`. Subtags are refused unless each is a valid subtag
    in its own place, written as Localize writes it.

  * `{:error, Localize.UnknownLocaleError.t()}` if the locale
    parses successfully but does not match any known CLDR locale
    (or any supported locale, when configured).

  ### Examples

      iex> {:ok, tag} = Localize.validate_locale("en")
      iex> tag.matched_locale_id
      :en

  A POSIX name resolves to the CLDR locale `:pt` whatever is
  configured. Its `:matched_locale_id` is the configured locale
  whose data serves it: `:pt` when `pt` is supported.

      iex> {:ok, tag} = Localize.validate_locale("pt_BR")
      iex> tag.resolved_locale_id
      :pt

      iex> {:error, %Localize.InvalidLocaleError{}} = Localize.validate_locale(nil)

      iex> {:ok, tag} = Localize.validate_locale({:und, nil, :BR, []})
      iex> {tag.canonical_locale_id, tag.resolved_locale_id}
      {"und-BR", :pt}

      iex> {:error, %Localize.InvalidLocaleError{}} =
      ...>   Localize.validate_locale({:en, nil, :"US-x-foo", []})

  """
  @spec validate_locale(
          Localize.LanguageTag.t()
          | String.t()
          | atom()
          | {atom(), atom() | nil, atom() | nil, [String.t()]}
        ) ::
          {:ok, Localize.LanguageTag.t()} | {:error, Exception.t()}
  def validate_locale(locale)

  # A struct built by hand can carry fields of the wrong shape, which are
  # reported as an invalid locale rather than raised on.
  # A tag that carries a `:matched_locale_id` is valid at all times and is
  # returned as it stands. Validating a locale string or atom restricts it to
  # a supported locale and records that id, so a tag that has one has been
  # through this already; checking it again walked every field and tested the
  # supported set once more on each call, which one
  # `Localize.Interval.to_string/3` did 126 times.
  def validate_locale(%Localize.LanguageTag{matched_locale_id: matched_locale_id} = language_tag)
      when not is_nil(matched_locale_id) do
    {:ok, language_tag}
  end

  # `Localize.LanguageTag.parse/1` returns a tag with no `:matched_locale_id`: it
  # is the identifier as written, not yet restricted to a locale Localize has
  # data for, and `validate_fields/1` is what turns its string subtags into
  # atoms. Such a tag is resolved here, once, and carries its id afterwards.
  def validate_locale(%Localize.LanguageTag{} = language_tag) do
    case Localize.LanguageTag.validate_fields(language_tag) do
      {:ok, %Localize.LanguageTag{matched_locale_id: nil} = tag} -> resolve_matched_locale(tag)
      {:ok, tag} -> maybe_restrict_to_supported(tag)
      {:error, _exception} = error -> error
    end
  end

  def validate_locale(locale_id) when is_binary(locale_id) do
    case locale_cache_lookup(locale_id) do
      {:ok, _tag} = cached -> cached
      :miss -> resolve_and_cache_locale(locale_id)
    end
  end

  # `nil` is not a locale. As an atom it would be read as the language
  # subtag `nil` (Nila) and resolve to the default locale.
  def validate_locale(locale_id) when is_atom(locale_id) and not is_nil(locale_id) do
    validate_locale(Atom.to_string(locale_id))
  end

  # A locale given by its subtags, such as a territory read from a host
  # name, is resolved from the name `Localize.LanguageTag` writes for those
  # subtags, so the parser checks each subtag as it checks any locale and
  # the caller assembles no text. Parsing that name must give back the same
  # subtags, so each is one subtag in its own place, as Localize writes it.
  def validate_locale({language, script, territory, variants} = subtags)
      when is_atom(language) and not is_nil(language) and is_atom(script) and
             is_atom(territory) and is_list(variants) do
    name = subtags_name(subtags)

    if parsed_subtags(name) == {:ok, subtags} do
      validate_locale(name)
    else
      {:error, Localize.InvalidLocaleError.exception(locale_id: inspect(subtags))}
    end
  end

  def validate_locale(invalid) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: inspect(invalid))}
  end

  # Variants that are not strings have no name, and no parse gives them back.
  defp subtags_name({_language, _script, _territory, variants} = subtags) do
    if Enum.all?(variants, &is_binary/1) do
      Localize.LanguageTag.from_subtags(subtags).requested_locale_id
    else
      nil
    end
  end

  defp parsed_subtags(name) when is_binary(name) do
    case Localize.LanguageTag.parse(name) do
      {:ok, parsed} -> Localize.LanguageTag.requested_subtags(parsed)
      {:error, _exception} = error -> error
    end
  end

  defp parsed_subtags(nil) do
    :error
  end

  defp resolve_and_cache_locale(locale_id) do
    result =
      case Localize.LanguageTag.new(locale_id) do
        {:ok, language_tag} ->
          resolve_matched_locale(language_tag)

        {:error, _reason} ->
          {:error, Localize.InvalidLocaleError.exception(locale_id: locale_id)}
      end

    locale_cache_store(locale_id, result)
    result
  end

  # The memo of `validate_locale/1` is keyed by the caller's input exactly as
  # given: it remembers a function's answer for its argument, and rewrites no
  # locale. Two spellings of one locale are two entries.
  defp locale_cache_lookup(locale_id) do
    if :ets.whereis(@locale_cache_table) != :undefined do
      case :ets.lookup(@locale_cache_table, locale_id) do
        [{^locale_id, result}] -> result
        [] -> :miss
      end
    else
      :miss
    end
  end

  defp locale_cache_store(locale_id, {:ok, _tag} = result) do
    # The table is `:protected` and owned by `Localize.Locale.Loader`;
    # writes are routed through the owner. The latency cost (mailbox
    # enqueue + `:ets.insert/2`) is negligible compared with the
    # validation work that produced `result`.
    Localize.Locale.Loader.cache_store({locale_id, result})
  end

  defp locale_cache_store(_cache_key, {:error, _}) do
    :ok
  end

  # A tag's CLDR locale. Without `:supported_locales` configured it is the
  # locale `Localize.LanguageTag.new/1` finds by TR35's resource-bundle
  # lookup, the same whatever Localize runs with. With them configured, the
  # request itself is negotiated against them as ICU's `LocaleMatcher`
  # negotiates: the closest supported locale within the default distance,
  # else the first supported one. The bundle locale is not taken first:
  # CLDR rates `pt-BE` closer to `pt-PT` than to the `pt` it inherits from.
  defp maybe_restrict_to_supported(%Localize.LanguageTag{} = tag) do
    if restricted_supported_locales?() do
      negotiate(tag)
    else
      {:ok, tag}
    end
  end

  # A tag with no configured locale yet is served by the locale it resolves
  # to, or by the configured locale negotiation chooses where the
  # supported locales are restricted. A parsed tag is resolved first, by
  # the steps `Localize.LanguageTag.new/1` takes.
  defp resolve_matched_locale(%Localize.LanguageTag{resolved_locale_id: nil} = language_tag) do
    with {:ok, resolved} <- Localize.LanguageTag.from_parsed(language_tag) do
      resolve_matched_locale(resolved)
    end
  end

  defp resolve_matched_locale(%Localize.LanguageTag{resolved_locale_id: resolved_locale_id} = tag) do
    tag
    |> Localize.LanguageTag.put_matched_locale_id(resolved_locale_id)
    |> maybe_restrict_to_supported()
  end

  # The request as asked for, so that a request for the root matches the
  # root: a validated `und` carries the likely subtags `en-Latn-US`. A
  # request that matches none of the supported locales takes the default
  # locale, as ICU's `LocaleMatcher` takes the default locale set for it.
  defp negotiate(%Localize.LanguageTag{} = language_tag) do
    desired = language_tag.canonical_locale_id || language_tag
    supported = supported_locales()
    distance = Localize.LanguageTag.default_distance()

    case Localize.LanguageTag.best_match(desired, supported, distance) do
      {:ok, matched_locale_id, _score} ->
        {:ok, Localize.LanguageTag.put_matched_locale_id(language_tag, matched_locale_id)}

      {:error, %Localize.LocaleMatchError{}} ->
        {:ok,
         Localize.LanguageTag.put_matched_locale_id(language_tag, fallback_locale_id(supported))}

      {:error, _} ->
        locale_id = Localize.LanguageTag.to_string(language_tag)
        {:error, Localize.UnknownLocaleError.exception(locale_id: locale_id)}
    end
  end

  # The default locale where it is supported, else the first supported
  # locale that is not the root. Setting the default clears the validations
  # cached before, so none keeps an earlier default.
  defp fallback_locale_id(supported) do
    %Localize.LanguageTag{matched_locale_id: default_locale_id} = default_locale()

    if default_locale_id != :und and default_locale_id in supported do
      default_locale_id
    else
      Enum.find(supported, &(&1 != :und))
    end
  end

  # Whether the application supports fewer than every CLDR locale, in its
  # configuration or with `put_supported_locales/1`. Supporting them all
  # negotiates nothing: every request has its own CLDR locale.
  defp restricted_supported_locales? do
    configured =
      not is_nil(:persistent_term.get({:localize, :supported_locales}, nil)) or
        is_list(Application.get_env(:localize, :supported_locales))

    configured and
      length(supported_locales()) < length(Localize.SupplementalData.all_locale_ids())
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = known_calendar_strings()
    _ = known_number_system_strings()
    :ok
  end
end
