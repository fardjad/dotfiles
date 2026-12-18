# macos

This module provides apps and tools on macOS. The installer skips non-macOS systems.

The module includes:

- [Homebrew Autoupdate](https://github.com/DomT4/homebrew-autoupdate), for scheduling Homebrew updates, and [pinentry-mac](https://github.com/GPGTools/pinentry), a macOS passphrase prompt used by autoupdate.
- [AppCleaner](https://freemacsoft.net/appcleaner/), an app uninstaller.
- [calibre](https://calibre-ebook.com/), an ebook manager and reader.
- [Espanso](https://espanso.org/), a text expander.
- [JetBrains Mono Nerd Font](https://www.nerdfonts.com/), a programming font with additional glyphs.
- [Firefox Developer Edition](https://www.mozilla.org/firefox/developer/), a browser for web development.
- [GitHub Desktop](https://desktop.github.com/), a graphical Git client.
- [Ghostty](https://ghostty.org/), a terminal emulator.
- [IINA](https://iina.io/), a media player.
- [Karabiner-Elements](https://karabiner-elements.pqrs.org/), a keyboard customizer.
- [Keka](https://www.keka.io/), a file archiver.
- [LinearMouse](https://linearmouse.app/), a mouse and trackpad customizer.
- [macFUSE](https://macfuse.github.io/), a framework for user-space file systems.
- [MeetingBar](https://meetingbar.app/), a menu-bar calendar and meeting app.
- [OBS Studio](https://obsproject.com/), a video recording and streaming app.
- [Obsidian](https://obsidian.md/), a notes app.
- [Only Switch](https://github.com/jacklandrin/OnlySwitch), a menu-bar utility for macOS settings.
- [Podman Desktop](https://podman-desktop.io/), a graphical container management app.
- [Raycast](https://www.raycast.com/), an app launcher and productivity tool.
- [Rectangle](https://rectangleapp.com/), a window manager.
- [Visual Studio Code](https://code.visualstudio.com/), a code editor.
- [Zed](https://zed.dev/), a code editor.

To enable Homebrew automatic updates, run:

```sh
brew autoupdate start 43200 --upgrade --cleanup --immediate --sudo
```

The module installer and bulk setup do not apply macOS defaults. See [Apply macOS defaults](../../how-to/configure-macos.md) for the separate command.
