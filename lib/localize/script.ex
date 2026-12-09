defmodule Localize.Script do
  @moduledoc """
  Provides script name localization functions built on the
  Unicode CLDR repository.

  Script display names are loaded on demand from the locale
  data provider. Each locale provides localized names for
  script codes in one or more forms.

  ## Name alternatives

  CLDR records several names per script, selected with the `:prefer`
  option (`:style` is accepted as an older spelling):

  * `:standard` — the default form, suitable for combining with
    a language name in a locale pattern (e.g., "Simplified").

  * `:short` — a shorter form when available (e.g., "UCAS"
    instead of "Unified Canadian Aboriginal Syllabics"). Falls
    back to `:standard` when unavailable.

  * `:stand_alone` — a stand-alone form when the script name
    differs from its combined form (e.g., "Simplified Han"
    instead of "Simplified"). Falls back to `:standard` when
    unavailable.

  * `:variant` — an alternative variant name (e.g.,
    "Perso-Arabic" instead of "Arabic"). Falls back to
    `:standard` when unavailable.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.Locale.LocaleDisplay
  alias Localize.Utils.Helpers

  @preferences [:standard, :short, :stand_alone, :variant]

  # ── Display names ───────────────────────────────────────────

  @doc """
  Returns the localized display name for a script code.

  ### Arguments

  * `script` is a script code atom or string (e.g., `:Latn`,
    `"Cyrl"`).

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  * `:prefer` is one of `:standard`, `:short`, `:stand_alone`,
    or `:variant`. The default is `:standard`. If the requested
    name is not available for a script, falls back to
    `:standard`. `:style` is accepted as an older spelling of
    this option.

  * `:fallback` is a boolean. When `true` and the script
    is not found in the specified locale, falls back to the
    default locale. The default is `false`.

  * `:capitalization` is the context the name stands in, as CLDR's
    context transforms case it: `:middle_of_sentence` (the default)
    leaves the name as CLDR writes it, `:begin_sentence` titlecases its
    first word, and `:ui_list_or_menu` or `:stand_alone` case it as the
    display locale's data says, so a French language name is "Français"
    in a menu. See `Localize.ContextTransform`.

  ### Returns

  * `{:ok, name}` where `name` is the localized script name.

  * `{:error, exception}` if the script code is not found
    in the locale.

  ### Examples

      iex> Localize.Script.display_name(:Latn)
      {:ok, "Latin"}

      iex> Localize.Script.display_name("Cyrl")
      {:ok, "Cyrillic"}

      iex> Localize.Script.display_name(:Hans, prefer: :stand_alone)
      {:ok, "Simplified Han"}

      iex> Localize.Script.display_name(:Arab, prefer: :variant)
      {:ok, "Perso-Arabic"}

  """
  @spec display_name(atom() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def display_name(script, options \\ [])

  def display_name(script, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, style} <- LocaleDisplay.preference_from_options(options, @preferences),
         {:ok, fallback} <- validate_fallback(Keyword.get(options, :fallback, false)),
         {:ok, script_atom} <- normalize_script_code(script),
         {:ok, language_tag} <- Localize.Locale.display_locale(locale) do
      result =
        case lookup_script(script_atom, language_tag, style) do
          {:ok, _} = result ->
            result

          {:error, _} = error ->
            display_name_fallback(fallback, script_atom, style, error)
        end

      Localize.ContextTransform.capitalize(result, :script, options, language_tag)
    end
  end

  def display_name(_script, options) do
    {:error, Helpers.invalid_options(options)}
  end

  defp display_name_fallback(true, script_atom, style, _error) do
    lookup_script(script_atom, Localize.default_locale(), style)
  end

  defp display_name_fallback(false, _script_atom, _style, error) do
    error
  end

  @doc """
  Same as `display_name/2` but raises on error.

  ### Arguments

  * `script` is a script code atom or string (e.g., `:Latn`,
    `"Cyrl"`).

  * `options` is a keyword list of options.

  ### Options

  * See `display_name/2` for the supported options.

  ### Returns

  * The localized script name as a string.

  * Raises an exception if the script code is not found
    in the locale.

  ### Examples

      iex> Localize.Script.display_name!(:Latn)
      "Latin"

      iex> Localize.Script.display_name!(:Hans, prefer: :stand_alone)
      "Simplified Han"

  """
  @spec display_name!(atom() | String.t(), Keyword.t()) :: String.t()
  def display_name!(script, options \\ []) do
    case display_name(script, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  # ── Per-locale script data ──────────────────────────────────

  @doc """
  Returns a sorted list of script codes that have localized names
  in a locale.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  ### Returns

  * `{:ok, codes}` where `codes` is a sorted list of script
    code atoms.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, codes} = Localize.Script.scripts_for()
      iex> :Latn in codes
      true

  """
  @spec scripts_for(Keyword.t()) ::
          {:ok, [atom()]} | {:error, Exception.t()}
  def scripts_for(options \\ [])

  def scripts_for(options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.Locale.display_locale(locale),
         {:ok, scripts} <- load_scripts(language_tag) do
      {:ok, scripts |> Map.keys() |> Enum.sort()}
    end
  end

  def scripts_for(options) do
    {:error, Helpers.invalid_options(options)}
  end

  @doc """
  Returns a map of script codes to their localized names in a
  locale.

  ### Arguments

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  ### Returns

  * `{:ok, scripts_map}` where `scripts_map` is a map of
    `%{script_atom => %{standard: name, ...}}`.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, scripts} = Localize.Script.script_names_for()
      iex> scripts[:Latn]
      %{standard: "Latin"}

  """
  @spec script_names_for(Keyword.t()) ::
          {:ok, %{atom() => map()}} | {:error, Exception.t()}
  def script_names_for(options \\ [])

  def script_names_for(options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, language_tag} <- Localize.Locale.display_locale(locale) do
      load_scripts(language_tag)
    end
  end

  def script_names_for(options) do
    {:error, Helpers.invalid_options(options)}
  end

  # ── Unicode scripts ─────────────────────────────────────────

  @doc """
  Returns the CLDR script subtag of a Unicode script.

  A Unicode script is named as the `unicode` library's
  `Unicode.script/1` names it, such as `:han` or `:latin`; its
  CLDR script subtag is the ISO 15924 code a language tag and
  CLDR's data use, such as `:Hani` or `:Latn`. The mapping is
  CLDR's script metadata.

  ### Arguments

  * `unicode_script` is a Unicode script name atom, such as
    `:han`, `:latin`, `:common` or `:unknown`.

  ### Returns

  * `{:ok, script}` where `script` is the CLDR script subtag
    atom, or

  * `{:error, %Localize.InvalidSubtagError{}}` when
    `unicode_script` is not a Unicode script CLDR names.

  ### Examples

      iex> Localize.Script.from_unicode_script(:han)
      {:ok, :Hani}

      iex> Localize.Script.from_unicode_script(:common)
      {:ok, :Zyyy}

      iex> {:error, %Localize.InvalidSubtagError{}} =
      ...>   Localize.Script.from_unicode_script(:klingon)

  """
  @doc since: "1.12.0"
  @spec from_unicode_script(atom()) :: {:ok, atom()} | {:error, Exception.t()}
  def from_unicode_script(unicode_script) do
    Localize.Validity.Script.unicode_to_subtag(unicode_script)
  end

  # ── Private helpers ─────────────────────────────────────────

  defp normalize_script_code(code) when is_atom(code) do
    {:ok, code}
  end

  defp normalize_script_code(code) when is_binary(code) do
    # Gate atomisation on membership in the validity set so an unknown
    # binary script code can't grow the atom table. Script atoms for
    # known CLDR scripts are populated by SupplementalData at startup.
    case Helpers.existing_atom(code) do
      nil -> {:error, Localize.UnknownScriptError.exception(script: code)}
      atom -> {:ok, atom}
    end
  end

  defp normalize_script_code(code) do
    {:error, Helpers.invalid_value(code, "a script code atom or string")}
  end

  defp load_scripts(locale_id) do
    with {:ok, locale_display_names} <- Localize.Locale.get(locale_id, [:locale_display_names]) do
      {:ok, Map.get(locale_display_names, :script, %{})}
    end
  end

  defp lookup_script(script_atom, locale_id, style) do
    with {:ok, scripts} <- load_scripts(locale_id) do
      case Map.fetch(scripts, script_atom) do
        {:ok, names} ->
          resolve_script_name(names, style, script_atom)

        :error ->
          {:error, Localize.UnknownScriptError.exception(script: script_atom)}
      end
    end
  end

  defp resolve_script_name(names, style, script_atom) do
    case resolve_style(names, style) do
      {:ok, _} = result ->
        result

      :error ->
        case Map.fetch(names, :standard) do
          {:ok, _} = result -> result
          :error -> {:error, Localize.UnknownScriptError.exception(script: script_atom)}
        end
    end
  end

  defp resolve_style(names, style) do
    case Map.fetch(names, style) do
      {:ok, value} when is_binary(value) -> {:ok, value}
      _ -> :error
    end
  end

  # Invalid option values return error tuples like every other input
  # error, so the same failure class always exits through the same
  # channel; the `!` variants raise for all of them uniformly.
  defp validate_fallback(fallback) when is_boolean(fallback) do
    {:ok, fallback}
  end

  defp validate_fallback(fallback) do
    {:error,
     Localize.InvalidValueError.exception(
       value: fallback,
       expected: :fallback,
       allowed_values: [true, false]
     )}
  end
end
