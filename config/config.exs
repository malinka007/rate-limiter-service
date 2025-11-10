import Config

# Configures the endpoint
config :rate_limiter, RateLimiterWeb.Endpoint,
  url: [host: "localhost"],
  render_errors: [
    formats: [json: RateLimiterWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: RateLimiter.PubSub,
  live_view: [signing_salt: "rate_limiter"]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Default rate limit configuration
config :rate_limiter,
  default_window_seconds: 60,
  default_requests_per_window: 100,
  cleanup_interval_ms: 60_000

# Import environment specific config
import_config "#{config_env()}.exs"

