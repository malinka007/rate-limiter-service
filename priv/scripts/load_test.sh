#!/bin/bash

# Load testing script using curl and parallel execution
# Requires: curl, parallel (GNU parallel)

set -e

BASE_URL="${BASE_URL:-http://localhost:4000}"
NUM_REQUESTS="${NUM_REQUESTS:-1000}"
CONCURRENCY="${CONCURRENCY:-100}"

echo "================================================================================"
echo "Rate Limiter Load Test"
echo "================================================================================"
echo ""
echo "Configuration:"
echo "  Base URL:     $BASE_URL"
echo "  Requests:     $NUM_REQUESTS"
echo "  Concurrency:  $CONCURRENCY"
echo ""

# Check if server is up
echo "Checking if service is running..."
if ! curl -f -s "${BASE_URL}/api/v1/health" > /dev/null; then
    echo "❌ Service is not responding at ${BASE_URL}"
    echo "   Please start the service first with: mix phx.server"
    exit 1
fi
echo "✓ Service is running"
echo ""

# Test 1: Rate limit endpoint
echo "Test 1: POST /api/v1/ratelimit"
echo "----------------------------------------"

START_TIME=$(date +%s%N)

seq 1 "$NUM_REQUESTS" | parallel -j "$CONCURRENCY" --bar \
  'curl -s -X POST '"${BASE_URL}"'/api/v1/ratelimit \
    -H "Content-Type: application/json" \
    -d "{\"client_id\":\"client_{}\",\"resource\":\"api\"}" \
    > /dev/null'

END_TIME=$(date +%s%N)
DURATION=$(( (END_TIME - START_TIME) / 1000000 ))  # Convert to ms
THROUGHPUT=$(echo "scale=2; $NUM_REQUESTS * 1000 / $DURATION" | bc)

echo ""
echo "Results:"
echo "  Duration:     ${DURATION} ms"
echo "  Throughput:   ${THROUGHPUT} req/s"
echo ""

# Test 2: Configuration endpoint
echo "Test 2: POST /api/v1/configure"
echo "----------------------------------------"

RESPONSE=$(curl -s -X POST "${BASE_URL}/api/v1/configure" \
  -H "Content-Type: application/json" \
  -d '{"window_seconds":60,"requests_per_window":1000}')

echo "Response: $RESPONSE"
echo ""

# Test 3: Health check
echo "Test 3: GET /api/v1/health"
echo "----------------------------------------"

RESPONSE=$(curl -s "${BASE_URL}/api/v1/health")
echo "Response: $RESPONSE"
echo ""

echo "================================================================================"
echo "Load Test Complete"
echo "================================================================================"

