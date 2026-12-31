# Machine checklist

One-off manual steps for physical machines. These are not code changes, so they
live here rather than in the doto backlog.

## New Mac

The manual part of setting up a machine with nothing on it, in the order that
works: `src/script/setup` stops after bootstrap, so the Brewfile apps, the
logins and the per-topic installers all come after it. The steps were inferred
from a working machine rather than from a real rebuild, so correct this list
the next time one is done.

1. Run the one-command install from the README and answer its prompts. It
   installs the Xcode Command Line Tools (click through the dialog) and
   Homebrew, clones the repo to `~/.dotfiles`, then runs `src/script/bootstrap`,
   which creates an empty `~/.localrc`, asks for your git name and email (saved
   in `~/.gitconfig.local`) and symlinks the `*.symlink` files into `$HOME`.
   If a client needs a different commit identity, add an `includeIf` for their
   directory to `~/.gitconfig.local`, after the default `[user]` block (see
   "Per-client git identities" in the README).
2. Open a new terminal window so zsh loads the new `~/.zshrc` and `src/bin`
   (including `dot`) is on `PATH`. Until then, run `~/.dotfiles/src/bin/dot`.
   Check with `dot help`.
3. Sign in to the App Store (App Store app, Sign In), because the `mas`
   entries in the Brewfile cannot install otherwise. This must come before step 5.
4. Optional per-machine files, before the installers read them:
   `~/.ssh/config.local` for private hosts, `src/topics/homebrew/Brewfile.local`
   for apps that belong on this machine only, `src/topics/macos/defaults-local/*.yaml`
   for defaults that differ here (all gitignored), and any exports for
   `~/.localrc`. On the Mac mini only, `~/.config/mise/config.local.toml` (mise reads
   it beside the shared config) pins pm2 for the Personal OS fleet:
   `[tools]` then `"npm:pm2" = "7.0.4"`. Keep it at the version of the running pm2 God
   daemon and the repo's pm2 devDependency, and bump all three together, or
   `pm2 jlist` prints a version banner that breaks every JSON consumer. Create it
   before pulling or merging this change on the mini (the live mise config is a symlink
   into the checkout, so the pin leaves the shared file the moment main moves) and
   before `dot install mise`; no other machine needs pm2.
5. `dot install homebrew`: applies the Brewfile (and `Brewfile.local`), which
   installs the tools every later step uses (`gh`, `mise`, `atuin`,
   `macos-defaults`, 1Password, Alfred, OrbStack and the rest). It is slow.
6. Sign in to 1Password and, in Settings > Developer, turn on its SSH agent.
   The SSH key lives in 1Password's Private vault, so this Mac needs only the
   public key: save it as `~/.ssh/id_ed25519.pub` (1Password shows it on the
   key's item) and keep no private key file. The shared ssh config uses the
   agent whenever its socket exists.
7. `gh auth login` (choose HTTPS, so `gh` becomes the git credential helper).
   This must come before `private-backup`.
8. The remaining installers, once each (or `src/script/install` to be offered
   every one): `dot install ssh`, `dot install mise`, `dot install prezto`,
   `dot install fzf`, `dot install fonts`, `dot install duti`,
   `dot install hammerspoon2`, `dot install vs-code`, `dot install herdr`,
   `dot install atuin`, `dot install claude`, `dot install rela` (only where Hermes
   runs), `dot install temp-sweeper`, `dot install private-backup` and
   `dot install macos` (applies the macOS defaults; needs `macos-defaults` from step 5).
9. atuin: `atuin login -u <user>` and paste the key from 1Password, then
   `HISTFILE=~/.zsh_history atuin import zsh`, `atuin history prune` and
   `atuin sync`. The commands are in
   `src/topics/atuin/completion.zsh`. Only the very first machine runs
   `atuin register` instead.
10. Optional, once only: `bash src/topics/macos/first-run.sh`. It has side
    effects, so read this first: it deletes the Launchpad databases (the layout
    resets), turns off automatic Time Machine backups, rebuilds the Launch
    Services "Open With" database, rebuilds the Spotlight index (and excludes
    `/Volumes` from it), sets the time zone, unhides `~/Library` and `/Volumes`,
    shows the hostname at the login window (`sudo defaults write /Library/Preferences/com.apple.loginwindow AdminHostInfo HostName`), and needs `sudo`. It is not run by any installer or by `dot macos`.
11. Alfred: enter the licence, then point Preferences > Advanced > Syncing at
    the preferences sync folder so workflows and settings load.
12. Restart the Mac, so the defaults, the LaunchAgents and the login items
    all start from a clean boot. Then run `dot validate` and `dot claude status`
    to confirm the checks and the links are healthy.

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
  then local) rather than replaced. A hook that repeats a public one in the same
  event and matcher, differing only in how `$HOME` is spelt, is dropped by the
  merge; delete from the overlay any other duplicate (a different timeout or
  matcher keeps both). Keep machine-only entries such as herdr and Orca. Then
  `dot claude sync`; the
  previous live file is backed up under `~/.claude/backups/`. Check:
  `jq '[.hooks.PreToolUse[].hooks[].command | select(test("rela-guard"))] | length' ~/.claude/settings.json`
  prints 1 and `dot claude status` is all ok.
- fzf and zoxide (each machine that already runs these dotfiles, once): run
  `brew install fzf fd zoxide` before this change reaches it, so `z` never goes
  missing. In a new shell, `zoxide import zsh-z` copies the old folder history
  from `~/.z` (add `--merge` if zoxide already has entries). Keep `~/.z` and
  `~/.zprezto-contrib/zsh-z`: going back is reverting the commit and
  `exec zsh`.
- Zsh completions (each machine, once, after this change reaches it): delete
  the cached completion dump so compinit rebuilds it with Homebrew's
  completions: `rm -f ~/.zcompdump* "${XDG_CACHE_HOME:-$HOME/.cache}"/prezto/zcompdump*`.
  MacBook Pro only: remove the dangling `_docker` and `_docker-compose` links
  in `/opt/homebrew/share/zsh/site-functions` (they point into the removed
  Docker Desktop cask and make compinit print errors): `brew cleanup
  --prune-prefix`, or `rm` the two links. Check: `zsh -ic 'print
  $_comps[brew] $_comps[mise] $_comps[docker]'` prints three names.
- Brewfile drift (each machine, now and after a long stretch of ad hoc installs; Mac mini
  next): compare what is installed with what is declared, read-only:
  `brew bundle check --file=src/topics/homebrew/Brewfile.symlink`, then `brew leaves`
  and `brew list --cask` against `Brewfile.symlink` plus that machine's
  `src/topics/homebrew/Brewfile.local`. Sort each undeclared item into the shared
  Brewfile, `Brewfile.local`, unmanaged (a dependency or a one-off) or an uninstall
  candidate, and run `src/script/brewfile-check <file>` on each Brewfile edited.
  Never uninstall as part of the comparison; list candidates and run them by hand.
- Touch ID for sudo (each Mac with a Touch ID sensor, once; `first-run.sh` runs it on a new
  machine): `bash src/topics/macos/set-sudo-touchid.sh`. It creates
  `/etc/pam.d/sudo_local` (root:wheel, mode 0444) from the template macOS ships, with the
  `auth sufficient pam_tid.so` line enabled, using one sudo prompt, and never edits
  `/etc/pam.d/sudo`. It does nothing if the file already enables it, and if a
  `sudo_local` exists in any other form it changes nothing, prints the line to add by
  hand and exits non-zero. Check: `sudo -k; sudo true` asks for a fingerprint and
  cancelling falls back to the password. Rollback: `sudo rm /etc/pam.d/sudo_local`; the
  password always works. Caveats: inside herdr or any terminal multiplexer pane the
  Touch ID prompt may not appear (it needs `pam_reattach`, which is not installed here),
  and sudo then asks for the password; on a Mac without a Touch ID sensor the line is
  harmless.
- Hammerspoon 2 (MacBook Pro only; the Mac mini does not run Hammerspoon): after
  `dot install hammerspoon2` and `dot symlink`, copy `config.example.js` to
  `config.js` in `~/.config/Hammerspoon2` and edit it. Quit Hammerspoon 1 and
  turn off its launch at login, then open Hammerspoon 2 and turn that on. In
  System Settings > Privacy & Security, allow it under Accessibility and to send
  keystrokes (a separate permission, listed there or under System & App
  Protection Override), then quit and reopen it. Accept the prompts for
  Notifications, Location (macOS hides the Wi-Fi name without it), Automation
  (Ghostty and Spotify) and the default browser. For Speak Text, create a
  Personal Voice in System Settings > Accessibility > Personal Voice and let
  applications use it, then accept the prompt on first use. Rollback: quit it, open
  Hammerspoon 1 and accept the default browser prompt again.
- If the LocalStack token in `~/.localrc` was ever live, rotate it and delete
  the commented-out line (it was never committed, this is just hygiene).
