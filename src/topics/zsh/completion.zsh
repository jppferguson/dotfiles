# matches case insensitive for lowercase
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

# pasting with tabs doesn't perform completion
zstyle ':completion:*' insert-tab pending

# dot's subcommands, from `dot completion`
_dot() {
  compadd -- ${=$(dot completion)}
}
compdef _dot dot
