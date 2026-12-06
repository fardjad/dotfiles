---
name: diataxis-documentation
description: Write and maintain accurate Diátaxis documentation for users and maintainers. Use for documentation changes or changes that affect documented behavior.
---

<!-- skill-linter-disable: unused-resources -- references/AWESOME-COPILOT-LICENSE and references/UNSLOP-LICENSE are bundled attribution license files -->

# Diátaxis documentation

When a change affects documented behavior, update the relevant existing documentation in the same change. Write clearly and accurately for the reader's goal, using consistent terminology and style. Verify technical details and examples.

## Diátaxis

Choose the document type for the reader's goal:

- Tutorials teach through practical steps.
- How-to guides give steps for a specific problem.
- Reference describes the machinery.
- Explanation clarifies a topic.

## Locations

Follow the repository's existing documentation layout if one is established. Otherwise, default to separate audience trees: `docs/maintainers/` for project and repository maintainers, and `docs/user/` for users. Within each, place content under `tutorials/`, `how-to/`, `reference/`, or `explanation/`. Create directories when they have content.

## Workflow

<!-- skill-linter-disable-next-line: llm-prescriptive-opinions -- intentionally applies bundled unslop voice guidance -->

Apply the bundled [Unslop guidance](references/unslop.md) when writing or editing prose. Reuse it if it is already in the current context and unchanged; otherwise load it.

For routine updates to existing documentation and small inline changes, write directly without a new outline or approval.

For new standalone documentation:

1. Determine the document type, target audience, reader's goal, and scope, including exclusions. Ask about any gaps.
2. Propose an outline and wait for approval before writing the full document.
3. Write the approved documentation in Markdown using the principles above.

## Readability and structure

Avoid dense walls of text. Structure content so readers can scan it quickly and find what they need without reading prose end to end:

- Scaffold information step by step when the format fits (numbered steps for tutorials and how-to guides, concise tables for reference).
- Use tables for comparisons, options, schemas, and troubleshooting matrices.
- Use diagrams (such as Mermaid flowcharts or sequence diagrams) where they clarify architecture, lifecycles, or multi-step flows better than paragraphs.
- Explain why things work the way they do when that rationale helps readers avoid mistakes or make decisions.
- Keep rationale skippable for task-focused readers: place deeper rationale in Explanation documents, and keep inline "why" notes in How-to or Reference documents visually distinct and skippable (for example, collapsible `<details><summary>Why: ...</summary>` blocks or clearly separated callouts).

## Context and sources

Use relevant local files as sources and supplied Markdown for tone, style, and terminology. Don't copy prose from supplied Markdown unless explicitly asked. Consult official external sources when needed to verify tool identities or official links. Otherwise, consult external sources only when the user provides a link and asks you to use it.

Use these domain documents when they exist:

- If `GLOSSARY-MAP.md` exists, follow it to the relevant context glossaries; otherwise, use the root `GLOSSARY.md` if present. Use the preferred terms and respect context-specific meanings.
- Consult relevant system-wide and context-specific ADRs, including those under `docs/adr/`. Account for a decision's status when provided, and use its rationale when explaining the design.
- Cross-check these artifacts against current behavior and flag contradictions or potentially stale decisions rather than presenting them as fact.

These artifacts are optional. Do not create or relocate them solely to write documentation, and do not require another skill to use them.
