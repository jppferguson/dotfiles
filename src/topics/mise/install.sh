#!/usr/bin/env bash
#
# Install mise and the global tools pinned in .config/mise/config.toml.symlink.
# On macOS the Brewfile normally installs mise; elsewhere (the Debian arm64 Pi)
# the release binary goes in ~/.local/bin, which zprofile puts on PATH.
#

. "$DOTFILES/src/functions/general"

mise_bin=$(command -v mise || true)

if [ -z "$mise_bin" ]; then
  if [ "$(uname -s)" = "Darwin" ]; then
    info "Installing mise with Homebrew"
    brew install mise
    mise_bin=$(command -v mise)
  else
    case "$(uname -m)" in
      aarch64 | arm64) mise_arch=arm64 ;;
      x86_64) mise_arch=x64 ;;
      *) mise_arch="" ;;
    esac
    if [ -n "$mise_arch" ]; then
      info "Installing the mise release binary into ~/.local/bin"
      mkdir -p "$HOME/.local/bin"
      if curl -fsSL "https://mise.jdx.dev/mise-latest-linux-$mise_arch" -o "$HOME/.local/bin/mise"; then
        chmod +x "$HOME/.local/bin/mise"
        mise_bin="$HOME/.local/bin/mise"
      else
        rm -f "$HOME/.local/bin/mise"
        print_error "Downloading mise failed"
      fi
    else
      print_error "No mise release binary for $(uname -m)"
    fi
  fi
fi

if [ -n "$mise_bin" ]; then
  # Link the tracked global pins here too, so this works without a separate
  # `dot symlink`; without them mise install has nothing to install
  mise_config="$HOME/.config/mise/config.toml"
  if [ ! -e "$mise_config" ] && [ ! -L "$mise_config" ]; then
    mkdir -p "${mise_config%/*}"
    ln -s "$DOTFILES/src/topics/mise/.config/mise/config.toml.symlink" "$mise_config"
    info "Linked $mise_config"
  elif [ ! -L "$mise_config" ]; then
    print_warning "$mise_config is a real file, not the tracked pins: run \`dot symlink\` to resolve it"
  fi

  # A plain ~/.tool-versions left over from asdf would override the tracked
  # global config for everything under $HOME
  if [ -f "$HOME/.tool-versions" ] && [ ! -L "$HOME/.tool-versions" ]; then
    mv "$HOME/.tool-versions" "$HOME/.tool-versions.asdf-backup"
    info "Moved ~/.tool-versions to ~/.tool-versions.asdf-backup"
  fi
  (cd "$HOME" && "$mise_bin" install)
  # The repo's own mise.toml pins the tools dot validate needs
  (cd "$DOTFILES" && "$mise_bin" install)
fi

unset mise_bin mise_arch mise_config
