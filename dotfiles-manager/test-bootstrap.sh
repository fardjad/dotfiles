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
printf '#!/usr/bin/env bash\nexit 0\n' > "$fixture/python/install.sh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$fixture/uv/install.sh"
cat > "$test_dir/bin/mise" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *github:astral-sh/uv*) printf '%s\n' "$FAKE_UV" ;;
  *) printf '%s\n' "$FAKE_PYTHON" ;;
esac
EOF
printf '#!/usr/bin/env bash\nexit 0\n' > "$test_dir/bin/fake-python"
cat > "$test_dir/bin/fake-uv" <<'EOF'
#!/usr/bin/env bash
set -eu
if [ "$1" = venv ] && [ "$2" = --allow-existing ] && [ "$3" = --python ]; then
  [ "$4" = "$FAKE_PYTHON" ]
  mkdir -p "$5/bin"
  cp "$FAKE_PYTHON" "$5/bin/python"
elif [ "$1" = sync ] && [ "$2" = --locked ] && [ "$3" = --no-install-project ]; then
  [ "$4" = --python ] && [ "$5" = "$FAKE_PYTHON" ]
  [ "$6" = --project ] && [ -f "$7/pyproject.toml" ] && [ -f "$7/uv.lock" ]
  [ -x "$UV_PROJECT_ENVIRONMENT/bin/python" ]
  printf 'installed\n' > "$FAKE_PIP_LOG"
else
  printf 'unexpected fake uv command\n' >&2
  exit 1
fi
EOF
chmod +x "$test_dir/bin/mise" "$test_dir/bin/fake-python" "$test_dir/bin/fake-uv"
export HOME="$test_dir/home" PATH="$test_dir/bin:$PATH"
export XDG_DATA_HOME="$test_dir/data" XDG_STATE_HOME="$test_dir/state"
export FAKE_PYTHON="$test_dir/bin/fake-python" FAKE_UV="$test_dir/bin/fake-uv" FAKE_PIP_LOG="$test_dir/pip-log"
unset MISE_CONFIG_DIR XDG_CONFIG_HOME || true

env_dir="$XDG_DATA_HOME/dotfiles/dotfiles-manager"
bash "$fixture/dotfiles-manager/install.sh"
[ -f "$env_dir/.dotfiles-owned" ]
[ -f "$FAKE_PIP_LOG" ]
[ "$(readlink "$HOME/.local/bin/dotfiles-manager")" = "$fixture/dotfiles-manager/dotfiles-manager" ]
bash "$fixture/dotfiles-manager/install.sh"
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
if bash "$fixture/dotfiles-manager/uninstall.sh"; then
  printf 'unmanaged manager environment was removed\n' >&2
  exit 1
fi
[ "$(cat "$env_dir/user-file")" = keep ]
cp "$repo_dir/script/setup" "$fixture/script/"
mkdir -p "$fixture/regular" "$fixture/example.optional"
for module in dotfiles-manager regular example.optional python uv; do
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
