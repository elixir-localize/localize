defmodule Localize.LanguageTag.PutLocaleKeywordTest do
  use ExUnit.Case, async: true

  alias Localize.LanguageTag

  # Each value is the one the parser reads from a valid `-u-` subtag, so the
  # oracle is the parser's own tag: setting that value on a plain tag gives
  # the same canonical id. One source per kind of keyword: a value from a
  # list (`co`, `ks`, `ca`, `hc`, `nu`, `ms`), a compound calendar, a
  # boolean (`kn`), a currency (`cu`), a region and a subdivision (`rg`,
  # `sd`), a time zone (`tz`) and reorder codes (`kr`).
  @sources [
    "en-u-co-phonebk",
    "en-u-ks-level1",
    "en-u-ca-islamic-civil",
    "en-u-ca-ethiopic-amete-alem",
    "en-u-hc-h12",
    "en-u-nu-arab",
    "en-u-ms-uksystem",
    "en-u-kn",
    "en-u-kn-false",
    "en-u-cu-eur",
    "en-u-rg-gbzzzz",
    "en-u-sd-gbsct",
    "en-u-tz-usnyc",
    "en-u-kr-latn-digit",
    "en-u-dx-thai"
  ]

  # A value of the wrong kind for each kind of keyword.
  @invalid [
    ks: :level1,
    co: :bogus,
    ca: :klingon,
    hc: :h25,
    kn: :maybe,
    kn: "true",
    cu: 42,
    cu: "eur",
    rg: 7,
    sd: :nowhere,
    tz: :mars,
    kr: [:nope],
    kr: [],
    dx: [:Zzzz9]
  ]

  setup do
    {:ok, base} = Localize.validate_locale("en")
    %{base: base}
  end

  describe "a valid value" do
    for source <- @sources do
      test "from #{source} gives the parser's canonical id", %{base: base} do
        {:ok, parsed} = Localize.validate_locale(unquote(source))

        for {key, value} <- set_keywords(parsed) do
          assert {:ok, tag} = LanguageTag.put_locale_keyword(base, key, value)
          assert tag.canonical_locale_id == parsed.canonical_locale_id
        end
      end
    end

    test "keeps the tag's subtags and locale ids", %{base: base} do
      {:ok, tag} = LanguageTag.put_locale_keyword(base, :co, :phonebook)

      assert {tag.language, tag.script, tag.territory} ==
               {base.language, base.script, base.territory}

      assert tag.matched_locale_id == base.matched_locale_id
      assert tag.resolved_locale_id == base.resolved_locale_id
    end

    # A list value keeps the order the tag gave: `-u-dx-` scripts were decoded
    # reversed, so `thai-laoo` canonicalized as `laoo-thai` and flipped again
    # each time the value was put back.
    for source <- ["en-u-dx-thai-laoo", "en-u-dx-laoo-thai", "en-u-kr-digit-latn-grek"] do
      test "#{source} keeps its order, read and put back", %{base: base} do
        {:ok, parsed} = Localize.validate_locale(unquote(source))
        assert parsed.canonical_locale_id == unquote(source)

        for {key, value} <- set_keywords(parsed) do
          {:ok, once} = LanguageTag.put_locale_keyword(base, key, value)
          {:ok, twice} = LanguageTag.put_locale_keyword(once, key, Map.fetch!(once.locale, key))
          assert once.canonical_locale_id == unquote(source)
          assert twice.canonical_locale_id == unquote(source)
        end
      end
    end

    test "nil removes the keyword" do
      {:ok, tag} = Localize.validate_locale("de-DE-u-co-phonebk")
      assert {:ok, cleared} = LanguageTag.put_locale_keyword(tag, :co, nil)
      assert cleared.canonical_locale_id == "de-DE"
    end
  end

  describe "an invalid value" do
    for {key, value} <- @invalid do
      test "#{inspect(key)} with #{inspect(value)} is an error, not a raise", %{base: base} do
        assert {:error, %Localize.InvalidSubtagError{}} =
                 LanguageTag.put_locale_keyword(base, unquote(key), unquote(Macro.escape(value)))
      end
    end
  end

  describe "an invalid key" do
    test "is an InvalidValueError", %{base: base} do
      assert {:error, %Localize.InvalidValueError{}} =
               LanguageTag.put_locale_keyword(base, :zz, :anything)

      assert {:error, %Localize.InvalidValueError{}} =
               LanguageTag.put_locale_keyword(base, "co", :phonebook)

      assert {:error, %Localize.InvalidValueError{}} =
               LanguageTag.put_locale_keyword(base, :__struct__, :phonebook)
    end
  end

  describe "anything that is not a language tag" do
    test "is an InvalidValueError" do
      for not_a_tag <- ["de", :de, nil, %{}, 42] do
        assert {:error, %Localize.InvalidValueError{}} =
                 LanguageTag.put_locale_keyword(not_a_tag, :kn, :yes)
      end
    end
  end

  describe "the numeric ordering keyword" do
    test "takes :yes, as the docs give it", %{base: base} do
      assert {:ok, tag} = LanguageTag.put_locale_keyword(base, :kn, :yes)
      assert tag.canonical_locale_id =~ "-kn"
    end
  end

  defp set_keywords(%LanguageTag{locale: keywords}) do
    keywords
    |> Map.from_struct()
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
  end
end
