defmodule Localize.Utils.Digits do
  # Abstract representation of number (integer, float, Decimal) in tuple form
  # and functions for transformations on number parts.
  #
  # Representing a number as a list of its digits, an integer representing
  # where the decimal point is placed, and an integer representing the sign
  # of the number allow more efficient transforms on the various parts of
  # the number as happens during the formatting of a number for string output.
  #
  # A number in integer, float or Decimal form can be converted
  # to digit form with `to_digits/1`.
  #
  # The digits can be converted back to normal form with
  # `Localize.Utils.Digits.to_integer/1`, `Localize.Utils.Digits.to_float/1`
  # and `Localize.Utils.Digits.to_decimal/1`.
  #
  @moduledoc false

  import Bitwise

  # The largest float.
  @max_float 1.797_693_134_862_315_7e308

  # 10^0 to 10^22, each a float exactly.
  @float_powers_of_ten List.to_tuple(for power <- 0..22, do: :math.pow(10, power))

  @typedoc """
  Defines a number in a tuple form of three parts:

  * A list of digits (0..9) representing the number.

  * A digit representing the place of the decimal point
  in the number.

  * A `1` or `-1` representing the sign of the number.

  """
  @type t :: {[0..9, ...], non_neg_integer, 1 | -1}

  @float_bias 1022

  @doc """
  Returns the fractional part of an integer, float or Decimal as an integer.

  ### Arguments

  * `number` is a float, Decimal, integer, or a tuple of the form
    `{integer_list, fraction_list, sign}` as returned by `to_tuple/1`.

  ### Returns

  * An integer representing the fractional digits.

  ### Examples

      iex> Localize.Utils.Digits.fraction_as_integer(123.456)
      456

      iex> Localize.Utils.Digits.fraction_as_integer(Decimal.new("123.456"))
      456

      iex> Localize.Utils.Digits.fraction_as_integer(1999)
      0

  """
  @spec fraction_as_integer(number() | Decimal.t() | {list, list, 1 | -1}) :: integer
  def fraction_as_integer({_integer, [], _sign}) do
    0
  end

  def fraction_as_integer({_integer, fraction, _sign})
      when is_list(fraction) do
    Integer.undigits(fraction)
  end

  def fraction_as_integer(number) do
    number
    |> to_tuple()
    |> fraction_as_integer()
  end

  @doc """
  Returns the fractional part of a float as an integer,
  rounding to the specified number of digits first.

  ### Arguments

  * `number` is a float.

  * `rounding` is a positive integer specifying the number of
    fractional digits.

  ### Returns

  * An integer representing the fractional digits.

  ### Examples

      iex> Localize.Utils.Digits.fraction_as_integer(1.456, 3)
      456

  """
  @spec fraction_as_integer(float(), pos_integer()) :: integer()
  def fraction_as_integer(number, rounding) when is_float(number) do
    number = Float.round(number, rounding)
    fraction_as_integer(number)
  end

  @doc """
  Returns the number of decimal digits in a number
  (integer, float, Decimal).

  ### Arguments

  * `number` is an integer, float, `Decimal`,
    or a list (which is assumed to contain digits).

  ### Returns

  * An integer count of the total number of digits.

  ### Examples

      iex> Localize.Utils.Digits.number_of_digits(1234)
      4

      iex> Localize.Utils.Digits.number_of_digits(Decimal.new("123456789"))
      9

      iex> Localize.Utils.Digits.number_of_digits(1234.456)
      7

      iex> Localize.Utils.Digits.number_of_digits(1234.56789098765)
      15

      iex> Localize.Utils.Digits.number_of_digits(~c"12345")
      5

  """
  @spec number_of_digits(
          number()
          | Decimal.t()
          | list()
          | {[integer(), ...], integer | [integer(), ...], -1 | 1}
        ) :: integer

  def number_of_digits(%Decimal{} = number) do
    number
    |> to_digits()
    |> number_of_digits()
  end

  def number_of_digits(number) when is_number(number) do
    number
    |> to_digits()
    |> number_of_digits()
  end

  def number_of_digits(list) when is_list(list) do
    length(list)
  end

  def number_of_digits({integer, place, _sign})
      when is_list(integer) and is_integer(place) do
    length(integer)
  end

  @doc """
  Returns the number of decimal digits in the integer
  part of a number.

  ### Arguments

  * `number` is an integer, float, `Decimal`, or
    a list (which is assumed to contain digits).

  ### Returns

  * A non-negative integer count of integer digits.

  ### Examples

      iex> Localize.Utils.Digits.number_of_integer_digits(1234)
      4

      iex> Localize.Utils.Digits.number_of_integer_digits(Decimal.new("123456789"))
      9

      iex> Localize.Utils.Digits.number_of_integer_digits(1234.456)
      4

      iex> Localize.Utils.Digits.number_of_integer_digits(~c"12345")
      5

  """
  @spec number_of_integer_digits(
          number()
          | Decimal.t()
          | list()
          | {[integer(), ...], integer | [integer(), ...], -1 | 1}
        ) :: integer

  def number_of_integer_digits(%Decimal{} = number) do
    number
    |> to_digits()
    |> number_of_integer_digits()
  end

  def number_of_integer_digits(number) when is_number(number) do
    number
    |> to_digits()
    |> number_of_integer_digits()
  end

  # A decomposed integer might be charlist or a list of integers
  # since for certain transforms this is more efficient.  Note
  # that we are not checking if the list elements are actually
  # digits.
  def number_of_integer_digits(list) when is_list(list) do
    length(list)
  end

  # For a tuple returned by `to_digits/1`
  def number_of_integer_digits({integer, place, _sign})
      when is_list(integer) and is_integer(place) and place <= 0 do
    0
  end

  def number_of_integer_digits({integer, place, _sign})
      when is_list(integer) and is_integer(place) do
    place
  end

  # For a tuple returned by `to_tuple/1`
  def number_of_integer_digits({[], _fraction, _sign}) do
    0
  end

  def number_of_integer_digits({integer, fraction, _sign})
      when is_list(integer) and is_list(fraction) do
    number_of_integer_digits(integer)
  end

  @doc """
  Removes trailing zeros from the integer part of a number
  and returns the integer part without trailing zeros.

  ### Arguments

  * `number` is an integer, float, Decimal, or a list of digits.

  ### Returns

  * An integer with trailing zeros removed, or a list with
    trailing zeros removed.

  ### Examples

      iex> Localize.Utils.Digits.remove_trailing_zeros(1234000)
      1234

      iex> Localize.Utils.Digits.remove_trailing_zeros(1203000)
      1203

      iex> Localize.Utils.Digits.remove_trailing_zeros(0)
      0

  """
  @spec remove_trailing_zeros(number() | Decimal.t() | [integer(), ...]) ::
          number() | [integer()]
  def remove_trailing_zeros(0) do
    0
  end

  def remove_trailing_zeros(number) when is_integer(number) do
    strip_trailing_zeros(number)
  end

  def remove_trailing_zeros(number) when is_float(number) do
    {integer_digits, _fraction_digits, sign} = to_tuple(number)
    removed = remove_trailing_zeros(integer_digits)
    to_integer({removed, length(removed), sign})
  end

  def remove_trailing_zeros(%Decimal{} = number) do
    {integer_digits, _fraction_digits, sign} = to_tuple(number)
    removed = remove_trailing_zeros(integer_digits)
    to_integer({removed, length(removed), sign})
  end

  # Drops the zeros at the end of a list of digits, or of a charlist,
  # keeping any zero before the last non-zero digit.
  def remove_trailing_zeros([]) do
    []
  end

  def remove_trailing_zeros([digit | digits]) do
    kept = remove_trailing_zeros(digits)
    prepend_digit(digit, kept)
  end

  # A zero is kept only when a digit after it was kept.
  defp prepend_digit(digit, []) when digit == 0 or digit == ?0 do
    []
  end

  defp prepend_digit(digit, kept) do
    [digit | kept]
  end

  # Divides a non-zero integer by ten while it ends in a zero.
  defp strip_trailing_zeros(number) when rem(number, 10) == 0 do
    strip_trailing_zeros(div(number, 10))
  end

  defp strip_trailing_zeros(number) do
    number
  end

  @doc """
  Returns the number of leading zeros in the fractional
  part of a number.

  ### Arguments

  * `number` is an integer, float, Decimal, or a list of digits.

  ### Returns

  * An integer count of leading zeros.

  ### Examples

      iex> Localize.Utils.Digits.number_of_leading_zeros(Decimal.new("0.0001"))
      3

  """
  @spec number_of_leading_zeros(number() | Decimal.t() | [integer(), ...]) :: integer
  def number_of_leading_zeros(%Decimal{} = number) do
    {_integer_digits, fraction_digits, _sign} = to_tuple(number)
    number_of_leading_zeros(fraction_digits)
  end

  def number_of_leading_zeros(number) when is_number(number) do
    {_integer_digits, fraction_digits, _sign} = to_tuple(number)
    number_of_leading_zeros(fraction_digits)
  end

  def number_of_leading_zeros(number) when is_list(number) do
    count_leading_zeros(number, 0)
  end

  defp count_leading_zeros([digit | digits], count) when digit == 0 or digit == ?0 do
    count_leading_zeros(digits, count + 1)
  end

  defp count_leading_zeros(_digits, count) do
    count
  end

  @doc """
  Returns the number of trailing zeros in an
  integer number.

  ### Arguments

  * `number` is an integer or a list of digits.

  ### Returns

  * An integer count of trailing zeros.

  ### Examples

      iex> Localize.Utils.Digits.number_of_trailing_zeros(123000)
      3

  """
  def number_of_trailing_zeros(0) do
    1
  end

  def number_of_trailing_zeros(number) when is_integer(number) do
    count_trailing_zeros(abs(number), 0)
  end

  def number_of_trailing_zeros(number) when is_list(number) do
    length(number) - length(remove_trailing_zeros(number))
  end

  defp count_trailing_zeros(number, count) when rem(number, 10) == 0 do
    count_trailing_zeros(div(number, 10), count + 1)
  end

  defp count_trailing_zeros(_number, count) do
    count
  end

  @doc """
  Computes a list of the digits of the given IEEE 754 floating point number,
  together with the location of the decimal point as `{digits, place, sign}`.

  Given an IEEE 754 float, computes the shortest, correctly rounded list of
  digits that converts back to the same Double value when read back with
  `String.to_float/1`, the nearer of two such lists to the float's value
  and the even one on a tie, as OTP's `:erlang.float_to_binary/2` with
  `:short` gives them.

  A "compact" representation is returned, so there may be fewer digits returned
  than the decimal point location.

  ### Arguments

  * `number` is a float, integer, or Decimal.

  ### Returns

  * A tuple `{digits, place, sign}` where `digits` is a list of integers
    0..9, `place` is the decimal point position, and `sign` is `1` or `-1`.

  ### Examples

      iex> Localize.Utils.Digits.to_digits(0.0)
      {[0], 1, 1}

      iex> Localize.Utils.Digits.to_digits(123)
      {[1, 2, 3], 3, 1}

  """

  def to_digits(float_0) when float_0 == 0.0 do
    {[0], 1, 1}
  end

  def to_digits(0) do
    {[0], 1, 1}
  end

  # OTP's shortest representation is the fewest digits that read back as
  # the float, and of two such the one nearer its value, the even one on a
  # tie: 1000000000000000.2, whose value is ...0.25, is ".2" as ICU and
  # ECMA-402 have it.
  def to_digits(float) when is_float(float) do
    sign =
      if float < 0 do
        -1
      else
        1
      end

    short = :erlang.float_to_binary(abs(float), [:short])
    {reversed, point, exponent} = short_digits(short, [], 0, 0)
    {digits, place} = drop_leading_zeros(drop_trailing_zeros(reversed), point + exponent)
    {digits, place, sign}
  end

  def to_digits(%Decimal{} = number) do
    %Decimal{coef: coef, exp: exp, sign: sign} = Localize.Utils.Decimal.reduce(number)
    {digits, _place, _sign} = to_digits(coef)
    {digits, length(digits) + exp, sign}
  end

  def to_digits(integer) when is_integer(integer) and integer >= 0 do
    digits = integer_digits(integer)
    {digits, length(digits), 1}
  end

  def to_digits(integer) when is_integer(integer) do
    digits = integer_digits(abs(integer))
    {digits, length(digits), -1}
  end

  # `Integer.digits/1` divides by ten once per digit, which is quadratic in
  # the length of a big integer; its decimal string is not.
  defp integer_digits(integer) do
    Integer.digits(integer)
  end

  @doc """
  Converts given number to a list representation.

  Given an IEEE 754 float, computes the shortest, correctly rounded list of
  digits that converts back to the same Double value when read back with
  `String.to_float/1`, the nearer of two such lists to the float's value
  and the even one on a tie, as OTP's `:erlang.float_to_binary/2` with
  `:short` gives them.

  Returns a tuple comprising a list for the integer part,
  a list for the fractional part, and an integer for the sign.

  ### Arguments

  * `number` is a float, integer, or Decimal.

  ### Returns

  * A tuple `{integer_digits, fraction_digits, sign}` where each digit
    list contains integers 0..9 and `sign` is `1` or `-1`.

  ### Examples

      iex> Localize.Utils.Digits.to_tuple(123.456)
      {[1, 2, 3], [4, 5, 6], 1}

  """
  @spec to_tuple(Decimal.t() | number) :: {list(), list(), integer}
  def to_tuple(%Decimal{sign: sign, coef: coef, exp: exp}) do
    sign_val =
      if sign == 1 do
        1
      else
        -1
      end

    {integer, fraction} =
      coef
      |> integer_digits()
      |> split_at_point(exp)

    {integer, fraction, sign_val}
  end

  def to_tuple(number) when is_integer(number) and number >= 0 do
    {integer_digits(number), [], 1}
  end

  def to_tuple(number) when is_integer(number) do
    {integer_digits(-number), [], -1}
  end

  def to_tuple(number) do
    {mantissa, exp, sign} = to_digits(number)

    mantissa =
      cond do
        # Need to right fill with zeros
        exp > length(mantissa) ->
          mantissa ++ :lists.duplicate(exp - length(mantissa), 0)

        # Need to left fill with zeros
        exp < 0 ->
          :lists.duplicate(abs(exp), 0) ++ mantissa

        true ->
          mantissa
      end

    cond do
      # Its an integer
      exp == length(mantissa) ->
        {mantissa, [], sign}

      # It's a fraction with no integer part
      exp <= 0 ->
        {[], mantissa, sign}

      # It's a fraction
      exp > 0 and exp < length(mantissa) ->
        {integer, fraction} = :lists.split(exp, mantissa)
        {integer, fraction, sign}
    end
  end

  @doc """
  Takes a list of digits and converts them back to a number of the same
  type as `number`.

  ### Arguments

  * `digits` is a tuple `{digit_list, place, sign}` as returned by `to_digits/1`.

  * `number` is a number or atom indicating the desired return type.
    Supported values are an integer, float, `%Decimal{}`, or the atoms
    `:integer`, `:float`, `:decimal`.

  ### Returns

  * A number of the requested type.

  ### Examples

      iex> Localize.Utils.Digits.to_number({[1, 2, 3], 3, 1}, :integer)
      123

      iex> Localize.Utils.Digits.to_number({[1, 2, 3], 3, 1}, :float)
      123.0

  """
  def to_number(digits, number) when is_integer(number) do
    to_integer(digits)
  end

  def to_number(digits, number) when is_float(number) do
    to_float(digits)
  end

  def to_number(digits, %Decimal{}) do
    to_decimal(digits)
  end

  def to_number(digits, :integer) do
    to_integer(digits)
  end

  def to_number(digits, :float) do
    to_float(digits)
  end

  def to_number(digits, :decimal) do
    to_decimal(digits)
  end

  @doc """
  Converts a digit tuple to an integer.

  ### Arguments

  * `digits` is a tuple `{digit_list, place, sign}` as returned by `to_digits/1`.

  ### Returns

  * The integer part of the number the tuple names, truncated towards
    zero. A compact tuple, with fewer digits than `place`, stands for
    trailing zeros up to the decimal point.

  ### Examples

      iex> Localize.Utils.Digits.to_integer({[1, 2, 3, 4], 4, 1})
      1234

      iex> Localize.Utils.Digits.to_integer({[1, 2], 4, -1})
      -1200

      iex> Localize.Utils.Digits.to_integer({[1, 2, 3], -1, 1})
      0

  """
  def to_integer({digits, place, sign}) do
    integer_value(digits, place, 0) * sign
  end

  # Reads one digit for each place before the decimal point, and a zero for
  # each place past the last digit.
  defp integer_value(_digits, place, value) when place <= 0 do
    value
  end

  defp integer_value([], place, value) do
    integer_value([], place - 1, value * 10)
  end

  defp integer_value([digit | digits], place, value) do
    integer_value(digits, place - 1, value * 10 + digit)
  end

  @doc """
  Converts a digit tuple to a float.

  ### Arguments

  * `digits` is a tuple `{digit_list, place, sign}` as returned by `to_digits/1`.

  ### Returns

  * A float.

  ### Examples

      iex> Localize.Utils.Digits.to_float({[1, 2, 3, 4], 2, 1})
      12.34

  """
  def to_float({[0], _place, _sign}) do
    0.0
  end

  # Erlang reads a decimal string to the nearest float. An integer divided by
  # a power of ten is not that once the integer passes 2^53: it is rounded
  # to a float before the division, so 123456789.12345679 came back as
  # 123456789.1234568. A string past the float range is the largest float,
  # as elsewhere in Localize, and one below it underflows to zero.
  def to_float({digits, place, sign}) do
    count = length(digits)
    exponent = place - count

    if count <= 15 and abs(exponent) <= 22 do
      exact_float(Integer.undigits(digits), exponent) * sign
    else
      parsed_float(digits, exponent) * sign
    end
  end

  # At most 15 digits are an integer a float holds exactly, and so is 10^k
  # up to 10^22, so one float multiply or divide is correctly rounded.
  defp exact_float(mantissa, exponent) when exponent >= 0 do
    mantissa * elem(@float_powers_of_ten, exponent)
  end

  defp exact_float(mantissa, exponent) do
    mantissa / elem(@float_powers_of_ten, -exponent)
  end

  defp parsed_float(digits, exponent) do
    digit_string = for digit <- digits, into: "", do: <<digit + ?0>>

    case Float.parse(digit_string <> "e" <> Integer.to_string(exponent)) do
      {float, ""} -> float
      _out_of_range -> @max_float
    end
  end

  @doc """
  Converts a digit tuple to a Decimal.

  ### Arguments

  * `digits` is a tuple `{digit_list, place, sign}` as returned by `to_digits/1`.

  ### Returns

  * A `%Decimal{}` struct.

  ### Examples

      iex> Localize.Utils.Digits.to_decimal({[1, 2, 3], 2, 1})
      Decimal.new("12.3")

  """
  def to_decimal({digits, place, sign}) do
    Decimal.new(sign, Integer.undigits(digits), place - length(digits))
  end

  ############################################################################
  # The following functions are Elixir translations of the original paper:
  # "Printing Floating-Point Numbers Quickly and Accurately"
  # http://www.cs.tufts.edu/~nr/cs257/archive/florian-loitsch/printf.pdf
  # See the paper for further explanation

  # Set initial values {r, s, m+, m-}
  # based on table 1 from FP-Printing paper
  # Assumes frac is scaled to integer (and exponent scaled appropriately)

  # OTP's short form is digits with one point and an optional exponent,
  # "1.0e20" or "0.001". One pass reads the digits, most recent first, the
  # count of digits before the point and the exponent.
  defp short_digits(<<?., rest::binary>>, reversed, count, _point) do
    short_digits(rest, reversed, count, count)
  end

  defp short_digits(<<?e, exponent::binary>>, reversed, _count, point) do
    {reversed, point, String.to_integer(exponent)}
  end

  defp short_digits(<<digit, rest::binary>>, reversed, count, point) do
    short_digits(rest, [digit - ?0 | reversed], count + 1, point)
  end

  defp short_digits(<<>>, reversed, _count, point) do
    {reversed, point, 0}
  end

  # Takes the digits most recent first and returns them in order.
  defp drop_trailing_zeros([0 | [_ | _] = reversed]) do
    drop_trailing_zeros(reversed)
  end

  defp drop_trailing_zeros(reversed) do
    Enum.reverse(reversed)
  end

  defp drop_leading_zeros([0 | [_ | _] = digits], place) do
    drop_leading_zeros(digits, place - 1)
  end

  defp drop_leading_zeros(digits, place) do
    {digits, place}
  end

  # The frexp() function is as per the clib function with the same name. It breaks
  # the floating-point number value into a normalized fraction and an integral
  # power of 2.
  #
  # Returns {frac, exp}, where the magnitude of frac is in the interval
  # [1/2, 1) or 0, and value = frac*(2^exp).

  @doc false
  def frexp(value) do
    <<sign::1, exp::11, frac::52>> = <<value::float>>
    frexp(sign, frac, exp)
  end

  @doc false
  def frexp(_sign, 0, 0) do
    {0.0, 0}
  end

  # Handle denormalised values
  @doc false
  def frexp(sign, frac, 0) do
    exp = bitwise_length(frac)
    <<f::float>> = <<sign::1, @float_bias::11, frac - 1::52>>
    {f, -@float_bias - 52 + exp}
  end

  # Handle normalised values
  @doc false
  def frexp(sign, frac, exp) do
    <<f::float>> = <<sign::1, @float_bias::11, frac::52>>
    {f, exp - @float_bias}
  end

  # Return the number of significant bits needed to store the given number
  defp bitwise_length(value) do
    bitwise_length(value, 0)
  end

  defp bitwise_length(0, n) do
    n
  end

  defp bitwise_length(value, n) do
    bitwise_length(bsr(value, 1), n + 1)
  end

  # The digit tuple the decimal formatter assembles from the integer and
  # fraction digits of the mantissa and its exponent: the sign, both digit
  # lists as characters, the exponent's sign (1 when it is not negative)
  # and the digits of its magnitude as characters.
  @doc false
  def output_tuple({{integer, fraction, sign}, exponent}) do
    exponent_sign =
      if exponent >= 0 do
        1
      else
        -1
      end

    exponent_digits =
      exponent
      |> abs()
      |> Integer.digits()

    {sign, characters(integer), characters(fraction), exponent_sign, characters(exponent_digits)}
  end

  # Pads the integer characters of an output tuple with leading zeros up
  # to `minimum` digits (ECMA-402 `minimumIntegerDigits`); a longer integer
  # is returned as it is.
  @doc false
  def pad_integer({sign, integer, fraction, exponent_sign, exponent}, minimum) do
    {sign, zeros(minimum - length(integer), integer, ?0), fraction, exponent_sign, exponent}
  end

  # Keeps the last `maximum` integer characters of an output tuple (TR35
  # maximum integer digits); a `maximum` of zero means no maximum.
  @doc false
  def truncate_integer(output_tuple, 0) do
    output_tuple
  end

  def truncate_integer({sign, integer, fraction, exponent_sign, exponent}, maximum) do
    {sign, drop_leading(integer, length(integer) - maximum), fraction, exponent_sign, exponent}
  end

  defp characters([]) do
    []
  end

  defp characters([digit | digits]) do
    [digit + ?0 | characters(digits)]
  end

  defp drop_leading([_digit | digits], count) when count > 0 do
    drop_leading(digits, count - 1)
  end

  defp drop_leading(digits, _count) do
    digits
  end

  # Groups the integer and fraction characters of an output tuple, the
  # integer by `group_integer/5` with its `{first, rest, minimum}` sizes and
  # the fraction by `group_fraction/3` with `fraction_size`.
  @doc false
  def group_output(
        {sign, integer, fraction, exponent_sign, exponent},
        {first, rest, minimum},
        fraction_size,
        separator
      ) do
    {sign, group_integer(integer, first, rest, minimum, separator),
     group_fraction(fraction, fraction_size, separator), exponent_sign, exponent}
  end

  # The characters of the number a grouped output tuple shows: the integer
  # characters, or `0` when there are none; the decimal separator and the
  # fraction characters when there is a fraction; and, when
  # `exponent_format` is `{width, separator, minus, plus}`, the exponent
  # separator, `minus` for a negative exponent or else `plus` unless it is
  # `nil`, and the exponent characters padded with leading zeros to
  # `width`. An `exponent_format` of `nil` shows no exponent. The result is
  # a flat list of characters and whatever the separators are.
  @doc false
  def number_characters(
        {_sign, integer, fraction, exponent_sign, exponent},
        decimal,
        exponent_format
      ) do
    integer_characters(integer) ++
      fraction_characters(fraction, decimal) ++
      exponent_characters(exponent_sign, exponent, exponent_format)
  end

  # TR35 grouping. The integer digits are grouped from the right: the
  # first (primary) group has `first` digits and every group to its left
  # `rest` (the secondary size), with the leftmost holding what is left.
  # A `first` of zero is a pattern without grouping, and fewer than
  # `minimum` digits (the primary size plus the minimum grouping digits)
  # are left ungrouped. A `rest` of zero leaves everything left of the
  # primary group as one group.
  @doc false
  def group_integer(digits, 0, _rest, _minimum, _separator) do
    digits
  end

  def group_integer(digits, first, rest, minimum, separator) do
    if length(digits) < minimum do
      digits
    else
      digits
      |> :lists.reverse()
      |> place_separators(first, rest, separator, [])
    end
  end

  # Fraction digits are grouped from the left in groups of `size`.
  @doc false
  def group_fraction(digits, 0, _separator) do
    digits
  end

  def group_fraction(digits, size, separator) do
    digits
    |> place_separators(size, size, separator, [])
    |> :lists.reverse()
  end

  # Moves `digits` onto `placed` one at a time, which reverses them, and
  # puts a separator between groups: `left` counts down the digits still
  # to place in the current group. No separator goes after the last digit.
  defp place_separators([], _left, _rest, _separator, placed) do
    placed
  end

  defp place_separators(digits, 0, 0, separator, placed) do
    :lists.reverse(digits, [separator | placed])
  end

  defp place_separators(digits, 0, rest, separator, placed) do
    place_separators(digits, rest, rest, separator, [separator | placed])
  end

  defp place_separators([digit | digits], left, rest, separator, placed) do
    place_separators(digits, left - 1, rest, separator, [digit | placed])
  end

  # Splits a coefficient's digits into the integer and fraction digits of
  # the value they have at exponent `exp`. A fraction with no integer digit
  # gets a leading zero, and a positive exponent fills the integer with
  # zeros.
  defp integer_characters([]) do
    [?0]
  end

  defp integer_characters(integer) do
    integer
  end

  defp fraction_characters([], _decimal) do
    []
  end

  defp fraction_characters(fraction, decimal) do
    [decimal | fraction]
  end

  defp exponent_characters(_exponent_sign, _exponent, nil) do
    []
  end

  defp exponent_characters(exponent_sign, exponent, {width, separator, minus, plus}) do
    [
      separator
      | exponent_sign_characters(exponent_sign, minus, plus) ++
          zeros(width - length(exponent), exponent, ?0)
    ]
  end

  defp exponent_sign_characters(exponent_sign, minus, _plus) when exponent_sign < 0 do
    [minus]
  end

  defp exponent_sign_characters(_exponent_sign, _minus, nil) do
    []
  end

  defp exponent_sign_characters(_exponent_sign, _minus, plus) do
    [plus]
  end

  defp split_at_point(digits, exp) when exp >= 0 do
    {digits ++ zeros(exp, []), []}
  end

  defp split_at_point(digits, exp) do
    point = length(digits) + exp

    if point <= 0 do
      {[0], zeros(-point, digits)}
    else
      split_digits(digits, point, [])
    end
  end

  defp split_digits(digits, 0, taken) do
    {:lists.reverse(taken), digits}
  end

  defp split_digits([digit | digits], count, taken) do
    split_digits(digits, count - 1, [digit | taken])
  end

  # Pads `fraction` with `zero` up to `minimum` digits; a longer fraction is
  # returned as it is.
  @doc false
  def pad_fraction(fraction, minimum, zero) do
    fraction ++ zeros(minimum - length(fraction), [], zero)
  end

  defp zeros(count, tail) do
    zeros(count, tail, 0)
  end

  defp zeros(count, tail, zero) when count > 0 do
    zeros(count - 1, [zero | tail], zero)
  end

  defp zeros(_count, tail, _zero) do
    tail
  end
end
