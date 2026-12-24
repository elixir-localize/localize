defmodule Localize.Unit.CustomUnitTest do
  use ExUnit.Case, async: false

  # Doctests for the registry are wired here (not in an async module)
  # because they change the registry, which every process shares. The
  # setup block clears the registry around every test, doctests
  # included.
  doctest Localize.Unit.CustomRegistry

  alias Localize.Unit
  alias Localize.Unit.CustomRegistry

  @smoot %{base_unit: "meter", factor: 1.7018, category: "length"}

  setup do
    CustomRegistry.clear()
    on_exit(fn -> CustomRegistry.clear() end)
  end

  describe "define_unit/2" do
    test "registers a simple custom unit" do
      assert :ok =
               Unit.define_unit("smoot", %{
                 base_unit: "meter",
                 factor: 1.7018,
                 category: "length"
               })

      assert CustomRegistry.registered?("smoot")
    end

    test "registers a unit with display data" do
      assert :ok =
               Unit.define_unit("smoot", %{
                 base_unit: "meter",
                 factor: 1.7018,
                 category: "length",
                 display: %{
                   en: %{
                     long: %{one: "{0} smoot", other: "{0} smoots"}
                   }
                 }
               })

      definition = CustomRegistry.get("smoot")
      assert definition.display.en.long.other == "{0} smoots"
    end

    test "rejects invalid unit name" do
      assert {:error, message} =
               Unit.define_unit("123bad", %{
                 base_unit: "meter",
                 factor: 1.0,
                 category: "length"
               })

      assert message =~ "invalid unit name"
    end

    test "rejects missing base_unit" do
      assert {:error, message} =
               Unit.define_unit("smoot", %{
                 factor: 1.0,
                 category: "length"
               })

      assert message =~ "missing required key: base_unit"
    end

    test "rejects unknown base unit" do
      assert {:error, message} =
               Unit.define_unit("smoot", %{
                 base_unit: "nonexistent",
                 factor: 1.0,
                 category: "length"
               })

      assert message =~ "unknown base unit"
    end

    test "accepts custom category" do
      assert :ok =
               Unit.define_unit("smoot", %{
                 base_unit: "meter",
                 factor: 1.0,
                 category: "custom-stuff"
               })

      assert CustomRegistry.get("smoot").category == "custom-stuff"
    end

    test "rejects empty category" do
      assert {:error, message} =
               Unit.define_unit("smoot", %{
                 base_unit: "meter",
                 factor: 1.0,
                 category: ""
               })

      assert message =~ "invalid category"
    end

    test "rejects negative factor" do
      assert {:error, message} =
               Unit.define_unit("smoot", %{
                 base_unit: "meter",
                 factor: -1.0,
                 category: "length"
               })

      assert message =~ "factor must be positive"
    end

    test "rejects collision with existing CLDR unit" do
      assert {:error, message} =
               Unit.define_unit("meter", %{
                 base_unit: "meter",
                 factor: 1.0,
                 category: "length"
               })

      assert message =~ "already exists"
    end
  end

  describe "new/2 with custom unit" do
    test "creates a unit struct for a custom unit" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      assert {:ok, unit} = Unit.new(3, "smoot")
      assert unit.name == "smoot"
      assert unit.value == 3
    end
  end

  describe "convert/2 with custom unit" do
    test "converts custom unit to base unit" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      {:ok, unit} = Unit.new(3, "smoot")
      {:ok, result} = Unit.convert(unit, "meter")
      assert result.name == "meter"
      assert_in_delta result.value, 5.1054, 0.001
    end

    test "converts base unit to custom unit" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      {:ok, unit} = Unit.new(5.1054, "meter")
      {:ok, result} = Unit.convert(unit, "smoot")
      assert result.name == "smoot"
      assert_in_delta result.value, 3.0, 0.001
    end

    test "converts custom unit to another conformable unit" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      {:ok, unit} = Unit.new(1, "smoot")
      {:ok, result} = Unit.convert(unit, "foot")
      assert result.name == "foot"
      assert_in_delta result.value, 5.582, 0.01
    end

    test "converts between two custom units" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      Unit.define_unit("cubit", %{
        base_unit: "meter",
        factor: 0.4572,
        category: "length"
      })

      {:ok, unit} = Unit.new(1, "smoot")
      {:ok, result} = Unit.convert(unit, "cubit")
      assert result.name == "cubit"
      assert_in_delta result.value, 3.723, 0.01
    end
  end

  describe "define_unit/2 with a derived base_unit (issue #44)" do
    test "folds a derived base_unit down to its fundamental base" do
      # "day" is not a base unit; its fundamental base is "second"
      # (1 day = 86400 s). The definition is folded so the stored base is
      # comparable with every CLDR unit in the category.
      :ok = Unit.define_unit("guestnight", %{base_unit: "day", factor: 1, category: "duration"})

      assert %{base_unit: "second", factor: 86_400.0, offset: offset} =
               CustomRegistry.get("guestnight")

      assert offset == 0.0
    end

    test "is convertible against the derived unit it was defined from" do
      :ok = Unit.define_unit("guestnight", %{base_unit: "day", factor: 1, category: "duration"})

      {:ok, result} = Unit.convert(Unit.new!(2, "guestnight"), "day")
      assert result.name == "day"
      assert_in_delta result.value, 2.0, 0.0001

      {:ok, in_hours} = Unit.convert(Unit.new!(2, "guestnight"), "hour")
      assert_in_delta in_hours.value, 48.0, 0.0001
    end

    test "is compatible with units in the same category but not others" do
      :ok = Unit.define_unit("guestnight", %{base_unit: "day", factor: 1, category: "duration"})

      assert Unit.compatible?("guestnight", "day")
      assert Unit.compatible?("guestnight", "hour")
      refute Unit.compatible?("guestnight", "meter")
    end

    test "a unit defined by another converts to it exactly" do
      :ok = Unit.define_unit("span", %{base_unit: "inch", factor: 9, category: "length"})
      :ok = Unit.define_unit("tick", %{base_unit: "day", factor: 0.1, category: "duration"})

      # Nine inches is 0.22860000000000003 meters in floats.
      assert Unit.compare(Unit.new!(4, "span"), Unit.new!(3, "foot")) == :eq
      assert Unit.compare(Unit.new!(10, "tick"), Unit.new!(24, "hour")) == :eq
      assert {:ok, %{value: 9.0}} = Unit.convert(Unit.new!(1, "span"), "inch")

      assert {:ok, %{value: [2, 0, 9.0]}} =
               Unit.convert(Unit.new!(9, "span"), "yard-and-foot-and-inch")
    end

    test "a non-unit factor over a derived base scales correctly" do
      # 1 guest-fortnight = 14 days = 1209600 s.
      :ok =
        Unit.define_unit("guest-fortnight", %{base_unit: "day", factor: 14, category: "duration"})

      assert %{base_unit: "second", factor: 1_209_600.0} = CustomRegistry.get("guest-fortnight")

      {:ok, result} = Unit.convert(Unit.new!(1, "guest-fortnight"), "week")
      assert_in_delta result.value, 2.0, 0.0001
    end
  end

  describe "to_string/2 with custom unit" do
    test "formats with custom display patterns" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length",
        display: %{
          en: %{
            long: %{one: "{0} smoot", other: "{0} smoots"}
          }
        }
      })

      {:ok, unit} = Unit.new(3, "smoot")
      {:ok, formatted} = Unit.to_string(unit, locale: :en)
      assert formatted == "3 smoots"
    end

    test "formats singular form" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length",
        display: %{
          en: %{
            long: %{one: "{0} smoot", other: "{0} smoots"}
          }
        }
      })

      {:ok, unit} = Unit.new(1, "smoot")
      {:ok, formatted} = Unit.to_string(unit, locale: :en)
      assert formatted == "1 smoot"
    end

    test "falls back to bare name when no display data" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      {:ok, unit} = Unit.new(3, "smoot")
      {:ok, formatted} = Unit.to_string(unit, locale: :en)
      assert formatted == "3 smoot"
    end
  end

  describe "SI prefix with custom unit" do
    setup do
      Unit.define_unit("smoot", %{base_unit: "meter", factor: 1.7018, category: "length"})
      :ok
    end

    test "parses kilosmoot" do
      assert {:ok, unit} = Unit.new(5, "kilosmoot")
      assert unit.name == "kilosmoot"
    end

    test "parses millismoot" do
      assert {:ok, unit} = Unit.new(3, "millismoot")
      assert unit.name == "millismoot"
    end

    test "converts kilosmoot to meter" do
      {:ok, unit} = Unit.new(5, "kilosmoot")
      {:ok, result} = Unit.convert(unit, "meter")
      assert_in_delta result.value, 8509.0, 0.1
    end

    test "converts kilosmoot to smoot" do
      {:ok, unit} = Unit.new(2, "kilosmoot")
      {:ok, result} = Unit.convert(unit, "smoot")
      assert_in_delta result.value, 2000.0, 0.1
    end
  end

  describe "power prefix with custom unit" do
    setup do
      Unit.define_unit("smoot", %{base_unit: "meter", factor: 1.7018, category: "length"})
      :ok
    end

    test "parses square-smoot" do
      assert {:ok, unit} = Unit.new(5, "square-smoot")
      assert unit.name == "square-smoot"
    end

    test "parses cubic-smoot" do
      assert {:ok, unit} = Unit.new(5, "cubic-smoot")
      assert unit.name == "cubic-smoot"
    end

    test "parses pow4-smoot" do
      assert {:ok, unit} = Unit.new(5, "pow4-smoot")
      assert unit.name == "pow4-smoot"
    end

    test "converts square-smoot to square-meter" do
      {:ok, unit} = Unit.new(5, "square-smoot")
      {:ok, result} = Unit.convert(unit, "square-meter")
      assert_in_delta result.value, 14.4806, 0.01
    end
  end

  describe "combined SI + power prefix with custom unit" do
    setup do
      Unit.define_unit("smoot", %{base_unit: "meter", factor: 1.7018, category: "length"})
      :ok
    end

    test "parses square-kilosmoot" do
      assert {:ok, unit} = Unit.new(5, "square-kilosmoot")
      assert unit.name == "square-kilosmoot"
    end
  end

  describe "compound custom unit" do
    setup do
      Unit.define_unit("smoot", %{base_unit: "meter", factor: 1.7018, category: "length"})
      :ok
    end

    test "parses smoot-per-second" do
      assert {:ok, unit} = Unit.new(5, "smoot-per-second")
      assert unit.name == "smoot-per-second"
    end
  end

  describe "SI prefix guard against greedy consumption" do
    test "decathlon is not split into deca + thlon" do
      Unit.define_unit("decathlon", %{
        base_unit: "second",
        factor: 86_400.0,
        category: "duration"
      })

      {:ok, unit} = Unit.new(1, "decathlon")
      assert unit.name == "decathlon"

      # Verify it parsed as a bare unit, not deca-prefixed
      {:unit, parts} = unit.parsed
      [single_unit: props] = parts[:numerator]
      assert props[:prefix] == nil
      assert props[:base] == "decathlon"
    end
  end

  describe "load_custom_units/1" do
    test "loads from fixture file" do
      path = Path.join([__DIR__, "..", "..", "support", "fixtures", "custom_units.exs"])
      assert {:ok, 3} = Unit.load_custom_units(path)
      assert CustomRegistry.registered?("smoot")
      assert CustomRegistry.registered?("cubit")
      assert CustomRegistry.registered?("scarmucci")
    end

    test "returns error for missing file" do
      assert {:error, message} = Unit.load_custom_units("nonexistent.exs")
      assert message =~ "file not found"
    end

    test "returns error when file has valid syntax but wrong shape" do
      path = Path.join([__DIR__, "..", "..", "support", "fixtures", "custom_units_bad_shape.exs"])
      assert {:error, message} = Unit.load_custom_units(path)
      assert message =~ "invalid definition"
    end

    test "returns error when file has invalid Elixir syntax" do
      path =
        Path.join([__DIR__, "..", "..", "support", "fixtures", "custom_units_bad_syntax.bad_exs"])

      assert {:error, message} = Unit.load_custom_units(path)
      assert message =~ "missing terminator"
    end
  end

  describe "custom registry" do
    test "clear removes all registrations" do
      Unit.define_unit("smoot", %{
        base_unit: "meter",
        factor: 1.7018,
        category: "length"
      })

      assert CustomRegistry.registered?("smoot")
      CustomRegistry.clear()
      refute CustomRegistry.registered?("smoot")
    end

    test "all returns all registered units" do
      Unit.define_unit("smoot", %{base_unit: "meter", factor: 1.7018, category: "length"})
      Unit.define_unit("cubit", %{base_unit: "meter", factor: 0.4572, category: "length"})

      all = CustomRegistry.all()
      assert map_size(all) == 2
      assert Map.has_key?(all, "smoot")
      assert Map.has_key?(all, "cubit")
    end
  end

  describe "register/2 validation errors" do
    test "a non-string unit name is rejected" do
      assert {:error, "unit name must be a string, got :smoot"} =
               CustomRegistry.register(:smoot, %{
                 base_unit: "meter",
                 factor: 1.0,
                 category: "length"
               })
    end

    test "a non-map definition is rejected" do
      assert {:error, "definition must be a map"} =
               CustomRegistry.register("gadget", base_unit: "meter")
    end

    test "a non-numeric factor is rejected" do
      assert {:error, "factor has invalid type: \"x\""} =
               CustomRegistry.register("gadget", %{
                 base_unit: "meter",
                 factor: "x",
                 category: "length"
               })
    end
  end

  describe "register/2 special conversions" do
    test "a special definition requires forward and inverse functions" do
      assert {:error, "missing required key: forward (required for special conversions)"} =
               CustomRegistry.register("gadget", %{
                 factor: :special,
                 base_unit: "meter",
                 category: "length"
               })
    end

    test "a special conversion function must be exported" do
      assert {:error, "forward: Enum.nope/1 is not exported"} =
               CustomRegistry.register("gadget", %{
                 factor: :special,
                 base_unit: "meter",
                 category: "length",
                 forward: {Enum, :nope},
                 inverse: {Enum, :nope}
               })
    end

    test "a special conversion must be a module-function tuple" do
      assert {:error, "forward: expected {module, function} tuple, got \"f\""} =
               CustomRegistry.register("gadget", %{
                 factor: :special,
                 base_unit: "meter",
                 category: "length",
                 forward: "f",
                 inverse: "g"
               })
    end

    test "a valid special definition registers" do
      assert :ok =
               CustomRegistry.register("windforce", %{
                 factor: :special,
                 base_unit: "meter-per-second",
                 category: "speed",
                 forward: {Localize.Unit.Conversion.Beaufort, :forward},
                 inverse: {Localize.Unit.Conversion.Beaufort, :inverse}
               })

      assert CustomRegistry.registered?("windforce")
    end
  end

  describe "register_batch/1" do
    test "registers valid definitions and skips invalid ones" do
      definitions = %{
        "glorp" => %{base_unit: "meter", factor: 3.0, category: "length"},
        "bad name!" => %{base_unit: "meter", factor: 1.0, category: "length"}
      }

      assert CustomRegistry.register_batch(definitions) == {:ok, 1}
      assert CustomRegistry.registered?("glorp")
      refute CustomRegistry.registered?("bad name!")
    end
  end

  describe "load_file/1 evaluation errors" do
    test "a file that does not evaluate to a list is rejected" do
      path = Path.join(System.tmp_dir!(), "localize_custom_units_notlist.exs")
      File.write!(path, "%{}")
      on_exit(fn -> File.rm(path) end)

      assert {:error, "expected a list of definitions, got %{}"} =
               CustomRegistry.load_file(path)
    end

    test "an exception raised while evaluating is returned as an error" do
      path = Path.join(System.tmp_dir!(), "localize_custom_units_raise.exs")
      File.write!(path, ~s[raise "boom"])
      on_exit(fn -> File.rm(path) end)

      assert {:error, "boom"} = CustomRegistry.load_file(path)
    end
  end

  describe "hyphenated custom unit names" do
    # Regression: hyphenated names were split at the hyphens by the
    # unit grammar (hyphen is the compound product operator) before
    # the registry was consulted, so a registered "double-cubit"
    # raised UnknownUnitError for "double". Registered names now
    # match wholesale in the parser, ahead of the grammar.
    test "create, format, convert and parse end to end" do
      :ok =
        Unit.define_unit("double-cubit", %{
          base_unit: "meter",
          factor: 0.9144,
          category: "length",
          display: %{en: %{long: %{one: "{0} double cubit", other: "{0} double cubits"}}}
        })

      assert {:ok, unit} = Unit.new(3, "double-cubit")
      assert unit.name == "double-cubit"
      assert Unit.to_string!(unit) == "3 double cubits"

      converted = Unit.convert!(unit, "meter")
      assert_in_delta converted.value, 2.743, 0.001

      assert {:ok, parsed} = Unit.parse("4 double cubits")
      assert parsed.name == "double-cubit"
    end

    test "standard hyphenated identifiers still take the grammar path" do
      assert Unit.new!(2, "g-force").name == "g-force"
      assert Unit.new!(1, "kilowatt-hour").name == "kilowatt-hour"
      assert Unit.new!(5, "kilometer-per-hour").name == "kilometer-per-hour"
    end

    test "unregistered hyphenated names remain errors" do
      assert {:error, %Localize.UnknownUnitError{}} = Unit.new(1, "not-a-unit")
    end
  end

  describe "the registry's process" do
    test "concurrent registrations are all kept" do
      names = for index <- 1..200, do: "concurrent-unit-#{index}"
      batch = Map.new(1..50, &{"batched-unit-#{&1}", @smoot})

      singles =
        Task.async_stream(names, &CustomRegistry.register(&1, @smoot), max_concurrency: 50)

      batched = Task.async(fn -> CustomRegistry.register_batch(batch) end)

      assert Enum.all?(singles, &(&1 == {:ok, :ok}))
      assert {:ok, 50} = Task.await(batched)
      assert Enum.all?(names ++ Map.keys(batch), &CustomRegistry.registered?/1)
      assert map_size(CustomRegistry.all()) == 250
    end

    test "a host can own the registry's process" do
      :ok = Supervisor.terminate_child(Localize.Supervisor, CustomRegistry)
      on_exit(fn -> Supervisor.restart_child(Localize.Supervisor, CustomRegistry) end)

      assert {:error, message} = CustomRegistry.register("smoot", @smoot)
      assert message =~ "not running"
      assert {:error, %RuntimeError{}} = CustomRegistry.register_batch(%{"smoot" => @smoot})
      assert CustomRegistry.get("smoot") == nil
      refute CustomRegistry.registered?("smoot")
      assert CustomRegistry.all() == %{}
      assert :ok = CustomRegistry.clear()

      start_supervised!(CustomRegistry)
      assert :ok = CustomRegistry.register("smoot", @smoot)
      assert CustomRegistry.get("smoot").base_unit == "meter"

      :ok = stop_supervised(CustomRegistry)
      assert {:ok, _pid} = Supervisor.restart_child(Localize.Supervisor, CustomRegistry)
    end
  end
end
