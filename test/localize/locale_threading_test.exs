defmodule Localize.LocaleThreadingTest do
  @moduledoc """
  A locale is validated once, at the public API, into a
  `%Localize.LanguageTag{}`, and the tag is the locale argument of every
  function below it. These tests trace the functions that read locale data
  and match formats while the public formatting functions run, given a
  locale as an atom, a string and a tag, and fail on any locale argument
  that is not a validated tag.

  `Localize.Credo.LocaleIdPassedOn` reports a matched locale id passed on
  in the source; this is the same rule observed at runtime, which also
  sees a caller's atom or string left in the options.

  """

  # Tracing patterns are global, so no other test may trace these
  # functions at the same time.
  use ExUnit.Case, async: false

  # Each traced function with the position of its locale argument.
  @traced [
    {Localize.Locale, :get, 3, 1},
    {Localize.DateTime.Format.Match, :best_match, 3, 2},
    {Localize.DateTime.Format.Match, :best_interval_match, 3, 2},
    {Localize.DateTime.Format.Match, :subset_match, 3, 2},
    {Localize.DateTime.Formatter, :format, 4, 3},
    {Localize.DateTime.Formatter, :format_to_parts, 4, 3}
  ]

  @locales [:ja, "de-CH", "en-u-hc-h23-nu-arab"]

  defp untagged_locales(fun) do
    tracer = spawn_link(fn -> collect([]) end)
    trace_patterns(true)
    on_exit(fn -> trace_patterns(false) end)

    :erlang.trace(self(), true, [:call, {:tracer, tracer}])
    fun.()
    :erlang.trace(self(), false, [:call])

    # Every call traced so far is with the tracer before it is asked for them.
    delivered = :erlang.trace_delivered(self())

    receive do
      {:trace_delivered, _pid, ^delivered} -> :ok
    end

    send(tracer, {:done, self()})

    receive do
      {:calls, calls} -> Enum.reject(calls, &tagged?/1)
    end
  end

  defp trace_patterns(match) do
    for {module, function, arity, _position} <- @traced do
      :erlang.trace_pattern({module, function, arity}, match, [:local])
    end
  end

  defp collect(calls) do
    receive do
      {:trace, _pid, :call, {module, function, arguments}} ->
        collect([{module, function, arguments} | calls])

      {:done, caller} ->
        send(caller, {:calls, calls})
    end
  end

  defp tagged?({_module, _function, arguments} = call) do
    match?(
      %Localize.LanguageTag{matched_locale_id: id} when not is_nil(id),
      Enum.at(arguments, locale_position(call) - 1)
    )
  end

  defp summary(calls) do
    calls
    |> Enum.map(fn {module, function, arguments} = call ->
      locale = Enum.at(arguments, locale_position(call) - 1)
      "#{inspect(module)}.#{function}/#{length(arguments)} given the locale #{inspect(locale)}"
    end)
    |> Enum.uniq()
  end

  defp locale_position({module, function, arguments}) do
    {_module, _function, _arity, position} =
      Enum.find(@traced, fn {m, f, a, _p} ->
        m == module and f == function and a == length(arguments)
      end)

    position
  end

  setup_all do
    for locale <- @locales do
      {:ok, _tag} = Localize.validate_locale(locale)
    end

    :ok
  end

  describe "dates, times and date-times" do
    for locale <- @locales do
      test "are formatted with the tag below the public API for #{inspect(locale)}" do
        locale = unquote(locale)

        calls =
          untagged_locales(fn ->
            for format <- [:short, :medium, :long, :full, :yMMMd, :yMMdd] do
              Localize.Date.to_string(~D[2025-06-02], locale: locale, format: format)
              Localize.Date.to_parts(~D[2025-06-02], locale: locale, format: format)
            end

            for format <- [:short, :medium, :hm, :jm] do
              Localize.Time.to_string(~T[14:30:00], locale: locale, format: format)
              Localize.Time.to_parts(~T[14:30:00], locale: locale, format: format)
            end

            for format <- [:short, :medium, :long, :yMMMdjm] do
              Localize.DateTime.to_string(~U[2025-06-02 14:30:00Z],
                locale: locale,
                format: format
              )

              Localize.DateTime.to_parts(~U[2025-06-02 14:30:00Z], locale: locale, format: format)
            end

            Localize.Date.to_string(%{year: 2025, month: 6}, locale: locale)
          end)

        assert summary(calls) == []
      end
    end
  end

  describe "intervals" do
    for locale <- @locales do
      test "are formatted with the tag below the public API for #{inspect(locale)}" do
        locale = unquote(locale)

        calls =
          untagged_locales(fn ->
            for format <- [nil, :short, :medium, :long, :yMMMd, :yMd] do
              options = if format, do: [locale: locale, format: format], else: [locale: locale]
              Localize.Interval.to_string(~D[2025-06-02], ~D[2025-06-09], options)
              Localize.Interval.to_string(~D[2025-06-02], ~D[2026-08-09], options)
              Localize.Interval.to_parts(~D[2025-06-02], ~D[2025-06-09], options)
            end

            for format <- [nil, :short, :medium] do
              options = if format, do: [locale: locale, format: format], else: [locale: locale]
              Localize.Interval.to_string(~T[10:00:00], ~T[14:30:00], options)

              Localize.Interval.to_string(
                ~U[2025-06-02 10:00:00Z],
                ~U[2025-06-02 14:30:00Z],
                options
              )

              Localize.Interval.to_string(
                ~U[2025-06-02 10:00:00Z],
                ~U[2025-06-05 14:30:00Z],
                options
              )
            end

            Localize.Interval.to_string(%{year: 2025, month: 6}, %{year: 2025, month: 8},
              locale: locale
            )

            Localize.Interval.to_string(~D[2025-06-02], nil, locale: locale)
          end)

        assert summary(calls) == []
      end
    end
  end
end
