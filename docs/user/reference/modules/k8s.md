# Kubernetes tools

The installer installs kubectl, Helm, kubectx, and kubens through mise. Helm uses release assets for macOS and Linux on ARM64 and x86-64. This module does not install or require Docker; Go remains in `golang`.

Once its own config link is in place, the installer removes repository-managed `conf.d/kubectl.toml`, `helm.toml`, and `kubectx.toml` links from the earlier separate modules. User-managed fragments are left untouched, with a warning to check for duplicate declarations. If `conf.d/k8s.toml` is user-managed, the installer leaves it and the earlier links alone.
