#!/usr/bin/env bash
#
# What the claude-settings-sync LaunchAgent runs when a settings file, or the
# repo's skills or hooks directory, changes. Not `dot claude sync`: that
# reloads the agent, which would kill this run part-way through.
#

DOTFILES_CLAUDE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Merge only when a settings source changed. Tools such as Orca add hooks to the
# live settings.json, and a merge drops them, so a new skill must not cause one
sources_unchanged() {
    local merged
    [ -f "$HOME/.claude/settings.json" ] || return 1
    merged="$(bash "$DOTFILES_CLAUDE/merge-settings.sh" --print 2>/dev/null)" || return 1
    [ "$merged" = "$(cat "$HOME/.claude/.settings.last-merge.json" 2>/dev/null)" ]
}

merge_status=0
if ! sources_unchanged; then
    bash "$DOTFILES_CLAUDE/merge-settings.sh"
    merge_status=$?
fi

# Let a pull finish: git replaces a changed hook by deleting and recreating it,
# and its link must not be pruned in between
sleep 2

bash "$DOTFILES_CLAUDE/link-assets.sh" || exit 1
exit "$merge_status"
