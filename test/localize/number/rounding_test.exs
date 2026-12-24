defmodule Localize.Number.RoundingTest do
  use ExUnit.Case, async: true

  # The format paths of `Localize.Number.to_string/2` and `to_parts/2`
  # against a reference model of its rounding. The model is written from
  # ECMA-402, TR35 and the documented options in integer arithmetic, and calls
  # nothing in Localize or `Decimal`, so a defect in the library's rounding
  # cannot also be in the expected digits.
  #
  # The laws in `laws/` prove the functions of
  # `Localize.Number.Format.Rounding` for the inputs they require, and the
  # tests beside them that the formatter calls those functions with inputs of
  # that kind. The laws share the model's reading of the specifications, so
  # these tests check what is written from end to end, and that the compact
  # rules of every locale are ones the law of compact notation takes.

  alias Localize.Locale.Provider.Cache
  alias Localize.Number

  @modes [:down, :up, :floor, :ceiling, :half_even, :half_up, :half_down]

  # {name, options, model}. `:defaults` are the pattern's fraction digits,
  # `:increment` the pattern's or the currency's `{coefficient, exponent}`.
  @formats [
    {"standard", [], %{defaults: {0, 3}}},
    {"percent", [format: :percent], %{defaults: {0, 0}, multiplier: 100}},
    {"pattern", [format: "#,##0.0#"], %{defaults: {1, 2}}},
    {"pattern increment", [format: "#,##0.05"], %{defaults: {2, 2}, increment: {5, -2}}},
    {"currency", [currency: :USD], %{defaults: {2, 2}}},
    {"accounting", [currency: :USD, format: :accounting], %{defaults: {2, 2}}},
    {"currency without digits", [currency: :JPY], %{defaults: {0, 0}}},
    {"cash", [currency: :CHF, currency_digits: :cash], %{defaults: {2, 2}, increment: {5, -2}}},
    {"cash pattern", [currency: :CHF, currency_digits: :cash, format: "¤#,##0.00"],
     %{defaults: {2, 2}, increment: {5, -2}}},
    {"integer currency digits", [currency: :USD, currency_digits: 1], %{defaults: {1, 1}}},
    {"long", [currency: :USD, format: :currency_long], %{defaults: {2, 2}}},
    {"long cash", [currency: :CHF, currency_digits: :cash, format: :currency_long],
     %{defaults: {2, 2}, increment: {5, -2}}},
    {"long with symbol cash",
     [currency: :CHF, currency_digits: :cash, format: :currency_long_with_symbol],
     %{defaults: {2, 2}, increment: {5, -2}}},
    {"compact short", [format: :short], %{notation: :compact}},
    {"compact long", [format: :long], %{notation: :compact}},
    {"compact currency", [format: :short, currency: :USD], %{notation: :compact}},
    {"compact cash", [format: :short, currency: :CHF, currency_digits: :cash],
     %{notation: :compact, increment: {5, -2}}},
    {"iso digits", [currency: :CHF, currency_digits: :iso], %{defaults: {2, 2}}},
    {"three digits", [currency: :KWD], %{defaults: {3, 3}}},
    {"no symbol", [currency: :CHF, currency_digits: :cash, format: :currency_no_symbol],
     %{defaults: {2, 2}, increment: {5, -2}}},
    {"permille", [format: "#,##0.#‰"], %{defaults: {0, 1}, multiplier: 1000}},
    {"significant pattern", [format: "@@#"], %{defaults: {0, 0}, significant: {2, 3}}},
    {"scientific", [format: :scientific], %{notation: :scientific}},
    {"scientific cash", [format: "¤#E0", currency: :CHF, currency_digits: :cash],
     %{notation: :scientific, increment: {5, -2}, currency: {2, 2}}},
    {"scientific pattern", [format: "0.00E0"],
     %{notation: :scientific, precision: {:fraction, 2, 2}}},
    {"engineering", [format: :engineering],
     %{notation: :engineering, precision: {:fraction, 0, 6}}}
  ]

  @digit_options [
    [],
    [fractional_digits: 0],
    [fractional_digits: 2],
    [max_fractional_digits: 1],
    [min_fractional_digits: 1, max_fractional_digits: 4],
    [max_significant_digits: 1],
    [max_significant_digits: 3],
    [min_significant_digits: 2],
    [min_significant_digits: 3, max_significant_digits: 5],
    [max_significant_digits: 2, max_fractional_digits: 1, rounding_priority: :more_precision],
    [max_significant_digits: 2, max_fractional_digits: 1, rounding_priority: :less_precision],
    [max_significant_digits: 1, max_fractional_digits: 4, rounding_priority: :more_precision],
    [max_significant_digits: 1, max_fractional_digits: 4, rounding_priority: :less_precision],
    [round_nearest: 25],
    [round_nearest: 0.05],
    [round_nearest: 0.5, max_fractional_digits: 2],
    [round_nearest: 0],
    [fractional_digits: 2, trailing_zero_display: :strip_if_integer]
  ]

  # Written as strings, so the model reads the digits and no float.
  @numbers ~w(0 1 5 95 999 1000 1234 1250 9995 999500 1050000 1400000
              0.05 0.125 0.5 0.95 1.005 1.23 1.25 2.675 9.995 99.95 999.95 1234.565
              0.000123 0.00995 1.0e-7 5.0e-324 2.2250738585072014e-308 1.5e21)

  for {name, _format, _model} <- @formats do
    test "#{name} rounds every number, option and mode as specified" do
      {name, format, model} = List.keyfind(formats(), unquote(name), 0)

      failures =
        for text <- @numbers,
            sign <- [1, -1],
            number <- forms(text, sign),
            digits <- @digit_options,
            mode <- @modes,
            options = [locale: :en, rounding_mode: mode] ++ format ++ digits,
            expected = expected(text, sign, mode, Map.new(digits), model),
            actual = digits_shown(number, options),
            actual != expected do
          {number, options, expected: expected, actual: actual}
        end

      assert Enum.empty?(failures), failure_message(name, failures)
    end
  end

  # The law of compact notation requires rules in ascending order whose
  # patterns have an integer digit. Each locale is read and not stored,
  # since they do not all fit in the memory the provider keeps them in. CI has
  # the data of the test locales only.
  test "the compact rules of every locale present are in order and have an integer digit" do
    checked =
      for locale <- Localize.supported_locales(),
          {system, formats} <- number_formats(locale),
          {style, [[number, %{}] | _] = rules} when is_integer(number) <- Map.to_list(formats) do
        widths = for [number, %{other: [_format, _zeros]}] <- rules, do: width(number)
        zeros = for [_number, %{other: [_format, zeros]}] <- rules, do: zeros

        assert {locale, system, style, length(widths)} == {locale, system, style, length(rules)}
        assert {locale, system, style, widths} == {locale, system, style, Enum.sort(widths)}
        assert {locale, system, style, Enum.min(zeros) >= 1} == {locale, system, style, true}
        style
      end

    assert Enum.all?([:currency_short, :decimal_long, :decimal_short], &(&1 in checked))
  end

  # The locale data already in the cache, read without loading: a load
  # generates or downloads a locale that is absent or out of date, and CI
  # has the test locales only.
  defp number_formats(locale) do
    case Cache.get(locale) do
      {:ok, data} -> data.number_formats
      {:error, _absent_or_stale} -> %{}
    end
  end

  defp width(number) do
    number
    |> Integer.digits()
    |> length()
  end

  defp formats do
    @formats
  end

  defp failure_message(name, failures) do
    step = 1 + div(length(failures), 6)
    examples = Enum.take_every(failures, step)

    "#{length(failures)} of #{name} differ, such as #{inspect(examples, pretty: true, width: 150)}"
  end

  # ── What the library writes ────────────────────────────────

  # The digits shown, with the exponent they are written with: "-1.25", "1.3"
  # with "K" is {"1.3", 3}. The parts must join to the string.
  defp digits_shown(number, options) do
    {:ok, parts} = Number.to_parts(number, options)
    {:ok, string} = Number.to_string(number, options)
    assert Enum.map_join(parts, & &1.value) == string

    # The accounting format writes a negative amount in parentheses.
    minus = minus_shown(part(parts, :minus_sign), string)
    fraction = part(parts, :fraction)

    {minus <> part(parts, :integer) <> point(fraction) <> fraction, exponent(parts)}
  end

  defp minus_shown("", "(" <> _amount) do
    "-"
  end

  defp minus_shown(minus, _string) do
    minus
  end

  defp part(parts, type) do
    Enum.map_join(Enum.filter(parts, &(&1.type == type)), & &1.value)
  end

  defp point("") do
    ""
  end

  defp point(_fraction) do
    "."
  end

  defp exponent(parts) do
    compact = String.trim(part(parts, :compact))

    case {part(parts, :exponent_integer), compact} do
      {"", ""} -> 0
      {"", unit} -> unit_exponent(unit)
      {digits, _unit} -> String.to_integer(part(parts, :exponent_minus_sign) <> digits)
    end
  end

  defp unit_exponent(unit) do
    Map.fetch!(
      %{
        "K" => 3,
        "M" => 6,
        "B" => 9,
        "T" => 12,
        "thousand" => 3,
        "million" => 6,
        "billion" => 9,
        "trillion" => 12
      },
      unit
    )
  end

  # A `Decimal` has a negative zero, an integer has none, and a float's is
  # written `-0.0`.
  defp forms("0", -1) do
    [struct!(Decimal, sign: -1, coef: 0, exp: 0), -0.0]
  end

  defp forms(text, sign) do
    {coefficient, exponent} = parse(text)
    decimal = struct!(Decimal, sign: sign, coef: coefficient, exp: exponent)

    float =
      if String.contains?(text, ".") do
        [sign * String.to_float(text)]
      else
        [sign * String.to_integer(text), sign * String.to_integer(text) * 1.0]
      end

    [decimal | float]
  end

  # ── The reference model ────────────────────────────────────

  # A magnitude is `{coefficient, exponent}`, both integers.
  defp parse(text) do
    {digits, exponent} =
      case String.split(text, "e") do
        [digits] -> {digits, 0}
        [digits, exponent] -> {digits, String.to_integer(exponent)}
      end

    case String.split(digits, ".") do
      [integer] ->
        trim({String.to_integer(integer), exponent})

      [integer, "0"] ->
        trim({String.to_integer(integer), exponent})

      [integer, fraction] ->
        trim({String.to_integer(integer <> fraction), exponent - String.length(fraction)})
    end
  end

  defp trim({0, _exponent}) do
    {0, 0}
  end

  defp trim({coefficient, exponent}) when rem(coefficient, 10) == 0 do
    trim({div(coefficient, 10), exponent + 1})
  end

  defp trim(value) do
    value
  end

  defp expected(text, sign, mode, digits, model) do
    {coefficient, exponent} = parse(text)
    value = {coefficient * Map.get(model, :multiplier, 1), exponent}
    mode = magnitude_mode(mode, sign)

    increment = increment(digits, model)
    notation = Map.get(model, :notation, :fixed)
    {shown, power} = notate(notation, value, increment, digits, model, mode)
    {minus(sign) <> shown, power}
  end

  defp minus(1) do
    ""
  end

  defp minus(-1) do
    "-"
  end

  defp magnitude_mode(:floor, sign) do
    if sign == 1 do
      :down
    else
      :up
    end
  end

  defp magnitude_mode(:ceiling, sign) do
    if sign == 1 do
      :up
    else
      :down
    end
  end

  defp magnitude_mode(mode, _sign) do
    mode
  end

  defp increment(%{round_nearest: nearest}, _model) do
    Map.fetch!(%{25 => {25, 0}, 0.05 => {5, -2}, 0.5 => {5, -1}, 0 => nil}, nearest)
  end

  defp increment(_digits, model) do
    Map.get(model, :increment)
  end

  defp notate(:fixed, value, increment, digits, model, mode) do
    precision = precision(digits, model.defaults, value, mode, Map.get(model, :significant))
    {write(value, increment, precision, digits, mode), 0}
  end

  # The value is rounded to its increment, then divided by the largest unit it
  # reaches, and by the next when its mantissa rounds up to 1000.
  defp notate(:compact, value, increment, digits, _model, mode) do
    value = to_increment(value, increment, mode)
    power = min(max(div(magnitude(value), 3) * 3, 0), 12)
    mantissa = shift(value, -power)
    rounded = settle(mantissa, compact_precision(digits, mantissa, mode), mode)

    if magnitude(rounded) == 3 and power < 12 do
      {write(shift(rounded, -3), nil, compact_precision(digits, {1, 0}, mode), digits, mode),
       power + 3}
    else
      {write(rounded, nil, compact_precision(digits, rounded, mode), digits, mode), power}
    end
  end

  # The mantissa has one integer digit, or in engineering notation up to three,
  # and keeps the pattern's digits, or every digit, unless some are asked for.
  defp notate(notation, value, increment, digits, model, mode) do
    power = power(notation, value)
    precision = scientific_precision(digits, model, shift(value, -power), mode)
    carried = power(notation, settle_scaled(value, power, increment, precision, mode))

    # A mantissa that rounds up into a new digit is written at the next
    # exponent, for which its digits are chosen again (ECMA-402's
    # `ComputeExponent`).
    precision = scientific_precision(digits, model, shift(value, -carried), mode)
    rounded = settle_scaled(value, carried, increment, precision, mode)
    {write(shift(rounded, -carried), nil, minimum_only(precision), digits, mode), carried}
  end

  # Significant digits round before an increment, and fraction digits, which
  # are the mantissa's, after it.
  defp settle_scaled(value, _power, increment, {:significant, _, _} = precision, mode) do
    value
    |> settle(precision, mode)
    |> to_increment(increment, mode)
  end

  defp settle_scaled(value, power, increment, precision, mode) do
    value
    |> to_increment(increment, mode)
    |> shift(-power)
    |> settle(precision, mode)
    |> shift(power)
  end

  defp minimum_only({kind, minimum, _maximum}) do
    {kind, minimum, 400}
  end

  defp power(:scientific, value) do
    magnitude(value)
  end

  defp power(:engineering, value) do
    Integer.floor_div(magnitude(value), 3) * 3
  end

  defp compact_precision(digits, mantissa, mode) do
    if digits_given?(digits) do
      precision(digits, {0, 3}, mantissa, mode)
    else
      {:fraction, 0, max(1 - magnitude(mantissa), 0)}
    end
  end

  # The digits asked for take the place of the pattern's. TR35: "#E0" has
  # infinite precision, more than any number here has, and a mantissa's
  # pattern precision is a number of significant digits, the one integer
  # digit and the fraction digits.
  defp scientific_precision(digits, model, mantissa, mode) do
    currency = Map.get(model, :currency)

    case {digits_given?(digits) or not is_nil(currency), currency || Map.get(model, :precision)} do
      {true, pattern} -> precision(digits, pattern_fraction(pattern), mantissa, mode)
      {false, nil} -> {:fraction, 0, 400}
      {false, {:fraction, minimum, maximum}} -> {:mantissa, minimum, maximum + 1}
    end
  end

  defp pattern_fraction(nil) do
    {0, 3}
  end

  defp pattern_fraction({:fraction, minimum, maximum}) do
    {minimum, maximum}
  end

  defp pattern_fraction(currency_digits) do
    currency_digits
  end

  defp digits_given?(digits) do
    Enum.any?(
      ~w(fractional_digits min_fractional_digits max_fractional_digits
         min_significant_digits max_significant_digits)a,
      &Map.has_key?(digits, &1)
    )
  end

  # ECMA-402's `SetNumberFormatDigitOptions`: which digits round, and how many.
  defp precision(digits, defaults, value, mode, pattern \\ nil) do
    significant = significant(digits) || pattern_significant(digits, pattern, value)
    fraction = fraction(digits, defaults)

    case {Map.get(digits, :rounding_priority), significant} do
      {nil, nil} -> fraction
      {nil, significant} -> significant
      {priority, significant} -> prioritised(priority, significant, fraction, value, mode)
    end
  end

  defp significant(digits) do
    if Map.has_key?(digits, :min_significant_digits) or
         Map.has_key?(digits, :max_significant_digits) do
      {:significant, Map.get(digits, :min_significant_digits, 1),
       Map.get(digits, :max_significant_digits, 21)}
    end
  end

  # A pattern's own significant digits round, and the caller's fraction digits
  # still apply: one rounding, at the coarser place, showing the caller's
  # minimum.
  defp pattern_significant(_digits, nil, _value) do
    nil
  end

  defp pattern_significant(digits, {minimum, maximum}, value) do
    given = Map.get(digits, :max_fractional_digits, Map.get(digits, :fractional_digits))
    fewest = Map.get(digits, :min_fractional_digits, Map.get(digits, :fractional_digits))

    if Map.has_key?(digits, :rounding_priority) or is_nil(given || fewest) do
      {:significant, minimum, maximum}
    else
      place = magnitude(value) - maximum + 1
      {:both, {minimum, maximum}, fewest, given, max(place, -(given || 400))}
    end
  end

  defp fraction(%{fractional_digits: both}, _defaults) do
    {:fraction, both, both}
  end

  defp fraction(digits, {default_minimum, default_maximum}) do
    minimum = Map.get(digits, :min_fractional_digits)
    maximum = Map.get(digits, :max_fractional_digits, max(default_maximum, minimum || 0))
    {:fraction, minimum || min(default_minimum, maximum), maximum}
  end

  # ECMA-402's `FormatNumericToString`, comparing rounding magnitudes.
  defp prioritised(priority, {:significant, _, most} = significant, fraction, value, mode) do
    {:fraction, _minimum, maximum} = fraction
    place = magnitude(round_at(value, magnitude(value) - most + 1, mode)) - most + 1

    if (priority == :more_precision and place <= -maximum) or
         (priority == :less_precision and place > -maximum) do
      significant
    else
      fraction
    end
  end

  defp settle(value, {:fraction, _minimum, maximum}, mode) do
    round_at(value, -maximum, mode)
  end

  defp settle(value, {_significant_or_mantissa, _minimum, maximum}, mode) do
    round_at(value, magnitude(value) - maximum + 1, mode)
  end

  # A mantissa's minimum is of fraction digits, its precision significant.
  defp write(value, _increment, {:mantissa, minimum, _} = precision, digits, mode) do
    value
    |> settle(precision, mode)
    |> text(minimum, digits)
  end

  defp write(value, increment, {:both, {least, most}, fewest, given, _place}, digits, mode)
       when not is_nil(increment) do
    value =
      value
      |> settle({:significant, least, most}, mode)
      |> to_increment(increment, mode)

    minimum = min(fewest || max(least - 1 - magnitude(value), 0), given || 400)

    value
    |> settle({:fraction, 0, given || 400}, mode)
    |> text(minimum, digits)
  end

  defp write(value, nil, {:both, {least, _most}, fewest, given, place}, digits, mode) do
    value = round_at(value, place, mode)
    minimum = min(fewest || max(least - 1 - magnitude(value), 0), given || 400)
    text(value, minimum, digits)
  end

  defp write(value, increment, {:fraction, minimum, _} = precision, digits, mode) do
    value
    |> to_increment(increment, mode)
    |> settle(precision, mode)
    |> text(minimum, digits)
  end

  defp write(value, increment, {:significant, minimum, _} = precision, digits, mode) do
    value =
      value
      |> settle(precision, mode)
      |> to_increment(increment, mode)

    text(value, max(minimum - 1 - magnitude(value), 0), digits)
  end

  # The digits of a value with at least `minimum` after the point.
  defp text(value, minimum, digits) do
    {coefficient, exponent} = trim(value)
    places = max(-exponent, 0)
    whole = coefficient * Integer.pow(10, max(exponent, 0))
    scale = Integer.pow(10, places)

    fraction =
      if places == 0 do
        ""
      else
        String.pad_leading(Integer.to_string(rem(whole, scale)), places, "0")
      end

    fraction =
      if fraction == "" and Map.get(digits, :trailing_zero_display) == :strip_if_integer do
        ""
      else
        String.pad_trailing(fraction, minimum, "0")
      end

    Integer.to_string(div(whole, scale)) <> point(fraction) <> fraction
  end

  defp to_increment(value, nil, _mode) do
    value
  end

  defp to_increment({coefficient, exponent}, {step, step_exponent}, mode) do
    common = min(exponent, step_exponent)
    step = step * Integer.pow(10, step_exponent - common)
    quotient = divide(coefficient * Integer.pow(10, exponent - common), step, mode)
    {quotient * step, common}
  end

  defp round_at({coefficient, exponent}, place, _mode) when exponent >= place do
    {coefficient, exponent}
  end

  defp round_at({coefficient, exponent}, place, mode) do
    {divide(coefficient, Integer.pow(10, place - exponent), mode), place}
  end

  # The quotient a rounding mode chooses for a magnitude.
  defp divide(dividend, divisor, mode) do
    quotient = div(dividend, divisor)
    twice = 2 * rem(dividend, divisor)

    up? =
      case mode do
        :down -> false
        :up -> twice > 0
        :half_up -> twice >= divisor
        :half_down -> twice > divisor
        :half_even -> twice > divisor or (twice == divisor and rem(quotient, 2) == 1)
      end

    if up? do
      quotient + 1
    else
      quotient
    end
  end

  defp shift({coefficient, exponent}, places) do
    {coefficient, exponent + places}
  end

  defp magnitude({0, _exponent}) do
    0
  end

  defp magnitude({coefficient, exponent}) do
    length(Integer.digits(coefficient)) + exponent - 1
  end
end
