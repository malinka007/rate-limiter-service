# Contributing to Rate Limiter Service

Thank you for your interest in contributing to this project!

## Development Setup

1. Fork and clone the repository
2. Install Elixir/Erlang (see SETUP.md)
3. Install dependencies: `mix deps.get`
4. Run tests: `mix test`

## Making Changes

1. Create a feature branch: `git checkout -b feature/your-feature`
2. Make your changes
3. Run quality checks: `make quality`
4. Run tests: `make test`
5. Commit your changes with clear messages
6. Push and create a pull request

## Code Style

- Follow Elixir conventions
- Run `mix format` before committing
- Ensure `mix credo --strict` passes
- Add tests for new functionality
- Update documentation as needed

## Testing

- Write tests for all new features
- Ensure existing tests pass
- Include edge cases
- Add concurrency tests if relevant

## Documentation

- Update README.md if adding features
- Add @moduledoc and @doc for public functions
- Include examples in documentation
- Update DESIGN.md for architectural changes

## Pull Request Process

1. Ensure all tests pass
2. Update documentation
3. Describe your changes clearly
4. Reference any related issues
5. Wait for review

Thank you for contributing!

