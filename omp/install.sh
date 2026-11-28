#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable
mise_install_module

mkdir -p "$HOME/.omp/agent"
link_file ./config.symlink/config.yml "$HOME/.omp/agent/config.yml"
link_file ./config.symlink/models.yaml "$HOME/.omp/agent/models.yaml"
