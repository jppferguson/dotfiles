#!/usr/bin/env bats
#
# Covers `dot doctor` (src/script/doctor) against fixture HOME and DOTFILES
# trees. The PATH holds only the core tools the script itself uses, so brew,
# gh, shellcheck and zsh are "missing" and must degrade to a warn.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  FX_DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  FX_HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$FX_DOTFILES/src/script" "$FX_DOTFILES/src/functions" "$FX_DOTFILES/src/topics" "$FX_HOME"
  cp "$REPO/src/script/doctor" "$FX_DOTFILES/src/script/doctor"
  cp "$REPO/src/functions/general" "$FX_DOTFILES/src/functions/general"

  CORE_PATH="$BATS_TEST_TMPDIR/core"
  mkdir -p "$CORE_PATH"
  local tool
  for tool in bash cat date dirname basename find git grep head kill readlink realpath sed sleep sort tail tput tr uniq wc; do
    ln -sf "$(command -v "$tool")" "$CORE_PATH/$tool"
  done
}

# A topic file linked correctly into the fixture HOME
add_linked() {
  local topic=$1 name=$2
  mkdir -p "$FX_DOTFILES/src/topics/$topic"
  echo "content" > "$FX_DOTFILES/src/topics/$topic/$name.symlink"
  ln -s "$FX_DOTFILES/src/topics/$topic/$name.symlink" "$FX_HOME/.$name"
}

doctor() {
  run env -i HOME="$FX_HOME" DOTFILES="$FX_DOTFILES" PATH="${DOCTOR_PATH:-$CORE_PATH}" TERM=dumb \
    "$CORE_PATH/bash" "$FX_DOTFILES/src/script/doctor"
}

# Everything under the fixture: paths, link targets and file checksums
snapshot() {
  (
    cd "$BATS_TEST_TMPDIR" || exit 1
    find . -print | sort
    find . -type l -exec readlink {} \;
    find . -type f -exec cksum {} +
  )
}

@test "doctor: prints one line per check and a summary, exit 0 with only ok and warn" {
  add_linked topicone name
  doctor
  [ "$status" -eq 0 ]
  for check in symlinks claude-status installer-cruft duplicate-targets brew-bundle shellcheck-bats git-status workflows completions prune; do
    [ "$(grep -cE "^(ok|warn|fail) +$check " <<< "$output")" -eq 1 ]
  done
  [[ "$output" == *" ok, "*" warn, 0 fail"* ]]
}

@test "doctor: a dangling \$HOME link into the repo fails and names it" {
  add_linked topicone name
  ln -s "$FX_DOTFILES/src/topics/gone/old.symlink" "$FX_HOME/.old"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail symlinks"* ]]
  [[ "$output" == *"dangling link $FX_HOME/.old"* ]]
  [[ "$output" == *"warn prune"* ]]
}

@test "doctor: a dangling link at the mapped path of a current *.symlink fails" {
  add_linked topicone name
  rm "$FX_DOTFILES/src/topics/topicone/name.symlink"
  mkdir -p "$FX_DOTFILES/src/topics/topictwo"
  echo x > "$FX_DOTFILES/src/topics/topictwo/other.symlink"
  ln -s "$FX_DOTFILES/src/topics/topictwo/other.symlink" "$FX_HOME/.other"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"dangling link $FX_HOME/.name"* ]]
}

@test "doctor: a link holding a double slash counts as linked, one to another file does not" {
  add_linked topicone name
  ln -sfn "$FX_DOTFILES//src/topics/topicone/name.symlink" "$FX_HOME/.name"
  doctor
  [[ "$output" == *"ok   symlinks"* ]]

  echo other > "$FX_HOME/other"
  ln -sfn "$FX_HOME/other" "$FX_HOME/.name"
  doctor
  [[ "$output" == *"$FX_HOME/.name points at $FX_HOME/other"* ]]
}

@test "doctor: a real file where a symlink is expected fails" {
  add_linked topicone name
  rm "$FX_HOME/.name"
  echo "plain file" > "$FX_HOME/.name"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail symlinks"* ]]
  [[ "$output" == *"$FX_HOME/.name is a real file"* ]]
}

@test "doctor: a missing link fails" {
  add_linked topicone name
  rm "$FX_HOME/.name"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"$FX_HOME/.name is missing"* ]]
}

@test "doctor: a herdr config that is a real file fails" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/src/topics/herdr" "$FX_HOME/.config/herdr"
  echo a > "$FX_DOTFILES/src/topics/herdr/config.toml"
  echo b > "$FX_HOME/.config/herdr/config.toml"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"$FX_HOME/.config/herdr/config.toml is a real file"* ]]
}

@test "doctor: an rc file with installer cruft fails" {
  add_linked topicone name
  printf '%s\n' 'export A=1' '# Added by Antigravity' 'export PATH="$PATH:/opt/x"' > "$FX_HOME/.zshrc"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail installer-cruft"* ]]
  [[ "$output" == *".zshrc:2:# Added by Antigravity"* ]]
}

@test "doctor: an absolute /Users/ path in an rc file fails, even through a symlinked rc" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/src/topics/zsh"
  echo 'source /Users/someone/thing.zsh' > "$FX_DOTFILES/src/topics/zsh/zshrc.symlink"
  ln -s "$FX_DOTFILES/src/topics/zsh/zshrc.symlink" "$FX_HOME/.zshrc"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail installer-cruft"* ]]
  [ "$(grep -c '/Users/someone' <<< "$output")" -eq 1 ]
}

@test "doctor: two topics claiming one \$HOME path fail" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/src/topics/topictwo"
  echo y > "$FX_DOTFILES/src/topics/topictwo/name.symlink"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail duplicate-targets"* ]]
  [[ "$output" == *"$FX_HOME/.name:"* ]]
  [[ "$output" == *"src/topics/topictwo/name.symlink"* ]]
}

@test "doctor: missing brew, gh, shellcheck and zsh warn instead of aborting" {
  add_linked topicone name
  doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"warn brew-bundle"*"brew is not installed"* ]]
  [[ "$output" == *"warn shellcheck-bats"*"shellcheck is not installed"* ]]
  [[ "$output" == *"warn completions"*"zsh is not installed"* ]]
  mkdir -p "$FX_DOTFILES/.github/workflows"
  printf 'on:\n  schedule:\n    - cron: "0 6 1 * *"\n' > "$FX_DOTFILES/.github/workflows/sched.yml"
  doctor
  [[ "$output" == *"warn workflows"*"gh is not installed"* ]]
}

@test "doctor: a scheduled workflow whose last run failed is a fail, via gh" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/.github/workflows" "$BATS_TEST_TMPDIR/stubs"
  printf 'on:\n  schedule:\n    - cron: "0 6 1 * *"\n' > "$FX_DOTFILES/.github/workflows/sched.yml"
  printf 'on: push\n' > "$FX_DOTFILES/.github/workflows/other.yml"
  printf '#!/bin/sh\necho failure\n' > "$BATS_TEST_TMPDIR/stubs/gh"
  chmod +x "$BATS_TEST_TMPDIR/stubs/gh"
  DOCTOR_PATH="$BATS_TEST_TMPDIR/stubs:$CORE_PATH" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail workflows"* ]]
  [[ "$output" == *"sched.yml: failure"* ]]
  [[ "$output" != *"other.yml"* ]]
}

@test "doctor: a gh that errors (offline) is a warn" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/.github/workflows" "$BATS_TEST_TMPDIR/stubs"
  printf 'on:\n  schedule:\n    - cron: "0 6 1 * *"\n' > "$FX_DOTFILES/.github/workflows/sched.yml"
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/stubs/gh"
  chmod +x "$BATS_TEST_TMPDIR/stubs/gh"
  DOCTOR_PATH="$BATS_TEST_TMPDIR/stubs:$CORE_PATH" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"warn workflows"* ]]
}

@test "doctor: shellcheck warnings in the repo scripts fail" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/src/bin" "$BATS_TEST_TMPDIR/stubs"
  echo 'echo hi' > "$FX_DOTFILES/src/bin/tool"
  printf '#!/bin/sh\necho "src/bin/tool:1:1: warning: unused [SC2034]"\n' > "$BATS_TEST_TMPDIR/stubs/shellcheck"
  chmod +x "$BATS_TEST_TMPDIR/stubs/shellcheck"
  DOCTOR_PATH="$BATS_TEST_TMPDIR/stubs:$CORE_PATH" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail shellcheck-bats"*"1 shellcheck warning(s)"* ]]
}

@test "doctor: reports the exit status of dot claude status" {
  add_linked topicone name
  mkdir -p "$FX_DOTFILES/src/bin"
  printf '#!/bin/sh\necho "  drift   /x (real file, not a symlink)"\nexit 1\n' > "$FX_DOTFILES/src/bin/dot"
  chmod +x "$FX_DOTFILES/src/bin/dot"
  doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"fail claude-status"* ]]
  [[ "$output" == *"drift   /x"* ]]
}

@test "doctor: is strictly read-only, even when every check fails" {
  add_linked topicone name
  ln -s "$FX_DOTFILES/src/topics/gone/old.symlink" "$FX_HOME/.old"
  echo 'plain' > "$FX_HOME/.plain"
  mkdir -p "$FX_DOTFILES/src/topics/topictwo"
  echo y > "$FX_DOTFILES/src/topics/topictwo/name.symlink"
  echo '# Added by x' > "$FX_HOME/.zshrc"
  before=$(snapshot)
  doctor
  [ "$status" -eq 1 ]
  after=$(snapshot)
  [ "$before" = "$after" ]
}

@test "dot doctor: is wired into dot and listed in its help" {
  run env -u DOTFILES -u TERM bash "$REPO/src/bin/dot" help
  [[ "$output" == *"doctor"* ]]
  run env -u DOTFILES -u TERM bash "$REPO/src/bin/dot" completion
  [[ "$output" == *" doctor "* ]]
}
