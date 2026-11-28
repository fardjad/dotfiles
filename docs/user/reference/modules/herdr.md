# Herdr

[Herdr](https://github.com/herdrdev/herdr) is a terminal multiplexer for working with coding agents.

This module links `${XDG_CONFIG_HOME:-$HOME/.config}/herdr/config.toml`, preserving an existing configuration as a `.backup`, and provides Herdr with the declared Annotate, Sidebar, and Navigator plugins. It also installs the shared Python module. Empty `XDG_CONFIG_HOME` or `XDG_STATE_HOME` is rejected; unset either variable or give it a nonempty path before rerunning.

Plugin installation runs upstream build hooks without prompting. Review and trust the declared sources first, and do not run setup concurrently with other plugin management. Installing Navigator requires Cargo on `PATH`; Sidebar can also fall back to a Rust build if a matching prebuilt binary is unavailable. On Linux, Annotate clipboard support requires `wl-copy`, `xclip`, or `xsel`.

Healthy plugins are left in place rather than updated; missing or unhealthy plugins are installed again, with disabled plugins kept disabled. Setup stops for source conflicts or inconsistent registry data. Resolve the conflict or registry problem before rerunning; an incomplete installation also needs its underlying error resolved before retrying.

See [Herdr's plugin and shortcut reference](../herdr-plugins.md) for conflict handling, requirements, and standalone use.

The uninstaller leaves Herdr's plugin registry and plugin installations in place; review them separately if you no longer need them.
