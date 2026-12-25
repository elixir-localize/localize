defmodule Localize.Currency do
  @moduledoc """
  Defines a currency structure and functions to manage currency
  codes, validate currencies, and retrieve currency metadata.

  Currency data is derived from the Unicode CLDR repository and
  includes all ISO 4217 currency codes and territory-to-currency
  mappings.

  Locale-specific currency data (display names, pluralized names,
  symbols) is loaded on demand from the locale data provider.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.SupplementalData
  alias Localize.Utils.Helpers

  @type currency_code :: atom()

  @type currency_status :: :all | :current | :historic | :tender | :unannotated

  @type filter :: list(currency_status() | currency_code()) | currency_status() | currency_code()

  @type territory :: atom() | String.t()

  @type t :: %__MODULE__{
          code: currency_code(),
          alt_code: currency_code(),
          name: String.t(),
          tender: boolean(),
          symbol: String.t(),
          digits: non_neg_integer(),
          rounding: non_neg_integer(),
          narrow_symbol: String.t() | nil,
          variant_symbol: String.t() | nil,
          cash_digits: non_neg_integer(),
          cash_rounding: non_neg_integer(),
          iso_digits: non_neg_integer() | nil,
          decimal_separator: String.t() | nil,
          grouping_separator: String.t() | nil,
          count: map() | nil,
          from: Date.t() | nil,
          to: Date.t() | nil
        }

  defstruct code: nil,
            alt_code: nil,
            name: "",
            symbol: "",
            narrow_symbol: nil,
            variant_symbol: nil,
            digits: 0,
            rounding: 0,
            cash_digits: 0,
            cash_rounding: 0,
            iso_digits: 0,
            decimal_separator: nil,
            grouping_separator: nil,
            tender: false,
            count: nil,
            from: nil,
            to: nil

  @rtl_mark "\u200F"

  # A string made only of currency signs, such as "\u20AC" or "\u20B9".
  @currency_sign ~r/\A\p{Sc}+\z/u

  # The named choices of a currency's digits: CLDR's (accounting), CLDR's
  # cash digits and increment, or ISO 4217's.
  @currency_digit_choices [:accounting, :cash, :iso]

  # The most fraction digits an amount is rounded to: Decimal's default
  # emax less one, so that ten raised to the digits stays within it.
  @maximum_currency_digits 6143

  # The exponents an amount to round may have, Decimal's default emax and
  # etiny, so that no power of ten beyond them is built.
  @maximum_exponent 6144
  @minimum_exponent -6176

  # The most places an amount's coefficient is widened by when it is
  # brought to its rounded exponent.
  @maximum_widening 6178

  @rounding_modes [:down, :half_up, :half_even, :ceiling, :floor, :half_down, :up]

  # ── Currency validation ──────────────────────────────────────

  @doc """
  Validates a currency code and returns its canonical atom form.

  Checks both ISO 4217 codes and registered custom currencies.

  ### Arguments

  * `currency_code` is an atom or string currency code.

  ### Returns

  * `{:ok, currency_code}` where `currency_code` is an atom.

  * `{:error, Localize.UnknownCurrencyError.t()}` if the code
    is not known.

  ### Examples

      iex> Localize.Currency.validate_currency("AUD")
      {:ok, :AUD}

      iex> Localize.Currency.validate_currency(:USD)
      {:ok, :USD}

  """
  @spec validate_currency(atom() | String.t()) ::
          {:ok, currency_code()} | {:error, Exception.t()}
  # A binary code is matched against the known codes as strings, which are
  # read first, rather than against whichever currency atoms the VM has
  # seen; no atom is made from it, and the error carries the caller's
  # binary (#70).
  def validate_currency(currency_code) when is_binary(currency_code) do
    case Map.fetch(known_currency_code_strings(), String.upcase(currency_code)) do
      {:ok, code} -> {:ok, code}
      :error -> {:error, Localize.UnknownCurrencyError.exception(currency: currency_code)}
    end
  end

  def validate_currency(currency_code) when is_atom(currency_code) do
    if currency_code in known_currency_codes() do
      {:ok, currency_code}
    else
      {:error, Localize.UnknownCurrencyError.exception(currency: currency_code)}
    end
  end

  def validate_currency(currency_code) do
    {:error, Localize.UnknownCurrencyError.exception(currency: currency_code)}
  end

  # The known codes by their string, built once from the atoms the data
  # holds and kept with the data it is built from.
  defp known_currency_code_strings do
    Localize.DataLoader.load({:localize, :currency, :known_code_strings}, fn ->
      Map.new(known_currency_codes(), &{Atom.to_string(&1), &1})
    end)
  end

  # ── Known currencies ─────────────────────────────────────────

  @doc """
  Returns a list of all known currency codes.

  ### Returns

  * A list of atom currency codes.

  ### Examples

      iex> codes = Localize.Currency.known_currency_codes()
      iex> :USD in codes
      true

  """
  @spec known_currency_codes() :: [currency_code(), ...]
  def known_currency_codes do
    SupplementalData.currency_codes()
  end

  @doc """
  Returns whether the given currency code is known.

  ### Arguments

  * `currency_code` is an atom or string currency code.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> Localize.Currency.known_currency_code?(:USD)
      true

      iex> Localize.Currency.known_currency_code?("GGG")
      false

  """
  @spec known_currency_code?(atom() | String.t()) :: boolean()
  def known_currency_code?(currency_code) do
    case validate_currency(currency_code) do
      {:ok, _} -> true
      {:error, _} -> false
    end
  end

  # ── Territory currency functions ─────────────────────────────

  @doc """
  Returns a map of all territory codes to their currency history.

  Each territory maps to a map of currency codes with date ranges
  indicating when each currency was in use.

  ### Returns

  * A map of `%{territory_code => %{currency_code => date_info}}`.
    `date_info` holds `:from` and, for a currency no longer in use,
    `:to` (both `Date`s); `:tender` is `false` for a currency that is
    not legal tender; and `:order` is the currency's position in
    CLDR's list for the territory, which TR35 makes the order of
    precedence: the current tender listed first is the primary one.

  ### Examples

      iex> currencies = Localize.Currency.territory_currencies()
      iex> us = Map.get(currencies, :US)
      iex> Map.has_key?(us, :USD)
      true

  """
  @dialyzer {:nowarn_function, territory_currencies: 0}
  @spec territory_currencies() :: %{required(atom()) => %{required(atom()) => map()}}
  def territory_currencies do
    SupplementalData.territory_currencies()
  end

  @doc """
  Returns the currency history for a specific territory.

  ### Arguments

  * `territory` is a territory code atom or string (e.g., `:US` or `"US"`).

  ### Returns

  * `{:ok, currency_map}` with currency codes and date ranges.

  * `{:error, Localize.UnknownCurrencyError.t()}` if no currencies
    are found for the territory.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.territory_currencies(:US)
      iex> Map.has_key?(currencies, :USD)
      true

  """
  @spec territory_currencies(territory()) ::
          {:ok, map()} | {:error, Exception.t()}
  # A binary territory is validated, which matches it against the known
  # territories and answers their atom, rather than matched against whichever
  # territory atoms the VM had already seen: an `existing_atom/1` gate here
  # refused "TA" until something else had loaded the territories (#70).
  def territory_currencies(territory) when is_binary(territory) do
    with {:ok, code} <- Localize.validate_territory(territory) do
      territory_currencies(code)
    end
  end

  def territory_currencies(territory) when is_atom(territory) do
    case Map.fetch(territory_currencies(), territory) do
      {:ok, currencies} ->
        {:ok, currencies}

      :error ->
        {:error,
         Localize.UnknownCurrencyError.exception(
           currency: "No currencies for #{inspect(territory)} were found"
         )}
    end
  end

  def territory_currencies(territory) do
    {:error, Localize.UnknownTerritoryError.exception(territory: territory)}
  end

  @doc """
  Returns the current currency for a given territory.

  The current currency is the one with no `:to` end date and
  where `:tender` is not `false`.

  ### Arguments

  * `territory` is a territory code atom or string.

  ### Returns

  * A currency code atom, or `nil` if no current currency exists.

  ### Examples

      iex> Localize.Currency.current_currency_for_territory(:US)
      :USD

      iex> Localize.Currency.current_currency_for_territory(:AU)
      :AUD

  """
  @spec current_currency_for_territory(atom() | String.t()) ::
          currency_code() | nil
  # Validated for the reason `territory_currencies/1` gives: matched against
  # the VM's atoms instead, "TA" answered `nil` where `:TA` answered `:GBP`.
  def current_currency_for_territory(territory) when is_binary(territory) do
    case Localize.validate_territory(territory) do
      {:ok, code} -> current_currency_for_territory(code)
      {:error, _reason} -> nil
    end
  end

  def current_currency_for_territory(territory) when is_atom(territory) do
    case territory_currencies(territory) do
      {:ok, history} ->
        # Several currencies can be current tender (ZAR and LSL in LS).
        # CLDR's order says which is primary, so the lowest `:order` wins;
        # the map's own order follows atom creation.
        history
        |> Enum.filter(fn {_currency, info} ->
          Map.has_key?(info, :from) &&
            !Map.has_key?(info, :to) &&
            Map.get(info, :tender, true) != false
        end)
        |> Enum.min_by(fn {_currency, info} -> info.order end, fn -> nil end)
        |> case do
          {currency, _info} -> currency
          nil -> nil
        end

      {:error, _} ->
        nil
    end
  end

  def current_currency_for_territory(_territory) do
    nil
  end

  @doc """
  Returns a map of territory codes to their current currency.

  Territories with no current currency are excluded.

  ### Returns

  * A map of `%{territory_code => currency_code}`.

  ### Examples

      iex> map = Localize.Currency.current_territory_currencies()
      iex> Map.get(map, :US)
      :USD

  """
  @spec current_territory_currencies() :: %{atom() => currency_code()}
  def current_territory_currencies do
    territory_currencies()
    |> Enum.reject(fn {territory, _} -> territory == :ZZ end)
    |> Enum.map(fn {territory, _} ->
      {territory, current_currency_for_territory(territory)}
    end)
    |> Enum.reject(fn {_, currency} -> is_nil(currency) end)
    |> Map.new()
  end

  # ── Locale-based currency functions ──────────────────────────

  @doc """
  Returns the effective currency for a given locale.

  If the language tag has a `cu` Unicode extension key set,
  that currency is returned. Otherwise, the current currency
  for the tag's territory is returned.

  ### Arguments

  * `locale` is a locale identifier string, atom, or a
    `t:Localize.LanguageTag.t/0` struct.

  ### Returns

  * `{:ok, currency_code}` where `currency_code` is an atom.

  * `{:error, exception}` if the locale is not valid.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-US")
      iex> Localize.Currency.currency_from_locale(tag)
      {:ok, :USD}

      iex> Localize.Currency.currency_from_locale("en-AU")
      {:ok, :AUD}

  """
  @spec currency_from_locale(Localize.LanguageTag.t() | String.t() | atom()) ::
          {:ok, currency_code()} | {:error, Exception.t()}
  def currency_from_locale(locale) when is_binary(locale) or is_atom(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      currency_from_locale(language_tag)
    end
  end

  def currency_from_locale(%Localize.LanguageTag{locale: %{cu: nil}} = locale) do
    current_currency_from_locale(locale)
  end

  def currency_from_locale(%Localize.LanguageTag{locale: %{cu: currency}}) do
    {:ok, currency}
  end

  def currency_from_locale(%Localize.LanguageTag{} = locale) do
    current_currency_from_locale(locale)
  end

  def currency_from_locale(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  @doc """
  Returns the effective currency format for a given locale.

  If the language tag has a `cf` Unicode extension key set to
  `:account`, returns `:accounting`. Otherwise returns `:currency`.

  ### Arguments

  * `locale` is a locale identifier string, atom, or a
    `t:Localize.LanguageTag.t/0` struct.

  ### Returns

  * `{:ok, format}` where `format` is `:currency` or `:accounting`.

  * `{:error, exception}` if the locale is not valid.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-US")
      iex> Localize.Currency.currency_format_from_locale(tag)
      {:ok, :currency}

      iex> Localize.Currency.currency_format_from_locale("en-US")
      {:ok, :currency}

  """
  @spec currency_format_from_locale(Localize.LanguageTag.t() | String.t() | atom()) ::
          {:ok, :currency | :accounting} | {:error, Exception.t()}
  def currency_format_from_locale(locale) when is_binary(locale) or is_atom(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      currency_format_from_locale(language_tag)
    end
  end

  def currency_format_from_locale(%Localize.LanguageTag{locale: %{cf: :account}}) do
    {:ok, :accounting}
  end

  def currency_format_from_locale(%Localize.LanguageTag{}) do
    {:ok, :currency}
  end

  def currency_format_from_locale(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  @doc """
  Returns the current currency for a locale's territory.

  This function does not consider the `U` extension parameter `cu`.
  Use `currency_from_locale/1` to get the effective currency
  including overrides.

  ### Arguments

  * `locale` is a locale identifier string, atom, or a
    `t:Localize.LanguageTag.t/0` struct.

  ### Returns

  * `{:ok, currency_code}` where `currency_code` is an atom.

  * `{:ok, nil}` if the locale has no territory or the territory
    has no current currency.

  * `{:error, exception}` if the locale is not valid.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-AU")
      iex> Localize.Currency.current_currency_from_locale(tag)
      {:ok, :AUD}

      iex> Localize.Currency.current_currency_from_locale("en-US")
      {:ok, :USD}

  """
  @spec current_currency_from_locale(Localize.LanguageTag.t() | String.t() | atom()) ::
          {:ok, currency_code() | nil} | {:error, Exception.t()}
  def current_currency_from_locale(locale) when is_binary(locale) or is_atom(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      current_currency_from_locale(language_tag)
    end
  end

  def current_currency_from_locale(%Localize.LanguageTag{} = locale) do
    with {:ok, territory} <- Localize.Territory.territory_from_locale(locale) do
      {:ok, current_currency_for_territory(territory)}
    end
  end

  def current_currency_from_locale(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  @doc """
  Returns the full currency history for a locale's territory.

  Resolves the territory from the locale using
  `Localize.Territory.territory_from_locale/1` (which considers the `rg` extension,
  the explicit territory, and likely subtags), then returns the
  currency history for that territory.

  ### Arguments

  * `locale` is a locale identifier string, atom, or a
    `t:Localize.LanguageTag.t/0` struct.

  ### Returns

  * `{:ok, currency_map}` where `currency_map` is a map of
    `%{currency_code => %{from: date, to: date, ...}}` entries.

  * `{:error, exception}` if the locale or territory cannot
    be resolved.

  ### Examples

      iex> {:ok, history} = Localize.Currency.currency_history_for_locale("en-US")
      iex> Map.has_key?(history, :USD)
      true

      iex> {:ok, history} = Localize.Currency.currency_history_for_locale("de")
      iex> Map.has_key?(history, :EUR)
      true

      iex> {:ok, history} = Localize.Currency.currency_history_for_locale("ja")
      iex> Map.has_key?(history, :JPY)
      true

  """
  @spec currency_history_for_locale(Localize.LanguageTag.t() | String.t() | atom()) ::
          {:ok, map()} | {:error, Exception.t()}
  def currency_history_for_locale(locale) when is_binary(locale) or is_atom(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      currency_history_for_locale(language_tag)
    end
  end

  def currency_history_for_locale(%Localize.LanguageTag{} = locale) do
    with {:ok, territory} <- Localize.Territory.territory_from_locale(locale) do
      territory_currencies(territory)
    end
  end

  def currency_history_for_locale(locale) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  # ── Locale-specific currency functions ────────────────────────

  @doc """
  Returns the currency metadata for the requested currency code
  in the given locale.

  Looks up localized currency data (display name, symbol, plural
  forms) for a specific currency code.

  ### Arguments

  * `currency_code` is an atom or string currency code.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom or a
    `t:Localize.LanguageTag.t/0`. The default is the current
    process locale (see `Localize.get_locale/0`).

  * `:fallback` is a boolean. When `true`, if the currency has
    no entry in the requested locale's currency map, the CLDR
    parent locale chain is walked, followed by the application
    default locale (`Localize.default_locale/0`), looking for
    localized data. The default is `false`.

  ### Returns

  * `{:ok, Localize.Currency.t()}` with localized currency metadata.

  * `{:error, %Localize.UnknownCurrencyError{}}` if the currency
    code is not a known ISO 4217 or registered custom currency.

  * `{:error, %Localize.CurrencyNotLocalizedError{}}` if the
    currency code is valid but has no entry in the requested
    locale (and, when `:fallback` is `true`, no entry in any
    fallback locale either).

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, currency} = Localize.Currency.currency_for_code(:USD, locale: :en)
      iex> currency.name
      "US Dollar"

      iex> Localize.Currency.currency_for_code(:VED, locale: :es)
      {:error, %Localize.CurrencyNotLocalizedError{currency: :VED, locale: :es}}

      iex> {:ok, currency} = Localize.Currency.currency_for_code(:VED, locale: :es, fallback: true)
      iex> currency.code
      :VED

  """
  @spec currency_for_code(atom() | String.t(), Keyword.t()) ::
          {:ok, t()} | {:error, Exception.t()}
  def currency_for_code(currency_code, options \\ [])

  def currency_for_code(currency_code, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    fallback? = Keyword.get(options, :fallback, false)

    with {:ok, code} <- validate_currency(currency_code) do
      resolve_currency_for_code(code, locale, fallback?)
    end
  end

  def currency_for_code(_currency_code, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp resolve_currency_for_code(code, locale, fallback?) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      case Localize.Locale.get(language_tag, [:currencies, code],
             fallback: fallback?,
             fallback_to_default: fallback?
           ) do
        {:ok, currency} ->
          {:ok, currency}

        {:error, %Localize.ItemNotFoundError{}} ->
          {:error, currency_not_localized_error(code, language_tag)}

        {:error, _} = error ->
          error
      end
    end
  end

  # ── Currency rounding ────────────────────────────────────────

  @doc """
  Returns the fraction digits and the rounding increment that a
  currency's amounts are rounded to.

  `Localize.Number.to_string/2` formats a currency amount with these
  terms, and `round/3` rounds with them, so a rounded amount formats
  as it was rounded.

  ### Arguments

  * `currency` is a currency code (an atom or a string) or a
    `t:Localize.Currency.t/0`, such as a custom currency.

  * `options` is a keyword list of options.

  ### Options

  * `:currency_digits` chooses the digits. `:accounting` (the default,
    and what `nil` means) uses CLDR's digits and rounding increment,
    `:cash` CLDR's cash digits and cash increment, and `:iso` the ISO
    4217 digits with no increment, or CLDR's digits for a currency ISO
    4217 no longer lists. An integer from `0` to `6143` is that many
    digits, with no increment.

  ### Returns

  * `{:ok, {digits, increment}}` where `digits` is the number of
    fraction digits and `increment` is a positive integer in units of
    the last digit: `1` rounds to the last digit, and `5` with two
    digits to multiples of 0.05, or

  * `{:error, exception}` for an unknown currency or an invalid
    `:currency_digits`.

  ### Examples

      iex> Localize.Currency.rounding_terms(:CHF)
      {:ok, {2, 1}}

      iex> Localize.Currency.rounding_terms(:CHF, currency_digits: :cash)
      {:ok, {2, 5}}

      iex> Localize.Currency.rounding_terms(:JPY, currency_digits: 3)
      {:ok, {3, 1}}

  """
  @doc since: "1.15.0"
  @spec rounding_terms(currency_code() | String.t() | t(), Keyword.t()) ::
          {:ok, {non_neg_integer(), pos_integer()}} | {:error, Exception.t()}
  def rounding_terms(currency, options \\ [])

  def rounding_terms(currency, options) when is_keyword_list(options) do
    choice = currency_digits_choice(options)

    with {:ok, currency} <- currency_struct(currency) do
      currency_terms(currency, choice)
    end
  end

  def rounding_terms(_currency, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  @doc """
  Rounds an amount to a currency's fraction digits and rounding
  increment, exactly.

  The digits and the increment are those of `rounding_terms/2`, the
  same terms `Localize.Number.to_string/2` formats a currency amount
  with, so a rounded amount formats as it was rounded. The amount is
  rounded once, straight to the multiple of the increment the rounding
  mode chooses, with integer arithmetic, so the result is exact for an
  amount of any width and does not depend on the `Decimal.Context`.

  ### Arguments

  * `amount` is a `t:Decimal.t/0`, an integer or a float. A float is
    read as its shortest decimal form.

  * `currency` is a currency code (an atom or a string) or a
    `t:Localize.Currency.t/0`, such as a custom currency.

  * `options` is a keyword list of options.

  ### Options

  * `:currency_digits` chooses the digits and the increment, as for
    `rounding_terms/2`. The default is `:accounting`.

  * `:rounding_mode` is one of `:down`, `:half_up`, `:half_even`,
    `:ceiling`, `:floor`, `:half_down` or `:up`. The default is
    `:half_even`, as for `Localize.Number.to_string/2`.

  ### Returns

  * `{:ok, rounded}` where `rounded` is a `t:Decimal.t/0` with as many
    fraction digits as the currency's terms give and the sign of
    `amount`, so a negative amount that rounds to zero is negative zero,
    as the formatter writes it ("-$0.00"). NaN and ±Infinity are
    returned unchanged, or

  * `{:error, exception}` for an unknown currency, an invalid option,
    an amount that is not a number, or an amount whose exponent is
    outside -6176 to 6144, or above 6178 once its fraction digits
    are added.

  ### Examples

      iex> Localize.Currency.round(Decimal.new("1.749"), :USD)
      {:ok, Decimal.new("1.75")}

      iex> Localize.Currency.round(Decimal.new("1.23"), :CHF, currency_digits: :cash)
      {:ok, Decimal.new("1.25")}

      iex> Localize.Currency.round(Decimal.new("2.5"), :JPY, rounding_mode: :half_up)
      {:ok, Decimal.new("3")}

  """
  @doc since: "1.15.0"
  @spec round(Decimal.t() | number(), currency_code() | String.t() | t(), Keyword.t()) ::
          {:ok, Decimal.t()} | {:error, Exception.t()}
  def round(amount, currency, options \\ [])

  def round(amount, currency, options) when is_keyword_list(options) do
    # Only an absent or `nil` mode takes the default: `false` is an invalid
    # mode, as it is for the formatter.
    rounding_mode = Keyword.get(options, :rounding_mode)

    rounding_mode =
      if is_nil(rounding_mode) do
        :half_even
      else
        rounding_mode
      end

    with {:ok, decimal} <- decimal_amount(amount),
         :ok <- validate_rounding_mode(rounding_mode),
         {:ok, {digits, increment}} <- rounding_terms(currency, options),
         :ok <- validate_exponent(decimal, digits) do
      {:ok, round_decimal(decimal, digits, increment, rounding_mode)}
    end
  end

  def round(_amount, _currency, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  # Only a well-formed `Decimal` is rounded: a struct built by hand with a
  # non-integer or negative coefficient, a sign other than 1 or -1, or a
  # non-integer exponent is invalid input, not a number.
  defp decimal_amount(%Decimal{sign: sign, coef: coef, exp: exp} = amount)
       when sign in [1, -1] and is_integer(exp) and
              ((is_integer(coef) and coef >= 0) or coef in [:NaN, :inf]) do
    {:ok, amount}
  end

  defp decimal_amount(amount) when is_integer(amount) do
    {:ok, Decimal.new(amount)}
  end

  defp decimal_amount(amount) when is_float(amount) do
    {:ok, Localize.Utils.Float.to_decimal(amount)}
  end

  defp decimal_amount(amount) do
    {:error,
     Localize.InvalidValueError.exception(
       value: amount,
       expected: "a Decimal, an integer or a float",
       context: "Localize.Currency.round/3"
     )}
  end

  defp validate_rounding_mode(mode) when mode in @rounding_modes do
    :ok
  end

  defp validate_rounding_mode(mode) do
    {:error,
     Localize.InvalidValueError.exception(
       value: mode,
       expected: :rounding_mode,
       allowed_values: @rounding_modes
     )}
  end

  # NaN and ±Infinity have no exponent to check. A finite amount's
  # exponent is bounded so that no power of ten beyond Decimal's default
  # context is built while it is rounded.
  defp validate_exponent(%Decimal{coef: coef}, _digits) when coef in [:NaN, :inf] do
    :ok
  end

  defp validate_exponent(%Decimal{exp: exp}, digits)
       when exp in @minimum_exponent..@maximum_exponent and exp + digits <= @maximum_widening do
    :ok
  end

  defp validate_exponent(amount, _digits) do
    {:error,
     Localize.InvalidValueError.exception(
       value: amount,
       expected:
         "an amount with an exponent from -6176 to 6144, and at most 6178 with its fraction digits",
       context: "Localize.Currency.round/3"
     )}
  end

  defp round_decimal(%Decimal{coef: coef} = amount, _digits, _increment, _mode)
       when coef in [:NaN, :inf] do
    amount
  end

  # `round_to_increment/3` returns the multiple at the smaller of the two
  # exponents. Below the digits' exponent the coefficient is a multiple of
  # the power of ten between them, so it is divided down exactly.
  defp round_decimal(amount, digits, increment, mode) do
    step = Decimal.new(1, increment, -digits)
    rounded = Localize.Utils.Decimal.round_to_increment(amount, step, mode)

    at_exponent(rounded, -digits)
  end

  defp at_exponent(%Decimal{coef: coef, exp: exp} = amount, target) when exp < target do
    %{amount | coef: div(coef, Integer.pow(10, target - exp)), exp: target}
  end

  defp at_exponent(amount, _target) do
    amount
  end

  # The `:currency_digits` option, where only a missing or nil value is the
  # `:accounting` default; any other value, `false` included, is checked as
  # given. Shared with `Localize.Number.Format.Options`.
  @doc false
  @spec currency_digits_choice(Keyword.t()) :: term()
  def currency_digits_choice(options) do
    choice = Keyword.get(options, :currency_digits)

    if is_nil(choice) do
      :accounting
    else
      choice
    end
  end

  # The digit data is the same in every locale, so the root locale's copy
  # is read, falling back as the formatter does for a sparse locale.
  defp currency_struct(%__MODULE__{} = currency) do
    {:ok, currency}
  end

  defp currency_struct(currency) do
    currency_for_code(currency, locale: :und, fallback: true)
  end

  defp currency_terms(%__MODULE__{digits: digits, rounding: rounding} = currency, :accounting) do
    checked_terms(currency, digits, rounding)
  end

  defp currency_terms(%__MODULE__{cash_digits: digits, cash_rounding: rounding} = currency, :cash) do
    checked_terms(currency, digits, rounding)
  end

  defp currency_terms(%__MODULE__{iso_digits: nil, digits: digits} = currency, :iso) do
    checked_terms(currency, digits, 0)
  end

  defp currency_terms(%__MODULE__{iso_digits: digits} = currency, :iso) do
    checked_terms(currency, digits, 0)
  end

  defp currency_terms(_currency, digits)
       when is_integer(digits) and digits in 0..@maximum_currency_digits do
    {:ok, {digits, 1}}
  end

  defp currency_terms(_currency, choice) do
    {:error,
     Localize.InvalidValueError.exception(
       value: choice,
       expected: :currency_digits,
       allowed_values: @currency_digit_choices
     )}
  end

  # A currency's own digits and increment are checked too, since a custom
  # currency is built by the caller. A rounding of 0 or nil is no
  # increment, which is rounding to the last digit.
  defp checked_terms(_currency, digits, rounding)
       when is_integer(digits) and digits in 0..@maximum_currency_digits and rounding in [0, nil] do
    {:ok, {digits, 1}}
  end

  defp checked_terms(_currency, digits, rounding)
       when is_integer(digits) and digits in 0..@maximum_currency_digits and is_integer(rounding) and
              rounding > 0 do
    {:ok, {digits, rounding}}
  end

  defp checked_terms(currency, digits, rounding) do
    {:error,
     Localize.InvalidValueError.exception(
       value: {currency.code, digits, rounding},
       expected: "a currency with digits from 0 to 6143 and a non-negative rounding increment"
     )}
  end

  defp currency_not_localized_error(code, locale_id) do
    Localize.CurrencyNotLocalizedError.exception(
      currency: code,
      locale: locale_id
    )
  end

  # Normalizes the second argument of the filter-taking public
  # functions. Only a keyword list is accepted; the pre-1.0
  # positional :only filter (an atom, or a plain list of statuses
  # and currency codes — which a bare is_list/1 guard cannot
  # discriminate from a keyword list) is an error so it cannot be
  # silently misread as empty options.
  defp filter_options([{key, _} | _] = options) when is_atom(key) do
    {:ok, Keyword.get(options, :only, :all), Keyword.get(options, :except)}
  end

  defp filter_options([]) do
    {:ok, :all, nil}
  end

  defp filter_options(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  @doc """
  Returns a map of all currencies for a given locale.

  Each key is a currency code atom and each value is a
  `t:Localize.Currency.t/0` struct with localized display names,
  symbols, and plural forms. The result can be filtered by
  currency status.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:only` is a filter of currencies to include: a currency
    status (`:all`, `:current`, `:historic`, `:tender` or
    `:unannotated`), a currency code, or a list combining them.
    The default is `:all`. An **empty** list includes no
    currency, so a filter built from a list that may be empty
    needs `:all` rather than `[]` to mean "no restriction".

  * `:except` is a filter of currencies to exclude, in the same
    form as `:only`. The default is `nil` (exclude none). An
    empty list excludes none, so `except: []` and `except: nil`
    agree.

  ### Returns

  * `{:ok, currencies_map}` where `currencies_map` is a map of
    `%{currency_code => Localize.Currency.t()}`.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Map.has_key?(currencies, :USD)
      true

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en, except: :historic)
      iex> {map_size(currencies) > 0, Map.has_key?(currencies, :SDP)}
      {true, false}

  """
  @spec currencies_for_locale(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) ::
          {:ok, map()} | {:error, Exception.t()}
  def currencies_for_locale(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, only, except} <- filter_options(options) do
      do_currencies_for_locale(language_tag, only, except)
    end
  end

  # The currencies of a validated locale, which its public caller validated.
  defp do_currencies_for_locale(language_tag, only, except) do
    with {:ok, currencies} <- Localize.Locale.get(language_tag, [:currencies]),
         %{} = filtered <- currency_filter(currencies, only, except) do
      {:ok, filtered}
    end
  end

  @doc """
  Returns a map matching currency strings to currency codes
  for a given locale.

  A currency string is a localized name or symbol representing
  a currency in a locale-specific manner. The map can be used
  to parse user input into currency codes.

  A string that several currencies share maps to the current
  one when all the others are historic, and is otherwise left
  out because it names no single currency: in `:en`, "kr" is
  the narrow symbol of four current currencies. The `:only`
  option narrows the currencies so that such a string resolves.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:only` is a filter of currencies to include: a currency
    status (`:all`, `:current`, `:historic`, `:tender` or
    `:unannotated`), a currency code, or a list combining them.
    The default is `:all`. An **empty** list includes no
    currency, so a filter built from a list that may be empty
    needs `:all` rather than `[]` to mean "no restriction".

  * `:except` is a filter of currencies to exclude, in the same
    form as `:only`. The default is `nil` (exclude none). An
    empty list excludes none, so `except: []` and `except: nil`
    agree.

  ### Returns

  * `{:ok, string_map}` where `string_map` is a map of
    `%{downcased_string => currency_code}`.

  * `{:error, exception}` if the locale data cannot be loaded.

  ### Examples

      iex> {:ok, strings} = Localize.Currency.currency_strings(:en)
      iex> Map.get(strings, "us dollar")
      :USD

      iex> {:ok, strings} = Localize.Currency.currency_strings(:en)
      iex> Map.get(strings, "aud")
      :AUD

  """
  @spec currency_strings(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) ::
          {:ok, map()} | {:error, Exception.t()}
  def currency_strings(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, only, except} <- filter_options(options) do
      currency_strings_for(language_tag, only, except)
    end
  end

  # The unfiltered index is generated with the locale data, so the common case
  # is a read rather than the 1.2 ms walk that builds it. The number parser
  # spells the unfiltered filter as `only: [:all], except: []`, which selects
  # every currency and so names the same index.
  defp currency_strings_for(language_tag, only, except)
       when only in [:all, [:all]] and except in [nil, []] do
    Localize.Locale.get(language_tag, [:currency_strings])
  end

  # A filter changes which strings are unambiguous — "kr" names no single
  # currency among all of them but names the krone alone among `only: [:NOK]`
  # — so a filtered index is built from the currencies the filter leaves.
  defp currency_strings_for(language_tag, only, except) do
    with {:ok, currencies} <- do_currencies_for_locale(language_tag, only, except) do
      {:ok, build_currency_strings(currencies)}
    end
  end

  @doc false
  # The strings of a locale's currencies that `currency_strings/2` leaves
  # out because several currencies claim them, each with the codes of its
  # claimants: "$" in `:fr`, where it is the narrow symbol of the Canadian,
  # US and Australian dollars among others.
  @spec ambiguous_currency_strings(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: {:ok, %{String.t() => [currency_code()]}} | {:error, Exception.t()}
  def ambiguous_currency_strings(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, only, except} <- filter_options(options),
         {:ok, currencies} <- do_currencies_for_locale(language_tag, only, except) do
      resolved = build_currency_strings(currencies)

      ambiguous =
        currencies
        |> Enum.flat_map(&currency_claims/1)
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
        |> Enum.flat_map(&unresolved_claim(&1, resolved))
        |> Map.new()

      {:ok, ambiguous}
    end
  end

  @doc false
  # The strings of `currency_strings/2` that name their currency only by its
  # narrow symbol, each with that currency: "rp" for the rupiah in `de-CH`,
  # which writes the rupiah's symbol "IDR". A narrow symbol is written where
  # the context makes the currency clear, so a currency amount reads it only
  # for the locale's own currency.
  @spec narrow_symbol_strings(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: {:ok, %{String.t() => currency_code()}} | {:error, Exception.t()}
  def narrow_symbol_strings(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, only, except} <- filter_options(options),
         {:ok, currencies} <- do_currencies_for_locale(language_tag, only, except),
         {:ok, strings} <- currency_strings_for(language_tag, only, except) do
      {:ok, Map.new(Enum.flat_map(currencies, &narrow_symbol_string(&1, strings)))}
    end
  end

  @doc false
  # The strings of `currency_strings/2` that name a historic currency only by
  # one of its symbols, each with that currency: "р" for the Russian ruble
  # of 1991–1998 in `ru`, whose symbol is "р.". Symbols are reused, so a
  # currency amount reads a historic currency only by its code or its name.
  @spec historic_symbol_strings(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: {:ok, %{String.t() => currency_code()}} | {:error, Exception.t()}
  def historic_symbol_strings(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, only, except} <- filter_options(options),
         {:ok, currencies} <- do_currencies_for_locale(language_tag, only, except),
         {:ok, strings} <- currency_strings_for(language_tag, only, except) do
      historic = for {code, currency} <- currencies, historic?(currency), do: {code, currency}
      {:ok, Map.new(Enum.flat_map(historic, &historic_symbol_string(&1, strings)))}
    end
  end

  defp historic_symbol_string({code, currency}, strings) do
    counts =
      if currency.count do
        Map.values(currency.count)
      else
        []
      end

    names = normalise_strings([currency.name, to_string(code) | counts])

    [currency.symbol, currency.narrow_symbol]
    |> normalise_strings()
    |> Enum.reject(&(&1 in names))
    |> Enum.filter(&(Map.get(strings, &1) == code))
    |> Enum.map(&{&1, code})
  end

  @doc false
  # The strings of `narrow_symbol_strings/2` that are currency signs naming
  # their currency alone in CLDR's root data as well as in the locale: "€"
  # for the euro in `en-AU`, which writes the euro's symbol "EUR". A sign
  # means a currency and nothing else, so a currency amount reads it outside
  # the currency's own locales, where a letter abbreviation such as `de-CH`
  # "Rp" may be something else. The root data catches a locale that writes
  # one claimant another way: `bg` writes the South Korean won "KRW" and
  # leaves "₩" to the North Korean won, which shares it in root.
  @spec currency_sign_strings(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: {:ok, %{String.t() => currency_code()}} | {:error, Exception.t()}
  def currency_sign_strings(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, narrow} <- narrow_symbol_strings(language_tag, options),
         {:ok, root} <- root_sign_claimants() do
      signs =
        for {string, code} <- narrow,
            sign = :unicode.characters_to_nfkc_binary(string),
            String.match?(sign, @currency_sign),
            Map.get(root, sign, [code]) == [code],
            into: %{},
            do: {string, code}

      {:ok, signs}
    end
  end

  @doc false
  # The currency signs a locale's data does not name at all that name one
  # current currency in CLDR's root data, each with that currency, among the
  # currencies the filter leaves: "€" for the euro in `de-CH`, which writes
  # the euro "EUR" as both its symbol and its narrow symbol. A sign another
  # currency of the locale claims, or that several claim, is not one of them,
  # and nor is "¤", the sign of no currency.
  @spec unclaimed_sign_strings(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: {:ok, %{String.t() => currency_code()}} | {:error, Exception.t()}
  def unclaimed_sign_strings(locale, options \\ []) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, only, except} <- filter_options(options),
         {:ok, currencies} <- do_currencies_for_locale(language_tag, only, except),
         {:ok, strings} <- currency_strings_for(language_tag, :all, nil),
         {:ok, ambiguous} <- ambiguous_currency_strings(language_tag),
         {:ok, root} <- root_sign_claimants(),
         {:ok, root_currencies} <- currencies_for_locale(:und) do
      named =
        MapSet.new(
          Map.keys(strings) ++ Map.keys(ambiguous),
          &:unicode.characters_to_nfkc_binary/1
        )

      signs =
        for {sign, [code]} <- root,
            code != :XXX,
            Map.has_key?(currencies, code),
            current?(Map.get(root_currencies, code)),
            not MapSet.member?(named, sign),
            into: %{},
            do: {sign, code}

      {:ok, signs}
    end
  end

  # Every currency sign in CLDR's root data, each with the currencies whose
  # symbol or narrow symbol it is: "¥" is the yen's and the yuan's.
  defp root_sign_claimants do
    with {:ok, currencies} <- currencies_for_locale(:und) do
      claimants =
        for {code, currency} <- currencies,
            string <- [currency.symbol, currency.narrow_symbol],
            is_binary(string),
            sign = :unicode.characters_to_nfkc_binary(string),
            String.match?(sign, @currency_sign),
            reduce: %{} do
          claims -> Map.update(claims, sign, [code], &Enum.uniq([code | &1]))
        end

      {:ok, claimants}
    end
  end

  defp narrow_symbol_string({_code, %{narrow_symbol: nil}}, _strings) do
    []
  end

  defp narrow_symbol_string({code, currency}, strings) do
    narrow = String.downcase(currency.narrow_symbol)

    if Map.get(strings, narrow) == code and narrow not in claimed_strings(currency, code) do
      [{narrow, code}]
    else
      []
    end
  end

  # Every string a currency is named by, its narrow symbol among them,
  # matched downcased as `currency_strings/2` adds it.
  defp currency_claims({code, currency}) do
    narrow =
      if currency.narrow_symbol do
        [String.downcase(currency.narrow_symbol)]
      else
        []
      end

    currency
    |> claimed_strings(code)
    |> Kernel.++(narrow)
    |> Enum.uniq()
    |> Enum.map(&{&1, code})
  end

  # A string more than one currency claims, which no claimant took.
  defp unresolved_claim({string, codes}, resolved) do
    codes = codes |> Enum.uniq() |> Enum.sort()

    if match?([_, _ | _], codes) and not Map.has_key?(resolved, string) do
      [{string, codes}]
    else
      []
    end
  end

  @doc """
  Returns the list of strings that map to a given currency
  code in a locale.

  This is the inverse of `currency_strings/2` filtered to a
  single currency. It returns all localized representations
  (name, symbol, plural forms) that identify the currency.

  ### Arguments

  * `currency` is a currency code atom or string.

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, strings}` where `strings` is a list of downcased
    strings that represent the currency in the locale.

  * `{:error, exception}` if the currency is unknown or the
    locale data cannot be loaded.

  ### Examples

      iex> {:ok, strings} = Localize.Currency.strings_for_currency(:USD, :en)
      iex> Enum.sort(strings)
      ["$", "us dollar", "us dollars", "usd"]

  """
  @spec strings_for_currency(
          currency_code() | String.t(),
          Localize.LanguageTag.t() | atom() | String.t()
        ) ::
          {:ok, [String.t()]} | {:error, Exception.t()}
  def strings_for_currency(currency, locale) do
    with {:ok, currency_code} <- validate_currency(currency),
         {:ok, strings} <- currency_strings(locale) do
      result =
        strings
        |> Enum.filter(fn {_string, code} -> code == currency_code end)
        |> Enum.map(fn {string, _code} -> string end)

      {:ok, result}
    end
  end

  @doc """
  Returns the display name for a currency.

  When given a `t:Localize.Currency.t/0` struct, returns its
  `:name` field directly. When given a currency code, looks up
  the localized name from the locale data.

  ### Arguments

  * `currency` is a currency code atom, string, or a
    `t:Localize.Currency.t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  * `:capitalization` is the context the name stands in, as CLDR's
    context transforms case it: `:middle_of_sentence` (the default)
    leaves the name as CLDR writes it, `:begin_sentence` titlecases its
    first word, and `:ui_list_or_menu` or `:stand_alone` case it as the
    display locale's data says, so a French language name is "Français"
    in a menu. See `Localize.ContextTransform`.

  ### Returns

  * `{:ok, display_name}` where `display_name` is a string.

  * `{:error, exception}` if the currency has no display name
    or is unknown.

  ### Examples

      iex> Localize.Currency.display_name(:USD, locale: :en)
      {:ok, "US Dollar"}

      iex> Localize.Currency.display_name(:AUD, locale: :en)
      {:ok, "Australian Dollar"}

  """
  @spec display_name(atom() | String.t() | t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def display_name(currency, options \\ [])

  def display_name(%__MODULE__{name: nil, code: code}, options) when is_keyword_list(options) do
    {:error, Localize.CurrencyNoDisplayNameError.exception(currency: code)}
  end

  def display_name(%__MODULE__{name: name}, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    Localize.ContextTransform.capitalize({:ok, name}, :currency_name, options, locale)
  end

  def display_name(currency_code, options) do
    with {:ok, currency_data} <- currency_for_code(currency_code, options) do
      display_name(currency_data, options)
    end
  end

  @doc """
  Returns the currency symbol of the requested kind.

  The same resolution rules that `Localize.Number.to_string/2`'s
  `:currency_symbol` option applies, surfaced as a standalone
  function so callers building locale-aware UIs can resolve a
  symbol without going through the full number formatter.

  ### Arguments

  * `currency` is a `t/0` (already locale-resolved) or a
    currency code (atom or string).

  * `kind` is one of `:standard` (default), `:symbol`,
    `:narrow`, `:variant`, `:iso`, `:none`, or a literal binary
    which is returned as-is. `:standard` and `:symbol` both pick
    the locale's standard symbol; `:narrow` prefers the
    narrow-form symbol; `:variant` prefers CLDR's alternative
    symbol, which is where a newly encoded currency sign lands
    before it becomes the standard one; `:iso` returns the ISO
    4217 code; `:none` returns an empty string. A kind the
    currency has no symbol for falls back to the standard symbol
    and then to the ISO code.

  ### Returns

  * `{:ok, binary}` on success.

  * `{:error, exception}` when the currency code can't be
    resolved.

  ### Examples

      iex> {:ok, c} = Localize.Currency.currency_for_code(:USD)
      iex> Localize.Currency.symbol(c, :standard)
      {:ok, "$"}

      iex> Localize.Currency.symbol(:USD, :iso)
      {:ok, "USD"}

      iex> Localize.Currency.symbol(:USD, :none)
      {:ok, ""}

      iex> Localize.Currency.symbol(:TRY, :variant)
      {:ok, "TL"}

      iex> Localize.Currency.symbol(:USD, :variant)
      {:ok, "$"}

  """
  @spec symbol(t() | atom() | String.t(), atom() | String.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def symbol(currency, kind \\ :standard)

  def symbol(%__MODULE__{} = currency, kind) do
    {:ok, do_symbol(currency, kind)}
  end

  def symbol(currency_code, kind) do
    with {:ok, currency} <- currency_for_code(currency_code, fallback: true) do
      symbol(currency, kind)
    end
  end

  defp do_symbol(%__MODULE__{} = c, :narrow) do
    c.narrow_symbol || c.symbol || iso_code(c)
  end

  defp do_symbol(%__MODULE__{} = c, :variant) do
    c.variant_symbol || c.symbol || iso_code(c)
  end

  defp do_symbol(%__MODULE__{} = c, :iso) do
    iso_code(c)
  end

  defp do_symbol(%__MODULE__{} = c, :symbol) do
    c.symbol || iso_code(c)
  end

  defp do_symbol(%__MODULE__{} = c, :standard) do
    c.symbol || iso_code(c)
  end

  defp do_symbol(%__MODULE__{}, :none) do
    ""
  end

  defp do_symbol(%__MODULE__{} = c, nil) do
    c.symbol || iso_code(c)
  end

  defp do_symbol(%__MODULE__{}, other) when is_binary(other) do
    other
  end

  defp do_symbol(%__MODULE__{} = c, _other) do
    c.symbol || iso_code(c)
  end

  defp iso_code(%__MODULE__{code: code}) do
    Atom.to_string(code)
  end

  @doc """
  Returns the appropriate currency display name based on
  plural rules for the locale.

  Uses the locale's cardinal plural rules to determine which
  plural form of the currency name to use for the given number.

  ### Arguments

  * `number` is an integer, float, or Decimal.

  * `currency` is a currency code atom.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  ### Returns

  * `{:ok, pluralized_name}` where `pluralized_name` is the
    appropriate plural form string.

  * `{:error, exception}` if the currency is unknown or the
    locale data cannot be loaded.

  ### Examples

      iex> Localize.Currency.pluralize(1, :USD, locale: :en)
      {:ok, "US dollar"}

      iex> Localize.Currency.pluralize(3, :USD, locale: :en)
      {:ok, "US dollars"}

  """
  @spec pluralize(number(), currency_code(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def pluralize(number, currency, options \\ [])

  def pluralize(number, currency, options)
      when (is_number(number) or is_struct(number, Decimal)) and is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, currency_code} <- validate_currency(currency),
         {:ok, currency_data} <- currency_for_code(currency_code, locale: locale) do
      counts =
        (currency_data.count || %{})
        |> Map.put_new(:other, currency_data.name)

      plural_category =
        Localize.Number.PluralRule.Cardinal.plural_rule(
          number,
          Localize.Locale.data_locale_id(locale)
        )

      {:ok, Map.get(counts, plural_category, counts[:other])}
    end
  end

  def pluralize(_number, _currency, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def pluralize(number, _currency, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(number, "a number or a Decimal")}
  end

  # ── Bang versions ──────────────────────────────────────────

  @doc """
  Same as `currency_for_code/2` but raises on error.

  ### Arguments

  * `currency_code` is an atom or string currency code.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  ### Returns

  * A `t:Localize.Currency.t/0` struct.

  ### Raises

  * Raises an exception if the currency code is unknown or the
    locale data cannot be loaded.

  ### Examples

      iex> currency = Localize.Currency.currency_for_code!(:USD, locale: :en)
      iex> currency.name
      "US Dollar"

      iex> currency = Localize.Currency.currency_for_code!(:USD, locale: :en)
      iex> currency.digits
      2

  """
  @spec currency_for_code!(atom() | String.t(), Keyword.t()) :: t()
  def currency_for_code!(currency_code, options \\ []) do
    case currency_for_code(currency_code, options) do
      {:ok, currency} -> currency
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Same as `currencies_for_locale/2` but raises on error.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:only` is a filter of currencies to include: a currency
    status (`:all`, `:current`, `:historic`, `:tender` or
    `:unannotated`), a currency code, or a list combining them.
    The default is `:all`. An **empty** list includes no
    currency, so a filter built from a list that may be empty
    needs `:all` rather than `[]` to mean "no restriction".

  * `:except` is a filter of currencies to exclude, in the same
    form as `:only`. The default is `nil` (exclude none). An
    empty list excludes none, so `except: []` and `except: nil`
    agree.

  ### Returns

  * A map of `%{currency_code => Localize.Currency.t()}`.

  ### Raises

  * Raises an exception if the locale data cannot be loaded.

  ### Examples

      iex> currencies = Localize.Currency.currencies_for_locale!(:en)
      iex> Map.has_key?(currencies, :USD)
      true

  """
  @spec currencies_for_locale!(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: map()
  def currencies_for_locale!(locale, options \\ []) do
    case currencies_for_locale(locale, options) do
      {:ok, currencies} -> currencies
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Same as `currency_strings/2` but raises on error.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  * `options` is a keyword list of options.

  ### Options

  * `:only` is a filter of currencies to include: a currency
    status (`:all`, `:current`, `:historic`, `:tender` or
    `:unannotated`), a currency code, or a list combining them.
    The default is `:all`. An **empty** list includes no
    currency, so a filter built from a list that may be empty
    needs `:all` rather than `[]` to mean "no restriction".

  * `:except` is a filter of currencies to exclude, in the same
    form as `:only`. The default is `nil` (exclude none). An
    empty list excludes none, so `except: []` and `except: nil`
    agree.

  ### Returns

  * A map of `%{downcased_string => currency_code}`.

  ### Raises

  * Raises an exception if the locale data cannot be loaded.

  ### Examples

      iex> strings = Localize.Currency.currency_strings!(:en)
      iex> Map.get(strings, "us dollar")
      :USD

  """
  @spec currency_strings!(
          Localize.LanguageTag.t() | atom() | String.t(),
          Keyword.t() | filter()
        ) :: map()
  def currency_strings!(locale, options \\ []) do
    case currency_strings(locale, options) do
      {:ok, strings} -> strings
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Same as `display_name/2` but raises on error.

  ### Arguments

  * `currency` is a currency code atom, string, or a
    `t:Localize.Currency.t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom or a
    `t:Localize.LanguageTag.t/0`. The default is `:en`.

  ### Returns

  * A display name string.

  ### Raises

  * Raises an exception if the currency has no display name
    or is unknown.

  ### Examples

      iex> Localize.Currency.display_name!(:USD, locale: :en)
      "US Dollar"

      iex> Localize.Currency.display_name!(:AUD, locale: :en)
      "Australian Dollar"

  """
  @spec display_name!(atom() | String.t() | t(), Keyword.t()) :: String.t()
  def display_name!(currency, options \\ []) do
    case display_name(currency, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Same as `strings_for_currency/2` but raises on error.

  ### Arguments

  * `currency` is a currency code atom or string.

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * A list of downcased strings that represent the currency
    in the locale.

  ### Raises

  * Raises an exception if the currency is unknown or the
    locale data cannot be loaded.

  ### Examples

      iex> strings = Localize.Currency.strings_for_currency!(:AUD, :en)
      iex> "australian dollar" in strings
      true

  """
  @spec strings_for_currency!(
          currency_code() | String.t(),
          Localize.LanguageTag.t() | atom() | String.t()
        ) ::
          [String.t()]
  def strings_for_currency!(currency, locale) do
    case strings_for_currency(currency, locale) do
      {:ok, strings} -> strings
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Same as `territory_currencies/1` but raises on error.

  ### Arguments

  * `territory` is a territory code atom or string (e.g., `:US` or `"US"`).

  ### Returns

  * A map of currency codes and date ranges.

  ### Raises

  * Raises an exception if no currencies are found for the territory.

  ### Examples

      iex> currencies = Localize.Currency.territory_currencies!(:US)
      iex> Map.has_key?(currencies, :USD)
      true

  """
  @spec territory_currencies!(territory()) :: map()
  def territory_currencies!(territory) do
    case territory_currencies(territory) do
      {:ok, currencies} -> currencies
      {:error, exception} -> raise exception
    end
  end

  # ── Currency filtering ─────────────────────────────────────

  @doc """
  Filters a map of currencies by status predicates.

  ### Arguments

  * `currencies` is a map of `%{currency_code => Localize.Currency.t()}`.

  * `only` is a filter or list of filters to include. The default
    is `:all`.

  * `except` is a filter or list of filters to exclude. The default
    is `nil`.

  ### Returns

  * A filtered map of currencies.

  * `{:error, exception}` if `currencies` is not a map or a filter is
    not a currency status, a currency code or a list of them.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> historic = Localize.Currency.currency_filter(currencies, :historic)
      iex> Map.has_key?(historic, :SDP)
      true

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> current = Localize.Currency.currency_filter(currencies, :all, :historic)
      iex> {Map.has_key?(current, :USD), Map.has_key?(current, :SDP)}
      {true, false}

  """
  @spec currency_filter(map(), filter(), filter()) :: map() | {:error, Exception.t()}
  def currency_filter(currencies, only \\ :all, except \\ nil)

  def currency_filter(currencies, :all, nil) when is_non_struct_map(currencies) do
    currencies
  end

  def currency_filter(currencies, only, except) when is_non_struct_map(currencies) do
    with :ok <- validate_filter(only),
         :ok <- validate_filter(except) do
      included = expand_filter(currencies, :only, List.wrap(only))
      excluded = expand_filter(currencies, :except, List.wrap(except))

      included
      |> Kernel.--(excluded)
      |> Map.new()
    end
  end

  def currency_filter(currencies, _only, _except) do
    {:error, Helpers.invalid_value(currencies, "a map of currencies")}
  end

  defp validate_filter([filter | rest]) when is_atom(filter) or is_binary(filter) do
    validate_filter(rest)
  end

  defp validate_filter(filter) when is_atom(filter) or is_binary(filter) or filter == [] do
    :ok
  end

  defp validate_filter(filter) do
    {:error, Helpers.invalid_value(filter, "a currency status or code, or a list of them")}
  end

  defp expand_filter(currencies, :only, [:all | _]) do
    Enum.to_list(currencies)
  end

  defp expand_filter(_currencies, :except, [nil]) do
    []
  end

  defp expand_filter(currencies, _, filter_list) do
    currencies_list = Enum.to_list(currencies)

    filter_list
    |> Enum.flat_map(&expand_one_filter(&1, currencies_list))
    |> Enum.uniq()
  end

  defp expand_one_filter(:all, currencies_list) do
    currencies_list
  end

  defp expand_one_filter(:historic, currencies_list) do
    Enum.filter(currencies_list, fn {_, c} -> historic?(c) end)
  end

  defp expand_one_filter(:tender, currencies_list) do
    Enum.filter(currencies_list, fn {_, c} -> tender?(c) end)
  end

  defp expand_one_filter(:current, currencies_list) do
    Enum.filter(currencies_list, fn {_, c} -> current?(c) end)
  end

  defp expand_one_filter(:annotated, currencies_list) do
    Enum.filter(currencies_list, fn {_, c} -> annotated?(c) end)
  end

  defp expand_one_filter(:unannotated, currencies_list) do
    Enum.filter(currencies_list, fn {_, c} -> unannotated?(c) end)
  end

  defp expand_one_filter(code, currencies_list) when is_atom(code) do
    Enum.filter(currencies_list, fn {k, _} -> k == code end)
  end

  defp expand_one_filter(code, currencies_list) when is_binary(code) do
    case Helpers.existing_atom(code) do
      nil -> []
      atom_code -> Enum.filter(currencies_list, fn {k, _} -> k == atom_code end)
    end
  end

  # ── Currency status predicates ───────────────────────────────

  @doc """
  Returns whether a currency is historic (no longer in use).

  ### Arguments

  * `currency` is a `t:Localize.Currency.t/0` struct.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.historic?(currencies[:SDP])
      true

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.historic?(currencies[:USD])
      false

  """
  @spec historic?(t()) :: boolean()
  def historic?(%__MODULE__{} = currency) do
    is_nil(currency.iso_digits) ||
      (is_integer(currency.to) && currency.to < Date.utc_today().year)
  end

  def historic?(_currency) do
    false
  end

  @doc """
  Returns whether a currency is legal tender.

  ### Arguments

  * `currency` is a `t:Localize.Currency.t/0` struct.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.tender?(currencies[:USD])
      true

  """
  @spec tender?(t()) :: boolean()
  def tender?(%__MODULE__{} = currency) do
    !!currency.tender
  end

  def tender?(_currency) do
    false
  end

  @doc """
  Returns whether a currency is currently in use.

  ### Arguments

  * `currency` is a `t:Localize.Currency.t/0` struct.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.current?(currencies[:USD])
      true

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.current?(currencies[:SDP])
      false

  """
  @spec current?(t()) :: boolean()
  def current?(%__MODULE__{} = currency) do
    !is_nil(currency.iso_digits) && is_nil(currency.to)
  end

  def current?(_currency) do
    false
  end

  @doc """
  Returns whether a currency name contains annotations.

  Annotated currencies typically have parenthetical descriptions
  and are often financial instruments rather than legal tender.

  ### Arguments

  * `currency` is a `t:Localize.Currency.t/0` struct.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.annotated?(currencies[:USN])
      true

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.annotated?(currencies[:USD])
      false

  """
  @spec annotated?(t()) :: boolean()
  def annotated?(%__MODULE__{name: name}) when is_binary(name) do
    String.contains?(name, "(")
  end

  def annotated?(_currency) do
    false
  end

  @doc """
  Returns whether a currency name does not contain annotations.

  ### Arguments

  * `currency` is a `t:Localize.Currency.t/0` struct.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.unannotated?(currencies[:USD])
      true

      iex> {:ok, currencies} = Localize.Currency.currencies_for_locale(:en)
      iex> Localize.Currency.unannotated?(currencies[:USN])
      false

  """
  @spec unannotated?(t()) :: boolean()
  def unannotated?(%__MODULE__{} = currency) do
    !annotated?(currency)
  end

  def unannotated?(_currency) do
    false
  end

  # ── Private helpers ──────────────────────────────────────────

  @doc false
  # Public so that the data pipeline can build this index at generation time
  # and store it in the locale data — `Localize.Data.Locale.put_currency_strings/1`
  # calls it, as the format-key tokens are generated by calling the matcher's
  # own tokenizer. Building it costs about 1.2 ms, which is why it is not built
  # at runtime. A change here means regenerating the locale data.
  def build_currency_strings(currencies) do
    currency_string_pairs =
      Enum.flat_map(currencies, fn {code, currency} ->
        currency
        |> claimed_strings(code)
        |> Enum.map(fn string -> {string, code} end)
      end)

    string_map =
      currency_string_pairs
      |> resolve_duplicate_strings(currencies)
      |> Map.new()

    add_unique_narrow_symbols(string_map, currencies)
  end

  # A currency's name, symbol, code and plural names, as the strings that
  # name it are matched.
  defp claimed_strings(currency, code) do
    counts =
      if currency.count do
        Map.values(currency.count)
      else
        []
      end

    normalise_strings([currency.name, currency.symbol, to_string(code) | counts])
  end

  defp normalise_strings(strings) do
    strings
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&String.downcase/1)
    |> Enum.map(&String.trim_trailing(&1, @rtl_mark))
    |> Enum.map(&String.trim_trailing(&1, "."))
    |> Enum.uniq()
  end

  defp resolve_duplicate_strings(pairs, currencies) do
    pairs
    |> Enum.sort_by(fn {string, _code} -> string end)
    |> do_resolve_duplicates(currencies)
  end

  defp do_resolve_duplicates([], _currencies) do
    []
  end

  defp do_resolve_duplicates([pair], _currencies) do
    [pair]
  end

  defp do_resolve_duplicates(
         [{string, code1} = pair1, {string, code2} = pair2 | rest],
         currencies
       ) do
    case prefer_currency(
           pair1,
           Map.get(currencies, code1),
           pair2,
           Map.get(currencies, code2)
         ) do
      {:keep, kept} -> do_resolve_duplicates([kept | rest], currencies)
      :drop_both -> do_resolve_duplicates(rest, currencies)
    end
  end

  defp do_resolve_duplicates([pair | rest], currencies) do
    [pair | do_resolve_duplicates(rest, currencies)]
  end

  # Pick the surviving (string -> code) pair when two share the same
  # string. A current currency wins over a historic one; otherwise both
  # are dropped so the string remains ambiguous and is not auto-resolved.
  defp prefer_currency(pair1, %{} = c1, pair2, %{} = c2) do
    cond do
      historic?(c1) and current?(c2) -> {:keep, pair2}
      current?(c1) and historic?(c2) -> {:keep, pair1}
      true -> :drop_both
    end
  end

  defp prefer_currency(_pair1, _c1, _pair2, _c2) do
    :drop_both
  end

  # A narrow symbol is often shared: "kr" is the narrow symbol of four
  # currencies in en and "$" of dozens in fr. Taking whichever currency the
  # map yielded first made the answer depend on atom-creation order, so the
  # rule for shared strings applies to each symbol's claimants as a whole.
  # A narrow symbol never replaces a name or symbol already in the map.
  defp add_unique_narrow_symbols(string_map, currencies) do
    currencies
    |> Enum.flat_map(&narrow_symbol_claim(&1, string_map))
    |> Enum.group_by(fn {symbol, _code} -> symbol end, fn {_symbol, code} -> code end)
    |> Enum.reduce(string_map, fn {symbol, codes}, acc ->
      case preferred_claimant(codes, currencies) do
        nil -> acc
        code -> Map.put(acc, symbol, code)
      end
    end)
  end

  defp narrow_symbol_claim({_code, %{narrow_symbol: nil}}, _string_map) do
    []
  end

  defp narrow_symbol_claim({code, currency}, string_map) do
    symbol = String.downcase(currency.narrow_symbol)

    if Map.has_key?(string_map, symbol) do
      []
    else
      [{symbol, code}]
    end
  end

  # One claimant takes the symbol. Among several, a single current currency
  # takes it when every other claimant is historic; any other tie leaves the
  # symbol unassigned, so that it stays ambiguous.
  defp preferred_claimant([code], _currencies) do
    code
  end

  defp preferred_claimant(codes, currencies) do
    {current, others} = Enum.split_with(codes, &current?(Map.get(currencies, &1)))

    if match?([_one], current) and Enum.all?(others, &historic?(Map.get(currencies, &1))) do
      hd(current)
    else
      nil
    end
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = known_currency_code_strings()
    :ok
  end
end
