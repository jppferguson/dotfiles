#!/usr/bin/env bats
#
# Covers the shared gitconfig in src/topics/git/gitconfig.symlink: the modern
# defaults, plus the `p` alias and the branch and tag sort order, run in
# throwaway repos with GIT_CONFIG_GLOBAL pointed at a copy of the shared file.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SHARED_CONFIG="$REPO/src/topics/git/gitconfig.symlink"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  export GIT_CONFIG_SYSTEM=/dev/null
  mkdir -p "$HOME"
  # The shared file includes ~/.gitconfig.local, which the temp HOME lacks, so
  # identity goes in alongside a copy of the shared config
  { printf '[user]\n  name = test\n  email = test@example.com\n[protocol "file"]\n  allow = always\n'; grep -v 'hooksPath' "$SHARED_CONFIG"; } > "$GIT_CONFIG_GLOBAL"
}

@test "shared config sets each modern default" {
  [ "$(git config --file "$SHARED_CONFIG" --get rebase.autoSquash)" = "true" ]
  [ "$(git config --file "$SHARED_CONFIG" --get rebase.updateRefs)" = "true" ]
  [ "$(git config --file "$SHARED_CONFIG" --get commit.verbose)" = "true" ]
  [ "$(git config --file "$SHARED_CONFIG" --get diff.colorMoved)" = "default" ]
  [ "$(git config --file "$SHARED_CONFIG" --get branch.sort)" = "-committerdate" ]
  [ "$(git config --file "$SHARED_CONFIG" --get tag.sort)" = "version:refname" ]
}

@test "p alias does not name a branch" {
  run git config --file "$SHARED_CONFIG" --get alias.p
  [ "$status" -eq 0 ]
  [[ "$output" != *master* ]]
  [[ "$output" != *main* ]]
}

@test "git p moves a submodule to its upstream tip when ahead of the recorded commit" {
  git config --global init.defaultBranch main
  git init -q "$BATS_TEST_TMPDIR/sub-origin"
  git -C "$BATS_TEST_TMPDIR/sub-origin" commit -q --allow-empty -m "sub one"

  git init -q "$BATS_TEST_TMPDIR/super-origin"
  git -C "$BATS_TEST_TMPDIR/super-origin" submodule -q add "$BATS_TEST_TMPDIR/sub-origin" sub
  git -C "$BATS_TEST_TMPDIR/super-origin" commit -q -m "add sub"
  [ "$(git -C "$BATS_TEST_TMPDIR/sub-origin" branch --show-current)" = "main" ]

  git clone -q --recursive "$BATS_TEST_TMPDIR/super-origin" "$BATS_TEST_TMPDIR/clone"
  recorded="$(git -C "$BATS_TEST_TMPDIR/clone" rev-parse HEAD:sub)"

  git -C "$BATS_TEST_TMPDIR/sub-origin" commit -q --allow-empty -m "sub two"
  tip="$(git -C "$BATS_TEST_TMPDIR/sub-origin" rev-parse HEAD)"
  [ "$recorded" != "$tip" ]

  cd "$BATS_TEST_TMPDIR/clone"
  run git p
  [ "$status" -eq 0 ]
  [ "$(git -C sub rev-parse HEAD)" = "$tip" ]
  [ "$(git rev-parse HEAD:sub)" = "$recorded" ]
}

@test "git branch lists newest commit first and git tag sorts by version" {
  git init -q "$BATS_TEST_TMPDIR/fixture"
  cd "$BATS_TEST_TMPDIR/fixture"
  commit_on() {
    GIT_COMMITTER_DATE="$2" GIT_AUTHOR_DATE="$2" git commit -q --allow-empty -m "$1"
  }
  git checkout -q -b main
  commit_on base "2020-01-01T00:00:00"
  git tag v1.9
  git checkout -q -b alpha
  commit_on alpha "2021-01-01T00:00:00"
  git checkout -q main
  git checkout -q -b zulu
  commit_on zulu "2023-01-01T00:00:00"
  git checkout -q main
  git checkout -q -b middle
  commit_on middle "2022-01-01T00:00:00"
  git tag v1.10
  git tag v1.2

  run git branch --format='%(refname:short)'
  [ "$status" -eq 0 ]
  [ "$output" = "zulu
middle
alpha
main" ]

  run git tag
  [ "$status" -eq 0 ]
  [ "$output" = "v1.2
v1.9
v1.10" ]
}
