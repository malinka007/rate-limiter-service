# Quick Start Guide

Get the rate limiter service running in under 5 minutes!

## Fastest Start (Docker)

**Prerequisites**: Docker Desktop

```bash
# 1. Clone and enter directory
git clone <repo-url>
cd rate-limiter-service

# 2. Start the service
docker-compose up -d

# 3. Test it!
curl http://localhost:4000/api/v1/health
```

**The service is now running on http://localhost:4000**

## 🧪 API

### Make some requests:

```bash
# Configure rate limit: 10 requests per minute
curl -X POST http://localhost:4000/api/v1/configure \
  -H "Content-Type: application/json" \
  -d '{"window_seconds": 60, "requests_per_window": 10}'

# Check rate limit (should be allowed)
curl -X POST http://localhost:4000/api/v1/ratelimit \
  -H "Content-Type: application/json" \
  -d '{"client_id": "user123", "resource": "api"}'

# Response: {"allowed":true,"remaining":9}
```

### Run pre-made examples:

```bash
# Make scripts executable
chmod +x priv/scripts/*.sh

# Run comprehensive API examples
./priv/scripts/api_examples.sh
```

## See Performance

```bash
# Run benchmarks (requires mix to be installed)
mix run priv/scripts/benchmark.exs

# Or load test with curl (requires GNU parallel)
./priv/scripts/load_test.sh
```

## 🛑 Stop the Service

```bash
docker-compose down
```

## Development Setup (Optional)

Want to develop? Install Elixir:

```bash
# macOS with Homebrew
brew install asdf
asdf plugin add erlang
asdf plugin add elixir
cd rate-limiter-service
asdf install

# Install dependencies and run
mix deps.get
mix test
mix phx.server
```

## 📚 Next Steps

- Read [README.md](README.md) for comprehensive documentation
- Review [DESIGN.md](DESIGN.md) for architecture details
- Check [SETUP.md](SETUP.md) for detailed installation options
- Explore the code in `lib/rate_limiter/`

## ❓ Troubleshooting

**Port 4000 already in use?**
```bash
# Change port in docker-compose.yml or:
PORT=4001 docker-compose up
```

**Docker build fails?**
```bash
# Clean build
docker-compose down
docker-compose build --no-cache
docker-compose up
```

**Need help?**
- Check logs: `docker-compose logs -f`
- See [README.md](README.md) for more details

