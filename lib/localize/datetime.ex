defmodule Localize.DateTime do
  @moduledoc """
  Provides localized formatting of `DateTime`, `NaiveDateTime`,
  and datetime-like maps.

  The primary function is `to_string/2` which accepts a datetime
  value and an options keyword list. Format patterns are defined
  in CLDR and described in
  [TR35](http://unicode.org/reports/tr35/tr35-dates.html).

  > #### Ordinal days are a technical preview {: .warning}
  >
  > The `ddd` field formats the day as a date ordinal ("Jul 6th"). TR35
  > designates the section a technical preview, so both the output and the
  > surface may change. `Localize.Date` documents the detail.

  ## Predefined formats

  * `:short` — abbreviated date and time (e.g., "1/2/25, 3:04 PM").

  * `:medium` — standard date and time (default).

  * `:long` — includes time zone name.

  * `:full` — verbose day-of-week, date, and time zone.

  Custom CLDR skeleton strings and raw format patterns are also
  supported via the `:format` option.

  """

  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  @default_format :medium
  @standard_formats [:short, :medium, :long, :full]

  # The fields that decide how a map is routed, and the keys the time half
  # of a partial value keeps.
  @value_date_fields [:year, :month, :day, :day_of_week]
  @value_time_fields [:hour, :minute, :second]
  @partial_time_keys [
    :hour,
    :minute,
    :second,
    :microsecond,
    :time_zone,
    :zone_abbr,
    :utc_offset,
    :std_offset
  ]

  @weekday_symbols ~w(E c e)

  @doc """
  Formats a datetime according to a CLDR format pattern.

  ### Arguments

  * `datetime` is a `t:DateTime.t/0`, `t:NaiveDateTime.t/0`,
    or any map with date or time keys. A map holding only some of
    the date and time fields formats its date half and its time
    half separately and joins them; one holding only date keys or
    only time keys is formatted as `Localize.Date` or
    `Localize.Time` would format it.

  * `options` is a keyword list of options.

  ### Options

  * `:format` is a standard format name (`:short`, `:medium`,
    `:long`, `:full`), a format skeleton as an atom (`:yMMMd`) or
    as text (`{:skeleton, "yMMMd"}`), a
    `Localize.DateTime.SemanticSkeleton` or a format pattern
    string. The default is `:medium`. A standard format sets the
    width of the date and the time together; `:date_format` and
    `:time_format` override each axis separately.
    A value with no time zone, a `t:NaiveDateTime.t/0` or a map
    holding neither `:time_zone` nor `:utc_offset`, is written at
    `:long` and `:full` with the time `Localize.Time.to_string/2`
    writes for it, the format's fields without its zone.

  * `:date_format` and `:time_format` are standard format names,
    skeletons (an atom, or text as `{:skeleton, "yMMMd"}`) or
    semantic skeletons that set the date half
    and the time half independently, each defaulting to `:format`. Use them for
    the common "full date, short time" pairing:
    `date_format: :full, time_format: :short` renders
    "Wednesday, April 8, 2026, 12:00 PM". When `:date_format`
    is given it also selects the wrapper width.

  * `:style` selects the CLDR pattern that joins the date and
    the time. `:at` (the default) uses the locale's "at time"
    wrapper ("April 8, 2026 at 12:00:00 PM", de "8. April 2026 um
    12:00:00"); `:default` uses the standard wrapper ("April 8,
    2026, 12:00:00 PM").

    TR35 makes the "at time" wrapper the default for a single date
    combined with a single time — an *event* time — and asks that an
    API also offer the standard wrapper for a *current* time, which
    is what `:default` is. CLDR defines the "at time" wrapper only
    for `:full` and `:long`, so both styles agree at `:medium` and
    `:short`.

  * `:locale` is a locale identifier. The default is `:en`.

  * `:number_system` is a CLDR numbering system name (for example, `:thai`). All numeric fields render in that system; a `-u-nu-` locale extension may be used instead. The default is the locale's number system.

  * `:numeric_date_separator` is a string replacing the locale's `numericDateSeparator` wherever it separates the fields of a numeric-month date, as TR35 allows an implementation to offer. `Localize.DateTime.numeric_separators/2` returns the locale's own. The default is the locale's separator.

  * `:numeric_time_separator` is a string replacing the locale's `numericTimeSeparator` wherever it separates time fields. The default is the locale's separator.

  * `:prefer` selects between CLDR `alt` variants. Accepts an
    atom or a list of atoms in priority order. Recognised values:
    `:standard` / `:variant` (locales like en-CA publish both an
    ISO pattern `"y-MM-dd"` and a locale-variant `"d/M/yy"`),
    and `:unicode` / `:ascii` (mostly time formats — NBSP and
    curly quotes vs ASCII-only). Examples: `prefer: :variant`,
    `prefer: [:variant, :ascii]`. The default is
    `[:standard, :unicode]`.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the datetime cannot be formatted.

  ### Examples

      iex> Localize.DateTime.to_string(~N[2017-07-10 14:30:00], locale: :en, prefer: :ascii)
      {:ok, "Jul 10, 2017, 2:30:00 PM"}

      iex> Localize.DateTime.to_string(~N[2017-07-10 14:30:00], format: :short, locale: :en, prefer: :ascii)
      {:ok, "7/10/17, 2:30 PM"}

      iex> Localize.DateTime.to_string(%{year: 2026, month: 6, day: 15, hour: 14}, locale: :en, prefer: :ascii)
      {:ok, "Jun 15, 2026, 2 PM"}

      iex> Localize.DateTime.to_string(~N[2017-07-10 14:30:00], format: {:skeleton, "yMMMdHm"}, locale: :en)
      {:ok, "Jul 10, 2017, 14:30"}

  """
  @spec to_string(map(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(datetime, options \\ []) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_date_time_options(options) do
      do_format(datetime, options, :string)
    end
  end

  # Every map takes one of four routes, chosen by the fields it holds. The
  # `output` mode (:string | :parts) selects the formatter entry point at
  # each terminal, so `to_string/2` and `to_parts/2` share every
  # resolution path.
  defp do_format(datetime, options, output) when is_map(datetime) and is_keyword_list(options) do
    with :ok <- Localize.Calendar.validate_value(datetime),
         {:ok, datetime} <- convert_to_locale_calendar(datetime, options) do
      case value_shape(datetime) do
        :complete -> format_datetime(datetime, options, output, :complete)
        :partial -> format_datetime(datetime, options, output, :partial)
        :date -> delegate_format(Localize.Date, datetime, options, output)
        :time -> delegate_format(Localize.Time, datetime, options, output)
        :none -> {:error, Localize.DateTimeInvalidInputError.exception(type: :datetime)}
      end
    end
  end

  defp do_format(_datetime, options, _output) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp do_format(_invalid, _options, _output) do
    {:error, Localize.DateTimeInvalidInputError.exception(type: :datetime)}
  end

  # The locale's `-u-ca-` names the calendar its dates are written in, so a
  # value is converted into it before a format is resolved for it.
  defp convert_to_locale_calendar(value, options) when is_keyword_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    Localize.Calendar.convert_to_locale_calendar(value, locale)
  end

  defp convert_to_locale_calendar(value, _options) do
    {:ok, value}
  end

  # A complete value holds every date and time field. A partial one holds
  # some of each, and neither half's fields may be dropped. The rest hold
  # fields of only one kind.
  defp value_shape(%{year: _, month: _, day: _, hour: _, minute: _, second: _}) do
    :complete
  end

  defp value_shape(value) do
    has_date_field = Enum.any?(@value_date_fields, &Map.has_key?(value, &1))
    has_time_field = Enum.any?(@value_time_fields, &Map.has_key?(value, &1))

    cond do
      has_date_field and has_time_field -> :partial
      has_date_field -> :date
      has_time_field -> :time
      true -> :none
    end
  end

  defp delegate_format(module, value, options, :string) do
    module.to_string(value, options)
  end

  defp delegate_format(module, value, options, :parts) do
    module.to_parts(value, options)
  end

  defp format_datetime(datetime, options, output, shape) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, @default_format)
    style = Keyword.get(options, :style, :at)
    options = Keyword.put_new(options, :locale, locale)

    # Validate once and thread the tag: the date half, the time half and the
    # wrapper each read locale data, and a tag spares every one of those
    # reads the locale resolution an id pays for.
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      cond do
        # Explicit pattern string — format directly
        is_binary(format) ->
          invoke_formatter(output, datetime, format, language_tag, Map.new(options))

        # Semantic skeleton — resolve to a classical skeleton, then take the
        # skeleton path from there.
        match?(%Localize.DateTime.SemanticSkeleton{}, format) ->
          format_with_semantic_skeleton(datetime, options, language_tag, format, output, shape)

        # Standard or separate date and time formats on a partial value —
        # each half derives its own skeleton, then the wrapper joins them.
        shape == :partial and wrapped_format?(format, options) ->
          format_partial_datetime(datetime, options, language_tag, style, output)

        # Standard format with separate date/time formats — use wrapper
        wrapped_format?(format, options) ->
          format_with_wrapper(datetime, options, language_tag, format, style, output)

        # Skeleton atom — resolve to a pattern from available_formats
        is_atom(format) ->
          format_with_skeleton(datetime, options, language_tag, format, output)

        # Skeleton given as text — matched as a skeleton atom is, with no
        # atom made from it.
        match?({:skeleton, _text}, format) ->
          format_with_string_skeleton(datetime, options, language_tag, format, output)

        true ->
          {:error,
           Localize.DateTimeFormatError.exception(format: format, reason: :invalid_format)}
      end
    end
  end

  defp wrapped_format?(format, options) do
    format in @standard_formats or
      (Keyword.has_key?(options, :date_format) and Keyword.has_key?(options, :time_format))
  end

  # Every formatting path ends here, however the pattern was resolved: a
  # single available format, the date and time halves joined through the
  # wrapper, append items, or a zone-only skeleton. A semantic skeleton's
  # pattern variations — an exact hour cycle and column alignment — are
  # applied at this one point so no path can skip them, as TR35 applies
  # them to the matched pattern, after skeleton matching. A wrapper's `{1}`
  # and `{0}` halves take theirs where `Localize.Date` and `Localize.Time`
  # resolve them.
  defp invoke_formatter(output, datetime, pattern, locale_id, options_map) do
    {semantic, options_map} = Map.pop(options_map, :semantic_skeleton)
    pattern = Localize.DateTime.SemanticSkeleton.apply_pattern_variations(pattern, semantic)
    run_formatter(output, datetime, pattern, locale_id, options_map)
  end

  defp run_formatter(:string, datetime, pattern, locale_id, options_map) do
    Localize.DateTime.Formatter.format(datetime, pattern, locale_id, options_map)
  end

  defp run_formatter(:parts, datetime, pattern, locale_id, options_map) do
    Localize.DateTime.Formatter.format_to_parts(datetime, pattern, locale_id, options_map)
  end

  @doc """
  Same as `to_string/2` but raises on error.

  ### Arguments

  * `datetime` is a `t:DateTime.t/0`, `t:NaiveDateTime.t/0`,
    or any map with date and time keys.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  * Raises an exception if the datetime cannot be formatted.

  ### Examples

      iex> Localize.DateTime.to_string!(~N[2017-07-10 14:30:00], locale: :en, prefer: :ascii)
      "Jul 10, 2017, 2:30:00 PM"

      iex> Localize.DateTime.to_string!(~N[2017-07-10 14:30:00], format: :short, locale: :en, prefer: :ascii)
      "7/10/17, 2:30 PM"

  """
  @spec to_string!(map(), Keyword.t()) :: String.t()
  def to_string!(datetime, options \\ []) do
    case to_string(datetime, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a datetime into typed parts, mirroring ECMA-402's `formatToParts`.

  The parts concatenate to exactly the string `to_string/2` produces with the same options. Each pattern field is tagged with its type (`:year`, `:month`, `:day`, `:weekday`, `:hour`, `:minute`, `:second`, `:day_period`, `:time_zone_name`, `:era`, `:fractional_second`, `:literal`, …). Standard formats, skeleton atoms, explicit pattern strings, and combined date+time wrappers all decompose.

  ### Arguments

  * `datetime` is a `t:DateTime.t/0`, `t:NaiveDateTime.t/0`, or any map with date and time keys.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t()}` maps.

  * `{:error, exception}` if the datetime cannot be formatted.

  ### Example

      iex> Localize.DateTime.to_parts(~N[2017-07-10 14:30:00], format: :hm, locale: :en, prefer: :ascii)
      {:ok,
       [
         %{type: :hour, value: "2"},
         %{type: :literal, value: ":"},
         %{type: :minute, value: "30"},
         %{type: :literal, value: " "},
         %{type: :day_period, value: "PM"}
       ]}

  """
  @spec to_parts(map(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(datetime, options \\ []) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_date_time_options(options) do
      do_format(datetime, options, :parts)
    end
  end

  @doc """
  Same as `to_parts/2` but raises on error.

  ### Arguments

  * `datetime` is a `t:DateTime.t/0`, `t:NaiveDateTime.t/0`, or any map with date and time keys.

  * `options` is a keyword list of options. See `to_parts/2`.

  ### Returns

  * A list of `%{type: atom(), value: String.t()}` maps.

  ### Raises

  * Raises an exception if the datetime cannot be formatted.

  ### Example

      iex> Localize.DateTime.to_parts!(~N[2017-07-10 14:30:00], format: :hm, locale: :en, prefer: :ascii) |> length()
      5

  """
  @spec to_parts!(map(), Keyword.t()) :: [%{type: atom(), value: String.t()}]
  def to_parts!(datetime, options \\ []) do
    case to_parts(datetime, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  # A partial value's date and time halves format independently through
  # `Localize.Date` and `Localize.Time`, which derive a skeleton from the
  # fields present, and join through the wrapper a complete value would
  # use, honouring `:style` the same way.
  defp format_partial_datetime(datetime, options, locale_id, style, output) do
    format = Keyword.get(options, :format, @default_format)
    date_format = Keyword.get(options, :date_format, format)
    time_format = Keyword.get(options, :time_format, format)

    wrapper_format =
      if Keyword.has_key?(options, :date_format) do
        date_format
      else
        format
      end

    date_only = Map.drop(datetime, @partial_time_keys)
    time_only = Map.take(datetime, [:calendar | @partial_time_keys])

    date_options = Keyword.put(options, :format, date_format)
    time_options = Keyword.put(options, :format, time_format)

    with {:ok, wrapper} <-
           resolve_wrapper(wrapper_format, locale_id, style, cldr_calendar_for(datetime)) do
      compose_partial(output, wrapper, date_only, time_only, date_options, time_options)
    end
  end

  # The wrapper is a pattern: `{1}` takes the date, `{0}` the time, and its
  # literal text may be quoted (`{1} 'at' {0}`), so it is tokenized rather
  # than substituted as plain text.
  defp compose_partial(output, wrapper, date_only, time_only, date_options, time_options) do
    with {:ok, tokens} <- tokenize_wrapper(wrapper),
         {:ok, date_value} <- format_half(output, Localize.Date, date_only, date_options),
         {:ok, time_value} <- format_half(output, Localize.Time, time_only, time_options) do
      pieces =
        Enum.map(tokens, fn
          {:date, _line, _count} -> date_value
          {:time, _line, _count} -> time_value
          {:literal, _line, text} -> literal_piece(output, text)
        end)

      {:ok, join_pieces(output, pieces)}
    end
  end

  defp tokenize_wrapper(wrapper) do
    case Localize.DateTime.Formatter.tokenize_cached(wrapper) do
      {:ok, tokens, _end_line} ->
        {:ok, tokens}

      _error ->
        {:error, Localize.DateTimeFormatError.exception(format: wrapper, reason: :tokenize_error)}
    end
  end

  defp format_half(:string, module, value, options) do
    module.to_string(value, options)
  end

  defp format_half(:parts, module, value, options) do
    module.to_parts(value, options)
  end

  defp literal_piece(:string, text) do
    text
  end

  defp literal_piece(:parts, text) do
    [%{type: :literal, value: text}]
  end

  defp join_pieces(:string, pieces) do
    IO.iodata_to_binary(pieces)
  end

  defp join_pieces(:parts, pieces) do
    Enum.concat(pieces)
  end

  defp format_with_wrapper(datetime, options, locale_id, format, style, output) do
    date_format = Keyword.get(options, :date_format, format)
    time_format = Keyword.get(options, :time_format, format)

    # The wrapper style should match the date format level
    # (e.g., full date + short time → use full wrapper)
    wrapper_format =
      if Keyword.has_key?(options, :date_format) do
        date_format
      else
        format
      end

    options_map =
      options
      |> Map.new()
      |> Map.put(:date_format, date_format)
      |> Map.put(:time_format, time_format)

    with {:ok, wrapper} <-
           resolve_wrapper(wrapper_format, locale_id, style, cldr_calendar_for(datetime)) do
      invoke_formatter(output, datetime, wrapper, locale_id, options_map)
    end
  end

  # A complete value whose semantic date resolves to one of the locale's
  # standard date formats formats with that format, joined to any time as a
  # standard date is, by the date-time pattern of its length. The time half
  # stays semantic, so its precision and hour cycle hold. The skeleton goes
  # with the options to `invoke_formatter/5`, which applies its pattern
  # variations to whichever pattern results.
  defp format_with_semantic_skeleton(
         datetime,
         options,
         locale_id,
         semantic_skeleton,
         output,
         shape
       ) do
    calendar = cldr_calendar_for(datetime)
    options = Keyword.put(options, :semantic_skeleton, semantic_skeleton)

    case Localize.DateTime.SemanticSkeleton.standard_date_format(
           semantic_skeleton,
           locale_id,
           calendar
         ) do
      # A date alone, which takes the numbering its format states as
      # `Localize.Date` writes it; a numbering the caller gives stands
      # before it.
      {:ok, date_format, nil} when shape == :complete ->
        with {:ok, pattern, numbers} <-
               Localize.Date.resolve_pattern_and_numbers(
                 datetime,
                 date_format,
                 locale_id,
                 options
               ) do
          options_map = with_date_numbers(Map.new(options), numbers)
          invoke_formatter(output, datetime, pattern, locale_id, options_map)
        end

      # The wrapper's `{1}` takes the date half as the semantic date it is,
      # which `Localize.Date` renders with this same standard format and its
      # pattern variations; the wrapper is the standard format's own.
      {:ok, date_format, %{fields: [:time | _zone] = time_fields} = time_skeleton}
      when shape == :complete ->
        date_skeleton = %{semantic_skeleton | fields: semantic_skeleton.fields -- time_fields}

        options_map =
          options
          |> Map.new()
          |> Map.put(:date_format, date_skeleton)
          |> Map.put(:time_format, time_skeleton)

        with {:ok, wrapper} <-
               resolve_wrapper(
                 date_format,
                 locale_id,
                 Keyword.get(options, :style, :at),
                 calendar
               ) do
          invoke_formatter(output, datetime, wrapper, locale_id, options_map)
        end

      _other ->
        format_with_classical_skeleton(datetime, options, locale_id, semantic_skeleton, output)
    end
  end

  # The numbering a date's format states, with the options the date is
  # written with; a numbering the caller gives stands before it.
  defp with_date_numbers(options_map, numbers) do
    Map.update(options_map, :number_system_overrides, numbers, fn
      given when is_map(given) -> Map.merge(numbers, given)
      given -> given
    end)
  end

  defp format_with_classical_skeleton(datetime, options, locale_id, semantic_skeleton, output) do
    case Localize.DateTime.SemanticSkeleton.classical_skeleton(
           semantic_skeleton,
           locale_id,
           cldr_calendar_for(datetime),
           datetime
         ) do
      {:ok, skeleton} -> format_with_skeleton(datetime, options, locale_id, skeleton, output)
      {:error, _} = error -> error
    end
  end

  # Fractional seconds (S) never participate in skeleton matching
  # per TR35: the S field is stripped before resolution and appended
  # to the seconds field of the resolved pattern afterwards. A `-u-hc-`
  # override first replaces the skeleton's hour symbols, as it does for
  # `Localize.Time`.
  defp format_with_skeleton(datetime, options, locale_id, skeleton, output) do
    {skeleton, fraction_count} =
      skeleton
      |> hour_cycle_skeleton(Keyword.get(options, :locale, locale_id))
      |> Localize.DateTime.Format.Match.split_fractional_seconds()

    with {:ok, available} <-
           Localize.DateTime.Format.available_formats(
             locale_id,
             Localize.Calendar.date_calendar_type(datetime)
           ) do
      # A skeleton naming only zone fields is its own pattern: there is one
      # field, so nothing to order, and `availableFormats` carries no
      # zone-only entry for the matcher to find.
      if Localize.DateTime.Format.Match.zone_only_skeleton?(skeleton) do
        skeleton
        |> Kernel.to_string()
        |> format_resolved_pattern(datetime, options, locale_id, skeleton, output)
      else
        format_from_available(
          datetime,
          options,
          locale_id,
          skeleton,
          available,
          fraction_count,
          output
        )
      end
    end
  end

  # A skeleton here is an atom, or text where it was given as text or no
  # atom of its name exists; `Localize.Time.hour_cycle_skeleton/2` takes
  # text for a pattern and leaves it alone.
  defp hour_cycle_skeleton(skeleton, locale) when is_binary(skeleton) do
    Localize.Time.hour_cycle_skeleton_half(skeleton, locale)
  end

  defp hour_cycle_skeleton(skeleton, locale) do
    Localize.Time.hour_cycle_skeleton(skeleton, locale)
  end

  defp format_with_string_skeleton(datetime, options, locale_id, {:skeleton, skeleton}, output) do
    with {:ok, skeleton} <- Localize.DateTime.Format.Match.string_skeleton(skeleton) do
      format_with_skeleton(datetime, options, locale_id, skeleton, output)
    end
  end

  defp format_from_available(
         datetime,
         options,
         locale_id,
         skeleton,
         available,
         fraction_count,
         output
       ) do
    case Map.get(available, skeleton) do
      nil ->
        # Try best-match algorithm for skeletons not found exactly
        format_with_best_match(
          datetime,
          options,
          locale_id,
          skeleton,
          available,
          fraction_count,
          output
        )

      %{} = variant_map ->
        variant_map
        |> Localize.DateTime.Format.resolve_variant(options)
        |> Localize.DateTime.Format.Match.append_fractional_seconds(fraction_count, locale_id)
        |> Localize.Time.apply_hour_cycle(Keyword.get(options, :locale, locale_id), skeleton)
        |> format_resolved_pattern(datetime, options, locale_id, skeleton, output)

      pattern when is_binary(pattern) ->
        pattern
        |> Localize.DateTime.Format.Match.append_fractional_seconds(fraction_count, locale_id)
        |> Localize.Time.apply_hour_cycle(Keyword.get(options, :locale, locale_id), skeleton)
        |> then(&invoke_formatter(output, datetime, &1, locale_id, Map.new(options)))
    end
  end

  defp format_with_best_match(
         datetime,
         options,
         locale_id,
         skeleton,
         available,
         fraction_count,
         output
       ) do
    case Localize.DateTime.Format.Match.best_match(
           skeleton,
           locale_id,
           Localize.Calendar.date_calendar_type(datetime)
         ) do
      {:ok, matched_skeleton} when is_atom(matched_skeleton) ->
        format_matched_skeleton(
          {matched_skeleton, Map.get(available, matched_skeleton)},
          datetime,
          options,
          locale_id,
          skeleton,
          fraction_count,
          output
        )

      {:ok, {date_skeleton, time_skeleton}} ->
        date_pattern =
          available
          |> Map.get(date_skeleton, "")
          |> Localize.DateTime.Format.resolve_variant(options)
          |> adjust_to_requested_widths(skeleton, date_skeleton)

        time_pattern =
          available
          |> Map.get(time_skeleton, "")
          |> Localize.DateTime.Format.resolve_variant(options)
          |> adjust_to_requested_widths(skeleton, time_skeleton)
          |> Localize.DateTime.Format.Match.append_fractional_seconds(fraction_count, locale_id)

        format_combined_patterns(
          date_pattern,
          time_pattern,
          datetime,
          options,
          locale_id,
          skeleton,
          output
        )

      _no_match ->
        format_via_append_items(
          datetime,
          options,
          locale_id,
          skeleton,
          fraction_count,
          output
        )
    end
  end

  # TR35's append-item path, taken when no available format carries every
  # requested field. A skeleton spanning both halves is split first so each
  # half resolves on its own and the two join through the locale's
  # date-time wrapper — otherwise `:yMMMdQhm` would append the hour and
  # minute as parenthesised items instead of formatting them as a time.
  defp format_via_append_items(datetime, options, locale_id, skeleton, fraction_count, output) do
    alias Localize.DateTime.Format.AppendItems

    case Localize.DateTime.Format.Match.separate_date_and_time(skeleton) do
      {date_skeleton, time_skeleton} ->
        {glue_kind(date_skeleton, time_skeleton), date_skeleton, time_skeleton, skeleton}
        |> format_halves(datetime, options, locale_id, fraction_count, output)

      nil ->
        case AppendItems.augment(
               skeleton,
               locale_id,
               Localize.Calendar.date_calendar_type(datetime),
               options
             ) do
          {:ok, pattern} ->
            pattern
            |> Localize.DateTime.Format.Match.append_fractional_seconds(
              fraction_count,
              locale_id
            )
            |> Localize.Time.apply_hour_cycle(Keyword.get(options, :locale, locale_id), skeleton)
            |> then(&invoke_formatter(output, datetime, &1, locale_id, Map.new(options)))

          _unresolvable ->
            unresolved_skeleton(skeleton, locale_id)
        end
    end
  end

  # Each half resolves on its own, then the two join through the glue TR35
  # step 3 picks.
  defp format_halves(
         {:wrapper, date_skeleton, time_skeleton, skeleton},
         datetime,
         options,
         locale_id,
         fraction_count,
         output
       ) do
    alias Localize.DateTime.Format.AppendItems
    alias Localize.DateTime.Format.Match

    calendar = Localize.Calendar.date_calendar_type(datetime)

    case resolved_halves(date_skeleton, time_skeleton, locale_id, calendar, options) do
      {:ok, date_pattern, time_pattern} ->
        time_pattern = Match.append_fractional_seconds(time_pattern, fraction_count, locale_id)

        format_combined_patterns(
          date_pattern,
          time_pattern,
          datetime,
          options,
          locale_id,
          skeleton,
          output
        )

      :none ->
        unresolved_skeleton(skeleton, locale_id)
    end
  end

  defp format_halves(glued, datetime, options, locale_id, _fraction_count, output) do
    format_glued(glued, datetime, options, locale_id, output)
  end

  # The patterns of a skeleton's date half and time half, where the locale
  # resolves both.
  defp resolved_halves(date_skeleton, time_skeleton, locale_id, calendar, options) do
    with {:ok, date_pattern} <- resolved_half(date_skeleton, locale_id, calendar, options),
         {:ok, time_pattern} <- resolved_half(time_skeleton, locale_id, calendar, options) do
      {:ok, date_pattern, time_pattern}
    end
  end

  defp resolved_half(skeleton, locale_id, calendar, options) do
    case Localize.DateTime.Format.AppendItems.resolve_pattern(
           skeleton,
           locale_id,
           calendar,
           options
         ) do
      {:ok, pattern} -> {:ok, pattern}
      _unresolvable -> :none
    end
  end

  # TR35 §Missing Skeleton Fields, step 3, in the order CLDR-19066 settled:
  # a time half that is only a zone glues through `Date-Timezone` first, and
  # only then does a date half that is only a weekday glue through
  # `Time-Day-Of-Week`. Anything else joins through the locale's date-time
  # wrapper. Without the first rule a date and a zone did not format at all,
  # since no `availableFormats` entry is a bare zone for the time half to
  # resolve to.
  defp glue_kind(date_skeleton, time_skeleton) do
    cond do
      Localize.DateTime.Format.Match.zone_only_skeleton?(time_skeleton) -> :date_timezone
      weekday_only?(date_skeleton) -> :time_day_of_week
      true -> :wrapper
    end
  end

  defp weekday_only?(skeleton) do
    skeleton
    |> Kernel.to_string()
    |> String.graphemes()
    |> Enum.all?(&(&1 in @weekday_symbols))
  end

  defp format_glued(
         {kind, date_skeleton, time_skeleton, skeleton},
         datetime,
         options,
         locale_id,
         output
       ) do
    alias Localize.DateTime.Format.AppendItems

    calendar = Localize.Calendar.date_calendar_type(datetime)

    case glued_pattern(kind, date_skeleton, time_skeleton, locale_id, calendar, options) do
      {:ok, pattern} -> invoke_formatter(output, datetime, pattern, locale_id, Map.new(options))
      :none -> unresolved_skeleton(skeleton, locale_id)
    end
  end

  defp glued_pattern(kind, date_skeleton, time_skeleton, locale_id, calendar, options) do
    with {:ok, zero, one} <-
           glue_parts(kind, date_skeleton, time_skeleton, {locale_id, calendar}, options) do
      glued(kind, zero, one, locale_id, calendar)
    end
  end

  defp glued(kind, zero, one, locale_id, calendar) do
    case Localize.DateTime.Format.AppendItems.glue(kind, zero, one, locale_id, calendar) do
      {:ok, pattern} -> {:ok, pattern}
      _unglued -> :none
    end
  end

  # A zone-only skeleton is its own pattern, as `format_with_skeleton/5`
  # already treats it; the date half resolves as any date does.
  defp glue_parts(:date_timezone, date_skeleton, time_skeleton, {locale_id, calendar}, options) do
    alias Localize.DateTime.Format.AppendItems

    with {:ok, date_pattern} <-
           AppendItems.resolve_pattern(date_skeleton, locale_id, calendar, options) do
      {:ok, date_pattern, Kernel.to_string(time_skeleton)}
    end
  end

  # A lone weekday resolves through the available formats where it can and
  # is otherwise its own single-field pattern. The time half takes a
  # `-u-hc-` override exactly as the wrapper path does.
  defp glue_parts(:time_day_of_week, date_skeleton, time_skeleton, {locale_id, calendar}, options) do
    alias Localize.DateTime.Format.AppendItems

    with {:ok, time_pattern} <-
           AppendItems.resolve_pattern(time_skeleton, locale_id, calendar, options) do
      time_pattern =
        Localize.Time.apply_hour_cycle(
          time_pattern,
          Keyword.get(options, :locale, locale_id),
          time_skeleton
        )

      weekday_pattern =
        case AppendItems.resolve_pattern(date_skeleton, locale_id, calendar, options) do
          {:ok, pattern} -> pattern
          _unresolved -> Kernel.to_string(date_skeleton)
        end

      {:ok, time_pattern, weekday_pattern}
    end
  end

  defp unresolved_skeleton(skeleton, locale_id) do
    {:error,
     Localize.DateTimeUnresolvedFormatError.exception(
       format: skeleton,
       locale: locale_id
     )}
  end

  defp format_matched_skeleton(
         {_matched_skeleton, nil},
         _datetime,
         _options,
         locale_id,
         skeleton,
         _fraction_count,
         _output
       ) do
    {:error,
     Localize.DateTimeUnresolvedFormatError.exception(
       format: skeleton,
       locale: locale_id
     )}
  end

  # The matched id travels with its pattern because TR35 rule 2 needs it: a
  # field whose width the id already asks for keeps the pattern's width, so
  # `fr` answers `:yyMd` from `yMd`'s "dd/MM/y" as "06/07/24", not "6/7/24".
  defp format_matched_skeleton(
         {matched_skeleton, matched_pattern},
         datetime,
         options,
         locale_id,
         skeleton,
         fraction_count,
         output
       ) do
    matched_pattern
    |> Localize.DateTime.Format.resolve_variant(options)
    |> adjust_to_requested_widths(skeleton, matched_skeleton)
    |> Localize.DateTime.Format.Match.append_fractional_seconds(fraction_count, locale_id)
    |> Localize.Time.apply_hour_cycle(Keyword.get(options, :locale, locale_id), skeleton)
    |> format_resolved_pattern(datetime, options, locale_id, skeleton, output)
  end

  # TR35 matches a skeleton to the closest available format and then adjusts
  # that format's field widths to the ones requested. `en` ships an `MMM`
  # format and no `MMMM`, so without this step asking for `:MMMM` matched
  # `MMM` and rendered "Jul" where the literal pattern renders "July".
  defp adjust_to_requested_widths(pattern, skeleton, matched_id) when is_binary(pattern) do
    {:ok, tokens} = Localize.DateTime.Format.Match.tokenize_skeleton(skeleton)

    {:ok, adjusted} =
      Localize.DateTime.Format.Match.adjust_field_lengths(pattern, tokens, matched_id)

    adjusted
  end

  defp adjust_to_requested_widths(pattern, _skeleton, _matched_id) do
    pattern
  end

  defp format_combined_patterns(
         date_pattern,
         time_pattern,
         datetime,
         options,
         locale_id,
         skeleton,
         output
       )
       when is_binary(date_pattern) and is_binary(time_pattern) do
    options_map =
      options
      |> Map.new()
      |> Map.put(:date_format, :medium)
      |> Map.put(:time_format, :medium)

    style = Keyword.get(options, :style, :at)

    with {:ok, wrapper} <-
           resolve_wrapper(skeleton, locale_id, style, cldr_calendar_for(datetime)) do
      time_pattern =
        Localize.Time.apply_hour_cycle(
          time_pattern,
          Keyword.get(options, :locale, locale_id),
          skeleton
        )

      combined = String.replace(wrapper, "{0}", time_pattern)
      combined = String.replace(combined, "{1}", date_pattern)
      invoke_formatter(output, datetime, combined, locale_id, options_map)
    end
  end

  defp format_combined_patterns(
         _date_pattern,
         _time_pattern,
         _datetime,
         _options,
         locale_id,
         skeleton,
         _output
       ) do
    {:error,
     Localize.DateTimeUnresolvedFormatError.exception(
       format: skeleton,
       locale: locale_id
     )}
  end

  defp format_resolved_pattern(nil, _datetime, _options, locale_id, skeleton, _output) do
    {:error,
     Localize.DateTimeUnresolvedFormatError.exception(
       format: skeleton,
       locale: locale_id
     )}
  end

  defp format_resolved_pattern(pattern, datetime, options, locale_id, _skeleton, output)
       when is_binary(pattern) do
    invoke_formatter(output, datetime, pattern, locale_id, Map.new(options))
  end

  @doc """
  Returns the numeric date and time separators a locale uses.

  These are CLDR 49's `numericDateSeparator` and `numericTimeSeparator`, which
  TR35 designates a technical preview — the data and the behaviour may change.
  TR35 offers them so an implementation can let a caller choose a
  separator — dates as "05/06/2006" or "05-06-2006", times as "23:59" or
  "23.59" — which `to_string/2` does through its `:numeric_date_separator`
  and `:numeric_time_separator` options. Read them to show a caller what
  the locale uses before they override it.

  ### Arguments

  * `locale` is any locale returned by `Localize.all_locale_ids/0` or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one implementing
    the Calendrical behaviour. The default is `Calendar.ISO`. Its CLDR
    calendar type selects the data.

  ### Returns

  * `{:ok, separators}` where `separators` is a map with the keys
    `:numeric_date_separator` and `:numeric_time_separator`.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is unknown, or the locale carries
    no separator data.

  ### Examples

      iex> Localize.DateTime.numeric_separators(:en)
      {:ok, %{numeric_date_separator: "/", numeric_time_separator: ":"}}

      iex> Localize.DateTime.numeric_separators(:fi)
      {:ok, %{numeric_date_separator: ".", numeric_time_separator: "."}}

  """
  @spec numeric_separators(Localize.locale(), module()) ::
          {:ok, map()} | {:error, Exception.t()}
  def numeric_separators(locale \\ Localize.get_locale(), calendar \\ Calendar.ISO)

  def numeric_separators(locale, calendar) when is_atom(calendar) do
    with :ok <- Localize.Calendar.validate_calendar(calendar),
         {:ok, language_tag} <- Localize.validate_locale(locale) do
      calendar_type = Localize.Calendar.cldr_calendar_type(calendar)

      Localize.Locale.get(
        language_tag,
        [:dates, :calendars, calendar_type, :date_time_formats, :numeric_separators]
      )
    end
  end

  def numeric_separators(_locale, calendar) do
    {:error, Localize.UnknownCalendarError.exception(calendar: calendar)}
  end

  @doc false
  # The pattern joining a date and a time for `date_format` in the locale and
  # CLDR calendar, as `to_string/2` chooses it for `style`.
  # `Localize.Interval` joins a date to a time range through it (TR35
  # §Interval Formats step 3).
  def date_time_wrapper(date_format, locale_id, style, calendar_type) do
    resolve_wrapper(date_format, locale_id, style, calendar_type)
  end

  # The date-time glue is the calendar's own: CLDR gives each calendar its
  # `dateTimeFormats`.
  defp resolve_wrapper(format, locale_id, style, calendar_type) do
    standard_format = wrapper_length(format)

    case style do
      :at ->
        # Use at-style format (e.g., "{1} 'at' {0}")
        case Localize.DateTime.Format.date_time_at_formats(locale_id, calendar_type) do
          {:ok, at_formats} ->
            pattern =
              get_in(at_formats, [:standard, standard_format]) ||
                fallback_wrapper(standard_format, locale_id, calendar_type)

            {:ok, pattern}

          _ ->
            {:ok, fallback_wrapper(standard_format, locale_id, calendar_type)}
        end

      _ ->
        # Use standard wrapper format (e.g., "{1}, {0}")
        {:ok, fallback_wrapper(standard_format, locale_id, calendar_type)}
    end
  end

  defp fallback_wrapper(standard_format, locale_id, calendar_type) do
    case Localize.DateTime.Format.date_time_formats(locale_id, calendar_type) do
      {:ok, dt_formats} -> Map.get(dt_formats, standard_format, "{1}, {0}")
      _ -> "{1}, {0}"
    end
  end

  # TR35 Missing Skeleton Fields, step 3: the date-time glue's length
  # follows the requested date fields — full for a wide month with a
  # weekday, long for a wide month, medium for an abbreviated month and
  # short otherwise. A standard format is its own length.
  defp wrapper_length(format) when format in @standard_formats do
    format
  end

  # The input skeleton symbols `j`, `J` and `C` ask for the locale's own hour
  # and are no pattern symbols, so the tokenizer rejects them — which sent
  # every such skeleton to the medium glue whatever its month. Only the date
  # fields decide the length, so any hour symbol will do in their place.
  defp wrapper_length(format) when is_atom(format) or is_binary(format) do
    fields = format |> Kernel.to_string() |> String.replace(["j", "J", "C"], "h")

    case Localize.DateTime.Formatter.tokenize_cached(fields) do
      {:ok, tokens, _end_line} -> length_for_date_fields(tokens)
      _error -> :medium
    end
  end

  defp wrapper_length({:skeleton, skeleton}) when is_binary(skeleton) do
    wrapper_length(skeleton)
  end

  defp wrapper_length(_format) do
    :medium
  end

  defp length_for_date_fields(tokens) do
    month_widths =
      for {field, _line, count} <- tokens, field in [:month, :standalone_month], do: count

    weekday? =
      Enum.any?(tokens, fn {field, _line, _count} ->
        field in [:day_name, :day_of_week, :standalone_day_of_week]
      end)

    cond do
      4 in month_widths and weekday? -> :full
      4 in month_widths -> :long
      3 in month_widths -> :medium
      true -> :short
    end
  end

  @doc """
  Parses a localized date and time string.

  Accepts any shape the locale accepts, including the locale's CLDR short,
  medium, long and full patterns and ISO 8601.

  ISO 8601 is read in every form it joins a date to a time with a `T`:
  the date as a calendar date, a day of the year (`"2026-167"`) or a week
  date (`"2026-W25-2"`), the time with its seconds, or its minutes and
  seconds, left out (`"2026-06-16T10:30"`), and either without its
  separators (`"20260616T103000"`). A fraction is the second's alone: a
  fraction of a minute or of an hour is not read.

  An input carrying a fixed UTC offset resolves to a `t:DateTime.t/0`,
  whether written as an ISO 8601 offset (`+05:30`, `Z`) or in the
  locale's GMT format (`GMT+10:30`, `UTC-5`). Its time zone is the offset
  itself, `"+05:30"`, as ECMA-262 Temporal and RFC 9557 name the zone of
  a fixed offset, and `"Etc/UTC"` for no offset at all; see
  `Localize.TimeZoneDatabase` for the functions of `DateTime` that look
  such a zone up. A named zone (`PST`,
  `Asia/Tokyo`) carries no offset of its own and needs a time-zone
  database, which the companion
  [calendrical](https://hex.pm/packages/calendrical) package supplies;
  without it the zone is dropped and the result is a
  `t:NaiveDateTime.t/0`.

  ### Arguments

  * `string` is a string in any shape the locale accepts, including the
    locale's CLDR short, medium, long and full patterns and ISO 8601.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is the locale returned by
    `Localize.get_locale/0`.

  * `:calendar` is a calendar module, such as `Calendar.ISO` (the
    default), `Calendrical.Gregorian` or `Calendrical.Hebrew`. The input is
    read with the locale's patterns for the calendar's CLDR type, and the
    date is built and returned in this module. A week date, in any
    form ISO 8601 writes one in (`"2024-W05-4"`, `"2024W054"`), is the
    calendar's own, as its `date_from_week_date/3` answers: ISO 8601's
    week for `Calendar.ISO`, and the fifth week of its own year for a
    calendar built of weeks. Text that none of the calendar's own
    formats reads is read in the calendar its `info/0` names as
    `:parsing_calendar`, and converted, as `Localize.Date.parse/2` reads a date. A
    calendar's own formats come before ISO 8601: a year, a
    month and a day between hyphens that any of them reads, as CLDR's
    root short date of the Chinese calendar does (`r-MM-dd`), and a time
    after a space are the calendar's own, and where none does, or with
    ISO 8601's `T`, the text is an ISO 8601 date and time, converted into
    the calendar. Anything that is not a calendar module,
    including a CLDR calendar name such as `:hebrew` or `"gregorian"`, and
    a module that implements only the `Calendar` behaviour, returns a
    `t:Localize.UnknownCalendarError.t/0`.

  * `:format` is the format the date and time were written with, as `to_string/2` takes it: a standard format (`:short`, `:medium`, `:long` or `:full`), a skeleton as an atom such as `:yMdHm` or as text, `{:skeleton, "yMdHm"}`, a `Localize.DateTime.SemanticSkeleton`, or a pattern string such as `"d/M/y HH:mm"`. Each half is read with its part of it and with nothing else, ISO 8601 included. A standard format is the date's and the time's alike. A skeleton is split into its date fields and its time fields, and so is a semantic skeleton, its zone going with its time. A pattern is split at the text between its date fields and its time fields, where the input is split too; the time may be written between the fields of a date, as in `"EEE MMM d HH:mm:ss y"`. The default is `nil`: the text is read as ISO 8601 or in whichever of the locale's formats reads it first.

  * `:date_format` and `:time_format` are the formats the date and the time were written with, each as `Localize.Date.parse/2` and `Localize.Time.parse/2` take `:format`, and take the place of the halves of `:format`. A half with no format is read in any of the locale's formats.

  * `:reference_date` is the `t:Date.t/0` that partial input is completed
    against, taken in the calendar the input is read in. The default is
    today.

  * `:as` is `:struct` or `:map`. `:map` returns only the fields the input
    actually carried, rather than completing them; a field no date or
    time has is an error in both forms. A zone adds the
    `t:DateTime.t/0` zone fields (`:time_zone`, `:utc_offset`, `:std_offset`
    and `:zone_abbr`) as the struct form resolves them: a fixed offset
    always, and a named zone when the input gives the full date its offset
    depends on; otherwise `:time_zone` holds the zone as written. A date
    and time read in another calendar and converted, as a calendar of
    weeks reads one, comes back whole, but for a week written without its
    day, which is the calendar's year and week. The default is `:struct`.

  ### Returns

  * `{:ok, value}` where `value` is a `t:NaiveDateTime.t/0`, or a
    `t:DateTime.t/0` when the input carried a resolvable zone, or

  * `{:error, exception}` if the string does not parse, or a
    `t:Localize.InvalidValueError.t/0` if `string` is not a string or an
    option is malformed.

  ### Examples

      iex> Localize.DateTime.parse("22.03.2026, 14:30", locale: :de)
      {:ok, ~N[2026-03-22 14:30:00]}

      iex> Localize.DateTime.parse("March 22, 2026, 2:30 PM", locale: :en)
      {:ok, ~N[2026-03-22 14:30:00]}

      iex> Localize.DateTime.parse("2026-W12-7T14:30", locale: :en)
      {:ok, ~N[2026-03-22 14:30:00]}

      iex> {:ok, map} = Localize.DateTime.parse("March 22, 2026, 2:30 PM GMT+5", locale: :en, as: :map)
      iex> Map.take(map, [:hour, :time_zone, :utc_offset])
      %{hour: 14, time_zone: "+05:00", utc_offset: 18000}

  """
  @spec parse(String.t(), Keyword.t()) ::
          {:ok, NaiveDateTime.t() | DateTime.t()} | {:error, Exception.t()}
  def parse(string, options \\ []) do
    with {:ok, string, options} <- Localize.DateTime.ParseOptions.prepare(string, options) do
      Localize.DateTime.Parser.parse_datetime(string, options)
    end
  end

  @doc """
  Parses a date and time written with a `Calendar.strftime/3` format.

  The format is translated into the pattern the locale is read with by
  `Localize.DateTime.Strptime.pattern/2`, and the text read with it by
  `parse/2`, so a date and time `Calendar.strftime/3` writes with
  `Localize.Calendar.strftime_options!/1` reads back in the same locale,
  as does text from C, Python or Ruby. The [strptime guide](strptime.html)
  lists the directives and where the reading differs from C's
  `strptime(3)`.

  ### Arguments

  * `string` is the text to parse.

  * `format` is a `Calendar.strftime/3` format string, such as
    `"%Y-%m-%d %H:%M:%S"`.

  * `options` is a keyword list of options.

  ### Options

  * `:preferred_datetime`, `:preferred_date` and `:preferred_time` are
    the formats `%c`, `%x` and `%X` stand for, as `Calendar.strftime/3`
    takes them.

  * Every option of `parse/2` but `:format`: `:locale`, `:calendar`,
    `:reference_date` and `:as`.

  ### Returns

  * `{:ok, date_time}`, as `parse/2` returns it: a `t:NaiveDateTime.t/0`, or a `t:DateTime.t/0` when the text carries a resolvable zone, or

  * `{:error, exception}`, a `t:Localize.DateTimeFormatError.t/0` where
    the format has a directive Localize does not read, a
    `t:Localize.InvalidValueError.t/0` where the format is not a UTF-8
    string or the options are not a keyword list, or the error
    `parse/2` returns where the text does not parse.

  ### Examples

      iex> Localize.DateTime.strptime("2026-03-04T07:05:09", "%Y-%m-%dT%H:%M:%S", locale: :en)
      {:ok, ~N[2026-03-04 07:05:09]}

      iex> Localize.DateTime.strptime("4. März 2026, 07:05", "%e. %B %Y, %H:%M", locale: :de)
      {:ok, ~N[2026-03-04 07:05:00]}

      iex> Localize.DateTime.strptime("2026-03-04 07:05 +0530", "%Y-%m-%d %H:%M %z", locale: :en)
      {:ok, DateTime.new!(~D[2026-03-04], ~T[07:05:00], "+05:30", Localize.TimeZoneDatabase)}

  """
  @spec strptime(String.t(), String.t(), Keyword.t()) ::
          {:ok, NaiveDateTime.t() | DateTime.t()} | {:error, Exception.t()}
  def strptime(string, format, options \\ []) do
    with {:ok, pattern} <- Localize.DateTime.Strptime.pattern(format, options),
         {:ok, parse_options} <- Localize.DateTime.Strptime.parse_options(options, pattern) do
      parse(string, parse_options)
    end
  end

  # The CLDR calendar whose data formats a value: its calendar's answer for
  # the value's date.
  defp cldr_calendar_for(value) when is_map(value) do
    Localize.Calendar.date_calendar_type(value)
  end
end
