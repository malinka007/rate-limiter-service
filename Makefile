.PHONY: help setup test docker-build docker-up docker-down clean benchmark

help: ## Show this help message
	@echo 'Usage: make [target]'
	@echo ''
	@echo 'Available targets:'
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "  %-20s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install dependencies
	mix deps.get
	mix deps.compile

compile: ## Compile the project
	mix compile

test: ## Run tests
	mix test

test-watch: ## Run tests in watch mode
	mix test.watch

test-cover: ## Run tests with coverage report
	mix coveralls.html
	@echo "Coverage report generated in cover/excoveralls.html"

format: ## Format code
	mix format

lint: ## Run linter (Credo)
	mix credo --strict

dialyzer: ## Run static analysis (Dialyzer)
	mix dialyzer

quality: ## Run all quality checks (format, lint, dialyzer)
	mix quality

benchmark: ## Run benchmark tests
	mix run priv/scripts/benchmark.exs

server: ## Start the Phoenix server (native)
	mix phx.server

docker-build: ## Build Docker image
	docker build -t rate-limiter:latest .

docker-up: ## Start services with docker-compose
	docker-compose up -d

docker-down: ## Stop services with docker-compose
	docker-compose down

docker-logs: ## View docker-compose logs
	docker-compose logs -f rate-limiter

docker-rebuild: ## Rebuild and restart Docker containers
	docker-compose down
	docker-compose build --no-cache
	docker-compose up -d

clean: ## Clean build artifacts
	mix clean
	rm -rf _build deps cover doc

release: ## Build a production release
	MIX_ENV=prod mix release

shell: ## Start IEx shell with application loaded
	iex -S mix

.DEFAULT_GOAL := help

