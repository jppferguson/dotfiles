#!/usr/bin/env bats
#
# The fzf topic, in a temporary HOME with stub fzf, atuin and zoxide, so it
# needs none of them installed. Each stub's init defines the same names and
# key bindings the real one does. zshrc-without-the-tools is zsh-startup.bats.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  command -v zsh > /dev/null || skip "zsh is not installed"

  export HOME="$BATS_TEST_TMPDIR/home"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$HOME" "$STUBS"
}

stub() {
  printf '#!/bin/sh\ncat << "EOF"\n%s\nEOF\n' "$2" > "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

stub_fzf() {
  stub fzf 'fzf-history-widget() { : }; fzf-file-widget() { : }
zle -N fzf-history-widget; zle -N fzf-file-widget
for m in emacs viins vicmd; do
  bindkey -M $m "^R" fzf-history-widget
  bindkey -M $m "^T" fzf-file-widget
done'
}

# Sources the topic in a bare zsh after running $1, then runs $2
topic() {
  run env -i HOME="$HOME" PATH="$STUBS:/usr/bin:/bin" zsh -f -c \
    "source '$REPO/src/functions/general'; zmodload zsh/zle; bindkey -e; $1
     source '$REPO/src/topics/fzf/completion.zsh'; $2" < /dev/null
}

@test "fzf topic: with fzf alone, Ctrl-R and Ctrl-T are fzf's" {
  stub_fzf
  topic ':' 'bindkey "^R"; bindkey "^T"'
  [ "$status" -eq 0 ]
  [ "$output" = $'"^R" fzf-history-widget\n"^T" fzf-file-widget' ]
}

@test "fzf topic: atuin keeps Ctrl-R and fzf still gets Ctrl-T" {
  stub_fzf
  stub atuin ''
  topic 'atuin-search() { : }; zle -N atuin-search; for m in emacs viins vicmd; do bindkey -M $m "^R" atuin-search; done' \
    'for m in emacs viins vicmd; do bindkey -M $m "^R"; done; bindkey "^T"'
  [ "$status" -eq 0 ]
  [ "$output" = $'"^R" atuin-search\n"^R" atuin-search\n"^R" atuin-search\n"^T" fzf-file-widget' ]
}

@test "fzf topic: zoxide is initialised as z" {
  stub zoxide 'zoxide_args_seen=1; z() { print jumped }'
  topic ':' 'z'
  [ "$status" -eq 0 ]
  [ "$output" = "jumped" ]
}

@test "fzf topic: with none of the tools, it sets nothing and prints nothing" {
  topic ':' 'whence z; print -r -- "${FZF_DEFAULT_COMMAND:-unset}"'
  [ "$status" -eq 0 ]
  [ "$output" = "unset" ]
}

@test "fzf topic: fdfind is used where fd goes by that name, and a set value wins" {
  stub fdfind ''
  topic 'FZF_CTRL_T_COMMAND=mine' 'print -r -- "$FZF_DEFAULT_COMMAND"; print -r -- "$FZF_CTRL_T_COMMAND"'
  [ "$status" -eq 0 ]
  [ "$output" = $'fdfind --type f --hidden --exclude .git\nmine' ]
}
