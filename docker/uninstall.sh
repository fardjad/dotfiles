#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

config_dir="${DOCKER_CONFIG:-$HOME/.docker}/cli-plugins"
data_dir="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"
data_dir="${data_dir%/}"
for plugin in docker-compose docker-buildx; do
  link="$config_dir/$plugin"
  if [ ! -L "$link" ]; then
    if [ -e "$link" ]; then
      printf 'Preserving unmanaged Docker plugin: %s\n' "$link" >&2
    fi
    continue
  fi

  # Resolve before uninstalling the tools, including nonstandard mise paths.
  resolved=''
  if command -v mise >/dev/null 2>&1; then
    resolved="$(mise -C "$MODULE_DIR" which "$plugin" --tool "$plugin" 2>/dev/null)" || resolved=''
  fi
  if [ -n "$resolved" ]; then
    unlink_managed "$resolved" "$link"
  fi
  [ -L "$link" ] || continue

  # Recognize direct paths for previously installed versions, even dangling links.
  target="$(readlink "$link")"
  relative=''
  case "$target" in
    "$data_dir/installs/github-$plugin/"*) relative="${target#"$data_dir/installs/github-$plugin/"}" ;;
    "$data_dir/installs/$plugin/"*) relative="${target#"$data_dir/installs/$plugin/"}" ;;
  esac
  case "$relative" in
    */"$plugin")
      version="${relative%/"$plugin"}"
      case "$version" in */bin) version="${version%/bin}" ;; esac
      case "$version" in
        ''|.|..|*/*) ;;
        *) unlink_managed "$target" "$link" ;;
      esac
      ;;
  esac
  if [ -L "$link" ]; then
    printf 'Preserving Docker plugin with unverified ownership: %s\n' "$link" >&2
  fi
done
uninstall_mise
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
