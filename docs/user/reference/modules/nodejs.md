# Node.js

The module declares Node LTS through mise. The installer also installs the latest npm and Corepack globally and enables Corepack.

The separate [`nodejs/upgrade-node.sh`](https://github.com/fardjad/dotfiles/blob/master/nodejs/upgrade-node.sh) requires mise, Node.js, and npm. It records the names of existing global npm packages, upgrades Node with mise, reinstalls those packages at their latest versions, and repeats the npm and Corepack setup. It suggests `mise prune --dry-run` to review unused Node versions.
