# Publish the documentation

Install `uv` and Python 3.11 or newer, then run the commands below from the repository root. Documentation is in `docs/`; Zensical configuration is at the root.

## Preview and build locally

Start a preview server and open the address it prints:

```bash
uvx --from zensical==0.1.2 zensical serve
```

The site follows the system color scheme by default. The header toggle cycles through light, dark, and system modes.

Build with the workflow's strict checks:

```bash
uvx --from zensical==0.1.2 zensical build --clean --strict
```

The generated site is written to `site/`. Links to repository files outside `docs/` open on GitHub.

## Enable GitHub Pages

A repository administrator must open **Settings > Pages** and select **GitHub Actions** as the build and deployment source. The published site is at <https://fardjad.github.io/dotfiles/>.

## Deploy changes

The workflow runs a strict build on pushes and pull requests. Only a successful push build on `master` deploys. A manual run from the Actions tab also deploys if you select `master`; other branches only build.

Deployments use the `github-pages` environment. Satisfy any required environment approvals before deployment can proceed.
