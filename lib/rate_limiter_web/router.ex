defmodule RateLimiterWeb.Router do
  use RateLimiterWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
    # Optional API key authentication (runtime configurable)
    plug RateLimiterWeb.Plugs.ApiKeyAuth
  end

  scope "/api/v1", RateLimiterWeb do
    pipe_through :api

    post "/ratelimit", RateLimitController, :check
    post "/configure", RateLimitController, :configure
    get "/health", HealthController, :check
  end
end
