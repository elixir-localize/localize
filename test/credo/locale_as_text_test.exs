Code.require_file("../../credo/checks/locale_as_text.ex", __DIR__)

defmodule Localize.Credo.LocaleAsTextTest do
  use Credo.Test.Case

  alias Localize.Credo.LocaleAsText

  setup_all do
    {:ok, _applications} = Application.ensure_all_started(:credo)
    :ok
  end

  defp issues(body) do
    "defmodule Sample do\n#{body}\nend\n"
    |> to_source_file()
    |> run_check(LocaleAsText)
  end

  describe "reports text operations on a locale" do
    test "casing, replacing and splitting" do
      assert_issue(issues("def a(locale), do: String.downcase(locale)"))
      assert_issue(issues(~S'def b(locale_id), do: String.replace(locale_id, "_", "-")'))
      assert_issue(issues(~S'def c(locale), do: locale |> to_string() |> String.split("-")'))
      assert_issue(issues(~S'def d(tag), do: String.starts_with?(tag.canonical_locale_id, "en")'))
    end

    test "a regular expression matched against a locale" do
      assert_issue(issues(~S'def a(locale), do: Regex.match?(~r/^en/, locale)'))
    end
  end

  describe "reports comparisons of locales as text" do
    test "with a string literal" do
      assert_issue(issues(~S'def a(locale), do: locale == "en"'))
      assert_issue(issues(~S'def b(locale), do: locale in ["en", "fr"]'))
    end

    test "with the root's name, anywhere" do
      assert_issue(issues(~S'def a(name), do: name != "und"'))
      assert_issue(issues(~S'def b(root) when root in [:und, "root"], do: true'))
    end

    test "a stringified locale" do
      assert_issue(issues(~S'def a(locale, other), do: Atom.to_string(locale) == other'))
    end

    test "a case on a stringified locale with string patterns" do
      assert_issue(
        issues(~S"""
        def a(locale) do
          case Atom.to_string(locale) do
            "tr" <> _rest -> :turkic
            _other -> :default
          end
        end
        """)
      )
    end

    test "a root prefix in a pattern" do
      assert_issue(issues(~S'def a(%{canonical_locale_id: "und-" <> _}), do: true'))
    end
  end

  describe "reports locales built or taken apart as text" do
    test "interpolation around a separator" do
      assert_issue(issues(~S'def a(language, territory), do: "#{language}-#{territory}"'))
    end

    test "concatenation around a separator" do
      assert_issue(issues(~S'def a(language, script), do: language <> "-" <> script'))
    end

    test "joining subtags" do
      assert_issue(issues(~S'def a(language, script), do: Enum.join([language, script], "-")'))
      assert_issue(issues(~S'def b(subtags), do: subtags |> Enum.map_join("_", &to_string/1)'))
    end

    test "the functions that turn one locale's text into another's" do
      assert_issue(issues(~S'def a(name), do: Localize.Locale.locale_id_from_posix(name)'))
    end
  end

  describe "reports data keyed by locale strings" do
    test "a map keyed by locale strings" do
      assert_issue(issues(~S'@factories %{"ru" => :ru, "uk" => :uk, "zh_HK" => :zh_hk}'))
    end

    test "a module attribute holding locale strings" do
      assert_issue(issues("@supported ~w(ar bg bn)"))
      assert_issue(issues(~S'@never_evict MapSet.new(["zh", "es", "en"])'))
    end

    test "a lookup or collection of stringified locales" do
      assert_issue(issues(~S'def a(map, locale), do: Map.get(map, Atom.to_string(locale))'))
      assert_issue(issues("def b, do: Enum.map(Localize.supported_locales(), &to_string/1)"))
      assert_issue(issues("def c(locales), do: Map.new(locales, &{Atom.to_string(&1), &1})"))
    end
  end

  describe "does not report" do
    test "comparing validated locale ids as atoms" do
      refute_issues(issues("def a(tag), do: tag.matched_locale_id == :und"))
      refute_issues(issues("def b(locale_id), do: locale_id in [:en, :fr]"))
      refute_issues(issues("@supported ~w(ar bg bn)a"))
    end

    test "text operations on values that are not locales" do
      refute_issues(issues(~S'def a(unit), do: String.replace(unit, "_", "-")'))

      refute_issues(
        issues(~S'def b(name), do: name |> String.downcase() |> String.replace("-", "_")')
      )
    end

    test "short lists and lists of other codes" do
      refute_issues(issues("@meridiems ~w(am pm)"))
      refute_issues(issues("@keys ~w(ca co nu)"))

      refute_issues(
        issues(~S'@fields %{"ca" => 1, "cf" => 2, "co" => 3, "hc" => 4, "nu" => 5, "ka" => 6}')
      )

      refute_issues(issues(~S'@territories %{"US" => 1, "GB" => 2, "FR" => 3}'))
    end

    test "documentation and type specs" do
      refute_issues(issues(~S'@doc "String.downcase(locale) == \"en\""'))
      refute_issues(issues("@spec locale_id_from_posix(String.t()) :: String.t()"))
    end

    test "a function's own head" do
      refute_issues(issues("def locale_id_from_posix(name), do: name"))
    end
  end
end
