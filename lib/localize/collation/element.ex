defmodule Localize.Collation.Element do
  # A Collation Element (CE) with primary, secondary, and tertiary weights.
  #
  # Elements are represented as `{primary, secondary, tertiary, variable}` tuples
  # for compact persistent_term storage. A tailoring may add a fifth member,
  # `{primary, secondary, tertiary, variable, quaternary}`, for an element a
  # quaternary relation (`<<<<`) placed: `quaternary` counts the steps above
  # the common quaternary weight, which a four-member element has.
  #
  # A tailored weight lies between a root weight and the next one at its
  # level (TR35 Orderings), so a tailored element may carry three more
  # members, `{primary, secondary, tertiary, variable, quaternary,
  # primary_sub, secondary_sub, tertiary_sub}`: each weight is the root
  # weight it follows, and each sub-weight orders it among the weights a
  # tailoring placed after that root weight. A sort key of a tailored
  # collation writes both. Constructor and accessor functions provide a
  # readable interface.
  #
  # Weights follow the CLDR/UCA specification:
  #
  # * Primary: base character identity (0x0000-0xFFFF).
  #
  # * Secondary: accent/diacritic differences (0x0000-0x01FF).
  #
  # * Tertiary: case/width/variant differences (0x0000-0x003F).
  #
  # TR35 Case Parameters gives each element a case value. A root element's
  # is read from its tertiary weight (Untailored Characters). A tailoring
  # computes a tailored string's case values from the string's root
  # elements (Tailored Strings), which the tertiary weight of its position
  # does not show, so a tailored element carries its case value in the
  # tertiary member's high bits: `0x8000` marks it, and `0x6000` holds it.
  # `tertiary/1` returns the weight without them.
  #
  @moduledoc false

  import Bitwise

  # TR35 Case Parameters: the root tertiary weights of upper case.
  @upper_tertiaries [0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0E, 0x11, 0x12, 0x1D]
  @case_marker 0x8000
  @case_mask 0x6000
  @weight_mask 0x1FFF
  @case_bits %{lower: 0x0000, mixed: 0x2000, upper: 0x4000}
  @case_values %{0x0000 => :lower, 0x2000 => :mixed, 0x4000 => :upper}

  # Numeric collation's first element carries this in all three
  # sub-weights, which no tailoring makes, so that it can be told apart.
  @numeric_marker 0xFFFF

  # A primary sub-weight from here up marks a position before the next root
  # primary weight; see `before_next_primary?/1`.
  @before_next_primary 0x8000

  @type case_value :: :lower | :mixed | :upper

  @type t ::
          {non_neg_integer(), non_neg_integer(), non_neg_integer(), boolean()}
          | {non_neg_integer(), non_neg_integer(), non_neg_integer(), boolean(), pos_integer()}
          | {non_neg_integer(), non_neg_integer(), non_neg_integer(), boolean(),
             non_neg_integer(), non_neg_integer(), non_neg_integer(), non_neg_integer()}

  @doc """
  Create a new collation element tuple.

  ### Arguments

  * `primary` - the primary weight (default: `0`).

  * `secondary` - the secondary weight (default: `0`).

  * `tertiary` - the tertiary weight (default: `0`).

  * `variable` - whether this is a variable element (default: `false`).

  ### Returns

  A `{primary, secondary, tertiary, variable}` tuple.

  ### Examples

      iex> Localize.Collation.Element.new(0x23EC, 0x0020, 0x0008, false)
      {0x23EC, 0x0020, 0x0008, false}

  """
  @spec new(non_neg_integer(), non_neg_integer(), non_neg_integer(), boolean()) ::
          {non_neg_integer(), non_neg_integer(), non_neg_integer(), boolean()}
  def new(primary \\ 0, secondary \\ 0, tertiary \\ 0, variable \\ false) do
    {primary, secondary, tertiary, variable}
  end

  @doc """
  Get the primary weight of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  The primary weight as a non-negative integer.

  ### Examples

      iex> Localize.Collation.Element.primary({0x23EC, 0x0020, 0x0008, false})
      0x23EC

  """
  @spec primary(t()) :: non_neg_integer()
  def primary(element) do
    elem(element, 0)
  end

  @doc """
  Get the secondary weight of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  The secondary weight as a non-negative integer.

  ### Examples

      iex> Localize.Collation.Element.secondary({0x23EC, 0x0020, 0x0008, false})
      0x0020

  """
  @spec secondary(t()) :: non_neg_integer()
  def secondary(element) do
    elem(element, 1)
  end

  @doc """
  Get the tertiary weight of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  The tertiary weight as a non-negative integer.

  ### Examples

      iex> Localize.Collation.Element.tertiary({0x23EC, 0x0020, 0x0008, false})
      0x0008

  """
  @spec tertiary(t()) :: non_neg_integer()
  def tertiary(element) do
    elem(element, 2) &&& @weight_mask
  end

  @doc """
  Get the case value of a collation element (TR35 Case Parameters).

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  * `:upper`, `:mixed` or `:lower` (which stands for lower case and
    uncased alike): the value a tailoring gave the element, or else the
    one its root tertiary weight has.

  ### Examples

      iex> Localize.Collation.Element.case_value({0x23EC, 0x0020, 0x0008, false})
      :upper

      iex> Localize.Collation.Element.case_value({0x23EC, 0x0020, 0x000D, false})
      :lower

      iex> Localize.Collation.Element.case_value({0x23EC, 0x0020, 0xC002, false})
      :upper

  """
  @spec case_value(t()) :: case_value()
  def case_value(element) do
    tertiary = elem(element, 2)

    cond do
      (tertiary &&& @case_marker) != 0 -> Map.fetch!(@case_values, tertiary &&& @case_mask)
      tertiary in @upper_tertiaries -> :upper
      true -> :lower
    end
  end

  @doc """
  Give a collation element a case value, as a tailoring does.

  ### Arguments

  * `element` - a collation element tuple.

  * `case_value` - `:upper`, `:mixed` or `:lower`.

  ### Returns

  The element with its tertiary weight unchanged and carrying
  `case_value`.

  ### Examples

      iex> element = Localize.Collation.Element.put_case({0x23EC, 0x0020, 0x0002, false}, :upper)
      iex> {Localize.Collation.Element.tertiary(element), Localize.Collation.Element.case_value(element)}
      {0x0002, :upper}

  """
  @spec put_case(t(), case_value()) :: t()
  def put_case(element, case_value) do
    tertiary = (elem(element, 2) &&& @weight_mask) ||| @case_marker ||| @case_bits[case_value]
    put_elem(element, 2, tertiary)
  end

  @doc """
  Get the tailored quaternary steps of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  The number of steps the element's quaternary weight lies above the
  common quaternary weight: `0` for a four-member element, and the
  fifth member of an element a quaternary relation placed.

  ### Examples

      iex> Localize.Collation.Element.quaternary({0x23EC, 0x0020, 0x0008, false})
      0

      iex> Localize.Collation.Element.quaternary({0x23EC, 0x0020, 0x0008, false, 1})
      1

  """
  @spec quaternary(t()) :: non_neg_integer()
  def quaternary({_primary, _secondary, _tertiary, _variable}) do
    0
  end

  def quaternary(element) do
    elem(element, 4)
  end

  @doc """
  Set the tailored quaternary steps of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  * `quaternary` - the steps above the common quaternary weight.

  ### Returns

  A four-member element when `quaternary` is `0`, otherwise a
  five-member element carrying it.

  ### Examples

      iex> Localize.Collation.Element.put_quaternary({0x23EC, 0x0020, 0x0008, false}, 1)
      {0x23EC, 0x0020, 0x0008, false, 1}

      iex> Localize.Collation.Element.put_quaternary({0x23EC, 0x0020, 0x0008, false, 1}, 0)
      {0x23EC, 0x0020, 0x0008, false}

  """
  @spec put_quaternary(t(), non_neg_integer()) :: t()
  def put_quaternary(element, quaternary) do
    compact(element, quaternary, subweights(element))
  end

  @doc """
  Get the sub-weights of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  * `{primary_sub, secondary_sub, tertiary_sub}`, each `0` for an element
    whose weight at that level is a root weight.

  ### Examples

      iex> Localize.Collation.Element.subweights({0x23EC, 0x0020, 0x0008, false})
      {0, 0, 0}

      iex> Localize.Collation.Element.subweights({0x23EC, 0x0020, 0x0008, false, 0, 1, 0, 2})
      {1, 0, 2}

  """
  @spec subweights(t()) :: {non_neg_integer(), non_neg_integer(), non_neg_integer()}
  def subweights({_primary, _secondary, _tertiary, _variable, _quaternary, sp, ss, st}) do
    {sp, ss, st}
  end

  def subweights(_element) do
    {0, 0, 0}
  end

  @doc """
  Set the sub-weights of a collation element.

  ### Arguments

  * `element` - a collation element tuple.

  * `subweights` - `{primary_sub, secondary_sub, tertiary_sub}`.

  ### Returns

  The element in its most compact form: eight members when any
  sub-weight is not `0`, otherwise four or five.

  ### Examples

      iex> Localize.Collation.Element.put_subweights({0x23EC, 0x0020, 0x0008, false}, {1, 0, 0})
      {0x23EC, 0x0020, 0x0008, false, 0, 1, 0, 0}

      iex> Localize.Collation.Element.put_subweights({0x23EC, 0x0020, 0x0008, false, 1, 1, 0, 0}, {0, 0, 0})
      {0x23EC, 0x0020, 0x0008, false, 1}

  """
  @spec put_subweights(t(), {non_neg_integer(), non_neg_integer(), non_neg_integer()}) :: t()
  def put_subweights(element, subweights) do
    compact(element, quaternary(element), subweights)
  end

  defp compact(element, 0, {0, 0, 0}) do
    {elem(element, 0), elem(element, 1), elem(element, 2), elem(element, 3)}
  end

  defp compact(element, quaternary, {0, 0, 0}) do
    {elem(element, 0), elem(element, 1), elem(element, 2), elem(element, 3), quaternary}
  end

  defp compact(element, quaternary, {sp, ss, st}) do
    {elem(element, 0), elem(element, 1), elem(element, 2), elem(element, 3), quaternary, sp, ss,
     st}
  end

  @doc """
  The first collation element of a numeric segment (TR35 `kn`).

  TR35 puts numeric primary weights "at the start of the digit reordering
  group", after every currency symbol and before the first digit, where the
  root has no weight free. So the element takes the weight before the
  first digit's with the greatest sub-weight, which sorts it after that
  weight and before the next.

  ### Arguments

  * `first_digit_primary` - the root primary weight of the first digit,
    U+0030.

  ### Returns

  An eight-member element that `numeric_lead?/1` recognises.

  ### Examples

      iex> Localize.Collation.Element.numeric_lead(0x2278)
      {0x2277, 0x0020, 0x0002, false, 0, 0xFFFF, 0xFFFF, 0xFFFF}

  """
  @spec numeric_lead(pos_integer()) ::
          {non_neg_integer(), 0x0020, 0x0002, false, 0, 0xFFFF, 0xFFFF, 0xFFFF}
  def numeric_lead(first_digit_primary) do
    {first_digit_primary - 1, 0x0020, 0x0002, false, 0, @numeric_marker, @numeric_marker,
     @numeric_marker}
  end

  @doc """
  Whether a collation element is the first element of a numeric segment.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  * `true` for an element `numeric_lead/1` made.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.Element.numeric_lead?(Localize.Collation.Element.numeric_lead(0x2278))
      true

      iex> Localize.Collation.Element.numeric_lead?({0x2278, 0x0020, 0x0002, false})
      false

  """
  @spec numeric_lead?(t()) :: boolean()
  def numeric_lead?(
        {_primary, _secondary, _tertiary, _variable, _quaternary, @numeric_marker,
         @numeric_marker, @numeric_marker}
      ) do
    true
  end

  def numeric_lead?(_element) do
    false
  end

  @doc """
  A collation element that follows a numeric segment's first element.

  It carries the segment's length or one of its digits as a primary
  sub-weight on a primary weight of `0`. It is only ever compared with the
  element in the same place of another numeric segment, since the first
  elements and the lengths of two segments are equal before their digits
  are compared, so its weight needs no place among the root's, and
  reordering, which remaps primary weights, leaves it as it is.

  ### Arguments

  * `weight` - a positive integer below `0x10000`.

  ### Returns

  An eight-member element.

  ### Examples

      iex> Localize.Collation.Element.numeric_weight(3)
      {0, 0, 0, false, 0, 3, 0, 0}

  """
  @spec numeric_weight(pos_integer()) :: {0, 0, 0, false, 0, pos_integer(), 0, 0}
  def numeric_weight(weight) do
    {0, 0, 0, false, 0, weight, 0, 0}
  end

  @doc """
  Whether a collation element's primary weight is a position just before
  the next root primary weight rather than after its own.

  A tailored position before a root weight `w` is written as `w - 1` with a
  primary sub-weight of 0x8000 or more, as is a numeric segment's first
  element (`numeric_lead/1`). Reordering moves such an element with `w`'s
  group.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  * `true` if the element's primary sub-weight is 0x8000 or more.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.Element.before_next_primary?({0x2277, 0x0020, 0x0002, false, 0, 0x8001, 0, 0})
      true

      iex> Localize.Collation.Element.before_next_primary?({0x2277, 0x0020, 0x0002, false, 0, 3, 0, 0})
      false

  """
  @spec before_next_primary?(t()) :: boolean()
  def before_next_primary?(element) do
    {primary_sub, _secondary_sub, _tertiary_sub} = subweights(element)
    primary_sub >= @before_next_primary
  end

  @doc """
  Check if a collation element is completely ignorable.

  A completely ignorable element has all weights (primary, secondary, tertiary)
  set to zero.

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  * `true` if all weights are zero.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.Element.ignorable?({0, 0, 0, false})
      true

      iex> Localize.Collation.Element.ignorable?({0, 0x0020, 0, false})
      false

  """
  @spec ignorable?(t()) :: boolean()
  def ignorable?(element) do
    primary(element) == 0 and secondary(element) == 0 and tertiary(element) == 0
  end

  @doc """
  Check if a collation element is primary-ignorable.

  A primary-ignorable element has a primary weight of zero but may have
  non-zero secondary or tertiary weights (e.g., combining accents).

  ### Arguments

  * `element` - a collation element tuple.

  ### Returns

  * `true` if the primary weight is zero.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.Element.primary_ignorable?({0, 0x0024, 0x0002, false})
      true

      iex> Localize.Collation.Element.primary_ignorable?({0x23EC, 0x0020, 0x0002, false})
      false

  """
  @spec primary_ignorable?(t()) :: boolean()
  def primary_ignorable?(element) do
    primary(element) == 0
  end

  @doc """
  Check if a collation element is a variable element.

  Variable elements represent spaces, punctuation, symbols, and currency signs.
  An element is variable when its primary weight falls within the
  `{min, max}` range computed by `Localize.Collation.Variable.primary_range/1`
  for the configured `max_variable` setting. The table's parsed variable
  flag is not consulted — it only reflects the default (punctuation)
  boundary and cannot express the other settings. The first element of a
  numeric segment (`numeric_lead/1`) is in the digit group, and is never
  variable.

  ### Arguments

  * `element` - a collation element tuple.

  * `primary_range` - the `{min, max}` primary weight range for variable elements.

  ### Returns

  * `true` if the element's primary weight lies within the range.

  * `false` otherwise.

  ### Examples

      iex> Localize.Collation.Element.variable?({0x0269, 0x0020, 0x0002, true}, {0x0209, 0x0B61})
      true

      iex> Localize.Collation.Element.variable?({0x23EC, 0x0020, 0x0002, false}, {0x0209, 0x0B61})
      false

  """
  @spec variable?(t(), {pos_integer(), non_neg_integer()}) :: boolean()
  def variable?(
        {_primary, _secondary, _tertiary, _variable, _quaternary, @numeric_marker,
         @numeric_marker, @numeric_marker},
        _primary_range
      ) do
    false
  end

  def variable?(element, {min_primary, max_primary}) do
    primary = primary(element)
    primary >= min_primary and primary <= max_primary
  end
end
