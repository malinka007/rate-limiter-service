#!/usr/bin/env elixir

# Benchmark script for rate limiter performance testing

defmodule RateLimiter.Benchmark do
  @moduledoc """
  Comprehensive benchmark suite for the rate limiter service.
  
  Measures:
  - Throughput (requests per second)
  - Latency (p50, p95, p99)
  - Concurrency handling
  - Memory usage
  """

  alias RateLimiter.{Limiter, ConfigStore}

  def run do
    IO.puts("\n" <> String.duplicate("=", 80))
    IO.puts("Rate Limiter Performance Benchmark")
    IO.puts(String.duplicate("=", 80) <> "\n")

    # Setup
    Limiter.clear_all()
    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: 10_000
    })

    # Run benchmarks
    single_client_throughput()
    multi_client_throughput()
    latency_test()
    concurrency_test()
    memory_test()

    IO.puts("\n" <> String.duplicate("=", 80))
    IO.puts("Benchmark Complete")
    IO.puts(String.duplicate("=", 80) <> "\n")
  end

  defp single_client_throughput do
    IO.puts("📊 Single Client Throughput Test")
    IO.puts("   Testing maximum throughput from a single client...\n")

    Limiter.clear_all()
    num_requests = 10_000
    client_id = "benchmark_client"
    
    {time_us, _} = :timer.tc(fn ->
      for _ <- 1..num_requests do
        Limiter.check_rate_limit(client_id, "api")
      end
    end)

    time_ms = time_us / 1000
    throughput = num_requests / time_ms * 1000
    avg_latency_us = time_us / num_requests

    IO.puts("   Requests:       #{format_number(num_requests)}")
    IO.puts("   Duration:       #{format_time(time_ms)} ms")
    IO.puts("   Throughput:     #{format_number(Float.round(throughput, 2))} req/s")
    IO.puts("   Avg Latency:    #{format_time(avg_latency_us)} μs")
    IO.puts("   ✓ Target: >10,000 req/s")
    IO.puts("")
  end

  defp multi_client_throughput do
    IO.puts("📊 Multi-Client Throughput Test")
    IO.puts("   Testing throughput with 100 concurrent clients...\n")

    Limiter.clear_all()
    num_clients = 100
    requests_per_client = 100
    total_requests = num_clients * requests_per_client

    {time_us, _} = :timer.tc(fn ->
      tasks = for client_id <- 1..num_clients do
        Task.async(fn ->
          for _ <- 1..requests_per_client do
            Limiter.check_rate_limit("client_#{client_id}", "api")
          end
        end)
      end

      Task.await_many(tasks, 60_000)
    end)

    time_ms = time_us / 1000
    throughput = total_requests / time_ms * 1000

    IO.puts("   Clients:        #{format_number(num_clients)}")
    IO.puts("   Requests/client: #{format_number(requests_per_client)}")
    IO.puts("   Total requests: #{format_number(total_requests)}")
    IO.puts("   Duration:       #{format_time(time_ms)} ms")
    IO.puts("   Throughput:     #{format_number(Float.round(throughput, 2))} req/s")
    IO.puts("   ✓ Target: >5,000 req/s")
    IO.puts("")
  end

  defp latency_test do
    IO.puts("📊 Latency Distribution Test")
    IO.puts("   Measuring latency percentiles...\n")

    Limiter.clear_all()
    num_requests = 1_000
    client_id = "latency_client"

    latencies = for _ <- 1..num_requests do
      {time_us, _} = :timer.tc(fn ->
        Limiter.check_rate_limit(client_id, "api")
      end)
      time_us
    end

    sorted_latencies = Enum.sort(latencies)
    p50 = percentile(sorted_latencies, 50)
    p95 = percentile(sorted_latencies, 95)
    p99 = percentile(sorted_latencies, 99)
    p999 = percentile(sorted_latencies, 99.9)
    min = Enum.min(sorted_latencies)
    max = Enum.max(sorted_latencies)

    IO.puts("   Samples:        #{format_number(num_requests)}")
    IO.puts("   Min:            #{format_time(min)} μs")
    IO.puts("   p50 (median):   #{format_time(p50)} μs")
    IO.puts("   p95:            #{format_time(p95)} μs")
    IO.puts("   p99:            #{format_time(p99)} μs")
    IO.puts("   p99.9:          #{format_time(p999)} μs")
    IO.puts("   Max:            #{format_time(max)} μs")
    IO.puts("   ✓ Target: p99 < 10,000 μs (10 ms)")
    IO.puts("")
  end

  defp concurrency_test do
    IO.puts("📊 High Concurrency Stress Test")
    IO.puts("   Testing with 500 concurrent tasks...\n")

    Limiter.clear_all()
    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: 50_000
    })

    num_tasks = 500
    requests_per_task = 100
    total_requests = num_tasks * requests_per_task

    {time_us, results} = :timer.tc(fn ->
      1..total_requests
      |> Task.async_stream(
        fn i -> 
          client_id = "client_#{rem(i, 100)}"
          Limiter.check_rate_limit(client_id, "api")
        end,
        max_concurrency: num_tasks,
        timeout: 30_000
      )
      |> Enum.to_list()
    end)

    time_ms = time_us / 1000
    throughput = total_requests / time_ms * 1000

    success_count = Enum.count(results, fn
      {:ok, _} -> true
      _ -> false
    end)

    IO.puts("   Concurrent tasks: #{format_number(num_tasks)}")
    IO.puts("   Total requests:  #{format_number(total_requests)}")
    IO.puts("   Success rate:    #{Float.round(success_count / total_requests * 100, 2)}%")
    IO.puts("   Duration:        #{format_time(time_ms)} ms")
    IO.puts("   Throughput:      #{format_number(Float.round(throughput, 2))} req/s")
    IO.puts("   ✓ Target: >1,000 req/s")
    IO.puts("")
  end

  defp memory_test do
    IO.puts("📊 Memory Usage Test")
    IO.puts("   Measuring memory footprint with many clients...\n")

    Limiter.clear_all()
    
    # Get baseline memory
    :erlang.garbage_collect()
    Process.sleep(100)
    baseline_memory = :erlang.memory(:total)

    # Create many client entries
    num_clients = 10_000
    for i <- 1..num_clients do
      Limiter.check_rate_limit("client_#{i}", "api")
    end

    # Measure memory after
    :erlang.garbage_collect()
    Process.sleep(100)
    final_memory = :erlang.memory(:total)
    
    used_memory = final_memory - baseline_memory
    memory_per_client = used_memory / num_clients

    IO.puts("   Clients:          #{format_number(num_clients)}")
    IO.puts("   Baseline memory:  #{format_bytes(baseline_memory)}")
    IO.puts("   Final memory:     #{format_bytes(final_memory)}")
    IO.puts("   Used memory:      #{format_bytes(used_memory)}")
    IO.puts("   Memory/client:    #{format_bytes(trunc(memory_per_client))}")
    IO.puts("")
  end

  # Helper functions

  defp percentile(sorted_list, percentile) do
    index = trunc(length(sorted_list) * percentile / 100)
    Enum.at(sorted_list, index)
  end

  defp format_number(num) when is_integer(num) do
    num
    |> Integer.to_string()
    |> String.reverse()
    |> String.split("", trim: true)
    |> Enum.chunk_every(3)
    |> Enum.join(",")
    |> String.reverse()
  end

  defp format_number(num) when is_float(num) do
    Float.to_string(num, decimals: 2)
  end

  defp format_time(microseconds) when microseconds < 1000 do
    "#{Float.round(microseconds, 2)}"
  end

  defp format_time(microseconds) do
    "#{Float.round(microseconds, 2)}"
  end

  defp format_bytes(bytes) do
    cond do
      bytes < 1024 ->
        "#{bytes} B"
      bytes < 1024 * 1024 ->
        "#{Float.round(bytes / 1024, 2)} KB"
      bytes < 1024 * 1024 * 1024 ->
        "#{Float.round(bytes / 1024 / 1024, 2)} MB"
      true ->
        "#{Float.round(bytes / 1024 / 1024 / 1024, 2)} GB"
    end
  end
end

# Run the benchmark
RateLimiter.Benchmark.run()

