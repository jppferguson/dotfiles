#!/usr/bin/env bash
#
# Install atuin. On macOS the Brewfile normally installs it; elsewhere (the
# Debian arm64 Pi, which has no Homebrew) the release binary goes in
# ~/.local/bin, which zprofile puts on PATH. The musl build is statically
# linked, so it does not depend on the Pi's glibc version.
#
# Signing in and importing history are manual steps afterwards: see
# completion.zsh.
#

. "$DOTFILES/src/functions/general"

if command -v atuin > /dev/null; then
  info "atuin is already installed: $(atuin --version)"
elif [ "$(uname -s)" = "Darwin" ]; then
  info "Installing atuin with Homebrew"
  brew install atuin
else
  case "$(uname -m)" in
    aarch64 | arm64) atuin_target=aarch64-unknown-linux-musl ;;
    x86_64) atuin_target=x86_64-unknown-linux-musl ;;
    *) atuin_target="" ;;
  esac
  if [ -n "$atuin_target" ]; then
    info "Installing the atuin release binary into ~/.local/bin"
    atuin_tmp=$(mktemp -d)
    atuin_url="https://github.com/atuinsh/atuin/releases/latest/download/atuin-$atuin_target.tar.gz"
    if (cd "$atuin_tmp" &&
      curl -fsSLO "$atuin_url" &&
      curl -fsSLO "$atuin_url.sha256" &&
      sha256sum -c "atuin-$atuin_target.tar.gz.sha256" > /dev/null &&
      tar -xzf "atuin-$atuin_target.tar.gz"); then
      mkdir -p "$HOME/.local/bin"
      install -m 755 "$atuin_tmp/atuin-$atuin_target/atuin" "$HOME/.local/bin/atuin"
      print_success "Installed $("$HOME/.local/bin/atuin" --version)"
    else
      print_error "Downloading or verifying atuin failed"
    fi
    rm -rf "$atuin_tmp"
  else
    print_error "No atuin release binary for $(uname -m)"
  fi
fi

unset atuin_target atuin_tmp atuin_url
