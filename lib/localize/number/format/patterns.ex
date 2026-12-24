defmodule Localize.Number.Format.Patterns do
  @moduledoc false

  # The metadata of every standard number format pattern in the locale
  # data, compiled when Localize is compiled.
  #
  # The standard formats of all of CLDR's locales hold a few dozen distinct
  # patterns, which the data pipeline lists in `number_patterns.etf`
  # (`Localize.Data.generate_number_patterns/1`). Compiling a pattern costs
  # about 10 µs and reading it from `Localize.FormatCache` copies it out of
  # ETS; reading it here copies nothing, since a module's literals are
  # shared. The metadata is compiled by `Localize.Number.Format.Compiler`
  # itself, so it cannot drift from what that module makes: a change to
  # the compiler recompiles this module. A pattern a caller writes, or a
  # compact pattern, is not here and is compiled and cached as before.

  alias Localize.Number.Format.Compiler

  @external_resource Application.app_dir(
                       :localize,
                       "priv/localize/supplemental_data/number_patterns.etf"
                     )

  @metadata (
              path =
                Application.app_dir(
                  :localize,
                  "priv/localize/supplemental_data/number_patterns.etf"
                )

              patterns =
                if File.exists?(path) do
                  path
                  |> File.read!()
                  |> :erlang.binary_to_term()
                else
                  []
                end

              Map.new(patterns, fn pattern ->
                {:ok, metadata} = Compiler.format_to_metadata(pattern)
                {pattern, metadata}
              end)
            )

  @doc false
  # The compiled metadata of a standard number format pattern, or `:error`
  # for a pattern the locale data does not hold.
  @spec metadata(String.t()) :: {:ok, map()} | :error
  def metadata(pattern) do
    Map.fetch(@metadata, pattern)
  end

  @doc false
  # The patterns compiled here.
  @spec patterns() :: [String.t()]
  def patterns do
    Map.keys(@metadata)
  end
end
