defmodule Localize.Collation.Tailoring.LocaleDefaults do
  # The default collation type of a locale. A collation's settings, such
  # as `[caseFirst upper]`, come from its tailoring's rules alone (TR35
  # Setting Options), so `da-u-co-search` keeps its `[caseFirst off]`.
  #
  @moduledoc false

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
end
