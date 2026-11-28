# Apply macOS defaults

Apply the repository's macOS preferences when you want them. The `macos` module does not apply system preferences automatically. Read the [script](https://github.com/fardjad/dotfiles/blob/master/macos/setup-macos.sh) and understand what each command does before running it.

The script overwrites preferences for keyboard behavior, Finder, the Dock, screenshots, and other system features. It also rebuilds Launch Services registrations and makes `~/Library` and `/Volumes` visible.

Review the security tradeoffs before running it: it requests that disk-image verification and the application quarantine confirmation be disabled, suppresses crash dialogs, and stops Time Machine from offering new disks for backup. It also disables Finder's warning when changing a file extension. These settings can reduce protection or hide useful warnings.

The script does not stop on the first failed command, so check its output for errors and review the affected settings afterward. Existing preferences are not backed up; restore them through macOS settings or by changing the affected defaults if you do not want these choices.

Apply the defaults:

```bash
~/.dotfiles/macos/setup-macos.sh
```

See the [macOS module reference](../reference/modules/macos.md) for software installed by the module.
