#!/usr/bin/env bash
set -e

plugin="${1:-}"
case "$plugin" in
  docker-compose | docker-buildx) ;;
  *)
    printf 'Unknown Docker plugin: %s\n' "$plugin" >&2
    exit 1
    ;;
esac

link="${DOCKER_CONFIG:-$HOME/.docker}/cli-plugins/$plugin"
# Automatic updates must never create or overwrite user-managed plugins.
[ -L "$link" ] || exit 0
target="$(readlink "$link")"
data_dir="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"
installs_dir="${MISE_INSTALLS_DIR:-${data_dir%/}/installs}"
installs_dir="${installs_dir%/}"
relative=''
case "$target" in
  "$installs_dir/github-$plugin/"*) relative="${target#"$installs_dir/github-$plugin/"}" ;;
  "$installs_dir/$plugin/"*) relative="${target#"$installs_dir/$plugin/"}" ;;
esac
case "$relative" in
  */"$plugin")
    version="${relative%/"$plugin"}"
    case "$version" in */bin | */.mise-bins) version="${version%/*}" ;; esac
    case "$version" in
      '' | . | .. | */*) exit 0 ;;
    esac
    ;;
  *) exit 0 ;;
esac

module_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ln -sfn "$module_dir/plugin.sh" "$link"
