# docker-cleanup

`docker-cleanup` removes stopped containers, unused networks and volumes, and dangling images without prompting. It runs Docker's container, network, volume, and image prune commands with `-f`. Deleted volumes may contain data.

Docker must be available on `PATH`. See the [script](https://github.com/fardjad/dotfiles/blob/master/helper-scripts/common/docker-cleanup).
