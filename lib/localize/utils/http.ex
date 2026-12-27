defmodule Localize.Utils.Http do
  # Supports securely downloading HTTPS content.
  #
  # This module provides HTTP GET functionality using the built-in `:httpc`
  # client with certificate verification enabled by default. It follows
  # the [erlef security guidelines](https://erlef.github.io/security-wg/secure_coding_and_deployment_hardening/ssl)
  # for secure TLS connections.
  #
  # The primary public API consists of:
  #
  # * `get/2` - download content from a URL, returning the body on success.
  #
  # * `get_with_headers/2` - download content from a URL, returning both
  #   headers and body on success.
  #
  # * `certificate_locations/0` - return the list of possible certificate
  #   store locations.
  #
  @moduledoc false

  require Logger

  @localize_unsafe_https "LOCALIZE_UNSAFE_HTTPS"
  @default_timeout "120000"
  @default_connection_timeout "60000"

  # Maximum response body size accepted by `get/2` / `get_with_headers/2`.
  # The largest legitimate locale ETF on the CDN is well under 5 MB; the
  # default cap leaves generous headroom while preventing a malicious
  # or compromised CDN from feeding a multi-gigabyte body that would
  # OOM the BEAM. Override with `config :localize, :max_http_body_bytes,
  # n` or pass `:max_body_bytes` as a per-call option.
  @default_max_http_body_bytes 50 * 1024 * 1024

  # Persistent-term key used to suppress repeated warnings when peer
  # verification has been disabled via `LOCALIZE_UNSAFE_HTTPS`.
  @unsafe_https_warned_key {__MODULE__, :unsafe_https_warned}

  # All Localize downloads run in a dedicated `:httpc` profile. Proxy
  # settings are per-profile *global* state in `:httpc`; using our own
  # profile means a configured proxy never leaks into (or from) the
  # host application's default profile, and the profile can be
  # restarted to clear a previously-set proxy.
  @httpc_profile :localize

  # Server errors, a request the server timed out or throttled, and a
  # connection that failed or dropped are worth another attempt. Anything
  # else will fail the same way again: a 404 means the object is absent
  # for this version, and an unknown host stays unknown.
  @retryable_statuses [408, 429, 500, 502, 503, 504]

  @default_retries 3

  @default_retry_delay 500

  @max_retry_delay 8_000

  # What the log shows in place of a query or a password.
  @redacted "[redacted]"

  # The shortest value of a query taken for a secret. Replacing a shorter one,
  # as the "1" of "page=1", would only garble the text it is found in.
  @min_secret_bytes 4

  @malformed_escape ~r/%(?![0-9a-fA-F]{2})/

  # `:inet6fb4` tries IPv6 and falls back to IPv4, but a host that
  # advertises IPv6 without a working route only falls back after the
  # connection timeout. `:inet` and `:inet6` pin one family.
  @ip_families [:inet6fb4, :inet, :inet6]

  @static_certificate_locations [
    # Debian/Ubuntu/Gentoo etc.
    "/etc/ssl/certs/ca-certificates.crt",

    # Fedora/RHEL 6
    "/etc/pki/tls/certs/ca-bundle.crt",

    # OpenSUSE
    "/etc/ssl/ca-bundle.pem",

    # OpenELEC
    "/etc/pki/tls/cacert.pem",

    # CentOS/RHEL 7
    "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem",

    # OpenSSL on MacOS
    "/usr/local/etc/openssl/cert.pem",

    # MacOS & Alpine Linux
    "/etc/ssl/cert.pem"
  ]

  @ca_trust_key {__MODULE__, :ca_trust_option}

  @doc """
  Securely download HTTPS content from a URL.

  This function uses the built-in `:httpc` client but enables certificate
  verification which is not enabled by `:httpc` by default.

  See also https://erlef.github.io/security-wg/secure_coding_and_deployment_hardening/ssl

  ### Arguments

  * `url` is a binary URL or a `{url, list_of_headers}` tuple. If
    provided the headers are a list of `{'header_name', 'header_value'}`
    tuples. Note that the name and value are both charlists, not
    strings.

  * `options` is a keyword list of options.

  ### Options

  * `:verify_peer` is a boolean value indicating if peer verification
    should be done for this request. The default is `true` in which case
    the default `:ssl` options follow the
    [erlef guidelines](https://erlef.github.io/security-wg/secure_coding_and_deployment_hardening/ssl).

  * `:timeout` is the number of milliseconds available for the request
    to complete. The default is #{inspect(@default_timeout)}. This option
    may also be set with the `LOCALIZE_HTTP_TIMEOUT` environment variable.

  * `:connection_timeout` is the number of milliseconds available for a
    connection to be established to the remote host. The default is
    #{inspect(@default_connection_timeout)}. This option may also be set
    with the `LOCALIZE_HTTP_CONNECTION_TIMEOUT` environment variable.

  * `:retries` is how many times a failure worth retrying is tried again: a
    408, 429, 500, 502, 503 or 504 response, a timeout, or a connection that
    failed or dropped. Each retry waits twice as long as the last, starting
    from `:retry_delay`, plus jitter. Any other failure, such as a 404, is
    returned at once. The default is 3, or `config :localize, :http_retries`;
    `0` makes a single attempt.

  * `:retry_delay` is the delay in milliseconds before the first retry,
    capped at 8000 as it doubles. The default is 500, or
    `config :localize, :http_retry_delay`.

  * `:ip_family` is `:inet6fb4`, trying IPv6 before falling back to IPv4,
    or `:inet` or `:inet6` to use one family. A host that advertises IPv6
    without a working route falls back only after the connection timeout,
    which `:inet` avoids. The default is `:inet6fb4`, or
    `config :localize, :http_ip_family`.

  ### Returns

  * `{:ok, body}` if the return is successful.

  * `{:not_modified, headers}` if the request would result in returning
    the same results as one matching an etag.

  * `{:error, error}` if the download is unsuccessful after any retries.
    Each retried failure is logged as a warning and the last as an error,
    with the URL but not its query or user info.

  ### Unsafe HTTPS

  If the environment variable `LOCALIZE_UNSAFE_HTTPS` is set to anything
  other than `"FALSE"`, `"false"`, `"nil"` or `"NIL"` then no peer
  verification of certificates is performed. Setting this variable is
  not recommended but may be required where peer verification fails for
  unidentified reasons.

  ### Certificate stores

  In order to keep dependencies to a minimum, `get/2` attempts to locate
  an already installed certificate store. It will try to locate a store
  in the following order which is intended to satisfy most host systems.
  The certificate store is expected to be a path name on the host system.

  ```elixir
  # A certificate store configured by the developer
  Application.get_env(:localize, :cacertfile)

  # Populated if hex package `CAStore` is configured
  CAStore.file_path()

  # Populated if hex package `certifi` is configured
  :certifi.cacertfile()

  # Debian/Ubuntu/Gentoo etc.
  "/etc/ssl/certs/ca-certificates.crt"

  # Fedora/RHEL 6
  "/etc/pki/tls/certs/ca-bundle.crt"

  # OpenSUSE
  "/etc/ssl/ca-bundle.pem"

  # OpenELEC
  "/etc/pki/tls/cacert.pem"

  # CentOS/RHEL 7
  "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem"

  # OpenSSL on MacOS
  "/usr/local/etc/openssl/cert.pem"

  # MacOS & Alpine Linux
  "/etc/ssl/cert.pem"
  ```

  """
  @spec get(String.t() | {String.t(), list()}, options :: keyword()) ::
          {:ok, binary()} | {:not_modified, any()} | {:error, any()}

  def get(url, options \\ [])

  def get(url, options) when is_binary(url) and is_list(options) do
    case get_with_headers(url, options) do
      {:ok, _headers, body} -> {:ok, body}
      other -> other
    end
  end

  def get({url, headers}, options)
      when is_binary(url) and is_list(headers) and is_list(options) do
    case get_with_headers({url, headers}, options) do
      {:ok, _headers, body} -> {:ok, body}
      other -> other
    end
  end

  @doc """
  Securely download HTTPS content from a URL, returning headers and body.

  This function uses the built-in `:httpc` client but enables certificate
  verification which is not enabled by `:httpc` by default.

  See also https://erlef.github.io/security-wg/secure_coding_and_deployment_hardening/ssl

  ### Arguments

  * `url` is a binary URL or a `{url, list_of_headers}` tuple. If
    provided the headers are a list of `{'header_name', 'header_value'}`
    tuples. Note that the name and value are both charlists, not
    strings.

  * `options` is a keyword list of options.

  ### Options

  * `:verify_peer` is a boolean value indicating if peer verification
    should be done for this request. The default is `true` in which case
    the default `:ssl` options follow the
    [erlef guidelines](https://erlef.github.io/security-wg/secure_coding_and_deployment_hardening/ssl).

  * `:timeout` is the number of milliseconds available for the request
    to complete. The default is #{inspect(@default_timeout)}. This option
    may also be set with the `LOCALIZE_HTTP_TIMEOUT` environment variable.

  * `:connection_timeout` is the number of milliseconds available for a
    connection to be established to the remote host. The default is
    #{inspect(@default_connection_timeout)}. This option may also be set
    with the `LOCALIZE_HTTP_CONNECTION_TIMEOUT` environment variable.

  * `:retries` is how many times a failure worth retrying is tried again: a
    408, 429, 500, 502, 503 or 504 response, a timeout, or a connection that
    failed or dropped. Each retry waits twice as long as the last, starting
    from `:retry_delay`, plus jitter. Any other failure, such as a 404, is
    returned at once. The default is 3, or `config :localize, :http_retries`;
    `0` makes a single attempt.

  * `:retry_delay` is the delay in milliseconds before the first retry,
    capped at 8000 as it doubles. The default is 500, or
    `config :localize, :http_retry_delay`.

  * `:ip_family` is `:inet6fb4`, trying IPv6 before falling back to IPv4,
    or `:inet` or `:inet6` to use one family. A host that advertises IPv6
    without a working route falls back only after the connection timeout,
    which `:inet` avoids. The default is `:inet6fb4`, or
    `config :localize, :http_ip_family`.

  * `:https_proxy` is the URL of an HTTPS proxy to be used. The
    default is `nil`.

  ### Returns

  * `{:ok, headers, body}` if the return is successful.

  * `{:not_modified, headers}` if the request would result in returning
    the same results as one matching an etag.

  * `{:error, error}` if the download is unsuccessful after any retries.
    Each retried failure is logged as a warning and the last as an error,
    with the URL but not its query or user info.

  ### HTTPS Proxy

  `Localize.Utils.Http.get_with_headers/2` will look for a proxy URL in
  the following locations in the order presented:

  * `options[:https_proxy]`

  * Localize compile-time configuration under the
    key `:localize[:https_proxy]`.

  * The environment variable `HTTPS_PROXY`.

  * The environment variable `https_proxy`.

  """
  @spec get_with_headers(String.t() | {String.t(), list()}, options :: keyword()) ::
          {:ok, list(), binary()} | {:not_modified, any()} | {:error, any()}

  def get_with_headers(request, options \\ [])

  def get_with_headers(url, options) when is_binary(url) do
    get_with_headers({url, []}, options)
  end

  def get_with_headers({url, headers}, options)
      when is_binary(url) and is_list(headers) and is_list(options) do
    hostname = String.to_charlist(URI.parse(url).host)
    url = String.to_charlist(url)
    http_options = http_options(hostname, options)
    ip_family = ip_family(options)

    case proxy_configuration(https_proxy(options)) do
      {:invalid, _invalid_proxy} ->
        # The value may hold a password, and one that is not a URL does not
        # say where, so none of it is logged.
        Logger.warning(
          "https_proxy was set to an invalid value, which is not shown since it can " <>
            "hold a password. Expected a URL such as \"http://proxy.example.com:8080\"."
        )

        :ok = configure_proxy(:no_proxy, ip_family)

      configuration ->
        :ok = configure_proxy(configuration, ip_family)
    end

    request_with_retries({url, headers}, http_options, options, 0, retries(options))
  end

  # The CDN reports brief internal errors that a client is expected to
  # retry, and a single attempt turned each one into a failure for the
  # user. A failure worth retrying is tried again after an exponential
  # backoff with jitter; one that will not change — a 404, an unknown
  # host, an oversized body — fails at once. Only the last failure is an
  # error in the log; the ones retried are warnings.
  defp request_with_retries(request, http_options, options, attempt, retries) do
    case request_once(request, http_options, options) do
      {:failed, reason, description} ->
        if attempt < retries and retryable?(reason) do
          delay = retry_delay(attempt, options)

          Logger.warning(
            "#{description} Retrying in #{delay}ms (attempt #{attempt + 2} of #{retries + 1})."
          )

          Process.sleep(delay)
          request_with_retries(request, http_options, options, attempt + 1, retries)
        else
          Logger.error(description)
          {:error, reason}
        end

      outcome ->
        outcome
    end
  end

  # One branch per :httpc response or error shape. A failure comes back
  # with the reason the caller sees and a description for the log.
  # credo:disable-for-next-line Credo.Check.Refactor.CyclomaticComplexity
  defp request_once({url, _headers} = request, http_options, options) do
    log_url = loggable_url(url)

    case :httpc.request(:get, request, http_options, [body_format: :binary], @httpc_profile) do
      {:ok, {{_version, 200, _}, headers, body}} ->
        case enforce_body_cap(body, options) do
          :ok ->
            {:ok, headers, body}

          {:too_large, cap} ->
            {:failed, :response_too_large,
             "Refusing oversized HTTP response from #{log_url}: " <>
               "#{byte_size(body)} bytes exceeds the cap of #{cap} bytes."}
        end

      {:ok, {{_version, 304, _}, headers, _body}} ->
        {:not_modified, headers}

      # The reason phrase is the server's own text, which can repeat a key it
      # refused, so the status alone is logged.
      {_, {{_version, code, _reason_phrase}, _headers, _body}} ->
        {:failed, code, "Failed to download #{log_url}. HTTP Error: (#{code})"}

      {:error, {:failed_connect, [{:to_address, {host, _port}} | attempts]} = reason} ->
        failed_connect(reason, host, List.last(attempts), log_url, http_options)

      {:error, :timeout} ->
        {:failed, :timeout,
         "Timeout downloading from #{inspect(log_url)}. " <>
           "Request exceeded #{http_options[:timeout]}ms."}

      {:error, other} ->
        {:failed, other,
         "Failed to download #{inspect(log_url)}. Error #{loggable_term(other, url)}"}
    end
  end

  @doc false
  # A URL as a log or an error may show it. A query can hold an API key, as
  # the app id of Open Exchange Rates does, and the user info a password.
  @spec loggable_url(String.t() | charlist()) :: String.t()
  def loggable_url(url) do
    uri = parse_url(url)
    URI.to_string(%{uri | userinfo: nil, authority: nil, query: nil, fragment: nil})
  end

  @doc false
  # A term as a log or an error may show it. `:httpc` can put the URL, or a
  # part of it, in the reason of an unexpected failure, and a proxy can put it
  # in its answer.
  @spec loggable_term(term(), String.t() | charlist()) :: String.t()
  def loggable_term(term, url) do
    url
    |> secrets()
    |> Enum.reduce(inspect(term), &String.replace(&2, &1, @redacted))
  end

  # The longest first, so that a part is not replaced inside the whole.
  defp secrets(url) do
    %URI{query: query, userinfo: userinfo} = parse_url(url)

    values =
      query
      |> split("&", :infinity)
      |> Enum.flat_map(&split(&1, "=", 2))
      |> Enum.concat(split(userinfo, ":", 2))

    [query, userinfo | values ++ Enum.map(values, &unescaped/1)]
    |> Enum.reject(&(is_nil(&1) or byte_size(&1) < @min_secret_bytes))
    |> Enum.uniq()
    |> Enum.sort_by(&byte_size/1, :desc)
  end

  defp split(nil, _separator, _parts) do
    []
  end

  defp split(text, separator, parts) do
    String.split(text, separator, parts: parts)
  end

  # `URI.decode_www_form/1` raises for an escape that is not one.
  defp unescaped(value) do
    if String.match?(value, @malformed_escape) do
      value
    else
      URI.decode_www_form(value)
    end
  end

  defp parse_url(url) do
    url
    |> Kernel.to_string()
    |> URI.parse()
  end

  # `:httpc` lists the address and then each attempt: one under `:inet` or
  # `:inet6`, two under `:inet6fb4`, the IPv4 fallback last. The last
  # attempt says how the connection finally failed.
  defp failed_connect(_reason, host, {_family, _options, :timeout}, log_url, http_options) do
    {:failed, :connection_timeout,
     "Timeout connecting to #{inspect(host)} to download #{inspect(log_url)}. " <>
       "Connection time exceeded #{http_options[:connect_timeout]}ms."}
  end

  defp failed_connect(_reason, host, {_family, _options, :nxdomain}, log_url, _http_options) do
    {:failed, :nxdomain,
     "Failed to resolve host #{inspect(host)} to download #{inspect(log_url)}"}
  end

  defp failed_connect(reason, _host, _last_attempt, log_url, _http_options) do
    {:failed, reason, "Failed to download #{inspect(log_url)}. Error #{inspect(reason)}"}
  end

  defp retryable?(status) when is_integer(status) do
    status in @retryable_statuses
  end

  defp retryable?(:connection_timeout) do
    true
  end

  defp retryable?(:timeout) do
    true
  end

  defp retryable?(:socket_closed_remotely) do
    true
  end

  defp retryable?({:failed_connect, [_address | _attempts]}) do
    true
  end

  # `:httpc` ends a connection the server closed mid-body with
  # `{:shutdown, :server_closed}`, and one it could not reuse with
  # `{:shutdown, {:keepalive_failed, _}}` or `{:shutdown,
  # {:pipeline_failed, _}}`: each a dropped connection that a new one
  # usually gets past. Another `{:shutdown, _}`, such as a crash in
  # `:httpc`'s own handler, is not retried.
  defp retryable?({:shutdown, :server_closed}) do
    true
  end

  defp retryable?({:shutdown, {connection_failure, _reason}})
       when connection_failure in [:keepalive_failed, :pipeline_failed] do
    true
  end

  defp retryable?(_final) do
    false
  end

  defp retries(options) do
    case Keyword.get(options, :retries, Application.get_env(:localize, :http_retries)) do
      retries when is_integer(retries) and retries >= 0 -> retries
      _unset_or_invalid -> @default_retries
    end
  end

  # Exponential backoff from the base delay, capped, with up to one base
  # delay of jitter so that clients retrying together spread out. The
  # jitter is drawn from a random state of its own, since `:rand`'s
  # implicit state lives in the caller's process dictionary.
  defp retry_delay(attempt, options) do
    base =
      case Keyword.get(options, :retry_delay, Application.get_env(:localize, :http_retry_delay)) do
        delay when is_integer(delay) and delay >= 0 -> delay
        _unset_or_invalid -> @default_retry_delay
      end

    {jitter, _random_state} = :rand.uniform_s(base + 1, :rand.seed_s(:exsss))
    min(base * Integer.pow(2, attempt), @max_retry_delay) + jitter - 1
  end

  defp ip_family(options) do
    case Keyword.get(options, :ip_family, Application.get_env(:localize, :http_ip_family)) do
      nil ->
        :inet6fb4

      family when family in @ip_families ->
        family

      invalid ->
        Logger.warning(
          "Localize.Utils.Http: ip_family must be one of #{inspect(@ip_families)}, " <>
            "found #{inspect(invalid)}. Using :inet6fb4."
        )

        :inet6fb4
    end
  end

  @doc """
  Return the dynamically discovered certificate file locations.

  These include application configuration and optional hex packages
  such as `CAStore` and `certifi`.

  ### Returns

  * A list of file path strings for discovered certificate locations.

  """
  @spec dynamic_certificate_locations() :: [String.t()]
  def dynamic_certificate_locations do
    [
      # Configured cacertfile
      Application.get_env(:localize, :cacertfile),

      # Populated if hex package CAStore is configured. CAStore is an
      # optional dep; a direct call warns when the package is absent.
      if Code.ensure_loaded?(CAStore) do
        # credo:disable-for-next-line Credo.Check.Refactor.Apply
        apply(CAStore, :file_path, [])
      end,

      # Populated if hex package certifi is configured. :certifi is an
      # optional dep; a direct call warns when the package is absent.
      if Code.ensure_loaded?(:certifi) do
        # credo:disable-for-next-line Credo.Check.Refactor.Apply
        apply(:certifi, :cacertfile, []) |> List.to_string()
      end
    ]
    |> Enum.reject(&is_nil/1)
  end

  @doc """
  Return all possible locations of a certificate file.

  Returns dynamically discovered locations followed by well-known
  static locations on common operating systems.

  ### Returns

  * A list of file path strings for all candidate certificate locations.

  """
  @spec certificate_locations() :: [String.t()]
  def certificate_locations do
    dynamic_certificate_locations() ++ @static_certificate_locations
  end

  @doc false
  @spec certificate_store() :: String.t() | no_return()
  def certificate_store do
    certificate_locations()
    |> Enum.find(&File.exists?/1)
    |> raise_if_no_cacertfile!()
  end

  defp raise_if_no_cacertfile!(nil) do
    raise Localize.NoCertificateStoreError.exception(searched: certificate_locations())
  end

  defp raise_if_no_cacertfile!(file) do
    file
  end

  @doc """
  Resolve the trust source to hand to `:ssl` for peer verification.

  Returns an SSL option pair — either `{:cacerts, list}` carrying
  DER-encoded certs from the platform trust store, or
  `{:cacertfile, path}` pointing at a PEM bundle on disk. The result
  is resolved once and cached in `:persistent_term`.

  Precedence:

  * an explicit `config :localize, cacertfile: path`,

  * `:public_key.cacerts_get/0`,

  * the `CAStore` hex package, if installed,

  * the `:certifi` hex package, if installed,

  * a well-known Unix file path that exists on disk.

  Raises `Localize.NoCertificateStoreError` if none of these yield a
  usable trust source.

  """
  @spec ca_trust_option() ::
          {:cacerts, [:public_key.combined_cert()]}
          | {:cacertfile, String.t()}
          | no_return()
  def ca_trust_option do
    case :persistent_term.get(@ca_trust_key, :__not_resolved__) do
      :__not_resolved__ ->
        option = resolve_ca_trust_option()
        :persistent_term.put(@ca_trust_key, option)
        option

      option ->
        option
    end
  end

  @doc false
  @spec resolve_ca_trust_option() ::
          {:cacerts, [:public_key.combined_cert()]}
          | {:cacertfile, String.t()}
          | no_return()
  def resolve_ca_trust_option do
    with :continue <- configured_cacertfile(),
         :continue <- otp_cacerts(),
         :continue <- castore_cacertfile(),
         :continue <- certifi_cacertfile(),
         :continue <- static_cacertfile() do
      raise Localize.NoCertificateStoreError.exception(searched: certificate_locations())
    end
  end

  defp configured_cacertfile do
    case Application.get_env(:localize, :cacertfile) do
      nil -> :continue
      file when is_binary(file) -> {:cacertfile, file}
    end
  end

  # `:public_key.cacerts_get/0` returns the platform-native trust list
  # (Windows store on Windows, system keychain on macOS, and a
  # well-known PEM bundle on Linux). It raises `:enoent` rather than
  # returning an empty list when no source can be loaded, and
  # `:public_key.cacerts_load/0`, which reports that as an error, would
  # replace certificates the application loaded itself, so it runs in a
  # process of its own. Both cases fall through.
  defp otp_cacerts do
    case Localize.Utils.Helpers.run_isolated(&:public_key.cacerts_get/0) do
      {:ok, [_ | _] = cacerts} -> {:cacerts, cacerts}
      {:ok, []} -> :continue
      {:error, _exception} -> :continue
    end
  end

  defp castore_cacertfile do
    if Code.ensure_loaded?(CAStore) do
      # CAStore is an optional dep; a direct call warns when absent.
      # credo:disable-for-next-line Credo.Check.Refactor.Apply
      {:cacertfile, apply(CAStore, :file_path, [])}
    else
      :continue
    end
  end

  defp certifi_cacertfile do
    if Code.ensure_loaded?(:certifi) do
      # :certifi is an optional dep; a direct call warns when absent.
      # credo:disable-for-next-line Credo.Check.Refactor.Apply
      {:cacertfile, apply(:certifi, :cacertfile, []) |> List.to_string()}
    else
      :continue
    end
  end

  defp static_cacertfile do
    case Enum.find(@static_certificate_locations, &File.exists?/1) do
      nil -> :continue
      file -> {:cacertfile, file}
    end
  end

  defp http_options(hostname, options) do
    default_timeout =
      "LOCALIZE_HTTP_TIMEOUT"
      |> System.get_env(@default_timeout)
      |> String.to_integer()

    default_connection_timeout =
      "LOCALIZE_HTTP_CONNECTION_TIMEOUT"
      |> System.get_env(@default_connection_timeout)
      |> String.to_integer()

    verify_peer? = Keyword.get(options, :verify_peer, true)
    ssl_options = https_ssl_options(hostname, verify_peer?)
    timeout = Keyword.get(options, :timeout, default_timeout)
    connection_timeout = Keyword.get(options, :connection_timeout, default_connection_timeout)

    # autoredirect is disabled because every URL this module fetches is a
    # fully-known, versioned CDN location. A redirect response can only
    # send the download to a host we did not choose, so it is always
    # refused rather than followed.
    [
      timeout: timeout,
      connect_timeout: connection_timeout,
      ssl: ssl_options,
      autoredirect: false
    ]
  end

  defp https_ssl_options(hostname, verify_peer?) do
    if secure_ssl?() and verify_peer? do
      [
        ca_trust_option(),
        verify: :verify_peer,
        depth: 4,
        ciphers: preferred_ciphers(),
        versions: protocol_versions(),
        eccs: preferred_eccs(),
        reuse_sessions: true,
        server_name_indication: hostname,
        secure_renegotiate: true,
        customize_hostname_check: [
          match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
        ]
      ]
    else
      warn_unsafe_https_once()

      [
        verify: :verify_none,
        server_name_indication: hostname,
        secure_renegotiate: true,
        reuse_sessions: true,
        versions: protocol_versions(),
        ciphers: preferred_ciphers()
      ]
    end
  end

  # Emit a single Logger.warning per BEAM lifetime when peer
  # verification has been disabled. The first call records itself with
  # `Localize.WarnOnce` so subsequent calls are silent — without the
  # one-shot the warning would spam the log on every download.
  # Operators see the policy downgrade in their logs and can choose
  # to investigate, while the volume stays manageable.
  defp warn_unsafe_https_once do
    if Localize.WarnOnce.first?(@unsafe_https_warned_key) do
      Logger.warning(
        "Localize.Utils.Http: peer certificate verification is DISABLED " <>
          "(LOCALIZE_UNSAFE_HTTPS is set). HTTPS connections are vulnerable " <>
          "to man-in-the-middle attacks. This setting is intended for " <>
          "development behind corporate proxies with self-signed certificates; " <>
          "remove it in production."
      )
    end
  end

  # Enforce a per-call upper bound on response body size. The default
  # is 50 MB (configurable via `:max_http_body_bytes` app env or
  # per-call `:max_body_bytes` option). Without this cap a malicious
  # or compromised CDN could feed an arbitrarily-large response and
  # OOM the BEAM — `:httpc` reads the entire body into memory.
  defp enforce_body_cap(body, options) when is_binary(body) do
    cap = Keyword.get(options, :max_body_bytes, max_http_body_bytes())

    if byte_size(body) > cap do
      {:too_large, cap}
    else
      :ok
    end
  end

  @doc false
  @spec max_http_body_bytes() :: pos_integer()
  def max_http_body_bytes do
    Application.get_env(:localize, :max_http_body_bytes, @default_max_http_body_bytes)
  end

  defp preferred_ciphers do
    preferred_ciphers = [
      # Cipher suites (TLS 1.3)
      %{cipher: :aes_128_gcm, key_exchange: :any, mac: :aead, prf: :sha256},
      %{cipher: :aes_256_gcm, key_exchange: :any, mac: :aead, prf: :sha384},
      %{cipher: :chacha20_poly1305, key_exchange: :any, mac: :aead, prf: :sha256},
      # Cipher suites (TLS 1.2)
      %{cipher: :aes_128_gcm, key_exchange: :ecdhe_ecdsa, mac: :aead, prf: :sha256},
      %{cipher: :aes_128_gcm, key_exchange: :ecdhe_rsa, mac: :aead, prf: :sha256},
      %{cipher: :aes_256_gcm, key_exchange: :ecdh_ecdsa, mac: :aead, prf: :sha384},
      %{cipher: :aes_256_gcm, key_exchange: :ecdh_rsa, mac: :aead, prf: :sha384},
      %{cipher: :chacha20_poly1305, key_exchange: :ecdhe_ecdsa, mac: :aead, prf: :sha256},
      %{cipher: :chacha20_poly1305, key_exchange: :ecdhe_rsa, mac: :aead, prf: :sha256},
      %{cipher: :aes_128_gcm, key_exchange: :dhe_rsa, mac: :aead, prf: :sha256},
      %{cipher: :aes_256_gcm, key_exchange: :dhe_rsa, mac: :aead, prf: :sha384}
    ]

    :ssl.filter_cipher_suites(preferred_ciphers, [])
  end

  defp protocol_versions do
    [:"tlsv1.2", :"tlsv1.3"]
  end

  defp preferred_eccs do
    preferred_eccs = [:secp256r1, :secp384r1]
    :ssl.eccs() -- (:ssl.eccs() -- preferred_eccs)
  end

  @doc false
  @spec secure_ssl?(String.t() | nil) :: boolean()
  def secure_ssl?(unsafe_https \\ System.get_env(@localize_unsafe_https)) do
    case unsafe_https do
      nil -> true
      "" -> true
      v when v in ~w(FALSE false nil NIL) -> true
      _ -> false
    end
  end

  defp https_proxy(options) do
    options[:https_proxy] ||
      Application.get_env(:localize, :https_proxy) ||
      System.get_env("HTTPS_PROXY") ||
      System.get_env("https_proxy")
  end

  @doc false
  # Parse a proxy URL (or its absence) into a proxy configuration.
  # Pure function — the seam used by tests to verify proxy resolution
  # without any network traffic.
  @spec proxy_configuration(String.t() | nil) ::
          {:proxy, {charlist(), pos_integer()}} | :no_proxy | {:invalid, String.t()}
  def proxy_configuration(nil) do
    :no_proxy
  end

  def proxy_configuration(proxy) when is_binary(proxy) do
    case URI.parse(proxy) do
      %{host: host, port: port} when is_binary(host) and host != "" and is_integer(port) ->
        {:proxy, {String.to_charlist(host), port}}

      _other ->
        {:invalid, proxy}
    end
  end

  @doc false
  # Apply a proxy configuration to an `:httpc` profile. The proxy is
  # set (or cleared) explicitly on *every* call so a proxy configured
  # for one download can never leak into a later proxy-less download
  # in the same BEAM.
  #
  # `:httpc.set_options/2` rejects the `{:undefined, []}` "no proxy"
  # default, so a previously-set proxy cannot be unset in place; the
  # profile is owned by Localize, so it is restarted instead, which
  # restores the default (proxy-less) options.
  @spec configure_proxy(
          {:proxy, {charlist(), pos_integer()}} | :no_proxy,
          atom(),
          atom()
        ) :: :ok
  def configure_proxy(configuration, ip_family, profile \\ @httpc_profile)

  def configure_proxy({:proxy, {host, port}}, ip_family, profile) do
    :ok = ensure_httpc_profile(profile)
    :ok = :httpc.set_options([https_proxy: {{host, port}, []}, ipfamily: ip_family], profile)
  end

  def configure_proxy(:no_proxy, ip_family, profile) do
    :ok = ensure_httpc_profile(profile)

    case :httpc.get_options([:https_proxy], profile) do
      {:ok, [https_proxy: {:undefined, _no_proxy_list}]} ->
        :ok

      _proxy_currently_set ->
        _ = :inets.stop(:httpc, profile)
        :ok = ensure_httpc_profile(profile)
    end

    :ok = :httpc.set_options([ipfamily: ip_family], profile)
  end

  defp ensure_httpc_profile(profile) do
    case :inets.start(:httpc, profile: profile) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end
  end
end
