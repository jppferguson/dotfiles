#!/usr/bin/env bash
#
# Install Claude Code configuration via per-item symlinks into ~/.claude.
# Symlinking individual items (never the whole directory) keeps runtime
# state (projects/, history.jsonl, caches) out of the repo while making
# every config tweak instantly visible in git.
#
# Decision (17 Oct 2026): permissions.defaultMode and skipAutoPermissionPrompt live in the gitignored settings.local.json, not the public settings.json, so the repo does not advertise an auto-mode, prompt-free posture.
#

. $DOTFILES/src/functions/general

# Defines CLAUDE_DIR, DOTFILES_CLAUDE, AGENTRC, BACKUP_DIR, link_item and link_assets
. "$DOTFILES/src/topics/claude/link-assets.sh"

mkdir -p "$CLAUDE_DIR"

# settings.json is a merge, not a symlink: src/topics/claude/settings.local.json
# is a gitignored, per-machine overlay (PATH, worktree dirs, autoMode infra
# notes) that must never reach the public repo. If present, it's deep-merged
# over the public settings.json (local wins, except that each hook event's
# array is the public entries followed by the local ones) into a generated ~/.claude/settings.json
# by merge-settings.sh, kept live thereafter by the claude-settings-sync
# LaunchAgent installed below (WatchPaths on both source files - editing
# either one re-merges within seconds, no manual re-run needed). The one
# direction that stays manual: an edit made live (e.g. via `/config`) does
# NOT propagate back to the two source files - split it back by hand.
merge_claude_settings() {
    local dst="$CLAUDE_DIR/settings.json"

    if [ -e "$dst" ] && [ ! -L "$dst" ] && [ ! -f "$DOTFILES_CLAUDE/settings.json" ]; then
        mkdir -p "$BACKUP_DIR"
        mv "$dst" "$BACKUP_DIR/"
        info "Backed up $dst to $BACKUP_DIR/"
    elif [ -L "$dst" ]; then
        rm "$dst"
    fi

    # merge-settings.sh backs up a live file edited since the last merge, and
    # leaves it untouched with a non-zero exit when that backup fails.
    bash "$DOTFILES_CLAUDE/merge-settings.sh" || return 1
    print_success "Merged $dst from settings.json + settings.local.json"
}

# Installs (or reloads) the LaunchAgent that keeps ~/.claude/settings.json
# in sync whenever settings.json or settings.local.json changes, and links
# skills and hooks as they are added to or removed from the repo (agent-sync.sh).
install_claude_settings_sync() {
    local plist_dst="$HOME/Library/LaunchAgents/com.jppferguson.claude-settings-sync.plist"
    local plist_tmp="$plist_dst.tmp"

    mkdir -p "$HOME/Library/LaunchAgents"
    # Render to a temp file and mv over the destination so an older symlink
    # to the repo is replaced rather than written through
    if ! bash "$DOTFILES_CLAUDE/render-plist.sh" > "$plist_tmp" || [ ! -s "$plist_tmp" ]; then
        rm -f "$plist_tmp"
        print_error "Failed to render $plist_dst, leaving the existing plist in place" ""
        return 1
    fi
    mv -f "$plist_tmp" "$plist_dst"
    print_success "Rendered $plist_dst"

    launchctl bootout "gui/$(id -u)" "$plist_dst" >/dev/null 2>&1 || true
    if launchctl bootstrap "gui/$(id -u)" "$plist_dst" 2>/dev/null; then
        print_success "claude-settings-sync LaunchAgent loaded"
    else
        print_error "Failed to load claude-settings-sync LaunchAgent" ""
    fi
}

info "Installing Claude Code configuration (symlinks)..."

merge_claude_settings || exit 1
# Keep linking the rest, but remember a failed render so we exit non-zero
sync_status=0
install_claude_settings_sync || sync_status=1
link_item "$DOTFILES_CLAUDE/statusline.sh" "$CLAUDE_DIR/statusline.sh"
link_item "$DOTFILES_CLAUDE/agents"        "$CLAUDE_DIR/agents"

link_assets repair

link_item "$AGENTRC/AGENTS.md" "$CLAUDE_DIR/CLAUDE.md"

# Wire the same global instructions into other agents when they're installed
[ -d "$HOME/.codex" ]  && link_item "$AGENTRC/AGENTS.md" "$HOME/.codex/AGENTS.md"
[ -d "$HOME/.gemini" ] && link_item "$AGENTRC/AGENTS.md" "$HOME/.gemini/GEMINI.md"
[ -d "$HOME/.config/opencode" ] && link_item "$AGENTRC/AGENTS.md" "$HOME/.config/opencode/AGENTS.md"

# Clean up old timestamped backups (keep the newest 5). Only YYYY-MM-DD-HHMMSS
# directories are pruned, so named ones (pre-split-2026-10-17, manual-*) survive.
if [ -d "$CLAUDE_DIR/backups" ]; then
    ls -d "$CLAUDE_DIR"/backups/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9] 2>/dev/null | sort -r | tail -n +6 | while read -r old; do
        rm -rf "$old"
    done
fi

if [ "$sync_status" -ne 0 ]; then
    exit "$sync_status"
fi

print_success "Claude configuration installed"
