# Integration Testing with Docker

## Purpose

These Docker-based tests verify scenarios that unit tests can't:

### What Docker Tests CAN Test ✅
- **Distributed rate limiting**: Multiple service instances with independent state
- **Load balancing**: Requests distributed across instances
- **Network failures**: Container restarts, network partitions
- **Resource limits**: Memory/CPU constraints
- **Service discovery**: Health checks, container orchestration

### What Docker Tests DON'T Test ❌
- **Single-node concurrency bugs**: These are tested by concurrent unit tests
- **Race conditions in shared memory**: Docker doesn't change the threading model
- **Algorithm correctness**: Unit tests are faster and more precise

## Current Limitation

**Note**: The current implementation uses in-memory ETS storage, meaning each container maintains independent state. This results in:

- Request to Instance 1: Consumes 1 of 100 quota
- Request to Instance 2: Consumes 1 of 100 quota (separate counter)
- Total allowed: 200 requests (not 100)

This is expected behavior for the current single-node design.

## Future Enhancement: Distributed Rate Limiting

To make rate limiting work across multiple instances, you would need:

1. **Shared storage** (Redis, PostgreSQL)
2. **Distributed coordination** (Phoenix.PubSub, distributed Erlang)
3. **Eventual consistency** handling

## Running Integration Tests

```bash
# Build and run all services
docker-compose -f docker-compose.test.yml up --build

# Run and remove containers after
docker-compose -f docker-compose.test.yml up --build --abort-on-container-exit --remove-orphans

# Clean up
docker-compose -f docker-compose.test.yml down
```

## Test Scenarios

### Scenario 1: Independent Instance State
```bash
# Request to instance 1
curl -X POST http://localhost:4001/api/v1/ratelimit \
  -H "Content-Type: application/json" \
  -d '{"client_id": "test", "resource": "api"}'
# Response: remaining=99

# Request to instance 2 (same client)
curl -X POST http://localhost:4002/api/v1/ratelimit \
  -H "Content-Type: application/json" \
  -d '{"client_id": "test", "resource": "api"}'
# Response: remaining=99 (independent state)
```

### Scenario 2: Load Balanced (Round-Robin)
```bash
# Through load balancer (alternates between instances)
for i in {1..5}; do
  curl -X POST http://localhost:8080/api/v1/ratelimit \
    -H "Content-Type: application/json" \
    -d "{\"client_id\": \"test\", \"resource\": \"api\"}"
done
```

## Technical Discussion

### Why Unit Tests Are More Effective for Race Condition Detection

The race condition bug we found earlier:
```elixir
# Two concurrent Elixir processes (same container):
Process 1: read count=99
Process 2: read count=99  # RACE!
```

Docker isolation does not address this issue because:
- Both processes are in the same container
- They share the same ETS table
- Docker isolation is at the container level, not process level

Appropriate test approach: High-concurrency unit test with `Task.async_stream`

### When Docker Tests Are Essential

```bash
# Test: Do both instances handle traffic?
docker-compose -f docker-compose.test.yml up

# Test: What happens when one instance dies?
docker kill rate-limiter-1

# Test: Resource constraints
docker stats rate-limiter-1

# Test: Network partition
docker network disconnect test-network rate-limiter-2
```

## Conclusion

Testing strategy by tool:
- 🔬 **Unit tests**: Algorithm correctness, concurrency bugs
- 🏗️ **Docker tests**: Distributed systems, deployment, operations
- 🔥 **Stress tests**: Performance, resource usage, limits

The concurrency bug was caught by stress tests, not Docker!

