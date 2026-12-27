defmodule Localize.Duration do
  @moduledoc """
  Functions to create and format durations — the difference
  between two dates, times, or datetimes expressed in calendar
  units.

  A duration is represented as years, months, days, hours,
  minutes, seconds, and microseconds. This is useful for
  producing human-readable strings like "11 months, 30 days"
  or numeric patterns like "37:48:12".

  ## Creating durations

  * `new/2` — calculates the duration between two dates, times,
    or datetimes.

  * `new/1` — creates a duration from calendar units such as
    `hour: 2, minute: 30`, checking each.

  * `new_from_seconds/1` — creates a duration from a number of
    seconds.

  ## Formatting durations

  * `to_string/2` — formats a duration as a localized string
    using unit names (e.g., "11 months, 30 days") via
    `Localize.Unit` and `Localize.List`.

  * `to_time_string/2` — formats the time portion of a duration
    using a pattern like `"hh:mm:ss"`. Hours are unbounded
    (e.g., "37:48:12" for 37 hours).

  """

  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.DateTime.WallClock

  @struct_list [year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, microsecond: {0, 6}]
  @keys Keyword.keys(@struct_list)
  # The parts a time string can show.
  @time_keys [:hour, :minute, :second]
  defstruct @struct_list

  @display_values [:auto, :always]
  @format_values [:long, :short, :narrow]

  @typedoc "Duration in calendar units."
  @type t :: %__MODULE__{
          year: non_neg_integer(),
          month: non_neg_integer(),
          day: non_neg_integer(),
          hour: non_neg_integer(),
          minute: non_neg_integer(),
          second: non_neg_integer(),
          microsecond: {integer(), 1..6}
        }

  @typedoc "A date, time, naive datetime, or datetime."
  @type date_or_time_or_datetime ::
          Calendar.date()
          | Calendar.time()
          | Calendar.datetime()
          | Calendar.naive_datetime()

  @microseconds_in_second 1_000_000
  @microseconds_in_day 86_400_000_000

  # ── Creating durations ──────────────────────────────────────────

  @doc """
  Calculates the calendar duration between two dates, times, or datetimes.

  The years, months and days are the span the values' own calendar adds to `from` to reach `to`, as `Date.shift/2` adds it: the most years that do not pass `to`, then the most months after them, then the days left. They are never counted from the values' fields. A day of the month is brought into a shorter month, so 31 January to 29 February is one month. Between two datetimes the time between their times of day is added, and where `to`'s time of day is the earlier of the two, the dates are counted to the day before `to`.

  Two `t:DateTime.t/0` values are two moments, measured where `from` is, as ECMA-262 Temporal measures two zoned date-times: `to` is moved to `from`'s time zone, the years, months and days are counted on that wall clock, and the hours, minutes and seconds are the time that passes after them. So 10:00 UTC to 18:00 in Karachi is three hours, noon to noon across a change of clocks is one day, and 23:00 to 04:00 across an hour the clocks skip is four hours. Where the clocks repeat an hour the hours can be 24 or more. A time zone is known through Elixir's time zone database (`Calendar.get_time_zone_database/0`); without one that knows `from`'s zone, `to` is taken to the UTC offset `from` carries.

  Any other two values are measured on the wall clocks they are written in. A date paired with a datetime is taken at midnight, and a time paired with a datetime is measured against its time of day.

  ### Arguments

  * `from` is a date, time, or datetime representing the start.

  * `to` is a date, time, or datetime representing the end. It is in the same calendar as `from` and is not earlier.

  ### Returns

  * `{:ok, duration}` where `duration` is a `t:t/0` struct.

  * `{:error, exception}` if the arguments are incompatible, `to` is earlier than `from`, or a value is not one its calendar has. A calendar that cannot be asked for its arithmetic is a `t:Localize.UnknownCalendarError.t/0`.

  ### Examples

      iex> {:ok, d} = Localize.Duration.new(~D[2019-01-01], ~D[2019-12-31])
      iex> d.month
      11

      iex> {:ok, d} = Localize.Duration.new(~D[2023-01-14], ~D[2023-07-13])
      iex> {d.month, d.day}
      {5, 29}

      iex> {:ok, d} = Localize.Duration.new(~T[10:00:00], ~T[12:30:45])
      iex> {d.hour, d.minute, d.second}
      {2, 30, 45}

      iex> karachi = DateTime.new!(~D[2026-06-15], ~T[18:00:00], "Asia/Karachi")
      iex> {:ok, d} = Localize.Duration.new(~U[2026-06-15 10:00:00Z], karachi)
      iex> {d.day, d.hour}
      {0, 3}

  """
  @spec new(from :: date_or_time_or_datetime(), to :: date_or_time_or_datetime()) ::
          {:ok, t()} | {:error, Exception.t() | atom()}

  # Two date-times. Two in time zones are measured in the earlier's, and any
  # other two on the wall clocks they are written in.
  def new(
        %{year: _, month: _, day: _, hour: _, minute: _, second: _} = from,
        %{year: _, month: _, day: _, hour: _, minute: _, second: _} = to
      ) do
    with :ok <- confirm_date_times(from, to) do
      measure(from, to)
    end
  end

  # Two dates, or a date and a date-time. A date has no time zone, so it is
  # taken at midnight on the wall clock the date-time is written in.
  def new(
        %{year: _, month: _, day: _} = from,
        %{year: _, month: _, day: _} = to
      ) do
    with {:ok, from_wall} <- wall_clock(from),
         {:ok, to_wall} <- wall_clock(to),
         :ok <- confirm_date_times(from_wall, to_wall) do
      wall_clock_duration(from_wall, to_wall, from, to)
    end
  end

  # Two times, or a time and a date-time, which is measured from its time of
  # day: a time has no date.
  def new(
        %{hour: _, minute: _, second: _} = from,
        %{hour: _, minute: _, second: _} = to
      ) do
    with {:ok, from_time} <- time_of_day(from),
         {:ok, to_time} <- time_of_day(to),
         :ok <- confirm_order(Time.compare(from_time, to_time), from, to) do
      {:ok, merge(struct!(__MODULE__), Time.diff(to_time, from_time, :microsecond))}
    end
  end

  def new(from, to) do
    {:error,
     Localize.InvalidValueError.exception(
       value: {from, to},
       expected: "two dates, two times or two datetimes"
     )}
  end

  @doc """
  Returns a duration of the calendar units given, or of a
  `t:Date.Range.t/0`.

  Given units, each is checked: `:year`, `:month`, `:day`, `:hour`,
  `:minute` and `:second` are non-negative integers, and
  `:microsecond` is from 0 to 999,999, alone or as a `{microseconds,
  precision}` tuple with a precision from 1 to 6. Each unit is given
  at most once, and a unit not given is zero. Units are taken since
  1.12.0. Given a range, it is `new(range.first, range.last)`.

  ### Arguments

  * `units_or_range` is a keyword list or a map of the units above,
    or a `t:Date.Range.t/0` (e.g., `Date.range/2`).

  ### Returns

  * `{:ok, duration}` where `duration` is a `t:t/0` struct.

  * `{:error, exception}` if a unit is unknown or its value is not
    one the unit takes, or if the range endpoints are incompatible.

  ### Examples

      iex> {:ok, d} = Localize.Duration.new(hour: 2, minute: 30)
      iex> {d.hour, d.minute, d.second}
      {2, 30, 0}

      iex> {:ok, d} = Localize.Duration.new(%{day: 3, microsecond: 500})
      iex> {d.day, d.microsecond}
      {3, {500, 6}}

      iex> {:error, %Localize.InvalidValueError{}} = Localize.Duration.new(hour: -1)

      iex> {:ok, d} = Localize.Duration.new(Date.range(~D[2019-01-01], ~D[2019-12-31]))
      iex> d.month
      11

  """
  @spec new(Keyword.t() | map() | Date.Range.t()) :: {:ok, t()} | {:error, Exception.t() | atom()}
  def new(%Date.Range{first: first, last: last}) do
    new(first, last)
  end

  def new(units) when is_map(units) and not is_struct(units) do
    units
    |> Map.to_list()
    |> new_from_units()
  end

  def new(units) when is_list(units) do
    new_from_units(units)
  end

  def new(units_or_range) do
    {:error,
     Localize.Utils.Helpers.invalid_value(
       units_or_range,
       "a keyword list or map of duration units, or a Date.Range"
     )}
  end

  defp new_from_units(units) do
    with {:ok, fields} <- duration_units(units, %{}) do
      {:ok, struct!(__MODULE__, fields)}
    end
  end

  defp duration_units([], fields) do
    {:ok, fields}
  end

  defp duration_units([{unit, _value} = given | _rest], fields)
       when is_atom(unit) and is_map_key(fields, unit) do
    {:error, Localize.Utils.Helpers.invalid_value(given, "a duration unit given once")}
  end

  defp duration_units([{:microsecond, value} | rest], fields) do
    with {:ok, microsecond} <- microsecond_unit(value) do
      duration_units(rest, Map.put(fields, :microsecond, microsecond))
    end
  end

  defp duration_units([{unit, value} | rest], fields)
       when unit in @keys and is_integer(value) and value >= 0 do
    duration_units(rest, Map.put(fields, unit, value))
  end

  defp duration_units([unit | _rest], _fields) do
    {:error,
     Localize.Utils.Helpers.invalid_value(
       unit,
       "a duration unit (:year, :month, :day, :hour, :minute, :second or :microsecond) with a non-negative integer value"
     )}
  end

  # The tail of an improper list.
  defp duration_units(tail, _fields) do
    {:error, Localize.Utils.Helpers.invalid_value(tail, "a proper list of duration units")}
  end

  defp microsecond_unit(value) when is_integer(value) and value in 0..999_999 do
    {:ok, {value, 6}}
  end

  defp microsecond_unit({value, precision} = microsecond)
       when is_integer(value) and value in 0..999_999 and precision in 1..6 do
    {:ok, microsecond}
  end

  defp microsecond_unit(value) do
    {:error,
     Localize.Utils.Helpers.invalid_value(
       {:microsecond, value},
       "microseconds from 0 to 999999, or a {microseconds, precision} tuple with a precision from 1 to 6"
     )}
  end

  @doc """
  Same as `new/2` but raises on error.

  ### Arguments

  * `from` is a date, time, or datetime representing the start.

  * `to` is a date, time, or datetime representing the end.

  ### Returns

  * A `t:t/0` duration struct.

  * Raises an exception if the arguments are incompatible.

  ### Examples

      iex> d = Localize.Duration.new!(~D[2019-01-01], ~D[2019-12-31])
      iex> d.month
      11

  """
  # The precision of a duration measured between two values is always 6, and
  # the specification says `t()`, which any duration is.
  @dialyzer {:nowarn_function, new!: 2}
  @spec new!(from :: date_or_time_or_datetime(), to :: date_or_time_or_datetime()) ::
          t() | no_return()
  def new!(from, to) do
    case new(from, to) do
      {:ok, duration} -> duration
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Creates a duration from a number of seconds.

  The duration will contain only hours, minutes, seconds,
  and microseconds (year/month/day will be zero). A float is
  rounded to the nearest microsecond, a tie away from zero,
  before it is divided into them: 59.9999999 seconds is one
  minute.

  ### Arguments

  * `seconds` is a number of seconds (integer or float).

  ### Returns

  * A `t:t/0` struct.

  * `{:error, exception}` if `seconds` is not a number.

  ### Examples

      iex> d = Localize.Duration.new_from_seconds(136_092)
      iex> {d.hour, d.minute, d.second}
      {37, 48, 12}

      iex> d = Localize.Duration.new_from_seconds(90.5)
      iex> {d.minute, d.second, d.microsecond}
      {1, 30, {500000, 6}}

  """
  @spec new_from_seconds(seconds :: number()) :: t() | {:error, Exception.t()}
  def new_from_seconds(seconds) when is_number(seconds) do
    merge(struct!(__MODULE__), whole_microseconds(seconds))
  end

  def new_from_seconds(seconds) do
    {:error, Localize.Utils.Helpers.invalid_value(seconds, "a number of seconds")}
  end

  # ── Formatting ──────────────────────────────────────────────────

  @doc """
  Formats a duration as a localized string using unit names.

  Non-zero duration parts are formatted as units and joined
  with the locale's unit list pattern for the requested width,
  per ECMA-402 `Intl.DurationFormat` (e.g., "11 months,
  30 days"). The sign of a negative duration is written once,
  on the first part ("-1 hour, 44 minutes").

  ### Arguments

  * `duration` is a `t:t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:except` is a list of time unit atoms to omit from
    the output (e.g., `[:microsecond]`). The default is
    `[:microsecond]`.

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale()`.

  * `:format` is the display width applied to every unit: one of
    `:long` ("11 months, 30 days"), `:short` ("11 mths, 30 days"),
    or `:narrow` ("11m 30d"). The default is `:long`. It also
    selects the CLDR unit list pattern that joins the parts.

  * `:display` is a keyword list of per-unit display control,
    mirroring ECMA-402's per-unit `*Display` options. Each key is
    a unit atom (`:year`, `:month`, `:day`, `:hour`, `:minute`,
    `:second`, `:microsecond`) and each value is `:auto` (omit
    the unit when zero, the default) or `:always` (render the
    unit even when zero).

  * `:formats` is a keyword list of per-unit width overrides,
    mirroring ECMA-402's per-unit width options. Each key is a
    unit atom (the same set as `:display`) and each value is
    `:long`, `:short`, or `:narrow`, overriding `:format` for
    that unit alone; units not named keep `:format`. Note the
    plural: `:format` sets the width for the whole duration,
    `:formats` overrides individual units within it.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if formatting fails.

  ### Examples

      iex> {:ok, d} = Localize.Duration.new(~D[2019-01-01], ~D[2019-12-31])
      iex> Localize.Duration.to_string(d, locale: :en)
      {:ok, "11 months, 30 days"}

      iex> {:ok, d} = Localize.Duration.new(~D[2019-01-01], ~D[2019-12-31])
      iex> Localize.Duration.to_string(d, locale: :en, format: :narrow)
      {:ok, "11m 30d"}

      iex> duration = %Localize.Duration{hour: 2}
      iex> Localize.Duration.to_string(duration, locale: :en, display: [minute: :always])
      {:ok, "2 hours, 0 minutes"}

      iex> duration = %Localize.Duration{hour: 2, minute: 30}
      iex> Localize.Duration.to_string(duration, locale: :en, formats: [hour: :narrow])
      {:ok, "2h, 30 minutes"}

      iex> duration = Localize.Duration.new_from_seconds(-6240)
      iex> Localize.Duration.to_string(duration, locale: :en)
      {:ok, "-1 hour, 44 minutes"}

  """
  @spec to_string(t(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(duration, options \\ [])

  def to_string(%__MODULE__{} = duration, options) when is_keyword_list(options) do
    except = Keyword.get(options, :except, [:microsecond])
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)
    display = Keyword.get(options, :display, [])
    formats = Keyword.get(options, :formats, [])

    with :ok <- validate_per_unit(display, :display, @display_values),
         :ok <- validate_per_unit(formats, :formats, @format_values),
         :ok <- validate_except(except) do
      duration
      |> duration_units(display, except)
      |> format_units(locale, format, formats)
    end
  end

  def to_string(duration, options) do
    invalid_arguments(duration, options)
  end

  # A value that is not a duration, or options that are not a keyword list.
  defp invalid_arguments(_duration, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp invalid_arguments(duration, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(duration, "a Localize.Duration")}
  end

  defp validate_except([]) do
    :ok
  end

  defp validate_except([unit | rest]) when is_atom(unit) do
    validate_except(rest)
  end

  defp validate_except(except) do
    {:error,
     Localize.InvalidValueError.exception(
       value: except,
       expected: "a list of time unit atoms",
       context: "the :except option"
     )}
  end

  defp duration_units(duration, display, except) do
    units =
      for key <- @keys,
          value = extract_microseconds(key, Map.get(duration, key)),
          include_unit?(key, value, display, except) do
        {key, value}
      end

    for {key, value} <- sign_first(units, negative?(duration, @keys)) do
      {key, Localize.Unit.new!(value, Atom.to_string(key))}
    end
  end

  # ECMA-402 writes the sign of a negative duration once, on the first unit it
  # shows, and on a zero there as negative zero: "-1 hour, 44 minutes" and
  # "-0 hours, 30 minutes".
  defp sign_first([{key, value} | units], true) do
    [{key, negative_value(value)} | Enum.map(units, fn {key, value} -> {key, abs(value)} end)]
  end

  defp sign_first(units, _negative?) do
    units
  end

  defp negative_value(0) do
    Decimal.new("-0")
  end

  defp negative_value(value) do
    value
  end

  # A duration whose parts have different signs has none of its own, and each
  # of its parts keeps its sign.
  defp negative?(duration, keys) do
    values = Enum.map(keys, &extract_microseconds(&1, Map.get(duration, &1)))
    Enum.any?(values, &(&1 < 0)) and not Enum.any?(values, &(&1 > 0))
  end

  # All parts are zero — format as "0 seconds"
  defp format_units([], locale, format, formats) do
    unit = Localize.Unit.new!(0, "second")
    Localize.Unit.to_string(unit, locale: locale, format: unit_format(:second, formats, format))
  end

  defp format_units(units, locale, format, formats) do
    with {:ok, formatted_parts} <- format_each(units, locale, format, formats) do
      Localize.List.to_string(formatted_parts, locale: locale, list_style: list_style(format))
    end
  end

  @doc """
  Formats a duration into typed parts, mirroring ECMA-402's `formatToParts` for `Intl.DurationFormat`.

  The parts concatenate to exactly the string `to_string/2` produces with the same options. Each duration field contributes its unit parts (from `Localize.Unit.to_parts/2`) with the numeric segments carrying a `:unit` key naming the field; the list separators between fields are `:literal` parts.

  ### Arguments

  * `duration` is a `t:t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t()}` maps; numeric parts also carry a `:unit` key.

  * `{:error, exception}` if formatting fails.

  ### Examples

      iex> duration = %Localize.Duration{hour: 2, minute: 30}
      iex> Localize.Duration.to_parts(duration, locale: :en)
      {:ok,
       [
         %{type: :integer, value: "2", unit: :hour},
         %{type: :literal, value: " "},
         %{type: :unit, value: "hours"},
         %{type: :literal, value: ", "},
         %{type: :integer, value: "30", unit: :minute},
         %{type: :literal, value: " "},
         %{type: :unit, value: "minutes"}
       ]}

  """
  @spec to_parts(t(), Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(duration, options \\ [])

  def to_parts(%__MODULE__{} = duration, options) when is_keyword_list(options) do
    except = Keyword.get(options, :except, [:microsecond])
    locale = Keyword.get(options, :locale, Localize.get_locale())
    format = Keyword.get(options, :format, :long)
    display = Keyword.get(options, :display, [])
    formats = Keyword.get(options, :formats, [])

    with :ok <- validate_per_unit(display, :display, @display_values),
         :ok <- validate_per_unit(formats, :formats, @format_values),
         :ok <- validate_except(except) do
      duration
      |> duration_units(display, except)
      |> units_to_parts(locale, format, formats)
    end
  end

  def to_parts(duration, options) do
    invalid_arguments(duration, options)
  end

  @doc """
  Same as `to_parts/2` but raises on error.

  ### Arguments

  * `duration` is a `t:t/0` struct.

  * `options` is a keyword list of options. See `to_parts/2`.

  ### Returns

  * A list of `%{type: atom(), value: String.t()}` maps.

  ### Raises

  * Raises an exception if formatting fails.

  ### Example

      iex> Localize.Duration.to_parts!(%Localize.Duration{hour: 2}, locale: :en) |> length()
      3

  """
  @spec to_parts!(t(), Keyword.t()) :: [%{type: atom(), value: String.t()}]
  def to_parts!(duration, options \\ []) do
    case to_parts(duration, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  # All parts are zero — the "0 seconds" fallback, as parts.
  defp units_to_parts([], locale, format, formats) do
    unit = Localize.Unit.new!(0, "second")

    with {:ok, parts} <-
           Localize.Unit.to_parts(unit,
             locale: locale,
             format: unit_format(:second, formats, format)
           ) do
      {:ok, tag_numeric_parts(parts, :second)}
    end
  end

  # `intersperse/2` flattens, interleaving the field part maps with
  # separator strings — each separator becomes a `:literal` part.
  defp units_to_parts(units, locale, format, formats) do
    with {:ok, parts_lists} <- parts_each(units, locale, format, formats),
         {:ok, interspersed} <-
           Localize.List.intersperse(parts_lists, locale: locale, list_style: list_style(format)) do
      parts =
        Enum.map(interspersed, fn
          separator when is_binary(separator) -> %{type: :literal, value: separator}
          part when is_map(part) -> part
        end)

      {:ok, parts}
    end
  end

  defp parts_each(units, locale, format, formats) do
    Enum.reduce_while(units, {:ok, []}, fn {key, unit}, {:ok, acc} ->
      case Localize.Unit.to_parts(unit, locale: locale, format: unit_format(key, formats, format)) do
        {:ok, parts} -> {:cont, {:ok, [tag_numeric_parts(parts, key) | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, parts_lists} -> {:ok, Enum.reverse(parts_lists)}
      {:error, _} = error -> error
    end
  end

  # Numeric segments carry the duration field they belong to,
  # matching the JS `DurationFormat` part shape.
  defp tag_numeric_parts(parts, key) do
    Enum.map(parts, fn
      %{type: type} = part when type in [:literal, :unit] -> part
      part -> Map.put(part, :unit, key)
    end)
  end

  # A unit renders when its per-unit display is :always, and is
  # otherwise omitted when zero or excluded.
  defp include_unit?(key, value, display, except) do
    cond do
      Keyword.get(display, key) == :always -> true
      key in except -> false
      true -> value != 0
    end
  end

  defp unit_format(key, formats, format) do
    Keyword.get(formats, key, format)
  end

  # CLDR defines dedicated *unit* list patterns for joining measures,
  # and ECMA-402's `Intl.DurationFormat` joins duration parts with the
  # unit list style matched to the width: "3 days, 2 hr" rather than the
  # `:standard` prose conjunction "3 days and 2 hr". The width follows
  # the overall `:format` option, so a per-unit `:formats` override
  # changes only that field's unit width, not the join (as in ECMA-402).
  defp list_style(:short) do
    :unit_short
  end

  defp list_style(:narrow) do
    :unit_narrow
  end

  defp list_style(_long) do
    :unit
  end

  defp validate_per_unit(per_unit, option_name, allowed) when is_list(per_unit) do
    Enum.find_value(per_unit, :ok, fn
      {key, value} when key in @keys and value in [:auto, :always, :long, :short, :narrow] ->
        if value in allowed do
          nil
        else
          per_unit_error(option_name, {key, value}, allowed)
        end

      entry ->
        per_unit_error(option_name, entry, allowed)
    end)
  end

  defp validate_per_unit(other, option_name, allowed) do
    per_unit_error(option_name, other, allowed)
  end

  defp per_unit_error(option_name, entry, allowed) do
    {:error,
     Localize.InvalidValueError.exception(
       value: entry,
       expected: option_name,
       allowed_values: allowed,
       context: "Localize.Duration.to_string/2"
     )}
  end

  # Format each unit, short-circuiting on the first error so a single
  # bad locale or unit cannot crash duration formatting with a
  # `MatchError`. Returns `{:ok, list}` only when every part formats.
  defp format_each(units, locale, format, formats) do
    Enum.reduce_while(units, {:ok, []}, fn {key, unit}, {:ok, acc} ->
      case Localize.Unit.to_string(unit,
             locale: locale,
             format: unit_format(key, formats, format)
           ) do
        {:ok, formatted} -> {:cont, {:ok, [formatted | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, parts} -> {:ok, Enum.reverse(parts)}
      {:error, _} = error -> error
    end
  end

  @doc """
  Same as `to_string/2` but raises on error.

  ### Arguments

  * `duration` is a `t:t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * The formatted duration as a string.

  * Raises an exception if formatting fails.

  ### Examples

      iex> {:ok, d} = Localize.Duration.new(~D[2019-01-01], ~D[2019-12-31])
      iex> Localize.Duration.to_string!(d, locale: :en)
      "11 months, 30 days"

  """
  @spec to_string!(t(), Keyword.t()) :: String.t() | no_return()
  def to_string!(duration, options \\ []) do
    case to_string(duration, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats the time portion of a duration using a numeric
  pattern like `"hh:mm:ss"`.

  Hours are unbounded — a duration of 37 hours, 48 minutes,
  and 12 seconds formats as `"37:48:12"`. The sign of a
  negative duration is written once, before the first field.

  ### Arguments

  * `duration` is a `t:t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:format` is a format pattern string. The default is
    `"hh:mm:ss"`. Use `"h:mm:ss"` for no zero-padding on
    hours, or `"mm:ss"` for minutes and seconds only. Each of
    `h`, `m` and `s` takes one or two letters; a longer field
    formats as U+FFFD, as TR35 recommends for an invalid field.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if `duration` is not a `t:t/0` struct,
    `options` is not a keyword list or `:format` is not a string.

  ### Examples

      iex> d = Localize.Duration.new_from_seconds(136_092)
      iex> Localize.Duration.to_time_string(d)
      {:ok, "37:48:12"}

      iex> d = Localize.Duration.new_from_seconds(65)
      iex> Localize.Duration.to_time_string(d, format: "m:ss")
      {:ok, "1:05"}

      iex> d = Localize.Duration.new_from_seconds(-6240)
      iex> Localize.Duration.to_time_string(d)
      {:ok, "-01:44:00"}

  """
  @spec to_time_string(t(), Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_time_string(duration, options \\ [])

  def to_time_string(%__MODULE__{} = duration, options) when is_keyword_list(options) do
    options
    |> Keyword.get(:format, "hh:mm:ss")
    |> time_string(duration)
  end

  def to_time_string(duration, options) do
    invalid_arguments(duration, options)
  end

  @doc """
  Same as `to_time_string/2` but raises on error.

  ### Arguments

  * `duration` is a `t:t/0` struct.

  * `options` is a keyword list of options.

  ### Options

  See `to_time_string/2` for the supported options.

  ### Returns

  * The formatted time portion of the duration as a string.

  * Raises an exception if formatting fails.

  ### Examples

      iex> d = Localize.Duration.new_from_seconds(136_092)
      iex> Localize.Duration.to_time_string!(d)
      "37:48:12"

      iex> d = Localize.Duration.new_from_seconds(65)
      iex> Localize.Duration.to_time_string!(d, format: "m:ss")
      "1:05"

  """
  @spec to_time_string!(t(), Keyword.t()) :: String.t()
  def to_time_string!(duration, options \\ []) do
    case to_time_string(duration, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  # ── Time pattern formatting ─────────────────────────────────────

  defp time_string(format, duration) when is_binary(format) do
    {:ok, format_time_pattern(duration, format)}
  end

  defp time_string(format, _duration) do
    {:error, Localize.Utils.Helpers.invalid_value(format, "a format pattern string")}
  end

  defp format_time_pattern(duration, format) do
    chunks =
      format
      |> String.graphemes()
      |> chunk_pattern()

    if negative?(duration, @time_keys) do
      write_chunks(sign_first_field(chunks), positive_time(duration))
    else
      write_chunks(chunks, duration)
    end
  end

  # The sign of a negative duration is written once, before its first field, as
  # `to_string/2` writes it.
  defp sign_first_field(chunks) do
    {before, fields} = Enum.split_while(chunks, &match?({:literal, _text}, &1))
    before ++ sign_field(fields)
  end

  defp sign_field([]) do
    []
  end

  defp sign_field(fields) do
    [{:literal, "-"} | fields]
  end

  defp positive_time(duration) do
    %{
      duration
      | hour: abs(duration.hour),
        minute: abs(duration.minute),
        second: abs(duration.second)
    }
  end

  defp write_chunks(chunks, duration) do
    chunks
    |> Enum.map(&write_chunk(&1, duration))
    |> IO.iodata_to_binary()
  end

  defp write_chunk({:field, "hh"}, duration) do
    pad(duration.hour, 2)
  end

  defp write_chunk({:field, "h"}, duration) do
    Integer.to_string(duration.hour)
  end

  defp write_chunk({:field, "mm"}, duration) do
    pad(duration.minute, 2)
  end

  defp write_chunk({:field, "m"}, duration) do
    Integer.to_string(duration.minute)
  end

  defp write_chunk({:field, "ss"}, duration) do
    pad(duration.second, 2)
  end

  defp write_chunk({:field, "s"}, duration) do
    Integer.to_string(duration.second)
  end

  # TR35's duration patterns use the date symbols `h`, `m` and `s`, which take
  # one or two letters. A longer field is invalid and formats as U+FFFD, as it
  # does in a date pattern.
  defp write_chunk({:field, _invalid}, _duration) do
    "�"
  end

  defp write_chunk({:literal, text}, _duration) do
    text
  end

  # TR35 pattern quoting: text between single quotes is literal, and
  # a doubled quote is a literal quote character, so "h'h' m'm'"
  # renders as "37h 48m".
  defp chunk_pattern(graphemes) do
    chunk_pattern(graphemes, [])
  end

  defp chunk_pattern([], acc) do
    Enum.reverse(acc)
  end

  defp chunk_pattern(["'", "'" | rest], acc) do
    chunk_pattern(rest, [{:literal, "'"} | acc])
  end

  defp chunk_pattern(["'" | rest], acc) do
    {literal, rest} = quoted_span(rest, [])
    chunk_pattern(rest, [{:literal, literal} | acc])
  end

  defp chunk_pattern([c | _] = graphemes, acc) when c in ~w(h m s) do
    {field, rest} = Enum.split_while(graphemes, &(&1 == c))
    chunk_pattern(rest, [{:field, Enum.join(field)} | acc])
  end

  defp chunk_pattern(graphemes, acc) do
    {literal, rest} = Enum.split_while(graphemes, fn g -> g not in ~w(h m s ') end)
    chunk_pattern(rest, [{:literal, Enum.join(literal)} | acc])
  end

  # Consume up to the closing quote; a doubled quote inside the span
  # is a literal quote. An unterminated quote takes the rest of the
  # pattern as literal text.
  defp quoted_span(["'", "'" | rest], acc) do
    quoted_span(rest, ["'" | acc])
  end

  defp quoted_span(["'" | rest], acc) do
    {acc |> Enum.reverse() |> Enum.join(), rest}
  end

  defp quoted_span([g | rest], acc) do
    quoted_span(rest, [g | acc])
  end

  defp quoted_span([], acc) do
    {acc |> Enum.reverse() |> Enum.join(), []}
  end

  defp pad(number, width) do
    number
    |> Integer.to_string()
    |> String.pad_leading(width, "0")
  end

  # ── Private: duration calculation ───────────────────────────────

  # Two date-times in time zones are two moments, and the earlier's time zone
  # relates them. Any other two date-times have only the wall clocks they are
  # written in: a date-time without a time zone cannot be placed against one
  # with.
  defp measure(%DateTime{} = from, %DateTime{} = to) do
    with :ok <- WallClock.validate(from),
         :ok <- WallClock.validate(to),
         :ok <- confirm_order(DateTime.compare(from, to), from, to) do
      zoned_duration(from, to)
    end
  end

  defp measure(from, to) do
    wall_clock_duration(from, to, from, to)
  end

  # The duration between two date-times on one wall clock, `from` and `to`
  # being the values as they were given.
  defp wall_clock_duration(from_wall, to_wall, from, to) do
    with :ok <- confirm_order(NaiveDateTime.compare(from_wall, to_wall), from, to) do
      datetime_duration(from_wall, to_wall, time_duration(from_wall, to_wall))
    end
  end

  # The duration between two date-times in time zones, measured where the
  # earlier is, as ECMA-262 Temporal measures two zoned date-times
  # (`DifferenceZonedDateTime`) and as relative time does. The later is moved
  # to the earlier's time zone. The years, months and days are counted on that
  # wall clock, and the hours, minutes and seconds are the time that passes
  # after them. So noon to noon across a change of clocks is a day, though 23
  # hours pass or 25, and 23:00 to 04:00 across an hour the clocks skip is
  # four hours.
  #
  # The dates are counted to the last day on which the earlier's time of day
  # is not past the later moment: the later's own day, or a day before it
  # where its time of day is the earlier of the two, or where the earlier's
  # falls that day in an hour the clocks skip. `to_clock` is the later moment
  # at the earlier's own UTC offset, so the time that passes can be counted
  # from a wall-clock time resolved to that offset.
  defp zoned_duration(%{calendar: calendar} = from, to) do
    from_wall = DateTime.to_naive(from)
    to_wall = WallClock.at_place_of(to, from)
    to_clock = WallClock.at_offset(to, WallClock.offset(from))

    days_back =
      if clock_fields(to_wall) < clock_fields(from_wall) do
        1
      else
        0
      end

    with {:ok, {date, microseconds}} <-
           day_reached(from, from_wall, date_fields(to_wall), to_clock, days_back),
         {:ok, duration} <- date_duration(calendar, date_fields(from_wall), date) do
      {:ok, merge(duration, microseconds)}
    end
  end

  # The date `days_back` days before the later's on which the earlier's time
  # of day is at or before the later moment, and the time from then to the
  # later moment. A day before that is tried where it is not. The earlier's
  # own day is the earlier moment itself, whichever occurrence of a repeated
  # time it is.
  defp day_reached(%{calendar: calendar} = from, from_wall, to_date, to_clock, days_back) do
    from_date = date_fields(from_wall)

    with {:ok, date} <- Localize.Calendar.shift_by(calendar, to_date, :days, -days_back),
         {:ok, days_on} <- Localize.Calendar.diff(calendar, from_date, date, :days),
         {:ok, {date, moment}} <- moment_on(date, days_on, from, from_wall) do
      case NaiveDateTime.diff(to_clock, moment, :microsecond) do
        microseconds when microseconds >= 0 -> {:ok, {date, microseconds}}
        _not_reached -> day_reached(from, from_wall, to_date, to_clock, days_back + 1)
      end
    end
  end

  # The date, and the moment the earlier's time of day comes on it, on the
  # earlier's own UTC offset clock: the earlier moment itself on its own
  # date or before, and otherwise its wall-clock time on that date, resolved
  # in its time zone. Without a time zone database that knows the zone, and
  # for a fixed offset, the wall clock keeps the earlier's offset.
  defp moment_on(_date, days_on, _from, from_wall) when days_on <= 0 do
    {:ok, {date_fields(from_wall), from_wall}}
  end

  defp moment_on({year, month, day} = date, _days_on, from, from_wall) do
    %{hour: hour, minute: minute, second: second, microsecond: microsecond} = from_wall

    case NaiveDateTime.new(year, month, day, hour, minute, second, microsecond, from.calendar) do
      {:ok, wall} ->
        {:ok, {date, NaiveDateTime.add(wall, WallClock.offset(from) - offset_on(wall, from))}}

      {:error, _reason} ->
        {:error,
         Localize.InvalidValueError.exception(
           value: {year, month, day},
           expected: "a date its calendar has",
           context: inspect(from.calendar)
         )}
    end
  end

  defp offset_on(wall, from) do
    case WallClock.zone(from) do
      {time_zone, _offset, database} -> zone_offset(wall, time_zone, database, from)
      _no_zone -> WallClock.offset(from)
    end
  end

  # The value's own offset stands where the zone has none for that wall time.
  defp zone_offset(wall, time_zone, database, from) do
    case WallClock.offset_at(wall, time_zone, database) do
      {:ok, offset} -> offset
      {:error, _no_offset} -> WallClock.offset(from)
    end
  end

  # The duration between two date-times on one wall clock: the years, months
  # and days between their dates and the time between their times of day.
  # Where the later value's time of day is the earlier of the two, the dates
  # are counted to the day before it, as its calendar reaches that day, and
  # the time runs on through midnight.
  defp datetime_duration(%{calendar: calendar} = from, to, time_diff) when time_diff < 0 do
    with {:ok, day_before} <- Localize.Calendar.shift_by(calendar, date_fields(to), :days, -1),
         {:ok, duration} <- date_duration(calendar, date_fields(from), day_before) do
      {:ok, merge(duration, @microseconds_in_day + time_diff)}
    end
  end

  defp datetime_duration(%{calendar: calendar} = from, to, time_diff) do
    with {:ok, duration} <- date_duration(calendar, date_fields(from), date_fields(to)) do
      {:ok, merge(duration, time_diff)}
    end
  end

  defp date_fields(%{year: year, month: month, day: day}) do
    {year, month, day}
  end

  defp clock_fields(%{hour: hour, minute: minute, second: second, microsecond: {microsecond, _}}) do
    {hour, minute, second, microsecond}
  end

  defp time_duration(from, to) do
    Time.diff(to, from, :microsecond)
  end

  # The years, months and days from one date to a later one are the span the
  # calendar itself adds to the earlier to reach the later, its
  # `shift_date/4`, which `Date.shift/2` calls: the most years that do not
  # pass the later date, then the most months after them, then the days
  # left. They are never counted from the dates' fields.
  #
  # The calendar's `diff/3` gives a first count of the years and of the
  # months, and its shifting settles each, since a calendar composes a shift
  # of years and months in its own way. A calendar of months counts the
  # years as months, twelve a year or thirteen where a Hebrew year has them,
  # and brings the day into the month reached once. A calendar of weeks
  # keeps the week in the year reached and counts its months on from there,
  # so a year and twelve months on from its week 53 are different days.
  defp date_duration(calendar, from, to) do
    with {:ok, span} <- Localize.Calendar.diff(calendar, from, to, :days),
         {:ok, years} <- Localize.Calendar.diff(calendar, from, to, :years),
         {:ok, years} <- most(calendar, from, to, years, &{&1, 0}, span),
         {:ok, years_on} <- Localize.Calendar.shift(calendar, from, years, 0),
         {:ok, months} <- Localize.Calendar.diff(calendar, years_on, to, :months),
         {:ok, months} <- most(calendar, from, to, months, &{years, &1}, span),
         {:ok, reached} <- Localize.Calendar.shift(calendar, from, years, months),
         {:ok, days} <- Localize.Calendar.diff(calendar, reached, to, :days) do
      {:ok, struct!(__MODULE__, year: years, month: months, day: days)}
    end
  end

  # The largest count of years, or of months after the years, whose shift
  # from `from` does not pass `to`, stepped to from a first count. `shift`
  # gives the years and months of a count. A year or a month is more than a
  # day, so a count that reaches the days between the two dates is that of a
  # calendar whose shifting does not move on, which is an error and not a
  # count without end.
  defp most(calendar, from, to, count, shift, limit) when count > 0 do
    case passes?(calendar, from, to, shift.(count)) do
      {:ok, true} -> most(calendar, from, to, count - 1, shift, limit)
      {:ok, false} -> more(calendar, from, to, count, shift, limit)
      {:error, _exception} = error -> error
    end
  end

  defp most(calendar, from, to, _count, shift, limit) do
    more(calendar, from, to, 0, shift, limit)
  end

  defp more(_calendar, _from, _to, 0, _shift, 0) do
    {:ok, 0}
  end

  defp more(calendar, from, to, count, shift, limit) when count < limit do
    case passes?(calendar, from, to, shift.(count + 1)) do
      {:ok, true} -> {:ok, count}
      {:ok, false} -> more(calendar, from, to, count + 1, shift, limit)
      {:error, _exception} = error -> error
    end
  end

  defp more(calendar, from, _to, count, shift, _limit) do
    {:error,
     Localize.InvalidValueError.exception(
       value: {from, shift.(count)},
       expected: "a later date from a longer shift of years and months",
       context: inspect(calendar)
     )}
  end

  defp passes?(calendar, from, to, {years, months}) do
    with {:ok, reached} <- Localize.Calendar.shift(calendar, from, years, months),
         {:ok, days} <- Localize.Calendar.diff(calendar, reached, to, :days) do
      {:ok, days < 0}
    end
  end

  # The time that passes is at least a day where the clocks repeat an hour,
  # so the hours are not bounded by a day's. The microseconds are counted
  # whole, so their precision is always the six digits of a microsecond:
  # five of them are `{5, 6}`, 0.000005 seconds, where `{5, 1}` would be
  # shown as 0.0.
  defp merge(duration, microseconds) do
    {hours, minutes, seconds, microseconds} = split_microseconds(microseconds)

    %{
      duration
      | hour: hours,
        minute: minutes,
        second: seconds,
        microsecond: {microseconds, 6}
    }
  end

  # The hours, minutes, seconds and microseconds of a number of microseconds,
  # each with its sign, which add up to it.
  @doc false
  def split_microseconds(microseconds) when is_integer(microseconds) do
    {seconds, microseconds} = div_mod(microseconds, @microseconds_in_second)
    {minutes, seconds} = div_mod(seconds, 60)
    {hours, minutes} = div_mod(minutes, 60)
    {hours, minutes, seconds, microseconds}
  end

  # ── Private: type casting ───────────────────────────────────────

  # A value's wall clock, to be measured against another's: a date-time's
  # own, as it is written, and a date's at midnight. A value its calendar
  # does not have is an error.
  defp wall_clock(%DateTime{} = datetime) do
    {:ok, DateTime.to_naive(datetime)}
  end

  defp wall_clock(%{__struct__: _, year: _, month: _, day: _, hour: _} = datetime) do
    {:ok, datetime}
  end

  defp wall_clock(%{__struct__: _, year: y, month: m, day: d} = date)
       when is_integer(y) and is_integer(m) and is_integer(d) do
    calendar = Map.get(date, :calendar, Calendar.ISO)

    with :ok <- Localize.Calendar.validate_value(date) do
      its_calendar_has(NaiveDateTime.new(y, m, d, 0, 0, 0, {0, 6}, calendar), date)
    end
  end

  defp wall_clock(value) do
    {:error, not_a_date_or_time(value)}
  end

  # A time, or a date-time's time of day on the wall clock it is written in.
  # Hours, minutes and seconds are `Calendar.ISO`'s in every calendar.
  defp time_of_day(%{__struct__: _, hour: h, minute: m, second: s} = value)
       when is_integer(h) and is_integer(m) and is_integer(s) do
    case Map.get(value, :microsecond, {0, 6}) do
      {microsecond, precision} = fraction when is_integer(microsecond) and precision in 0..6 ->
        its_calendar_has(Time.new(h, m, s, fraction), value)

      _not_a_fraction ->
        its_calendar_has({:error, :invalid_time}, value)
    end
  end

  defp time_of_day(value) do
    {:error, not_a_date_or_time(value)}
  end

  defp its_calendar_has({:ok, _value} = ok, _given) do
    ok
  end

  defp its_calendar_has({:error, _reason}, given) do
    {:error,
     Localize.InvalidValueError.exception(
       value: given,
       expected: "a date or a time its calendar has"
     )}
  end

  defp not_a_date_or_time(value) do
    Localize.InvalidValueError.exception(
      value: value,
      expected: "a date, a time or a datetime"
    )
  end

  # ── Private: validation ─────────────────────────────────────────

  # Two date-times are measured in one calendar, and each is a date and a
  # time that calendar has.
  defp confirm_date_times(from, to) do
    with :ok <- confirm_fields(from),
         :ok <- confirm_fields(to),
         :ok <- confirm_same_calendar(from, to),
         :ok <- Localize.Calendar.validate_value(from) do
      Localize.Calendar.validate_value(to)
    end
  end

  # The fields counted are integers in a date or a time Elixir builds, which
  # a struct built by hand need not hold.
  defp confirm_fields(value) do
    whole? =
      Enum.all?([:year, :month, :day, :hour, :minute, :second], &is_integer(Map.get(value, &1)))

    fraction? =
      match?(
        {microsecond, precision} when is_integer(microsecond) and precision in 0..6,
        Map.get(value, :microsecond)
      )

    if whole? and fraction? do
      :ok
    else
      {:error,
       Localize.InvalidValueError.exception(
         value: value,
         expected: "a date and a time whose fields are integers"
       )}
    end
  end

  defp confirm_same_calendar(%{calendar: c}, %{calendar: c}) do
    :ok
  end

  defp confirm_same_calendar(from, to) do
    {:error,
     ArgumentError.exception(
       "The two values must use the same calendar. " <>
         "Found #{inspect(from)} and #{inspect(to)}"
     )}
  end

  defp confirm_order(comparison, from, to) do
    if comparison in [:lt, :eq] do
      :ok
    else
      {:error,
       ArgumentError.exception(
         "`from` must be earlier or equal to `to`. " <>
           "Found #{inspect(from)} and #{inspect(to)}"
       )}
    end
  end

  # ── Private: microsecond handling ───────────────────────────────

  defp extract_microseconds(:microsecond, {microseconds, _precision}) do
    microseconds
  end

  defp extract_microseconds(_key, value) do
    value
  end

  defp whole_microseconds(seconds) when is_integer(seconds) do
    seconds * @microseconds_in_second
  end

  # The digits the float is written with are rounded, exactly at any size.
  defp whole_microseconds(seconds) do
    seconds
    |> Localize.Utils.Float.to_decimal()
    |> decimal_microseconds()
  end

  # The nearest whole number of microseconds to a finite `Decimal` number of
  # seconds, a tie away from zero.
  @doc false
  def decimal_microseconds(%Decimal{sign: sign, coef: coef, exp: exp}) when exp >= -6 do
    sign * coef * Integer.pow(10, exp + 6)
  end

  def decimal_microseconds(%Decimal{sign: sign, coef: coef, exp: exp}) do
    scale = Integer.pow(10, -6 - exp)
    sign * div(2 * coef + scale, 2 * scale)
  end

  defp div_mod(a, b) do
    {div(a, b), rem(a, b)}
  end
end
