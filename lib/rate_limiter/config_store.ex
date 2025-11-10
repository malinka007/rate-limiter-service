defmodule RateLimiter.ConfigStore do
  @moduledoc """
  Manages global rate limit configuration.
  
  Uses an Agent for simple, thread-safe state management.
  Configuration can be updated atomically without service restart.
  """
  use Agent

  require Logger

  @type config :: %{
    window_seconds: pos_integer(),
    requests_per_window: pos_integer()
  }

  def start_link(_opts) do
    initial_config = %{
      window_seconds: Application.get_env(:rate_limiter, :default_window_seconds, 60),
      requests_per_window: Application.get_env(:rate_limiter, :default_requests_per_window, 100)
    }

    Logger.info("Starting ConfigStore with config: #{inspect(initial_config)}")
    Agent.start_link(fn -> initial_config end, name: __MODULE__)
  end

  @doc """
  Get the current rate limit configuration.
  """
  @spec get_config() :: config()
  def get_config do
    Agent.get(__MODULE__, & &1)
  end

  @doc """
  Update the rate limit configuration.
  
  ## Examples
  
      iex> ConfigStore.update_config(%{window_seconds: 120, requests_per_window: 200})
      :ok
  """
  @spec update_config(config()) :: :ok
  def update_config(new_config) when is_map(new_config) do
    with :ok <- validate_config(new_config) do
      Agent.update(__MODULE__, fn _current -> new_config end)
      Logger.info("Configuration updated: #{inspect(new_config)}")
      :ok
    end
  end

  @doc """
  Validate configuration parameters.
  """
  @spec validate_config(map()) :: :ok | {:error, String.t()}
  def validate_config(%{window_seconds: window, requests_per_window: requests}) 
      when is_integer(window) and window > 0 and is_integer(requests) and requests > 0 do
    :ok
  end

  def validate_config(%{window_seconds: window, requests_per_window: _requests}) 
      when not is_integer(window) or window <= 0 do
    {:error, "window_seconds must be a positive integer"}
  end

  def validate_config(%{window_seconds: _window, requests_per_window: requests}) 
      when not is_integer(requests) or requests <= 0 do
    {:error, "requests_per_window must be a positive integer"}
  end

  def validate_config(_) do
    {:error, "configuration must include window_seconds and requests_per_window"}
  end
end

