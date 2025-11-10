defmodule RateLimiterWeb.RateLimitControllerTest do
  use RateLimiterWeb.ConnCase, async: false

  alias RateLimiter.{Limiter, ConfigStore}

  setup do
    Limiter.clear_all()

    ConfigStore.update_config(%{
      window_seconds: 60,
      requests_per_window: 10
    })

    :ok
  end

  describe "POST /api/v1/ratelimit" do
    test "returns allowed true when under limit", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test_client",
        resource: "api"
      })

      assert %{
        "allowed" => true,
        "remaining" => remaining
      } = json_response(conn, 200)

      assert remaining == 9
    end

    test "returns allowed false when over limit", %{conn: conn} do
      # Make 10 requests to hit the limit
      for _ <- 1..10 do
        post(conn, ~p"/api/v1/ratelimit", %{
          client_id: "test_client",
          resource: "api"
        })
      end

      # 11th request should be denied
      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test_client",
        resource: "api"
      })

      assert %{
        "allowed" => false,
        "remaining" => 0,
        "retry_after" => retry_after
      } = json_response(conn, 200)

      assert is_integer(retry_after)
      assert retry_after > 0
    end

    test "returns error when client_id is missing", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/ratelimit", %{resource: "api"})

      assert %{"error" => error} = json_response(conn, 400)
      assert error =~ "client_id"
    end

    test "returns error when resource is missing", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/ratelimit", %{client_id: "test"})

      assert %{"error" => error} = json_response(conn, 400)
      assert error =~ "resource"
    end

    test "handles multiple clients independently", %{conn: conn} do
      # Client 1 makes requests
      for _ <- 1..5 do
        post(conn, ~p"/api/v1/ratelimit", %{
          client_id: "client1",
          resource: "api"
        })
      end

      # Client 2 should have full quota
      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "client2",
        resource: "api"
      })

      assert %{"allowed" => true, "remaining" => 9} = json_response(conn, 200)
    end

    test "rejects request with extra unknown fields", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test",
        resource: "api",
        something: "extra"
      })

      assert %{"error" => error} = json_response(conn, 400)
      assert error =~ "Unknown fields"
      assert error =~ "something"
    end

    test "rejects request with multiple extra fields", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test",
        resource: "api",
        extra1: "value1",
        extra2: "value2"
      })

      assert %{"error" => error} = json_response(conn, 400)
      assert error =~ "Unknown fields"
    end
  end

  describe "POST /api/v1/configure" do
    test "updates configuration successfully", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/configure", %{
        window_seconds: 120,
        requests_per_window: 200
      })

      assert %{
        "window_seconds" => 120,
        "requests_per_window" => 200
      } = json_response(conn, 200)

      # Verify configuration was actually updated
      config = ConfigStore.get_config()
      assert config.window_seconds == 120
      assert config.requests_per_window == 200
    end

    test "returns error for invalid window_seconds", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/configure", %{
        window_seconds: 0,
        requests_per_window: 100
      })

      assert %{"error" => _} = json_response(conn, 400)
    end

    test "returns error for invalid requests_per_window", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/configure", %{
        window_seconds: 60,
        requests_per_window: -1
      })

      assert %{"error" => _} = json_response(conn, 400)
    end

    test "returns error when fields are missing", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/configure", %{window_seconds: 60})

      assert %{"error" => _} = json_response(conn, 400)
    end

    test "rejects configuration with extra fields", %{conn: conn} do
      conn = post(conn, ~p"/api/v1/configure", %{
        window_seconds: 60,
        requests_per_window: 100,
        extra_field: "not_allowed"
      })

      assert %{"error" => error} = json_response(conn, 400)
      assert error =~ "Unknown fields"
      assert error =~ "extra_field"
    end

    test "new configuration applies immediately", %{conn: conn} do
      # Set very low limit
      post(conn, ~p"/api/v1/configure", %{
        window_seconds: 60,
        requests_per_window: 2
      })

      # Should only allow 2 requests
      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test",
        resource: "api"
      })
      assert %{"allowed" => true, "remaining" => 1} = json_response(conn, 200)

      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test",
        resource: "api"
      })
      assert %{"allowed" => true, "remaining" => 0} = json_response(conn, 200)

      conn = post(conn, ~p"/api/v1/ratelimit", %{
        client_id: "test",
        resource: "api"
      })
      assert %{"allowed" => false} = json_response(conn, 200)
    end
  end
end
