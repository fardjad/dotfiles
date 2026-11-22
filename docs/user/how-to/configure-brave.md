# Configure Brave policies

On macOS, this optional script uses sudo to disable several Brave features, browser autofill, and the password manager. It restarts `cfprefsd`. Review the [script](https://github.com/fardjad/dotfiles/blob/master/macos-personal.optional/brave-browser/set-group-policy.sh) for the exact policies before running it:

```bash
~/.dotfiles/macos-personal.optional/brave-browser/set-group-policy.sh
```

Restart Brave afterward.
