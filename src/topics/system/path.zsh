export PATH="$HOME/.local/bin:/usr/local/bin:/usr/local/sbin:$DOTFILES/src/bin:$PATH"
export MANPATH="/usr/local/man:$MANPATH"

# Before compinit (prezto runs it earlier than zsh/config.zsh) so the
# completions in src/functions are registered
fpath=($DOTFILES/src/functions $fpath)
