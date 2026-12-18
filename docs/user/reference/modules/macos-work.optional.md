# macos-work.optional

This optional module contains software the author uses on a work Mac. It is excluded from bulk setup and skips other systems. Install it with:

```sh
bash ~/.dotfiles/macos-work.optional/install.sh
```

The module includes:

- [Antigravity](https://antigravity.google/), an AI development environment.
- [AWS CLI](https://aws.amazon.com/cli/), the command-line interface for Amazon Web Services.
- [Azure CLI](https://learn.microsoft.com/cli/azure/), the command-line interface for Microsoft Azure.
- [Claude](https://claude.ai/) and [Claude Code](https://docs.anthropic.com/en/docs/claude-code), Anthropic's AI assistant and coding agent.
- [Databricks CLI](https://docs.databricks.com/dev-tools/cli/), the command-line interface for Databricks.
- [Datadog pup](https://github.com/datadog-labs/homebrew-pack), a command-line tool for Datadog.
- [GitHub Copilot](https://github.com/features/copilot), GitHub's AI coding assistant desktop app.
- [Google Gemini](https://gemini.google.com/), Google's AI assistant app.
- [kubelogin](https://github.com/int128/kubelogin), a Kubernetes authentication plugin using OpenID Connect.
- [LM Studio](https://lmstudio.ai/), an app for running language models locally.
- [Microsoft Edge](https://www.microsoft.com/edge), a web browser.
- [Slack](https://slack.com/), a team messaging app.

The installer also:

- Applies encrypted work secrets (such as `~/.aws/config` and work MCP servers for [mcpproxy](mcpproxy.md)) when `~/.config/age/keys.txt` is present. See [Manage encrypted work secrets](../../how-to/manage-work-secrets.md).
- Updates installed AWS Agent Toolkit skills in the universal `~/.agents/skills/` directory when `aws` is available.
