defmodule Localize.Collation.Tailoring.LocaleDefaults do
  # Preset collation option defaults for common locales.
  #
  # Maps languages to their standard collation option overrides as
  # defined by CLDR. These defaults are applied before any explicit
  # BCP47 `-u-` extension keys.
  #
  @moduledoc false

  # Known defect, plans/locale-as-text-audit.md: Collation locale defaults.
  # credo:disable-for-next-line Localize.Credo.LocaleAsText
  @locale_defaults %{
    "cu" => [case_first: :upper],
    "da" => [case_first: :upper],
    "mt" => [case_first: :upper],
    "nb" => [case_first: :upper],
    "nn" => [case_first: :upper],
    "no" => [case_first: :upper]
  }

  @doc """
  Get option overrides for a locale.

  ### Arguments

  * `locale` - a `t:Localize.LanguageTag.t/0`, or a locale name as an
    atom or a binary, which is validated first.

  ### Returns

  A keyword list of option overrides, or an empty list if no defaults exist
  for the locale's language or any of its parents'.

  ### Examples

      iex> Localize.Collation.Tailoring.LocaleDefaults.options_for("da")
      [case_first: :upper]

      iex> Localize.Collation.Tailoring.LocaleDefaults.options_for("en")
      []

  """
  @spec options_for(Localize.LanguageTag.t() | atom() | String.t()) :: keyword()
  def options_for(%Localize.LanguageTag{} = language_tag) do
    language_tag
    |> collation_locales()
    |> Enum.find_value([], &Map.get(@locale_defaults, &1))
  end

  def options_for(locale) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> options_for(language_tag)
      {:error, _reason} -> []
    end
  end

  # The tag's language, then the locales of its collation chain: collation
  # data inherits along TR35's `collations` component, not the main
  # parents. The language comes first so a language that is not a CLDR
  # locale, such as `cu`, still finds its own defaults; the root has none.
  defp collation_locales(language_tag) do
    case Localize.Locale.fallback_chain(language_tag, component: :collations) do
      {:ok, chain} -> [language_of(language_tag) | Enum.map(chain, &Atom.to_string/1)]
      {:error, _reason} -> [language_of(language_tag)]
    end
  end

  @doc """
  Get the default collation type for a locale.

  ### Arguments

  * `locale` - a `t:Localize.LanguageTag.t/0`, or a locale name as an
    atom or a binary, which is validated first.

  ### Returns

  The collation type CLDR makes the locale's default, from the
  `defaultCollation` of the first locale on its collation chain that
  declares one, or `:standard`. A locale that does not validate is
  `:standard`.

  ### Examples

      iex> Localize.Collation.Tailoring.LocaleDefaults.default_type("de")
      :standard

      iex> Localize.Collation.Tailoring.LocaleDefaults.default_type("zh")
      :pinyin

      iex> Localize.Collation.Tailoring.LocaleDefaults.default_type("zh-Hant")
      :stroke

  """
  @spec default_type(Localize.LanguageTag.t() | atom() | String.t()) :: atom()
  def default_type(%Localize.LanguageTag{} = language_tag) do
    Localize.Collation.Tailoring.default_type(language_tag)
  end

  def default_type(locale) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> default_type(language_tag)
      {:error, _reason} -> :standard
    end
  end

  # The defaults are keyed by the language subtag's text, which a validated
  # tag carries as an atom.
  defp language_of(%Localize.LanguageTag{language: language}) do
    Atom.to_string(language)
  end
end
