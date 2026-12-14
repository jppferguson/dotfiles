---
name: dot-doctor
description: Run `dot doctor`, Jamie's read-only health check of the dotfiles repo (~/.dotfiles), explain each failure in plain terms and offer to file one doto task per failure in the .dotfiles project. Files nothing without a go-ahead. Use when the user says "/dot-doctor", "run the doctor", "check my dotfiles health", "is my dotfiles setup healthy", or after a machine update or an installer touched the rc files.
---

# dot-doctor

`dot doctor` runs ten checks together and prints one `ok`, `warn` or `fail` line per check, then a summary. It exits 1 on any `fail`. It never changes anything, and neither does this skill until the user says so.

## Step 1: Run it

```bash
dot doctor
```

If `dot` is not on PATH, run `~/.dotfiles/src/bin/dot doctor`. Run it from the primary checkout, not a worktree: from a worktree every link correctly points at the primary checkout and shows as a mismatch. Show the user the output as it came.

## Step 2: Explain each `fail` and `warn`

For every non-ok line, say in plain terms what it means and the likely fix. Indented lines under a check are the evidence; quote the relevant ones.

| Check | A `fail` or `warn` means | Usual fix |
| --- | --- | --- |
| `symlinks` | A `*.symlink` has no live link at its `$HOME` path, a link dangles, or a real file sits where a link belongs (topgrade, herdr and similar tools replace links when they rewrite their config) | `dot symlink`; for a real file, diff it against the repo copy first, keep any wanted edits in the repo, then let `dot symlink` back it up and relink |
| `claude-status` | `dot claude status` reported drift: a stale settings merge, an unloaded LaunchAgent or an unlinked skill, hook or agent | `dot claude sync` |
| `installer-cruft` | An rc file holds an installer block (`Added by`, `# kimi-code`, `Docker Desktop`) or an absolute `/Users/` path | the `fold-installer-cruft` skill |
| `duplicate-targets` | Two topics map to one `$HOME` path, so the second link clobbers the first | rename or merge one of the topic files |
| `brew-bundle` | The Brewfile lists something not installed | `brew bundle install --file ~/.dotfiles/src/topics/homebrew/Brewfile.symlink`, or drop the entry |
| `shellcheck-bats` | `shellcheck -S warning` found warnings in the repo scripts | fix them; the line shows file and rule |
| `git-status` | Uncommitted changes in the repo, often an rc file edited in place | commit or discard deliberately |
| `workflows` | A scheduled GitHub workflow last concluded badly, or `gh` could not read the runs | open the run with `gh run list --workflow <file>` |
| `completions` | An interactive zsh has no completion registered for `git` or `brew` (compinit not run, or a completion file missing) | check `completion.zsh` loading order |
| `prune` | `dot symlink --prune` would remove dangling links | `dot symlink --prune --yes` once the list looks right |

A `warn` for a missing tool (`brew`, `gh`, `shellcheck`, `zsh`) means that check did not run, not that something is wrong. Say so.

## Step 3: Offer to file tasks

After the explanation, offer to file one doto task per `fail` (and per `warn` the user cares about). List the proposed titles and wait. Do not call any doto tool before the user agrees; a partial yes ("just the first two") means exactly those.

When they agree, for each task:

1. Search first with `mcp__doto__search_tasks` for an open task on the same check, so a repeat run does not file duplicates; link to the existing one instead.
2. `mcp__doto__create_task` with project `.dotfiles`, actor `agent:claude-code`, a specific title (`dot doctor: <check> <what is wrong>`), the evidence lines in the description and one acceptance criterion that names the check going back to `ok`.

Report the created task ids. Never fix the failures in this skill; filing is the end of it unless the user asks for the fix.
