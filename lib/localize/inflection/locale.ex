defmodule Localize.Inflection.Locale do
  @moduledoc false

  # Locale resolution for the inflection data. Public APIs accept a locale
  # identifier (an atom or a string, in BCP 47 or POSIX form) or a
  # `Localize.LanguageTag`; each is validated, and inflection data is found
  # by the language atom the data tables are keyed by.
  #
  # Upstream names its resources after the locale as written (`zh_TW`,
  # `zh_Hant`) and walks them by dropping the last subtag. Those names are
  # handled here as `{language, script, territory}` subtag tuples read from
  # the validated tag's canonical id, never as text, so `zh-TW` is
  # `{:zh, nil, :TW}` and not the maximized `{:zh, :Hant, :TW}` whose walk
  # upstream does not take.

  alias Localize.Inflection.{DataDir, Provider}
  alias Localize.LanguageTag

  # The languages the Unicode inflection project supports (its
  # supported-locales groups). Inflection data is optional, so a
  # supported language whose data has not been downloaded is a
  # distinct condition from an unsupported language.
  @supported ~w(ar bg bn ca cs da de el en es fi fr gu he hi hr hu id is it
                ja kk kn ko lt ml mr ms nb nl or pa pl pt ro ru sk sr sv ta
                te th tr uk ur vi yue zh)a

  @typedoc "An upstream resource name as `{language, script, territory}`."
  @type subtags :: {atom, atom | nil, atom | nil}

  @doc """
  Returns the subtags upstream names a locale's resources by: the
  language, script and territory of the validated locale as it was
  requested, canonicalized but not maximized, without variants or
  extensions. `"zh-TW-u-ca-roc"` is `{:zh, nil, :TW}` and `"iw"` is
  `{:he, nil, nil}`.

  ### Returns

  * `{:ok, subtags}`, or

  * `{:error, exception}` when the locale does not validate.

  """
  def requested_subtags(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, {language, script, territory, _variants}} <-
           LanguageTag.requested_subtags(language_tag) do
      {:ok, {language, script, territory}}
    end
  end

  @doc """
  Resolves a locale to the language atom whose data artifact is
  available, downloading it on demand when permitted.

  The locale is validated, so a deprecated language reads its
  replacement's data (`iw` reads `he`). Upstream finds its data by
  dropping the last subtag of the locale (`upstream_fallback/1`), and
  every artifact is a language's, so the data is the requested
  language's: `en-AU` reads `en`, `zh-TW` reads `zh` and `sr-Latn` reads
  `sr`. This is not CLDR inheritance, whose parent for `zh-TW`
  (`zh-Hant`) is the root. When the data is not present locally, it is
  fetched from the CDN if runtime downloads are permitted (the locale
  provider's `Localize.Locale.Provider.allow_download?/0` gate, `false`
  by default).

  ### Returns

  * `{:ok, language}` when the data is available.

  * `{:error, %Localize.InvalidLocaleError{}}` when the locale does not
    validate.

  * `{:error, %Localize.InflectionDataNotAvailableError{}}` when
    the language is supported but its inflection data is not present
    and could not be downloaded (downloads disabled or fetch failed).

  * `{:error, %Localize.InflectionNotSupportedError{}}` when the
    language is not supported by the inflection data.

  """
  def resolve(locale) do
    with {:ok, {language, _script, _territory}} <- requested_subtags(locale) do
      resolve_language(language, locale)
    end
  end

  defp resolve_language(language, locale) when language in @supported do
    if artifact?(language) do
      {:ok, language}
    else
      fetch_artifact(language, locale)
    end
  end

  defp resolve_language(_language, locale) do
    {:error, Localize.InflectionNotSupportedError.exception(locale: locale)}
  end

  # Fetches the language's artifact on demand when runtime downloads are
  # permitted (reusing the locale provider's `allow_download?/0` gate),
  # writing it into the data directory so the next resolve finds it
  # locally. When downloads are disabled, or the fetch fails, the data is
  # reported not-yet-available for the originally requested locale. Never
  # raises: transport and filesystem failures degrade to an error tuple.
  defp fetch_artifact(language, locale) do
    if Localize.Locale.Provider.allow_download?() do
      file_name = file_name(language)

      with {:ok, body} <- Provider.download_file(file_name),
           :ok <- written(DataDir.path(file_name), body, locale) do
        {:ok, language}
      end
    else
      unavailable(locale)
    end
  end

  # A filesystem failure is reported for the locale asked for; the posix
  # reason names a path the caller never gave.
  defp written(path, body, locale) do
    case File.mkdir_p(DataDir.dir()) do
      :ok -> written_file(path, body, locale)
      {:error, _posix} -> unavailable(locale)
    end
  end

  defp written_file(path, body, locale) do
    case File.write(path, body) do
      :ok -> :ok
      {:error, _posix} -> unavailable(locale)
    end
  end

  defp unavailable(locale) do
    {:error, Localize.InflectionDataNotAvailableError.exception(locale: locale)}
  end

  @doc """
  Returns the languages supported by the inflection data, as language
  atoms.

  """
  def supported do
    @supported
  end

  @doc """
  Returns the subtags upstream falls back to: the subtags with the last
  one present dropped, ICU's `ULocale::getFallback`, which upstream's
  `LocaleUtils::getFallbackPair` applies where its own fallbacks name
  nothing; `nil` for a bare language. This names upstream's resources the
  way upstream does; it is not locale inheritance, which
  `Localize.Locale.parent/2` gives.

  """
  def upstream_fallback({language, script, territory}) when not is_nil(territory) do
    {language, script, nil}
  end

  def upstream_fallback({language, script, nil}) when not is_nil(script) do
    {language, nil, nil}
  end

  def upstream_fallback({_language, nil, nil}) do
    nil
  end

  @doc """
  Returns the name of a language's data artifact.

  """
  def file_name(language) when is_atom(language) do
    Atom.to_string(language) <> ".etf"
  end

  @doc """
  Returns true when a data artifact exists for the language atom.

  """
  def artifact?(language) when is_atom(language) do
    File.exists?(DataDir.path(file_name(language)))
  end
end
