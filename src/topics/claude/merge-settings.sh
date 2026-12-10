#!/usr/bin/env bash
#
# Deep-merges settings.json (public, git-tracked) with settings.local.json
# (gitignored, per-machine overlay - PATH, worktree dirs, autoMode infra
# notes) into ~/.claude/settings.json. Local wins on any key collision,
# except under `hooks`: for each event the merged array is the public array
# followed by the local array, so a machine adds hooks but can never drop a
# public one (the Rela guard among them).
#
# `merge-settings.sh --print` writes the merged JSON to stdout and touches
# nothing; update.sh (status) and install.sh (backup check) use it so the
# merge has one definition.
#
# Called from two places: install.sh at install time, and the
# com.jppferguson.claude-settings-sync LaunchAgent (WatchPaths on both
# source files) so editing either one takes effect within seconds with no
# manual re-run - the closest equivalent to the old plain symlink now that
# the content is split across a public and a local-only file.
#
set -euo pipefail

DOTFILES_CLAUDE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
PUBLIC="$DOTFILES_CLAUDE/settings.json"
OVERLAY="$DOTFILES_CLAUDE/settings.local.json"
DST="$CLAUDE_DIR/settings.json"

print_merge() {
    if [ -f "$OVERLAY" ]; then
        jq -s '
            .[0] as $public | .[1] as $local
            | ($public * $local)
            | if ($public.hooks // {} | length) + ($local.hooks // {} | length) > 0 then
                .hooks = (
                    (($public.hooks // {} | keys) + ($local.hooks // {} | keys) | unique)
                    | map({key: ., value: (($public.hooks[.] // []) + ($local.hooks[.] // []))})
                    | from_entries
                )
              else . end
        ' "$PUBLIC" "$OVERLAY"
    else
        cat "$PUBLIC"
    fi
}

if [ ! -e "$PUBLIC" ]; then
    echo "merge-settings: missing $PUBLIC" >&2
    exit 1
fi

if [ "${1:-}" = "--print" ]; then
    print_merge
    exit
fi

mkdir -p "$CLAUDE_DIR"

# Write via a temp file + atomic rename so nothing ever reads a
# half-written settings.json mid-merge.
tmp="$(mktemp "$CLAUDE_DIR/.settings.json.XXXXXX")"
trap 'rm -f "$tmp"' EXIT

print_merge > "$tmp"

mv "$tmp" "$DST"
trap - EXIT
