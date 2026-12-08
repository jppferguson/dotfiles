#!/usr/bin/env bash
#
# Copies each file listed in paths.txt into the private dotfiles repo under
# machines/<machine>/<path relative to $HOME>, commits whatever changed and
# pushes. Run by the com.jppferguson.private-backup LaunchAgent whenever a
# listed file changes and hourly, appending this output to
# ~/Library/Logs/private-backup.log.
#
# Every change is committed, an emptied or invalid file included, so a config
# an app wiped is recorded and the previous version stays in the history:
#
#   git -C ~/.dotfiles-private log -p -- "machines/<machine>/<path>"
#
# A listed file that is missing is skipped, leaving its last backup in place.
# A failed push is retried on the next run.
#
# PRIVATE_BACKUP_DIR, PRIVATE_BACKUP_PATHS and PRIVATE_BACKUP_MACHINE override
# the repo, the list and the machine name (used by the tests).
#
set -euo pipefail

TOPIC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="${PRIVATE_BACKUP_DIR:-$HOME/.dotfiles-private}"
paths_file="${PRIVATE_BACKUP_PATHS:-$TOPIC_DIR/paths.txt}"
machine="${PRIVATE_BACKUP_MACHINE:-$(scutil --get LocalHostName 2>/dev/null || hostname -s)}"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*"
}

# The global hooks (core.hooksPath) run gitleaks, which would refuse the very
# tokens this repo exists to hold, and signing could prompt from a background
# job
repo_git() {
  git -C "$repo" -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"
}

if [ ! -d "$repo/.git" ]; then
  log "no git repo at $repo: run dot install private-backup"
  exit 1
fi

changed=()
while IFS= read -r rel || [ -n "$rel" ]; do
  case "$rel" in "" | "#"*) continue ;; esac
  src="$HOME/$rel"
  dest="$repo/machines/$machine/$rel"
  [ -f "$src" ] || continue
  if ! cmp -s "$src" "$dest"; then
    mkdir -p "$(dirname "$dest")"
    cp "$src" "$dest"
    changed+=("$rel")
  fi
done < "$paths_file"

repo_git add -A -- "machines/$machine"
if ! repo_git diff --cached --quiet; then
  names=""
  # The +"..." guard: /bin/bash is 3.2, where an empty array trips set -u
  for rel in ${changed[@]+"${changed[@]}"}; do
    names="${names:+$names, }$(basename "$rel")"
  done
  repo_git commit -q -m "Back up ${names:-removed files} on $machine"
  log "committed ${names:-removed files}"
fi

repo_git remote get-url origin >/dev/null 2>&1 || exit 0
branch="$(repo_git symbolic-ref --short HEAD)"
# Nothing to push when the last known remote state already has HEAD; this
# keeps the hourly run off the network when nothing changed
if repo_git rev-parse -q --verify "origin/$branch" >/dev/null \
  && [ "$(repo_git rev-list --count "origin/$branch..HEAD")" -eq 0 ]; then
  exit 0
fi

# Other machines only write their own machines/<name>/ directory, so the
# rebase never conflicts
if repo_git fetch -q origin \
  && { ! repo_git rev-parse -q --verify "origin/$branch" >/dev/null || repo_git rebase -q "origin/$branch"; } \
  && repo_git push -q --no-verify origin "$branch"; then
  log "pushed to origin/$branch"
else
  repo_git rebase --abort >/dev/null 2>&1 || true
  log "push failed, will retry on the next run"
fi
