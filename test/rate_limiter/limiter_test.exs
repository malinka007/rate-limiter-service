defmodule RateLimiter.LimiterTest do
  use ExUnit.Case, async: false

  alias RateLimiter.{Limiter, ConfigStore}

  setup do
    # Clear all rate limit data before each test
    Limiter.clear_all()

    # Reset config to known state
    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: 10
    })

    :ok
  end

  describe "check_rate_limit/2" do
    test "allows requests within limit" do
      assert {:allowed, remaining} = Limiter.check_rate_limit("client1", "api")
      assert remaining == 9

      assert {:allowed, remaining} = Limiter.check_rate_limit("client1", "api")
      assert remaining == 8
    end

    test "denies requests when limit exceeded" do
      # Make 10 requests (the limit)
      for _ <- 1..10 do
        assert {:allowed, _} = Limiter.check_rate_limit("client1", "api")
      end

      # 11th request should be denied
      assert {:denied, retry_after} = Limiter.check_rate_limit("client1", "api")
      assert is_integer(retry_after)
      assert retry_after > 0
    end

    test "tracks different clients independently" do
      # Client 1 makes requests
      for _ <- 1..5 do
        assert {:allowed, _} = Limiter.check_rate_limit("client1", "api")
      end

      # Client 2 should have full quota
      assert {:allowed, remaining} = Limiter.check_rate_limit("client2", "api")
      assert remaining == 9
    end

    test "tracks different resources independently" do
      # Use resource "api"
      for _ <- 1..5 do
        assert {:allowed, _} = Limiter.check_rate_limit("client1", "api")
      end

      # Use resource "upload" - should have full quota
      assert {:allowed, remaining} = Limiter.check_rate_limit("client1", "upload")
      assert remaining == 9
    end

    test "concurrent requests from same client decrement correctly" do
      # This specifically tests for race conditions that sequential tests miss
      limit = 10

      # Make exactly 'limit' concurrent requests
      results =
        1..limit
        |> Task.async_stream(
          fn _ -> Limiter.check_rate_limit("concurrent_client", "api") end,
          max_concurrency: limit
        )
        |> Enum.to_list()

      # Count how many were allowed
      allowed_count = Enum.count(results, fn
        {:ok, {:allowed, _}} -> true
        _ -> false
      end)

      # Should allow EXACTLY the limit, not more (race condition check)
      assert allowed_count == limit

      # Next request should be denied
      assert {:denied, _} = Limiter.check_rate_limit("concurrent_client", "api")
    end

    test "rapid sequential requests from same client" do
      # Even without concurrency, rapid requests should decrement correctly
      client_id = "rapid_client"

      # Make 5 rapid requests
      results = for _ <- 1..5 do
        Limiter.check_rate_limit(client_id, "api")
      end

      # Extract remaining counts
      remaining_counts = Enum.map(results, fn {:allowed, remaining} -> remaining end)

      # Should decrement: [9, 8, 7, 6, 5]
      assert remaining_counts == [9, 8, 7, 6, 5]
    end

    test "respects configuration updates" do
      # Set very low limit
      ConfigStore.update_config(%{
        window_seconds: 60,
        requests_per_window: 2
      })

      assert {:allowed, 1} = Limiter.check_rate_limit("client1", "api")
      assert {:allowed, 0} = Limiter.check_rate_limit("client1", "api")
      assert {:denied, _} = Limiter.check_rate_limit("client1", "api")
    end
  end

  describe "get_stats/2" do
    test "returns nil for non-existent client" do
      assert Limiter.get_stats("unknown", "api") == nil
    end

    test "returns window data for existing client" do
      Limiter.check_rate_limit("client1", "api")

      stats = Limiter.get_stats("client1", "api")
      assert is_map(stats)
      assert stats.current_count == 1
      assert is_integer(stats.window_start)
    end
  end

  describe "clear_all/0" do
    test "clears all rate limit data" do
      Limiter.check_rate_limit("client1", "api")
      Limiter.check_rate_limit("client2", "api")

      assert Limiter.get_stats("client1", "api") != nil

      Limiter.clear_all()

      assert Limiter.get_stats("client1", "api") == nil
      assert Limiter.get_stats("client2", "api") == nil
    end
  end
end
