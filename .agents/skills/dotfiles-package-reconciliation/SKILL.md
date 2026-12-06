---
name: dotfiles-package-reconciliation
description:
  Compare OS-installed software with dotfiles-managed tools and plan safe consolidation. Use when asked to investigate
  duplicate packages, preinstalled OS tools, or switch system tools to dotfiles-managed versions for consistency across
  machines.
---

# Reconcile system and dotfiles packages

Favor dotfiles-managed tools for consistent behavior across machines when they can safely replace the relevant system
command. Package overlap alone is not proof that removal is safe or desirable.

## Inventory and compare

- Identify the OS and package managers, actual installed packages, versions, package ownership, active services and
  executables, and the dotfiles' current declarations and installation records. Inspect relevant installers,
  uninstallers, mise configs, Brewfiles, and shell PATH setup. Never inspect real dotenv files.
- Match equivalents by function and executable as well as package name. Separate CLI tools from daemons, libraries,
  language bindings, desktop apps, and bundled dependencies. For each overlap, show OS and dotfiles sources and
  versions, actual PATH precedence, and, where useful, install reason and default-versus-optional status. Verify
  defaults using local distribution manifests or other authoritative evidence; distinguish today's defaults from what
  was installed originally and label unknowns.
- Inspect reverse and optional package dependencies, dependency alternatives, and effects on system integration. Package
  managers normally cannot use a mise or Homebrew installation to satisfy an OS package dependency; do not bypass their
  checks or remove a daemon required by a service. Check dependencies recursively when assessing the consequences of
  removal, including applications, services, and graphical integrations. A tool used in interactive shells may be
  unavailable to system services or noninteractive sessions.

## Make and carry out a plan

- Recommend retaining system packages needed by the OS, package dependencies, services, or compatibility. Where safe,
  prefer the existing dotfiles version or propose adding a focused module before removing its OS counterpart. Explain
  version differences, feature or backend differences, runtime prerequisites, and potential PATH or update behavior.
  Distinguish required libraries from duplicate executables.
- For tools absent from the dotfiles, follow repository module and documentation conventions. Verify official,
  maintainer-supported distribution sources and assets for supported operating systems and architectures. Ensure
  installers and uninstallers are rerunnable and preserve user data. Do not assume one platform's package layout applies
  to another.
- When the user requests a plan first, show exact proposed package and repository changes, what stays and why, and any
  uncertain dependencies; wait for approval before mutations. Otherwise act within the user's authorization and
  applicable privilege boundaries. Install and test replacements before removal. Use the package manager's dependency
  checks and avoid broad autoremove or forced removals. Do not silently add or remove unrelated packages.
- Verify executable resolution in a representative shell and, where relevant, noninteractive contexts; check versions,
  services, and package-manager dependency health. Report completed changes, retained overlaps, missing or deferred
  replacements, and meaningful limitations.
