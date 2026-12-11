#!/usr/bin/env bats
#
# Covers src/bin/git-nuke in a throwaway repository with a local bare remote
# whose default branch is deliberately not main or master.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
NUKE="$REPO/src/bin/git-nuke"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  export GIT_CONFIG_SYSTEM=/dev/null
  mkdir -p "$HOME"
  printf '[user]\n  name = test\n  email = test@example.com\n' > "$GIT_CONFIG_GLOBAL"

  REMOTE="$BATS_TEST_TMPDIR/remote.git"
  git init -q --bare -b trunk "$REMOTE"
  git init -q -b trunk "$BATS_TEST_TMPDIR/work"
  cd "$BATS_TEST_TMPDIR/work"
  git remote add origin "$REMOTE"
  echo base > file.txt
  git add file.txt
  git commit -q -m base
  git push -q origin trunk
  git remote set-head origin trunk
  for name in feature other; do
    git branch "$name"
    git push -q origin "$name"
  done
}

remote_branches() {
  git -C "$REMOTE" for-each-ref --format='%(refname:short)' refs/heads
}

@test "git-nuke: no argument prints usage, exits non-zero and leaves the remote alone" {
  before="$(remote_branches)"
  run "$NUKE"
  [ "$status" -ne 0 ]
  [[ "$output" == *"usage: git nuke <branch>"* ]]
  [ "$(remote_branches)" = "$before" ]
}

@test "git-nuke: an empty argument prints usage, exits non-zero and leaves the remote alone" {
  before="$(remote_branches)"
  run "$NUKE" ""
  [ "$status" -ne 0 ]
  [[ "$output" == *"usage: git nuke <branch>"* ]]
  [ "$(remote_branches)" = "$before" ]
}

@test "git-nuke: more than one argument prints usage and leaves the remote alone" {
  before="$(remote_branches)"
  run "$NUKE" feature other
  [ "$status" -ne 0 ]
  [[ "$output" == *"usage: git nuke <branch>"* ]]
  [ "$(remote_branches)" = "$before" ]
}

@test "git-nuke: deletes the branch locally and on the remote" {
  run "$NUKE" feature
  [ "$status" -eq 0 ]
  run git show-ref --verify --quiet refs/heads/feature
  [ "$status" -ne 0 ]
  [[ "$(remote_branches)" != *feature* ]]
  [[ "$(remote_branches)" == *other* ]]
}

@test "git-nuke: refuses the checked-out branch" {
  git checkout -q feature
  run "$NUKE" feature
  [ "$status" -ne 0 ]
  [[ "$output" == *"checked-out branch"* ]]
  git show-ref --verify --quiet refs/heads/feature
  [[ "$(remote_branches)" == *feature* ]]
}

@test "git-nuke: refuses the remote's default branch even when another branch is checked out" {
  git checkout -q feature
  run "$NUKE" trunk
  [ "$status" -ne 0 ]
  [[ "$output" == *"default branch"* ]]
  git show-ref --verify --quiet refs/heads/trunk
  [[ "$(remote_branches)" == *trunk* ]]
}

@test "git-nuke: still deletes a branch that only exists on the remote" {
  git branch -D other
  run "$NUKE" other
  [ "$status" -eq 0 ]
  [[ "$(remote_branches)" != *other* ]]
}

@test "git-nuke: does not touch the remote when the local delete fails" {
  git worktree add -q "$BATS_TEST_TMPDIR/elsewhere" feature
  run "$NUKE" feature
  [ "$status" -ne 0 ]
  [[ "$(remote_branches)" == *feature* ]]
}
