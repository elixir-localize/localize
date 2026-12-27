defmodule Localize.Utils.HttpTest do
  @moduledoc """
  Covers HTTP utility helpers that can be tested without opening network
  connections.

  These tests do not exercise the Erlang httpc transport or external
  certificate stores.
  """

  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  doctest Localize.Utils.Http

  describe "secure_ssl?/1" do
    test "keeps verification enabled when unsafe HTTPS is unset" do
      assert Localize.Utils.Http.secure_ssl?(nil)
    end

    test "treats an empty string as unset (verification stays on)" do
      assert Localize.Utils.Http.secure_ssl?("")
    end

    test "keeps verification enabled for explicit false-ish tokens" do
      for value <- ~w(FALSE false nil NIL) do
        assert Localize.Utils.Http.secure_ssl?(value),
               "expected secure_ssl?(#{inspect(value)}) to be true"
      end
    end

    test "disables verification when set to a truthy value" do
      refute Localize.Utils.Http.secure_ssl?("true")
      refute Localize.Utils.Http.secure_ssl?("1")
      refute Localize.Utils.Http.secure_ssl?("yes")
    end
  end

  describe "max_http_body_bytes/0" do
    test "returns the default cap (50 MB) when unconfigured" do
      temporary_env(:max_http_body_bytes, nil)

      assert Localize.Utils.Http.max_http_body_bytes() == 50 * 1024 * 1024
    end

    test "honours an app-env override" do
      temporary_env(:max_http_body_bytes, 1_024)

      assert Localize.Utils.Http.max_http_body_bytes() == 1_024
    end
  end

  describe "certificate_locations/0" do
    test "ends with the well-known static locations" do
      locations = Localize.Utils.Http.certificate_locations()

      assert "/etc/ssl/cert.pem" in locations
      assert "/etc/ssl/certs/ca-certificates.crt" in locations
    end

    test "includes a configured :cacertfile ahead of the static locations" do
      temporary_env(:cacertfile, "/tmp/localize-http-test.pem")

      assert List.first(Localize.Utils.Http.dynamic_certificate_locations()) ==
               "/tmp/localize-http-test.pem"

      assert List.first(Localize.Utils.Http.certificate_locations()) ==
               "/tmp/localize-http-test.pem"
    end
  end

  describe "certificate_store/0" do
    @tag :tmp_dir
    test "returns the first candidate file that exists", %{tmp_dir: tmp_dir} do
      certificate_file = Path.join(tmp_dir, "fake-store.pem")
      File.write!(certificate_file, "not really a certificate")

      temporary_env(:cacertfile, certificate_file)

      assert Localize.Utils.Http.certificate_store() == certificate_file
    end
  end

  # These requests target a local port on which nothing listens, so
  # the connection is refused immediately without any external
  # network traffic. They exercise the request-building and error
  # normalization paths in `get_with_headers/2`.
  describe "get/2 and get_with_headers/2 error normalization" do
    test "a refused local connection returns a failed_connect error and logs" do
      {result, log} =
        with_log(fn ->
          Localize.Utils.Http.get("https://127.0.0.1:9/nothing.etf",
            connection_timeout: 2_000,
            timeout: 3_000,
            retries: 0
          )
        end)

      assert {:error, {:failed_connect, _details}} = result
      assert log =~ "Failed to download"
    end

    test "the {url, headers} tuple form takes charlist headers" do
      {result, _log} =
        with_log(fn ->
          Localize.Utils.Http.get_with_headers(
            {"https://127.0.0.1:9/nothing.etf", [{~c"accept", ~c"*/*"}]},
            connection_timeout: 2_000,
            timeout: 3_000,
            retries: 0
          )
        end)

      assert {:error, {:failed_connect, _details}} = result
    end

    test "an invalid https_proxy option logs a warning and continues" do
      {result, log} =
        with_log(fn ->
          Localize.Utils.Http.get_with_headers({"https://127.0.0.1:9/x", []},
            https_proxy: "not a url",
            connection_timeout: 2_000,
            timeout: 3_000,
            retries: 0
          )
        end)

      assert {:error, _reason} = result
      assert log =~ "https_proxy was set to an invalid value"
    end
  end

  # The query of an exchange rate URL holds the user's app id.
  describe "a secret in the URL" do
    alias Localize.Test.ScriptedHttpServer, as: Server

    @secret_path "/latest.json?app_id=s3cret#s3cret"

    defp log_of(url, options) do
      options = Keyword.merge([retries: 0, retry_delay: 0, ip_family: :inet], options)
      url = String.replace(url, "://", "://user:s3cret@")

      {result, log} = with_log(fn -> Localize.Utils.Http.get(url, options) end)

      assert {:error, _reason} = result
      refute log =~ "s3cret"
      refute log =~ "app_id"
      assert log =~ "/latest.json"
      log
    end

    test "is not logged for an HTTP error, nor for its retries" do
      server = Server.start([{503, [], ""}, {401, [], ""}], @secret_path)
      log = log_of(server.url, retries: 1)

      assert log =~ "HTTP Error: (503)"
      assert log =~ "Retrying in"
      assert log =~ "HTTP Error: (401)"
      assert [request, _] = Server.requests(server)
      assert request =~ "app_id=s3cret"
    end

    test "is not logged when the server repeats it in its answer" do
      server = Server.start([{"401 Invalid app_id s3cret", [], ""}], @secret_path)
      assert log_of(server.url, []) =~ "HTTP Error: (401)"
    end

    test "is not shown in a term that repeats a part of it" do
      url = "https://user:pa%24%24word@example.com/latest?app_id=s3cret&page=1&bad=%zz-bad"

      for secret <- ["s3cret", "pa%24%24word", "pa$$word", "%zz-bad", "app_id=s3cret&page=1"] do
        text = Localize.Utils.Http.loggable_term({:failed, 1, secret}, url)
        assert text =~ "[redacted]"
        refute text =~ secret
        assert text =~ "{:failed, 1, "
      end

      assert Localize.Utils.Http.loggable_term({:error, 1}, url) == "{:error, 1}"
      assert Localize.Utils.Http.loggable_url(url) == "https://example.com/latest"
    end

    test "is not logged for an oversized body" do
      server = Server.start([{200, [], String.duplicate("x", 100)}], @secret_path)
      assert log_of(server.url, max_body_bytes: 10) =~ "Refusing oversized HTTP response"
    end

    test "is not logged for a dropped connection" do
      server = Server.start([{:truncated, 200, "partial"}], @secret_path)
      assert log_of(server.url, []) =~ "server_closed"
    end

    test "is not logged for a refused connection" do
      assert log_of("https://127.0.0.1:9" <> @secret_path, []) =~ "econnrefused"
    end

    # The socket listens and never answers.
    test "is not logged for a timeout" do
      {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
      {:ok, port} = :inet.port(listen)

      assert log_of("http://127.0.0.1:#{port}" <> @secret_path, timeout: 100) =~
               "Timeout downloading"

      :gen_tcp.close(listen)
    end

    test "is not logged for a host that does not resolve" do
      assert log_of("http://no..such..host" <> @secret_path, []) =~ "no..such..host"
    end

    test "is not logged for an invalid proxy" do
      for proxy <- [
            "user:s3cret@proxy:8080",
            "http://user:s3cret@",
            "://user:s3c@s3cret@proxy",
            "127.0.0.1:8080:user:s3cret",
            "proxy.local:8080 user:s3cret"
          ] do
        {_result, log} =
          with_log(fn ->
            Localize.Utils.Http.get("https://127.0.0.1:9/x", https_proxy: proxy, retries: 0)
          end)

        assert log =~ "https_proxy was set to an invalid value"
        refute log =~ "s3c"
      end
    end
  end

  # A local server answers with scripted responses, so these exercise the
  # transport end to end without leaving the machine.
  describe "retries" do
    alias Localize.Test.ScriptedHttpServer, as: Server

    @quick [retry_delay: 0, ip_family: :inet]

    test "a server error is retried and the body that follows returned" do
      server = Server.start([{500, [], ""}, {200, [], "locale data"}])

      {result, log} = with_log(fn -> Localize.Utils.Http.get(server.url, @quick) end)

      assert result == {:ok, "locale data"}
      assert [_, _] = Server.requests(server)
      assert log =~ "HTTP Error: (500)"
      assert log =~ "Retrying in"
    end

    # The server closing the connection before the whole body arrives is
    # `{:shutdown, :server_closed}` from `:httpc`, a dropped connection
    # that a second request usually gets past.
    test "a connection the server closes mid-body is retried" do
      server = Server.start([{:truncated, 200, "partial"}, {200, [], "locale data"}])

      {result, log} = with_log(fn -> Localize.Utils.Http.get(server.url, @quick) end)

      assert result == {:ok, "locale data"}
      assert [_, _] = Server.requests(server)
      assert log =~ "server_closed"
      assert log =~ "Retrying in"
    end

    test "a connection the server closes mid-body is the error when not retried" do
      server = Server.start([{:truncated, 200, "partial"}])

      {result, _log} =
        with_log(fn -> Localize.Utils.Http.get(server.url, [retries: 0] ++ @quick) end)

      assert result == {:error, {:shutdown, :server_closed}}
    end

    test "every status worth retrying is retried" do
      for status <- [408, 429, 500, 502, 503, 504] do
        server = Server.start([{status, [], ""}, {200, [], "ok"}])

        {result, _log} = with_log(fn -> Localize.Utils.Http.get(server.url, @quick) end)

        assert result == {:ok, "ok"}, "#{status} was not retried"
      end
    end

    # A 404 means the object is absent for this version; asking again
    # only delays the error.
    test "a 404 fails at once" do
      server = Server.start([{404, [], ""}, {200, [], "never served"}])

      {result, log} = with_log(fn -> Localize.Utils.Http.get(server.url, @quick) end)

      assert result == {:error, 404}
      assert [_] = Server.requests(server)
      refute log =~ "Retrying"
    end

    test "the last failure is returned once the retries run out" do
      server = Server.start(List.duplicate({503, [], ""}, 4))

      {result, log} =
        with_log(fn -> Localize.Utils.Http.get(server.url, [retries: 2] ++ @quick) end)

      assert result == {:error, 503}
      assert [_, _, _] = Server.requests(server)
      assert log =~ "attempt 3 of 3"
    end

    test "retries: 0 makes a single attempt" do
      server = Server.start([{500, [], ""}, {200, [], "never served"}])

      {result, _log} =
        with_log(fn -> Localize.Utils.Http.get(server.url, [retries: 0] ++ @quick) end)

      assert result == {:error, 500}
      assert [_] = Server.requests(server)
    end

    test "a conditional request stays conditional when retried" do
      server = Server.start([{503, [], ""}, {304, [{"etag", ~s("abc")}], ""}])
      request = {server.url, [{~c"if-none-match", ~c"\"abc\""}]}

      {result, _log} = with_log(fn -> Localize.Utils.Http.get_with_headers(request, @quick) end)

      assert {:not_modified, _headers} = result
      requests = Server.requests(server)
      assert [_, _] = requests
      assert Enum.all?(requests, &(&1 =~ ~r/if-none-match: "abc"/i))
    end

    test "a not-modified answer is not retried" do
      server = Server.start([{304, [], ""}])

      assert {:not_modified, _headers} = Localize.Utils.Http.get(server.url, @quick)
      assert [_] = Server.requests(server)
    end

    test "an oversized body fails at once" do
      server = Server.start([{200, [], String.duplicate("x", 100)}, {200, [], "x"}])

      {result, log} =
        with_log(fn -> Localize.Utils.Http.get(server.url, [max_body_bytes: 10] ++ @quick) end)

      assert result == {:error, :response_too_large}
      assert [_] = Server.requests(server)
      assert log =~ "Refusing oversized HTTP response"
    end

    test "an unknown IP family falls back to IPv6 first and says so" do
      server = Server.start([{200, [], "ok"}])

      {result, log} =
        with_log(fn -> Localize.Utils.Http.get(server.url, ip_family: :ipx, retry_delay: 0) end)

      assert result == {:ok, "ok"}
      assert log =~ "ip_family must be one of"
    end
  end

  describe "proxy_configuration/1" do
    test "returns :no_proxy when no proxy is configured" do
      assert Localize.Utils.Http.proxy_configuration(nil) == :no_proxy
    end

    test "parses a valid proxy URL into a host/port pair" do
      assert Localize.Utils.Http.proxy_configuration("http://proxy.example.com:8080") ==
               {:proxy, {~c"proxy.example.com", 8080}}
    end

    test "uses the scheme default port when none is given" do
      assert Localize.Utils.Http.proxy_configuration("http://proxy.example.com") ==
               {:proxy, {~c"proxy.example.com", 80}}
    end

    test "tags an unparseable proxy URL as invalid" do
      assert Localize.Utils.Http.proxy_configuration("not a url") ==
               {:invalid, "not a url"}
    end
  end

  describe "configure_proxy/3" do
    # Regression: a https_proxy resolved for one download used to be
    # set as global `:httpc` state and was never cleared, so it leaked
    # into every later proxy-less download in the same BEAM. The proxy
    # must now be cleared whenever no proxy is configured. A dedicated
    # scratch profile keeps this test free of network calls and
    # isolated from concurrent tests.
    test "a proxy set by one call does not leak into a later proxy-less call" do
      profile = :localize_http_test_proxy_leak
      on_exit(fn -> :inets.stop(:httpc, profile) end)

      :ok =
        Localize.Utils.Http.configure_proxy(
          {:proxy, {~c"proxy.example.com", 8080}},
          :inet6fb4,
          profile
        )

      assert {:ok, [https_proxy: {{~c"proxy.example.com", 8080}, []}]} =
               :httpc.get_options([:https_proxy], profile)

      :ok = Localize.Utils.Http.configure_proxy(:no_proxy, :inet6fb4, profile)

      assert {:ok, [https_proxy: {:undefined, []}]} =
               :httpc.get_options([:https_proxy], profile)
    end

    test "configuring no proxy on a fresh profile leaves the default" do
      profile = :localize_http_test_no_proxy
      on_exit(fn -> :inets.stop(:httpc, profile) end)

      :ok = Localize.Utils.Http.configure_proxy(:no_proxy, :inet6fb4, profile)

      assert {:ok, [https_proxy: {:undefined, []}]} =
               :httpc.get_options([:https_proxy], profile)
    end
  end

  # `resolve_ca_trust_option/0` is the uncached resolver behind
  # `ca_trust_option/0`. Tests target the resolver so each variant
  # can be exercised without persistent_term cache interference.
  #
  # Regression: issue #30 — Windows users hit
  # `Localize.NoCertificateStoreError` because the resolver only
  # searched Unix file paths. The OTP `cacerts_get` branch closes
  # that gap.
  describe "resolve_ca_trust_option/0" do
    test "honours an explicit :cacertfile app config" do
      temporary_env(:cacertfile, "/tmp/localize-fake.pem")

      assert {:cacertfile, "/tmp/localize-fake.pem"} =
               Localize.Utils.Http.resolve_ca_trust_option()
    end

    test "falls through to OTP cacerts_get when no override is configured" do
      temporary_env(:cacertfile, nil)

      # The CI environment we run on has either an OS trust store
      # (macOS/Windows) or a populated Unix path. Either way, we
      # must get a usable option pair back — never raise.
      assert {tag, value} = Localize.Utils.Http.resolve_ca_trust_option()
      assert tag in [:cacerts, :cacertfile]

      case tag do
        :cacerts -> assert is_list(value) and value != []
        :cacertfile -> assert is_binary(value)
      end
    end
  end

  # Sets a `:localize` application env key for the rest of the test, or
  # deletes it when `value` is `nil`, and restores the previous setting
  # when the test ends.
  defp temporary_env(key, value) do
    previous = Application.fetch_env(:localize, key)

    on_exit(fn ->
      case previous do
        {:ok, previous_value} -> Application.put_env(:localize, key, previous_value)
        :error -> Application.delete_env(:localize, key)
      end
    end)

    if is_nil(value) do
      Application.delete_env(:localize, key)
    else
      Application.put_env(:localize, key, value)
    end
  end
end
