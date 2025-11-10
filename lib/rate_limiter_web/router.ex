defmodule RateLimiterWeb.Router do
  use RateLimiterWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
    # Optional API key authentication (configurable)
    plug RateLimiterWeb.Plugs.ApiKeyAuth,
      enabled: Application.compile_env(:rate_limiter, :require_api_key, false)
  end

  scope "/api/v1", RateLimiterWeb do
    pipe_through :api

    post "/ratelimit", RateLimitController, :check
    post "/configure", RateLimitController, :configure
    get "/health", HealthController, :check
  end
end
