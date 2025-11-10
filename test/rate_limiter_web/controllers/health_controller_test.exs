defmodule RateLimiterWeb.HealthControllerTest do
  use RateLimiterWeb.ConnCase, async: true

  describe "GET /api/v1/health" do
    test "returns healthy status", %{conn: conn} do
      conn = get(conn, ~p"/api/v1/health")
      
      assert %{
        "status" => "healthy",
        "service" => "rate-limiter",
        "timestamp" => timestamp,
        "version" => version
      } = json_response(conn, 200)
      
      assert is_binary(timestamp)
      assert is_binary(version)
    end
  end
end

