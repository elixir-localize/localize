defmodule Localize.Nif do
  @moduledoc """
  Optional NIF interface to ICU4C for high-performance locale operations.

  This module provides NIF bindings for ICU4C functions including
  MessageFormat 2.0 parsing and formatting, number formatting, plural
  rules, unit formatting and collation.

  The stable way to use the NIF backend is the `backend: :nif` option
  on the corresponding public formatting functions (for example
  `Localize.Number.to_string/2` and `Localize.Message.format/3`); the
  individual functions in this module are a low-level surface whose
  signatures may change with the underlying ICU API.

  The NIF is opt-in and requires:

  1. ICU system libraries installed (ICU 75+ with MF2 support).

  2. The `elixir_make` dependency.

  3. Enable the NIF via either:
     * Environment variable: `LOCALIZE_NIF=true mix compile`
     * Application config in `config.exs`: `config :localize, :nif, true`

  The config key must be set in `config.exs` (not `runtime.exs`) because
  it is evaluated at compile time to include the `:elixir_make` compiler.

  If the NIF is not available, `available?/0` returns `false` and the
  pure Elixir implementations are used automatically.

  """

  # `init/0` runs when this module is loaded, in a process of the code
  # server's, and calls `Localize.Priv`. The compiler cannot see that call,
  # so it is told: `Localize.Priv` is compiled and loaded before this module
  # is. Without that, a compiler before Elixir 1.19, which loads a module as
  # soon as it is compiled, loaded this one first and logged the callback's
  # `:undef`, and from Elixir 1.19 the build fails the same way once this
  # module is used while Localize compiles. A `require` orders the two as
  # well, but Elixir 1.19 warns that it is unused.
  Code.ensure_compiled!(Localize.Priv)

  @on_load :init

  # Whether `init/0` loaded the shared library. The stubs below raise when
  # it is absent, so availability is recorded when the module loads rather
  # than probed by calling one.
  @loaded_key {__MODULE__, :loaded?}

  @min_int64 -0x8000000000000000

  @max_int64 0x7FFFFFFFFFFFFFFF

  @variable_pattern ~r/\$([a-zA-Z_][a-zA-Z0-9_]*)/

  @local_declaration_pattern ~r/\.(?:local|input)\s+\$([a-zA-Z_][a-zA-Z0-9_]*)/

  @doc false
  def init do
    path =
      "localize_nif"
      |> Localize.Priv.path()
      |> String.to_charlist()

    # Size the NIF's collator pool for both regular and dirty CPU
    # schedulers. NIFs tagged `ERL_NIF_DIRTY_JOB_CPU_BOUND` (used by
    # collation, MF2, and number/unit formatting) run on the dirty CPU
    # scheduler pool, which is independent of the regular schedulers.
    # Sizing the collator pool for the sum prevents the bounded stack
    # in `reserve_coll/2` from being exhausted when concurrent calls
    # span both scheduler classes.
    pool_size =
      :erlang.system_info(:schedulers) + :erlang.system_info(:dirty_cpu_schedulers)

    loaded? = :erlang.load_nif(path, pool_size) == :ok
    :persistent_term.put(@loaded_key, loaded?)
    :ok
  end

  @doc """
  Returns whether the NIF backend is available.

  ### Returns

  * `true` if the NIF shared library was loaded successfully.

  * `false` if the NIF is not compiled or ICU libraries are missing.

  ### Example

      iex> is_boolean(Localize.Nif.available?())
      true

  """
  @spec available?() :: boolean()
  def available? do
    :persistent_term.get(@loaded_key, false)
  end

  # ── MessageFormat 2 ─────────────────────────────────────────────

  @doc """
  Validates a MessageFormat 2 message string using ICU's parser.

  ### Arguments

  * `message` is an MF2 message string.

  ### Returns

  * `{:ok, normalized_pattern}` if the message is valid.

  * `{:error, reason}` if the message is invalid.

  ### Example

  The NIF is optional, so the example calls it only where it is loaded.

      iex> if Localize.Nif.available?() do
      ...>   Localize.Nif.mf2_validate("Hello {$name}!")
      ...> else
      ...>   {:ok, "{{Hello {$name}!}}"}
      ...> end
      {:ok, "{{Hello {$name}!}}"}

  """
  @spec mf2_validate(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def mf2_validate(message) when is_binary(message) do
    nif_mf2_validate(message)
  end

  @doc """
  Formats a MessageFormat 2 message string using ICU.

  The arguments reach ICU as a flat JSON object, so each value must be
  one that crosses unchanged: a string, an integer within 64 bits or a
  float. `Localize.Message.format/3` with `backend: :nif` formats a
  message whose bindings hold anything else with the Elixir interpreter.

  ### Arguments

  * `message` is an MF2 message string.

  * `locale` is a locale identifier string. The default is `"en"`.

  * `args` is a map of argument names to values, or the same map as
    a JSON object. The default is `%{}`.

  * `options` is a keyword list of options.

  ### Options

  * `:bidi` is `:default` for TR35's Default Bidi Strategy, which isolates
    placeholders with Unicode bidi controls, or `:none` for no isolation.
    Without it, ICU's own default applies: the Default Bidi Strategy from
    ICU 79, and no isolation before it.

  ### Returns

  * `{:ok, formatted_string}` on success.

  * `{:error, :bidi_unsupported}` if `bidi: :default` is given and ICU is
    older than 79, which has no bidi isolation.

  * `{:error, reason}` if ICU cannot format the message.

  * `{:error, exception}` if an argument the message uses is missing,
    if any argument is not a string, a 64-bit integer or a float, if
    `args` is neither a map nor a JSON object, if `message` or `locale`
    is not a string, or if an option is not valid.

  ### Example

  The NIF is optional, so the example calls it only where it is loaded.

      iex> if Localize.Nif.available?() do
      ...>   Localize.Nif.mf2_format("Hello {$name}!", "en", %{"name" => "World"}, bidi: :none)
      ...> else
      ...>   {:ok, "Hello World!"}
      ...> end
      {:ok, "Hello World!"}

  """
  @dialyzer {:nowarn_function, mf2_format: 4}

  @spec mf2_format(String.t(), String.t(), map() | String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, :bidi_unsupported | String.t() | Exception.t()}
  def mf2_format(message, locale \\ "en", args \\ %{}, options \\ [])

  def mf2_format(message, locale, args, options)
      when is_binary(message) and is_binary(locale) and is_list(options) do
    with {:ok, bidi} <- mf2_bidi(Keyword.get(options, :bidi)),
         {:ok, args_map, args_json} <- mf2_arguments(args) do
      case unbound_variables(message, args_map) do
        [] -> nif_mf2_format(message, locale, args_json, bidi)
        unbound -> {:error, Localize.BindError.exception(unbound: unbound)}
      end
    end
  end

  def mf2_format(message, locale, _args, options) when is_binary(message) and is_list(options) do
    {:error, Localize.Utils.Helpers.invalid_value(locale, "a locale identifier string")}
  end

  def mf2_format(message, _locale, _args, options) when is_binary(message) do
    {:error, Localize.Utils.Helpers.invalid_options(options)}
  end

  def mf2_format(message, _locale, _args, _options) do
    {:error, Localize.Utils.Helpers.invalid_value(message, "an MF2 message string")}
  end

  # The NIF's bidi argument: -1 leaves ICU's default, 0 isolates nothing,
  # 1 is TR35's Default Bidi Strategy.
  defp mf2_bidi(nil) do
    {:ok, -1}
  end

  defp mf2_bidi(:none) do
    {:ok, 0}
  end

  defp mf2_bidi(:default) do
    {:ok, 1}
  end

  defp mf2_bidi(other) do
    {:error, Localize.Utils.Helpers.invalid_value(other, ":default or :none")}
  end

  @doc false
  # Whether every argument crosses to ICU unchanged: a name that is text,
  # and a string, an integer within 64 bits or a float. The message
  # formatter asks before choosing the NIF for a message.
  @spec mf2_arguments?(map()) :: boolean()
  def mf2_arguments?(args) when is_map(args) do
    Enum.all?(args, &mf2_argument?/1)
  end

  # JSON text is checked as the map it decodes to and passed on as written;
  # a map is encoded.
  defp mf2_arguments(json) when is_binary(json) do
    with {:ok, args} <- decode_arguments(json),
         :ok <- check_arguments(args) do
      {:ok, args, json}
    end
  end

  defp mf2_arguments(args) when is_map(args) do
    with :ok <- check_arguments(args) do
      {:ok, args, IO.iodata_to_binary(:json.encode(args))}
    end
  end

  defp mf2_arguments(args) do
    {:error,
     Localize.Utils.Helpers.invalid_value(args, "a map of arguments or a JSON object of them")}
  end

  # `:json.decode/1` raises on text that is not JSON and has no form that
  # returns an error, so it runs in a process of its own.
  defp decode_arguments(json) do
    case Localize.Utils.Helpers.run_isolated(fn -> :json.decode(json) end) do
      {:ok, args} when is_map(args) ->
        {:ok, args}

      _not_an_object ->
        {:error, Localize.Utils.Helpers.invalid_value(json, "a JSON object of arguments")}
    end
  end

  defp check_arguments(args) do
    case Enum.find(args, &(not mf2_argument?(&1))) do
      nil ->
        :ok

      {name, value} ->
        {:error,
         Localize.InvalidValueError.exception(
           value: value,
           expected: "a string, an integer within 64 bits or a float",
           context: "the argument #{inspect(name)}"
         )}
    end
  end

  defp mf2_argument?({name, value}) do
    mf2_name?(name) and mf2_value?(value)
  end

  defp mf2_name?(name) when is_binary(name) do
    String.valid?(name)
  end

  defp mf2_name?(name) do
    is_atom(name)
  end

  defp mf2_value?(value) when is_binary(value) do
    String.valid?(value)
  end

  defp mf2_value?(value) when is_integer(value) do
    value >= @min_int64 and value <= @max_int64
  end

  defp mf2_value?(value) do
    is_float(value)
  end

  @dialyzer {:nowarn_function, unbound_variables: 2}
  defp unbound_variables(message, args) do
    declared =
      @local_declaration_pattern
      |> Regex.scan(message)
      |> Enum.map(fn [_match, name] -> name end)
      |> MapSet.new()

    @variable_pattern
    |> Regex.scan(message)
    |> Enum.map(fn [_match, name] -> name end)
    |> Enum.uniq()
    |> Enum.reject(fn name ->
      Map.has_key?(args, name) || MapSet.member?(declared, name)
    end)
  end

  # ── Collation ───────────────────────────────────────────────────

  @doc """
  Returns whether the collation NIF function is available.

  The collation functions are part of the same shared library as the
  rest of the NIF, so they are available exactly when `available?/0`
  is `true`.

  ### Returns

  * `true` if the collation NIF function was loaded successfully.

  * `false` if the NIF is not compiled or ICU libraries are missing.

  ### Example

      iex> is_boolean(Localize.Nif.collation_available?())
      true

  """
  @spec collation_available?() :: boolean()
  def collation_available? do
    available?()
  end

  @doc """
  Compare two strings using ICU collation with full option support.

  This is the raw NIF function. Use `Localize.Collation.compare/3`
  for the public interface that handles option encoding.

  ### Arguments

  * `string_a` - the first string to compare.

  * `string_b` - the second string to compare.

  * `strength` - ICU strength enum value, or -1 for default.

  * `backwards` - ICU backwards enum value, or -1 for default.

  * `alternate` - ICU alternate enum value, or -1 for default.

  * `case_first` - ICU case_first enum value, or -1 for default.

  * `case_level` - ICU case_level enum value, or -1 for default.

  * `normalization` - ICU normalization enum value, or -1 for default.

  * `numeric` - ICU numeric enum value, or -1 for default.

  * `reorder_bin` - binary of packed big-endian int32 reorder codes.

  ### Returns

  * An integer: `-1` (less than), `0` (equal), or `1` (greater than).

  ### Example

  The NIF is optional, so the example calls it only where it is loaded.

      iex> if Localize.Nif.available?() do
      ...>   Localize.Nif.nif_collation_cmp("a", "b", -1, -1, -1, -1, -1, -1, -1, <<>>)
      ...> else
      ...>   -1
      ...> end
      -1

  """
  @spec nif_collation_cmp(
          binary(),
          binary(),
          integer(),
          integer(),
          integer(),
          integer(),
          integer(),
          integer(),
          integer(),
          binary()
        ) :: -1 | 0 | 1
  @dialyzer {:no_return, nif_collation_cmp: 10}
  # The arity mirrors the C NIF signature one-to-one; collapsing the
  # collation options into a map would add per-call marshalling on a
  # hot path.
  # credo:disable-for-next-line Credo.Check.Refactor.FunctionArity
  def nif_collation_cmp(
        _string_a,
        _string_b,
        _strength,
        _backwards,
        _alternate,
        _case_first,
        _case_level,
        _normalization,
        _numeric,
        _reorder_bin
      ) do
    :erlang.nif_error(:nif_library_not_loaded)
  end

  @doc """
  Sorts a list of strings by ICU collation in one NIF call.

  This is the raw NIF function. Use `Localize.Collation.sort/2` for the
  public interface that handles option encoding. Each string's ICU sort
  key is made once and the strings are returned in key order;
  collation-equal strings keep their input order.

  ### Arguments

  * `strings` - a list of strings.

  * `strength`, `backwards`, `alternate`, `case_first`, `case_level`,
    `normalization` and `numeric` - ICU enum values, or -1 for the
    default, as for `nif_collation_cmp/10`.

  * `reorder_bin` - binary of packed big-endian int32 reorder codes.

  ### Returns

  * The sorted list, or

  * `{:error, reason}` when a string is over 1 MB, the collator pool is
    exhausted or a sort key cannot be made.

  ### Example

  The NIF is optional, so the example calls it only where it is loaded.

      iex> if Localize.Nif.available?() do
      ...>   Localize.Nif.nif_collation_sort(["b", "a"], -1, -1, -1, -1, -1, -1, -1, <<>>)
      ...> else
      ...>   ["a", "b"]
      ...> end
      ["a", "b"]

  """
  @spec nif_collation_sort(
          [binary()],
          integer(),
          integer(),
          integer(),
          integer(),
          integer(),
          integer(),
          integer(),
          binary()
        ) :: [binary()] | {:error, atom()}
  @dialyzer {:no_return, nif_collation_sort: 9}
  # The arity mirrors the C NIF signature one-to-one, as for
  # `nif_collation_cmp/10`.
  # credo:disable-for-next-line Credo.Check.Refactor.FunctionArity
  def nif_collation_sort(
        _strings,
        _strength,
        _backwards,
        _alternate,
        _case_first,
        _case_level,
        _normalization,
        _numeric,
        _reorder_bin
      ) do
    :erlang.nif_error(:nif_library_not_loaded)
  end

  # ── Plural Rules ──────────────────────────────────────────────────

  @doc """
  Returns the plural category for a number using ICU's PluralRules.

  ### Arguments

  * `number` is a number (integer, float, or Decimal) to classify. The
    trailing zeros of a Decimal count, so `Decimal.new("1.0")` is
    `:other` in English.

  * `locale` is a locale identifier string (e.g., `"en"`, `"ar"`).

  * `type` is `:cardinal` or `:ordinal`.

  ### Returns

  * `{:ok, category}` where `category` is one of `:zero`, `:one`,
    `:two`, `:few`, `:many`, or `:other`.

  * `{:error, exception}` if ICU cannot determine the plural category.

  ### Examples

  When the NIF is available:

      Localize.Nif.plural_rule(1, "en", :cardinal)
      #=> {:ok, :one}

      Localize.Nif.plural_rule(2, "en", :ordinal)
      #=> {:ok, :two}

  """
  @spec plural_rule(number() | Decimal.t(), String.t(), :cardinal | :ordinal) ::
          {:ok, atom()} | {:error, Exception.t()}
  def plural_rule(number, locale, type \\ :cardinal)

  def plural_rule(number, locale, type)
      when (is_number(number) or is_struct(number, Decimal)) and type in [:cardinal, :ordinal] do
    number
    |> number_string()
    |> nif_plural_rule(locale, Atom.to_string(type), visible_fraction_digits(number))
    |> plural_result(number, locale, type)
  end

  def plural_rule(number, _locale, type) when type in [:cardinal, :ordinal] do
    {:error, invalid_number(number)}
  end

  def plural_rule(_number, _locale, type) do
    {:error,
     Localize.InvalidValueError.exception(
       value: type,
       expected: :plural_type,
       allowed_values: [:cardinal, :ordinal]
     )}
  end

  # The fraction digits a `Decimal` shows, its trailing zeros included, are
  # part of its plural category. A float is taken at its shortest digits, so
  # 1.0 is 1. ICU takes 999 at most, and needs no more of the zeros.
  defp visible_fraction_digits(%Decimal{exp: exponent}) when exponent < 0 do
    min(-exponent, 999)
  end

  defp visible_fraction_digits(_number) do
    0
  end

  defp plural_result({:error, "failed to create plural rules"}, _number, locale, type) do
    {:error, Localize.UnknownPluralRulesError.exception(locale_id: locale, type: type)}
  end

  defp plural_result(result, number, _locale, _type) do
    icu_result(result, number, number, :plural)
  end

  # ICU's answer with its error, a string, as an exception. `formatted` is
  # what could not be formatted.
  defp icu_result({:ok, _answer} = result, _number, _formatted, _function) do
    result
  end

  defp icu_result({:error, "invalid number"}, number, _formatted, _function) do
    {:error, invalid_number(number)}
  end

  defp icu_result({:error, reason}, _number, formatted, function) do
    {:error,
     Localize.FormatError.exception(
       value: formatted,
       function: function,
       reason: :downstream_failure,
       detail: reason
     )}
  end

  defp invalid_number(number) do
    Localize.InvalidValueError.exception(value: number, expected: "a number that ICU can format")
  end

  defp number_string(number) when is_integer(number) do
    Integer.to_string(number)
  end

  defp number_string(number) when is_float(number) do
    Float.to_string(number)
  end

  defp number_string(%Decimal{} = number) do
    Decimal.to_string(number)
  end

  # ── NIF stubs ───────────────────────────────────────────────────

  @dialyzer {:no_return, nif_mf2_validate: 1}
  defp nif_mf2_validate(_message) do
    :erlang.nif_error(:nif_library_not_loaded)
  end

  @dialyzer {:no_return, nif_mf2_format: 4}
  defp nif_mf2_format(_message, _locale, _args_json, _bidi) do
    :erlang.nif_error(:nif_library_not_loaded)
  end

  @dialyzer {:no_return, nif_plural_rule: 4}
  defp nif_plural_rule(_number, _locale, _type, _min_fraction_digits) do
    :erlang.nif_error(:nif_library_not_loaded)
  end

  # ── Number formatting ───────────────────────────────────────────

  @doc """
  Formats a number using ICU4C's NumberFormatter.

  This provides a reference implementation for cross-validating
  the pure Elixir number formatting in `Localize.Number`.

  ### Arguments

  * `number` is a number (integer, float, or Decimal).

  * `locale` is a locale identifier string (e.g., `"en-US"`, `"de"`).

  * `options` is a keyword list of options.

  ### Options

  * `:currency` is an ISO 4217 currency code string (e.g., `"USD"`).

  * `:min_fraction_digits` is the minimum fractional digits, from `0`
    to `999`.

  * `:max_fraction_digits` is the maximum fractional digits, from `0`
    to `999`. The default is ICU's, six, or the currency's.

  * `:notation` is one of `"standard"`, `"scientific"`, `"compact"`.

  * `:use_grouping` is a boolean for grouping separators.

  ### Returns

  * `{:ok, formatted_string}` or `{:error, exception}`.

  ### Example

  The NIF is optional, so the example calls it only where it is loaded.

      iex> if Localize.Nif.available?() do
      ...>   Localize.Nif.number_format(1234.5, "de")
      ...> else
      ...>   {:ok, "1.234,5"}
      ...> end
      {:ok, "1.234,5"}

  """
  @spec number_format(number() | Decimal.t(), String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def number_format(number, locale, options \\ [])

  def number_format(number, locale, options)
      when is_number(number) or is_struct(number, Decimal) do
    with {:ok, options_json} <- encode_number_options(options) do
      number
      |> number_string()
      |> nif_number_format("", locale, options_json)
      |> icu_result(number, number, :number)
    end
  end

  def number_format(number, _locale, _options) do
    {:error, invalid_number(number)}
  end

  defp encode_number_options(options) do
    result =
      Enum.reduce_while(options, [], fn option, pairs ->
        case encode_number_option(option) do
          {:ok, pair} -> {:cont, [pair | pairs]}
          :ignore -> {:cont, pairs}
          {:error, exception} -> {:halt, {:error, exception}}
        end
      end)

    if is_list(result) do
      {:ok, IO.iodata_to_binary(["{", result |> Enum.reverse() |> Enum.intersperse(","), "}"])}
    else
      result
    end
  end

  # An option that is nil is one not given.
  defp encode_number_option({_option, nil}) do
    :ignore
  end

  defp encode_number_option({:currency, code}) when is_atom(code) do
    encode_number_option({:currency, Atom.to_string(code)})
  end

  defp encode_number_option({:currency, code}) do
    if is_binary(code) and code =~ ~r/\A[A-Za-z]{3}\z/ do
      {:ok, ~s("currency":"#{code}")}
    else
      {:error, Localize.UnknownCurrencyError.exception(currency: code)}
    end
  end

  defp encode_number_option({:min_fraction_digits, digits}) do
    encode_digits("minFractionDigits", digits)
  end

  defp encode_number_option({:max_fraction_digits, digits}) do
    encode_digits("maxFractionDigits", digits)
  end

  defp encode_number_option({:notation, notation})
       when notation in [:standard, :scientific, :compact, "standard", "scientific", "compact"] do
    {:ok, ~s("notation":"#{notation}")}
  end

  defp encode_number_option({:notation, notation}) do
    {:error,
     Localize.InvalidValueError.exception(
       value: notation,
       expected: :notation,
       allowed_values: ["standard", "scientific", "compact"]
     )}
  end

  defp encode_number_option({:use_grouping, grouping}) when is_boolean(grouping) do
    {:ok, ~s("useGrouping":#{grouping})}
  end

  defp encode_number_option(_option) do
    :ignore
  end

  defp encode_digits(name, digits) when digits in 0..999 do
    {:ok, ~s("#{name}":#{digits})}
  end

  defp encode_digits(_name, digits) do
    {:error, invalid_fraction_digits(digits)}
  end

  defp invalid_fraction_digits(digits) do
    Localize.InvalidValueError.exception(
      value: digits,
      expected: "a number of fraction digits from 0 to 999"
    )
  end

  @dialyzer {:no_return, nif_number_format: 4}
  defp nif_number_format(_number, _pattern, _locale, _options_json) do
    :erlang.nif_error(:nif_library_not_loaded)
  end

  # ── Unit formatting ────────────────────────────────────────────

  @doc """
  Formats a number with a unit using ICU4C's NumberFormatter.

  ### Arguments

  * `number` is a number (integer, float, or Decimal).

  * `unit` is an ICU unit identifier string (e.g., `"meter"`,
    `"mile-per-hour"`).

  * `locale` is a locale identifier string.

  * `options` is a keyword list of options.

  ### Options

  * `:style` is `"long"`, `"short"`, or `"narrow"`. Default is `"long"`.

  * `:max_fraction_digits` is the maximum fractional digits, from `0` to
    `999`. The default is ICU's, six.

  ### Returns

  * `{:ok, formatted_string}` or `{:error, exception}`.

  ### Example

  The NIF is optional, so the example calls it only where it is loaded.

      iex> if Localize.Nif.available?() do
      ...>   Localize.Nif.unit_format(3, "meter", "en", style: "short")
      ...> else
      ...>   {:ok, "3 m"}
      ...> end
      {:ok, "3 m"}

  """
  @spec unit_format(number() | Decimal.t(), String.t(), String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def unit_format(number, unit, locale, options \\ [])

  def unit_format(number, unit, locale, options)
      when is_number(number) or is_struct(number, Decimal) do
    with {:ok, style} <- unit_style(Keyword.get(options, :style, "long")),
         {:ok, digits} <- unit_fraction_digits(Keyword.get(options, :max_fraction_digits)) do
      # ICU writes a unit's name with hyphens.
      icu_unit = String.replace(unit, "_", "-")

      number
      |> number_string()
      |> nif_unit_format(icu_unit, locale, style, digits)
      |> unit_result(number, unit)
    end
  end

  def unit_format(number, _unit, _locale, _options) do
    {:error, invalid_number(number)}
  end

  defp unit_result({:error, "unknown unit"}, _number, unit) do
    {:error, Localize.UnknownUnitError.exception(unit: unit)}
  end

  defp unit_result(result, number, unit) do
    icu_result(result, number, unit, :unit)
  end

  defp unit_style(style) when style in [:long, :short, :narrow] do
    {:ok, Atom.to_string(style)}
  end

  defp unit_style(style) when style in ["long", "short", "narrow"] do
    {:ok, style}
  end

  defp unit_style(style) do
    {:error,
     Localize.InvalidValueError.exception(
       value: style,
       expected: :style,
       allowed_values: ["long", "short", "narrow"]
     )}
  end

  # The NIF's argument: -1 leaves ICU's default.
  defp unit_fraction_digits(nil) do
    {:ok, -1}
  end

  defp unit_fraction_digits(digits) when digits in 0..999 do
    {:ok, digits}
  end

  defp unit_fraction_digits(digits) do
    {:error, invalid_fraction_digits(digits)}
  end

  @dialyzer {:no_return, nif_unit_format: 5}
  defp nif_unit_format(_number, _unit, _locale, _style, _max_fraction_digits) do
    :erlang.nif_error(:nif_library_not_loaded)
  end
end
