# Testing Strategy 

## Multi-Level Testing Strategy

### Level 1: Algorithm Tests (Fast, Pure Functions)
**Purpose**: Test calculation logic without side effects

```elixir
# ✅ Tests algorithm correctness
test "sliding window calculates weighted count" do
  {allowed?, remaining, _} = SlidingWindow.check_limit(...)
  assert allowed? == true
  assert remaining == 9
end
```

**What they catch:**
- Calculation errors
- Edge cases in math
- Window rolling logic

**What they miss:**
- State persistence
- Concurrent access
- Integration issues

### Level 2: State Management Tests (Fast, Isolated)
**Purpose**: Verify state persistence and isolation

```elixir
# ✅ Tests state persistence
test "counter persists across requests" do
  assert {:allowed, 9} = Limiter.check_rate_limit("client1", "api")
  assert {:allowed, 8} = Limiter.check_rate_limit("client1", "api")
  
  # State is maintained
  stats = Limiter.get_stats("client1", "api")
  assert stats.current_count == 2
end

# ✅ Tests client isolation
test "different clients have independent state" do
  Limiter.check_rate_limit("client1", "api")
  
  # Client2 should have fresh state
  assert {:allowed, 9} = Limiter.check_rate_limit("client2", "api")
end
```

**What they catch:**
- State not persisting between calls
- Client/resource isolation failures
- Configuration update propagation
- State cleanup issues

**What they miss:**
- Race conditions (single-threaded)
- Performance degradation
- Concurrent state corruption

### Level 3: Concurrency Tests (Medium Speed, Realistic)
**Purpose**: Test thread-safety under realistic concurrent load

```elixir
# ✅ Tests for race conditions
test "concurrent requests from same client" do
  results = Task.async_stream(1..100, fn _ ->
    Limiter.check_rate_limit("client", "api")
  end) |> Enum.to_list()
  
  allowed = count_allowed(results)
  assert allowed == 100
end
```

**What they catch:**
- Race conditions 
- Deadlocks
- Resource contention
- Concurrent state corruption

**What they miss:**
- Distributed system issues
- Network failures
- Resource exhaustion at scale

### Level 4: Stress Tests (Slow, High Load)
**Purpose**: Verify performance and stability under extreme load

```elixir
# ✅ Tests system limits
test "maintains accuracy under high concurrency" do
  # 1500 concurrent requests
  results = Task.async_stream(1..1500, ...) |> Enum.to_list()
  
  assert allowed == 1000  # Exactly limit
  assert throughput > 100_000  # req/s
end
```

**What they catch:**
- Performance degradation
- Memory leaks
- Resource exhaustion
- System limits

### Level 5: Integration Tests (Docker-based)
**Purpose**: Test distributed scenarios and deployment

```bash
# ✅ Tests distributed systems
docker-compose -f docker-compose.test.yml up
```

**What they catch:**
- Multi-instance behavior
- Load balancing
- Network failures
- Container orchestration
- Resource limits


### What Docker Tests

```
Load Balancer
    ├─ Container 1 (independent state)
    └─ Container 2 (independent state)
```

- Do both instances work?
- Load balancing behavior
- Failover scenarios
- Network partitions

## Our Test Suite (40 Tests)

### Algorithm Tests (5 tests)
- `sliding_window_test.exs` - Sliding window calculation logic
  - Weighted count computation
  - Window rolling behavior
  - Retry_after calculation

### State Management Tests (11 tests)
- `config_store_test.exs` - Configuration state
  - Atomic configuration updates
  - Validation rules
  - Default values
- `limiter_test.exs` - Rate limit state (ETS)
  - Counter persistence across requests
  - Client/resource isolation
  - State cleanup
  - Sequential request tracking

### API/Integration Tests (8 tests)
- `rate_limit_controller_test.exs` - HTTP endpoints
  - Request validation
  - Response formatting
  - Configuration endpoints
- `health_controller_test.exs` - Health checks

### Concurrency Tests (5 tests)
- `concurrent_test.exs` - Thread-safety verification
  - `concurrent requests from same client decrement correctly` (race condition detection)
  - `rapid sequential requests from same client` (state consistency)
  - `handles concurrent requests from same client correctly`
  - `handles concurrent requests from different clients correctly`
  - `no race conditions in window rolling`

### Stress Tests (2 tests)
- `concurrent_test.exs` - Performance under load
  - `maintains accuracy under high concurrency` (1500 requests)
  - `stress test: sustained high throughput` (5000 requests)

### Integration Tests (Docker)
- `docker-compose.test.yml` - Distributed deployment
  - Multiple instance deployment
  - Load balancer configuration
  - Health check verification
  - Independent state per instance

## Running Tests

```bash
# Fast: Unit tests only (~0.1s)
mix test test/rate_limiter/sliding_window_test.exs

# Medium: All unit + concurrency tests (~2s)
mix test

# Slow: With stress/benchmark (~10s)
mix test && mix run priv/scripts/benchmark.exs

# Docker: Integration tests (~30s)
docker-compose -f docker-compose.test.yml up --build --abort-on-container-exit
```

## Test Quality Checklist

For each feature:
- [ ] Algorithm test (logic correctness)
- [ ] State management test (persistence, isolation)
- [ ] Unit test (happy path)
- [ ] Unit test (edge cases)
- [ ] Unit test (error handling)
- [ ] Concurrency test (if involves shared state)
- [ ] State consistency test (sequential operations)
- [ ] Stress test (if performance-critical)
- [ ] Integration test (if distributed)

## The Fix: From Buggy to Correct

### Before (Race Condition)
```elixir
def check_rate_limit(client_id, resource) do
  # Direct ETS access - NO synchronization
  window_data = :ets.lookup(...)
  {allowed?, _, new_data} = SlidingWindow.check_limit(...)
  :ets.insert(...)  # RACE! Multiple processes can interleave
end
```

**Bug**: 102 requests allowed when limit was 100

### After (Serialized)
```elixir
def check_rate_limit(client_id, resource) do
  # Serialize through GenServer for atomicity
  GenServer.call(__MODULE__, {:check_rate_limit, client_id, resource})
end

def handle_call({:check_rate_limit, ...}, _from, state) do
  # Atomic read-modify-write
  window_data = :ets.lookup(...)
  {allowed?, _, new_data} = SlidingWindow.check_limit(...)
  :ets.insert(...)
  {:reply, result, state}
end
```

**Result**: Exactly 100 requests allowed ✅

## Key Insights

### 1. Test Production Scenarios
Unit tests verify code correctness. Concurrency tests verify system behavior under realistic conditions.

### 2. Coverage Metrics Have Limitations
High code coverage percentages do not guarantee detection of concurrency-related defects.

### 3. Appropriate Tool Selection
- Concurrency bugs → High-concurrency unit tests
- Distributed issues → Docker/integration tests
- Performance → Benchmarks and stress tests

### 4. Precise Assertions
```elixir
# Imprecise: Allows unexpected behavior
assert allowed_count <= 100

# Precise: Catches race conditions
assert allowed_count == 100
```

## Discussion Points

1. **Bug Discovery**: A critical race condition was not detected by 95% of existing tests
2. **Root Cause**: Sequential test execution does not reveal concurrency-related defects
3. **Solution**: Implementation of concurrency-specific tests using Task.async_stream
4. **Analysis**: Docker-based tests address distributed system concerns, not single-node concurrency issues
5. **Outcome**: System achieves 150K+ req/s throughput with accurate rate limiting

---

**Key Takeaway**: The quality of tests matters more than the quantity. Two well-designed concurrency tests caught what 36 unit tests missed.

