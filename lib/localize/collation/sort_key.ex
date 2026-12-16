defmodule Localize.Collation.SortKey do
  # Constructs binary sort keys from processed collation elements.
  #
  # Sort keys are multi-level byte sequences that can be compared with
  # binary comparison (`<`, `>`, `==`) to determine string ordering.
  #
  # Structure: [L1 weights] 0000 [L2 weights] 0000 [L3 weights] [0000 L4 weights]
  #
  @moduledoc false

  import Bitwise

  alias Localize.Collation.{Element, Options}

  @level_separator <<0x00, 0x00>>
  @secondary_strengths [:secondary, :tertiary, :quaternary, :identical]
  @tertiary_strengths [:tertiary, :quaternary, :identical]
  @quaternary_strengths [:quaternary, :identical]

  @doc """
  Build a binary sort key from processed collation elements.

  ### Arguments

  * `processed_elements` - a list of `{element, quaternary}` tuples as returned
    by `Localize.Collation.Variable.process/3`.

  * `options` - a `%Localize.Collation.Options{}` struct controlling which levels
    to include.

  * `original_string` - the original input string, used for the identical level
    (default: `nil`).

  ### Returns

  A binary sort key where levels are separated by `<<0x00, 0x00>>`.

  ### Examples

      iex> elements = [{{0x23EC, 0x0020, 0x0008, false}, 0}]
      iex> options = Localize.Collation.Options.new(strength: :primary)
      iex> Localize.Collation.SortKey.build(elements, options)
      <<0x23, 0xEC>>

  """
  @spec build(
          [{Element.t(), non_neg_integer() | {non_neg_integer(), pos_integer()}}],
          Options.t(),
          String.t() | nil
        ) :: binary()
  def build(processed_elements, %Options{} = options, original_string \\ nil) do
    key =
      processed_elements
      |> levels(options)
      |> encode()

    if options.strength == :identical do
      key <> @level_separator <> identical_level(original_string)
    else
      key
    end
  end

  @doc false
  # The weight levels of a sort key, in order, each a list of 16-bit
  # words: primary; secondary from secondary strength; the case level when
  # `case_level` is set; tertiary from tertiary strength; and quaternary
  # from quaternary strength. The identical level is not among them.
  @spec levels(
          [{Element.t(), non_neg_integer() | {non_neg_integer(), pos_integer()}}],
          Options.t()
        ) :: [[non_neg_integer()]]
  def levels(processed_elements, %Options{strength: strength} = options) do
    wide? = wide?(options)

    levels =
      if strength in @quaternary_strengths do
        [quaternary_words(processed_elements, wide?)]
      else
        []
      end

    levels =
      if strength in @tertiary_strengths do
        [tertiary_words(processed_elements, options, wide?) | levels]
      else
        levels
      end

    levels =
      if options.case_level do
        [case_level_words(processed_elements, options) | levels]
      else
        levels
      end

    levels =
      if strength in @secondary_strengths do
        [secondary_words(processed_elements, options, wide?) | levels]
      else
        levels
      end

    [primary_words(processed_elements, wide?) | levels]
  end

  @doc false
  # Writes levels of 16-bit words as a binary, each word big-endian and
  # the levels separated by the word `0x0000`. The words are written in
  # runs of up to eight as small binaries and joined once: appending each
  # word to one binary costs six times as much for a short key, which
  # most sort keys are, and no less for a long one.
  @spec encode([[non_neg_integer()]]) :: binary()
  def encode(levels) do
    levels
    |> level_runs()
    |> :erlang.iolist_to_binary()
  end

  defp level_runs([]) do
    []
  end

  defp level_runs([words]) do
    word_runs(words, [])
  end

  defp level_runs([words | levels]) do
    word_runs(words, [<<0::16>> | level_runs(levels)])
  end

  defp word_runs([a, b, c, d, e, f, g, h | words], runs) do
    [
      <<a::16, b::16, c::16, d::16, e::16, f::16, g::16, h::16>>
      | word_runs(words, runs)
    ]
  end

  defp word_runs([a, b, c, d | words], runs) do
    [<<a::16, b::16, c::16, d::16>> | word_runs(words, runs)]
  end

  defp word_runs([word | words], runs) do
    [<<word::16>> | word_runs(words, runs)]
  end

  defp word_runs([], runs) do
    runs
  end

  defp identical_level(nil) do
    <<>>
  end

  defp identical_level(original_string) do
    :unicode.characters_to_nfd_binary(original_string)
  end

  # A collation with a tailoring writes each weight with its sub-weight
  # (see `Localize.Collation.Element`), as two 16-bit words, so that a
  # tailored weight sorts between the root weight it follows and the next.
  # So does numeric collation, whose elements carry sub-weights too. Other
  # collations write the weight alone.
  defp wide?(%Options{numeric: true}) do
    true
  end

  defp wide?(%Options{tailoring: nil}) do
    false
  end

  defp wide?(_options) do
    true
  end

  # The words a weight writes, in front of `words`. Each level function
  # recurses on the elements and passes the words of the rest as `words`,
  # so no list is made per element.
  defp weight_words(weight, sub, false, words) when weight > 0 or sub > 0 do
    [weight | words]
  end

  defp weight_words(weight, sub, true, words) when weight > 0 or sub > 0 do
    [weight, sub | words]
  end

  defp weight_words(_weight, _sub, _wide?, words) do
    words
  end

  defp primary_words([{element, _q} | elements], wide?) do
    {sub, _secondary_sub, _tertiary_sub} = Element.subweights(element)
    weight_words(Element.primary(element), sub, wide?, primary_words(elements, wide?))
  end

  defp primary_words([], _wide?) do
    []
  end

  # Backwards secondary reverses the order of the elements, not of the
  # words each writes: each element's words go in front of those of the
  # elements before it.
  defp secondary_words(elements, %Options{backwards: true}, wide?) do
    backwards_secondary_words(elements, wide?, [])
  end

  defp secondary_words(elements, _options, wide?) do
    forwards_secondary_words(elements, wide?)
  end

  defp forwards_secondary_words([{element, _q} | elements], wide?) do
    {_primary_sub, sub, _tertiary_sub} = Element.subweights(element)

    weight_words(
      Element.secondary(element),
      sub,
      wide?,
      forwards_secondary_words(elements, wide?)
    )
  end

  defp forwards_secondary_words([], _wide?) do
    []
  end

  defp backwards_secondary_words([{element, _q} | elements], wide?, words) do
    {_primary_sub, sub, _tertiary_sub} = Element.subweights(element)
    words = weight_words(Element.secondary(element), sub, wide?, words)
    backwards_secondary_words(elements, wide?, words)
  end

  defp backwards_secondary_words([], _wide?, words) do
    words
  end

  # TR35 Case Parameters: with case first and no case level, the tertiary
  # level combines a case weight with the tertiary weight, the case weight
  # more significant. A tertiary element takes the case weight 3 whatever
  # the case first, and an element with no tertiary weight writes nothing.
  defp tertiary_words([{element, _q} | elements], options, wide?) do
    {_primary_sub, _secondary_sub, sub} = Element.subweights(element)
    tertiary = Element.tertiary(element)
    words = tertiary_words(elements, options, wide?)

    if tertiary > 0 or sub > 0 do
      weight_words(tertiary_weight(element, tertiary, options), sub, wide?, words)
    else
      words
    end
  end

  defp tertiary_words([], _options, _wide?) do
    []
  end

  defp tertiary_weight(_element, tertiary, %Options{case_level: true}) do
    tertiary
  end

  defp tertiary_weight(_element, tertiary, %Options{case_first: false}) do
    tertiary
  end

  defp tertiary_weight(element, tertiary, options) do
    case_weight =
      if Element.primary(element) == 0 and Element.secondary(element) == 0 do
        3
      else
        case_weight(element, options.case_first)
      end

    case_weight <<< 14 ||| tertiary
  end

  # TR35 Case Parameters: the case level holds the case weight of each
  # element with a primary weight, and at secondary strength or above of
  # each element with a secondary weight too. A continuation element,
  # which has no tertiary weight, writes nothing.
  defp case_level_words([{element, _q} | elements], options) do
    words = case_level_words(elements, options)

    if case_level_element?(element, options.strength) do
      [case_weight(element, options.case_first) | words]
    else
      words
    end
  end

  defp case_level_words([], _options) do
    []
  end

  defp case_level_element?(element, strength) do
    cond do
      Element.tertiary(element) == 0 -> false
      Element.primary(element) > 0 -> true
      strength == :primary -> false
      true -> Element.secondary(element) > 0
    end
  end

  # TR35 Case Parameters: the case weight of a case value.
  defp case_weight(element, :upper) do
    case Element.case_value(element) do
      :upper -> 1
      :mixed -> 2
      :lower -> 3
    end
  end

  defp case_weight(element, _case_first) do
    case Element.case_value(element) do
      :upper -> 3
      :mixed -> 2
      :lower -> 1
    end
  end

  # A quaternary weight is written with its sub-weight where weights are
  # (see `wide?/1`): a shifted tailored element's carries its primary's.
  defp quaternary_words([{_element, quaternary} | elements], wide?) do
    quaternary_word(quaternary, wide?, quaternary_words(elements, wide?))
  end

  defp quaternary_words([], _wide?) do
    []
  end

  defp quaternary_word({weight, sub}, _wide?, words) do
    [weight, sub | words]
  end

  defp quaternary_word(weight, wide?, words) do
    weight_words(weight, 0, wide?, words)
  end
end
