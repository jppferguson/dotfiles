# Add Homebrew to PATH on M* Macs
if [[ "$(uname -m)" == "arm64" ]]; then
  export PATH="/opt/homebrew/bin:${PATH}"
fi

# Homebrew's completions (brew, mise, atuin, gh...). Appended, not prepended,
# so zsh's own functions such as _git keep winning. This must run before
# compinit, which only registers what is on fpath when it runs.
if [[ -d "${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions" ]]; then
  fpath+=("${HOMEBREW_PREFIX:-/opt/homebrew}/share/zsh/site-functions")
fi
