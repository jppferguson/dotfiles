#!/usr/bin/env bash
#
# Deep-merges settings.json (public, git-tracked) with settings.local.json
# (gitignored, per-machine overlay - PATH, worktree dirs, autoMode infra
# notes) into ~/.claude/settings.json. Local wins on any key collision,
# except under `hooks`: for each event the merged array is the public array
# followed by the local array, so a machine adds hooks but can never drop a
# public one (the Rela guard among them). A hook repeated in the same event and
# matcher, differing only in how HOME is spelt, is kept once.
#
# `merge-settings.sh --print` writes the merged JSON to stdout and touches
# nothing; update.sh (status) and install.sh (backup check) use it so the
# merge has one definition.
#
# Before replacing a live file that something else edited since the last merge
# (a tool adding hooks, /config), it copies the live file to
# ~/.claude/backups/<timestamp>/settings.json.XXXXXX and prints the path, so
# those edits are recoverable. "Edited since the last merge" is judged against
# ~/.claude/.settings.last-merge.json, a copy of what each merge wrote; comparing
# with the new merge alone would back up on every legitimate source edit. With no
# last-merge copy (first run after this existed) a live file that differs from the
# new merge is backed up. A failed backup leaves the live file untouched and
# exits non-zero.
#
# Called from two places: install.sh at install time, and the
# com.jppferguson.claude-settings-sync LaunchAgent via agent-sync.sh (WatchPaths on both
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
LAST_MERGE="$CLAUDE_DIR/.settings.last-merge.json"
BACKUP_DIR="$CLAUDE_DIR/backups/$(date +%Y-%m-%d-%H%M%S)"

# Hooks in one event and matcher that differ only in how HOME is spelt would each
# run, so the first (the public one) is kept. spelt_out rewrites a command for
# that comparison only. It follows the shell's quoting (a ~ touching a quote stays
# a ~), and leaves anything with a substitution, escape, comment or heredoc exactly
# as written. A hook with args runs without a shell, so it is never rewritten.
read -r -d '' DEDUPE_HOOKS <<'JQ' || true
def home_variable: "\\$(\\{HOME\\}|HOME(?![A-Za-z0-9_]))";
def plain_path: test("^/[A-Za-z0-9_./-]*$");
def requoted: if plain_path then . else "'" + . + "'" end;
def spelt_out:
    if test("[\\\\#`]|\\$[(']|<<") then .
    else
        [scan("'[^']*'|\"[^\"]*\"|[^'\"]+|['\"]")] as $chunks
        | $chunks
        | to_entries
        | map(.key as $position | .value
            | if length > 1 and startswith("\"") then
                (.[1:-1] | gsub(home_variable; $ENV.HOME))
                | if test("[$']") then "\"" + . + "\"" else requoted end
              elif length > 1 and startswith("'") then .[1:-1] | requoted
              elif $ENV.HOME | plain_path then
                gsub(home_variable; $ENV.HOME)
                | gsub((if $position == 0 then "(?<![^ \t])" else "(?<=[ \t])" end)
                    + "~(?=/|[ \t]" + (if $position == ($chunks | length) - 1 then "|$" else "" end) + ")"; $ENV.HOME)
              else . end)
        | join("")
    end;
def without_repeats:
    reduce .[] as $entry ({seen: [], entries: []};
        ($entry | del(.hooks)) as $group
        | reduce ($entry.hooks // [])[] as $hook (.kept = [];
            [$group, ($hook | if (.command | type) == "string" and (has("args") | not) then .command |= spelt_out else . end)] as $identity
            | if any(.seen[]; . == $identity) then . else .seen += [$identity] | .kept += [$hook] end)
        | if (.kept | length) == 0 and ($entry.hooks // [] | length) > 0 then .
          else .kept as $kept | .entries += [$entry | if has("hooks") then .hooks = $kept else . end] end)
    | .entries;
JQ

print_merge() {
    if [ -f "$OVERLAY" ]; then
        jq -s "$DEDUPE_HOOKS"'
            .[0] as $public | .[1] as $local
            | ($public * $local)
            | if ($public.hooks // {} | length) + ($local.hooks // {} | length) > 0 then
                .hooks = (
                    (($public.hooks // {} | keys) + ($local.hooks // {} | keys) | unique)
                    | map({key: ., value: (($public.hooks[.] // []) + ($local.hooks[.] // []) | without_repeats)})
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
trap 'rm -f "$tmp" "$LAST_MERGE.tmp"' EXIT

print_merge > "$tmp"

# A symlink is repo content (or someone else's file); replacing it loses nothing here.
if [ -f "$DST" ] && [ ! -L "$DST" ]; then
    live_sorted="$(jq -S . "$DST" 2>/dev/null || true)"
    if [ -f "$LAST_MERGE" ]; then
        reference_sorted="$(jq -S . "$LAST_MERGE" 2>/dev/null || true)"
    else
        reference_sorted="$(jq -S . "$tmp")"
    fi
    if [ "$live_sorted" != "$reference_sorted" ]; then
        # mktemp keeps two syncs in the same second from overwriting each other.
        if ! mkdir -p "$BACKUP_DIR" || ! backup="$(mktemp "$BACKUP_DIR/settings.json.XXXXXX")" || ! cp "$DST" "$backup"; then
            echo "merge-settings: Could not back up $DST to $BACKUP_DIR, leaving it untouched" >&2
            exit 1
        fi
        echo "merge-settings: live $DST differs from the last merge; backed up to $backup"
        echo "merge-settings: it holds changes not in settings.json or settings.local.json - split them back by hand if you want to keep them"
    fi
fi

cp "$tmp" "$LAST_MERGE.tmp"
mv "$tmp" "$DST"
mv "$LAST_MERGE.tmp" "$LAST_MERGE"
trap - EXIT
