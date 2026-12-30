#!/usr/bin/env bash
#
# Install Hammerspoon 2 from its own tap. Homebrew loads nothing from an
# untrusted tap, so trust this one cask rather than the whole tap
#
###############################################################################
set -e

# Include the general functions
. "$DOTFILES/src/functions/general"

CASK="hammerspoon/tap/hammerspoon2"

print_block "Installing hammerspoon2"

if [ -d "/Applications/Hammerspoon 2.app" ] || brew list --cask hammerspoon2 > /dev/null 2>&1; then
  print_error "Hammerspoon 2 is already installed"
else
  brew tap hammerspoon/tap
  brew trust --cask "$CASK"
  brew install --cask "$CASK"
  echo "Hammerspoon 2 installed. Its permissions are listed in docs/machine-checklist.md"
fi
