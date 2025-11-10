defmodule RateLimiterWeb.Plugs.ApiKeyAuthTest do
  use RateLimiterWeb.ConnCase, async: true

  alias RateLimiterWeb.Plugs.ApiKeyAuth

  describe "ApiKeyAuth plug - disabled" do
    setup do
      # Explicitly disable authentication
      Application.put_env(:rate_limiter, :require_api_key, false)
      on_exit(fn -> Application.delete_env(:rate_limiter, :require_api_key) end)
      :ok
    end

    test "allows request when auth is disabled", %{conn: conn} do
      opts = ApiKeyAuth.init([])
      conn = ApiKeyAuth.call(conn, opts)

      refute conn.halted
    end

    test "allows request without API key when disabled", %{conn: conn} do
      opts = ApiKeyAuth.init([])
      conn = ApiKeyAuth.call(conn, opts)

      refute conn.halted
      assert conn.assigns[:authenticated] == nil
    end
  end

  describe "ApiKeyAuth plug - enabled" do
    setup do
      # Enable authentication and set test API keys
      Application.put_env(:rate_limiter, :require_api_key, true)
      Application.put_env(:rate_limiter, :api_keys, ["test_key_1", "test_key_2"])
      on_exit(fn ->
        Application.delete_env(:rate_limiter, :require_api_key)
        Application.delete_env(:rate_limiter, :api_keys)
      end)
      :ok
    end

    test "allows request with valid API key", %{conn: conn} do
      opts = ApiKeyAuth.init([])

      conn =
        conn
        |> put_req_header("x-api-key", "test_key_1")
        |> ApiKeyAuth.call(opts)

      refute conn.halted
      assert conn.assigns[:authenticated] == true
      assert conn.assigns[:api_key] == "test_key_1"
    end

    test "allows request with second valid API key", %{conn: conn} do
      opts = ApiKeyAuth.init([])

      conn =
        conn
        |> put_req_header("x-api-key", "test_key_2")
        |> ApiKeyAuth.call(opts)

      refute conn.halted
      assert conn.assigns[:authenticated] == true
    end

    test "rejects request with invalid API key", %{conn: conn} do
      opts = ApiKeyAuth.init([])

      conn =
        conn
        |> put_req_header("x-api-key", "invalid_key")
        |> ApiKeyAuth.call(opts)

      assert conn.halted
      assert conn.status == 401
      assert %{"error" => "Invalid API key"} = json_response(conn, 401)
    end

    test "rejects request without API key", %{conn: conn} do
      opts = ApiKeyAuth.init([])
      conn = ApiKeyAuth.call(conn, opts)

      assert conn.halted
      assert conn.status == 401
      assert %{"error" => "Missing API key"} = json_response(conn, 401)
    end

    test "rejects request with empty API key", %{conn: conn} do
      opts = ApiKeyAuth.init([])

      conn =
        conn
        |> put_req_header("x-api-key", "")
        |> ApiKeyAuth.call(opts)

      assert conn.halted
      assert conn.status == 401
      assert %{"error" => "Missing API key"} = json_response(conn, 401)
    end
  end

  describe "ApiKeyAuth environment variable support" do
    test "reads API keys from environment variable", %{conn: conn} do
      # Enable authentication and set env var with comma-separated keys
      Application.put_env(:rate_limiter, :require_api_key, true)
      System.put_env("API_KEYS", "env_key_1,env_key_2, env_key_3 ")

      opts = ApiKeyAuth.init([])

      conn =
        conn
        |> put_req_header("x-api-key", "env_key_1")
        |> ApiKeyAuth.call(opts)

      refute conn.halted

      # Cleanup
      System.delete_env("API_KEYS")
      Application.delete_env(:rate_limiter, :require_api_key)
    end

    test "handles trimming of keys from environment", %{conn: conn} do
      Application.put_env(:rate_limiter, :require_api_key, true)
      System.put_env("API_KEYS", " spaced_key ")

      opts = ApiKeyAuth.init([])

      conn =
        conn
        |> put_req_header("x-api-key", "spaced_key")
        |> ApiKeyAuth.call(opts)

      refute conn.halted

      System.delete_env("API_KEYS")
      Application.delete_env(:rate_limiter, :require_api_key)
    end
  end

  describe "ApiKeyAuth security" do
    setup do
      Application.put_env(:rate_limiter, :require_api_key, true)
      Application.put_env(:rate_limiter, :api_keys, ["secure_key_123"])
      on_exit(fn ->
        Application.delete_env(:rate_limiter, :require_api_key)
        Application.delete_env(:rate_limiter, :api_keys)
      end)
      :ok
    end

    test "rejects similar but not exact keys", %{conn: conn} do
      opts = ApiKeyAuth.init([])

      # Try keys that are close but not exact
      similar_keys = [
        "secure_key_12",   # Missing last char
        "secure_key_1234", # Extra char
        "Secure_key_123",  # Different case
        "secure_key_124"   # Different digit
      ]

      for key <- similar_keys do
        conn =
          conn
          |> recycle()
          |> put_req_header("x-api-key", key)
          |> ApiKeyAuth.call(opts)

        assert conn.halted
        assert conn.status == 401
      end
    end
  end
end
