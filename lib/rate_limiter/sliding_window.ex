defmodule RateLimiter.SlidingWindow do
  @moduledoc """
  Sliding window counter algorithm implementation.
  
  This algorithm provides better accuracy than fixed windows while being
  more memory-efficient than sliding logs.
  
  ## Algorithm
  
  For each client/resource combination, we track:
  - Current window: count of requests in the current time window
  - Previous window: count of requests in the previous time window
  - Window start time
  
  When checking if a request is allowed:
  1. Calculate the weighted count based on position in current window
  2. Compare against the limit
  3. Update counters atomically
  
  ## Example
  
  Given a 60-second window with limit of 100:
  - At time 130 (30 seconds into current window):
  - Weight from previous window: 50% (30 seconds overlap)
  - If previous = 80, current = 30
  - Weighted total = (80 * 0.5) + 30 = 70
  - Request allowed if 70 < 100
  """

  @type window_data :: %{
    current_count: non_neg_integer(),
    previous_count: non_neg_integer(),
    window_start: integer()
  }

  @doc """
  Check if a request should be allowed based on the sliding window algorithm.
  
  Returns {allowed?, remaining_requests}.
  """
  @spec check_limit(
    window_data :: window_data() | nil,
    window_seconds :: pos_integer(),
    requests_per_window :: pos_integer(),
    now :: integer()
  ) :: {boolean(), non_neg_integer(), window_data()}
  def check_limit(window_data, window_seconds, requests_per_window, now) do
    window_data = window_data || new_window(now, window_seconds)
    window_ms = window_seconds * 1000
    
    # Check if we need to roll windows
    window_data = roll_window_if_needed(window_data, now, window_ms)
    
    # Calculate weighted request count
    time_in_window = now - window_data.window_start
    previous_weight = max(0, (window_ms - time_in_window) / window_ms)
    weighted_count = 
      (window_data.previous_count * previous_weight) + window_data.current_count
    
    weighted_count = trunc(weighted_count)
    allowed? = weighted_count < requests_per_window
    remaining = max(0, requests_per_window - weighted_count - 1)
    
    # If allowed, increment current count
    new_window_data = 
      if allowed? do
        %{window_data | current_count: window_data.current_count + 1}
      else
        window_data
      end
    
    {allowed?, remaining, new_window_data}
  end

  @doc """
  Calculate retry_after in seconds for a blocked request.
  """
  @spec calculate_retry_after(window_data(), pos_integer(), integer()) :: pos_integer()
  def calculate_retry_after(window_data, window_seconds, now) do
    window_ms = window_seconds * 1000
    time_in_window = now - window_data.window_start
    time_until_next_window = window_ms - time_in_window
    
    # Round up to next second
    ceil(time_until_next_window / 1000)
  end

  # Private functions

  defp new_window(now, window_seconds) do
    window_ms = window_seconds * 1000
    window_start = div(now, window_ms) * window_ms
    
    %{
      current_count: 0,
      previous_count: 0,
      window_start: window_start
    }
  end

  defp roll_window_if_needed(window_data, now, window_ms) do
    expected_window_start = div(now, window_ms) * window_ms
    
    if window_data.window_start < expected_window_start do
      # Check if we're in the immediately next window or further
      windows_passed = div(expected_window_start - window_data.window_start, window_ms)
      
      if windows_passed == 1 do
        # Roll to next window, current becomes previous
        %{
          current_count: 0,
          previous_count: window_data.current_count,
          window_start: expected_window_start
        }
      else
        # More than one window passed, reset everything
        %{
          current_count: 0,
          previous_count: 0,
          window_start: expected_window_start
        }
      end
    else
      window_data
    end
  end
end

