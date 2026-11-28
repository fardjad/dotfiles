# Module configuration reference

## Module installers

Installers using `mise_install_module` link their `mise.toml` into `MISE_CONFIG_DIR/conf.d/<module>.toml` and install the declared tools. The default config directory is `${XDG_CONFIG_HOME:-$HOME/.config}/mise`. An unmanaged module config is left unchanged and its tools are not installed by that module.

The shared symlink helper moves an existing non-dangling destination to `<destination>.backup` before linking. It does not back up dangling links or rotate backups. Individual installers can differ; see the [module catalog](modules.md).

## OMP settings

The `omp` module links `config.yml` and `models.yaml` from `omp/config.symlink/` into `~/.omp/agent`, using the shared symlink helper's backup behavior. The linked model configuration replaces any previously active provider definitions. OMP may write settings changes into the linked repository files; do not store credentials in them. Skills, sessions, credentials, and models are not managed by this module.

The module enables mise automatic updates for OMP's latest release and disables OMP's own automatic updater. Mise checks for updates when its shim or `mise exec` runs OMP, or at shell prompts when mise is activated. Run `mise upgrade omp` to update manually.
