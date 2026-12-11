# OrbStack CLI tools (docker, compose, orb, credential helpers)
export PATH="$PATH:$HOME/.orbstack/bin"

# OrbStack ships working docker completions (Homebrew's _docker links point
# into the removed Docker Desktop cask)
if [[ -d /Applications/OrbStack.app/Contents/Resources/completions/zsh ]]; then
  fpath+=(/Applications/OrbStack.app/Contents/Resources/completions/zsh)
fi
