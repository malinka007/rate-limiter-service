import Config

# We don't run a server during test
config :rate_limiter, RateLimiterWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "test_secret_key_base_at_least_64_bytes_long_for_testing_purposes_only",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Faster tests with smaller cleanup intervals
config :rate_limiter,
  cleanup_interval_ms: 100,
  # Test both auth modes (tests will override as needed)
  require_api_key: false,
  api_keys: ["test_key_1", "test_key_2"],
  # High limits in tests to stress the system
  default_window_seconds: 60,
  default_requests_per_window: 10000
