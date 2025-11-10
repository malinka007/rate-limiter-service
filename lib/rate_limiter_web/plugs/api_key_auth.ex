defmodule RateLimiterWeb.Plugs.ApiKeyAuth do
  @moduledoc """
  Optional API key authentication plug for rate limiter service.

  This plug can be enabled/disabled via configuration to support different
  deployment models:
  - Internal VPC deployment: Disabled for lowest latency
  - Edge/Multi-tenant: Enabled for client attribution and security

  Configuration:
      config :rate_limiter,
        require_api_key: true,
        api_keys: ["key1", "key2"] # or use env var

  Usage:
      plug RateLimiterWeb.Plugs.ApiKeyAuth, enabled: true
  """

  import Plug.Conn
  require Logger

  @behaviour Plug

  @impl true
  def init(_opts) do
    # Return empty map - we'll check config at runtime in call/2
    %{}
  end

  @impl true
  def call(conn, _opts) do
    # Check if authentication is enabled at runtime
    enabled = Application.get_env(:rate_limiter, :require_api_key, false)

    if enabled do
      # Authentication enabled - validate API key
      api_keys = get_api_keys()

      with {:ok, api_key} <- get_api_key_from_header(conn),
           true <- valid_api_key?(api_key, api_keys) do
        # Valid API key - allow request
        conn
        |> assign(:authenticated, true)
        |> assign(:api_key, api_key)
      else
        {:error, :missing} ->
          Logger.warning("API request without API key")
          reject_request(conn, "Missing API key", :unauthorized)

        false ->
          Logger.warning("API request with invalid API key")
          reject_request(conn, "Invalid API key", :unauthorized)
      end
    else
      # Authentication disabled - pass through
      conn
    end
  end

  defp get_api_key_from_header(conn) do
    case get_req_header(conn, "x-api-key") do
      [key | _] when is_binary(key) and byte_size(key) > 0 -> {:ok, key}
      _ -> {:error, :missing}
    end
  end

  defp valid_api_key?(_key, []) do
    # No keys configured - reject all
    false
  end

  defp valid_api_key?(key, api_keys) when is_list(api_keys) do
    # Constant-time comparison to prevent timing attacks
    Enum.any?(api_keys, fn valid_key ->
      Plug.Crypto.secure_compare(key, valid_key)
    end)
  end

  defp reject_request(conn, message, status) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status_code(status), Jason.encode!(%{error: message}))
    |> halt()
  end

  defp status_code(:unauthorized), do: 401
  defp status_code(:forbidden), do: 403

  defp get_api_keys do
    # Check environment variable first
    case System.get_env("API_KEYS") do
      nil ->
        # Fall back to application config
        Application.get_env(:rate_limiter, :api_keys, [])

      keys_string ->
        # Split comma-separated keys from env var
        keys_string
        |> String.split(",")
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(&1 == ""))
    end
  end
end
