#!/usr/bin/env bash
#
# What the claude-settings-sync LaunchAgent runs when a settings file, or the
# repo's skills or hooks directory, changes. Not `dot claude sync`: that
# reloads the agent, which would kill this run part-way through.
#

DOTFILES_CLAUDE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bash "$DOTFILES_CLAUDE/merge-settings.sh"
merge_status=$?

# Let a pull finish: git replaces a changed hook by deleting and recreating it,
# and its link must not be pruned in between
sleep 2

bash "$DOTFILES_CLAUDE/link-assets.sh" || exit 1
exit "$merge_status"
