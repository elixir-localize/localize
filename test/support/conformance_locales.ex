defmodule Localize.Test.ConformanceLocales do
  @moduledoc false

  # The locales a conformance test covers, each as its validated tag: every
  # locale, or those ICU has data for where the test compares with ICU.
  #
  # By default these are the locales the suite installs, on every machine
  # (`Localize.Test.InstalledLocales` says why not all of them). With
  # `LOCALIZE_CONFORMANCE=all` they are all of them: run one conformance test
  # at a time so, with room for the data of every locale:
  #
  #     LOCALIZE_CONFORMANCE=all ELIXIR_ERL_OPTIONS="+MIscs 3072" \
  #       mix test --only conformance

  alias Localize.Test.InstalledLocales

  @unit_locales_file "icu_unit_locales.txt"

  @doc false
  @spec all() :: [Localize.LanguageTag.t(), ...]
  def all do
    if System.get_env("LOCALIZE_CONFORMANCE") == "all" do
      Enum.map(Localize.supported_locales(), &tag/1)
    else
      Enum.map(InstalledLocales.all(), &tag/1)
    end
  end

  @doc false
  @spec icu_unit_locales() :: [Localize.LanguageTag.t(), ...]
  def icu_unit_locales do
    @unit_locales_file
    |> ids()
    |> covered(System.get_env("LOCALIZE_CONFORMANCE"))
  end

  @doc false
  @spec icu_locales() :: [Localize.LanguageTag.t()]
  def icu_locales do
    language_tags = all()
    ids = Enum.map(language_tags, &Localize.LanguageTag.to_string/1)
    known = Localize.Test.Icu.answers(Enum.map(ids, &["known", &1]))

    for {language_tag, {:ok, "yes"}} <- Enum.zip(language_tags, known), do: language_tag
  end

  defp covered(ids, "all") do
    Enum.map(ids, &tag/1)
  end

  defp covered(ids, _installed) do
    installed = MapSet.new(InstalledLocales.all())

    ids
    |> Enum.map(&tag/1)
    |> Enum.filter(&MapSet.member?(installed, &1.matched_locale_id))
  end

  defp tag(id) do
    {:ok, language_tag} = Localize.validate_locale(id)
    language_tag
  end

  defp ids(file) do
    __DIR__
    |> Path.join("data/#{file}")
    |> File.stream!()
    |> Stream.map(&String.trim/1)
    |> Enum.reject(&String.starts_with?(&1, "#"))
  end
end
