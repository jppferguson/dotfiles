#!/usr/bin/env bats
#
# Covers src/topics/hammerspoon2/install.sh with brew stubbed on PATH, so
# nothing is installed. Whether the app is "installed" is driven by the stub's
# `list` exit status. The JavaScript config has its own tests in
# test/hammerspoon2, run by `dot validate js`.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export DOTFILES="$REPO"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/brew" <<'STUB'
#!/bin/sh
echo "brew $*" >> "$BATS_TEST_TMPDIR/brew.log"
[ "$1" = list ] && exit "${BREW_LIST_STATUS:-1}"
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/brew"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "hammerspoon2 install.sh: does not brew install when the cask is already installed" {
  BREW_LIST_STATUS=0 run bash "$REPO/src/topics/hammerspoon2/install.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Hammerspoon 2 is already installed"* ]]
  ! grep -q "brew install" "$BATS_TEST_TMPDIR/brew.log"
}

@test "hammerspoon2 install.sh: trusts only the cask, then installs it" {
  [ ! -d "/Applications/Hammerspoon 2.app" ] || skip "Hammerspoon 2.app is installed on this machine"
  BREW_LIST_STATUS=1 run bash "$REPO/src/topics/hammerspoon2/install.sh"
  [ "$status" -eq 0 ]
  run grep -E "trust|install" "$BATS_TEST_TMPDIR/brew.log"
  [ "${lines[0]}" = "brew trust --cask hammerspoon/tap/hammerspoon2" ]
  [ "${lines[1]}" = "brew install --cask hammerspoon/tap/hammerspoon2" ]
}
