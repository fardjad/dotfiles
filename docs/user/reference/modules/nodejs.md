# Node.js

[Node.js](https://nodejs.org/) is a JavaScript runtime. [npm](https://www.npmjs.com/) manages JavaScript packages, and [Corepack](https://github.com/nodejs/corepack) manages package-manager versions.

This module provides Node LTS, along with the latest npm and Corepack installed globally. Corepack is enabled.

Automatic Node updates do not run the module's upgrade script. Global npm packages and Corepack from the previous Node installation may not be available in the new one. The manual upgrade script below records the package names before upgrading and reinstalls them.

To upgrade Node and reinstall existing global npm packages at their latest versions rather than preserving their versions, run:

```sh
bash ~/.dotfiles/nodejs/upgrade.sh
```

The upgrade script requires mise and a working Node.js and npm in the mise environment for your home directory. If Node.js or npm is unavailable, run the Node.js module installer first. It records global package names before upgrading; their versions are not preserved.

The script also installs the latest npm and Corepack and enables Corepack. After upgrading, preview unused Node versions that can be removed to free disk space:

```sh
mise prune --tools node --dry-run
```

Review the output before running `mise prune --tools node` to remove them. Mise determines which versions are unused from configurations it has tracked; a version needed by an untracked configuration may appear in the preview.
