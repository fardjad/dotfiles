# Herdr

The installer installs Herdr and the shared Python module through mise, links its configuration, and installs the declared Annotate, Sidebar, and Navigator plugins. Plugin installation runs upstream build hooks. Review the sources first and do not run it concurrently with other plugin management. Empty `XDG_CONFIG_HOME` or `XDG_STATE_HOME` is rejected.

See [Herdr's plugin and shortcut reference](../herdr-plugins.md) for conflict handling, requirements, and standalone use.
