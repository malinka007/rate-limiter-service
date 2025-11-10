# Setup Guide


### Version Management
- **asdf** or **mise** (modern alternative) - manages Erlang and Elixir versions 
- **.tool-versions** file - pins versions per project (like .python-version)

### Dependency Management
- **Mix** - Elixir's built-in build tool (like pip + virtualenv + pytest combined)
- **mix.exs** - dependency file (like requirements.txt/pyproject.toml)
- **mix.lock** - lockfile (like poetry.lock)
- Dependencies install per-project in **_build/** directory (like venv)

## Installation Options

### Option 1: Native Installation (Recommended for Development)

#### Install asdf (version manager)
```bash
# macOS
brew install asdf

# Add to your ~/.zshrc
echo -e "\n. $(brew --prefix asdf)/libexec/asdf.sh" >> ~/.zshrc
source ~/.zshrc
```

#### Install Erlang and Elixir via asdf
```bash
# Add plugins
asdf plugin add erlang
asdf plugin add elixir

# Install versions (this project will use)
asdf install erlang 26.2.1
asdf install elixir 1.16.0-otp-26

# Set global or local (per project)
cd /Users/marinagulakova/Programming/github/rate-limiter-service
asdf local erlang 26.2.1
asdf local elixir 1.16.0-otp-26
```

**Note**: Erlang compilation takes 10-20 minutes on first install.

### Option 2: Docker Only (No Local Install)

Just install Docker Desktop and use our docker-compose setup. No Erlang/Elixir needed on host.

## Project Setup Steps

### Step 1: Initialize Phoenix Project (Native)

```bash
# Install Phoenix generator
mix archive.install hex phx_new

# Create project (API-only, no database, no assets)
mix phx.new rate_limiter \
  --app rate_limiter \
  --module RateLimiter \
  --no-ecto \
  --no-html \
  --no-assets \
  --no-mailer \
  --no-dashboard

cd rate_limiter

# Install dependencies
mix deps.get

# Verify installation
mix test
```

### Step 2: Project Structure

We'll organize the code as follows:

```
rate_limiter/
├── lib/
│   ├── rate_limiter/
│   │   ├── application.ex          # Application supervisor
│   │   ├── limiter.ex              # Core rate limiter GenServer
│   │   ├── config_store.ex         # Configuration management
│   │   ├── sliding_window.ex       # Algorithm implementation
│   │   └── telemetry.ex            # Metrics and monitoring
│   └── rate_limiter_web/
│       ├── controllers/
│       │   └── rate_limit_controller.ex
│       ├── router.ex
│       └── endpoint.ex
├── test/
│   ├── rate_limiter/
│   │   ├── limiter_test.exs
│   │   ├── sliding_window_test.exs
│   │   └── concurrent_test.exs     # Concurrency tests
│   └── rate_limiter_web/
│       └── controllers/
│           └── rate_limit_controller_test.exs
├── config/
│   ├── config.exs                  # Base config
│   ├── dev.exs                     # Development
│   ├── test.exs                    # Test
│   ├── prod.exs                    # Production
│   └── runtime.exs                 # Runtime (env vars)
├── priv/                           # Static files, scripts
├── mix.exs                         # Project definition & deps
├── mix.lock                        # Dependency lockfile
├── .tool-versions                  # asdf version pinning
├── Dockerfile                      # Production image
├── docker-compose.yml              # Local development
├── Makefile                        # Common commands
└── README.md                       # Updated instructions
```

### Step 3: Docker Setup

We'll create two Docker configurations:
1. **Dockerfile** - Production-ready multi-stage build
2. **docker-compose.yml** - Local development with hot reloading

### Step 4: Testing Strategy

```bash
# Unit tests
mix test

# Run with coverage
mix test --cover

# Concurrent stress test
mix test test/rate_limiter/concurrent_test.exs

# Benchmark (we'll add these)
mix run priv/scripts/benchmark.exs
```

### Step 5: Running the Service

#### Native (Development with Hot Reloading)
```bash
mix phx.server
# Service runs on http://localhost:4000
```

#### Docker Compose (Matches Production)
```bash
docker-compose up
# Service runs on http://localhost:4000
```

#### Production Build
```bash
docker build -t rate-limiter:latest .
docker run -p 4000:4000 -e SECRET_KEY_BASE=$(mix phx.gen.secret) rate-limiter:latest
```

## Next Steps

Let's build this step by step:
1. ✅ Create project structure
2. ✅ Set up Docker configuration
3. ✅ Implement core rate limiter
4. ✅ Add HTTP API endpoints
5. ✅ Write comprehensive tests
6. ✅ Add benchmarks
7. ✅ Documentation

Ready to start building?

