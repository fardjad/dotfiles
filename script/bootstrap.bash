DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)" || return 1
export DOTFILES

export NONINTERACTIVE=1
export HOMEBREW_BUNDLE_NO_LOCK=1
MODULE_DIR="$(pwd -P)" || return 1
export MODULE_DIR

module_state_paths() {
  local state_home
  module_name="${MODULE_DIR##*/}"
  if [ "$(dirname "$MODULE_DIR")" != "$DOTFILES" ]; then
    printf 'Not a top-level dotfiles module: %s\n' "$MODULE_DIR" >&2
    return 2
  fi
  case "${XDG_STATE_HOME:-}" in
    /*) state_home="$XDG_STATE_HOME" ;;
    *) state_home="$HOME/.local/state" ;;
  esac
  marker_dir="$state_home/dotfiles/disabled-modules"
  marker="$marker_dir/$module_name"
  progress_dir="$state_home/dotfiles/uninstall-progress"
  progress="$progress_dir/$module_name"
  installed_dir="$state_home/dotfiles/installed-modules"
  installed_marker="$installed_dir/$module_name"
  local directory
  for directory in "$state_home" "$state_home/dotfiles" "$marker_dir" "$progress_dir"; do
    if [ -L "$directory" ] || { [ -e "$directory" ] && [ ! -d "$directory" ]; }; then
      printf 'Refusing unsafe module state directory: %s\n' "$directory" >&2
      return 1
    fi
  done
}

safe_module_state_file() {
  if [ -L "$1" ] || { [ -e "$1" ] && [ ! -f "$1" ]; }; then
    printf 'Refusing unsafe module state file: %s\n' "$1" >&2
    return 1
  fi
  if [ -f "$1" ] && [ ! -r "$1" ]; then
    printf 'Cannot read module state file: %s\n' "$1" >&2
    return 1
  fi
}

# Older releases stored uninstall progress in the disabled marker. Keep the
# marker intact, merging its records before it can be removed by a shell toggle.
module_migrate_progress() {
  local line
  safe_module_state_file "$marker" && safe_module_state_file "$progress" || return 1
  [ -s "$marker" ] || return 0
  mkdir -p "$progress_dir" || return 1
  if [ ! -f "$progress" ]; then
    (
      set -C
      : > "$progress"
    ) || return 1
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    if ! grep -F -x -- "$line" "$progress" > /dev/null; then
      printf '%s\n' "$line" >> "$progress" || return 1
    fi
  done < "$marker"
}

module_integration_enable() {
  module_state_paths || return
  module_migrate_progress || return
  rm -f -- "$marker" || return
  printf 'Enabled shell integration for %s.\n' "$module_name"
}

module_integration_disable() {
  module_state_paths || return
  module_migrate_progress || return
  mkdir -p "$marker_dir" || return 1
  if [ ! -f "$marker" ]; then
    (
      set -C
      : > "$marker"
    ) || {
      printf 'Could not create disabled-module marker: %s\n' "$marker" >&2
      return 1
    }
  fi
  printf 'Disabled shell integration for %s.\n' "$module_name"
}

# Installation records are empty regular files. Never replace an existing file
# with contents or follow a link, even when a previous operation failed.
safe_installed_module_state() {
  if [ -L "$installed_dir" ] || { [ -e "$installed_dir" ] && [ ! -d "$installed_dir" ]; }; then
    printf 'Refusing unsafe installed-module state directory: %s\n' "$installed_dir" >&2
    return 1
  fi
  safe_module_state_file "$installed_marker" || return 1
  if [ -s "$installed_marker" ]; then
    printf 'Refusing unmanaged installed-module state file: %s\n' "$installed_marker" >&2
    return 1
  fi
}

# Module installers and uninstallers reserve EXIT for lifecycle recording.
# Reject an existing trap instead of silently replacing the caller's cleanup.
# Other shell-integration operations do not participate in this lifecycle.
module_lifecycle_prepare() {
  module_state_paths || return
  safe_module_state_file "$marker" && safe_module_state_file "$progress" \
    && safe_installed_module_state || return 1
  if [ -n "$(trap -p EXIT)" ]; then
    printf 'Cannot track module lifecycle: an EXIT trap is already installed.\n' >&2
    return 1
  fi
}

module_lifecycle_start() {
  module_lifecycle_action="$1"
  module_lifecycle_skip=0
  module_lifecycle_subshell="$BASH_SUBSHELL"
  trap 'module_lifecycle_exit "$?"' EXIT
}

module_lifecycle_exit() {
  local status="$1"
  # A nested subshell must not commit the parent installer's lifecycle.
  [ "$BASH_SUBSHELL" = "$module_lifecycle_subshell" ] || return "$status"
  trap - EXIT
  if [ "$status" -eq 0 ] && [ "$module_lifecycle_skip" -eq 0 ]; then
    if ! module_state_paths || ! safe_installed_module_state; then
      printf 'Could not update installed-module record.\n' >&2
      exit 1
    fi
    if [ "$module_lifecycle_action" = install ]; then
      if ! mkdir -p "$installed_dir" || ! safe_installed_module_state; then
        printf 'Could not prepare installed-module record: %s\n' "$installed_marker" >&2
        exit 1
      fi
      if ! safe_module_state_file "$marker" || ! safe_module_state_file "$progress" \
        || ! rm -f -- "$marker" "$progress"; then
        printf 'Could not finish module install state for %s.\n' "$module_name" >&2
        exit 1
      fi
      # Publish the success record only after all other state cleanup succeeds.
      if ! safe_installed_module_state; then
        printf 'Could not update installed-module record: %s\n' "$installed_marker" >&2
        exit 1
      fi
      if [ ! -f "$installed_marker" ] && ! (
        set -C
        : > "$installed_marker"
      ); then
        printf 'Could not create installed-module record: %s\n' "$installed_marker" >&2
        exit 1
      fi
    elif ! rm -f -- "$installed_marker"; then
      printf 'Could not remove installed-module record: %s\n' "$installed_marker" >&2
      exit 1
    fi
  fi
  exit "$status"
}

# A real install starts a new ownership lifecycle, unlike a shell toggle.
module_enable() {
  module_lifecycle_prepare || return
  module_lifecycle_start install
}

info() {
  printf "\r  [ \033[00;34m..\033[0m ] %s\n" "$1"
}

user() {
  printf "\r  [ \033[0;33m??\033[0m ] %s\n" "$1"
}

success() {
  printf "\r\033[2K  [ \033[00;32mOK\033[0m ] %s\n" "$1"
}

fail() {
  printf "\r\033[2K  [\033[0;31mFAIL\033[0m] %s\n" "$1"
  echo ''
  exit 255
}

check_command() {
  command -v "$1" > /dev/null 2>&1
}

brew_bundle_install() {
  if ! check_command brew; then
    fail 'brew must be installed'
  fi

  (
    set -o pipefail
    brew bundle install -q "$@" \
      | sed '/^Homebrew Bundle complete.*/d' \
      | sed 's/^/  [brew] /'
  )
}

mise_install_module() {
  if ! check_command mise; then
    fail 'mise must be installed and available on PATH'
  fi

  local module_dir
  module_dir="$(pwd -P)" || return 1
  local module_name
  module_name="$(basename "$module_dir")"
  local mise_conf_d="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d"
  if [ ! -f "$module_dir/mise.toml" ]; then
    fail "mise module config not found: $module_dir/mise.toml"
  fi

  mkdir -p "$mise_conf_d"

  local config_link="$mise_conf_d/${module_name//./-}.toml"
  if [ -e "$config_link" ] || [ -L "$config_link" ]; then
    if [ -L "$config_link" ] && [ "$(readlink -f "$config_link")" = "$module_dir/mise.toml" ]; then
      info "mise config already linked: $config_link"
    else
      user "leaving unmanaged mise config unchanged: $config_link"
      # The module's tools were not installed; retain any previous record.
      module_lifecycle_skip=1
      return 0
    fi
  else
    link_file "$module_dir/mise.toml" "$config_link"
  fi

  local -a tools=()
  local tool_name
  while IFS= read -r tool_name; do
    [ -n "$tool_name" ] && tools+=("$tool_name")
  done < <(awk '
    /^[[:space:]]*\[tools\][[:space:]]*(#.*)?$/ { section = "managed"; next }
    /^[[:space:]]*\[tool_alias\][[:space:]]*(#.*)?$/ { section = "managed"; next }
    /^[[:space:]]*\[/ { section = "" }
    section == "managed" && /=/ {
      key = $0
      sub(/[[:space:]]+#.*/, "", key)
      sub(/=.*/, "", key)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
      if (substr(key, 1, 1) == "\"" || substr(key, 1, 1) == "\047") {
        key = substr(key, 2, length(key) - 2)
      }
      if (!seen[key]++) print key
    }
  ' "$module_dir/mise.toml")

  if [ "${#tools[@]}" -gt 0 ]; then
    mise --yes install "${tools[@]}"
  fi
}

is_mac() {
  [[ "$OSTYPE" == "darwin"* ]]
}

is_codespaces() {
  [[ -n "$CODESPACES" ]]
}

link_file() {
  local src dst
  case "$1" in
    /*) src="$1" ;;
    *) src="$MODULE_DIR/$1" ;;
  esac
  if ! src="$(readlink -f "$src")"; then
    fail "could not find $1"
  fi
  dst="$2"

  if [ -e "$2" ]; then
    if [ "$src" = "$(readlink "$dst")" ]; then
      success "skipped $src"
      return 0
    else
      mv "$dst" "$dst.backup"
      success "moved $dst to $dst.backup"
    fi
  fi
  ln -sf "$src" "$dst"
  success "linked $src to $dst"
}

remote_bash_install() {
  if [ $# -lt 1 ]; then
    echo "Usage: remote-install <script-url> [args...]"
    return 1
  fi

  if ! check_command curl; then
    fail "Error: curl is not installed or not in PATH."
  fi

  local url="$1"
  shift

  # CI=true and SHELL=/bin/false are set to discourage installer scripts to
  # mess with shell config files
  if ! (
    set -o pipefail
    curl -LsSf "$url" | SHELL=/bin/false CI=true bash -s -- "$@"
  ); then
    fail "Error: Failed to execute the script from $url"
  fi
}

module_disable() {
  module_lifecycle_prepare || return
  module_integration_disable || return
  mkdir -p "$progress_dir" || return 1
  if [ ! -f "$progress" ]; then
    (
      set -C
      : > "$progress"
    ) || return 1
  fi

  # Save the real config path before uninstall_mise isolates the mise environment.
  mise_config_dir="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}"
  if [ -f "$MODULE_DIR/mise.toml" ] || [ -f "$MODULE_DIR/Brewfile" ]; then
    printf 'Warning: declared packages may have existed before these dotfiles; installation ownership was not tracked.\n' >&2
  fi
  module_lifecycle_start uninstall
}

# Check the literal absolute target first, including dangling links whose parents
# no longer exist. Canonical comparison also recognizes relative links.
managed_link_matches() {
  local source="$1" destination="$2" target source_resolved target_resolved
  case "$source" in /*) ;; *) source="$MODULE_DIR/$source" ;; esac
  while [ "$source" != / ] && [ "${source%/}" != "$source" ]; do source="${source%/}"; done
  [ -L "$destination" ] || return 1
  target="$(readlink "$destination")" || return 2
  while [ "$target" != / ] && [ "${target%/}" != "$target" ]; do target="${target%/}"; done
  if [ "$target" = "$source" ]; then
    return 0
  fi
  source_resolved="$(readlink -f "$source" 2> /dev/null)" || return 1
  target_resolved="$(readlink -f "$destination" 2> /dev/null)" || return 1
  [ "$source_resolved" = "$target_resolved" ]
}

unlink_managed() {
  local source="$1" destination="$2" status
  if [ ! -e "$destination" ] && [ ! -L "$destination" ]; then
    printf 'Already absent: %s\n' "$destination"
    return 0
  fi
  if managed_link_matches "$source" "$destination"; then
    if ! rm -- "$destination"; then
      printf 'Could not remove managed link: %s\n' "$destination" >&2
      return 1
    fi
    printf 'Removed managed link: %s\n' "$destination"
  else
    status=$?
    if [ "$status" -ne 1 ]; then
      printf 'Could not inspect link: %s\n' "$destination" >&2
      return 1
    fi
    printf 'Preserving unmanaged destination: %s\n' "$destination" >&2
  fi
}

# These are the tool names supported by the module installation helper:
# keys in [tools] or [tool_alias], and top-level [tools.NAME] tables.
mise_declared_tools() {
  awk '
    function emit(key) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
      if (substr(key, 1, 1) == "\"" || substr(key, 1, 1) == "\047")
        key = substr(key, 2, length(key) - 2)
      if (key != "" && !seen[key]++) print key
    }
    /^[[:space:]]*\[tools\][[:space:]]*(#.*)?$/ { section = "tools"; next }
    /^[[:space:]]*\[tool_alias\][[:space:]]*(#.*)?$/ { section = "aliases"; next }
    /^[[:space:]]*\[tools\.[^].]+\][[:space:]]*(#.*)?$/ {
      key = $0
      sub(/^[[:space:]]*\[tools\./, "", key)
      sub(/\].*$/, "", key)
      emit(key)
      section = ""
      next
    }
    /^[[:space:]]*\[/ { section = ""; next }
    section != "" && /=/ {
      key = $0
      sub(/=.*/, "", key)
      emit(key)
    }
  ' "$1"
}

# Retry progress is independent of whether shell integration is enabled.
uninstall_done() {
  grep -F -x -- "$1" "$progress" > /dev/null
}

record_uninstall_done() {
  if ! uninstall_done "$1"; then
    printf '%s\n' "$1" >> "$progress" || {
      printf 'Could not record uninstall progress in %s.\n' "$progress" >&2
      return 1
    }
  fi
}

# A manually disabled module still owns its packages; only recorded progress
# releases ownership. Also recognize markers written before state was split.
other_module_needs_item() {
  local other_marker="$marker_dir/$1" other_progress="$progress_dir/$1"
  if { [ -f "$other_progress" ] && [ ! -L "$other_progress" ] \
    && grep -F -x -- "$2" "$other_progress" > /dev/null; } \
    || { [ -f "$other_marker" ] && [ ! -L "$other_marker" ] \
      && grep -F -x -- "$2" "$other_marker" > /dev/null; }; then
    return 1
  fi
  return 0
}

# Another linked module config is evidence that it also uses the same tool.
shared_mise_tool() {
  local tool="$1" manifest other_name other_link names
  for manifest in "$DOTFILES"/*/mise.toml; do
    [ -f "$manifest" ] || continue
    [ "$manifest" != "$MODULE_DIR/mise.toml" ] || continue
    other_name="$(basename "$(dirname "$manifest")")"
    other_link="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d/${other_name//./-}.toml"
    if ! managed_link_matches "$manifest" "$other_link"; then
      continue
    fi
    names="$(mise_declared_tools "$manifest")" || return 2
    if printf '%s\n' "$names" | grep -F -x -- "$tool" > /dev/null; then
      printf 'Preserving mise tool %s: also configured by %s.\n' "$tool" "$other_name" >&2
      return 0
    fi
  done
  return 1
}

uninstall_mise() (
  local config_link manifest tmp tools rows line tool version rest shared_status result=0 env_name status seen_tools=''
  manifest="$MODULE_DIR/mise.toml"
  [ -f "$manifest" ] || return 0
  config_link="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d/${module_name//./-}.toml"
  if [ ! -e "$config_link" ] && [ ! -L "$config_link" ]; then
    printf 'No managed mise link at %s; preserving tools whose ownership cannot be established.\n' "$config_link"
    return 0
  fi
  if managed_link_matches "$manifest" "$config_link"; then
    :
  else
    status=$?
    if [ "$status" -ne 1 ]; then
      printf 'Could not inspect mise config link: %s\n' "$config_link" >&2
      return 1
    fi
    printf 'Preserving unmanaged mise config and its tools: %s\n' "$config_link" >&2
    return 0
  fi
  if ! command -v mise > /dev/null 2>&1; then
    printf 'mise is required to remove tools declared by %s; install it or restore it to PATH and retry.\n' "$module_name" >&2
    return 1
  fi
  tools="$(mise_declared_tools "$manifest")" || return 1
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-uninstall.XXXXXXXX")" || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  tmp="$(cd "$tmp" && pwd -P)" || return 1
  cp "$manifest" "$tmp/mise.toml" || return 1
  : > "$tmp/global.toml" || return 1
  : > "$tmp/system.toml" || return 1

  # Keep the real installs/data paths but do not let unrelated project, user,
  # system, shell-selected, or environment-specific configs select versions.
  for env_name in $(compgen -e); do
    case "$env_name" in MISE_*_VERSION) unset "$env_name" ;; esac
  done
  unset MISE_ENV MISE_AUTO_ENV MISE_NO_CONFIG MISE_CONFIG_FILE MISE_GLOBAL_CONFIG_ROOT
  unset MISE_IGNORED_CONFIG_PATHS MISE_OVERRIDE_CONFIG_FILENAMES MISE_OVERRIDE_TOOL_VERSIONS_FILENAMES
  export MISE_CONFIG_DIR="$tmp/config"
  export MISE_GLOBAL_CONFIG_FILE="$tmp/global.toml"
  export MISE_SYSTEM_CONFIG_FILE="$tmp/system.toml"
  MISE_CEILING_PATHS="$(dirname "$tmp")" || return 1
  export MISE_CEILING_PATHS
  export MISE_TRUSTED_CONFIG_PATHS="$tmp"
  export MISE_NO_ENV=1 MISE_NO_HOOKS=1 MISE_COLOR=0
  if ! rows="$(mise -C "$tmp" ls --current --installed --no-header --no-truncate)"; then
    printf 'Could not determine installed mise versions for %s; retry after resolving the mise error.\n' "$module_name" >&2
    return 1
  fi
  # Validate the complete listing before recording absences or deleting tools.
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    read -r tool version rest <<< "$line"
    if [[ ! "$tool" =~ ^[A-Za-z0-9][A-Za-z0-9._:+/-]*$ ]] \
      || [[ ! "$version" =~ ^[A-Za-z0-9][A-Za-z0-9._+:-]*$ ]] \
      || ! printf '%s\n' "$tools" | grep -F -x -- "$tool" > /dev/null; then
      printf 'Unexpected mise listing; refusing to remove: %s\n' "$line" >&2
      return 1
    fi
    if printf '%s\n' "$seen_tools" | grep -F -x -- "$tool" > /dev/null; then
      printf 'Multiple selected mise versions for %s; refusing ambiguous removal.\n' "$tool" >&2
      return 1
    fi
    seen_tools="$seen_tools$tool"$'\n'
  done <<< "$rows"
  # Remember verified absences as well as successful removals. If another
  # tool fails, a later retry must not remove a newly selected older version.
  while IFS= read -r tool; do
    [ -n "$tool" ] || continue
    if ! printf '%s\n' "$seen_tools" | grep -F -x -- "$tool" > /dev/null; then
      record_uninstall_done "mise $tool" || return 1
    fi
  done <<< "$tools"
  if [ -z "$rows" ]; then
    printf 'No declared mise versions are installed for %s.\n' "$module_name"
  else
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      read -r tool version rest <<< "$line"
      if uninstall_done "mise $tool"; then
        printf 'Already processed mise tool: %s.\n' "$tool"
        continue
      fi
      # shared_mise_tool needs the user's config directory, not the isolated one.
      if MISE_CONFIG_DIR="$mise_config_dir" shared_mise_tool "$tool"; then
        continue
      else
        shared_status=$?
        if [ "$shared_status" -ne 1 ]; then
          printf 'Could not inspect shared mise declarations for %s.\n' "$tool" >&2
          result=1
          continue
        fi
      fi
      printf 'Removing mise version %s@%s.\n' "$tool" "$version"
      if ! mise -C "$tmp" --yes uninstall "$tool@$version"; then
        printf 'Could not remove mise version %s@%s; retry after resolving the error.\n' "$tool" "$version" >&2
        result=1
      else
        record_uninstall_done "mise $tool" || return 1
      fi
    done <<< "$rows"
  fi
  [ "$result" -eq 0 ] || return 1
  unlink_managed "$manifest" "$config_link"
)

# Restrict interpretation to the simple literal Brewfile declarations used by
# this repository. Unknown Ruby expressions must not trigger deletion.
parse_brewfile() {
  awk '
    /^[[:space:]]*($|#)/ { next }
    {
      line = $0
      if (line !~ /^[[:space:]]*(brew|cask|tap)[[:space:]]+"/) {
        print "Unsupported Brewfile declaration: " line > "/dev/stderr"; exit 1
      }
      n = split(line, parts, "\"")
      if (n != 3 || parts[2] !~ /^[A-Za-z0-9@+._\/-]+$/) {
        print "Unsupported Brewfile declaration: " line > "/dev/stderr"; exit 1
      }
      kind = parts[1]
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", kind)
      suffix = parts[3]
      sub(/[[:space:]]*#.*/, "", suffix)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", suffix)
      if (suffix == "") platform = "all"
      else if (suffix == "if OS.mac?") platform = "mac"
      else { print "Unsupported Brewfile condition: " line > "/dev/stderr"; exit 1 }
      print kind "\t" parts[2] "\t" platform
    }
  ' "$1"
}

shared_brew_item() {
  local kind="$1" item="$2" manifest other_name entries other_kind other_item platform
  for manifest in "$DOTFILES"/*/Brewfile; do
    [ -f "$manifest" ] || continue
    [ "$manifest" != "$MODULE_DIR/Brewfile" ] || continue
    other_name="$(basename "$(dirname "$manifest")")"
    entries="$(parse_brewfile "$manifest")" || return 2
    while IFS=$'\t' read -r other_kind other_item platform; do
      [ "$platform" != mac ] || is_mac || continue
      if [ "$kind" = "$other_kind" ] && [ "$item" = "$other_item" ] \
        && other_module_needs_item "$other_name" "brew $kind $item"; then
        printf 'Preserving Homebrew %s %s: also declared by %s.\n' "$kind" "$item" "$other_name" >&2
        return 0
      fi
    done <<< "$entries"
  done
  return 1
}

# Print the unique installed name, return 1 if absent and 2 if ambiguous.
installed_brew_name() {
  local requested="$1" installed="$2" name match='' count=0
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    case "$requested" in
      */*) [ "$name" = "$requested" ] || continue ;;
      *) [ "${name##*/}" = "$requested" ] || continue ;;
    esac
    match="$name"
    count=$((count + 1))
  done <<< "$installed"
  [ "$count" -gt 0 ] || return 1
  [ "$count" -eq 1 ] || return 2
  printf '%s\n' "$match"
}

login_shell() {
  local account="$1" record login
  if is_mac; then
    record="$(dscl . -read "/Users/$account" UserShell)" || return 1
    login="$(printf '%s\n' "$record" | awk '$1 == "UserShell:" { print $2 }')"
  else
    record="$(getent passwd "$account")" || return 1
    login="${record##*:}"
  fi
  case "$login" in
    /*) printf '%s\n' "$login" ;;
    *)
      printf 'Cannot determine the current login shell for %s.\n' "$account" >&2
      return 1
      ;;
  esac
}

# Return 1 for a managed login shell and 2 when it cannot be inspected.
check_login_shell() {
  local shell_name="$1" account login prefix cellar cellar_real login_real candidate_real
  account="$(id -un)" || return 2
  login="$(login_shell "$account")" || return 2
  prefix="$(brew --prefix)" || return 2
  cellar="$(brew --cellar)" || return 2
  case "$login" in
    "$prefix/bin/$shell_name" | "$prefix/opt/$shell_name/"* | "$cellar/$shell_name/"*)
      printf '%s is the current login shell; it must be changed before uninstalling %s.\n' "$login" "$shell_name" >&2
      return 1
      ;;
  esac
  cellar_real="$(readlink -f "$cellar")" || return 2
  login_real="$(readlink -f "$login")" || {
    printf 'Cannot resolve login shell %s; refusing shell removal.\n' "$login" >&2
    return 2
  }
  candidate_real="$(readlink -f "$prefix/bin/$shell_name" 2> /dev/null)" || candidate_real=''
  case "$login_real" in
    "$cellar/$shell_name/"* | "$cellar_real/$shell_name/"* | "$prefix/opt/$shell_name/"*)
      printf '%s is the current login shell; it must be changed before uninstalling %s.\n' "$login" "$shell_name" >&2
      return 1
      ;;
  esac
  if [ -n "$candidate_real" ] && [ "$login_real" = "$candidate_real" ]; then
    printf '%s is the current login shell; it must be changed before uninstalling %s.\n' "$login" "$shell_name" >&2
    return 1
  fi
}

uninstall_brew() {
  local manifest="$MODULE_DIR/Brewfile" entries active='' kind item platform formulae='' casks='' taps=''
  local installed resolved status result=0 shell_name pass need_formula=0 need_cask=0 need_tap=0
  [ -f "$manifest" ] || return 0
  entries="$(parse_brewfile "$manifest")" || return 1
  while IFS=$'\t' read -r kind item platform; do
    [ -n "$kind" ] || continue
    if [ "$platform" = mac ] && ! is_mac; then
      printf 'Skipping macOS-only Homebrew %s %s.\n' "$kind" "$item"
      continue
    fi
    if uninstall_done "brew $kind $item"; then
      printf 'Already processed Homebrew %s %s.\n' "$kind" "$item"
      continue
    fi
    case "$kind" in brew) need_formula=1 ;; cask) need_cask=1 ;; tap) need_tap=1 ;; esac
    active="$active$kind"$'\t'"$item"$'\n'
  done <<< "$entries"
  [ -n "$active" ] || return 0
  if ! command -v brew > /dev/null 2>&1; then
    printf 'Homebrew is required to remove packages declared by %s; restore it to PATH and retry.\n' "$module_name" >&2
    return 1
  fi
  export HOMEBREW_NO_AUTOREMOVE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_AUTO_UPDATE=1
  if [ "$need_formula" -eq 1 ]; then
    formulae="$(brew list --formula --full-name)" || {
      printf 'Could not list installed Homebrew formulae.\n' >&2
      return 1
    }
  fi
  if [ "$need_cask" -eq 1 ]; then
    casks="$(brew list --cask --full-name)" || {
      printf 'Could not list installed Homebrew casks.\n' >&2
      return 1
    }
  fi
  if [ "$need_tap" -eq 1 ]; then
    taps="$(brew tap)" || {
      printf 'Could not list Homebrew taps.\n' >&2
      return 1
    }
  fi
  # Packages must be removed before taps, regardless of declaration order.
  for pass in packages taps; do
    while IFS=$'\t' read -r kind item; do
      [ -n "$kind" ] || continue
      if [ "$pass" = taps ]; then
        [ "$kind" = tap ] || continue
      else [ "$kind" != tap ] || continue; fi
      case "$kind" in brew) installed="$formulae" ;; cask) installed="$casks" ;; tap) installed="$taps" ;; esac
      if resolved="$(installed_brew_name "$item" "$installed")"; then
        :
      else
        status=$?
        if [ "$status" -eq 1 ]; then
          printf 'Already absent: Homebrew %s %s.\n' "$kind" "$item"
          record_uninstall_done "brew $kind $item" || return 1
        else
          printf 'Ambiguous installed Homebrew %s %s; refusing removal.\n' "$kind" "$item" >&2
          result=1
        fi
        continue
      fi
      if shared_brew_item "$kind" "$item"; then
        record_uninstall_done "brew $kind $item" || return 1
        continue
      else
        status=$?
        if [ "$status" -ne 1 ]; then
          result=1
          continue
        fi
      fi
      if [ "$kind" = brew ]; then
        shell_name="${item##*/}"
        case "$shell_name" in
          bash | zsh)
            if ! check_login_shell "$shell_name"; then
              printf 'Could not safely remove Homebrew %s; change the login shell or resolve the error and retry.\n' "$shell_name" >&2
              result=1
              continue
            fi
            ;;
        esac
      fi
      if [ "$kind" = cask ]; then
        printf 'Warning: cask uninstallers may modify application data or system integration and may request administrator approval.\n' >&2
      fi
      printf 'Removing Homebrew %s %s.\n' "$kind" "$resolved"
      if case "$kind" in
        brew) brew uninstall --formula "$resolved" ;;
        cask) brew uninstall --cask "$resolved" ;;
        tap) brew untap "$resolved" ;;
      esac then
        record_uninstall_done "brew $kind $item" || return 1
      else
        result=1
      fi
    done <<< "$active"
  done
  if [ "$result" -ne 0 ]; then
    printf 'Some Homebrew items could not be removed; resolve dependency or package errors and retry.\n' >&2
    return 1
  fi
}
