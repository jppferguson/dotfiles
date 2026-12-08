#!/usr/bin/env bash
#
# Clones the private dotfiles repo to ~/.dotfiles-private when it is not there
# yet, then installs (or reloads) the LaunchAgent that runs backup.sh. Safe to
# re-run: the plist is re-rendered and the agent booted out and back in, so a
# changed template, paths.txt or a moved repo takes effect.
#
# The clone uses HTTPS with gh as the credential helper rather than SSH, since
# the SSH key lives in the 1Password agent, which would ask for approval on
# every background push.
#

# shellcheck source=../../functions/general
. "$DOTFILES/src/functions/general"

PRIVATE_BACKUP_TOPIC="$DOTFILES/src/topics/private-backup"
PRIVATE_BACKUP_PLIST="$HOME/Library/LaunchAgents/com.jppferguson.private-backup.plist"
PRIVATE_BACKUP_REPO="${PRIVATE_BACKUP_DIR:-$HOME/.dotfiles-private}"
PRIVATE_BACKUP_URL="${PRIVATE_BACKUP_REMOTE:-https://github.com/jppferguson/dotfiles-private.git}"

clone_private_repo() {
  if [ -d "$PRIVATE_BACKUP_REPO/.git" ]; then
    print_success "Private repo already at $PRIVATE_BACKUP_REPO"
    return 0
  fi
  if ! git clone -q -c credential.helper= -c 'credential.helper=!gh auth git-credential' \
    "$PRIVATE_BACKUP_URL" "$PRIVATE_BACKUP_REPO"; then
    print_error "Failed to clone $PRIVATE_BACKUP_URL (is gh logged in?)" ""
    return 1
  fi
  chmod 700 "$PRIVATE_BACKUP_REPO"
  print_success "Cloned the private repo to $PRIVATE_BACKUP_REPO"
}

install_private_backup_agent() {
  local plist_tmp="$PRIVATE_BACKUP_PLIST.tmp"

  if ! command_exists launchctl; then
    print_error "launchctl not found: private-backup is a macOS LaunchAgent" ""
    return 1
  fi

  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
  # Render to a temp file and mv it over the live plist, so a failed render
  # never leaves a half-written plist behind
  if ! bash "$PRIVATE_BACKUP_TOPIC/render-plist.sh" > "$plist_tmp" || [ ! -s "$plist_tmp" ]; then
    rm -f "$plist_tmp"
    print_error "Failed to render $PRIVATE_BACKUP_PLIST, leaving the existing plist in place" ""
    return 1
  fi
  mv -f "$plist_tmp" "$PRIVATE_BACKUP_PLIST"
  print_success "Rendered $PRIVATE_BACKUP_PLIST"

  launchctl bootout "gui/$(id -u)" "$PRIVATE_BACKUP_PLIST" >/dev/null 2>&1 || true
  if launchctl bootstrap "gui/$(id -u)" "$PRIVATE_BACKUP_PLIST" 2>/dev/null; then
    print_success "private-backup LaunchAgent loaded (on change and hourly, log: ~/Library/Logs/private-backup.log)"
  else
    print_error "Failed to load private-backup LaunchAgent" ""
    return 1
  fi
}

info "Installing the private backup...\n"
clone_private_repo || exit 1
install_private_backup_agent || exit 1
