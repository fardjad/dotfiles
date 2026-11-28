#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/.." && pwd -P)"
test_dir="$(mktemp -d)"
test_dir="$(cd "$test_dir" && pwd -P)"
trap 'rm -rf "$test_dir"' EXIT
fixture="$test_dir/dotfiles with spaces"
mkdir -p "$fixture/script" "$fixture/dotfiles-manager" "$fixture/python" "$fixture/uv" "$test_dir/bin" "$test_dir/home"
cp "$repo_dir/script/bootstrap.bash" "$fixture/script/"
cp "$repo_dir/dotfiles-manager/install.sh" "$repo_dir/dotfiles-manager/uninstall.sh" \
  "$repo_dir/dotfiles-manager/dotfiles-manager" "$repo_dir/dotfiles-manager/pyproject.toml" \
  "$repo_dir/dotfiles-manager/uv.lock" "$fixture/dotfiles-manager/"
for module in python uv; do
  cat > "$fixture/$module/install.sh" << 'EOF'
#!/usr/bin/env bash
printf 'installed\n' >> "$MODULE_INSTALL_LOG"
EOF
done
cat > "$test_dir/bin/mise" << 'EOF'
#!/usr/bin/env bash
case "$*" in
  *github:astral-sh/uv*) printf '%s\n' "$FAKE_UV" ;;
  *) printf '%s\n' "$FAKE_PYTHON" ;;
esac
EOF
cat > "$test_dir/bin/fake-python-old" << 'EOF'
#!/usr/bin/env bash
set -eu
if [ "${1:-}" = -I ]; then
  case "$2" in
    -S) [ "$3" = -c ] && [ "$4" = pass ] ;;
    -)
      [ "$3" = "$(dirname "$(dirname "$0")")" ]
      if [ -L "$3/bin" ] || [ -L "$3/lib" ]; then exit 1; fi
      printf '3.14.0\n'
      ;;
    *) exit 1 ;;
  esac
  exit 0
fi
[ -f "$(dirname "$0")/../synced" ]
printf '%s\n' "$@" > "$APP_LOG"
EOF
cp "$test_dir/bin/fake-python-old" "$test_dir/bin/fake-python-new"
cp "$test_dir/bin/fake-python-old" "$test_dir/bin/fake-python-third"
cat > "$test_dir/bin/fake-uv" << 'EOF'
#!/usr/bin/env bash
set -eu
if [ "$1" = venv ] && [ "$2" = --allow-existing ] && [ "$3" = --python ]; then
  [ "$4" = "$FAKE_PYTHON" ]
  mkdir -p "$5/bin"
  ln -s "$FAKE_PYTHON" "$5/bin/python"
elif [ "$1" = sync ] && [ "$2" = --locked ] && [ "$3" = --no-install-project ]; then
  if [ "$4" = --inexact ]; then
    [ "$5" = --python ] && [ "$6" = 3.14.0 ]
    [ "$7" = --project ] && [ -f "$8/pyproject.toml" ] && [ -f "$8/uv.lock" ]
  else
    [ "$4" = --python ] && [ "$5" = "$FAKE_PYTHON" ]
    [ "$6" = --project ] && [ -f "$7/pyproject.toml" ] && [ -f "$7/uv.lock" ]
  fi
  [ -x "$UV_PROJECT_ENVIRONMENT/bin/python" ]
  [ "${FAKE_SYNC_FAIL:-0}" = 0 ] || exit 1
  : > "$UV_PROJECT_ENVIRONMENT/synced"
  printf 'installed\n' > "$FAKE_PIP_LOG"
else
  printf 'unexpected fake uv command\n' >&2
  exit 1
fi
EOF
chmod +x "$test_dir/bin/mise" "$test_dir/bin/fake-python-old" "$test_dir/bin/fake-python-new" "$test_dir/bin/fake-python-third" "$test_dir/bin/fake-uv"
export HOME="$test_dir/home" PATH="$test_dir/bin:$PATH"
export XDG_DATA_HOME="$test_dir/data" XDG_STATE_HOME="$test_dir/state"
export FAKE_PYTHON="$test_dir/bin/fake-python-old" FAKE_UV="$test_dir/bin/fake-uv" FAKE_PIP_LOG="$test_dir/pip-log" APP_LOG="$test_dir/app-log"
export MODULE_INSTALL_LOG="$test_dir/module-installs"
unset MISE_CONFIG_DIR XDG_CONFIG_HOME || true

env_dir="$XDG_DATA_HOME/dotfiles/dotfiles-manager"
bash "$fixture/dotfiles-manager/install.sh"
[ -f "$env_dir/.dotfiles-owned" ]
[ -f "$FAKE_PIP_LOG" ]
[ "$(readlink "$HOME/.local/bin/dotfiles-manager")" = "$fixture/dotfiles-manager/dotfiles-manager" ]
first_selection="$(cat "$env_dir/.dotfiles-current")"
printf 'keep existing\n' > "$env_dir/$first_selection/user-file"
rm "$FAKE_PIP_LOG"
bash "$fixture/dotfiles-manager/install.sh"
[ "$(cat "$env_dir/.dotfiles-current")" = "$first_selection" ]
[ "$(cat "$env_dir/$first_selection/user-file")" = 'keep existing' ]
[ -f "$FAKE_PIP_LOG" ]
"$HOME/.local/bin/dotfiles-manager" before 'argument with spaces'
[ "$(sed -n '1p' "$APP_LOG")" = "$fixture/dotfiles-manager/app.py" ]
[ "$(sed -n '2p' "$APP_LOG")" = before ]
[ "$(sed -n '3p' "$APP_LOG")" = 'argument with spaces' ]
[ "$(wc -l < "$MODULE_INSTALL_LOG")" -eq 4 ]

# An existing installation used the environment directly in env_dir, with no
# selection file. Its interpreter can disappear before the launcher is updated.
rm "$env_dir/.dotfiles-current"
mkdir -p "$env_dir/bin"
ln -s "$FAKE_PYTHON" "$env_dir/bin/python"
: > "$env_dir/synced"
printf 'keep legacy\n' > "$env_dir/legacy-user-file"
"$HOME/.local/bin/dotfiles-manager" legacy
[ "$(sed -n '2p' "$APP_LOG")" = legacy ]
bash "$fixture/dotfiles-manager/install.sh"
[ ! -e "$env_dir/.dotfiles-current" ]
[ "$(cat "$env_dir/legacy-user-file")" = 'keep legacy' ]
rm "$FAKE_PYTHON"
export FAKE_PYTHON="$test_dir/bin/fake-python-new"
if FAKE_SYNC_FAIL=1 "$HOME/.local/bin/dotfiles-manager"; then
  printf 'manager started after dependency synchronization failed\n' >&2
  exit 1
fi
[ ! -e "$env_dir/.dotfiles-current" ]
"$HOME/.local/bin/dotfiles-manager" after-legacy 'argument with spaces'
[ "$(sed -n '2p' "$APP_LOG")" = after-legacy ]
[ "$(sed -n '3p' "$APP_LOG")" = 'argument with spaces' ]
[ "$(cat "$env_dir/legacy-user-file")" = 'keep legacy' ]

# Subsequent interpreter upgrades also recover and leave the old venv intact.
old_selection="$(cat "$env_dir/.dotfiles-current")"
printf 'keep old\n' > "$env_dir/$old_selection/user-file"
rm "$FAKE_PYTHON"
# A copied interpreter can still be executable while its loader is gone.
printf '#!/nonexistent/interpreter\n' > "$FAKE_PYTHON"
chmod +x "$FAKE_PYTHON"
export FAKE_PYTHON="$test_dir/bin/fake-python-third"
"$HOME/.local/bin/dotfiles-manager" after-upgrade
[ "$(sed -n '2p' "$APP_LOG")" = after-upgrade ]
[ "$(cat "$env_dir/$old_selection/user-file")" = 'keep old' ]
[ "$(wc -l < "$MODULE_INSTALL_LOG")" -eq 6 ]

# A healthy interpreter whose environment redirects writes outside the owned
# directory must be replaced rather than synchronized through the link.
old_selection="$(cat "$env_dir/.dotfiles-current")"
mv "$env_dir/$old_selection/bin" "$test_dir/user-bin"
printf 'keep linked directory\n' > "$test_dir/user-bin/user-file"
ln -s "$test_dir/user-bin" "$env_dir/$old_selection/bin"
bash "$fixture/dotfiles-manager/install.sh"
[ "$(cat "$env_dir/.dotfiles-current")" != "$old_selection" ]
[ "$(cat "$test_dir/user-bin/user-file")" = 'keep linked directory' ]

# A selected environment cannot redirect recovery into a user-owned directory.
selection="$(cat "$env_dir/.dotfiles-current")"
mv "$env_dir/$selection" "$test_dir/selected-environment"
ln -s "$test_dir/selected-environment" "$env_dir/$selection"
if "$HOME/.local/bin/dotfiles-manager"; then
  printf 'manager accepted a symlinked selected environment\n' >&2
  exit 1
fi
if bash "$fixture/dotfiles-manager/install.sh" --repair-environment; then
  printf 'repair accepted a symlinked selected environment\n' >&2
  exit 1
fi
[ -f "$test_dir/selected-environment/synced" ]
rm "$env_dir/$selection"
mv "$test_dir/selected-environment" "$env_dir/$selection"

# An unmanaged selection must not be read through or overwritten.
mv "$env_dir/.dotfiles-current" "$test_dir/current-selection"
printf 'keep selection\n' > "$test_dir/user-selection"
ln -s "$test_dir/user-selection" "$env_dir/.dotfiles-current"
if "$HOME/.local/bin/dotfiles-manager"; then
  printf 'manager accepted a symlinked environment selection\n' >&2
  exit 1
fi
if bash "$fixture/dotfiles-manager/install.sh" --repair-environment; then
  printf 'repair accepted a symlinked environment selection\n' >&2
  exit 1
fi
[ "$(cat "$test_dir/user-selection")" = 'keep selection' ]
rm "$env_dir/.dotfiles-current"
printf 'keep regular selection\n' > "$env_dir/.dotfiles-current"
if "$HOME/.local/bin/dotfiles-manager"; then
  printf 'manager accepted an unmanaged environment selection\n' >&2
  exit 1
fi
if bash "$fixture/dotfiles-manager/install.sh" --repair-environment; then
  printf 'repair overwrote an unmanaged environment selection\n' >&2
  exit 1
fi
[ "$(cat "$env_dir/.dotfiles-current")" = 'keep regular selection' ]
rm "$env_dir/.dotfiles-current"
mv "$test_dir/current-selection" "$env_dir/.dotfiles-current"
bash "$fixture/dotfiles-manager/uninstall.sh"
[ ! -e "$env_dir" ]
[ ! -L "$HOME/.local/bin/dotfiles-manager" ]
bash "$fixture/dotfiles-manager/uninstall.sh"

# Neither install nor uninstall may overwrite an unrelated environment.
mkdir -p "$env_dir"
printf 'keep\n' > "$env_dir/user-file"
if bash "$fixture/dotfiles-manager/install.sh"; then
  printf 'unmanaged manager environment was accepted\n' >&2
  exit 1
fi
if bash "$fixture/dotfiles-manager/dotfiles-manager"; then
  printf 'launcher accepted an unmanaged manager environment\n' >&2
  exit 1
fi
if bash "$fixture/dotfiles-manager/uninstall.sh"; then
  printf 'unmanaged manager environment was removed\n' >&2
  exit 1
fi
[ "$(cat "$env_dir/user-file")" = keep ]
cp "$repo_dir/script/setup" "$fixture/script/"
mkdir -p "$fixture/regular" "$fixture/example.optional"
for module in dotfiles-manager regular example.optional python uv; do
  # The generated installer expands ORDER_LOG when it runs, not here.
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s" >> "$ORDER_LOG"\n' "$module" > "$fixture/$module/install.sh"
done
printf '#!/usr/bin/env bash\nexit 0\n' > "$test_dir/bin/brew"
printf '#!/usr/bin/env bash\nexit 0\n' > "$test_dir/bin/sudo"
chmod +x "$test_dir/bin/brew" "$test_dir/bin/sudo"
export ORDER_LOG="$test_dir/order" CODESPACES=
bash "$fixture/script/setup"
[ "$(head -n 1 "$ORDER_LOG")" = dotfiles-manager ]
[ "$(grep -c '^dotfiles-manager$' "$ORDER_LOG")" -eq 1 ]
[ "$(grep -c '^regular$' "$ORDER_LOG")" -eq 1 ]
if grep -q '^example.optional$' "$ORDER_LOG"; then
  printf 'optional module was installed by bulk setup\n' >&2
  exit 1
fi
printf 'Manager bootstrap regression tests passed\n'
