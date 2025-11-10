import Config

# For development, we disable any cache and enable
# debugging and code reloading.
config :rate_limiter, RateLimiterWeb.Endpoint,
  # Binding to loopback ipv4 address prevents access from other machines.
  http: [ip: {0, 0, 0, 0}, port: 4000],
  check_origin: false,
  code_reloader: true,
  debug_errors: true,
  secret_key_base: "dev_secret_key_base_at_least_64_bytes_long_for_development_only_use",
  watchers: []

# Do not include metadata nor timestamps in development logs
config :logger, :console, format: "[$level] $message\n"

# Set a higher stacktrace during development
config :phoenix, :stacktrace_depth, 20

# Initialize plugs at runtime for faster development compilation
config :phoenix, :plug_init_mode, :runtime

# Rate limiter configuration
# Dev mirrors prod defaults to catch production issues early
config :rate_limiter,
  # Authentication disabled by default (same as prod)
  # Enable locally with: REQUIRE_API_KEY=true API_KEYS=dev_key mix phx.server
  require_api_key: false,
  # Production-like limits for realistic testing
  default_window_seconds: 60,
  default_requests_per_window: 1000
