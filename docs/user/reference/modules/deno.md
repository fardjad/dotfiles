# Deno

[Deno](https://deno.com/) is a JavaScript and TypeScript runtime.

In Zsh, when mise resolves an active Deno installation with a `bin` directory, the module sets `DENO_INSTALL_ROOT` to that installation and appends its `bin` directory to `PATH`. Global Deno installs are stored with the active installation.
