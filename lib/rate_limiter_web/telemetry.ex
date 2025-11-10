defmodule RateLimiterWeb.Telemetry do
  @moduledoc """
  Telemetry supervisor for metrics and monitoring.
  
  Provides observability into:
  - HTTP request metrics
  - Rate limiter decisions
  - System metrics (VM, process, etc)
  """
  use Supervisor
  import Telemetry.Metrics

  def start_link(arg) do
    Supervisor.start_link(__MODULE__, arg, name: __MODULE__)
  end

  @impl true
  def init(_arg) do
    children = [
      # Telemetry poller will execute the given period measurements
      {:telemetry_poller, measurements: periodic_measurements(), period: 10_000}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end

  def metrics do
    [
      # Phoenix Metrics
      summary("phoenix.endpoint.stop.duration",
        unit: {:native, :millisecond},
        tags: [:route]
      ),
      summary("phoenix.router_dispatch.stop.duration",
        tags: [:route],
        unit: {:native, :millisecond}
      ),

      # Rate Limiter Metrics
      counter("rate_limiter.check.allowed",
        description: "Number of allowed requests"
      ),
      counter("rate_limiter.check.denied", 
        description: "Number of denied requests",
        event_name: [:rate_limiter, :check],
        measurement: fn measurements -> 
          if measurements.allowed == 0, do: 1, else: 0
        end
      ),
      summary("rate_limiter.cleanup.deleted",
        description: "Number of entries cleaned up"
      ),

      # VM Metrics
      summary("vm.memory.total", unit: {:byte, :megabyte}),
      summary("vm.total_run_queue_lengths.total"),
      summary("vm.total_run_queue_lengths.cpu"),
      summary("vm.total_run_queue_lengths.io")
    ]
  end

  defp periodic_measurements do
    [
      # A module, function and arguments to be invoked periodically.
      {__MODULE__, :measure_ets_size, []}
    ]
  end

  @doc """
  Measure ETS table size periodically.
  """
  def measure_ets_size do
    try do
      size = :ets.info(:rate_limiter_storage, :size)
      memory = :ets.info(:rate_limiter_storage, :memory)
      
      :telemetry.execute(
        [:rate_limiter, :ets],
        %{size: size, memory: memory},
        %{}
      )
    rescue
      _ -> :ok
    end
  end
end

