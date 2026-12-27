defmodule Localize.DateTime.Format.Match do
  @moduledoc false

  # Implements best match for a requested skeleton to an available format ID.
  #
  # A "best match" from requested skeleton to format ID is found using
  # a closest distance match. Symbols representing the same type
  # (year, month, day, etc.) are compared and the candidate with
  # the smallest total distance is selected.
  #
  # # best_match/3
  #
  # Finds the best matching format ID for a requested skeleton.
  #
  # ### Arguments
  #
  # * `skeleton` is a string or atom composed of format fields.
  #
  # * `locale_id` is a locale identifier atom.
  #
  # * `calendar_type` is a CLDR calendar type atom. Default `:gregorian`.
  #
  # ### Returns
  #
  # * `{:ok, format_id}` or
  #
  # * `{:ok, {date_format_id, time_format_id}}` for combined skeletons.
  #
  # * `{:error, exception}`.

  alias Localize.DateTime.Format

  # `:short`/`:medium`/`:long`/`:full` name a standard format, which CLDR
  # keeps in its own table. Each is a sentinel: it is never a key of
  # `availableFormats` or of the interval table, so it is not a skeleton and
  # is refused by the matchers below rather than matched as though it were.
  @standard_formats [:short, :medium, :long, :full]

  @date_symbols ~w(G y Y u U r Q q M L W w d D F g E e c)
  # `j`, `J` and `C` are TR35's input-skeleton hour symbols and `A` is the
  # milliseconds in the day, so a split keeps them with the time.
  @time_symbols ~w(h H k K j J C m s S A v V z Z x X O a b B)

  # The longest skeleton a caller may give as a string. Every symbol at its
  # widest, six letters, fits in well under this; the bound keeps the work
  # of matching text from outside to a fixed size.
  @max_string_skeleton_bytes 64

  @hour ["k", "h", "K", "H"]
  @hour_12 ["h", "K"]
  @hour_24 ["H", "k"]
  @day_period ["a", "b", "B"]
  # Each list is one field to TR35, whichever symbol spells it: the format
  # and stand-alone forms of a month, a quarter and a weekday, and `e`, the
  # weekday that also has a numeric form. `en` answers `E` with "ccc", so a
  # request for `EEEE` has to find that `c`.
  @month ["L", "M"]
  @quarter ["Q", "q"]
  @day_of_week ["c", "E", "e"]
  @time_zone ["x", "X", "v", "V", "z", "Z", "O"]
  # The year symbols are one field too, though they count differently: `Y`
  # is the week-based year, `u` the extended year, `r` the related Gregorian
  # year and `U` the cyclic year name, numeric where a calendar has none.
  @year ["y", "Y", "u", "U", "r"]

  # Symbols with no numeric form (TR35): every width is text, so a
  # width difference is never a numeric-vs-alpha type mismatch. `U` is the
  # cyclic year's name at every width.
  @always_alpha ["E", "a", "b", "B", "G", "U", "x", "X", "v", "V", "z", "Z", "O"]

  # Symbols with no text form: a longer field is a wider number, so `yyyy`
  # is as numeric as `y`, and three letters of `D` or `S` are digits.
  @always_numeric ["y", "Y", "u", "r", "d", "D", "F", "g", "w", "W", "h", "H", "K", "k", "m", "s"] ++
                    ["S", "A"]

  # TR35 §Missing Skeleton Fields ranks fields in this order when two
  # formats with missing fields are otherwise equally close: year, month,
  # day, era, week, quarter and weekday, then hour, minute, second, period
  # and zone.
  @field_ranks %{
    "y" => 0,
    "Y" => 0,
    "u" => 0,
    "U" => 0,
    "r" => 0,
    "M" => 1,
    "L" => 1,
    "d" => 2,
    "D" => 2,
    "F" => 2,
    "g" => 2,
    "G" => 3,
    "w" => 4,
    "W" => 4,
    "Q" => 5,
    "q" => 5,
    "E" => 6,
    "e" => 6,
    "c" => 6,
    "h" => 7,
    "H" => 7,
    "K" => 7,
    "k" => 7,
    "m" => 8,
    "s" => 9,
    "S" => 9,
    "A" => 9,
    "a" => 10,
    "b" => 10,
    "B" => 10,
    "z" => 11,
    "Z" => 11,
    "O" => 11,
    "v" => 11,
    "V" => 11,
    "X" => 11,
    "x" => 11
  }
  @unranked_field 12

  @prefer_cycle_24 ["H", "k"]
  # @prefer_cycle_12 ["h", "K"]

  # Inlining the `Application.app_dir/2` call at each compile-time use
  # site avoids leaving a `@time_preferences_path` module attribute
  # that a future maintainer could accidentally reference at runtime —
  # which would crash on any host that differs from the build host.
  # Issue #28.
  #
  # The data is embedded at compile time, so an ETF regeneration must
  # trigger recompilation of this module.
  @external_resource Application.app_dir(
                       :localize,
                       "priv/localize/supplemental_data/time_preferences.etf"
                     )

  @time_preferences (
                      path =
                        Application.app_dir(
                          :localize,
                          "priv/localize/supplemental_data/time_preferences.etf"
                        )

                      if File.exists?(path) do
                        path
                        |> File.read!()
                        |> :erlang.binary_to_term()
                      else
                        %{:"001" => %{preferred: "H", allowed: ["H", "h"]}}
                      end
                    )

  @zone_symbols ["z", "Z", "v", "V", "O", "X", "x"]

  # The order CLDR writes a skeleton's fields in, as the ids of its
  # `availableFormats` and interval formats have them: `GyMMMEd`, `yw`,
  # `MMMMW`, `EBhm`, `Hmsv`.
  @skeleton_order ~w(G y Y u U r Q q M L l w W E e c D F g d a b B h H K k j J C m s S A z Z O v V X x)

  # The interval table is keyed by skeleton, with two siblings that are not
  # skeletons: the fallback pattern and the range separator patterns.
  @non_skeleton_interval_keys [:interval_format_fallback, :interval_format_ranges]

  # Numeric widths differ by digit count. Text widths do not run in letter
  # order: CLDR's reference pattern generator places narrow (five letters)
  # beside short (six), short beside abbreviated (three), and abbreviated
  # beside wide (four), so a narrow request prefers an abbreviated format to
  # a wide one. `ja` answers `EEEEEd` from `Ed`'s "d日(E)", not `EEEEd`'s
  # "d日EEEE".
  #
  # TR35: the length of a year is "the minimum number of digits to display
  # … However, "yy" requests just the two low-order digits of the year". A
  # year of two letters is another thing than the whole year at any width,
  # so the two are further apart than two widths of the whole year: `yyyy`
  # takes `en`'s `y` and not its `yy`, "’yy", whose apostrophe stands for
  # the digits left out and which CLDR's reference generator widens to
  # "’2024". The week-based year `Y` is cut to two digits the same way; the
  # extended and the related year are not.
  @two_digit_year_distance 4

  # A step between the widths of a name, `MMM` to `MMMM`, and the step between
  # a number and a name, as CLDR's reference generator weighs them against the
  # single letters of a number. TR35 calls the first a small distance and the
  # second a larger one. A name's width outweighs a number's, so `yMMMMd` is
  # nearer `yyyyMMMMd` than `yMMMd`: `eu`'s Buddhist and Japanese dates have
  # their era in the first of those and none in the second.
  @text_width_distance 16
  @number_to_text_distance 128

  # The widths of a number and a name, the first the candidate's and the
  # second the request's. TR35 says only that the two kinds are "a larger
  # distance from each other", which left `GyMMMd` and `GyMMMMd` equally far
  # from `GyMd` in a calendar with no numeric format for those fields, and
  # the wide month won on the order of the two ids. CLDR's reference pattern
  # generator, and ICU's, measure a name from the abbreviated width where a
  # number is asked for, and a number by its digits where a name is: `GyMd`
  # for a Chinese date in `en` is `GyMMMd`'s "MMM d, r", "Mo6 1, 2024", as
  # CLDR's own conformance data has it.
  @abbreviated 3

  # The fields spelled by more than one symbol: month, quarter and weekday.
  @related_symbol_fields @month ++ @quarter ++ @day_of_week

  # TR35's zone symbols stand in for one another, the ISO 8601 `X` and `x`
  # as well as the named forms: `jmX` matched to `hmv` renders `h:mm a X`.
  @substitutable_zone_fields ["v", "V", "O", "z", "Z", "X", "x"]

  @hms_fields ["H", "h", "K", "k", "m", "s", "S"]

  @spec best_match(atom() | String.t(), Localize.locale(), atom()) ::
          {:ok, atom()} | {:ok, {atom(), atom()}} | {:error, Exception.t()}
  def best_match(original_skeleton, locale_id, calendar_type \\ :gregorian)

  # Matching a standard format would spell its name out as fields — "medium"
  # as month, weekday, day — and rank candidates against that before failing.
  def best_match(format, locale_id, _calendar_type) when format in @standard_formats do
    {:error, Localize.DateTimeUnresolvedFormatError.exception(format: format, locale: locale_id)}
  end

  def best_match(original_skeleton, locale_id, calendar_type) do
    skeleton =
      original_skeleton
      |> Kernel.to_string()
      |> replace_time_symbols(locale_id)

    cached_match(:best_match, skeleton, locale_id, calendar_type, fn ->
      find_best_match(skeleton, original_skeleton, locale_id, calendar_type)
    end)
  end

  defp find_best_match(skeleton, original_skeleton, locale_id, calendar_type) do
    with {:ok, skeleton_tokens} <- tokenize_skeleton(skeleton) do
      skeleton_ordered = sort_tokens(skeleton_tokens)

      skeleton_keys =
        skeleton_ordered
        |> :proplists.get_keys()
        |> canonical_keys()

      candidates =
        locale_id
        |> available_candidates(calendar_type, skeleton_keys)
        |> Enum.map(&distance_from(&1, skeleton_ordered))
        |> Enum.sort_by(&rank/1)

      case candidates do
        [] ->
          try_date_and_time_skeletons(skeleton, original_skeleton, locale_id, calendar_type)

        [_closest | _rest] = candidates ->
          {:ok, closest_format(candidates, skeleton_ordered, locale_id, calendar_type)}
      end
    end
  end

  # Of formats equally close to a skeleton that names its month, one that
  # writes the name comes before one that writes a number, since TR35 never
  # makes a numeric field of a pattern a name. `pt-PT` has "EEEE, d/MM/y" for
  # `yMMMEEEEd` and "E, d 'de' MMMM 'de' y" for `yMMMMEd`, each one width from
  # `yMMMMEEEEd`, and only the second can be "5 de janeiro de 2026".
  defp closest_format([{first, distance} | rest], skeleton, locale_id, calendar_type) do
    as_close = Enum.take_while(rest, fn {_format_id, other} -> other == distance end)

    if match?([_ | _], as_close) and Enum.any?(skeleton, &named_month?/1) do
      ids = [first | Enum.map(as_close, &elem(&1, 0))]
      named_month_format(ids, locale_id, calendar_type) || first
    else
      first
    end
  end

  defp named_month?({symbol, count}) do
    symbol in @month and count > 2
  end

  defp named_month_format(format_ids, locale_id, calendar_type) do
    case Format.available_formats(locale_id, calendar_type) do
      {:ok, formats} ->
        Enum.find(format_ids, &writes_month_name?(Map.get(formats, &1)))

      {:error, _exception} ->
        nil
    end
  end

  defp writes_month_name?(pattern) when is_binary(pattern) do
    String.contains?(pattern, ["MMM", "LLL"])
  end

  defp writes_month_name?(%{} = variants) do
    Enum.any?(variants, fn {_variant, pattern} -> writes_month_name?(pattern) end)
  end

  defp writes_month_name?(_no_pattern) do
    false
  end

  # # best_interval_match/3
  #
  # TR35 §Interval Formats step 2: where no `intervalFormatItem` matches the
  # requested skeleton exactly, take the closest one in the fallback chain,
  # "adjusting the string value field's width". The candidate set is the
  # locale's interval table rather than `availableFormats`, but the distance
  # rules are TR35's same ones, and `candidates_with_the_same_tokens/2` holds
  # the match to a width adjustment — a format carrying different fields can
  # never win, so a genuine miss still falls through to the fallback pattern.
  #
  # ### Arguments
  #
  # * `original_skeleton` is the requested skeleton.
  #
  # * `locale_id` is a resolved locale identifier.
  #
  # * `calendar_type` is a CLDR calendar name. The default is `:gregorian`.
  #
  # ### Returns
  #
  # * `{:ok, format_id}` naming an entry in the locale's interval table.
  #
  # * `:error` when no entry carries the same fields.
  #
  @spec best_interval_match(atom() | String.t(), Localize.locale(), atom()) ::
          {:ok, atom()} | :error
  def best_interval_match(original_skeleton, locale_id, calendar_type \\ :gregorian)

  def best_interval_match(format, _locale_id, _calendar_type)
      when format in @standard_formats do
    :error
  end

  def best_interval_match(original_skeleton, locale_id, calendar_type) do
    skeleton =
      original_skeleton
      |> Kernel.to_string()
      |> replace_time_symbols(locale_id)

    cached_match(:best_interval_match, skeleton, locale_id, calendar_type, fn ->
      find_best_interval_match(skeleton, locale_id, calendar_type)
    end)
  end

  defp find_best_interval_match(skeleton, locale_id, calendar_type) do
    with {:ok, skeleton_tokens} <- tokenize_skeleton(skeleton) do
      closest_interval_format(skeleton_tokens, locale_id, calendar_type)
    end
  end

  defp closest_interval_format(skeleton_tokens, locale_id, calendar_type) do
    skeleton_ordered = sort_tokens(skeleton_tokens)

    skeleton_keys =
      skeleton_ordered
      |> :proplists.get_keys()
      |> canonical_keys()

    locale_id
    |> interval_candidates(calendar_type, skeleton_keys)
    |> Enum.map(&distance_from(&1, skeleton_ordered))
    |> Enum.sort_by(&rank/1)
    |> case do
      [] -> :error
      [{format_id, _distance} | _rest] -> {:ok, format_id}
    end
  end

  # # subset_match/3
  #
  # Finds the closest available format whose fields are a strict subset of
  # the requested skeleton's, for TR35's append-item path: where no format
  # carries every field asked for, the nearest smaller one is augmented with
  # the fields it lacks.
  #
  # ### Arguments
  #
  # * `original_skeleton` is the requested skeleton.
  #
  # * `locale_id` is a resolved locale identifier.
  #
  # * `calendar_type` is a CLDR calendar name. The default is `:gregorian`.
  #
  # ### Returns
  #
  # * `{:ok, format_id, missing_tokens}` where `missing_tokens` are the
  #   requested `{symbol, count}` tuples the matched format does not carry.
  #
  # * `:error` when no format is a subset of the request.
  #
  @spec subset_match(atom() | String.t(), atom(), atom()) ::
          {:ok, atom(), [{String.t(), pos_integer()}]} | :error
  def subset_match(original_skeleton, locale_id, calendar_type \\ :gregorian) do
    skeleton =
      original_skeleton
      |> Kernel.to_string()
      |> replace_time_symbols(locale_id)

    cached_match(:subset_match, skeleton, locale_id, calendar_type, fn ->
      find_subset_match(skeleton, locale_id, calendar_type)
    end)
  end

  defp find_subset_match(skeleton, locale_id, calendar_type) do
    with {:ok, skeleton_tokens} <- tokenize_skeleton(skeleton) do
      skeleton_ordered = sort_tokens(skeleton_tokens)
      skeleton_keys = skeleton_ordered |> :proplists.get_keys() |> canonical_keys()

      locale_id
      |> get_available_format_tokens(calendar_type)
      |> Enum.map(&subset_candidate(&1, skeleton_keys, skeleton_ordered))
      |> Enum.reject(&is_nil/1)
      |> Enum.sort_by(fn {format_id, missing, distance, rank} ->
        {length(missing), distance, rank, Atom.to_string(format_id)}
      end)
      |> best_subset(skeleton_ordered)
    end
  end

  defp subset_candidate({format_id, tokens}, skeleton_keys, skeleton_ordered) do
    keys = tokens |> :proplists.get_keys() |> canonical_keys()
    missing = skeleton_keys -- keys

    # A strict subset: every field the format carries is asked for, and at
    # least one asked-for field is absent. An empty format matches nothing.
    if keys != [] and keys -- skeleton_keys == [] and missing != [] do
      # Rank on the fields the two have in common, so `:yMMMdQ` prefers
      # `yMMMd` over `yMMMMd` rather than falling to an alphabetical
      # tiebreak between two equally-sized subsets.
      shared =
        Enum.filter(skeleton_ordered, fn {symbol, _count} -> canonical_key(symbol) in keys end)

      {_id, distance} = distance_from({format_id, tokens}, shared)
      {format_id, missing, distance, field_rank(tokens)}
    end
  end

  defp best_subset([], _skeleton_ordered) do
    :error
  end

  defp best_subset([{format_id, missing_keys, _distance, _rank} | _rest], skeleton_ordered) do
    missing_tokens =
      Enum.filter(skeleton_ordered, fn {symbol, _count} ->
        canonical_key(symbol) in missing_keys
      end)

    {:ok, format_id, missing_tokens}
  end

  # # adjust_field_lengths/3
  #
  # Adjusts field lengths in a format pattern to match the requested
  # skeleton's field lengths.
  #
  # ### Arguments
  #
  # * `format` is a format pattern string or map of variants.
  #
  # * `skeleton_tokens` is a list of `{symbol, count}` tuples.
  #
  # * `matched_id` is the `availableFormats` id the pattern came from, or
  #   `nil`. TR35 leaves a pattern field alone where the *id's* field length
  #   already matches the request, so that locale data can override a
  #   requested width: `ru` answers the skeleton `yMd` with `dd.MM.y`, and
  #   narrowing that to `d.M.y` would discard the locale's own choice.
  #
  # ### Returns
  #
  # * `{:ok, adjusted_format}`.
  #
  @spec adjust_field_lengths(
          String.t() | map(),
          [{String.t(), non_neg_integer()}],
          atom() | String.t() | nil
        ) :: {:ok, String.t() | map()}
  def adjust_field_lengths(format, skeleton_tokens, matched_id \\ nil)

  def adjust_field_lengths(format, skeleton_tokens, matched_id) when is_map(format) do
    revised =
      Enum.map(format, fn
        {style, pattern} when is_binary(pattern) ->
          {:ok, adjusted} = adjust_field_lengths(pattern, skeleton_tokens, matched_id)
          {style, adjusted}

        other ->
          other
      end)
      |> Map.new()

    {:ok, revised}
  end

  # The adjustment reads nothing but its arguments, and a formatter asks for
  # the same few patterns at the same widths call after call, so its result
  # is kept in `Localize.FormatCache`: a read costs a fraction of the 3 to
  # 5 µs that tokenising and adjusting the pattern does.
  def adjust_field_lengths(format, skeleton_tokens, matched_id) when is_binary(format) do
    key = {:localize, :adjusted_pattern, format, skeleton_tokens, matched_id}

    case Localize.FormatCache.lookup(key) do
      {:ok, adjusted} ->
        {:ok, adjusted}

      :miss ->
        adjusted = adjusted_pattern(format, skeleton_tokens, matched_id)
        Localize.FormatCache.store(key, adjusted)
        {:ok, adjusted}
    end
  end

  defp adjusted_pattern(format, skeleton_tokens, matched_id) do
    id_tokens = id_tokens(matched_id)

    format
    |> tokenize_format_string()
    |> Enum.reduce([], &adjust_field_length(&1, &2, skeleton_tokens, id_tokens))
    |> Enum.reverse()
    |> List.flatten()
    |> List.to_string()
    |> strip_day_periods_for_capital_j(skeleton_tokens)
  end

  # TR35's `J` asks for the locale's preferred hour "but, unlike 'j', it
  # requests no dayPeriod marker", so its pattern drops the day period and
  # the space that set it apart: "h:mm a" becomes "h:mm" and ja's "aK:mm"
  # becomes "K:mm". Quoted text is left alone.
  defp strip_day_periods_for_capital_j(pattern, skeleton_tokens) do
    if :proplists.is_defined("J", skeleton_tokens) do
      pattern
      |> String.split("'")
      |> Enum.with_index()
      |> Enum.map_join("'", fn
        {piece, index} when rem(index, 2) == 0 -> strip_day_period(piece)
        {piece, _index} -> piece
      end)
    else
      pattern
    end
  end

  defp strip_day_period(piece) do
    Regex.replace(~r/(\s*)[abB]+(\s*)/u, piece, fn _match, before, after_period ->
      if before != "" and after_period != "" do
        before
      else
        ""
      end
    end)
  end

  defp id_tokens(nil) do
    []
  end

  defp id_tokens(matched_id) do
    {:ok, tokens} = tokenize_skeleton(Kernel.to_string(matched_id))
    tokens
  end

  # TR35: "When the pattern field corresponds to an availableFormats skeleton
  # with a field length that matches the field length in the requested
  # skeleton, the pattern field length should not be adjusted. This permits
  # locale data to override a requested field length." `ru` answers the
  # skeleton `yMd` with `dd.MM.y`; narrowing that to `d.M.y` would discard
  # the locale's own choice. The rule is about width, so it does not apply to
  # the clauses that substitute one symbol for another.
  defp locale_states_width?(id_tokens, symbol, skeleton_tokens) do
    case :proplists.get_value(symbol, id_tokens, nil) do
      nil -> false
      id_count -> id_count == :proplists.get_value(symbol, skeleton_tokens, nil)
    end
  end

  # # split_fractional_seconds/1
  #
  # Splits the fractional-second field (S) out of a requested
  # skeleton, per TR35 skeleton matching: fractional seconds do not
  # participate in matching (no CLDR format contains them); they are
  # appended to the matched pattern's seconds field afterwards.
  #
  # Returns `{skeleton_without_s_field, fraction_digit_count}`. The
  # count is 0 — and the skeleton unchanged — when the skeleton has
  # no S field or no s field to attach the fraction to.
  @spec split_fractional_seconds(atom() | String.t()) ::
          {atom() | String.t(), non_neg_integer()}
  def split_fractional_seconds(skeleton) do
    skeleton_string = Kernel.to_string(skeleton)

    case fraction_run(skeleton_string) do
      {:ok, s_run} ->
        stripped = String.replace(skeleton_string, ~r/S+/, "")
        {interned_or_string(stripped), String.length(s_run)}

      :none ->
        {skeleton_or_string(skeleton), 0}
    end
  end

  # The fractional-second run of a skeleton that writes seconds. A skeleton
  # with no `S` has no fraction, and one with no `s` writes none either.
  defp fraction_run(skeleton_string) do
    case Regex.run(~r/S+/, skeleton_string) do
      [s_run] ->
        if String.contains?(skeleton_string, "s") do
          {:ok, s_run}
        else
          :none
        end

      _no_fraction ->
        :none
    end
  end

  # The skeleton comes from the caller and the stripped form is derived from
  # it, so neither is interned here. Every `availableFormats` key is an atom
  # created when the locale data loads, so a form that is not already an atom
  # cannot name a format; handing the matcher the string lets it take its
  # ordinary best-match path rather than growing the atom table.
  defp skeleton_or_string(skeleton) when is_atom(skeleton) do
    skeleton
  end

  defp skeleton_or_string(skeleton) when is_binary(skeleton) do
    interned_or_string(skeleton)
  end

  defp interned_or_string(string) do
    Localize.Utils.Helpers.existing_atom(string) || string
  end

  # # append_fractional_seconds/3
  #
  # Appends `count` fractional-second symbols (S) directly after the
  # last unquoted seconds field (s) of a format pattern. The format
  # compiler inserts the decimal-separator token between adjacent
  # `s` and `S` fields, so no literal separator is added here.
  #
  # A count of 0, a pattern without an unquoted seconds field, or a
  # non-binary pattern passes through unchanged.
  @spec append_fractional_seconds(term(), non_neg_integer(), Localize.locale()) :: term()
  def append_fractional_seconds(pattern, 0, _locale_id) do
    pattern
  end

  def append_fractional_seconds(pattern, count, _locale_id) when is_binary(pattern) do
    case last_unquoted_seconds_index(pattern) do
      nil ->
        pattern

      index ->
        {prefix, suffix} = String.split_at(pattern, index + 1)
        prefix <> String.duplicate("S", count) <> suffix
    end
  end

  def append_fractional_seconds(pattern, _count, _locale_id) do
    pattern
  end

  # Index (in graphemes) of the last "s" outside single-quoted
  # literal text. A doubled apostrophe toggles the quote state twice,
  # so it does not affect the outcome.
  defp last_unquoted_seconds_index(pattern) do
    pattern
    |> String.graphemes()
    |> Enum.with_index()
    |> Enum.reduce({false, nil}, fn
      {"'", _index}, {in_quote, last} -> {not in_quote, last}
      {"s", index}, {false, _last} -> {false, index}
      {_grapheme, _index}, state -> state
    end)
    |> elem(1)
  end

  # ── Token helpers ──────────────────────────────────────────

  @doc """
  Returns true when a skeleton names only time zone fields.

  Such a skeleton needs no field ordering — there is only one field — so it
  is its own pattern, and looking it up in `availableFormats` (which carries
  no zone-only entries) or running it through the matcher only fails.

  ### Arguments

  * `skeleton` is a skeleton atom or string.

  ### Returns

  * `true` or `false`.

  ### Examples

      iex> Localize.DateTime.Format.Match.zone_only_skeleton?(:vvvv)
      true

      iex> Localize.DateTime.Format.Match.zone_only_skeleton?(:yMMMd)
      false

  """
  @spec zone_only_skeleton?(String.t() | atom()) :: boolean()
  def zone_only_skeleton?(skeleton) do
    {:ok, tokens} = tokenize_skeleton(skeleton)

    tokens != [] and Enum.all?(tokens, fn {symbol, _count} -> symbol in @zone_symbols end)
  end

  @doc false
  # The skeleton a caller gives as text, `format: {:skeleton, "yMMMd"}`:
  # one or more date and time symbols and nothing else, within a fixed
  # length. A skeleton atom is the caller's own and is not checked this
  # way; text is, since it is how a skeleton from outside arrives (a
  # message's `{d, date, ::yMMMd}`), and it is matched as text, with no
  # atom made from it.
  @spec string_skeleton(term()) :: {:ok, String.t()} | {:error, Exception.t()}
  def string_skeleton(skeleton)
      when is_binary(skeleton) and byte_size(skeleton) in 1..@max_string_skeleton_bytes do
    if skeleton_symbols?(skeleton) do
      {:ok, skeleton}
    else
      {:error, invalid_string_skeleton(skeleton)}
    end
  end

  def string_skeleton(skeleton) do
    {:error, invalid_string_skeleton(skeleton)}
  end

  defp skeleton_symbols?(skeleton) do
    skeleton
    |> String.graphemes()
    |> Enum.all?(&(&1 in @date_symbols or &1 in @time_symbols))
  end

  defp invalid_string_skeleton(skeleton) do
    Localize.DateTimeFormatError.exception(format: {:skeleton, skeleton}, reason: :invalid_format)
  end

  @doc false
  @spec tokenize_skeleton(String.t() | atom()) :: {:ok, [{String.t(), pos_integer()}]}
  def tokenize_skeleton(skeleton) when is_atom(skeleton) do
    skeleton |> Atom.to_string() |> tokenize_skeleton()
  end

  # A skeleton is a run of ASCII letters, read byte by byte. Anything else
  # (a non-ASCII character, which may combine with the letter before it,
  # or a control character such as the CR of a CRLF) is read by grapheme,
  # so a run is always of one grapheme.
  def tokenize_skeleton(skeleton) when is_binary(skeleton) do
    case ascii_runs(skeleton, []) do
      :not_ascii -> {:ok, grapheme_runs(skeleton)}
      runs -> {:ok, runs}
    end
  end

  defp ascii_runs(<<>>, runs) do
    Enum.reverse(runs)
  end

  defp ascii_runs(<<char, rest::binary>>, runs) when char in 32..126 do
    ascii_run(rest, char, 1, runs)
  end

  defp ascii_runs(_skeleton, _runs) do
    :not_ascii
  end

  defp ascii_run(<<char, rest::binary>>, char, count, runs) do
    ascii_run(rest, char, count + 1, runs)
  end

  defp ascii_run(rest, char, count, runs) do
    ascii_runs(rest, [{<<char>>, count} | runs])
  end

  defp grapheme_runs(skeleton) do
    skeleton
    |> String.graphemes()
    |> Enum.chunk_by(& &1)
    |> Enum.map(fn chars -> {hd(chars), length(chars)} end)
  end

  @doc false
  # The fields a pattern writes, as a skeleton: each at the width the
  # pattern writes it, in the order CLDR writes a skeleton's. Quoted text is
  # no field, and is taken out by code point: `nnh`'s long date closes a
  # quote before a combining mark, which makes one grapheme of the two.
  #
  # The skeleton depends on nothing but the pattern, and reading it takes two
  # regexes and a sort, so it is kept in `Localize.FormatCache`.
  @spec pattern_skeleton(String.t()) :: String.t()
  def pattern_skeleton(pattern) when is_binary(pattern) do
    key = {:localize, :pattern_skeleton, pattern}

    case Localize.FormatCache.lookup(key) do
      {:ok, skeleton} ->
        skeleton

      :miss ->
        skeleton = read_pattern_skeleton(pattern)
        Localize.FormatCache.store(key, skeleton)
        skeleton
    end
  end

  defp read_pattern_skeleton(pattern) do
    pattern
    |> then(&Regex.replace(~r/'(?:[^']|'')*'/u, &1, ""))
    |> then(&Regex.scan(~r/([a-zA-Z])\1*/, &1))
    |> Enum.map(fn [field, _letter] -> field end)
    |> Enum.filter(&(String.first(&1) in @skeleton_order))
    |> Enum.sort_by(&skeleton_position/1)
    |> Enum.join()
  end

  defp skeleton_position(field) do
    Enum.find_index(@skeleton_order, &(&1 == String.first(field)))
  end

  # A pattern's fields are runs of one letter, but text in single quotes is
  # literal and passes through untouched: dsb's `jjm` pattern is
  # "'zeg'. H:mm", and reading its quoted `z` as a zone field deleted it.
  defp tokenize_format_string(string) do
    string
    |> String.graphemes()
    |> tokenize_format([])
  end

  defp tokenize_format([], tokens) do
    Enum.reverse(tokens)
  end

  defp tokenize_format(["'" | rest], tokens) do
    {quoted, rest} = take_quoted(rest, ["'"])
    tokenize_format(rest, [{:literal, quoted} | tokens])
  end

  defp tokenize_format([char | _rest] = graphemes, tokens) do
    {run, rest} = Enum.split_while(graphemes, &(&1 == char))
    tokenize_format(rest, [run | tokens])
  end

  # A doubled quote inside quoted text is an escaped quote. An unterminated
  # quote runs to the end of the pattern.
  defp take_quoted(["'", "'" | rest], taken) do
    take_quoted(rest, ["'", "'" | taken])
  end

  defp take_quoted(["'" | rest], taken) do
    {Enum.join(Enum.reverse(["'" | taken])), rest}
  end

  defp take_quoted([char | rest], taken) do
    take_quoted(rest, [char | taken])
  end

  defp take_quoted([], taken) do
    {Enum.join(Enum.reverse(taken)), []}
  end

  defp get_available_format_tokens(locale, calendar_type) do
    case Format.available_format_tokens(locale, calendar_type) do
      {:ok, tokens} when is_list(tokens) ->
        tokens

      _not_in_this_locale_data ->
        case Format.available_formats(locale, calendar_type) do
          {:ok, formats} -> tokenize_available_formats(formats)
          _no_formats -> []
        end
    end
  end

  # The formats of a table whose fields are the skeleton's, in canonical
  # form.
  defp available_candidates(locale, calendar_type, skeleton_keys) do
    locale
    |> get_available_format_tokens(calendar_type)
    |> Enum.filter(&candidates_with_the_same_tokens(&1, skeleton_keys))
  end

  defp interval_candidates(locale, calendar_type, skeleton_keys) do
    locale
    |> interval_format_tokens(calendar_type)
    |> Enum.filter(&candidates_with_the_same_tokens(&1, skeleton_keys))
  end

  defp interval_format_tokens(locale, calendar_type) do
    case Format.interval_format_tokens(locale, calendar_type) do
      {:ok, tokens} when is_list(tokens) ->
        tokens

      _not_in_this_locale_data ->
        case Format.interval_formats(locale, calendar_type) do
          {:ok, formats} -> tokenize_interval_formats(formats)
          _no_interval_formats -> []
        end
    end
  end

  @doc false
  # The keys of a locale's `availableFormats`, tokenized for matching.
  #
  # `Localize.Data.Locale` stores the result in the locale data beside the
  # table it derives from, so matching reads it rather than deriving it: the
  # tokens never change, and deriving them costs far more than the read.
  # The readers below fall back to these functions for locale data generated
  # before the tokens were stored.
  #
  # The tokens are a derived form of `tokenize_skeleton/1` and the field
  # ordering below, so a change to either means the locale data has to be
  # regenerated to match.
  @spec tokenize_available_formats(map()) :: [{atom(), term()}]
  def tokenize_available_formats(formats) when is_map(formats) do
    tokenize_format_keys(formats, [])
  end

  @doc false
  # The same for the interval table, whose two non-skeleton siblings — the
  # fallback pattern and the range separators — are not matched.
  @spec tokenize_interval_formats(map()) :: [{atom(), term()}]
  def tokenize_interval_formats(formats) when is_map(formats) do
    tokenize_format_keys(formats, @non_skeleton_interval_keys)
  end

  # Sorted by format id, so the table is the same list wherever it is built.
  # `best_match/3` ranks candidates with `Enum.sort_by/2`, which is stable, so
  # the order the candidates arrive in decides ties — leaving it to the order
  # `Map.keys/1` happens to return makes the winner of a tie depend on the VM,
  # and makes a table generated by the pipeline differ from one built here.
  defp tokenize_format_keys(formats, rejected_keys) do
    formats
    |> Map.keys()
    |> Enum.reject(&(&1 in rejected_keys))
    |> Enum.sort()
    |> Enum.map(fn format_id ->
      {:ok, tokens} = tokenize_skeleton(Atom.to_string(format_id))
      {format_id, match_tokens(tokens)}
    end)
  end

  def sort_tokens(tokens) do
    tokens
    |> match_tokens()
    |> Enum.sort(fn {symbol_a, _}, {symbol_b, _} ->
      canonical_key(symbol_a) < canonical_key(symbol_b)
    end)
  end

  # The tokens a skeleton or an `availableFormats` id is matched on. CLDR
  # writes a 12-hour format's id without its day period (`en`'s `h` is
  # "h a"), so an `h` or `K` with no day period carries an implied `a`, and a
  # request for `ha` finds "h a" where it found `Bh`'s "h B". An `H` or `k`
  # drops any day period a skeleton asks for: TR35 lets a 24-hour hour match
  # only a 24-hour format, and ICU's pattern generator renders `Ha` as "HH".
  # Applying this twice changes nothing.
  defp match_tokens(tokens) do
    cond do
      Enum.any?(tokens, fn {symbol, _count} -> symbol in @hour_24 end) ->
        Enum.reject(tokens, fn {symbol, _count} -> symbol in @day_period end)

      Enum.any?(tokens, fn {symbol, _count} -> symbol in @hour_12 end) and
          not Enum.any?(tokens, fn {symbol, _count} -> symbol in @day_period end) ->
        [{"a", 1} | tokens]

      true ->
        tokens
    end
  end

  # ── Candidate filtering ────────────────────────────────────

  defp candidates_with_the_same_tokens({_format_id, tokens}, skeleton_keys)
       when length(tokens) == length(skeleton_keys) do
    token_keys =
      tokens
      |> :proplists.get_keys()
      |> canonical_keys()

    token_keys == skeleton_keys
  end

  defp candidates_with_the_same_tokens(_format_tokens, _skeleton_keys) do
    false
  end

  # ── Distance calculation ────────────────────────────────────

  # UTS #35 skeleton distance: guard clauses per symbol-class and
  # numeric/alpha width-class combination. The candidate tokens are
  # in pattern-string order; the skeleton is canonically sorted, so
  # the candidate must be sorted the same way or the zip compares
  # unrelated fields.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  defp distance_from({token_id, tokens}, skeleton) do
    distance =
      Enum.zip_reduce(sort_tokens(tokens), skeleton, 0, fn
        # Same symbol: of one kind, or a number against a name
        {symbol, count_a}, {symbol, count_b}, distance ->
          if text_field?(symbol, count_a) == text_field?(symbol, count_b) do
            distance + width_distance(symbol, count_a, symbol, count_b)
          else
            distance + mixed_width_distance(symbol, count_a, count_b) + @number_to_text_distance
          end

        # a, b and B are one field to TR35, "a small distance from each
        # other", and `b` is nearer `a` than `B`: "if there is no skeleton
        # matching the specified day period field, then find a match in which
        # the b or B matches an explicit or implicit 'a' in the skeleton", and
        # its table has `bh` take "h b" where the data has `Bh` too. So `hb`
        # takes `h a` (rendered "h b") over `Bh`.
        {sym_a, count_a}, {sym_b, count_b}, distance
        when sym_a in @day_period and sym_b in @day_period ->
          pair = Enum.sort([sym_a, sym_b])

          distance + width_distance(sym_a, count_a, sym_b, count_b) +
            Map.fetch!(%{["a", "b"] => 10, ["B", "b"] => 15, ["B", "a"] => 20}, pair)

        # Different compatible symbols. TR35 lets an h or K skeleton field
        # match only a 12-hour field (h or K), and an H or k only a 24-hour
        # one, so an hour of the other cycle is not compatible.
        {sym_a, count_a}, {sym_b, count_b}, distance
        when (sym_a in @year and sym_b in @year) or
               (sym_a in @month and sym_b in @month) or
               (sym_a in @quarter and sym_b in @quarter) or
               (sym_a in @day_of_week and sym_b in @day_of_week) or
               (sym_a in @hour_12 and sym_b in @hour_12) or
               (sym_a in @hour_24 and sym_b in @hour_24) or
               (sym_a in @time_zone and sym_b in @time_zone) ->
          if text_field?(sym_a, count_a) == text_field?(sym_b, count_b) do
            distance + width_distance(sym_a, count_a, sym_b, count_b) + 10
          else
            distance + mixed_width_distance(sym_a, count_a, count_b) + 10 +
              @number_to_text_distance
          end

        _other_a, _other_b, distance ->
          distance + 30
      end)

    {token_id, distance}
  end

  # A field is text at three letters or more, at every width for the
  # symbols with no numeric form, and at none for those with no text form:
  # `E` is the abbreviated weekday at one to three letters, where `e` and
  # `c` are the weekday's number, and `yyyy` is a year of four digits.
  #
  # TR35 gives numeric and text fields "a larger distance from each other"
  # than widths of one kind, so a `y` request is nearer `yyyyMd` than `UMd`,
  # the cyclic year's name: `yMd` for a Chinese date in `en` is "M/d/r",
  # "5/2/2026", as ICU writes it, where it was "5/2/bing-wu".
  defp text_field?(symbol, _count) when symbol in @always_alpha do
    true
  end

  defp text_field?(symbol, _count) when symbol in @always_numeric do
    false
  end

  defp text_field?(_symbol, count) do
    count > 2
  end

  defp width_distance(sym_a, count_a, sym_b, count_b) do
    cond do
      text_field?(sym_a, count_a) and text_field?(sym_b, count_b) ->
        @text_width_distance * abs(text_width_rank(count_a) - text_width_rank(count_b))

      two_digit_year?(sym_a, count_a) != two_digit_year?(sym_b, count_b) ->
        abs(count_a - count_b) + @two_digit_year_distance

      true ->
        abs(count_a - count_b)
    end
  end

  defp two_digit_year?(symbol, 2) when symbol in ["y", "Y"] do
    true
  end

  defp two_digit_year?(_symbol, _count) do
    false
  end

  defp mixed_width_distance(candidate_symbol, candidate_count, requested_count) do
    if text_field?(candidate_symbol, candidate_count) do
      @text_width_distance * abs(text_width_rank(candidate_count) - text_width_rank(@abbreviated))
    else
      abs(candidate_count - requested_count)
    end
  end

  defp text_width_rank(count) when count <= 3 do
    3
  end

  defp text_width_rank(4) do
    4
  end

  defp text_width_rank(5) do
    1
  end

  defp text_width_rank(6) do
    2
  end

  defp text_width_rank(count) do
    count
  end

  # TR35 §Missing Skeleton Fields: formats that lack a requested field and
  # are otherwise equally close are ranked "by their matching fields in the
  # order listed in step 1", so `en`'s `EEEEMMMM` builds on its month format
  # and appends the weekday rather than building on `E` and appending the
  # month.
  defp field_rank(tokens) do
    tokens
    |> Enum.map(fn {symbol, _count} -> Map.get(@field_ranks, symbol, @unranked_field) end)
    |> Enum.sort()
  end

  # Two formats can sit at the same distance from a skeleton: `ja` answers
  # `yMMMMEEEEd` with `yMMMEEEEd` and `yMMMMEd` equally well, each one alpha
  # width away. Ordering by distance alone left the winner to the iteration
  # order of the available-formats map, and Erlang hashes atom keys by their
  # internal reference — so the order depended on when those atoms were
  # created in the VM, and the same skeleton could resolve to a different
  # pattern from one run to the next. The format id breaks the tie the same
  # way `subset_match/3` breaks its own.
  defp rank({format_id, distance}) do
    {distance, Atom.to_string(format_id)}
  end

  # ── Canonical key mapping ───────────────────────────────────

  defp canonical_keys(keys) do
    keys
    |> Enum.map(&canonical_key/1)
    |> Enum.sort()
  end

  defp canonical_key(key) do
    cond do
      key in @year -> "y"
      key in @month -> "M"
      key in @quarter -> "Q"
      key in @day_of_week -> "E"
      key in @day_period -> "a"
      key in @hour -> "H"
      key in @time_zone -> "v"
      true -> key
    end
  end

  # ── Match cache ─────────────────────────────────────────────

  # A match reads nothing but the locale's formats, so its result is kept in
  # `Localize.FormatCache`, keyed by the id of the locale data it read, the
  # calendar and the skeleton once `j`, `J` and `C` are replaced, which
  # carries the locale's hour preference. Matching ranks every format the
  # locale has (28 to 81 µs for `en`); a cached result is one read. An
  # error is not kept, since it names the skeleton as the caller wrote it,
  # nor is anything matched for a locale that is not a validated tag.
  defp cached_match(
         kind,
         skeleton,
         %Localize.LanguageTag{matched_locale_id: locale_id},
         calendar,
         match
       )
       when not is_nil(locale_id) do
    key = {:localize, :skeleton_match, kind, locale_id, calendar, skeleton}

    case Localize.FormatCache.lookup(key) do
      {:ok, result} -> result
      :miss -> kept_match(key, match.())
    end
  end

  defp cached_match(_kind, _skeleton, _locale, _calendar, match) do
    match.()
  end

  defp kept_match(_key, {:error, _reason} = error) do
    error
  end

  defp kept_match(key, result) do
    Localize.FormatCache.store(key, result)
    result
  end

  # ── Split date/time skeletons ───────────────────────────────

  defp try_date_and_time_skeletons(skeleton, original, locale_id, calendar_type) do
    case halves_of(skeleton, locale_id, calendar_type) do
      {:ok, formats} ->
        {:ok, formats}

      :none ->
        {:error,
         Localize.DateTimeUnresolvedFormatError.exception(
           format: original,
           locale: locale_id
         )}
    end
  end

  # The formats of a skeleton's date half and time half. A skeleton that does
  # not divide into halves, and a half the locale resolves no format for, both
  # mean the whole skeleton is unresolved — the caller names it in one error
  # rather than reporting a half of it.
  defp halves_of(skeleton, locale_id, calendar_type) do
    with {:ok, date_skeleton, time_skeleton} <- separated_halves(skeleton),
         {:ok, date_format} <- matched_format(date_skeleton, locale_id, calendar_type),
         {:ok, time_format} <- matched_format(time_skeleton, locale_id, calendar_type) do
      {:ok, {date_format, time_format}}
    end
  end

  # A skeleton with no time fields, or none that divide, has no two halves.
  defp separated_halves(skeleton) do
    case separate_date_and_time_fields(skeleton) do
      {date_skeleton, time_skeleton} -> {:ok, date_skeleton, time_skeleton}
      _undivided -> :none
    end
  end

  defp matched_format(skeleton, locale_id, calendar_type) do
    case best_match(skeleton, locale_id, calendar_type) do
      {:ok, format} -> {:ok, format}
      {:error, _unresolved} -> :none
    end
  end

  # # separate_date_and_time/1
  #
  # Splits a skeleton into its date and time halves, or returns `nil` when
  # it is wholly one or the other.
  #
  @spec separate_date_and_time(atom() | String.t()) :: {String.t(), String.t()} | nil
  def separate_date_and_time(skeleton) do
    skeleton
    |> Kernel.to_string()
    |> separate_date_and_time_fields()
  end

  @doc false
  # Whether a skeleton names only date fields, or only time fields: one with
  # no other half, which `separate_date_and_time/1` answers `nil` for.
  @spec only_fields?(atom() | String.t(), :date | :time) :: boolean()
  def only_fields?(skeleton, kind) do
    symbols =
      if kind == :date do
        @date_symbols
      else
        @time_symbols
      end

    letters = skeleton |> Kernel.to_string() |> String.graphemes()
    letters != [] and Enum.all?(letters, &(&1 in symbols))
  end

  # A character that is neither a date nor a time symbol makes the skeleton
  # unsplittable rather than being dropped, so `:bogus` does not resolve as
  # the date "gu" and the time "bs".
  defp separate_date_and_time_fields(skeleton) do
    {date_fields, time_fields, unknown} =
      skeleton
      |> String.graphemes()
      |> Enum.reduce({[], [], []}, fn char, {date_fields, time_fields, unknown} ->
        cond do
          char in @date_symbols -> {[char | date_fields], time_fields, unknown}
          char in @time_symbols -> {date_fields, [char | time_fields], unknown}
          true -> {date_fields, time_fields, [char | unknown]}
        end
      end)

    if date_fields != [] and time_fields != [] and unknown == [] do
      {date_fields |> Enum.reverse() |> List.to_string(),
       time_fields |> Enum.reverse() |> List.to_string()}
    else
      nil
    end
  end

  # ── Field length adjustment ─────────────────────────────────

  defp adjust_field_length({:literal, text}, acc, _skeleton_tokens, _id_tokens) do
    [text | acc]
  end

  defp adjust_field_length([char | _rest] = field, acc, skeleton_tokens, id_tokens)
       when char in @related_symbol_fields do
    # The requested token may be spelled with either form of the field —
    # `L` and `M` are both months, `E`, `e` and `c` all weekdays — so the
    # lookup canonicalises the skeleton's keys as well as the format's.
    # Without it a requested `LLLL` never found the `MMM` format's month, and
    # `en`'s `EEEE` never found the "ccc" of its `E` format. The pattern keeps
    # its own symbol: the locale chose the stand-alone or format form.
    canonical = canonical_key(char)

    requested =
      Enum.find(skeleton_tokens, fn {key, _count} -> canonical_key(key) == canonical end)

    stated = Enum.find(id_tokens, fn {key, _count} -> canonical_key(key) == canonical end)

    case requested do
      nil ->
        [field | acc]

      # TR35 rule 2: the format's own skeleton already asks for this width,
      # so the pattern's width is the locale's answer to it.
      {symbol, count} when stated != nil ->
        if same_width?(stated, {symbol, count}) do
          [field | acc]
        else
          [adjusted_field(field, symbol, count) | acc]
        end

      {symbol, count} ->
        [adjusted_field(field, symbol, count) | acc]
    end
  end

  # The zone the skeleton asks for replaces the pattern's, keeping the
  # pattern's width where the matched id already asks for the requested one
  # (TR35 rule 2): el's `Hmsv` is "HH:mm:ss (vvvv)", so `Hmsv` keeps its
  # long generic name. With no zone asked for, the pattern's zone stands.
  defp adjust_field_length([char | _rest] = field, acc, skeleton_tokens, id_tokens)
       when char in @substitutable_zone_fields do
    stated = Enum.find(id_tokens, fn {key, _count} -> key in @substitutable_zone_fields end)

    case find_substitutable_field(@substitutable_zone_fields, skeleton_tokens) do
      {"", 0} ->
        [field | acc]

      {symbol, count} ->
        width =
          if match?({_key, ^count}, stated) do
            length(field)
          else
            count
          end

        [List.duplicate(symbol, width) | acc]
    end
  end

  # TR35 matches a, b and B as one field. A `b` or `B` in the skeleton asks
  # for that style of day period, so it replaces the pattern's: `hb` matched
  # to `h a` renders `h b`. An `a` beside an hour is optional — TR35 treats
  # `ha` as `h` — so the locale's own day period stands at the width asked
  # for, and zh-Hant's `ha` is its "Bh時". With none asked for, it stands at
  # the width a `j` or `C` asks for.
  defp adjust_field_length([char | _rest] = field, acc, skeleton_tokens, _id_tokens)
       when char in @day_period do
    case Enum.find(skeleton_tokens, fn {symbol, _count} -> symbol in @day_period end) do
      {"a", count} when count > 3 -> [List.duplicate(char, count) | acc]
      {"a", _abbreviated} -> [field | acc]
      {symbol, count} -> [List.duplicate(symbol, count) | acc]
      nil -> [input_hour_day_period(field, skeleton_tokens) | acc]
    end
  end

  defp adjust_field_length([char | _rest] = field, acc, _skeleton_tokens, _id_tokens)
       when char in @hms_fields do
    [field | acc]
  end

  # A year the pattern names is never made a number, and a year it numbers
  # is never made a name: TR35's adjustments "should never convert a numeric
  # element in the pattern to an alphabetic element, or the opposite". The
  # cyclic year's name, `U`, is the one year symbol that is text. So `de`'s
  # Chinese `yyyyMMMd`, "d. MMM U", is the pattern for `rMMMd` as it
  # stands, "2. M05 bing-wu", and the name beside a number in `en-CA`'s "E,
  # MMM d, r(U)" stays a name; and a pattern that numbers its year keeps the
  # number where `U` is asked for, as it does in a calendar without cyclic
  # years, whose `U` is its numeric year.
  #
  # Between two numbered years the one asked for is written, a variant of
  # the same field: a year asked for as `Y`, `u` or `r` counts differently
  # from the pattern's `y`, so the requested symbol replaces it, and `YMd`
  # matched to `yMd` renders "M/d/Y". A `y` request keeps the symbol the
  # locale wrote, as en's "'week' w 'of' Y" for `yw` does.
  defp adjust_field_length([char | _rest] = field, acc, skeleton_tokens, id_tokens)
       when char in @year do
    stated = Enum.find(id_tokens, fn {key, _count} -> key in @year end)

    case Enum.find(skeleton_tokens, fn {key, _count} -> key in @year end) do
      {symbol, _count} when symbol == "U" or char == "U" ->
        [field | acc]

      {symbol, count} ->
        output_symbol =
          if symbol == "y" do
            char
          else
            symbol
          end

        # TR35 rule 2, as for every other field.
        width =
          if match?({_key, ^count}, stated) do
            length(field)
          else
            count
          end

        [List.duplicate(output_symbol, width) | acc]

      nil ->
        [field | acc]
    end
  end

  defp adjust_field_length([char | _rest] = field, acc, skeleton_tokens, id_tokens) do
    field_length = length(field)

    requested_length =
      if locale_states_width?(id_tokens, char, skeleton_tokens) do
        field_length
      else
        :proplists.get_value(char, skeleton_tokens, field_length)
      end

    if field_length == requested_length do
      [field | acc]
    else
      [List.duplicate(char, requested_length) | acc]
    end
  end

  # TR35 rule 1: a width moves only within its class, never between numeric
  # and text. A text width carries the form it names, so a pattern's "ccc"
  # asked for as `EEEE` becomes "cccc", and asked for as `E` stays "ccc".
  defp adjusted_field([char | _rest] = field, symbol, count) do
    pattern_count = length(field)

    cond do
      text_field?(char, pattern_count) != text_field?(symbol, count) -> field
      effective_width(char, pattern_count) == effective_width(symbol, count) -> field
      true -> List.duplicate(char, effective_width(symbol, count))
    end
  end

  # TR35's input hour symbols carry a day-period width in their length: one
  # or two letters of `j` or `C` ask for the abbreviated day period, three
  # or four the wide one, five or six the narrow one. The width applies to
  # the day period the pattern already uses, whichever symbol that is, so
  # zh-Hant's `jjj` renders its "Bh時" as "BBBBh時".
  defp input_hour_day_period([char | _rest] = field, skeleton_tokens) do
    case Enum.find(skeleton_tokens, fn {symbol, _count} -> symbol in ["j", "C"] end) do
      {_symbol, count} when count >= 5 -> List.duplicate(char, 5)
      {_symbol, count} when count >= 3 -> List.duplicate(char, 4)
      _abbreviated_or_none -> field
    end
  end

  defp same_width?({symbol_a, count_a}, {symbol_b, count_b}) do
    effective_width(symbol_a, count_a) == effective_width(symbol_b, count_b)
  end

  # One to three letters of `E` are all the abbreviated weekday, the width
  # `ccc` and `eee` spell with three.
  defp effective_width(symbol, count) when symbol in @always_alpha do
    max(count, 3)
  end

  defp effective_width(_symbol, count) do
    count
  end

  defp find_substitutable_field(fields, skeleton) do
    Enum.reduce_while(fields, {"", 0}, fn field, acc ->
      if count = :proplists.get_value(field, skeleton, nil) do
        {:halt, {field, count}}
      else
        {:cont, acc}
      end
    end)
  end

  # ── Time symbol replacement ──────────────────────────────

  # Replaces the meta-symbols "j", "J", and "C" in skeletons
  # with the locale-preferred hour format symbol.
  #
  # "j" → preferred hour symbol (h, H, K, or k)
  # "J" → preferred hour symbol without day period (no AM/PM)
  # "C" → first allowed hour symbol

  defp replace_time_symbols(skeleton, locale_id) do
    if String.contains?(skeleton, ["j", "J", "C"]) do
      prefs = time_preferences_for(locale_id)
      preferred = prefs.preferred
      do_replace_time_symbols(skeleton, preferred, allowed_hour(prefs, skeleton))
    else
      skeleton
    end
  end

  # `C` takes the first allowed hour format with its day period ("hB"),
  # unless the skeleton asks for a day period itself, which TR35 does not
  # speak of: the skeleton's own day period is the one written (user,
  # 2026-10-06, `plans/tr35-audit.md`), so zh-Hant's `Ca` is "ah時" and not
  # a pattern of two day periods.
  defp allowed_hour(prefs, skeleton) do
    allowed = hd(prefs.allowed)

    if String.contains?(skeleton, @day_period) do
      String.replace(allowed, @day_period, "")
    else
      allowed
    end
  end

  @doc false
  # Applies the same hour-symbol substitution as the `j`/`J`/`C`
  # meta-symbol resolution, but driven by an externally-supplied
  # preferred hour symbol (one of `"h"`, `"H"`, `"K"`, `"k"`) and only
  # to the meta-symbols in `symbols`. Used by `Localize.Time` to honour
  # a locale's `-u-hc-` Unicode-extension override on user-supplied
  # skeleton atoms; a meta-symbol it leaves is resolved from the
  # locale's own hour data when the skeleton is matched.
  def apply_hc_substitution(skeleton, preferred, symbols)
      when is_binary(skeleton) and is_binary(preferred) and is_list(symbols) do
    kept = ["j", "J", "C"] -- symbols

    skeleton
    |> String.graphemes()
    |> Enum.chunk_by(&(&1 in kept))
    |> Enum.map_join(fn [first | _rest] = chunk ->
      piece = Enum.join(chunk)

      if first in kept do
        piece
      else
        do_replace_time_symbols(piece, preferred, preferred)
      end
    end)
  end

  defp do_replace_time_symbols("", _preferred, _allowed) do
    ""
  end

  defp do_replace_time_symbols(<<"j", rest::binary>>, preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"J", rest::binary>>, preferred, allowed) do
    clean = String.replace(preferred, ~r/[abB]/, "")
    clean <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"C", rest::binary>>, preferred, allowed) do
    allowed <> do_replace_time_symbols(rest, preferred, allowed)
  end

  # Remove day period symbols (a, b, B) when using 24-hour cycle
  defp do_replace_time_symbols(<<code::binary-1, rest::binary>>, preferred, allowed)
       when code in @day_period and preferred in @prefer_cycle_24 do
    do_replace_time_symbols(rest, preferred, allowed)
  end

  # Replace 12-hour with 24-hour when locale prefers 24-hour
  defp do_replace_time_symbols(<<"h", rest::binary>>, "H" = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"K", rest::binary>>, "H" = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"h", rest::binary>>, "k" = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"K", rest::binary>>, "k" = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  # Replace 24-hour with 12-hour when locale prefers 12-hour
  defp do_replace_time_symbols(<<"H", rest::binary>>, <<"h", _::binary>> = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"k", rest::binary>>, <<"h", _::binary>> = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"H", rest::binary>>, <<"K", _::binary>> = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  defp do_replace_time_symbols(<<"k", rest::binary>>, <<"K", _::binary>> = preferred, allowed) do
    preferred <> do_replace_time_symbols(rest, preferred, allowed)
  end

  # Pass through all other characters
  defp do_replace_time_symbols(<<char::binary-1, rest::binary>>, preferred, allowed) do
    char <> do_replace_time_symbols(rest, preferred, allowed)
  end

  @doc false
  # The hour-cycle preferences of a locale, from TR35 §Time Data. CLDR keys
  # them by region, with a few language-region entries that take precedence
  # over their region: `fr-CA` prefers H where `CA` prefers h, and `hi-IN`
  # allows hB where `IN` does not. So a locale is looked up by its language
  # and territory, then by its territory, then as the world, `001`, all three
  # read from a validated tag. A value that is no locale takes the world's
  # preferences, which is all TR35 has for it.
  #
  # The data keys a language-region entry by the `{language, territory}`
  # tuple, so the lookup uses the tag's parts as they are: no locale
  # identifier is built from them and the VM is never asked for an atom.
  # The input is validated, never atomised; atomising it first made the
  # answer depend on which locale atoms the VM had already seen, and
  # `"en-US"` was 24-hour until something named `:"en-US"` (#70).
  def time_preferences_for(%Localize.LanguageTag{} = language_tag) do
    lookup_time_preferences(language_tag.language, language_tag.territory)
  end

  def time_preferences_for(locale)
      when is_binary(locale) or (is_atom(locale) and not is_nil(locale)) do
    case Localize.validate_locale(locale) do
      {:ok, language_tag} -> time_preferences_for(language_tag)
      {:error, _reason} -> world_time_preferences()
    end
  end

  def time_preferences_for(_no_locale) do
    world_time_preferences()
  end

  defp lookup_time_preferences(_language, nil) do
    world_time_preferences()
  end

  defp lookup_time_preferences(language, territory) do
    Map.get(@time_preferences, {language, territory}) ||
      Map.get(@time_preferences, territory) ||
      world_time_preferences()
  end

  defp world_time_preferences do
    Map.fetch!(@time_preferences, :"001")
  end
end
