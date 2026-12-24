defmodule Localize.Locale.TransformerTest do
  # The stub provider's loaded state is a named table shared with the
  # loader process.
  use ExUnit.Case, async: false

  # Wraps every value it is given with the arguments it was called with.
  defmodule Recorder do
    @moduledoc false
    @behaviour Localize.Locale.Transformer

    @impl true
    def transform(locale, keys, options, value) do
      {:transformed, locale, keys, options, value}
    end
  end

  # The example in the `Localize.Locale.Transformer` moduledoc.
  defmodule Guillemets do
    @moduledoc false
    @behaviour Localize.Locale.Transformer

    @impl true
    def transform(
          _locale,
          [:delimiters],
          _options,
          %{quotation_start: %{default: "«"}} = delimiters
        ) do
      delimiters
      |> put_in([:quotation_start, :default], "«\u00A0")
      |> put_in([:quotation_end, :default], "\u00A0»")
    end

    def transform(_locale, _keys, _options, value) do
      value
    end
  end

  # The example in the transforming locale data guide.
  defmodule NarrowUnitSpaces do
    @moduledoc false
    @behaviour Localize.Locale.Transformer

    @ascii_space "\u0020"
    @nnbsp "\u202F"

    @impl true
    def transform(_locale, [:units, style, _category, _unit], _options, unit_formats)
        when style in [:short, :long] do
      narrow_unit_spaces(unit_formats)
    end

    def transform(_locale, _keys, _options, value) do
      value
    end

    defp narrow_unit_spaces(unit_formats) do
      Map.new(unit_formats, fn
        {grammatical_case, %{} = patterns} ->
          {grammatical_case, Map.new(patterns, &narrow_pattern_space/1)}

        other ->
          other
      end)
    end

    defp narrow_pattern_space({plural_category, [0, @ascii_space <> unit]}) do
      {plural_category, [0, @nnbsp <> unit]}
    end

    defp narrow_pattern_space(other) do
      other
    end
  end

  # The read chain of `Localize.Locale.get/3`, generated from the same
  # definition with a transformer, so this suite runs the transformed reads
  # that a host configuring one compiles.
  defmodule RecordedReads do
    @moduledoc false
    import Localize.Utils.Helpers, only: [is_keyword_list: 1]

    import Localize.Locale,
      only: [
        default_provider: 0,
        validate_provider: 1,
        load_and_store: 2,
        data_load_locale_id: 1,
        data_parents: 1,
        matched_locale_id_from: 1
      ]

    require Localize.Locale.Reads
    Localize.Locale.Reads.define(Localize.Locale.TransformerTest.Recorder)
  end

  defmodule GuillemetReads do
    @moduledoc false
    import Localize.Utils.Helpers, only: [is_keyword_list: 1]

    import Localize.Locale,
      only: [
        default_provider: 0,
        validate_provider: 1,
        load_and_store: 2,
        data_load_locale_id: 1,
        data_parents: 1,
        matched_locale_id_from: 1
      ]

    require Localize.Locale.Reads
    Localize.Locale.Reads.define(Localize.Locale.TransformerTest.Guillemets)
  end

  defmodule UnitSpaceReads do
    @moduledoc false
    import Localize.Utils.Helpers, only: [is_keyword_list: 1]

    import Localize.Locale,
      only: [
        default_provider: 0,
        validate_provider: 1,
        load_and_store: 2,
        data_load_locale_id: 1,
        data_parents: 1,
        matched_locale_id_from: 1
      ]

    require Localize.Locale.Reads
    Localize.Locale.Reads.define(Localize.Locale.TransformerTest.NarrowUnitSpaces)
  end

  # Fixed data for five locales. `en-GB` lacks `:only_en`, which its parent
  # `en` has, `de` is not loaded until the loader stores it, and `fr` holds
  # `en`'s data, named `en`, as a provider holds a fallback's data under the
  # locale it could not load.
  defmodule StaticProvider do
    @moduledoc false
    @behaviour Localize.Locale.Provider

    @data %{
      en: %{greeting: "hello", only_en: "from en"},
      fr: %{greeting: "hello", name: :en},
      "en-GB": %{greeting: "hiya"},
      de: %{greeting: "hallo"},
      und: %{greeting: "root"}
    }

    def table do
      __MODULE__
    end

    def load(locale_id) do
      {:ok, Map.get(@data, locale_id, %{})}
    end

    def store(locale_id, _data) do
      :ets.insert(table(), {locale_id})
      :ok
    end

    def loaded?(%Localize.LanguageTag{matched_locale_id: locale_id}) do
      loaded?(locale_id)
    end

    def loaded?(:de) do
      :ets.member(table(), :de)
    end

    def loaded?(_locale_id) do
      true
    end

    def get(%Localize.LanguageTag{matched_locale_id: locale_id}, keys, options) do
      get(locale_id, keys, options)
    end

    def get(locale_id, keys, _options) do
      value = get_in(Map.get(@data, locale_id, %{}), keys)

      if loaded?(locale_id) and not is_nil(value) do
        {:ok, value}
      else
        {:error, Localize.ItemNotFoundError.exception(locale: locale_id, keys: keys)}
      end
    end
  end

  setup do
    :ets.new(StaticProvider.table(), [:named_table, :public, :set])
    :ok
  end

  @keys [:delimiters, :quotation_start, :default]

  describe "the read with no options" do
    test "passes the value and the read's arguments to the transformer" do
      assert RecordedReads.get(:en, @keys, []) == {:ok, {:transformed, :en, @keys, [], "“"}}
    end

    test "passes a validated locale as the id of the locale whose data it is" do
      {:ok, tag} = Localize.validate_locale("en-AU")
      {:ok, value} = Localize.Locale.get(tag, @keys)

      assert RecordedReads.get(tag, @keys, []) ==
               {:ok, {:transformed, :"en-AU", @keys, [], value}}
    end

    test "passes a locale name as the id of the locale whose data it is" do
      assert RecordedReads.get("en", @keys, []) == {:ok, {:transformed, :en, @keys, [], "“"}}
    end

    test "passes an error by" do
      assert RecordedReads.get(:en, [:no_such_key], []) ==
               Localize.Locale.get(:en, [:no_such_key])
    end
  end

  describe "the read with options" do
    test "passes the options the provider was given" do
      assert RecordedReads.get(:en, @keys, purpose: :test) ==
               {:ok, {:transformed, :en, @keys, [purpose: :test], "“"}}
    end

    test "does not pass the options get/3 handles itself" do
      options = [provider: StaticProvider, fallback: false, fallback_to_default: false]

      assert RecordedReads.get(:en, [:greeting], options) ==
               {:ok, {:transformed, :en, [:greeting], [], "hello"}}
    end
  end

  describe "a locale the provider served from a fallback" do
    test "passes the id of the locale whose data it is, not the one read" do
      assert RecordedReads.get(:fr, [:greeting], provider: StaticProvider) ==
               {:ok, {:transformed, :en, [:greeting], [], "hello"}}
    end
  end

  describe "the read again after loading the locale" do
    test "passes the value read once the locale is loaded" do
      refute StaticProvider.loaded?(:de)

      assert RecordedReads.get(:de, [:greeting], provider: StaticProvider) ==
               {:ok, {:transformed, :de, [:greeting], [], "hallo"}}

      assert StaticProvider.loaded?(:de)
    end
  end

  describe "the walk through the parent locales" do
    test "passes the parent whose data the value is" do
      assert RecordedReads.get(:"en-GB", [:only_en], provider: StaticProvider, fallback: true) ==
               {:ok, {:transformed, :en, [:only_en], [], "from en"}}
    end

    test "passes a miss in every parent by" do
      assert {:error, %Localize.ItemNotFoundError{locale: :"en-GB"}} =
               RecordedReads.get(:"en-GB", [:nowhere], provider: StaticProvider, fallback: true)
    end
  end

  describe "the read from the default locale" do
    test "passes the default locale whose data the value is" do
      options = [provider: StaticProvider, fallback_to_default: :en]

      assert RecordedReads.get(:"en-GB", [:only_en], options) ==
               {:ok, {:transformed, :en, [:only_en], [], "from en"}}
    end

    test "passes a miss in the default locale by" do
      options = [provider: StaticProvider, fallback_to_default: :en]

      assert {:error, %Localize.ItemNotFoundError{locale: :"en-GB"}} =
               RecordedReads.get(:"en-GB", [:nowhere], options)
    end
  end

  describe "the example transformer" do
    test "puts a no-break space inside guillemets" do
      assert {:ok,
              %{quotation_start: %{default: "«\u00A0"}, quotation_end: %{default: "\u00A0»"}}} =
               GuillemetReads.get(:fr, [:delimiters], [])
    end

    test "returns other values as they are" do
      assert GuillemetReads.get(:en, [:delimiters], []) == Localize.Locale.get(:en, [:delimiters])
      assert GuillemetReads.get(:fr, @keys, []) == Localize.Locale.get(:fr, @keys)
    end
  end

  describe "the unit space example transformer" do
    test "writes a narrow no-break space between the number and the unit" do
      assert UnitSpaceReads.get(:en, [:units, :short, :mass, :microgram], []) ==
               {:ok,
                %{
                  display_name: "μg",
                  nominative: %{one: [0, "\u202Fμg"], other: [0, "\u202Fμg"]}
                }}
    end

    test "changes every grammatical case" do
      {:ok, formats} = UnitSpaceReads.get(:de, [:units, :long, :mass, :kilogram], [])

      for {grammatical_case, %{} = patterns} <- formats, {_plural, [0, text]} <- patterns do
        refute String.starts_with?(text, " "), "#{grammatical_case} #{inspect(text)}"
      end

      assert match?(%{dative: _}, formats)
    end

    test "leaves a compound pattern and the narrow style alone" do
      for keys <- [[:units, :long, :compound, :per], [:units, :narrow, :mass, :gram]] do
        assert UnitSpaceReads.get(:en, keys, []) == Localize.Locale.get(:en, keys)
      end
    end
  end

  describe "Localize.Locale.get/3 with no transformer configured" do
    test "returns the provider's value" do
      assert Localize.Locale.get(:en, @keys) == {:ok, "“"}
    end
  end
end
