defmodule Localize.Collation.Numeric do
  # Numeric collation support (kn=true / numeric=true).
  #
  # When enabled, sequences of decimal digits are treated as numeric values
  # for primary sorting, ensuring "file2" sorts before "file10".
  #
  # A number sorts at the start of the digit group, after the currency
  # symbols, as TR35 asks, by its length and then its digits.
  @moduledoc false

  alias Localize.Collation.Element
  alias Localize.Collation.Table
  alias Localize.Collation.Unicode

  # ICU splits a longer digit sequence into segments of this many digits.
  @max_segment_digits 254

  @doc """
  Process codepoint/element pairs, replacing digit sequence CEs with
  numeric-value-based CEs.

  ### Arguments

  * `ce_pairs` - a list of `{codepoints, [element]}` pairs.

  ### Returns

  A flat list of element structs with digit sequences replaced
  by numeric collation elements.

  ### Examples

      iex> pairs = [{[0x31], [{0x21E7, 0x0020, 0x0002, false}]}, {[0x30], [{0x21E6, 0x0020, 0x0002, false}]}]
      iex> result = Localize.Collation.Numeric.process_elements(pairs)
      iex> length(result)
      4

  """
  @spec process_elements([{[non_neg_integer()], [Element.t()]}]) :: [Element.t()]
  def process_elements(ce_pairs) do
    lead = numeric_lead()

    ce_pairs
    |> group_digit_runs()
    |> Enum.flat_map(fn
      {:digits, codepoints} ->
        encode_digits(codepoints, lead)

      {:other, elements} ->
        elements
    end)
  end

  defp group_digit_runs(ce_pairs) do
    {groups, current} =
      Enum.reduce(ce_pairs, {[], nil}, fn {cps, elements}, {groups, current} ->
        if digit_codepoints?(cps) do
          add_digit_run(current, cps, groups)
        else
          add_other_run(current, elements, groups)
        end
      end)

    result =
      if current do
        [current | groups]
      else
        groups
      end

    Enum.reverse(result)
  end

  defp add_digit_run({:digits, acc_cps}, cps, groups) do
    {groups, {:digits, acc_cps ++ cps}}
  end

  defp add_digit_run(nil, cps, groups) do
    {groups, {:digits, cps}}
  end

  defp add_digit_run(other, cps, groups) do
    {[other | groups], {:digits, cps}}
  end

  defp add_other_run(nil, elements, groups) do
    {groups, {:other, elements}}
  end

  defp add_other_run({:other, acc_elems}, elements, groups) do
    {groups, {:other, acc_elems ++ elements}}
  end

  defp add_other_run(digit_group, elements, groups) do
    {[digit_group | groups], {:other, elements}}
  end

  defp digit_codepoints?(cps) do
    Enum.all?(cps, fn cp ->
      (cp >= 0x0030 and cp <= 0x0039) or
        Unicode.decimal_digit?(cp)
    end)
  end

  @doc """
  Encode a sequence of digit codepoints as numeric collation elements.

  As TR35 `kn` and ICU do, leading zeros are dropped, keeping one digit,
  and a sequence longer than 254 significant digits is split into
  segments of at most 254, each of which drops its own leading zeros.
  A segment is a first element at the start of the digit group
  (`Localize.Collation.Element.numeric_lead/1`), then its length, then
  its digits (`Localize.Collation.Element.numeric_weight/1`), so a
  shorter number sorts first and numbers of one length by their digits.

  ### Arguments

  * `codepoints` - a list of integer codepoints representing decimal digits.

  ### Returns

  A list of elements: for each segment, its first element, its length
  and one element per digit.

  ### Examples

      iex> result = Localize.Collation.Numeric.encode_numeric_value([0x30, 0x31, 0x30])
      iex> length(result)
      4

  """
  def encode_numeric_value(codepoints) do
    encode_digits(codepoints, numeric_lead())
  end

  defp encode_digits(codepoints, lead) do
    codepoints
    |> digit_values()
    |> digit_elements(lead)
  end

  defp digit_values([codepoint | codepoints]) do
    [numeric_digit_value(codepoint) | digit_values(codepoints)]
  end

  defp digit_values([]) do
    []
  end

  @doc false
  # The elements of a run of digit values: for each segment of at most
  # 254 digits, each with its own leading zeros dropped, the `lead`
  # element, the segment's length and one element per digit.
  @spec digit_elements([0..9], Element.t()) :: [Element.t()]
  def digit_elements(digits, lead) do
    {weights, count, rest} =
      digits
      |> strip_leading_zeros()
      |> segment_digits(@max_segment_digits)

    case rest do
      [] -> [lead, Element.numeric_weight(count) | weights]
      [_ | _] -> [lead, Element.numeric_weight(count) | weights ++ digit_elements(rest, lead)]
    end
  end

  # The digit elements of the first `left` digits, how many there are,
  # and the digits after them.
  defp segment_digits([digit | digits], left) when left > 0 do
    {weights, count, rest} = segment_digits(digits, left - 1)
    {[Element.numeric_weight(digit + 1) | weights], count + 1, rest}
  end

  defp segment_digits(digits, _left) do
    {[], 0, digits}
  end

  # The first element of a segment, before the root primary weight of
  # U+0030, the first digit.
  defp numeric_lead do
    Table.ensure_loaded()
    {:ok, [element | _rest]} = Table.lookup(0x30)
    Element.numeric_lead(Element.primary(element))
  end

  defp strip_leading_zeros([0]) do
    [0]
  end

  defp strip_leading_zeros([0 | rest]) do
    strip_leading_zeros(rest)
  end

  defp strip_leading_zeros(digits) do
    digits
  end

  defp numeric_digit_value(cp) when cp >= 0x0030 and cp <= 0x0039 do
    cp - 0x0030
  end

  # Non-ASCII decimal digits take their value from the offset within
  # their Unicode decimal digit block, which always starts at the digit
  # zero. `rem(cp, 10)` would be wrong: the blocks are not aligned
  # modulo 10 (Arabic-Indic zero is U+0660, which is 2 mod 10).
  defp numeric_digit_value(cp) do
    Unicode.decimal_digit_value(cp) || 0
  end
end
