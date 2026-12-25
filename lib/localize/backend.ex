defmodule Localize.Backend do
  @moduledoc false

  alias Localize.Number.Format.Options
  alias Localize.Number.Formatter

  # Resolves the `:backend` option to either `:nif` or `:elixir`.
  #
  # Rules:
  # * If `:backend` is `:nif` and the NIF is available, returns `:nif`.
  # * If `:backend` is `:nif` and the NIF is NOT available, returns `:elixir`.
  # * If `:backend` is `:elixir`, returns `:elixir`.
  # * If `:backend` is anything else or not set, returns `:elixir`.

  @spec resolve(Keyword.t()) :: :nif | :elixir
  def resolve(options) when is_list(options) do
    case Keyword.get(options, :backend) do
      :nif ->
        if nif_available?() do
          :nif
        else
          :elixir
        end

      _ ->
        :elixir
    end
  end

  @spec resolve(map()) :: :nif | :elixir
  def resolve(options) when is_map(options) do
    case Map.get(options, :backend) do
      :nif ->
        if nif_available?() do
          :nif
        else
          :elixir
        end

      _ ->
        :elixir
    end
  end

  # As `resolve/1`, but `:nif` only where ICU is given every option of the
  # call: `given_to_icu?` answers that for an option other than the backend and
  # the locale. ICU would ignore an option it is not given, so the Elixir
  # formatter takes the call.
  @spec resolve(Keyword.t(), ({atom(), term()} -> boolean())) :: :nif | :elixir
  def resolve(options, given_to_icu?) when is_list(options) do
    backend = resolve(options)

    if backend == :nif and not Enum.all?(options, &icu_option?(&1, given_to_icu?)) do
      :elixir
    else
      backend
    end
  end

  defp icu_option?({option, _value}, _given_to_icu?) when option in [:backend, :locale] do
    true
  end

  defp icu_option?(option, given_to_icu?) do
    given_to_icu?.(option)
  end

  # The most fraction digits the locale's CLDR pattern for a plain number
  # writes. ICU writes up to six by default, whatever the pattern, so it is
  # given these. They are nil where the locale's number system has rules and no
  # pattern, as `zh-u-nu-hans` has: ICU does not apply the rules, so such a
  # locale is formatted in Elixir.
  @spec max_fraction_digits(Localize.LanguageTag.t()) ::
          {:ok, non_neg_integer() | nil} | {:error, Exception.t()}
  def max_fraction_digits(%Localize.LanguageTag{} = language_tag) do
    with {:ok, options} <- Options.validate_options(0, locale: language_tag) do
      pattern_fraction_digits(options.format)
    end
  end

  defp pattern_fraction_digits(pattern) when is_binary(pattern) do
    with {:ok, metadata} <- Formatter.Decimal.metadata(pattern) do
      {:ok, metadata.fractional_digits.max}
    end
  end

  defp pattern_fraction_digits(_rules) do
    {:ok, nil}
  end

  defp nif_available? do
    Localize.Nif.available?()
  end
end
