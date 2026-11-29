defmodule Localize.LanguageTag.Sigil do
  @moduledoc """
  Implements a `sigil_l/2` macro for
  constructing `t:Localize.LanguageTag` structs.

  """

  @doc """
  Handles sigil `~l` for language tags.

  The tag is built at compile time as `Localize.LanguageTag.new/1`
  builds it, not as `Localize.validate_locale/1` does: it is
  canonicalized, carries its likely subtags and its
  `resolved_locale_id`, and leaves `matched_locale_id` `nil`. Which
  configured locale serves a tag depends on `:supported_locales`, which
  can change at runtime, so it cannot be fixed when the code is
  compiled.

  Every public Localize function validates a tag it is given, so a
  `~l` tag can be passed to any of them. Code that reads
  `matched_locale_id` itself passes the tag through
  `Localize.validate_locale/1` first, which fills it in against the
  configuration in force at the time.

  ### Arguments

  * `locale_id` is a [BCP 47](https://unicode-org.github.io/cldr/ldml/tr35.html#Identifiers)
    locale identifier as a string.

  ### Options

  * `u` parses the locale but does not add likely subtags or resolve
    its CLDR locale, so `resolved_locale_id` is `nil` as well.

  ### Returns

  * a `t:Localize.LanguageTag.t/0` struct, or

  * raises an exception at compile time when `locale_id` is not a valid
    locale identifier.

  ### Examples

      iex> import Localize.LanguageTag.Sigil
      iex> tag = ~l(en-US-u-ca-gregory)
      iex> tag.language
      :en

      iex> import Localize.LanguageTag.Sigil
      iex> tag = ~l(en)
      iex> {tag.resolved_locale_id, tag.matched_locale_id}
      {:en, nil}
      iex> {:ok, validated} = Localize.validate_locale(tag)
      iex> validated.matched_locale_id
      :en

      iex> import Localize.LanguageTag.Sigil
      iex> tag = ~l(en)u
      iex> tag.requested_locale_id
      "en"

  """
  defmacro sigil_l(locale_id, [?u]) do
    {:<<>>, _, [locale_id]} = locale_id

    case Localize.LanguageTag.parse(locale_id) do
      {:ok, language_tag} ->
        quote do
          unquote(Macro.escape(language_tag))
        end

      {:error, exception} ->
        raise exception
    end
  end

  defmacro sigil_l(locale_id, _opts) do
    {:<<>>, _, [locale_id]} = locale_id

    case Localize.LanguageTag.new(locale_id) do
      {:ok, language_tag} ->
        quote do
          unquote(Macro.escape(language_tag))
        end

      {:error, exception} ->
        raise exception
    end
  end
end
