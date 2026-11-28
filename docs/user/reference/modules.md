# Module catalog

See [installation](../how-to/install.md) and [module configuration](configuration.md) for shared setup behavior.

## Shell and terminal

- [bash](modules/bash.md)
- [zsh](modules/zsh.md)
- [atuin](modules/atuin.md)
- [starship](modules/starship.md)
- [tmux](modules/tmux.md)
- [herdr](modules/herdr.md)
- [ghostty](modules/ghostty.md)
- `terminal-browser`: installs the Homebrew cask on macOS; skips other systems.

## Languages and runtimes

- [bun](modules/bun.md)
- [deno](modules/deno.md)
- [dotnet](modules/dotnet.md)
- [golang](modules/golang.md)
- [jdk](modules/jdk.md)
- [nodejs](modules/nodejs.md)
- [python](modules/python.md)
- [ruby](modules/ruby.md)
- [rust](modules/rust.md)
- [uv](modules/uv.md)

## Command-line tools

- [bat](modules/bat.md)
- [brew-cu](modules/brew-cu.md)
- [coreutils](modules/coreutils.md)
- [eza](modules/eza.md)
- [fzf](modules/fzf.md)
- [gh](modules/gh.md)
- [jq](modules/jq.md)
- [just](modules/just.md)
- `k9s`: installs the Homebrew formula.
- [lazygit](modules/lazygit.md)
- [mdfried](modules/mdfried.md)
- [ripgrep](modules/ripgrep.md)
- [rtk](modules/rtk.md)
- [sfw](modules/sfw.md)
- `tailscale`: installs the Homebrew CLI formula, separate from the optional macOS app.
- [tlrc](modules/tlrc.md)

## Development environments

- [jcode](modules/jcode.md)
- `omp`: installs Oh My Pi through mise and links its configuration. An existing `omp` earlier in `PATH` takes precedence.
- [lazyvim](modules/lazyvim.md)
- [docker](modules/docker.md)
- [k8s](modules/k8s.md)

## System configuration

- [macos](modules/macos.md)
- [helper-scripts](modules/helper-scripts.md)
- [pkg-config](modules/pkg-config.md) (shell configuration only)

## Optional modules

Optional modules are excluded from bulk setup. Install one with `bash ~/.dotfiles/<module>/install.sh`, replacing `<module>` with its directory name.

- [macos-personal.optional](modules/macos-personal.optional.md): personal tools and apps; macOS only.
- `macos-work.optional`: work tools and apps; macOS only.
