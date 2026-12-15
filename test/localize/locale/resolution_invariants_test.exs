defmodule Localize.Locale.ResolutionInvariantsTest do
  use ExUnit.Case, async: true

  alias Localize.LanguageTag
  alias Localize.Locale.Inheritance
  alias Localize.Locale.Resolution.Invariants
  alias Localize.SupplementalData

  # The invariants the laws of `Localize.Locale.Resolution` assume, checked
  # over the tables Localize ships (plans/formal-verification.md). A CLDR
  # update that breaks one fails here, at generation, rather than in a
  # proof.

  @components [:main, :collations, :grammatical_features, :plurals, :segmentations]

  # The longest walk from a listed parent to the root, over every
  # component, was three steps in CLDR 49 (the main component). A data
  # update that lengthens it fails below, and the bound the laws state
  # moves with it.
  @parent_walk_fuel 3

  describe "the likely subtags shape" do
    test "the shipped table has the shape the laws assume" do
      assert Invariants.likely_shaped?(SupplementalData.likely_subtags())
    end

    test "a value that is not a language, script and territory is refused" do
      refute Invariants.likely_shaped?(%{
               {"aa", nil, nil} => %{language: "aa", script: "Latn", territory: :ET}
             })

      refute Invariants.likely_shaped?(%{{"aa", nil, nil} => {:aa, :Latn, :ET}})
      refute Invariants.likely_shaped?([])
    end
  end

  describe "the likely subtags completeness" do
    test "every shipped value gives a script and a territory" do
      assert Invariants.likely_complete?(SupplementalData.likely_subtags())
    end

    test "a value without a script or territory, or with an unknown one, is refused" do
      for {script, territory} <- [{nil, :ET}, {:Zzzz, :ET}, {:Latn, nil}, {:Latn, :ZZ}] do
        refute Invariants.likely_complete?(%{
                 {"aa", nil, nil} => %{language: "aa", script: script, territory: territory}
               })
      end

      refute Invariants.likely_complete?(%{{"aa", nil, nil} => {:aa, :Latn, :ET}})
      refute Invariants.likely_complete?([])
    end
  end

  describe "the likely subtags und values" do
    test "every shipped und value is keyed by a script no key refines by its territory" do
      assert Invariants.und_closed?(SupplementalData.likely_subtags())
    end

    test "an und value keyed without a script, or refined by its territory, is refused" do
      cpmn = %{language: "und", script: :Cpmn, territory: :CY}

      refute Invariants.und_closed?(%{{"und", nil, nil} => cpmn})
      refute Invariants.und_closed?(%{{"und", nil, "CY"} => cpmn})

      refute Invariants.und_closed?(%{
               {"und", "Cpmn", nil} => cpmn,
               {"und", "Cpmn", "CY"} => %{language: "el", script: :Cpmn, territory: :CY}
             })

      assert Invariants.und_closed?(%{{"und", "Cpmn", "CY"} => cpmn})
      assert Invariants.und_closed?(%{{"und", nil, nil} => %{cpmn | language: "en"}})
      refute Invariants.und_closed?([])
    end

    # plans/formal-verification.md's table that meets I1 and breaks L5.
    test "the table that meets I1 and breaks L5 is refused" do
      likely_subtags = %{
        {"und", "Cpmn", nil} => %{language: "und", script: :Cpmn, territory: :CY},
        {"und", "Abcd", nil} => %{language: "und", script: :Cpmn, territory: :CY},
        {"und", "Abcd", "CY"} => %{language: "fr", script: :Latn, territory: :FR}
      }

      refute Invariants.und_closed?(likely_subtags)
    end
  end

  describe "I1, likely subtags closure" do
    test "every likely subtags value is a fixed point of maximize" do
      assert Invariants.closed?(SupplementalData.likely_subtags())
    end

    test "the Nila entry it leaves out is a subtag no tag can carry" do
      assert %{language: "nil"} = Map.fetch!(SupplementalData.likely_subtags(), {"nil", nil, nil})

      assert {:error, %Localize.InvalidSubtagError{reason: :not_representable}} =
               LanguageTag.parse("nil")
    end

    # A value with a language other than `und` and every subtag set is
    # complete, so maximize returns it as it is: only a value whose language
    # is `und`, as CLDR's `und-Cpmn-CY` is, can fail to be a fixed point.
    test "an und value that maximizes further is refused" do
      likely_subtags = %{
        {"und", "Cpmn", nil} => %{language: "und", script: :Cpmn, territory: :CY},
        {"und", "Cpmn", "CY"} => %{language: "el", script: :Cpmn, territory: :CY}
      }

      refute Invariants.closed?(likely_subtags)
    end
  end

  describe "the parent locales shape" do
    test "every component's parents are subtags" do
      for component <- @components do
        assert Invariants.parents_shaped?(Inheritance.parent_locales_by_subtags(component)),
               "a parent in #{inspect(component)} is not subtags"
      end
    end

    test "a parent that is not subtags is refused" do
      refute Invariants.parents_shaped?(%{{:aa, nil, nil, []} => {:und, nil, nil, :none}})
      refute Invariants.parents_shaped?(%{{:aa, nil, nil, []} => {:und, nil, nil, [:x | :y]}})
      refute Invariants.parents_shaped?(%{{:aa, nil, nil, []} => {"und", nil, nil, []}})
      refute Invariants.parents_shaped?(%{{:aa, nil, nil, []} => :und})
      refute Invariants.parents_shaped?([])
    end
  end

  describe "I2, the parent walk ends" do
    test "from every listed parent, in every component, within the fuel" do
      likely_subtags = SupplementalData.likely_subtags()

      for component <- @components do
        parent_locales = Inheritance.parent_locales_by_subtags(component)

        assert Invariants.parent_walks_end?(
                 parent_locales,
                 component,
                 likely_subtags,
                 @parent_walk_fuel
               ),
               "a parent walk in #{inspect(component)} takes more than #{@parent_walk_fuel} steps"
      end
    end

    test "a listed parent that truncates back to its child is refused" do
      parent_locales = %{{:aa, nil, nil, []} => {:aa, nil, :BB, []}}

      refute Invariants.parent_walks_end?(parent_locales, :collations, %{}, 100)
    end

    test "size counts the subtags truncation removes" do
      assert Invariants.size({:und, nil, nil, []}) == 0
      assert Invariants.size({:en, nil, nil, []}) == 1
      assert Invariants.size({:be, :Cyrl, :BY, ["tarask"]}) == 4
    end
  end

  describe "I3, index identity" do
    test "no two subtags name the same CLDR locale id" do
      assert Invariants.index_injective?(LanguageTag.locale_id_index())
    end

    test "every CLDR locale id is indexed under the subtags it parses to" do
      index = LanguageTag.locale_id_index()
      locale_ids = SupplementalData.all_locale_ids()

      assert map_size(index) == length(locale_ids)

      for locale_id <- locale_ids do
        subtags =
          locale_id
          |> Atom.to_string()
          |> LanguageTag.parse!()
          |> LanguageTag.canonicalize!()
          |> LanguageTag.subtags_key()

        assert Map.fetch(index, subtags) == {:ok, locale_id}
      end
    end

    test "an index naming one locale twice is refused" do
      index = %{{:en, nil, nil, []} => :en, {:en, :Latn, nil, []} => :en}

      refute Invariants.index_injective?(index)
    end
  end
end
