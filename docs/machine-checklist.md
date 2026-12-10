# Machine checklist

One-off manual steps for physical machines. These are not code changes, so they
live here rather than in the doto backlog.

## Apply on existing machines (one-off, manual)

- atuin shell history (each machine, after `dot install atuin` and
  `dot symlink`): register on the first machine and log in with its key on the
  others, then `atuin import auto`. The exact commands are in
  `src/topics/atuin/completion.zsh`.
- Private config backup (each Mac, with `gh` logged in): `dot install
  private-backup` clones `dotfiles-private` to `~/.dotfiles-private` and
  loads the LaunchAgent. If Claude Desktop's MCP servers fail with "No
  executable file at ~/.asdf/shims/...", change their `command` in
  `~/Library/Application Support/Claude/claude_desktop_config.json` to plain
  `npx` or `node`.

The defaults changes only affect future `dot macos` runs; already-applied
settings need reverting by hand:

- Re-enable download quarantine: `defaults delete com.apple.LaunchServices LSQuarantine`
- Laptops: turn off automatic login in System Settings > Users & Groups.
- Mac mini: keep auto-login by creating `src/topics/macos/defaults-local/login.yaml`
  (gitignored, applied automatically by `dot macos`):

  ```yaml
  ---
  description: Local overrides
  sudo: true
  data:
    com.apple.loginwindow:
      autoLoginUser: <your-username>
  ```

- If the LocalStack token in `~/.localrc` was ever live, rotate it and delete
  the commented-out line (it was never committed, this is just hygiene).
