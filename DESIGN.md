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

### Algorithm: Sliding Window Counter

**Selection Rationale:**
- Better accuracy than fixed window (no boundary reset spike)
- More memory-efficient than sliding log (O(1) vs O(N) per client)
- Simpler than token bucket for configuration reasoning

**Implementation:**
- Store two counters per client: current window and previous window
- Calculate allowance based on weighted average
- Atomic updates using ETS `:update_counter`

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

## Operational Considerations

- **Deployment**: Docker Compose for local, Kubernetes for production
- **Monitoring**: Telemetry + Prometheus + Grafana dashboards
- **Logging**: Structured JSON logs with correlation IDs
- **Configuration**: Environment variables with validation
- **Health checks**: HTTP liveness and readiness probes

---

**Document Version**: 1.0  
**Date**: November 2025

