---
name: artifact-review
description:
  Set up and run browser-based review of generated artifacts, or address saved review comments. Discover the project's
  build, preview, and source mapping and adapt the review interface to the artifact.
---

# Artifact review

Use this skill when someone wants to annotate a browser-rendered artifact and have an agent address the comments in its
sources. Artifacts can include documents, slide decks, visualizations, or other generated output. Discover the project
rather than assuming an output format, build system, viewer, layout, URL scheme, source location, or implementation.
Reuse a working review workflow if one already exists.

Resolve the skill directory as the directory containing this `SKILL.md`. If `.personalization.md` exists there, read it
at the start and apply its choices for the current project unless the user gives newer instructions. Validate its paths
and settings against the current project before using them.

## Discover the artifact

Read the project's instructions, configuration, build and preview commands, source files, and existing review tooling.
Identify how to produce or serve the artifact locally, what its editable sources are, and whether its preview is static
or generated on demand. Inspect representative parts of the rendered artifact, including any composed from multiple
sources. Check how navigation, viewer state, redirects, base paths, and updates work where applicable.

Trace representative rendered content back to editable sources using the project's configuration and available source
metadata. Account for generated content, included material, multiple source files, and ambiguous mappings. Verify
mappings against the rendered artifact rather than inferring a filename from a URL or a slide number. Record an exact
source only when supported by evidence; otherwise retain the artifact and location context and identify candidate
sources where possible.

Inspect the rendered artifact and its viewer, including how their structure and state change during navigation. Find a
way to add review controls to the local preview without changing published output or interfering with the artifact's own
behavior. The review surface may need an overlay or a separate local viewer if its content cannot expose selectable
elements. Respect the project's security restrictions and existing preview workflow. Apart from the placement choice
below, ask when discovery cannot resolve a material decision or when the artifact or its sources are inaccessible;
explain what is missing and the choices.

## Personalization and placement

Choose an implementation language and stack that fit the project's existing runtimes, tooling, dependencies, and
maintenance conventions. Prefer an existing stack when it is a clear fit. When the choice is not clear or has material
tradeoffs, explain the viable options and ask the user before choosing.

Before creating a new wrapper or other project-specific review helpers, ask the user where to put them:

1. Follow project conventions, placing them alongside general repository scripts or the helpers that generate the
   artifact. Explain if no relevant convention exists.
2. Place them in the skill directory and reference their paths in `.personalization.md`.

Record the selected location, relevant helper paths, build and preview commands, and other project-specific settings in
`.personalization.md` beside `SKILL.md`. Create it if needed. Reuse a valid recorded choice for later runs; ask again if
it is missing, no longer works, or the user wants to change it. If the skill directory is shared by projects, keep each
project's settings separate and do not overwrite another project's choices.

Keep `.personalization.md` and `review-data/` in the skill directory out of Git. The skill's `.gitignore` covers these
paths; retain it when copying or adopting the skill. Before writing or importing data, check that applicable ignore
rules cover the paths and that they are not already tracked. If the skill directory is read-only, the paths are already
tracked, or the ignore rules cannot protect them, ask the user how to proceed rather than writing elsewhere or silently
exposing data.

## Provide a local review workflow

Choose the simplest integration that fits the discovered project. Prefer existing tools and conventions; do not require
a particular output format, generator, or browser. Keep project-specific setup explicit and reusable. Preserve normal
navigation, assets, and viewer state. Do not modify generated output as the source of truth.

The browser interface must let the user:

- Attach a comment to a meaningful location in the artifact, or to the whole artifact. Support text selection when
  available and a visual region, page or slide, or time position when appropriate for the content. Do not require
  selectable text for visual material.
- See the selected content or location and its context before saving.
- View saved comments across the artifact, navigate to their locations, and edit or remove comments deliberately.
- See save and load failures without losing an unsaved comment.

Persist comments in a readable local file under `review-data/` in the skill directory, outside published output. Keep
data for different projects separate if they share the skill directory. For each comment retain the comment, artifact
identity, and enough location context to find the target again. Depending on the artifact, this may include a URL, page
or slide identifier, section, selected text, normalized visual coordinates, time position, and artifact revision. Record
verified source information when available. Distinguish repeated content where possible and do not claim a precise
source location when it cannot be verified. Protect sensitive locations or captured content from accidental disclosure.
Preserve existing comments across rebuilds and restarts; handle concurrent writes and invalid data without silently
losing comments.

Keep the review interface and comments local by default. Do not expose them in published output, send them to a third
party, or commit them accidentally. If a local service is needed, bind it to the local machine and protect its file and
write operations against untrusted origins and unsafe paths. Render comment text as data, not executable content. Ask
before enabling remote access or external storage. Document where comments are saved and any privacy or sharing
implications.

## Make it repeatable

Provide a straightforward way to build or start the review preview again, and document the commands, prerequisites,
comment location, and whether rebuilding is needed to see source changes. Follow the project's documentation and
instruction conventions. Do not replace or delete existing comments or unrelated configuration. When an existing setup
is reused, verify that it still matches the current artifact workflow instead of installing a second one. If it stores
comments elsewhere, migrate them into skill-local storage without overwriting existing data or deleting the originals;
update the workflow to use the new location. Ask if the migration is ambiguous or would conflict with existing data.

Verify the actual browser workflow on representative parts of the artifact: select or mark content, save a comment,
navigate or reload, and confirm that the comment and its location remain available. For visual or time-based content,
verify that the saved location still identifies the intended region or position after navigating and resizing when
applicable. Also check a whole-artifact comment and removal, persistence across restart, error handling, and that the
review interface and comments are absent from published output. Use isolated or clearly identifiable test comments, and
remove only the test data you created. Test relevant security and persistence boundaries at the narrowest useful level.
Report what was verified and any limitations.

## Address comments

When asked to act on review comments, read the applicable personalization and locate the saved file under `review-data/`
in the skill directory. Read the relevant comments and trace each one to the current editable source, including included
or generated material. Treat the saved location, revision, and content as context that may be stale, not proof of an
exact match. If the intended content or requested change remains ambiguous after inspection, ask rather than guessing.

Make the requested changes, verify them using the project's appropriate checks, and report what was addressed and what
remains unresolved. After addressing comments, proactively ask whether to remove the addressed comments or keep them.
Delete only what the user approves; preserve unresolved comments and do not silently discard feedback.
