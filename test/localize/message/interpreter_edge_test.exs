defmodule Localize.Message.InterpreterEdgeTest do
  use ExUnit.Case, async: true

  alias Localize.Message.Interpreter
  alias Localize.Message.Parser

  defp format(message, bindings, options) do
    {:ok, ast} = Parser.parse(message)
    Interpreter.format_list(ast, bindings, Keyword.put_new(options, :bidi, :none))
  end

  defp format_structured(message, bindings, options) do
    {:ok, ast} = Parser.parse(message)
    Interpreter.format_structured(ast, bindings, options)
  end

  describe ":offset function" do
    test "adds a non-negative integer" do
      assert {:ok, ["45"], [], []} = format("{42 :offset add=3}", %{}, locale: :en)
    end

    test "subtracts a non-negative integer" do
      assert {:ok, ["40"], [], []} = format("{42 :offset subtract=2}", %{}, locale: :en)
    end

    test "applies to a numeric string operand" do
      assert {:ok, ["9"], ["n"], []} =
               format("{$n :offset subtract=1}", %{"n" => "10"}, locale: :en)
    end

    test "errors when neither add nor subtract is given" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{42 :offset}", %{}, locale: :en)

      assert reason =~ "requires one of the `add` or `subtract` options"
    end

    test "errors when both add and subtract are given" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{42 :offset add=3 subtract=2}", %{}, locale: :en)

      assert reason =~ "exactly one of `add` or `subtract`"
      assert reason =~ "add=3 subtract=2"
    end

    test "errors for a negative adjustment" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{42 :offset add=-3}", %{}, locale: :en)

      assert reason =~ "non-negative integer"
    end

    test "errors for a non-integer adjustment" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{42 :offset add=1.5}", %{}, locale: :en)

      assert reason =~ "non-negative integer"
    end

    test "applies the offset before selection" do
      message = ".input {$n :offset add=2}\n.match $n\n5 {{five}}\n* {{other {$n}}}"

      assert {:ok, ["five"], _bound, []} = format(message, %{"n" => 3}, locale: :en)
    end
  end

  describe ":percent selection" do
    test "matches keys against the value scaled by 100" do
      message =
        ".input {$count :percent}\n.match $count\n1 {{full}}\n0.5 {{half}}\n* {{other: {$count}}}"

      # count=0.005 scales to 0.5, matching the 0.5 key.
      assert {:ok, ["half"], _bound, []} = format(message, %{"count" => 0.005}, locale: :en)

      # count=0.5 scales to 50, matching no explicit key.
      assert {:ok, ["other: ", "50%"], _bound, []} =
               format(message, %{"count" => 0.5}, locale: :en)

      # count=1 scales to 100, matching no explicit key.
      assert {:ok, ["other: ", "100%"], _bound, []} =
               format(message, %{"count" => 1}, locale: :en)
    end

    test "an exactly-integral scaled value selects as an integer" do
      message = ".input {$count :percent}\n.match $count\n25 {{quarter}}\n* {{other}}"

      assert {:ok, ["quarter"], _bound, []} = format(message, %{"count" => 0.25}, locale: :en)
    end
  end

  # The value a declaration binds, one number in each of the types a caller
  # or a message can give it. The expected text is worked out by hand from
  # the options TR35 says each function takes from its operand.
  describe "a function on a declared variable" do
    @fraction [1234.567, Decimal.new("1234.567"), "1234.567", "1.234567e3"]
    @negative [-1234.567, Decimal.new("-1234.567"), "-1234.567"]
    @whole [5, 5.0, Decimal.new("5"), Decimal.new("5.0"), "5", "5.0", "0.5e1"]

    # Each place a function can be applied to the variable `$n` declares.
    defp applied(declaration, function) do
      [
        ".input {$n #{declaration}} {{{$n #{function}}}}",
        ".input {$n #{declaration}} .local $m = {$n #{function}} {{{$m}}}",
        ".local $n = {$x #{declaration}} .local $m = {$n #{function}} {{{$m}}}",
        ".input {$n #{declaration}} .local $a = {$n} .local $m = {$a #{function}} {{{$m}}}",
        ".input {$n #{declaration}} .local $m = {$n #{function}} .local $z = {$m} {{{$z}}}"
      ]
    end

    defp assert_applied(declaration, function, values, locale, expected) do
      for message <- applied(declaration, function), value <- values do
        result = plain(message, %{"n" => value, "x" => value}, locale)
        assert {message, value, result} == {message, value, {:ok, expected}}
      end
    end

    defp plain(message, bindings, locale \\ :en) do
      Localize.Message.format(message, bindings, locale: locale, bidi: :none)
    end

    test "reads the number, not the text the declaration prints" do
      declared = ":number maximumFractionDigits=0"

      for {function, positive, negative} <- [
            {":number maximumFractionDigits=2", "1.234,57", "-1.234,57"},
            {":number", "1.235", "-1.235"},
            {":integer", "1.234", "-1.234"},
            {":offset subtract=1", "1.234", "-1.236"},
            {":offset add=1", "1.236", "-1.234"},
            {":percent maximumFractionDigits=1", "123.456,7\u00a0%", "-123.456,7\u00a0%"},
            {":currency currency=EUR", "1.235\u00a0€", "-1.235\u00a0€"},
            {":unit unit=meter", "1.235 Meter", "-1.235 Meter"}
          ] do
        assert_applied(declared, function, @fraction, :de, positive)
        assert_applied(declared, function, @negative, :de, negative)
      end
    end

    test "reads the operand of :percent, not multiplied by 100" do
      values = [0.5, Decimal.new("0.5"), "0.5"]

      assert_applied(":percent", ":number", values, :en, "0.5")
      assert_applied(":percent", ":percent", values, :en, "50%")
      assert_applied(":percent", ":offset add=1", values, :en, "1.5")
      assert_applied(":percent", ":currency currency=USD", values, :en, "$0.50")
    end

    test "reads the adjusted number of :offset and :integer" do
      assert_applied(":offset subtract=1", ":number", @whole, :en, "4")
      assert_applied(":offset subtract=1", ":integer", @whole, :en, "4")
      assert_applied(":offset subtract=1", ":offset subtract=2", @whole, :en, "2")
      assert_applied(":offset subtract=1", ":offset add=2", @whole, :en, "6")
      assert_applied(":offset add=1", ":percent", @whole, :en, "600%")
      assert_applied(":integer", ":number", @fraction, :en, "1,234")
      assert_applied(":integer", ":number", @negative, :en, "-1,234")
      assert_applied(":integer", ":offset add=1", @fraction, :en, "1,235")
    end

    test "reads the operand of :currency and :unit, and their options" do
      assert_applied(":currency currency=USD", ":number", @fraction, :en, "1,234.567")
      assert_applied(":currency currency=USD", ":currency", @fraction, :en, "$1,234.57")
      assert_applied(":unit unit=meter", ":number", @fraction, :en, "1,234.567")

      # TR35's example of the resolved options of `:unit`.
      assert_applied(
        ":unit unit=furlong minimumFractionDigits=2",
        ":unit unitDisplay=long",
        @whole,
        :en,
        "5.00 furlongs"
      )
    end

    test "inherits the options TR35 gives each function, and discards the others" do
      declared = ":number minimumFractionDigits=2 signDisplay=always"
      # TR35's own example of `:number`.
      assert_applied(declared, ":number minimumFractionDigits=1", @whole, :en, "+5.0")
      assert_applied(declared, ":integer", @whole, :en, "+5")
      assert_applied(declared, ":offset add=1", @whole, :en, "+6.00")
      assert_applied(":number minimumIntegerDigits=3", ":percent", @whole, :en, "500%")
      assert_applied(":number minimumIntegerDigits=3", ":integer", @whole, :en, "005")
    end

    test "formats TR35's example of a resolved value" do
      message =
        ".input {$a :number minimumFractionDigits=3} .local $b = {$a :integer useGrouping=never} " <>
          ".match $a 0 {{The value is zero.}} " <>
          "* {{Without grouping separators, the value {$a} is rendered as {$b}.}}"

      for {value, a, b} <- [{5, "5,000", "5"}, {1234, "1.234,000", "1234"}] do
        assert plain(message, %{"a" => value}, :de) ==
                 {:ok, "Without grouping separators, the value #{a} is rendered as #{b}."}
      end
    end

    test "keeps every digit of a number too long for a float" do
      long = "12345678901234567890123456789012345678"

      integer = String.to_integer(long)

      for value <- [integer, Decimal.new(integer), long, long <> ".0"] do
        assert plain(
                 ".local $m = {$n :offset add=1 useGrouping=never} {{{$m :number}}}",
                 %{"n" => value}
               ) == {:ok, "12345678901234567890123456789012345679"}
      end

      assert plain("{$n :number}", %{"n" => "12345678901234567.25"}) ==
               {:ok, "12,345,678,901,234,567.25"}

      assert plain("{$n :integer useGrouping=never}", %{"n" => 1.0e23}) ==
               {:ok, "1" <> String.duplicate("0", 23)}

      assert plain("{$n :number useGrouping=never}", %{"n" => "1e400"}) ==
               {:ok, "1" <> String.duplicate("0", 400)}
    end

    test "a number too large to write is an error" do
      for value <- ["1e999999999", "1e99999999999999"] do
        assert {:error, %Localize.FormatError{}} = plain("{$n :number}", %{"n" => value})
      end
    end

    test "a string that is not a number literal is an error" do
      for value <- ["1\n", "01", "+1", "1.", ".5", "1,234", "", "NaN"] do
        assert {:error, %Localize.FormatError{}} = plain("{$n :number}", %{"n" => value})
      end
    end

    test "a NaN and an infinity pass through an adjustment" do
      for function <- [":integer", ":offset add=1"] do
        assert_applied(function, ":number", [Decimal.new("NaN")], :en, "NaN")
        assert_applied(function, ":number", [Decimal.new("Infinity")], :en, "∞")
      end
    end

    test ":string reads the value, and gives a string" do
      assert_applied(
        ":number",
        ":string",
        [1234.5, Decimal.new("1234.5"), "1234.5"],
        :de,
        "1234.5"
      )

      assert_applied(":string", ":number", @fraction, :en, "1,234.567")
      assert_applied(":date", ":string", [~D[2026-01-02]], :en, "2026-01-02")
    end

    test "a date or time function reads the operand and its override options" do
      message =
        ".input {$d :datetime timeZone=|America/New_York|} .local $e = {$d :date} " <>
          ".local $t = {$e :time} {{{$e}, {$t}}}"

      assert plain(message, %{"d" => ~U[2026-01-02 03:04:05Z]}) ==
               {:ok, "Jan 1, 2026, 10:04\u202fPM"}
    end

    test "Localize's own functions read the operand and their options" do
      assert_applied(
        ":localize:relativeTime unit=day",
        ":localize:relativeTime",
        [3, 3.0, "3"],
        :en,
        "in 3 days"
      )

      assert_applied(
        ":localize:list style=or",
        ":localize:list",
        [["a", "b"]],
        :en,
        "a or b"
      )
    end
  end

  describe "an option set by a declared variable" do
    test "takes the value of the declaration, not its text" do
      for declaration <- [
            ".local $d = {2 :number minimumFractionDigits=1}",
            ".local $d = {2.7 :integer}",
            ".local $d = {1 :offset add=1}",
            ".local $d = {2}"
          ] do
        message = declaration <> " {{{5 :number minimumFractionDigits=$d}}}"
        assert {message, plain(message, %{})} == {message, {:ok, "5.00"}}
      end
    end

    test "sets the adjustment of :offset for selection as for formatting" do
      message = ".local $x = {5 :offset add=$k} .match $x 6 {{six}} * {{other {$x}}}"

      assert plain(message, %{"k" => 1}) == {:ok, "six"}
      assert plain(message, %{"k" => "1"}) == {:ok, "six"}
      assert plain(message, %{"k" => 2}) == {:ok, "other 7"}
    end
  end

  describe "a key that is a number" do
    defp selected(declaration, key, value) do
      plain(".input {$n #{declaration}} .match $n #{key} {{key}} * {{other}}", %{"n" => value})
    end

    # `hundredths` over 100, written by its digits.
    defp hundredths(whole) do
      digits =
        whole
        |> abs()
        |> Integer.to_string()
        |> String.pad_leading(3, "0")

      {integer, fraction} = String.split_at(digits, -2)

      if whole < 0 do
        "-" <> integer <> "." <> fraction
      else
        integer <> "." <> fraction
      end
    end

    test "matches every whole percentage, whatever type holds it" do
      for percentage <- -100..200, percentage != 0 do
        string = hundredths(percentage)

        for value <- [String.to_float(string), Decimal.new(string), string] do
          assert {value, selected(":percent", percentage, value)} == {value, {:ok, "key"}}
          assert {value, selected(":percent", percentage + 1, value)} == {value, {:ok, "other"}}
        end
      end
    end

    test "matches the adjusted number of :offset and :integer" do
      for value <- [1, 1.0, Decimal.new("1"), Decimal.new("1.0"), "1", "1.0"] do
        assert {value, selected(":offset subtract=1", 0, value)} == {value, {:ok, "key"}}
        assert {value, selected(":offset subtract=1", 1, value)} == {value, {:ok, "other"}}
        assert {value, selected(":offset subtract=3", -2, value)} == {value, {:ok, "key"}}
      end

      # 0.1 is 1.1 less one, which binary arithmetic does not find.
      for value <- [1.1, Decimal.new("1.1"), "1.1"] do
        assert {value, selected(":offset subtract=1", "0.1", value)} == {value, {:ok, "key"}}
      end

      for value <- [1.2, Decimal.new("1.2"), "1.2", 1.999, Decimal.new("1.999")] do
        assert {value, selected(":integer", 1, value)} == {value, {:ok, "key"}}
      end

      for value <- [-0.4, Decimal.new("-0.4"), "-0.4", -0.0, Decimal.new("-0")] do
        assert {value, selected(":integer", 0, value)} == {value, {:ok, "key"}}
        assert plain("{$n :integer}", %{"n" => value}) == {:ok, "0"}
      end
    end

    test "matches a number of the same value and no other" do
      for {value, key} <- [
            {Decimal.new("1.0"), "1"},
            {Decimal.new("-5.00"), "-5"},
            {Decimal.new("1E+3"), "1000"},
            {1.0e23, "1" <> String.duplicate("0", 23)},
            {0.1, "0.1"},
            {"9007199254740993", "9007199254740993"},
            {"9007199254740993.5", "9007199254740993.5"},
            {Decimal.new("9007199254740993"), "9007199254740993"}
          ] do
        assert {value, selected(":number", key, value)} == {value, {:ok, "key"}}
      end

      for {value, key} <- [
            {9_007_199_254_740_992.0, "9007199254740993"},
            {Decimal.new("9007199254740992"), "9007199254740993"},
            {0.1, "0.1000000000000000055"},
            {Decimal.new(1, 10 ** 37 + 1, -37), "1"},
            {1, "|01|"},
            {Decimal.new("NaN"), "1"},
            {Decimal.new("Infinity"), "1"},
            {1, "1e999999999"}
          ] do
        assert {value, selected(":number", key, value)} == {value, {:ok, "other"}}
      end
    end

    test "is compared with a percentage beyond the range of a float" do
      for value <- [1.0e307, 1.7e308, "1e307", Decimal.new("1E+307")] do
        assert {value, selected(":percent", 1, value)} == {value, {:ok, "other"}}
      end

      assert selected(":percent", "1e309", 1.0e307) == {:ok, "key"}
    end

    test "is compared with the value of a declaration on a declaration" do
      for value <- [0.07, Decimal.new("0.07"), "0.07"] do
        message =
          ".input {$n :number minimumFractionDigits=4} .local $p = {$n :percent} " <>
            ".local $q = {$p} .match $q 7 {{key {$q}}} * {{other {$q}}}"

        assert plain(message, %{"n" => value}) == {:ok, "key 7.0000%"}
      end
    end

    test "is compared with a :string by its characters" do
      assert selected(":string", "1.00", "1.00") == {:ok, "key"}
      assert selected(":string", "1.0", "1.00") == {:ok, "other"}
      assert selected(":string", "1.0", 1) == {:ok, "other"}
      assert selected(":string", "1", 1) == {:ok, "key"}
    end
  end

  # TR35's SelectorsCompare and BetterThan. ICU4C 78.3 selects the same.
  describe "the better of two variants that match" do
    test "has a number for its key rather than a plural category, in any order" do
      for variants <- ["one {{category}} 1 {{exact}}", "1 {{exact}} one {{category}}"] do
        message = ".input {$n :number} .match $n #{variants} * {{other}}"
        assert plain(message, %{"n" => 1}) == {:ok, "exact"}
      end
    end

    test "is decided by the first selector whose keys differ" do
      declarations = ".input {$a :number} .input {$b :number} .input {$c :number} "

      message =
        declarations <> ".match $a $b $c * 1 1 {{later}} 1 * * {{first}} * * * {{other}}"

      assert plain(message, %{"a" => 1, "b" => 1, "c" => 1}) == {:ok, "first"}
      assert plain(message, %{"a" => 2, "b" => 1, "c" => 1}) == {:ok, "later"}
    end
  end

  # The suite's README truncates the magnitude to the decimal places.
  describe "the :test:function output" do
    test "is truncated exactly, whatever the size and type of the number" do
      for {value, places, expected} <- [
            {Decimal.new("9007199254740993.95"), 1, "9007199254740993.9"},
            {"9007199254740993.95", 1, "9007199254740993.9"},
            {1.0e22, 1, "1" <> String.duplicate("0", 22) <> ".0"},
            {9.95, 1, "9.9"},
            {0.3, 1, "0.3"},
            {-1.29, 1, "-1.2"},
            {4, 1, "4.0"},
            {-4.9, 0, "-4"},
            {Decimal.new("1E+3"), 0, "1000"}
          ] do
        message = "{$n :test:function decimalPlaces=#{places}}"
        assert {value, plain(message, %{"n" => value})} == {value, {:ok, expected}}
      end

      assert {:error, %Localize.FormatError{}} =
               plain("{$n :test:function}", %{"n" => Decimal.new("NaN")})
    end
  end

  describe "selector resolution" do
    test "an unbound .match variable falls back and reports the variable" do
      assert {:error, ["fallback"], [], ["missing"]} =
               format(".match $missing\n* {{fallback}}", %{}, locale: :en)
    end

    test "Message.format surfaces unbound .match variables as a BindError" do
      # The selector is annotated so the message is valid MF2; an
      # unannotated one is a data-model error before binding is reached.
      message = ".input {$missing :string}\n.match $missing\n* {{fallback}}"

      assert {:error, %Localize.BindError{unbound: ["missing"]}} =
               Localize.Message.format(message, %{}, backend: :elixir)
    end

    test "Message.format rejects an unannotated selector as a data-model error" do
      assert {:error, %Localize.FormatError{reason: :missing_selector_annotation, detail: "x"}} =
               Localize.Message.format(".match $x\n* {{fallback}}", %{}, backend: :elixir)
    end

    test "no matching variant and no catchall reports an error" do
      message = ".match $n\n1 {{one}}\n2 {{two}}"

      assert {:error, [], ["n"], ["no matching variant"]} = format(message, %{"n" => 5}, [])
    end

    test "integer selection truncates fractional operands" do
      message = ".input {$n :integer}\n.match $n\n2 {{two}}\n* {{other}}"

      assert {:ok, ["two"], _bound, []} = format(message, %{"n" => 2.7}, locale: :en)
      assert {:ok, ["two"], _bound, []} = format(message, %{"n" => "2"}, locale: :en)
    end

    test "select=exact disables plural category matching" do
      message = ".input {$n :number select=exact}\n.match $n\none {{one-category}}\n* {{other}}"

      assert {:ok, ["other"], _bound, []} = format(message, %{"n" => 1}, locale: :en)
    end

    test "select=ordinal matches ordinal plural categories" do
      message = ".input {$n :number select=ordinal}\n.match $n\nfew {{fewth}}\n* {{other}}"

      assert {:ok, ["fewth"], _bound, []} = format(message, %{"n" => 3}, locale: :en)
    end

    test "match results deduplicate bound variables like format_pattern does" do
      # Regression: evaluate_match returned the same variable once per
      # use (e.g. ["count", "count", "count"]) while simple patterns
      # deduplicated with Enum.uniq.
      message =
        ".input {$count :number}\n.match $count\none {{{$count} item}}\n* {{{$count} items}}"

      assert {:ok, ["3", " items"], ["count"], []} =
               format(message, %{"count" => 3}, locale: :en)

      assert {:ok, [text: "3 items"], ["count"], []} =
               format_structured(message, %{"count" => 3}, locale: :en)
    end
  end

  describe "declarations" do
    test ".local declarations chain through earlier declarations" do
      message = ".local $a = {1 :number} .local $b = {$a :number}\n{{{$b}}}"

      assert {:ok, ["1"], bound, []} = format(message, %{}, locale: :en)
      assert "a" in bound
      assert "b" in bound
    end

    test ".local referencing an unbound variable leaves the local unbound" do
      message = ".local $x = {$y :number}\n{{value {$x}}}"

      assert {:error, ["value "], [], ["x"]} = format(message, %{}, locale: :en)
    end

    test "a failing .input declaration halts with a format error" do
      message = ".input {$n :number}\n{{value {$n}}}"

      assert {:format_error, {:formatter_failed, reason}} =
               format(message, %{"n" => "not-a-number"}, locale: :en)

      assert reason =~ "not a valid number-literal operand"
    end
  end

  describe "function option resolution" do
    test "resolves options from variables" do
      assert {:ok, ["3.00"], ["n"], []} =
               format(
                 "{$n :number minimumFractionDigits=$digits}",
                 %{"n" => 3, "digits" => 2},
                 locale: :en
               )
    end

    test "an unbound variable option is an unresolved-variable error" do
      # Per the MF2 spec ("Unresolved Variable" resolution error), an
      # option value referencing an unbound variable is reported, not
      # silently dropped.
      assert {:error, [], [], ["missing"]} =
               format("{$n :number minimumFractionDigits=$missing}", %{"n" => 3}, locale: :en)
    end

    test "useGrouping=never suppresses grouping" do
      assert {:ok, ["12345"], ["n"], []} =
               format("{$n :number useGrouping=never}", %{"n" => 12_345}, locale: :en)
    end

    test "useGrouping=min2 requires at least two leading digits" do
      assert {:ok, ["1234"], ["n"], []} =
               format("{$n :number useGrouping=min2}", %{"n" => 1234}, locale: :en)

      assert {:ok, ["12,345"], ["n"], []} =
               format("{$n :number useGrouping=min2}", %{"n" => 12_345}, locale: :en)
    end

    test "an unknown numbering system is a format error" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{$n :number numberingSystem=zzzz}", %{"n" => 3}, locale: :en)

      assert reason =~ "unknown numbering system"
    end

    test "a currency function without a currency option is a format error" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{$amount :currency}", %{"amount" => 3}, locale: :en)

      assert reason =~ "currency option is required"
    end
  end

  describe ":localize:list function options" do
    test "maps the style option onto CLDR list styles" do
      assert {:ok, ["a b c"], ["items"], []} =
               format("{$items :localize:list style=unit-narrow}", %{"items" => ["a", "b", "c"]},
                 locale: :en
               )
    end

    test "accepts type as an alias for style" do
      assert {:ok, ["a, b, or c"], ["items"], []} =
               format("{$items :localize:list type=or-short}", %{"items" => ["a", "b", "c"]},
                 locale: :en
               )
    end

    test "rejects unknown style names" do
      assert {:format_error, {:formatter_failed, %Localize.InvalidValueError{}}} =
               format("{$items :localize:list style=bogus}", %{"items" => ["a", "b"]},
                 locale: :en
               )
    end

    test "rejects a non-list operand" do
      assert {:format_error, {:formatter_failed, reason}} =
               format("{$items :localize:list}", %{"items" => "not-a-list"}, locale: :en)

      assert reason =~ "requires a list operand"
    end
  end

  describe "unknown functions" do
    test "are an unknown-function error when no custom function is registered" do
      assert {:format_error, {:unknown_function, ":no_such_function"}} =
               format("{$n :no_such_function}", %{"n" => 7}, [])
    end
  end

  describe "fallback rendering with unbound variables" do
    test "returns a partial iolist with bound and unbound names" do
      assert {:error, [" "], [], unbound} = format("{$one :string} {$two}", %{}, [])
      assert Enum.sort(unbound) == ["one", "two"]
    end

    test "bound variables are unique even when referenced twice" do
      assert {:ok, ["x", " is ", "x"], ["name"], []} =
               format("{$name} is {$name}", %{"name" => "x"}, [])
    end
  end

  describe "markup in flat formatting" do
    test "markup tags render as empty strings" do
      assert {:ok, ["hello ", "", "world", "", " end"], [], []} =
               format("hello {#b}world{/b} end", %{}, [])
    end
  end

  describe "markup in structured formatting" do
    test "nests children under the markup node" do
      assert {:ok, [{:text, "hello "}, {:markup, "b", %{"class" => "big"}, [text: "world"]}],
              ["c"], []} =
               format_structured("hello {#b class=$c}world{/b}", %{"c" => "big"}, [])
    end

    test "renders standalone markup with literal options" do
      assert {:ok, [{:text, "a "}, {:markup, "img", %{"src" => "x.png"}, []}, {:text, " b"}], [],
              []} =
               format_structured("a {#img src=|x.png|/} b", %{}, [])
    end

    test "resolves numeric literal markup options" do
      assert {:ok, [{:markup, "b", %{"opt" => 42}, [text: "x"]}], [], []} =
               format_structured("{#b opt=42}x{/b}", %{}, [])
    end

    test "drops markup options bound to unresolvable variables" do
      assert {:ok, [{:markup, "b", %{}, [text: "x"]}], [], []} =
               format_structured("{#b opt=$missing}x{/b}", %{}, [])
    end

    test "unclosed markup is a format error" do
      assert {:format_error, {:unbalanced_markup, :unclosed}} =
               format_structured("hello {#b}world", %{}, [])
    end

    test "a mismatched close is a format error naming the tag" do
      assert {:format_error, {:unbalanced_markup, {:mismatched_close, "i"}}} =
               format_structured("hello {#b}world{/i}", %{}, [])
    end

    test "matches through declarations and selectors" do
      message = ".local $x = {$n :number}\n.match $x\n1 {{one x}}\n* {{many x}}"

      assert {:ok, [text: "one x"], ["x"], []} =
               format_structured(message, %{"n" => 1}, locale: :en)
    end

    test "an unbound selector produces the fallback variant and an error" do
      assert {:error, [text: "fb"], [], ["missing"]} =
               format_structured(".match $missing\n* {{fb}}", %{}, [])
    end
  end

  describe "bidi isolation" do
    @fsi "\u2068"
    @lri "\u2066"
    @rli "\u2067"
    @pdi "\u2069"

    test "mode :none leaves values unwrapped" do
      assert {:ok, ["x"], ["name"], []} = format("{$name}", %{"name" => "x"}, bidi: :none)
      assert {:ok, ["x"], ["name"], []} = format("{$name}", %{"name" => "x"}, [])
    end

    test "mode :isolate wraps values in FSI/PDI" do
      assert {:ok, [[@fsi, "x", @pdi]], ["name"], []} =
               format("{$name}", %{"name" => "x"}, bidi: :isolate)
    end

    test "mode :auto wraps only when the locale is right-to-left" do
      assert {:ok, [[@fsi, "x", @pdi]], ["name"], []} =
               format("{$name}", %{"name" => "x"}, bidi: :auto, locale: :ar)

      assert {:ok, ["x"], ["name"], []} =
               format("{$name}", %{"name" => "x"}, bidi: :auto, locale: :en)

      assert {:ok, ["x"], ["name"], []} =
               format("{$name}", %{"name" => "x"}, bidi: :auto)
    end

    # Mode :none is TR35's strategy that performs no processing, as in ICU.
    test "mode :none isolates nothing, even with a u:dir attribute" do
      assert {:ok, ["x"], ["name"], []} =
               format("{$name @u:dir=rtl}", %{"name" => "x"}, bidi: :none)

      assert {:ok, ["x"], ["name"], []} =
               format("{$name @u:dir=auto}", %{"name" => "x"}, bidi: :none)
    end

    test "a u:dir attribute sets the direction in mode :default" do
      assert {:ok, [[@rli, "x", @pdi]], ["name"], []} =
               format("{$name @u:dir=rtl}", %{"name" => "x"}, bidi: :default)

      assert {:ok, [[@fsi, "x", @pdi]], ["name"], []} =
               format("{$name @u:dir=auto}", %{"name" => "x"}, bidi: :default)
    end

    test "a u:dir attribute overrides the bidi mode" do
      assert {:ok, [[@lri, "x", @pdi]], ["name"], []} =
               format("{$name @u:dir=ltr}", %{"name" => "x"}, bidi: :isolate)
    end
  end

  describe "operands and escapes" do
    test "formats literal and negative-number operands" do
      assert {:ok, ["5.5"], [], []} = format("{|5.5| :number}", %{}, locale: :en)
      assert {:ok, ["-42"], [], []} = format("{-42 :number}", %{}, locale: :en)
    end

    test "renders escaped braces as text" do
      assert {:ok, ["hello ", "{", "world", "}"], [], []} =
               format("hello \\{world\\}", %{}, [])
    end
  end
end
