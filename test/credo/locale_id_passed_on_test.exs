Code.require_file("../../credo/checks/locale_id_passed_on.ex", __DIR__)

defmodule Localize.Credo.LocaleIdPassedOnTest do
  use Credo.Test.Case

  alias Localize.Credo.LocaleIdPassedOn

  setup_all do
    {:ok, _applications} = Application.ensure_all_started(:credo)
    :ok
  end

  defp issues(body) do
    "defmodule Sample do\n#{body}\nend\n"
    |> to_source_file()
    |> run_check(LocaleIdPassedOn)
  end

  describe "reports a matched locale id passed on as a locale" do
    test "bound in the head" do
      assert_issue(
        issues("""
        def a(%Localize.LanguageTag{matched_locale_id: locale_id}) do
          Localize.Date.resolve_pattern(:yMd, locale_id)
        end
        """)
      )
    end

    test "bound in the body, and piped" do
      assert_issue(
        issues("""
        def a(locale) do
          with {:ok, %{matched_locale_id: locale_id}} <- Localize.validate_locale(locale) do
            locale_id |> lookup(:dates)
          end
        end
        """)
      )
    end

    test "read from the tag" do
      assert_issue(
        issues("def a(tag), do: Localize.Currency.currency_strings(tag.matched_locale_id)")
      )

      assert_issue(
        issues("""
        def a(tag) do
          locale_id = tag.matched_locale_id
          lookup(locale_id, [:dates])
        end
        """)
      )
    end
  end

  describe "reports a matched locale id carried in a tuple" do
    test "a lookup pair" do
      assert_issue(
        issues("""
        def a(%{matched_locale_id: locale_id}, calendar) do
          plan({locale_id, calendar})
        end
        """)
      )
    end

    test "a tuple of more than two" do
      assert_issue(
        issues("""
        def a(%{matched_locale_id: locale_id}, locale, calendar) do
          data = {locale, locale_id, calendar, %{}}
          plan(data)
        end
        """)
      )
    end
  end

  describe "leaves an id used as a key alone" do
    test "in a tuple, a map and a cache read" do
      refute_issues(
        issues("""
        def a(%Localize.LanguageTag{matched_locale_id: locale_id} = tag) do
          key = {:localize, :skeleton_match, locale_id}
          Localize.FormatCache.lookup(key)
          Map.get(%{}, locale_id)
          MapSet.member?(MapSet.new(), locale_id)
          :persistent_term.get({:locale, locale_id})
          lookup(tag, [:dates])
        end
        """)
      )
    end

    test "compared, guarded and returned" do
      refute_issues(
        issues("""
        def a(%{matched_locale_id: locale_id}) when not is_nil(locale_id) do
          if locale_id == :und do
            {:ok, locale_id}
          else
            {:error, locale_id}
          end
        end
        """)
      )
    end

    test "a variable of another name" do
      refute_issues(issues("def a(locale_id), do: lookup(locale_id, [:dates])"))
    end
  end
end
