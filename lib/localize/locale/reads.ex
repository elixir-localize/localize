defmodule Localize.Locale.Reads do
  @moduledoc false

  # `Localize.Locale.get/3` and every read it makes through the locale
  # provider: the read, the read again after loading the locale, the walk
  # through its parents and the read from the default locale. Each read the
  # provider answers with `{:ok, value}` passes the value through the
  # configured `Localize.Locale.Transformer`, called with the arguments that
  # read was made with, so the locale it sees is the one whose data it is.
  #
  # `define/1` generates the functions in the module that calls it, with the
  # transformer as a parameter. `Localize.Locale` passes the one configured
  # at compile time, and a test passes its own, so the suite runs the
  # transformed reads without a second build of Localize. With none, the
  # success return is inlined to the value itself, the code it was before
  # the hook existed.
  #
  # The functions call `default_provider/0`, `validate_provider/1`,
  # `load_and_store/2`, `data_load_locale_id/1`, `data_parents/1`,
  # `matched_locale_id_from/1` and the `is_keyword_list/1` guard
  # unqualified, which are local in `Localize.Locale`; another module
  # imports them.

  @doc false
  defmacro define(transformer) do
    quote do
      unquote(get_definitions())
      unquote(optioned_get_definitions())
      unquote(retry_definitions())
      unquote(default_locale_definitions())
      unquote(default_read_definitions())
      unquote(parent_definitions())
      unquote(transformed_definitions(transformer))
    end
  end

  # `get/3` with no options, the hot read.
  defp get_definitions do
    quote do
      # A read with no options is the common one and every formatter's hot
      # path (#67): it goes straight to the default provider, with no option
      # handling and no fallback to resolve, and loads the locale only on a
      # miss.
      def get(locale, keys, []) when is_list(keys) do
        provider = default_provider()

        with :ok <- validate_provider(provider) do
          case provider.get(locale, keys, []) do
            {:ok, _} = ok -> transformed(ok, locale, keys, [], provider)
            {:error, _} -> load_and_retry(locale, keys, provider, [], false, nil)
          end
        end
      end
    end
  end

  # `get/3` with options, and its refusals.
  defp optioned_get_definitions do
    quote do
      def get(locale, keys, options) when is_list(keys) and is_keyword_list(options) do
        {provider, options} = Keyword.pop_lazy(options, :provider, &default_provider/0)
        {fallback?, options} = Keyword.pop(options, :fallback, false)
        {fallback_to_default, options} = Keyword.pop(options, :fallback_to_default, false)

        with {:ok, default_fallback_id} <- resolve_default_fallback(fallback_to_default),
             :ok <- validate_provider(provider) do
          # Read first and load only on a miss. The overwhelmingly common
          # case is a locale that is already loaded, and checking that it is
          # loaded costs more than the read itself.
          case provider.get(locale, keys, options) do
            # Hot path: a successful lookup returns directly, paying neither
            # the load check nor the fallback dispatch.
            {:ok, _} = ok ->
              transformed(ok, locale, keys, options, provider)

            {:error, _} ->
              load_and_retry(locale, keys, provider, options, fallback?, default_fallback_id)
          end
        end
      end

      def get(_locale, _keys, options) when not is_keyword_list(options) do
        {:error, Localize.Utils.Helpers.invalid_options(options)}
      end

      def get(_locale, keys, _options) do
        {:error, Localize.Utils.Helpers.invalid_value(keys, "a list of keys")}
      end
    end
  end

  # The read again after loading the locale, and the choice of fallback.
  defp retry_definitions do
    quote do
      # An error from the optimistic read in `get/3` is ambiguous: a provider
      # reports a locale that is not loaded and a key path that is absent as
      # the same `ItemNotFoundError`. Load the locale and read again before
      # conceding the miss to the fallbacks. A locale that was already loaded
      # makes the load a no-op and the second read returns the same error,
      # which is the price of the cheaper hit path.
      @spec load_and_retry(
              Localize.Locale.Provider.locale(),
              list(),
              module(),
              Keyword.t(),
              boolean(),
              atom() | nil
            ) ::
              {:ok, term()} | {:error, term()}
      defp load_and_retry(locale, keys, provider, options, fallback?, default_fallback_id) do
        with :ok <- load_and_store(locale, provider: provider) do
          case provider.get(locale, keys, options) do
            {:ok, _} = ok ->
              transformed(ok, locale, keys, options, provider)

            {:error, _} = error ->
              try_fallbacks(
                error,
                locale,
                keys,
                provider,
                options,
                fallback?,
                default_fallback_id
              )
          end
        end
      end

      # Dispatch table for the `:fallback` and `:fallback_to_default`
      # option combinations. The clause heads encode the policy so the
      # bodies stay one or two lines each; the hot success path in `get/3`
      # never reaches this function.

      # Parent-chain walk requested. Walk, then maybe try the default
      # locale if the walk also misses.
      defp try_fallbacks(
             {:error, %Localize.ItemNotFoundError{}},
             locale,
             keys,
             provider,
             options,
             true,
             default_fallback_id
           ) do
        locale
        |> fallback_through_parents(keys, provider, options)
        |> maybe_fallback_to_default(locale, default_fallback_id, keys, provider, options)
      end

      # No parent walk, but `:fallback_to_default` is set — try the
      # default locale directly.
      defp try_fallbacks(
             {:error, %Localize.ItemNotFoundError{}},
             locale,
             keys,
             provider,
             options,
             false,
             default_fallback_id
           )
           when not is_nil(default_fallback_id) do
        try_default_locale(locale, default_fallback_id, keys, provider, options)
      end

      # Either a non-`ItemNotFoundError` (load failure, etc.) or
      # `ItemNotFoundError` with no fallback options enabled — propagate
      # the error unchanged.
      defp try_fallbacks({:error, _} = error, _locale, _keys, _provider, _options, _fb, _df_id) do
        error
      end

      # Final step after a parent-chain walk: only try the default locale
      # when the walk produced a not-found AND a default-fallback id is
      # set. Any other walk outcome (success, load error) propagates.
      defp maybe_fallback_to_default(
             {:error, %Localize.ItemNotFoundError{}},
             locale,
             default_fallback_id,
             keys,
             provider,
             options
           )
           when not is_nil(default_fallback_id) do
        try_default_locale(locale, default_fallback_id, keys, provider, options)
      end

      defp maybe_fallback_to_default(result, _locale, _df_id, _keys, _provider, _options) do
        result
      end
    end
  end

  # The `:fallback_to_default` option, resolved to a locale id.
  defp default_locale_definitions do
    quote do
      # Resolve the `:fallback_to_default` option to a locale id atom (or
      # nil when the option is disabled). Strings and atoms are run through
      # `Localize.validate_locale/1`, which performs no provider key-path
      # lookups, so this cannot recurse back into `get/3`.
      @spec resolve_default_fallback(boolean() | atom() | String.t() | Localize.LanguageTag.t()) ::
              {:ok, atom() | nil} | {:error, Exception.t()}
      defp resolve_default_fallback(false) do
        {:ok, nil}
      end

      defp resolve_default_fallback(true) do
        matched_locale_id_from(Localize.default_locale())
      end

      defp resolve_default_fallback(locale) do
        with {:ok, tag} <- Localize.validate_locale(locale) do
          matched_locale_id_from(tag)
        end
      end
    end
  end

  # The read from the default locale itself.
  defp default_read_definitions do
    quote do
      # Try the resolved fallback locale as a final step. Returns an
      # ItemNotFoundError referencing the *original* locale so callers see a
      # consistent error identity regardless of which locale was actually
      # visited last. Load errors against the fallback locale propagate.
      @spec try_default_locale(
              Localize.Locale.Provider.locale(),
              atom(),
              list(),
              module(),
              Keyword.t()
            ) ::
              {:ok, term()} | {:error, term()}
      defp try_default_locale(original_locale, fallback_id, keys, provider, options) do
        with {:ok, original_id} <- data_load_locale_id(original_locale) do
          if fallback_id == original_id do
            {:error, Localize.ItemNotFoundError.exception(locale: original_id, keys: keys)}
          else
            get_from_default_locale(fallback_id, original_id, keys, provider, options)
          end
        end
      end

      # Load the fallback locale and read `keys` from it, rewriting any
      # not-found error to reference the originally requested locale.
      @spec get_from_default_locale(atom(), atom(), list(), module(), Keyword.t()) ::
              {:ok, term()} | {:error, term()}
      defp get_from_default_locale(fallback_id, original_id, keys, provider, options) do
        with :ok <- load_and_store(fallback_id, provider: provider) do
          fallback_id
          |> provider.get(keys, options)
          |> transformed(fallback_id, keys, options, provider)
          |> default_locale_result(original_id, keys)
        end
      end

      defp default_locale_result({:ok, _} = ok, _original_id, _keys) do
        ok
      end

      defp default_locale_result({:error, %Localize.ItemNotFoundError{}}, original_id, keys) do
        {:error, Localize.ItemNotFoundError.exception(locale: original_id, keys: keys)}
      end

      defp default_locale_result({:error, _} = error, _original_id, _keys) do
        error
      end
    end
  end

  # The walk through the locale's parents.
  defp parent_definitions do
    quote do
      # Look `keys` up in each locale the data inherits from, nearest first.
      # Each is loaded through the same provider before being read. The
      # not-found error returned at the end references the originally requested
      # locale, not the deepest parent walked.
      @spec fallback_through_parents(
              Localize.Locale.Provider.locale(),
              list(),
              module(),
              Keyword.t()
            ) ::
              {:ok, term()} | {:error, term()}
      defp fallback_through_parents(original_locale, keys, provider, options) do
        with {:ok, original_id} <- data_load_locale_id(original_locale) do
          original_id
          |> data_parents()
          |> find_in_parents(original_id, keys, provider, options)
        end
      end

      defp find_in_parents([], original_id, keys, _provider, _options) do
        {:error, Localize.ItemNotFoundError.exception(locale: original_id, keys: keys)}
      end

      defp find_in_parents([parent_id | rest], original_id, keys, provider, options) do
        with :ok <- load_and_store(parent_id, provider: provider) do
          case provider.get(parent_id, keys, options) do
            {:error, %Localize.ItemNotFoundError{}} ->
              find_in_parents(rest, original_id, keys, provider, options)

            result ->
              transformed(result, parent_id, keys, options, provider)
          end
        end
      end
    end
  end

  defp transformed_definitions(transformer) do
    quote do
      # The value a successful read returns, passed through the transformer
      # with the id of the locale whose data it is.
      if unquote(transformer) do
        unquote(transformer_definitions(transformer))
        unquote(transformed_locale_id_definitions())
      else
        unquote(untransformed_definitions())
      end
    end
  end

  defp transformer_definitions(transformer) do
    quote do
      # The transformer is the host application's module, compiled after
      # Localize, so it is undefined while Localize compiles.
      @compile {:no_warn_undefined, unquote(transformer)}

      defp transformed({:ok, value}, locale, keys, options, provider) do
        locale_id = transformed_locale_id(locale, provider)
        {:ok, unquote(transformer).transform(locale_id, keys, options, value)}
      end

      defp transformed(error, _locale, _keys, _options, _provider) do
        error
      end
    end
  end

  defp transformed_locale_id_definitions do
    quote do
      # The data names the locale it is, which is not the locale read when
      # the provider served it from a fallback, such as `en` for a `fr`
      # whose data could not be loaded.
      defp transformed_locale_id(locale, provider) do
        case provider.get(locale, [:name], []) do
          {:ok, locale_id} when is_atom(locale_id) and not is_nil(locale_id) -> locale_id
          _no_name -> requested_locale_id(locale)
        end
      end

      # A validated tag carries the id; anything else the provider read
      # successfully resolves to one, as the provider resolved it.
      defp requested_locale_id(%Localize.LanguageTag{matched_locale_id: locale_id})
           when not is_nil(locale_id) do
        locale_id
      end

      defp requested_locale_id(locale) do
        case data_load_locale_id(locale) do
          {:ok, locale_id} -> locale_id
          {:error, _exception} -> locale
        end
      end
    end
  end

  defp untransformed_definitions do
    quote do
      @compile {:inline, transformed: 5}

      defp transformed(result, _locale, _keys, _options, _provider) do
        result
      end
    end
  end
end
