defmodule Mix.Tasks.Localize.Inflection.Download do
  @moduledoc """
  Downloads the upstream unicode-org/inflection source data into
  `data/inflection/`.

  Large files (lexicons and inflection pattern XML) are stored in
  the upstream repository with git-lfs and are fetched through the
  GitHub media endpoint at a pinned commit.

  With no arguments it downloads every locale the inflection data
  supports — the complete set the generator, the conformance suites,
  and the CDN publish all expect.
  Pass locales explicitly only to scope a partial download while
  iterating.

      mix localize.inflection.download          # all supported locales
      mix localize.inflection.download en es fr # just these

  """

  use Mix.Task

  alias Localize.Inflection.{Locale, Provider}

  @shortdoc "Downloads upstream inflection source data"

  # The pinned unicode-org/inflection commit lives in
  # priv/localize/localize_inflection_sha and is read through
  # Localize.Inflection.Provider, so the pin has a single source of
  # truth. Bump it there when adopting new upstream data, then
  # regenerate with mix localize.inflection.generate.
  @media "https://media.githubusercontent.com/media/unicode-org/inflection"
  @raw "https://raw.githubusercontent.com/unicode-org/inflection"

  # Upstream commit af2510d7 (Inflection-204) lifted the whole
  # source tree out of the `inflection/` subdirectory, so these
  # paths are only valid for pins at or after that commit.
  @resources "resources/org/unicode/inflection"
  @test_resources "test/resources/inflection/dialog/inflection"
  @pronoun_test_resources "test/resources/inflection/dialog/pronoun"

  # Pronoun test suites exist for regional locales whose pronoun
  # tables resolve through the locale fallback chain.
  @pronoun_test_locales ~w(yue_CN zh_CN zh_HK zh_TW)
  @pronoun_extra_tables ~w(zh_Hant)

  @impl true
  def run(argv) do
    locales =
      if argv == [] do
        Locale.supported()
      else
        argv
      end

    downloads =
      [
        {:raw, "#{@resources}/features/grammar.xml", "features/grammar.xml"},
        {:raw, "#{@resources}/features/grammar.dtd", "features/grammar.dtd"}
      ] ++
        Enum.flat_map(locales, &locale_downloads/1) ++
        Enum.map(@pronoun_extra_tables, &pronoun_table_download/1) ++
        Enum.map(@pronoun_test_locales, &pronoun_test_download/1)

    Enum.each(downloads, fn {kind, remote, local} ->
      destination = Path.join("data/inflection", local)
      File.mkdir_p!(Path.dirname(destination))

      Mix.shell().info("Fetching #{local}")

      case fetch(kind, remote, destination) do
        :ok ->
          :ok

        :error when kind in [:optional, :optional_media] ->
          File.rm(destination)
          Mix.shell().info("  (not available upstream, skipped)")

        :error ->
          Mix.raise("Download failed: #{remote}")
      end
    end)

    Mix.shell().info("Done. Now run: mix localize.inflection.generate #{Enum.join(locales, " ")}")
  end

  # Large files are git-lfs objects served by the media endpoint;
  # smaller files live in the tree and are served by the raw
  # endpoint (which returns only the lfs pointer for lfs files).
  # Try media first, then raw, rejecting lfs pointer content.
  defp fetch(kind, remote, destination) do
    bases =
      if kind in [:media, :optional_media] do
        [@media, @raw]
      else
        [@raw, @media]
      end

    Enum.reduce_while(bases, :error, fn base, _acc ->
      url = "#{base}/#{Provider.upstream_sha()}/#{remote}"

      case downloaded(url, destination) do
        :ok -> {:halt, :ok}
        :error -> {:cont, :error}
      end
    end)
  end

  # A base that does not serve the file, or that serves a Git LFS pointer in
  # place of it, is not the one holding the artifact.
  defp downloaded(url, destination) do
    case Mix.shell().cmd("curl -fsSL -o #{destination} #{url}", quiet: true) do
      0 -> real_artifact(destination)
      _status -> :error
    end
  end

  defp real_artifact(destination) do
    case File.open(destination, [:read, :binary]) do
      {:ok, file} -> read_head(file)
      {:error, _posix} -> :error
    end
  end

  defp read_head(file) do
    head = IO.binread(file, 40)

    case File.close(file) do
      :ok -> not_lfs_pointer(head)
      {:error, _posix} -> :error
    end
  end

  defp not_lfs_pointer(head) when is_binary(head) do
    if String.starts_with?(head, "version https://git-lfs") do
      :error
    else
      :ok
    end
  end

  defp not_lfs_pointer(_not_read) do
    :ok
  end

  defp locale_downloads(locale) do
    [
      {:optional_media, "#{@resources}/dictionary/dictionary_#{locale}.lst",
       "dictionary/dictionary_#{locale}.lst"},
      {:optional_media, "#{@resources}/dictionary/inflectional_#{locale}.xml",
       "dictionary/inflectional_#{locale}.xml"},
      {:optional, "#{@resources}/dictionary/supplemental_#{locale}.lst",
       "dictionary/supplemental_#{locale}.lst"},
      {:optional, "#{@resources}/contraction/contractionExpandingTable_#{locale}.csv",
       "contraction/contractionExpandingTable_#{locale}.csv"},
      {:optional, "#{@resources}/exemplar/suffix_#{locale}.csv", "exemplar/suffix_#{locale}.csv"},
      {:optional, "#{@test_resources}/#{locale}.xml", "test/inflection_#{locale}.xml"},
      pronoun_table_download(locale),
      pronoun_test_download(locale)
    ]
  end

  defp pronoun_table_download(locale) do
    {:optional, "#{@resources}/inflection/pronoun_#{locale}.csv", "pronoun/pronoun_#{locale}.csv"}
  end

  defp pronoun_test_download(locale) do
    {:optional, "#{@pronoun_test_resources}/#{locale}.xml", "test/pronoun_#{locale}.xml"}
  end
end
