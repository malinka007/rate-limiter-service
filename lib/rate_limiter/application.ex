defmodule RateLimiter.Application do
  @moduledoc """
  The RateLimiter Application.

  Sets up the supervision tree for the rate limiter service.
  Uses a one_for_one strategy to ensure isolated fault tolerance.
  """
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # Telemetry supervisor
      RateLimiterWeb.Telemetry,

      # PubSub for distributed communication (future use)
      {Phoenix.PubSub, name: RateLimiter.PubSub},

      # Configuration store (Agent for atomic config updates)
      RateLimiter.ConfigStore,

      # Core rate limiter (GenServer with ETS)
      RateLimiter.Limiter,

      # HTTP endpoint
      RateLimiterWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: RateLimiter.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Updates the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    RateLimiterWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
