# Module catalog

See [installation and uninstallation](../how-to/install.md) and [module configuration](configuration.md) for shared setup behavior.

## Shell and terminal

- [bash](modules/bash.md)
- [zsh](modules/zsh.md)
- [atuin](modules/atuin.md)
- [starship](modules/starship.md)
- [herdr](modules/herdr.md)
- [ghostty](modules/ghostty.md)
- [terminal-browser](modules/terminal-browser.md)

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

- [actionlint](modules/actionlint.md)
- [age](modules/age.md)
- [bat](modules/bat.md)
- [bitwarden-cli](modules/bitwarden-cli.md)
- [brew-cu](modules/brew-cu.md)
- [coreutils](modules/coreutils.md)
- [eza](modules/eza.md)
- [fzf](modules/fzf.md)
- [gh](modules/gh.md)
- [jq](modules/jq.md)
- [just](modules/just.md)
- [k9s](modules/k9s.md)
- [lazygit](modules/lazygit.md)
- [mdfried](modules/mdfried.md)
- [playwright-cli](modules/playwright-cli.md)
- [ripgrep](modules/ripgrep.md)
- [rtk](modules/rtk.md)
- [sfw](modules/sfw.md)
- [tailscale](modules/tailscale.md)
- [terraform](modules/terraform.md)
- [tlrc](modules/tlrc.md)
- [tree](modules/tree.md)
- [tree-sitter-cli](modules/tree-sitter-cli.md)
- [watch](modules/watch.md)
- [yt-dlp](modules/yt-dlp.md)

## Development environments

- [jcode](modules/jcode.md)
- [mcpproxy](modules/mcpproxy.md)
- [omp](modules/omp.md)
- [opencode](modules/opencode.md)
- [lazyvim](modules/lazyvim.md)
- [docker](modules/docker.md)
- [k8s](modules/k8s.md)
- [dotfiles-manager](../how-to/install.md#manage-modules-interactively)

## System configuration

- [macos](modules/macos.md)
- [helper-scripts](modules/helper-scripts.md)
- [pkg-config](modules/pkg-config.md) (shell configuration only)

## Optional modules

Optional modules are excluded from bulk setup. Install one with `bash ~/.dotfiles/<module>/install.sh`, replacing `<module>` with its directory name.

- [macos-personal.optional](modules/macos-personal.optional.md): personal tools and apps; macOS only.
- [macos-work.optional](modules/macos-work.optional.md): work tools and apps; macOS only.
