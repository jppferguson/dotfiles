#!/usr/bin/env bats
#
# Starts an interactive zsh against the real zshrc in a temporary HOME, linked
# the way bootstrap links it, so a topic .zsh file that errors or warns at
# startup fails here. Prezto is deliberately absent: zshrc must cope without it.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  command -v zsh > /dev/null || skip "zsh is not installed"

  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME" "$BATS_TEST_TMPDIR/stubs"
  ln -s "$REPO" "$HOME/.dotfiles"
  ln -s "$REPO/src/topics/zsh/zshrc.symlink" "$HOME/.zshrc"

  # mise/path.zsh warns on stderr when mise is missing, and activating a real
  # one would read the machine's own config
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/stubs/mise"
  # homebrew/path.zsh prepends /opt/homebrew/bin on arm64, which would put a
  # real mise ahead of the stub
  printf '#!/bin/sh\necho x86_64\n' > "$BATS_TEST_TMPDIR/stubs/uname"
  chmod +x "$BATS_TEST_TMPDIR/stubs/mise" "$BATS_TEST_TMPDIR/stubs/uname"
}

@test "zshrc: an interactive shell starts with exit 0 and no output on stderr" {
  # run merges stderr into $output, and a clean start prints nothing on stdout
  # skip_global_compinit stops Debian's /etc/zsh/zshrc running a bare compinit
  # before the repo's zshrc: on a host whose completion directories are group
  # or world writable (the hosted Ubuntu runner) compaudit makes that call
  # prompt and abort. The repo's own zshrc then runs its `compinit -i` fallback
  run env -i HOME="$HOME" TERM=xterm skip_global_compinit=1 PATH="$BATS_TEST_TMPDIR/stubs:/usr/bin:/bin:/usr/sbin:/sbin" \
    zsh -i -c exit < /dev/null
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output" >&3; false; }
}
