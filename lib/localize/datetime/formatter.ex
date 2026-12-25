defmodule Localize.DateTime.Formatter do
  @moduledoc false

  # Implements format symbol handlers for CLDR date/time format patterns.
  #
  # Each public function corresponds to a token produced by the
  # date_time_format_lexer. The `format/4` entry point tokenizes
  # a format pattern string and calls each handler in sequence.
  #
  # Symbol handlers accept `(date_or_time, count, locale_id, options)`
  # where `count` is the number of repeated format characters (e.g.,
  # `MMM` has count 3) and `options` is a map.
  #
  # Calendar.ISO is supported natively — values like calendar_year,
  # week_of_year, and day_of_year are derived directly.

  import Kernel, except: [to_string: 1]

  alias Localize.DateTime.Format.Compiler

  # Handler names that emit a timezone field. Used to elide
  # empty-zone artefacts (and their bounding whitespace) when a
  # zoneless input — a `Time` or a `NaiveDateTime` — is formatted
  # against a pattern that ends in `" z"` / `" zzzz"` / etc.
  @zone_handlers ~w(
    zone_short zone_basic zone_gmt
    generic_non_location specific_non_location
    zone_iso zone_iso_z
  )a

  # ECMA-402 part types for each pattern-token handler. Handlers not
  # listed keep their own name as the part type (quarter, week
  # fields, and other symbols ECMA-402 has no name for).
  @part_types %{
    literal: :literal,
    era: :era,
    year: :year,
    week_aligned_year: :year,
    extended_year: :year,
    cyclic_year: :year_name,
    related_year: :related_year,
    month: :month,
    standalone_month: :month,
    day_of_month: :day,
    day_of_week: :weekday,
    day_name: :weekday,
    standalone_day_of_week: :weekday,
    period_am_pm: :day_period,
    period_flex: :day_period,
    period_noon_midnight: :day_period,
    h11: :hour,
    h12: :hour,
    h23: :hour,
    h24: :hour,
    minute: :minute,
    second: :second,
    fractional_second: :fractional_second,
    millisecond: :fractional_second,
    decimal_separator: :literal,
    zone_short: :time_zone_name,
    zone_basic: :time_zone_name,
    zone_gmt: :time_zone_name,
    zone_iso: :time_zone_name,
    zone_iso_z: :time_zone_name,
    generic_non_location: :time_zone_name,
    specific_non_location: :time_zone_name
  }

  # The value fields each pattern-symbol handler reads. A pattern asking
  # for a field the value does not hold is an error rather than a blank in
  # the output: TR35 defines no rendering for a missing field, and its
  # conformance rules reject requests that don't fit. Zone symbols are
  # absent because TR35 defines a fallback for each, and a zoneless value
  # renders them empty.
  @required_fields %{
    era: [:year],
    year: [:year],
    week_aligned_year: [:year, :month],
    extended_year: [:year],
    cyclic_year: [:year],
    related_year: [:year],
    quarter: [:year, :month],
    standalone_quarter: [:year, :month],
    month: [:month],
    standalone_month: [:month],
    week_of_year: [:year, :month],
    week_of_month: [:year, :month, :day],
    day_of_month: [:day],
    day_of_year: [:year, :month, :day],
    day_of_week_in_month: [:day],
    modified_julian_day: [:year, :month, :day],
    day_name: [:year, :month, :day],
    day_of_week: [:year, :month, :day],
    standalone_day_of_week: [:year, :month, :day],
    period_am_pm: [:hour],
    period_noon_midnight: [:hour, :minute],
    period_flex: [:hour, :minute],
    h11: [:hour],
    h12: [:hour],
    h23: [:hour],
    h24: [:hour],
    minute: [:minute],
    second: [:second],
    fractional_second: [:microsecond],
    millisecond: [:hour, :minute, :second],
    date: [:year, :month, :day],
    time: [:hour, :minute]
  }

  # The lengths TR35's Date Field Symbol Table lists for each pattern
  # character. Any other length is an invalid field, which TR35's Handling
  # Invalid Patterns formats as U+FFFD whatever the value holds. Handlers
  # absent here take any length: `y`, `Y`, `u`, `r`, `g`, `S` and `A`.
  @valid_lengths %{
    era: 1..5,
    cyclic_year: 1..5,
    quarter: 1..5,
    standalone_quarter: 1..5,
    month: 1..5,
    standalone_month: 1..5,
    leap_month_marker: [1],
    week_of_year: 1..2,
    week_of_month: [1],
    day_of_month: 1..3,
    day_of_year: 1..3,
    day_of_week_in_month: [1],
    day_name: 1..6,
    day_of_week: 1..6,
    standalone_day_of_week: 1..6,
    period_am_pm: 1..5,
    period_noon_midnight: 1..5,
    period_flex: 1..5,
    h11: 1..2,
    h12: 1..2,
    h23: 1..2,
    h24: 1..2,
    minute: 1..2,
    second: 1..2,
    zone_short: 1..4,
    zone_basic: 1..5,
    zone_gmt: [1, 4],
    generic_non_location: [1, 4],
    specific_non_location: 1..4,
    zone_iso_z: 1..5,
    zone_iso: 1..5
  }

  @text_handlers [:era, :cyclic_year, :day_name, :period_am_pm, :period_flex] ++
                   [:period_noon_midnight | @zone_handlers]

  @name_or_number_handlers [
    :month,
    :standalone_month,
    :quarter,
    :standalone_quarter,
    :day_of_week,
    :standalone_day_of_week
  ]

  # A pattern with `W` writes its month, and the quarter, year and era the
  # month is in, as the month its week belongs to, as `Y` writes the year
  # `w` belongs to: "week W of MMMM" names the week's month, which can be the
  # month before or after the date's (`Localize.Calendar.week_month_day/2`).
  # The day and everything below it stay the date's.
  @week_month_handlers [
    :era,
    :year,
    :extended_year,
    :cyclic_year,
    :related_year,
    :quarter,
    :standalone_quarter,
    :month,
    :standalone_month
  ]

  # The pattern-symbol handlers that render a date field and a time field.
  # Zone handlers belong to neither, and `decimal_separator` is the marker
  # before fractional seconds rather than a separator a caller may choose.
  @date_handlers [
    :era,
    :year,
    :week_aligned_year,
    :extended_year,
    :cyclic_year,
    :related_year,
    :quarter,
    :standalone_quarter,
    :month,
    :standalone_month,
    :week_of_year,
    :week_of_month,
    :day_of_month,
    :day_of_year,
    :day_of_week_in_month,
    :modified_julian_day,
    :day_name,
    :day_of_week,
    :standalone_day_of_week
  ]

  @time_handlers [
    :period_am_pm,
    :period_noon_midnight,
    :period_flex,
    :h11,
    :h12,
    :h23,
    :h24,
    :minute,
    :second,
    :fractional_second,
    :millisecond
  ]

  # An era, a year counted in one and the extended year need only the year
  # where the calendar's eras begin with its years. Where one began mid-year,
  # as in the Japanese calendar, a partial date in the year or month of the
  # change also needs the fields that settle which era it falls in.
  @era_handlers [:era, :year, :extended_year]

  # A week of the year and its week-based year need the day too, unless the
  # days a date without one could be are all in one week. Which week that is
  # does not turn on the locale's weeks: a `Calendar.ISO` month runs through
  # several by any of them.
  @week_handlers [:week_of_year, :week_aligned_year]

  # The fields that write a day of the week, as a name or a number.
  @weekday_handlers [:day_name, :day_of_week, :standalone_day_of_week]

  # The fields that write a quarter, as a name or a number.
  @quarter_handlers [:quarter, :standalone_quarter]

  @iso_week_data {1, 4}

  @julian_day_of_iso_epoch 1_721_060

  # TR35 names `Etc/Unknown` as the source of the fallback exemplar city.
  @unknown_zone "Etc/Unknown"

  defguardp is_date(date)
            when is_map_key(date, :year) and is_map_key(date, :month) and is_map_key(date, :day)

  # A year and a month, with a day or without one: what a week of the year
  # is asked of, a date without its day having one when its days share it.
  defguardp is_year_month(date) when is_map_key(date, :year) and is_map_key(date, :month)

  defguardp is_time(time)
            when is_map_key(time, :hour) and is_map_key(time, :minute)

  defguardp has_month(date) when is_map_key(date, :month)

  # A date, or a day of the week alone: what a weekday field is written from.
  defguardp has_weekday(date) when is_date(date) or is_map_key(date, :day_of_week)

  # A month, or a quarter held without one: what a quarter field is written from.
  defguardp has_quarter(date) when is_map_key(date, :month) or is_map_key(date, :quarter)

  # True when the input carries timezone information — a named
  # zone or at least a UTC offset. Zoneless inputs (Date, Time,
  # NaiveDateTime) must not fabricate a UTC zone; per TR35
  # lenient rendering every zone symbol renders "" for them.
  defguardp has_zone(datetime)
            when is_map_key(datetime, :time_zone) or is_map_key(datetime, :utc_offset)

  # ── Entry point ────────────────────────────────────────────

  # # format/4
  #
  # Formats a date/time/datetime using a format pattern string.
  #
  # ### Arguments
  #
  # * `datetime` is a Date, Time, DateTime, NaiveDateTime, or map.
  #
  # * `format_string` is a CLDR format pattern string.
  #
  # * `locale_id` is a locale identifier atom.
  #
  # * `options` is a map of formatting options.
  #
  # ### Returns
  #
  # * `{:ok, formatted_string}` or `{:error, exception}`.
  #
  @spec format(map(), String.t(), Localize.locale(), map()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def format(datetime, format_string, locale_id, options \\ %{}) do
    with {:ok, {tokens, week_month_day, options, self_contained?}} <-
           prepared(datetime, format_string, locale_id, options) do
      results =
        Enum.map(tokens, fn
          {:literal, _line, string} ->
            string

          token ->
            format_field(token, field_value(token, datetime, week_month_day), locale_id, options)
        end)

      if self_contained? and all_text?(results) do
        {:ok, IO.iodata_to_binary(results)}
      else
        joined_fields(tokens, results, formatting_locale(options[:locale], locale_id))
      end
    end
  end

  defp all_text?([result | results]) do
    is_binary(result) and all_text?(results)
  end

  defp all_text?([]) do
    true
  end

  # The fields of a pattern as one string, or the first error among them.
  defp joined_fields(tokens, results, locale) do
    case Enum.find(results, &match?({:error, _}, &1)) do
      {:error, _} = error ->
        error

      nil ->
        {tokens, results} = separate_digit_boundaries(tokens, results, locale)

        text =
          tokens
          |> strip_empty_zone_padding(results, [])
          |> Enum.map(fn {_name, value} -> ensure_string(value) end)
          |> IO.iodata_to_binary()

        {:ok, text}
    end
  end

  # # format_to_parts/4
  #
  # The parts sibling of `format/4`: formats a date/time/datetime
  # into a list of `%{type: atom(), value: String.t()}` maps per
  # ECMA-402 `formatToParts`. Each pattern token's output is tagged
  # with its field type; the `{0}`/`{1}` wrapper placeholders recurse
  # so combined date+time patterns decompose fully. The parts
  # concatenate to exactly the `format/4` result.
  @spec format_to_parts(map(), String.t(), Localize.locale(), map()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def format_to_parts(datetime, format_string, locale_id, options \\ %{}) do
    with {:ok, {tokens, week_month_day, options, _self_contained?}} <-
           prepared(datetime, format_string, locale_id, options) do
      results =
        Enum.map(tokens, fn
          {:literal, _line, string} ->
            string

          {handler, _line, count} when handler in [:date, :time] ->
            placeholder_parts(handler, datetime, count, locale_id, options)

          token ->
            format_field(token, field_value(token, datetime, week_month_day), locale_id, options)
        end)

      case Enum.find(results, &match?({:error, _}, &1)) do
        {:error, _} = error ->
          error

        nil ->
          {tokens, results} =
            separate_digit_boundaries(
              tokens,
              results,
              formatting_locale(options[:locale], locale_id)
            )

          parts =
            tokens
            |> strip_empty_zone_padding(results, [])
            |> Enum.flat_map(&pair_to_parts/1)

          {:ok, parts}
      end
    end
  end

  # The `{1}` (date) and `{0}` (time) wrapper placeholders resolve
  # their sub-pattern exactly like the `date/4` and `time/4` handlers
  # and recurse into `format_to_parts/4`.
  defp placeholder_parts(:date, datetime, _count, locale_id, options)
       when is_date(datetime) do
    with {:ok, pattern, options} <- date_placeholder(datetime, locale_id, options),
         {:ok, parts} <- format_to_parts(datetime, pattern, locale_id, options) do
      parts
    end
  end

  defp placeholder_parts(:time, datetime, _count, locale_id, options)
       when is_time(datetime) do
    with {:ok, pattern} <- placeholder_pattern(:time, datetime, locale_id, options),
         {:ok, parts} <- format_to_parts(datetime, pattern, locale_id, options) do
      parts
    end
  end

  defp placeholder_parts(_placeholder, _datetime, _count, _locale_id, _options) do
    ""
  end

  # The `{1}` and `{0}` wrapper placeholders resolve their formats exactly
  # as `Localize.Date` and `Localize.Time` would on their own: a skeleton
  # through TR35 matching, a semantic skeleton through its classical
  # skeleton, and the time half under any `-u-hc-` override in the locale.
  #
  # The date takes the numbering its format states as well, CLDR's
  # `numbers` attribute, which is the pattern's wherever the pattern is
  # written: `he`'s Hebrew dates are in Hebrew numerals and `zh`'s Chinese
  # day is "初二" beside a time as they are alone. The numbering goes with
  # the options the date half is written with, never the time's, and a
  # numbering the caller gives stands before it, as for a date alone.
  defp date_placeholder(datetime, locale_id, options) do
    format = half_format(options, :date_format)
    variants = variant_options(options)

    with {:ok, pattern, numbers} <-
           Localize.Date.resolve_pattern_and_numbers(datetime, format, locale_id, variants) do
      {:ok, pattern, with_date_numbers(options, numbers)}
    end
  end

  defp with_date_numbers(options, numbers) when map_size(numbers) == 0 do
    options
  end

  defp with_date_numbers(options, numbers) do
    case options[:number_system_overrides] do
      nil ->
        put_option(options, :number_system_overrides, numbers)

      given when is_map(given) ->
        put_option(options, :number_system_overrides, Map.merge(numbers, given))

      _other ->
        options
    end
  end

  defp put_option(options, key, value) when is_list(options) do
    Keyword.put(options, key, value)
  end

  defp put_option(options, key, value) when is_map(options) do
    Map.put(options, key, value)
  end

  defp placeholder_pattern(:time, datetime, locale_id, options) do
    Localize.Time.resolve_pattern(
      datetime,
      half_format(options, :time_format),
      options[:locale] || locale_id,
      variant_options(options)
    )
  end

  # The format of a date or time half: `:medium` when the option is absent
  # or `nil`. `false` is passed on, and refused, as any other invalid
  # format is.
  defp half_format(options, key) do
    format = options[key]

    if is_nil(format) do
      :medium
    else
      format
    end
  end

  defp pair_to_parts({_name, [%{} | _] = parts}) do
    parts
  end

  defp pair_to_parts({_name, []}) do
    []
  end

  defp pair_to_parts({name, value}) do
    case ensure_string(value) do
      "" -> []
      string -> [%{type: part_type(name), value: string}]
    end
  end

  defp part_type(name) do
    Map.get(@part_types, name, name)
  end

  # Drops empty zone-handler results from the parallel `tokens` and
  # `results` lists, also stripping any trailing whitespace from the
  # preceding literal and any leading whitespace from the following
  # one. A zone handler returns `""` when the input lacks zone info
  # (e.g., a `Time` or `NaiveDateTime` formatted against a `:long` /
  # `:full` pattern that ends in `" z"` / `" zzzz"`). Without this
  # pass the literal space remains and the output ends with a stray
  # trailing space (e.g. `"21:00:00 "`, `"21時00分00秒 "`).
  defp strip_empty_zone_padding([], [], acc) do
    Enum.reverse(acc)
  end

  defp strip_empty_zone_padding(
         [{handler, _line, _count} | rest_t],
         ["" | rest_r],
         acc
       )
       when handler in @zone_handlers do
    acc = trim_trailing_whitespace_in_acc(acc)
    {rest_t, rest_r} = trim_leading_whitespace_in_next(rest_t, rest_r)
    strip_empty_zone_padding(rest_t, rest_r, acc)
  end

  defp strip_empty_zone_padding([{name, _line, _count} | rest_t], [value | rest_r], acc) do
    strip_empty_zone_padding(rest_t, rest_r, [{name, value} | acc])
  end

  defp trim_trailing_whitespace_in_acc([{name, last} | rest]) when is_binary(last) do
    case String.trim_trailing(last) do
      ^last -> [{name, last} | rest]
      "" -> rest
      trimmed -> [{name, trimmed} | rest]
    end
  end

  defp trim_trailing_whitespace_in_acc(acc) do
    acc
  end

  defp trim_leading_whitespace_in_next(
         [{:literal, line, _} | rest_t],
         [next | rest_r]
       )
       when is_binary(next) do
    case String.trim_leading(next) do
      ^next -> {[{:literal, line, next} | rest_t], [next | rest_r]}
      "" -> {rest_t, rest_r}
      trimmed -> {[{:literal, line, trimmed} | rest_t], [trimmed | rest_r]}
    end
  end

  defp trim_leading_whitespace_in_next(rest_t, rest_r) do
    {rest_t, rest_r}
  end

  # TR35 §Boundary Spacing (CLDR-19227): where substituting fields would
  # run digits together, the locale's `placeholderBoundarySpacing` separates
  # them. zh's `Hmsv` is "vHH:mm:ss", and a zone with no name of its own
  # renders as "GMT+8", which ran into the hour as "GMT+814:30:45". Only a
  # text field can surprise its neighbour with a digit; two numeric fields
  # side by side, as in "yyyyMMdd", are meant to run together.
  defp separate_digit_boundaries(tokens, results, locale) do
    case boundary_spacing(locale) do
      spacing when is_binary(spacing) and spacing != "" ->
        tokens
        |> Enum.zip(results)
        |> insert_boundary_spacing(spacing, [])
        |> Enum.unzip()

      _no_spacing ->
        {tokens, results}
    end
  end

  defp insert_boundary_spacing([first, second | rest], spacing, acc) do
    acc =
      if digit_boundary?(first, second) do
        [{{:literal, nil, spacing}, spacing}, first | acc]
      else
        [first | acc]
      end

    insert_boundary_spacing([second | rest], spacing, acc)
  end

  defp insert_boundary_spacing(rest, _spacing, acc) do
    Enum.reverse(acc, rest)
  end

  defp digit_boundary?({{:literal, _, _}, _}, _second) do
    false
  end

  defp digit_boundary?(_first, {{:literal, _, _}, _}) do
    false
  end

  defp digit_boundary?({{handler_a, _, count_a}, value_a}, {{handler_b, _, count_b}, value_b}) do
    (text_field?(handler_a, count_a) or text_field?(handler_b, count_b)) and
      String.match?(rendered(value_a), ~r/\p{Nd}\z/u) and
      String.match?(rendered(value_b), ~r/\A\p{Nd}/u)
  end

  defp text_field?(handler, _count) when handler in @text_handlers do
    true
  end

  defp text_field?(handler, count) when handler in @name_or_number_handlers do
    count > 2
  end

  defp text_field?(_handler, _count) do
    false
  end

  defp rendered(value) when is_binary(value) do
    value
  end

  defp rendered([%{value: _} | _] = parts) do
    Enum.map_join(parts, & &1.value)
  end

  defp rendered(value) do
    ensure_string(value)
  end

  # A locale already resolved to a tag is read straight: the canonical form of
  # a validated locale is the tag, and every layer below reads its
  # `:matched_locale_id` rather than deriving one. `Localize.Locale.get/3` costs
  # 783 ns for a tag against 1,659 for an id, and a format asks this once for
  # every pair of fields it writes.
  defp boundary_spacing(%Localize.LanguageTag{matched_locale_id: locale_id} = locale)
       when not is_nil(locale_id) do
    case Localize.Locale.get(locale, [:placeholder_boundary_spacing, :datetime_digit_digit]) do
      {:ok, spacing} -> spacing
      _no_spacing -> nil
    end
  end

  # Anything else — an id, a string, or a tag `Localize.LanguageTag.parse/1`
  # left without a `:matched_locale_id` — is validated once and read as a tag. A
  # locale that cannot be validated spaces nothing, as one with no data does.
  defp boundary_spacing(locale) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> boundary_spacing(language_tag)
      {:error, _not_a_locale} -> nil
    end
  end

  # A caller-supplied `:number_system` option overrides all numeric
  # fields, validated as a known CLDR numbering system. Without the
  # option, the locale's default system applies (below).
  defp with_number_system(options, locale_id) when is_map(options) do
    case options[:number_system] do
      nil ->
        {:ok, with_default_number_system(options, locale_id)}

      system ->
        locale = formatting_locale(options[:locale], locale_id)

        with {:ok, system_name} <- Localize.Number.System.system_name_from(system, locale) do
          overrides = options[:number_system_overrides] || %{}

          {:ok,
           Map.put(options, :number_system_overrides, Map.put(overrides, "all", system_name))}
        end
    end
  end

  defp with_number_system(options, _locale_id) do
    {:ok, options}
  end

  # The locale's number system is resolved from the original locale
  # (options `:locale`) rather than the resolved locale id so that a
  # `-u-nu-` extension is honoured: `"mr-u-nu-latn"` formats with
  # latn digits even though mr defaults to deva. Entry points put
  # their resolved locale into the options for this purpose; the
  # locale id is the fallback for direct `format/4` callers.
  defp with_default_number_system(options, locale_id) when is_map(options) do
    overrides = options[:number_system_overrides] || %{}
    locale = formatting_locale(options[:locale], locale_id)

    case locale_default_system(overrides, locale) do
      {:ok, system} ->
        Map.put(options, :number_system_overrides, Map.put(overrides, "all", system))

      {:error, _no_default_needed} ->
        options
    end
  end

  # The locale's own number system becomes the `"all"` override, so every
  # numeric field of a pattern renders in it. An override map that already
  # names `"all"` is left alone, and a locale whose system is `latn` needs no
  # override because `latn` is what the patterns already produce.
  defp locale_default_system(overrides, locale) when is_map(overrides) do
    if Map.has_key?(overrides, "all") do
      {:error, :already_overridden}
    else
      non_latn_system(locale)
    end
  end

  defp locale_default_system(_overrides, _locale) do
    {:error, :no_overrides}
  end

  defp non_latn_system(locale) do
    case Localize.Number.System.number_system_from_locale(locale) do
      {:ok, :latn} -> {:error, :latn_needs_no_override}
      {:ok, system} -> {:ok, system}
      {:error, _unknown} -> {:error, :no_locale_system}
    end
  end

  # An options `:locale` of any other shape (nil, an integer, a
  # malformed term) falls back to the resolved locale id rather
  # than raising downstream.
  defp formatting_locale(%Localize.LanguageTag{} = language_tag, _locale_id) do
    language_tag
  end

  defp formatting_locale(locale, _locale_id) when is_binary(locale) do
    locale
  end

  defp formatting_locale(locale, _locale_id) when is_atom(locale) and not is_nil(locale) do
    locale
  end

  defp formatting_locale(_other, locale_id) do
    locale_id
  end

  # An invalid field is never handed to its handler, so it neither needs the
  # value to hold its field nor counts towards the precision on display.
  defp format_field({handler, _line, count} = token, datetime, locale_id, options) do
    if valid_length?(token) do
      apply(__MODULE__, handler, [datetime, count, locale_id, options])
    else
      "�"
    end
  end

  defp week_month_day(datetime, %{week_of_month?: true}, locale_id, options) do
    Localize.Calendar.week_month_day(datetime, week_data(locale_id, options))
  end

  defp week_month_day(datetime, _plan, _locale_id, _options) do
    {:ok, datetime}
  end

  defp field_value({handler, _line, _count}, _datetime, week_month_day)
       when handler in @week_month_handlers do
    week_month_day
  end

  defp field_value(_token, datetime, _week_month_day) do
    datetime
  end

  defp valid_length?({handler, _line, count}) do
    case Map.fetch(@valid_lengths, handler) do
      {:ok, lengths} -> count in lengths
      :error -> true
    end
  end

  # CLDR 49 ordinal dates: `ddd` is ignored in a pattern whose month is
  # numeric, where the day is formatted plainly.
  defp ordinal_day_in_context(tokens) do
    if numeric_month?(tokens) do
      Enum.map(tokens, fn
        {:day_of_month, line, 3} -> {:day_of_month, line, 1}
        token -> token
      end)
    else
      tokens
    end
  end

  defp numeric_month?(tokens) do
    Enum.any?(tokens, fn {field, _line, count} ->
      field in [:month, :standalone_month] and count <= 2
    end)
  end

  # CLDR 49 numeric separators: TR35 lets an implementation offer the
  # locale's `numericDateSeparator` and `numericTimeSeparator` for
  # substitution — dates as "05/06/2006" or "05-06-2006", times as "23:59"
  # or "23.59" — by replacing them in the patterns it produces. The date
  # separator applies only where the month is numeric, as TR35 requires.
  defp substitute_numeric_separators(tokens, datetime, locale_id, options) do
    date_separator = Map.get(options, :numeric_date_separator)
    time_separator = Map.get(options, :numeric_time_separator)

    if is_nil(date_separator) and is_nil(time_separator) do
      tokens
    else
      replace_separators(tokens, datetime, locale_id, date_separator, time_separator)
    end
  end

  defp replace_separators(tokens, datetime, locale_id, date_separator, time_separator) do
    case locale_numeric_separators(datetime, locale_id) do
      {:ok, locale_separators} ->
        date_separator =
          if numeric_month?(tokens) do
            date_separator
          end

        locale_date = locale_separators[:numeric_date_separator]
        locale_time = locale_separators[:numeric_time_separator]

        tokens
        |> Enum.zip(literal_kinds(tokens))
        |> Enum.map(fn
          {{:literal, line, string}, :date} ->
            {:literal, line, replace_separator(string, locale_date, date_separator)}

          {{:literal, line, string}, :time} ->
            {:literal, line, replace_separator(string, locale_time, time_separator)}

          {token, _kind} ->
            token
        end)

      :error ->
        tokens
    end
  end

  # A literal is a separator only where the fields on both sides of it are
  # of the same kind. `da`, `fi` and `sv-FI` spell both separators ".", so
  # the text alone cannot say which of the two a literal stands for.
  defp literal_kinds(tokens) do
    kinds = Enum.map(tokens, &token_kind/1)

    kinds
    |> Enum.with_index()
    |> Enum.map(fn
      {nil, index} ->
        previous = kinds |> Enum.take(index) |> Enum.reverse() |> Enum.find(& &1)
        next = kinds |> Enum.drop(index + 1) |> Enum.find(& &1)
        neighbouring_kind(previous, next)

      {_kind, _index} ->
        nil
    end)
  end

  defp neighbouring_kind(kind, kind) do
    kind
  end

  defp neighbouring_kind(nil, next) do
    next
  end

  defp neighbouring_kind(previous, nil) do
    previous
  end

  defp neighbouring_kind(_previous, _next) do
    nil
  end

  defp token_kind({handler, _line, _count}) when handler in @date_handlers do
    :date
  end

  defp token_kind({handler, _line, _count}) when handler in @time_handlers do
    :time
  end

  defp token_kind(_token) do
    nil
  end

  defp replace_separator(string, _locale_separator, nil) do
    string
  end

  defp replace_separator(string, locale_separator, replacement) when string == locale_separator do
    replacement
  end

  defp replace_separator(string, _locale_separator, _replacement) do
    string
  end

  defp locale_numeric_separators(datetime, locale_id) do
    path = [
      :dates,
      :calendars,
      cldr_calendar_for_datetime(datetime),
      :date_time_formats,
      :numeric_separators
    ]

    case Localize.Locale.get(locale_id, path) do
      {:ok, %{} = separators} -> {:ok, separators}
      _no_separator_data -> :error
    end
  end

  @doc false
  # `Localize.Date` and `Localize.Time` cannot resolve a skeleton naming
  # fields of the other kind. When the value lacks those fields, this returns
  # the error `format/4` gives a pattern asking for them, naming the missing
  # fields, rather than calling the skeleton unresolvable. Any other result
  # passes through.
  def explain_unresolved(
        {:error, %Localize.DateTimeUnresolvedFormatError{}} = error,
        value,
        skeleton
      ) do
    pattern = skeleton |> Kernel.to_string() |> String.replace(["j", "J", "C"], "h")

    case missing_field_error(value, pattern) do
      {:ok, missing} -> {:error, %{missing | format: skeleton}}
      {:error, _fields_present} -> error
    end
  end

  def explain_unresolved(result, _value, _skeleton) do
    result
  end

  # The field a value lacks for a pattern, if it lacks one. A pattern that does
  # not tokenize, and a value with every field the pattern asks for, both mean
  # there is nothing to explain.
  # `with` chains successes, and here the second step succeeds by returning an
  # error — the field a value lacks — so a `case` says what is happening.
  defp missing_field_error(value, pattern) do
    case tokenize_cached(pattern) do
      {:ok, tokens, _end_line} -> validation_error(value, tokens, pattern)
      {:error, _untokenizable} -> {:error, :untokenizable}
    end
  end

  defp validation_error(value, tokens, pattern) do
    case validate_fields(value, tokens, pattern) do
      {:error, %Localize.DateTimeInvalidInputError{} = missing} -> {:ok, missing}
      _fields_present -> {:error, :fields_present}
    end
  end

  # The fields a value must hold depend on the pattern alone, except for a
  # value holding a day of the week or a quarter of its own, and a partial
  # date asked for an era, a year or a week, which its calendar may not
  # settle. Those, and a value that lacks a field, are checked token by
  # token.
  defp validate_planned(value, plan, format_string)
       when is_map_key(value, :day_of_week) or is_map_key(value, :quarter) do
    validate_fields(value, valid_tokens(plan), format_string)
  end

  defp validate_planned(value, plan, format_string) do
    if Enum.all?(plan.fields, &holds_field?(value, &1)) and settled?(value, plan) do
      :ok
    else
      validate_fields(value, valid_tokens(plan), format_string)
    end
  end

  defp holds_field?(value, field) do
    case value do
      %{^field => held} -> valid_field?(field, held)
      _without_field -> false
    end
  end

  defp settled?(%{year: year, month: month, day: day}, _plan)
       when is_integer(year) and is_integer(month) and is_integer(day) do
    true
  end

  defp settled?(_value, plan) do
    not plan.asks_calendar?
  end

  defp valid_tokens(plan) do
    Enum.filter(plan.tokens, &valid_length?/1)
  end

  defp validate_fields(value, tokens, format_string) do
    fields =
      tokens
      |> Enum.flat_map(fn {handler, _line, _count} -> required_fields(handler, value) end)
      |> Enum.uniq()

    missing = Enum.reject(fields, &Map.has_key?(value, &1))
    invalid = Enum.reject(fields -- missing, &valid_field?(&1, Map.get(value, &1)))
    unusable = missing ++ invalid

    missing = Enum.uniq(missing ++ unsettled_fields(value, tokens, unusable))

    if missing == [] and invalid == [] do
      :ok
    else
      {:error,
       Localize.DateTimeInvalidInputError.exception(
         format: format_string,
         missing: missing,
         invalid: invalid
       )}
    end
  end

  # A weekday field is written from a date, or from a day of the week held
  # without one.
  defp required_fields(handler, %{day_of_week: _} = value) when handler in @weekday_handlers do
    if is_date(value) do
      Map.fetch!(@required_fields, handler)
    else
      [:day_of_week]
    end
  end

  # A quarter field is written from a year and a month, which the calendar
  # is asked for its quarter, or from a quarter held without them.
  defp required_fields(handler, %{quarter: _} = value)
       when handler in @quarter_handlers and
              not (is_map_key(value, :year) and is_map_key(value, :month)) do
    [:quarter]
  end

  defp required_fields(handler, _value) do
    Map.get(@required_fields, handler, [])
  end

  # A whole date is one day, so its calendar answers its era, its year and
  # its week outright, or with an exception that is reported where the
  # field is written: neither names a field that would settle it, and the
  # calendar need not be asked here as well as there.
  defp unsettled_fields(%{year: year, month: month, day: day}, _tokens, _unusable)
       when is_integer(year) and is_integer(month) and is_integer(day) do
    []
  end

  defp unsettled_fields(value, tokens, unusable) do
    unsettled_era_fields(value, tokens, unusable) ++
      unsettled_week_fields(value, tokens, unusable)
  end

  defp unsettled_era_fields(value, tokens, unusable) do
    handlers =
      for {handler, _line, _count} <- tokens, handler in @era_handlers, uniq: true, do: handler

    if handlers == [] or :year in unusable do
      []
    else
      Enum.flat_map(handlers, &era_answer_fields(&1, value))
    end
  end

  defp unsettled_week_fields(value, tokens, unusable) do
    week_field? = Enum.any?(tokens, fn {handler, _line, _count} -> handler in @week_handlers end)

    if week_field? and :year not in unusable and :month not in unusable do
      settled_fields(Localize.Calendar.week_of_year(value, @iso_week_data))
    else
      []
    end
  end

  defp era_answer_fields(:era, value) do
    settled_fields(Localize.Calendar.year_of_era(value))
  end

  defp era_answer_fields(:year, value) do
    settled_fields(Localize.Calendar.displayed_year(value))
  end

  defp era_answer_fields(:extended_year, value) do
    settled_fields(Localize.Calendar.extended_year(value))
  end

  defp settled_fields({:ok, _answer}) do
    []
  end

  defp settled_fields({:error, fields}) when is_list(fields) do
    fields
  end

  # A calendar's malformed answer is reported where its field is formatted.
  defp settled_fields({:error, _exception}) do
    []
  end

  defp valid_field?(:microsecond, {microsecond, precision}) do
    is_integer(microsecond) and is_integer(precision)
  end

  defp valid_field?(:microsecond, _value) do
    false
  end

  defp valid_field?(:day_of_week, value) do
    value in 1..7
  end

  defp valid_field?(:quarter, value) do
    value in 1..4
  end

  defp valid_field?(_field, value) do
    is_integer(value)
  end

  # What formatting a value needs before its fields are written: the
  # pattern's tokens, the value a week of the month is written from, and
  # the options with the numbering, week data and precision the pattern
  # reads.
  defp prepared(datetime, format_string, locale_id, options) do
    with {:ok, options} <- with_number_system(options, locale_id),
         {:ok, plan} <- pattern_plan(format_string),
         :ok <- validate_planned(datetime, plan, format_string),
         options = with_week_data(options, plan, locale_id),
         {:ok, week_month_day} <- week_month_day(datetime, plan, locale_id, options) do
      tokens = substitute_numeric_separators(plan.tokens, datetime, locale_id, options)
      options = Map.put(options, :displayed_precision, plan.precision)
      {:ok, {tokens, week_month_day, options, plan.self_contained?}}
    end
  end

  # What a pattern's text alone says about formatting it, kept with its
  # tokens so that no call works it out again: the fields a value must hold,
  # whether the week data is read, whether a week of the month is written,
  # whether a partial date's calendar is asked to settle a field, the
  # precision day periods are judged at, and whether each field is written
  # without regard to its neighbours. An error is not kept.
  defp pattern_plan(format_string) do
    key = {:localize, :datetime_format_plan, format_string}

    case Localize.FormatCache.lookup(key) do
      {:ok, plan} ->
        {:ok, plan}

      :miss ->
        with {:ok, tokens, _end_line} <- Compiler.tokenize(format_string) do
          plan = tokens |> ordinal_day_in_context() |> plan()
          Localize.FormatCache.store(key, plan)
          {:ok, plan}
        end
    end
  end

  # A token of a length its field does not have is never handed to its
  # handler, so it asks nothing of the value.
  defp plan(tokens) do
    valid_tokens = Enum.filter(tokens, &valid_length?/1)
    handlers = valid_tokens |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    %{
      tokens: tokens,
      fields: handlers |> Enum.flat_map(&Map.get(@required_fields, &1, [])) |> Enum.uniq(),
      week_data?: Enum.any?(valid_tokens, &reads_week_data?/1),
      week_of_month?: :week_of_month in handlers,
      asks_calendar?: Enum.any?(handlers, &(&1 in @era_handlers or &1 in @week_handlers)),
      precision: displayed_precision(handlers),
      self_contained?: not Enum.any?(handlers, &(&1 in @zone_handlers)) and not touching?(tokens)
    }
  end

  # Whether two fields of a pattern stand side by side, one of them text, so
  # that the locale's boundary spacing may come between them
  # (`separate_digit_boundaries/3`).
  defp touching?([{:literal, _line, _text} | tokens]) do
    touching?(tokens)
  end

  defp touching?([_field, {:literal, _line, _text} | tokens]) do
    touching?(tokens)
  end

  defp touching?([{first, _, first_count}, {second, _, second_count} = next | tokens]) do
    text_field?(first, first_count) or text_field?(second, second_count) or
      touching?([next | tokens])
  end

  defp touching?(_one_or_none) do
    false
  end

  @doc false
  # A pattern's tokens depend on nothing but its text, so they are kept in
  # `Localize.FormatCache` once lexed: a read costs a fraction of the 1 to
  # 2 µs the lexer takes. An error is not kept.
  @spec tokenize_cached(String.t()) :: {:ok, list(), term()} | term()
  def tokenize_cached(format_string) do
    key = {:localize, :datetime_format_tokens, format_string}

    case Localize.FormatCache.lookup(key) do
      {:ok, {tokens, end_line}} ->
        {:ok, tokens, end_line}

      :miss ->
        case Compiler.tokenize(format_string) do
          {:ok, tokens, end_line} ->
            Localize.FormatCache.store(key, {tokens, end_line})
            {:ok, tokens, end_line}

          error ->
            error
        end
    end
  end

  defp ensure_string(value) when is_binary(value) do
    value
  end

  defp ensure_string(value) when is_integer(value) do
    Integer.to_string(value)
  end

  defp ensure_string(value) when is_float(value) do
    Float.to_string(value)
  end

  defp ensure_string(nil) do
    ""
  end

  defp ensure_string(value) do
    Kernel.to_string(value)
  end

  # `Localize.Calendar.localize/3` returns `{:ok, name}`. Field
  # formatters yield the bare name and let `{:error, _}` through
  # untouched, so `format/5` still collects it as a field failure.
  defp localize_part(datetime, part, options) do
    case Localize.Calendar.localize(datetime, part, options) do
      {:ok, name} -> name
      {:error, _reason} = error -> error
    end
  end

  # ── Era (G) ────────────────────────────────────────────────

  # A calendar of cyclic years has no era CLDR names: its `G` is the number
  # of the year's sixty-year cycle at every width (user, 2026-10-06, TR35 not
  # saying what `G` is where CLDR names no era), in the
  # numbering the date's numbers are written in (`Localize.Calendar.cycle/2`).
  @doc false
  def era(date, count, locale_id, options) when is_map_key(date, :year) do
    case Localize.Calendar.cycle(date, locale_id) do
      {:ok, cycle} ->
        apply_ns(cycle, locale_id, options, "G")

      :none ->
        format =
          if count in 4..5 do
            format_for_count(count)
          else
            :abbreviated
          end

        localize_part(date, :era, locale: locale_id, style: format, era: options[:era])
    end
  end

  def era(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Year (y) ───────────────────────────────────────────────
  #
  # CLDR `y` is the era-relative year. For Calendar.ISO this
  # is the same as the proleptic year for AD dates (and the
  # absolute value for BC). For era-aware calendars like
  # `Calendrical.Japanese`, the era-year (Heisei 12, Reiwa 6,
  # …) differs from the proleptic year and we must consult
  # the calendar's `year_of_era/3` callback to derive it.

  @doc false
  def year(%{year: _} = date, count, locale_id, options) do
    with year when is_integer(year) <- written_year(date, locale_id) do
      year |> year_digits(count) |> apply_ns(locale_id, options, "y")
    end
  end

  def year(_date, _count, _locale_id, _options) do
    ""
  end

  # The year `y` writes: the year the calendar displays, and in a calendar
  # of cyclic years the year's place in the sixty-year cycle, the number
  # `U` names (`Localize.Calendar.cycle_place/2`): 43 for the Chinese year
  # that began in 2026, as TR35 has it and ICU writes it, with `u` for 4663.
  defp written_year(date, locale_id) do
    displayed = Localize.Calendar.displayed_year(date)

    case Localize.Calendar.cycle_place(date, locale_id, displayed) do
      {:ok, place} -> place
      :none -> era_year(date, displayed)
    end
  end

  defp year_digits(year, 1) do
    year
  end

  defp year_digits(year, 2) do
    year |> rem(100) |> abs() |> pad(2)
  end

  defp year_digits(year, count) do
    pad(year, count)
  end

  # Apply a CLDR `number_system` override for one field. The
  # overrides map (from `Localize.DateTime.Format.number_system_overrides/4`)
  # is keyed by field symbol — `"y"`, `"M"`, `"d"`, … — plus
  # `"all"` meaning every numeric field. Resolution order:
  # field-specific override → `"all"` override → no override.
  #
  # The value is a number-system atom. Numeric systems
  # (`:arab`, `:beng`, `:deva`, etc.) have a fixed 10-digit set
  # so we transliterate per ASCII digit. Algorithmic systems
  # (`:hebr`, `:jpanyear`, `:roman`, etc.) need the RBNF rule
  # set for the locale — we delegate to
  # `Localize.Number.to_string/2` which loads RBNF on demand.
  # If neither path produces output (no RBNF rule for the
  # locale, malformed digit set) we fall back to ASCII.
  defp apply_ns(value, locale_id, options, field) do
    string = ensure_string(value)

    case fetch_override(options, field) do
      nil ->
        string

      system ->
        transliterate_to_number_system(string, system, locale_id) || string
    end
  end

  # Most locales write their dates in the digits a number already has.
  defp fetch_override(options, _field)
       when is_map(options) and not is_map_key(options, :number_system_overrides) do
    nil
  end

  defp fetch_override(options, field) do
    overrides = options[:number_system_overrides] || %{}
    Map.get(overrides, field) || Map.get(overrides, "all")
  end

  @doc false
  # `n` as a date field writes it in the numbering system `system`
  # (`hanidays` writes 21 as "廿一"), for the parser to read the
  # numerals the formatter writes.
  @spec number_in_system(integer(), atom(), Localize.locale()) :: {:ok, String.t()} | :error
  def number_in_system(n, system, locale_id) when is_integer(n) do
    case transliterate_to_number_system(Integer.to_string(n), system, locale_id) do
      string when is_binary(string) -> {:ok, string}
      nil -> :error
    end
  end

  # Resolve a CLDR number-system atom (`:hebr`, `:jpanyear`,
  # `:arab`, …) to a renderer. Numeric systems get a digit
  # table; algorithmic systems get a CLDR RBNF rule name that
  # `Localize.Number.to_string/2` knows how to invoke via its
  # `:format` option.
  defp transliterate_to_number_system(string, system, locale_id) do
    case Map.get(Localize.Number.System.number_systems(), system) do
      %{type: :numeric, digits: digits} ->
        transliterate_via_digits(string, digits)

      %{type: :algorithmic, rules: rule_path} when is_binary(rule_path) ->
        case Integer.parse(string) do
          {n, ""} -> apply_rbnf_rule(n, rule_path, locale_id)
          _ -> nil
        end

      _ ->
        nil
    end
  end

  # Algorithmic rules are referenced either as a bare rule
  # name (`"hebrew"` — resolved against the locale's RBNF set,
  # falling back to root) or as a fully-qualified path
  # (`"ja/SpelloutRules/spellout-numbering-year-latn"`). The
  # path form names a specific locale and rule set; we pass
  # the trailing rule name as the `:format` option and use
  # the locale embedded in the path.
  defp apply_rbnf_rule(n, rule_path, locale_id) do
    {target_locale, rule_name} =
      case String.split(rule_path, "/", parts: 3) do
        [locale, _group, rule] -> {String.to_atom(locale), rule}
        [rule] -> {locale_id, rule}
        _ -> {locale_id, rule_path}
      end

    rule_atom = String.to_atom(rule_name)

    case Localize.Number.to_string(n, locale: target_locale, format: rule_atom) do
      {:ok, formatted} -> formatted
      _ -> nil
    end
  end

  defp transliterate_via_digits(string, digits) when byte_size(digits) > 0 do
    digit_table = digits |> String.graphemes() |> List.to_tuple()

    if tuple_size(digit_table) == 10 do
      string
      |> String.graphemes()
      |> Enum.map_join(fn
        c when c in ~w(0 1 2 3 4 5 6 7 8 9) ->
          elem(digit_table, String.to_integer(c))

        c ->
          c
      end)
    else
      nil
    end
  end

  defp transliterate_via_digits(_, _) do
    nil
  end

  # For era-aware calendars implementing the Calendrical
  # behaviour, `calendar_year/3` returns the displayed
  # calendar year (Heisei 12, BE 2543, AH 1420) — which is
  # what CLDR's `y` token wants. A year before a calendar's
  # first era, and every year of `Calendar.ISO`, which exports
  # no `calendar_year/3`, comes from `year_of_era/3`, so BCE
  # dates render era-relative per TR35: year -1 is "2" (with
  # era "BC"), year 0 is "1" — never a signed proleptic year
  # like "-1 BC". A partial date shows the year its days agree
  # on, and `validate_fields/3` has already asked for the
  # fields of one whose days do not, so its own year is only
  # a fallback.
  defp era_year(%{year: year}, displayed_year) do
    case displayed_year do
      {:ok, displayed} -> displayed
      {:error, fields} when is_list(fields) -> year
      {:error, _exception} = error -> error
    end
  end

  # ── Week-aligned year (Y) ──────────────────────────────────

  @doc false
  def week_aligned_year(date, 1, locale_id, options) when is_year_month(date) do
    with {:ok, {year, _week}} <- week_of_year_answer(date, locale_id, options) do
      year |> Kernel.to_string() |> apply_ns(locale_id, options, "Y")
    end
  end

  def week_aligned_year(date, 2, locale_id, options) when is_year_month(date) do
    with {:ok, {year, _week}} <- week_of_year_answer(date, locale_id, options) do
      year |> rem(100) |> pad(2) |> apply_ns(locale_id, options, "Y")
    end
  end

  # TR35 defines `YYYYY+`: any width of three or more is a minimum digit count.
  def week_aligned_year(date, count, locale_id, options)
      when is_year_month(date) and count >= 3 do
    with {:ok, {year, _week}} <- week_of_year_answer(date, locale_id, options) do
      year |> pad(count) |> apply_ns(locale_id, options, "Y")
    end
  end

  def week_aligned_year(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Extended year (u) ──────────────────────────────────────

  # TR35's extended year is one number for the year through every era of the
  # date's calendar, which the calendar answers (its `extended_year/3`): the
  # year itself in `Calendar.ISO`, whose year 0 is 1 BC, and 0 for a Julian
  # year -1, which is 1 BC too. Every length is a minimum number of digits,
  # and a year before the first is written with its sign. A partial date
  # shows the year its days agree on, as `y` does (`era_year/1`).
  @doc false
  def extended_year(%{year: year} = date, count, locale_id, options) when is_integer(year) do
    case Localize.Calendar.extended_year(date) do
      {:ok, extended} ->
        extended |> pad(count) |> apply_ns(locale_id, options, "u")

      {:error, fields} when is_list(fields) ->
        year |> pad(count) |> apply_ns(locale_id, options, "u")

      {:error, _exception} = error ->
        error
    end
  end

  def extended_year(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Cyclic year (U) ────────────────────────────────────────

  # Renders the sexagesimal cycle name (e.g. 丙午, "bing-wu") from
  # the locale's cyclic name sets for the date's calendar type.
  # Counts 1..3 select the abbreviated width, 4 wide and 5 narrow
  # per TR35. When the calendar module exports `cyclic_year/3`
  # (the Calendrical protocol, probed like `cldr_calendar_type/0`)
  # it gives the year's place in the cycle; otherwise the date's
  # year is taken as a count of years from a cycle's start. CLDR
  # keys cyclic names by cycle position 1..60, so the number reduces
  # via `amod/2` before lookup. Without a cyclic name for the year
  # and width, TR35 formats the year exactly as `y` would.
  @doc false
  def cyclic_year(%{year: year} = date, count, locale_id, options)
      when is_integer(year) and count in 1..5 do
    calendar_type = cldr_calendar_for_datetime(date)

    case cyclic_year_name(date, count, locale_id, calendar_type) do
      {:ok, name} -> name
      {:error, _no_cyclic_name} -> year(date, count, locale_id, options)
    end
  end

  def cyclic_year(_date, _count, _locale_id, _options) do
    ""
  end

  # A date may name no cyclic year, a locale may carry none for the calendar,
  # and a calendar may name none at the width asked for; the caller writes the
  # ordinary year instead.
  defp cyclic_year_name(date, count, locale_id, calendar_type) do
    with {:ok, number} <- cyclic_year_number(date),
         {:ok, cyclic_data} <-
           Localize.Calendar.cldr_calendar_data(locale_id, calendar_type, :cyclic_name_sets) do
      position = Localize.Utils.Math.amod(number, 60)
      fetch_cyclic_name(cyclic_data, cyclic_year_width(count), position)
    end
  end

  defp fetch_cyclic_name(cyclic_data, width, position) do
    case get_in(cyclic_data, [:years, :format, width, position]) do
      name when is_binary(name) -> {:ok, name}
      _absent -> {:error, :no_cyclic_name}
    end
  end

  defp cyclic_year_width(count) when count in 1..3 do
    :abbreviated
  end

  defp cyclic_year_width(4) do
    :wide
  end

  defp cyclic_year_width(5) do
    :narrow
  end

  # The cyclic year is constant through a calendar year, so a partial date
  # is asked on the first day it could be.
  defp cyclic_year_number(%{year: year} = date) do
    Localize.Calendar.ask(
      Map.get(date, :calendar, Calendar.ISO),
      :cyclic_year,
      [year, integer_or(Map.get(date, :month), 1), integer_or(Map.get(date, :day), 1)],
      "a year of the cycle",
      &is_integer/1
    )
  end

  # ── Related year (r) ───────────────────────────────────────

  # The Gregorian year in which the date's calendar year begins
  # (TR35): Chinese year 4663 began on 2026-02-17, so its related
  # year is 2026. When the calendar module exports
  # `related_gregorian_year/3` (the Calendrical protocol) it is
  # authoritative; for `Calendar.ISO` and unknown calendars the
  # date's own year is the best available value.
  @doc false
  def related_year(%{year: year} = date, count, _locale_id, _options) when is_integer(year) do
    with {:ok, related_year} <- related_year_number(date), do: pad(related_year, count)
  end

  def related_year(_date, _count, _locale_id, _options) do
    ""
  end

  # The related year is constant through a calendar year, so a partial
  # date is asked on the first day it could be.
  defp related_year_number(%{year: year} = date) do
    Localize.Calendar.ask(
      Map.get(date, :calendar, Calendar.ISO),
      :related_gregorian_year,
      [year, integer_or(Map.get(date, :month), 1), integer_or(Map.get(date, :day), 1)],
      "a Gregorian year",
      &is_integer/1
    )
  end

  # ── Quarter (Q) ────────────────────────────────────────────

  # The quarter is the calendar's answer, its `quarter_of_year/3`, which a
  # thirteen-month year or a calendar of weeks gives as its own, so it needs
  # the year as well as the month. A quarter held without them is written as
  # it is held.
  @doc false
  def quarter(date, 1, locale_id, options) when has_quarter(date) do
    with {:ok, quarter} <- Localize.Calendar.quarter_of_year(date) do
      apply_ns(quarter, locale_id, options, "Q")
    end
  end

  def quarter(date, 2, locale_id, options) when has_quarter(date) do
    with {:ok, quarter} <- Localize.Calendar.quarter_of_year(date) do
      quarter |> pad(2) |> apply_ns(locale_id, options, "Q")
    end
  end

  def quarter(date, 3, locale_id, _options) when has_quarter(date) do
    localize_part(date, :quarter, locale: locale_id, style: :abbreviated)
  end

  def quarter(date, 4, locale_id, _options) when has_quarter(date) do
    localize_part(date, :quarter, locale: locale_id, style: :wide)
  end

  def quarter(date, 5, locale_id, _options) when has_quarter(date) do
    localize_part(date, :quarter, locale: locale_id, style: :narrow)
  end

  def quarter(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Standalone Quarter (q) ─────────────────────────────────

  @doc false
  def standalone_quarter(date, 1, locale_id, options) when has_quarter(date) do
    with {:ok, quarter} <- Localize.Calendar.quarter_of_year(date) do
      apply_ns(quarter, locale_id, options, "q")
    end
  end

  def standalone_quarter(date, 2, locale_id, options) when has_quarter(date) do
    with {:ok, quarter} <- Localize.Calendar.quarter_of_year(date) do
      quarter |> pad(2) |> apply_ns(locale_id, options, "q")
    end
  end

  def standalone_quarter(date, count, locale_id, _options)
      when has_quarter(date) and count in 3..5 do
    localize_part(date, :quarter,
      locale: locale_id,
      context: :stand_alone,
      style: format_for_count(count)
    )
  end

  def standalone_quarter(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Month (M) ──────────────────────────────────────────────

  @doc false
  def month(%{month: month} = date, count, locale_id, options)
      when is_integer(month) and count in 1..2 do
    numeric_month(date, count, locale_id, options, "M")
  end

  def month(date, count, locale_id, _options) when has_month(date) and count in 3..5 do
    format = format_for_count(count)
    localize_part(date, :month, locale: locale_id, style: format)
  end

  def month(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Standalone Month (L) ───────────────────────────────────

  @doc false
  def standalone_month(%{month: month} = date, count, locale_id, options)
      when is_integer(month) and count in 1..2 do
    numeric_month(date, count, locale_id, options, "L")
  end

  def standalone_month(date, count, locale_id, _options) when has_month(date) and count in 3..5 do
    format = format_for_count(count)

    localize_part(date, :month,
      locale: locale_id,
      context: :stand_alone,
      style: format
    )
  end

  def standalone_month(_date, _count, _locale_id, _options) do
    ""
  end

  # A month's number is the one its calendar writes the date with, as
  # `written_date/3` gives it: a Hebrew common year's Adar is 6, its place in
  # the year as ICU writes it, while its name stays CLDR's.
  # A leap month is written in CLDR's numeric leap pattern where the calendar
  # has one, so the leap second month is "2bis" in `en` and "闰2" in `zh`.
  defp numeric_month(date, count, locale_id, options, field) do
    case Localize.Calendar.written_month(date) do
      {:error, _reason} = error ->
        error

      {number, :leap} ->
        number
        |> pad(count)
        |> apply_ns(locale_id, options, field)
        |> in_numeric_leap_pattern(date, locale_id)

      number when is_integer(number) ->
        number |> pad(count) |> apply_ns(locale_id, options, field)

      nil ->
        ""
    end
  end

  defp in_numeric_leap_pattern(formatted, date, locale_id) do
    case numeric_leap_pattern(date, locale_id) do
      {:ok, leap_pattern} ->
        [formatted] |> Localize.Substitution.substitute(leap_pattern) |> IO.iodata_to_binary()

      {:error, _no_numeric_leap_pattern} ->
        formatted
    end
  end

  # A locale may carry no month patterns for the calendar, and its patterns
  # may carry none for a numeric leap month.
  defp numeric_leap_pattern(date, locale_id) do
    with {:ok, patterns} <-
           Localize.Calendar.cldr_calendar_data(
             locale_id,
             cldr_calendar_for_datetime(date),
             :month_patterns
           ) do
      fetch_leap_pattern(patterns)
    end
  end

  defp fetch_leap_pattern(patterns) do
    case get_in(patterns, [:numeric, :all, :leap]) do
      [_ | _] = leap_pattern -> {:ok, leap_pattern}
      _absent -> {:error, :no_numeric_leap_pattern}
    end
  end

  defp integer_or(value, _default) when is_integer(value) do
    value
  end

  defp integer_or(_value, default) do
    default
  end

  # ── Week of Year (w) ───────────────────────────────────────

  @doc false
  def week_of_year(date, 1, locale_id, options) when is_year_month(date) do
    with {:ok, {_year, week}} <- week_of_year_answer(date, locale_id, options) do
      apply_ns(week, locale_id, options, "w")
    end
  end

  def week_of_year(date, 2, locale_id, options) when is_year_month(date) do
    with {:ok, {_year, week}} <- week_of_year_answer(date, locale_id, options) do
      week |> pad(2) |> apply_ns(locale_id, options, "w")
    end
  end

  def week_of_year(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Week of Month (W) ──────────────────────────────────────

  @doc false
  # The calendar's own week of the month, its `week_of_month/3`, and the
  # locale's for `Calendar.ISO`, which has no weeks of its own: a week is the
  # month's that holds at least the locale's fewest days of it.
  def week_of_month(date, _count, locale_id, options) when is_date(date) do
    with {:ok, {_month, week}} <-
           Localize.Calendar.week_of_month(date, week_data(locale_id, options)) do
      apply_ns(week, locale_id, options, "W")
    end
  end

  def week_of_month(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Day of Month (d) ───────────────────────────────────────

  @doc false
  def day_of_month(%{day: _} = date, 1, locale_id, options) do
    date |> Localize.Calendar.written_day() |> apply_ns(locale_id, options, "d")
  end

  def day_of_month(%{day: _} = date, 2, locale_id, options) do
    date |> Localize.Calendar.written_day() |> pad(2) |> apply_ns(locale_id, options, "d")
  end

  # CLDR 49 ordinal dates: `ddd` is the day as a date ordinal ("3rd"), from
  # the `dayOfMonths` pattern the locale's ordinal plural category selects.
  # A locale without that data formats the plain day, as CLDR asks of
  # locales that never use ordinals in dates.
  def day_of_month(%{day: _} = date, 3, locale_id, options) do
    day = Localize.Calendar.written_day(date)
    number = apply_ns(day, locale_id, options, "d")

    case ordinal_day_pattern(date, day, locale_id) do
      {:ok, pattern} -> String.replace(pattern, "{0}", number)
      :error -> number
    end
  end

  def day_of_month(_date, _count, _locale_id, _options) do
    ""
  end

  # `:error` rather than an error tuple, because the caller writes the plain
  # number for every reason a pattern is unavailable and distinguishes none of
  # them. `Localize.Locale.get/2` reports a missing locale as `{:error,
  # exception}`, so that is narrowed here rather than at the call site.
  defp ordinal_day_pattern(date, day, locale_id) do
    path = [:dates, :calendars, cldr_calendar_for_datetime(date), :day_of_months]

    with {:ok, patterns} <- fetch_abbreviated_patterns(locale_id, path),
         {:ok, category} <- fetch_ordinal_category(day, locale_id) do
      fetch_ordinal_pattern(patterns, category)
    end
  end

  defp fetch_abbreviated_patterns(locale_id, path) do
    case Localize.Locale.get(locale_id, path) do
      {:ok, %{format: %{abbreviated: patterns}}} -> {:ok, patterns}
      _absent -> :error
    end
  end

  defp fetch_ordinal_category(day, locale_id) do
    case Localize.Number.PluralRule.Ordinal.plural_rule(day, locale_id) do
      category when is_atom(category) -> {:ok, category}
      _none -> :error
    end
  end

  defp fetch_ordinal_pattern(patterns, category) do
    case Map.get(patterns, category, patterns[:other]) do
      pattern when is_binary(pattern) -> {:ok, pattern}
      _absent -> :error
    end
  end

  # ── Day of Year (D) ────────────────────────────────────────

  @doc false
  def day_of_year(date, count, locale_id, options) when is_date(date) do
    with {:ok, doy} <- compute_day_of_year(date) do
      doy =
        if count == 1 do
          doy
        else
          pad(doy, count)
        end

      apply_ns(doy, locale_id, options, "D")
    end
  end

  def day_of_year(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Day of Week in Month (F) ───────────────────────────────

  @doc false
  def day_of_week_in_month(%{day: day}, _count, locale_id, options) do
    (div(day - 1, 7) + 1) |> apply_ns(locale_id, options, "F")
  end

  def day_of_week_in_month(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Modified Julian day (g) ────────────────────────────────
  #
  # TR35 `g` numbers days continuously, demarcated at local midnight. Its
  # example value, 2451334, is a Julian day number, which is also what ICU
  # renders: the proleptic Gregorian day count from 0000-01-01 plus
  # 1,721,060.

  @doc false
  def modified_julian_day(date, count, locale_id, options) when is_date(date) do
    (iso_days(date) + @julian_day_of_iso_epoch)
    |> pad(count)
    |> apply_ns(locale_id, options, "g")
  end

  def modified_julian_day(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Day Name (E) ───────────────────────────────────────────

  @doc false
  def day_name(date, count, locale_id, _options) when has_weekday(date) do
    localize_part(date, :day_of_week, locale: locale_id, style: format_for_count(count))
  end

  def day_name(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Day of Week number (e) ─────────────────────────────────

  @doc false
  def day_of_week(date, 1, locale_id, options) when has_weekday(date) do
    with {:ok, day} <- local_day(date, locale_id, options),
         do: apply_ns(day, locale_id, options, "e")
  end

  def day_of_week(date, 2, locale_id, options) when has_weekday(date) do
    with {:ok, day} <- local_day(date, locale_id, options) do
      day |> pad(2) |> apply_ns(locale_id, options, "e")
    end
  end

  def day_of_week(date, count, locale_id, options) when has_weekday(date) and count in 3..6 do
    day_name(date, count, locale_id, options)
  end

  def day_of_week(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Standalone Day of Week (c) ─────────────────────────────

  @doc false
  # TR35 gives `c` and `cc` the same form, one digit; unlike `ee`, `cc`
  # is not zero-padded.
  def standalone_day_of_week(date, count, locale_id, options)
      when has_weekday(date) and count in 1..2 do
    with {:ok, day} <- local_day(date, locale_id, options),
         do: apply_ns(day, locale_id, options, "c")
  end

  def standalone_day_of_week(date, count, locale_id, _options)
      when has_weekday(date) and count in 3..6 do
    format = format_for_count(count)

    localize_part(date, :day_of_week,
      locale: locale_id,
      context: :stand_alone,
      style: format
    )
  end

  def standalone_day_of_week(_date, _count, _locale_id, _options) do
    ""
  end

  # ── Period AM/PM (a) ───────────────────────────────────────

  @doc false
  # AM/PM depends only on `:hour`, so accept any map that has an hour
  # (partial times like `%{hour: 14}` still produce a correct marker).
  def period_am_pm(%{hour: _} = time, count, locale_id, options) do
    format = am_pm_width(count)

    localize_part(time, :day_period,
      locale: locale_id,
      style: format,
      day_period: options[:day_period]
    )
  end

  def period_am_pm(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Period noon/midnight (b) ───────────────────────────────

  @doc false
  # TR35 `b`: am, pm, noon, midnight. The exact-point (`at`) rules
  # from the locale's day-period rule set select noon/midnight; any
  # other time renders as AM/PM. A time is judged at the precision its
  # pattern shows: "h b" renders 12:05 as "12 noon", and "h:mm b" renders
  # it as "12:05 PM". TR35: "If rounding is done—including the rounding
  # done by the time format—then it needs to be done before the dayperiod
  # is computed, so that the correct format is shown."
  def period_noon_midnight(time, count, locale_id, options) when is_time(time) do
    minutes = displayed_minutes_of_day(time, options)

    case day_period(locale_id, count, &at_period(&1, minutes)) do
      {:ok, name} -> name
      {:error, _no_period_name} -> period_am_pm(time, count, locale_id, options)
    end
  end

  def period_noon_midnight(_time, _count, _locale_id, _options) do
    ""
  end

  # The localized name of the day period `choose` picks out of the locale's
  # rules. A locale may carry no day-period rules, its rules may name no
  # period at the time, and a period may have no name at the width asked for;
  # each is a reason for the caller to fall back to AM/PM.
  defp day_period(locale_id, count, choose) do
    with {:ok, rules} <- fetch_day_period_rules(locale_id),
         {:ok, period} <- fetch_period(rules, choose) do
      fetch_period_name(period, count, locale_id)
    end
  end

  defp fetch_day_period_rules(locale_id) do
    case day_period_rules(locale_id) do
      rules when is_map(rules) -> {:ok, rules}
      _none -> {:error, :no_day_period_rules}
    end
  end

  defp fetch_period(rules, choose) do
    case choose.(rules) do
      nil -> {:error, :no_period_at_time}
      period -> {:ok, period}
    end
  end

  defp fetch_period_name(period, count, locale_id) do
    case day_period_name(period, day_period_width(count), locale_id) do
      name when is_binary(name) -> {:ok, name}
      _none -> {:error, :no_period_name}
    end
  end

  # ── Flexible period (B) ────────────────────────────────────

  @doc false
  # TR35 `B`: flexible day periods ("in the morning", "noon"). Exact
  # (`at`) rules take precedence, judged at the precision the pattern
  # shows as for `b`, then the from/before range the time falls in.
  # Locales without day-period rules, and periods without a localized
  # name, fall back to AM/PM.
  def period_flex(time, count, locale_id, options) when is_time(time) do
    choose = fn rules ->
      at_period(rules, displayed_minutes_of_day(time, options)) ||
        flex_period(rules, minutes_of_day(time))
    end

    case day_period(locale_id, count, choose) do
      {:ok, name} -> name
      {:error, _no_period_name} -> period_am_pm(time, count, locale_id, options)
    end
  end

  def period_flex(_time, _count, _locale_id, _options) do
    ""
  end

  defp minutes_of_day(%{hour: hour} = time) do
    hour * 60 + Map.get(time, :minute, 0)
  end

  # The minute of the day at the precision the pattern shows: a pattern of
  # hours alone shows 12:05 as 12:00. A pattern that shows seconds shows an
  # exact minute only when the second is zero, so otherwise `nil` matches no
  # `at` rule. With no precision given, as when a handler is called
  # directly, the minute is shown.
  defp displayed_minutes_of_day(%{hour: hour} = time, options) do
    case options[:displayed_precision] do
      :hour ->
        hour * 60

      :second ->
        if Map.get(time, :second, 0) == 0 do
          minutes_of_day(time)
        end

      _minute ->
        minutes_of_day(time)
    end
  end

  # The finest time field a pattern shows, the precision `b` and `B` judge
  # noon and midnight at.
  defp displayed_precision(handlers) do
    cond do
      Enum.any?(handlers, &(&1 in [:second, :fractional_second, :millisecond])) -> :second
      :minute in handlers -> :minute
      true -> :hour
    end
  end

  defp day_period_rules(locale_id) do
    Localize.SupplementalData.day_period_rules(locale_id)
  end

  defp at_period(rules, minutes) do
    Enum.find_value(rules, fn
      {period, %{at: at}} when at == minutes -> period
      _ -> nil
    end)
  end

  defp flex_period(rules, minutes) do
    Enum.find_value(rules, fn
      {period, %{from: from, before: before}} when from <= before ->
        if minutes >= from and minutes < before do
          period
        end

      # Ranges that wrap midnight (e.g. night from 23:00 before 04:00).
      {period, %{from: from, before: before}} ->
        if minutes >= from or minutes < before do
          period
        end

      _ ->
        nil
    end)
  end

  # TR35's day period widths.
  defp am_pm_width(count) when count in 1..3 do
    :abbreviated
  end

  defp am_pm_width(4) do
    :wide
  end

  defp am_pm_width(5) do
    :narrow
  end

  defp day_period_width(count) when count in 1..3 do
    :abbreviated
  end

  defp day_period_width(4) do
    :wide
  end

  defp day_period_width(5) do
    :narrow
  end

  # The localized name for a day period at the requested width,
  # falling back through abbreviated and wide before giving up (the
  # caller then renders AM/PM instead).
  defp day_period_name(period, width, locale_id) do
    case Localize.Calendar.cldr_calendar_data(locale_id, :gregorian, :day_periods) do
      {:ok, day_periods} ->
        names = Map.get(day_periods, :format, %{})

        Enum.find_value([width, :abbreviated, :wide], fn w ->
          names |> Map.get(w, %{}) |> Map.get(period)
        end)

      _ ->
        nil
    end
  end

  # ── Hour 1-12 (h) ─────────────────────────────────────────

  @doc false
  def h12(%{hour: hour}, 1, locale_id, options) do
    h = rem(hour, 12)

    h =
      if h == 0 do
        12
      else
        h
      end

    apply_ns(h, locale_id, options, "h")
  end

  def h12(%{hour: hour}, count, locale_id, options) do
    h = rem(hour, 12)

    h =
      if h == 0 do
        12
      else
        h
      end

    h |> pad(count) |> apply_ns(locale_id, options, "h")
  end

  def h12(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Hour 0-11 (K) ─────────────────────────────────────────

  @doc false
  def h11(%{hour: hour}, 1, locale_id, options) do
    rem(hour, 12) |> apply_ns(locale_id, options, "K")
  end

  def h11(%{hour: hour}, count, locale_id, options) do
    rem(hour, 12) |> pad(count) |> apply_ns(locale_id, options, "K")
  end

  def h11(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Hour 0-23 (H) ─────────────────────────────────────────

  @doc false
  def h23(%{hour: hour}, 1, locale_id, options) do
    apply_ns(hour, locale_id, options, "H")
  end

  def h23(%{hour: hour}, count, locale_id, options) do
    hour |> pad(count) |> apply_ns(locale_id, options, "H")
  end

  def h23(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Hour 1-24 (k) ─────────────────────────────────────────

  @doc false
  def h24(%{hour: hour}, 1, locale_id, options) do
    h =
      if hour == 0 do
        24
      else
        hour
      end

    apply_ns(h, locale_id, options, "k")
  end

  def h24(%{hour: hour}, count, locale_id, options) do
    h =
      if hour == 0 do
        24
      else
        hour
      end

    h |> pad(count) |> apply_ns(locale_id, options, "k")
  end

  def h24(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Minute (m) ─────────────────────────────────────────────

  @doc false
  def minute(%{minute: minute}, 1, locale_id, options) do
    apply_ns(minute, locale_id, options, "m")
  end

  def minute(%{minute: minute}, count, locale_id, options) do
    minute |> pad(count) |> apply_ns(locale_id, options, "m")
  end

  def minute(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Second (s) ─────────────────────────────────────────────

  @doc false
  def second(%{second: second}, 1, locale_id, options) do
    apply_ns(second, locale_id, options, "s")
  end

  def second(%{second: second}, count, locale_id, options) do
    second |> pad(count) |> apply_ns(locale_id, options, "s")
  end

  def second(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Fractional Second (S) ──────────────────────────────────

  @doc false
  # TR35: the fraction is truncated, or zero-padded, to exactly as many
  # digits as the field has letters, whatever precision the value carries.
  def fractional_second(%{microsecond: {microsecond, _precision}}, count, locale_id, options) do
    microsecond
    |> pad(6)
    |> String.pad_trailing(count, "0")
    |> String.slice(0, count)
    |> apply_ns(locale_id, options, "S")
  end

  def fractional_second(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Decimal separator between seconds and fractional ───────

  # TR35: the separator between seconds and fractional seconds is
  # the locale's decimal separator, from the default number system.
  @doc false
  def decimal_separator(_datetime, _count, locale_id, _options) do
    case locale_decimal_separator(locale_id) do
      {:ok, separator} -> separator
      {:error, _no_symbol_data} -> "."
    end
  end

  # A locale may carry no number systems or symbols, and its decimal symbol may
  # be absent or of an unexpected shape; the caller writes "." instead.
  defp locale_decimal_separator(locale_id) do
    with {:ok, %{default: default_system}} <-
           Localize.Number.System.number_systems_for(locale_id),
         {:ok, %{decimal: decimal}} <-
           Localize.Number.Symbol.number_symbols_for(locale_id, default_system) do
      fetch_standard_separator(decimal)
    end
  end

  defp fetch_standard_separator(decimal) do
    case standard_separator(decimal) do
      separator when is_binary(separator) -> {:ok, separator}
      _absent -> {:error, :no_decimal_separator}
    end
  end

  defp standard_separator(%{standard: separator}) do
    separator
  end

  defp standard_separator(separator) when is_binary(separator) do
    separator
  end

  defp standard_separator(_other) do
    nil
  end

  # ── Millisecond (A) ────────────────────────────────────────

  @doc false
  def millisecond(%{hour: h, minute: m, second: s} = time, count, locale_id, options) do
    ms = (h * 3600 + m * 60 + s) * 1000

    ms =
      case Map.get(time, :microsecond) do
        {us, _} -> ms + div(us, 1000)
        _ -> ms
      end

    ms |> pad(count) |> apply_ns(locale_id, options, "A")
  end

  def millisecond(_time, _count, _locale_id, _options) do
    ""
  end

  # ── Date placeholder {1} ───────────────────────────────────

  @doc false
  def date(datetime, _count, locale_id, options) when is_date(datetime) do
    with {:ok, pattern, options} <- date_placeholder(datetime, locale_id, options),
         {:ok, formatted} <- format(datetime, pattern, locale_id, options) do
      formatted
    end
  end

  def date(_datetime, _count, _locale_id, _options) do
    ""
  end

  # ── Time placeholder {0} ───────────────────────────────────

  @doc false
  def time(datetime, _count, locale_id, options) when is_time(datetime) do
    with {:ok, pattern} <- placeholder_pattern(:time, datetime, locale_id, options),
         {:ok, formatted} <- format(datetime, pattern, locale_id, options) do
      formatted
    end
  end

  def time(_datetime, _count, _locale_id, _options) do
    ""
  end

  # The CLDR calendar a datetime's calendar names its fields from.
  defp cldr_calendar_for_datetime(datetime) when is_map(datetime) do
    Localize.Calendar.date_calendar_type(datetime)
  end

  defp cldr_calendar_for_datetime(_datetime) do
    :gregorian
  end

  # Pulls the `:prefer` option (consumed by
  # `Localize.DateTime.Format.resolve_variant/2`) out of the
  # formatter's option bag, which may be a keyword list or a map.
  defp variant_options(options) do
    case fetch_option(options, :prefer) do
      {:ok, value} -> [prefer: value]
      :error -> []
    end
  end

  defp fetch_option(options, key) when is_list(options) do
    Keyword.fetch(options, key)
  end

  defp fetch_option(options, key) when is_map(options) do
    Map.fetch(options, key)
  end

  # ── Timezone symbols ─────────────────────────────────────

  alias Localize.DateTime.Timezone

  # z (1-3): Short specific non-location (e.g., "EST")
  # z (4):   Long specific non-location (e.g., "Eastern Standard Time")
  @doc false
  def zone_short(%{time_zone: _} = datetime, count, locale_id, options) when count in 1..3 do
    case Timezone.non_location_format(datetime, locale_id,
           format: :short,
           type: :specific,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def zone_short(%{time_zone: _} = datetime, 4, locale_id, options) do
    case Timezone.non_location_format(datetime, locale_id,
           format: :long,
           type: :specific,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def zone_short(%{utc_offset: _} = datetime, count, locale_id, options) do
    format =
      if count in 1..3 do
        :short
      else
        :long
      end

    case Timezone.gmt_format(datetime, locale_id,
           format: format,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def zone_short(_datetime, _count, _locale_id, _options) do
    ""
  end

  # The numbering system whose digits write a localized GMT offset: that of
  # every other numeric field, the locale's own unless `-u-nu-` or the
  # `:number_system` option names another. No system recorded is 0 to 9,
  # as the other fields write.
  defp zone_number_system(options) do
    fetch_override(options, "all") || :latn
  end

  # Z (1-3): ISO 8601 basic format (+0500), with the seconds of an offset
  #          that has them (-075258): TR35 makes it "equivalent to the
  #          "xxxx" specifier"
  # Z (4):   Localized GMT format (GMT+05:00)
  # Z (5):   ISO 8601 extended with Z for zero (+05:00 or Z)
  @doc false
  def zone_basic(datetime, count, _locale_id, _options)
      when has_zone(datetime) and count in 1..3 do
    with {:ok, result} <-
           Timezone.iso_format(datetime, format: :full, type: :basic, z_for_zero: false) do
      result
    end
  end

  # TR35 groups `ZZZZ` with `O+` as the localized GMT formats: CLDR renders
  # `Etc/GMT` as "GMT+0" for `O` and "GMT+00:00" here.
  def zone_basic(datetime, 4, locale_id, options) when has_zone(datetime) do
    case Timezone.gmt_format(datetime, locale_id,
           format: :long,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def zone_basic(datetime, 5, _locale_id, _options) when has_zone(datetime) do
    with {:ok, result} <-
           Timezone.iso_format(datetime, format: :full, type: :extended, z_for_zero: true) do
      result
    end
  end

  def zone_basic(_datetime, _count, _locale_id, _options) do
    ""
  end

  # O (1): Short localized GMT (GMT+1)
  # O (4): Long localized GMT (GMT+01:00)
  @doc false
  def zone_gmt(datetime, 1, locale_id, options) when has_zone(datetime) do
    case Timezone.gmt_format(datetime, locale_id,
           format: :short,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def zone_gmt(datetime, 4, locale_id, options) when has_zone(datetime) do
    case Timezone.gmt_format(datetime, locale_id,
           format: :long,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def zone_gmt(_datetime, _count, _locale_id, _options) do
    ""
  end

  # v (1): Short generic non-location (e.g., "ET")
  # v (4): Long generic non-location (e.g., "Eastern Time")
  @doc false
  def generic_non_location(%{time_zone: _} = datetime, count, locale_id, options) do
    format =
      if count == 1 do
        :short
      else
        :long
      end

    case Timezone.non_location_format(datetime, locale_id,
           format: format,
           type: :generic,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def generic_non_location(datetime, _count, locale_id, options) when has_zone(datetime) do
    case Timezone.gmt_format(datetime, locale_id, number_system: zone_number_system(options)) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def generic_non_location(_datetime, _count, _locale_id, _options) do
    ""
  end

  # V (1-4): Zone ID and location formats
  @doc false
  # `V` is the BCP 47 short timezone identifier, not the IANA name: TR35
  # repurposed this symbol in CLDR 23 and it has meant the short ID since.
  def specific_non_location(%{time_zone: tz} = _datetime, 1, _locale_id, _options)
      when is_binary(tz) do
    Timezone.short_zone_id(tz)
  end

  def specific_non_location(%{time_zone: tz} = _datetime, 2, _locale_id, _options)
      when is_binary(tz) do
    tz
  end

  # `VVV` is the bare exemplar city, without the `regionFormat` wrapper that
  # `VVVV` applies. TR35 falls back to the localized exemplar city of the
  # special zone `Etc/Unknown` ("Unknown Location" in `en`), which is what an
  # `Etc/` zone, naming no place, renders.
  def specific_non_location(%{time_zone: tz} = _datetime, 3, locale_id, _options)
      when is_binary(tz) do
    case Timezone.location_exemplar_city(tz, locale_id) do
      {:ok, city} ->
        city

      _no_city ->
        case Timezone.exemplar_city(@unknown_zone, locale_id) do
          {:ok, city} -> city
          _no_unknown_city -> ""
        end
    end
  end

  # `VVVV` is TR35's *generic location format*: the zone's exemplar city
  # substituted into the locale's `regionFormat`, so `Australia/Adelaide` in
  # `en` is "Adelaide Time". It falls back to the localized GMT format for a
  # zone that has no city of its own, which is how `Etc/GMT` reaches
  # "GMT+00:00" — and which is what this clause did for every zone.
  def specific_non_location(%{time_zone: tz} = datetime, 4, locale_id, options)
      when has_zone(datetime) do
    case Timezone.generic_location_format(tz, locale_id) do
      {:ok, result} ->
        result

      :error ->
        # TR35 makes this the long localized GMT format (`OOOO`), which always
        # carries an explicit offset — hence "GMT+00:00", matching the
        # `location` zoneStyle rows of
        # test/support/data/date_time_formatting.json.
        case Timezone.gmt_format(datetime, locale_id,
               format: :long,
               number_system: zone_number_system(options)
             ) do
          {:ok, result} -> result
          _no_gmt_format -> ""
        end
    end
  end

  def specific_non_location(datetime, count, locale_id, options) when has_zone(datetime) do
    format =
      if count in 1..3 do
        :short
      else
        :long
      end

    case Timezone.gmt_format(datetime, locale_id,
           format: format,
           number_system: zone_number_system(options)
         ) do
      {:ok, result} -> result
      _ -> ""
    end
  end

  def specific_non_location(_datetime, _count, _locale_id, _options) do
    ""
  end

  # X (1-5): ISO 8601 with Z for zero offset
  @doc false
  def zone_iso_z(datetime, count, _locale_id, _options) when has_zone(datetime) do
    {format, type} = iso_format_for_count(count)

    with {:ok, result} <-
           Timezone.iso_format(datetime, format: format, type: type, z_for_zero: true) do
      result
    end
  end

  def zone_iso_z(_datetime, _count, _locale_id, _options) do
    ""
  end

  # x (1-5): ISO 8601 without Z for zero offset
  @doc false
  def zone_iso(datetime, count, _locale_id, _options) when has_zone(datetime) do
    {format, type} = iso_format_for_count(count)

    with {:ok, result} <-
           Timezone.iso_format(datetime, format: format, type: type, z_for_zero: false) do
      result
    end
  end

  def zone_iso(_datetime, _count, _locale_id, _options) do
    ""
  end

  defp iso_format_for_count(1) do
    {:short, :basic}
  end

  defp iso_format_for_count(2) do
    {:long, :basic}
  end

  defp iso_format_for_count(3) do
    {:long, :extended}
  end

  defp iso_format_for_count(4) do
    {:full, :basic}
  end

  defp iso_format_for_count(5) do
    {:full, :extended}
  end

  # ── Calendar derivation helpers ────────────────────────────

  # The week of the year and the year it belongs to. A calendar's weeks are
  # its own, its `week_of_year/3`: a calendar of weeks', or one that numbers
  # them from 1 January. `Calendar.ISO` has no weeks of its own, so its weeks
  # are the locale's, as TR35 numbers them (`Localize.Calendar.week_of_year/2`).
  defp week_of_year_answer(date, locale_id, options) do
    Localize.Calendar.week_of_year(date, week_data(locale_id, options))
  end

  # The locale's week data, its first day of the week and the fewest days of
  # a year that its week 1 holds, from the locale as it was given, so that a
  # `-u-fw-` first day and a `-u-rg-` region count. A format resolves it
  # once, for the fields that read it (`with_week_data/3`).
  defp week_data(locale_id, options) do
    case options do
      %{week_data: week_data} -> week_data
      _unresolved -> Localize.DateTime.Week.config(options[:locale] || locale_id)
    end
  end

  defp with_week_data(options, %{week_data?: true}, locale_id) do
    Map.put(options, :week_data, Localize.DateTime.Week.config(options[:locale] || locale_id))
  end

  defp with_week_data(options, _plan, _locale_id) do
    Map.delete(options, :week_data)
  end

  # The fields that read the locale's week data: the week-based year and the
  # weeks, which are the locale's for a `Calendar.ISO` date, and the day of
  # the week as a number, which is not read for its name.
  defp reads_week_data?({handler, _line, _count})
       when handler in [:week_aligned_year, :week_of_year, :week_of_month] do
    true
  end

  defp reads_week_data?({handler, _line, count})
       when handler in [:day_of_week, :standalone_day_of_week] do
    count in 1..2
  end

  defp reads_week_data?(_token) do
    false
  end

  defp compute_day_of_year(%{year: year, month: month, day: day} = date) do
    Localize.Calendar.ask(
      Map.get(date, :calendar, Calendar.ISO),
      :day_of_year,
      [year, month, day],
      "a day of the year",
      &is_integer/1
    )
  end

  # The numeric `e` and `c` fields count from the locale's first day of
  # the week, per TR35, so Saturday is 7 in `en` and 6 in `de`. The day is
  # the date's calendar's answer; a map without a calendar is an ISO date.
  defp local_day(date, locale_id, options) do
    {first_day, _min_days} = week_data(locale_id, options)

    with {:ok, day} <- Localize.Calendar.day_of_week(date) do
      {:ok, Localize.DateTime.Week.local_day_of_week(day, first_day)}
    end
  end

  # Days since 0000-01-01 in the proleptic Gregorian calendar, through the
  # date's own calendar; a bare map is taken as Gregorian.
  defp iso_days(%{year: year, month: month, day: day, calendar: calendar}) do
    {days, _day_fraction} = calendar.naive_datetime_to_iso_days(year, month, day, 0, 0, 0, {0, 0})
    days
  end

  defp iso_days(%{year: year, month: month, day: day}) do
    {days, _day_fraction} =
      Calendar.ISO.naive_datetime_to_iso_days(year, month, day, 0, 0, 0, {0, 0})

    days
  end

  # ── General helpers ────────────────────────────────────────

  defp format_for_count(count) do
    case count do
      n when n in 1..3 -> :abbreviated
      4 -> :wide
      5 -> :narrow
      6 -> :short
    end
  end

  defp pad(integer, 2) when is_integer(integer) and integer >= 10 do
    Integer.to_string(integer)
  end

  defp pad(integer, n) when is_integer(integer) and integer >= 0 do
    str = Integer.to_string(integer)
    padding = n - byte_size(str)

    if padding <= 0 do
      str
    else
      String.duplicate("0", padding) <> str
    end
  end

  defp pad(integer, n) when is_integer(integer) and integer < 0 do
    "-" <> pad(abs(integer), n)
  end

  defp pad(string, n) when is_binary(string) do
    len = String.length(string)

    if len >= n do
      string
    else
      String.duplicate("0", n - len) <> string
    end
  end
end
