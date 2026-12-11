#!/usr/bin/env bats
#
# Covers src/topics/system/env.zsh locale exports.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

@test "env.zsh: sets LANG to en_GB.UTF-8" {
  run env -u LANG -u LC_ALL -u LC_CTYPE zsh -f -c '. "$1"; print -r -- "$LANG"' _ "$REPO/src/topics/system/env.zsh"
  [ "$status" -eq 0 ]
  [ "$output" = "en_GB.UTF-8" ]
}

@test "env.zsh: does not set LC_ALL or LC_CTYPE" {
  run env -u LANG -u LC_ALL -u LC_CTYPE zsh -f -c '. "$1"; print -r -- "[${LC_ALL-unset}][${LC_CTYPE-unset}]"' _ "$REPO/src/topics/system/env.zsh"
  [ "$status" -eq 0 ]
  [ "$output" = "[unset][unset]" ]
}

@test "bash_profile: sets the same LANG and does not force LC_ALL" {
  grep -qx 'export LANG="en_GB.UTF-8"' "$REPO/src/topics/bash/bash_profile.symlink"
  run grep -n 'LC_ALL=' "$REPO/src/topics/bash/bash_profile.symlink"
  [ "$status" -ne 0 ]
}

@test "homebrew/path.zsh: appends site-functions to the end of fpath when it exists" {
  mkdir -p "$BATS_TEST_TMPDIR/prefix/share/zsh/site-functions"
  run env HOMEBREW_PREFIX="$BATS_TEST_TMPDIR/prefix" zsh -f -c 'fpath=(/a /b); . "$1"; print -r -- "${fpath[-1]}|${fpath[1]}"' _ "$REPO/src/topics/homebrew/path.zsh"
  [ "$status" -eq 0 ]
  [ "$output" = "$BATS_TEST_TMPDIR/prefix/share/zsh/site-functions|/a" ]
}

@test "homebrew/path.zsh: leaves fpath unchanged when site-functions does not exist" {
  mkdir -p "$BATS_TEST_TMPDIR/empty-prefix"
  run env HOMEBREW_PREFIX="$BATS_TEST_TMPDIR/empty-prefix" zsh -f -c 'fpath=(/a /b); . "$1"; print -r -- "$fpath"' _ "$REPO/src/topics/homebrew/path.zsh"
  [ "$status" -eq 0 ]
  [ "$output" = "/a /b" ]
}

@test "system/path.zsh: puts DOTFILES/src/functions on fpath" {
  run env DOTFILES="$REPO" zsh -f -c 'fpath=(/a); . "$1"; print -r -- "${fpath[1]}"' _ "$REPO/src/topics/system/path.zsh"
  [ "$status" -eq 0 ]
  [ "$output" = "$REPO/src/functions" ]
}

@test "docker/path.zsh: does not touch fpath when OrbStack completions are absent" {
  [ ! -d /Applications/OrbStack.app/Contents/Resources/completions/zsh ] || skip "OrbStack installed"
  run zsh -f -c 'fpath=(/a); . "$1"; print -r -- "$fpath"' _ "$REPO/src/topics/docker/path.zsh"
  [ "$output" = "/a" ]
}

@test "functions: the old third-party _brew completion is gone" {
  [ ! -e "$REPO/src/functions/_brew" ]
}
