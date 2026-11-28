# Configure Brave policies

On macOS, apply managed Brave policies to disable the features below without configuring each one in the browser. The optional [script](https://github.com/fardjad/dotfiles/blob/master/macos-personal.optional/brave-browser/set-group-policy.sh) updates `/Library/Managed Preferences/com.brave.Browser.plist` and restarts `cfprefsd`.

The policies disable:

- Brave Wallet, Rewards, VPN, News, Talk, and AI Chat.
- Brave's privacy-preserving product analytics (P3A), statistics ping, and Web Discovery.
- The password manager, credit card and address autofill, and payment method queries.

The script overwrites these keys in the system-wide managed preferences file and restarts `cfprefsd`. Back up existing values first if you may want to restore them. It requires the macOS `PlistBuddy` utility; on other systems it exits without changes. If a command fails, earlier policy changes may already have been applied.

Apply the policies:

```bash
~/.dotfiles/macos-personal.optional/brave-browser/set-group-policy.sh
```

Restart Brave afterward.
