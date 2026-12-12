#!/usr/bin/env bats
#
# Covers src/script/install against a fixture tree of stub topics and a fixture
# HOME, feeding the single-key answers on stdin. Each stub install.sh logs its
# topic, so nothing real is installed and ~/.localrc is the fixture's own.
# Topics are asked about in this order: homebrew, alpha, beta, gamma.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  export LOG="$BATS_TEST_TMPDIR/ran.log"
  mkdir -p "$HOME" "$DOTFILES/src/script" "$DOTFILES/src/functions"
  cp "$REPO/src/script/install" "$REPO/src/script/init" "$DOTFILES/src/script/"
  cp "$REPO/src/functions/general" "$DOTFILES/src/functions/general"

  # print_fancy draws the closing banner with figlet when it is installed,
  # which breaks text matching on machines that have it; the stub prints the
  # banner text as given, whether or not figlet is there
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nshift 2\necho "$*"\n' > "$BATS_TEST_TMPDIR/bin/figlet"
  chmod +x "$BATS_TEST_TMPDIR/bin/figlet"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"

  make_topic homebrew 0
  make_topic alpha 0
  make_topic beta 0
  make_topic gamma 0
}

# make_topic <name> <exit status>
make_topic() {
  mkdir -p "$DOTFILES/src/topics/$1"
  printf '#!/bin/bash\necho %s >> "$LOG"\nexit %s\n' "$1" "$2" > "$DOTFILES/src/topics/$1/install.sh"
}

# install <answers> [flags]: runs the script with the answers as stdin
install() {
  local answers=$1
  shift
  printf '%s' "$answers" > "$BATS_TEST_TMPDIR/answers"
  run bash "$DOTFILES/src/script/install" "$@" < "$BATS_TEST_TMPDIR/answers"
}

ignored() {
  bash -c '. "$HOME/.localrc"; echo "${DOTFILES_IGNORE[*]}"'
}

@test "install: a failing installer is reported, later topics still run and the script exits non-zero" {
  make_topic beta 1
  install iiii
  [ "$status" -eq 1 ]
  [ "$(cat "$LOG")" = "$(printf 'homebrew\nalpha\nbeta\ngamma')" ]
  [[ "$output" == *"Failed to install"*"beta"* ]]
  [[ "$output" != *"Installed beta"* ]]
  [[ "$output" == *"These installers failed:"*"beta"* ]]
  [[ "$output" == *"Installed gamma"* ]]
}

@test "install: all installers succeeding exits 0" {
  install iiii
  [ "$status" -eq 0 ]
  [[ "$output" == *".dotfiles installed"* ]]
}

@test "install -d: leaves ~/.localrc byte-identical, runs no installer and touches no ignore list" {
  printf '# mine\nexport FOO=1\nDOTFILES_IGNORE=( beta )\n' > "$HOME/.localrc"
  cp "$HOME/.localrc" "$BATS_TEST_TMPDIR/localrc.before"
  install insnn -d
  [ "$status" -eq 0 ]
  cmp "$HOME/.localrc" "$BATS_TEST_TMPDIR/localrc.before"
  [ ! -e "$LOG" ]
}

@test "install -d: does not create ~/.localrc when there is none" {
  install nnnn -d
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.localrc" ]
}

@test "install: S keeps a topic already in DOTFILES_IGNORE" {
  printf 'DOTFILES_IGNORE=( beta )\n' > "$HOME/.localrc"
  install S
  [ "$status" -eq 0 ]
  [ "$(ignored)" = beta ]
  [ ! -e "$LOG" ]
}

@test "install: I (install everything) installs an ignored topic and empties the list" {
  printf 'DOTFILES_IGNORE=( beta )\n' > "$HOME/.localrc"
  install I
  [ "$status" -eq 0 ]
  [ "$(cat "$LOG")" = "$(printf 'homebrew\nalpha\nbeta\ngamma')" ]
  [ "$(ignored)" = "" ]
}

@test "install: n adds a topic without duplicating existing entries" {
  printf 'DOTFILES_IGNORE=( beta )\n' > "$HOME/.localrc"
  install snns
  [ "$status" -eq 0 ]
  [ "$(ignored)" = "beta alpha" ]
}

@test "install: choosing to install an ignored topic removes it from the list" {
  printf 'DOTFILES_IGNORE=( beta gamma )\n' > "$HOME/.localrc"
  install ssis
  [ "$status" -eq 0 ]
  [ "$(cat "$LOG")" = beta ]
  [ "$(ignored)" = gamma ]
}

@test "install: a failed install leaves the topic on the ignore list" {
  make_topic beta 1
  printf 'DOTFILES_IGNORE=( beta )\n' > "$HOME/.localrc"
  install ssis
  [ "$status" -eq 1 ]
  [ "$(ignored)" = beta ]
}

@test "install: an unknown flag prints a usage line, exits non-zero, runs nothing and leaves ~/.localrc alone" {
  printf 'DOTFILES_IGNORE=( beta )\n' > "$HOME/.localrc"
  cp "$HOME/.localrc" "$BATS_TEST_TMPDIR/localrc.before"
  install iiii -x
  [ "$status" -ne 0 ]
  [[ "$output" == *"Usage: src/script/install"* ]]
  [ ! -e "$LOG" ]
  cmp "$HOME/.localrc" "$BATS_TEST_TMPDIR/localrc.before"
}
