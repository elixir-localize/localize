Code.require_file("../../credo/checks/struct_literal.ex", __DIR__)

defmodule Localize.Credo.StructLiteralTest do
  use Credo.Test.Case

  alias Localize.Credo.StructLiteral

  setup_all do
    {:ok, _applications} = Application.ensure_all_started(:credo)
    :ok
  end

  defp issues(body) do
    "defmodule Sample do\n#{body}\nend\n"
    |> to_source_file()
    |> run_check(StructLiteral)
  end

  describe "reports a struct literal in an expression" do
    test "another module's struct" do
      assert_issue(issues("def a(t), do: add(%LanguageTag{language: :und, territory: t})"))
      assert_issue(issues("def b, do: %Localize.LanguageTag{}"))
    end

    test "its own module's struct, in a constructor" do
      assert_issue(issues("def new(name), do: %__MODULE__{name: name}"))
      assert_issue(issues("def exception(b), do: %__MODULE__{locale: b[:locale]}"))
    end

    test "the update form" do
      assert_issue(issues("def a(tag), do: %LanguageTag{tag | language: :en}"))
    end

    test "the right of a match, a module attribute and a raise" do
      assert_issue(issues("def a, do: tag = %LanguageTag{language: :fr}"))
      assert_issue(issues("@default %Sample{name: nil}"))
      assert_issue(issues("def a, do: raise %RuntimeError{message: \"x\"}"))
    end
  end

  describe "does not report a struct literal in a pattern" do
    test "function heads, with and without guards" do
      refute_issues(issues("def a(%LanguageTag{language: language}), do: language"))
      refute_issues(issues("def a(%__MODULE__{} = s) when is_map(s), do: s"))
    end

    test "case, fn, with and receive clauses" do
      refute_issues(issues("def a(x), do: (case x do %Sample{} -> 1; _ -> 2 end)"))
      refute_issues(issues("def a, do: fn %Sample{name: n} -> n end"))
      refute_issues(issues("def a(x), do: (with %Sample{name: n} <- x, do: n)"))
    end

    test "the pattern of a message assertion" do
      refute_issues(issues("def a, do: assert_received {:conn, %Plug.Conn{halted: false}}"))

      refute_issues(
        issues("def a, do: assert_receive {:EXIT, _, {%Sample{locale: \"x\"}, _}}, 100")
      )

      refute_issues(issues("def a, do: refute_receive %Sample{}"))
      refute_issues(issues("def a, do: refute_received %Sample{}"))
      assert_issue(issues("def a(x), do: assert_receive x, timeout(%Sample{})"))
    end

    test "the left of a match and match?/2" do
      refute_issues(issues("def a(x), do: %Sample{name: name} = x"))
      refute_issues(issues("def a(x), do: match?(%Sample{}, x)"))
    end

    test "struct/2 and struct!/2" do
      refute_issues(issues("def new(fields), do: struct!(__MODULE__, fields)"))
      refute_issues(issues("def new(fields), do: struct(LanguageTag, fields)"))
    end

    test "typespecs" do
      refute_issues(issues("@type t :: %__MODULE__{name: String.t()}"))
      refute_issues(issues("@spec a(%Sample{}) :: %Sample{}"))
    end
  end
end
