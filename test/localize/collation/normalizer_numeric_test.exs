defmodule Localize.Collation.NormalizerNumericTest do
  use ExUnit.Case, async: true

  alias Localize.Collation
  alias Localize.Collation.Normalizer

  describe "Normalizer.nfd/1 canonical reordering" do
    test "swaps combining marks into canonical order" do
      # U+0301 (ccc 230) must come after U+0323 (ccc 220).
      assert Normalizer.nfd("a\u0301\u0323") == "a\u0323\u0301"
    end

    test "reorders across multiple passes" do
      # ccc: U+05AE = 228, U+0301 = 230, U+0323 = 220.
      assert Normalizer.normalize_to_codepoints("a\u05AE\u0301\u0323", true) ==
               [0x61, 0x0323, 0x05AE, 0x0301]
    end

    test "an empty string normalizes to an empty string" do
      assert Normalizer.nfd("") == ""
    end

    test "canonically equivalent strings compare equal with normalization" do
      assert Collation.compare("a\u0301\u0323", "a\u0323\u0301", normalization: true) == :eq
    end
  end

  describe "numeric collation" do
    test "sorts by numeric value rather than digit sequence" do
      assert Collation.sort(["a10", "a2", "a007", "a7"], numeric: true) ==
               ["a2", "a007", "a7", "a10"]
    end

    test "leading zeros do not affect the numeric value" do
      assert Collation.compare("07", "7", numeric: true) == :eq
      assert Collation.compare("0", "00", numeric: true) == :eq
    end

    test "mixed digit and letter runs compare run by run" do
      assert Collation.compare("a1b2", "a1b10", numeric: true) == :lt

      assert Collation.sort(["a1b2", "a1b10", "a1a9"], numeric: true) ==
               ["a1a9", "a1b2", "a1b10"]
    end

    test "non-ASCII decimal digits participate in numeric ordering" do
      # Arabic-Indic 12 sorts before 21.
      assert Collation.compare("١٢", "٢١", numeric: true) == :lt
    end

    test "non-ASCII digit values come from the block zero, not cp mod 10" do
      # The Arabic-Indic block starts at U+0660 (2 mod 10), so a
      # rem(cp, 10) valuation wraps: ٩ (9) would value below ١ (1).
      assert Collation.compare("٢", "١٠", numeric: true) == :lt
      assert Collation.compare("١", "٩", numeric: true) == :lt

      assert Collation.sort(["١٠", "٢", "١", "٩"], numeric: true) ==
               ["١", "٢", "٩", "١٠"]
    end

    test "digits with the same numeric value compare equal across scripts" do
      # Arabic-Indic zero equals ASCII zero, and ٧ equals 7.
      assert Collation.compare("٠", "0", numeric: true) == :eq
      assert Collation.compare("٧", "7", numeric: true) == :eq
    end

    test "a digit run inside letters compares equal regardless of zero padding" do
      assert Collation.compare("a01b", "a1b", numeric: true) == :eq
    end
  end

  # TR35 `kn`: "The computed primary weights are all at the start of the
  # digit reordering group." Expected orders from ICU 79.
  describe "numeric weights" do
    test "sort at the start of the digit group, as TR35's example does" do
      assert Collation.sort(["a$", "aa", "a12", "a⓪", "a0", "a2"], numeric: true) ==
               ["a$", "a0", "a2", "a12", "a⓪", "aa"]
    end

    test "sort after the currency symbols" do
      assert Collation.sort(["10", "€", "9", "$", "/", "0", "@", ":", "a", "A"], numeric: true) ==
               [":", "@", "/", "$", "€", "0", "9", "10", "a", "A"]

      assert Collation.compare("1$", "1,000", numeric: true, alternate: :shifted) == :lt
    end

    test "are never variable" do
      assert Collation.sort(["1", "$1", "2", "$2", "10"],
               numeric: true,
               alternate: :shifted,
               max_variable: :currency
             ) == ["1", "$1", "2", "$2", "10"]

      assert Collation.compare("1", "$1",
               numeric: true,
               alternate: :shifted,
               max_variable: :currency
             ) == :eq
    end

    test "move with the digit group when it is reordered" do
      assert Collation.sort(["a", "1", "10", "2", "$", "b"], locale: "en-u-kn-kr-latn-digit") ==
               ["$", "a", "b", "1", "2", "10"]

      assert Collation.sort(["$10", "$1", "α", "$0", "$2", "1"], locale: "el-u-kn") ==
               ["$0", "$1", "$2", "$10", "1", "α"]

      assert Collation.sort(["あ1", "あ10", "あ2", "1", "€", "あ"], locale: "ja-u-kn") ==
               ["€", "1", "あ", "あ1", "あ2", "あ10"]
    end

    test "take the root's digit group in a tailoring that moves the digits" do
      assert Collation.sort(["€", "0", "10", "9", "A", "$"], locale: "en-US-u-kn-va-posix") ==
               ["€", "0", "9", "10", "$", "A"]
    end

    test "split a run longer than 254 digits as ICU does" do
      ones = String.duplicate("1", 254)

      assert Collation.compare("1" <> String.duplicate("0", 254), ones, numeric: true) == :lt
      assert Collation.compare(ones <> "0", ones <> "00", numeric: true) == :eq
      assert Collation.compare(ones <> "01", ones <> "1", numeric: true) == :eq
      assert Collation.compare(ones <> "9", ones <> "11", numeric: true) == :lt
      assert Collation.compare(String.duplicate("0", 300) <> "1", "1", numeric: true) == :eq
    end
  end
end
