# Module configuration reference

## Module installers

Modules using `mise_install_module` make their declared tools available through mise. Their `mise.toml` is linked into `MISE_CONFIG_DIR/conf.d/<module>.toml`; the default config directory is `${XDG_CONFIG_HOME:-$HOME/.config}/mise`. An unmanaged module config is left unchanged, and that module does not install its tools.

If setup reports an unmanaged module config, inspect that file and decide whether to keep your settings or use the module's configuration before rerunning the installer.

The shared symlink helper moves an existing non-dangling destination to `<destination>.backup` before linking. It does not back up dangling links or rotate backups. Individual installers can differ; see the [module catalog](modules.md).
