# Module configuration reference

## Module installers

Installers using `mise_install_module` link their `mise.toml` into `MISE_CONFIG_DIR/conf.d/<module>.toml` and install the declared tools. The default config directory is `${XDG_CONFIG_HOME:-$HOME/.config}/mise`. An unmanaged module config is left unchanged and its tools are not installed by that module.

The shared symlink helper moves an existing non-dangling destination to `<destination>.backup` before linking. It does not back up dangling links or rotate backups. Individual installers can differ; see the [module catalog](modules.md).
