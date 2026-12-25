#!/usr/bin/env bash
#
# Install fzf, fd and zoxide. On macOS the Brewfile normally installs them.
#
###############################################################################
set -e

# Include the general functions
. $DOTFILES/src/functions/general

print_block "Installing fzf, fd and zoxide"

if command -v brew > /dev/null; then
  brew install fzf fd zoxide
elif command -v apt-get > /dev/null; then
  # the apt package for fd is fd-find, and its command is fdfind
  sudo apt-get install -y fzf fd-find zoxide
else
  print_error "No Homebrew or apt-get: install fzf, fd and zoxide by hand"
fi
