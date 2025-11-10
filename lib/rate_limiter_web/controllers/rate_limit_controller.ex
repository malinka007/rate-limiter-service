defmodule RateLimiterWeb.RateLimitController do
  use RateLimiterWeb, :controller

  require Logger

  alias RateLimiter.{Limiter, ConfigStore}

  @doc """
  POST /api/v1/ratelimit

  Check if a request should be allowed based on rate limits.

  Request body:
  {
    "client_id": "string",
    "resource": "string"
  }

  Response (200 OK):
  {
    "allowed": true|false,
    "remaining": integer,
    "retry_after": integer (only when allowed is false)
  }
  """
  def check(conn, params) do
    with :ok <- validate_params(params, ["client_id", "resource"]),
         {:ok, client_id} <- get_required_param(params, "client_id"),
         {:ok, resource} <- get_required_param(params, "resource") do

      case Limiter.check_rate_limit(client_id, resource) do
        {:allowed, remaining} ->
          conn
          |> put_status(:ok)
          |> json(%{
            allowed: true,
            remaining: remaining
          })

        {:denied, retry_after} ->
          conn
          |> put_status(:ok)
          |> json(%{
            allowed: false,
            remaining: 0,
            retry_after: retry_after
          })
      end
    else
      {:error, :unknown_fields, extra} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "Unknown fields: #{Enum.join(extra, ", ")}. Only 'client_id' and 'resource' are allowed."
        })

      {:error, field} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "Missing required field: #{field}"
        })
    end
  end

  @doc """
  POST /api/v1/configure

  Update the rate limit configuration.

  Request body:
  {
    "window_seconds": integer,
    "requests_per_window": integer
  }

  Response (200 OK):
  {
    "window_seconds": integer,
    "requests_per_window": integer
  }
  """
  def configure(conn, params) do
    with :ok <- validate_params(params, ["window_seconds", "requests_per_window"]),
         {:ok, window_seconds} <- get_required_integer(params, "window_seconds"),
         {:ok, requests_per_window} <- get_required_integer(params, "requests_per_window"),
         config = %{
           window_seconds: window_seconds,
           requests_per_window: requests_per_window
         },
         :ok <- ConfigStore.update_config(config) do

      Logger.info("Rate limit configuration updated: #{inspect(config)}")

      conn
      |> put_status(:ok)
      |> json(config)
    else
      {:error, :unknown_fields, extra} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "Unknown fields: #{Enum.join(extra, ", ")}. Only 'window_seconds' and 'requests_per_window' are allowed."
        })

      {:error, :invalid_integer, field} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "Field '#{field}' must be a valid integer"
        })

      {:error, field} when is_binary(field) ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "Missing required field: #{field}"
        })

      {:error, message} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: message
        })
    end
  end

  # Private helpers

  # Validates params
  # Returns :ok if valid, or {:error, :unknown_fields, extra_fields} if not.
  defp validate_params(params, allowed_fields) do
    param_keys = Map.keys(params)
    extra_fields = param_keys -- allowed_fields

    case extra_fields do
      [] -> :ok
      extra -> {:error, :unknown_fields, extra}
    end
  end

  defp get_required_param(params, field) do
    case Map.get(params, field) do
      nil -> {:error, field}
      value when is_binary(value) -> {:ok, value}
      _value -> {:error, field}
    end
  end

  defp get_required_integer(params, field) do
    case Map.get(params, field) do
      nil ->
        {:error, field}
      value when is_integer(value) ->
        {:ok, value}
      value when is_binary(value) ->
        case Integer.parse(value) do
          {int, ""} -> {:ok, int}
          _ -> {:error, :invalid_integer, field}
        end
      _value ->
        {:error, :invalid_integer, field}
    end
  end
end
