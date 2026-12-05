---
name: fold-installer-cruft
description: Find blocks that CLI installers appended to the shell rc files in Jamie's dotfiles repo (~/.dotfiles) and move each into the right topic (system/path.zsh, <tool>/completion.zsh or a new topic), dropping exact duplicates, then verify the login shell PATH. Proposes first and changes nothing until confirmed; never commits. Use when the user says "/fold-installer-cruft", "fold the installer cruft", "an installer added lines to my zshrc", "clean up my rc files", or after installing a CLI that edits ~/.zshrc, ~/.zprofile, ~/.zshenv, ~/.bash_profile or ~/.bashrc.
---

# fold-installer-cruft

CLI installers (Antigravity, kimi-code, Docker Desktop, conda) append blocks to the shell rc files. In this repo those files are symlinks into `src/topics/`, so the blocks land in tracked files, outside the topic layout, and often more than once. This skill finds them, proposes where each belongs, moves them once the user agrees and checks the login shell still works.

Two helpers live next to this file:

- `scan.sh` finds the blocks. Read-only.
- `check-path.sh` records the login shell PATH and the rc links before the change and compares them after.

Both are covered by `test/fold-installer-cruft.bats`.

## Step 1: Snapshot and scan

Run both from the repo root, with a fresh scratch directory for the snapshot:

```bash
SKILL=~/.agentrc/skills/fold-installer-cruft
STATE="$(mktemp -d)"
"$SKILL/check-path.sh" snapshot "$STATE"
"$SKILL/scan.sh"
```

If the snapshot fails, the login shell already prints errors: report them and stop, since the after-check would not mean anything.

`scan.sh` reads `~/.zshrc`, `~/.zprofile`, `~/.zshenv`, `~/.bash_profile` and `~/.bashrc`, and prints tab-separated records:

| Record | Fields |
| --- | --- |
| `block` | number, rc path, repo file it resolves to, line range, signature |
| `line` | block number, line number, status, text |
| `unknown` | rc path, line number, reason, text |

Signatures and where a block ends:

| Signature | Header | Ends at |
| --- | --- | --- |
| `added-by` | `# Added by ...` | the first blank line |
| `initialize` | `# >>> ... initialize >>>` | its `# <<< ... initialize <<<` line, blank lines included |
| `kimi-code` | `# kimi-code` | the first blank line |
| `following-lines` | `# The following lines have been added by ...` | the first blank line |

Line statuses: `marker` (the header or closing line), `comment`, `new`, or `dup:<where>` when the same line (ignoring surrounding whitespace) is already in a topic `*.zsh`/`*.sh` file, elsewhere in an rc file, or in an earlier block.

`unknown` records are an `initialize` header with no closing marker, or a line outside any block with a hardcoded `/Users/<name>/` path. No output at all means the rc files are clean: say so and stop.

## Step 2: Propose a destination for each block

Decide per line, using the rules in this order:

1. `marker` and installer `comment` lines go with the block. The destination gets a short comment naming the tool instead (see `kimi-code/path.zsh`).
2. `dup:` lines are dropped, not moved. Name the copy that stays.
3. **PATH entries** (`export PATH=...`, `path+=`, `path=(...)`): if the tool already has a topic with a `path.zsh`, add it there. Otherwise add it to `src/topics/system/path.zsh`, gated on the directory existing, with `$HOME` in place of any literal home path, and keep the installer's prepend or append order:

   ```bash
   [[ -d "$HOME/.antigravity/antigravity/bin" ]] && export PATH="$HOME/.antigravity/antigravity/bin:$PATH"
   ```

4. **fpath additions** go to `src/topics/<tool>/completion.zsh` (create the topic directory if needed; a completion-only topic is valid). Do not carry over any `compinit` call: zshrc already runs it. Because `completion.zsh` loads after compinit (prezto's `init.zsh` runs it in the `*.zsh` phase), an fpath entry on its own registers nothing. Register each completion function the directory provides as well, taking the command names from each file's `#compdef` line:

   ```bash
   if [[ -d "$HOME/.docker/completions" ]]; then
     fpath=("$HOME/.docker/completions" $fpath)
     autoload -Uz _docker && compdef _docker docker
   fi
   ```

5. **Anything else** (initialisation hooks, `eval`, environment exports) goes to an existing topic for that tool as `<tool>/<tool>.zsh`, or to a new topic through the `add-topic` skill where nothing existing fits.

Blocks found in `~/.bash_profile` or `~/.bashrc`: the topic `*.zsh` files are zsh only, so moving a line there means bash stops getting it. zsh is the login shell, so moving is the default, but say so in the proposal.

Report and leave untouched: every `unknown` record, and any block you cannot place with confidence (an unfamiliar tool, a line whose effect you cannot tell, a mix that would have to be split across topics by guesswork). Never delete them and never guess.

Show the proposal as one table per block (line, status, action, destination file), followed by the unknown and left-alone items, and ask for confirmation. Change nothing until the user agrees; apply only what they confirmed.

## Step 3: Apply

- Edit the repo files the rc paths resolve to (the `block` record's second path), never the `~/.<rc>` path. `sed -i` or a redirect through the symlink would replace the link with a regular file.
- Remove each moved or dropped block from its rc source, including the blank line the installer added before it, and nothing else.
- Add the moved lines to their destination files. Run `zsh -n` on every `.zsh` file you touched.
- If a new topic was created, follow the `add-topic` skill's own steps for it, including the README bullet.

## Step 4: Verify

```bash
"$SKILL/check-path.sh" compare "$STATE"
"$SKILL/scan.sh"
```

`compare` runs `zsh -lic 'echo $PATH'` in a clean environment and fails if the shell errors or writes to stderr, if any entry from the snapshot is gone, if a duplicate entry was introduced, or if an rc file no longer points where it did. It ends with `ls -l` of the five rc files; show that to the user as the symlink check. Duplicates that were already in the snapshot (mise's hook re-adds a few) are listed as notes, not failures.

A lost entry tagged `(directory does not exist)` is usually the `-d` gate doing its job for a directory the tool no longer has; explain that to the user and let them decide rather than removing the gate. On any other failure, show the output, fix it or undo the change with `git checkout -- <file>` on the files this run touched, and run `compare` again. A clean second `scan.sh` should list only what was deliberately left alone.

## Step 5: Hand back

Summarise what moved where, what was dropped as a duplicate and what was left alone and why, then show `git status` and `git diff --stat`. Leave the commit to the user.

## Rules

- Never commit, stage or push. The user commits.
- Nothing moves before the user confirms the proposal.
- Unknown or ambiguous blocks are reported, never guessed at or deleted.
- The rc files stay symlinks: edit the repo sources, and treat a changed link in `compare` as a failure to fix before finishing.
- Keep each move to the lines in the block. No tidying of the surrounding rc file.
