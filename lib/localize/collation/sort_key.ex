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
  @spec build([{Element.t(), non_neg_integer()}], Options.t(), String.t() | nil) :: binary()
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
            key <> @level_separator <> build_case_level(processed_elements)
          else
            key
          end

        key <> @level_separator <> build_tertiary(processed_elements, options, wide?)
      else
        if options.case_level do
          key <> @level_separator <> build_case_level(processed_elements)
        else
          key
        end
      end

    key =
      if options.strength in [:quaternary, :identical] do
        key <> @level_separator <> build_quaternary(processed_elements)
      else
        key
      end

    key =
      if options.strength == :identical do
        nfd =
          if original_string, do: :unicode.characters_to_nfd_binary(original_string), else: <<>>

        key <> @level_separator <> nfd
      else
        key
      end

    key
  end

  # A collation with a tailoring writes each weight with its sub-weight
  # (see `Localize.Collation.Element`), as two 16-bit words, so that a
  # tailored weight sorts between the root weight it follows and the next.
  # Other collations write the weight alone.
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

  defp build_tertiary(elements, options, wide?) do
    for {element, _q} <- elements, into: <<>> do
      {_primary_sub, _secondary_sub, sub} = Element.subweights(element)
      tertiary = apply_case_first(Element.tertiary(element), options.case_first)
      weight_word(tertiary, sub, wide?)
    end
  end

  defp build_case_level(elements) do
    elements
    |> Enum.reduce(<<>>, fn {elem, _q}, acc ->
      if Element.primary(elem) > 0 do
        acc <> <<case_bit(elem)::16>>
      else
        acc
      end
    end)
  end

  defp case_bit(elem) do
    if (Element.tertiary(elem) &&& 0x08) != 0, do: 1, else: 0
  end

  defp build_quaternary(elements) do
    elements
    |> Enum.reduce(<<>>, fn {_elem, q}, acc ->
      if q > 0 do
        acc <> <<q::16>>
      else
        acc
      end
    end)
  end

  defp apply_case_first(tertiary, false), do: tertiary

  defp apply_case_first(tertiary, :upper) do
    case_bit = tertiary &&& 0x08

    if case_bit != 0 do
      tertiary &&& Bitwise.bnot(0x08)
    else
      tertiary ||| 0x08
    end
  end

  defp apply_case_first(tertiary, :lower) do
    tertiary
  end
end
