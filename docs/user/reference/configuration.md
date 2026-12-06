# Module configuration reference

## Module installers

Modules using `mise_install_module` make their declared tools available through mise. Their `mise.toml` is linked into `MISE_CONFIG_DIR/conf.d/<module>.toml`; the default config directory is `${XDG_CONFIG_HOME:-$HOME/.config}/mise`. An unmanaged module config is left unchanged, and that module does not install its tools.

The module tool declarations enable mise automatic updates. Mise checks installed tools in global configuration at its configured interval, normally 24 hours, when their shims run or an activated shell triggers an update. Updates stay within each configured version request and do not run module upgrade scripts.
They do not run offline, in CI, or in locked mode. Project configuration can override a module's global tool request.

If setup reports an unmanaged module config, inspect that file and decide whether to keep your settings or use the module's configuration before rerunning the installer.

!!! note "Why are module upgrade scripts separate?"
Mise can update a declared tool without rerunning its module's setup. Use the module's upgrade instructions when an update also needs configuration or other follow-up work.

The shared symlink helper moves an existing non-dangling destination to `<destination>.backup` before linking. It does not back up dangling links or rotate backups. Individual installers can differ; see the [module catalog](modules.md).
