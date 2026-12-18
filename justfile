# List available recipes.
help:
    @just --list

# Rebuild the linter image with latest dependencies; downloads dependencies.
build-linter-image: (_super-linter "build")

# Check formatting without modifying files; runs the container.
format-check: (_super-linter "format-check")

# Format repository files using the container.
format: (_super-linter "format")

# Run shell, Python, Lua, JSON, Markdown, YAML, Dockerfile, GitHub Actions, security, and TOML checks.
lint: (_super-linter "lint")

# Run formatting and lint checks without modifying files.
check: (_super-linter "check")

# Apply formatting and supported lint fixes; remaining lint errors still fail.
fix: (_super-linter "fix")

# Run isolated Python, module, and Zsh/mise startup tests in the container.
test: (_super-linter "test")

# Run the host-specific Zsh/mise startup test using Homebrew and antidote.
test-startup:
    bash zsh/test-mise-startup.sh

# Create an Ubuntu VM and test the full installation; downloads dependencies and keeps the VM.
test-vm:
    {{ if os() == "windows" { "python" } else { "python3" } }} script/vm-test/run.py

# Build documentation in an isolated container snapshot.
docs-check: (_super-linter "docs-check")

# Serve the built documentation locally with review annotations.
docs-review:
    python3 script/review-docs.py

# Install the repository pre-commit hook by setting local core.hooksPath.
install-hooks:
    git config --local core.hooksPath .githooks

# Show differences between encrypted work secrets in the repo and local files.
work-secrets-diff:
    python3 macos-work.optional/sync-secrets.py diff

# Import local work secrets into macos-work.optional/secrets/*.age (encrypts changed files).
work-secrets-import:
    python3 macos-work.optional/sync-secrets.py import

# Apply encrypted work secrets from the repo to local paths and run post-decrypt hooks.
work-secrets-apply:
    python3 macos-work.optional/sync-secrets.py apply

[private]
_super-linter mode:
    @python3 superlinter/super-linter.py {{quote(mode)}}
