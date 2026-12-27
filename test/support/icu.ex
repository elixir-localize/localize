defmodule Localize.Test.Icu do
  @moduledoc false

  # Asks ICU to format what Localize formats, for the conformance tests.
  #
  # `Localize.Nif` reaches the few ICU functions Localize can use, so the
  # rest are asked of a small C++ program, `test/support/icu/icu_format.cpp`,
  # built against the ICU the NIF is built against wherever the NIF is. The
  # answers are ICU's own at the time of the test and none are recorded here.
  #
  # Localize follows TR35, and a test gives each way ICU departs from it as a
  # reason that a difference has to show. A difference with no reason fails.

  @source "test/support/icu/icu_format.cpp"

  @program "icu_format"

  # Homebrew does not link ICU, so its package files are found as the NIF's
  # Makefile finds them.
  @package_directories [
    "/usr/local/opt/icu4c/lib/pkgconfig",
    "/opt/homebrew/opt/icu4c/lib/pkgconfig"
  ]

  @build """
  set -e
  c++ -std=c++17 -O1 -o "$2" "$1" $(pkg-config --cflags --libs icu-i18n icu-uc)
  """

  @type difference :: %{
          locale: Localize.LanguageTag.t(),
          label: term(),
          ours: {:ok, String.t()} | {:error, Exception.t()},
          icu: {:ok, String.t()} | {:error, String.t()}
        }

  @doc """
  Whether ICU can be asked, which is where the ICU NIF is loaded.

  """
  @spec available?() :: boolean()
  def available? do
    Localize.Nif.available?()
  end

  @doc """
  Builds the program that asks ICU. `test/test_helper.exs` does so before any
  test runs, since the tests that ask run at once.

  """
  @spec build() :: :ok
  def build do
    {output, status} =
      System.cmd("sh", ["-c", @build, "build", @source, program()],
        env: [{"PKG_CONFIG_PATH", package_path()}],
        stderr_to_stdout: true
      )

    if status == 0 do
      :ok
    else
      raise "#{@source} did not build:\n#{output}"
    end
  end

  @doc """
  ICU's answers to a list of requests, each a list of the fields
  `icu_format.cpp` describes.

  """
  @spec answers([[String.t()]]) :: [{:ok, String.t()} | {:error, String.t()}]
  def answers(requests) do
    # A unique integer is unique only in its own VM, and the partitions of a
    # test run share the build path.
    name = "icu-#{System.pid()}-#{System.unique_integer([:positive])}"
    questions = Path.join(Mix.Project.build_path(), name <> ".in")
    replies = Path.join(Mix.Project.build_path(), name <> ".out")

    File.write!(questions, Enum.map(requests, &[Enum.intersperse(&1, "\t"), "\n"]))
    {_output, 0} = System.cmd(program(), [questions, replies])

    answers =
      replies
      |> File.stream!()
      |> Enum.map(&answer/1)

    Enum.each([questions, replies], &File.rm!/1)
    answers
  end

  @doc """
  The strings Localize and ICU write differently.

  ### Arguments

  * `language_tags` is a list of validated `t:Localize.LanguageTag.t/0`.

  * `cases` is a function that takes a language tag and its BCP 47 string and
    returns a list of `{label, request, function}`: what the test calls the
    case, what ICU is asked, and a function that returns Localize's result.

  ### Returns

  * `{count, differences}` with the number of strings compared.

  """
  @spec compare([Localize.LanguageTag.t()], function()) :: {non_neg_integer(), [difference()]}
  def compare(language_tags, cases) do
    language_tags
    |> Task.async_stream(&compare_locale(&1, cases), timeout: :infinity, ordered: false)
    |> Enum.reduce({0, []}, fn {:ok, {count, differences}}, {total, all} ->
      {total + count, differences ++ all}
    end)
  end

  defp compare_locale(language_tag, cases) do
    cases = cases.(language_tag, Localize.LanguageTag.to_string(language_tag))
    answers = answers(Enum.map(cases, fn {_label, request, _function} -> request end))

    differences =
      for {{label, _request, function}, icu} <- Enum.zip(cases, answers),
          ours = function.(),
          ours != icu do
        %{locale: language_tag, label: label, ours: ours, icu: icu}
      end

    {length(cases), differences}
  end

  @doc """
  Fails, naming the first of the differences, where one has no reason.

  ### Arguments

  * `compared` is what `compare/2` returned.

  * `reasons` is a list of functions that take a difference whose two results
    are both strings, given as `:ours` and `:icu`, and return whether it shows
    the reason.

  """
  @spec assert_explained({non_neg_integer(), [difference()]}, [(map() -> boolean())]) :: :ok
  def assert_explained({0, _differences}, _reasons) do
    ExUnit.Assertions.flunk("no string was compared with ICU")
  end

  def assert_explained({count, differences}, reasons) do
    case Enum.reject(differences, &explained?(&1, reasons)) do
      [] ->
        :ok

      [_ | _] = unexplained ->
        ExUnit.Assertions.flunk(
          "#{length(unexplained)} of #{count} strings differ from ICU for no reason TR35 " <>
            "gives, such as\n" <>
            Enum.map_join(Enum.take(unexplained, 20), "\n", &described/1)
        )
    end
  end

  defp explained?(%{ours: {:ok, ours}, icu: {:ok, icu}} = difference, reasons) do
    difference = %{difference | ours: ours, icu: icu}
    Enum.any?(reasons, & &1.(difference))
  end

  defp explained?(_not_two_strings, _reasons) do
    false
  end

  defp described(%{locale: locale, label: label, ours: ours, icu: icu}) do
    "  #{locale.requested_locale_id} #{inspect(label)}: #{inspect(ours)}, ICU #{inspect(icu)}"
  end

  defp answer("=" <> text) do
    {:ok, String.trim_trailing(text, "\n")}
  end

  defp answer("!" <> error) do
    {:error, String.trim_trailing(error, "\n")}
  end

  defp program do
    Path.join(Mix.Project.build_path(), @program)
  end

  defp package_path do
    @package_directories
    |> Enum.filter(&File.dir?/1)
    |> Kernel.++(List.wrap(System.get_env("PKG_CONFIG_PATH")))
    |> Enum.join(":")
  end
end
