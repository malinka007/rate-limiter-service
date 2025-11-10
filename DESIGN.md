# Rate Limiter Service - Design Document

## Technology Stack Decision

### Context

This document outlines the technology selection for implementing a high-performance rate limiter service that meets the following requirements:
- Handle 1000+ requests per second
- Sub-10ms latency per decision
- Thread-safe concurrent request handling
- In-memory state management (extensible to distributed storage)

### Technology Evaluation

#### Go vs Elixir Analysis

**Go Advantages:**
- **Lower latency floor**: Go's compiled nature and efficient runtime typically achieve sub-millisecond p99 latency
- **Simpler deployment**: Single static binary with no runtime dependencies
- **Resource efficiency**: Lower baseline memory footprint (~10-20MB vs ~40-60MB)
- **Industry prevalence**: Go is the de facto standard for infrastructure services in cloud-native ecosystems
- **Easier operations**: Built-in profiling (pprof), straightforward debugging, predictable performance characteristics

**Elixir Advantages:**
- **Superior concurrency model**: BEAM VM's actor model and lightweight processes are purpose-built for concurrent state management
- **Fault tolerance**: OTP supervision trees provide built-in resilience and self-healing capabilities
- **Hot code reloading**: Zero-downtime deployments without connection drops
- **Distributed systems primitives**: Native support for clustering and distributed state (future extensibility)
- **ETS performance**: Erlang Term Storage provides microsecond-level concurrent key-value access
- **Developer productivity**: Pattern matching, immutability, and functional paradigms reduce bug surface area

**Technical Assessment:**
Both technologies exceed the performance requirements by significant margins. Go would provide ~2-5x better raw throughput and ~2-3x lower latency at the 99th percentile. However, Elixir meets all requirements comfortably while offering architectural advantages for future evolution.

### Decision: Elixir/Phoenix + OTP

**Rationale:**

1. **Team Competency & Velocity**
   - Team has existing Elixir expertise and production experience
   - Time-to-production is significantly shorter (estimated 3-5 days vs 7-10 days with Go)
   - Lower risk of subtle concurrency bugs due to team's familiarity with OTP patterns
   - Existing monitoring, observability, and deployment pipelines are Elixir-native

2. **Business Alignment**
   - Meeting performance requirements is table stakes; exceeding them by 5x vs 10x doesn't impact business outcomes
   - Faster delivery time allows for earlier validation and iteration
   - Operational expertise reduces incident response time and mean-time-to-resolution
   - Lower cognitive overhead enables team to focus on business logic rather than infrastructure primitives

3. **Architectural Fit**
   - Rate limiting is fundamentally a stateful concurrency problem, which aligns with OTP's design philosophy
   - Built-in fault tolerance reduces operational burden
   - Future requirements (distributed rate limiting, dynamic configuration) are natural extensions in Elixir

4. **Risk Management**
   - Learning a new stack introduces multiple risk vectors: subtle bugs, performance surprises, operational unknowns
   - While the team is capable of learning Go, doing so under delivery pressure increases defect probability
   - Elixir's "let it crash" philosophy and supervisor trees provide safety nets

**Trade-offs Accepted:**
- Slightly higher resource utilization (acceptable given modern infrastructure costs)
- Larger deployment artifact (mitigated with Docker)
- Smaller hiring pool for future team growth (mitigated by cross-training opportunities)

### Performance Expectations (Elixir)

Based on benchmarks of similar systems:
- Expected throughput: 10,000-50,000 req/s per node
- Expected latency: p50 < 1ms, p99 < 5ms, p99.9 < 10ms
- Memory footprint: ~100-200MB under load
- GC pauses: < 1ms (incremental per-process GC)

**Performance Validation Strategy:**
- Load testing with wrk/k6 to demonstrate 5x headroom above requirements
- Continuous profiling in production (using :observer and telemetry)
- Latency budgets with alerting at p99 > 8ms

## Architecture Overview

### Core Components

1. **RateLimiter.Limiter** (GenServer)
   - Owns ETS table for rate limit state
   - Implements sliding window counter algorithm
   - Handles cleanup of expired entries

2. **RateLimiter.ConfigStore** (Agent)
   - Manages global rate limit configuration
   - Provides atomic config updates
   - Notifies limiter of configuration changes

3. **RateLimiterWeb** (Phoenix)
   - HTTP API layer (JSON)
   - Input validation and error handling
   - Telemetry instrumentation

4. **Supervision Tree**
   - Application supervisor orchestrates fault tolerance
   - :one_for_one strategy ensures isolated failures
   - Process registry for service discovery

### Request Flow

The following diagram illustrates the complete request flow, including optional authentication and the atomic rate limit check:

```mermaid
sequenceDiagram
    participant Client
    participant Phoenix as Phoenix Endpoint
    participant Auth as ApiKeyAuth Plug
    participant Controller as RateLimitController
    participant GenServer as Limiter (GenServer)
    participant ETS as ETS Table
    participant Config as ConfigStore (Agent)

    Note over Client,Config: Request with Authentication Enabled
    
    Client->>Phoenix: POST /api/v1/ratelimit<br/>{client_id, resource}
    Phoenix->>Auth: call(conn, opts)
    
    alt Authentication Enabled
        Auth->>Auth: Check REQUIRE_API_KEY config
        alt API Key Present & Valid
            Auth->>Controller: ✓ Authenticated (X-API-Key header)
            Note over Auth: Sets conn.authenticated = true
        else API Key Missing/Invalid
            Auth-->>Client: 401 Unauthorized<br/>{"error": "Missing/Invalid API key"}
            Note over Auth,Client: Request rejected at auth layer
        end
    else Authentication Disabled
        Auth->>Controller: ✓ Pass through (no auth check)
    end

    Note over Controller,Config: Rate Limit Check (Atomic via GenServer)
    
    Controller->>Controller: Validate params<br/>(client_id, resource)
    Controller->>GenServer: GenServer.call(:check_rate_limit, ...)
    
    Note over GenServer: Serialized access ensures atomicity<br/>Prevents read-check-write race conditions
    
    GenServer->>Config: ConfigStore.get_config()
    Config-->>GenServer: {window_seconds, requests_per_window}
    
    GenServer->>ETS: :ets.lookup(key)
    ETS-->>GenServer: Current window data or nil
    
    GenServer->>GenServer: SlidingWindow.check_limit()<br/>Calculate if request allowed
    
    alt Request Allowed
        GenServer->>ETS: :ets.insert(key, new_window_data)
        Note over GenServer,ETS: Atomically update counter
        GenServer-->>Controller: {:ok, %{allowed: true, remaining: N}}
        Controller-->>Client: 200 OK<br/>{"allowed": true, "remaining": N}
    else Rate Limit Exceeded
        GenServer-->>Controller: {:ok, %{allowed: false, retry_after: N}}
        Controller-->>Client: 429 Too Many Requests<br/>{"allowed": false, "retry_after": N}
    end
    
    Note over Client,Config: All operations complete in <1ms (p99)
```

**Key Design Points:**

1. **Authentication Layer**: Optional API key validation at the plug layer before business logic
2. **Atomic Rate Check**: GenServer.call ensures serialized access to prevent race conditions
3. **In-Memory Performance**: ETS provides microsecond-level read/write operations
4. **Configuration Flexibility**: ConfigStore allows runtime updates without restarts
5. **Clear Error Boundaries**: Authentication failures (401) vs Rate limit exceeded (429)

### Algorithm: Sliding Window Counter

**Selection Rationale:**
- Better accuracy than fixed window (no boundary reset spike)
- More memory-efficient than sliding log (O(1) vs O(N) per client)
- Simpler than token bucket for configuration reasoning

**Implementation:**
- Store two counters per client: current window and previous window
- Calculate allowance based on weighted average
- Atomic updates using ETS `:update_counter`

### Authentication and Security

**Decision: Optional API Key Authentication**

The service implements configurable API key authentication to support different deployment models:

**Deployment Model 1: Internal VPC (Auth Disabled - Default)**
- **Use Case**: Rate limiter deployed within trusted network boundary (same VPC as clients)
- **Security Model**: Network perimeter provides authentication and isolation
- **Performance**: Zero authentication overhead (~0μs)
- **Configuration**: `REQUIRE_API_KEY=false` (default)

**Rationale:**
- For internal microservices, network security is often sufficient
- Eliminates ~50-100μs per request (header parsing, key comparison)
- Reduces failure modes (no key rotation, expiry, or distribution concerns)
- Maintains sub-1ms latency budget
- Appropriate for "single machine" constraint in requirements (trusted deployment)

**Deployment Model 2: Edge/Multi-tenant (Auth Enabled)**
- **Use Case**: Rate limiter exposed to untrusted networks or managing multiple tenants
- **Security Model**: API key provides client authentication and attribution
- **Performance**: ~50-100μs additional latency (constant-time key comparison)
- **Configuration**: `REQUIRE_API_KEY=true` + `API_KEYS` environment variable

**Benefits:**
- Client attribution for audit logs and per-client limits
- Access revocation capability
- Defense-in-depth security posture
- Prevents unauthorized usage

**Implementation Details:**
- API keys provided via `X-API-Key` HTTP header
- Constant-time comparison prevents timing attacks
- Keys configurable via environment variables (comma-separated)
- Failed auth attempts logged for security monitoring

**Future Enhancements:**
- mTLS for certificate-based authentication (zero app-layer overhead)
- JWT tokens for per-request claims (user ID, tenant ID)
- Rate limit per API key (client-specific quotas)
- Key rotation and expiry policies

**Trade-off Analysis:**

| Factor | No Auth (VPC) | API Key | mTLS |
|--------|---------------|---------|------|
| Latency Overhead | 0μs | ~50-100μs | ~0μs (at connection) |
| Security Model | Network perimeter | Application layer | Transport layer |
| Operational Complexity | Low | Medium | High |
| Client Attribution | No | Yes | Yes |
| Recommended For | Internal services | Edge deployment | High-security |

**Environment Variables:**
```bash
# Disable authentication (default for VPC deployment)
REQUIRE_API_KEY=false

# Enable authentication with API keys
REQUIRE_API_KEY=true
API_KEYS=key1,key2,key3
```

### Extensibility Points

1. **Storage Backend Interface**
   - Current: ETS (in-memory, single-node)
   - Future: Redis adapter for distributed rate limiting
   - Future: PostgreSQL for durable audit logs

2. **Rate Limit Strategies**
   - Current: Global configuration
   - Future: Per-client custom limits
   - Future: Resource-based limits
   - Future: Dynamic limits based on system load

3. **Observability**
   - Telemetry events for all operations
   - OpenTelemetry integration points
   - Prometheus metrics export

## Future Enhancements (depending on the need)

The current architecture is designed with extensibility in mind. The following enhancements can be implemented with minimal changes to the core system:

### 1. Per-Client and Per-Group Rate Limits

**Current State**: Single global rate limit configuration applies to all clients.

**Future State**: Hierarchical rate limit configuration with per-client and per-group overrides.

**Use Cases:**
- Premium tier customers get higher limits
- Internal services bypass rate limiting
- Trial users get restricted access
- Partner APIs have custom SLAs

**Implementation Approach:**

```elixir
# Enhanced configuration structure
%{
  default: %{
    window_seconds: 60,
    requests_per_window: 1000
  },
  groups: %{
    "premium" => %{window_seconds: 60, requests_per_window: 10000},
    "enterprise" => %{window_seconds: 60, requests_per_window: 50000},
    "trial" => %{window_seconds: 60, requests_per_window: 100}
  },
  clients: %{
    "vip_client_123" => %{window_seconds: 60, requests_per_window: 100000},
    "internal_service" => %{window_seconds: 60, requests_per_window: :unlimited}
  }
}
```

**Lookup Hierarchy:**
1. Check client-specific configuration
2. Fall back to group configuration (if client belongs to a group)
3. Fall back to default configuration

**Required Changes:**
- **ConfigStore**: Add hierarchical lookup logic (~100 LOC)
- **API Endpoints**: 
  - `POST /api/v1/configure/client/:client_id` - Set client-specific limit
  - `POST /api/v1/configure/group/:group_id` - Set group limit
  - `GET /api/v1/limits/:client_id` - Query effective limit for a client
- **Request Payload**: Optional `group` parameter for group membership
- **Storage**: ETS table for client-to-group mappings
- **Tests**: Hierarchy resolution, fallback behavior

**Estimated Effort**: 1-2 days

**Backward Compatibility**: Fully backward compatible. Existing global config becomes the "default" tier.

### 2. Distributed Rate Limiting with Redis

**Current State**: Single-node rate limiting using ETS (in-memory).

**Future State**: Distributed rate limiting across multiple nodes using Redis as shared state store.

**Use Cases:**
- Horizontal scaling across multiple rate limiter instances
- Global rate limits across regions
- Persistent rate limit state (survives restarts)

**Implementation Approach:**
- Create `RateLimiter.Storage` behavior with `check_and_increment/3` callback
- Implement `RateLimiter.Storage.ETS` adapter (current implementation)
- Implement `RateLimiter.Storage.Redis` adapter using Redix library
- Use Lua scripts for atomic Redis operations
- Configuration: `STORAGE_BACKEND=redis` or `STORAGE_BACKEND=ets`

**Trade-offs:**
- **Latency**: Redis adds ~1-5ms per request (network + serialization)
- **Complexity**: Requires Redis deployment and monitoring
- **Benefit**: True distributed rate limiting, no per-node limits

**Estimated Effort**: 3-5 days

### 3. Dynamic Rate Limiting Based on System Load

**Use Case**: Automatically reduce limits during high load to protect backend services.

**Implementation Approach:**
- Monitor system metrics (CPU, memory, ETS table size)
- Dynamically adjust rate limits based on thresholds
- Gradual reduction/increase to avoid sudden changes
- Telemetry events for limit adjustments

**Example:**
```elixir
# Normal load: 1000 req/min
# 80% CPU: reduce to 800 req/min
# 90% CPU: reduce to 500 req/min
# 95% CPU: reduce to 200 req/min
```

**Estimated Effort**: 2-3 days

### 4. Rate Limit Audit Logs

**Use Case**: Compliance, debugging, analytics on rate limit violations.

**Implementation Approach:**
- Stream telemetry events to external log aggregation (e.g., Elasticsearch, Splunk)
- Store denials in append-only log
- Query API: `GET /api/v1/audit?client_id=X&from=T1&to=T2`

**Data Captured:**
- Timestamp
- Client ID
- Resource
- Allowed/Denied
- Current limit
- Retry-after value

**Estimated Effort**: 2-3 days

### 5. Advanced Algorithms

Beyond sliding window counter:

- **Token Bucket**: Better burst handling, smooth rate limiting
- **Leaky Bucket**: Constant output rate, queue management
- **Adaptive Window**: Adjust window size based on traffic patterns

Each algorithm can be implemented as a separate module implementing the `check_limit/4` behavior.

**Estimated Effort**: 1-2 days per algorithm

### Implementation Priority (if needed)

Based on typical production requirements:

1. **High Priority**: Per-client/group limits (most common request)
2. **Medium Priority**: Redis backend (for horizontal scaling)
3. **Medium Priority**: Audit logs (compliance requirement)
4. **Low Priority**: Dynamic limiting (advanced optimization)
5. **Low Priority**: Alternative algorithms (niche use cases)

All enhancements are designed to be additive and maintain backward compatibility with the current implementation.

## Operational Considerations

- **Deployment**: Docker Compose for local, Kubernetes for production
- **Monitoring**: Telemetry + Prometheus + Grafana dashboards
- **Logging**: Structured JSON logs with correlation IDs
- **Configuration**: Environment variables with validation
- **Health checks**: HTTP liveness and readiness probes

---

**Document Version**: 1.0  
**Date**: November 2025

