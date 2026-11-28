# Publish the documentation

Install `uv` and Python 3.11 or newer, then run the commands below from the repository root. Documentation is in `docs/`; Zensical configuration is at the root.

## Preview and build locally

Start a preview server and open the address it prints:

```bash
uvx --refresh zensical serve
```

The site follows the system color scheme by default. The header toggle cycles through light, dark, and system modes.

Build with the workflow's strict checks:

```bash
uvx --refresh zensical build --clean --strict
```

These commands fetch the latest Zensical release, so results can change when a new version is published.

The generated site is written to `site/`. Links to repository files outside `docs/` open on GitHub.

## Review documentation

Build the site, then start the local review server:

```bash
uvx --refresh zensical build --clean --strict
just docs-review
```

Open the printed address in your browser. Select text in a page and add a comment in the review panel, or leave a comment on the whole page. The panel lists comments from all pages and lets you navigate to, edit, or remove them. Rebuild the site to see documentation changes.

Comments are saved in `.agents/skills/artifact-review/review-data/notes.json`, not sent to the published site. The file is ignored by Git and persists when the server stops. Tell your coding assistant to address the review comments. Review them before sharing the file: it may contain private text.

## Enable GitHub Pages

A repository administrator must open **Settings > Pages** and select **GitHub Actions** as the build and deployment source. The published site is at <https://fardjad.github.io/dotfiles/>.

## Deploy changes

The workflow runs a strict build on pushes and pull requests. Only a successful push build on `master` deploys. A manual run from the Actions tab also deploys if you select `master`; other branches only build.

Deployments use the `github-pages` environment. Satisfy any required environment approvals before deployment can proceed.
