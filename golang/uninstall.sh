#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"

module_disable

result=0
uninstall_mise || result=1
uninstall_brew || result=1
exit "$result"
