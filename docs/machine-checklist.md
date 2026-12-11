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

- Claude settings hooks (each machine with a `src/topics/claude/settings.local.json`,
  MacBook Pro and Mac mini): hook arrays are now concatenated (public entries,
  then local) rather than replaced. In the overlay, delete any hook entry that
  duplicates a public one (`rela-guard.sh`, `session-start-title.sh`,
  `user-prompt-title.sh`; quoting differs, so each would run twice). Keep
  machine-only entries such as herdr and Orca. Then `dot claude sync`; the
  previous live file is backed up under `~/.claude/backups/`. Check:
  `jq '[.hooks.PreToolUse[].hooks[].command | select(test("rela-guard"))] | length' ~/.claude/settings.json`
  prints 1 and `dot claude status` is all ok.
- Zsh completions (each machine, once, after this change reaches it): delete
  the cached completion dump so compinit rebuilds it with Homebrew's
  completions: `rm -f ~/.zcompdump* "${XDG_CACHE_HOME:-$HOME/.cache}"/prezto/zcompdump*`.
  MacBook Pro only: remove the dangling `_docker` and `_docker-compose` links
  in `/opt/homebrew/share/zsh/site-functions` (they point into the removed
  Docker Desktop cask and make compinit print errors): `brew cleanup
  --prune-prefix`, or `rm` the two links. Check: `zsh -ic 'print
  $_comps[brew] $_comps[mise] $_comps[docker]'` prints three names.
- If the LocalStack token in `~/.localrc` was ever live, rotate it and delete
  the commented-out line (it was never committed, this is just hygiene).
