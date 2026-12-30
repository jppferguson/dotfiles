#!/usr/bin/env bats
#
# Covers src/script/brewfile-check with brew stubbed on PATH (records every
# call), so nothing is tapped, trusted or installed for real.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
  BREWFILE="$BATS_TEST_TMPDIR/Brewfile"
  cat > "$BREWFILE" <<'EOF'
tap 'example/tap'
brew "example/tap/trusted-tool", trusted: true
brew 'plain-tool'
cask "trusted-app", trusted: true
cask 'plain-app'
EOF

  cat > "$BATS_TEST_TMPDIR/bin/brew" <<'STUB'
#!/bin/bash
echo "brew $*" >> "$BATS_TEST_TMPDIR/brew.log"
case "$1" in
  bundle)
    case "$4" in
      --tap) echo example/tap ;;
      --formula) printf '%s\n' example/tap/trusted-tool plain-tool ;;
      --cask) printf '%s\n' trusted-app plain-app ;;
    esac ;;
  info)
    name="${@: -1}"
    if [ "$3" = --formula ]; then
      echo "{\"formulae\":[{\"name\":\"${name##*/}\",\"full_name\":\"$name\"}]}"
    else
      echo "{\"casks\":[{\"token\":\"$name\",\"full_token\":\"$name\"}]}"
    fi ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/brew"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "brewfile-check: trusts a trusted formula before brew info for it" {
  run bash "$REPO/src/script/brewfile-check" "$BREWFILE"
  [ "$status" -eq 0 ]
  trust_line=$(grep -nx 'brew trust --formula example/tap/trusted-tool' "$BATS_TEST_TMPDIR/brew.log" | cut -d: -f1)
  info_line=$(grep -n 'brew info .* example/tap/trusted-tool' "$BATS_TEST_TMPDIR/brew.log" | cut -d: -f1)
  [ -n "$trust_line" ]
  [ "$trust_line" -lt "$info_line" ]
}

@test "brewfile-check: trusts a trusted cask with --cask" {
  run bash "$REPO/src/script/brewfile-check" "$BREWFILE"
  [ "$status" -eq 0 ]
  grep -qx 'brew trust --cask trusted-app' "$BATS_TEST_TMPDIR/brew.log"
}

@test "brewfile-check: runs no brew trust for entries not marked trusted" {
  run bash "$REPO/src/script/brewfile-check" "$BREWFILE"
  [ "$status" -eq 0 ]
  [ "$(grep -c '^brew trust' "$BATS_TEST_TMPDIR/brew.log")" -eq 2 ]
  ! grep -q 'brew trust .*plain-' "$BATS_TEST_TMPDIR/brew.log"
}

@test "Brewfile.symlink trusts only macos-defaults and hammerspoon2" {
  run grep -c 'trusted: true' "$REPO/src/topics/homebrew/Brewfile.symlink"
  [ "$output" -eq 2 ]
  grep -q '^brew "dsully/tap/macos-defaults", trusted: true$' "$REPO/src/topics/homebrew/Brewfile.symlink"
  grep -q '^cask "hammerspoon/tap/hammerspoon2", trusted: true$' "$REPO/src/topics/homebrew/Brewfile.symlink"
}
