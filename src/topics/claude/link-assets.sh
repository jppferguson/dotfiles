#!/usr/bin/env bash
#
# Links the repo's skills and hooks into ~/.claude one at a time, and removes
# links left behind by ones the repo no longer has. ~/.claude/skills and
# ~/.claude/hooks stay real directories, since other tools (gstack, Orca,
# herdr) put their own entries there.
#
# Run directly (by agent-sync.sh, unattended) it never replaces anything it
# does not own: a real file, or a link to somewhere outside the repo's skills
# and hooks, is reported and left alone. install.sh sources it and calls
# `link_assets repair`, which replaces those, backing up real files first.
#

if [ -z "${DOTFILES:-}" ]; then
    DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
fi

# A trailing slash would put // in every link, which then never compares equal
DOTFILES="${DOTFILES%/}"

. "$DOTFILES/src/functions/general"

CLAUDE_DIR="$HOME/.claude"
DOTFILES_CLAUDE="$DOTFILES/src/topics/claude"
AGENTRC="$DOTFILES/src/topics/agentrc.symlink"
BACKUP_DIR="$CLAUDE_DIR/backups/$(date +%Y-%m-%d-%H%M%S)"

# Symlink a source into place, backing up any pre-existing real file/dir.
link_item() {
    local src="$1"
    local dst="$2"

    if [ ! -e "$src" ]; then
        print_error "Source not found: $src"
        return 1
    fi

    # Already correctly linked
    if links_to "$dst" "$src"; then
        info "Already linked: $dst"
        return 0
    fi

    # Back up a real (non-symlink) file or directory before replacing it
    if [ -e "$dst" ] && [ ! -L "$dst" ]; then
        mkdir -p "$BACKUP_DIR"
        mv "$dst" "$BACKUP_DIR/"
        info "Backed up $dst to $BACKUP_DIR/"
    fi

    ln -sfn "$src" "$dst"
    print_success "Linked $dst -> $src"
}

# True for a symlink whose target is one of the repo's skills or hooks
is_repo_link() {
    [ -L "$1" ] || return 1
    # A link made through a DOTFILES with a trailing slash holds //
    case "$(readlink "$1" | tr -s /)" in
        "$AGENTRC"/skills/*|"$DOTFILES_CLAUDE"/hooks/*) return 0 ;;
        *) return 1 ;;
    esac
}

link_asset() {
    local src="$1"
    local dst="$2"
    local mode="$3"

    if [ "$mode" != repair ]; then
        # Silent when there is nothing to do, so the agent's log only shows changes
        links_to "$dst" "$src" && return 0
        if { [ -e "$dst" ] || [ -L "$dst" ]; } && ! is_repo_link "$dst"; then
            echo "Left $dst alone: not a link into this repo ('dot claude sync' replaces it)"
            return 0
        fi
    fi
    link_item "$src" "$dst"
}

# link_assets [repair]
link_assets() {
    local mode="${1:-}"
    local skill hook link

    mkdir -p "$CLAUDE_DIR/skills" "$CLAUDE_DIR/hooks"
    for skill in "$AGENTRC"/skills/*/; do
        [ -d "$skill" ] || continue
        link_asset "${skill%/}" "$CLAUDE_DIR/skills/$(basename "$skill")" "$mode"
    done
    for hook in "$DOTFILES_CLAUDE"/hooks/*; do
        [ -e "$hook" ] || continue
        link_asset "$hook" "$CLAUDE_DIR/hooks/$(basename "$hook")" "$mode"
    done

    for link in "$CLAUDE_DIR"/skills/* "$CLAUDE_DIR"/hooks/*; do
        if [ ! -e "$link" ] && is_repo_link "$link"; then
            rm "$link"
            print_success "Removed $link (no longer in the repo)"
        fi
    done
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    link_assets
fi
