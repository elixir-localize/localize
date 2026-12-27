defmodule Localize.List do
  @moduledoc """
  Formats lists into locale-aware strings using CLDR list
  formatting patterns.

  For example, a list of days like `["Monday", "Tuesday", "Wednesday"]`
  can be formatted for a given locale:

      iex> Localize.List.to_string(["Monday", "Tuesday", "Wednesday"], locale: :en)
      {:ok, "Monday, Tuesday, and Wednesday"}

      iex> Localize.List.to_string(["Monday", "Tuesday", "Wednesday"], locale: :fr)
      {:ok, "Monday, Tuesday et Wednesday"}

  ## Element formatting

  Each list element is formatted with `Localize.to_string/2`, which
  dispatches via the `Localize.Chars` protocol. Strings pass through
  unchanged. Numbers, dates, units, durations, currencies and any
  other type with a `Localize.Chars` implementation are formatted
  in a locale-aware way using the same locale (and any other
  forwarded options) as the outer list call. Types with no
  `Localize.Chars` implementation fall through to `Kernel.to_string/1`.

      iex> Localize.List.to_string([~D[2025-07-10], ~D[2025-08-15]], locale: :en)
      {:ok, "Jul 10, 2025 and Aug 15, 2025"}

      iex> Localize.List.to_string([1234, 5678], locale: :de)
      {:ok, "1.234 und 5.678"}

  Options that are specific to list formatting (`:list_style`,
  `:treat_middle_as_end`) are stripped before being passed to the
  per-element formatters. Everything else (`:locale`, `:format`,
  `:currency`, `:prefer`, etc.) is forwarded so that, for example,
  a list of numbers can pick up a single `currency: :USD` option,
  or a list of dates can pick up a single `format: :long` option:

      iex> Localize.List.to_string([1234.56, 5678.90], locale: :en, currency: :USD)
      {:ok, "$1,234.56 and $5,678.90"}

  """

  import Kernel, except: [to_string: 1]
  import Localize.Utils.Helpers, only: [is_keyword_list: 1]

  alias Localize.List.Pattern
  alias Localize.Substitution

  @type pattern_type ::
          :or
          | :or_narrow
          | :or_short
          | :standard
          | :standard_narrow
          | :standard_short
          | :unit
          | :unit_narrow
          | :unit_short

  @default_list_style :standard

  # Options consumed by `Localize.List` itself that must not be
  # passed through to per-element formatters. `:list_style`
  # selects the CLDR list pattern; `:treat_middle_as_end` controls
  # which pattern is applied to the last element. Neither has a
  # meaning for per-element formatters. `:locale` is passed through
  # as the validated tag in place of the one given.
  @replaced_options [:locale, :list_style, :treat_middle_as_end]

  # The first sound of the element after a Spanish or Hebrew conjunction, as
  # TR35's List Patterns give them. An opening mark such as "¿" or "(" is not
  # a sound, and is passed over; a minus sign is one ("menos ocho"). In Hebrew
  # only invisible marks are passed over: a quotation mark takes the hyphen, as
  # anything but a letter does.
  @spanish_e ~r/^[\p{Ps}\p{Pi}"'¿¡\p{Cf}]*(i|í|h[ií](?![aeáé]))/iu
  @spanish_u ~r/^[\p{Ps}\p{Pi}"'¿¡\p{Cf}]*(h?[oó]|8)/iu
  @leading_eleven ~r/^11\d*/
  @not_hebrew ~r/^\p{Cf}*[^\p{Cf}\p{Hebrew}]/u

  @doc """
  Formats a list into a string according to the list pattern
  rules for a locale.

  ### Arguments

  * `list` is a list of terms that can be passed through
    `Kernel.to_string/1`.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale/0`.

  * `:list_style` is an atom from `known_list_styles/0` or a
    `t:Localize.List.Pattern.t/0`. Selects the CLDR list pattern
    used to join the elements (`:standard`, `:or`, `:unit_narrow`,
    etc.). The default is `:standard`.

  * `:treat_middle_as_end` is a boolean. When `true`, the
    `:middle` pattern is used for the last element instead
    of the `:end` pattern. The default is `false`.

  All other options (e.g. `:format`, `:currency`, `:prefer`) are
  forwarded to the per-element formatters via `Localize.to_string/2`.

  The conjunction before the last element changes with that element's text
  in Spanish ("fuerte e indomable", "6 u 8") and in Hebrew, as TR35's List
  Patterns describe.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, exception}` if the locale or list style is invalid.

  ### Examples

      iex> Localize.List.to_string(["a", "b", "c"], locale: :en)
      {:ok, "a, b, and c"}

      iex> Localize.List.to_string(["a", "b", "c"], locale: :en, list_style: :unit_narrow)
      {:ok, "a b c"}

      iex> Localize.List.to_string(["a"], locale: :en)
      {:ok, "a"}

      iex> Localize.List.to_string([1, 2], locale: :en)
      {:ok, "1 and 2"}

      iex> Localize.List.to_string([1, 2, 3, 4, 5, 6], locale: :en)
      {:ok, "1, 2, 3, 4, 5, and 6"}

  """
  @spec to_string([term()], Keyword.t()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_string(list, options \\ [])

  def to_string([], options) when is_keyword_list(options) do
    {:ok, ""}
  end

  # Each element is formatted before the separators are put between them, so
  # an element that is itself a list is one element.
  def to_string(list, options) when is_list(list) and is_keyword_list(options) do
    with :ok <- validate_proper_list(list),
         {:ok, language_tag, pattern, middle_as_end?} <- normalize_options(options),
         {:ok, strings} <- format_elements(list, language_tag, options) do
      pattern = conjunction_before(pattern, List.last(strings), language_tag)

      string =
        strings
        |> do_intersperse(pattern, middle_as_end?)
        |> IO.iodata_to_binary()

      {:ok, string}
    end
  end

  def to_string(list, options) do
    invalid_arguments(list, options)
  end

  # The options each element is formatted with: all but the list's own, and
  # the locale as the list validated it, so that no element validates it
  # again. Unlike `Keyword.drop/2`, an entry that is not a keyword pair is
  # kept rather than raised on.
  defp element_options(options, language_tag) do
    given = Enum.reject(options, &match?({key, _value} when key in @replaced_options, &1))
    [{:locale, language_tag} | given]
  end

  # A value that is not a list, or options that are not a keyword list.
  defp invalid_arguments(_list, options) when not is_keyword_list(options) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  defp invalid_arguments(list, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(list, "a list")}
  end

  # An improper list such as `[1 | 2]` passes `is_list/1` but cannot be
  # walked element by element.
  defp validate_proper_list(list) do
    if List.improper?(list) do
      {:error, Localize.Utils.Helpers.invalid_value(list, "a proper list")}
    else
      :ok
    end
  end

  # The elements as strings, or the error of the first that has none. A list
  # of strings is already so.
  defp format_elements(elements, language_tag, options) do
    if Enum.all?(elements, &is_binary/1) do
      {:ok, elements}
    else
      format_each(elements, element_options(options, language_tag), [])
    end
  end

  defp format_each([element | elements], options, strings) do
    with {:ok, string} <- format_element(element, options) do
      format_each(elements, options, [string | strings])
    end
  end

  defp format_each([], _options, strings) do
    {:ok, Enum.reverse(strings)}
  end

  # Strings pass through unchanged. Anything else is dispatched
  # through the `Localize.Chars` protocol so that numbers, dates,
  # units, etc. pick up the outer locale.
  defp format_element(elem, _options) when is_binary(elem) do
    {:ok, elem}
  end

  defp format_element(elem, options) do
    Localize.to_string(elem, options)
  end

  @doc """
  Same as `to_string/2` but raises on error.

  ### Arguments

  * `list` is a list of terms.

  * `options` is a keyword list of options.

  ### Options

  * See `to_string/2` for the supported options.

  ### Returns

  * A formatted string.

  ### Example

      iex> Localize.List.to_string!(["a", "b", "c"], locale: :en)
      "a, b, and c"

  """
  @spec to_string!([term()], Keyword.t()) :: String.t()
  def to_string!(list, options \\ []) do
    case to_string(list, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Formats a list into typed parts, mirroring ECMA-402's `formatToParts` for `Intl.ListFormat`.

  The parts concatenate to exactly the string `to_string/2` produces with the same options. Each list element becomes an `:element` part (formatted through the same per-element dispatch as `to_string/2`) and each pattern separator becomes a `:literal` part.

  ### Arguments

  * `list` is a list of terms.

  * `options` is a keyword list of options.

  ### Options

  See `to_string/2` for the supported options.

  ### Returns

  * `{:ok, parts}` where `parts` is a list of `%{type: atom(), value: String.t()}` maps.

  * `{:error, exception}` if the locale or list style is invalid.

  ### Examples

      iex> Localize.List.to_parts(["a", "b", "c"], locale: :en)
      {:ok,
       [
         %{type: :element, value: "a"},
         %{type: :literal, value: ", "},
         %{type: :element, value: "b"},
         %{type: :literal, value: ", and "},
         %{type: :element, value: "c"}
       ]}

      iex> Localize.List.to_parts(["a"], locale: :en)
      {:ok, [%{type: :element, value: "a"}]}

  """
  @spec to_parts([term()], Keyword.t()) ::
          {:ok, [%{type: atom(), value: String.t()}]} | {:error, Exception.t()}
  def to_parts(list, options \\ [])

  def to_parts(list, options) when is_list(list) and is_keyword_list(options) do
    with :ok <- validate_proper_list(list),
         {:ok, language_tag, pattern, middle_as_end?} <- normalize_options(options),
         {:ok, strings} <- format_elements(list, language_tag, options) do
      pattern = conjunction_before(pattern, List.last(strings), language_tag)
      parts = Enum.map(strings, &[%{type: :element, value: &1}])
      {:ok, do_intersperse_parts(parts, pattern, middle_as_end?)}
    end
  end

  def to_parts(list, options) do
    invalid_arguments(list, options)
  end

  @doc """
  Same as `to_parts/2` but raises on error.

  ### Arguments

  * `list` is a list of terms.

  * `options` is a keyword list of options. See `to_parts/2`.

  ### Returns

  * A list of `%{type: atom(), value: String.t()}` maps.

  ### Raises

  * Raises an exception if the list cannot be formatted.

  ### Example

      iex> Localize.List.to_parts!(["a", "b"], locale: :en)
      [
        %{type: :element, value: "a"},
        %{type: :literal, value: " and "},
        %{type: :element, value: "b"}
      ]

  """
  @spec to_parts!([term()], Keyword.t()) :: [%{type: atom(), value: String.t()}]
  def to_parts!(list, options \\ []) do
    case to_parts(list, options) do
      {:ok, parts} -> parts
      {:error, exception} -> raise exception
    end
  end

  # The parts sibling of `do_intersperse/3`: identical recursion over
  # the CLDR list pattern tree with parts lists in place of iodata.
  defp do_intersperse_parts([], _pattern, _middle_as_end?) do
    []
  end

  defp do_intersperse_parts([single], _pattern, _middle_as_end?) do
    single
  end

  defp do_intersperse_parts([first, last], pattern, middle_as_end?) do
    Substitution.substitute_parts([first, last], pair_pattern(pattern, middle_as_end?))
  end

  defp do_intersperse_parts([first | rest], pattern, middle_as_end?) do
    Substitution.substitute_parts(
      [first, rest_parts(rest, pattern, middle_as_end?)],
      pattern.start
    )
  end

  defp rest_parts([next, last], pattern, middle_as_end?) do
    Substitution.substitute_parts([next, last], last_pattern(pattern, middle_as_end?))
  end

  defp rest_parts([next | rest], pattern, middle_as_end?) do
    Substitution.substitute_parts(
      [next, rest_parts(rest, pattern, middle_as_end?)],
      pattern.middle
    )
  end

  @doc """
  Intersperses list elements with locale-appropriate separators.

  This function returns a list with separator strings inserted
  between elements, which is useful for building safe HTML or
  other non-string output.

  ### Arguments

  * `list` is a list of terms.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier. The default is
    `Localize.get_locale/0`.

  * `:list_style` is an atom from `known_list_styles/0` or a
    `t:Localize.List.Pattern.t/0`. Selects the CLDR list pattern
    used to derive the separators. The default is `:standard`.

  * `:treat_middle_as_end` is a boolean. When `true`, the
    `:middle` pattern is used for the last element instead
    of the `:end` pattern. The default is `false`.

  Unlike `to_string/2`, elements are not formatted, so
  per-element formatter options have no effect here.

  ### Returns

  * `{:ok, interspersed_list}` on success.

  * `{:error, exception}` if the locale or format is invalid.

  ### Examples

      iex> Localize.List.intersperse(["a", "b", "c"], locale: :en)
      {:ok, ["a", ", ", "b", ", and ", "c"]}

      iex> Localize.List.intersperse(["a", "b", "c"], locale: :en, list_style: :unit_narrow)
      {:ok, ["a", " ", "b", " ", "c"]}

      iex> Localize.List.intersperse(["a"], locale: :en)
      {:ok, ["a"]}

      iex> Localize.List.intersperse([1, 2], locale: :en)
      {:ok, [1, " and ", 2]}

  """
  @spec intersperse([term()], Keyword.t()) :: {:ok, [term()]} | {:error, Exception.t()}
  def intersperse(list, options \\ [])

  def intersperse([], options) when is_keyword_list(options) do
    {:ok, []}
  end

  def intersperse(list, options) when is_list(list) and is_keyword_list(options) do
    with :ok <- validate_proper_list(list),
         {:ok, language_tag, pattern, middle_as_end?} <- normalize_options(options) do
      pattern = conjunction_before(pattern, List.last(list), language_tag)

      result =
        list
        |> do_intersperse(pattern, middle_as_end?)
        |> List.flatten()

      {:ok, result}
    end
  end

  def intersperse(list, options) do
    invalid_arguments(list, options)
  end

  @doc """
  Same as `intersperse/2` but raises on error.

  ### Arguments

  * `list` is a list of terms.

  * `options` is a keyword list of options.

  ### Options

  * See `intersperse/2` for the supported options.

  ### Returns

  * An interspersed list.

  ### Example

      iex> Localize.List.intersperse!(["a", "b", "c"], locale: :en)
      ["a", ", ", "b", ", and ", "c"]

  """
  @spec intersperse!([term()], Keyword.t()) :: [term()]
  def intersperse!(list, options \\ []) do
    case intersperse(list, options) do
      {:ok, result} -> result
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Returns the list patterns for a locale.

  ### Arguments

  * `locale` is a locale identifier.

  ### Returns

  * `{:ok, patterns_map}` where each value is a
    `t:Localize.List.Pattern.t/0`.

  * `{:error, exception}` if the locale is invalid.

  ### Examples

      iex> {:ok, patterns} = Localize.List.list_patterns_for(:en)
      iex> Map.keys(patterns) |> Enum.sort()
      [:or, :or_narrow, :or_short, :standard, :standard_narrow, :standard_short, :unit, :unit_narrow, :unit_short]

  """
  @spec list_patterns_for(Localize.locale() | String.t()) ::
          {:ok, map()} | {:error, Exception.t()}
  def list_patterns_for(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, formats} <- Localize.Locale.get(language_tag, [:list_formats]) do
      patterns =
        formats
        |> Enum.map(fn {format_name, data} ->
          {format_name, Pattern.from_locale_data(data)}
        end)
        |> Map.new()

      {:ok, patterns}
    end
  end

  @doc """
  Returns the list style names available for a locale.

  ### Arguments

  * `locale` is a locale identifier.

  ### Returns

  * `{:ok, list_styles}` where `list_styles` is a sorted
    list of atoms.

  * `{:error, exception}` if the locale is invalid.

  ### Example

      iex> Localize.List.list_styles_for(:en)
      {:ok, [:or, :or_narrow, :or_short, :standard, :standard_narrow, :standard_short, :unit, :unit_narrow, :unit_short]}

  """
  @spec list_styles_for(Localize.locale() | String.t()) ::
          {:ok, [atom()]} | {:error, Exception.t()}
  def list_styles_for(locale) do
    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, formats} <- Localize.Locale.get(language_tag, [:list_formats]) do
      {:ok, formats |> Map.keys() |> Enum.sort()}
    end
  end

  @doc """
  Returns the list of known list style names.

  ### Returns

  * A list of atoms representing the known list style names.

  ### Example

      iex> Localize.List.known_list_styles()
      [:or, :or_narrow, :or_short, :standard, :standard_narrow, :standard_short, :unit, :unit_narrow, :unit_short]

  """
  @spec known_list_styles() :: [
          :or
          | :or_narrow
          | :or_short
          | :standard
          | :standard_narrow
          | :standard_short
          | :unit
          | :unit_narrow
          | :unit_short,
          ...
        ]
  def known_list_styles do
    [
      :or,
      :or_narrow,
      :or_short,
      :standard,
      :standard_narrow,
      :standard_short,
      :unit,
      :unit_narrow,
      :unit_short
    ]
  end

  # ── Core intersperse algorithm ─────────────────────────────

  # Empty list
  defp do_intersperse([], _pattern, _middle_as_end?) do
    []
  end

  # Single element
  defp do_intersperse([first], _pattern, _middle_as_end?) do
    [first]
  end

  # Two elements
  defp do_intersperse([first, last], pattern, middle_as_end?) do
    Substitution.substitute([first, last], pair_pattern(pattern, middle_as_end?))
  end

  # Three or more: `start(a, middle(b, middle(c, … end(m, n))))`, as TR35
  # composes a list. The middle pattern is not always the start pattern:
  # `tt`'s narrow units are "1, 2 3 4".
  defp do_intersperse([first | rest], pattern, middle_as_end?) do
    Substitution.substitute(
      [first, intersperse_rest(rest, pattern, middle_as_end?)],
      pattern.start
    )
  end

  defp intersperse_rest([next, last], pattern, middle_as_end?) do
    Substitution.substitute([next, last], last_pattern(pattern, middle_as_end?))
  end

  defp intersperse_rest([next | rest], pattern, middle_as_end?) do
    Substitution.substitute(
      [next, intersperse_rest(rest, pattern, middle_as_end?)],
      pattern.middle
    )
  end

  # The pattern for a list of two elements, and for the last two of more.
  defp pair_pattern(pattern, false = _middle_as_end?) do
    pattern.two
  end

  defp pair_pattern(pattern, true = _middle_as_end?) do
    pattern.start
  end

  defp last_pattern(pattern, false = _middle_as_end?) do
    pattern.end
  end

  defp last_pattern(pattern, true = _middle_as_end?) do
    pattern.middle
  end

  # ── The conjunction before the last element ────────────────

  # TR35's List Patterns change the conjunction by the element after it in
  # two languages: Spanish "y" and "o" to "e" and "u" before the same vowel
  # sound ("agua e hipo", "6 u 8"), and Hebrew "ו" to "ו-" before anything
  # but a Hebrew letter ("שעה ו-9 דקות").
  defp conjunction_before(pattern, last, %{language: language}) when language in [:es, :he] do
    text = element_text(last)

    %{
      pattern
      | two: conjunction_for(pattern.two, language, text),
        end: conjunction_for(pattern.end, language, text)
    }
  end

  defp conjunction_before(pattern, _last, _language_tag) do
    pattern
  end

  defp conjunction_for([0, " y ", 1], :es, text) do
    if Regex.match?(@spanish_e, text) do
      [0, " e ", 1]
    else
      [0, " y ", 1]
    end
  end

  defp conjunction_for([0, " o ", 1], :es, text) do
    if Regex.match?(@spanish_u, text) or eleven?(text) do
      [0, " u ", 1]
    else
      [0, " o ", 1]
    end
  end

  defp conjunction_for([0, " ו", 1], :he, text) do
    if Regex.match?(@not_hebrew, text) do
      [0, " ו-", 1]
    else
      [0, " ו", 1]
    end
  end

  defp conjunction_for(pattern, _language, _text) do
    pattern
  end

  # A number read as "once": 11, 11.000 and 11,5 but not 111 or 1100. The
  # digits before the first separator are 11 times a power of a thousand.
  defp eleven?(text) do
    case Regex.run(@leading_eleven, text) do
      [digits] -> rem(byte_size(digits), 3) == 2
      nil -> false
    end
  end

  # The text of an element, which `intersperse/2` may be given as a number
  # or as a list of parts. Any other term is written by the caller, in a way
  # not known here, and changes nothing.
  defp element_text(element) when is_binary(element) do
    element
  end

  defp element_text(element) when is_number(element) do
    Kernel.to_string(element)
  end

  defp element_text([%{value: _value} | _rest] = parts) do
    Enum.map_join(parts, &part_text/1)
  end

  defp element_text(_element) do
    ""
  end

  defp part_text(%{value: value}) when is_binary(value) do
    value
  end

  defp part_text(_part) do
    ""
  end

  # ── Options normalization ──────────────────────────────────

  defp normalize_options(options) do
    locale = Keyword.get_lazy(options, :locale, &Localize.get_locale/0)
    list_style = Keyword.get(options, :list_style, @default_list_style)
    middle_as_end? = !!Keyword.get(options, :treat_middle_as_end, false)

    with {:ok, language_tag} <- Localize.validate_locale(locale),
         {:ok, pattern} <- resolve_list_style(language_tag, list_style) do
      {:ok, language_tag, pattern, middle_as_end?}
    end
  end

  defp resolve_list_style(_locale_id, %Pattern{} = pattern) do
    {:ok, pattern}
  end

  defp resolve_list_style(locale_id, list_style) when is_atom(list_style) do
    with {:ok, formats} <- Localize.Locale.get(locale_id, [:list_formats]) do
      case Map.get(formats, list_style) do
        nil ->
          {:error,
           Localize.InvalidValueError.exception(
             value: list_style,
             expected: "a known list style",
             context: "Localize.List"
           )}

        data ->
          {:ok, Pattern.from_locale_data(data)}
      end
    end
  end

  defp resolve_list_style(_locale_id, list_style) do
    {:error,
     Localize.InvalidValueError.exception(
       value: list_style,
       expected: "a known list style",
       context: "Localize.List"
     )}
  end
end
