defmodule Localize.Number.Lexicon do
  @moduledoc """
  What the number lexer and grammar know about a locale, computed
  once and cached.

  A lexicon is built for a locale, a number system and the options a
  number is read with (`:currency`, `:separators` and
  `:root_separators` of `Localize.Number.Parser.parse/2`). It holds
  the digits the lexer reads, the characters that read as a minus or
  a plus sign, the dashes that may stand for a zero fraction, and one
  to three *readings*: the separator sets a number is read with, each
  as the characters that fold onto its decimal and group separator
  under CLDR's lenient-parse data, with the grouping sizes of the
  locale the set belongs to.

  Folding the lenient-parse families into these sets is what lets the
  lexer classify a character with one lookup where the parser
  otherwise rewrote the string once per family.

  """

  alias Localize.Number.{Symbol, System}

  defstruct [
    :locale,
    :number_system,
    :digits,
    :any_digit?,
    :minus,
    :plus,
    :dashes,
    :period,
    :marks,
    :period_separator?,
    :readings
  ]

  @typedoc """
  One set of separators a number is read with.

  * `:tag` is the locale whose grouping sizes and separators these are:
    the locale read in, or `und` for `root_separators: true`.

  * `:decimal` and `:group` are the characters that read as that
    separator: the separator itself and every character CLDR's
    lenient-parse data folds onto it.

  * `:space_group?` is `true` where the group separator is a space, in
    which case every space character groups.

  * `:period?` is `true` where a period is one of the two separators,
    so a period in a number is never foreign to this reading.

  * `:sizes` are the primary and secondary grouping sizes.

  """
  @type reading :: %{
          tag: Localize.LanguageTag.t(),
          decimal: MapSet.t(String.t()),
          group: MapSet.t(String.t()),
          space_group?: boolean(),
          period?: boolean(),
          sizes: {pos_integer(), pos_integer()}
        }

  @typedoc """
  A lexicon.

  * `:locale` is the language tag it was built for.

  * `:number_system` is the number system whose digits are read, with
    Latin digits always read too.

  * `:digits` maps each digit character to its Latin digit, the map
    `Localize.Number.Transliterate.transliterate_digits/2` reads.

  * `:any_digit?` is `true` when a decimal digit of any number system
    reads as a digit too, as TR35's Parsing Numbers asks, and `false`
    when the caller named the number system, which restricts the digits
    to its own and Latin.

  * `:minus` and `:plus` are the characters that read as a sign.

  * `:dashes` are the characters that may stand for a zero fraction
    ("5.–") and are not a minus.

  * `:period` is the characters that fold onto a period, for telling a
    foreign decimal point from the locale's separators.

  * `:marks` is every character that is a separator in some reading,
    or folds onto a period: what the lexer reads as a mark without
    consulting Unicode's categories.

  * `:period_separator?` is `true` where a period is a separator of
    some reading.

  * `:readings` are the separator sets, the locale's own first.

  """
  @type t :: %__MODULE__{
          locale: Localize.LanguageTag.t(),
          number_system: atom(),
          digits: %{String.t() => String.t()},
          any_digit?: boolean(),
          minus: MapSet.t(String.t()),
          plus: MapSet.t(String.t()),
          dashes: MapSet.t(String.t()),
          period: MapSet.t(String.t()),
          marks: MapSet.t(String.t()),
          period_separator?: boolean(),
          readings: [reading(), ...]
        }

  # The dashes that may stand for a zero fraction, "5.–": the hyphen-minus,
  # U+2010 to U+2015 (the hyphens, figure dash, en and em dashes and the
  # horizontal bar), the minus sign and the small and fullwidth forms.
  @zero_fraction_dashes [
    "-",
    "‐",
    "‑",
    "‒",
    "–",
    "—",
    "―",
    "−",
    "﹘",
    "﹣",
    "－"
  ]

  # `{Rs}` and friends in CLDR's general lenient sets name a script's currency
  # sign rather than a character, so there is nothing to fold them to.
  @compound_pattern ~r/\{.*?\}/u

  @format_characters ~r/\p{Cf}/u

  # Unicode's Bidi_Control characters, as `Localize.Number.Lexer` knows them.
  @bidi_controls [0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E] ++
                   [0x2066, 0x2067, 0x2068, 0x2069]

  @single_space ~r/^\p{Zs}$/u

  # An ISO 4217 code: three Latin letters, in either case.
  @iso_code ~r/\A[A-Za-z]{3}\z/

  # The statuses `Localize.Currency.currency_filter/3` reads in a filter.
  @currency_statuses [:all, :current, :historic, :tender, :annotated, :unannotated]

  @default_grouping_sizes {3, 3}

  @latin_digits ~w(0 1 2 3 4 5 6 7 8 9)

  @doc """
  Returns the lexicon for a locale, a number system and reading options.

  ### Arguments

  * `language_tag` is a `t:Localize.LanguageTag.t/0`.

  * `number_system` is the number system whose digits are read, as
    `number_system/3` chooses it.

  * `options` is a keyword list of options.

  ### Options

  * `:currency` is a currency code or a `t:Localize.Currency.t/0`. When
    set, the number is read with the separators the currency is
    formatted with and, where the locale formats plain numbers with
    other separators, with those too.

  * `:separators` names the set of separators to read with, `:standard`
    by default. A locale without the named set reads with its standard
    one.

  * `:root_separators` set to `true` adds the root locale's separators
    as a reading.

  * `:pattern` names the locale's number pattern whose grouping sizes
    a number is checked against: `:standard`, the default, or
    `:percent`.

  ### Returns

  * `{:ok, lexicon}`, or

  * `{:error, exception}` when the locale has no symbols for the
    number system, the currency is unknown or `:separators` is not an
    atom.

  ### Examples

      iex> {:ok, en} = Localize.validate_locale(:en)
      iex> {:ok, lexicon} = Localize.Number.Lexicon.fetch(en, :latn, [])
      iex> [reading] = lexicon.readings
      iex> MapSet.member?(reading.decimal, ".") and MapSet.member?(reading.group, ",")
      true

      iex> {:ok, de_ch} = Localize.validate_locale(:"de-CH")
      iex> {:ok, lexicon} = Localize.Number.Lexicon.fetch(de_ch, :latn, [])
      iex> [reading] = lexicon.readings
      iex> MapSet.member?(reading.group, "'") and MapSet.member?(reading.group, "’")
      true

  """
  @spec fetch(Localize.LanguageTag.t(), atom(), Keyword.t()) ::
          {:ok, t()} | {:error, Exception.t()}
  def fetch(%Localize.LanguageTag{} = language_tag, number_system, options) do
    with {:ok, separators} <- separator_set(language_tag, number_system, options) do
      fetch_lexicon(language_tag, number_system, separators, options)
    end
  end

  defp fetch_lexicon(language_tag, number_system, separators, options) do
    currency = Keyword.get(options, :currency)
    root? = Keyword.get(options, :root_separators) == true
    options = Keyword.put(options, :separators, separators)

    if is_nil(currency) or is_atom(currency) do
      # A cache key.
      # credo:disable-for-lines:3 Localize.Credo.LocaleIdPassedOn
      key =
        {language_tag.matched_locale_id, number_system, currency, separators, root?,
         any_digit?(options), pattern(options)}

      cached({:lexicon, key}, fn -> build(language_tag, number_system, options) end)
    else
      build(language_tag, number_system, options)
    end
  end

  # The set of separators a string is read with: the one `:separators`
  # names where the locale has it for the number system, and otherwise the
  # standard set, which `number_symbols/3` reads in its place. A name the
  # locale lacks is keyed as `:standard`, so a caller's name adds no lexicon
  # of its own.
  defp separator_set(language_tag, number_system, options) do
    case Keyword.get(options, :separators, :standard) do
      :standard ->
        {:ok, :standard}

      name when is_atom(name) ->
        {:ok, locale_separator_set(language_tag, number_system, name)}

      other ->
        {:error,
         Localize.InvalidValueError.exception(
           value: other,
           expected: "the name of a set of separators, such as :standard or :us"
         )}
    end
  end

  defp locale_separator_set(language_tag, number_system, name) do
    case Symbol.number_symbols_for(language_tag, number_system) do
      {:ok, symbols} -> named_set(symbols, name)
      {:error, _no_symbols} -> :standard
    end
  end

  defp named_set(%{decimal: decimal, group: group}, name) do
    if named_variant?(decimal, name) or named_variant?(group, name) do
      name
    else
      :standard
    end
  end

  defp named_variant?(%{} = variants, name) do
    Map.has_key?(variants, name)
  end

  defp named_variant?(_separator, _name) do
    false
  end

  @doc """
  Chooses the number system a string's digits are read in.

  The system of the string's first digit that is not Latin, where the
  locale has number symbols for it, so that its separators are read:
  every locale has `arab` and `arabext`, so `ar`, whose own system is
  Latin, reads "١٢٣٤٫٥" with the Arabic decimal separator. Otherwise
  the locale's own number system, unless the string is written in
  Latin digits alone, in which case Latin, with the locale's Latin
  separators. Latin digits written with a separator of the locale's
  own system that its Latin set does not use (`ar-EG` "1٬234٫5") are
  read in the locale's system, whose digits include the Latin ones.
  `:number_system` in the options overrides the choice.

  ### Arguments

  * `language_tag` is a `t:Localize.LanguageTag.t/0`.

  * `string` is the text to be read.

  * `options` is a keyword list; `:number_system` names a number
    system to read with.

  ### Returns

  * `{:ok, number_system}`, or

  * `{:error, exception}` when the number system has no digits.

  ### Examples

      iex> {:ok, ar_eg} = Localize.validate_locale(:"ar-EG")
      iex> Localize.Number.Lexicon.number_system(ar_eg, "١٢٣", [])
      {:ok, :arab}

      iex> {:ok, ar_eg} = Localize.validate_locale(:"ar-EG")
      iex> Localize.Number.Lexicon.number_system(ar_eg, "123", [])
      {:ok, :latn}

      iex> {:ok, ar_eg} = Localize.validate_locale(:"ar-EG")
      iex> Localize.Number.Lexicon.number_system(ar_eg, "1٬234٫5", [])
      {:ok, :arab}

      iex> {:ok, ar} = Localize.validate_locale(:ar)
      iex> Localize.Number.Lexicon.number_system(ar, "١٢٣٤٫٥", [])
      {:ok, :arab}

  """
  @spec number_system(Localize.LanguageTag.t(), String.t(), Keyword.t()) ::
          {:ok, atom()} | {:error, Exception.t()}
  def number_system(%Localize.LanguageTag{} = language_tag, string, options) do
    case Keyword.fetch(options, :number_system) do
      {:ok, number_system} -> known_number_system(number_system)
      :error -> {:ok, written_number_system(language_tag, string)}
    end
  end

  # A system the caller names must have digits; the one the locale and the
  # text choose always does.
  defp known_number_system(number_system) do
    case System.number_system_digits(number_system) do
      {:ok, _digits} -> {:ok, number_system}
      {:error, _reason} = error -> error
    end
  end

  @doc false
  # CLDR's lenient-parse families for a locale, from the `:number` and
  # `:general` scopes, as `{sample, characters}` pairs. The sets are flat
  # character lists with the one literal hyphen backslash-escaped, so they
  # are unwrapped rather than parsed as UnicodeSets; the `{Rs}`-style
  # compounds of the general scope name no character and are dropped.
  @spec lenient_sets(Localize.LanguageTag.t()) :: [{String.t(), [String.t()]}]
  def lenient_sets(%Localize.LanguageTag{} = language_tag) do
    cached({:lenient_sets, language_tag.matched_locale_id}, fn ->
      for scope <- [:number, :general],
          {:ok, sets} <-
            [Localize.Locale.get(language_tag, [:lenient_parse, scope], fallback: true)],
          {sample, set} <- sets,
          characters = lenient_characters(set),
          match?([_ | _], characters),
          do: {sample, characters}
    end)
  end

  @doc false
  # Every character that folds onto the same sample as `character`, itself
  # included.
  @spec family(String.t(), [{String.t(), [String.t()]}]) :: [String.t()]
  def family("", _sets) do
    []
  end

  def family(character, sets) do
    members =
      Enum.find_value(sets, [], fn {sample, characters} ->
        if character == sample or character in characters do
          [sample | characters]
        end
      end)

    Enum.uniq([character | members])
  end

  @doc false
  # The primary and secondary grouping sizes: the rightmost run in the
  # locale's pattern and the one before it, the standard pattern unless
  # another is named. They differ in the Indian system, where `en-IN`
  # patterns as `#,##,##0.###`, and between patterns in `tok`, which groups
  # a number in twos and a percent in threes. The pattern is the one
  # `Localize.Number.to_string/2` formats with: a system the locale has no
  # patterns for takes those of the locale's own system, so `en-IN` groups
  # Devanagari digits as it groups Latin ones, "१२,३४,५६७".
  @spec grouping_sizes(Localize.LanguageTag.t(), atom(), atom()) ::
          {pos_integer(), pos_integer()}
  def grouping_sizes(%Localize.LanguageTag{} = language_tag, number_system, pattern \\ :standard) do
    cached({:grouping_sizes, language_tag.matched_locale_id, number_system, pattern}, fn ->
      case Localize.Number.Format.formats_for(language_tag, number_system) do
        {:ok, formats} ->
          formats
          |> Map.get(pattern)
          |> pattern_sizes()

        {:error, _reason} ->
          @default_grouping_sizes
      end
    end)
  end

  defp pattern_sizes(pattern) when is_binary(pattern) do
    sizes_from_pattern(pattern)
  end

  defp pattern_sizes(_no_pattern) do
    @default_grouping_sizes
  end

  @doc false
  # The digits of a number system mapped to the Latin digits, with the
  # Latin digits themselves, which are read in every system: the map
  # `Localize.Number.Transliterate.transliterate_digits/2` takes.
  @spec digits(atom()) :: %{String.t() => String.t()}
  def digits(number_system) do
    native =
      case System.number_system_digits(number_system) do
        {:ok, digits} -> String.graphemes(digits)
        {:error, _reason} -> @latin_digits
      end

    native
    |> Enum.zip(@latin_digits)
    |> Map.new()
    |> Map.merge(Map.new(Enum.zip(@latin_digits, @latin_digits)))
  end

  @doc false
  # The Latin digit of a decimal digit of any number system, or `nil`.
  # TR35's Parsing Numbers: "Any character with the decimal digit property
  # is unambiguous and should be accepted."
  @spec decimal_digit(String.t()) :: String.t() | nil
  def decimal_digit(character) do
    case Map.get(decimal_digits(), character) do
      {latin, _number_system} -> latin
      nil -> nil
    end
  end

  # Every decimal digit (`Nd`) of CLDR's numeric number systems, mapped to
  # its Latin digit and its system; CLDR's systems cover every `Nd`
  # character. `hanidec`'s digits are ideographs, not `Nd`, so they read as
  # digits only in that system: "一" in text is not a 1.
  defp decimal_digits do
    cached(:decimal_digits, fn ->
      for {number_system, %{digits: digits}} <- System.numeric_systems(),
          {character, latin} <- Enum.zip(String.graphemes(digits), @latin_digits),
          <<codepoint::utf8>> = character,
          Localize.Number.Lexer.Categories.digit?(codepoint),
          into: %{} do
        {character, {latin, number_system}}
      end
    end)
  end

  # A caller who names the number system reads its digits and Latin ones
  # alone, the restriction TR35 leaves to applications (UTR #36).
  defp any_digit?(options) do
    not Keyword.has_key?(options, :number_system)
  end

  @doc false
  # The currency index a currency amount is read with: every string that
  # names one currency of the locale under the `:only` and `:except`
  # filters, NFKC-normalized and downcased, to its code. Built once per
  # locale and filter and cached, since a filter changes which strings are
  # unambiguous ("kr" names the krone alone among `only: [:NOK]`) and the
  # build walks every currency, which takes 3 to 9 ms.
  #
  # The filters are the caller's, so before they become part of a key they
  # are reduced to the statuses and known codes they name; an entry that
  # names neither matches no currency and is dropped. An index filtered by
  # statuses alone is kept in `:persistent_term`, since a locale has a few
  # thousand such filters at most. One filtered by codes is kept in the
  # bounded `Localize.FormatCache`, since every subset of the currencies is
  # another filter.
  #
  # A currency amount reads a narrow symbol of another currency than the
  # locale's own only when it is a currency sign that names that currency
  # alone: CLDR writes a narrow symbol where the context makes the currency
  # clear, and elsewhere a letter abbreviation may be another thing. `de-CH`
  # gives the rupiah the narrow symbol "Rp", but a Swiss "15 Rp." is 15
  # Rappen, while `en-AU` "€5" is the euro. A historic currency is read only
  # by its code or its name, since its symbols are reused: a Russian
  # "6 300 Р" is not the ruble of 1991–1998.
  @spec currencies(Localize.LanguageTag.t(), Keyword.t()) ::
          {:ok, %{String.t() => atom()}} | {:error, Exception.t()}
  def currencies(%Localize.LanguageTag{} = language_tag, filters) do
    only = filters |> Keyword.get(:only, :all) |> canonical_filter()
    except = filters |> Keyword.get(:except, []) |> canonical_filter()
    key = {__MODULE__, {:currencies, language_tag.matched_locale_id, only, except}}
    canonical = [only: only, except: except]

    if statuses_only?(only) and statuses_only?(except) do
      kept_currencies(key, language_tag, canonical)
    else
      bounded_currencies(key, language_tag, canonical)
    end
  end

  defp kept_currencies(key, language_tag, filters) do
    case :persistent_term.get(key, nil) do
      nil -> cache_currencies(key, language_tag, filters)
      strings -> {:ok, strings}
    end
  end

  defp cache_currencies(key, language_tag, filters) do
    with {:ok, strings} <- amount_strings(language_tag, own_currency(language_tag), filters) do
      Localize.LiteralMemory.cache(key, strings)
      {:ok, strings}
    end
  end

  defp bounded_currencies(key, language_tag, filters) do
    case Localize.FormatCache.lookup(key) do
      {:ok, strings} -> {:ok, strings}
      :miss -> store_currencies(key, language_tag, filters)
    end
  end

  defp store_currencies(key, language_tag, filters) do
    with {:ok, strings} <- amount_strings(language_tag, own_currency(language_tag), filters) do
      Localize.FormatCache.store(key, strings)
      {:ok, strings}
    end
  end

  # A filter's entries as the statuses and known codes they name, sorted and
  # without repeats. A code given as a string names its currency only when it
  # is the code exactly, as `Localize.Currency.currency_filter/3` reads it.
  # An atom or string that names no status or code matches no currency and is
  # dropped; anything else is kept for the filter's own validation to refuse.
  defp canonical_filter(filter) do
    filter
    |> List.wrap()
    |> Enum.flat_map(&canonical_entry/1)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp canonical_entry(status) when status in @currency_statuses do
    [status]
  end

  defp canonical_entry(code) when is_atom(code) or is_binary(code) do
    case Localize.Currency.validate_currency(code) do
      {:ok, known} -> exact_code(known, code)
      {:error, _unknown} -> []
    end
  end

  defp canonical_entry(other) do
    [other]
  end

  defp exact_code(known, code) when is_atom(code) do
    [known]
  end

  defp exact_code(known, code) do
    if Atom.to_string(known) == code do
      [known]
    else
      []
    end
  end

  defp statuses_only?(filter) do
    Enum.all?(filter, &(&1 in @currency_statuses))
  end

  defp amount_strings(language_tag, own, filters) do
    with {:ok, strings} <- Localize.Currency.currency_strings(language_tag, filters),
         {:ok, narrow} <- Localize.Currency.narrow_symbol_strings(language_tag, filters),
         {:ok, signs} <- Localize.Currency.currency_sign_strings(language_tag, filters),
         {:ok, unclaimed} <- Localize.Currency.unclaimed_sign_strings(language_tag, filters),
         {:ok, historic} <- Localize.Currency.historic_symbol_strings(language_tag, filters) do
      foreign =
        for {string, code} <- narrow,
            code != own,
            not Map.has_key?(signs, string),
            do: string

      amount_strings =
        strings
        |> Map.drop(foreign ++ Map.keys(historic))
        |> Map.merge(unclaimed)
        |> nfkc_strings()

      {:ok, amount_strings}
    end
  end

  @doc false
  # The currency an ISO 4217 code names when the locale's data does not list
  # it. A locale names only some currencies, and the number formatter writes
  # one it does not name with its parent locale's symbol, which for every
  # such currency is its code: "1 234,500 KWD" in `ady`, "1234,50 VED" in
  # `es`. So text that matches none of the locale's currency strings is read
  # as such a code when the locale does not list the currency, no string of
  # its currencies takes the text, and the default locale, where the
  # formatter's fallback ends, lists the currency under the same filters.
  @spec unlisted_currency(String.t(), Localize.LanguageTag.t(), Keyword.t()) ::
          {:ok, atom()} | :error | {:error, Exception.t()}
  def unlisted_currency(text, %Localize.LanguageTag{} = language_tag, filters) do
    trimmed = String.trim(text)

    with {:ok, code} <- iso_code(trimmed),
         :ok <- unlisted(code, String.downcase(trimmed), language_tag, filters) do
      {:ok, code}
    end
  end

  defp iso_code(text) do
    if Regex.match?(@iso_code, text) do
      known_code(Localize.Currency.validate_currency(text))
    else
      :error
    end
  end

  defp known_code({:ok, code}) do
    {:ok, code}
  end

  defp known_code({:error, _unknown}) do
    :error
  end

  defp unlisted(code, string, language_tag, filters) do
    with {:ok, listed} <- Localize.Currency.currencies_for_locale(language_tag, filters),
         {:ok, fallback} <-
           Localize.Currency.currencies_for_locale(Localize.default_locale(), filters) do
      readable? = Map.has_key?(fallback, code) and not Map.has_key?(listed, code)

      if readable? and not claimed?(listed, string) do
        :ok
      else
        :error
      end
    end
  end

  # Whether one of the locale's currencies writes `string` as its code,
  # name, symbol, narrow symbol or a plural form, normalized as
  # `Localize.Currency.currency_strings/2` normalizes them, so the string is
  # that currency's, or one several of them share.
  defp claimed?(listed, string) do
    Enum.any?(listed, fn {code, currency} -> string in claimed_texts(code, currency) end)
  end

  defp claimed_texts(code, currency) do
    texts = [Atom.to_string(code), currency.name, currency.symbol, currency.narrow_symbol]

    for text <- texts ++ plural_names(currency.count), is_binary(text) do
      text
      |> String.downcase()
      |> String.trim_trailing("\u200F")
      |> String.trim_trailing(".")
    end
  end

  defp plural_names(counts) when is_map(counts) do
    Map.values(counts)
  end

  defp plural_names(_counts) do
    []
  end

  # Two strings that normalize alike but name different currencies name
  # neither, as a string two currencies share names neither.
  defp nfkc_strings(strings) do
    strings
    |> Enum.group_by(fn {string, _code} -> nfkc(string) end, fn {_string, code} -> code end)
    |> Enum.flat_map(fn {string, codes} -> single_claimant(string, Enum.uniq(codes)) end)
    |> Map.new()
  end

  defp single_claimant(string, [code]) do
    [{string, code}]
  end

  defp single_claimant(_string, _codes) do
    []
  end

  @doc false
  # The locale's own currency, or `nil` where it has none.
  @spec own_currency(Localize.LanguageTag.t()) :: atom() | nil
  def own_currency(%Localize.LanguageTag{} = language_tag) do
    case Localize.Currency.currency_from_locale(language_tag) do
      {:ok, currency} -> currency
      {:error, _no_currency} -> nil
    end
  end

  @doc false
  # Currency text as it is matched: NFKC-normalized and downcased, as
  # TR35's loose matching asks, with the bidi controls CLDR writes into a
  # few currency symbols removed (`he` writes the yuan "‎CN¥‎"), since the
  # text they are matched against has had its own removed. Text that is
  # not valid Unicode is matched as it is, and found in no index.
  @spec nfkc(String.t()) :: String.t()
  def nfkc(string) when is_binary(string) do
    if ascii?(string) do
      String.downcase(string)
    else
      nfkc_without_bidi(string)
    end
  end

  # ASCII is its own NFKC form and has no bidi controls, so only other
  # text pays for the normalization.
  defp ascii?(<<byte, rest::binary>>) when byte < 128 do
    ascii?(rest)
  end

  defp ascii?(<<>>) do
    true
  end

  defp ascii?(_other) do
    false
  end

  defp nfkc_without_bidi(string) do
    case :unicode.characters_to_nfkc_binary(string) do
      normalized when is_binary(normalized) -> String.downcase(strip_bidi(normalized))
      _invalid -> string
    end
  end

  defp strip_bidi(<<codepoint::utf8, rest::binary>>) when codepoint in @bidi_controls do
    strip_bidi(rest)
  end

  defp strip_bidi(<<codepoint::utf8, rest::binary>>) do
    <<codepoint::utf8, strip_bidi(rest)::binary>>
  end

  defp strip_bidi(<<>>) do
    <<>>
  end

  @doc false
  # The decimal places a currency is written with, the larger of CLDR's
  # and ISO 4217's, cached per currency; `:error` for a code CLDR does not
  # know.
  @spec currency_places(atom()) :: {:ok, non_neg_integer()} | :error
  def currency_places(currency) when is_atom(currency) do
    cached({:currency_places, currency}, fn ->
      # The digits do not depend on the locale, so the lookup falls back
      # rather than miss in a process locale that does not name the
      # currency, which would also cache the miss for every locale.
      case Localize.Currency.currency_for_code(currency, fallback: true) do
        {:ok, %{digits: digits, iso_digits: iso_digits}} -> {:ok, max(digits, iso_digits || 0)}
        {:error, _not_iso} -> :error
      end
    end)
  end

  # ── Building ──────────────────────────────────────────────────

  defp build(language_tag, number_system, options) do
    sets = lenient_sets(language_tag)
    minus = sign_family("-", sets)
    plus = sign_family("+", sets)

    with {:ok, symbol_sets} <- symbol_sets(language_tag, number_system, options) do
      pattern = pattern(options)
      readings = Enum.map(symbol_sets, &reading(&1, number_system, pattern))
      period = MapSet.new(family(".", sets))

      {:ok,
       struct!(__MODULE__,
         locale: language_tag,
         number_system: number_system,
         digits: digits(number_system),
         any_digit?: any_digit?(options),
         minus: minus,
         plus: plus,
         dashes: MapSet.difference(MapSet.new(@zero_fraction_dashes), minus),
         period: period,
         marks: marks(readings, period),
         period_separator?: Enum.any?(readings, & &1.period?),
         readings: readings
       )}
    end
  end

  # The CLDR pattern whose grouping sizes a number is checked against. Any
  # other value is the standard pattern, so a caller's option adds no
  # lexicon of its own.
  defp pattern(options) do
    if Keyword.get(options, :pattern) == :percent do
      :percent
    else
      :standard
    end
  end

  defp marks(readings, period) do
    Enum.reduce(readings, period, fn reading, marks ->
      marks
      |> MapSet.union(reading.decimal)
      |> MapSet.union(reading.group)
    end)
  end

  # The minus family's sample is "_", Elixir's digit separator, which is
  # never a sign.
  defp sign_family(sign, sets) do
    sign
    |> family(sets)
    |> List.delete("_")
    |> MapSet.new()
  end

  defp reading({tag, symbols}, number_system, pattern) do
    sets = lenient_sets(tag)
    group = separator(symbols.group)
    decimal = separator(symbols.decimal)

    {decimal_family, group_family} =
      disjoint_families(
        {decimal, decimal |> family(sets) |> MapSet.new()},
        {group, group |> family(sets) |> MapSet.new()}
      )

    %{
      tag: tag,
      decimal: decimal_family,
      group: group_family,
      space_group?: String.match?(group, @single_space),
      period?: MapSet.member?(decimal_family, ".") or MapSet.member?(group_family, "."),
      sizes: grouping_sizes(tag, number_system, pattern)
    }
  end

  # TR35's Parsing Numbers: "any symbol must appear in at most one set".
  # Where the decimal and group separators fall in one lenient family, as
  # "٫" and "," do in `pa`'s `arabext` and `az`'s `arab`, and "،" and ","
  # in `ur`'s `arab`, the characters the two families share leave both,
  # and each keeps its locale's own separator.
  defp disjoint_families({decimal, decimal_family}, {group, group_family}) do
    shared = MapSet.intersection(decimal_family, group_family)

    if Enum.empty?(shared) do
      {decimal_family, group_family}
    else
      {MapSet.put(MapSet.difference(decimal_family, shared), decimal),
       MapSet.put(MapSet.difference(group_family, shared), group)}
    end
  end

  # The symbol sets a number is read with. An amount of a currency is read
  # with the separators the currency is formatted with and, in the locales
  # that write plain numbers otherwise (`de-AT`, `fr-CH`), with those too.
  # With `root_separators: true` it is read with the root locale's as well,
  # for an amount of something CLDR has no data for, such as a digital
  # token. A set whose separators another already has adds no reading.
  defp symbol_sets(language_tag, number_system, options) do
    with {:ok, symbols} <- number_symbols(language_tag, number_system, options),
         {:ok, sets} <- with_plain_symbols([{language_tag, symbols}], number_system, options) do
      with_root_symbols(sets, number_system, options)
    end
  end

  defp with_plain_symbols(sets, number_system, options) do
    if is_nil(options[:currency]) do
      {:ok, sets}
    else
      [{language_tag, _currency_symbols}] = sets
      plain_options = Keyword.delete(options, :currency)

      with {:ok, plain} <- number_symbols(language_tag, number_system, plain_options) do
        {:ok, add_symbol_set(sets, {language_tag, plain})}
      end
    end
  end

  defp with_root_symbols(sets, number_system, options) do
    if options[:root_separators] == true do
      plain_options = Keyword.drop(options, [:currency, :separators])

      with {:ok, root} <- Localize.validate_locale(:und),
           {:ok, symbols} <- number_symbols(root, number_system, plain_options) do
        {:ok, add_symbol_set(sets, {root, symbols})}
      end
    else
      {:ok, sets}
    end
  end

  defp add_symbol_set(sets, {_tag, symbols} = set) do
    if Enum.any?(sets, fn {_other_tag, other} -> same_separators?(other, symbols) end) do
      sets
    else
      sets ++ [set]
    end
  end

  defp same_separators?(this, that) do
    this.group == that.group and this.decimal == that.decimal
  end

  @doc false
  # The number symbols a string is read with: the locale's for the number
  # system, with the currency's separators under `:currency` and the set
  # `:separators` names. For the lexicon's readings and for `scan/2`.
  @spec number_symbols(Localize.LanguageTag.t(), atom(), Keyword.t()) ::
          {:ok, Symbol.t()} | {:error, Exception.t()}
  def number_symbols(%Localize.LanguageTag{} = language_tag, number_system, options) do
    with {:ok, symbols} <- symbols_for(language_tag, number_system, options[:currency]) do
      separators = Keyword.get(options, :separators, :standard)

      {:ok,
       %{
         symbols
         | decimal: variant(symbols.decimal, separators),
           group: variant(symbols.group, separators)
       }}
    end
  end

  # CLDR gives a few locales a second set of separators, such as the `:us`
  # set of `en-ZA`. A locale without the requested set reads with its
  # standard one.
  defp variant(%{standard: standard} = separators, name) do
    Map.get(separators, name, standard)
  end

  defp variant(separator, _name) do
    separator
  end

  defp symbols_for(language_tag, number_system, nil) do
    with {:ok, symbols} <- Symbol.number_symbols_for(language_tag) do
      {:ok, Map.get(symbols, number_system) || Map.get(symbols, :latn)}
    end
  end

  # A currency amount is read with the symbols `Localize.Number.to_string/2`
  # formats it with, so what it formats parses back.
  defp symbols_for(language_tag, number_system, currency) do
    with {:ok, symbols} <- Symbol.number_symbols_for(language_tag, number_system),
         {:ok, currency} <- currency_for(currency, language_tag) do
      {:ok, Symbol.for_currency(symbols, currency)}
    end
  end

  defp currency_for(%Localize.Currency{} = currency, _language_tag) do
    {:ok, currency}
  end

  # Reading needs only the currency's separators, not its display names, so
  # a currency the locale has no names for reads with its parent's data.
  defp currency_for(code, language_tag) do
    Localize.Currency.currency_for_code(code, locale: language_tag, fallback: true)
  end

  defp separator(%{standard: value}) do
    value
  end

  defp separator(value) when is_binary(value) do
    String.replace(value, @format_characters, "")
  end

  defp separator(_other) do
    ""
  end

  # ── Number system ─────────────────────────────────────────────

  # The locale's number system, unless the text is written in Latin digits
  # alone. `ar-EG` writes `arab` digits with ٬ and ٫, and ٫ folds onto ",",
  # so reading typed "100,00" with those separators made it 100.00 and
  # refused "1,234.56". The locale's Latin separators are the ones such
  # text is written with. Latin digits written with the locale's own
  # separators, "1٬234٫5", as a field that writes only Latin digits types
  # them, are read in its own system, whose digits include the Latin ones.
  # The system of the text's first digit that is not Latin, where the
  # locale has symbols for it, so its separators are read: every locale has
  # `arab` and `arabext`, so `ar`, whose own system is Latin, reads
  # "١٢٣٤٫٥" with the Arabic decimal separator. Otherwise the locale's own.
  defp written_number_system(language_tag, string) do
    system = first_digit_system(string, decimal_digits())

    if not is_nil(system) and symbols_for_system?(language_tag, system) do
      system
    else
      locale_number_system(language_tag, string)
    end
  end

  defp locale_number_system(language_tag, string) do
    case own_number_system(language_tag) do
      {system, nil} -> system
      {system, markers} -> native_or_latin(system, markers, string)
    end
  end

  defp first_digit_system(<<>>, _decimal_digits) do
    nil
  end

  defp first_digit_system(<<codepoint::utf8, rest::binary>>, decimal_digits)
       when codepoint < 128 do
    first_digit_system(rest, decimal_digits)
  end

  defp first_digit_system(<<codepoint::utf8, rest::binary>>, decimal_digits) do
    case Map.get(decimal_digits, <<codepoint::utf8>>) do
      {_latin, number_system} -> number_system
      nil -> first_digit_system(rest, decimal_digits)
    end
  end

  defp first_digit_system(<<_byte, rest::binary>>, decimal_digits) do
    first_digit_system(rest, decimal_digits)
  end

  defp symbols_for_system?(language_tag, number_system) do
    case Symbol.number_symbols_for(language_tag) do
      {:ok, symbols} -> Map.has_key?(symbols, number_system)
      {:error, _reason} -> false
    end
  end

  # The locale's own number system and, where it is not Latin and has
  # digits, the characters that mark text as written in it: its digits and
  # those of its separators the locale's Latin set does not also use. Found
  # once per locale. A `-u-nu-` extension names the system too and is no
  # part of the CLDR locale id, so it is part of the key: `und-u-nu-arab`
  # is not `und`.
  defp own_number_system(language_tag) do
    extension = Map.get(language_tag.locale, :nu)

    cached({:own_number_system, language_tag.matched_locale_id, extension}, fn ->
      case System.number_system_from_locale(language_tag) do
        {:ok, :latn} -> {:latn, nil}
        {:ok, system} -> {system, system_markers(language_tag, system)}
        _no_system -> {:latn, nil}
      end
    end)
  end

  defp system_markers(language_tag, system) do
    case System.number_system_digits(system) do
      {:ok, digits} -> String.graphemes(digits) ++ own_separators(language_tag, system)
      {:error, _not_numeric} -> nil
    end
  end

  # The separators of the locale's own system that its Latin set does not
  # use: ٫ and ٬ in `ar-EG` and `fa`, ٬ alone in `sd`, whose decimal is a
  # period. The characters themselves, not their lenient families, since ٫
  # folds onto "," and "1,234.56" is Latin text.
  defp own_separators(language_tag, system) do
    case Symbol.number_symbols_for(language_tag) do
      {:ok, symbols} -> separators_not_in(Map.get(symbols, system), Map.get(symbols, :latn))
      {:error, _reason} -> []
    end
  end

  defp separators_not_in(nil, _latin) do
    []
  end

  defp separators_not_in(own, latin) do
    latin_separators = separators_of(latin)

    own
    |> separators_of()
    |> Enum.reject(&(&1 == "" or &1 in latin_separators))
  end

  defp separators_of(nil) do
    []
  end

  defp separators_of(symbols) do
    [separator(symbols.decimal), separator(symbols.group)]
  end

  defp native_or_latin(system, markers, string) do
    if String.contains?(string, markers) do
      system
    else
      :latn
    end
  end

  # ── Data helpers ──────────────────────────────────────────────

  defp lenient_characters(set) do
    set
    |> String.replace(@compound_pattern, "")
    |> String.trim_leading("[")
    |> String.trim_trailing("]")
    |> String.replace("\\", "")
    |> String.graphemes()
    |> Enum.reject(&(String.trim(&1) == ""))
  end

  # A run is measured by its digit placeholders alone, in the positive
  # subpattern, so the percent sign, a space before it and a negative
  # subpattern are not counted: `de` "#,##0 %" groups in threes and `blo`
  # "%\u00A0#,#0;%\u00A0-#,#0" in twos.
  defp sizes_from_pattern(pattern) do
    runs =
      pattern
      |> String.split(";")
      |> hd()
      |> String.split(".")
      |> hd()
      |> String.split(",")

    case runs do
      [_ungrouped] ->
        @default_grouping_sizes

      runs ->
        primary = runs |> List.last() |> digit_placeholders()
        secondary = secondary_size(runs, primary)
        {primary, secondary}
    end
  end

  # With a single separator the leading run is the "#" wildcard rather than
  # a group, so the primary size repeats; a second separator is what
  # introduces a distinct secondary size, as in `en-IN`'s `#,##,##0`.
  defp secondary_size([_, _, _ | _] = runs, _primary) do
    runs
    |> Enum.at(-2)
    |> digit_placeholders()
  end

  defp secondary_size(_runs, primary) do
    primary
  end

  defp digit_placeholders(run) do
    run
    |> String.to_charlist()
    |> Enum.count(&(&1 in ~c"#0@"))
  end

  @compile {:inline, cached: 2}
  defp cached(key, build_fn) do
    pt_key = {__MODULE__, key}

    case :persistent_term.get(pt_key, :__not_loaded__) do
      :__not_loaded__ ->
        value = build_fn.()
        keep(pt_key, value)
        value

      value ->
        value
    end
  end

  # An error is worked out again rather than kept: it can answer a value the
  # caller made up, such as an unknown currency, and each such value would
  # otherwise add a key that is never removed.
  defp keep(_key, {:error, _reason}) do
    :ok
  end

  defp keep(_key, :error) do
    :ok
  end

  defp keep(key, value) do
    Localize.LiteralMemory.cache(key, value)
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = decimal_digits()
    :ok
  end
end
