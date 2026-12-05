#!/usr/bin/env bash
#
# Reinstalls the temp-sweeper LaunchAgent when its live plist has drifted from
# the template or the agent is not loaded; otherwise leaves it running.
#

# shellcheck source=../../functions/general
. "$DOTFILES/src/functions/general"

TEMP_SWEEPER_DIR="$DOTFILES/src/topics/temp-sweeper"
TEMP_SWEEPER_PLIST="$HOME/Library/LaunchAgents/com.jppferguson.temp-sweeper.plist"

# src/script/update runs every update.sh, including on machines without launchd
if ! command_exists launchctl; then
  exit 0
fi

if [ -f "$TEMP_SWEEPER_PLIST" ] && [ ! -L "$TEMP_SWEEPER_PLIST" ] \
  && [ "$(cat "$TEMP_SWEEPER_PLIST")" = "$(bash "$TEMP_SWEEPER_DIR/render-plist.sh")" ] \
  && launchctl print "gui/$(id -u)/com.jppferguson.temp-sweeper" >/dev/null 2>&1; then
  print_success "temp-sweeper LaunchAgent is current"
else
  bash "$TEMP_SWEEPER_DIR/install.sh"
fi
