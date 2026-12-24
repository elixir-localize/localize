defmodule Localize.Number.Symbol do
  @moduledoc """
  Functions to manage the number symbol definitions for a locale
  and number system.

  Number symbols define the characters used for decimal separators,
  grouping separators, percent signs, and other formatting elements.
  Each locale may define symbols for one or more number systems
  (e.g., `:latn`, `:arab`, `:thai`).

  Symbol data is retrieved at runtime from locale data via the
  configured locale provider.

  """

  defstruct [
    :decimal,
    :group,
    :currency_decimal,
    :currency_group,
    :exponential,
    :infinity,
    :list,
    :minus_sign,
    :nan,
    :per_mille,
    :percent_sign,
    :plus_sign,
    :superscripting_exponent,
    :time_separator,
    :approximately_sign
  ]

  @type t :: %__MODULE__{
          decimal: String.t() | map(),
          group: String.t() | map(),
          currency_decimal: String.t() | nil,
          currency_group: String.t() | nil,
          exponential: String.t(),
          infinity: String.t(),
          list: String.t(),
          minus_sign: String.t(),
          nan: String.t(),
          per_mille: String.t(),
          percent_sign: String.t(),
          plus_sign: String.t(),
          superscripting_exponent: String.t(),
          time_separator: String.t(),
          approximately_sign: String.t()
        }

  @doc """
  Returns a map of `Localize.Number.Symbol.t()` structs of the
  number symbols for each number system of a locale.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0` struct.

  ### Returns

  * `{:ok, symbols_map}` where `symbols_map` is a map of
    `%{system_name => Localize.Number.Symbol.t()}`.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, symbols} = Localize.Number.Symbol.number_symbols_for(:en)
      iex> symbols[:latn].decimal
      %{standard: "."}

  """
  @spec number_symbols_for(Localize.LanguageTag.t() | atom() | String.t()) ::
          {:ok, map()} | {:error, Exception.t()}
  def number_symbols_for(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      Localize.Locale.get(language_tag, [:number_symbols])
    end
  end

  @doc """
  Returns the number symbols for a specific locale and number system.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0` struct.

  * `number_system` is a number system name atom or string
    (e.g., `:latn`, `:arab`).

  ### Returns

  * `{:ok, Localize.Number.Symbol.t()}` with the symbols for the
    requested number system.

  * `{:error, exception}` if the locale data cannot be loaded or
    no symbols exist for the number system.

  When the requested number system has no symbol data of its own in
  the locale, the locale's `latn` symbols stand in, as CLDR's root
  aliases every numbering system's symbols to `latn`. The exceptions
  are `arab` and `arabext`, whose root symbols are not in the CLDR JSON;
  for those the symbols of the locale's default number system stand in.
  This is what makes a `-u-nu-` override such as `en-u-nu-thai`
  formattable.

  ### Examples

      iex> {:ok, symbols} = Localize.Number.Symbol.number_symbols_for(:en, :latn)
      iex> symbols.percent_sign
      "%"
      iex> symbols.group
      %{standard: ","}

  """
  @spec number_symbols_for(Localize.LanguageTag.t() | atom() | String.t(), atom() | String.t()) ::
          {:ok, t()} | {:error, Exception.t()}
  def number_symbols_for(locale, number_system) do
    system_name = to_system_atom(number_system)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, symbols} <- number_symbols_for(language_tag) do
      case Map.get(symbols, system_name) ||
             inherited_symbols(symbols, language_tag, system_name) do
        nil ->
          {:error,
           Localize.InvalidValueError.exception(
             value: number_system,
             expected: :number_system,
             allowed_values: Map.keys(symbols),
             # `:context` is rendered with `inspect/1`, so it names the
             # locale rather than carrying the tag that would print as the
             # expression rebuilding it.
             context: language_tag.matched_locale_id
           )}

        symbol ->
          {:ok, symbol}
      end
    end
  end

  @doc """
  Returns the symbols to format an amount of a currency with.

  Some locales separate a currency amount differently from a plain number.
  CLDR gives these locales a `currencyDecimal` or a `currencyGroup` symbol,
  which this function puts in place of the `:decimal` and `:group` symbols. A
  currency with a decimal separator of its own, such as the Cape Verdean
  escudo in `pt-CV`, takes that one instead.

  `Localize.Number.to_string/2` formats with these symbols and
  `Localize.Number.Parser.parse/2` reads with them, so a currency amount
  parses back to the number it was formatted from.

  ### Arguments

  * `symbols` is a `t:Localize.Number.Symbol.t/0` struct.

  * `currency` is a `t:Localize.Currency.t/0` struct.

  ### Returns

  * A `t:Localize.Number.Symbol.t/0` struct.

  ### Examples

      iex> {:ok, symbols} = Localize.Number.Symbol.number_symbols_for(:"fr-CH", :latn)
      iex> symbols.decimal
      %{standard: ","}
      iex> {:ok, currency} = Localize.Currency.currency_for_code(:CHF, locale: :"fr-CH")
      iex> Localize.Number.Symbol.for_currency(symbols, currency).decimal
      "."

  """
  @spec for_currency(t(), Localize.Currency.t()) :: t()
  def for_currency(%__MODULE__{} = symbols, %Localize.Currency{} = currency) do
    %{
      symbols
      | decimal: currency.decimal_separator || symbols.currency_decimal || symbols.decimal,
        group: symbols.currency_group || symbols.group
    }
  end

  @doc false
  # The symbols of a number system, from a locale's symbols and number
  # systems maps: what `number_symbols_for/2` returns for a system in the
  # CLDR inventory, and what the data pipeline stores in each locale's
  # number data. A locale carries symbols for every numbering system whose
  # symbols differ from its `latn` ones, its own or root's (`arab` and
  # `arabext`), so symbols for any other system are the first of
  # `Localize.Number.System.fallback_systems_in/2` the locale has: its
  # `latn`, to which root aliases them. A `nil` system is one the locale
  # does not list.
  @spec symbols_in(map(), map(), atom() | nil) :: t() | nil
  def symbols_in(symbols, number_systems, system_name) do
    Map.get(symbols, system_name) ||
      number_systems
      |> Localize.Number.System.fallback_systems_in(system_name)
      |> Enum.find_value(&Map.get(symbols, &1))
  end

  # Only systems in the CLDR inventory inherit, so an unknown system name
  # still errors.
  defp inherited_symbols(symbols, locale_id, system_name) do
    if Map.has_key?(Localize.Number.System.number_systems(), system_name) do
      number_systems =
        case Localize.Number.System.number_systems_for(locale_id) do
          {:ok, systems} -> systems
          _error -> %{}
        end

      symbols_in(symbols, number_systems, system_name)
    end
  end

  # ── Private helpers ──────────────────────────────────────────

  defp to_system_atom(system) when is_atom(system) do
    system
  end

  # Use `existing_atom/1` so attacker-supplied binary system names
  # can't grow the atom table. Known number systems are pre-atomised
  # at startup; unknown binaries return nil and the caller's
  # `Map.get(symbols, nil)` falls through to the existing error path.
  defp to_system_atom(system) when is_binary(system) do
    Localize.Utils.Helpers.existing_atom(system)
  end

  defp to_system_atom(_system) do
    nil
  end
end
