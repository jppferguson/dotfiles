#!/usr/bin/env bash
#
# Reinstalls the private-backup LaunchAgent when its live plist has drifted
# from the template (or paths.txt) or the agent is not loaded; otherwise
# leaves it running.
#

# shellcheck source=../../functions/general
. "$DOTFILES/src/functions/general"

PRIVATE_BACKUP_TOPIC="$DOTFILES/src/topics/private-backup"
PRIVATE_BACKUP_PLIST="$HOME/Library/LaunchAgents/com.jppferguson.private-backup.plist"

# src/script/update runs every update.sh, including on machines without launchd
if ! command_exists launchctl; then
  exit 0
fi

if [ -f "$PRIVATE_BACKUP_PLIST" ] && [ ! -L "$PRIVATE_BACKUP_PLIST" ] \
  && [ "$(cat "$PRIVATE_BACKUP_PLIST")" = "$(bash "$PRIVATE_BACKUP_TOPIC/render-plist.sh")" ] \
  && launchctl print "gui/$(id -u)/com.jppferguson.private-backup" >/dev/null 2>&1; then
  print_success "private-backup LaunchAgent is current"
else
  bash "$PRIVATE_BACKUP_TOPIC/install.sh"
fi
