#!/bin/bash

# API usage examples for the rate limiter service

set -e

BASE_URL="${BASE_URL:-http://localhost:4000}"

echo "================================================================================"
echo "Rate Limiter API Examples"
echo "================================================================================"
echo ""
echo "Base URL: $BASE_URL"
echo ""

# Health check
echo "1. Health Check"
echo "   GET /api/v1/health"
echo "   ----------------------------------------"
curl -s "${BASE_URL}/api/v1/health" | jq '.'
echo ""
echo ""

# Configure rate limiter
echo "2. Configure Rate Limiter"
echo "   POST /api/v1/configure"
echo "   ----------------------------------------"
echo "   Setting: 60 second window, 10 requests per window"
curl -s -X POST "${BASE_URL}/api/v1/configure" \
  -H "Content-Type: application/json" \
  -d '{
    "window_seconds": 60,
    "requests_per_window": 10
  }' | jq '.'
echo ""
echo ""

# Make some rate limit checks
echo "3. Check Rate Limit (Should be allowed)"
echo "   POST /api/v1/ratelimit"
echo "   ----------------------------------------"
for i in {1..3}; do
  echo "   Request $i:"
  curl -s -X POST "${BASE_URL}/api/v1/ratelimit" \
    -H "Content-Type: application/json" \
    -d '{
      "client_id": "example_client",
      "resource": "api"
    }' | jq '.'
  sleep 0.5
done
echo ""

# Exceed rate limit
echo "4. Exceed Rate Limit"
echo "   Making 10 rapid requests..."
echo "   ----------------------------------------"
for i in {1..10}; do
  RESPONSE=$(curl -s -X POST "${BASE_URL}/api/v1/ratelimit" \
    -H "Content-Type: application/json" \
    -d '{"client_id": "rate_limit_test", "resource": "api"}')
  
  ALLOWED=$(echo "$RESPONSE" | jq -r '.allowed')
  REMAINING=$(echo "$RESPONSE" | jq -r '.remaining')
  
  if [ "$ALLOWED" = "true" ]; then
    echo "   Request $i: ✓ Allowed (remaining: $REMAINING)"
  else
    RETRY_AFTER=$(echo "$RESPONSE" | jq -r '.retry_after')
    echo "   Request $i: ✗ Denied (retry after: ${RETRY_AFTER}s)"
  fi
done
echo ""
echo ""

# Different clients
echo "5. Different Clients (Independent Limits)"
echo "   ----------------------------------------"
for client in "client_a" "client_b" "client_c"; do
  RESPONSE=$(curl -s -X POST "${BASE_URL}/api/v1/ratelimit" \
    -H "Content-Type: application/json" \
    -d "{\"client_id\": \"$client\", \"resource\": \"api\"}")
  
  REMAINING=$(echo "$RESPONSE" | jq -r '.remaining')
  echo "   $client: remaining = $REMAINING"
done
echo ""
echo ""

# Error cases
echo "6. Error Cases"
echo "   ----------------------------------------"

echo "   Missing client_id:"
curl -s -X POST "${BASE_URL}/api/v1/ratelimit" \
  -H "Content-Type: application/json" \
  -d '{"resource": "api"}' | jq '.'
echo ""

echo "   Missing resource:"
curl -s -X POST "${BASE_URL}/api/v1/ratelimit" \
  -H "Content-Type: application/json" \
  -d '{"client_id": "test"}' | jq '.'
echo ""

echo "   Invalid configuration:"
curl -s -X POST "${BASE_URL}/api/v1/configure" \
  -H "Content-Type: application/json" \
  -d '{"window_seconds": -1, "requests_per_window": 100}' | jq '.'
echo ""

echo "================================================================================"
echo "Examples Complete"
echo "================================================================================"

