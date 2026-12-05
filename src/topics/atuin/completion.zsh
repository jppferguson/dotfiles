# atuin replaces Ctrl-R with its own search over a synced, encrypted history.
# The up-arrow is left to prezto's history-substring-search module
# (--disable-up-arrow); drop the flag to hand the up-arrow to atuin as well.
#
# Manual steps on each machine, once `dot install atuin` and `dot symlink`
# have run (the key and session live in ~/.local/share/atuin, never here):
#   1. First machine: `atuin register -u <user> -e <email>`, then
#      `atuin key` to print the encryption key (store it in 1Password)
#   2. Every other machine: `atuin login -u <user>` and paste that key
#   3. Every machine: `atuin import auto` to pull in ~/.zsh_history, then
#      `atuin sync`
if (( $+commands[atuin] )); then
  eval "$(atuin init zsh --disable-up-arrow)"
fi
