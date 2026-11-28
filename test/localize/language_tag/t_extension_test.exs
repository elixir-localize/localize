defmodule Localize.LanguageTag.TExtensionTest do
  use ExUnit.Case, async: true

  alias Localize.LanguageTag.T

  describe "validate_locale/1 with a -t- extension" do
    test "populates the transform struct with the source language" do
      {:ok, tag} = Localize.validate_locale("de-t-en")
      assert %T{} = tag.transform

      assert %Localize.LanguageTag{
               language: :en,
               requested_locale_id: "en",
               resolved_locale_id: :en
             } =
               tag.transform.language
    end

    test "decodes a transform mechanism keyword" do
      {:ok, tag} = Localize.validate_locale("ja-t-it-m0-ungegn")
      assert tag.transform.m0 == :ungegn

      assert %Localize.LanguageTag{language: :it, requested_locale_id: "it"} =
               tag.transform.language
    end

    test "decodes a mechanism value list with a trailing date" do
      {:ok, tag} = Localize.validate_locale("ja-t-it-m0-ungegn-2007")
      assert tag.transform.m0 == [:ungegn, {2007}]
    end

    test "decodes a full date subtag" do
      {:ok, tag} = Localize.validate_locale("ja-t-it-m0-ungegn-20071125")
      assert tag.transform.m0 == [:ungegn, {2007, 11, 25}]
    end

    test "decodes the hybrid keyword" do
      {:ok, tag} = Localize.validate_locale("en-t-de-h0-hybrid")
      assert tag.transform.h0 == :hybrid
    end

    test "decodes x0 private use subtags as a string list" do
      {:ok, tag} = Localize.validate_locale("en-t-de-x0-custom-stuff")
      assert tag.transform.x0 == ["custom", "stuff"]
    end

    test "decodes keyboard and input method keywords" do
      {:ok, tag} = Localize.validate_locale("en-t-k0-dvorak")
      assert tag.transform.k0 == :dvorak

      {:ok, tag} = Localize.validate_locale("zh-t-i0-pinyin")
      assert tag.transform.i0 == :pinyin
    end

    test "rejects an invalid keyword value" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.validate_locale("en-t-de-m0-bogus")
    end

    test "rejects a mechanism list where the date is not last" do
      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.validate_locale("und-t-ru-m0-2007-ungegn")
    end
  end

  describe "encode/1" do
    test "encodes populated fields as BCP 47 key and value pairs" do
      {:ok, tag} = Localize.validate_locale("ja-t-it-m0-ungegn-2007")
      assert T.encode(tag.transform) == [{"m0", "ungegn-2007"}]
    end

    test "excludes the language field and nil fields" do
      {:ok, tag} = Localize.validate_locale("en-t-de-h0-hybrid")
      assert T.encode(tag.transform) == [{"h0", "hybrid"}]
    end
  end

  describe "to_string/1" do
    test "renders the transform language followed by keywords" do
      {:ok, tag} = Localize.validate_locale("ja-t-it-m0-ungegn")
      assert T.to_string(tag.transform) == "it-m0-ungegn"
    end

    test "renders private use transforms" do
      {:ok, tag} = Localize.validate_locale("en-t-de-x0-custom-stuff")
      assert T.to_string(tag.transform) == "de-x0-custom-stuff"
    end

    test "renders a keyword-only transform without a language" do
      {:ok, tag} = Localize.validate_locale("en-t-k0-dvorak")
      assert T.to_string(tag.transform) == "k0-dvorak"
    end

    test "renders an empty map as an empty string" do
      assert T.to_string(%{}) == ""
    end

    test "round-trips a date subtag with two-digit month and day" do
      {:ok, tag} = Localize.validate_locale("ja-t-it-m0-ungegn-20071125")
      assert T.to_string(tag.transform) == "it-m0-ungegn-20071125"
    end
  end

  describe "canonicalize_transform_keys/1" do
    test "passes a tag with an empty transform through unchanged" do
      {:ok, parsed} = Localize.LanguageTag.parse("en")
      assert {:ok, ^parsed} = T.canonicalize_transform_keys(parsed)
    end

    test "lifts a parsed transform map into the struct" do
      {:ok, parsed} = Localize.LanguageTag.parse("en-t-de-h0-hybrid")
      assert is_map(parsed.transform)
      refute is_struct(parsed.transform)

      {:ok, canonical} = T.canonicalize_transform_keys(parsed)
      assert %T{h0: :hybrid} = canonical.transform
    end

    test "returns an error for an invalid keyword value" do
      {:ok, parsed} = Localize.LanguageTag.parse("en-t-de-m0-bogus")

      assert {:error, %Localize.InvalidSubtagError{key: "m0", value: "bogus"}} =
               T.canonicalize_transform_keys(parsed)
    end

    # A `-t-` field value is a date of 4, 6 or 8 digits. Any other run of
    # digits reached `make_date_tuple/1`, which has no clause for it, so
    # `validate_locale/1` raised where it documents an error tuple.
    test "rejects a numeric value that is not a date" do
      assert {:error, %Localize.InvalidLocaleError{}} = Localize.validate_locale("de-t-d0-123")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.validate_locale("en-t-m0-12345")
    end

    test "rejects a keyword without a value" do
      assert {:error, %Localize.InvalidLocaleError{}} = Localize.validate_locale("de-t-en-m0")

      assert {:error, %Localize.InvalidLocaleError{}} =
               Localize.validate_locale("de-t-en-m0-9-iso")
    end
  end
end
