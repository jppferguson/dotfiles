# atuin replaces Ctrl-R and the up-arrow with its own search over a synced,
# encrypted history. It is initialised after prezto, so its up-arrow binding
# replaces the history-substring-search one; the down-arrow keeps prezto's.
#
# Manual steps on each machine, once `dot install atuin` and `dot symlink`
# have run (the key and session live in ~/.atuin/data, never here):
#   1. First machine: `atuin register -u <user> -e <email>`, then
#      `atuin key` to print the encryption key (store it in 1Password)
#   2. Every other machine: `atuin login -u <user>` and paste that key
#   3. Every machine: `HISTFILE=~/.zsh_history atuin import zsh` to pull in
#      the zsh history (prezto does not export HISTFILE, and `atuin import
#      auto` then reads another file and imports almost nothing), then
#      `atuin history prune` to drop anything the history_filter matches, then
#      `atuin sync`
if (( $+commands[atuin] )); then
  eval "$(atuin init zsh)"
fi
