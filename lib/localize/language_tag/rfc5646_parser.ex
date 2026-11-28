defmodule Localize.Rfc5646.Parser do
  # Implements parsing for [RFC5646](https://datatracker.ietf.org/doc/html/rfc5646) language
  # tags with [BCP47](https://tools.ietf.org/search/bcp47) extensions.
  #
  # The primary interface to this module is the function
  # `Localize.LanguageTag.parse/1`.
  #
  @moduledoc false

  import Localize.Rfc5646.Helpers

  # `:original` is the text the caller gave, of which `input` is the
  # normalized form; the source language of a `-t-` extension is taken from
  # it as written.
  def parse(rule \\ :language_tag, input, options \\ [])
      when is_atom(rule) and is_binary(input) and is_list(options) do
    context = %{original: original_text(input, Keyword.get(options, :original))}

    apply(__MODULE__, rule, [input, [context: context]])
    |> unwrap(input)
  end

  # The original is read by the offsets of the normalized input, so it is
  # used only where normalizing kept every byte in place.
  defp original_text(input, original)
       when is_binary(original) and byte_size(original) == byte_size(input) do
    original
  end

  defp original_text(input, _original) do
    input
  end

  defp unwrap({:ok, acc, "", _, _, _}, input) when is_list(acc) do
    case duplicate_singleton(acc) do
      nil ->
        {:ok, acc}

      singleton ->
        {:error,
         Localize.ParseError.exception(
           input: input,
           reason: :unexpected_input,
           detail:
             "duplicate singleton #{inspect(singleton)} - " <>
               "a singleton subtag must not appear more than once"
         )}
    end
  end

  defp unwrap({:error, detail, rest, _, _, offset}, input) do
    {:error,
     Localize.ParseError.exception(
       input: input,
       reason: :unexpected_input,
       detail: detail,
       offset: offset,
       rest: rest
     )}
  end

  # RFC 5646 section 2.2.6: a singleton subtag must not be repeated
  # within a tag. The grammar surfaces repeats as duplicate `:locale`
  # ("u") or `:transform` ("t") entries, and as `:duplicate_singleton`
  # markers for the generic a-z singletons (recorded by
  # `Localize.Rfc5646.Helpers.do_collapse_extensions/1` when two
  # extension maps collide on the same singleton key).
  defp duplicate_singleton(fields) do
    cond do
      match?([_, _ | _], Keyword.get_values(fields, :locale)) -> "u"
      match?([_, _ | _], Keyword.get_values(fields, :transform)) -> "t"
      singleton = Keyword.get(fields, :duplicate_singleton) -> singleton
      true -> nil
    end
  end

  # parsec:Localize.Rfc5646.Parser

  # language-tag  = langtag             ; normal language tags
  #               / privateuse          ; private use tag
  #               / grandfathered       ; grandfathered tags

  import NimbleParsec
  import Localize.Rfc5646.Grammar

  # Grandfathered tags are tried first, but only when they span the
  # entire input (the `lookahead(eos())` guard): a grandfathered tag
  # is a complete Language-Tag and cannot carry further subtags. The
  # guard lets inputs that merely share a grandfathered prefix (e.g.
  # "zh-min-nan-x-foo") fall through to the `langtag` production.
  # Trying `langtag` first would wrongly commit to a prefix of the
  # irregular tags ("sgn-be-fr" parses as language "sgn" + region
  # "be", stranding "-fr").
  defparsec(
    :language_tag,
    choice([
      grandfathered() |> lookahead(eos()),
      langtag(),
      private_use()
    ])
    |> eos()
    |> label("a BCP47 language tag")
  )

  # parsec:Localize.Rfc5646.Parser
end
