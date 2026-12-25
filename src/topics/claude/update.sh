#!/usr/bin/env bash
#
# Check/repair the symlinks and merged settings that wire ~/.claude to this repo.
# Usage: dot claude {status|diff|sync|backup}
#

# A trailing slash would put // in every expected target, so all links look wrong
DOTFILES="${DOTFILES%/}"

. $DOTFILES/src/functions/general

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

CLAUDE_DIR="$HOME/.claude"
DOTFILES_CLAUDE="$DOTFILES/src/topics/claude"
AGENTRC="$DOTFILES/src/topics/agentrc.symlink"
SETTINGS="$CLAUDE_DIR/settings.json"
SYNC_AGENT="com.jppferguson.claude-settings-sync"
SYNC_PLIST="$HOME/Library/LaunchAgents/$SYNC_AGENT.plist"

# name|expected-target pairs. settings.json isn't here: install.sh generates
# it as a merge of settings.json + settings.local.json (see merge-settings.sh)
LINKS=(
    "$CLAUDE_DIR/statusline.sh|$DOTFILES_CLAUDE/statusline.sh"
    "$CLAUDE_DIR/agents|$DOTFILES_CLAUDE/agents"
    "$CLAUDE_DIR/CLAUDE.md|$AGENTRC/AGENTS.md"
)

# Shared skills are linked individually (~/.claude/skills itself stays real)
for skill in "$AGENTRC"/skills/*/; do
    name=$(basename "$skill")
    LINKS+=("$CLAUDE_DIR/skills/$name|${skill%/}")
done

# Repo hooks are linked individually too (~/.claude/hooks stays real so
# machine-local hooks can live there); only the repo's own hooks are checked
for hook in "$DOTFILES_CLAUDE"/hooks/*; do
    LINKS+=("$CLAUDE_DIR/hooks/$(basename "$hook")|$hook")
done

# What merge-settings.sh would write right now, key-sorted for comparison
expected_settings() {
    # The merge itself lives in merge-settings.sh; a failure there (invalid
    # JSON in either file) is a non-zero exit, not empty output
    local merged
    merged="$(bash "$DOTFILES_CLAUDE/merge-settings.sh" --print)" || return 1
    printf '%s' "$merged" | jq -S .
}

# True when the sources are merged and the live file only holds more hooks than
# the merge wrote: Orca, herdr and iTerm add their own, which is not staleness
only_hooks_added() {
    local expected=$1 live=$2
    printf '%s\n%s\n' "$expected" "$live" | jq -e -s --slurpfile last "$CLAUDE_DIR/.settings.last-merge.json" '
        def hook_list: [(.hooks // {}) | to_entries[] | .key as $event | .value[]
            | del(.hooks) as $group | .hooks[]? | [$event, $group, .]];
        .[0] as $expected | .[1] as $live
        | $last[0] == $expected
          and ($live | del(.hooks)) == ($expected | del(.hooks))
          and (($expected | hook_list) - ($live | hook_list) | length) == 0
    ' > /dev/null 2>&1
}

show_settings_status() {
    local live expected
    if ! expected="$(expected_settings 2>/dev/null)"; then
        echo -e "  ${RED}invalid${NC} settings.json or settings.local.json in $DOTFILES_CLAUDE is not valid JSON"
        return 1
    fi
    if [ -L "$SETTINGS" ]; then
        echo -e "  ${RED}drift${NC}   $SETTINGS (symlink, expected a generated merge)"
        return 1
    elif [ ! -e "$SETTINGS" ]; then
        echo -e "  ${RED}missing${NC} $SETTINGS"
        return 1
    elif ! live="$(jq -S . "$SETTINGS" 2>/dev/null)"; then
        echo -e "  ${RED}invalid${NC} $SETTINGS is not valid JSON"
        return 1
    elif [ "$live" != "$expected" ] && only_hooks_added "$expected" "$live"; then
        echo -e "  ${GREEN}ok${NC}      $SETTINGS (plus hooks added by other tools)"
        return 0
    elif [ "$live" != "$expected" ]; then
        echo -e "  ${RED}stale merge${NC} $SETTINGS (differs from settings.json + settings.local.json)"
        return 1
    fi
    echo -e "  ${GREEN}ok${NC}      $SETTINGS"
}

# The live plist is rendered from a template (machine-specific paths), so it
# is compared against a fresh render rather than checked as a symlink
show_sync_plist_status() {
    if [ ! -e "$SYNC_PLIST" ] && [ ! -L "$SYNC_PLIST" ]; then
        echo -e "  ${RED}missing${NC} $SYNC_PLIST"
        return 1
    elif [ -L "$SYNC_PLIST" ]; then
        echo -e "  ${RED}drift${NC}   $SYNC_PLIST (symlink, expected a rendered file)"
        return 1
    elif [ "$(cat "$SYNC_PLIST")" != "$(bash "$DOTFILES_CLAUDE/render-plist.sh")" ]; then
        echo -e "  ${RED}drift${NC}   $SYNC_PLIST (differs from the rendered template)"
        return 1
    fi
    echo -e "  ${GREEN}ok${NC}      $SYNC_PLIST"
}

show_sync_agent_status() {
    if launchctl print "gui/$(id -u)/$SYNC_AGENT" >/dev/null 2>&1; then
        echo -e "  ${GREEN}ok${NC}      claude-settings-sync LaunchAgent"
    else
        echo -e "  ${RED}agent not loaded${NC} $SYNC_AGENT (settings.json won't re-merge on edits)"
        return 1
    fi
}

show_status() {
    local broken=0
    info "Claude configuration status:\n"
    show_settings_status || broken=1
    show_sync_plist_status || broken=1
    show_sync_agent_status || broken=1
    for pair in "${LINKS[@]}"; do
        local dst="${pair%%|*}"
        local src="${pair##*|}"
        if links_to "$dst" "$src"; then
            echo -e "  ${GREEN}ok${NC}      $dst"
        elif [ -L "$dst" ]; then
            echo -e "  ${RED}drift${NC}   $dst (points at $(readlink "$dst"))"
            broken=1
        elif [ -e "$dst" ]; then
            echo -e "  ${RED}drift${NC}   $dst (real file, not a symlink)"
            broken=1
        else
            echo -e "  ${RED}missing${NC} $dst"
            broken=1
        fi
    done
    if [ "$broken" = 1 ]; then
        echo -e "\n${YELLOW}Run 'dot claude sync' to re-merge settings, reload the agent and repair symlinks (existing files are backed up)${NC}"
        return 1
    fi
    echo -e "\n${GREEN}All Claude configuration is linked to the dotfiles repo${NC}"
}

# Read-only: shows what a sync would change, writes nothing under ~/.claude.
# Exits 0 whether or not there are differences; only a missing tool is an error.
show_diff() {
    if ! command -v jq >/dev/null 2>&1; then
        echo "dot claude diff: jq is required" >&2
        return 1
    fi
    if [ ! -f "$DOTFILES_CLAUDE/merge-settings.sh" ]; then
        echo "dot claude diff: missing $DOTFILES_CLAUDE/merge-settings.sh" >&2
        return 1
    fi

    local live expected
    if ! expected="$(expected_settings 2>/dev/null)"; then
        echo "dot claude diff: settings.json or settings.local.json in $DOTFILES_CLAUDE is not valid JSON" >&2
        return 1
    fi
    if [ -L "$SETTINGS" ]; then
        echo "$SETTINGS is a symlink, expected a generated merge"
    elif [ ! -e "$SETTINGS" ]; then
        echo "$SETTINGS is missing"
    elif ! live="$(jq -S . "$SETTINGS" 2>/dev/null)"; then
        echo "$SETTINGS is not valid JSON"
    else
        diff -u --label "merge of settings.json + settings.local.json" \
            --label "$SETTINGS" <(echo "$expected") <(echo "$live") || true
    fi

    local pair dst src
    for pair in "${LINKS[@]}"; do
        dst="${pair%%|*}"
        src="${pair##*|}"
        if [ -L "$dst" ]; then
            links_to "$dst" "$src" || echo "$dst points to $(readlink "$dst"), expected $src"
        elif [ -e "$dst" ]; then
            echo "$dst is a real file, expected a link to $src"
        else
            echo "$dst is missing, expected a link to $src"
        fi
    done
    return 0
}

case "${1:-status}" in
    "status")
        show_status
        ;;
    "diff")
        show_diff
        ;;
    "sync")
        "$DOTFILES_CLAUDE/install.sh"
        ;;
    "backup")
        backup_dir="$CLAUDE_DIR/backups/manual-$(date +%Y-%m-%d-%H%M%S)"
        mkdir -p "$backup_dir"
        [ -e "$SETTINGS" ] && cp -RL "$SETTINGS" "$backup_dir/"
        for pair in "${LINKS[@]}"; do
            dst="${pair%%|*}"
            [ -e "$dst" ] && cp -RL "$dst" "$backup_dir/"
        done
        print_success "Manual backup created: $backup_dir"
        ;;
    *)
        echo "Usage: $0 {status|diff|sync|backup}"
        exit 1
        ;;
esac
