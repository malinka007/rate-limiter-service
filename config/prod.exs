import Config

# For production, don't forget to configure the url host
# to something meaningful, Phoenix uses this information
# when generating URLs.
config :rate_limiter, RateLimiterWeb.Endpoint,
  url: [host: System.get_env("PHX_HOST") || "localhost", port: 443, scheme: "https"],
  http: [
    ip: {0, 0, 0, 0, 0, 0, 0, 0},
    port: String.to_integer(System.get_env("PORT") || "4000")
  ],
  secret_key_base: System.get_env("SECRET_KEY_BASE"),
  server: true

# Do not print debug messages in production
config :logger, level: :info

# Runtime configuration
config :rate_limiter,
  # Authentication: Disabled by default for internal VPC deployment
  # Set REQUIRE_API_KEY=true and API_KEYS env vars for edge deployment
  require_api_key: System.get_env("REQUIRE_API_KEY", "false") == "true",
  # Production limits: Conservative values based on capacity planning
  default_window_seconds: String.to_integer(System.get_env("DEFAULT_WINDOW_SECONDS") || "60"),
  default_requests_per_window: String.to_integer(System.get_env("DEFAULT_REQUESTS_PER_WINDOW") || "1000")
