#!/usr/bin/env bash
#
# Install z
#
###############################################################################
set -e

# Include the general functions
. $DOTFILES/src/functions/general

print_block "Installing z"

Z_INSTALL_DIR="$HOME/.zprezto-contrib/zsh-z"

if [ ! -d "$Z_INSTALL_DIR" ]; then
  git clone https://github.com/agkozak/zsh-z.git "$Z_INSTALL_DIR"
else
  print_error "z is already installed"
fi