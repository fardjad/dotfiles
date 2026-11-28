# Jcode

[Jcode](https://github.com/1jehuang/jcode) is an AI coding assistant. This module installs a patched build from [Fardjad's fork](https://github.com/fardjad/jcode).

The module links `~/.jcode/config.toml`, backing up an existing configuration, even if Jcode is already on `PATH`. In that case it normally leaves the existing installation in place. Set `JCODE_FORCE_INSTALL=1` to run the source installation instead.

Source installation installs the Python, Bun, just, and Rust modules, then clones Fardjad's `personalized` branch into `~/.jcode/source` if absent. An existing checkout is reused without updating it. Setup stops if the checkout has changes, is on another branch, or the path is not a Git repository. Preserve or commit any changes, switch to the expected branch, or move an unrelated path aside before rerunning.

On Ubuntu, source builds require `pkg-config` and the OpenSSL development headers. Install them with `sudo apt install pkg-config libssl-dev` before running the installer.

The current fork's build creates or refreshes a patched worktree and installs a release binary. This can replace the Jcode launcher and update the active build. It attempts to configure desktop launch hotkeys and, on macOS, a launcher. The fork skips shell startup-file changes by default; setting `JCODE_CONFIGURE_PATH=1` opts in. If the patched worktree has changes or an unfinished Git operation, preserve the changes and resolve the operation before retrying.

Source installation sets up the fork's plugins, worker blueprints, and skills. It stops rather than overwrite unmanaged assets at those destinations; move or preserve them before retrying.

The patched build disables telemetry. Zsh adds `~/.local/bin` to `PATH` and disables the Jcode menubar.

The uninstaller removes matching managed links when it can verify them. It keeps the source checkout, builds, plugins, skills, and other user data. An unverified launcher is left in place for manual review.
