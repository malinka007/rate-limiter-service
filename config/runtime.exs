import Config

# Runtime configuration (loads from environment variables)
if config_env() == :prod do
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  config :rate_limiter, RateLimiterWeb.Endpoint,
    secret_key_base: secret_key_base

  # Configure rate limiter from environment
  config :rate_limiter,
    require_api_key: System.get_env("REQUIRE_API_KEY", "false") == "true",
    default_window_seconds: String.to_integer(System.get_env("DEFAULT_WINDOW_SECONDS") || "60"),
    default_requests_per_window: String.to_integer(System.get_env("DEFAULT_REQUESTS_PER_WINDOW") || "100")
end

