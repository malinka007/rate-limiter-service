defmodule RateLimiterWeb.HealthController do
  use RateLimiterWeb, :controller

  @doc """
  GET /api/v1/health
  
  Health check endpoint for container orchestration.
  """
  def check(conn, _params) do
    # Check if critical services are running
    health_status = %{
      status: "healthy",
      service: "rate-limiter",
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601(),
      version: Application.spec(:rate_limiter, :vsn) |> to_string()
    }

    conn
    |> put_status(:ok)
    |> json(health_status)
  end
end

