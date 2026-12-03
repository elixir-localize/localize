defmodule Localize.IntervalStringSkeletonTest do
  use ExUnit.Case, async: true

  # A skeleton given as text, `{:skeleton, "yMMMd"}`, formats an interval
  # exactly as the same skeleton given as an atom does, with no atom made
  # from the text. The atom path is the oracle: every skeleton CLDR keys an
  # interval item by, and others it has no item for, across locales,
  # calendars, and date, time and date-time intervals.

  @item_skeletons [
    :Bh,
    :Bhm,
    :GyM,
    :GyMEd,
    :GyMMM,
    :GyMMMEd,
    :GyMMMd,
    :GyMd,
    :Gy,
    :H,
    :Hm,
    :Hmv,
    :Hv,
    :M,
    :MEd,
    :MMM,
    :MMMEd,
    :MMMMd,
    :MMMd,
    :Md,
    :d,
    :h,
    :hm,
    :hmv,
    :hv,
    :y,
    :yM,
    :yMEd,
    :yMMM,
    :yMMMEd,
    :yMMMM,
    :yMMMd,
    :yMd
  ]

  # Skeletons no interval item is keyed by, matched to the closest.
  @matched_skeletons [
    :yMMMMEEEEd,
    :yMMMMd,
    :MMMMEd,
    :hms,
    :Hms,
    :jm,
    :yMMMdhm,
    :yMdHm,
    :yw,
    :yQQQ
  ]

  @locales [
    :en,
    :"en-GB",
    :de,
    :fr,
    :ja,
    :ar,
    :he,
    :"zh-Hant",
    :fa,
    :hi,
    "ja-u-ca-japanese",
    "he-u-ca-hebrew",
    "fa-u-ca-persian",
    "th-u-ca-buddhist",
    "ar-u-ca-islamic-umalqura"
  ]

  @intervals [
    {~D[2026-06-15], ~D[2026-06-20]},
    {~D[2026-06-15], ~D[2026-08-20]},
    {~D[2026-12-28], ~D[2027-01-03]},
    {~T[10:00:00], ~T[10:45:00]},
    {~T[10:00:00], ~T[14:30:00]},
    {~N[2026-06-15 10:00:00], ~N[2026-06-15 14:30:00]},
    {~N[2026-06-15 10:00:00], ~N[2026-06-17 14:30:00]}
  ]

  for locale <- @locales do
    test "every skeleton as text formats as its atom in #{locale}" do
      locale = unquote(locale)

      for skeleton <- @item_skeletons ++ @matched_skeletons, {from, to} <- @intervals do
        text = {:skeleton, Atom.to_string(skeleton)}

        expected = Localize.Interval.to_string(from, to, format: skeleton, locale: locale)
        actual = Localize.Interval.to_string(from, to, format: text, locale: locale)

        assert same_result?(actual, expected),
               "#{inspect(text)} in #{locale} for #{inspect(from)}..#{inspect(to)}: " <>
                 "#{inspect(actual)}, the atom gives #{inspect(expected)}"
      end
    end
  end

  test "a text skeleton for one half of a date-time interval formats as its atom" do
    from = ~N[2026-06-15 10:00:00]
    to = ~N[2026-06-15 14:30:00]

    for {date_format, time_format} <- [{:yMMMd, :hm}, {:yMd, :Hm}, {:MMMEd, :hmv}] do
      expected =
        Localize.Interval.to_string(from, to,
          date_format: date_format,
          time_format: time_format,
          locale: :en
        )

      actual =
        Localize.Interval.to_string(from, to,
          date_format: {:skeleton, Atom.to_string(date_format)},
          time_format: {:skeleton, Atom.to_string(time_format)},
          locale: :en
        )

      assert actual == expected
    end
  end

  test "parts from a text skeleton are the atom's parts" do
    assert Localize.Interval.to_parts(~D[2026-06-15], ~D[2026-08-20],
             format: {:skeleton, "yMMMEd"},
             locale: :en
           ) ==
             Localize.Interval.to_parts(~D[2026-06-15], ~D[2026-08-20],
               format: :yMMMEd,
               locale: :en
             )
  end

  # A time interval given a text skeleton raised FunctionClauseError before.
  test "a time interval's text skeleton formats" do
    assert {:ok, _formatted} =
             result =
             Localize.Interval.to_string(~T[10:00:00], ~T[14:30:00],
               format: {:skeleton, "hm"},
               locale: :en
             )

    assert result ==
             Localize.Interval.to_string(~T[10:00:00], ~T[14:30:00], format: :hm, locale: :en)
  end

  for bad <- ["yMMMd!", "", "y M", "{0}", String.duplicate("y", 200)] do
    test "the text skeleton #{inspect(String.slice(bad, 0, 12))} is an error" do
      assert {:error, %Localize.DateTimeFormatError{}} =
               Localize.Interval.to_string(~D[2026-06-15], ~D[2026-06-20],
                 format: {:skeleton, unquote(bad)},
                 locale: :en
               )
    end
  end

  test "an open interval takes a text skeleton as it takes the atom, and refuses a bad one" do
    for {from, to} <- [{~D[2026-06-15], nil}, {nil, ~D[2026-06-20]}] do
      assert Localize.Interval.to_string(from, to, format: {:skeleton, "yMMMd"}, locale: :en) ==
               Localize.Interval.to_string(from, to, format: :yMMMd, locale: :en)

      assert {:error, %Localize.DateTimeFormatError{}} =
               Localize.Interval.to_string(from, to,
                 time_format: {:skeleton, "yMMMd!"},
                 locale: :en
               )
    end
  end

  test "a malformed skeleton tuple is an error, not a raise" do
    for bad <- [{:skeleton, nil}, {:skeleton, 12}, {:skeleton, :yMd}] do
      assert {:error, _exception} =
               Localize.Interval.to_string(~T[10:00:00], ~T[14:30:00], format: bad, locale: :en)

      assert {:error, _exception} =
               Localize.Interval.to_string(~D[2026-06-15], ~D[2026-06-20],
                 format: bad,
                 locale: :en
               )
    end
  end

  # Two errors are the same when they are the same exception for the same
  # reason; the format they name is the text or the atom given.
  defp same_result?({:ok, _} = actual, expected) do
    actual == expected
  end

  defp same_result?({:error, %module{} = actual}, {:error, %module{} = expected}) do
    Map.get(actual, :reason) == Map.get(expected, :reason)
  end

  defp same_result?(_actual, _expected) do
    false
  end
end
