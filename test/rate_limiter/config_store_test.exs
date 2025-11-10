defmodule RateLimiter.ConfigStoreTest do
  use ExUnit.Case, async: false

  alias RateLimiter.ConfigStore

  describe "get_config/0" do
    test "returns initial configuration" do
      config = ConfigStore.get_config()
      
      assert is_map(config)
      assert is_integer(config.window_seconds)
      assert is_integer(config.requests_per_window)
      assert config.window_seconds > 0
      assert config.requests_per_window > 0
    end
  end

  describe "update_config/1" do
    test "updates configuration successfully" do
      new_config = %{
        window_seconds: 120,
        requests_per_window: 200
      }
      
      assert :ok = ConfigStore.update_config(new_config)
      assert ConfigStore.get_config() == new_config
      
      # Cleanup: restore default config
      ConfigStore.update_config(%{
        window_seconds: 60,
        requests_per_window: 100
      })
    end

    test "validates window_seconds is positive integer" do
      assert {:error, _} = ConfigStore.update_config(%{
        window_seconds: 0,
        requests_per_window: 100
      })
      
      assert {:error, _} = ConfigStore.update_config(%{
        window_seconds: -1,
        requests_per_window: 100
      })
    end

    test "validates requests_per_window is positive integer" do
      assert {:error, _} = ConfigStore.update_config(%{
        window_seconds: 60,
        requests_per_window: 0
      })
      
      assert {:error, _} = ConfigStore.update_config(%{
        window_seconds: 60,
        requests_per_window: -1
      })
    end

    test "validates required fields are present" do
      assert {:error, _} = ConfigStore.update_config(%{window_seconds: 60})
      assert {:error, _} = ConfigStore.update_config(%{requests_per_window: 100})
      assert {:error, _} = ConfigStore.update_config(%{})
    end
  end
end

