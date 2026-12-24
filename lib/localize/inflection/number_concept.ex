defmodule Localize.Inflection.NumberConcept do
  @moduledoc false

  # A number as the inflection functions write it, ported from the
  # upstream `NumberConcept`: digits in the locale's decimal format,
  # words from one of its RBNF rule sets, or digits spoken as words.
  # A rule set the locale lacks falls back to its default,
  # `spellout-numbering` (TR35's "default used when there is no context
  # for the number") or `digits-ordinal`, and that to the
  # best rules the locale has. Results are speakable strings.

  alias Localize.Inflection.SpeakableString

  # The locale's digits, spoken as written except where upstream speaks
  # a regional format as the language's own (`getAsDigits`).
  def digits(number, locale) do
    with {:ok, print} <- Localize.Number.to_string(number, locale: locale),
         {:ok, speak} <- spoken_digits(number, locale, print) do
      {:ok, SpeakableString.new(print, speak)}
    end
  end

  # Words from `spellout-<variant>`, by default `spellout-numbering`.
  def words(number, locale, variant \\ nil) do
    format_with_rule_sets(number, rule_sets("spellout-", variant, "numbering", :spellout), locale)
  end

  # Digits whose spoken form is the words (`asSpokenWords`). Where the
  # locale has no words for the number the digits are spoken, as CLDR's
  # root rules speak them.
  def spoken_words(number, locale, variant \\ nil) do
    with {:ok, print} <- Localize.Number.to_string(number, locale: locale) do
      case words(number, locale, variant) do
        {:ok, speak} -> {:ok, SpeakableString.new(print, speak)}
        {:error, _reason} -> {:ok, print}
      end
    end
  end

  # Digits whose spoken form is the cardinal words agreeing with
  # `grammar`, a map of grammatical options with string or atom values
  # (`%{grammatical_gender: "feminine", grammatical_case: "dative"}`):
  # the `spellout-cardinal` rule set `Localize.Number.Rbnf` chooses for
  # those features. Where the locale has none agreeing, its default words
  # are spoken, and where it has no words, the digits, as `spoken_words/3`.
  def spoken_cardinal(number, locale, grammar) do
    with {:ok, print} <- Localize.Number.to_string(number, locale: locale) do
      case cardinal_words(number, locale, grammar) do
        {:ok, speak} -> {:ok, SpeakableString.new(print, speak)}
        {:error, _reason} -> {:ok, print}
      end
    end
  end

  defp cardinal_words(number, locale, grammar) do
    options = [{:locale, locale} | Map.to_list(grammar)]

    case Localize.Number.Rbnf.to_string(number, :spellout_cardinal, options) do
      {:ok, words} -> {:ok, words}
      {:error, _no_agreeing_rule_set} -> words(number, locale)
    end
  end

  # Ordinal digits from `digits-<variant>`, by default `digits-ordinal`.
  def ordinal_digits(number, locale, variant \\ nil) do
    format_with_rule_sets(number, rule_sets("digits-", variant, "ordinal", :ordinal), locale)
  end

  # The number the locale's decimal format writes: 0.9999 and the `Decimal`
  # 1.0 are both written "1". `Localize.Number.source_number/2` reads the
  # digits, which have no sign. NaN and ±Infinity are written as themselves.
  def written(number, locale) do
    case Localize.Number.source_number(number, locale: locale) do
      %Decimal{coef: coef} = digits when is_integer(coef) -> %{digits | sign: sign(number)}
      not_finite -> not_finite
    end
  end

  defp sign(%Decimal{sign: sign}) do
    sign
  end

  # A negative zero is written with its sign, which `< 0` does not tell.
  defp sign(number) when is_float(number) do
    number
    |> Localize.Utils.Float.to_decimal()
    |> sign()
  end

  defp sign(number) when number < 0 do
    -1
  end

  defp sign(_number) do
    1
  end

  # The whole part of the number, truncated as upstream's `longValue`
  # truncates it. NaN and ±Infinity have none, and give `nil`.
  def whole(%Decimal{coef: coef}) when coef in [:NaN, :inf] do
    nil
  end

  def whole(number) when is_integer(number) do
    number
  end

  def whole(number) when is_float(number) do
    trunc(number)
  end

  def whole(%Decimal{} = number) do
    %Decimal{sign: sign, coef: coef, exp: exp} = Localize.Utils.Decimal.round(number, 0, :down)
    sign * coef * Integer.pow(10, exp)
  end

  defp rule_sets(prefix, nil, default, best) do
    [prefix <> default, best]
  end

  defp rule_sets(prefix, variant, default, best) do
    [prefix <> variant, prefix <> default, best]
  end

  defp format_with_rule_sets(number, [rule_set | fallbacks], locale) do
    case Localize.Number.Rbnf.to_string(number, rule_set, locale: locale) do
      {:error, _reason} when fallbacks != [] -> format_with_rule_sets(number, fallbacks, locale)
      result -> result
    end
  end

  # Austrian and Swiss German speak Germany's digits and Swiss Italian
  # Italy's; Swiss French speaks France's below sixty and Belgian
  # French its own, and both speak words above.
  defp spoken_digits(number, locale, print) do
    case Localize.validate_locale(locale) do
      {:ok, %{language: language, territory: territory}} ->
        regional_digits(language, territory, number, locale, print)

      {:error, _reason} ->
        {:ok, print}
    end
  end

  defp regional_digits(:de, territory, number, _locale, _print) when territory in [:AT, :CH] do
    Localize.Number.to_string(number, locale: "de-DE")
  end

  defp regional_digits(:it, :CH, number, _locale, _print) do
    Localize.Number.to_string(number, locale: "it-IT")
  end

  defp regional_digits(:fr, :CH, number, locale, _print) do
    if under_sixty?(whole(number)) do
      Localize.Number.to_string(number, locale: "fr-FR")
    else
      words(number, locale)
    end
  end

  defp regional_digits(:fr, :BE, number, locale, print) do
    if under_sixty?(whole(number)) do
      {:ok, print}
    else
      words(number, locale)
    end
  end

  defp regional_digits(_language, _territory, _number, _locale, print) do
    {:ok, print}
  end

  defp under_sixty?(nil) do
    false
  end

  defp under_sixty?(whole) do
    abs(whole) < 60
  end
end
