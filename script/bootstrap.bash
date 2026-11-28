pushd "$(dirname "${BASH_SOURCE[0]}")/.." > /dev/null
export DOTFILES=$(pwd -P)
popd > /dev/null

export NONINTERACTIVE=1
export HOMEBREW_BUNDLE_NO_LOCK=1
export MODULE_DIR="$(pwd -P)"

module_enable() {
  local state_home="${XDG_STATE_HOME:-}"
  case "$state_home" in
    /*) ;;
    *) state_home="$HOME/.local/state" ;;
  esac
  local marker="$state_home/dotfiles/disabled-modules/${MODULE_DIR##*/}"
  rm -f -- "$marker"
}

info() {
  printf "\r  [ \033[00;34m..\033[0m ] $1\n"
}

user() {
  printf "\r  [ \033[0;33m??\033[0m ] $1\n"
}

success() {
  printf "\r\033[2K  [ \033[00;32mOK\033[0m ] $1\n"
}

fail() {
  printf "\r\033[2K  [\033[0;31mFAIL\033[0m] $1\n"
  echo ''
  exit -1
}

check_command() {
  command -v "$1" > /dev/null 2>&1
}

brew_bundle_install() {
  if ! check_command brew; then
    fail 'brew must be installed'
  fi

  brew bundle install -q "$@" \
    | sed '/^Homebrew Bundle complete.*/d' \
    | sed 's/^/  [brew] /'
}

mise_install_module() {
  if ! check_command mise; then
    fail 'mise must be installed and available on PATH'
  fi

  local module_dir="$(pwd -P)"
  local module_name
  module_name="$(basename "$module_dir")"
  local mise_conf_d="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d"
  if [ ! -f "$module_dir/mise.toml" ]; then
    fail "mise module config not found: $module_dir/mise.toml"
  fi

  mkdir -p "$mise_conf_d"

  local config_link="$mise_conf_d/$module_name.toml"
  if [ -e "$config_link" ] || [ -L "$config_link" ]; then
    if [ -L "$config_link" ] && [ "$(readlink -f "$config_link")" = "$module_dir/mise.toml" ]; then
      info "mise config already linked: $config_link"
    else
      user "leaving unmanaged mise config unchanged: $config_link"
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
  src="$(readlink -f "$src")"
  if [ $? -ne 0 ]; then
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
  curl -LsSf "$url" \
    | SHELL=/bin/false CI=true bash -s -- "$@"

  if [ $? -ne 0 ]; then
    fail "Error: Failed to execute the script from $url"
  fi
}

module_disable() {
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
  mkdir -p "$marker_dir" || return 1
  if [ -L "$marker" ] || { [ -e "$marker" ] && [ ! -f "$marker" ]; }; then
    printf 'Refusing unsafe disabled-module marker: %s\n' "$marker" >&2
    return 1
  fi
  if [ ! -f "$marker" ]; then
    if ! (set -C; : > "$marker"); then
      printf 'Could not create disabled-module marker: %s\n' "$marker" >&2
      return 1
    fi
  fi
  printf 'Disabled shell integration for %s.\n' "$module_name"

  # Save the real config path before uninstall_mise isolates the mise environment.
  mise_config_dir="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}"
  if [ -f "$MODULE_DIR/mise.toml" ] || [ -f "$MODULE_DIR/Brewfile" ]; then
    printf 'Warning: declared packages may have existed before these dotfiles; installation ownership was not tracked.\n' >&2
  fi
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
  source_resolved="$(readlink -f "$source" 2>/dev/null)" || return 1
  target_resolved="$(readlink -f "$destination" 2>/dev/null)" || return 1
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

# Progress is scoped to the disabled marker; module_enable removes it on reinstall.
uninstall_done() {
  grep -F -x -- "$1" "$marker" > /dev/null
}

record_uninstall_done() {
  if ! uninstall_done "$1"; then
    printf '%s\n' "$1" >> "$marker" || {
      printf 'Could not record uninstall progress in %s.\n' "$marker" >&2
      return 1
    }
  fi
}

# A module may still need an item until its disabled marker records that item.
other_module_needs_item() {
  local other_marker="$marker_dir/$1"
  if [ -f "$other_marker" ] && [ ! -L "$other_marker" ] &&
    grep -F -x -- "$2" "$other_marker" > /dev/null; then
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
    other_link="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d/$other_name.toml"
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
  config_link="${MISE_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/mise}/conf.d/$module_name.toml"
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
  export MISE_CEILING_PATHS="$(dirname "$tmp")"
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
    if [[ ! "$tool" =~ ^[A-Za-z0-9][A-Za-z0-9._:+/-]*$ ]] ||
      [[ ! "$version" =~ ^[A-Za-z0-9][A-Za-z0-9._+:-]*$ ]] ||
      ! printf '%s\n' "$tools" | grep -F -x -- "$tool" > /dev/null; then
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
      if [ "$kind" = "$other_kind" ] && [ "$item" = "$other_item" ] &&
        other_module_needs_item "$other_name" "brew $kind $item"; then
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

check_login_shell() {
  local shell_name="$1" account login prefix cellar cellar_real login_real candidate_real
  account="$(id -un)" || return 1
  if is_mac; then
    login="$(dscl . -read "/Users/$account" UserShell | awk '$1 == "UserShell:" { print $2 }')" || return 1
  else
    login="$(getent passwd "$account" | cut -d: -f7)" || return 1
  fi
  case "$login" in /*) ;; *) printf 'Cannot determine the current login shell for %s.\n' "$account" >&2; return 1 ;; esac
  prefix="$(brew --prefix)" || return 1
  cellar="$(brew --cellar)" || return 1
  cellar_real="$(readlink -f "$cellar")" || return 1
  login_real="$(readlink -f "$login")" || {
    printf 'Cannot resolve login shell %s; refusing shell removal.\n' "$login" >&2
    return 1
  }
  candidate_real="$(readlink -f "$prefix/bin/$shell_name" 2>/dev/null)" || candidate_real=''
  case "$login" in
    "$prefix/bin/$shell_name"|"$prefix/opt/$shell_name/"*|"$cellar/$shell_name/"*)
      printf '%s is the current login shell. Change it before uninstalling %s.\n' "$login" "$shell_name" >&2
      return 1 ;;
  esac
  case "$login_real" in
    "$cellar/$shell_name/"*|"$cellar_real/$shell_name/"*|"$prefix/opt/$shell_name/"*)
      printf '%s is the current login shell. Change it before uninstalling %s.\n' "$login" "$shell_name" >&2
      return 1 ;;
  esac
  if [ -n "$candidate_real" ] && [ "$login_real" = "$candidate_real" ]; then
    printf '%s is the current login shell. Change it before uninstalling %s.\n' "$login" "$shell_name" >&2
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
    formulae="$(brew list --formula --full-name)" || { printf 'Could not list installed Homebrew formulae.\n' >&2; return 1; }
  fi
  if [ "$need_cask" -eq 1 ]; then
    casks="$(brew list --cask --full-name)" || { printf 'Could not list installed Homebrew casks.\n' >&2; return 1; }
  fi
  if [ "$need_tap" -eq 1 ]; then
    taps="$(brew tap)" || { printf 'Could not list Homebrew taps.\n' >&2; return 1; }
  fi
  # Packages must be removed before taps, regardless of declaration order.
  for pass in packages taps; do
    while IFS=$'\t' read -r kind item; do
      [ -n "$kind" ] || continue
      if [ "$pass" = taps ]; then [ "$kind" = tap ] || continue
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
        if [ "$status" -ne 1 ]; then result=1; continue; fi
      fi
      if [ "$kind" = brew ]; then
        shell_name="${item##*/}"
        case "$shell_name" in
          bash|zsh)
            if ! check_login_shell "$shell_name"; then
              printf 'Could not safely remove Homebrew %s; change the login shell or resolve the error and retry.\n' "$shell_name" >&2
              result=1
              continue
            fi ;;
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
      esac; then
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
