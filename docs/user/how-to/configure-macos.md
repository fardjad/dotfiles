# Apply macOS defaults

The `macos` module does not apply system preferences automatically. Review the [script](https://github.com/fardjad/dotfiles/blob/master/macos/setup-macos.sh) before running it: it disables the application-opening quarantine dialog, disk-image verification, and Crash Reporter dialogs. It also rebuilds Launch Services registrations, makes `~/Library` and `/Volumes` visible, and uses sudo for `/Volumes`.

Apply the defaults:

```bash
~/.dotfiles/macos/setup-macos.sh
```

See the [macOS module reference](../reference/modules/macos.md) for software installed by the module.
