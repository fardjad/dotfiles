---
name: dotfiles-upgrade-cleanup
description:
  Reconcile remnants of older dotfiles versions after an upgrade, using per-machine history and verified installation
  evidence. Use when asked to clean up retired modules, old managed links, or obsolete dotfiles-managed tools.
---

# Clean up after a dotfiles upgrade

Identify changes since this machine's last reconciliation and remove confirmed obsolete dotfiles-managed artifacts
within the user's authorized scope. Preserve unrelated work, user data, backups, shared dependencies, and independently
managed installations.

## Establish the baseline

- Inspect the repository state, current commit, installation records, and `.dotfiles-state/upgrade-cleanup.json` when
  present. Never read or expose real dotenv files.
- The snapshot is specific to this checkout and machine. Validate its repository identity and commit with Git; do not
  assume an invalid, missing, unreachable, or foreign baseline is trustworthy. Check merge ancestry and uncommitted
  changes. Compare the baseline to the current checkout, examining relevant history and actual historical installer
  declarations, including renames and replacements. Do not execute historical scripts blindly.
- If there is no usable snapshot, default to the OS installation date as the starting point when it can be inferred from
  reliable local evidence, such as installer or package-manager logs. Explain the evidence and assumption, then inspect
  relevant Git history from that date. If the date cannot be inferred, ask the user for a starting date or revision
  before determining the audit range; do not claim a complete historical audit.
- Treat a snapshot as an audit checkpoint, not proof that everything was removed. Revisit pending entries even when the
  checkpoint commit has not changed.

## Reconcile

- Compare retired modules and changed install methods with the live system: module lifecycle records, managed symlinks,
  package managers, tool versions, services, and actual command paths. For symlinks, verify the exact target and
  ownership; never remove a link merely because it is broken. Account for tracked and untracked local changes and
  module-managed data.
- Distinguish a retired dotfiles installation from a separately installed copy, replacement, or active dependency. Check
  package ownership, reverse dependencies, required services, running use, and other configurations before proposing
  package removal. Retain anything whose ownership or continued use is uncertain. Use the
  `dotfiles-package-reconciliation` skill for broader OS-versus-dotfiles comparisons.
- Present findings and proposed actions at the detail appropriate to their impact. Honor any request to review a plan
  first. When authorized, remove only confirmed obsolete artifacts using their package manager and targeted,
  ownership-checked operations; avoid broad recursive cleanup and automatic dependency removal. Preserve user files and
  backups. Follow applicable platform guidance and privilege rules.
- Verify the relevant removals, remaining dependencies, and commands. Report completed work, intentionally retained
  items, failures, and uncertain findings.

## Checkpoint

After a completed reconciliation, write `.dotfiles-state/upgrade-cleanup.json` (a Git-ignored, machine-local file).
Include a schema version, repository identity, checkpoint commit, timestamp, a short description of the audited scope,
and pending or deferred findings with enough evidence to revisit them. Record actual completed actions without secrets
or file contents. Write atomically. Do not advance past unaudited changes or mark pending actions complete; preserve
prior pending entries until resolved. If no mutation was requested, do not claim changes were made. Never use the
snapshot to authorize a later removal.
