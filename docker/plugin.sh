#!/usr/bin/env bash
set -e

plugin="${0##*/}"
case "$plugin" in
  docker-compose | docker-buildx) ;;
  *)
    printf 'Unknown Docker plugin: %s\n' "$plugin" >&2
    exit 1
    ;;
esac
exec mise exec -- "$plugin" "$@"
