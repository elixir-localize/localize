defmodule Localize.DateTime.Format do
  @moduledoc false

  # Provides access to CLDR date, time, and datetime format
  # patterns for a given locale and calendar type.
  #
  # All data is loaded at runtime via `Localize.Locale.get/2`.

  @default_calendar_type :gregorian
  @standard_formats [:short, :medium, :long, :full]

  # CLDR's `alt` attribute names two independent axes for date/time
  # patterns: `:variant` / `:standard` (locale-preferred vs ISO-style)
  # and `:unicode` / `:ascii` (NBSP and curly quotes vs ASCII-only).
  # `:prefer` accepts an atom or list of atoms naming the alts the
  # caller wants. The resolver picks the first match per axis,
  # falling back to these defaults when no preference applies.
  @default_prefer [:standard, :unicode]

  # # standard_formats/0
  #
  # Returns the list of standard format names.
  #
  # ### Returns
  #
  # * `[:short, :medium, :long, :full]`
  #
  @spec standard_formats() :: [:short | :medium | :long | :full, ...]
  def standard_formats do
    @standard_formats
  end

  # # date_formats/2
  #
  # Returns the standard date format skeletons for a locale.
  #
  # ### Arguments
  #
  # * `locale_id` is a locale identifier atom.
  #
  # * `calendar_type` is a CLDR calendar type atom.
  #
  # ### Returns
  #
  # * `{:ok, %{short: skeleton, medium: skeleton, ...}}`
  #
  # * `{:error, exception}`
  #
  @spec date_formats(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def date_formats(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :date_formats])
  end

  # # time_formats/2
  #
  # Returns the standard time format skeletons for a locale.
  #
  @spec time_formats(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def time_formats(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :time_formats])
  end

  # # date_format_patterns/2
  #
  # Returns the standard date format patterns for a locale, keyed by format
  # name. A standard format resolves here rather than through its skeleton,
  # because `available_formats` may hold the locale's own `availableFormats`
  # entry for that skeleton instead.
  #
  @spec date_format_patterns(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def date_format_patterns(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :date_format_patterns])
  end

  # # time_format_patterns/2
  #
  # Returns the standard time format patterns for a locale, keyed by format
  # name.
  #
  @spec time_format_patterns(Localize.locale(), atom()) ::
          {:ok, map()} | {:error, Exception.t()}
  def time_format_patterns(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :time_format_patterns])
  end

  # # standard_format_entries/2
  #
  # The standard date and time formats as `{skeleton, pattern}` pairs, for a
  # parser that tries every pattern the locale formats with. A standard
  # format whose skeleton also names an `availableFormats` entry is missing
  # from `available_formats/2`, so a parser takes these as well.
  #
  @spec standard_format_entries(atom() | Localize.LanguageTag.t(), atom()) :: [{atom(), term()}]
  def standard_format_entries(locale_id, calendar_type \\ @default_calendar_type) do
    Enum.flat_map([:date, :time], &standard_entries(&1, locale_id, calendar_type))
  end

  # The standard formats in the order of `standard_formats/0`, where the
  # order of the map they come from changes between VMs and a parser tries
  # them first.
  defp standard_entries(format_type, locale_id, calendar_type) do
    case skeletons_with_patterns(format_type, locale_id, calendar_type) do
      {:ok, skeletons, patterns} -> standard_pairs(skeletons, patterns)
      :none -> []
    end
  end

  defp skeletons_with_patterns(format_type, locale_id, calendar_type) do
    with {:ok, skeletons} <-
           formats_or_none(formats_for_type(format_type, locale_id, calendar_type)),
         {:ok, patterns} <-
           formats_or_none(patterns_for_type(format_type, locale_id, calendar_type)) do
      {:ok, skeletons, patterns}
    end
  end

  defp standard_pairs(skeletons, patterns) do
    for format <- @standard_formats,
        {:ok, skeleton} <- [Map.fetch(skeletons, format)],
        {:ok, pattern} <- [Map.fetch(patterns, format)] do
      {skeleton, pattern}
    end
  end

  # # date_time_formats/2
  #
  # Returns the datetime wrapper patterns for a locale.
  # These are patterns like `"{1}, {0}"` that combine
  # date and time parts.
  #
  @spec date_time_formats(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def date_time_formats(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :date_time_formats])
  end

  # # date_time_at_formats/2
  #
  # Returns the "at" joining patterns for a locale.
  #
  @spec date_time_at_formats(atom(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def date_time_at_formats(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :date_time_at_formats])
  end

  # # available_formats/2
  #
  # Returns the skeleton-to-pattern map for a locale.
  # Keys are format skeleton atoms (e.g., `:yMMMd`),
  # values are format pattern strings (e.g., `"MMM d, y"`).
  #
  @spec available_formats(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def available_formats(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :available_formats])
  end

  # # available_format_tokens/2
  #
  # The keys of `available_formats/2`, tokenized for skeleton matching, as
  # the data pipeline stored them (`Localize.Data.Locale`). Matching needs
  # the tokens and deriving them costs far more than this read, so they are
  # generated once with the locale data rather than at runtime.
  #
  @spec available_format_tokens(Localize.locale(), atom()) ::
          {:ok, list()} | {:error, Exception.t()}
  def available_format_tokens(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [
      :dates,
      :calendars,
      calendar_type,
      :available_format_tokens
    ])
  end

  # # append_items/2
  #
  # Returns the append-item templates for a locale.
  #
  # Each value is a pre-parsed substitution list where integers are the
  # `{0}`, `{1}` and `{2}` placeholders and strings are literals, so `en`'s
  # `:day` is `[0, " (", 2, ": ", 1, ")"]`.
  #
  @spec append_items(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def append_items(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :append_items])
  end

  # # field_display_name/2
  #
  # Returns the localized display name of a date field, which fills the
  # `{2}` placeholder in an append-item template.
  #
  @spec field_display_name(atom(), atom()) :: {:ok, String.t()} | :error
  def field_display_name(locale_id, field) do
    case Localize.Locale.get(locale_id, [:date_fields, field, :standard, :display_name]) do
      {:ok, name} when is_binary(name) -> {:ok, name}
      _no_display_name -> :error
    end
  end

  # # interval_formats/2
  #
  # Returns the interval format patterns for a locale.
  #
  @spec interval_formats(Localize.locale(), atom()) :: {:ok, map()} | {:error, Exception.t()}
  def interval_formats(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [:dates, :calendars, calendar_type, :interval_formats])
  end

  # # interval_format_tokens/2
  #
  # The keys of `interval_formats/2`, tokenized for skeleton matching, as the
  # data pipeline stored them. Its two non-skeleton siblings — the fallback
  # pattern and the range separators — are left out, as matching skips them.
  #
  @spec interval_format_tokens(Localize.locale(), atom()) ::
          {:ok, list()} | {:error, Exception.t()}
  def interval_format_tokens(locale_id, calendar_type \\ @default_calendar_type) do
    Localize.Locale.get(locale_id, [
      :dates,
      :calendars,
      calendar_type,
      :interval_format_tokens
    ])
  end

  # # interval_order/1
  #
  # The order a locale's interval patterns write their two values in, from
  # the fallback pattern among its `interval_formats/2`. TR35: "The fallback
  # pattern determines the default order of the interval pattern", "{1} -
  # {0}" meaning that "the first part of the interval patterns in current
  # locale are formatted with the end datetime". Only `kek`'s Gregorian
  # calendar is latest first in CLDR 49.
  #
  @spec interval_order(map()) :: :earliest_first | :latest_first
  def interval_order(%{interval_format_fallback: fallback}) when is_list(fallback) do
    later = Enum.find_index(fallback, &(&1 == 1))
    earlier = Enum.find_index(fallback, &(&1 == 0))

    if is_integer(later) and is_integer(earlier) and later < earlier do
      :latest_first
    else
      :earliest_first
    end
  end

  def interval_order(_formats) do
    :earliest_first
  end

  # # resolve_standard_format/3
  #
  # Resolves a standard format name to a pattern string.
  #
  # Standard formats (`:short`, `:medium`, `:long`, `:full`)
  # resolve to their own patterns. Any other atom is a
  # skeleton, looked up in available_formats.
  #
  # ### Arguments
  #
  # * `format_type` is `:date`, `:time`, or `:date_time`.
  #
  # * `format_name` is a standard format atom or skeleton atom.
  #
  # * `locale_id` is a locale identifier atom.
  #
  # * `calendar_type` is a CLDR calendar type atom.
  #
  # * `options` is a keyword list. `:prefer` controls
  #   unicode vs ascii preference for time formats.
  #
  # ### Returns
  #
  # * `{:ok, pattern_string}` or `{:error, exception}`.
  #
  @spec resolve_format(
          :date | :time | :date_time,
          atom() | String.t(),
          Localize.locale(),
          atom(),
          Keyword.t()
        ) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def resolve_format(
        format_type,
        format_name,
        locale_id,
        calendar_type \\ @default_calendar_type,
        options \\ []
      )

  def resolve_format(_format_type, format_string, _locale_id, _calendar_type, _options)
      when is_binary(format_string) do
    {:ok, format_string}
  end

  def resolve_format(format_type, format_name, locale_id, calendar_type, options)
      when is_atom(format_name) do
    with {:ok, formats_map} <- formats_for_type(format_type, locale_id, calendar_type),
         {:ok, available} <- available_formats(locale_id, calendar_type) do
      pattern =
        if format_name in @standard_formats do
          standard_pattern(
            format_type,
            format_name,
            formats_map,
            available,
            locale_id,
            calendar_type
          )
        else
          Map.get(available, format_name)
        end

      case pattern do
        nil ->
          {:error,
           Localize.DateTimeUnresolvedFormatError.exception(
             format: format_name,
             locale: locale_id
           )}

        %{} = variant_map ->
          variant_map
          |> resolve_variant(options)
          |> variant_pattern_result(format_name, locale_id)

        pattern when is_binary(pattern) ->
          {:ok, pattern}
      end
    end
  end

  def resolve_format(_format_type, format_name, _locale_id, _calendar_type, _options) do
    {:error, Localize.DateTimeFormatError.exception(format: format_name, reason: :invalid_format)}
  end

  defp variant_pattern_result(nil, format_name, locale_id) do
    {:error,
     Localize.DateTimeUnresolvedFormatError.exception(
       format: format_name,
       locale: locale_id
     )}
  end

  defp variant_pattern_result(pattern, _format_name, _locale_id) do
    {:ok, pattern}
  end

  @doc """
  Extracts the CLDR `number_system` overrides for a resolved
  `(format_type, format_name, locale, calendar)` tuple.

  Some CLDR date patterns carry per-field number-system overrides
  alongside the pattern string (e.g. Japanese imperial year via
  `jpanyear`, Hebrew dates via `hebr`). The variant map shape is
  `%{format: "<pattern>", number_system: %{"all" | "y" | "M" |
  "d" | ... => ns_atom}}`. This function returns just that
  per-field map — `%{}` when the format has no overrides or
  isn't a variant of that shape.

  ### Returns

  * A map `%{String.t() => atom()}` keyed by CLDR field symbol
    ("y", "M", "d", …) or `"all"` meaning every numeric field.

  ### Examples

      iex> Localize.DateTime.Format.number_system_overrides(:date, :medium, :"ja-JP", :japanese)
      %{"y" => :jpanyear}

      iex> Localize.DateTime.Format.number_system_overrides(:date, :medium, :en, :gregorian)
      %{}

  """
  @spec number_system_overrides(
          :date | :time | :date_time,
          atom() | String.t(),
          Localize.locale(),
          atom()
        ) :: %{String.t() => atom()}
  def number_system_overrides(format_type, format_name, locale, calendar_type)
      when is_atom(format_name) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> overrides_of(format_type, format_name, language_tag, calendar_type)
      {:error, _exception} -> %{}
    end
  end

  def number_system_overrides(_format_type, _format_name, _locale_id, _calendar_type) do
    %{}
  end

  defp overrides_of(format_type, format_name, language_tag, calendar_type) do
    case formats_with_available(format_type, language_tag, calendar_type) do
      {:ok, formats_map, available} ->
        format_type
        |> named_pattern(format_name, formats_map, available, language_tag, calendar_type)
        |> number_system_of()

      :none ->
        %{}
    end
  end

  defp formats_with_available(format_type, locale_id, calendar_type) do
    with {:ok, formats_map} <-
           formats_or_none(formats_for_type(format_type, locale_id, calendar_type)),
         {:ok, available} <- formats_or_none(available_formats(locale_id, calendar_type)) do
      {:ok, formats_map, available}
    end
  end

  defp named_pattern(format_type, format_name, formats_map, available, locale_id, calendar_type)
       when format_name in @standard_formats do
    standard_pattern(
      format_type,
      format_name,
      formats_map,
      available,
      locale_id,
      calendar_type
    )
  end

  defp named_pattern(_format_type, format_name, _formats_map, available, _locale_id, _calendar) do
    Map.get(available, format_name)
  end

  defp number_system_of(%{number_system: %{} = overrides}) do
    overrides
  end

  defp number_system_of(_no_number_system) do
    %{}
  end

  # # resolve_variant/2
  #
  # Picks one pattern from a CLDR `alt`-keyed variant map.
  #
  # CLDR puts several independent kinds of alternates under the
  # same `alt` attribute, so the data we receive can be keyed by:
  #
  #   * `:variant` / `:standard` — locale-preferred pattern vs
  #     ISO-style pattern (e.g. en-CA's `:yyMd` → `"d/M/yy"` vs
  #     `"y-MM-dd"`).
  #
  #   * `:unicode` / `:ascii` — patterns that use Unicode quote /
  #     space characters vs ASCII-only ones (mostly time formats).
  #
  #   * `:zero` / `:one` / `:two` / `:few` / `:many` / `:other` —
  #     plural-keyed patterns (e.g. `MMMMW` → "week W of MMMM").
  #     Without a numeric value at this stage we fall back to
  #     `:other`, which CLDR guarantees to be present.
  #
  # `options[:prefer]` is an atom or list of atoms naming the
  # alts the caller wants, in priority order — e.g.
  # `prefer: :ascii`, `prefer: [:variant, :ascii]`. For each axis
  # present in the variant map the first matching atom is used;
  # if no preference matches that axis, falls back to the
  # built-in default (`:standard` for variant axis, `:unicode` for
  # unicode/ascii axis, `:other` for plural axis).
  @doc false
  @spec resolve_variant(map() | binary() | term(), Keyword.t()) :: binary() | nil
  def resolve_variant(value, options \\ [])

  def resolve_variant(pattern, _options) when is_binary(pattern) do
    pattern
  end

  # The available-format and interval-format normalizers key this pair
  # `:default` rather than `:standard`. Left alone, the `:standard`
  # preference below finds nothing on the variant axis and falls through
  # to `:variant`, so the standard pattern could never be chosen.
  def resolve_variant(%{default: standard, variant: variant} = variant_map, options)
      when map_size(variant_map) == 2 do
    resolve_variant(%{standard: standard, variant: variant}, options)
  end

  def resolve_variant(%{} = variant_map, options) do
    prefer = options |> Keyword.get(:prefer, @default_prefer) |> List.wrap()

    cond do
      Map.has_key?(variant_map, :variant) or Map.has_key?(variant_map, :standard) ->
        pick(variant_map, prefer, [:standard, :variant])

      Map.has_key?(variant_map, :unicode) or Map.has_key?(variant_map, :ascii) ->
        pick(variant_map, prefer, [:unicode, :ascii])

      # CLDR `{format: "<pattern>", number_system: %{...}}`
      # shape — the pattern is the format string; the
      # `:number_system` companion tells the formatter which
      # digit set to render numeric fields with (e.g.
      # `jpanyear` for Japanese imperial year). We surface
      # the pattern here and rely on the formatter to read
      # the number_system separately when it needs to.
      Map.has_key?(variant_map, :format) ->
        Map.get(variant_map, :format)

      Map.has_key?(variant_map, :other) ->
        Map.get(variant_map, :other)

      true ->
        nil
    end
  end

  def resolve_variant(_other, _options) do
    nil
  end

  # Picks the first key from `prefer` that names a value in
  # `variant_map`; if none of the user's preferences apply to
  # this axis, walks the axis's `defaults` list to find a value.
  defp pick(variant_map, prefer, defaults) do
    Enum.find_value(prefer ++ defaults, fn key -> Map.get(variant_map, key) end)
  end

  # A standard format's own pattern. Where a calendar carries no patterns
  # map, the format resolves through its skeleton instead.
  defp standard_pattern(
         format_type,
         format_name,
         formats_map,
         available,
         locale_id,
         calendar_type
       ) do
    case patterns_for_type(format_type, locale_id, calendar_type) do
      {:ok, %{^format_name => pattern}} -> pattern
      _no_pattern_of_its_own -> Map.get(available, Map.get(formats_map, format_name))
    end
  end

  defp patterns_for_type(:date, locale_id, calendar_type) do
    date_format_patterns(locale_id, calendar_type)
  end

  defp patterns_for_type(:time, locale_id, calendar_type) do
    time_format_patterns(locale_id, calendar_type)
  end

  defp patterns_for_type(:date_time, _locale_id, _calendar_type) do
    :error
  end

  # Both lookups answer `:none` where the locale has no formats, so the
  # `with` expressions that read them need no `else`.
  defp formats_or_none({:ok, formats}) do
    {:ok, formats}
  end

  defp formats_or_none({:error, _no_formats}) do
    :none
  end

  defp formats_or_none(:error) do
    :none
  end

  defp formats_for_type(:date, locale_id, calendar_type) do
    date_formats(locale_id, calendar_type)
  end

  defp formats_for_type(:time, locale_id, calendar_type) do
    time_formats(locale_id, calendar_type)
  end

  defp formats_for_type(:date_time, locale_id, calendar_type) do
    date_time_formats(locale_id, calendar_type)
  end
end
