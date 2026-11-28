# Docker

[Docker](https://www.docker.com/) runs applications in containers. This module provides the [Docker CLI](https://docs.docker.com/reference/cli/docker/), [Compose](https://docs.docker.com/compose/) for defining and running multi-container applications, and [Buildx](https://docs.docker.com/build/buildx/) for building container images, but not a Docker engine. `mise exec -- docker info` must succeed, so start the engine and grant the user access before running the installer.

The installer creates or replaces `docker-compose` and `docker-buildx` symlinks in `${DOCKER_CONFIG:-$HOME/.docker}/cli-plugins`, potentially replacing existing plugins at those names. These links select the current mise-managed versions, including after automatic updates. The plugins require `mise` on `PATH` when Docker runs them. Existing version-specific links created by this module are migrated when the corresponding plugin updates. Automatic updates leave unrelated plugins at those paths unchanged.

If mise cannot resolve executable Compose and Buildx plugins, setup stops. Check the module's mise configuration and resolve any unmanaged configuration conflict described in the [configuration reference](../configuration.md), then rerun the installer.
