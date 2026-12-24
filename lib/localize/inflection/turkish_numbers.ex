defmodule Localize.Inflection.TurkishNumbers do
  @moduledoc false

  # Turkish number spellout, sufficient for the vowel-harmony
  # classification of digit-final strings ("1961" harmonizes over
  # "bin dokuz yüz altmış bir"). Mirrors the CLDR Turkish spellout
  # rules for integers.

  alias Localize.Number.PluralRule.Operands

  @units {"", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"}
  @tens {"", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"}

  @ordinals %{
    "sıfır" => "sıfırıncı",
    "bir" => "birinci",
    "iki" => "ikinci",
    "üç" => "üçüncü",
    "dört" => "dördüncü",
    "beş" => "beşinci",
    "altı" => "altıncı",
    "yedi" => "yedinci",
    "sekiz" => "sekizinci",
    "dokuz" => "dokuzuncu",
    "on" => "onuncu",
    "yirmi" => "yirminci",
    "otuz" => "otuzuncu",
    "kırk" => "kırkıncı",
    "elli" => "ellinci",
    "altmış" => "altmışıncı",
    "yetmiş" => "yetmişinci",
    "seksen" => "sekseninci",
    "doksan" => "doksanıncı",
    "yüz" => "yüzüncü",
    "bin" => "bininci",
    "milyon" => "milyonuncu",
    "milyar" => "milyarıncı",
    "trilyon" => "trilyonuncu",
    "katrilyon" => "katrilyonuncu"
  }

  @doc """
  Spells out the magnitude of an integer or a finite `Decimal` in
  Turkish cardinal words, the digits after the point one by one.

  """
  def cardinal(%Decimal{} = number) do
    %Decimal{coef: coef, exp: exp} = Localize.Utils.Decimal.reduce(number)

    case Operands.integer_and_fraction(coef, exp) do
      {integer, 0, 0} -> cardinal(integer)
      {integer, count, fraction} -> cardinal(integer) <> " virgül " <> digits(fraction, count)
    end
  end

  def cardinal(0) do
    "sıfır"
  end

  def cardinal(number) when is_integer(number) do
    number
    |> abs()
    |> parts()
    |> Enum.join(" ")
    |> String.trim()
  end

  # The fraction digits with the zeros before the first of them.
  defp digits(fraction, count) do
    fraction
    |> fraction_digits(count)
    |> Enum.map_join(" ", &cardinal/1)
  end

  @doc false
  # The last `count` decimal digits of a non-negative integer, most
  # significant first: a fraction below 10^count with the zeros before its
  # first digit.
  @spec fraction_digits(non_neg_integer(), non_neg_integer()) :: [0..9]
  def fraction_digits(fraction, count) do
    place_digits(fraction, count, [])
  end

  defp place_digits(_fraction, 0, digits) do
    digits
  end

  defp place_digits(fraction, count, digits) when count > 0 do
    place_digits(div(fraction, 10), count - 1, [rem(fraction, 10) | digits])
  end

  defp parts(0) do
    []
  end

  defp parts(number) when number >= 1_000_000_000_000_000 do
    scale(number, 1_000_000_000_000_000, "katrilyon")
  end

  defp parts(number) when number >= 1_000_000_000_000 do
    scale(number, 1_000_000_000_000, "trilyon")
  end

  defp parts(number) when number >= 1_000_000_000 do
    scale(number, 1_000_000_000, "milyar")
  end

  defp parts(number) when number >= 1_000_000 do
    scale(number, 1_000_000, "milyon")
  end

  defp parts(number) when number >= 1000 do
    prefix = div(number, 1000)

    lead =
      if prefix == 1 do
        ["bin"]
      else
        parts(prefix) ++ ["bin"]
      end

    lead ++ parts(rem(number, 1000))
  end

  defp parts(number) when number >= 100 do
    prefix = div(number, 100)

    lead =
      if prefix == 1 do
        ["yüz"]
      else
        [elem(@units, prefix), "yüz"]
      end

    lead ++ parts(rem(number, 100))
  end

  defp parts(number) when number >= 10 do
    [elem(@tens, div(number, 10))] ++ parts(rem(number, 10))
  end

  defp parts(number) do
    [elem(@units, number)]
  end

  defp scale(number, unit, word) do
    parts(div(number, unit)) ++ [word] ++ parts(rem(number, unit))
  end

  @doc """
  Spells out the magnitude of a number in Turkish ordinal words
  (the final word takes the ordinal form).

  """
  def ordinal(number) do
    case cardinal(number) |> String.split(" ") |> Enum.reverse() do
      [] ->
        ""

      [last | rest] ->
        [Map.get(@ordinals, last, last) | rest] |> Enum.reverse() |> Enum.join(" ")
    end
  end
end
