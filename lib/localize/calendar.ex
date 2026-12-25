defmodule Localize.Calendar do
  @moduledoc """
  Calendar localization functions for retrieving locale-specific
  names for eras, months, days, quarters, and day periods.

  Also provides territory-based week preferences (first day of week,
  weekend days) and functions to produce localized date part strings
  from `Date`, `DateTime`, and `NaiveDateTime` structs.

  ## Display names

  The `display_name/3` function provides a unified API for
  localized calendar-related names, modeled on the JavaScript
  `Intl.DisplayNames` API:

  | Type | Value | Example result |
  |---|---|---|
  | `:calendar` | `:gregorian` | `"Gregorian Calendar"` |
  | `:era` | `1` | `"Anno Domini"` |
  | `:month` | `1` | `"January"` |
  | `:day_of_week` | `1` (ISO Monday) | `"Monday"` |
  | `:quarter` | `1` | `"1st quarter"` |
  | `:day_period` | `:am` | `"AM"` |
  | `:date_time_field` | `:year` | `"year"` |

  All types support `:locale` and `:style` options. The `:month`,
  `:day_of_week`, `:quarter`, and `:day_period` types also support a
  `:context` option (`:format` or `:stand_alone`).

  `:style` is the display width — `:wide` (the default),
  `:abbreviated`, `:narrow`, or `:short`. Widths vary by type:
  only the day types carry `:short`, and a width the type does not
  have returns an error naming the widths it does.

  ## Naming a date's parts

  `localize/3` is the same lookup addressed by a date rather than
  by an explicit value: `localize(~D[2019-06-01], :month)` and
  `display_name(:month, 6)` both return `{:ok, "June"}`. It derives
  the part's value from the date and delegates, so the two take the
  same options and always agree. Use it when you have a date, and
  `display_name/3` when you have the value itself.

  ## Data access

  Lower-level data access functions (`eras/2`, `months/2`,
  `days/2`, `quarters/2`, `day_periods/2`) return full data
  maps for use in formatting pipelines.

  """

  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.LanguageTag

  @acceptable_calendars [
    :gregorian,
    :buddhist,
    :chinese,
    :coptic,
    :dangi,
    :ethiopic,
    :ethiopic_amete_alem,
    :hebrew,
    :indian,
    :islamic,
    :islamic_civil,
    :islamic_rgsa,
    :islamic_tbla,
    :islamic_umalqura,
    :japanese,
    :persian,
    :roc
  ]

  @parts [:era, :quarter, :month, :day_of_week, :days_of_week, :day_period]

  @type part :: :era | :quarter | :month | :day_of_week | :days_of_week | :day_period
  @type format :: :wide | :abbreviated | :narrow
  @type context :: :format | :stand_alone

  @days 1..7 |> Enum.to_list()
  @the_world :"001"
  @calendar_provider_key {__MODULE__, :calendar_provider}

  # ISO day numbers for the -u-fw- (first day of week) extension values.
  @first_day_from_fw %{mon: 1, tue: 2, wed: 3, thu: 4, fri: 5, sat: 6, sun: 7}

  @display_name_types [
    :calendar,
    :era,
    :quarter,
    :month,
    :day_of_week,
    :day_period,
    :date_time_field
  ]

  @date_time_fields [
    :era,
    :year,
    :quarter,
    :month,
    :week,
    :weekday,
    :day,
    :day_period,
    :hour,
    :minute,
    :second,
    :zone
  ]

  # The related Gregorian year in which the first sixty-year cycle began, as
  # ICU counts the cycles of the Chinese and Dangi calendars: 2637 BC.
  @first_cyclic_year -2636

  # The callbacks Localize puts to a calendar other than `Calendar.ISO`, which
  # every calendar implementing the Calendrical behaviour answers: the
  # behaviour's own, and every callback of the `Calendar` behaviour it
  # extends, which Localize reaches directly and through `Date.convert/2`,
  # `Date.shift/2` and their kin.
  # CLDR's leap-year name of a month (`7_yeartype_leap`, the Hebrew "Adar II")
  # is keyed by an atom. The keys are built here from the closed set of month
  # numbers, so no atom is made at runtime.
  @leap_year_name_keys Map.new(1..13, &{&1, :"#{&1}_yeartype_leap"})

  # The structs a calendar's own constructor builds, through Elixir or the
  # calendar: their calendar answers for them, so it is matched and not
  # checked again.
  @date_time_structs [Date, Time, NaiveDateTime, DateTime]

  @doc """
  Returns the list of known CLDR calendar types.

  ### Returns

  * A list of calendar type atoms.

  ### Examples

      iex> calendars = Localize.Calendar.known_calendars()
      iex> :gregorian in calendars and :buddhist in calendars and :hebrew in calendars
      true

  """
  @spec known_calendars() :: [atom(), ...]
  def known_calendars do
    @acceptable_calendars
  end

  # ── Display names ─────────────────────────────────────────────

  @doc """
  Returns a localized display name for a calendar-related item.

  This is a unified API for retrieving localized names for
  calendar systems, date-time fields, eras, months, days, quarters,
  and day periods — modeled on the JavaScript `Intl.DisplayNames`
  API.

  ### Summary

  | Type | Value | Example result |
  |---|---|---|
  | `:calendar` | `:gregorian` | `"Gregorian Calendar"` |
  | `:era` | `1` | `"Anno Domini"` |
  | `:month` | `1` | `"January"` |
  | `:day_of_week` | `1` (ISO Monday) | `"Monday"` |
  | `:quarter` | `1` | `"1st quarter"` |
  | `:day_period` | `:am` | `"AM"` |
  | `:date_time_field` | `:year` | `"year"` |

  ### Arguments

  * `type` is the type of calendar item. One of:

    * `:calendar` — a calendar system name, in CLDR's form
      (`:gregorian`) or its BCP 47 form (`:gregory`).

    * `:era` — an era name by index (e.g., `1` for AD).

    * `:quarter` — a quarter name by number (1–4).

    * `:month` — a month name by number (1–12).

    * `:day_of_week` — a day-of-week name by ISO day number (1–7,
      Monday–Sunday).

    * `:day_period` — a day period name (e.g., `:am`, `:pm`,
      `:noon`, `:midnight`).

    * `:date_time_field` — a date-time field label (e.g.,
      `:year`, `:month`, `:day`, `:hour`, `:minute`, `:second`).

  * `value` is the value to look up. The type depends on
    the `type` argument (see above).

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  * `:style` is the display width. One of `:wide` (default),
    `:abbreviated`, `:narrow`, or `:short`. Not all styles are
    available for all types.

  * `:context` is `:format` (default) or `:stand_alone`.
    Applies to `:month`, `:day_of_week`, `:quarter`, and `:day_period`.

  * `:day_period` — if set to `:variant`, uses variant day period
    names ("am"/"pm" instead of "AM"/"PM" in English). Applies to
    the `:day_period` type.

  * `:calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour, whose names are given. The
    default is `Calendar.ISO`. A CLDR calendar type such as `:hebrew` is
    not a calendar and is refused. An era takes the calendar's own name
    where it names its eras through `era_names/1`. Does not apply to the
    `:calendar` type.

  * `:prefer` applies to the `:calendar` type. It is `:standard` (the
    default) for the full name, "Gregorian Calendar", or `:menu` for the
    short name CLDR gives for a menu of calendars, "Gregorian".

  * `:capitalization` is the context the name stands in, as CLDR's
    context transforms case it: `:middle_of_sentence` (the default)
    leaves the name as CLDR writes it, `:begin_sentence` titlecases its
    first word, and `:ui_list_or_menu` or `:stand_alone` case it as the
    display locale's data says, so a French language name is "Français"
    in a menu. See `Localize.ContextTransform`.

  ### Returns

  * `{:ok, name}` where `name` is the localized display name.

  * `{:error, exception}` if the value is not found.

  ### Examples

      iex> Localize.Calendar.display_name(:calendar, :gregorian)
      {:ok, "Gregorian Calendar"}

      iex> Localize.Calendar.display_name(:calendar, :gregory, prefer: :menu)
      {:ok, "Gregorian"}

      iex> Localize.Calendar.display_name(:month, 1)
      {:ok, "January"}

      iex> Localize.Calendar.display_name(:month, 1, style: :abbreviated)
      {:ok, "Jan"}

      iex> Localize.Calendar.display_name(:day_of_week, 1)
      {:ok, "Monday"}

      iex> Localize.Calendar.display_name(:day_of_week, 1, style: :narrow)
      {:ok, "M"}

      iex> Localize.Calendar.display_name(:day_period, :am)
      {:ok, "AM"}

      iex> Localize.Calendar.display_name(:date_time_field, :year)
      {:ok, "year"}

      iex> Localize.Calendar.display_name(:era, 1)
      {:ok, "Anno Domini"}

      iex> Localize.Calendar.display_name(:quarter, 1, style: :abbreviated)
      {:ok, "Q1"}

  """
  @spec display_name(atom(), term(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def display_name(type, value, options \\ [])

  def display_name(:calendar, calendar_type, options) when is_keyword_list(options) do
    name_options = [
      locale: Keyword.get_lazy(options, :locale, &Localize.get_locale/0),
      prefer: Keyword.get(options, :prefer, :standard)
    ]

    :calendar
    |> Localize.Locale.LocaleDisplay.type_name(calendar_type, name_options)
    |> calendar_name(calendar_type, name_options[:prefer])
    |> capitalize_name(:calendar, options)
  end

  def display_name(:date_time_field, field, options)
      when field in @date_time_fields and is_keyword_list(options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    style = map_field_style(Keyword.get(options, :style, :wide))

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, date_fields} <- Localize.Locale.get(language_tag, [:date_fields]) do
      date_fields
      |> Map.get(field)
      |> get_in([style, :display_name])
      |> unwrap_localized_name()
      |> wrap_or_invalid(field, "a known date-time field")
      |> capitalize_name(:date_time_field, options)
    end
  end

  def display_name(:era, era_index, options) when is_keyword_list(options) do
    era_index
    |> era_display_name(options)
    |> capitalize_name(:era, options)
  end

  def display_name(:quarter, quarter, options)
      when quarter in 1..4 and is_keyword_list(options) do
    lookup_calendar_field(:quarters, quarter, options, "1..4")
  end

  def display_name(:month, month, options) when month in 1..13 and is_keyword_list(options) do
    :months
    |> lookup_calendar_field(month, options, "1..13")
    |> capitalize_name(:month, options)
  end

  def display_name(:day_of_week, day, options) when day in 1..7 and is_keyword_list(options) do
    :days
    |> lookup_calendar_field(day, options, "1..7 (ISO day)")
    |> capitalize_name(:day_of_week, options)
  end

  def display_name(:day_period, period, options) when is_keyword_list(options) do
    lookup_calendar_field(
      :day_periods,
      period,
      options,
      "a day period atom (:am, :pm, :noon, :midnight, etc.)",
      style: :abbreviated,
      unwrap: true
    )
  end

  def display_name(_type, _value, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def display_name(type, value, _options) when type in @display_name_types do
    {:error, invalid_display_value_error(value, "a valid value for #{inspect(type)}")}
  end

  def display_name(type, _value, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: type,
       expected: "a known display name type",
       allowed_values: @display_name_types,
       context: "Calendar.display_name"
     )}
  end

  # Applies the `:capitalization` option with the CLDR context-transform
  # usage of the name: format or stand-alone month and day names, eras,
  # date-time fields and calendar names. Quarters and day periods have no
  # usage, and narrow months, days and eras are left as they are.
  defp capitalize_name(result, type, options) do
    style = Keyword.get(options, :style, :wide)
    context = Keyword.get(options, :context, :format)

    case calendar_usage(type, style, context) do
      nil ->
        result

      usage ->
        locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
        Localize.ContextTransform.capitalize(result, usage, options, locale)
    end
  end

  defp calendar_usage(type, :narrow, _context) when type in [:month, :day_of_week, :era] do
    nil
  end

  defp calendar_usage(:month, _style, :stand_alone) do
    :month_standalone_except_narrow
  end

  defp calendar_usage(:month, _style, _context) do
    :month_format_except_narrow
  end

  defp calendar_usage(:day_of_week, _style, :stand_alone) do
    :day_standalone_except_narrow
  end

  defp calendar_usage(:day_of_week, _style, _context) do
    :day_format_except_narrow
  end

  defp calendar_usage(:era, :abbreviated, _context) do
    :era_abbr
  end

  defp calendar_usage(:era, _style, _context) do
    :era_name
  end

  defp calendar_usage(:date_time_field, _style, _context) do
    :calendar_field
  end

  defp calendar_usage(:calendar, _style, _context) do
    :key_value
  end

  @doc """
  Same as `display_name/3` but raises on error.

  ### Arguments

  * `type` is the type of calendar item (`:calendar`, `:era`,
    `:quarter`, `:month`, `:day_of_week`, `:day_period`, or
    `:date_time_field`). See `display_name/3`.

  * `value` is the value to look up. The type depends on the
    `type` argument.

  * `options` is a keyword list of options.

  ### Options

  See `display_name/3` for the supported options.

  ### Returns

  * The localized display name as a string.

  * Raises an exception if the value is not found.

  ### Examples

      iex> Localize.Calendar.display_name!(:month, 1)
      "January"

      iex> Localize.Calendar.display_name!(:quarter, 1, style: :abbreviated)
      "Q1"

  """
  @spec display_name!(
          :calendar | :era | :quarter | :month | :day_of_week | :day_period | :date_time_field,
          term(),
          Keyword.t()
        ) :: String.t()
  def display_name!(type, value, options \\ []) do
    case display_name(type, value, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  # Map :wide/:short style names to date_fields width keys
  defp map_field_style(:wide) do
    :standard
  end

  defp map_field_style(:short) do
    :short
  end

  defp map_field_style(:narrow) do
    :narrow
  end

  defp map_field_style(style) do
    style
  end

  # Shared implementation for the calendar-data lookup clauses
  # (:era, :quarter, :month, :day_of_week, :day_period). Each takes the same
  # shape: resolve locale → load CLDR data for the given key → walk
  # `[context, style, value]` (or `[style, value]` for :era) → return
  # the localised name or an InvalidValueError. Per-clause variations
  # are captured by the `defaults` keyword: `style:` overrides the
  # default `:wide`, and `unwrap: true` peels the `%{default: name}`
  # shape that day-period entries can take.
  # A calendar with no full name is not one the locale knows. One without
  # a menu name may still be known, so that answer stays as `type_name/3`
  # gives it.
  defp calendar_name({:error, %Localize.ItemNotFoundError{}}, calendar_type, :standard) do
    {:error, Localize.UnknownCalendarError.exception(calendar: calendar_type)}
  end

  defp calendar_name(result, _calendar_type, _prefer) do
    result
  end

  defp lookup_calendar_field(data_key, value, options, expected, defaults \\ []) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    style = Keyword.get(options, :style, Keyword.get(defaults, :style, :wide))
    unwrap? = Keyword.get(defaults, :unwrap, false)

    with {:ok, calendar_type} <- names_calendar_type(options, data_key),
         {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, data} <- get_calendar_data_raw(language_tag, calendar_type, data_key),
         {:ok, styles} <- field_styles(data, data_key, options),
         {:ok, names} <- field_names(styles, style) do
      names
      |> Map.get(value)
      |> maybe_unwrap_name(unwrap?, options)
      |> wrap_or_invalid(value, expected)
    end
  end

  # An era named by the calendar module of the `:calendar` option takes the
  # calendar's own name where it names its eras, as `localize/3` names a
  # date's era, and otherwise CLDR's.
  defp era_display_name(era_index, options) do
    case option_era_names(options) do
      {:ok, names} -> own_era_name(names, era_index, Keyword.get(options, :style, :wide))
      {:error, _reason} = error -> error
      :cldr -> lookup_calendar_field(:eras, era_index, options, "a valid era index", style: :wide)
    end
  end

  # `localize/3` asks the calendar for its own era names before it passes
  # the CLDR calendar type it names a date's era from.
  defp option_era_names(options) do
    calendar = Keyword.get(options, :calendar, Calendar.ISO)
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)

    if Keyword.has_key?(options, :cldr_calendar_type) do
      :cldr
    else
      with :ok <- validate_calendar(calendar) do
        own_era_names(calendar, locale)
      end
    end
  end

  # The CLDR calendar whose data names a field: the one `localize/3` derives
  # from the date it names, which it passes as `:cldr_calendar_type`, or that
  # of the `:calendar` option, a calendar module.
  defp names_calendar_type(options, data_key) do
    case Keyword.fetch(options, :cldr_calendar_type) do
      {:ok, calendar_type} -> {:ok, calendar_type}
      :error -> option_calendar_type(Keyword.get(options, :calendar, Calendar.ISO), data_key)
    end
  end

  defp option_calendar_type(calendar, data_key) do
    with :ok <- validate_calendar(calendar) do
      {:ok, field_calendar_type(calendar, data_key)}
    end
  end

  defp field_calendar_type(calendar, :eras) do
    era_calendar_type(calendar)
  end

  defp field_calendar_type(calendar, _data_key) do
    cldr_calendar_type(calendar)
  end

  # `:eras` are keyed by style alone; every other calendar field is
  # keyed by context (`:format` / `:stand_alone`) first.
  defp field_styles(data, :eras, _options) do
    {:ok, data}
  end

  defp field_styles(data, _data_key, options) do
    context = Keyword.get(options, :context, :format)

    case Map.get(data, context) do
      styles when is_map(styles) -> {:ok, styles}
      _ -> {:error, invalid_field_option_error(:context, context, data)}
    end
  end

  # A style the field does not carry is a bad `:style` option, not a
  # bad value, so the error names the style and lists what the field
  # actually has. Widths vary by field — only `:days` has `:short` —
  # which is why the available set is read from the data rather than
  # hard-coded.
  defp field_names(styles, style) do
    case Map.get(styles, style) do
      names when is_map(names) -> {:ok, names}
      _ -> {:error, invalid_field_option_error(:style, style, styles)}
    end
  end

  defp invalid_field_option_error(option, value, available) do
    Localize.InvalidValueError.exception(
      value: value,
      expected: "a #{inspect(option)} supported by this calendar field",
      allowed_values: available |> Map.keys() |> Enum.sort(),
      context: "Calendar.display_name"
    )
  end

  # Some CLDR fields (day-period names, date-field display names) wrap
  # the binary in `%{default: name}` when an `alt` variant exists.
  # Unwrap to the binary; pass plain binaries through; return nil
  # for anything else so the caller's `wrap_or_invalid/3` produces
  # the not-found error.
  defp unwrap_localized_name(value) do
    unwrap_localized_name(value, false)
  end

  # `day_period: :variant` selects the CLDR `alt` name where the field has
  # one ("am" rather than "AM"), falling back to the default when it
  # does not.
  defp unwrap_localized_name(value, true) when is_map(value) do
    Map.get(value, :variant) || Map.get(value, :default)
  end

  defp unwrap_localized_name(%{default: name}, _variant?) do
    name
  end

  defp unwrap_localized_name(name, _variant?) when is_binary(name) do
    name
  end

  defp unwrap_localized_name(_value, _variant?) do
    nil
  end

  defp maybe_unwrap_name(value, true, options) do
    unwrap_localized_name(value, Keyword.get(options, :day_period) == :variant)
  end

  defp maybe_unwrap_name(value, false, _options) do
    value
  end

  defp wrap_or_invalid(nil, value, expected) do
    {:error, invalid_display_value_error(value, expected)}
  end

  defp wrap_or_invalid(name, _value, _expected) do
    {:ok, name}
  end

  defp invalid_display_value_error(value, expected) do
    Localize.InvalidValueError.exception(
      value: value,
      expected: expected,
      context: "Calendar.display_name"
    )
  end

  # ── Locale data access ─────────────────────────────────────────

  @doc """
  Returns the era names for a locale and calendar.

  The names are CLDR's for the calendar its eras are counted in, unless
  the calendar names its own eras through `era_names/1`.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, era_data}` where `era_data` is a map keyed by format
    (`:abbreviated`, `:wide`, `:narrow`) and era index.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, eras} = Localize.Calendar.eras(:en)
      iex> get_in(eras, [:abbreviated, 1])
      "AD"

  """
  @spec eras(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def eras(locale, calendar \\ Calendar.ISO)

  def eras(locale, calendar) when is_atom(calendar) do
    with :ok <- validate_calendar(calendar) do
      calendar_eras(calendar, locale)
    end
  end

  def eras(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the quarter names for a locale and calendar.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, quarter_data}` where `quarter_data` is a map keyed
    by context (`:format`, `:stand_alone`), then format, then quarter
    number.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, quarters} = Localize.Calendar.quarters(:en)
      iex> get_in(quarters, [:format, :abbreviated, 2])
      "Q2"

  """
  @spec quarters(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def quarters(locale, calendar \\ Calendar.ISO)

  def quarters(locale, calendar) when is_atom(calendar) do
    calendar_names(locale, calendar, :quarters)
  end

  def quarters(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the month names for a locale and calendar.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, month_data}` where `month_data` is a map keyed by
    context (`:format`, `:stand_alone`), then format, then month
    number.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, months} = Localize.Calendar.months(:en)
      iex> get_in(months, [:format, :wide, 6])
      "June"

  """
  @spec months(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def months(locale, calendar \\ Calendar.ISO)

  def months(locale, calendar) when is_atom(calendar) do
    calendar_names(locale, calendar, :months)
  end

  def months(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the day names for a locale and calendar.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, day_data}` where `day_data` is a map keyed by context
    (`:format`, `:stand_alone`), then format, then ISO day number
    (1 = Monday through 7 = Sunday).

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, days} = Localize.Calendar.days(:en)
      iex> get_in(days, [:format, :wide, 6])
      "Saturday"

  """
  @spec days(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def days(locale, calendar \\ Calendar.ISO)

  def days(locale, calendar) when is_atom(calendar) do
    calendar_names(locale, calendar, :days)
  end

  def days(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the day period names for a locale and calendar.

  Day periods include AM/PM indicators and may include
  additional periods like noon, midnight, morning, afternoon,
  evening, and night.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, day_period_data}` where `day_period_data` is a map
    keyed by context, format, period, and variant.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, periods} = Localize.Calendar.day_periods(:en)
      iex> get_in(periods, [:format, :abbreviated, :am, :default])
      "AM"

  """
  @spec day_periods(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def day_periods(locale, calendar \\ Calendar.ISO)

  def day_periods(locale, calendar) when is_atom(calendar) do
    calendar_names(locale, calendar, :day_periods)
  end

  def day_periods(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the cyclic year names for a locale and calendar.

  Cyclic year names are used by some calendar systems (such as
  Chinese and Dangi) that follow a 60-year cycle of named years.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, cyclic_year_data}` where `cyclic_year_data` is a map
    of cyclic name sets.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

  Calendrical's Chinese calendar names its years from CLDR's `:chinese`
  data:

      iex> {:ok, cyclic} = Localize.Calendar.cyclic_years(:en, Calendrical.Chinese)
      iex> Map.keys(cyclic) |> Enum.sort()
      [:day_parts, :days, :months, :solar_terms, :years, :zodiacs]

      iex> {:ok, cyclic} = Localize.Calendar.cyclic_years(:en, Calendrical.Chinese)
      iex> get_in(cyclic, [:zodiacs, :format, :abbreviated, 1])
      "Rat"

  """
  @spec cyclic_years(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def cyclic_years(locale, calendar \\ Calendar.ISO)

  def cyclic_years(locale, calendar) when is_atom(calendar) do
    calendar_names(locale, calendar, :cyclic_name_sets)
  end

  def cyclic_years(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the month pattern data for a locale and calendar.

  Month patterns are used by some calendar systems (such as
  Chinese and Hebrew) that have leap months. The patterns define
  how to format month names in leap and non-leap contexts.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  * `calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the data.

  ### Returns

  * `{:ok, month_pattern_data}` where `month_pattern_data` is a map
    of month patterns keyed by context and format width.

  * `{:error, %Localize.UnknownCalendarError{}}` if `calendar` is not a
    calendar module.

  * `{:error, exception}` if the locale is not found or has no such
    data for the calendar.

  ### Examples

  Calendrical's Chinese calendar takes its patterns from CLDR's
  `:chinese` data:

      iex> {:ok, patterns} = Localize.Calendar.month_patterns(:en, Calendrical.Chinese)
      iex> get_in(patterns, [:format, :narrow, :leap])
      [0, "b"]

  """
  @spec month_patterns(Localize.locale(), module()) :: {:ok, map()} | {:error, Exception.t()}
  def month_patterns(locale, calendar \\ Calendar.ISO)

  def month_patterns(locale, calendar) when is_atom(calendar) do
    calendar_names(locale, calendar, :month_patterns)
  end

  def month_patterns(_locale, calendar) do
    unknown_calendar(calendar)
  end

  @doc """
  Returns the acceptable CLDR calendar types.

  ### Returns

  * A list of atoms.

  ### Example

      iex> Localize.Calendar.acceptable_calendars()
      [:gregorian, :buddhist, :chinese, :coptic, :dangi, :ethiopic, :ethiopic_amete_alem, :hebrew, :indian, :islamic, :islamic_civil, :islamic_rgsa, :islamic_tbla, :islamic_umalqura, :japanese, :persian, :roc]

  """
  @spec acceptable_calendars() :: [atom(), ...]
  def acceptable_calendars do
    @acceptable_calendars
  end

  # ── Localize date parts ─────────────────────────────────────────

  @doc """
  Returns a localized string for a part of a date or time.

  A month is named by its calendar: its `cldr_month/2` gives the CLDR
  month whose name it takes, so
  a year that begins in July names its first month July, and the Hebrew
  and lunisolar calendars name each month whatever its place in the
  year. A leap month takes CLDR's leap-year name for its month (the
  Hebrew "Adar II"), or its month's name in the calendar's leap-month
  pattern (the Chinese "Second Monthbis"). An era takes CLDR's name for
  it in the calendar its eras are counted in, unless the calendar names
  its own eras through `era_names/1`, as a calendar whose era CLDR does
  not name must (Calendrical's Bangla calendar names its months from
  CLDR's Indian calendar and its era itself, "BS"). A date's calendar is
  `Calendar.ISO` or one implementing the Calendrical behaviour, which
  answers these questions; any other is refused.

  A part is named from the fields of the value it is asked of: an era
  from the year, a quarter from the year and the month, a month from the
  month, a day of the week from the year, the month and the day, and a day
  period from the hour. A value that lacks one of them has no such part,
  and is an error naming the field, as a pattern that asks for the part is
  in `Localize.Date.to_string/2`.

  ### Arguments

  * `datetime` is any `t:Date.t/0`, `t:Time.t/0`, `t:DateTime.t/0`, or
    `t:NaiveDateTime.t/0`, or a map with the fields `part` is named from.

  * `part` is one of `:era`, `:quarter`, `:month`,
    `:day_of_week`, `:days_of_week`, or `:day_period`.

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  * `:style` is the display width. One of `:wide` (default),
    `:abbreviated`, `:narrow`, or `:short`. Not all widths exist
    for all parts — only the day parts carry `:short` — and a
    width the part does not have returns an error listing the
    widths it does.

  * `:context` is one of `:format` or `:stand_alone`. The default
    is `:format`.

  * `:era` — if set to `:variant`, uses variant era names
    ("Common Era" instead of "Anno Domini" in English).

  * `:day_period` — if set to `:variant`, uses variant day period
    names ("am"/"pm" instead of "AM"/"PM" in English). Each
    variant option is named for the part it applies to.

  ### Returns

  * `{:ok, name}` where `name` is the localized string.

  * `{:ok, days}` where `days` is a list of
    `{day_number, day_name}` tuples, when `part` is
    `:days_of_week`.

  * `{:error, %Localize.UnknownCalendarError{}}` if the date's
    calendar cannot answer for its parts.

  * `{:error, %Localize.DateTimeInvalidInputError{}}` if the value lacks
    a field the part is named from, or holds one that is not an integer.

  * `{:error, exception}` if the part cannot be localized.

  ### Examples

      iex> Localize.Calendar.localize(~D[2019-06-01], :month)
      {:ok, "June"}

      iex> {:error, error} = Localize.Calendar.localize(%{year: 2019}, :month)
      iex> error.missing
      [:month]

      iex> Localize.Calendar.localize(~D[2019-06-01], :month, style: :abbreviated)
      {:ok, "Jun"}

      iex> Localize.Calendar.localize(~D[2019-06-01], :day_of_week)
      {:ok, "Saturday"}

      iex> Localize.Calendar.localize(~D[2019-01-01], :era)
      {:ok, "Anno Domini"}

      iex> Localize.Calendar.localize(~D[2019-01-01], :era, era: :variant)
      {:ok, "Common Era"}

      iex> Localize.Calendar.localize(~D[2019-01-01], :quarter)
      {:ok, "1st quarter"}

  """
  @spec localize(map(), part(), Keyword.t()) ::
          {:ok, String.t() | [{1..7, String.t()}]} | {:error, Exception.t()}
  def localize(datetime, part, options \\ [])

  # A date whose calendar cannot answer for its parts is refused here.
  def localize(datetime, part, options) when is_map(datetime) and is_keyword_list(options) do
    with :ok <- validate_value(datetime) do
      localize_part(datetime, part, options)
    end
  end

  def localize(datetime, _part, options) when is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_value(datetime, "a date, time or datetime")}
  end

  def localize(_datetime, _part, options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp localize_part(datetime, :era, options) do
    with :ok <- holds_part(datetime, :era),
         {:ok, era} <- era_of(datetime) do
      era_key =
        if options[:era] == :variant do
          -era - 1
        else
          era
        end

      era_name(datetime, era, era_key, options)
    end
  end

  defp localize_part(datetime, :quarter, options) do
    with :ok <- holds_quarter(datetime),
         {:ok, quarter} <- quarter_of_year(datetime) do
      display_name(:quarter, quarter, localize_options(datetime, options))
    end
  end

  defp localize_part(datetime, :month, options) do
    with :ok <- holds_part(datetime, :month) do
      case cldr_month(datetime) do
        {:error, _reason} = error -> error
        month -> month_name(month, localize_options(datetime, options))
      end
    end
  end

  defp localize_part(datetime, :day_of_week, options) do
    with {:ok, day} <- day_of_week(datetime) do
      display_name(:day_of_week, day, localize_options(datetime, options))
    end
  end

  defp localize_part(datetime, :days_of_week, options) do
    options = localize_options(datetime, options)

    Enum.reduce_while(@days, {:ok, []}, fn day, {:ok, acc} ->
      case display_name(:day_of_week, day, options) do
        {:ok, name} -> {:cont, {:ok, [{day, name} | acc]}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, days} -> {:ok, Enum.reverse(days)}
      {:error, _reason} = error -> error
    end
  end

  defp localize_part(%{hour: hour} = datetime, :day_period, options) when is_integer(hour) do
    am_pm =
      if hour < 12 or rem(hour, 24) < 12 do
        :am
      else
        :pm
      end

    display_name(:day_period, am_pm, localize_options(datetime, options))
  end

  defp localize_part(_datetime, :day_period, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: nil,
       expected: "a map with an :hour key",
       context: "Localize.Calendar.localize/3"
     )}
  end

  defp localize_part(_datetime, part, _options) do
    {:error,
     Localize.InvalidValueError.exception(
       value: part,
       expected: "a localizable date part",
       allowed_values: @parts,
       context: "Localize.Calendar.localize/3"
     )}
  end

  # A quarter held without a year and a month is named as it is held ("Q1",
  # "Q1 2026"); a value with a year and a month is asked for its quarter.
  defp holds_quarter(%{quarter: quarter} = datetime)
       when quarter in 1..4 and not (is_map_key(datetime, :year) and is_map_key(datetime, :month)) do
    :ok
  end

  defp holds_quarter(datetime) do
    holds_part(datetime, :quarter)
  end

  # Whether a value holds the fields a part is named from. One that lacks a
  # field has no such part and is an error naming it, with the pattern
  # symbol that asks a format for the part, as `Localize.Date.to_string/2`
  # answers a pattern the value cannot fill. The first value of the part was
  # named instead: January for a year alone, Monday for a year and a month,
  # and the current era for a month and a day.
  defp holds_part(%{month: month}, :month) when is_integer(month) do
    :ok
  end

  defp holds_part(datetime, part) do
    {symbol, fields} = part_fields(part)
    missing = Enum.reject(fields, &Map.has_key?(datetime, &1))
    invalid = Enum.reject(fields -- missing, &is_integer(Map.get(datetime, &1)))

    if missing == [] and invalid == [] do
      :ok
    else
      {:error,
       Localize.DateTimeInvalidInputError.exception(
         format: symbol,
         missing: missing,
         invalid: invalid
       )}
    end
  end

  defp part_fields(:era) do
    {"G", [:year]}
  end

  defp part_fields(:quarter) do
    {"Q", [:year, :month]}
  end

  defp part_fields(:month) do
    {"M", [:month]}
  end

  defp part_fields(:day_of_week) do
    {"E", [:year, :month, :day]}
  end

  @doc """
  Same as `localize/3` but raises on error.

  ### Arguments

  * `datetime` is any `t:Date.t/0`, `t:DateTime.t/0`, or
    `t:NaiveDateTime.t/0`.

  * `part` is one of `:era`, `:quarter`, `:month`,
    `:day_of_week`, `:days_of_week`, or `:day_period`.

  * `options` is a keyword list of options.

  ### Options

  See `localize/3` for the supported options.

  ### Returns

  * The localized name, or the list of `{day_number, day_name}`
    tuples when `part` is `:days_of_week`.

  * Raises an exception if the part cannot be localized.

  ### Examples

      iex> Localize.Calendar.localize!(~D[2019-06-01], :month)
      "June"

      iex> Localize.Calendar.localize!(~D[2019-06-01], :month, style: :abbreviated)
      "Jun"

  """
  @spec localize!(map(), part(), Keyword.t()) :: String.t() | [{1..7, String.t()}]
  def localize!(datetime, part, options \\ []) do
    case localize(datetime, part, options) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  # The datetime carries the calendar, and the CLDR calendar whose data names
  # its parts, which may change with the date, as a composite calendar's
  # does. `display_name/3` takes it as the private `:cldr_calendar_type`.
  defp localize_options(datetime, options) do
    Keyword.put(options, :cldr_calendar_type, calendar_type_from(datetime))
  end

  # ── strftime options ────────────────────────────────────────────

  @doc """
  Returns a keyword list of options for use with
  `Calendar.strftime/3`.

  The returned keyword list contains callback functions that
  produce localized month names, day names, and AM/PM indicators.

  `Calendar.strftime/3` passes a month-name callback the month number
  alone, so a month is named by that number. For a calendar whose month
  names do not follow a month's position in its year (the Hebrew and
  lunisolar calendars), name the month with `localize/3` instead.

  ### Arguments

  * `options` is a keyword list.

  ### Options

  * `:locale` is a locale identifier. The default is `:en`.

  * `:calendar` is a calendar module, `Calendar.ISO` or one
    implementing the Calendrical behaviour. The default is
    `Calendar.ISO`. Its CLDR calendar type selects the names. A CLDR
    calendar type, or the `:calendar_type` option of versions before
    1.12, raises `Localize.UnknownCalendarError`.

  ### Returns

  * A keyword list with `:am_pm_names`, `:month_names`,
    `:abbreviated_month_names`, `:day_of_week_names`, and
    `:abbreviated_day_of_week_names` keys.

  ### Examples

      iex> options = Localize.Calendar.strftime_options!(locale: :en)
      iex> options[:month_names].(6)
      "June"

      iex> options = Localize.Calendar.strftime_options!(locale: :de)
      iex> options[:abbreviated_day_of_week_names].(1)
      "Mo."

  """
  @spec strftime_options!(Keyword.t()) :: Keyword.t()
  def strftime_options!(options \\ [])

  def strftime_options!(options) when is_keyword_list(options) do
    case strftime_options(options) do
      {:ok, strftime_options} -> strftime_options
      {:error, exception} -> raise exception
    end
  end

  def strftime_options!(options) do
    raise(Localize.Utils.Helpers.invalid_options(options))
  end

  defp strftime_options(options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    calendar = Keyword.get(options, :calendar, Calendar.ISO)

    with :ok <- no_calendar_type(options),
         :ok <- validate_calendar(calendar),
         calendar_type = cldr_calendar_type(calendar),
         {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, months_data} <- get_calendar_data_raw(language_tag, calendar_type, :months),
         {:ok, days_data} <- get_calendar_data_raw(language_tag, calendar_type, :days),
         {:ok, periods_data} <- get_calendar_data_raw(language_tag, calendar_type, :day_periods) do
      {:ok,
       [
         am_pm_names: am_pm_callback(periods_data),
         month_names: month_callback(months_data, :wide),
         abbreviated_month_names: month_callback(months_data, :abbreviated),
         day_of_week_names: day_callback(days_data, :wide),
         abbreviated_day_of_week_names: day_callback(days_data, :abbreviated)
       ]}
    end
  end

  # `:calendar_type` named the calendar by its CLDR type before 1.12. It is
  # refused rather than ignored: ignored, it names the months of
  # `Calendar.ISO` for a caller who asked for another calendar.
  defp no_calendar_type(options) do
    case Keyword.fetch(options, :calendar_type) do
      {:ok, calendar_type} ->
        {:error, Localize.UnknownCalendarError.exception(calendar: calendar_type)}

      :error ->
        :ok
    end
  end

  defp am_pm_callback(periods_data) do
    fn am_pm ->
      case get_in(periods_data, [:format, :abbreviated, am_pm]) do
        am_pm_map when is_map(am_pm_map) -> Map.get(am_pm_map, :default, "")
        other -> other || ""
      end
    end
  end

  defp month_callback(months_data, width) do
    fn month -> get_in(months_data, [:format, width, month]) end
  end

  defp day_callback(days_data, width) do
    fn day -> get_in(days_data, [:format, width, day]) end
  end

  # ── Territory preferences ───────────────────────────────────────

  @doc """
  Returns the first day of the week for a territory.

  Day numbers follow ISO 8601: 1 = Monday through 7 = Sunday.

  ### Arguments

  * `territory` is a territory code as an atom or a string (`:US`,
    `"GB"`), validated by `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, day}` where `day` is an integer from 1 to 7.

  * `{:error, exception}` if `territory` is not a known territory.

  ### Examples

      iex> Localize.Calendar.first_day_for_territory(:US)
      {:ok, 7}

      iex> Localize.Calendar.first_day_for_territory("GB")
      {:ok, 1}

  """
  @spec first_day_for_territory(atom() | String.t()) :: {:ok, 1..7} | {:error, Exception.t()}
  def first_day_for_territory(territory) do
    with {:ok, territory} <- Localize.validate_territory(territory) do
      {:ok, territory_first_day(territory)}
    end
  end

  defp territory_first_day(territory) do
    week_info = Localize.SupplementalData.weeks()

    case get_in(week_info, [:first_day, territory]) do
      nil ->
        get_in(week_info, [:first_day, @the_world]) || 1

      day ->
        day
    end
  end

  @doc """
  Returns the minimum days in the first week of the year
  for a territory.

  ### Arguments

  * `territory` is a territory code as an atom or a string, validated
    by `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, days}` where `days` is an integer from 1 to 7.

  * `{:error, exception}` if `territory` is not a known territory.

  ### Examples

      iex> Localize.Calendar.min_days_for_territory(:US)
      {:ok, 1}

      iex> Localize.Calendar.min_days_for_territory(:GB)
      {:ok, 4}

  """
  @spec min_days_for_territory(atom() | String.t()) :: {:ok, 1..7} | {:error, Exception.t()}
  def min_days_for_territory(territory) do
    with {:ok, territory} <- Localize.validate_territory(territory) do
      {:ok, territory_min_days(territory)}
    end
  end

  defp territory_min_days(territory) do
    week_info = Localize.SupplementalData.weeks()

    case get_in(week_info, [:min_days, territory]) do
      nil ->
        get_in(week_info, [:min_days, @the_world]) || 1

      days ->
        days
    end
  end

  @doc """
  Returns the weekend days for a territory as a list
  of ISO day-of-week numbers.

  ### Arguments

  * `territory` is a territory code as an atom or a string, validated
    by `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, days}` where `days` is a list of integers from 1 to 7.

  * `{:error, exception}` if `territory` is not a known territory.

  ### Examples

      iex> Localize.Calendar.weekend(:US)
      {:ok, [6, 7]}

      iex> Localize.Calendar.weekend(:IL)
      {:ok, [5, 6]}

  """
  @spec weekend(atom() | String.t()) :: {:ok, [1..7, ...]} | {:error, Exception.t()}
  def weekend(territory) do
    with {:ok, territory} <- Localize.validate_territory(territory) do
      {:ok, territory_weekend(territory)}
    end
  end

  defp territory_weekend(territory) do
    week_info = Localize.SupplementalData.weeks()

    starts =
      get_in(week_info, [:weekend_start, territory]) ||
        get_in(week_info, [:weekend_start, @the_world]) || 6

    ends =
      get_in(week_info, [:weekend_end, territory]) ||
        get_in(week_info, [:weekend_end, @the_world]) || 7

    Enum.to_list(starts..ends)
  end

  @doc """
  Returns the weekday numbers for a territory as a list
  of ISO day-of-week numbers.

  ### Arguments

  * `territory` is a territory code as an atom or a string, validated
    by `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, days}` where `days` is a list of integers from 1 to 7.

  * `{:error, exception}` if `territory` is not a known territory.

  ### Examples

      iex> Localize.Calendar.weekdays(:US)
      {:ok, [1, 2, 3, 4, 5]}

      iex> Localize.Calendar.weekdays("IL")
      {:ok, [1, 2, 3, 4, 7]}

  """
  @spec weekdays(atom() | String.t()) :: {:ok, [1..7, ...]} | {:error, Exception.t()}
  def weekdays(territory) do
    with {:ok, territory} <- Localize.validate_territory(territory) do
      {:ok, @days -- territory_weekend(territory)}
    end
  end

  @doc """
  Returns the first day of the week for a locale.

  The day is found as TR35's first day algorithm finds it: a `-u-fw-`
  day, else the first day of a `-u-rg-` region, else Monday for the
  `-u-ca-iso8601` calendar, else the first day of the locale's region,
  of its `-u-sd-` subdivision's region, of the region its likely
  subtags add, or of the world.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, day}` where `day` is an integer from 1 to 7 (Monday is 1).

  * `{:error, exception}` if the locale is invalid.

  ### Examples

      iex> Localize.Calendar.first_day_for_locale(:en)
      {:ok, 7}

      iex> Localize.Calendar.first_day_for_locale("en-u-fw-mon")
      {:ok, 1}

      iex> Localize.Calendar.first_day_for_locale("en-u-rg-gbzzzz")
      {:ok, 1}

      iex> Localize.Calendar.first_day_for_locale("en-u-ca-iso8601")
      {:ok, 1}

  """
  @spec first_day_for_locale(Localize.locale()) :: {:ok, 1..7} | {:error, Exception.t()}
  # A struct built by hand can carry fields of the wrong shape, including a
  # first-day keyword CLDR does not define, which are reported or ignored
  # rather than raised on.
  def first_day_for_locale(%LanguageTag{} = language_tag) do
    with {:ok, tag} <- LanguageTag.validate_fields(language_tag) do
      {:ok, first_day_for_tag(tag)}
    end
  end

  def first_day_for_locale(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      first_day_for_locale(language_tag)
    end
  end

  # TR35's first day of the week (tr35-dates, "First Day Overrides").
  # `iso8601` is the one calendar that names a first day of its own: BCP 47
  # defines it as the Gregorian calendar with ISO 8601's week rules.
  defp first_day_for_tag(%LanguageTag{} = tag) do
    cond do
      day = Map.get(@first_day_from_fw, locale_keyword(tag, :fw)) -> day
      region = region_of(locale_keyword(tag, :rg)) -> territory_first_day(region)
      locale_keyword(tag, :ca) == :iso8601 -> 1
      true -> territory_first_day(week_region(tag))
    end
  end

  @doc """
  Returns the minimum days in the first week of the year
  for a locale.

  The `-u-ca-iso8601` calendar's weeks hold four days, as ISO 8601's
  do. Any other locale takes the minimum days of the region TR35's
  first day algorithm finds for it: a `-u-rg-` region, else the
  locale's region, its `-u-sd-` subdivision's region, the region its
  likely subtags add, or the world.

  ### Arguments

  * `locale` is a locale identifier atom, string, or
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, days}` where `days` is an integer from 1 to 7.

  * `{:error, exception}` if the locale is invalid.

  ### Examples

      iex> Localize.Calendar.min_days_for_locale(:en)
      {:ok, 1}

      iex> Localize.Calendar.min_days_for_locale(:de)
      {:ok, 4}

      iex> Localize.Calendar.min_days_for_locale("en-u-ca-iso8601")
      {:ok, 4}

  """
  @spec min_days_for_locale(Localize.locale()) :: {:ok, 1..7} | {:error, Exception.t()}
  def min_days_for_locale(%LanguageTag{} = language_tag) do
    with {:ok, tag} <- LanguageTag.validate_fields(language_tag) do
      {:ok, min_days_for_tag(tag)}
    end
  end

  def min_days_for_locale(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      min_days_for_locale(language_tag)
    end
  end

  defp min_days_for_tag(%LanguageTag{} = tag) do
    if locale_keyword(tag, :ca) == :iso8601 do
      4
    else
      territory_min_days(region_of(locale_keyword(tag, :rg)) || week_region(tag))
    end
  end

  # The value of a `-u-` key in a tag whose fields have been validated, which
  # leaves a tag without the extension an empty map.
  defp locale_keyword(%LanguageTag{locale: keywords}, key) do
    Map.get(keywords, key)
  end

  # The region whose week data a locale takes when no `-u-rg-` override
  # names one, as TR35's first day algorithm orders them: the region subtag
  # the identifier carries, else its `-u-sd-` subdivision's region, else the
  # region its likely subtags add, else the world.
  defp week_region(%LanguageTag{} = tag) do
    case region_of(locale_keyword(tag, :sd)) do
      nil -> likely_region(tag)
      subdivision_region -> explicit_region(tag) || subdivision_region
    end
  end

  # The region subtag an identifier carries itself, from its requested
  # subtags: a validated tag's territory may be one its likely subtags
  # added. A tag with no canonical id has only the territory it was given.
  defp explicit_region(%LanguageTag{} = tag) do
    case LanguageTag.requested_subtags(tag) do
      {:ok, {_language, _script, territory, _variants}} -> territory
      {:error, _exception} -> tag.territory
    end
  end

  defp likely_region(%LanguageTag{territory: territory}) when not is_nil(territory) do
    territory
  end

  defp likely_region(%LanguageTag{} = tag) do
    case LanguageTag.add_likely_subtags(tag) do
      {:ok, %LanguageTag{territory: territory}} when not is_nil(territory) -> territory
      _no_region -> @the_world
    end
  end

  defp region_of(subdivision) do
    Localize.Territory.region_of(subdivision)
  end

  # ── Private helpers ─────────────────────────────────────────────

  # The refusal of a value that is not a calendar module, from the head guard
  # of a function that takes a calendar or from `validate_calendar/1`.
  defp unknown_calendar(calendar) do
    {:error, Localize.UnknownCalendarError.exception(calendar: calendar)}
  end

  # A calendar module names its fields from the data of its CLDR calendar
  # type. A CLDR type, or anything else that is not a calendar module, is
  # refused (`validate_calendar/1`).
  defp calendar_names(locale, calendar, data_key) do
    with :ok <- validate_calendar(calendar) do
      cldr_calendar_data(locale, cldr_calendar_type(calendar), data_key)
    end
  end

  @doc false
  # The names under `data_key` in a locale's data for a CLDR calendar type:
  # the path the formatters and parsers take, which hold the type already.
  # The public functions take a calendar module and derive it.
  @spec cldr_calendar_data(Localize.locale(), atom(), atom()) ::
          {:ok, map()} | {:error, Exception.t()}
  def cldr_calendar_data(locale, calendar_type, data_key) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      get_calendar_data_raw(language_tag, calendar_type, data_key)
    end
  end

  # Takes a locale in any form `Localize.Locale.get/2` accepts, but callers
  # should hand it a validated tag: an id costs a locale resolution on every
  # read, a tag none.
  defp get_calendar_data_raw(locale, calendar_type, data_key) do
    Localize.Locale.get(locale, [:dates, :calendars, calendar_type, data_key])
  end

  defp calendar_type_from(datetime) do
    date_calendar_type(datetime)
  end

  # A calendar may name its eras from another CLDR calendar than its
  # months: Calendrical's lunisolar Japanese calendar takes its month
  # names from the Chinese calendar and its eras (元号) from the
  # Japanese one, through its `era_calendar_type/0`.
  defp era_calendar_type_from(datetime) do
    era_calendar_type(Map.get(datetime, :calendar, Calendar.ISO))
  end

  @doc false
  # The year of era and the era of a date, whole or partial, from its
  # calendar's `year_of_era/3`. `{:error, fields}` names the fields that
  # would settle an era the date leaves open, and `{:error, exception}`
  # shows an answer that is not a year of era and an era.
  @spec year_of_era(term()) ::
          {:ok, {Calendar.year(), Calendar.era()}} | {:error, [atom()] | Exception.t()}
  def year_of_era(date) do
    settle(date, &year_of_era_on/2)
  end

  @doc false
  # The year a date shows: the year its `written_date/3` writes where that
  # is another calendar's year, and otherwise the year of its era, so a
  # year before a calendar's first era counts back as TR35 counts it: year
  # 0 is 1 BC in `Calendar.ISO` and in Calendrical's calendars alike.
  @spec displayed_year(term()) :: {:ok, Calendar.year()} | {:error, [atom()] | Exception.t()}
  def displayed_year(date) do
    settle(date, &displayed_year_on/2)
  end

  @doc false
  # The place of a date's year in the sixty-year cycle, where `y` writes that
  # place. TR35's `U` names "the year value" and is written as `y` writes it
  # where it has no name for it, so in a calendar whose years the locale's
  # data names by a cycle the two write one number, the year's place in the
  # cycle, with `u` for the number that takes in the cycles; ICU4C writes
  # the Chinese and Dangi year that began in 2026 as 43 (user, 2026-10-04:
  # "Follow TR35"). The calendar answers the place, its `cyclic_year/3`, as
  # it answers it for `U`.
  #
  # `:none` where the locale names no cycle of years for the calendar, as it
  # names none for the Gregorian, and where the calendar displays another
  # year than the year's own number: a year of an era, as a lunisolar
  # calendar with imperial eras does, which `y` then writes.
  @spec cycle_place(term(), Localize.locale()) :: {:ok, pos_integer()} | :none
  def cycle_place(%{year: year} = date, locale) when is_integer(year) do
    cycle_place(date, locale, displayed_year(date))
  end

  def cycle_place(_date, _locale) do
    :none
  end

  @doc false
  # `cycle_place/2` for a date whose `displayed_year/1` is already known,
  # so a formatter that writes the displayed year where there is no cycle
  # asks the calendar for it once. A date whose displayed year is not its
  # `:year` field is written by some other reckoning than the cycle's.
  @spec cycle_place(term(), Localize.locale(), {:ok, Calendar.year()} | {:error, term()}) ::
          {:ok, pos_integer()} | :none
  def cycle_place(%{year: year} = date, locale, {:ok, year}) when is_integer(year) do
    calendar = Map.get(date, :calendar, Calendar.ISO)
    month = integer_or_first(Map.get(date, :month))
    day = integer_or_first(Map.get(date, :day))

    # The calendar is asked before the locale's data is read: a calendar with
    # no cycle answers the year itself, and most dates are in one.
    with {:ok, number} <- cyclic_year_of(calendar, year, month, day),
         :ok <- locale_names_cycles(locale, date) do
      {:ok, Localize.Utils.Math.amod(number, 60)}
    end
  end

  def cycle_place(_date, _locale, _displayed_year) do
    :none
  end

  # A calendar that answers the year it was given names no cycle of its own.
  defp cyclic_year_of(calendar, year, month, day) do
    case ask(calendar, :cyclic_year, [year, month, day], "a year of the cycle", &is_integer/1) do
      {:ok, number} when number != year -> {:ok, number}
      _no_cycle -> :none
    end
  end

  # The locale must name the years of the cycle for them to be written.
  defp locale_names_cycles(locale, date) do
    case cldr_calendar_data(locale, date_calendar_type(date), :cyclic_name_sets) do
      {:ok, %{years: %{format: %{} = names}}} when map_size(names) > 0 -> :ok
      _unnamed -> :none
    end
  end

  @doc false
  # The number of the sixty-year cycle a date's year is in, where `y` writes
  # the year's place in it (`cycle_place/2`). CLDR gives the Chinese and
  # Dangi calendars one era and no name for it, and TR35 does not say what
  # `G` writes for them; ICU holds the cycle as their era and writes its
  # number, and Localize follows it (user, 2026-10-06). ICU counts both
  # calendars' cycles from the one that began in 2637 BC, so the year that
  # began in 1984 is the first of the 78th in each: the count is the same
  # for every calendar of cyclic years, and is taken from the year's related
  # Gregorian year, which the calendar answers.
  @spec cycle(term(), Localize.locale()) :: {:ok, integer()} | :none
  def cycle(date, locale) do
    with {:ok, _place} <- cycle_place(date, locale),
         {:ok, related} <- related_gregorian_year(date) do
      {:ok, cycle_of_related_year(related)}
    end
  end

  @doc false
  # The cycle a related Gregorian year is in, and the related Gregorian
  # year of a place in a cycle: the first year of the first cycle began in
  # 2637 BC, the year -2636.
  @spec cycle_of_related_year(integer()) :: integer()
  def cycle_of_related_year(related) do
    Integer.floor_div(related - @first_cyclic_year, 60) + 1
  end

  @doc false
  @spec related_year_of_cycle(integer(), pos_integer()) :: integer()
  def related_year_of_cycle(cycle, place) when is_integer(cycle) and is_integer(place) do
    @first_cyclic_year + (cycle - 1) * 60 + place - 1
  end

  # The related Gregorian year is constant through a calendar year, so a
  # date without its month or its day is asked on the first it could be.
  # `:none` for a calendar that does not answer, so that it agrees with
  # `cycle_place/2` and `cycle/2` answers its spec without having to narrow an
  # error tuple at the call site.
  defp related_gregorian_year(%{year: year} = date) do
    case ask(
           Map.get(date, :calendar, Calendar.ISO),
           :related_gregorian_year,
           [year, integer_or_first(Map.get(date, :month)), integer_or_first(Map.get(date, :day))],
           "a Gregorian year",
           &is_integer/1
         ) do
      {:ok, related} -> {:ok, related}
      {:error, _unanswered} -> :none
    end
  end

  # The cyclic year is constant through a calendar year, so a date without
  # its month or its day is asked on the first it could be.
  defp integer_or_first(value) when is_integer(value) do
    value
  end

  defp integer_or_first(_absent) do
    1
  end

  @doc false
  # A date's extended year, TR35's `u`: one number for its year through every
  # era of its calendar, as the calendar's `extended_year/3` answers. It is
  # the year itself where a calendar's years run on through its eras, as
  # `Calendar.ISO`'s do, year 0 being 1 BC, and it is not where they do not:
  # a Julian year -1, which is 1 BC, is 0.
  @spec extended_year(term()) :: {:ok, Calendar.year()} | {:error, [atom()] | Exception.t()}
  def extended_year(date) do
    settle(date, &extended_year_on/2)
  end

  # The calendar is asked with the fields the date has, the others `nil`. A
  # whole date is one day and that is its answer. A partial date could be any
  # day of its month, or of its year when it has no month, and a calendar
  # that answers from the fields it is given settles it: a calendar of weeks
  # and the Gregorian calendars name a year and its era from the year alone.
  # A calendar that needs the day says so, and the answer is then taken on
  # the first and the last of the days the date could be, and stands when the
  # two agree. They always do where eras begin with years. Where one began
  # mid-year, as in the Japanese calendar, a date in the year or month of the
  # change gets the fields that would settle it instead.
  defp settle(%{year: year} = date, answer) when is_integer(year) do
    calendar = Map.get(date, :calendar, Calendar.ISO)

    case answer.(calendar, {year, integer_field(date, :month), integer_field(date, :day)}) do
      {:ok, _answer} = settled -> settled
      {:error, _exception} = error -> settle_over_span(date, calendar, year, answer, error)
    end
  end

  defp settle(_date, _answer) do
    {:error, [:year]}
  end

  defp integer_field(date, field) do
    case Map.get(date, field) do
      value when is_integer(value) -> value
      _missing -> nil
    end
  end

  # A whole date has no other day to ask about, so its calendar's error
  # stands.
  defp settle_over_span(%{month: month, day: day}, _calendar, _year, _answer, error)
       when is_integer(month) and is_integer(day) do
    error
  end

  defp settle_over_span(date, calendar, year, answer, _error) do
    with {:ok, {first, last, unsettled}} <- date_span(date, calendar, year),
         {:ok, first_answer} <- answer.(calendar, first),
         {:ok, last_answer} <- answer.(calendar, last) do
      if last_answer == first_answer do
        {:ok, first_answer}
      else
        {:error, unsettled}
      end
    end
  end

  # The era `localize/3` names, for a value with its year (`holds_part/2`).
  # One whose days span two eras is an error naming the fields that would
  # settle it.
  defp era_of(datetime) do
    case year_of_era(datetime) do
      {:ok, {_year_of_era, era}} ->
        {:ok, era}

      {:error, fields} when is_list(fields) ->
        {:error, Localize.DateTimeInvalidInputError.exception(format: "G", missing: fields)}

      {:error, _exception} = error ->
        error
    end
  end

  # The first and last days a partial date could be, and the fields that
  # would say which: its month when it has a month the calendar has, and
  # otherwise its year. The calendar measures both. A year's days are its
  # `year/1`. A month's run from its first to the day its `days_in_month/2`
  # counts. Where a reform took days out of a
  # month the count can name one of them (December 1582 in Belgium has 21
  # days, the 1st to the 14th and the 25th to the 31st), so the day is
  # checked (`valid_date?/3`) and the last one the calendar has at or below
  # the count is taken.
  defp date_span(date, calendar, year) do
    measure = answering(calendar)
    month = Map.get(date, :month)

    if is_integer(month) and measure.valid_date?(year, month, 1) do
      last_day = last_day_of(measure, year, month, measure.days_in_month(year, month))
      {:ok, {{year, month, 1}, {year, month, last_day}, [:day]}}
    else
      year_span(calendar, year)
    end
  end

  defp last_day_of(measure, year, month, day) when is_integer(day) and day > 1 do
    if measure.valid_date?(year, month, day) do
      day
    else
      last_day_of(measure, year, month, day - 1)
    end
  end

  defp last_day_of(_measure, _year, _month, _day) do
    1
  end

  defp year_span(calendar, year) do
    with {:ok, %Date.Range{first: first, last: last}} <-
           ask(calendar, :year, [year], "the days of a year", &match?(%Date.Range{}, &1)) do
      {:ok,
       {{first.year, first.month, first.day}, {last.year, last.month, last.day}, [:month, :day]}}
    end
  end

  defp year_of_era_on(calendar, {year, month, day}) do
    ask(calendar, :year_of_era, [year, month, day], "a year of era and an era", fn
      {year_of_era, era} -> is_integer(year_of_era) and is_integer(era)
      _other -> false
    end)
  end

  # A calendar whose dates are written as another calendar's writes that
  # calendar's year, which its `written_date/3` gives and which differs from
  # the date's own: a fiscal year's months are the Gregorian months they
  # are, so its dates are written with the Gregorian year. Every other
  # calendar writes the year of its era, from the `year_of_era/3` that names
  # the date's era: the Japanese calendar writes 7 for 2025, and a Gregorian
  # year before 1 is counted back from the era.
  # `Calendar.ISO` writes its own year, and its era turns only between the
  # years 0 and 1, so the year of the era is the answer for any day of a
  # year, partial dates included: year 0 is 1 BC.
  defp displayed_year_on(Calendar.ISO, {year, _month, _day}) when is_integer(year) do
    if year >= 1 do
      {:ok, year}
    else
      {:ok, 1 - year}
    end
  end

  defp displayed_year_on(calendar, {year, month, day} = date)
       when is_integer(month) and is_integer(day) do
    with {:ok, {written_year, _month, _day}} <-
           ask(calendar, :written_date, [year, month, day], "a written date", &written_date?/1) do
      shown_year(calendar, date, written_year)
    end
  end

  # A date without its month or day is written on the days it could be
  # (`settle_over_span/5`), never asked of the calendar as it stands.
  defp displayed_year_on(_calendar, _partial_date) do
    {:error, [:month, :day]}
  end

  defp written_date?(answer) do
    match?({_year, _month, _day}, answer)
  end

  defp shown_year(_calendar, {year, _month, _day}, written_year)
       when is_integer(written_year) and written_year != year and written_year >= 1 do
    {:ok, written_year}
  end

  defp shown_year(calendar, date, written_year) when is_integer(written_year) do
    year_of_era_shown(calendar, date)
  end

  defp shown_year(calendar, _date, written_year) do
    {:error,
     Localize.InvalidValueError.exception(
       value: written_year,
       expected: "a year",
       context: inspect(calendar)
     )}
  end

  defp year_of_era_shown(calendar, date) do
    with {:ok, {year_of_era, _era}} <- year_of_era_on(calendar, date), do: {:ok, year_of_era}
  end

  defp extended_year_on(calendar, {year, month, day}) do
    ask(calendar, :extended_year, [year, month, day], "an extended year", &is_integer/1)
  end

  @doc false
  # The module a calendar's questions are put to: the calendar itself, or
  # `Localize.Calendar.ISO` for `Calendar.ISO`, which has none of the
  # callbacks and for which Localize answers as the Gregorian calendar.
  @spec answering(module()) :: module()
  def answering(Calendar.ISO) do
    Localize.Calendar.ISO
  end

  def answering(calendar) do
    calendar
  end

  @doc false
  # The CLDR calendar whose data names a calendar's months and days.
  @spec cldr_calendar_type(module()) :: atom()
  def cldr_calendar_type(calendar) do
    answering(calendar).info().cldr_calendar_type
  end

  @doc false
  # The CLDR calendar whose data names a date's months and days: the
  # calendar's answer for the date, its `cldr_calendar_type/3` (a composite
  # calendar answers with the calendar in effect on the date, so the Japanese
  # composite names its lunisolar months from the Chinese calendar and its
  # later months from the Japanese), and otherwise the type its `info/0`
  # gives. A date without its month or day is
  # asked on the first. A value without a year has only the calendar's type.
  @spec date_calendar_type(term()) :: atom()
  def date_calendar_type(%{year: year} = date) when is_integer(year) do
    answers = date |> Map.get(:calendar, Calendar.ISO) |> answering()
    month = Map.get(date, :month)
    day = Map.get(date, :day)

    month =
      if is_integer(month) do
        month
      else
        1
      end

    day =
      if is_integer(day) do
        day
      else
        1
      end

    case answers.cldr_calendar_type(year, month, day) do
      type when is_atom(type) and type not in [nil, true, false] -> type
      _not_a_calendar_type -> answers.info().cldr_calendar_type
    end
  end

  def date_calendar_type(%{calendar: calendar}) do
    cldr_calendar_type(calendar)
  end

  def date_calendar_type(_value) do
    cldr_calendar_type(Calendar.ISO)
  end

  @doc false
  # The CLDR calendar whose data names a calendar's eras.
  @spec era_calendar_type(module()) :: atom()
  def era_calendar_type(calendar) do
    answering(calendar).info().era_calendar_type
  end

  @doc false
  # The names of a calendar's eras in a locale, in the shape `eras/2` gives
  # them: the calendar's own, where it names its eras through `era_names/1`,
  # and otherwise CLDR's for the calendar its eras are counted in. CLDR
  # names no era of a calendar it does not define, so a calendar that takes
  # its other names from another calendar's data names its eras itself.
  @spec calendar_eras(module(), Localize.locale()) :: {:ok, map()} | {:error, Exception.t()}
  def calendar_eras(calendar, locale) do
    case own_era_names(calendar, locale) do
      {:ok, names} -> {:ok, names}
      {:error, _reason} = error -> error
      :cldr -> cldr_calendar_data(locale, era_calendar_type(calendar), :eras)
    end
  end

  # A calendar's own names for its eras, or `:cldr` where it has none and
  # CLDR's data names them. A calendar that does not answer `era_names/1`,
  # as `Calendar.ISO` does not, is named from CLDR's. The calendar is given
  # the locale as a validated `t:Localize.LanguageTag.t/0`.
  defp own_era_names(calendar, locale) do
    answers = answering(calendar)

    if Code.ensure_loaded?(answers) and function_exported?(answers, :era_names, 1) do
      named_by(answers, locale)
    else
      :cldr
    end
  end

  defp named_by(answers, locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      answers.era_names(language_tag)
    end
  end

  # An era of a date named from its calendar's own names, where it has
  # them, and otherwise from CLDR's. A calendar's own names have no variant,
  # so the variant asked for is the name.
  defp era_name(datetime, era, era_key, options) do
    calendar = Map.get(datetime, :calendar, Calendar.ISO)
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)

    case own_era_names(calendar, locale) do
      {:ok, names} ->
        own_era_name(names, era, Keyword.get(options, :style, :wide))

      {:error, _reason} = error ->
        error

      :cldr ->
        options = Keyword.put(options, :cldr_calendar_type, era_calendar_type_from(datetime))
        display_name(:era, era_key, options)
    end
  end

  defp own_era_name(names, era, style) do
    names
    |> Map.get(style, %{})
    |> Map.get(era)
    |> wrap_or_invalid(era, "a valid era index")
  end

  @doc false
  # The calendar that text none of `calendar`'s own formats reads is read
  # in before it is converted into it, as the calendar answers: itself, or
  # another, as a calendar of weeks names `Calendar.ISO`. Its months are
  # CLDR's generic calendar's, "M02", so "Feb 1, 2024" is no text of its
  # own and is 1 February 2024, converted. Every calendar answers, and none
  # is asked what kind it is. The answer is a calendar that must answer
  # Localize in turn.
  @spec parsing_calendar(module()) :: {:ok, module()} | {:error, Exception.t()}
  def parsing_calendar(calendar) do
    parsing = parsed_in(calendar, answering(calendar).info().parsing_calendar)

    with :ok <- validate_calendar(parsing) do
      {:ok, parsing}
    end
  end

  # A calendar and the module that answers for it are one calendar under
  # two names (`answering/1`). Where the answer names the other of the two,
  # the calendar's dates are read in itself: `Localize.Calendar.ISO` reads a
  # written date as a date of its own, so a date written for `Calendar.ISO`,
  # which it answers for, is read as a `Calendar.ISO` date.
  defp parsed_in(calendar, parsing) do
    if answering(parsing) == answering(calendar) do
      calendar
    else
      parsing
    end
  end

  @doc false
  # The calendars whose formats a date written for `calendar` is read with,
  # in turn: itself, and then any it names besides with its
  # `parsing_calendars/0`. Text none of them reads is read in the calendar
  # its `info/0` names as `:parsing_calendar` (`parsing_calendar/1`), which must be
  # one Localize can ask. A composite calendar writes the dates of
  # each of its calendars with that calendar's formats, its
  # `cldr_calendar_type/3` answering for a date: `Calendrical.Reform.Japan`
  # writes a date before 1873 as its lunisolar calendar does, "Mo5 11,
  # 1872", which the formats of its own CLDR type, the Japanese calendar's,
  # do not read. A calendar is a module, so the composite names the
  # calendars themselves, and each is read as any calendar is and its date
  # converted; a CLDR type is never mapped back to a calendar. Every
  # calendar named must answer
  # Localize, and a calendar that names none is read as it was.
  @spec parsing_calendars(module()) :: {:ok, [module(), ...]} | {:error, Exception.t()}
  def parsing_calendars(calendar) do
    with :ok <- validate_calendar(calendar),
         {:ok, _named} <- parsing_calendar(calendar),
         {:ok, others} <- further_parsing_calendars(answering(calendar), calendar) do
      {:ok, Enum.uniq([calendar | others])}
    end
  end

  defp further_parsing_calendars(_answers, calendar) do
    with {:ok, others} <-
           ask(calendar, :parsing_calendars, [], "a list of calendars", &is_list/1),
         nil <- Enum.find_value(others, &calendar_error/1) do
      {:ok, others}
    end
  end

  defp calendar_error(calendar) do
    case validate_calendar(calendar) do
      :ok -> nil
      {:error, _exception} = error -> error
    end
  end

  @doc """
  Registers the module that answers for the calendars an application
  supplies.

  A CLDR calendar type names no calendar module of its own, and Localize
  ships `Calendar.ISO` alone. A value in another calendar is asked for the
  calendars of its own family, and a value in `Calendar.ISO` has no family
  to ask, so the provider answers for it: a locale's `-u-ca-` then names a
  calendar for any value. The library supplying the calendars registers
  itself as its application starts.

  ### Arguments

  * `module` is the module answering `calendar_from_cldr_calendar_type/1`,
    which takes a CLDR calendar type and returns `{:ok, calendar}`. `nil`
    registers no provider.

  ### Returns

  * `:ok`.

  ### Examples

      iex> previous = Localize.Calendar.calendar_provider()
      iex> Localize.Calendar.register_provider(MyApp.Calendars)
      :ok
      iex> Localize.Calendar.calendar_provider()
      MyApp.Calendars
      iex> Localize.Calendar.register_provider(previous)
      :ok

  """
  @spec register_provider(module() | nil) :: :ok
  def register_provider(module) when is_atom(module) do
    :persistent_term.put(@calendar_provider_key, module)
  end

  @doc """
  Returns the module registered to answer for an application's calendars.

  ### Returns

  * The provider module, or `nil` where none is registered.

  ### Example

      iex> is_nil(Localize.Calendar.calendar_provider()) or
      ...>   is_atom(Localize.Calendar.calendar_provider())
      true

  """
  @spec calendar_provider() :: module() | nil
  def calendar_provider do
    :persistent_term.get(@calendar_provider_key, nil)
  end

  @doc false
  # The value written in the calendar the locale's `-u-ca-` names, which is
  # the calendar TR35 writes a date in where the locale names one:
  # `en-u-ca-hebrew` writes a Gregorian date as the Hebrew calendar's. A
  # locale that names no calendar, and a value already in the one it names,
  # is returned as it stands.
  #
  # A CLDR calendar type names no module on its own, and Localize ships the
  # ISO calendar alone, so the module comes from the value's own calendar
  # through the optional `calendar_from_cldr_calendar_type/1` that the
  # library supplying the calendars answers for its family. A calendar whose
  # family does not answer, or answers with no calendar of that type, leaves
  # the type unknown.
  @spec convert_to_locale_calendar(map(), term()) :: {:ok, map()} | {:error, Exception.t()}
  def convert_to_locale_calendar(value, locale) do
    case locale_calendar_type(locale) do
      nil -> {:ok, value}
      calendar_type -> convert_to_calendar_type(value, calendar_type)
    end
  end

  defp locale_calendar_type(%LanguageTag{locale: keywords} = language_tag)
       when is_map(keywords) do
    case locale_keyword(language_tag, :ca) do
      # `iso8601` names ISO 8601's week rules and not a calendar of its own,
      # which `first_day_for_locale/1` and `min_days_for_locale/1` read from
      # the locale; no module answers for it and a date keeps its calendar.
      :iso8601 -> nil
      calendar_type -> calendar_type
    end
  end

  # A tag whose keywords are not a map names no calendar: the caller resolves
  # the locale itself and reports the shape.
  defp locale_calendar_type(%LanguageTag{}) do
    nil
  end

  defp locale_calendar_type(locale) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> locale_calendar_type(language_tag)
      # The caller resolves the locale itself and reports what is wrong with it.
      {:error, _exception} -> nil
    end
  end

  # A time has no calendar to write it in, and a value that is no date keeps
  # whatever fields it was given.
  defp convert_to_calendar_type(%Time{} = value, _calendar_type) do
    {:ok, value}
  end

  defp convert_to_calendar_type(value, calendar_type) do
    calendar = Map.get(value, :calendar, Calendar.ISO)

    if cldr_calendar_type(calendar) == calendar_type do
      {:ok, value}
    else
      with {:ok, target} <- calendar_of_type(calendar, calendar_type) do
        convert_value(value, target)
      end
    end
  end

  # The value's own calendar answers for its family, and a value in
  # `Calendar.ISO` has none: Localize supplies that calendar itself and no
  # others, so the calendars of a registered provider answer for it.
  defp calendar_of_type(calendar, calendar_type) do
    case ask_for_calendar(family_of(calendar), calendar_type) do
      {:ok, target} -> {:ok, target}
      :error -> ask_provider_for_calendar(calendar_type)
    end
  end

  # The module that names the calendars of a calendar's family, as its
  # `info/0` names it (`Calendrical` for a Calendrical calendar, Localize's
  # own ISO module for the ISO calendar), and the registered provider where
  # it names none. A calendar module is not asked for its family itself.
  defp family_of(calendar) do
    Map.get(answering(calendar).info(), :family) || calendar_provider()
  end

  defp ask_provider_for_calendar(calendar_type) do
    case ask_for_calendar(calendar_provider(), calendar_type) do
      {:ok, target} ->
        {:ok, target}

      :error ->
        {:error, Localize.UnknownCalendarError.exception(calendar: calendar_type)}
    end
  end

  defp ask_for_calendar(nil, _calendar_type) do
    :error
  end

  defp ask_for_calendar(module, calendar_type) do
    if answers_calendar_type?(module) do
      asked_calendar(module, calendar_type)
    else
      :error
    end
  end

  defp answers_calendar_type?(module) do
    Code.ensure_loaded?(module) and
      function_exported?(module, :calendar_from_cldr_calendar_type, 1)
  end

  # `:error` for a provider that answers anything but a calendar, since the
  # caller falls back to asking the next one and distinguishes no reason.
  defp asked_calendar(module, calendar_type) do
    case module.calendar_from_cldr_calendar_type(calendar_type) do
      {:ok, target} -> {:ok, target}
      _no_calendar -> :error
    end
  end

  defp convert_value(%Date{} = value, calendar) do
    converted(value, Date.convert(value, calendar), calendar)
  end

  defp convert_value(%NaiveDateTime{} = value, calendar) do
    converted(value, NaiveDateTime.convert(value, calendar), calendar)
  end

  defp convert_value(%DateTime{} = value, calendar) do
    converted(value, DateTime.convert(value, calendar), calendar)
  end

  defp convert_value(value, _calendar) do
    {:ok, value}
  end

  defp converted(_value, {:ok, converted}, _calendar) do
    {:ok, converted}
  end

  defp converted(value, {:error, _reason}, calendar) do
    {:error, Localize.CalendarConversionError.exception(value: value, calendar: calendar)}
  end

  @doc false
  # The date of a day of a week of a year, as its calendar counts a week
  # date. Every calendar answers `date_from_week_date/3`, so a week date
  # ("2026-W25-2") is read by asking the calendar it is read for, whichever
  # calendar that is: ISO 8601's week for `Calendar.ISO`, and a calendar's
  # own week for a calendar built of weeks. A week or a day the calendar
  # does not have is `:none`.
  @spec date_from_week_date(integer(), integer(), integer(), module()) ::
          {:ok, Date.t()} | :none | {:error, Exception.t()}
  def date_from_week_date(year, week, day, calendar) do
    case ask(calendar, :date_from_week_date, [year, week, day], "a date", &week_date_answer?/1) do
      {:ok, %Date{year: year, month: month, day: day}} ->
        {:ok, Date.new!(year, month, day, calendar)}

      {:ok, {:error, _no_such_day}} ->
        :none

      {:error, _exception} = error ->
        error
    end
  end

  defp week_date_answer?(%Date{}) do
    true
  end

  defp week_date_answer?({:error, _reason}) do
    true
  end

  defp week_date_answer?(_answer) do
    false
  end

  @typedoc false
  @type date_fields :: {Calendar.year(), Calendar.month(), Calendar.day()}

  @typedoc false
  @type date_part :: :years | :quarters | :months | :weeks | :days

  @doc false
  # Which of two dates of one calendar is the earlier day. `Date.compare/2`
  # orders the dates of one calendar by their fields, which is not their
  # order in a calendar whose year turns after its first month: in a Julian
  # calendar reckoned from 25 March, January follows December of the same
  # year. The calendar's own count of days orders them (`Date.diff/2`).
  @spec compare_days(Date.t(), Date.t()) :: :lt | :eq | :gt
  def compare_days(%Date{} = date, %Date{} = other) do
    case Date.diff(date, other) do
      0 -> :eq
      days when days < 0 -> :lt
      _days -> :gt
    end
  end

  @doc false
  # The whole years, quarters, months, weeks or days from one date of a
  # calendar to another, as the calendar counts them (its `diff/3`): the most
  # its `plus/6` adds to the earlier date without passing the later, and
  # negative when `to` is the earlier. An error when the calendar answers
  # with something that is not a count.
  @spec diff(module(), date_fields(), date_fields(), date_part()) ::
          {:ok, integer()} | {:error, Exception.t()}
  def diff(calendar, from, to, date_part) do
    ask(calendar, :diff, [from, to, date_part], "a number of #{date_part}", &is_integer/1)
  end

  @doc false
  # The date a number of years, quarters, months, weeks or days on from a
  # date, as its calendar reaches it (its `plus/6`), the day brought into a
  # month that is too short for it. An error when the calendar answers with
  # something that is not a year, a month and a day.
  @spec shift_by(module(), date_fields(), date_part(), integer()) ::
          {:ok, date_fields()} | {:error, Exception.t()}
  def shift_by(calendar, {year, month, day}, date_part, count) do
    ask(
      calendar,
      :shift,
      [year, month, day, date_part, count, [clamp: true]],
      "a year, a month and a day",
      &date_fields?/1
    )
  end

  @doc false
  # The date a number of years and then months on from a date, as its
  # calendar shifts it (its `shift_date/4`, which `Date.shift/2` calls). A
  # calendar composes the two in its own way: a calendar of months counts
  # the years as months and brings the day into the month reached once, and
  # a calendar of weeks keeps the week in the year reached and counts its
  # months on from there. An error when the calendar answers with something
  # that is not a year, a month and a day.
  @spec shift(module(), date_fields(), integer(), integer()) ::
          {:ok, date_fields()} | {:error, Exception.t()}
  def shift(calendar, {year, month, day}, years, months) do
    ask(
      calendar,
      :shift_date,
      [year, month, day, Duration.new!(year: years, month: months)],
      "a year, a month and a day",
      &date_fields?/1
    )
  end

  defp date_fields?({year, month, day}) do
    is_integer(year) and is_integer(month) and is_integer(day)
  end

  defp date_fields?(_answer) do
    false
  end

  @doc false
  # Puts a question to a calendar: `callback` with `arguments`, to the
  # module `answering/1` names. The answer stands when `valid?` accepts it,
  # and is otherwise an error showing what the calendar answered.
  @spec ask(module(), atom(), list(), String.t(), (term() -> boolean())) ::
          {:ok, term()} | {:error, Exception.t()}
  def ask(calendar, callback, arguments, expected, valid?) do
    answer = apply(answering(calendar), callback, arguments)

    if valid?.(answer) do
      {:ok, answer}
    else
      {:error,
       Localize.InvalidValueError.exception(
         value: answer,
         expected: expected,
         context: inspect(calendar)
       )}
    end
  end

  @doc """
  Validates a calendar module.

  A calendar is a module: `Calendar.ISO`, or a module that implements
  Elixir's `Calendar` behaviour and answers Localize's questions about
  it with `info/0`, as every Calendrical calendar does. Use this where a
  calendar is given on its own, such as a `:calendar` option or a
  conversion target, before any date exists; a date, time or datetime
  struct was built by its calendar and needs no check.

  A CLDR calendar type such as `:gregorian` or `"hebrew"` is not a
  calendar and is refused, as is any module that is not one.

  ### Arguments

  * `calendar` is the calendar module to validate.

  ### Returns

  * `:ok` when `calendar` is a calendar module, or

  * `{:error, Localize.UnknownCalendarError.t()}` when it is not.

  ### Examples

      iex> Localize.Calendar.validate_calendar(Calendar.ISO)
      :ok

      iex> Localize.Calendar.validate_calendar(String)
      {:error, %Localize.UnknownCalendarError{calendar: String}}

  """
  # That a calendar answers every question is not checked here: it is
  # checked in Calendrical's own test suite, for its calendars and for
  # `Localize.Calendar.ISO` alike (user, 2026-10-17).
  @doc since: "1.12.0"
  @spec validate_calendar(term()) :: :ok | {:error, Exception.t()}
  def validate_calendar(Calendar.ISO) do
    :ok
  end

  def validate_calendar(calendar) when is_atom(calendar) do
    if localize_calendar?(calendar) do
      :ok
    else
      unknown_calendar(calendar)
    end
  end

  def validate_calendar(calendar) do
    unknown_calendar(calendar)
  end

  @doc false
  # A value's calendar must be one `validate_calendar/1` accepts, refused
  # where the value enters rather than failing in a format. A `Date`,
  # `Time`, `NaiveDateTime` or `DateTime` struct was built by its calendar,
  # so its calendar is not asked again (user, 2026-11-30); a map's is. A
  # map with no calendar is Calendar.ISO's.
  @spec validate_value_calendar(term()) :: :ok | {:error, Exception.t()}
  def validate_value_calendar(%struct{}) when struct in @date_time_structs do
    :ok
  end

  def validate_value_calendar(%{calendar: calendar}) do
    validate_calendar(calendar)
  end

  def validate_value_calendar(_value) do
    :ok
  end

  # A calendar implements Elixir's `Calendar` behaviour and answers
  # Localize's questions, which a calendar of Calendrical's declares with
  # `info/0` (user, 2026-11-30). Calendrical is not a dependency of
  # Localize, so its own behaviour is not asked for. A module that only
  # exports an `info/0`, as `:crypto` does, is no calendar.
  defp localize_calendar?(calendar) do
    Code.ensure_loaded?(calendar) and function_exported?(calendar, :info, 0) and
      Calendar in behaviours(calendar)
  end

  defp behaviours(module) do
    :attributes
    |> module.module_info()
    |> Keyword.get_values(:behaviour)
    |> List.flatten()
  end

  @doc false
  # A value Localize formats must be one its calendar has: the calendar
  # answers (`validate_calendar/1`), and the value's date and time fields
  # name a date and a time the calendar's `valid_date?/3` and `valid_time?/4`
  # accept. Only the fields the value holds are checked, so a year and a
  # month are checked as the month's first day, and a month or a day below 1
  # is no calendar's, as Elixir's `Calendar` types say. A field that is not
  # an integer is left to the format that needs it.
  # A `Date`, `Time`, `NaiveDateTime` or `DateTime` struct was built and
  # checked by its calendar, so only a map is checked here.
  @spec validate_value(term()) :: :ok | {:error, Exception.t()}
  def validate_value(%struct{}) when struct in @date_time_structs do
    :ok
  end

  def validate_value(value) do
    with :ok <- validate_value_calendar(value),
         :ok <- validate_date(value) do
      validate_time(value)
    end
  end

  defp validate_date(%{} = value) do
    calendar = Map.get(value, :calendar, Calendar.ISO)

    case date_to_check({Map.get(value, :year), Map.get(value, :month), Map.get(value, :day)}) do
      {:check, arguments} -> possible(calendar, :valid_date?, arguments, value)
      {:check_month, year, month} -> possible_month(calendar, year, month, value)
      :impossible -> impossible(:valid_date?, value, calendar)
      :unchecked -> :ok
    end
  end

  defp validate_date(_value) do
    :ok
  end

  # A year and a month name no day, so what the calendar is asked is whether
  # it holds that month of that year. Nearly every month opens on its 1st, so
  # that day is asked about first and answers for the month; a month that does
  # not hold it is asked for its days instead.
  #
  # A month need not open on the 1st: `Calendrical.Reform.England`'s 1751
  # began on 25 March, so that March holds the 25th to the 31st and no 1st,
  # and taking the first day for the check made "Mar 1751" a value its
  # calendar does not have. Its February holds no day at all — the year ran
  # from March to December, England having moved the year's start to January —
  # and a month with no days is still no month of that year.
  #
  # `month/2` is not among the callbacks a calendar must answer, so one that
  # does not answer it keeps the first day's verdict.
  defp possible_month(calendar, year, month, value) do
    case ask(calendar, :valid_date?, [year, month, 1], "true or false", &is_boolean/1) do
      {:ok, true} -> :ok
      {:ok, false} -> month_holding_days(calendar, year, month, value)
      {:error, _not_an_answer} = error -> error
    end
  end

  defp month_holding_days(calendar, year, month, value) do
    case ask(calendar, :month, [year, month], "the days of a month", &match?(%Date.Range{}, &1)) do
      {:ok, _days} -> :ok
      {:error, _no_such_month} -> impossible(:valid_date?, value, calendar)
    end
  end

  # The date a value's fields ask its calendar about: the whole date, or the
  # month of a year where no day was given (`possible_month/4`). Without a
  # year and a month, only a month or a day below 1 is known to be no
  # calendar's.
  defp date_to_check({year, month, day})
       when is_integer(year) and is_integer(month) and is_integer(day) do
    {:check, [year, month, day]}
  end

  defp date_to_check({year, month, _day}) when is_integer(year) and is_integer(month) do
    {:check_month, year, month}
  end

  defp date_to_check({_year, month, _day}) when is_integer(month) and month < 1 do
    :impossible
  end

  defp date_to_check({_year, _month, day}) when is_integer(day) and day < 1 do
    :impossible
  end

  defp date_to_check(_fields) do
    :unchecked
  end

  # A time without its smaller fields is checked as the start of its hour or
  # minute.
  defp validate_time(%{} = value) do
    fields = Map.take(value, [:hour, :minute, :second, :microsecond])

    arguments = [
      Map.get(fields, :hour, 0),
      Map.get(fields, :minute, 0),
      Map.get(fields, :second, 0),
      Map.get(fields, :microsecond, {0, 0})
    ]

    case arguments do
      _no_time when map_size(fields) == 0 ->
        :ok

      [hour, minute, second, {microsecond, precision}]
      when is_integer(hour) and is_integer(minute) and is_integer(second) and
             is_integer(microsecond) and is_integer(precision) ->
        possible(Map.get(value, :calendar, Calendar.ISO), :valid_time?, arguments, value)

      _not_integers ->
        :ok
    end
  end

  defp validate_time(_value) do
    :ok
  end

  defp possible(calendar, callback, arguments, value) do
    case ask(calendar, callback, arguments, "true or false", &is_boolean/1) do
      {:ok, true} -> :ok
      {:ok, false} -> impossible(callback, value, calendar)
      {:error, _not_an_answer} = error -> error
    end
  end

  defp impossible(:valid_date?, value, calendar) do
    {:error,
     Localize.InvalidValueError.exception(
       value: Map.take(value, [:year, :month, :day]),
       expected: "a date its calendar has",
       context: inspect(calendar)
     )}
  end

  defp impossible(:valid_time?, value, calendar) do
    {:error,
     Localize.InvalidValueError.exception(
       value: Map.take(value, [:hour, :minute, :second, :microsecond]),
       expected: "a time its calendar has",
       context: inspect(calendar)
     )}
  end

  @doc false
  # The CLDR month a date's month names, the index of its localized name,
  # as its calendar answers (`cldr_month/2`), `{month, :leap}` for a leap
  # month. A date without its year has its month named without one
  # (`cardinal_month/1`). `nil` when the date has no month, and an error
  # when its calendar answers with something that is not a month.
  @spec cldr_month(map()) ::
          Calendar.month() | {Calendar.month(), :leap} | nil | {:error, Exception.t()}
  def cldr_month(%{month: month} = date) when is_integer(month) do
    calendar = Map.get(date, :calendar, Calendar.ISO)
    answers = answering(calendar)

    case date do
      %{year: year} when is_integer(year) -> a_month(answers.cldr_month(year, month), calendar)
      _no_year -> a_month(answers.cardinal_month(month), calendar)
    end
  end

  def cldr_month(_date) do
    nil
  end

  @doc false
  # The figure a date's month is written with, as its calendar's
  # `written_date/3` writes it: its place in the year in the Hebrew calendar,
  # as ICU writes it, the Gregorian month in a fiscal year, the traditional
  # month in a lunisolar calendar, `{month, :leap}` for a leap month. A date
  # without its day is written on the first; one without its year has its
  # month named without one (`cardinal_month/1`). `nil` when the date has no
  # month, and an error when its calendar answers with something that is not
  # a month.
  @spec written_month(map()) ::
          Calendar.month() | {Calendar.month(), :leap} | nil | {:error, Exception.t()}
  # `Calendar.ISO` writes a date's month and day as they are.
  def written_month(%{calendar: Calendar.ISO, year: year, month: month})
      when is_integer(year) and is_integer(month) do
    month
  end

  def written_month(%{month: month} = date) when is_integer(month) do
    calendar = Map.get(date, :calendar, Calendar.ISO)
    answers = answering(calendar)

    case date do
      %{year: year} when is_integer(year) ->
        day = Map.get(date, :day)

        day =
          if is_integer(day) do
            day
          else
            1
          end

        {_written_year, written_month, _written_day} = answers.written_date(year, month, day)
        a_month(written_month, calendar)

      _no_year ->
        a_month(answers.cardinal_month(month), calendar)
    end
  end

  def written_month(_date) do
    nil
  end

  defp a_month({month, :leap} = leap_month, _calendar) when is_integer(month) do
    leap_month
  end

  defp a_month(month, _calendar) when is_integer(month) do
    month
  end

  defp a_month(other, calendar) do
    not_a_month(other, calendar)
  end

  defp not_a_month(answer, calendar) do
    {:error,
     Localize.InvalidValueError.exception(
       value: answer,
       expected: "a month",
       context: inspect(calendar)
     )}
  end

  @doc false
  # The day a date is written with, as its calendar's `written_date/3`
  # writes it: a calendar whose months are counted from the year's first
  # day, as Calendrical's Julian year-start variants are, can begin a
  # month within the month that names it, so its day 1 is written 25.
  # Any other calendar's day is its own, as is the day of a date without
  # its year or month. `nil` when the date has no day.
  @spec written_day(map()) :: Calendar.day() | nil
  def written_day(%{calendar: Calendar.ISO, day: day}) do
    day
  end

  def written_day(%{year: year, month: month, day: day} = date)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    answers = date |> Map.get(:calendar, Calendar.ISO) |> answering()
    {_written_year, _written_month, written_day} = answers.written_date(year, month, day)
    written_day
  end

  def written_day(date) do
    Map.get(date, :day)
  end

  @doc false
  # The day of the week, 1 for Monday to 7 for Sunday, as the date's
  # calendar answers it; a map without a calendar is an ISO date. A map
  # holding a day of the week and not a whole date is that day of the week
  # ("Monday", "Mon, Jun 15"). An error for a date without its year, month
  # or day and with no day of the week, which is no day of any week and was named as
  # Monday, and when its calendar answers with something
  # that is not a day of the week.
  @spec day_of_week(map()) :: {:ok, 1..7} | {:error, Exception.t()}
  def day_of_week(%{day_of_week: day} = date)
      when day in 1..7 and
             not (is_map_key(date, :year) and is_map_key(date, :month) and is_map_key(date, :day)) do
    {:ok, day}
  end

  def day_of_week(%{} = date) do
    calendar = Map.get(date, :calendar, Calendar.ISO)
    arguments = [Map.get(date, :year), Map.get(date, :month), Map.get(date, :day), :monday]

    with :ok <- holds_part(date, :day_of_week),
         {:ok, {day_of_week, _first, _last}} <-
           ask(calendar, :day_of_week, arguments, "a day of the week", &day_of_week?/1) do
      {:ok, day_of_week}
    end
  end

  defp day_of_week?({day, _first, _last}) do
    day in 1..7
  end

  defp day_of_week?(_answer) do
    false
  end

  @doc false
  # The quarter of the year a date is in, as its calendar answers it (its
  # `quarter_of_year/3`), which puts a thirteenth month in the last quarter
  # and a calendar of weeks' weeks in theirs; a map without a calendar is an
  # ISO date, and one without its day is taken on the first. A map holding
  # a quarter and not a year and a month is that quarter ("Q1", "Q1 2026").
  # An error when the calendar answers with something that is not a quarter.
  @spec quarter_of_year(map()) :: {:ok, 1..4} | {:error, Exception.t()}
  def quarter_of_year(%{quarter: quarter} = date)
      when quarter in 1..4 and not (is_map_key(date, :year) and is_map_key(date, :month)) do
    {:ok, quarter}
  end

  def quarter_of_year(%{year: year, month: month} = date)
      when is_integer(year) and is_integer(month) do
    day = Map.get(date, :day)

    day =
      if is_integer(day) do
        day
      else
        1
      end

    ask(
      Map.get(date, :calendar, Calendar.ISO),
      :quarter_of_year,
      [year, month, day],
      "a quarter of the year",
      &(&1 in 1..4)
    )
  end

  def quarter_of_year(date) do
    {:error,
     Localize.DateTimeInvalidInputError.exception(
       format: "Q",
       missing: Enum.reject([:year, :month], &Map.has_key?(date, &1)),
       invalid: Enum.filter([:quarter, :year, :month], &invalid_field?(date, &1))
     )}
  end

  defp invalid_field?(%{quarter: quarter}, :quarter) do
    quarter not in 1..4
  end

  defp invalid_field?(date, field) do
    Map.has_key?(date, field) and not is_integer(Map.get(date, field))
  end

  # A calendar's weeks are its own: its `week_of_year/3`, `week_of_month/3`
  # and `week/2` answer for them. `Calendar.ISO` has no weeks of its own, so
  # its weeks are the locale's, numbered as TR35 numbers them from the
  # locale's week data: the first day of the week and the fewest days of a
  # year, or a month, that its week 1 holds (`Localize.DateTime.Week.config/1`).
  # The questions below take that data and put it, with the question, to
  # `Calendar.ISO` alone (user, 2026-10-02): to the module that answers for
  # it, whether a date names `Calendar.ISO` or that module as its calendar.
  @typedoc false
  @type week_data :: {1..7, 1..7}

  defp week_question(calendar, arguments, week_data) do
    if answering(calendar) == Localize.Calendar.ISO do
      arguments ++ [week_data]
    else
      arguments
    end
  end

  @doc false
  # The week-based year a date's week belongs to and its week of that year,
  # as its calendar answers them (its `week_of_year/3`), or in the locale's
  # weeks for `Calendar.ISO`. A map without a calendar is an ISO date. An
  # error when the calendar answers with something that is not a year and a
  # week.
  @spec week_of_year(map(), week_data()) ::
          {:ok, {integer(), pos_integer()}} | {:error, [atom()] | Exception.t()}
  def week_of_year(%{year: year, month: month, day: day} = date, week_data)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    calendar = Map.get(date, :calendar, Calendar.ISO)

    ask(
      calendar,
      :week_of_year,
      week_question(calendar, [year, month, day], week_data),
      "a week-based year and a week",
      fn
        {week_year, week} -> is_integer(week_year) and is_integer(week)
        _other -> false
      end
    )
  end

  # A date without its day is in the week that the first and the last of the
  # days it could be are both in. A month of days runs through several
  # weeks, and `{:error, [:day]}` names the field that would say which.
  def week_of_year(%{year: year, month: month} = date, week_data)
      when is_integer(year) and is_integer(month) do
    calendar = Map.get(date, :calendar, Calendar.ISO)

    with {:ok, {first, last, unsettled}} <- date_span(date, calendar, year),
         {:ok, first_week} <- week_of_year(on_day(date, first), week_data),
         {:ok, last_week} <- week_of_year(on_day(date, last), week_data) do
      if first_week == last_week do
        {:ok, first_week}
      else
        {:error, unsettled}
      end
    end
  end

  def week_of_year(_date, _week_data) do
    {:error, [:year, :month]}
  end

  defp on_day(date, {year, month, day}) do
    Map.merge(date, %{year: year, month: month, day: day})
  end

  @doc false
  # The week of the month a date is in and the month that week belongs to,
  # as its calendar answers them (its `week_of_month/3`), or in the locale's
  # weeks for `Calendar.ISO`. A map without a calendar is an ISO date. An
  # error when the calendar answers with something that is not a month and a
  # week.
  @spec week_of_month(map(), week_data()) ::
          {:ok, {Calendar.month(), pos_integer()}} | {:error, Exception.t()}
  def week_of_month(%{year: year, month: month, day: day} = date, week_data)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    calendar = Map.get(date, :calendar, Calendar.ISO)

    ask(
      calendar,
      :week_of_month,
      week_question(calendar, [year, month, day], week_data),
      "a month and a week of the month",
      fn
        {month, week} -> is_integer(month) and is_integer(week)
        _other -> false
      end
    )
  end

  @doc false
  # The days of week `week` of week-based year `year` in a calendar's own
  # weeks, as it answers them (its `week/2`), or in the locale's weeks for
  # `Calendar.ISO`: the days the formatter writes that year and week for.
  @spec week(module(), integer(), integer(), week_data()) ::
          {:ok, Date.Range.t()} | {:error, Exception.t()}
  def week(calendar, year, week, week_data) do
    ask(
      calendar,
      :week,
      week_question(calendar, [year, week], week_data),
      "the days of a week",
      &match?(%Date.Range{}, &1)
    )
  end

  @doc false
  # The day a date's week of the month is named by: the date itself when its
  # week belongs to its own month, else a day of that week in the month the
  # week belongs to, which the rule for a month's weeks can make the month
  # before or after the date's. A pattern with `W` writes its month, and the
  # year and era the month is in, from this day, as `Y` writes the year `w`
  # belongs to, so "week W of MMMM" names the week's month.
  @spec week_month_day(map(), week_data()) :: {:ok, map()} | {:error, Exception.t()}
  def week_month_day(%{year: year, month: month, day: day} = date, week_data)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    case week_of_month(date, week_data) do
      {:ok, {^month, _week}} -> {:ok, date}
      {:ok, {week_month, _week}} -> day_in_week_month(date, week_month, week_data)
      {:error, _not_an_answer} = error -> error
    end
  end

  def week_month_day(date, _week_data) do
    {:ok, date}
  end

  # The calendar says which days a week holds: the week of the year the date
  # is in (`week_of_year/2`) and that week's days (`week/4`). The first of
  # them in the week's month names it. A week with no day in that month is
  # named by the date.
  defp day_in_week_month(date, week_month, week_data) do
    calendar = Map.get(date, :calendar, Calendar.ISO)

    with {:ok, {week_year, week}} <- week_of_year(date, week_data),
         {:ok, days} <- week(calendar, week_year, week, week_data) do
      case Enum.find(days, &(&1.month == week_month)) do
        %Date{} = day -> {:ok, Map.merge(date, Map.take(day, [:year, :month, :day]))}
        nil -> {:ok, date}
      end
    end
  end

  defp month_name({month, :leap}, options) do
    leap_month_name(month, options)
  end

  defp month_name(month, options) do
    display_name(:month, month, options)
  end

  # A leap month takes CLDR's leap-year name for its month where the calendar
  # has one, and otherwise its month's name in the calendar's leap-month
  # pattern (the Chinese "Second Monthbis"), or the month's name alone.
  defp leap_month_name(month, options) do
    with {:ok, name} <- display_name(:month, month, options) do
      key = Map.get(@leap_year_name_keys, month)

      case lookup_calendar_field(:months, key, options, "a leap-year month name") do
        {:ok, leap_year_name} -> {:ok, leap_year_name}
        {:error, _no_leap_year_name} -> {:ok, in_leap_month_pattern(name, options)}
      end
    end
  end

  defp in_leap_month_pattern(name, options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    context = Keyword.get(options, :context, :format)
    style = Keyword.get(options, :style, :wide)

    case leap_month_pattern(locale, options, context, style) do
      {:ok, pattern} ->
        [name] |> Localize.Substitution.substitute(pattern) |> IO.iodata_to_binary()

      {:error, _no_leap_month_pattern} ->
        name
    end
  end

  # A locale may carry no month patterns for the calendar, and its patterns may
  # carry none for a leap month in the context and style asked for.
  defp leap_month_pattern(locale, options, context, style) do
    with {:ok, calendar_type} <- names_calendar_type(options, :month_patterns),
         {:ok, patterns} <- cldr_calendar_data(locale, calendar_type, :month_patterns) do
      fetch_leap_month_pattern(patterns, context, style)
    end
  end

  defp fetch_leap_month_pattern(patterns, context, style) do
    case get_in(patterns, [context, style, :leap]) do
      pattern when is_list(pattern) -> {:ok, pattern}
      _absent -> {:error, :no_leap_month_pattern}
    end
  end
end
