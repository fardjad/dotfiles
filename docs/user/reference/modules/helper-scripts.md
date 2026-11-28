# helper-scripts

This module makes the common helpers available under `~/.helper-scripts`, along with the macOS helpers on macOS. Existing directories at those names are left in place rather than replaced. Zsh adds its subdirectories to `PATH` so the helpers can be run by name.

## Common helpers

| Helper                                                         | Purpose                                                                       |
| -------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| [docker-cleanup](../helpers/docker-cleanup.md)                 | Removes stopped containers, unused networks and volumes, and dangling images. |
| [download-youtube-video](../helpers/download-youtube-video.md) | Downloads a video as MP4 with English subtitles.                              |
| [git-config-personal](../helpers/git-config-personal.md)       | Sets the dotfiles owner's Git identity in the current repository.             |

## macOS helpers

| Helper                                           | Purpose                                  |
| ------------------------------------------------ | ---------------------------------------- |
| [flush-dns-cache](../helpers/flush-dns-cache.md) | Clears cached DNS information.           |
| [reset-iconcache](../helpers/reset-iconcache.md) | Deletes icon caches.                     |
| [reset-launchpad](../helpers/reset-launchpad.md) | Resets Launchpad data and restarts Dock. |
