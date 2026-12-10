#!/usr/bin/env bats
#
# Covers src/script/update against a fixture tree of stub topics, with git
# stubbed on PATH so nothing is pulled. Each stub update.sh logs its topic.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  mkdir -p "$DOTFILES/src/script" "$DOTFILES/src/functions" "$BATS_TEST_TMPDIR/bin"
  cp "$REPO/src/script/update" "$REPO/src/script/init" "$DOTFILES/src/script/"
  cp "$REPO/src/functions/general" "$DOTFILES/src/functions/general"

  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export LOG="$BATS_TEST_TMPDIR/ran.log"

  make_topic alpha 1
  make_topic beta 0
  make_topic gamma 0
}

# make_topic <name> <exit status>
make_topic() {
  mkdir -p "$DOTFILES/src/topics/$1"
  printf '#!/bin/bash\necho %s >> "$LOG"\nexit %s\n' "$1" "$2" > "$DOTFILES/src/topics/$1/update.sh"
}

@test "update: a failing first topic does not stop the later ones" {
  run bash "$DOTFILES/src/script/update"
  [ "$status" -ne 0 ]
  [ "$(cat "$LOG")" = "$(printf 'alpha\nbeta\ngamma')" ]
}

@test "update: exits non-zero and names the topic that failed" {
  run bash "$DOTFILES/src/script/update"
  [ "$status" -eq 1 ]
  [[ "$output" == *"These updates failed"* ]]
  [[ "$output" == *"src/topics/alpha/update.sh"* ]]
  [[ "$output" != *"src/topics/beta/update.sh"* ]]
}

@test "update: exits 0 when every script succeeds" {
  make_topic alpha 0
  run bash "$DOTFILES/src/script/update"
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$LOG" | tr -d ' ')" -eq 3 ]
}

@test "update: a topic name runs only the matching update.sh" {
  run bash "$DOTFILES/src/script/update" beta
  [ "$status" -eq 0 ]
  [ "$(cat "$LOG")" = "beta" ]
}

@test "update: runs the scripts in sorted order" {
  make_topic alpha 0
  make_topic aaa 0
  run bash "$DOTFILES/src/script/update"
  [ "$status" -eq 0 ]
  [ "$(cat "$LOG")" = "$(printf 'aaa\nalpha\nbeta\ngamma')" ]
}
