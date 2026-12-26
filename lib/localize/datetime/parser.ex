defmodule Localize.DateTime.Parser do
  @moduledoc """
  Parses a locale-formatted string as whichever temporal value it turns
  out to be — a date, a time, a datetime, or a date range.

  `Localize.Date.parse/2`, `Localize.Time.parse/2`,
  `Localize.DateTime.parse/2` and `Localize.Interval.parse/2` each parse
  one shape and expect the caller to know which. `parse/2` here is for
  the case where the shape is not known up front: a single text field
  that may carry any of `"2026-05-16"`, `"14:30"`, `"May 16, 2026 2:30
  PM"` or `"May 5 – May 10, 2026"`. The caller pattern-matches on the
  returned struct to discover what was parsed.

  """

  # The module also hosts the internal datetime parser reached through
  # `Localize.DateTime.parse/2`.
  #
  # Strategy:
  #
  # 1. Try bare ISO-8601 (`YYYY-MM-DDTHH:MM:SS[.frac][Z|±HH:MM]`).
  # This is the wire format and always works. Its other forms are read
  # too: a day of the year or a week date before the `T`, a time without
  # its seconds or its minutes after it, either without its separators.
  #
  # 2. Otherwise, consult the locale's CLDR date-time glue
  # pattern (`{1}, {0}` in `en`, `{1} {0}` in `ja`, etc.),
  # split the input on the literal glue separator, and
  # delegate to `Localize.Date.parse/2` and
  # `Localize.Time.parse/2` for the two halves.
  #
  # Where `:format`, `:date_format` or `:time_format` names the format
  # the text was written with, ISO 8601 is not tried: each half is read
  # with its part of the format alone, and a pattern of a date and time
  # is split, with the input, at the text between its date fields and
  # its time fields (`half_formats/2`), in as many places as the pattern
  # goes from one to the other.
  #
  # Implements the parts of [TR35 §Parsing Dates
  # Times](https://unicode.org/reports/tr35/tr35-dates.html#Parsing_Dates_Times)
  # that apply to date+time input. A fixed UTC offset — ISO 8601
  # (`Z`, `±HH:MM`) or the localized GMT format in any locale's
  # spelling (`GMT+10:30`, `UTC-5`) — is arithmetic and resolves
  # here. Named timezone suffixes (`EST`, `Asia/Tokyo`) carry no
  # offset of their own and need per-zone IANA-database
  # integration, which lives outside this parser.
  #
  # ### Returns
  #
  # * `{:ok, NaiveDateTime.t()}` when no zone info was present, or
  # when a named zone could not be resolved.
  # * `{:ok, DateTime.t()}` when the input carried a fixed offset.
  # * `{:error, Localize.DateTimeParseError.t()}` on failure.
  #

  alias Localize.DateTime.Format
  alias Localize.DateTimeParseError

  @standard_formats [:short, :medium, :long, :full]

  # The fields of a semantic skeleton that are a date's; its time and its
  # zone are the time's.
  @semantic_date_fields [:year, :month, :day, :weekday]

  @date_letters ~w(G y Y u U r Q q M L l w W d D F g E e c)

  @time_letters ~w(a b B h H K k j J C m s S A z Z O v V X x)

  # A format that is none is an error whatever the text, and is reported
  # for the first split that meets it rather than taken for text the half
  # does not read.
  @format_errors [
    Localize.DateTimeFormatError,
    Localize.DateTimeUnresolvedFormatError,
    Localize.DateTimeInvalidInputError
  ]

  # Universal fallback glues — accepted in every locale on top
  # of the CLDR-defined ones. Real-world inputs frequently use
  # these even where CLDR specifies a more elaborate separator:
  #
  #   * `" "` — bare space. Default for most locales (e.g. `ja`
  #     uses bare space) but `en` CLDR ships `, ` as the
  #     standard; accept bare space anyway so inputs like
  #     `"01/01/2018 14:44"` parse under `en`.
  #
  #   * `" - "` — common in admin UIs and exported reports.
  #
  #   * `" @ "` — common in human-written notes (`"23-05-2019 @ 10:01"`).
  #
  # Listed in descending byte-length so longer separators are
  # tried first; that prevents the bare-space fallback from
  # eating a hyphen-glued input before the `" - "` candidate
  # gets to try.
  @fallback_glue_separators [" - ", " @ ", " "]

  # The most ways a text is cut where a pattern writes more than two runs
  # of date and time fields. A pattern of two runs cuts a text of the 1,024
  # bytes the parsers read in no more places than this, and text a person
  # wrote is cut in a handful.
  @run_split_limit 1_024

  # What joins the runs of a kind into one pattern, and the pieces of the
  # text they read into one text. Each parser reads it as literal text, so a
  # field cannot be read from the far side of the run it is written in:
  # joined with a space, "M d H m y" read "12 7 14 30 2026" as the 30th at
  # 07:14. It is a control character no date or time is written with, and
  # text that holds one is read by no pattern.
  @run_boundary <<0x1F>>

  # The place in a text between a decimal digit and a letter, in either
  # order.
  @number_meets_word ~r/(?<=\p{Nd})(?=\p{L})|(?<=[\p{L}\p{M}])(?=\p{Nd})/u

  # The most places a text is cut where a date and a time are joined with
  # no space. Text a person wrote has a handful: "2026年12月7日14:30" has
  # six places where a digit meets a letter.
  @unspaced_cut_limit 32

  # Text with a letter in it.
  @holds_a_letter ~r/\p{L}/u

  # Text that ends, and text that begins, with white space or a digit.
  @ends_set_apart ~r/[\s\p{Nd}]\z/u
  @begins_set_apart ~r/\A[\s\p{Nd}]/u

  # ISO 8601's time designator, at the start of a time.
  @iso_time_designator ~r/\A[Tt]\p{Nd}/u

  # Text that is punctuation and symbols alone.
  @punctuation ~r/\A[\p{P}\p{S}]+\z/u

  @doc """
  Parses a locale-formatted string as a date, time, datetime, or date
  range — whichever matches.

  ### Arguments

  * `input` is the string to parse.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is any locale returned by `Localize.all_locale_ids/0`.
    The default is `Localize.get_locale/0`.

  * Remaining options are passed to whichever sub-parser matches.

  ### Returns

  * `{:ok, value}` where `value` is a `t:Date.t/0`, `t:Time.t/0`,
    `t:NaiveDateTime.t/0`, `t:DateTime.t/0` or `t:Date.Range.t/0`.

  * `{:error, exception}`, a `t:Localize.DateTimeParseError.t/0` whose
    `:attempts` records what each sub-parser reported, or a
    `t:Localize.InvalidValueError.t/0` if `input` is not a string or an
    option is malformed.

  ### Examples

      iex> Localize.DateTime.Parser.parse("March 22, 2026", locale: :en)
      {:ok, ~D[2026-03-22]}

      iex> Localize.DateTime.Parser.parse("3:45 PM", locale: :en)
      {:ok, ~T[15:45:00]}

  """
  @spec parse(String.t(), Keyword.t()) ::
          {:ok,
           Date.t()
           | Time.t()
           | NaiveDateTime.t()
           | DateTime.t()
           | Date.Range.t()
           | map()
           | {map(), map()}}
          | {:error, Exception.t()}
  def parse(input, options \\ []) do
    with {:ok, input, options} <- Localize.DateTime.ParseOptions.prepare(input, options),
         {:ok, _language_tag} <- valid_locale(options) do
      parse_valid(input, options)
    end
  end

  # The locale is validated where a parse begins, so one that does not
  # validate is an `InvalidLocaleError` rather than text no pattern reads.
  defp valid_locale(options) do
    Localize.Date.Parser.parsing_locale(options)
  end

  # The `:calendar` option is the caller's calendar module, and the date
  # and datetime parsers build their results in it; an interval's
  # separator is the one of the calendar its dates are read in.
  defp parse_valid(input, options) do
    with {:ok, calendar_module} <- Localize.Date.Parser.calendar_option(options),
         {:ok, [parsing | others]} <- Localize.Calendar.parsing_calendars(calendar_module) do
      read = fn
        ^parsing -> parse_with_calendar(input, options, parsing)
        named -> parse_in_named(input, options, named, calendar_module)
      end

      locale = Keyword.get(options, :locale) || Localize.get_locale()
      refused = {:error, DateTimeParseError.exception(input: input, locale: locale)}

      Localize.Date.Parser.read_in_each(
        read.(parsing),
        {parsing, others},
        calendar_module,
        read,
        refused
      )
    end
  end

  # A value read in another calendar the calendar asked for names for its
  # dates (`Localize.Calendar.parsing_calendars/1`), converted into the
  # calendar asked for. A value with no date of its own, a time, is the
  # first calendar's to read.
  defp parse_in_named(input, options, named, calendar_module) do
    case parse_with_calendar(input, Keyword.put(options, :calendar, named), named) do
      {:ok, %struct{} = value} when struct in [Date, Date.Range, NaiveDateTime, DateTime] ->
        Localize.Date.Parser.convert_value(value, calendar_module)

      _no_date_read ->
        :unread
    end
  end

  defp parse_with_calendar(input, options, calendar_module) do
    locale = Keyword.get(options, :locale) || Localize.get_locale()
    trimmed = String.trim(input)

    attempts = []

    with {:next, attempts} <-
           try_interval(trimmed, locale, calendar_module, options, attempts),
         {:next, attempts} <- try_date(trimmed, options, attempts),
         {:next, attempts} <- try_time(trimmed, options, attempts),
         {:next, attempts} <- try_datetime(trimmed, options, attempts) do
      {:error,
       DateTimeParseError.exception(
         input: input,
         locale: locale,
         attempts: Enum.reverse(attempts)
       )}
    end
  end

  # ### Dispatch strategy
  #
  # `parse/2` tries each sub-parser in the following order and returns
  # the first success:
  #
  # 1. **Interval** — only attempted when the input contains an
  # interval-shaped separator (the locale's `intervalFormatFallback`
  # separator, or one of `–`, `—`, `−`, `〜`, `~`, ` - `, ` / `,
  # ` to `). Cheap fail-fast.
  #
  # 2. **Date** — whole-string anchored, so a date+time input won't
  # accidentally match.
  #
  # 3. **Time** — whole-string anchored, so a date-only input won't
  # match (no `:`).
  #
  # 4. **DateTime** — the most expensive (it splits on every glue
  # separator position and runs the date+time parsers on each half),
  # so it runs last as a fallback for inputs carrying both.
  #
  # The order encodes a tiebreaker preference: for ambiguous inputs
  # (e.g. a bare 4-digit year that could be a date or a time) the date
  # interpretation wins.

  defp try_interval(input, locale, calendar_module, options, attempts) do
    if has_interval_separator?(input, locale, calendar_module) do
      case Localize.Interval.parse(input, options) do
        {:ok, _} = ok -> ok
        {:error, err} -> {:next, [{:interval, err} | attempts]}
      end
    else
      {:next, attempts}
    end
  end

  defp try_date(input, options, attempts) do
    case Localize.Date.parse(input, options) do
      {:ok, _} = ok -> ok
      {:error, err} -> {:next, [{:date, err} | attempts]}
    end
  end

  defp try_time(input, options, attempts) do
    case Localize.Time.parse(input, options) do
      {:ok, _} = ok -> ok
      {:error, err} -> {:next, [{:time, err} | attempts]}
    end
  end

  defp try_datetime(input, options, attempts) do
    case Localize.DateTime.parse(input, options) do
      {:ok, _} = ok -> ok
      {:error, err} -> {:next, [{:datetime, err} | attempts]}
    end
  end

  # Cheap check: does the input contain an interval-shaped separator? The
  # separators are those `Localize.Date.Parser` cuts a range at, the
  # calendar's fallback pattern's and the ones people write, so that
  # anything `Localize.Interval.parse/2` could match is also detected
  # here.
  defp has_interval_separator?(input, locale, calendar_module) do
    fallback_separators =
      for {_before, separator, _order} <-
            Localize.Date.Parser.fallback_range_joins(locale, [calendar_module]),
          do: String.trim(separator)

    (fallback_separators ++ ["–", "—", "−", "〜", "~", " - ", " / ", " to "])
    |> Enum.uniq()
    |> Enum.any?(fn sep ->
      case String.split(input, sep, parts: 2) do
        [left, right] -> String.trim(left) != "" and String.trim(right) != ""
        _ -> false
      end
    end)
  end

  @doc false
  @spec parse_datetime(String.t(), Keyword.t()) ::
          {:ok, NaiveDateTime.t() | DateTime.t() | map()} | {:error, Exception.t()}
  def parse_datetime(input, options \\ []) when is_binary(input) do
    # `:glue` is this module's own, set from the format it splits; one a
    # caller gives is not read.
    options = Keyword.delete(options, :glue)

    with {:ok, _language_tag} <- valid_locale(options),
         {:ok, calendar_module} <- Localize.Date.Parser.calendar_option(options) do
      do_parse_datetime(input, options, calendar_module)
    end
  end

  defp do_parse_datetime(input, options, calendar_module) do
    locale = Keyword.get(options, :locale) || Localize.get_locale()

    as = Keyword.get(options, :as, :struct)

    # The input as given is tried before the input with a leading
    # weekday stripped: a CLDR pattern can carry the weekday anywhere,
    # and a weekday name can also be a month name (es "mar" is both
    # martes and marzo). Ordinal stripping doesn't need to be applied
    # here because each half is forwarded through
    # `Localize.Date.parse/2` / `Localize.Time.parse/2`, and
    # `Date.parse/2` already runs the ordinal-fallback retry per
    # endpoint.
    #
    # A date and time read from the input with its leading weekday taken
    # off must fall on that weekday, or the input is read as given alone
    # (`Localize.Date.Parser.weekday_checked/4`).
    normalised = Localize.Date.Parser.normalise_input(input)
    leading = Localize.Date.Parser.leading_weekday(normalised, locale, calendar_module)

    case half_formats(options, locale) do
      {:ok, halves} ->
        read = &read_datetime(&1, halves, {locale, calendar_module}, options, as)

        leading
        |> datetime_spellings(normalised)
        |> read.()
        |> Localize.Date.Parser.weekday_checked(leading, options, fn -> read.([normalised]) end)

      {:error, _exception} = error ->
        error
    end
  end

  # The spellings of the text to read, in order: as given, then with its
  # leading weekday taken off.
  defp datetime_spellings(nil, normalised) do
    [normalised]
  end

  defp datetime_spellings({rest, _weekdays}, normalised) do
    Enum.uniq([normalised, rest])
  end

  # ISO 8601 writes a Gregorian date and time, which is converted into
  # the calendar asked for. The locale's patterns read the date half
  # through `Localize.Date.parse/2`, in the calendar asked for. A date
  # and time in the calendar's own formats comes before either.
  #
  # Where a format names how the text was written, each half is read
  # with its part of it and with nothing else, ISO 8601 included, as
  # `Localize.Date.parse/2` and `Localize.Time.parse/2` read with one.
  defp read_datetime(candidates, nil, {locale, calendar_module}, options, as) do
    with nil <- own_format_datetime(candidates, locale, options, as) do
      iso_or_locale_datetime(candidates, locale, options, calendar_module, as)
    end
  end

  defp read_datetime(candidates, halves, {locale, _calendar_module}, options, as) do
    try_locale_glue_candidates(candidates, locale, Keyword.merge(options, halves), as)
  end

  # The format each half of a date and time was written with, as
  # `Localize.DateTime.to_string/2` writes them: `:date_format` and
  # `:time_format` where given, else the halves of `:format`. A standard
  # format is the date's and the time's alike; a skeleton is split into its
  # date fields and its time fields, which the formatter resolves on their
  # own; a pattern is split at the text between its date fields and its time
  # fields, where the input is then split too. `nil` where no format is
  # given, and the text is read in any format.
  defp half_formats(options, locale) do
    given = {Keyword.get(options, :date_format), Keyword.get(options, :time_format)}

    with {:ok, {date_half, time_half, glue}} <-
           format_halves(Keyword.get(options, :format), locale) do
      case {elem(given, 0) || date_half, elem(given, 1) || time_half} do
        {nil, nil} ->
          {:ok, nil}

        {date_format, time_format} ->
          {:ok, [format: nil, date_format: date_format, time_format: time_format, glue: glue]}
      end
    end
  end

  defp format_halves(nil, _locale) do
    {:ok, {nil, nil, nil}}
  end

  defp format_halves(format, _locale) when format in @standard_formats do
    {:ok, {format, format, nil}}
  end

  # A skeleton is the caller's, so a half of it is a format only where a
  # format of that name is known already: no atom is made for it. A half
  # that is none is read in any format.
  defp format_halves(format, locale) when is_atom(format) do
    alias Localize.Utils.Helpers

    case Format.Match.separate_date_and_time(format) do
      {date_fields, time_fields} ->
        {:ok, {Helpers.existing_atom(date_fields), Helpers.existing_atom(time_fields), nil}}

      nil ->
        cond do
          Format.Match.only_fields?(format, :date) ->
            {:ok, {format, nil, nil}}

          Format.Match.only_fields?(format, :time) ->
            {:ok, {nil, format, nil}}

          true ->
            {:error,
             Localize.DateTimeUnresolvedFormatError.exception(format: format, locale: locale)}
        end
    end
  end

  defp format_halves(format, _locale) when is_binary(format) do
    split_pattern(format)
  end

  # A semantic skeleton's date fields and its time fields are each a
  # semantic skeleton, as `Localize.DateTime.to_string/2` writes its two
  # halves, a zone going with the time: each half is read as
  # `Localize.Date.parse/2` and `Localize.Time.parse/2` read with one. A zone
  # with no time is no time's format, and that half is read in any format.
  defp format_halves(%Localize.DateTime.SemanticSkeleton{fields: fields} = semantic, _locale) do
    case Enum.split_with(fields, &(&1 in @semantic_date_fields)) do
      {date_fields, [:time | _zone] = time_fields} ->
        {:ok, {semantic_half(semantic, date_fields), %{semantic | fields: time_fields}, nil}}

      {date_fields, _no_time} ->
        {:ok, {semantic_half(semantic, date_fields), nil, nil}}
    end
  end

  # A skeleton given as text is split as a skeleton atom is, and each half
  # stays text: no atom is made for it, and the half is the format read
  # whether or not a format of its name is known.
  defp format_halves({:skeleton, skeleton}, locale) do
    with {:ok, skeleton} <- Format.Match.string_skeleton(skeleton) do
      string_skeleton_halves(skeleton, locale)
    end
  end

  defp format_halves(format, _locale) do
    {:error, Localize.DateTimeFormatError.exception(format: format, reason: :invalid_format)}
  end

  defp string_skeleton_halves(skeleton, locale) do
    case Format.Match.separate_date_and_time(skeleton) do
      {date_fields, time_fields} ->
        {:ok, {{:skeleton, date_fields}, {:skeleton, time_fields}, nil}}

      nil ->
        one_half_of_string_skeleton(skeleton, locale)
    end
  end

  defp one_half_of_string_skeleton(skeleton, locale) do
    cond do
      Format.Match.only_fields?(skeleton, :date) ->
        {:ok, {{:skeleton, skeleton}, nil, nil}}

      Format.Match.only_fields?(skeleton, :time) ->
        {:ok, {nil, {:skeleton, skeleton}, nil}}

      true ->
        {:error,
         Localize.DateTimeUnresolvedFormatError.exception(format: skeleton, locale: locale)}
    end
  end

  defp semantic_half(_semantic, []) do
    nil
  end

  defp semantic_half(semantic, fields) do
    %{semantic | fields: fields}
  end

  # A pattern of a date and time writes its date fields in one run and its
  # time fields in another, with literal text between them: "d/M/y HH:mm",
  # "HH:mm 'on' d MMMM y". The halves are patterns of a date and of a time,
  # and the text between them is where the input is split.
  #
  # A pattern may also write more runs than two, a time between the fields
  # of a date as C's `asctime` does ("EEE MMM d HH:mm:ss y"), or a zone
  # after a date that follows the time ("HH:mm d MMM y zzz"). The runs of a
  # kind are then one pattern, joined with `@run_boundary`, and the input is
  # split at the text between each run and the next.
  #
  # A pattern with only a date's fields or only a time's, with a letter
  # that is no field, or that is no pattern, is an error.
  defp split_pattern(pattern) do
    if String.valid?(pattern) do
      split_valid_pattern(pattern)
    else
      {:error, invalid_pattern(pattern)}
    end
  end

  defp split_valid_pattern(pattern) do
    segments =
      ~r/'(?:[^']|'')*'|([a-zA-Z])\1*|[^'a-zA-Z]+/u
      |> Regex.scan(pattern)
      |> Enum.map(fn [segment | _letter] -> {segment_kind(segment), segment} end)

    if Enum.map_join(segments, &elem(&1, 1)) == pattern do
      kinds = for {kind, _segment} <- segments, kind != :literal, do: kind
      split_runs(Enum.dedup(kinds), segments, pattern)
    else
      {:error, invalid_pattern(pattern)}
    end
  end

  defp split_runs([first, second], segments, _pattern)
       when first in [:date, :time] and second in [:date, :time] do
    split_between_runs(segments, first, second)
  end

  defp split_runs([_first, _second, _third | _rest] = kinds, segments, pattern) do
    if Enum.all?(kinds, &(&1 in [:date, :time])) do
      split_between_each_run(segments, kinds, pattern)
    else
      {:error, invalid_pattern(pattern)}
    end
  end

  defp split_runs(_kinds, _segments, pattern) do
    {:error, invalid_pattern(pattern)}
  end

  defp invalid_pattern(pattern) do
    Localize.DateTimeFormatError.exception(format: pattern, reason: :invalid_format)
  end

  defp trim_trailing_literals(segments) do
    segments
    |> Enum.reverse()
    |> Enum.drop_while(&(elem(&1, 0) == :literal))
    |> Enum.reverse()
  end

  defp segment_kind(segment) do
    letter = String.first(segment)

    cond do
      letter in @date_letters -> :date
      letter in @time_letters -> :time
      letter =~ ~r/\A[a-zA-Z]\z/ -> :unknown
      true -> :literal
    end
  end

  defp iso_or_locale_datetime(candidates, locale, options, calendar_module, as) do
    case Enum.find_value(candidates, :error, &iso_candidate(&1, calendar_module)) do
      {:ok, value, unwritten} ->
        with {:ok, value} <- Localize.Date.Parser.convert_value(value, calendar_module) do
          {:ok, value |> finalise_datetime(as) |> without_unwritten(unwritten, as)}
        end

      :error ->
        try_locale_glue_candidates(candidates, locale, options, as)
    end
  end

  # A map holds the fields the text gave, so not the seconds or the minutes
  # an ISO 8601 time left out ("2026-06-16T10:30"), as the map of the same
  # time after a space has none.
  defp without_unwritten(map, unwritten, :map) do
    Map.drop(map, unwritten)
  end

  defp without_unwritten(value, _unwritten, :struct) do
    value
  end

  # The literals between the two runs are the glue that joins them.
  defp split_between_runs(segments, first, second) do
    {before, second_half} = Enum.split_while(segments, &(elem(&1, 0) != second))
    first_half = trim_trailing_literals(before)
    glue = Enum.drop(before, length(first_half))

    first_pattern = Enum.map_join(first_half, &elem(&1, 1))
    second_pattern = Enum.map_join(second_half, &elem(&1, 1))
    separator = glue |> Enum.map_join(&elem(&1, 1)) |> unquote_cldr_literal()

    case first do
      :date -> {:ok, {first_pattern, second_pattern, {separator, :date_first}}}
      :time -> {:ok, {second_pattern, first_pattern, {separator, :time_first}}}
    end
  end

  # The runs of a pattern with more than two: the fields of each run with
  # the text between them, and the text between one run and the next, which
  # is where the input is split. Text before the first field is the first
  # run's and text after the last field the last run's, as the two halves of
  # a pattern of two runs keep theirs.
  defp split_between_each_run(segments, kinds, pattern) do
    {runs, separators} = runs_and_separators(segments)

    date_pattern = run_pattern(kinds, runs, :date)
    time_pattern = run_pattern(kinds, runs, :time)

    {:ok, {date_pattern, time_pattern, {:runs, pattern, kinds, separators}}}
  end

  defp run_pattern(kinds, runs, kind) do
    patterns = for {^kind, pattern} <- Enum.zip(kinds, runs), do: pattern
    Enum.join(patterns, @run_boundary)
  end

  defp runs_and_separators(segments) do
    {runs, separators, _kind, run, literals} =
      Enum.reduce(segments, {[], [], nil, "", ""}, &add_segment/2)

    runs = Enum.reverse([run <> literals | runs])
    separators = Enum.reverse(separators)

    {runs, Enum.map(separators, &unquote_cldr_literal/1)}
  end

  # Literal text is held until the field after it says whose it is: the
  # run's own where that field is of the run's kind, and the text between
  # two runs where it is of the other.
  defp add_segment({:literal, text}, {runs, separators, kind, run, literals}) do
    {runs, separators, kind, run, literals <> text}
  end

  defp add_segment({kind, text}, {runs, separators, run_kind, run, literals})
       when kind == run_kind or is_nil(run_kind) do
    {runs, separators, kind, run <> literals <> text, ""}
  end

  defp add_segment({kind, text}, {runs, separators, _run_kind, run, literals}) do
    {[run | runs], [literals | separators], kind, text, ""}
  end

  # A date and time whose date is one of the calendar's own, as its formats
  # read a date alone ("2023-11-18 14:30:45" with the Chinese calendar's
  # `r-MM-dd`; `Localize.Date.Parser.own_format_date/2`), is that
  # calendar's: the locale's patterns read it before ISO 8601 does, its
  # offset with it. No locale's pattern joins a date to a time with ISO
  # 8601's `T`, so text with one is ISO 8601's.
  defp own_format_datetime(candidates, locale, options, as) do
    Enum.find_value(candidates, &own_format_candidate(&1, locale, options, as))
  end

  # `nil` unless the text opens with the calendar's own whole date and a
  # space, which the locale's glue then reads as a date and a time.
  defp own_format_candidate(input, locale, options, as) do
    case Regex.run(~r/\A(\d{4}-\d{2}-\d{2}) /, input) do
      [_input, date_text] -> own_format_glue(input, date_text, locale, options, as)
      nil -> nil
    end
  end

  defp own_format_glue(input, date_text, locale, options, as) do
    case Localize.Date.Parser.own_format_date(date_text, options) do
      {:ok, _date} -> glued_value(input, locale, options, as)
      _not_the_calendars_own -> nil
    end
  end

  defp glued_value(input, locale, options, as) do
    case try_locale_glue(input, locale, options, as) do
      {:ok, _value} = ok -> ok
      _unread -> nil
    end
  end

  defp iso_candidate(input, calendar_module) do
    case try_iso(input, calendar_module) do
      {:ok, _value, _unwritten} = ok -> ok
      :error -> nil
    end
  end

  # The first candidate's error is the one reported.
  defp try_locale_glue_candidates([input | rest], locale, options, as) do
    case try_locale_glue(input, locale, options, as) do
      {:ok, _value} = ok -> ok
      error -> Enum.find_value(rest, error, &glue_candidate(&1, locale, options, as))
    end
  end

  defp glue_candidate(input, locale, options, as) do
    case try_locale_glue(input, locale, options, as) do
      {:ok, _value} = ok -> ok
      _error -> nil
    end
  end

  # ISO 8601 yields a whole date and a time, whose seconds and minutes
  # `without_unwritten/3` takes out of a map where the text left them out.
  # The map merges the date and time fields and surfaces the
  # `:time_zone` string when the input carried a `Z` or offset.
  defp finalise_datetime(%NaiveDateTime{} = ndt, :struct) do
    ndt
  end

  defp finalise_datetime(%DateTime{} = dt, :struct) do
    dt
  end

  defp finalise_datetime(%NaiveDateTime{} = ndt, :map) do
    naive_datetime_to_map(ndt)
  end

  defp finalise_datetime(%DateTime{} = dt, :map) do
    dt
    |> DateTime.to_naive()
    |> naive_datetime_to_map()
    |> Map.merge(datetime_zone_fields(dt))
  end

  defp datetime_zone_fields(%DateTime{} = datetime) do
    Map.take(datetime, [:time_zone, :utc_offset, :std_offset, :zone_abbr])
  end

  defp naive_datetime_to_map(%NaiveDateTime{
         year: y,
         month: m,
         day: d,
         hour: h,
         minute: mi,
         second: s,
         microsecond: us,
         calendar: cal
       }) do
    base = %{
      year: y,
      month: m,
      day: d,
      hour: h,
      minute: mi,
      second: s,
      calendar: cal
    }

    case us do
      {_, 0} -> base
      other -> Map.put(base, :microsecond, other)
    end
  end

  defp try_locale_glue(input, locale, options, as) do
    glue = Keyword.get(options, :glue)
    candidates = split_candidates(glue, input, locale, options)

    finder =
      case as do
        :map -> &try_split_as_map/3
        :struct -> &try_split_as_struct/3
      end

    read =
      first_split_read(candidates, finder, options) || {:error, no_match_error(input, locale)}

    in_whole_pattern(read, glue)
  end

  # A half that is no format is reported with the pattern the caller gave
  # where the half is runs of it joined, which the caller never wrote.
  defp in_whole_pattern({:error, %{format: format} = exception} = error, {:runs, pattern, _, _})
       when is_binary(format) do
    if String.contains?(format, @run_boundary) do
      {:error, %{exception | format: pattern}}
    else
      error
    end
  end

  defp in_whole_pattern(read, _glue) do
    read
  end

  # The date text and the time text of each place the input may be split.
  #
  # A pattern of more than two runs splits it at the text between each run
  # and the next, and the pieces of a kind are joined with `@run_boundary`,
  # as the runs of the pattern are.
  defp split_candidates({:runs, _pattern, kinds, separators}, input, _locale, _options) do
    run_candidates(input, kinds, separators)
  end

  # The glue separator (e.g. `, ` in en) often appears inside the date half
  # too: `MMM d, y` puts a comma between day and year. Every split point of
  # every candidate separator is offered, and the first that yields a date
  # half and a time half that read is accepted.
  defp split_candidates(glue, input, locale, options) do
    cldr_calendar =
      options
      |> Keyword.get(:calendar, Calendar.ISO)
      |> Localize.Date.Parser.cldr_calendar_type()

    separators = split_separators(glue, locale, cldr_calendar)

    spaced =
      for {prefix, sep, suffix, order} <- separators,
          body <- strip_glue_affixes(input, prefix, suffix),
          {left, right} <- enumerate_splits(body, sep) do
        date_and_time(order, left, right)
      end

    spaced ++
      unspaced_word_candidates(input, separators) ++ unspaced_candidates(input, separators)
  end

  # Where a date and a time are joined by a word, the space either side of
  # the word may be left out beside a number, as it may within a date:
  # `fi` writes "7.12.2026 klo 14.30" and reads "7.12.2026klo14.30", `bs`
  # reads "7. 12. 2026. u14:30" and `mk`, whose join is ", во ", reads
  # "2026 г., во14:30". Beside a letter the space is what sets the word
  # apart, so `en`'s "at" is not found in "Saturday".
  defp unspaced_word_candidates(input, separators) do
    for {"", separator, "", order} <- separators,
        core = String.trim(separator),
        core != separator and String.match?(core, @holds_a_letter),
        {position, length} <- latest(separator_matches(input, core)),
        left = binary_part(input, 0, position),
        right = binary_part(input, position + length, byte_size(input) - position - length),
        set_apart?(
          left,
          String.first(core),
          @ends_set_apart,
          String.starts_with?(separator, core)
        ),
        set_apart?(
          right,
          String.last(core),
          @begins_set_apart,
          String.ends_with?(separator, core)
        ) do
      date_and_time(order, String.trim(left), String.trim(right))
    end
  end

  # The latest places a text may be cut with no space, the last first, and
  # no more of them than `@unspaced_cut_limit`.
  defp latest(places) do
    places
    |> Enum.reverse()
    |> Enum.take(@unspaced_cut_limit)
  end

  # Whether the text one side of a join sets it apart. Where the separator
  # has no space on that side, or has punctuation there, the join is
  # written against the text. Where it has a word there, the text has a
  # space or a digit beside the word.
  defp set_apart?(text, _edge, _beside, true) do
    text != ""
  end

  defp set_apart?(text, edge, beside, false) do
    if String.match?(edge, @punctuation) do
      text != ""
    else
      String.match?(text, beside)
    end
  end

  # Where a date and a time are joined by a space, the space may be left
  # out between a number and a word, which are two tokens without it, as it
  # may within a date (`Localize.Date.Parser`): `ja` writes "2026年12月7日
  # 14:30" and reads "2026年12月7日14:30". The text is cut wherever a
  # digit meets a letter, the latest place first, after every cut at a
  # separator the text holds.
  #
  # It is not cut before the `T` ISO 8601 joins a date to a time with: text
  # with one is ISO 8601's to read or to refuse, and "2026-W25T10:30:45",
  # a week with no day, is no date and time.
  defp unspaced_candidates(input, separators) do
    orders =
      for {"", separator, "", order} <- separators, String.trim(separator) == "", uniq: true do
        order
      end

    for order <- orders,
        [{position, 0}] <- latest(Regex.scan(@number_meets_word, input, return: :index)),
        right = binary_part(input, position, byte_size(input) - position),
        not String.match?(right, @iso_time_designator) do
      date_and_time(order, binary_part(input, 0, position), right)
    end
  end

  # Every way of cutting the input at one place for each separator, in
  # order, up to `@run_split_limit` of them, with the shortest time text
  # first: a time is the cheaper half to read and the one fewest cuts
  # satisfy. The cuts are made lazily, so text with a separator at every
  # other byte costs no more than the limit.
  defp run_candidates(input, kinds, separators) do
    input
    |> piece_lists(Enum.map(separators, &separator_forms/1))
    |> Enum.take(@run_split_limit)
    |> Enum.map(&date_and_time_texts(kinds, &1))
    |> Enum.sort_by(fn {_date_text, time_text} -> byte_size(time_text) end)
  end

  # The pieces of each way of cutting the text, trimmed. A cut that leaves
  # a piece with nothing in it is dropped where it is made, not once the
  # cuts after it are: text of spaces and digits has such a cut at every
  # other place, and each would be followed through every later cut.
  defp piece_lists(text, []) do
    case String.trim(text) do
      "" -> []
      piece -> [[piece]]
    end
  end

  defp piece_lists(text, [forms | rest]) do
    cuts =
      for separator <- forms,
          {left, right} <- cuts(text, separator),
          piece = String.trim(left),
          piece != "" do
        {piece, right}
      end

    Stream.flat_map(cuts, fn {piece, right} ->
      Stream.map(piece_lists(right, rest), &[piece | &1])
    end)
  end

  # A separator is read as the pattern writes it and without the spaces
  # around it. Runs with nothing between them ("MMddHHmmy") are cut between
  # any two characters.
  defp separator_forms("") do
    [""]
  end

  defp separator_forms(separator) do
    [separator, String.trim(separator)]
    |> Enum.uniq()
    |> Enum.reject(&(&1 == ""))
  end

  defp cuts(text, "") do
    text
    |> String.codepoints()
    |> Enum.scan(0, &(byte_size(&1) + &2))
    |> Enum.drop(-1)
    |> Enum.map(&cut_at(text, &1, 0))
  end

  defp cuts(text, separator) do
    for {position, length} <- :binary.matches(text, separator) do
      cut_at(text, position, length)
    end
  end

  defp cut_at(text, position, length) do
    left = binary_part(text, 0, position)
    right = binary_part(text, position + length, byte_size(text) - position - length)
    {left, right}
  end

  defp date_and_time_texts(kinds, pieces) do
    {date_pieces, time_pieces} =
      kinds
      |> Enum.zip(pieces)
      |> Enum.split_with(fn {kind, _piece} -> kind == :date end)

    {join_pieces(date_pieces), join_pieces(time_pieces)}
  end

  defp join_pieces(pieces) do
    Enum.map_join(pieces, @run_boundary, &elem(&1, 1))
  end

  # The first reading any of the splits gives, or `nil` where none reads. The
  # time halves already read are threaded through the splits rather than held
  # anywhere, so each distinct half is read once and the order the splits are
  # tried in — and so which split wins an ambiguous text — is untouched.
  defp first_split_read(candidates, finder, options) do
    candidates
    |> Enum.reduce_while({nil, %{}}, &read_split(&1, &2, finder, options))
    |> elem(0)
  end

  defp read_split(candidate, {_unread, times}, finder, options) do
    case finder.(candidate, options, times) do
      {nil, times} -> {:cont, {nil, times}}
      {read, times} -> {:halt, {read, times}}
    end
  end

  # The text is split where the locale's date-time patterns join a date to
  # a time, or, read with a pattern of a date and time, at the text that
  # pattern puts between its date fields and its time fields and nowhere
  # else: with surrounding spaces or without them, and at every place where
  # the two run together ("yyyyMMddHHmmss").
  defp split_separators(nil, locale, cldr_calendar) do
    glue_separators(locale, cldr_calendar)
  end

  defp split_separators({"", order}, _locale, _cldr_calendar) do
    [{"", "", "", order}]
  end

  defp split_separators({glue, order}, _locale, _cldr_calendar) do
    [glue, String.trim(glue)]
    |> Enum.uniq()
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&{"", &1, "", order})
  end

  # A glue pattern with the time first, as `vi`'s "{0} {1}", has its date
  # on the right of the split.
  defp date_and_time(:date_first, left, right) do
    {left, right}
  end

  defp date_and_time(:time_first, left, right) do
    {right, left}
  end

  # The input inside the literal text a glue pattern puts before its first
  # half and after its second, as `vi`'s "'lúc' {0} {1}" puts "lúc ", or
  # nothing when the input does not carry it.
  defp strip_glue_affixes(input, prefix, suffix) do
    {written_prefix, rest} = String.split_at(input, String.length(prefix))
    {body, written_suffix} = String.split_at(rest, String.length(rest) - String.length(suffix))

    if body != "" and same_text?(written_prefix, prefix) and same_text?(written_suffix, suffix) do
      [body]
    else
      []
    end
  end

  # A pattern's words are read in any case: `vi`'s "lúc" begins a sentence
  # as "Lúc".
  defp same_text?(text, text) do
    true
  end

  defp same_text?(written, text) do
    String.downcase(written) == String.downcase(text)
  end

  # Where a separator is in the input, its words in any case: `de`'s " um "
  # joins "5. JANUAR 2026 UM 18:30". The text is looked for as it is
  # written first, and a regex is compiled only where the input holds it in
  # another case.
  defp separator_matches(input, separator) do
    case :binary.matches(input, separator) do
      [] -> other_case_matches(input, separator)
      [_ | _] = matches -> matches
    end
  end

  defp other_case_matches(input, separator) do
    if String.match?(separator, @holds_a_letter) and
         String.contains?(String.downcase(input), String.downcase(separator)) do
      separator
      |> Regex.escape()
      |> Regex.compile!("iu")
      |> Regex.scan(input, return: :index)
      |> Enum.map(&hd/1)
    else
      []
    end
  end

  defp try_split_as_struct({date_text, time_text}, options, times) do
    # Check the time half first: it is cheaper to parse and far more
    # selective (a time needs an hour), so a failing time half
    # short-circuits the expensive date parse on every non-time split.
    {time_read, times} =
      time_read_once(time_text, times, fn ->
        Localize.Time.Parser.parse_with_zone(time_text, time_options(options))
      end)

    read =
      case joined_struct(time_read, date_text, options) do
        {:ok, _value} = ok -> ok
        unread -> half_error(unread)
      end

    {read, times}
  end

  defp joined_struct(time_read, date_text, options) do
    with {:ok, time, zone} <- time_read,
         {:ok, date} <- Localize.Date.parse(date_text, date_options(options)),
         {:ok, ndt} <- naive_datetime(date, time) do
      zoned(ndt, zone, options)
    end
  end

  defp zoned(ndt, nil, _options) do
    {:ok, ndt}
  end

  defp zoned(ndt, zone, options) do
    {:ok, resolve_zone(zone, ndt, options)}
  end

  # The date is in the calendar the input is read in and the time in
  # `Calendar.ISO`, while `NaiveDateTime.new/2` takes the two in one
  # calendar, so the fields are joined in the date's with
  # `NaiveDateTime.new/8`. A combination that calendar refuses is an error,
  # which the caller reads as text not read.
  defp naive_datetime(%Date{} = date, %Time{} = time) do
    NaiveDateTime.new(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
      time.second,
      time.microsecond,
      date.calendar
    )
  end

  # A fixed UTC offset — ISO 8601 (`+05:30`, `Z`) or the localized GMT
  # format in any locale's spelling (`GMT+10:30`, `UTC-5`, `غرينتش+03:00`)
  # — is arithmetic, so it resolves with no time zone database.
  #
  # A named zone (`EDT`, `Asia/Tokyo`, "heure : New York") resolves through
  # the time zone database the application configures, as
  # `Localize.DateTime.Timezone.resolve/3` describes. Where none is
  # configured the zone does not resolve, and the parse keeps the
  # `NaiveDateTime` rather than failing the whole input.
  defp resolve_zone(zone, naive_datetime, options) do
    case Localize.DateTime.Timezone.resolve(zone, naive_datetime, options) do
      {:ok, datetime} -> datetime
      {:error, _unresolved} -> naive_datetime
    end
  end

  @doc false
  # The zone fields a map-form parse carries for a captured zone, as the
  # struct form's `DateTime` has them. A fixed offset (`GMT+5`, `UTC-3:30`,
  # `Z`) is the same on every date, so it resolves whether or not the input
  # gave one. A named zone's offset depends on the date, so it resolves
  # only against `naive_datetime`, the full date and time the input gave;
  # without one, or where no time zone database resolves it, the map
  # carries the zone the name stands for.
  @spec zone_fields_for_map(String.t(), NaiveDateTime.t() | nil, Keyword.t()) :: map()
  def zone_fields_for_map(zone, naive_datetime, options) do
    case Localize.DateTime.Timezone.parse_zone(zone, options) do
      {:ok, {:offset, offset}} ->
        Localize.DateTime.Timezone.offset_zone_fields(offset)

      {:ok, {:zone, time_zone, _type}} ->
        named_zone_fields(zone, time_zone, naive_datetime, options)

      {:error, _not_a_zone} ->
        %{time_zone: zone}
    end
  end

  defp named_zone_fields(zone, time_zone, %NaiveDateTime{} = naive_datetime, options) do
    case Localize.DateTime.Timezone.resolve(zone, naive_datetime, options) do
      {:ok, datetime} -> datetime_zone_fields(datetime)
      {:error, _unresolved} -> %{time_zone: time_zone}
    end
  end

  defp named_zone_fields(_zone, time_zone, nil, _options) do
    %{time_zone: time_zone}
  end

  # The options each half of a date and time is read with: the half's
  # format, which `half_formats/2` has put under `:date_format` and
  # `:time_format`, as that parser's `:format`, or none.
  defp date_options(options) do
    half_options(options, :date_format)
  end

  defp time_options(options) do
    half_options(options, :time_format)
  end

  defp half_options(options, half) do
    format = Keyword.get(options, half)
    options = Keyword.drop(options, [:format, :date_format, :time_format, :glue])

    if is_nil(format) do
      options
    else
      Keyword.put(options, :format, format)
    end
  end

  defp half_error({:error, %error{}} = result) when error in @format_errors do
    result
  end

  defp half_error(_unread) do
    nil
  end

  defp try_split_as_map({date_text, time_text}, options, times) do
    date_opts = options |> date_options() |> Keyword.put(:as, :map)
    time_opts = options |> time_options() |> Keyword.put(:as, :map)

    # Time half first — cheaper and more selective — so a failing time
    # half short-circuits the expensive date parse (see try_split_as_struct).
    {time_read, times} =
      time_read_once(time_text, times, fn ->
        Localize.Time.Parser.parse_with_zone(time_text, time_opts)
      end)

    read =
      case joined_map(time_read, date_text, date_opts, options) do
        {:ok, _value} = ok -> ok
        unread -> half_error(unread)
      end

    {read, times}
  end

  # The date map carries `:calendar`; the time map carries the time fields
  # plus the zone fields if any. Merged — the date's `:calendar` wins, the
  # time map having no calendar key — and a named zone resolved against the
  # whole date where the input gave one.
  defp joined_map(time_read, date_text, date_opts, options) do
    with {:ok, %{} = time_map, zone} <- time_read,
         {:ok, %{} = date_map} <- Localize.Date.parse(date_text, date_opts) do
      {:ok, put_zone_fields(Map.merge(time_map, date_map), zone, options)}
    end
  end

  # The splits offered for one text share time halves: a date half with its
  # trailing separator and one without leave the same text behind, and since
  # the time half is read first, that reading ran once per split rather than
  # once per distinct half. Each is read once and carried through the splits
  # that follow, which leaves the order the splits are tried in — and so
  # which split wins an ambiguous text — exactly as it was.
  defp time_read_once(time_text, times, read) do
    case Map.fetch(times, time_text) do
      {:ok, already_read} ->
        {already_read, times}

      :error ->
        read = read.()
        {read, Map.put(times, time_text, read)}
    end
  end

  defp put_zone_fields(map, nil, _options) do
    map
  end

  defp put_zone_fields(map, zone, options) do
    Map.merge(map, zone_fields_for_map(zone, complete_naive_datetime(map), options))
  end

  # The full date and time a merged map gives, which a named zone's
  # offset needs; `nil` when the input left the date partial.
  defp complete_naive_datetime(
         %{year: year, month: month, day: day, hour: hour, calendar: calendar} = map
       ) do
    minute = Map.get(map, :minute, 0)
    second = Map.get(map, :second, 0)
    microsecond = Map.get(map, :microsecond, {0, 0})

    case NaiveDateTime.new(year, month, day, hour, minute, second, microsecond, calendar) do
      {:ok, naive_datetime} -> naive_datetime
      {:error, _reason} -> nil
    end
  end

  defp complete_naive_datetime(_partial_map) do
    nil
  end

  # All non-empty splits of `input` on `sep`, ordered to try
  # the latest-position split first (the "real" glue is usually
  # the last occurrence — date halves like `MMM d, y` consume
  # the earlier comma).
  defp enumerate_splits(input, sep) do
    case String.split(input, sep) do
      [_] ->
        for {position, length} <- latest(other_case_matches(input, sep)),
            left = String.trim(binary_part(input, 0, position)),
            right = binary_part(input, position + length, byte_size(input) - position - length),
            right = String.trim(right),
            left != "" and right != "",
            do: {left, right}

      parts ->
        n = length(parts) - 1
        # For n split points, try them right-to-left.
        for i <- n..1//-1 do
          left = parts |> Enum.take(i) |> Enum.join(sep)
          right = parts |> Enum.drop(i) |> Enum.join(sep)
          {String.trim(left), String.trim(right)}
        end
        |> Enum.reject(fn {l, r} -> l == "" or r == "" end)
    end
  end

  # ── ISO 8601 ─────────────────────────────────────────────────

  @doc false
  # The ISO 8601 reading `parse/2` tries first, for a caller that takes ISO
  # 8601 alone: MessageFormat 2's date/time literals. An offset is kept with
  # the wall time it was written with, as `parse/2` keeps it.
  @spec from_iso8601(String.t()) :: {:ok, DateTime.t() | NaiveDateTime.t()} | :error
  def from_iso8601(input) when is_binary(input) do
    if String.valid?(input) do
      iso_value(input)
    else
      :error
    end
  end

  defp iso_value(input) do
    case try_iso(input, Calendar.ISO) do
      {:ok, value, _unwritten} -> {:ok, value}
      :error -> :error
    end
  end

  # An ISO 8601 date and time, in `Calendar.ISO`, with the fields of the
  # time the text left out: the form Elixir reads, a date between hyphens
  # and a time between colons, and then every other form ISO 8601 writes
  # before and after a `T`.
  defp try_iso(input, calendar_module) do
    case complete_iso(input) do
      {:ok, value} -> {:ok, value, []}
      :error -> other_iso(input, calendar_module)
    end
  end

  defp complete_iso(input) do
    # Shape `YYYY-MM-DD<sep>HH:MM:SS[…]` where <sep> is `T`
    # (RFC 3339 / ISO 8601) or a space (Elixir stdlib also
    # accepts; widely used by Postgres, SQLite, logs, etc.).
    if iso_datetime_shape?(input) do
      elixir_iso(input)
    else
      :error
    end
  end

  defp elixir_iso(input) do
    case DateTime.from_iso8601(input) do
      {:ok, datetime, offset} -> {:ok, restore_offset(datetime, offset)}
      _ -> try_iso_naive(input)
    end
  end

  # ISO 8601 writes a date as a calendar date, a day of the year or a week
  # date, and a time with its seconds, or its minutes and seconds, left
  # out, either with its separators or without them: "2026-W25-2T10:30",
  # "2026-167T10:30:00", "20260616T103000". Elixir reads one of those forms,
  # so the date is read here, the time is filled out to that form, and
  # Elixir reads the two as it reads any other: what is no time there, an
  # hour of 24 or an offset of "-00:00", is none here.
  #
  # Only a `T` joins them, which RFC 3339 also writes `t`. A date and a time
  # after a space are the locale's to split, and the locale's patterns read
  # each half. The date and the time need not both have their separators,
  # though ISO 8601 says they must: "20260616T10:30:00" has one meaning.
  defp other_iso(input, calendar_module) do
    case Regex.run(~r/\A([0-9W-]+)[Tt](.+)\z/u, input, capture: :all_but_first) do
      [date_text, time_text] -> iso_halves(date_text, time_text, calendar_module)
      nil -> :error
    end
  end

  defp iso_halves(date_text, time_text, calendar_module) do
    case iso_date(date_text, calendar_module) do
      {:ok, date} -> iso_time_after(date, time_text)
      _no_iso_date -> :error
    end
  end

  defp iso_time_after(date, time_text) do
    case Localize.Time.Parser.extended_iso8601(time_text) do
      {:ok, time, unwritten} -> elixir_value(date, time, unwritten)
      :error -> :error
    end
  end

  defp elixir_value(date, time, unwritten) do
    case elixir_iso(Date.to_iso8601(date) <> "T" <> time) do
      {:ok, value} -> {:ok, value, unwritten}
      _not_iso_8601 -> :error
    end
  end

  # The date before the `T`. A week date is the week of the calendar asked
  # for, as it is alone and before a space: every calendar answers for its
  # own, so "2026-W25-2" is ISO 8601's week 25 for `Calendar.ISO` and a
  # calendar's own week 25 for a calendar built of weeks, and so is the basic
  # form of it, "2026W252" (`Localize.Date.Parser.week_date/2`). A week date
  # the calendar does not have is no date, and a week alone is none before a
  # time. Any other date is ISO 8601's, and either is carried as the
  # Gregorian day it is, for `iso_or_locale_datetime/5` to return in the
  # calendar asked for.
  defp iso_date(text, calendar_module) do
    case Localize.Date.Parser.week_date(text, calendar_module) do
      {:ok, date} -> Date.convert(date, Calendar.ISO)
      :none -> Localize.Date.Parser.from_iso8601(text)
      _no_such_day -> :error
    end
  end

  # `DateTime.from_iso8601/1` normalises the instant to UTC and hands back
  # the offset it removed. Shifting by that offset restores the wall time
  # the input actually carried, which is then attached to the offset
  # rather than discarded — the same representation the locale-formatted
  # path produces, so one function no longer returns two different structs
  # for the same instant written two ways.
  defp restore_offset(datetime, 0) do
    datetime
  end

  defp restore_offset(datetime, offset) do
    datetime
    |> DateTime.add(offset, :second)
    |> Localize.DateTime.Timezone.offset_datetime(offset)
  end

  # `Date.from_iso8601/1` and `NaiveDateTime.from_iso8601/1`
  # only accept the *extended* format with hyphens and colons.
  # Cheap shape check to avoid handing arbitrary input to the
  # stdlib parser.
  defp iso_datetime_shape?(input) do
    Regex.match?(~r/\A\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}/u, input)
  end

  defp try_iso_naive(input) do
    case NaiveDateTime.from_iso8601(input) do
      {:ok, ndt} -> {:ok, ndt}
      _ -> :error
    end
  end

  # ── Locale glue split ───────────────────────────────────────

  # A CLDR date-time glue pattern joins `{1}`, the date, and `{0}`, the
  # time, usually date first (`{1}, {0}`) but time first in some locales
  # (`vi`'s `{0} {1}`), and may put literal text around them (`vi`'s
  # `'lúc' {0} {1}`). Each glue pattern of the calendar the input is read
  # in, which the formatter joins with, and of the Gregorian calendar,
  # whose glue was the only one read before, gives a
  # `{prefix, separator, suffix, order}` entry; the caller backtracks
  # through every split point in the input to find one where both halves
  # parse.
  defp glue_separators(locale, cldr_calendar) do
    fallback = Enum.map(@fallback_glue_separators, &{"", &1, "", :date_first})

    [cldr_calendar, :gregorian]
    |> Enum.uniq()
    |> Enum.flat_map(&calendar_glue_separators(locale, &1))
    |> Enum.flat_map(&with_unspaced_punctuation/1)
    |> Kernel.++(fallback)
    |> Enum.uniq()
    |> Enum.sort_by(fn {_prefix, separator, _suffix, _order} -> -byte_size(separator) end)
  end

  # A separator that is punctuation and spaces is read without the spaces
  # too, as the punctuation of a date is (`Localize.Date.Parser`): `en`'s
  # ", " joins "Dec 7, 2026,2:30 PM". A separator of words keeps its spaces,
  # which set the words apart.
  defp with_unspaced_punctuation({prefix, separator, suffix, order} = glue) do
    unspaced = String.trim(separator)

    if unspaced != separator and String.match?(unspaced, @punctuation) do
      [glue, {prefix, unspaced, suffix, order}]
    else
      [glue]
    end
  end

  defp calendar_glue_separators(locale, cldr_calendar) do
    cldr =
      case Format.date_time_formats(locale, cldr_calendar) do
        {:ok, glue_map} ->
          @standard_formats
          |> Enum.map(&Map.get(glue_map, &1))
          |> Enum.flat_map(&extract_separator/1)

        _ ->
          []
      end

    # CLDR 42+ carries a second set of glue patterns (atTime) whose
    # separators differ from the standard set — fr's full/long glue
    # is `{1} 'à' {0}` there, for example.
    at_time =
      case Format.date_time_at_formats(locale, cldr_calendar) do
        {:ok, %{standard: at_map}} when is_map(at_map) ->
          @standard_formats
          |> Enum.map(&Map.get(at_map, &1))
          |> Enum.flat_map(&extract_separator/1)

        _ ->
          []
      end

    cldr ++ at_time
  end

  # A pattern's literal text before, between and after its two halves,
  # and which half comes first, as a list for `flat_map` ergonomics.
  defp extract_separator(pattern) when is_binary(pattern) do
    case Regex.run(~r/^(.*?)\{([01])\}(.*?)\{([01])\}(.*)$/su, pattern) do
      [_, prefix, first, sep, second, suffix] when sep != "" and first != second ->
        order =
          if first == "1" do
            :date_first
          else
            :time_first
          end

        [
          {unquote_cldr_literal(prefix), unquote_cldr_literal(sep), unquote_cldr_literal(suffix),
           order}
        ]

      _ ->
        []
    end
  end

  defp extract_separator(_) do
    []
  end

  # CLDR quotes literal pattern text in single quotes (fr's glue is
  # `{1} 'à' {0}`) and escapes a real apostrophe as `''`. Without
  # unquoting, the separator ` 'à' ` never matches user input.
  defp unquote_cldr_literal(text) do
    text
    |> String.replace("''", <<0>>)
    |> String.replace(~r/'([^']*)'/u, "\\1")
    |> String.replace(<<0>>, "'")
  end

  # ── Errors ───────────────────────────────────────────────────

  defp no_match_error(input, locale) do
    DateTimeParseError.exception(input: input, locale: locale)
  end
end
