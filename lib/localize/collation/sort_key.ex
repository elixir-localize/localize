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
    wide? = wide?(options)
    key = build_primary(processed_elements, wide?)

    key =
      if options.strength in [:secondary, :tertiary, :quaternary, :identical] do
        key <> @level_separator <> build_secondary(processed_elements, options, wide?)
      else
        key
      end

    key =
      if options.strength in [:tertiary, :quaternary, :identical] do
        key =
          if options.case_level do
            key <> @level_separator <> build_case_level(processed_elements, options)
          else
            key
          end

        key <> @level_separator <> build_tertiary(processed_elements, options, wide?)
      else
        if options.case_level do
          key <> @level_separator <> build_case_level(processed_elements, options)
        else
          key
        end
      end

    key =
      if options.strength in [:quaternary, :identical] do
        key <> @level_separator <> build_quaternary(processed_elements, wide?)
      else
        key
      end

    key =
      if options.strength == :identical do
        nfd =
          if original_string do
            :unicode.characters_to_nfd_binary(original_string)
          else
            <<>>
          end

        key <> @level_separator <> nfd
      else
        key
      end

    key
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

  defp weight_word(weight, sub, false) when weight > 0 or sub > 0 do
    <<weight::16>>
  end

  defp weight_word(weight, sub, true) when weight > 0 or sub > 0 do
    <<weight::16, sub::16>>
  end

  defp weight_word(_weight, _sub, _wide?) do
    <<>>
  end

  defp build_primary(elements, wide?) do
    for {element, _q} <- elements, into: <<>> do
      {sub, _secondary_sub, _tertiary_sub} = Element.subweights(element)
      weight_word(Element.primary(element), sub, wide?)
    end
  end

  defp build_secondary(elements, options, wide?) do
    words =
      for {element, _q} <- elements do
        {_primary_sub, sub, _tertiary_sub} = Element.subweights(element)
        weight_word(Element.secondary(element), sub, wide?)
      end

    words =
      if options.backwards do
        Enum.reverse(words)
      else
        words
      end

    IO.iodata_to_binary(words)
  end

  # TR35 Case Parameters: with case first and no case level, the tertiary
  # level combines a case weight with the tertiary weight, the case weight
  # more significant. A tertiary element takes the case weight 3 whatever
  # the case first, and an element with no tertiary weight writes nothing.
  defp build_tertiary(elements, options, wide?) do
    for {element, _q} <- elements, into: <<>> do
      {_primary_sub, _secondary_sub, sub} = Element.subweights(element)
      tertiary = Element.tertiary(element)

      if tertiary == 0 and sub == 0 do
        <<>>
      else
        weight_word(tertiary_weight(element, tertiary, options), sub, wide?)
      end
    end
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
  defp build_case_level(elements, options) do
    for {element, _q} <- elements, case_level_element?(element, options.strength), into: <<>> do
      <<case_weight(element, options.case_first)::16>>
    end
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
  defp build_quaternary(elements, wide?) do
    for {_elem, quaternary} <- elements, into: <<>> do
      quaternary_word(quaternary, wide?)
    end
  end

  defp quaternary_word({weight, sub}, _wide?) do
    <<weight::16, sub::16>>
  end

  defp quaternary_word(weight, wide?) when weight > 0 do
    weight_word(weight, 0, wide?)
  end

  defp quaternary_word(_weight, _wide?) do
    <<>>
  end
end
