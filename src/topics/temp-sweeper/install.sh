#!/usr/bin/env bash
#
# Installs (or reloads) the LaunchAgent that runs sweep.sh hourly. Safe to
# re-run: the plist is re-rendered and the agent booted out and back in, so a
# changed template or a moved repo takes effect.
#

# shellcheck source=../../functions/general
. "$DOTFILES/src/functions/general"

TEMP_SWEEPER_DIR="$DOTFILES/src/topics/temp-sweeper"
TEMP_SWEEPER_PLIST="$HOME/Library/LaunchAgents/com.jppferguson.temp-sweeper.plist"

install_temp_sweeper() {
  local plist_tmp="$TEMP_SWEEPER_PLIST.tmp"

  if ! command_exists launchctl; then
    print_error "launchctl not found: the temp sweeper is a macOS LaunchAgent" ""
    return 1
  fi

  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
  # Render to a temp file and mv it over the live plist, so a failed render
  # never leaves a half-written plist behind
  if ! bash "$TEMP_SWEEPER_DIR/render-plist.sh" > "$plist_tmp" || [ ! -s "$plist_tmp" ]; then
    rm -f "$plist_tmp"
    print_error "Failed to render $TEMP_SWEEPER_PLIST, leaving the existing plist in place" ""
    return 1
  fi
  mv -f "$plist_tmp" "$TEMP_SWEEPER_PLIST"
  print_success "Rendered $TEMP_SWEEPER_PLIST"

  launchctl bootout "gui/$(id -u)" "$TEMP_SWEEPER_PLIST" >/dev/null 2>&1 || true
  if launchctl bootstrap "gui/$(id -u)" "$TEMP_SWEEPER_PLIST" 2>/dev/null; then
    print_success "temp-sweeper LaunchAgent loaded (hourly, log: ~/Library/Logs/temp-sweeper.log)"
  else
    print_error "Failed to load temp-sweeper LaunchAgent" ""
    return 1
  fi
}

info "Installing the temp sweeper LaunchAgent...\n"
install_temp_sweeper || exit 1
