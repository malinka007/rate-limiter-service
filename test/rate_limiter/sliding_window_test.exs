defmodule RateLimiter.SlidingWindowTest do
  use ExUnit.Case, async: true

  alias RateLimiter.SlidingWindow

  describe "check_limit/4" do
    test "allows requests within limit on first window" do
      window_seconds = 60
      limit = 10
      now = 1000

      # First request
      {allowed?, remaining, window_data} =
        SlidingWindow.check_limit(nil, window_seconds, limit, now)

      assert allowed? == true
      assert remaining == limit - 1
      assert window_data.current_count == 1
      assert window_data.previous_count == 0
    end

    test "denies requests when limit is exceeded" do
      window_seconds = 60
      limit = 3
      now = 1000

      # Make 3 requests (hit the limit)
      {_, _, window_data} =
        SlidingWindow.check_limit(nil, window_seconds, limit, now)
      {_, _, window_data} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, now + 100)
      {allowed?, _, window_data} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, now + 200)

      assert allowed? == true

      # Fourth request should be denied
      {allowed?, remaining, _window_data} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, now + 300)

      assert allowed? == false
      assert remaining == 0
    end

    test "rolls window correctly" do
      window_seconds = 60
      limit = 10
      window_ms = window_seconds * 1000
      now = 0

      # Make requests in first window
      {_, _, window_data} =
        SlidingWindow.check_limit(nil, window_seconds, limit, now)
      {_, _, window_data} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, now + 1000)

      assert window_data.current_count == 2
      assert window_data.previous_count == 0

      # Move to next window
      next_window_time = now + window_ms + 1000
      {allowed?, _, window_data} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, next_window_time)

      assert allowed? == true
      assert window_data.current_count == 1
      assert window_data.previous_count == 2  # Previous window's count
    end

    test "applies weighted count from previous window" do
      window_seconds = 60
      limit = 10
      window_ms = window_seconds * 1000
      now = 0

      # Fill up most of first window
      window_data =
        Enum.reduce(1..8, nil, fn _, acc ->
          {_, _, new_data} = SlidingWindow.check_limit(acc, window_seconds, limit, now)
          new_data
        end)

      assert window_data.current_count == 8

      # Move to 50% into next window
      halfway_next_window = now + window_ms + (window_ms / 2)

      # Previous window weight = 50%, so weighted count = 8 * 0.5 = 4
      # Should allow up to 6 more requests (10 - 4 = 6)
      {allowed?, _, _} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, trunc(halfway_next_window))

      assert allowed? == true
    end

    test "resets after two full windows" do
      window_seconds = 60
      limit = 10
      window_ms = window_seconds * 1000
      now = 0

      # Fill up first window
      window_data =
        Enum.reduce(1..10, nil, fn _, acc ->
          {_, _, new_data} = SlidingWindow.check_limit(acc, window_seconds, limit, now)
          new_data
        end)

      # Move two full windows ahead
      far_future = now + (window_ms * 2) + 1000
      {allowed?, remaining, window_data} =
        SlidingWindow.check_limit(window_data, window_seconds, limit, far_future)

      # Should be fully reset
      assert allowed? == true
      assert remaining == limit - 1
      assert window_data.current_count == 1
      assert window_data.previous_count == 0
    end
  end

  describe "calculate_retry_after/3" do
    test "calculates time until next window" do
      window_seconds = 60
      _window_ms = window_seconds * 1000
      now = 0
      window_start = 0

      window_data = %{
        current_count: 10,
        previous_count: 0,
        window_start: window_start
      }

      # 30 seconds into window
      time_in_window = 30_000
      retry_after = SlidingWindow.calculate_retry_after(
        window_data,
        window_seconds,
        now + time_in_window
      )

      # Should retry after ~30 seconds (until next window)
      assert retry_after >= 29
      assert retry_after <= 31
    end
  end
end
