# Jamie ❤ ~/

My macOS dotfiles. Everything lives in topic directories under `src/topics/` (shell config, symlinked dotfiles, installers and macOS defaults), set up by `src/script/bootstrap` and managed day to day with the `dot` command in `src/bin/`. The same repo carries the config for the AI coding agents I use (Claude Code, Codex and others), described under AI Agent Configuration below.

## Installation

### One command (fresh Mac)

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/jppferguson/dotfiles/main/src/script/setup)"
```

`src/script/setup` installs the [Xcode Command Line Tools](https://developer.apple.com/downloads) (click through the dialog that opens) and Homebrew if they are missing, clones the repo to `~/.dotfiles` (or pulls if it is already there), then runs `src/script/bootstrap`. It is safe to re-run. Use `bash -c "$(curl …)"` rather than `curl … | bash`, so the bootstrap prompts can still read from the terminal. macOS only for now. It stops after bootstrap, so carry on with [the New Mac runbook](docs/machine-checklist.md#new-mac).

### Manual install with Git and the bootstrap script

You can clone the repository wherever you want. (I like to keep it in `~/.dotfiles`).

This needs the Xcode Command Line Tools for `git`; run `xcode-select --install` first on a fresh Mac.

Fair warning: The bootstrap script *attempts* to backup existing dotfiles in your HOME directory, but to be safe you should probably make your own copy...

```sh
git clone https://github.com/jppferguson/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
src/script/bootstrap
```

This will symlink the appropriate files in `.dotfiles` to your home directory. The next step is `src/script/install`, which goes through every topic installer interactively (`-d` is a dry run that changes nothing); `dot install <topic>` runs a single one.
Everything is configured and tweaked within `~/.dotfiles`.

Bootstrap stops once the links are in place: it does not install the Brewfile apps or reload your shell. [The New Mac runbook](docs/machine-checklist.md#new-mac) lists everything that follows, in the order that works on a machine with nothing set up.

`dot` is the main command for managing your dotfiles environment.
You can find this script in `src/bin/`. Run `dot help` to see all available commands.

### dot command reference

- **`dot cd`** - Navigate into the dotfiles directory
- **`dot clean`** - Clean up caches (brew)
- **`dot claude {cmd}`** - Manage Claude Code configuration (install|status|diff|sync|backup)
- **`dot dock`** - Apply macOS Dock settings
- **`dot duti`** - Set default apps for file types (UTI)
- **`dot edit`** - Open dotfiles in your IDE and Git GUI
- **`dot help`** - Show all available commands
- **`dot install {pkg}`** - Install a specific package/topic
- **`dot macos`** - Apply macOS system defaults
- **`dot reload`** - Reload shell configuration
- **`dot doctor`** - Read-only health check: link health, `dot claude status`, installer cruft in the rc files, duplicate `$HOME` targets, `brew bundle check`, shellcheck, uncommitted changes, the last run of each scheduled workflow, a completion smoke test and `dot symlink --prune` in dry-run. Prints one `ok`/`warn`/`fail` line per check and exits 1 on any `fail`; a missing tool is a `warn`. The `/dot-doctor` skill runs it, explains each failure and offers to file doto tasks
- **`dot symlink`** - Re-run bootstrap to create/update symlinks
- **`dot symlink --prune [--yes]`** - List (or, with `--yes`, remove) dangling `$HOME` symlinks left by deleted topics
- **`dot test`** - Run tests. On macOS bats itself runs under Homebrew's unlinked bash 5 (`brew install bash && brew unlink bash`), so a false mid-test `[[ ]]` fails here as it does on CI's Ubuntu bash 5, while the scripts under test still get the system `/bin/bash` 3.2 from `PATH`
- **`dot test --linux [file]`** - Run tests in an Ubuntu container set up like CI (needs Docker), to catch GNU/Linux differences before pushing. CI (`.github/workflows/tests.yml`) runs lint and tests on both Ubuntu and macOS, the macOS leg with the system `/bin/bash` 3.2 first on `PATH`, on every push, weekly (Mondays) and on demand
- **`dot unlink [--restore]`** - Remove the `$HOME` symlinks into the dotfiles; `--restore` copies back the newest `~/.dotfiles_backup` file for each
- **`dot update`** - Update all packages via topgrade; git repos that only belong on one machine go under `[git] repos` in an untracked `~/.config/topgrade.d/local.toml`, which topgrade adds to the shared list. When `YOJI_CHECKIN_TOKEN` is exported (from `~/.localrc`), it then posts the host, finish time and topgrade's exit status to yoji's `/api/check-ins` (`YOJI_CHECKIN_HOST` and `YOJI_CHECKIN_URL` override the defaults); a failed or unreachable post never changes the exit status
- **`dot upgrade`** - Alias for `dot update`
- **`dot validate`** - Run every check: gitleaks over the full history, shellcheck, zsh syntax, markdownlint, actionlint over the GitHub workflows (`actions`), luacheck over the tracked Hammerspoon Lua (`lua`), syntax checks and tests for the Hammerspoon 2 JavaScript (`js`), a parse of every tracked YAML and TOML file (`config`) and tests. A check whose tool is not installed is skipped with a note on a local run and fails in CI; luacheck comes from the Brewfile locally. The global git hook that blocks staged secrets is described under [Git hooks and secret scanning](#git-hooks-and-secret-scanning)

## Git hooks and secret scanning

A global gitleaks pre-commit hook (`src/topics/git/hooks/`, enabled through `core.hooksPath` in the gitconfig) blocks staged secrets in every repo and hands off to each repo's own hooks.

- Repos that set their own `core.hooksPath` (husky) bypass it and need gitleaks added to their husky config.
- On a machine set up before the global hook existed, `dot symlink` adds `core.hooksPath` to the existing gitconfig and drops this repo's old `.githooks` setting; check with `git config --show-origin --get core.hooksPath`.
- To turn the scan off on one machine, run `git config --file ~/.gitconfig.local dotfiles.gitleaks false` (a repo can opt back in with `git config dotfiles.gitleaks true`); the repo's own hooks still run.
- Otherwise the hook refuses to commit when gitleaks is not installed.

## Additional Commands

### Per-client git identities

Commit identity lives in the per-machine `~/.gitconfig.local`, which the shared gitconfig includes last. To use a different identity for one client, add an `includeIf` to that file, **after** the default `[user]` block (git applies later values over earlier ones, so an include placed above it would be overridden), and keep client details out of this public repo:

```ini
# ~/.gitconfig.local, after the default [user] block
[includeIf "gitdir:~/Development/Clients/<client>/"]
    path = ~/.gitconfig.<client>
```

`~/.gitconfig.<client>` holds that client's own `[user]` name and email. The trailing slash on `gitdir:` matters: it makes the rule match every repository under that directory. Verify inside a client repo with `git config --show-origin --get user.email`, which should name `~/.gitconfig.<client>`; `test/git-client-identity.bats` guards the include order.

### Git Helpers

The repository includes several custom git commands in `src/bin/`:

- **`git-all`** - Stage all unstaged files
- **`git-amend`** - Amend commits easily
- **`git-copy-branch-name`** - Copy the current branch name to the clipboard
- **`git-nuke`** - Remove branches locally and remotely
- **`git-switcheroo`** - Switch a git remote between HTTPS and SSH
- **`git-undo`** - Undo the last commit
- **`git-unpushed`** - Show unpushed commits
- **`git-wtf`** - Show the current git status in detail
- **`wt`** (`src/topics/git/worktree.zsh`) - Create a git worktree and branch in a sibling `-worktrees` folder, then open it in `$EDITOR`
- **`wt-clean`** (`src/topics/git/worktree.zsh`) - Remove a worktree created by `wt` and delete its branch

### Other Utilities

Additional commands available in `src/bin/`:

- **`agrep`** - Search for strings across files in large websites
- **`e`** - Quick edit command
- **`gitgui`** - Open git GUI
- **`search`** - Search for files
- **`todo`** - Show TODO items in code

## Topical

Everything's built around topic areas. If you're adding a new area to your
forked dotfiles — say, "Java" — you can simply add a `java` directory under `src/topics/` and put
files in there. Anything with an extension of `.zsh` will get automatically
included into your shell. Anything with an extension of `.symlink` will get
symlinked without extension into `$HOME` when you run `src/script/bootstrap`.
Anything named `aliases.sh` is picked up by `loadAllAliases` (`src/functions/common`) in both zsh and bash.

The recognised file names are listed under Components below; the "Topic contract" section of [AGENT_CONTEXT.md](AGENT_CONTEXT.md) has the full table of when each runs and which topics ship which scripts.

### Topics

Every directory under `src/topics/` is a topic: run `ls src/topics` for the full list. The ones that need a word of explanation:

- **atuin** - Shell history search and sync; log in with the existing key on each machine (see the [New Mac runbook](docs/machine-checklist.md#new-mac))
- **docker** - Adds OrbStack CLI tools (docker, orb) to PATH and its completions to `fpath`
- **fzf** - fzf (Ctrl-T for files, Alt-C for folders), fd behind it, and zoxide as `z`; atuin keeps Ctrl-R
- **hammerspoon2** - Hammerspoon 2 config in JavaScript: shortcuts, window management and small automations. Settings for one machine go in a gitignored `config.js` (copy `config.example.js`). The `hammerspoon` topic is the version 1 config, kept as a fallback until version 2 has settled
- **homebrew** - Package management via Brewfile; put apps that only belong on one machine in a gitignored `src/topics/homebrew/Brewfile.local` (same syntax), which `dot install homebrew`, `src/script/update` and `dot update` (via a topgrade command) apply after the shared Brewfile
- **macos** - macOS system defaults (YAML-based configuration in `src/topics/macos/defaults/`, per-machine overrides in a gitignored `defaults-local/`) and an optional one-off `first-run.sh`
- **mise** - Version manager for Node.js, Ruby and other tools: global pins and npm CLIs in `.config/mise/config.toml.symlink`, and `dot install mise` to install mise and the pinned tools
- **private-backup** - LaunchAgent that backs up files with private values (the files listed in `paths.txt`, such as Claude Desktop's MCP config) to the private `dotfiles-private` repo under `machines/<LocalHostName>/`, so each machine keeps its own history
- **rela** - Rela local agent guard: a `codex` wrapper, a Claude Code hook and a Hermes plugin that refuse to run where a checkout's `.context/policy.yaml` denies the agent
- **ssh** - Shared SSH client config with an untracked `~/.ssh/config.local` for private hosts
- **temp-sweeper** - LaunchAgent that hourly removes the temp files that test runs leak (build dirs, caches, stale sockets)
- **agentrc.symlink** and **claude** - AI agent configuration, below

## AI Agent Configuration

Two topics manage AI coding agent configuration, wired into place with per-item symlinks so every tweak is tracked in git:

- **`src/topics/agentrc.symlink/`** (symlinked to `~/.agentrc`) - agent-agnostic config shared by Claude Code, Codex, Gemini and OpenCode: global instructions (`AGENTS.md`), skills and standards. See its [README](src/topics/agentrc.symlink/README.md).
- **`src/topics/claude/`** - Claude Code specifics: `settings.json`, a gitignored `settings.local.json` overlay, `statusline.sh`, hooks and subagents (`agents/`).

### How it's wired

`src/topics/claude/install.sh` symlinks individual items into `~/.claude` (never the whole directory, which holds runtime state):

- `~/.claude/statusline.sh`, `agents/` → `src/topics/claude/`
- `~/.claude/settings.json` is a generated merge of `settings.json` and the gitignored `settings.local.json` (see `merge-settings.sh`; local wins on collisions, except that each hook event's array is the public entries followed by the local ones, so a machine can add hooks but not drop a public one), kept current by a `claude-settings-sync` LaunchAgent whose plist is rendered from `com.jppferguson.claude-settings-sync.plist.template` into `~/Library/LaunchAgents/`. The same agent links new skills and hooks, and removes links to deleted ones, within seconds of a pull (`link-assets.sh`)
- `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/GEMINI.md`, `~/.config/opencode/AGENTS.md` → `src/topics/agentrc.symlink/AGENTS.md`
- `~/.claude/skills/<name>` → `src/topics/agentrc.symlink/skills/<name>` (individual links; the skills directory itself stays real because other tools install skills there too)

### Commands

- **`dot claude status`** - Check symlink, merged settings and LaunchAgent health
- **`dot claude sync`** - Re-merge settings, re-render and reload the LaunchAgent, and repair symlinks (pre-existing real files are backed up to `~/.claude/backups/`)
- **`dot claude backup`** - Create a manual backup of the linked config

### Workflow

Edit files in the repo (or in `~/.claude` - symlinks write through), then commit from the dotfiles repo. Changes apply to new agent sessions immediately. Edit `settings.json` or `settings.local.json` in the repo, not the generated `~/.claude/settings.json`: the LaunchAgent re-merges within seconds.

## Components

There's a few special files in the hierarchy.

- **src/bin/**: Anything in `src/bin/` will get added to your `$PATH` and be made
  available everywhere.
- **src/functions/**: Shell functions that get loaded into your environment.
- **src/script/**: Installation and maintenance scripts (bootstrap, install, test, etc.). `src/script/brewfile-check [Brewfile]` verifies every declared tap, formula and cask still exists and is not deprecated, disabled or renamed; a monthly workflow runs it.
- **src/topics/\*/\*.zsh**: Any files ending in `.zsh` get loaded into your
  environment.
- **src/topics/\*/path.zsh**: Any file named `path.zsh` is loaded first and is
  expected to setup `$PATH` or similar.
- **src/topics/\*/completion.zsh**: Any file named `completion.zsh` is loaded
  last and is expected to setup autocomplete.
- **src/topics/\*/\*.symlink**: Any files ending in `*.symlink` get symlinked into
  your `$HOME`. This is so you can keep all of those versioned in your dotfiles
  but still keep those autoloaded files in your home directory. These get
  symlinked in when you run `src/script/bootstrap`.
  A nested path such as `.config/ghostty/config.symlink` keeps its structure
  under `$HOME`, and a `*.symlink` directory is linked as a whole.
- **src/topics/\*/aliases.sh**: Any file named `aliases.sh` is sourced by
  `loadAllAliases` in both zsh and bash. It is the only per-topic file bash reads; bash also sources
  `~/.aliases` and `~/.functions` from the `bash` topic.
- **src/topics/\*/install.sh**: One-off setup for the topic, run by
  `dot install <topic>` and offered by `src/script/install`.
- **src/topics/\*/update.sh**: Maintenance for the topic, run by
  `src/script/update`. `dot update` itself only runs topgrade. A topic does not
  need both scripts.

## Thanks

Largely based off @holman's awesome repo, but also with some
help/ideas/blatent pilfering from these fantastic people:

- [@holman](https://github.com/holman/dotfiles)
- [@mathiasbyens](https://github.com/mathiasbynens/dotfiles)
- [@paulirish](https://github.com/paulirish/dotfiles)
