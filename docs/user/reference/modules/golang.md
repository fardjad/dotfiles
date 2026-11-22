# Go

The module declares the latest Go through mise and installs Mercurial, Bison, and protobuf with Homebrew. On non-macOS systems, the installer runs `go env -w CC=gcc CXX=g++` through mise, changing Go's persistent compiler settings.

In Zsh, the module sets `GO_BIN_DIR` to `~/go/bin` and prepends that directory to `PATH` when it exists.
