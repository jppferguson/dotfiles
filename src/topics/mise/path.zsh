# mise puts the versions pinned in ~/.config/mise/config.toml (or a project's
# .tool-versions / mise.toml) on PATH from a prompt hook, ahead of Homebrew, so
# no shim reordering is needed after homebrew/path.zsh
if (( $+commands[mise] )); then
  eval "$(mise activate zsh)"
elif [[ -o interactive ]]; then
  echo "mise is not installed: run \`dot install mise\` to get the pinned Node and other tools" >&2
fi
