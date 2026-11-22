# Docker

The installer installs the Docker CLI, Compose, and Buildx through mise. It does not install a Docker engine. `mise exec -- docker info` must succeed, so start the engine and grant the user access before running the installer.

The installer creates or replaces `docker-compose` and `docker-buildx` symlinks in `${DOCKER_CONFIG:-$HOME/.docker}/cli-plugins`, potentially replacing existing plugins at those names.
