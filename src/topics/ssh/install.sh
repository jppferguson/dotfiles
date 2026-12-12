#!/usr/bin/env bash
#
# Prepare ~/.ssh for the shared config: private permissions. Safe to re-run.
#
###############################################################################
set -e

# Include the general functions
. "$DOTFILES/src/functions/general"

print_block "Setting up ~/.ssh"

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

# config.local holds private hosts and is deliberately untracked
if [ -f "$HOME/.ssh/config.local" ]; then
  chmod 600 "$HOME/.ssh/config.local"
fi

print_success "$HOME/.ssh ready"
