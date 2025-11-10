defmodule RateLimiter.ConcurrentTest do
  @moduledoc """
  Concurrency and stress tests for the rate limiter.

  These tests verify thread-safety and performance under load.
  """
  use ExUnit.Case, async: false

  alias RateLimiter.{Limiter, ConfigStore}

  setup do
    Limiter.clear_all()

    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: 100
    })

    :ok
  end

  @tag timeout: 120_000
  test "handles concurrent requests from same client correctly" do
    client_id = "concurrent_client"
    resource = "api"
    num_tasks = 150  # More than the limit

    # Run 150 concurrent requests
    results =
      1..num_tasks
      |> Task.async_stream(
        fn _ -> Limiter.check_rate_limit(client_id, resource) end,
        max_concurrency: 100,
        timeout: 10_000
      )
      |> Enum.to_list()

    # Count successes and failures
    {allowed_count, denied_count} =
      results
      |> Enum.reduce({0, 0}, fn
        {:ok, {:allowed, _}}, {allowed, denied} -> {allowed + 1, denied}
        {:ok, {:denied, _}}, {allowed, denied} -> {allowed, denied + 1}
        _, acc -> acc
      end)

    # Exactly 100 should be allowed (the limit)
    assert allowed_count == 100
    assert denied_count == 50
  end

  @tag timeout: 120_000
  test "handles concurrent requests from different clients correctly" do
    num_clients = 50
    requests_per_client = 5

    # Each client makes 5 requests concurrently
    tasks =
      for client_id <- 1..num_clients,
          _request_num <- 1..requests_per_client do
        Task.async(fn ->
          Limiter.check_rate_limit("client_#{client_id}", "api")
        end)
      end

    results = Task.await_many(tasks, 30_000)

    # All should be allowed (5 per client is within limit of 100)
    allowed_count = Enum.count(results, fn
      {:allowed, _} -> true
      _ -> false
    end)

    assert allowed_count == num_clients * requests_per_client
  end

  @tag timeout: 120_000
  test "maintains accuracy under high concurrency" do
    client_id = "stress_test_client"
    limit = 1000
    num_requests = 1500

    # Set high limit
    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: limit
    })

    # Make many concurrent requests
    start_time = System.monotonic_time(:millisecond)

    results =
      1..num_requests
      |> Task.async_stream(
        fn _ -> Limiter.check_rate_limit(client_id, "api") end,
        max_concurrency: 200,
        timeout: 10_000
      )
      |> Enum.to_list()

    end_time = System.monotonic_time(:millisecond)
    duration_ms = end_time - start_time

    {allowed, denied} =
      results
      |> Enum.reduce({0, 0}, fn
        {:ok, {:allowed, _}}, {a, d} -> {a + 1, d}
        {:ok, {:denied, _}}, {a, d} -> {a, d + 1}
        _, acc -> acc
      end)

    # Should allow exactly the limit
    assert allowed == limit
    assert denied == num_requests - limit

    # Performance check: should handle 1500 requests reasonably fast
    # Target: < 10s for 1500 requests (150 req/s minimum)
    assert duration_ms < 10_000,
      "Took #{duration_ms}ms to process #{num_requests} requests (#{Float.round(num_requests / duration_ms * 1000, 2)} req/s)"

    IO.puts("\n✓ Processed #{num_requests} concurrent requests in #{duration_ms}ms (#{Float.round(num_requests / duration_ms * 1000, 2)} req/s)")
  end

  @tag timeout: 120_000
  test "no race conditions in window rolling" do
    client_id = "window_roll_client"

    # Set short window for testing
    ConfigStore.update_config(%{
      window_seconds: 1,  # 1 second window
      requests_per_window: 10
    })

    # Make 10 requests in first window
    for _ <- 1..10 do
      assert {:allowed, _} = Limiter.check_rate_limit(client_id, "api")
    end

    # Should be denied now
    assert {:denied, _} = Limiter.check_rate_limit(client_id, "api")

    # Wait for 2 full windows to ensure previous window has zero weight
    # Sliding window needs to be well past the previous window
    Process.sleep(2100)

    # Should be allowed again (previous window fully expired)
    assert {:allowed, _} = Limiter.check_rate_limit(client_id, "api")
  end

  @tag timeout: 120_000
  test "stress test: sustained high throughput" do
    num_clients = 100
    requests_per_client = 50

    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: 100
    })

    start_time = System.monotonic_time(:millisecond)

    # Each of 100 clients makes 50 requests
    tasks =
      for client_id <- 1..num_clients do
        Task.async(fn ->
          for _req <- 1..requests_per_client do
            Limiter.check_rate_limit("client_#{client_id}", "api")
          end
        end)
      end

    Task.await_many(tasks, 60_000)

    end_time = System.monotonic_time(:millisecond)
    duration_ms = end_time - start_time
    total_requests = num_clients * requests_per_client
    throughput = total_requests / duration_ms * 1000

    IO.puts("\n✓ Stress test: #{total_requests} total requests in #{duration_ms}ms")
    IO.puts("  Throughput: #{Float.round(throughput, 2)} req/s")
    IO.puts("  Latency: #{Float.round(duration_ms / total_requests, 3)}ms per request")

    # Should handle at least 1000 req/s
    assert throughput > 1000,
      "Throughput too low: #{Float.round(throughput, 2)} req/s (target: >1000 req/s)"
  end
end
