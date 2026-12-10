defmodule Localize.LanguageTag do
  @moduledoc """
  Represents a language tag as defined in [rfc5646](https://tools.ietf.org/html/rfc5646)
  with extensions "u" and "t" as defined in [BCP 47](https://tools.ietf.org/html/bcp47).

  Language tags are used to help identify languages, whether spoken,
  written, signed, or otherwise signaled, for the purpose of
  communication.  This includes constructed and artificial languages
  but excludes languages not intended primarily for human
  communication, such as programming languages.

  ## The identifiers a tag carries

  * `requested_locale_id` is the text the tag was asked for with.

  * `canonical_locale_id` is that request in canonical form, not
    maximized: `"en-AU"` stays `"en-AU"`.

  * `resolved_locale_id` is the CLDR locale the request resolves to by
    TR35's resource-bundle lookup, whatever locales the application
    supports: `"fa-IR"` resolves to `:fa`. It names the locale itself,
    and is what a parent, a fallback chain or a download is found by.

  * `matched_locale_id` is the configured locale whose data serves the
    tag: the one that best matches the request, which with
    `:supported_locales` restricted to `en` and `de` is `:en` for
    `"fa"`. Only `Localize.validate_locale/1` sets it; `new/1` leaves it
    `nil`.

  ## Syntax

  A language tag is composed from a sequence of one or more "subtags",
  each of which refines or narrows the range of language identified by
  the overall tag.  Subtags, in turn, are a sequence of alphanumeric
  characters (letters and digits), distinguished and separated from
  other subtags in a tag by a hyphen ("-", [Unicode] U+002D).

  There are different types of subtag, each of which is distinguished
  by length, position in the tag, and content: each subtag's type can
  be recognized solely by these features.  This makes it possible to
  extract and assign some semantic information to the subtags, even if
  the specific subtag values are not recognized.  Thus, a language tag
  processor need not have a list of valid tags or subtags (that is, a
  copy of some version of the IANA Language Subtag Registry) in order
  to perform common searching and matching operations.  The only
  exceptions to this ability to infer meaning from subtag structure are
  the grandfathered tags listed in the productions 'regular' and
  'irregular' below.  These tags were registered under [RFC3066] and
  are a fixed list that can never change.

  The syntax of the language tag in ABNF is:

   Language-Tag  = langtag             ; normal language tags
                 / privateuse          ; private use tag
                 / grandfathered       ; grandfathered tags

   langtag       = language
                   ["-" script]
                   ["-" region]
                   *("-" variant)
                   *("-" extension)
                   ["-" privateuse]

   language      = 2*3ALPHA            ; shortest ISO 639 code
                   ["-" extlang]       ; sometimes followed by
                                       ; extended language subtags
                 / 4ALPHA              ; or reserved for future use
                 / 5*8ALPHA            ; or registered language subtag

   extlang       = 3ALPHA              ; selected ISO 639 codes
                   *2("-" 3ALPHA)      ; permanently reserved

   script        = 4ALPHA              ; ISO 15924 code

   region        = 2ALPHA              ; ISO 3166-1 code
                 / 3DIGIT              ; UN M.49 code

   variant       = 5*8alphanum         ; registered variants
                 / (DIGIT 3alphanum)

   extension     = singleton 1*("-" (2*8alphanum))

                                       ; Single alphanumerics
                                       ; "x" reserved for private use
   singleton     = DIGIT               ; 0 - 9
                 / %x41-57             ; A - W
                 / %x59-5A             ; Y - Z
                 / %x61-77             ; a - w
                 / %x79-7A             ; y - z

   privateuse    = "x" 1*("-" (1*8alphanum))

   grandfathered = irregular           ; non-redundant tags registered
                 / regular             ; during the RFC 3066 era

   irregular     = "en-GB-oed"         ; irregular tags do not match
                 / "i-ami"             ; the 'langtag' production and
                 / "i-bnn"             ; would not otherwise be
                 / "i-default"         ; considered 'well-formed'
                 / "i-enochian"        ; These tags are all valid,
                 / "i-hak"             ; but most are deprecated
                 / "i-klingon"         ; in favor of more modern
                 / "i-lux"             ; subtags or subtag
                 / "i-mingo"           ; combination
                 / "i-navajo"
                 / "i-pwn"
                 / "i-tao"
                 / "i-tay"
                 / "i-tsu"
                 / "sgn-BE-FR"
                 / "sgn-BE-NL"
                 / "sgn-CH-DE"

   regular       = "art-lojban"        ; these tags match the 'langtag'
                 / "cel-gaulish"       ; production, but their subtags
                 / "no-bok"            ; are not extended language
                 / "no-nyn"            ; or variant subtags: their meaning
                 / "zh-guoyu"          ; is defined by their registration
                 / "zh-hakka"          ; and all of these are deprecated
                 / "zh-min"            ; in favor of a more modern
                 / "zh-min-nan"        ; subtag or sequence of subtags
                 / "zh-xiang"

   alphanum      = (ALPHA / DIGIT)     ; letters and numbers

  All subtags have a maximum length of eight characters.  Whitespace is
  not permitted in a language tag.  There is a subtlety in the ABNF
  production 'variant': a variant starting with a digit has a minimum
  length of four characters, while those starting with a letter have a
  minimum length of five characters.

  ## Unicode BCP 47 Extension type "u" - Locale

  Extension | Description                      | Examples
  +-------+ | -------------------------------  | ---------
  ca        | Calendar type                    | buddhist, chinese, gregory
  cf        | Currency format style            | standard, account
  co        | Collation type                   | standard, search, phonetic, pinyin
  cu        | Currency type                    | ISO4217 code like "USD", "EUR"
  fw        | First day of the week identifier | sun, mon, tue, wed, ...
  hc        | Hour cycle identifier            | h12, h23, h11, h24
  lb        | Line break style identifier      | strict, normal, loose
  lw        | Word break identifier            | normal, breakall, keepall, phrase
  ms        | Measurement system identifier    | metric, ussystem, uksystem
  mu        | Measurement unit override        | celsius, fahrenhe, kelvin which overrides the ms key
  nu        | Number system identifier         | arabext, armnlow, roman, tamldec
  rg        | Region override                  | The value is a unicode_region_subtag for a regular region (not a macroregion), suffixed by "ZZZZ"
  sd        | Subdivision identifier           | A unicode_subdivision_id, which is a unicode_region_subtagconcatenated with a unicode_subdivision_suffix.
  ss        | Break suppressions identifier    | none, standard
  tz        | Timezone identifier              | Short identifiers defined in terms of a TZ time zone database
  va        | Common variant type              | POSIX style locale variant

  ## Unicode BCP 47 Extension type "t" - Transforms

  Extension | Description
  +-------+ | -----------------------------------------
  mo        | Transform extension mechanism: to reference an authority or rules for a type of transformation
  s0        | Transform source: for non-languages/scripts, such as fullwidth-halfwidth conversion.
  d0        | Transform sdestination: for non-languages/scripts, such as fullwidth-halfwidth conversion.
  i0        | Input Method Engine transform
  k0        | Keyboard transform
  t0        | Machine Translation: Used to indicate content that has been machine translated
  h0        | Hybrid Locale Identifiers: h0 with the value 'hybrid' indicates that the -t- value is a language that is mixed into the main language tag to form a hybrid
  x0        | Private use transform

  Extensions are formatted by specifying keyword pairs after an extension
  separator. The example `de-DE-u-co-phonebk` specifies German as spoken in
  Germany with a collation of `phonebk`.  Another example, "en-latn-AU-u-cf-account"
  represents English as spoken in Australia, with the number system "latn" but
  formatting currencies with the "accounting" style.
  """
  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.LanguageTag.{Parser, T, U}
  alias Localize.Locale
  alias Localize.SupplementalData

  # The grandfathered tags of RFC 5646 section 2.1 - a closed list
  # registered under RFC 3066 that can never change. The spellings
  # here use the registry case because that is how the CLDR
  # languageAlias supplemental data keys them; lookups are performed
  # on the downcased form (the grammar only sees downcased input).
  @grandfathered_tags [
    "art-lojban",
    "cel-gaulish",
    "en-GB-oed",
    "i-ami",
    "i-bnn",
    "i-default",
    "i-enochian",
    "i-hak",
    "i-klingon",
    "i-lux",
    "i-mingo",
    "i-navajo",
    "i-pwn",
    "i-tao",
    "i-tay",
    "i-tsu",
    "no-bok",
    "no-nyn",
    "sgn-BE-FR",
    "sgn-BE-NL",
    "sgn-CH-DE",
    "zh-guoyu",
    "zh-hakka",
    "zh-min",
    "zh-min-nan",
    "zh-xiang"
  ]

  defstruct language: nil,
            language_subtags: [],
            script: nil,
            territory: nil,
            language_variants: [],
            locale: %{},
            transform: %{},
            extensions: %{},
            private_use: [],
            requested_locale_id: nil,
            canonical_locale_id: nil,
            resolved_locale_id: nil,
            matched_locale_id: nil

  # Maximum byte length accepted by `parse/1` and `new/1`. Even the
  # most extravagant well-formed BCP-47 tag fits in well under this
  # bound; the cap prevents unbounded grammar work on hostile input.
  # Override with `config :localize, :max_locale_id_bytes, n`.
  @default_max_locale_id_bytes 256

  # The largest distance language matching accepts by default: below
  # CLDR's default script distance (50), as ICU's `LocaleMatcher` takes
  # it, so a supported locale in another script or another language is
  # not a match. CLDR's own closer pairs still are: `ja-Latn` to `ja` (5),
  # `zh-Latn` to `zh` (20), `bal` to `ur` (24).
  @default_distance 49

  # The score a fallback is returned with, which is no match: CLDR's
  # distance between two languages.
  @no_match_distance 80

  # The parts of a validated tag `url_segment/2` writes.
  @url_segment_parts [
    :canonical_locale_id,
    :matched_locale_id,
    :resolved_locale_id,
    :language,
    :script,
    :territory
  ]

  @type t :: %__MODULE__{
          language: Locale.language(),
          language_subtags: [String.t()],
          script: Locale.script(),
          territory: Locale.territory(),
          language_variants: [String.t()],
          locale: U.t() | %{},
          transform: T.t() | %{},
          extensions: map(),
          private_use: [String.t()],
          requested_locale_id: String.t(),
          canonical_locale_id: String.t() | nil,
          resolved_locale_id: Locale.locale_id() | nil,
          matched_locale_id: Locale.locale_id()
        }

  @doc """
  Parse a locale identifier into a `t:Localize.LanguageTag` struct.

  Calls the internal grammar parser, then validates the language,
  script, and territory subtags against the CLDR validity sets
  before atomising them. Subtags that are grammatically valid but
  not recognised return `{:error, %Localize.InvalidSubtagError{}}`
  — this gates atomisation behind a bounded set so untrusted input
  cannot exhaust the atom table.

  ### Arguments

  * `locale_id` is any [BCP 47](https://tools.ietf.org/search/bcp47)
    string.

  ### Returns

  * `{:ok, t:Localize.LanguageTag}` or

  * `{:error, reason}`

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-US")
      iex> tag.language
      :en
      iex> tag.territory
      :US

      iex> {:error, error} = Localize.LanguageTag.parse("not a locale")
      iex> is_exception(error)
      true

  """
  @spec parse(String.t()) :: {:ok, t()} | {:error, Exception.t()}
  def parse(locale_id) when is_binary(locale_id) do
    if byte_size(locale_id) > max_locale_id_bytes() do
      {:error, Localize.InvalidLocaleError.exception(locale_id: input_summary(locale_id))}
    else
      with {:ok, map} <- Parser.parse(locale_id) do
        from_fields(map)
      end
    end
  end

  def parse(locale_id) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale_id)}
  end

  # A parsed tag from the bare map of a tag the grammar has read, by the one
  # path every tag takes, and the source language of its `-t-` extension the
  # same way.
  defp from_fields(map) do
    resolved = resolve_aliases(map)

    with {:ok, validated} <- validate_subtags(resolved),
         {:ok, transform} <- transform_from_fields(validated.transform) do
      {:ok, struct(__MODULE__, %{validated | transform: transform})}
    end
  end

  defp transform_from_fields(%{"language" => {:tlang, fields, requested}} = transform) do
    with {:ok, language} <- from_fields(Parser.fields_map(fields, requested)) do
      {:ok, Map.put(transform, "language", language)}
    end
  end

  defp transform_from_fields(transform) do
    {:ok, transform}
  end

  @doc false
  def max_locale_id_bytes do
    Application.get_env(:localize, :max_locale_id_bytes, @default_max_locale_id_bytes)
  end

  # Truncate a too-long input to a short representative form for the
  # error message — never echo the full attacker-controlled binary.
  defp input_summary(binary) when is_binary(binary) do
    head = binary |> binary_part(0, min(32, byte_size(binary)))
    "#{head}… (#{byte_size(binary)} bytes, exceeds #{max_locale_id_bytes()})"
  end

  @doc """
  Parse a locale identifier into a `Localize.LanguageTag` struct and raises on error

  ### Arguments

  * `locale_id` is any [BCP 47](https://tools.ietf.org/search/bcp47)
    string.

  ### Returns

  * `t:Localize.LanguageTag` or

  * raises an exception

  ### Examples

      iex> tag = Localize.LanguageTag.parse!("fr-CA")
      iex> tag.language
      :fr
      iex> tag.territory
      :CA

  """
  @spec parse!(String.t()) :: t() | none()
  def parse!(locale_string) do
    case parse(locale_string) do
      {:ok, tag} -> tag
      {:error, exception} -> raise exception
    end
  end

  # Lifts the parser's bare map into a struct, atomising the subtags
  # safely with respect to atom-table growth. Each of language, script,
  # and territory is gated through its respective validity module so
  # atomisation is bounded by the CLDR validity sets. Unknown subtags
  # return `Localize.InvalidSubtagError`.
  @spec validate_subtags(map()) :: {:ok, map()} | {:error, Exception.t()}
  defp validate_subtags(%{} = map) do
    with {:ok, language} <- atomize_language(Map.get(map, :language)),
         {:ok, script} <- atomize_script(Map.get(map, :script)),
         {:ok, territory} <- atomize_territory(Map.get(map, :territory)) do
      {:ok,
       map
       |> Map.put(:language, language)
       |> Map.put(:script, script)
       |> Map.put(:territory, territory)}
    end
  end

  defp atomize_language(nil) do
    {:ok, nil}
  end

  # `nil`, the code for Nila, is in CLDR's validity data, but its atom is
  # `nil`, which a tag reads as "no language": `nil-ID` became Indonesian
  # with the canonical id `-ID`. CLDR has no data for Nila, so the code is
  # refused rather than misread.
  defp atomize_language(value) when value in ["nil", "NIL", "Nil"] do
    {:error,
     Localize.InvalidSubtagError.exception(
       key: :language,
       value: value,
       reason: :not_representable
     )}
  end

  defp atomize_language(value) when is_binary(value) do
    case Localize.Validity.Language.validate(value) do
      # The validity data's own atom: no atom is made from the caller's text.
      {:ok, code, _status} ->
        {:ok, code}

      {:error, _} ->
        {:error,
         Localize.InvalidSubtagError.exception(
           key: :language,
           value: value,
           reason: :unknown_language
         )}
    end
  end

  defp atomize_script(nil) do
    {:ok, nil}
  end

  # Already atomised — comes from supplemental alias data, which mixes
  # string and atom forms. Atoms from that source are part of a curated
  # finite set, so no DOS risk.
  defp atomize_script(value) when is_atom(value) do
    {:ok, value}
  end

  defp atomize_script(value) when is_binary(value) do
    case Localize.Validity.Script.validate(value) do
      {:ok, code, _status} ->
        {:ok, code}

      {:error, _} ->
        {:error,
         Localize.InvalidSubtagError.exception(
           key: :script,
           value: value,
           reason: :unknown_script
         )}
    end
  end

  defp atomize_territory(nil) do
    {:ok, nil}
  end

  # Already atomised — comes from supplemental alias data, which mixes
  # string and atom forms. Atoms from that source are part of a curated
  # finite set, so no DOS risk.
  defp atomize_territory(value) when is_atom(value) do
    {:ok, value}
  end

  defp atomize_territory(value) when is_binary(value) do
    case Localize.Validity.Territory.validate(value) do
      {:ok, code, _status} ->
        {:ok, code}

      {:error, _} ->
        {:error,
         Localize.InvalidSubtagError.exception(
           key: :territory,
           value: value,
           reason: :unknown_territory
         )}
    end
  end

  @doc """
  Create a fully resolved language tag from a locale string.

  Parses the input, canonicalizes extensions, and adds likely
  subtags to populate the `language`, `script`, and `territory`
  fields with the maximized resolution. The `canonical_locale_id`
  is set to the *canonical syntax* of the caller's request — the
  input with aliases replaced and subtags ordered, but neither
  maximized nor minimized — so `"en"` stays `"en"` and `"en-US"`
  stays `"en-US"`.

  `resolved_locale_id` is the CLDR locale the request resolves to, found
  by TR35's resource-bundle lookup over every CLDR locale, as ICU's
  resource lookup finds it: the locale itself where CLDR has it, else
  the first CLDR locale it inherits from (`pt-BR` is `pt`, `zh-TW` is
  `zh-Hant`, `en-QA` is `en`), else the root, `:und`. It is never chosen
  by language matching, so a script CLDR has no locale for gets the
  root's data rather than another script's: `ru-Latn` is `:und`, not
  `:ru`. `matched_locale_id` is left `nil`: choosing the configured locale
  whose data serves a tag is `Localize.validate_locale/1`'s, which is the
  function to resolve a locale with.

  ### Arguments

  * `locale_id` is any BCP 47 locale string.

  ### Returns

  * `{:ok, language_tag}` with its subtags maximized, its canonical id
    and its `resolved_locale_id` set, and `matched_locale_id` `nil`, or

  * `{:error, reason}` if parsing, canonicalization, or likely
    subtag resolution fails.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.new("zh-TW")
      iex> tag.language
      :zh
      iex> tag.script
      :Hant
      iex> tag.territory
      :TW
      iex> tag.canonical_locale_id
      "zh-TW"
      iex> tag.resolved_locale_id
      :"zh-Hant"

      iex> {:ok, tag} = Localize.LanguageTag.new("ru-Latn")
      iex> tag.resolved_locale_id
      :und

  """
  @spec new(String.t()) :: {:ok, t()} | {:error, term()}
  def new(locale_id) when is_binary(locale_id) do
    with {:ok, parsed} <- parse(locale_id) do
      from_parsed(parsed)
    end
  end

  def new(locale_id) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale_id)}
  end

  @doc false
  # The resolved tag of a parsed one: canonicalized, its likely subtags
  # added and its CLDR locale id found. `new/1` takes this path, and so does
  # the source language of a `-t-` extension, which the parser has read.
  @spec from_parsed(t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_parsed(%__MODULE__{} = parsed) do
    with {:ok, canonical} <- canonicalize(parsed),
         {:ok, resolved} <- remove_likely_subtags(canonical) do
      # `remove_likely_subtags/1` maximizes the subtag fields but leaves
      # `canonical_locale_id` set to the minimized form. Restore the
      # canonical-syntax id computed by `canonicalize/1` so the field
      # faithfully reflects the caller's request (`en` stays `en`,
      # `en-US` stays `en-US`) rather than collapsing to the minimal
      # identity form. Locale identity keys off `resolved_locale_id` and
      # data lookup off `matched_locale_id`, not this field.
      locale_id =
        Localize.Locale.Inheritance.bundle_locale_id(subtags_key(canonical), locale_id_index())

      {:ok,
       %{
         resolved
         | canonical_locale_id: canonical.canonical_locale_id,
           resolved_locale_id: locale_id
       }}
    end
  end

  # Each CLDR locale's subtags, as `parse/1` and `canonicalize/1` read
  # them, mapped to the atom already in `all_locale_ids/0`, so no atom is
  # made from the input. Extensions choose preferences, not the locale whose
  # data is used, so the bundle lookup reads the subtags alone:
  # `und-u-nu-latn` is the root, as `und` is.
  defp locale_id_index do
    cached(:locale_id_index, fn ->
      Map.new(SupplementalData.all_locale_ids(), &{parsed_locale_id_subtags(&1), &1})
    end)
  end

  @doc false
  # Sets the configured locale whose data serves a tag, as
  # `Localize.validate_locale/1` negotiates it against the supported
  # locales. The locale the request resolves to is not changed.
  @spec put_matched_locale_id(t(), Locale.locale_id()) :: t()
  def put_matched_locale_id(%__MODULE__{} = language_tag, locale_id) when is_atom(locale_id) do
    %{language_tag | matched_locale_id: locale_id}
  end

  @doc """
  Returns the subtags of a language tag as they were asked for.

  A tag made by `new/1` or `Localize.validate_locale/1` holds its subtags
  maximized by likely subtags: `fr-CA` is `fr-Latn-CA` in its fields. The
  subtags as requested are those of its canonical locale identifier,
  aliases replaced but nothing added, so a validated `zh-TW` is
  `{:zh, nil, :TW, []}` and a validated `und` is the root, although its
  fields name English. Extensions are not part of the result.

  ### Arguments

  * `language_tag` is a `t:Localize.LanguageTag.t/0`, as `new/1`,
    `parse/1` or `Localize.validate_locale/1` return it.

  ### Returns

  * `{:ok, {language, script, territory, variants}}`: the language, script
    and territory atoms, `nil` for a script or territory the request did
    not name, and the variants as a list of strings, or

  * `{:error, exception}` when the tag carries no locale identifier at
    all, which no constructor makes.

  ### Examples

      iex> {:ok, tag} = Localize.validate_locale("fr-CA")
      iex> Localize.LanguageTag.requested_subtags(tag)
      {:ok, {:fr, nil, :CA, []}}
      iex> {tag.language, tag.script, tag.territory}
      {:fr, :Latn, :CA}

      iex> {:ok, tag} = Localize.validate_locale("iw")
      iex> Localize.LanguageTag.requested_subtags(tag)
      {:ok, {:he, nil, nil, []}}

      iex> {:ok, parsed} = Localize.LanguageTag.parse("zh-TW")
      iex> Localize.LanguageTag.requested_subtags(parsed)
      {:ok, {:zh, nil, :TW, []}}

  """
  @doc since: "1.12.0"
  @spec requested_subtags(t()) ::
          {:ok, {atom(), atom() | nil, atom() | nil, [String.t()]}} | {:error, Exception.t()}
  def requested_subtags(%__MODULE__{canonical_locale_id: canonical_locale_id})
      when is_binary(canonical_locale_id) do
    with {:ok, requested} <- parse(canonical_locale_id) do
      {:ok, subtags_key(requested)}
    end
  end

  # A parsed tag is not yet canonicalized: its fields are the subtags it
  # was asked for.
  def requested_subtags(
        %__MODULE__{canonical_locale_id: nil, requested_locale_id: requested} = tag
      )
      when is_binary(requested) do
    {:ok, subtags_key(tag)}
  end

  def requested_subtags(language_tag) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: inspect(language_tag))}
  end

  @doc """
  Writes a part of a locale as a URL path segment, in lower case.

  BCP 47 tags are case-insensitive and URL paths are conventionally lower
  case, so a locale's path segment is its identifier or subtag in lower
  case: `zh-Hant` is written `"zh-hant"` and the territory `:US` is
  written `"us"`. This is the one place a locale is lower-cased; a caller
  never lower-cases a locale itself.

  ### Arguments

  * `locale` is a locale identifier string or atom, a
    `t:Localize.LanguageTag.t/0`, or anything else
    `Localize.validate_locale/1` takes. It is validated with
    `Localize.validate_locale/1`.

  * `part` is the part of the validated locale to write:
    `:canonical_locale_id` (the default), `:matched_locale_id`,
    `:resolved_locale_id`, `:language`, `:script` or `:territory`.

  ### Returns

  * `{:ok, segment}` where `segment` is a lower-case string, or

  * `{:error, exception}` when the locale is not valid, or `part` is not
    one of the parts above.

  ### Examples

      iex> Localize.LanguageTag.url_segment("zh-Hant")
      {:ok, "zh-hant"}

      iex> Localize.LanguageTag.url_segment("en-US", :territory)
      {:ok, "us"}

      iex> Localize.LanguageTag.url_segment("fr", :language)
      {:ok, "fr"}

      iex> Localize.LanguageTag.url_segment({:und, nil, :BR, []}, :resolved_locale_id)
      {:ok, "pt"}

  """
  @doc since: "1.12.0"
  @spec url_segment(t() | String.t() | atom() | tuple(), atom()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def url_segment(locale, part \\ :canonical_locale_id)

  def url_segment(locale, part) when part in @url_segment_parts do
    with {:ok, language_tag} <- Localize.validate_locale(locale) do
      language_tag
      |> Map.fetch!(part)
      |> lower_case_segment(part)
    end
  end

  def url_segment(_locale, part) do
    {:error, Localize.Utils.Helpers.invalid_value(part, "one of #{inspect(@url_segment_parts)}")}
  end

  # BCP 47 subtags are case-insensitive, so the lower-case form names the
  # same locale; it is written for a URL and never read back as a locale.
  # credo:disable-for-lines:8 Localize.Credo.LocaleAsText
  defp lower_case_segment(value, _part) when is_atom(value) and not is_nil(value) do
    {:ok, String.downcase(Atom.to_string(value))}
  end

  defp lower_case_segment(value, _part) when is_binary(value) do
    {:ok, String.downcase(value)}
  end

  defp lower_case_segment(nil, part) do
    {:error, Localize.Utils.Helpers.invalid_value(nil, "a locale with a #{part}")}
  end

  @doc false
  # A parsed tag of a locale's subtags, for a walk that has subtags rather
  # than a locale's text, such as a parent. It is asked for with the
  # subtags' canonical name, and is resolved by `Localize.validate_locale/1`
  # like any parsed tag.
  @spec from_subtags({atom(), atom() | nil, atom() | nil, [String.t()]}) :: t()
  def from_subtags({language, script, territory, variants}) do
    subtags = [
      language: language,
      script: script,
      territory: territory,
      language_variants: variants
    ]

    requested_locale_id = build_canonical_name(struct!(__MODULE__, subtags))

    struct!(__MODULE__, [{:requested_locale_id, requested_locale_id} | subtags])
  end

  @doc false
  # A tag with another tag's `-u-` and `-t-` extensions, so that a parent
  # keeps its child's preferences, such as the calendar and the numbering
  # system. Its canonical id is its requested subtags with those
  # extensions; its subtags and locale ids are unchanged.
  @spec put_extensions_of(t(), t()) :: t()
  def put_extensions_of(%__MODULE__{} = language_tag, %__MODULE__{} = from) do
    with_extensions = %{language_tag | locale: from.locale, transform: from.transform}
    %{with_extensions | canonical_locale_id: requested_name(with_extensions)}
  end

  @doc """
  Returns a language tag with one of its `-u-` (Unicode locale extension)
  keywords set, or removed.

  This is how a tag's `-u-` keywords are changed: the tag is rebuilt
  through its own API, so its canonical id names the new keyword. Its
  subtags and its locale ids are unchanged.

  ### Arguments

  * `language_tag` is a `t:Localize.LanguageTag.t/0`.

  * `key` is a `-u-` keyword as the `Localize.LanguageTag.U` struct names
    it, for example `:ca`, `:co`, `:hc`, `:ks`, `:kn` or `:cu`.

  * `value` is the keyword's value in the form that struct holds it, for
    example `:primary` for `-u-ks-level1`, `:yes` for `-u-kn`, or `:EUR`
    for `-u-cu-eur`. `nil` removes the keyword.

  ### Returns

  * `{:ok, language_tag}` with the keyword set.

  * `{:error, %Localize.InvalidSubtagError{}}` if `value` is not valid for
    `key`.

  * `{:error, %Localize.InvalidValueError{}}` if `key` is not a `-u-`
    keyword, or `language_tag` is not a language tag.

  ### Examples

      iex> {:ok, tag} = Localize.validate_locale("de-DE-u-co-phonebk")
      iex> {:ok, tag} = Localize.LanguageTag.put_locale_keyword(tag, :ks, :primary)
      iex> tag.canonical_locale_id
      "de-DE-u-co-phonebk-ks-level1"

      iex> {:ok, tag} = Localize.validate_locale("de-DE-u-co-phonebk")
      iex> {:error, %Localize.InvalidSubtagError{}} =
      ...>   Localize.LanguageTag.put_locale_keyword(tag, :ks, :level1)

  """
  @doc since: "1.12.0"
  @spec put_locale_keyword(t(), atom(), term()) :: {:ok, t()} | {:error, Exception.t()}
  def put_locale_keyword(%__MODULE__{} = language_tag, key, value)
      when is_atom(key) and key != :__struct__ do
    keywords = locale_keywords(language_tag.locale)

    with :ok <- locale_keyword(keywords, key),
         {:ok, value} <- locale_keyword_value(key, value) do
      updated = %{language_tag | locale: Map.replace!(keywords, key, value)}
      {:ok, %{updated | canonical_locale_id: requested_name(updated)}}
    end
  end

  def put_locale_keyword(%__MODULE__{}, key, _value) do
    {:error, Localize.InvalidValueError.exception(value: key, expected: "a -u- keyword")}
  end

  def put_locale_keyword(language_tag, _key, _value) do
    {:error,
     Localize.InvalidValueError.exception(value: language_tag, expected: "a language tag")}
  end

  defp locale_keyword(keywords, key) do
    if Map.has_key?(keywords, key) do
      :ok
    else
      {:error, Localize.InvalidValueError.exception(value: key, expected: "a -u- keyword")}
    end
  end

  # A keyword set to `nil` is removed; any other value must be one the key
  # takes, so the tag's canonical id can be written.
  defp locale_keyword_value(_key, nil) do
    {:ok, nil}
  end

  defp locale_keyword_value(key, value) do
    Localize.Validity.U.validate_value(key, value)
  end

  defp locale_keywords(%U{} = keywords) do
    keywords
  end

  defp locale_keywords(_no_keywords) do
    struct!(U, [])
  end

  # The canonical name of a tag's requested subtags and its extensions.
  defp requested_name(%__MODULE__{} = language_tag) do
    case requested_subtags(language_tag) do
      {:ok, {language, script, territory, variants}} ->
        build_canonical_name(%{
          language_tag
          | language: language,
            script: script,
            territory: territory,
            language_variants: variants
        })

      {:error, _exception} ->
        build_canonical_name(language_tag)
    end
  end

  @doc false
  # Whether an atom is a CLDR locale id, one of `all_locale_ids/0`.
  @spec cldr_locale_id?(term()) :: boolean()
  def cldr_locale_id?(locale_id) when is_atom(locale_id) do
    Map.has_key?(subtags_by_locale_id(), locale_id)
  end

  def cldr_locale_id?(_locale_id) do
    false
  end

  @doc false
  # The subtags of a CLDR locale id, as `subtags_key/1` shapes them:
  # `{:zh, :Hant, :HK, []}` for `:"zh-Hant-HK"`; `nil` for an atom that is
  # no CLDR locale id.
  @spec locale_id_subtags(term()) :: {atom(), atom() | nil, atom() | nil, [String.t()]} | nil
  def locale_id_subtags(locale_id) when is_atom(locale_id) do
    Map.get(subtags_by_locale_id(), locale_id)
  end

  def locale_id_subtags(_locale_id) do
    nil
  end

  @doc false
  # The CLDR locale id whose subtags these are, or `nil` where no CLDR
  # locale has them.
  @spec subtags_locale_id({atom(), atom() | nil, atom() | nil, [String.t()]}) :: atom() | nil
  def subtags_locale_id(subtags) do
    Map.get(locale_id_index(), subtags)
  end

  defp subtags_by_locale_id do
    cached(:subtags_by_locale_id, fn ->
      Map.new(locale_id_index(), fn {subtags, locale_id} -> {locale_id, subtags} end)
    end)
  end

  defp parsed_locale_id_subtags(locale_id) do
    locale_id
    |> Atom.to_string()
    |> parse!()
    |> canonicalize!()
    |> subtags_key()
  end

  @doc false
  # The subtags that name a locale, the key CLDR's locale data is looked up
  # by: a tag is never turned back into text to find its locale.
  @spec subtags_key(t()) :: {atom() | nil, atom() | nil, atom() | nil, [String.t()]}
  def subtags_key(%__MODULE__{} = tag) do
    {tag.language, tag.script, tag.territory, tag.language_variants}
  end

  @doc """
  Create a fully resolved language tag, raising on error.

  Same as `new/1` but returns the struct directly or raises
  an exception.

  ### Arguments

  * `locale_id` is any BCP 47 locale string.

  ### Returns

  * A fully resolved `t:Localize.LanguageTag.t/0` struct.

  * Raises an exception if parsing, canonicalization, or likely
    subtag resolution fails.

  ### Examples

      iex> tag = Localize.LanguageTag.new!("zh-TW")
      iex> tag.script
      :Hant
      iex> tag.canonical_locale_id
      "zh-TW"

  """
  @spec new!(String.t()) :: t() | no_return()
  def new!(locale_id) do
    case new(locale_id) do
      {:ok, tag} -> tag
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Produce the canonical locale identifier string from a
  `Localize.LanguageTag` struct.

  The canonical form follows the Unicode CLDR specification
  at [TR35 Locale ID Canonicalization](https://www.unicode.org/reports/tr35/tr35.html#LocaleId_Canonicalization):

  * Language subtag is lowercase.

  * Script subtag is title case.

  * Region subtag is uppercase.

  * All other subtags are lowercase.

  * Variants are sorted alphabetically.

  * Extensions are sorted alphabetically by their singleton.

  * Within extensions, attributes are sorted alphabetically
    and fields are sorted by key.

  * The keyword value `"true"` is removed from the canonical form.

  If the `canonical_locale_id` has already been computed, it
  is returned directly.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  ### Returns

  * A canonical string representation of the language tag, or

  * `{:error, %Localize.InvalidValueError{}}` if `language_tag` is not
    a `t:Localize.LanguageTag.t/0`.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-US")
      iex> Localize.LanguageTag.to_string(tag)
      "en-US"

  """
  @spec to_string(t()) :: String.t() | {:error, Exception.t()}
  def to_string(%__MODULE__{canonical_locale_id: name}) when is_binary(name) do
    name
  end

  # A struct built by hand renders from its fields of the right shape.
  def to_string(%__MODULE__{} = language_tag) do
    language_tag
    |> sanitize_fields()
    |> build_canonical_name()
  end

  def to_string(language_tag) do
    {:error, not_a_language_tag(language_tag)}
  end

  @doc false
  # Checks the shape of a struct's fields, so that a struct built by hand is
  # reported as an invalid locale rather than raised on. `nil` stands for an
  # empty list or map, and a subtag given as a string is the atom it names
  # when that atom exists.
  @spec validate_fields(t()) :: {:ok, t()} | {:error, Exception.t()}
  def validate_fields(%__MODULE__{} = language_tag) do
    Enum.reduce_while(field_checks(), {:ok, language_tag}, fn {field, check, _empty},
                                                              {:ok, tag} ->
      case check_field(check, Map.get(tag, field)) do
        :ok -> {:cont, {:ok, tag}}
        {:ok, value} -> {:cont, {:ok, Map.put(tag, field, value)}}
        :error -> {:halt, {:error, invalid_fields_error(language_tag)}}
      end
    end)
  end

  # A field of the wrong shape renders as empty.
  defp sanitize_fields(language_tag) do
    Enum.reduce(field_checks(), language_tag, fn {field, check, empty}, tag ->
      value = Map.get(tag, field)

      case check_field(check, value) do
        :ok -> tag
        {:ok, value} -> Map.put(tag, field, value)
        :error -> Map.put(tag, field, empty)
      end
    end)
  end

  # Each field a struct built by hand could get wrong, the shape it must
  # have and the value it takes when empty: a subtag is an atom or nil,
  # subtags, variants and private use are lists of strings, and extensions
  # are the structs and maps the parser stores.
  defp field_checks do
    [
      {:language, :subtag, nil},
      {:script, :subtag, nil},
      {:territory, :subtag, nil},
      {:language_subtags, :string_list, []},
      {:language_variants, :string_list, []},
      {:private_use, :string_list, []},
      {:locale, {:extension, U}, %{}},
      {:transform, {:extension, T}, %{}},
      {:extensions, :extensions, %{}}
    ]
  end

  defp check_field(:subtag, value) when is_atom(value) do
    :ok
  end

  defp check_field(:subtag, value) when is_binary(value) do
    case Localize.Utils.Helpers.existing_atom(value) do
      nil -> :error
      atom -> {:ok, atom}
    end
  end

  defp check_field(:string_list, nil) do
    {:ok, []}
  end

  defp check_field(:string_list, value) when is_list(value) do
    ok_if(string_list?(value))
  end

  defp check_field({:extension, module}, %module{}) do
    :ok
  end

  defp check_field({:extension, _module}, nil) do
    {:ok, %{}}
  end

  # Until a tag is canonicalized the parser holds an extension as a map of
  # its keys, such as `%{"ca" => "gregory"}`.
  defp check_field({:extension, _module}, value) when is_map(value) and not is_struct(value) do
    ok_if(extension_map?(value))
  end

  defp check_field(:extensions, nil) do
    {:ok, %{}}
  end

  defp check_field(:extensions, value) when is_map(value) and not is_struct(value) do
    ok_if(Enum.all?(value, &extension_entry?/1))
  end

  defp check_field(_check, _value) do
    :error
  end

  defp ok_if(true) do
    :ok
  end

  defp ok_if(false) do
    :error
  end

  defp string_list?([]) do
    true
  end

  defp string_list?([string | rest]) when is_binary(string) do
    string_list?(rest)
  end

  defp string_list?(_other) do
    false
  end

  defp extension_entry?({singleton, extension})
       when is_binary(singleton) and is_struct(extension) do
    true
  end

  # A generic extension, such as "-a-bbb-ccc", is a list of its subtags.
  defp extension_entry?({singleton, subtags}) when is_binary(singleton) and is_list(subtags) do
    string_list?(subtags)
  end

  defp extension_entry?({singleton, extension}) when is_binary(singleton) and is_map(extension) do
    extension_map?(extension)
  end

  defp extension_entry?(_entry) do
    false
  end

  defp extension_map?(extension) do
    Enum.all?(extension, fn
      {key, value} when is_binary(key) -> extension_value?(value)
      _entry -> false
    end)
  end

  defp extension_value?(value) when is_nil(value) or is_binary(value) do
    true
  end

  defp extension_value?(%__MODULE__{}) do
    true
  end

  defp extension_value?(value) when is_list(value) do
    string_list?(value)
  end

  defp extension_value?(_value) do
    false
  end

  # The struct's own inspection renders its fields, so the error describes
  # them as a plain map.
  defp invalid_fields_error(language_tag) do
    Localize.InvalidLocaleError.exception(locale_id: inspect(Map.from_struct(language_tag)))
  end

  @doc """
  Canonicalize a parsed language tag.

  Takes a `%Localize.LanguageTag{}` struct (typically returned
  by `parse/1`) and applies canonical syntax rules:

  * Sorts variants alphabetically.

  * Canonicalizes the `-u-` and `-t-` extension keys.

  * Sorts extensions by their singleton letter.

  * Computes and stores the canonical locale name string.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  ### Returns

  * `{:ok, canonicalized_tag}` with the `canonical_locale_id`
    field populated, or

  * `{:error, reason}` if extension validation fails, or
    `{:error, %Localize.InvalidValueError{}}` if `language_tag` is not a
    `t:Localize.LanguageTag.t/0`.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-US-u-nu-arab-ca-gregory")
      iex> {:ok, canonical} = Localize.LanguageTag.canonicalize(tag)
      iex> canonical.canonical_locale_id
      "en-US-u-ca-gregory-nu-arab"

  """
  @spec canonicalize(t()) :: {:ok, t()} | {:error, term()}
  def canonicalize(%__MODULE__{} = language_tag) do
    with {:ok, language_tag} <- validate_fields(language_tag),
         {:ok, tag} <- canonicalize_extensions(language_tag) do
      tag =
        tag
        |> sort_variants()
        |> compute_canonical_name()

      {:ok, tag}
    end
  end

  def canonicalize(language_tag) do
    {:error, not_a_language_tag(language_tag)}
  end

  @doc """
  Canonicalize a parsed language tag, raising on error.

  Same as `canonicalize/1` but returns the struct directly
  or raises an exception.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  ### Returns

  * The canonicalized tag with the `canonical_locale_id` field
    populated.

  * Raises an exception if extension validation fails.

  ### Examples

      iex> tag = Localize.LanguageTag.parse!("en-US-u-nu-arab-ca-gregory")
      iex> canonical = Localize.LanguageTag.canonicalize!(tag)
      iex> canonical.canonical_locale_id
      "en-US-u-ca-gregory-nu-arab"

  """
  @spec canonicalize!(t()) :: t() | no_return()
  def canonicalize!(language_tag) do
    case canonicalize(language_tag) do
      {:ok, tag} -> tag
      {:error, exception} -> raise exception
    end
  end

  # ── Language matching ──────────────────────────────────────────

  # CLDR's paradigm locales ("en", "en-GB", "es-419", "pt-BR" …) as the
  # language, script and region they maximize to, as a supported
  # candidate is resolved, so a candidate is compared as a tag: a supported
  # "en_GB" or `:"en-GB"` is a paradigm.
  defp paradigm_locales do
    cached(:paradigm_locales, fn ->
      SupplementalData.language_matching()
      |> Map.fetch!(:paradigm_locales)
      |> Enum.flat_map(&paradigm_subtags/1)
      |> MapSet.new()
    end)
  end

  defp paradigm_subtags(locale_id) do
    case resolve_for_matching(locale_id, :supported) do
      {:ok, tag} -> [{tag.language, tag.script, tag.territory}]
      {:error, _exception} -> []
    end
  end

  @doc """
  Returns the default match distance threshold.

  It is the threshold `best_match/3` applies when no distance is
  given, and the one `Localize.validate_locale/1` negotiates by:
  below CLDR's default script distance of 50, as ICU's
  `LocaleMatcher` takes it. Pass it to `best_match/3` to match as
  Localize does, strictly, with no fallback to the first supported
  locale.

  ### Returns

  * The threshold, `49`.

  ### Examples

      iex> Localize.LanguageTag.default_distance()
      49

      iex> Localize.LanguageTag.best_match("zh-TW", ["zh-Hans"], Localize.LanguageTag.default_distance())
      {:error, %Localize.LocaleMatchError{desired: "zh-TW", threshold: 49}}

  """
  @spec default_distance() :: 49
  def default_distance do
    @default_distance
  end

  @doc """
  Find the best matching supported locale for a desired locale.

  Implements the [CLDR Language Matching](https://www.unicode.org/reports/tr35/tr35.html#LanguageMatching)
  algorithm. The desired locale is compared against each supported
  locale and the closest match (lowest distance score) is returned.

  ### Arguments

  * `desired` is a locale identifier atom such as `:"en-AU"`, a
    `%Localize.LanguageTag{}` struct or a BCP 47 locale string.

  * `supported` is a list of locale identifier atoms, as
    `Localize.supported_locales/0` returns, of
    `%Localize.LanguageTag{}` structs or of BCP 47 locale strings.
    The root locale in the list, `:und`, matches only a desired
    root and is never a candidate for another locale.

  * `distance` is the maximum acceptable distance score, an integer.
    Matches with a score above it are rejected. Omitted, or
    `:default`, it is
    #{@default_distance}, below CLDR's default script distance of 50, as
    ICU's `LocaleMatcher` takes it: a supported locale in another
    script or another language is not a match, while the pairs CLDR
    marks as close are (`ja-Latn` and `ja` are 5 apart).

  ### Returns

  * `{:ok, matched_locale, score}` where `matched_locale` is
    the best supported match and `score` is the numeric distance.

  * `{:error, reason}` if no match is found within the threshold.

  ### Fallback behaviour

  When `distance` is omitted, a non-empty supported list always gives
  a result: when no supported locale is within the default threshold,
  the first supported locale that is not the root is returned, with a
  score of #{@no_match_distance}, CLDR's distance between two
  languages, since it is no match. ICU's `LocaleMatcher` returns its
  default locale the same way, the first supported one unless set.
  List the locale to fall back to first.

  When `distance` is given, no fallback occurs. If nothing matches within the threshold, an
  error is returned. This is useful for strict validation (e.g.
  resolving configuration values) where a distant match would be
  surprising.

  ### Examples

      iex> {:ok, match, _score} = Localize.LanguageTag.best_match(:"en-AU", [:en, :"en-GB", :fr])
      iex> match
      :"en-GB"

      iex> # The root locale is never a candidate for another locale
      iex> Localize.LanguageTag.best_match(:en, [:"en-GB", :fi, :und])
      {:ok, :"en-GB", 5}

      iex> # Another script is not a match: the first supported locale is returned
      iex> Localize.LanguageTag.best_match("ru-Latn", [:en, :ru])
      {:ok, :en, 80}

      iex> # Strict matching: threshold 0 rejects non-exact matches
      iex> {:error, _} = Localize.LanguageTag.best_match("xyzzy", [:en, :fr], 0)

  """
  @spec best_match(
          t() | String.t() | atom(),
          [t() | String.t() | atom()],
          non_neg_integer() | :default
        ) ::
          {:ok, t() | String.t() | atom(), non_neg_integer()}
          | {:error, String.t() | Exception.t()}
  def best_match(desired, supported, distance \\ :default)

  def best_match(_desired, supported, distance)
      when is_list(supported) and distance != :default and
             not (is_integer(distance) and distance >= 0) do
    {:error, Localize.Utils.Helpers.invalid_value(distance, "a non-negative integer distance")}
  end

  def best_match(%__MODULE__{} = desired, supported, distance) when is_list(supported) do
    with {:ok, desired} <- validate_fields(desired) do
      best_match(desired_name(desired), supported, distance)
    end
  end

  # `nil` is not a locale, and falls to the error clause below rather than
  # being read as the language subtag `nil`.
  def best_match(desired, supported, distance)
      when is_atom(desired) and not is_nil(desired) and is_list(supported) do
    best_match(Atom.to_string(desired), supported, distance)
  end

  def best_match(desired, supported, distance) when is_binary(desired) and is_list(supported) do
    # The root locale as desired only ever exact-matches the root in
    # supported; with the default distance it otherwise falls back like
    # any other locale.
    if root?(desired) do
      best_match_root(supported, distance)
    else
      with {:ok, desired_tag} <- resolve_for_matching(desired, :desired) do
        desired_tag
        |> compute_match_candidates(supported, match_threshold(distance))
        |> select_best_match(desired, supported, distance)
      end
    end
  end

  def best_match(desired, supported, _distance) when is_list(supported) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: desired)}
  end

  def best_match(_desired, supported, _distance) do
    {:error, Localize.Utils.Helpers.invalid_value(supported, "a list of locales")}
  end

  # Build the list of {locale, tag, score, index, is_paradigm,
  # is_territory_language} tuples for every supported locale within the
  # distance threshold, sorted by `match_comparator/2`. The root locale
  # in supported is skipped in whichever form it is given (it only
  # exact-matches a desired root, handled above). Scored as a candidate
  # it maximizes to `en-Latn-US`, an exact match for `en` and `en-US`
  # that takes them from every other English locale listed (#71).
  defp compute_match_candidates(desired_tag, supported, distance) do
    territory_language = territory_language(desired_tag)

    indexed =
      supported
      |> Enum.with_index()
      |> Enum.reject(fn {locale, _index} -> root?(locale) end)

    default_index =
      case indexed do
        [{_locale, index} | _rest] -> index
        [] -> nil
      end

    indexed
    |> Enum.flat_map(&score_candidate(&1, desired_tag, territory_language, distance))
    |> Enum.sort_by(&icu_order(&1, default_index))
    |> Enum.reduce(nil, &better_candidate/2)
    |> List.wrap()
  end

  # ICU's `LocaleMatcher` compares the supported locales in this order: its
  # default locale, the first supported one, then CLDR's paradigm locales,
  # then the rest, each in the order given. A later locale replaces the
  # best so far only when it is nearer, or as near and more likely.
  defp icu_order({_locale, _tag, _score, index, _paradigm, _territory}, index) do
    {0, index}
  end

  defp icu_order({_locale, _tag, _score, index, true, _territory}, _default_index) do
    {1, index}
  end

  defp icu_order({_locale, _tag, _score, index, _paradigm, _territory}, _default_index) do
    {2, index}
  end

  defp better_candidate(candidate, nil) do
    candidate
  end

  # Among locales as near, ICU takes the more likely of the same language
  # (`en` over `en-GB` for `en-001`). Localize then prefers the desired
  # territory's own language, which only distances beyond the default
  # reach, since another language is 80 away.
  defp better_candidate(
         {_l, candidate_tag, candidate_score, _i, _p, candidate_territory} = candidate,
         {_lb, best_tag, best_score, _ib, _pb, best_territory} = best
       ) do
    cond do
      candidate_score != best_score -> nearer(candidate, best)
      more_likely?(candidate_tag, best_tag) -> candidate
      candidate_territory and not best_territory -> candidate
      true -> best
    end
  end

  defp nearer(
         {_l, _t, candidate_score, _i, _p, _te} = candidate,
         {_lb, _tb, best_score, _ib, _pb, _teb}
       )
       when candidate_score < best_score do
    candidate
  end

  defp nearer(_candidate, best) do
    best
  end

  # ICU's `LikelySubtags::compareLikely/3`: of two locales of one language,
  # the one with the language's likely script where the scripts differ, or
  # its likely region where only the regions differ.
  defp more_likely?(
         %__MODULE__{language: language} = tag,
         %__MODULE__{language: language} = other
       ) do
    cond do
      tag.script != other.script -> tag.script == likely_script_of(language)
      tag.territory != other.territory -> tag.territory == likely_region_of(language, tag.script)
      true -> false
    end
  end

  defp more_likely?(%__MODULE__{}, %__MODULE__{}) do
    false
  end

  defp likely_script_of(language) do
    Localize.Locale.Inheritance.likely_script(language, nil)
  end

  defp likely_region_of(language, script) do
    likely_subtags = SupplementalData.likely_subtags()
    language = Atom.to_string(language)

    [{language, script_name(script), nil}, {language, nil, nil}]
    |> Enum.find_value(&likely_territory(likely_subtags, &1))
  end

  defp script_name(nil) do
    nil
  end

  defp script_name(script) do
    Atom.to_string(script)
  end

  defp likely_territory(likely_subtags, key) do
    case Map.fetch(likely_subtags, key) do
      {:ok, %{territory: territory}} -> territory
      :error -> nil
    end
  end

  # Score one supported locale. Returns a one-element list when the
  # distance is within the threshold (so the caller's `flat_map`
  # builds the candidate set), or an empty list otherwise.
  defp score_candidate({supported_locale, index}, desired_tag, territory_language, distance) do
    case supported_tag(supported_locale) do
      {:ok, supported_tag} ->
        score = compute_match_distance(desired_tag, supported_tag)

        if score <= distance do
          [
            {supported_locale, supported_tag, score, index, paradigm_locale?(supported_tag),
             supported_tag.language == territory_language}
          ]
        else
          []
        end

      {:error, _} ->
        []
    end
  end

  # The predominant language of the desired locale's territory, taken
  # from CLDR likely subtags (`und-LT` -> `lt`). The distance trie
  # scores every candidate that shares the desired script and territory
  # identically — `sgs` (Samogitian, spoken in Lithuania) is exactly 80
  # from `lt`, `lt-LT` and `en-LT` alike — so without a further signal
  # the winner is whichever the caller happened to list first. Preferring
  # the territory's own language picks `lt` over `en-LT`, which is both
  # the better match and stable regardless of list order.
  defp territory_language(%__MODULE__{territory: nil}) do
    nil
  end

  # Read from the likely-subtags table as `und-LT` would be, without making
  # a tag for it.
  defp territory_language(%__MODULE__{territory: territory}) do
    case lookup_likely_subtags("und", nil, Atom.to_string(territory)) do
      {:ok, %{language: language}} -> to_atom(language)
      :error -> nil
    end
  end

  defp match_threshold(:default) do
    @default_distance
  end

  defp match_threshold(distance) do
    distance
  end

  # Pick the best candidate (head of the sorted list). When no candidate
  # is within range, a threshold the caller gave is strict and returns an
  # error; the default falls back to the first supported locale that is
  # not the root, as ICU's `LocaleMatcher` falls back to its default.
  defp select_best_match([{locale, _tag, score, _idx, _par, _terr} | _], _desired, _supported, _d) do
    {:ok, locale, score}
  end

  defp select_best_match([], desired, supported, :default) do
    default = first_non_root(supported)

    if is_nil(default) do
      {:error,
       Localize.LocaleMatchError.exception(desired: desired, threshold: @default_distance)}
    else
      {:ok, default, @no_match_distance}
    end
  end

  defp select_best_match([], desired, _supported, distance) do
    {:error, Localize.LocaleMatchError.exception(desired: desired, threshold: distance)}
  end

  # A desired root matches the root in supported, returned as the caller
  # listed it. Otherwise, with the default distance, it falls back to the
  # first supported locale that is not the root, as any locale does; a
  # distance the caller gives is strict for the root too.
  defp best_match_root(supported, distance) do
    root = Enum.find(supported, &root?/1)
    default = first_non_root(supported)

    cond do
      not is_nil(root) ->
        {:ok, root, 0}

      distance == :default and not is_nil(default) ->
        {:ok, default, @no_match_distance}

      true ->
        {:error,
         Localize.LocaleMatchError.exception(desired: "und", threshold: match_threshold(distance))}
    end
  end

  # A desired tag is matched by its subtags, but a validated tag carries its
  # likely subtags, and the root's are `en-Latn-US`: a validated root is
  # matched as the root it was requested as, extensions and all.
  defp desired_name(%__MODULE__{canonical_locale_id: canonical} = desired)
       when is_binary(canonical) do
    if root?(canonical) do
      canonical
    else
      build_canonical_name(desired)
    end
  end

  defp desired_name(desired) do
    build_canonical_name(desired)
  end

  defp first_non_root(supported) do
    Enum.find(supported, fn locale -> not root?(locale) end)
  end

  # The root locale in each form a caller can name it: the canonical
  # locale identifier `:und`, CLDR's `:root`, either as text, a validated
  # tag whose locale identifier is `:und` (its subtags are the likely
  # ones, `en-Latn-US`), or a parsed tag with no subtag but the language.
  # Testing one form only lets the others through to be matched as
  # `en-Latn-US`, which is how `:und` in the supported locales took `en`
  # from `en-GB` (#71).
  # A text or an atom other than a CLDR locale id is parsed, and the parser
  # reads "root", "ROOT" and "und-u-nu-latn" as the language `und` alone:
  # extensions choose preferences, not the locale. A CLDR locale id is the
  # root only as `:und`.
  defp root?(%__MODULE__{matched_locale_id: :und}) do
    true
  end

  defp root?(%__MODULE__{resolved_locale_id: :und, matched_locale_id: nil}) do
    true
  end

  defp root?(%__MODULE__{language: :und, script: nil, territory: nil, language_variants: []}) do
    true
  end

  defp root?(%__MODULE__{}) do
    false
  end

  defp root?(locale) when is_atom(locale) and not is_nil(locale) do
    if Map.has_key?(supported_tag_index(), locale) do
      locale == :und
    else
      written_root?(Atom.to_string(locale))
    end
  end

  defp root?(locale) when is_binary(locale) do
    written_root?(locale)
  end

  defp root?(_locale) do
    false
  end

  defp written_root?(locale_id) do
    case parse(locale_id) do
      {:ok, parsed} -> root?(parsed)
      {:error, _reason} -> false
    end
  end

  @doc """
  Returns whether a locale is the root locale, `und`.

  A validated tag's subtag fields are maximized, so the root validates to
  a tag whose language is `:en`, script `:Latn` and territory `:US`: its
  fields cannot tell it from English. Ask this function instead of
  comparing a field or an id with `:und`.

  The root is recognised however it is written: `:und`, `"und"`,
  `"UND"`, BCP 47's legacy `"root"`, and with extensions, such as
  `"und-u-nu-latn"`, since extensions choose preferences, not the locale.
  `"und-US"` and `"und-Latn"` are not the root: there `und` asks for the
  likely language. A tag made by `Localize.validate_locale/1` or
  `Localize.LanguageTag.new/1` is the root when its data is the root's.
  `new/1` resolves against CLDR, so a valid language CLDR has no data
  for, such as `tlh`, is the root; `validate_locale/1` matches it to a
  configured locale, which is the root only when `:und` is the closest.

  ### Arguments

  * `locale` is a locale identifier string or atom, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `true` if `locale` is the root locale.

  * `false` otherwise, including for anything that is not a locale.

  ### Examples

      iex> Localize.LanguageTag.root_locale?(:und)
      true

      iex> Localize.LanguageTag.root_locale?("root-u-ca-buddhist")
      true

      iex> Localize.LanguageTag.root_locale?("und-US")
      false

      iex> {:ok, tag} = Localize.validate_locale("und")
      iex> {tag.language, Localize.LanguageTag.root_locale?(tag)}
      {:en, true}

      iex> {:ok, tag} = Localize.LanguageTag.new("tlh")
      iex> Localize.LanguageTag.root_locale?(tag)
      true

      iex> {:ok, tag} = Localize.validate_locale("en")
      iex> Localize.LanguageTag.root_locale?(tag)
      false

  """
  @doc since: "1.12.0"
  @spec root_locale?(term()) :: boolean()
  def root_locale?(locale) do
    root?(locale)
  end

  @doc """
  Compute the match distance between two locale tags.

  ### Arguments

  * `desired` is a `%Localize.LanguageTag{}` struct or locale string.

  * `supported` is a `%Localize.LanguageTag{}` struct or locale string.

  ### Returns

  * A non-negative integer distance score. `0` is a perfect match.
    Scores below `10` indicate a good fit. Scores above `50`
    indicate a poor fit.

  ### Examples

      iex> Localize.LanguageTag.match_distance("en", "en")
      0

      iex> Localize.LanguageTag.match_distance("en-AU", "en-GB")
      3

  """
  @spec match_distance(t() | String.t(), t() | String.t()) ::
          number() | {:error, String.t()}
  def match_distance(desired, supported) do
    with {:ok, desired_tag} <- resolve_for_matching(desired, :desired),
         {:ok, supported_tag} <- resolve_for_matching(supported, :supported) do
      compute_match_distance(desired_tag, supported_tag)
    end
  end

  # Resolve a locale to a LanguageTag for matching purposes.
  # For "und*" locales used as desired, skip likely subtags to avoid
  # transforming "und" → "en-Latn-US".
  defp resolve_for_matching(%__MODULE__{} = tag, _role) do
    {:ok, ensure_maximized(tag)}
  end

  defp resolve_for_matching(locale, :desired) when is_binary(locale) do
    # The bare root is not maximized (it would become en-Latn-US), but
    # "und-TW" and "und-Cyrl" are, since there `und` means "fill in from
    # likely subtags".
    with {:ok, parsed} <- parse(locale),
         {:ok, canonical} <- canonicalize(parsed) do
      maximized_unless_root(canonical)
    end
  end

  defp resolve_for_matching(locale, :supported) when is_binary(locale) do
    with {:ok, parsed} <- parse(locale),
         {:ok, canonical} <- canonicalize(parsed) do
      add_likely_subtags(canonical)
    end
  end

  defp resolve_for_matching(locale, role) when is_atom(locale) and not is_nil(locale) do
    resolve_for_matching(Atom.to_string(locale), role)
  end

  defp resolve_for_matching(locale, _role) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: locale)}
  end

  defp maximized_unless_root(canonical) do
    if root?(canonical) do
      {:ok, canonical}
    else
      add_likely_subtags(canonical)
    end
  end

  # The maximized tag of a supported locale. Every CLDR locale id is resolved
  # once, when first needed, and kept: `best_match/3` against all of them would
  # otherwise parse, canonicalize and maximize the same 657 ids on every call,
  # which is nearly all of its cost. A locale that is not a CLDR locale id, such
  # as a string a caller supplies, is resolved as before.
  defp supported_tag(locale) when is_atom(locale) do
    case Map.fetch(supported_tag_index(), locale) do
      {:ok, tag} -> {:ok, tag}
      :error -> resolve_for_matching(locale, :supported)
    end
  end

  defp supported_tag(locale) do
    resolve_for_matching(locale, :supported)
  end

  defp supported_tag_index do
    cached(:supported_tag_index, fn ->
      SupplementalData.all_locale_ids()
      |> Enum.flat_map(&resolved_supported_tag/1)
      |> Map.new()
    end)
  end

  defp resolved_supported_tag(locale) do
    case resolve_for_matching(locale, :supported) do
      {:ok, tag} -> [{locale, tag}]
      {:error, _exception} -> []
    end
  end

  @dialyzer {:nowarn_function, ensure_maximized: 1}
  defp ensure_maximized(%__MODULE__{script: nil} = tag) do
    case add_likely_subtags(tag) do
      {:ok, maximized} -> maximized
      _ -> tag
    end
  end

  defp ensure_maximized(%__MODULE__{territory: nil} = tag) do
    case add_likely_subtags(tag) do
      {:ok, maximized} -> maximized
      _ -> tag
    end
  end

  defp ensure_maximized(tag) do
    tag
  end

  # Compute match distance using the trie-based lookup.
  defp compute_match_distance(desired, supported) do
    Localize.Locale.DistanceTrie.lookup(
      Atom.to_string(desired.language),
      desired.script,
      desired.territory,
      Atom.to_string(supported.language),
      supported.script,
      supported.territory
    )
  end

  # CLDR's paradigm locales, however the supported locale is given: an
  # atom such as `:"en-GB"`, the usual form, as well as a string.
  defp paradigm_locale?(%__MODULE__{language: language, script: script, territory: territory}) do
    MapSet.member?(paradigm_locales(), {language, script, territory})
  end

  # ── Likely subtags ──────────────────────────────────────────────

  @doc """
  Add likely subtags to a language tag.

  Implements the *Add Likely Subtags* algorithm from
  [Unicode TR35](https://www.unicode.org/reports/tr35/tr35.html#Likely_Subtags).
  This fills in missing script and region subtags with the most
  likely values from the CLDR likely subtags data.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  ### Returns

  * `{:ok, maximized_tag}` with all subtags filled in and
    `canonical_locale_id` updated, or

  * `{:error, reason}` if no likely subtags data is found, or
    `{:error, %Localize.InvalidValueError{}}` if `language_tag` is not a
    `t:Localize.LanguageTag.t/0`.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en")
      iex> {:ok, max} = Localize.LanguageTag.add_likely_subtags(tag)
      iex> max.canonical_locale_id
      "en-Latn-US"

      iex> {:ok, tag} = Localize.LanguageTag.parse("zh-TW")
      iex> {:ok, max} = Localize.LanguageTag.add_likely_subtags(tag)
      iex> max.canonical_locale_id
      "zh-Hant-TW"

  """
  @spec add_likely_subtags(t()) :: {:ok, t()} | {:error, Exception.t()}
  def add_likely_subtags(%__MODULE__{} = language_tag) do
    with {:ok, language_tag} <- validate_fields(language_tag) do
      maximize(language_tag)
    end
  end

  def add_likely_subtags(language_tag) do
    {:error, not_a_language_tag(language_tag)}
  end

  defp maximize(language_tag) do
    subtags = {language_tag.language, language_tag.script, language_tag.territory}

    case maximized_subtags(subtags) do
      {:ok, {language, script, territory}} ->
        maximized = %{language_tag | language: language, script: script, territory: territory}
        {:ok, compute_canonical_name(maximized)}

      # A valid language with no likely-subtags mapping (e.g. the
      # private-use range `qaa`..`qtz`). Maximization adds nothing; the
      # tag passes through unchanged rather than inheriting the `und`
      # mapping's script and region.
      :no_data ->
        {:ok, compute_canonical_name(language_tag)}

      :error ->
        locale_name = build_canonical_name(language_tag)
        {:error, Localize.LikelySubtagsError.exception(locale: locale_name)}
    end
  end

  @doc false
  # TR35's Add Likely Subtags on a language, script and territory: the
  # subtags given are kept and the missing ones filled in from CLDR's
  # likely subtags. `:no_data` for a language CLDR has no likely subtags
  # for, which keeps what it has, and `:error` for `und` with none. The
  # one implementation: `add_likely_subtags/1` and the locale inheritance
  # walk both use it.
  @spec maximized_subtags({atom() | nil, atom() | nil, atom() | nil}) ::
          {:ok, {atom(), atom() | nil, atom() | nil}} | :no_data | :error
  def maximized_subtags({language, script, territory}) do
    language = language || :und
    script = strip_sentinel(script, :Zzzz)
    territory = strip_sentinel(territory, :ZZ)

    if language != :und and not is_nil(script) and not is_nil(territory) do
      {:ok, {language, script, territory}}
    else
      likely_subtags_for(language, script, territory)
    end
  end

  defp likely_subtags_for(language, script, territory) do
    case lookup_likely_subtags(
           Atom.to_string(language),
           subtag_text(script),
           subtag_text(territory)
         ) do
      {:ok, matched} ->
        {:ok,
         {likely_language(language, matched.language), script || to_atom(matched.script),
          territory || to_atom(matched.territory)}}

      :error when language != :und ->
        :no_data

      :error ->
        :error
    end
  end

  defp likely_language(:und, matched_language) do
    to_atom(matched_language)
  end

  defp likely_language(language, _matched_language) do
    language
  end

  # The likely-subtags data is keyed by subtag text.
  defp subtag_text(nil) do
    nil
  end

  defp subtag_text(subtag) do
    Atom.to_string(subtag)
  end

  @doc false
  # TR35's Remove Likely Subtags on a language, script and territory: of
  # the language alone, then the language with its script or with its
  # territory in the order `favor` gives, the first that adds back to the
  # same maximized subtags, else the maximized subtags themselves.
  @spec minimized_subtags({atom() | nil, atom() | nil, atom() | nil}, :script | :region) ::
          {:ok, {atom(), atom() | nil, atom() | nil}} | :no_data | :error
  def minimized_subtags(subtags, favor) do
    with {:ok, {language, script, territory} = maximized} <- maximized_subtags(subtags) do
      trials = [{language, nil, nil} | favored_trials(language, script, territory, favor)]
      {:ok, Enum.find(trials, maximized, &(maximized_subtags(&1) == {:ok, maximized}))}
    end
  end

  defp favored_trials(language, script, territory, :script) do
    [{language, script, nil}, {language, nil, territory}]
  end

  defp favored_trials(language, script, territory, :region) do
    [{language, nil, territory}, {language, script, nil}]
  end

  @doc """
  Add likely subtags to a language tag, raising on error.

  Same as `add_likely_subtags/1` but returns the struct directly
  or raises an exception.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  ### Returns

  * The maximized tag with all subtags filled in and
    `canonical_locale_id` updated.

  * Raises an exception if no likely subtags data is found.

  ### Examples

      iex> tag = Localize.LanguageTag.parse!("en")
      iex> maximized = Localize.LanguageTag.add_likely_subtags!(tag)
      iex> maximized.canonical_locale_id
      "en-Latn-US"

  """
  @spec add_likely_subtags!(t()) :: t() | no_return()
  @dialyzer {:nowarn_function, add_likely_subtags!: 1}
  def add_likely_subtags!(language_tag) do
    case add_likely_subtags(language_tag) do
      {:ok, tag} -> tag
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Remove likely subtags from a language tag.

  Implements the *Remove Likely Subtags* algorithm from
  [Unicode TR35](https://www.unicode.org/reports/tr35/tr35.html#Likely_Subtags),
  supporting both the "favor script" (default) and "favor region"
  variants.

  This removes script and/or region subtags that can be inferred
  from the remaining subtags using the likely subtags data, producing
  the shortest unambiguous locale identifier.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:favor` selects which subtag survives when either the script
    or the region alone is enough to identify the locale: `:script`
    (the default) keeps the script, `:region` keeps the region.

  ### Returns

  * `{:ok, minimized_tag}` with redundant subtags removed and
    `canonical_locale_id` updated, or

  * `{:error, reason}` if maximization fails or `:favor` is invalid,
    or `{:error, %Localize.InvalidValueError{}}` if `language_tag` is
    not a `t:Localize.LanguageTag.t/0`.

  ### Examples

      iex> {:ok, tag} = Localize.LanguageTag.parse("en-Latn-US")
      iex> {:ok, min} = Localize.LanguageTag.remove_likely_subtags(tag)
      iex> min.canonical_locale_id
      "en"

      iex> {:ok, tag} = Localize.LanguageTag.parse("zh-Hant-TW")
      iex> {:ok, min} = Localize.LanguageTag.remove_likely_subtags(tag)
      iex> min.canonical_locale_id
      "zh-Hant"

      iex> {:ok, tag} = Localize.LanguageTag.parse("zh-Hant-TW")
      iex> {:ok, min} = Localize.LanguageTag.remove_likely_subtags(tag, favor: :region)
      iex> min.canonical_locale_id
      "zh-TW"

  """
  @spec remove_likely_subtags(t(), Keyword.t()) :: {:ok, t()} | {:error, Exception.t()}
  def remove_likely_subtags(language_tag, options \\ [])

  def remove_likely_subtags(%__MODULE__{} = language_tag, options)
      when is_keyword_list(options) do
    with {:ok, favor} <- validate_favor(Keyword.get(options, :favor, :script)),
         {:ok, maximized} <- add_likely_subtags(language_tag) do
      {:ok, %{maximized | canonical_locale_id: minimized_name(maximized, favor)}}
    end
  end

  def remove_likely_subtags(_language_tag, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def remove_likely_subtags(language_tag, _options) do
    {:error, not_a_language_tag(language_tag)}
  end

  # These functions take a tag already parsed or validated. Anything else,
  # a locale string included, is the wrong argument rather than an
  # invalid locale: validate it with `Localize.validate_locale/1` first.
  defp not_a_language_tag(value) do
    Localize.Utils.Helpers.invalid_value(value, "a %Localize.LanguageTag{}")
  end

  # The favor variant decides which subtag survives when either the
  # script or the territory alone round-trips through maximization:
  # :script tries dropping the territory first (keeping the script),
  # :region tries dropping the script first (keeping the territory).
  defp minimized_name(maximized, favor) do
    subtags = {maximized.language, maximized.script, maximized.territory}

    case minimized_subtags(subtags, favor) do
      {:ok, {language, script, territory}} ->
        build_canonical_name(%{
          maximized
          | language: language,
            script: script,
            territory: territory
        })

      _no_likely_subtags ->
        build_canonical_name(maximized)
    end
  end

  defp validate_favor(favor) when favor in [:script, :region] do
    {:ok, favor}
  end

  defp validate_favor(favor) do
    {:error,
     Localize.InvalidValueError.exception(
       value: favor,
       expected: :favor,
       allowed_values: [:script, :region]
     )}
  end

  @doc """
  Remove likely subtags from a language tag, raising on error.

  Same as `remove_likely_subtags/2` but returns the struct directly
  or raises an exception.

  ### Arguments

  * `language_tag` is a `%Localize.LanguageTag{}` struct.

  * `options` is a keyword list of options.

  ### Options

  * `:favor` selects which subtag survives when either the script
    or the region alone is enough to identify the locale: `:script`
    (the default) keeps the script, `:region` keeps the region.

  ### Returns

  * The minimized tag with redundant subtags removed and
    `canonical_locale_id` updated.

  * Raises an exception if maximization fails or `:favor` is
    invalid.

  ### Examples

      iex> tag = Localize.LanguageTag.parse!("zh-Hant-TW")
      iex> minimized = Localize.LanguageTag.remove_likely_subtags!(tag)
      iex> minimized.canonical_locale_id
      "zh-Hant"

  """
  @spec remove_likely_subtags!(t(), Keyword.t()) :: t() | no_return()
  @dialyzer {:nowarn_function, remove_likely_subtags!: 2}
  def remove_likely_subtags!(language_tag, options \\ []) do
    case remove_likely_subtags(language_tag, options) do
      {:ok, tag} -> tag
      {:error, exception} -> raise exception
    end
  end

  # Lookup likely subtags in the CLDR data, keyed by the
  # `{language, script, region}` tuple of CLDR's `language[-Script][-REGION]`
  # keys, so a candidate is the parts as the parser holds them and no
  # identifier is built from them. Tries, in order: all three parts,
  # language and script, language and region, language alone.
  defp lookup_likely_subtags(language, script, region) do
    # Per TR35 (Likely Subtags, Lookup) the candidate list for a
    # non-und language is language-based only. Falling back to the
    # `und` entries for an unmatched language would fabricate
    # subtags — CLDR's test data marks e.g. `qaa-Cyrl` as FAIL, not
    # `qaa-Cyrl-RU` via und-Cyrl. The und-based candidates apply
    # only when the source language itself is `und`.
    candidates = [
      {language, script, region},
      {language, script, nil},
      {language, nil, region},
      {language, nil, nil}
    ]

    likely_subtags = SupplementalData.likely_subtags()

    Enum.find_value(candidates, :error, fn key ->
      case Map.get(likely_subtags, key) do
        nil -> nil
        match -> {:ok, match}
      end
    end)
  end

  # Strip sentinel values (Zzzz, ZZ) to nil.
  defp strip_sentinel(nil, _sentinel) do
    nil
  end

  defp strip_sentinel(value, sentinel) when value == sentinel do
    nil
  end

  defp strip_sentinel(value, _sentinel) do
    value
  end

  # Convert to atom, handling nil, atoms, and strings.
  defp to_atom(nil) do
    nil
  end

  defp to_atom(value) when is_atom(value) do
    value
  end

  defp to_atom(value) when is_binary(value) do
    String.to_atom(value)
  end

  # ── Alias resolution ──────────────────────────────────────────────

  defp language_aliases do
    cached(:language_aliases, fn -> SupplementalData.aliases()[:language] end)
  end

  defp region_aliases do
    cached(:region_aliases, fn -> SupplementalData.aliases()[:region] end)
  end

  defp script_aliases do
    cached(:script_aliases, fn -> SupplementalData.aliases()[:script] end)
  end

  defp variant_aliases do
    cached(:variant_aliases, fn -> SupplementalData.aliases()[:variant] end)
  end

  # Resolve aliased subtags to their canonical replacements on the
  # bare parser-output map (strings, before atomisation). This must
  # run before `validate_subtags/1` so deprecated aliases like "dut"
  # → "nl" get rewritten before the validity gate, which only knows
  # about current CLDR-registered codes.
  #
  # The order follows TR35 Locale ID Canonicalization, after the
  # conversion of the legacy `POSIX` variant that TR35 asks for first:
  # 0. Resolve grandfathered tags to their modern replacements
  # 1. Resolve territory aliases (numeric codes, deprecated codes)
  # 2. Resolve simple language aliases (3-letter codes, deprecated codes)
  # 3. Resolve compound language+territory aliases (e.g., "sgn-US" → "ase")
  # 4. Resolve compound language+variant aliases iteratively (e.g., "zh-hakka" → "hak")
  #    Also tries "und-variant" as fallback.
  # 5. Resolve script aliases
  # 6. Resolve variant aliases
  defp resolve_aliases(%{} = map) do
    map
    |> resolve_posix_variant()
    |> resolve_root_alias()
    |> resolve_grandfathered_tag()
    |> resolve_territory_alias()
    |> resolve_simple_language_alias()
    |> resolve_language_territory_alias()
    |> resolve_language_variant_aliases()
    |> resolve_script_alias()
    |> resolve_variant_aliases()
  end

  # Step 0: Grandfathered tags. The grammar surfaces a grandfathered
  # tag as `grandfathered: [irregular: tag]` (or `regular:`) with no
  # other subtag fields, so the replacement subtags are installed
  # wholesale. Every grandfathered tag has a replacement in the CLDR
  # languageAlias data - including the four with no BCP 47 preferred
  # value, which CLDR maps anyway (cel-gaulish → xtg, i-default → en,
  # i-enochian → und, i-mingo → see). Should a future data release
  # ever drop an entry, the tag degrades to the root language "und"
  # rather than producing an empty tag.
  defp resolve_grandfathered_tag(%{grandfathered: [{_class, tag}]} = map) do
    map = Map.delete(map, :grandfathered)

    case Map.get(grandfathered_aliases(), tag) do
      %{language: language} = replacement ->
        %{
          map
          | language: language,
            script: replacement.script,
            territory: replacement.territory,
            language_variants: replacement.language_variants
        }

      nil ->
        %{map | language: "und"}
    end
  end

  defp resolve_grandfathered_tag(map) do
    map
  end

  @doc false
  # The grandfathered tags, for the data pipeline, which keeps their aliases
  # apart from the aliases it keys by their parts.
  def grandfathered_tags do
    @grandfathered_tags
  end

  # Maps each downcased grandfathered tag to its CLDR languageAlias
  # replacement (a map of language/script/territory/language_variants). The
  # data keys them by their whole identifier, which the grammar matches whole.
  defp grandfathered_aliases do
    cached(:grandfathered_aliases, fn ->
      Map.new(SupplementalData.aliases()[:grandfathered], fn {tag, replacement} ->
        {String.downcase(tag), replacement}
      end)
    end)
  end

  # Step 2: Simple language alias (e.g., "aar" → "aa", "iw" → "he"). The
  # aliases are keyed by the `{language, extlangs, script, territory,
  # variants}` tuple of their parts, so each step asks with the parts it has
  # and builds no identifier from them.
  defp resolve_simple_language_alias(%{language: nil} = map) do
    map
  end

  defp resolve_simple_language_alias(%{language: language} = map) when is_binary(language) do
    case Map.get(language_aliases(), {language, [], nil, nil, []}) do
      nil -> map
      replacement -> apply_language_replacement(map, replacement)
    end
  end

  defp resolve_simple_language_alias(map) do
    map
  end

  # TR35 §3.1 makes `root` a synonym for `und`, but CLDR's `languageAlias`
  # data does not carry it, so nothing downstream recognises the subtag and
  # `validate_subtags/1` rejects it as an unknown language. Resolving it here
  # keeps every entry point agreeing on what `root` means: it had become
  # possible for `matched_locale_id_from("root")` to answer `:und` while
  # `validate_locale("root")` returned an error for the same string.
  defp resolve_root_alias(%{language: "root"} = map) do
    %{map | language: "und"}
  end

  defp resolve_root_alias(map) do
    map
  end

  # TR35 Legacy Variants: the variant `POSIX` (`en_US_POSIX`) is converted
  # to the Unicode locale extension `-u-va-posix` before canonicalization,
  # so `en-US-POSIX-u-kn-true` is `en-US-u-kn-va-posix`. The other legacy
  # variants are CLDR alias data; this one is not. The parser has already
  # lower-cased the variant.
  defp resolve_posix_variant(%{language_variants: variants, locale: keywords} = map)
       when is_map(keywords) do
    if "posix" in variants do
      remaining = List.delete(variants, "posix")
      %{map | language_variants: remaining, locale: Map.put_new(keywords, "va", "posix")}
    else
      map
    end
  end

  defp resolve_posix_variant(map) do
    map
  end

  # Step 3: Compound language+territory alias (e.g., "sgn-US" → "ase")
  defp resolve_language_territory_alias(%{territory: nil} = map) do
    map
  end

  defp resolve_language_territory_alias(%{language: language, territory: territory} = map)
       when is_binary(language) and is_binary(territory) do
    case Map.get(language_aliases(), {language, [], nil, territory, []}) do
      nil ->
        map

      replacement ->
        # Territory was consumed by the compound match — clear it unless
        # the replacement carries its own territory.
        map = %{map | territory: nil}
        apply_language_replacement(map, replacement)
    end
  end

  defp resolve_language_territory_alias(map) do
    map
  end

  # Step 4: Compound language+variant aliases, applied iteratively.
  # Tries multi-variant compound keys (e.g., "und-hepburn-heploc"),
  # then single-variant keys ("lang-variant"), then "und-variant" as fallback.
  # When matched, the consumed variants are removed from the map.
  # Repeat until stable (no more matches).
  defp resolve_language_variant_aliases(%{language_variants: []} = map) do
    map
  end

  defp resolve_language_variant_aliases(%{language: language} = map) when is_binary(language) do
    # First try multi-variant compound keys (pairs of variants)
    case try_multi_variant_alias(map, language) do
      {:ok, new_map} ->
        resolve_language_variant_aliases(new_map)

      :none ->
        {new_map, changed?} =
          Enum.reduce(map.language_variants, {map, false}, &try_single_variant_alias/2)

        if changed? do
          resolve_language_variant_aliases(new_map)
        else
          new_map
        end
    end
  end

  defp resolve_language_variant_aliases(map) do
    map
  end

  # Try `lang-variant` then fall back to `und-variant`. On a hit, drop the
  # consumed variant from the map and apply the replacement.
  defp try_single_variant_alias(variant, {acc_map, changed?}) do
    replacement =
      Map.get(language_aliases(), {acc_map.language, [], nil, nil, [variant]}) ||
        Map.get(language_aliases(), {"und", [], nil, nil, [variant]})

    case replacement do
      nil ->
        {acc_map, changed?}

      replacement ->
        remaining = Enum.reject(acc_map.language_variants, &(&1 == variant))
        acc_map = %{acc_map | language_variants: remaining}
        {apply_language_replacement(acc_map, replacement), true}
    end
  end

  # Try compound keys with two variants: "lang-v1-v2"
  defp try_multi_variant_alias(%{language_variants: variants} = map, lang_str) do
    pairs =
      for v1 <- variants, v2 <- variants, v1 < v2 do
        {v1, v2}
      end

    Enum.find_value(pairs, :none, fn {v1, v2} ->
      result =
        Map.get(language_aliases(), {lang_str, [], nil, nil, [v1, v2]}) ||
          Map.get(language_aliases(), {"und", [], nil, nil, [v1, v2]})

      if result do
        remaining = Enum.reject(variants, &(&1 in [v1, v2]))
        new_map = %{map | language_variants: remaining}
        {:ok, apply_language_replacement(new_map, result)}
      end
    end)
  end

  # Apply a language alias replacement to the map, filling in missing
  # subtags. Replacement values are strings (from supplemental data).
  defp apply_language_replacement(%{} = map, %{} = replacement) do
    replacement_lang = replacement.language
    replacement_script = replacement[:script]
    replacement_territory = replacement[:territory]
    replacement_variants = replacement[:language_variants] || []

    # Replace language (unless replacement is "und", meaning keep original)
    # The canonicaliser compares CLDR alias data, whose replacement language is text.
    # credo:disable-for-lines:2 Localize.Credo.LocaleAsText
    map =
      if replacement_lang != nil and replacement_lang != "und" do
        %{map | language: replacement_lang}
      else
        map
      end

    # Fill in script if not already present
    map =
      if Map.get(map, :script) == nil and replacement_script != nil do
        Map.put(map, :script, replacement_script)
      else
        map
      end

    # Fill in territory if not already present
    map =
      if Map.get(map, :territory) == nil and replacement_territory != nil do
        Map.put(map, :territory, replacement_territory)
      else
        map
      end

    # Add replacement variants if not already present
    if replacement_variants != [] do
      existing = map.language_variants
      new_variants = Enum.reject(replacement_variants, &(&1 in existing))
      %{map | language_variants: existing ++ new_variants}
    else
      map
    end
  end

  defp resolve_script_alias(%{script: nil} = map) do
    map
  end

  defp resolve_script_alias(%{script: script} = map) when is_binary(script) do
    case Map.get(script_aliases(), script) do
      nil -> map
      replacement -> %{map | script: replacement}
    end
  end

  defp resolve_script_alias(map) do
    map
  end

  defp resolve_territory_alias(%{territory: nil} = map) do
    map
  end

  defp resolve_territory_alias(%{territory: territory} = map) when is_binary(territory) do
    case Map.get(region_aliases(), territory) do
      nil ->
        map

      replacement when is_binary(replacement) ->
        %{map | territory: replacement}

      [_ | _] = replacements ->
        %{map | territory: disambiguate_territory_replacement(map, replacements)}
    end
  end

  defp resolve_territory_alias(map) do
    map
  end

  # TR35 Annex C ("Territory Exception"): when a territory alias has
  # multiple replacement values, use the most likely territory for the
  # base language (and script, when present) if it appears in the
  # replacement list; otherwise the first entry. `hy-SU` resolves to
  # `hy-AM` because the likely territory for `hy` is AM, while
  # `und-SU` resolves to `und-RU` (the first entry).
  defp disambiguate_territory_replacement(map, [first | _] = replacements) do
    case likely_replacement(map, replacements) do
      {:ok, likely} -> likely
      :none -> first
    end
  end

  # The territory the locale data calls likely for the language, where it is
  # one of the replacements on offer. A map with no language, a language with
  # no likely territory, and a likely territory that is not on offer all leave
  # the caller with the first replacement.
  defp likely_replacement(map, replacements) do
    with {:ok, language} <- map_language(map),
         {:ok, likely} <- likely_territory_of(language, Map.get(map, :script)) do
      offered(Kernel.to_string(likely), replacements)
    end
  end

  defp map_language(map) do
    case Map.get(map, :language) do
      language when is_binary(language) -> {:ok, language}
      _absent -> :none
    end
  end

  defp likely_territory_of(language, script) do
    case likely_territory_entry(language, script) do
      %{territory: likely} when not is_nil(likely) -> {:ok, likely}
      _none -> :none
    end
  end

  defp offered(likely, replacements) do
    if likely in replacements do
      {:ok, likely}
    else
      :none
    end
  end

  defp likely_territory_entry(language, script) do
    likely_subtags = SupplementalData.likely_subtags()

    (script && Map.get(likely_subtags, {language, script, nil})) ||
      Map.get(likely_subtags, {language, nil, nil})
  end

  defp resolve_variant_aliases(%{language_variants: []} = map) do
    map
  end

  defp resolve_variant_aliases(%{language_variants: variants} = map) do
    resolved =
      Enum.map(variants, fn variant ->
        case Map.get(variant_aliases(), variant) do
          nil -> variant
          replacement -> replacement
        end
      end)

    %{map | language_variants: resolved}
  end

  # ── Canonicalization helpers ──────────────────────────────────────

  defp sort_variants(%__MODULE__{language_variants: variants} = tag) do
    %{tag | language_variants: Enum.sort(variants)}
  end

  defp canonicalize_extensions(tag) do
    with {:ok, tag} <- U.canonicalize_locale_keys(tag) do
      T.canonicalize_transform_keys(tag)
    end
  end

  defp compute_canonical_name(tag) do
    name = build_canonical_name(tag)
    %{tag | canonical_locale_id: name}
  end

  defp build_canonical_name(%__MODULE__{} = tag) do
    basic_parts =
      [tag.language]
      |> maybe_append(tag.language_subtags)
      |> maybe_append_value(tag.script)
      |> maybe_append_value(tag.territory)
      |> maybe_append(Enum.sort(tag.language_variants))

    extension_parts = build_extension_parts(tag)
    private_use_part = format_private_use(tag.private_use)

    (basic_parts ++ extension_parts ++ private_use_part)
    |> Enum.join("-")
  end

  defp build_extension_parts(%__MODULE__{} = tag) do
    extensions =
      [{"t", tag.transform}, {"u", tag.locale}]
      |> Kernel.++(Map.to_list(tag.extensions))
      |> Enum.map(&format_extension/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.sort_by(fn part -> part end)

    extensions
  end

  defp format_extension({singleton, extension}) when is_struct(extension) do
    str = Localize.LanguageTag.Chars.to_string(extension)

    if str == "" do
      nil
    else
      "#{singleton}-#{str}"
    end
  end

  defp format_extension({singleton, extension}) when is_map(extension) do
    if extension == %{} do
      nil
    else
      # Raw map (not yet canonicalized) — format keys sorted alphabetically.
      # A raw `-t-` extension stores its transform source under the
      # "language" key; per BCP47 the tlang is rendered first and
      # without its key.
      {transform_language, fields} = Map.pop(extension, "language")

      parts =
        fields
        |> Enum.sort_by(fn {k, _v} -> k end)
        |> Enum.flat_map(fn
          {key, nil} -> [key]
          {key, "true"} -> [key]
          {key, value} -> [key, format_extension_value(value)]
        end)

      parts =
        if transform_language do
          [format_extension_value(transform_language) | parts]
        else
          parts
        end

      if parts == [] do
        nil
      else
        "#{singleton}-#{Enum.join(parts, "-")}"
      end
    end
  end

  defp format_extension({_singleton, _other}) do
    nil
  end

  # Raw extension values may be multi-part lists (a `-u-` value like
  # ["islamic", "civil"]), rendered hyphenated. The source language of a raw
  # `-t-` extension is a parsed tag, rendered as the text it was asked with.
  defp format_extension_value(%__MODULE__{requested_locale_id: requested})
       when is_binary(requested) do
    requested
  end

  defp format_extension_value(list) when is_list(list) do
    Enum.join(list, "-")
  end

  defp format_extension_value(value) do
    value
  end

  defp maybe_append(parts, []) do
    parts
  end

  defp maybe_append(parts, list) do
    parts ++ list
  end

  defp maybe_append_value(parts, nil) do
    parts
  end

  defp maybe_append_value(parts, value) do
    parts ++ [Kernel.to_string(value)]
  end

  defp format_private_use([]) do
    []
  end

  defp format_private_use(private_use) do
    ["x-" <> Enum.join(private_use, "-")]
  end

  @doc false
  def empty?({_k, ""}) do
    true
  end

  def empty?("") do
    true
  end

  def empty?(nil) do
    true
  end

  def empty?([]) do
    true
  end

  def empty?(_other) do
    false
  end

  # Lazily caches a derived value in `:persistent_term`. Used to
  # replace compile-time module attributes that previously pulled
  # from `SupplementalData`, so this module no longer has compile-
  # time dependencies on it.
  @compile {:inline, cached: 2}
  defp cached(key, build_fn) do
    pt_key = {__MODULE__, key}

    case :persistent_term.get(pt_key, :__not_loaded__) do
      :__not_loaded__ ->
        value = build_fn.()
        :persistent_term.put(pt_key, value)
        value

      value ->
        value
    end
  end

  # This is primarily to support
  # implementing canonical locale names
  defimpl Localize.LanguageTag.Chars, for: Map do
    def to_string(%{}) do
      ""
    end
  end

  defimpl Localize.LanguageTag.Chars, for: Tuple do
    def to_string({k, v}) do
      {k, Localize.LanguageTag.Chars.to_string(v)}
    end
  end

  defimpl Localize.LanguageTag.Chars, for: Atom do
    def to_string(nil) do
      ""
    end

    def to_string(atom) do
      Atom.to_string(atom)
    end
  end

  defimpl Localize.LanguageTag.Chars, for: BitString do
    def to_string(string) do
      string
    end
  end

  defimpl Localize.LanguageTag.Chars, for: List do
    def to_string([]) do
      ""
    end

    def to_string(list) do
      list
      |> Enum.sort()
      |> Enum.join("-")
    end
  end

  # A parsed tag has no canonical id until it is canonicalized, so it
  # renders from its fields as `Localize.LanguageTag.to_string/1` does.
  defimpl String.Chars do
    def to_string(language_tag) do
      Localize.LanguageTag.to_string(language_tag)
    end
  end

  defimpl Inspect do
    # Every tag the constructors make carries the id it was asked for. A
    # struct without one was not made by them, and is shown as the struct
    # it is rather than raising.
    def inspect(%Localize.LanguageTag{requested_locale_id: requested} = language_tag, opts)
        when not is_binary(requested) do
      Inspect.Any.inspect(language_tag, opts)
    end

    def inspect(%Localize.LanguageTag{canonical_locale_id: nil} = language_tag, _opts) do
      "#Localize.LanguageTag<" <> language_tag.requested_locale_id <> " [parsed]>"
    end

    def inspect(%Localize.LanguageTag{resolved_locale_id: nil} = language_tag, _opts) do
      "#Localize.LanguageTag<" <> language_tag.canonical_locale_id <> " [canonical]>"
    end

    def inspect(%Localize.LanguageTag{matched_locale_id: nil} = language_tag, _opts) do
      "Localize.LanguageTag.new!(" <> inspect(language_tag.canonical_locale_id) <> ")"
    end

    def inspect(%Localize.LanguageTag{} = language_tag, _opts) do
      string = Localize.LanguageTag.to_string(language_tag)

      "Localize.LanguageTag.new!(" <> inspect(string) <> ")"
      # "#Localize.LanguageTag<" <> language_tag.canonical_locale_id <> " [validated]>"
    end
  end

  @doc false
  # Builds the tables this module keeps, at start (`Localize.Supervisor`),
  # so that no call writes them later.
  @spec warm() :: :ok
  def warm do
    _ = locale_id_index()
    _ = subtags_by_locale_id()
    _ = paradigm_locales()
    _ = supported_tag_index()
    _ = language_aliases()
    _ = region_aliases()
    _ = script_aliases()
    _ = variant_aliases()
    _ = grandfathered_aliases()
    :ok
  end
end
