defmodule Localize.Interval do
  @moduledoc """
  Formats date and time intervals as localized strings.

  Interval formats produce strings like "Jan 10 – 12, 2008" from
  two dates, rather than repeating "Jan 10, 2008 – Jan 12, 2008".
  The format is selected based on the greatest calendar field
  difference between the start and end values.

  An interval is formatted with the formats of its endpoints' calendar: its interval patterns, its date and time formats, and the date-time pattern joining a date to a time range. Both endpoints must therefore be in the same calendar.

  An interval writes the fields its format names and no others, as TR35's interval algorithm has it. Two values alike in every field the format writes are written once; two that differ in a field it writes take CLDR's interval pattern for their greatest difference; and where there is no such pattern, as where they differ in a year, a month or an era the format does not write, each is written with the format around the locale's fallback pattern. An era is a field like any other: `format: :GyMMMd` writes "Dec 31, 1 BC – Jan 1, 1 AD", and a format without an era writes none.

  The two values are written in the order the locale's interval fallback pattern states, which TR35 makes the order of every interval pattern: the earlier first in every locale but one of CLDR 49. `kek`'s Gregorian pattern is "{1} – {0}", so it writes the later value first.

  """

  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  # Locale-independent skeletons for the non-default `:fields`
  # options. The default `:date` selection is resolved per-locale from
  # `Localize.DateTime.Format.date_formats/1` (see `resolve_fields/3`)
  # so date intervals follow the same conventions single
  # `Localize.Date.to_string/2` does for the same `:format`.
  @field_skeletons %{
    month: %{full: :MMM, long: :MMM, medium: :MMM, short: :M},
    month_and_day: %{full: :MMMEd, long: :MMMEd, medium: :MMMd, short: :Md},
    year_and_month: %{full: :yMMMM, long: :yMMMM, medium: :yMMM, short: :yM}
  }

  @default_fields :date
  @default_format :medium

  # The fields of a date, largest first. A date holds any of them, and a
  # whole date the year, the month and the day. A quarter and a day of the
  # week held without a whole date are a date's fields too ("Q1 – Q3",
  # "Mon – Fri").
  @date_fields [:year, :month, :day]
  @held_date_fields [:year, :quarter, :month, :day_of_week, :day]

  # The units two values can differ in, a date's and a time's, largest
  # first, and the pattern symbols that write a time zone.
  @date_units [:era, :year, :month, :day]
  @time_units [:am_pm, :hour, :minute, :second]
  @zone_symbols ~w(z Z O v V x X)

  # TR35 joins an interval's date and time with the standard date-time
  # pattern ("March 15, 3:00 – 5:00 PM"), where a single date and time takes
  # the "at" pattern by default.
  @interval_style :default

  # Units from largest to smallest. AM/PM sits above the hour: two times on
  # either side of noon differ in it first. The era sits above the year, as
  # CLDR's items give `G` a pattern beside `y`'s: it changes with the year
  # in most calendars but mid-year in the Japanese one, whose years count
  # from each era.
  @unit_order [:era, :year, :month, :day, :am_pm, :hour, :minute, :second]

  # The pattern symbols that display each unit. A 12-hour hour displays the
  # day period too. A week is smaller than a year and is held by no field of
  # its own, so it ranks with the day, the smallest unit of a date.
  @unit_symbols [
    era: ~w(G),
    year: ~w(y Y u U r),
    month: ~w(M L Q q),
    day: ~w(d D F g E e c w W),
    am_pm: ~w(a b B h K),
    hour: ~w(h H K k j J C),
    minute: ~w(m),
    second: ~w(s S A)
  ]

  # The comparison field that writes each unit of a date as a number: the
  # day and the month its calendar writes it with, and its extended year.
  @numbered_fields %{day: "d", month: "M", year: "u"}

  # Each date field a pattern writes, at the width that tells its every
  # value apart: a number for a month, a quarter or a weekday, whose narrow
  # names are shared ("J" is January, June and July), and an era's full
  # name. A year's place in the sixty-year cycle, which `y` and `U` write in
  # a calendar of cyclic years, is shared by years sixty apart, so a year
  # is compared by its number through every cycle as well, `u`.
  @comparison_fields %{
    "G" => "GGGG",
    "y" => ~w(y u),
    "Y" => "Y",
    "u" => "u",
    "U" => ~w(U u),
    "r" => "r",
    "Q" => "Q",
    "q" => "Q",
    "M" => "M",
    "L" => "M",
    "w" => "w",
    "W" => "W",
    "d" => "d",
    "D" => "D",
    "F" => "F",
    "g" => "g",
    "E" => "e",
    "e" => "e",
    "c" => "e"
  }

  @doc """
  Formats an interval between two dates, times or datetimes as a localized string.

  ### Arguments

  * `from` is the start of the interval: a `t:Date.t/0`, `t:Time.t/0`, `t:NaiveDateTime.t/0` or `t:DateTime.t/0`, or a map with their fields, or `nil` for an interval open at its start. A date's map may hold only some of its `:year`, `:month` and `:day`.

  * `to` is the end of the interval, of the same kind as `from`, or `nil` for an interval open at its end.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is `:en`.

  * `:format` is a standard format, `:short`, `:medium`, `:long` or `:full`, a skeleton such as `:yMMMEd` or `:yMMMdHm`, given as an atom or as text (`{:skeleton, "yMMMEd"}`, which makes no atom), or a pattern such as `"d MMM y"`. The default is `:medium`. A skeleton selects CLDR's interval format for its fields, as CLDR keys them, so it can name a format no standard format reaches. A pattern names no interval format, so both endpoints are formatted with it around the locale's interval fallback pattern. A datetime interval's skeleton is split into its date and time fields, as TR35's interval algorithm separates them: on one day the date is written once and the times as a range where CLDR has an interval format for the time fields, a skeleton of time fields alone writes only the times, and a skeleton of date fields alone formats the dates as a date interval does. CLDR has no interval format with seconds, so at a format that writes them, `:medium`, `:long` and `:full` among them, two times of one day are each written whole around the fallback pattern, as the algorithm's last step has it: "Jun 15, 2026, 10:00:00 – Jun 15, 2026, 14:30:00". A date in a calendar of weeks, such as `Calendrical.ISOWeek`, is written at a standard format in the calendar's own notation, so an interval of its dates is both dates around the fallback pattern: "2026-W25-2 – 2026-W27-1". A skeleton's month is such a date's week and its day the weekday, which no interval format is keyed by, so its interval is both dates in full too: "Tue, week 25 of 2026 – Mon, week 26 of 2026".

  * `:date_format` and `:time_format` choose the date and the time half of a datetime interval separately, each a standard format, a skeleton (an atom or `{:skeleton, text}`) or a pattern. `:date_format` is a date interval's format too, and `:time_format` a time interval's.

  * `:fields` selects *which* date fields a date interval shows with a standard `:format`: `:date` (the whole date, the default), `:month`, `:month_and_day`, or `:year_and_month`. See `known_fields/0`.

  * `:style` is the pattern joining a datetime interval's date and time: `:default`, the locale's standard date-time pattern, which TR35 says an interval takes ("June 15, 2026, 10:00 – 14:30"), or `:at`, the "at time" pattern a single date and time takes by default in `Localize.DateTime.to_string/2`. The default is `:default`.

  * `:numeric_date_separator` and `:numeric_time_separator` are
    strings replacing the locale's own separators in the rendered
    pattern, as they do on `Localize.Date.to_string/2`. A separator
    the pattern merges with neighbouring literal text is left alone
    — fi's day-differing interval pattern is `"d.–d.M.y"`, whose
    first separator carries the range dash — so an interval may
    substitute one endpoint and not the other.

  With a standard format the two are independent axes: `:fields` chooses which fields appear, `:format` chooses how wide they are rendered. So `fields: :year_and_month` renders the two months against a single year either way — numerically for `format: :short` ("1/2022" … "3/2022") and spelled out for `format: :long` ("January" … "March 2022").

  At a standard format an interval's dates and times have the fields of the pattern the single value is written with, at the pattern's widths, so they read as `Localize.Date.to_string/2` and `Localize.Time.to_string/2` write one alone: `vi`'s short date is "1/4/23" and its interval "1/4/23 – 10/4/23", and a locale whose short time is 24-hour writes a 24-hour range. The order and the text between the fields are those of CLDR's interval format for those fields.

  Endpoints that differ in no field the interval shows are formatted once: whole dates in the requested standard format, exactly as `Localize.Date.to_string/2` renders them. A date interval's fields are compared as its format writes them, so a week (`:yw`) or a quarter (`:yQQQ`) is one field whatever months and days it spans: 15 June to 20 July 2026 is "week 25 of 2026 – week 30 of 2026", and 15 to 17 June "week 25 of 2026". Nothing is added to a skeleton: two dates that differ in a month or a year it does not write are each written with it around the fallback pattern, `format: :MMMd` from 28 December to 3 January being "Dec 28 – Jan 3", and the same day of two years is that day once, "Jun 15". A date and a time are compared the same way: two days of June at 10:00 are "Jun 2026, 10:00" at `:yMMMHm`, and at two times of day both are written in full.

  Dates that hold only some of their fields, two months or a month and a day each, take at a standard format CLDR's interval format for the fields they hold, as `Localize.Date.to_string/2` writes each alone: `%{month: 6}` to `%{month: 8}` is "Jun – Aug". One format writes both endpoints, so they must hold the same fields. A skeleton, a `:fields` selection or a pattern is used as it is given.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` on failure, including endpoints in different calendars and dates that hold different fields.

  ### Examples

      iex> Localize.Interval.to_string(~D[2022-04-22], ~D[2022-04-25], locale: :en)
      {:ok, "Apr 22 – 25, 2022"}

      iex> Localize.Interval.to_string(~D[2026-06-15], ~D[2026-06-18], format: :yMMMEd, locale: :en)
      {:ok, "Mon, Jun 15 – Thu, Jun 18, 2026"}

      iex> Localize.Interval.to_string(%{month: 6, day: 15}, %{month: 6, day: 20}, locale: :en)
      {:ok, "Jun 15 – 20"}

      iex> Localize.Interval.to_string(~N[2026-06-15 10:00:00], ~N[2026-06-15 14:30:00],
      ...>   format: :yMMMdHm,
      ...>   locale: :en
      ...> )
      {:ok, "Jun 15, 2026, 10:00 – 14:30"}

      iex> Localize.Interval.to_string(~N[2026-06-15 10:00:00], ~N[2026-06-15 14:30:00],
      ...>   format: :Hm,
      ...>   locale: :en
      ...> )
      {:ok, "10:00 – 14:30"}

      iex> Localize.Interval.to_string(~N[2026-06-15 10:00:00], ~N[2026-06-15 14:30:00],
      ...>   format: :yMMMdHms,
      ...>   locale: :en
      ...> )
      {:ok, "Jun 15, 2026, 10:00:00 – Jun 15, 2026, 14:30:00"}

  """
  @spec to_string(map() | nil, map() | nil, Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def to_string(from, to, options \\ [])

  def to_string(nil, nil, options) when is_keyword_list(options) do
    {:error, Localize.DateTimeInvalidInputError.exception(type: :datetime)}
  end

  def to_string(nil, to, options) when not is_nil(to) and is_keyword_list(options) do
    format_open_interval(to, :open_start, options)
  end

  def to_string(from, nil, options) when not is_nil(from) and is_keyword_list(options) do
    format_open_interval(from, :open_end, options)
  end

  def to_string(from, to, options) when is_keyword_list(options) do
    format_closed_interval(from, to, options, :string)
  end

  def to_string(_from, _to, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  @doc """
  Formats a date, time, or datetime interval into typed parts, mirroring ECMA-402's `formatRangeToParts`.

  The parts concatenate to exactly the string `to_string/3` produces with the same options. Every part carries a `:source` key: `:start_range` for parts of the interval start, `:end_range` for parts of the interval end, and `:shared` for the separators between them. When the endpoints have no practical difference the single formatted value carries source `:shared` throughout.

  Unlike `to_string/3`, open intervals (a `nil` endpoint) are not supported — both endpoints are required, matching the JS API.

  ### Arguments

  * `from` is a `Date`, `Time`, `DateTime`, `NaiveDateTime`, or compatible map for the interval start.

  * `to` is a value of the same kind for the interval end.

  * `options` is a keyword list of options. See `to_string/3`.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t(), source: atom()}` maps.

  * `{:error, exception}` on failure or when an endpoint is `nil`.

  ### Example

      iex> Localize.Interval.to_parts(~D[2022-04-22], ~D[2022-04-25], locale: :en)
      {:ok,
       [
         %{type: :month, value: "Apr", source: :start_range},
         %{type: :literal, value: " ", source: :start_range},
         %{type: :day, value: "22", source: :start_range},
         %{type: :literal, value: " – ", source: :shared},
         %{type: :day, value: "25", source: :end_range},
         %{type: :literal, value: ", ", source: :end_range},
         %{type: :year, value: "2022", source: :end_range}
       ]}

  """
  @spec to_parts(map(), map(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t(), source: atom()}]} | {:error, Exception.t()}
  def to_parts(from, to, options \\ [])

  def to_parts(from, to, options)
      when (is_nil(from) or is_nil(to)) and is_keyword_list(options) do
    {:error, Localize.DateTimeInvalidInputError.exception(type: :datetime)}
  end

  def to_parts(from, to, options) when is_keyword_list(options) do
    format_closed_interval(from, to, options, :parts)
  end

  def to_parts(_from, _to, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  @doc """
  Same as `to_parts/3` but raises on error.

  ### Arguments

  * `from` is the interval start.

  * `to` is the interval end.

  * `options` is a keyword list of options. See `to_parts/3`.

  ### Returns

  * A list of `%{type: atom(), value: String.t(), source: atom()}` maps.

  ### Raises

  * Raises an exception if the interval cannot be decomposed into parts.

  ### Example

      iex> Localize.Interval.to_parts!(~D[2022-04-22], ~D[2022-04-25], locale: :en) |> length()
      7

  """
  @spec to_parts!(map(), map(), Keyword.t()) ::
          [%{type: atom(), value: String.t(), source: atom()}]
  def to_parts!(from, to, options \\ []) do
    case to_parts(from, to, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  # An interval is formatted with the formats of its endpoints' calendar, so
  # endpoints in two calendars have none to share.
  defp format_closed_interval(from, to, options, output) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_date_time_options(options),
         :ok <- validate_one_calendar(from, to),
         :ok <- Localize.Calendar.validate_value(from),
         :ok <- Localize.Calendar.validate_value(to),
         :ok <- validate_string_skeletons(options),
         {:ok, from} <- convert_to_locale_calendar(from, options),
         {:ok, to} <- convert_to_locale_calendar(to, options) do
      format_endpoints(from, to, options, output)
    end
  end

  defp validate_one_calendar(from, to) do
    if calendar_of(from) == calendar_of(to) do
      :ok
    else
      {:error,
       Localize.DateTimeIntervalFormatError.exception(
         reason: :mixed_calendars,
         detail: "#{inspect(calendar_of(from))} and #{inspect(calendar_of(to))}"
       )}
    end
  end

  # A skeleton given as text, `{:skeleton, "yMMMd"}`, in `:format`,
  # `:date_format` or `:time_format` is checked as `Localize.Date.to_string/2`
  # checks one: date and time symbols only, with no atom made from it.
  defp validate_string_skeletons(options) when is_keyword_list(options) do
    options
    |> Keyword.take([:format, :date_format, :time_format])
    |> Enum.find_value(:ok, &invalid_string_skeleton/1)
  end

  defp validate_string_skeletons(_options) do
    :ok
  end

  defp invalid_string_skeleton({_option, {:skeleton, text}}) do
    case Localize.DateTime.Format.Match.string_skeleton(text) do
      {:ok, _text} -> nil
      {:error, _exception} = error -> error
    end
  end

  defp invalid_string_skeleton(_option) do
    nil
  end

  # The text of a format: a skeleton given as text, a skeleton atom or a
  # pattern.
  defp format_text({:skeleton, text}) do
    text
  end

  defp format_text(format) do
    Kernel.to_string(format)
  end

  # The key of an interval item named by a skeleton given as text, found by
  # comparing text, so no atom is made from it.
  defp interval_key(interval_formats, text) do
    Enum.find_value(Map.keys(interval_formats), :error, fn key ->
      if is_atom(key) and Atom.to_string(key) == text do
        {:ok, key}
      end
    end)
  end

  # The locale's `-u-ca-` names the calendar its dates are written in, so a
  # value is converted into it before a format is resolved for it.
  defp convert_to_locale_calendar(value, options) when is_keyword_list(options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    Localize.Calendar.convert_to_locale_calendar(value, locale)
  end

  defp convert_to_locale_calendar(value, _options) do
    {:ok, value}
  end

  defp format_endpoints(from, to, options, output) do
    cond do
      datetime_value?(from) and datetime_value?(to) ->
        format_datetime_interval(from, to, options, output)

      time_value?(from) and time_value?(to) ->
        format_time_interval(from, to, options, output)

      date_value?(from) and date_value?(to) ->
        format_date_interval(from, to, options, output)

      true ->
        {:error, mixed_endpoints(from, to)}
    end
  end

  defp mixed_endpoints(from, to) do
    Localize.DateTimeIntervalFormatError.exception(
      reason: :mixed_endpoints,
      detail: "#{inspect(from)} and #{inspect(to)}"
    )
  end

  # ── Type detection ───────────────────────────────────────────
  #
  # A value is known by the fields it holds: a date by a year, a month or a
  # day, a time by an hour, and a date and time by both. A date need not
  # hold a year: a month, or a month and a day, is a date ("Jun", "Jun 15"),
  # as `Localize.Date.to_string/2` writes it. Struct types
  # Date/Time/NaiveDateTime/DateTime are handled explicitly; generic maps
  # fall back to key-presence.

  defp datetime_value?(%DateTime{}) do
    true
  end

  defp datetime_value?(%NaiveDateTime{}) do
    true
  end

  defp datetime_value?(%Date{}) do
    false
  end

  defp datetime_value?(%Time{}) do
    false
  end

  defp datetime_value?(%{hour: _} = map) do
    date_fields(map) != []
  end

  defp datetime_value?(_) do
    false
  end

  defp date_value?(%Date{}) do
    true
  end

  defp date_value?(%{} = map) do
    date_fields(map) != [] and not Map.has_key?(map, :hour)
  end

  defp date_value?(_) do
    false
  end

  defp time_value?(%Time{}) do
    true
  end

  defp time_value?(%DateTime{}) do
    false
  end

  defp time_value?(%NaiveDateTime{}) do
    false
  end

  defp time_value?(%Date{}) do
    false
  end

  defp time_value?(%{hour: _} = map) do
    date_fields(map) == []
  end

  defp time_value?(_) do
    false
  end

  # The date fields a value holds, largest first. A whole date is its year,
  # its month and its day: a day of the week it also carries is not read,
  # as `Localize.Date` and `Localize.Calendar.day_of_week/1` do not read it.
  defp date_fields(value)
       when is_map_key(value, :year) and is_map_key(value, :month) and is_map_key(value, :day) do
    @date_fields
  end

  defp date_fields(value) do
    Enum.filter(@held_date_fields, &Map.has_key?(value, &1))
  end

  # A value's calendar module; a map without one is taken as `Calendar.ISO`,
  # as the formatters take it.
  defp calendar_of(value) when is_map(value) do
    Map.get(value, :calendar, Calendar.ISO)
  end

  defp calendar_of(_value) do
    Calendar.ISO
  end

  # The CLDR calendar whose data formats a value: its calendar's answer for
  # the value's date.
  defp cldr_calendar_for(value) when is_map(value) do
    Localize.Calendar.date_calendar_type(value)
  end

  defp cldr_calendar_for(_value) do
    :gregorian
  end

  defp interval_formats(locale_id, value) do
    Localize.DateTime.Format.interval_formats(locale_id, cldr_calendar_for(value))
  end

  # The plan of an interval, everything about it that does not depend on its
  # two values, is kept in `Localize.FormatCache`, keyed by exactly what it
  # reads. An interval of dates has one plan (`planned_date_interval/4`). One
  # with times is planned step by step: the item's split pattern for a
  # difference and the order the locale writes the values in. An error is
  # not kept.
  defp planned(key, plan) do
    case Localize.FormatCache.lookup(key) do
      {:ok, value} -> value
      :miss -> kept_plan(key, plan.())
    end
  end

  defp kept_plan(_key, {:error, _reason} = error) do
    error
  end

  defp kept_plan(key, value) do
    Localize.FormatCache.store(key, value)
    value
  end

  # A locale in a plan's key. A validated tag is named by the locale whose
  # data it reads and the identifier it was asked for, extensions and all,
  # since a key that held the whole tag would cost more to look up than the
  # step it keeps.
  defp plan_locale(%Localize.LanguageTag{} = language_tag) do
    # credo:disable-for-next-line Localize.Credo.LocaleIdPassedOn
    {language_tag.matched_locale_id, language_tag.canonical_locale_id}
  end

  defp plan_locale(locale) do
    locale
  end

  # ── Date-only interval (the original path) ──────────────────

  defp format_date_interval(from, to, options, output) do
    # `:date_format` is the explicit date-axis selector and matches
    # the option used on datetime intervals (where `date_sub_options/1`
    # honours it). For date-only intervals it must take precedence
    # over `:format`, mirroring the precedence used on the time-only
    # path with `:time_format`.
    format = format_override(options, :date_format, nil)
    fields = Keyword.get(options, :fields, @default_fields)
    language_tag = Keyword.fetch!(options, :locale)

    case planned_date_interval({fields, format}, language_tag, {from, to}, options) do
      # CLDR ships no skeleton-keyed interval-format data for the
      # per-locale skeleton (e.g. ja's `:yMMdd` for `:short`,
      # en's `:yMMMMd` for `:long`, every locale's `:yMMMMEEEEd`
      # for `:full`). Format each endpoint via
      # `Localize.Date.to_string/2` with the requested style and
      # join via the locale's `interval_format_fallback`.
      {:fallback_style, fallback_format} ->
        format_date_interval_fallback(from, to, fallback_format, language_tag, options, output)

      {:error, _reason} = error ->
        error

      plan ->
        format_date_interval_styled(from, to, plan, language_tag, options, output)
    end
  end

  # The plan of an interval of dates: everything about it but the two dates
  # themselves. Of the dates it reads the fields they hold, their calendar
  # and the greatest unit they differ in, so those are in its key, and one
  # lookup answers for every step.
  defp planned_date_interval({fields, format}, language_tag, {from, to}, options) do
    calendar = cldr_calendar_for(from)
    difference = calendar_difference(from, to)

    key =
      {:localize, :date_interval_plan, fields, format, difference, plan_locale(language_tag),
       calendar, date_fields(from), date_fields(to), Keyword.delete(options, :locale)}

    planned(key, fn ->
      with {:ok, resolved} <-
             resolve_date_fields(fields, format, language_tag, {from, to}, options) do
        lookup = {language_tag, calendar}
        date_interval_plan(resolved, {fields, format}, difference, {from, to}, lookup, options)
      end
    end)
  end

  defp resolve_date_fields(:date, format, language_tag, {from, to}, options)
       when format in [:short, :medium, :long, :full] do
    resolve_standard_format(format, language_tag, {from, to}, options)
  end

  defp resolve_date_fields(fields, format, locale_id, {from, _to}, _options) do
    resolve_fields(fields, format, locale_id, cldr_calendar_for(from))
  end

  # A whole date takes the locale's standard date format. A date without one
  # of its fields takes the format of the fields it holds, as
  # `Localize.Date.to_string/2` writes it alone: two months are "Jun – Aug",
  # CLDR's `MMM` interval, and two days of one month "Jun 15 – 20", its
  # `MMMd`. One format writes both ends, so they must hold the same fields.
  defp resolve_standard_format(format, language_tag, {from, to}, options) do
    calendar = cldr_calendar_for(from)

    cond do
      date_fields(from) == @date_fields ->
        standard_date_fields(format, language_tag, {language_tag, calendar}, options)

      date_fields(from) == date_fields(to) ->
        resolve_fields(
          :date,
          Localize.Date.derive_format_id(from, format),
          language_tag,
          calendar
        )

      true ->
        {:error, mixed_endpoints(from, to)}
    end
  end

  # A standard format's interval is the one for the fields of its pattern, at
  # the widths the pattern writes them, so the dates of an interval are
  # written as `Localize.Date.to_string/2` writes one alone (user,
  # 2026-10-04: "the pattern").
  #
  # The locale's item for the skeleton may be missing from CLDR's interval
  # table (`ja`'s `yMMdd`, `en`'s `yMMMMd`, every locale's `yMMMMEEEEd`); the
  # closest item then takes its widths, and failing that each date is
  # written in full around the fallback pattern.
  defp standard_date_fields(format, language_tag, {_locale_id, calendar} = lookup, options) do
    with {:ok, skeleton} <- standard_date_skeleton(format, language_tag, lookup, options),
         {:ok, interval_formats} <-
           Localize.DateTime.Format.interval_formats(language_tag, calendar) do
      skeleton_or_fallback_style(skeleton, interval_formats, format, lookup)
    end
  end

  # The skeleton of a standard date format: the fields of its pattern, at the
  # widths the pattern writes them. CLDR gives each standard format a
  # skeleton too, which TR35 calls "derived from the pattern" and which in
  # many locales is not: `vi`'s short date is "d/M/yy" beside a skeleton of
  # `yMMdd`, inherited from root, and an interval that asked for that was
  # "01/04/2023 – 10/04/2023" where the date alone is "1/4/23".
  #
  # A pattern does not say whether a month it writes as a number is the
  # month's name, as it is in "y年M月d日", where CLDR's skeleton has `MMM`
  # and the interval formats of that key write "M月". So a month the pattern
  # numbers beside a word takes the skeleton's month where the skeleton
  # names it. ICU and ECMA-402 take the pattern's fields with no such care,
  # and write the dates of a `ja` long interval as "2023/04/01".
  defp standard_date_skeleton(format, language_tag, {_locale_id, calendar}, options) do
    alias Localize.DateTime.Format

    with {:ok, pattern} <- Format.resolve_format(:date, format, language_tag, calendar, options) do
      case generated_date_skeleton(format, pattern, language_tag, calendar) do
        {:ok, skeleton} -> {:ok, skeleton}
        :none -> derived_date_skeleton(format, pattern, language_tag, calendar)
      end
    end
  end

  # The data pipeline stores each standard date format's pattern and
  # skeleton in the calendar's `:date_format_skeletons`, from
  # `date_skeleton/2`, since deriving it costs several microseconds. The
  # stored skeleton serves a pattern the options left as the locale data
  # holds it. Locale data generated before it was stored, and a read while
  # a `Localize.Locale.Transformer` is configured, derive it.
  defp generated_date_skeleton(format, pattern, language_tag, calendar) do
    if Localize.Locale.transformer?() do
      :none
    else
      keys = [:dates, :calendars, calendar, :date_format_skeletons]

      case Localize.Locale.get(language_tag, keys) do
        {:ok, %{^format => {^pattern, skeleton}}} -> {:ok, skeleton}
        _not_generated -> :none
      end
    end
  end

  defp derived_date_skeleton(format, pattern, language_tag, calendar) do
    with {:ok, skeletons} <- Localize.DateTime.Format.date_formats(language_tag, calendar) do
      {:ok, date_skeleton(pattern, Map.get(skeletons, format))}
    end
  end

  @doc false
  # The skeleton of a standard date format's pattern, given the skeleton
  # CLDR gives the format. The data pipeline stores it for each standard
  # format of each calendar.
  @spec date_skeleton(String.t(), atom() | nil) :: atom()
  def date_skeleton(pattern, cldr_skeleton) do
    pattern
    |> Localize.DateTime.Format.Match.pattern_skeleton()
    |> with_named_month(pattern, cldr_skeleton)
    |> skeleton_atom()
  end

  defp with_named_month(fields, pattern, skeleton)
       when is_atom(skeleton) and not is_nil(skeleton) do
    named_month(Regex.run(~r/[ML]{3,}/, Atom.to_string(skeleton)), fields, pattern)
  end

  defp with_named_month(fields, _pattern, _no_skeleton) do
    fields
  end

  defp named_month([named], fields, pattern) do
    numbered_month(Regex.run(~r/[ML]+/, fields), named, fields, pattern)
  end

  defp named_month(_no_named_month, fields, _pattern) do
    fields
  end

  # A numbered month becomes the skeleton's named one only where the pattern's
  # literal text holds a word, which a bare "16/6" has none of.
  defp numbered_month([numbered], named, fields, pattern) when byte_size(numbered) <= 2 do
    if literal_words?(pattern) do
      String.replace(fields, numbered, named, global: false)
    else
      fields
    end
  end

  defp numbered_month(_no_numbered_month, _named, fields, _pattern) do
    fields
  end

  # Whether a pattern's literal text holds a word: a letter in quotes, or a
  # letter outside them that is no field, as "年" and "月" are.
  defp literal_words?(pattern) do
    quoted = ~r/'(?:[^']|'')*'/u

    Enum.any?(Regex.scan(quoted, pattern), fn [text] -> text =~ ~r/\p{L}/u end) or
      pattern
      |> then(&Regex.replace(quoted, &1, ""))
      |> then(&Regex.replace(~r/[a-zA-Z]/, &1, ""))
      |> String.match?(~r/\p{L}/u)
  end

  # The fields of a pattern the locale data holds, as the atom a skeleton
  # is: it adds at most one atom per pattern.
  defp skeleton_atom(fields) do
    String.to_atom(fields)
  end

  # The format of a date formatted whole — alone, when the values differ in
  # no unit the interval shows, or in full around the fallback pattern. For
  # whole dates it is the requested standard format, so a date reads exactly
  # as `Localize.Date.to_string/2` renders it, as ECMA-402's `formatRange`
  # renders it; for other fields it is their skeleton.
  defp whole_date_format(:date, format, _skeleton)
       when format in [:short, :medium, :long, :full] do
    format
  end

  defp whole_date_format(_fields, _format, skeleton) do
    skeleton
  end

  # TR35 §Interval Formats, steps 4 to 8. Two dates that differ in no field
  # the skeleton writes are written as one: "If there is no difference among
  # any of the fields in the pattern, format as a single date". Any other two
  # take the item's pattern for their greatest difference, and where the item
  # has none are written in full around the fallback pattern, each with the
  # skeleton asked for: "Otherwise, format the start and end datetime using
  # the fallback pattern".
  #
  # Nothing is added to the skeleton (user, 2026-10-06). A skeleton states
  # the fields a caller wants written, so `MMMd` from 28 December to 3
  # January is "Dec 28 – Jan 3", the same day of two years is that day
  # once, "Jun 15", and two dates of different eras at a skeleton with no
  # era are written without one. The month, the year or the era the dates
  # differ in was added, as ICU adds them: "Dec 28, 2026 – Jan 3, 2027".
  defp format_date_interval_styled(from, to, plan, language_tag, options, output) do
    cond do
      not planned_difference_visible?(plan, {from, to}, language_tag, options) ->
        format_single(output, Localize.Date, from, Keyword.put(options, :format, plan.whole))

      across_cycles?(from, to, language_tag) ->
        date_interval_in_full(output, {from, to}, plan.whole, language_tag, options)

      true ->
        format_date_split(plan.split, output, {from, to}, plan, language_tag, options)
    end
  end

  defp format_date_split({:split, left, right}, output, dates, plan, language_tag, options) do
    options_map = options |> Map.new() |> with_numbering(plan.numbering)
    write_split(output, dates, {left, right}, plan.latest_first?, language_tag, options_map)
  end

  defp format_date_split({:fallback, format}, output, dates, _plan, language_tag, options) do
    date_interval_in_full(output, dates, format, language_tag, options)
  end

  defp format_date_split({:error, _reason} = error, _output, _dates, _plan, _tag, _options) do
    error
  end

  defp date_interval_in_full(output, {from, _to} = dates, format, language_tag, options) do
    with {:ok, formats} <- interval_formats(language_tag, from) do
      format_in_full(output, Localize.Date, dates, format, formats, options)
    end
  end

  defp date_interval_plan(
         {:fallback_style, _format} = style,
         _given,
         _diff,
         _dates,
         _lookup,
         _opts
       ) do
    style
  end

  defp date_interval_plan(
         {format_key, requested_skeleton},
         given,
         difference,
         dates,
         lookup,
         options
       ) do
    {fields, format} = given
    {from, _to} = dates
    {language_tag, _calendar} = lookup
    skeleton = requested_skeleton || format_key
    whole = whole_date_format(fields, format, skeleton)

    with {:ok, formats} <- interval_formats(language_tag, from) do
      split = date_split(formats, {format_key, requested_skeleton}, difference, whole, options)

      %{
        difference: difference,
        skeleton: skeleton,
        comparison: date_comparison(skeleton, from, language_tag, options),
        whole: whole,
        split: planned_hour_cycle(split, language_tag),
        latest_first?: latest_first?(language_tag, from),
        numbering: format_numbering(whole, dates, lookup)
      }
    end
  end

  defp date_interval_plan(format_key, given, difference, dates, lookup, options) do
    date_interval_plan({format_key, nil}, given, difference, dates, lookup, options)
  end

  # The item's split pattern for the difference. Where the item has none the
  # two dates are written in full, in the format a date alone is written in.
  defp date_split(_formats, _skeletons, nil, whole, _options) do
    {:fallback, whole}
  end

  defp date_split(formats, {format_key, requested_skeleton}, difference, whole, options) do
    skeleton = requested_skeleton || format_key
    key = difference_key(difference, skeleton, Map.get(formats, format_key))

    case interval_split(formats, format_key, requested_skeleton, key, options, skeleton) do
      {:fallback, ^skeleton} -> {:fallback, whole}
      split -> split
    end
  end

  defp planned_hour_cycle({:split, left, right}, language_tag) do
    {left, right} = hour_cycle_split(left, right, language_tag)
    {:split, left, right}
  end

  defp planned_hour_cycle(split, _language_tag) do
    split
  end

  # An interval of two whole dates at a standard format writes its numbers
  # in the numbering the format states for them, as the date alone is
  # written (user, 2026-10-06). CLDR gives a standard date format's pattern,
  # and the skeleton it gives beside it, a `numbers` attribute, which TR35
  # has "specify a number system to be used for all of the numeric fields in
  # the date format" or for one of them; an interval item has none of its
  # own, and it is the format's skeleton the interval is made from. So
  # `he`'s Hebrew medium interval is "א׳–ה׳ בתמוז ה׳תשפ״ו" beside the date
  # "א׳ בתמוז ה׳תשפ״ו", and `zh`'s Chinese "2026年五月初二至初六" beside
  # "2026年五月初二", where both were digits, "1–5 בתמוז 5786", as ICU's
  # `DateIntervalFormat` writes them. A numbering the caller gives stands
  # over the format's, as it does for a date alone. A date without one of
  # its fields is written with no standard format, and neither is its
  # interval.
  defp format_numbering(format, {from, to}, {language_tag, calendar})
       when format in [:short, :medium, :long, :full] do
    if date_fields(from) == @date_fields and date_fields(to) == @date_fields do
      Localize.DateTime.Format.number_system_overrides(:date, format, language_tag, calendar)
    end
  end

  defp format_numbering(_format, _dates, _lookup) do
    nil
  end

  defp with_numbering(options_map, nil) do
    options_map
  end

  defp with_numbering(options_map, numbers) do
    Map.update(options_map, :number_system_overrides, numbers, &over_format(&1, numbers))
  end

  defp over_format(given, numbers) when is_map(given) do
    Map.merge(numbers, given)
  end

  defp over_format(given, _numbers) do
    given
  end

  # Two dates of different sixty-year cycles, in a calendar of cyclic years
  # (`Localize.Calendar.cycle/2`). An interval item writes a year once or
  # twice as the item's own year, which in those calendars is the year's
  # place in its cycle or its name, the same in every cycle: `en`'s `yMd`
  # item wrote 16 June 2026 to 12 June 2086 as "5/2/43 – 5/2/43". So the
  # two are written in full, each as the format writes a date alone (user,
  # 2026-10-06), as ICU, which holds the cycle as an era, writes them:
  # "5/2/2026 – 5/2/2086". TR35 does not say whether the cycle is a field.
  # `Calendar.ISO` answers a year's place in the cycle with the year itself,
  # which `Localize.Calendar.cycle/2` reads as no cycle.
  defp across_cycles?(%{calendar: Calendar.ISO}, %{calendar: Calendar.ISO}, _locale_id) do
    false
  end

  defp across_cycles?(from, to, locale_id) do
    case {Localize.Calendar.cycle(from, locale_id), Localize.Calendar.cycle(to, locale_id)} do
      {{:ok, from_cycle}, {:ok, to_cycle}} -> from_cycle != to_cycle
      _no_cycle -> false
    end
  end

  # A format with no interval of its own: both dates in full around the
  # fallback pattern, or one where they differ in no field it writes.
  defp format_date_interval_fallback(from, to, format, locale, options, output) do
    with {:ok, language_tag} <- resolve_locale(locale),
         {:ok, formats} <- interval_formats(language_tag, from) do
      field_options = Keyword.put_new(options, :locale, locale)
      difference = calendar_difference(from, to)

      if date_difference_visible?(format, difference, {from, to}, language_tag, field_options) do
        format_in_full(output, Localize.Date, {from, to}, format, formats, options)
      else
        format_single(output, Localize.Date, from, Keyword.put(options, :format, format))
      end
    end
  end

  # TR35's final step: both values formatted in full with `format` and joined
  # by the locale's interval fallback pattern.
  defp format_in_full(output, module, {from, to}, format, formats, options) do
    sub_options =
      options
      |> Keyword.take([:locale, :prefer])
      |> Keyword.put(:format, format)

    with {:ok, fallback} <- get_fallback_pattern(formats) do
      format_fallback(output, {module, from, sub_options}, {module, to, sub_options}, fallback)
    end
  end

  # ── Time-only interval ──────────────────────────────────────

  defp format_time_interval(from, to, options, output) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)

    # `:time_format` is the explicit time-axis selector and matches
    # the option used on datetime intervals (where `time_sub_options/1`
    # honours it). For time-only intervals it must take precedence
    # over `:format`, which is overloaded across interval shapes.
    format =
      format_override(options, :time_format, nil)

    case resolve_time_style(format, from, locale, options) do
      {:ok, {:literal, pattern}} ->
        format_time_interval_literal(from, to, pattern, locale, options, output)

      {:ok, {:fallback_style, style}} ->
        # CLDR ships no interval-format data for `:hms` / `:hmsv`
        # skeletons. Format each endpoint via `Localize.Time.to_string/2`
        # with the requested style and join with the interval fallback.
        format_time_interval_literal(from, to, style, locale, options, output)

      {:ok, {:standard, skeleton}} ->
        format_time_interval_styled(from, to, {skeleton, format}, locale, options, output)

      {:ok, format_key} ->
        format_time_interval_styled(from, to, {format_key, nil}, locale, options, output)

      {:error, _} = error ->
        error
    end
  end

  # The same steps as a date interval: an invisible difference formats one
  # time, and a difference the item has no pattern for glues both in full. A
  # time written whole is written with the standard format where one was
  # asked for, as `Localize.Time.to_string/2` writes it, and else with the
  # skeleton.
  defp format_time_interval_styled(from, to, {format_key, standard}, locale, options, output) do
    with {:ok, language_tag} <- resolve_locale(locale),
         {:ok, formats} <- interval_formats(language_tag, from) do
      difference = calendar_difference(from, to)
      formats_asked = {format_key, standard}

      if time_fields_differ?(format_key, {from, to}) do
        locale_data = {locale, language_tag, cldr_calendar_for(from), formats}

        format_time_difference(
          output,
          {from, to},
          formats_asked,
          difference,
          locale_data,
          options
        )
      else
        whole_format = standard || format_key
        format_single(output, Localize.Time, from, Keyword.put(options, :format, whole_format))
      end
    end
  end

  # A standard format's times take the closest item to the fields of its
  # pattern, at the pattern's widths, as the time half of a date and time
  # does, or are both written with the format around the fallback pattern.
  defp format_time_difference(output, {from, to}, {skeleton, standard}, difference, data, options)
       when not is_nil(standard) do
    {locale, locale_id, calendar, formats} = data

    case split_time_range(skeleton, formats, difference, {locale_id, calendar}, options) do
      {:split, left, right} ->
        options_map = options |> Map.new() |> Map.put_new(:locale, locale)
        format_split(output, from, to, left, right, locale_id, options_map)

      {:error, _} = error ->
        error

      _no_item ->
        format_in_full(output, Localize.Time, {from, to}, standard, formats, options)
    end
  end

  defp format_time_difference(output, {from, to}, {format_key, nil}, difference, data, options) do
    {locale, locale_id, calendar, formats} = data
    item_key = time_interval_key(formats, format_key, locale, locale_id, calendar)
    key = difference_key(difference, item_key, Map.get(formats, item_key))

    case interval_split(formats, item_key, nil, key, options, format_key) do
      {:split, left, right} ->
        options_map = options |> Map.new() |> Map.put_new(:locale, locale)
        format_split(output, from, to, left, right, locale_id, options_map)

      {:fallback, skeleton} ->
        format_in_full(output, Localize.Time, {from, to}, skeleton, formats, options)

      {:error, _} = error ->
        error
    end
  end

  # A time skeleton the interval formats have no item for, such as `jm`,
  # takes the closest item (TR35 §Interval Formats step 2) once its `j` is
  # resolved to a `-u-hc-` override's hour symbol or, without one, to the
  # locale's preferred hour cycle.
  defp time_interval_key(formats, format_key, locale, locale_id, calendar) do
    case named_interval_key(formats, format_key) do
      {:ok, key} -> key
      :error -> closest_time_interval_key(format_key, locale, locale_id, calendar)
    end
  end

  # The item a skeleton names: an atom by key, and text by comparing text.
  defp named_interval_key(formats, {:skeleton, text}) do
    interval_key(formats, text)
  end

  defp named_interval_key(formats, format_key) do
    if Map.has_key?(formats, format_key) do
      {:ok, format_key}
    else
      :error
    end
  end

  defp closest_time_interval_key(format_key, locale, locale_id, calendar) do
    requested =
      format_key
      |> Localize.Time.hour_cycle_skeleton(locale)
      |> format_text()

    case Localize.DateTime.Format.Match.best_interval_match(requested, locale_id, calendar) do
      {:ok, matched_key} -> matched_key
      _no_match -> format_key
    end
  end

  # Formats a time interval whose endpoints can't (or shouldn't) be
  # routed through CLDR's skeleton-keyed interval-format table.
  # Handles two cases:
  #
  # * `time_format` is a binary CLDR pattern (e.g. `"HH:mm"`) that the
  #   caller supplied via `:format` or `:time_format`.
  # * `time_format` is a style atom (`:medium`, `:long`, `:full`) for
  #   which CLDR ships no interval-format data — the caller is given
  #   per-style differentiation by formatting each endpoint via
  #   `Localize.Time.to_string/2` instead.
  #
  # Both endpoints are then substituted into the locale's
  # `interval_format_fallback` template — the same wrapper used by
  # datetime intervals when the endpoints span more than one day.
  # Mirrors ex_cldr's `Cldr.Time.Interval.to_string/3` behaviour for
  # binary `:format`.
  defp format_time_interval_literal(from, to, time_format, locale, options, output) do
    with {:ok, language_tag} <- resolve_locale(locale),
         {:ok, formats} <- interval_formats(language_tag, from) do
      if time_fields_differ?(time_format, {from, to}) do
        format_in_full(output, Localize.Time, {from, to}, time_format, formats, options)
      else
        format_single(output, Localize.Time, from, Keyword.put(options, :format, time_format))
      end
    end
  end

  # ── Datetime interval ───────────────────────────────────────
  #
  # TR35 §Interval Formats step 3, for a format combining date and time
  # fields. A day, month or year difference formats both datetimes in full
  # around the fallback pattern. A time difference formats the date once and
  # joins it, through the locale's date-time pattern, to the time interval
  # CLDR ships for the time fields: "7/6/24, 10:00 – 10:30 AM". Where CLDR
  # ships none, as for a format with seconds, nothing is synthesized for a
  # difference in the time fields, and the algorithm's last step formats
  # "the start and end datetime using the fallback pattern", each whole.
  # Two values that differ in no field either half writes are a single
  # datetime, as two dates are (`datetime_fields_differ?/4`).

  defp format_datetime_interval(from, to, options, output) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    {skeleton, calendar} = datetime_fields(from, options)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, halves} <- datetime_halves(options, skeleton, language_tag, calendar) do
      case halves do
        {:date_only, skeleton} ->
          format_date_interval(from, to, Keyword.put(options, :format, skeleton), output)

        halves ->
          format_datetime_halves(
            from,
            to,
            {locale, language_tag, calendar},
            halves,
            options,
            output
          )
      end
    end
  end

  # The skeleton an interval of dates and times is written with, and the
  # CLDR calendar whose formats write it: the format given and the values'
  # own calendar.
  defp datetime_fields(from, options) do
    {Keyword.get(options, :format, @default_format), cldr_calendar_for(from)}
  end

  defp format_datetime_halves(from, to, lookup, halves, options, output) do
    {locale, locale_id, calendar} = lookup
    {date_format, time_format, time_pattern} = halves
    datetime_options = datetime_sub_options(options) |> Map.to_list()
    time_options = time_sub_options(options, time_pattern) |> Map.to_list()

    # The two values in full are joined as their own calendar's fallback
    # pattern joins them, and the times of a day take the time interval of
    # the calendar whose formats write the skeleton.
    with {:ok, formats} <- interval_formats(locale_id, from),
         {:ok, time_formats} <- Localize.DateTime.Format.interval_formats(locale_id, calendar),
         {:ok, fallback} <- get_fallback_pattern(formats),
         {:ok, date_skeleton} <- format_skeleton(:date, date_format, {from, lookup}, options),
         {:ok, time_skeleton} <- format_skeleton(:time, time_format, {from, lookup}, options) do
      difference = calendar_difference(from, to)
      skeletons = {date_skeleton, time_skeleton}
      field_options = Keyword.put_new(options, :locale, locale)
      in_full = {Localize.DateTime, to, datetime_options}

      # Two times of a day whose fields no interval item is keyed by, as
      # no item has seconds: "Otherwise, format the start and end datetime
      # using the fallback pattern" (TR35's step 8), in which "{0} is
      # replaced by the start datetime, and {1} is replaced by the end
      # datetime". So each is written whole, "Jun 16, 2026, 10:00:05 –
      # Jun 16, 2026, 14:30:07", where the date was written once, "Jun 16,
      # 2026, 10:00:05 – 14:30:07". A format without a date half writes
      # the times alone.
      {first, second} = both_whole(date_format, {from, to}, {datetime_options, time_options})

      cond do
        not datetime_fields_differ?(skeletons, {from, to}, locale_id, field_options) ->
          format_single(output, Localize.DateTime, from, datetime_options)

        # A difference of a day or longer, which TR35 writes as both values
        # in full whatever date fields the skeleton has ("the result will be
        # the same for each `greatestDifference` of a day or longer"), and
        # two values alike in all but their zones, which no item is keyed by.
        is_nil(difference) or difference in @date_units ->
          format_fallback(output, {Localize.DateTime, from, datetime_options}, in_full, fallback)

        true ->
          time_formats
          |> time_range_split(time_skeleton, difference, locale, {locale_id, calendar}, options)
          |> format_time_range(output, {from, to}, {date_format, calendar}, options, {
            first,
            second,
            fallback
          })
      end
    end
  end

  defp both_whole(:none, {from, to}, {_datetime_options, time_options}) do
    {{Localize.Time, from, time_options}, {Localize.Time, to, time_options}}
  end

  defp both_whole(_date_format, {from, to}, {datetime_options, _time_options}) do
    {{Localize.DateTime, from, datetime_options}, {Localize.DateTime, to, datetime_options}}
  end

  # The formats of a datetime interval's date and time halves: `:date_format`
  # and `:time_format` where given, else `:format` for both. A skeleton is
  # split into its date fields and its time fields, as TR35's interval
  # algorithm separates them (step 3.2): `:yMMMdHm` formats the date with the
  # pattern for `yMMMd` and the times with the `Hm` interval, and a skeleton
  # of time fields alone has no date half (`:none`). A skeleton of date fields
  # alone is a date interval's format. The third element is the time half as
  # a pattern, for the times formatted on their own, or `nil` to take the
  # time format given.
  defp datetime_halves(options, skeleton, locale_id, calendar) do
    format = Keyword.get(options, :format, @default_format)
    given = {Keyword.get(options, :date_format), Keyword.get(options, :time_format)}

    with {:ok, halves} <- split_format(format, skeleton, locale_id, calendar, options) do
      {:ok, with_given_halves(halves, given, format)}
    end
  end

  # `:date_format` and `:time_format` take the place of the halves of
  # `:format`; with either given, a skeleton of date fields alone is the
  # other half's format too.
  defp with_given_halves({:date_only, _skeleton} = date_only, {nil, nil}, _format) do
    date_only
  end

  defp with_given_halves({:date_only, _skeleton}, {date_format, time_format}, format) do
    {given_or(date_format, format), given_or(time_format, format), nil}
  end

  defp with_given_halves(
         {date_half, _time_half, _time_pattern},
         {date_format, time_format},
         _format
       )
       when not is_nil(time_format) do
    {given_or(date_format, date_half), time_format, nil}
  end

  defp with_given_halves({date_half, time_half, time_pattern}, {date_format, nil}, _format) do
    {given_or(date_format, date_half), time_half, time_pattern}
  end

  # Only an absent (`nil`) half falls back: `false` is passed on, and
  # refused, as any other invalid format is.
  defp given_or(given, default) do
    if is_nil(given) do
      default
    else
      given
    end
  end

  # `skeleton` is the skeleton the fields of `format` are written with
  # (`datetime_fields/2`).
  defp split_format({:skeleton, text} = format, skeleton, locale_id, calendar, options)
       when is_binary(text) do
    split_skeleton(format, skeleton, locale_id, calendar, options)
  end

  defp split_format(format, skeleton, locale_id, calendar, options)
       when is_atom(format) and not is_nil(format) and
              format not in [:short, :medium, :long, :full] do
    split_skeleton(format, skeleton, locale_id, calendar, options)
  end

  defp split_format(format, _skeleton, _locale_id, _calendar, _options) do
    {:ok, {format, format, nil}}
  end

  # A skeleton atom or a skeleton given as text, `{:skeleton, text}`, split
  # into its date half and its time half.
  defp split_skeleton(format, skeleton, locale_id, calendar, options) do
    alias Localize.DateTime.Format.Match

    case Match.separate_date_and_time(format_text(skeleton)) do
      {date_part, time_part} ->
        with {:ok, date_pattern} <- half_pattern(date_part, format, locale_id, calendar, options),
             {:ok, time_pattern} <- half_pattern(time_part, format, locale_id, calendar, options) do
          {:ok, {date_pattern, {:skeleton, time_part}, time_pattern}}
        end

      nil ->
        cond do
          Match.only_fields?(format_text(format), :time) -> {:ok, {:none, format, nil}}
          Match.only_fields?(format_text(format), :date) -> {:ok, {:date_only, format}}
          true -> {:ok, {format, format, nil}}
        end
    end
  end

  # A half of a skeleton as a pattern, its widths the ones requested, as
  # `Localize.DateTime.to_string/2` resolves the halves of a skeleton.
  defp half_pattern(half, skeleton, locale_id, calendar, options) do
    case Localize.DateTime.Format.AppendItems.resolve_pattern(half, locale_id, calendar, options) do
      {:ok, pattern} ->
        {:ok,
         Localize.Time.apply_hour_cycle(
           pattern,
           Keyword.get_lazy(options, :locale, &Localize.get_locale/0),
           half
         )}

      {:error, _reason} = error ->
        error

      :error ->
        {:error,
         Localize.DateTimeUnresolvedFormatError.exception(format: skeleton, locale: locale_id)}
    end
  end

  # A time difference shows the date once, joined to the time interval CLDR
  # has for the time fields (TR35's step 3.2), and where it has none both
  # values whole around the fallback pattern (step 8). A format without a
  # date half shows the time interval alone.
  defp format_time_range(
         {:split, left, right},
         output,
         {from, to},
         {:none, _calendar},
         options,
         _fallback
       ) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    options_map = options |> Map.new() |> Map.put_new(:locale, locale)

    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      format_split(output, from, to, left, right, language_tag, options_map)
    end
  end

  defp format_time_range(
         {:split, left, right},
         output,
         endpoints,
         date_format_and_calendar,
         options,
         _fallback
       ) do
    format_date_and_time_range(
      output,
      endpoints,
      {left, right},
      date_format_and_calendar,
      options
    )
  end

  defp format_time_range(_no_time_interval, output, _endpoints, _format, _options, fallback) do
    {first, second, pattern} = fallback
    format_fallback(output, first, second, pattern)
  end

  # The skeleton a date or time format displays: for a standard format the
  # skeleton of the pattern it writes a single value with, and else the
  # skeleton or pattern given. A format of any other shape is `nil`, taken
  # to display every unit.
  defp format_skeleton(:date, format, {_from, {locale, locale_id, calendar}}, options)
       when format in [:short, :medium, :long, :full] do
    case resolve_locale(locale) do
      {:ok, language_tag} ->
        standard_date_skeleton(format, language_tag, {locale_id, calendar}, options)

      {:error, _not_a_locale} = error ->
        error
    end
  end

  defp format_skeleton(:time, format, {from, lookup}, options)
       when format in [:short, :medium, :long, :full] do
    standard_time_skeleton(from, format, lookup, options)
  end

  defp format_skeleton(_type, format, _value, _options)
       when is_atom(format) or is_binary(format) do
    {:ok, format}
  end

  defp format_skeleton(_type, {:skeleton, text} = format, _value, _options)
       when is_binary(text) do
    {:ok, format}
  end

  defp format_skeleton(_type, _format, _value, _options) do
    {:ok, nil}
  end

  # The skeleton of the pattern a standard time format writes `time` with,
  # as `Localize.Time.to_string/2` resolves it: with a `-u-hc-` hour cycle
  # in place, and without its zone for a value that has none. CLDR's own
  # skeleton for the format names another hour cycle than the pattern in
  # some locales (`cop`'s "h:mm a" beside `HHmm`), so a time range that
  # asked for it was written in another clock than the time alone. A time's
  # fields are numbers, a day period and a zone, so the pattern's own fields
  # are always its skeleton.
  #
  # A time without one of its fields has no standard pattern, and is written
  # alone in the format of the fields it holds, so its interval's skeleton
  # is those fields: two maps of an hour and a minute take CLDR's `hm` or
  # `Hm` item, as TR35's step 3.2 has the time fields of a skeleton looked
  # up. Their skeleton was CLDR's for the standard format, with seconds
  # the values do not hold and no item is keyed by.
  defp standard_time_skeleton(time, format, {locale, locale_id, calendar}, options) do
    case Localize.Time.resolve_pattern(time, format, locale, options) do
      {:ok, pattern} ->
        {:ok, pattern_skeleton_atom(pattern)}

      {:error, _no_standard_pattern} ->
        fields_held_skeleton(time, format, {locale, locale_id, calendar}, options)
    end
  end

  defp fields_held_skeleton(time, format, {locale, locale_id, calendar}, options) do
    case Localize.Time.written_pattern(time, format, locale, options) do
      {:ok, pattern} ->
        {:ok, pattern_skeleton_atom(pattern)}

      {:error, _not_written} ->
        with {:ok, skeletons} <- Localize.DateTime.Format.time_formats(locale_id, calendar) do
          {:ok, Map.get(skeletons, format)}
        end
    end
  end

  defp pattern_skeleton_atom(pattern) do
    pattern |> Localize.DateTime.Format.Match.pattern_skeleton() |> skeleton_atom()
  end

  # The interval CLDR ships for the time fields of a datetime format, split in
  # two. A 12-hour hour implies its day period, so `a` is dropped before
  # matching; left in, `ahmm` would match the flexible-period `Bhm` item.
  defp time_range_split(formats, time_skeleton, difference, locale, lookup, options)
       when is_atom(time_skeleton) and not is_nil(time_skeleton) do
    time_skeleton
    |> Localize.Time.hour_cycle_skeleton(locale)
    |> split_time_range(formats, difference, lookup, options)
  end

  # The time half of a skeleton split in two.
  defp time_range_split(formats, {:skeleton, time_half}, difference, locale, lookup, options) do
    time_half
    |> Localize.Time.hour_cycle_skeleton_half(locale)
    |> split_time_range(formats, difference, lookup, options)
  end

  defp time_range_split(_formats, _skeleton, _difference, _locale, _locale_id, _options) do
    :none
  end

  defp split_time_range(time_skeleton, formats, difference, lookup, options) do
    {locale_id, calendar} = lookup

    requested =
      time_skeleton
      |> format_text()
      |> String.replace("a", "")

    with {:ok, matched_key} <-
           Localize.DateTime.Format.Match.best_interval_match(requested, locale_id, calendar) do
      key = difference_key(difference, matched_key, Map.get(formats, matched_key))
      interval_split(formats, matched_key, requested, key, options, :none)
    end
  end

  # TR35 step 3.2: the date formatted once, joined to the time range through
  # the locale's date-time pattern for the date format and `:style`, by
  # default the standard one, as TR35 says an interval takes.
  defp format_date_and_time_range(
         output,
         {from, to},
         {left, right},
         {date_format, calendar},
         options
       ) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    style = Keyword.get(options, :style, @interval_style)
    options_map = options |> Map.new() |> Map.put_new(:locale, locale)

    # TR35 chooses the pattern by "the requested date fields", so it is read
    # from the skeleton asked for and not from the pattern that skeleton
    # found: `sk` answers `yMMMd` with "d. M. y", which has no month name.
    requested = format_override(options, :date_format, nil)

    date_options =
      options
      |> Keyword.take([:locale, :prefer])
      |> Keyword.put(:format, date_format)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, wrapper} <-
           Localize.DateTime.date_time_wrapper(requested, language_tag, style, calendar),
         {:ok, tokens, _end_line} <- Localize.DateTime.Formatter.tokenize_cached(wrapper),
         {:ok, date_value} <- date_half(output, from, date_options),
         {:ok, time_value} <-
           format_split(output, from, to, left, right, language_tag, options_map) do
      pieces =
        Enum.map(tokens, fn
          {:date, _line, _count} -> date_value
          {:time, _line, _count} -> time_value
          {:literal, _line, text} -> literal_piece(output, text)
        end)

      {:ok, join_pieces(output, pieces)}
    end
  end

  defp date_half(:string, from, options) do
    Localize.Date.to_string(from, options)
  end

  defp date_half(:parts, from, options) do
    with {:ok, parts} <- Localize.Date.to_parts(from, options) do
      {:ok, tag_source(parts, :shared)}
    end
  end

  defp literal_piece(:string, text) do
    text
  end

  defp literal_piece(:parts, text) do
    [%{type: :literal, value: text, source: :shared}]
  end

  defp join_pieces(:string, pieces) do
    IO.iodata_to_binary(pieces)
  end

  defp join_pieces(:parts, pieces) do
    Enum.concat(pieces)
  end

  # Derive the datetime-format options from the interval options,
  # applying `:date_format` and `:time_format` overrides if present. The
  # `:style` of date-time pattern goes along, the standard one by default,
  # so a datetime formatted whole is joined as a date joined to a time range
  # is.
  defp datetime_sub_options(options) do
    base =
      options
      |> Keyword.take([:locale, :prefer, :style])
      |> Map.new()
      |> Map.put_new(:style, @interval_style)

    format = Keyword.get(options, :format, @default_format)
    base = Map.put(base, :format, format)

    base =
      case Keyword.get(options, :date_format) do
        nil -> base
        date_format -> Map.put(base, :date_format, date_format)
      end

    case Keyword.get(options, :time_format) do
      nil -> base
      time_format -> Map.put(base, :time_format, time_format)
    end
  end

  # Time-only options: use `:time_format` as the format if given, then the
  # time half of a skeleton as a pattern, and otherwise the main `:format`.
  defp time_sub_options(options, time_pattern) do
    base =
      options
      |> Keyword.take([:locale, :prefer])
      |> Map.new()

    format =
      format_override(options, :time_format, time_pattern)

    Map.put(base, :format, format)
  end

  # A `:date_format` or `:time_format` the caller gives replaces the main
  # format; only an absent or `nil` one falls back, to the skeleton's
  # pattern when there is one and then to `:format`. `false` is passed on,
  # and refused, as any other invalid format is.
  defp format_override(options, key, pattern) do
    override = Keyword.get(options, key)

    cond do
      not is_nil(override) -> override
      not is_nil(pattern) -> pattern
      true -> Keyword.get(options, :format, @default_format)
    end
  end

  # ── The difference an interval displays ────────────────────

  defp calendar_difference(from, to) do
    Enum.find(@unit_order, &differs?(from, to, &1))
  end

  defp differs?(%{hour: from_hour}, %{hour: to_hour}, :am_pm)
       when is_integer(from_hour) and is_integer(to_hour) do
    from_hour < 12 != to_hour < 12
  end

  defp differs?(_from, _to, :am_pm) do
    false
  end

  # Two years of our era in `Calendar.ISO` need not be asked about: every
  # year from 1 is of its one era.
  defp differs?(
         %{calendar: Calendar.ISO, year: from_year},
         %{calendar: Calendar.ISO, year: to_year},
         :era
       )
       when is_integer(from_year) and from_year > 0 and is_integer(to_year) and to_year > 0 do
    false
  end

  # Values whose era cannot be settled, such as times and a Japanese year
  # holding two eras, are compared by their other units.
  defp differs?(from, to, :era) do
    case {Localize.Calendar.year_of_era(from), Localize.Calendar.year_of_era(to)} do
      {{:ok, {_from_year, from_era}}, {:ok, {_to_year, to_era}}} -> from_era != to_era
      _unsettled -> false
    end
  end

  defp differs?(from, to, :year) do
    Map.get(from, :year) != Map.get(to, :year) or written_years_differ?(from, to)
  end

  # Two quarters held without their months differ by months, the unit a
  # quarter is made of. A quarter held beside a month is the month's.
  defp differs?(from, to, :month)
       when is_map_key(from, :month) or is_map_key(to, :month) do
    Map.get(from, :month) != Map.get(to, :month)
  end

  defp differs?(from, to, :month) do
    Map.get(from, :quarter) != Map.get(to, :quarter)
  end

  # Two days of the week held without their dates are two days.
  defp differs?(from, to, :day) do
    Map.get(from, :day) != Map.get(to, :day) or
      Map.get(from, :day_of_week) != Map.get(to, :day_of_week)
  end

  defp differs?(from, to, unit) do
    Map.get(from, unit) != Map.get(to, unit)
  end

  # Whether two dates differ as `format` writes them. TR35's step 4 formats
  # one date where "there is no difference among any of the fields in the
  # pattern", so the fields are compared as the formatter writes them: a
  # week (`w`, `W`) and a quarter (`Q`) by their own values, not by the
  # month and day fields that hold them.
  # Two dates alike in every field written are one, whatever unit they
  # differ in: the same month and day of two years is one date to a format
  # of a month and a day. A standard format writes every unit of a date,
  # and a format whose fields cannot be compared is judged by its units.
  defp date_difference_visible?(_format, nil, _dates, _language_tag, _options) do
    false
  end

  defp date_difference_visible?(format, difference, {from, _to} = dates, language_tag, options) do
    comparison = date_comparison(format, from, language_tag, options)
    compared_visible?(comparison, format, difference, dates, language_tag, options)
  end

  # `date_difference_visible?/5` with the comparison a plan holds.
  defp planned_difference_visible?(%{difference: nil}, _dates, _language_tag, _options) do
    false
  end

  defp planned_difference_visible?(plan, dates, language_tag, options) do
    %{comparison: comparison, skeleton: skeleton, difference: difference} = plan
    compared_visible?(comparison, skeleton, difference, dates, language_tag, options)
  end

  # The pattern two dates are compared by and the fields it writes, or
  # `:none` where a format is judged by its units: a standard format, one
  # with no pattern, and one writing none of the comparison fields.
  defp date_comparison(format, _from, _language_tag, _options)
       when is_nil(format) or format in [:short, :medium, :long, :full] do
    :none
  end

  defp date_comparison(format, from, language_tag, options) do
    case Localize.Date.resolve_pattern(from, format, language_tag, options) do
      {:ok, pattern} -> written_comparison(comparison_pattern(pattern))
      {:error, _no_pattern} -> :none
    end
  end

  defp written_comparison({"", _fields}) do
    :none
  end

  defp written_comparison(comparison) do
    comparison
  end

  defp compared_visible?(:none, format, difference, _dates, _language_tag, _options) do
    difference_visible?(format, difference)
  end

  defp compared_visible?({comparison, fields}, format, difference, {from, to}, tag, options) do
    if written_apart?(fields, difference, from, to) do
      true
    else
      case compared_fields(comparison, from, to, tag, Map.new(options)) do
        {:ok, differ?} -> differ?
        :error -> difference_visible?(format, difference)
      end
    end
  end

  # Two dates, whole or partial, that are written with different numbers for
  # a day, a month or a year the comparison writes as a number differ as
  # written, so neither need be formatted to find it. The numbers are the
  # ones the formatter writes for `d`, `M` and `u`, the extended year the
  # comparison writes beside every year. Dates written with the same number,
  # as a leap month and the month it repeats are, or with none, are compared
  # as they are written. So are the months and years of a format that writes
  # a week of the month, which are the week's and not the date's: 30 June and
  # 2 July 2026 are both "week 1 of July".
  defp written_apart?(fields, difference, from, to) when difference in [:day, :month, :year] do
    Map.fetch!(@numbered_fields, difference) in fields and
      (difference == :day or "W" not in fields) and
      numbers_differ?(written_number(from, difference), written_number(to, difference))
  end

  defp written_apart?(_fields, _difference, _from, _to) do
    false
  end

  defp numbers_differ?(from, to) do
    is_integer(from) and is_integer(to) and from != to
  end

  defp written_number(date, :day) do
    Localize.Calendar.written_day(date)
  end

  defp written_number(date, :month) do
    case Localize.Calendar.written_month(date) do
      {month, :leap} -> month
      month -> month
    end
  end

  defp written_number(date, :year) do
    case Localize.Calendar.extended_year(date) do
      {:ok, year} -> year
      {:error, _unsettled} -> nil
    end
  end

  defp compared_fields(comparison, from, to, language_tag, options_map) do
    case Localize.DateTime.Formatter.format(from, comparison, language_tag, options_map) do
      {:ok, from_fields} -> compared_to(from_fields, comparison, to, language_tag, options_map)
      {:error, _unwritable} -> :error
    end
  end

  defp compared_to(from_fields, comparison, to, language_tag, options_map) do
    case Localize.DateTime.Formatter.format(to, comparison, language_tag, options_map) do
      {:ok, to_fields} -> {:ok, from_fields != to_fields}
      {:error, _unwritable} -> :error
    end
  end

  # The comparison pattern, with the fields it writes, depends on nothing
  # but the pattern, and reading its letters takes a regex and a grapheme
  # split, so it is kept in `Localize.FormatCache`.
  defp comparison_pattern(pattern) do
    key = {:localize, :interval_comparison_pattern, pattern}

    case Localize.FormatCache.lookup(key) do
      {:ok, comparison} ->
        comparison

      :miss ->
        comparison = written_comparison_pattern(pattern)
        Localize.FormatCache.store(key, comparison)
        comparison
    end
  end

  defp written_comparison_pattern(pattern) do
    fields =
      pattern
      |> format_letters()
      |> Enum.flat_map(&List.wrap(Map.get(@comparison_fields, &1)))
      |> Enum.uniq()

    {Enum.join(fields, "'|'"), fields}
  end

  # TR35's step 4 for a date and a time: the two are one value where "there
  # is no difference among any of the fields in the pattern". The date
  # half's fields are compared as a date interval's are, and the time
  # half's one by one, so two days of one month at the same time of day are
  # one value to a format of the month and the time, "Jun 2026, 10:00",
  # where both were written. A format that writes a zone tells two zones
  # apart.
  defp datetime_fields_differ?({date_skeleton, time_skeleton}, {from, to}, language_tag, options) do
    date_difference = Enum.find(@date_units, &differs?(from, to, &1))

    date_difference_visible?(date_skeleton, date_difference, {from, to}, language_tag, options) or
      time_fields_differ?(time_skeleton, {from, to})
  end

  # Each unit of a time the format writes is compared, so two times an hour
  # apart are one to a format of the minute alone.
  defp time_fields_differ?(format, {from, to}) do
    units = displayed_units(format)

    Enum.any?(@time_units, &(&1 in units and differs?(from, to, &1))) or
      (zone_written?(format) and zones_differ?(from, to))
  end

  defp zone_written?({:skeleton, half}) do
    zone_written?(half)
  end

  defp zone_written?(format) when format in [nil, :short, :medium, :long, :full] do
    true
  end

  defp zone_written?(format) do
    Enum.any?(format_letters(format), &(&1 in @zone_symbols))
  end

  defp zones_differ?(from, to) do
    Map.get(from, :time_zone) != Map.get(to, :time_zone) or
      Map.get(from, :utc_offset) != Map.get(to, :utc_offset) or
      Map.get(from, :std_offset) != Map.get(to, :std_offset)
  end

  # A difference shows only when the format displays its unit or a smaller
  # one; otherwise the two values are indistinguishable (TR35 step 4).
  defp difference_visible?(format, difference) do
    units_show?(displayed_units(format), difference)
  end

  defp units_show?(_units, nil) do
    false
  end

  defp units_show?(units, difference) do
    difference_rank = unit_rank(difference)
    Enum.any?(units, &(unit_rank(&1) >= difference_rank))
  end

  # A format without a date half displays none of the date's units.
  defp displayed_units(:none) do
    []
  end

  defp displayed_units({:skeleton, half}) do
    displayed_units(half)
  end

  defp displayed_units(format) when is_nil(format) or format in [:short, :medium, :long, :full] do
    @unit_order
  end

  defp displayed_units(format) do
    letters = format_letters(format)
    for {unit, symbols} <- @unit_symbols, Enum.any?(symbols, &(&1 in letters)), do: unit
  end

  # The characters of a skeleton or a pattern outside its quoted text. They
  # depend on nothing but the format, and reading them takes a regex and a
  # grapheme split, so they are kept in `Localize.FormatCache`.
  defp format_letters(format) do
    key = {:localize, :interval_format_letters, format}

    case Localize.FormatCache.lookup(key) do
      {:ok, letters} ->
        letters

      :miss ->
        letters = read_format_letters(format)
        Localize.FormatCache.store(key, letters)
        letters
    end
  end

  defp read_format_letters(format) do
    format
    |> format_text()
    |> then(&Regex.replace(~r/'[^']*'/, &1, ""))
    |> String.graphemes()
  end

  defp unit_rank(unit) do
    Enum.find_index(@unit_order, &(&1 == unit))
  end

  # The greatestDifference id CLDR keys each difference by. Hour entries use
  # the skeleton's own hour symbol. An AM/PM difference takes the `a` entry,
  # or the `B` entry of a flexible-day-period item, and otherwise the hour
  # entry. A 24-hour pattern has no day period, by TR35, and its item no
  # entry for one, so of "the fields in the pattern" the hour is the
  # greatest two times across noon differ in (user, 2026-10-06,
  # `plans/tr35-audit.md`).
  defp difference_key(:era, _skeleton, _item) do
    :G
  end

  defp difference_key(:year, _skeleton, _item) do
    :y
  end

  defp difference_key(:month, _skeleton, _item) do
    :M
  end

  defp difference_key(:day, _skeleton, _item) do
    :d
  end

  defp difference_key(:minute, _skeleton, _item) do
    :m
  end

  defp difference_key(:second, _skeleton, _item) do
    :s
  end

  defp difference_key(:hour, skeleton, _item) do
    hour_key(skeleton)
  end

  defp difference_key(:am_pm, skeleton, item) do
    cond do
      is_map(item) and Map.has_key?(item, :a) -> :a
      is_map(item) and Map.has_key?(item, :B) -> :B
      true -> hour_key(skeleton)
    end
  end

  defp hour_key(skeleton) do
    text = format_text(skeleton)

    if String.contains?(text, ["H", "k"]) do
      :H
    else
      :h
    end
  end

  # The item's pattern for `key`, adjusted to the requested widths and split
  # in two, or `{:fallback, skeleton}` when the table has no such pattern.
  # The split reads the item of the format, and of the options only the
  # variant preferred.
  defp interval_split(formats, format_key, requested_skeleton, key, options, fallback_skeleton) do
    item = Map.get(formats, format_key)
    prefer = Keyword.get(options, :prefer)

    plan_key =
      {:localize, :interval_split, item, format_key, requested_skeleton, key, prefer,
       fallback_skeleton}

    planned(plan_key, fn ->
      item_split(item, format_key, requested_skeleton, key, options, fallback_skeleton)
    end)
  end

  defp item_split(item, format_key, requested_skeleton, key, options, fallback_skeleton) do
    case item_pattern(item, key) do
      nil ->
        {:fallback, fallback_skeleton}

      pattern ->
        resolved_split(pattern, requested_skeleton, format_key, options, fallback_skeleton)
    end
  end

  defp resolved_split(pattern, requested_skeleton, format_key, options, fallback_skeleton) do
    case Localize.DateTime.Format.resolve_variant(pattern, options) do
      resolved when is_binary(resolved) ->
        adjusted_split(resolved, requested_skeleton, format_key)

      _no_variant ->
        {:fallback, fallback_skeleton}
    end
  end

  # A pattern the table writes without a repeated field has no two halves,
  # which `split_interval/1` reports as an error of its own.
  defp adjusted_split(resolved, requested_skeleton, format_key) do
    with {:ok, adjusted} <- adjust_interval_widths(resolved, requested_skeleton, format_key),
         {:ok, [left, right]} <- split_interval(adjusted) do
      {:split, left, right}
    end
  end

  defp item_pattern(%{} = item, key) do
    Map.get(item, key)
  end

  defp item_pattern(pattern, _key) when is_binary(pattern) do
    pattern
  end

  defp item_pattern(_item, _key) do
    nil
  end

  # Time-only intervals use skeleton keys that contain time fields.
  # A binary input is a literal CLDR pattern; flagged with the
  # `{:literal, pattern}` tag so the caller dispatches it through the
  # `interval_format_fallback` path instead of attempting an
  # interval-format-key lookup.
  defp resolve_time_style(format, _time, _locale, _options) when is_binary(format) do
    {:ok, {:literal, format}}
  end

  # The standard formats map as follows:
  #
  # * `:short` → the skeleton of the pattern `Localize.Time.to_string/2`
  #   writes the time with, tagged `{:standard, skeleton}`, so the times of
  #   an interval are in the clock and at the widths of the time alone
  #   (user, 2026-10-04: "the pattern"): `ady-JO`, whose region prefers a
  #   12-hour clock and whose short time is "HH:mm", writes "10:05–11:30".
  #   A `-u-hc-` hour cycle is in the pattern already. The skeleton is
  #   dispatched via CLDR's interval-format table, which ships per-locale
  #   collapsing — e.g. en's "12:00 – 12:30 PM" sharing the AM/PM marker
  #   between endpoints.
  #
  # * `:medium`, `:long`, `:full` → tagged `{:fallback_style, style}`.
  #   CLDR does NOT ship `:hms` (or zone-bearing) interval patterns,
  #   so we can't dispatch these via the interval-format table. The
  #   downstream branch instead formats each endpoint using
  #   `Localize.Time.to_string/2` with the requested style and joins
  #   the two strings via the locale's `interval_format_fallback`.
  #   This gives the user the per-style differentiation they expect
  #   (`:short` → no seconds, `:medium`+ → with seconds), matching
  #   the precedent set by `Localize.Time.to_string/2`.
  defp resolve_time_style(:short, time, locale, options) do
    case Localize.Time.resolve_pattern(time, :short, locale, options) do
      {:ok, pattern} ->
        fields = Localize.DateTime.Format.Match.pattern_skeleton(pattern)
        {:ok, {:standard, skeleton_atom(fields)}}

      {:error, _no_standard_pattern} ->
        preferred_hour_skeleton(locale)
    end
  end

  defp resolve_time_style(:medium, _time, _locale, _options) do
    {:ok, {:fallback_style, :medium}}
  end

  defp resolve_time_style(:long, _time, _locale, _options) do
    {:ok, {:fallback_style, :long}}
  end

  defp resolve_time_style(:full, _time, _locale, _options) do
    {:ok, {:fallback_style, :full}}
  end

  defp resolve_time_style(format, _time, _locale, _options) when is_atom(format) do
    {:ok, format}
  end

  # A skeleton given as text is taken as a skeleton atom is, carried as
  # `{:skeleton, text}`.
  defp resolve_time_style({:skeleton, text} = skeleton, _time, _locale, _options)
       when is_binary(text) do
    {:ok, skeleton}
  end

  defp resolve_time_style(format, _time, _locale, _options) do
    {:error,
     Localize.DateTimeIntervalFormatError.exception(
       reason: :unknown_fields,
       fields: :time,
       format: format
     )}
  end

  # A time without one of its fields has no standard pattern, and is written
  # alone in the format of the fields it holds, so its interval takes the
  # hour and minute of the locale's hour cycle: a `-u-hc-` override's, or
  # the cycle its region prefers.
  defp preferred_hour_skeleton(locale) do
    case Localize.Time.hour_format_from_locale(locale) do
      {:ok, cycle} when cycle in [:h11, :h12] -> {:ok, :hm}
      {:ok, cycle} when cycle in [:h23, :h24] -> {:ok, :Hm}
      {:error, _} = error -> error
    end
  end

  # Open-ended intervals. One endpoint is `nil`; format the known
  # endpoint using its normal single-value formatter, then substitute
  # into the locale's `:interval_format_fallback` pattern (which is
  # of the form `[0, " – ", 1]`). For `:open_start`, the known value
  # goes into slot 1 and we trim the leading separator. For
  # `:open_end`, it goes into slot 0 and we trim the trailing separator.
  defp format_open_interval(value, side, options) do
    with {:ok, options} <- Localize.Utils.Helpers.validate_date_time_options(options),
         :ok <- Localize.Calendar.validate_value(value),
         :ok <- validate_string_skeletons(options),
         language_tag = Keyword.get(options, :locale),
         {:ok, formats} <- interval_formats(language_tag, value),
         {:ok, pattern} <- get_fallback_pattern(formats),
         {:ok, formatted} <- format_single_value(value, options) do
      {a, b} =
        case side do
          :open_start -> {"", formatted}
          :open_end -> {formatted, ""}
        end

      # The pattern leaves a space beside the value that is not there, before
      # its separator or after it as it orders its values.
      result =
        [a, b]
        |> Localize.Substitution.substitute(pattern)
        |> IO.iodata_to_binary()
        |> String.trim()

      {:ok, result}
    end
  end

  # ── Output-mode terminals (string | parts) ──────────────────

  # A split interval pattern: the left half formats the value the locale
  # writes first, `from` in every locale but one, and the right half the
  # other, concatenated directly.
  defp format_split(output, from, to, left, right, locale_id, options_map) do
    halves = hour_cycle_split(left, right, Map.get(options_map, :locale))
    latest_first? = latest_first?(Map.get(options_map, :locale, locale_id), from)
    write_split(output, {from, to}, halves, latest_first?, locale_id, options_map)
  end

  defp write_split(:string, dates, {left, right}, latest_first?, locale_id, options_map) do
    {first, second} = in_written_order(dates, latest_first?)

    with {:ok, left_str} <-
           Localize.DateTime.Formatter.format(first, left, locale_id, options_map),
         {:ok, right_str} <-
           Localize.DateTime.Formatter.format(second, right, locale_id, options_map) do
      {:ok, left_str <> right_str}
    end
  end

  defp write_split(:parts, dates, {left, right}, latest_first?, locale_id, options_map) do
    {first, second} = in_written_order(dates, latest_first?)
    {first_source, second_source} = in_written_order({:start_range, :end_range}, latest_first?)

    with {:ok, left_parts} <-
           Localize.DateTime.Formatter.format_to_parts(first, left, locale_id, options_map),
         {:ok, right_parts} <-
           Localize.DateTime.Formatter.format_to_parts(second, right, locale_id, options_map) do
      {:ok,
       join_split_parts(
         tag_source(left_parts, first_source),
         tag_source(right_parts, second_source)
       )}
    end
  end

  # A pair in the order the locale's interval patterns write their two
  # values in. TR35: "The fallback pattern determines the default order of
  # the interval pattern", and with "{1} - {0}" "the first part of the
  # interval patterns in current locale are formatted with the end
  # datetime". `kek`'s Gregorian calendar has the one such pattern in CLDR
  # 49, so its `yMd` item "d/M/y – d/M/y" writes 16 June 2026 to 20 August
  # 2027 as "20/8/2027 – 16/6/2026", as its fallback pattern joins two
  # dates and as ICU4C writes an interval for such a locale.
  defp in_written_order({earlier, later}, true) do
    {later, earlier}
  end

  defp in_written_order(earlier_and_later, false) do
    earlier_and_later
  end

  defp latest_first?(locale_id, value) do
    planned({:localize, :interval_order, plan_locale(locale_id), cldr_calendar_for(value)}, fn ->
      locale_order(locale_id, value)
    end)
  end

  defp locale_order(locale_id, value) do
    case interval_formats(locale_id, value) do
      {:ok, formats} -> Localize.DateTime.Format.interval_order(formats) == :latest_first
      {:error, _no_formats} -> false
    end
  end

  # An interval's halves take a `-u-hc-` hour cycle's hour symbol, as a
  # single time does.
  defp hour_cycle_split(left, right, locale) do
    {Localize.Time.apply_hour_cycle(left, locale), Localize.Time.apply_hour_cycle(right, locale)}
  end

  # The split pattern's separator (" – ") sits at the boundary of the
  # two halves, each tagged with the end of the range it writes, as
  # literal text; retag those bridging literals as `:shared` per ECMA-402.
  defp join_split_parts(left, right) do
    {left_body, left_bridge} = split_trailing_literals(left)
    {right_bridge, right_body} = split_leading_literals(right)

    bridge = Enum.map(left_bridge ++ right_bridge, &Map.put(&1, :source, :shared))
    left_body ++ bridge ++ right_body
  end

  defp split_trailing_literals(parts) do
    {reversed_bridge, reversed_body} =
      parts
      |> Enum.reverse()
      |> Enum.split_while(&(&1.type == :literal))

    {Enum.reverse(reversed_body), Enum.reverse(reversed_bridge)}
  end

  defp split_leading_literals(parts) do
    Enum.split_while(parts, &(&1.type == :literal))
  end

  # Each endpoint formatted by its own {module, value, options} spec,
  # substituted into the locale's interval fallback pattern.
  defp format_fallback(
         :string,
         {left_module, from, from_options},
         {right_module, to, to_options},
         fallback
       ) do
    with {:ok, left_str} <- left_module.to_string(from, from_options),
         {:ok, right_str} <- right_module.to_string(to, to_options) do
      result =
        [left_str, right_str]
        |> Localize.Substitution.substitute(fallback)
        |> IO.iodata_to_binary()

      {:ok, result}
    end
  end

  defp format_fallback(
         :parts,
         {left_module, from, from_options},
         {right_module, to, to_options},
         fallback
       ) do
    with {:ok, left_parts} <- left_module.to_parts(from, from_options),
         {:ok, right_parts} <- right_module.to_parts(to, to_options) do
      parts =
        [tag_source(left_parts, :start_range), tag_source(right_parts, :end_range)]
        |> Localize.Substitution.substitute_parts(fallback)
        |> Enum.map(&Map.put_new(&1, :source, :shared))

      {:ok, parts}
    end
  end

  # The equal-endpoints fallback: a single formatted value, tagged
  # `:shared` throughout in parts mode.
  defp format_single(:string, module, value, options) do
    module.to_string(value, options)
  end

  defp format_single(:parts, module, value, options) do
    with {:ok, parts} <- module.to_parts(value, options) do
      {:ok, tag_source(parts, :shared)}
    end
  end

  defp tag_source(parts, source) do
    Enum.map(parts, &Map.put(&1, :source, source))
  end

  defp get_fallback_pattern(formats) do
    case Map.get(formats, :interval_format_fallback) do
      nil ->
        {:error, Localize.DateTimeIntervalFormatError.exception(reason: :no_fallback)}

      pattern ->
        {:ok, pattern}
    end
  end

  # Dispatch a single value to the appropriate formatter based on its shape.
  # Pure time values (an hour and no date field) go to Time; pure date values
  # (a year, a month or a day, and no hour) go to Date; everything else
  # (including NaiveDateTime, DateTime, and generic maps with both date and
  # time fields) goes to DateTime.
  defp format_single_value(%Time{} = value, options) do
    Localize.Time.to_string(value, options)
  end

  defp format_single_value(%Date{} = value, options) do
    Localize.Date.to_string(value, options)
  end

  defp format_single_value(%DateTime{} = value, options) do
    Localize.DateTime.to_string(value, Keyword.put_new(options, :style, @interval_style))
  end

  defp format_single_value(%NaiveDateTime{} = value, options) do
    Localize.DateTime.to_string(value, Keyword.put_new(options, :style, @interval_style))
  end

  defp format_single_value(value, options) when is_map(value) do
    cond do
      datetime_value?(value) ->
        Localize.DateTime.to_string(value, Keyword.put_new(options, :style, @interval_style))

      date_value?(value) ->
        Localize.Date.to_string(value, options)

      time_value?(value) ->
        Localize.Time.to_string(value, options)

      true ->
        {:error, Localize.DateTimeInvalidInputError.exception(type: :datetime)}
    end
  end

  defp format_single_value(_value, _options) do
    {:error, Localize.DateTimeInvalidInputError.exception(type: :datetime)}
  end

  @doc """
  Same as `to_string/3` but raises on error.

  ### Arguments

  * `from` is a `t:Date.t/0`.

  * `to` is a `t:Date.t/0`.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/3` for the supported options.

  ### Returns

  * The formatted interval as a string.

  * Raises an exception if the interval cannot be formatted.

  ### Examples

      iex> Localize.Interval.to_string!(~D[2022-04-22], ~D[2022-04-25], locale: :en)
      "Apr 22\u2009–\u200925, 2022"

      iex> Localize.Interval.to_string!(~D[2022-01-15], ~D[2022-03-20], locale: :en)
      "Jan 15\u2009–\u2009Mar 20, 2022"

  """
  @spec to_string!(map(), map(), Keyword.t()) :: String.t()
  def to_string!(from, to, options \\ []) do
    case to_string(from, to, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Returns the greatest calendar field difference between
  two dates or datetimes.

  ### Arguments

  * `from` is a date or datetime map.

  * `to` is a date or datetime map.

  ### Returns

  * `{:ok, field}` where field is `:y`, `:M`, `:d`, `:H`, or `:m`.

  * `{:error, %Localize.NoPracticalDifferenceError{}}` if the values
    are equal at every field considered.

  ### Examples

      iex> Localize.Interval.greatest_difference(~D[2022-04-22], ~D[2022-04-27])
      {:ok, :d}

      iex> Localize.Interval.greatest_difference(~D[2021-12-31], ~D[2022-01-01])
      {:ok, :y}

  """
  @spec greatest_difference(map(), map()) ::
          {:ok, :y | :M | :d | :H | :m} | {:error, Exception.t()}
  def greatest_difference(from, to) when is_map(from) and is_map(to) do
    cond do
      Map.get(from, :year) != Map.get(to, :year) or written_years_differ?(from, to) ->
        {:ok, :y}

      differs?(from, to, :month) ->
        {:ok, :M}

      differs?(from, to, :day) ->
        {:ok, :d}

      Map.get(from, :hour) != Map.get(to, :hour) ->
        {:ok, :H}

      Map.get(from, :minute) != Map.get(to, :minute) ->
        {:ok, :m}

      true ->
        {:error, Localize.NoPracticalDifferenceError.exception(from: from, to: to)}
    end
  end

  def greatest_difference(from, _to) when not is_map(from) do
    {:error, Localize.Utils.Helpers.invalid_value(from, "a date, time or datetime")}
  end

  def greatest_difference(_from, to) do
    {:error, Localize.Utils.Helpers.invalid_value(to, "a date, time or datetime")}
  end

  # Two dates of one year field can be written with two years: a fiscal
  # year begun in July holds August of one Gregorian year and February of
  # the next, and each is written with its own (its calendar's
  # `cardinal_year/3`), so the interval writes both.
  #
  # `Calendar.ISO` writes one year for each of its years.
  defp written_years_differ?(%{calendar: Calendar.ISO}, %{calendar: Calendar.ISO}) do
    false
  end

  defp written_years_differ?(%{year: from_year} = from, %{year: to_year} = to)
       when is_integer(from_year) and is_integer(to_year) do
    case {Localize.Calendar.displayed_year(from), Localize.Calendar.displayed_year(to)} do
      {{:ok, from_written}, {:ok, to_written}} -> from_written != to_written
      _not_both_written -> false
    end
  end

  defp written_years_differ?(_from, _to) do
    false
  end

  @doc """
  Returns the locale-independent skeletons for the `:fields` option of `to_string/3`.

  Only the non-default `:fields` selections (`:month`,
  `:month_and_day`, `:year_and_month`) appear here, because only
  those are locale-independent. The default `:date` selection is
  resolved per-locale, mirroring `Localize.Date.to_string/2`'s
  `:format` → skeleton mapping for that locale, so it has no fixed
  entry to list.

  ### Returns

  * A map keyed by field selection (`:month`, `:month_and_day`,
    `:year_and_month`), each value a map of `:format`
    (`:short`, `:medium`, `:long`, `:full`) to the CLDR
    skeleton atom used for that combination.

  ### Example

      iex> Localize.Interval.known_fields()
      %{
        month: %{short: :M, full: :MMM, long: :MMM, medium: :MMM},
        month_and_day: %{short: :Md, full: :MMMEd, long: :MMMEd, medium: :MMMd},
        year_and_month: %{short: :yM, full: :yMMMM, long: :yMMMM, medium: :yMMM}
      }

  """
  @spec known_fields() :: %{
          month: %{short: :M, medium: :MMM, long: :MMM, full: :MMM},
          month_and_day: %{short: :Md, medium: :MMMd, long: :MMMEd, full: :MMMEd},
          year_and_month: %{short: :yM, medium: :yMMM, long: :yMMMM, full: :yMMMM}
        }
  def known_fields do
    @field_skeletons
  end

  # ── Interval pattern resolution ────────────────────────────

  # A whole date at a standard format takes the skeleton of that format's
  # pattern (`standard_date_fields/3`). The other field selections
  # (`:month`, `:month_and_day`, `:year_and_month`) are locale-independent:
  # they describe a deliberate choice of fields unrelated to a single date's
  # standard formats.
  #
  # A skeleton names its fields itself, so it takes the path a standard
  # format's skeleton takes: CLDR's interval item for it, the closest item,
  # or both dates formatted with it around the fallback pattern. CLDR keys
  # interval formats by skeleton, so a format no standard format reaches can
  # be named: `yMMMEd` is "Mon, Jun 15 – Thu, Jun 18, 2026" in `en`.
  defp resolve_fields(:date, skeleton, locale_id, calendar)
       when is_atom(skeleton) and not is_nil(skeleton) do
    with {:ok, interval_formats} <-
           Localize.DateTime.Format.interval_formats(locale_id, calendar) do
      skeleton_or_fallback_style(skeleton, interval_formats, skeleton, {locale_id, calendar})
    end
  end

  # A skeleton given as text names the item it spells, found by its text,
  # and is otherwise matched as a skeleton atom is. The text is carried as
  # `{:skeleton, text}`, which the date, time and date-time formatters take,
  # so no atom is made from it.
  defp resolve_fields(:date, {:skeleton, text} = skeleton, locale_id, calendar) do
    with {:ok, interval_formats} <-
           Localize.DateTime.Format.interval_formats(locale_id, calendar) do
      case interval_key(interval_formats, text) do
        {:ok, key} ->
          {:ok, key}

        :error ->
          skeleton_or_fallback_style(skeleton, interval_formats, skeleton, {locale_id, calendar})
      end
    end
  end

  # A pattern names no interval item, so both dates are formatted with it
  # around the fallback pattern, or one when they differ in no field it shows,
  # as a time interval's pattern is.
  defp resolve_fields(:date, pattern, _locale_id, _calendar) when is_binary(pattern) do
    {:ok, {:fallback_style, pattern}}
  end

  defp resolve_fields(fields, format, _locale_id, _calendar)
       when is_atom(fields) and is_atom(format) do
    case get_in(@field_skeletons, [fields, format]) do
      nil ->
        {:error,
         Localize.DateTimeIntervalFormatError.exception(
           reason: :unknown_fields,
           fields: fields,
           format: format
         )}

      format_key ->
        {:ok, format_key}
    end
  end

  defp resolve_fields(fields, format, _locale_id, _calendar) do
    {:error,
     Localize.DateTimeIntervalFormatError.exception(
       reason: :unknown_fields,
       fields: fields,
       format: format
     )}
  end

  # Use the locale's skeleton when CLDR ships an interval format for it.
  # Otherwise take TR35 §Interval Formats step 2 — the closest entry in the
  # table, which may differ only in field width — before signalling the
  # endpoint-formatting fallback of the final step. Only a genuine miss
  # glues two whole dates together: `de` renders "03.–05.05.2026" from
  # `yMd`, not "03.05.2026 – 05.05.2026", because its `yMMdd` style
  # skeleton is a width adjustment away from a pattern CLDR ships.
  defp skeleton_or_fallback_style(skeleton, interval_formats, format, {locale_id, calendar}) do
    if Map.has_key?(interval_formats, skeleton) do
      {:ok, skeleton}
    else
      case Localize.DateTime.Format.Match.best_interval_match(
             format_text(skeleton),
             locale_id,
             calendar
           ) do
        {:ok, matched_skeleton} -> {:ok, {matched_skeleton, skeleton}}
        :error -> {:ok, {:fallback_style, format}}
      end
    end
  end

  # TR35 step 2 matches on fields, not widths, so the pattern that comes back
  # spells its fields at the *matched* skeleton's widths. Adjust them to the
  # widths actually requested — a `yMMMd` pattern answering a requested
  # `yMMMMd` must still render "June", not "Jun" — subject to the same rule
  # that governs `availableFormats`: where the matched skeleton already
  # states the requested width, the locale's own choice stands.
  defp adjust_interval_widths(pattern, nil, _format_key) do
    {:ok, pattern}
  end

  defp adjust_interval_widths(pattern, requested_skeleton, format_key) do
    {:ok, skeleton_tokens} =
      requested_skeleton
      |> format_text()
      |> Localize.DateTime.Format.Match.tokenize_skeleton()

    Localize.DateTime.Format.Match.adjust_field_lengths(pattern, skeleton_tokens, format_key)
  end

  # ── Interval splitting ─────────────────────────────────────

  @doc """
  Splits an interval format string into `[left, right]` halves
  at the point where a format character repeats.

  ### Arguments

  * `interval` is an interval format pattern string.

  ### Returns

  * `{:ok, [left, right]}` where `left` and `right` are the two
    halves of the interval pattern.

  * `{:error, exception}` if the pattern is malformed, has no
    repeating field, or is not a string.

  ### Example

      iex> Localize.Interval.split_interval("MMM d – d")
      {:ok, ["MMM d – ", "d"]}

  """
  @spec split_interval(term()) :: {:ok, [String.t()]} | {:error, Exception.t()}
  # A binary that is not UTF-8 is no pattern, and the split walks the pattern
  # by code point, so it is refused before the walk.
  def split_interval(interval) when is_binary(interval) do
    if String.valid?(interval) do
      case do_split_interval(interval, [], "") do
        [_, _] = result ->
          {:ok, result}

        {:error, _} = error ->
          error
      end
    else
      invalid_interval_format(interval)
    end
  end

  def split_interval(interval) do
    invalid_interval_format(interval)
  end

  defp invalid_interval_format(interval) do
    {:error,
     Localize.DateTimeIntervalFormatError.exception(
       reason: :invalid_format,
       detail: inspect(interval)
     )}
  end

  defp do_split_interval("", _acc, left) do
    {:error,
     Localize.DateTimeIntervalFormatError.exception(
       reason: :invalid_format,
       detail: left
     )}
  end

  # Quoted strings pass through
  defp do_split_interval(<<"'", rest::binary>>, acc, left) do
    case String.split(rest, "'", parts: 2) do
      [literal, rest] ->
        do_split_interval(rest, acc, left <> "'" <> literal <> "'")

      [_] ->
        {:error, Localize.DateTimeIntervalFormatError.exception(reason: :unterminated_quote)}
    end
  end

  # Non-format characters pass through
  defp do_split_interval(<<c::utf8, rest::binary>>, acc, left)
       when c not in ?a..?z and c not in ?A..?Z do
    do_split_interval(rest, acc, left <> List.to_string([c]))
  end

  # Format characters — check for repeats of 1-5
  defp do_split_interval(
         <<c, c, c, c, c, rest::binary>>,
         acc,
         left
       )
       when c in ?a..?z or c in ?A..?Z do
    ch = <<c>>
    repeated = String.duplicate(ch, 5)

    if already_seen?(ch, acc) do
      [left, repeated <> rest]
    else
      do_split_interval(rest, [ch | acc], left <> repeated)
    end
  end

  defp do_split_interval(<<c, c, c, c, rest::binary>>, acc, left)
       when c in ?a..?z or c in ?A..?Z do
    ch = <<c>>
    repeated = String.duplicate(ch, 4)

    if already_seen?(ch, acc) do
      [left, repeated <> rest]
    else
      do_split_interval(rest, [ch | acc], left <> repeated)
    end
  end

  defp do_split_interval(<<c, c, c, rest::binary>>, acc, left)
       when c in ?a..?z or c in ?A..?Z do
    ch = <<c>>
    repeated = String.duplicate(ch, 3)

    if already_seen?(ch, acc) do
      [left, repeated <> rest]
    else
      do_split_interval(rest, [ch | acc], left <> repeated)
    end
  end

  defp do_split_interval(<<c, c, rest::binary>>, acc, left)
       when c in ?a..?z or c in ?A..?Z do
    ch = <<c>>
    repeated = String.duplicate(ch, 2)

    if already_seen?(ch, acc) do
      [left, repeated <> rest]
    else
      do_split_interval(rest, [ch | acc], left <> repeated)
    end
  end

  defp do_split_interval(<<c, rest::binary>>, acc, left)
       when c in ?a..?z or c in ?A..?Z do
    ch = <<c>>

    if already_seen?(ch, acc) do
      [left, ch <> rest]
    else
      do_split_interval(rest, [ch | acc], left <> ch)
    end
  end

  # Equivalence classes for interval splitting
  defp already_seen?("Q", acc) do
    "Q" in acc || "q" in acc
  end

  defp already_seen?("q", acc) do
    "Q" in acc || "q" in acc
  end

  defp already_seen?("L", acc) do
    "L" in acc || "M" in acc
  end

  defp already_seen?("M", acc) do
    "L" in acc || "M" in acc
  end

  defp already_seen?("E", acc) do
    "E" in acc || "e" in acc || "c" in acc
  end

  defp already_seen?("e", acc) do
    "E" in acc || "e" in acc || "c" in acc
  end

  defp already_seen?("c", acc) do
    "E" in acc || "e" in acc || "c" in acc
  end

  defp already_seen?(c, acc) do
    c in acc
  end

  @doc """
  Parses a localized date interval.

  The inverse of `to_string/3` for an interval of dates; an interval of times or of dates and times, which `to_string/3` also writes, is not read. Accepts either a single string, such as `"May 5 – 10, 2026"`, or a 2-tuple `{from_string, to_string}` for two-input UIs that already have the endpoints split.

  A single string is read with the locale's interval formats, in which the two dates share the fields written once, and otherwise cut where the locale's fallback pattern or a separator people write, a dash or "to", has a date on each side, each read as `Localize.Date.parse/2` reads it. The spaces about an interval format's dash may be left out or put in. Two dates written without a year are of the reference date's year, as a date alone is, and the later is of the year after where it would otherwise come before the earlier: "Dec 28 – Jan 3" ends in the January that follows. Two weeks written without a year are read the same way by their week-based years: "Sun (week: 53) – Mon (week: 1)" ends the day after it begins.

  The result is a `t:Date.Range.t/0` whose endpoints share the calendar named by the `:calendar` option, which defaults to `Calendar.ISO`.

  ### Arguments

  * `input` is either a binary or a `{from_binary, to_binary}` tuple.

  * `options` is a keyword list of options.

  ### Options

  Same as `Localize.Date.parse/2` — `:locale`, `:calendar`, `:format`,
  `:reference_date`, `:as`. As there, `:calendar` is a calendar module and
  the endpoints are returned in it. `:format` is the interval's own format, as `to_string/3`
  takes it, and the text is read as two dates are written at it: with the
  patterns of the format's interval format, in which the two share the
  fields written once ("Jun 16 – 20, 2026" at `:medium`); as two dates each
  written whole with the format, either side of the locale's separator; and
  as one date, which two dates alike in every field the format writes are
  written as, read as the range of that date alone. No pattern of another
  format is tried. Plus:

  * `:allow_inverted` is a boolean. When `true`, an end-before-start
    interval is returned as-is, since `Date.range/3` builds a descending
    range. When `false`, the default, an inverted interval is rejected
    with a `t:Localize.DateRangeParseError.t/0`. Applies only when
    `as: :struct`, the default; `as: :map` skips the comparison because
    partial maps may not carry enough fields to compare.

  ### Returns

  * `{:ok, range}`, a `t:Date.Range.t/0`, when `as: :struct`, or

  * `{:ok, {from_map, to_map}}` when `as: :map`. Each endpoint is a field
    map; missing fields are inherited from the other endpoint per the
    CLDR interval convention, so `"May 5 – May 10, 2026"` yields two maps
    both carrying `:year`. A field given a value no date has is an error,
    never inherited, or

  * `{:error, exception}`, a `t:Localize.DateParseError.t/0` or
    `t:Localize.DateRangeParseError.t/0`, on failure, or a
    `t:Localize.InvalidValueError.t/0` if an endpoint is not a string or
    an option is malformed.

  ### Examples

      iex> {:ok, range} = Localize.Interval.parse({"2026-05-05", "2026-05-10"})
      iex> {range.first, range.last}
      {~D[2026-05-05], ~D[2026-05-10]}

      iex> Localize.Interval.parse("May 5 – May 10, 2026", locale: :en, as: :map)
      {:ok,
       {%{calendar: Calendar.ISO, year: 2026, month: 5, day: 5},
        %{calendar: Calendar.ISO, year: 2026, month: 5, day: 10}}}

      iex> {:ok, range} = Localize.Interval.parse("May 5, 2026 – May 10, 2026", locale: :en)
      iex> {range.first, range.last}
      {~D[2026-05-05], ~D[2026-05-10]}

      iex> Localize.Interval.parse("May 5–10, 2026", locale: :en)
      {:ok, Date.range(~D[2026-05-05], ~D[2026-05-10])}

      iex> Localize.Interval.parse("May 5 – 10", locale: :en, reference_date: ~D[2026-01-01])
      {:ok, Date.range(~D[2026-05-05], ~D[2026-05-10])}

  """
  @spec parse(String.t() | {String.t(), String.t()}, Keyword.t()) ::
          {:ok, Date.Range.t() | {map(), map()}} | {:error, Exception.t()}
  def parse(input, options \\ [])

  def parse({from_string, to_string}, options) do
    with {:ok, from_string, _options} <-
           Localize.DateTime.ParseOptions.prepare(from_string, options),
         {:ok, to_string, options} <- Localize.DateTime.ParseOptions.prepare(to_string, options) do
      Localize.Date.Parser.parse_range_pair(from_string, to_string, options)
    end
  end

  def parse(input, options) do
    with {:ok, input, options} <- Localize.DateTime.ParseOptions.prepare(input, options) do
      Localize.Date.Parser.parse_range(input, options)
    end
  end

  @doc false
  # The patterns an interval of two whole dates is written with at
  # `format`, for the reader of one: the patterns of the interval item the
  # formatter takes for the format (`resolve_date_fields/5`), one for each
  # difference the item has a pattern for, each adjusted to the format's
  # widths as the formatter adjusts it (`interval_split/6`): the patterns
  # it writes by default, and the variants an item has beside them, which
  # it writes only where it is asked to. A format with no item has none, a
  # pattern among them: its dates are written in full around the fallback
  # pattern.
  @spec written_patterns(atom() | String.t(), Localize.locale(), module(), Keyword.t()) ::
          {:ok, {defaults :: [String.t()], variants :: [String.t()]}} | {:error, Exception.t()}
  def written_patterns(format, locale, calendar_module, options \\ [])

  def written_patterns(format, locale, calendar_module, options)
      when is_atom(format) and not is_nil(format) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} ->
        interval_item_patterns(format, language_tag, calendar_module, options)

      {:error, _not_a_locale} = error ->
        error
    end
  end

  def written_patterns(_pattern, _locale, _calendar_module, _options) do
    {:ok, {[], []}}
  end

  defp interval_item_patterns(format, language_tag, calendar_module, options) do
    calendar = Localize.Calendar.cldr_calendar_type(calendar_module)

    with {:ok, formats} <- Localize.DateTime.Format.interval_formats(language_tag, calendar),
         {:ok, item} <- written_item(format, {language_tag, calendar}, options) do
      {:ok, item_patterns(formats, item)}
    end
  end

  defp written_item(format, {locale_id, _calendar} = lookup, options)
       when format in [:short, :medium, :long, :full] do
    case resolve_locale(Keyword.get(options, :locale, locale_id)) do
      {:ok, language_tag} -> standard_date_fields(format, language_tag, lookup, options)
      {:error, _not_a_locale} = error -> error
    end
  end

  defp written_item(skeleton, {locale_id, calendar}, _options) do
    resolve_fields(:date, skeleton, locale_id, calendar)
  end

  defp item_patterns(_formats, {:fallback_style, _format}) do
    {[], []}
  end

  defp item_patterns(formats, {format_key, requested_skeleton}) do
    adjusted_patterns(Map.get(formats, format_key), format_key, requested_skeleton)
  end

  defp item_patterns(formats, format_key) do
    adjusted_patterns(Map.get(formats, format_key), format_key, nil)
  end

  defp adjusted_patterns(%{} = item, format_key, requested_skeleton) do
    patterns = Map.values(item)
    defaults = for pattern <- patterns, text <- default_text(pattern), do: text
    variants = for %{variant: text} <- patterns, is_binary(text), do: text

    adjusted = fn texts ->
      for text <- Enum.uniq(texts),
          {:ok, adjusted} <- [adjust_interval_widths(text, requested_skeleton, format_key)],
          do: adjusted
    end

    {adjusted.(defaults), adjusted.(variants -- defaults)}
  end

  defp adjusted_patterns(_no_item, _format_key, _requested_skeleton) do
    {[], []}
  end

  defp default_text(pattern) when is_binary(pattern) do
    [pattern]
  end

  defp default_text(%{default: pattern}) when is_binary(pattern) do
    [pattern]
  end

  defp default_text(_other) do
    []
  end

  # ── Locale resolution ──────────────────────────────────────

  # The canonical form of a validated locale is the tag, which is what the data
  # lookups are given: `Localize.Locale.get/3` reads the id out of a tag for
  # 299 ns where it derives one from an id for 1,582. The id is pattern matched
  # out of the tag for the callers that key on it.
  defp resolve_locale(locale) do
    Localize.validate_locale(locale)
  end
end
