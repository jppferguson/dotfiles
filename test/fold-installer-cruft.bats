#!/usr/bin/env bats
#
# Covers the fold-installer-cruft skill's helpers against a fixture HOME and
# dotfiles tree, so the real rc files are never read or changed. check-path.sh
# runs a stub zsh, so the PATH it sees is whatever the test prints.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SKILL="$REPO/src/topics/agentrc.symlink/skills/fold-installer-cruft"
RC_NAMES="zshrc zprofile zshenv bash_profile bashrc"
T=$'\t'

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  mkdir -p "$HOME" "$DOTFILES/src/topics/rc" "$DOTFILES/src/topics/kimi-code" "$BATS_TEST_TMPDIR/bin"
  printf '# Kimi Code CLI\nexport PATH="$HOME/.kimi-code/bin:$PATH"\n' > "$DOTFILES/src/topics/kimi-code/path.zsh"
  local name
  for name in $RC_NAMES; do
    printf '# %s\n' "$name" > "$DOTFILES/src/topics/rc/$name.symlink"
    ln -s "$DOTFILES/src/topics/rc/$name.symlink" "$HOME/.$name"
  done
}

append_rc() {
  cat >> "$DOTFILES/src/topics/rc/$1.symlink"
}

sample_blocks() {
  cat <<'EOF'

# Added by Antigravity
export PATH="/Users/someone/.antigravity/antigravity/bin:$PATH"

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
__conda_setup="$('/opt/miniconda3/bin/conda' 'shell.zsh' 'hook' 2> /dev/null)"

eval "$__conda_setup"
# <<< conda initialize <<<

# kimi-code
export PATH="$HOME/.kimi-code/bin:$PATH"

# The following lines have been added by Docker Desktop to enable Docker CLI completions.
fpath=(/Users/someone/.docker/completions $fpath)
EOF
}

@test "scan.sh: finds every signature in each of the five rc files" {
  local name sig
  for name in $RC_NAMES; do sample_blocks | append_rc "$name"; done
  run "$SKILL/scan.sh"
  [ "$status" -eq 0 ]
  [ "$(grep -c '^block' <<< "$output")" -eq 20 ]
  for name in $RC_NAMES; do
    for sig in added-by initialize kimi-code following-lines; do
      grep -qE "^block$T[0-9]+$T$HOME/\.$name$T$DOTFILES/src/topics/rc/$name\.symlink$T[0-9]+-[0-9]+$T$sig\$" <<< "$output"
    done
  done
}

@test "scan.sh: an initialize block runs through blank lines to its closing marker" {
  sample_blocks | append_rc zshrc
  run "$SKILL/scan.sh" "$HOME/.zshrc"
  [ "$status" -eq 0 ]
  grep -qE "^block${T}2$T.*${T}6-11${T}initialize\$" <<< "$output"
  grep -qE "^line${T}2${T}10${T}new${T}eval " <<< "$output"
  grep -qxF "line${T}2${T}11${T}marker${T}# <<< conda initialize <<<" <<< "$output"
}

@test "scan.sh: other blocks end at the first blank line" {
  printf '\n# Added by Foo\nexport PATH="$HOME/.foo/bin:$PATH"\n\nexport EDITOR=vim\n' | append_rc zprofile
  run "$SKILL/scan.sh" "$HOME/.zprofile"
  [ "$status" -eq 0 ]
  grep -qE "^block${T}1$T.*${T}3-4${T}added-by\$" <<< "$output"
  ! grep -q "EDITOR" <<< "$output"
}

@test "scan.sh: marks copies of a topic line, and repeated copies, as duplicates" {
  sample_blocks | append_rc zshrc
  printf '\n# Added by Antigravity\nexport PATH="/Users/someone/.antigravity/antigravity/bin:$PATH"\n' | append_rc bash_profile
  run "$SKILL/scan.sh" "$HOME/.zshrc" "$HOME/.bash_profile"
  [ "$status" -eq 0 ]
  grep -qxF "line${T}3${T}14${T}dup:src/topics/kimi-code/path.zsh:2${T}"'export PATH="$HOME/.kimi-code/bin:$PATH"' <<< "$output"
  grep -qE "^line${T}1${T}4${T}new$T" <<< "$output"
  grep -qF "line${T}5${T}4${T}dup:$DOTFILES/src/topics/rc/zshrc.symlink:4$T" <<< "$output"
}

@test "scan.sh: reports an initialize block with no closing marker instead of proposing it" {
  printf '\n# >>> mamba initialize >>>\nexport MAMBA_ROOT_PREFIX="$HOME/micromamba"\n' | append_rc zshenv
  run "$SKILL/scan.sh" "$HOME/.zshenv"
  [ "$status" -eq 0 ]
  ! grep -q '^block' <<< "$output"
  grep -qF "unknown$T$HOME/.zshenv${T}3${T}initialize block has no closing marker$T" <<< "$output"
}

@test "scan.sh: reports a hardcoded home path outside any block" {
  printf '\nexport PATH="/Users/someone/.mystery/bin:$PATH"\n' | append_rc bashrc
  run "$SKILL/scan.sh" "$HOME/.bashrc"
  [ "$status" -eq 0 ]
  grep -qF "unknown$T$HOME/.bashrc${T}3${T}hardcoded home path with no installer signature$T" <<< "$output"
}

@test "scan.sh: changes no file and leaves the rc links in place" {
  local name before
  for name in $RC_NAMES; do sample_blocks | append_rc "$name"; done
  before="$(cd "$DOTFILES/src/topics/rc" && shasum ./*)"
  run "$SKILL/scan.sh"
  [ "$status" -eq 0 ]
  [ "$(cd "$DOTFILES/src/topics/rc" && shasum ./*)" = "$before" ]
  for name in $RC_NAMES; do [ -L "$HOME/.$name" ]; done
}

# check-path.sh resolves zsh from PATH before clearing the environment, so a
# stub first on PATH stands in for the login shell
stub_zsh() {
  printf '#!/bin/sh\necho "%s"\n%s\n' "$1" "${2:-}" > "$BATS_TEST_TMPDIR/bin/zsh"
  chmod +x "$BATS_TEST_TMPDIR/bin/zsh"
}

check_path() {
  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" "$SKILL/check-path.sh" "$@"
}

@test "check-path.sh: passes when PATH and the links are unchanged, noting duplicates already there" {
  stub_zsh "/a:/b:/a"
  check_path snapshot "$BATS_TEST_TMPDIR/state"
  [ "$status" -eq 0 ]
  check_path compare "$BATS_TEST_TMPDIR/state"
  [ "$status" -eq 0 ]
  grep -q "^note: /a was already duplicated" <<< "$output"
  grep -q "^OK:" <<< "$output"
}

@test "check-path.sh: fails when an entry is lost, tagging directories that no longer exist" {
  stub_zsh "/a:$BATS_TEST_TMPDIR:/gone"
  check_path snapshot "$BATS_TEST_TMPDIR/state"
  stub_zsh "/a"
  check_path compare "$BATS_TEST_TMPDIR/state"
  [ "$status" -eq 1 ]
  grep -q "^FAIL: PATH lost entries" <<< "$output"
  grep -qxF "  $BATS_TEST_TMPDIR" <<< "$output"
  grep -qxF "  /gone (directory does not exist)" <<< "$output"
}

@test "check-path.sh: fails when a duplicate entry is introduced" {
  stub_zsh "/a:/b"
  check_path snapshot "$BATS_TEST_TMPDIR/state"
  stub_zsh "/a:/b:/b"
  check_path compare "$BATS_TEST_TMPDIR/state"
  [ "$status" -eq 1 ]
  grep -qF "FAIL: duplicate PATH entry introduced: /b (1x before, 2x now)" <<< "$output"
}

@test "check-path.sh: fails when the login shell writes errors" {
  stub_zsh "/a"
  check_path snapshot "$BATS_TEST_TMPDIR/state"
  stub_zsh "/a" 'echo "zshrc:12: command not found: oops" >&2'
  check_path compare "$BATS_TEST_TMPDIR/state"
  [ "$status" -eq 1 ]
  grep -q "^FAIL: login shell wrote errors" <<< "$output"
  grep -q "command not found: oops" <<< "$output"
}

@test "check-path.sh: fails when an rc symlink was replaced by a regular file" {
  stub_zsh "/a"
  check_path snapshot "$BATS_TEST_TMPDIR/state"
  rm "$HOME/.zshrc"
  cp "$DOTFILES/src/topics/rc/zshrc.symlink" "$HOME/.zshrc"
  check_path compare "$BATS_TEST_TMPDIR/state"
  [ "$status" -eq 1 ]
  grep -q "^FAIL: rc file links changed" <<< "$output"
  grep -qF "  +$HOME/.zshrc (regular file)" <<< "$output"
}
