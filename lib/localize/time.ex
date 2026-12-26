defmodule Localize.Time do
  @moduledoc """
  Provides localized formatting of `Time` structs and time-like maps.

  Supports both full times (`%{hour: _, minute: _, second: _}`) and
  partial times (any map with one or more of `:hour`, `:minute`,
  `:second`). For a partial time a standard format, or no format, derives
  the skeleton from the fields present, with the hour in the locale's hour
  cycle; a skeleton or pattern that asks for a field the time does not
  have returns `Localize.DateTimeInvalidInputError`.

  Formats are defined in CLDR and described in
  [TR35](http://unicode.org/reports/tr35/tr35-dates.html).

  """

  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  @standard_formats [:short, :medium, :long, :full]
  @default_format :medium
  # Ordered by CLDR canonical skeleton order: hour, minute, second
  # A derived skeleton asks for the hour with TR35's `j`, the locale's
  # preferred hour symbol, so a partial time keeps the locale's hour cycle.
  @time_fields_ordered [{:hour, "j"}, {:minute, "m"}, {:second, "s"}]
  # Cycle-appropriate skeletons used when the locale carries a
  # `-u-hc-` override. Both 12-hour (`:hm` family) and 24-hour
  # (`:Hm` family) variants ship in every locale's
  # `available_formats`, with locale-correct AM/PM markers.
  @hc_override_skeletons %{
    {:short, :h12} => :hm,
    {:short, :h23} => :Hm,
    {:medium, :h12} => :hms,
    {:medium, :h23} => :Hms,
    {:long, :h12} => :hmsv,
    {:long, :h23} => :Hmsv,
    {:full, :h12} => :hmsv,
    {:full, :h23} => :Hmsv
  }

  @same_cycle_hour %{"K" => "h", "h" => "K", "H" => "k", "k" => "H"}

  # @time_field_names Enum.map(@time_fields_ordered, &elem(&1, 0))

  defguardp is_full_time(time)
            when is_map_key(time, :hour) and is_map_key(time, :minute) and
                   is_map_key(time, :second)

  defguardp has_time_field(time)
            when is_map_key(time, :hour) or is_map_key(time, :minute) or
                   is_map_key(time, :second)

  @doc """
  Formats a time according to a CLDR format pattern.

  ### Arguments

  * `time` is a `t:Time.t/0` or any map with one or more of
    `:hour`, `:minute`, `:second` keys.

  * `options` is a keyword list of options.

  ### Options

  * `:format` is a standard format name (`:short`, `:medium`,
    `:long`, `:full`), a format skeleton as an atom (`:hms`) or
    as text (`{:skeleton, "hms"}`), a
    `Localize.DateTime.SemanticSkeleton` or a format pattern
    string. The default is `:medium` for full times. For a
    partial time a standard format, or no format, derives its
    skeleton from the fields present, with the hour in the
    locale's hour cycle or its `-u-hc-` override. A value with no
    time zone, a `t:Time.t/0`, a `t:NaiveDateTime.t/0` or a map
    holding neither `:time_zone` nor `:utc_offset`, has nothing to
    write the zone field of `:long` and `:full` with, so those
    formats write their other fields as the locale writes them
    alone: `ja`'s full time is "10:30:00", where a time in Tokyo is
    "10時30分00秒 日本標準時".

  * `:locale` is a locale identifier. The default is `:en`.

  * `:number_system` is a CLDR numbering system name (for example, `:thai`). All numeric fields render in that system; a `-u-nu-` locale extension may be used instead. The default is the locale's number system.

  * `:numeric_date_separator` is a string replacing the locale's `numericDateSeparator` wherever it separates the fields of a numeric-month date, as TR35 allows an implementation to offer. `Localize.DateTime.numeric_separators/2` returns the locale's own. The default is the locale's separator.

  * `:numeric_time_separator` is a string replacing the locale's `numericTimeSeparator` wherever it separates time fields. The default is the locale's separator.

  * `:prefer` selects between CLDR `alt` variants. Accepts an
    atom or a list of atoms in priority order. Recognised values:
    `:unicode` / `:ascii` (NBSP and curly quotes vs ASCII) and
    `:standard` / `:variant` (a few locales publish two preferred
    forms). Examples: `prefer: :ascii`,
    `prefer: [:variant, :ascii]`. The default is
    `[:standard, :unicode]`.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the time cannot be formatted.

  ### Examples

      iex> Localize.Time.to_string(~T[14:30:00], locale: :en, prefer: :ascii)
      {:ok, "2:30:00 PM"}

      iex> Localize.Time.to_string(~T[14:30:00], format: :short, locale: :en, prefer: :ascii)
      {:ok, "2:30 PM"}

      iex> Localize.Time.to_string(%{hour: 14, minute: 30}, format: :hm, locale: :en, prefer: :ascii)
      {:ok, "2:30 PM"}

      iex> Localize.Time.to_string(%{hour: 14, minute: 30}, locale: :de)
      {:ok, "14:30"}

      iex> Localize.Time.to_string(~T[14:30:00], format: {:skeleton, "Hm"}, locale: :en)
      {:ok, "14:30"}

  """
  @spec to_string(map(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(time, options \\ []) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_date_time_options(options),
         :ok <- Localize.Calendar.validate_value(time),
         {:ok, pattern, locale_id, formatter_options} <- formatting_plan(time, options) do
      Localize.DateTime.Formatter.format(time, pattern, locale_id, formatter_options)
    end
  end

  # Resolves the format pattern, locale, and formatter options for a
  # time — the shared front half of `to_string/2` and `to_parts/2`.
  defp formatting_plan(%{hour: _, minute: _, second: _} = time, options)
       when is_keyword_list(options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    format = Keyword.get(options, :format, @default_format)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         hc_format = apply_hc_override(format, language_tag),
         hc_skeleton = apply_hc_to_skeleton(hc_format, language_tag),
         effective_format = strip_zone_for_time_struct(hc_skeleton, time, format, language_tag),
         {:ok, pattern} <- find_format(time, effective_format, language_tag, options) do
      formatter_options = options |> Map.new() |> Map.put_new(:locale, language_tag)
      {:ok, hour_cycle_pattern(pattern, format, language_tag), language_tag, formatter_options}
    end
  end

  # Partial time (has at least one time field but not all three).
  # Standard format atoms (`:short`/`:medium`/`:long`/`:full`) are
  # designed for full h/m/s times. For partial times we derive a
  # CLDR skeleton from the fields that are actually present
  # (`:h`, `:hm`, `:hms`, `:ms`, etc.) and resolve that instead.
  defp formatting_plan(time, options) when has_time_field(time) and is_keyword_list(options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    format = Keyword.get(options, :format)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         hc_format = apply_hc_to_skeleton(partial_format(format, time), language_tag),
         {:ok, pattern} <- find_format(time, hc_format, language_tag, options) do
      formatter_options = options |> Map.new() |> Map.put_new(:locale, language_tag)
      {:ok, hour_cycle_pattern(pattern, format, language_tag), language_tag, formatter_options}
    end
  end

  defp formatting_plan(_time, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp formatting_plan(_time, _options) do
    {:error, Localize.DateTimeInvalidInputError.exception(type: :time)}
  end

  # A standard format, or none, derives the skeleton from the fields
  # present; a pattern string, skeleton or semantic skeleton is used as
  # given. A `-u-hc-` override then applies to a skeleton either way.
  defp partial_format(format, time) when is_nil(format) or format in @standard_formats do
    derive_format_id(time)
  end

  defp partial_format(format, _time) do
    format
  end

  @doc """
  Same as `to_string/2` but raises on error.

  ### Arguments

  * `time` is a `t:Time.t/0` or any map with one or more of
    `:hour`, `:minute`, `:second` keys.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * The formatted time as a string.

  * Raises an exception if the time cannot be formatted.

  ### Example

      iex> Localize.Time.to_string!(~T[14:30:00], locale: :en, prefer: :ascii)
      "2:30:00 PM"

  """
  @spec to_string!(map(), Keyword.t()) :: String.t()
  def to_string!(time, options \\ []) do
    case to_string(time, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a time into typed parts, mirroring ECMA-402's `formatToParts`.

  The parts concatenate to exactly the string `to_string/2` produces with the same options. Each pattern field is tagged with its type: `:hour`, `:minute`, `:second`, `:fractional_second`, `:day_period`, `:time_zone_name`, and `:literal` for separators.

  ### Arguments

  * `time` is a `t:Time.t/0` or any map with time keys.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t()}` maps.

  * `{:error, exception}` if the time cannot be formatted.

  ### Example

      iex> Localize.Time.to_parts(~T[14:30:05], locale: :en, format: "HH:mm")
      {:ok,
       [
         %{type: :hour, value: "14"},
         %{type: :literal, value: ":"},
         %{type: :minute, value: "30"}
       ]}

  """
  @spec to_parts(map(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(time, options \\ []) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_date_time_options(options),
         :ok <- Localize.Calendar.validate_value(time),
         {:ok, pattern, locale_id, formatter_options} <- formatting_plan(time, options) do
      Localize.DateTime.Formatter.format_to_parts(time, pattern, locale_id, formatter_options)
    end
  end

  @doc """
  Same as `to_parts/2` but raises on error.

  ### Arguments

  * `time` is a `t:Time.t/0` or any map with time keys.

  * `options` is a keyword list of options. See `to_parts/2`.

  ### Returns

  * A list of `%{type: atom(), value: String.t()}` maps.

  ### Raises

  * Raises an exception if the time cannot be formatted.

  ### Example

      iex> Localize.Time.to_parts!(~T[14:30:05], locale: :en, format: "HH:mm") |> length()
      3

  """
  @spec to_parts!(map(), Keyword.t()) :: [%{type: atom(), value: String.t()}]
  def to_parts!(time, options \\ []) do
    case to_parts(time, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Returns the locale's preferred hour cycle.

  CLDR ships a per-territory (and per locale-territory) preference
  for how time-of-day is presented. The four cycles are:

  | Atom  | Range | Description                              |
  | :---- | :---- | :--------------------------------------- |
  | `:h11`| 0–11  | 12-hour clock, midnight is 0             |
  | `:h12`| 1–12  | 12-hour clock, midnight is 12            |
  | `:h23`| 0–23  | 24-hour clock, midnight is 0             |
  | `:h24`| 1–24  | 24-hour clock, midnight is 24            |

  A `-u-hc-` Unicode extension on the locale (e.g.
  `"fr-u-hc-h12"`) overrides the territory default. CLDR 49's
  technical-preview `c12` and `c24` ask for the locale's own 12-hour
  or 24-hour cycle, which TR35 resolves from the cycles the region
  allows: `c12` is `:h11` where `K` is allowed before `h`, as in
  Japan, and `:h12` otherwise.

  ### Arguments

  * `locale` is a locale name (atom or binary) or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, hour_cycle}` where `hour_cycle` is one of `:h11`,
    `:h12`, `:h23`, `:h24`.

  * `{:error, exception}` if the locale cannot be validated.

  ### Examples

      iex> Localize.Time.hour_format_from_locale(:ja)
      {:ok, :h23}

      iex> Localize.Time.hour_format_from_locale("en-AU")
      {:ok, :h12}

      iex> Localize.Time.hour_format_from_locale("fr-u-hc-h12")
      {:ok, :h12}

      iex> Localize.Time.hour_format_from_locale("ja-u-hc-c12")
      {:ok, :h11}

      iex> Localize.Time.hour_format_from_locale("en-US-u-hc-c24")
      {:ok, :h23}

  """
  @spec hour_format_from_locale(Localize.LanguageTag.t() | atom() | String.t()) ::
          {:ok, :h11 | :h12 | :h23 | :h24} | {:error, Exception.t()}
  def hour_format_from_locale(%Localize.LanguageTag{locale: %{hc: hc}} = language_tag)
      when not is_nil(hc) do
    {:ok, resolved_hour_cycle(language_tag)}
  end

  def hour_format_from_locale(%Localize.LanguageTag{} = language_tag) do
    prefs = Localize.DateTime.Format.Match.time_preferences_for(language_tag)
    {:ok, hour_cycle_from_symbol(prefs.preferred)}
  end

  def hour_format_from_locale(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      hour_format_from_locale(language_tag)
    end
  end

  @doc """
  Same as `hour_format_from_locale/1` but raises on error.

  ### Arguments

  * `locale` is a locale identifier or a `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `:h11`, `:h12`, `:h23` or `:h24`.

  Raises the exception `hour_format_from_locale/1` returns.

  ### Example

      iex> Localize.Time.hour_format_from_locale!(:ja)
      :h23

  """
  @spec hour_format_from_locale!(Localize.LanguageTag.t() | atom() | String.t()) ::
          :h11 | :h12 | :h23 | :h24
  def hour_format_from_locale!(locale) do
    case hour_format_from_locale(locale) do
      {:ok, cycle} -> cycle
      {:error, exception} -> raise exception
    end
  end

  @doc false
  # The hour cycle a `-u-hc-` keyword asks for. TR35 part 1 resolves the
  # technical-preview `c12` and `c24` from the allowed hour formats of the
  # locale's region: `c12` is h11 where `K` comes before `h`, and h12
  # otherwise; `c24` is h24 where `k` comes before `H`, and h23 otherwise.
  @spec resolved_hour_cycle(Localize.LanguageTag.t()) :: :h11 | :h12 | :h23 | :h24 | nil
  def resolved_hour_cycle(%Localize.LanguageTag{locale: %{hc: hc}})
      when hc in [:h11, :h12, :h23, :h24] do
    hc
  end

  def resolved_hour_cycle(%Localize.LanguageTag{locale: %{hc: :c12}} = language_tag) do
    allowed_cycle(language_tag, {"K", :h11}, {"h", :h12})
  end

  def resolved_hour_cycle(%Localize.LanguageTag{locale: %{hc: :c24}} = language_tag) do
    allowed_cycle(language_tag, {"k", :h24}, {"H", :h23})
  end

  def resolved_hour_cycle(_language_tag) do
    nil
  end

  defp allowed_cycle(language_tag, {symbol, cycle}, {other_symbol, other_cycle}) do
    %{allowed: allowed} = Localize.DateTime.Format.Match.time_preferences_for(language_tag)

    first =
      allowed
      |> Enum.map(&String.first/1)
      |> Enum.find(&(&1 in [symbol, other_symbol]))

    if first == symbol do
      cycle
    else
      other_cycle
    end
  end

  defp hour_cycle_from_symbol("h") do
    :h12
  end

  defp hour_cycle_from_symbol("K") do
    :h11
  end

  defp hour_cycle_from_symbol("H") do
    :h23
  end

  defp hour_cycle_from_symbol("k") do
    :h24
  end

  # ── Format resolution ──────────────────────────────────────

  # When the locale carries a `-u-hc-` Unicode-extension override
  # (e.g. `"fr-u-hc-h12"`), remap a standard format atom (`:short`,
  # `:medium`, `:long`, `:full`) to the cycle-appropriate skeleton
  # in the locale's `available_formats`. Every locale ships
  # `:hm`/`:hms`/`:hmsv` (12-hour, with AM/PM) and `:Hm`/`:Hms`/
  # `:Hmsv` (24-hour) variants, so the lookup always resolves to a
  # locale-correct pattern. `:long`/`:full` map to the `v`-zone
  # variant (CLDR doesn't ship the `zzzz` full-zone variant for the
  # converse cycle), so the override-driven `:full` loses the
  # full-name timezone presentation in exchange for the requested
  # hour cycle. Non-standard formats (skeletons, literal patterns)
  # are returned unchanged.
  defp apply_hc_override(format, language_tag) when format in @standard_formats do
    case hour_cycle_of(language_tag) do
      nil -> format
      hc when hc in [:h11, :h12] -> Map.fetch!(@hc_override_skeletons, {format, :h12})
      _hc -> Map.fetch!(@hc_override_skeletons, {format, :h23})
    end
  end

  defp apply_hc_override(format, _language_tag) do
    format
  end

  # Applies a locale's `-u-hc-` Unicode-extension override to a
  # user-supplied skeleton atom. TR35's hour cycle replaces the
  # locale's preferred cycle, which a skeleton asks for with `j` or
  # `J`, so only those take the override's symbol (`:h11` → `K`,
  # `:h12` → `h`, `:h23` → `H`, `:h24` → `k`). `C` asks for the first
  # of the locale's allowed hour formats instead (TR35: "the values in
  # `allowed` are traversed from first to last"), which the override
  # does not change. An explicit `h` or
  # `H` keeps the cycle it names, and `apply_hour_cycle/3` then gives
  # the matched pattern the override's symbol within that cycle.
  #
  # `J` under a 12-hour cycle stays in the skeleton, so the matcher
  # still drops its day period; `apply_hour_cycle/3` gives the pattern
  # the cycle's symbol afterwards.
  #
  # Standard format atoms have already been remapped by
  # `apply_hc_override/2` above, and binary patterns are treated as
  # the user's deliberate assertion (the spec is silent on those),
  # so this only fires for non-standard skeleton atoms.
  # A standard format is a sentinel, not a skeleton of fields: it carries no
  # hour symbol to substitute and is returned as it came, without being spelt
  # out as a string to look for one.
  defp apply_hc_to_skeleton(format, _language_tag) when format in @standard_formats do
    format
  end

  defp apply_hc_to_skeleton(format, language_tag) when is_atom(format) do
    case hour_cycle_of(language_tag) do
      nil -> format
      hc -> hour_cycle_skeleton_atom(format, hc)
    end
  end

  # A skeleton given as text takes the override as a skeleton atom does,
  # with no atom made.
  defp apply_hc_to_skeleton({:skeleton, skeleton}, language_tag) when is_binary(skeleton) do
    {:skeleton, hour_cycle_skeleton_half(skeleton, language_tag)}
  end

  defp apply_hc_to_skeleton(format, _language_tag) do
    format
  end

  defp hour_cycle_skeleton_atom(format, hc) do
    string = Atom.to_string(format)

    symbols =
      if hc in [:h23, :h24] do
        ["j", "J"]
      else
        ["j"]
      end

    if String.contains?(string, symbols) do
      preferred = preferred_symbol_for_cycle(hc)

      substituted =
        Localize.DateTime.Format.Match.apply_hc_substitution(string, preferred, symbols)

      # A rewrite of an atom the caller already holds, so it adds at most one
      # atom per skeleton and hour cycle.
      if substituted == string or substituted == "" do
        format
      else
        String.to_atom(substituted)
      end
    else
      format
    end
  end

  @doc false
  # The time half of a skeleton split in two is held as a string, which
  # `hour_cycle_skeleton/2` takes for a pattern; it takes a `-u-hc-`
  # override as a skeleton atom does there, with no atom made.
  @spec hour_cycle_skeleton_half(String.t(), Localize.LanguageTag.t() | atom() | String.t()) ::
          String.t()
  def hour_cycle_skeleton_half(skeleton, locale) when is_binary(skeleton) do
    case hour_cycle_of(locale) do
      nil ->
        skeleton

      hour_cycle ->
        symbols =
          if hour_cycle in [:h23, :h24] do
            ["j", "J"]
          else
            ["j"]
          end

        if String.contains?(skeleton, symbols) do
          Localize.DateTime.Format.Match.apply_hc_substitution(
            skeleton,
            preferred_symbol_for_cycle(hour_cycle),
            symbols
          )
        else
          skeleton
        end
    end
  end

  defp preferred_symbol_for_cycle(:h11) do
    "K"
  end

  defp preferred_symbol_for_cycle(:h12) do
    "h"
  end

  defp preferred_symbol_for_cycle(:h23) do
    "H"
  end

  defp preferred_symbol_for_cycle(:h24) do
    "k"
  end

  @doc false
  # TR35 part 1 gives each `-u-hc-` hour cycle its pattern symbol: h11 is K,
  # h12 h, h23 H and h24 k. A pattern resolved from a standard format or a
  # skeleton renders an hour of the same cycle with that symbol, as ICU's
  # pattern generator does: under `en-u-hc-h11` "h:mm a" is "K:mm a", while
  # "HH:mm" stays as it is. Quoted text is left alone, and a locale without
  # an `hc` keyword keeps the pattern.
  #
  # A `skeleton` that asks for the hour with `J` wants the cycle's hour with
  # no day period, so its pattern takes the cycle's symbol whichever cycle
  # it was written in: under `ja-u-hc-h11` "H:mm" is "K:mm".
  def apply_hour_cycle(pattern, locale, skeleton \\ nil)

  def apply_hour_cycle(pattern, locale, skeleton) when is_binary(pattern) do
    case hour_cycle_of(locale) do
      nil ->
        pattern

      hour_cycle ->
        replace_hour_symbol(pattern, preferred_symbol_for_cycle(hour_cycle), skeleton)
    end
  end

  def apply_hour_cycle(pattern, _locale, _skeleton) do
    pattern
  end

  defp hour_cycle_of(%Localize.LanguageTag{} = language_tag) do
    resolved_hour_cycle(language_tag)
  end

  defp hour_cycle_of(locale) when is_binary(locale) or (is_atom(locale) and not is_nil(locale)) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> hour_cycle_of(language_tag)
      {:error, _reason} -> nil
    end
  end

  defp hour_cycle_of(_locale) do
    nil
  end

  # Quoted text alternates with pattern text around each quote, so the
  # even-numbered pieces are pattern.
  defp replace_hour_symbol(pattern, preferred, skeleton) do
    replaced =
      if hour_without_day_period?(skeleton) do
        ["h", "H", "K", "k"]
      else
        [Map.fetch!(@same_cycle_hour, preferred)]
      end

    pattern
    |> String.split("'")
    |> Enum.with_index()
    |> Enum.map_join("'", fn
      {piece, index} when rem(index, 2) == 0 -> String.replace(piece, replaced, preferred)
      {piece, _index} -> piece
    end)
  end

  defp hour_without_day_period?(skeleton) when is_atom(skeleton) do
    skeleton |> Atom.to_string() |> String.contains?("J")
  end

  defp hour_without_day_period?(skeleton) when is_binary(skeleton) do
    String.contains?(skeleton, "J")
  end

  defp hour_without_day_period?(_skeleton) do
    false
  end

  # A literal pattern keeps the hour symbol it was written with.
  defp hour_cycle_pattern(pattern, format, _language_tag) when is_binary(format) do
    pattern
  end

  defp hour_cycle_pattern(pattern, {:skeleton, skeleton}, language_tag) do
    apply_hour_cycle(pattern, language_tag, skeleton)
  end

  defp hour_cycle_pattern(pattern, format, language_tag) do
    apply_hour_cycle(pattern, language_tag, format)
  end

  # A value with no time zone, as a `%Time{}` and a `%NaiveDateTime{}`
  # are by construction and a map is that holds neither `:time_zone` nor
  # `:utc_offset`, can render the zone field of a standard format's CLDR
  # pattern only as an empty string, which leaves the text around it
  # behind: `fa`'s "H:mm:ss (z)" would end "()". Sidestep the problem at
  # the source: take the fields the pattern writes, without its zone field
  # (`z`, `Z`, `O`, `v`, `V`, `x`, `X`), as a skeleton and resolve that to
  # a pattern. The downstream `resolve_skeleton/3` falls back to
  # `best_match/3` if the skeleton is not present directly in the
  # locale's `available_formats` (e.g. ko's `:ahms`), so this works for
  # every locale without per-locale special-casing.
  #
  # A standard format whose pattern has no zone field, as `:short` and
  # `:medium` are, is the locale's standard pattern as it stands. The
  # fields are the pattern's own and not CLDR's `datetimeSkeleton` for
  # it, which in some locales names another hour cycle than the pattern
  # (`cop`'s "h:mm a" beside `HHmm`) or resolves to another pattern
  # (`nds`'s "HH:mm" beside an `Hm` of "'Kl'. H.mm").
  #
  # Only fires when the user supplied a standard format atom (`:short`/
  # `:medium`/`:long`/`:full`): a value that holds a zone keeps the
  # format's zone field, and an explicit skeleton is the user's
  # deliberate choice, its zone field left empty.
  defp strip_zone_for_time_struct(format, time, original, locale_id)
       when original in @standard_formats and not is_map_key(time, :time_zone) and
              not is_map_key(time, :utc_offset) do
    do_strip_zone_chars(format, {locale_id, cldr_calendar_for(time)})
  end

  defp strip_zone_for_time_struct(format, _time, _original, _locale_id) do
    format
  end

  defp do_strip_zone_chars(format, {locale_id, calendar} = lookup)
       when format in @standard_formats do
    case generated_zoneless_format(format, lookup) do
      {:ok, zoneless} -> zoneless
      :none -> derived_zoneless_format(format, locale_id, calendar)
    end
  end

  defp do_strip_zone_chars(format, _lookup) when is_atom(format) do
    strip_zone_chars_from_atom(format, format)
  end

  defp do_strip_zone_chars(format, _lookup) do
    format
  end

  # The data pipeline stores each standard format's zoneless skeleton in the
  # calendar's `:time_format_zoneless`, from `zoneless_format/2`, since
  # deriving it scans the pattern with two regexes on every format. Locale
  # data generated before it was stored, and a read while a
  # `Localize.Locale.Transformer` is configured, derive it.
  defp generated_zoneless_format(format, {locale_id, calendar}) do
    if Localize.Locale.transformer?() do
      :none
    else
      case Localize.Locale.get(locale_id, [:dates, :calendars, calendar, :time_format_zoneless]) do
        {:ok, %{^format => zoneless}} -> {:ok, zoneless}
        _not_generated -> :none
      end
    end
  end

  defp derived_zoneless_format(format, locale_id, calendar) do
    case Localize.DateTime.Format.time_format_patterns(locale_id, calendar) do
      {:ok, %{} = patterns} -> zoneless_format(format, patterns)
      {:error, _no_time_patterns} -> format
    end
  end

  @doc false
  # The skeleton a time with no zone is formatted with for a standard
  # format: the format itself where the locale's pattern carries no zone
  # field, or carries nothing but zone fields, and else the skeleton of the
  # pattern's other fields. The data pipeline stores it for each standard
  # format of each calendar.
  @spec zoneless_format(atom(), map()) :: atom()
  def zoneless_format(format, patterns) do
    case Localize.DateTime.Format.resolve_variant(Map.get(patterns, format), []) do
      pattern when is_binary(pattern) -> zoneless_skeleton(format, pattern)
      _no_pattern -> format
    end
  end

  defp zoneless_skeleton(format, pattern) do
    case pattern |> pattern_fields() |> Enum.split_with(&zone_field?/1) do
      {[_zone | _], fields} when fields != [] -> skeleton_atom(fields)
      _no_zone_field -> format
    end
  end

  # A skeleton of a pattern the locale data holds, so it adds at most one
  # atom per pattern.
  defp skeleton_atom(fields) do
    fields
    |> Enum.sort_by(&skeleton_rank/1)
    |> Enum.join()
    |> String.to_atom()
  end

  # The fields a pattern writes, each a run of one letter outside its
  # quoted text.
  defp pattern_fields(pattern) do
    pattern
    |> then(&Regex.replace(~r/'[^']*'/, &1, ""))
    |> then(&Regex.scan(~r/([a-zA-Z])\1*/, &1))
    |> Enum.map(fn [field, _letter] -> field end)
  end

  defp zone_field?(field) do
    String.first(field) in ~w(z Z O v V x X)
  end

  # The order CLDR writes a skeleton's time fields in: the day period, the
  # hour, the minute, the second and its fractions.
  defp skeleton_rank(field) do
    case String.first(field) do
      letter when letter in ~w(a b B) -> 0
      letter when letter in ~w(h H K k) -> 1
      "m" -> 2
      "s" -> 3
      "S" -> 4
      _other -> 5
    end
  end

  # A rewrite of an atom the caller or the locale data already holds, so it
  # adds at most one atom per skeleton.
  defp strip_zone_chars_from_atom(skeleton, fallback) do
    string = Atom.to_string(skeleton)
    stripped = String.replace(string, ~r/[zZOvVxX]/, "")

    cond do
      stripped == "" -> fallback
      stripped == string -> skeleton
      true -> String.to_atom(stripped)
    end
  end

  @doc false
  # The pattern `format` resolves to for `time`, as `to_string/2` resolves
  # it, including a `-u-hc-` override and the fields of a standard format
  # without its zone for a value that has none. `Localize.DateTime` resolves
  # the `{0}` half of a date-time wrapper here, so a `%NaiveDateTime{}` is
  # written with the time `to_string/2` writes for it.
  def resolve_pattern(time, format, locale, options) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         hour_cycle_format =
           format
           |> apply_hc_override(language_tag)
           |> apply_hc_to_skeleton(language_tag),
         effective_format =
           strip_zone_for_time_struct(hour_cycle_format, time, format, language_tag),
         {:ok, pattern} <- find_format(time, effective_format, language_tag, options) do
      {:ok, hour_cycle_pattern(pattern, format, language_tag)}
    end
  end

  @doc false
  # The pattern `time` is written with at `format`, as `to_string/2` writes
  # it: a time without one of its fields has no standard pattern and takes
  # the format of the fields it holds, `%{hour: 10, minute: 0}` the
  # locale's hour and minute.
  def written_pattern(time, format, locale, options) do
    plan_options = options |> Keyword.put(:format, format) |> Keyword.put(:locale, locale)

    with {:ok, pattern, _locale_id, _formatter_options} <- formatting_plan(time, plan_options) do
      {:ok, pattern}
    end
  end

  @doc false
  # A skeleton with its hour symbols replaced to honour a `-u-hc-` override
  # in `locale`, or the skeleton unchanged when there is none.
  def hour_cycle_skeleton(skeleton, locale) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> apply_hc_to_skeleton(skeleton, language_tag)
      {:error, _reason} -> skeleton
    end
  end

  defp find_format(_time, format, _locale_id, _options) when is_binary(format) do
    {:ok, format}
  end

  # A semantic skeleton names the meaning wanted rather than the fields; it
  # resolves to a classical skeleton and takes the same path from there.
  defp find_format(time, %Localize.DateTime.SemanticSkeleton{} = semantic, locale_id, options) do
    calendar = cldr_calendar_for(time)

    with {:ok, skeleton} <-
           Localize.DateTime.SemanticSkeleton.classical_skeleton(
             semantic,
             locale_id,
             calendar,
             time
           ) do
      skeleton
      |> resolve_skeleton({locale_id, calendar}, options)
      |> apply_semantic_variations(semantic)
      |> Localize.DateTime.Formatter.explain_unresolved(time, skeleton)
    end
  end

  # A skeleton given as text is matched as a skeleton atom is, with no atom
  # made from it.
  defp find_format(time, {:skeleton, skeleton}, locale_id, options) do
    with {:ok, skeleton} <- Localize.DateTime.Format.Match.string_skeleton(skeleton) do
      skeleton
      |> resolve_skeleton({locale_id, cldr_calendar_for(time)}, options)
      |> Localize.DateTime.Formatter.explain_unresolved(time, skeleton)
    end
  end

  # A time takes the formats of its calendar, as a date does: CLDR gives
  # each calendar its own `availableFormats`.
  defp find_format(time, format, locale_id, options) when is_atom(format) do
    calendar = cldr_calendar_for(time)

    cond do
      format in @standard_formats and is_full_time(time) ->
        Localize.DateTime.Format.resolve_format(:time, format, locale_id, calendar, options)

      # A standard format names a format, not a skeleton. A time holding
      # fewer than the fields a standard pattern writes has no pattern of
      # that length, and matching the name as a skeleton only spells it out
      # as fields — "medium" as month, weekday, day — to fail at the end of
      # it. The caller takes the fields the value does hold from here
      # instead (`Localize.Interval.fields_held_skeleton/4`).
      format in @standard_formats ->
        {:error,
         Localize.DateTimeUnresolvedFormatError.exception(format: format, locale: locale_id)}

      true ->
        format
        |> resolve_skeleton({locale_id, calendar}, options)
        |> Localize.DateTime.Formatter.explain_unresolved(time, format)
    end
  end

  defp find_format(_time, format, _locale_id, _options) do
    {:error, Localize.DateTimeFormatError.exception(format: format, reason: :invalid_format)}
  end

  # TR35 substitutes an exact hour cycle's symbol after skeleton matching,
  # not before, and column alignment pads the matched pattern's fields, so
  # both sit on the resolved pattern rather than the skeleton.
  defp apply_semantic_variations({:ok, pattern}, semantic) when is_binary(pattern) do
    {:ok, Localize.DateTime.SemanticSkeleton.apply_pattern_variations(pattern, semantic)}
  end

  defp apply_semantic_variations(other, _semantic) do
    other
  end

  # Fractional seconds (S) never participate in skeleton matching
  # per TR35: the S field is stripped before resolution and appended
  # to the seconds field of the resolved pattern afterwards.
  defp resolve_skeleton(skeleton, {locale_id, _calendar} = lookup, options)
       when is_atom(skeleton) or is_binary(skeleton) do
    {skeleton, fraction_count} =
      Localize.DateTime.Format.Match.split_fractional_seconds(skeleton)

    with {:ok, pattern} <- do_resolve_skeleton(skeleton, lookup, options) do
      {:ok,
       Localize.DateTime.Format.Match.append_fractional_seconds(
         pattern,
         fraction_count,
         locale_id
       )}
    end
  end

  defp do_resolve_skeleton(skeleton, {locale_id, calendar} = lookup, options)
       when is_atom(skeleton) or is_binary(skeleton) do
    with {:ok, available} <-
           Localize.DateTime.Format.available_formats(locale_id, calendar) do
      case Map.get(available, skeleton) do
        nil ->
          resolve_skeleton_via_best_match(skeleton, lookup, options)

        %{} = variant_map ->
          variant_map
          |> Localize.DateTime.Format.resolve_variant(options)
          |> variant_pattern_result(skeleton, locale_id)

        pattern when is_binary(pattern) ->
          {:ok, pattern}
      end
    end
  end

  # Ask `best_match` for the nearest skeleton when the exact
  # skeleton is not in `available_formats`. A combined date+time
  # match is not applicable for time-only formatting.
  defp resolve_skeleton_via_best_match(skeleton, {locale_id, calendar} = lookup, options) do
    case Localize.DateTime.Format.Match.best_match(skeleton, locale_id, calendar) do
      {:ok, matched_id} when is_atom(matched_id) ->
        with {:ok, pattern} <- resolve_skeleton(matched_id, lookup, options) do
          # See the note in `Localize.Date`: TR35 adjusts the matched
          # format's field widths to those requested.
          {:ok, tokens} = Localize.DateTime.Format.Match.tokenize_skeleton(skeleton)
          Localize.DateTime.Format.Match.adjust_field_lengths(pattern, tokens, matched_id)
        end

      {:ok, {_date_id, _time_id}} ->
        {:error,
         Localize.DateTimeUnresolvedFormatError.exception(
           format: skeleton,
           locale: locale_id
         )}

      {:error, _} = error ->
        # See `Localize.Date`: fall back to TR35's append-item path before
        # reporting the skeleton unresolvable.
        case Localize.DateTime.Format.AppendItems.augment(
               skeleton,
               locale_id,
               calendar,
               options
             ) do
          {:ok, pattern} -> {:ok, pattern}
          _unresolvable -> error
        end
    end
  end

  defp variant_pattern_result(nil, skeleton, locale_id) do
    {:error,
     Localize.DateTimeUnresolvedFormatError.exception(
       format: skeleton,
       locale: locale_id
     )}
  end

  defp variant_pattern_result(pattern, _skeleton, _locale_id) do
    {:ok, pattern}
  end

  # The CLDR calendar whose data formats a value: its calendar's answer for
  # the value's date.
  defp cldr_calendar_for(value) when is_map(value) do
    Localize.Calendar.date_calendar_type(value)
  end

  defp cldr_calendar_for(_value) do
    :gregorian
  end

  @doc false
  # The skeleton is built from three fixed symbols, so at most seven atoms
  # can result, whatever the value holds.
  def derive_format_id(time) do
    @time_fields_ordered
    |> Enum.filter(fn {field, _symbol} -> Map.has_key?(time, field) end)
    |> Enum.map_join(fn {_field, symbol} -> symbol end)
    |> String.to_atom()
  end

  @doc """
  Parses a localized time string.

  Accepts any shape the locale accepts, including the locale's CLDR short,
  medium, long and full patterns and ISO 8601.

  ISO 8601 is read in every locale: a time between colons, with its
  seconds or without them (`"14:30:45"`, `"14:30"`), and, after its time
  designator `T`, a time without its minutes or without its separators
  (`"T14"`, `"T1430"`, `"T143045"`). Digits alone are not read as ISO 8601
  without the `T`: an hour by itself is the locale's to read, and
  `"1430"` is no time. A fraction is the second's alone.

  An hour written with a word is read with or without its minutes, and the
  word in any case: `de`'s "18 Uhr", "18 Uhr 30" and "18:30 Uhr", `ja`'s
  "18時30分" and "18時半", and `"18h30"` in a locale that writes the hour's
  unit as "h", as `fr`, `es`, `it` and `pt` do.

  ### Arguments

  * `string` is a string in any shape the locale accepts, including the
    locale's CLDR short, medium, long and full patterns and ISO 8601.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale returned by
    `Localize.get_locale/0`.

  * `:calendar` is the calendar module the time is written for, whose time
    formats are read before the Gregorian calendar's. The default is
    `Calendar.ISO`. Anything that is not a calendar module, a CLDR
    calendar type included, is a `t:Localize.UnknownCalendarError.t/0`.

  * `:format` is the format the text was written with, as `to_string/2` takes it: a standard format (`:short`, `:medium`, `:long` or `:full`), a skeleton as an atom such as `:Hm` or as text, `{:skeleton, "Hm"}`, a `Localize.DateTime.SemanticSkeleton` or a pattern string such as `"HH'h'mm"`. The text is read with that format and no other, ISO 8601 included. A `:long` or a `:full` format reads a time with its zone and, as it is written for a value that has none, without it, and a semantic skeleton whose minutes are optional reads a time on the hour written without them. The default is `nil`: the text is read as ISO 8601 or in whichever of the locale's formats reads it first.

  * `:as` is `:struct` or `:map`. `:map` returns only the fields the input
    actually carried, rather than completing them; a minute or second no
    time has is an error in both forms. A fixed offset
    (`GMT+5`) adds the `t:DateTime.t/0` zone fields (`:time_zone`,
    `:utc_offset`, `:std_offset` and `:zone_abbr`); a named zone, whose
    offset depends on a date, stays in `:time_zone` as written. The default
    is `:struct`.

  ### Returns

  * `{:ok, value}` where `value` is a `t:Time.t/0`, or a map of the fields the
    input carried when `:as` is `:map`, or

  * `{:error, exception}` if the string does not parse, a
    `Localize.DateTimeFormatError` or a
    `Localize.DateTimeUnresolvedFormatError` if `:format` is no format of
    a time, or a `t:Localize.InvalidValueError.t/0` if `string` is not a
    string or an option is malformed.

  ### Examples

      iex> Localize.Time.parse("14:30", locale: :de)
      {:ok, ~T[14:30:00]}

      iex> Localize.Time.parse("2:30 PM", locale: :en)
      {:ok, ~T[14:30:00]}

      iex> Localize.Time.parse("T1430", locale: :fi)
      {:ok, ~T[14:30:00]}

      iex> Localize.Time.parse("14 Uhr 30", locale: :de)
      {:ok, ~T[14:30:00]}

      iex> Localize.Time.parse("14h30", locale: :en, format: "HH'h'mm")
      {:ok, ~T[14:30:00]}

  """
  @spec parse(String.t(), Keyword.t()) :: {:ok, Time.t() | map()} | {:error, Exception.t()}
  def parse(string, options \\ []) do
    with {:ok, string, options} <- Localize.DateTime.ParseOptions.prepare(string, options) do
      Localize.Time.Parser.parse(string, options)
    end
  end

  @doc """
  Parses a time written with a `Calendar.strftime/3` format.

  The format is translated into the pattern the locale is read with by
  `Localize.DateTime.Strptime.pattern/2`, and the text read with it by
  `parse/2`, so a time `Calendar.strftime/3` writes with
  `Localize.Calendar.strftime_options!/1` reads back in the same locale,
  as does text from C, Python or Ruby. The [strptime guide](strptime.html)
  lists the directives and where the reading differs from C's
  `strptime(3)`.

  ### Arguments

  * `string` is the text to parse.

  * `format` is a `Calendar.strftime/3` format string, such as
    `"%I:%M %p"`.

  * `options` is a keyword list of options.

  ### Options

  * `:preferred_datetime`, `:preferred_date` and `:preferred_time` are
    the formats `%c`, `%x` and `%X` stand for, as `Calendar.strftime/3`
    takes them.

  * Every option of `parse/2` but `:format`: `:locale`, `:calendar`,
    and `:as`.

  ### Returns

  * `{:ok, time}`, as `parse/2` returns it, or

  * `{:error, exception}`, a `t:Localize.DateTimeFormatError.t/0` where
    the format has a directive Localize does not read, a
    `t:Localize.InvalidValueError.t/0` where the format is not a UTF-8
    string or the options are not a keyword list, or the error
    `parse/2` returns where the text does not parse.

  ### Examples

      iex> Localize.Time.strptime("7:05 PM", "%I:%M %p", locale: :en)
      {:ok, ~T[19:05:00]}

      iex> Localize.Time.strptime("07:05:09.250000", "%H:%M:%S.%f", locale: :en)
      {:ok, ~T[07:05:09.250000]}

      iex> Localize.Time.strptime("14h30", "%Hh%M", locale: :fr)
      {:ok, ~T[14:30:00]}

  """
  @spec strptime(String.t(), String.t(), Keyword.t()) :: {:ok, Time.t()} | {:error, Exception.t()}
  def strptime(string, format, options \\ []) do
    with {:ok, pattern} <- Localize.DateTime.Strptime.pattern(format, options),
         {:ok, parse_options} <- Localize.DateTime.Strptime.parse_options(options, pattern) do
      parse(string, parse_options)
    end
  end
end
