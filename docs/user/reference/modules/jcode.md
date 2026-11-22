# Jcode

The installer links `~/.jcode/config.toml` even if Jcode is already on `PATH`, then normally skips installation in that case. Set `JCODE_FORCE_INSTALL=1` to force the source installation.

For a source installation, it installs the Python, Bun, just, and Rust modules, clones the `personalized` branch of `fardjad/jcode` into `~/.jcode/source` if needed, runs the patched build, and sets up assets. An existing source directory must be a clean Git checkout on that branch. A dirty checkout, another branch, or a non-repository directory stops installation.

Zsh adds `~/.local/bin` to `PATH` and disables Jcode telemetry and the menubar.
