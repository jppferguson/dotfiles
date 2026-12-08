#!/usr/bin/env bats
#
# Covers src/topics/private-backup: backup.sh against a fixture HOME, a working
# clone and a local bare "remote", and render-plist.sh/install.sh/update.sh with
# launchctl stubbed on PATH, so the real private repo, GitHub and LaunchAgents
# are never touched.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  TOPIC="$DOTFILES/src/topics/private-backup"
  mkdir -p "$HOME" "$TOPIC" "$DOTFILES/src/functions"
  cp "$REPO/src/functions/general" "$DOTFILES/src/functions/general"
  cp "$REPO"/src/topics/private-backup/* "$TOPIC/"

  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  git config --global user.name "Test"
  git config --global user.email "test@example.com"
  git config --global init.defaultBranch main

  REMOTE="$BATS_TEST_TMPDIR/remote.git"
  git init -q --bare "$REMOTE"
  export PRIVATE_BACKUP_REMOTE="$REMOTE"
  export PRIVATE_BACKUP_DIR="$BATS_TEST_TMPDIR/private"
  export PRIVATE_BACKUP_MACHINE="work-mac"
  export PRIVATE_BACKUP_PATHS="$BATS_TEST_TMPDIR/paths.txt"
  printf '%s\n' '# comment' '' 'Library/App Support/app/config.json' '.toolrc' > "$PRIVATE_BACKUP_PATHS"

  CONFIG="$HOME/Library/App Support/app/config.json"
  mkdir -p "$(dirname "$CONFIG")"
  echo '{"token": "secret"}' > "$CONFIG"
  BACKED_UP="machines/work-mac/Library/App Support/app/config.json"

  # launchctl stub: records each call; print succeeds unless AGENT_LOADED=false
  LAUNCHCTL_LOG="$BATS_TEST_TMPDIR/launchctl.log"
  export LAUNCHCTL_LOG
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/launchctl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$LAUNCHCTL_LOG"
[ "$1" != print ] || [ "${AGENT_LOADED:-true}" = true ]
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/launchctl"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  PLIST="$HOME/Library/LaunchAgents/com.jppferguson.private-backup.plist"
}

clone_private() {
  git clone -q "$REMOTE" "$PRIVATE_BACKUP_DIR" 2>/dev/null
}

remote_show() {
  git --git-dir="$REMOTE" show "main:$1"
}

@test "backup: copies listed files under machines/<machine>, commits and pushes" {
  clone_private

  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  [ "$(remote_show "$BACKED_UP")" = '{"token": "secret"}' ]
  [ "$(git --git-dir="$REMOTE" log -1 --format=%s main)" = "Back up config.json on work-mac" ]
  assert_contains "committed config.json"
  assert_contains "pushed to origin/main"
}

@test "backup: skips missing files and makes no commit when nothing changed" {
  clone_private
  bash "$TOPIC/backup.sh" >/dev/null

  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$PRIVATE_BACKUP_DIR/machines/work-mac/.toolrc" ]
  [ "$(git -C "$PRIVATE_BACKUP_DIR" rev-list --count HEAD)" -eq 1 ]
}

@test "backup: commits an emptied file, keeping the previous version in history" {
  clone_private
  bash "$TOPIC/backup.sh" >/dev/null
  : > "$CONFIG"

  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  [ -z "$(remote_show "$BACKED_UP")" ]
  [ "$(git --git-dir="$REMOTE" show "main~1:$BACKED_UP")" = '{"token": "secret"}' ]
}

@test "backup: rebases over another machine's commits before pushing" {
  clone_private
  git clone -q "$REMOTE" "$BATS_TEST_TMPDIR/other" 2>/dev/null
  mkdir -p "$BATS_TEST_TMPDIR/other/machines/home-mac"
  echo other > "$BATS_TEST_TMPDIR/other/machines/home-mac/file"
  git -C "$BATS_TEST_TMPDIR/other" add -A
  git -C "$BATS_TEST_TMPDIR/other" commit -qm "Other machine"
  git -C "$BATS_TEST_TMPDIR/other" push -q origin main

  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  [ "$(remote_show machines/home-mac/file)" = other ]
  [ "$(remote_show "$BACKED_UP")" = '{"token": "secret"}' ]
}

@test "backup: a failed push keeps the commit and is retried on the next run" {
  clone_private
  mv "$REMOTE" "$REMOTE.away"

  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  assert_contains "push failed, will retry on the next run"
  [ "$(git -C "$PRIVATE_BACKUP_DIR" rev-list --count HEAD)" -eq 1 ]

  mv "$REMOTE.away" "$REMOTE"
  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  assert_contains "pushed to origin/main"
  [ "$(remote_show "$BACKED_UP")" = '{"token": "secret"}' ]
}

@test "backup: ignores global hooks that would reject the secrets" {
  clone_private
  mkdir -p "$BATS_TEST_TMPDIR/hooks"
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/hooks/pre-commit"
  cp "$BATS_TEST_TMPDIR/hooks/pre-commit" "$BATS_TEST_TMPDIR/hooks/pre-push"
  chmod +x "$BATS_TEST_TMPDIR/hooks/"*
  git config --global core.hooksPath "$BATS_TEST_TMPDIR/hooks"

  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 0 ]
  [ "$(remote_show "$BACKED_UP")" = '{"token": "secret"}' ]
}

@test "backup: fails when the private repo has not been cloned" {
  run bash "$TOPIC/backup.sh"
  [ "$status" -eq 1 ]
  assert_contains "run dot install private-backup"
}

@test "render-plist: watches each listed file, XML-escaped, and logs under ~/Library/Logs" {
  printf '%s\n' '# comment' 'a & b/config.json' '' '.toolrc' > "$TOPIC/paths.txt"

  run bash "$TOPIC/render-plist.sh"
  [ "$status" -eq 0 ]
  assert_contains "<string>$DOTFILES/src/topics/private-backup/backup.sh</string>"
  assert_contains "        <string>$HOME/a &amp; b/config.json</string>"
  assert_contains "        <string>$HOME/.toolrc</string>"
  assert_contains "<string>$HOME/Library/Logs/private-backup.log</string>"
  refute_contains "comment"
  refute_contains "__"
}

@test "install: clones the private repo once and loads the agent, idempotently" {
  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ -d "$PRIVATE_BACKUP_DIR/.git" ]
  [ "$(git -C "$PRIVATE_BACKUP_DIR" config --get-all credential.helper | tail -1)" = '!gh auth git-credential' ]
  [ "$(cat "$PLIST")" = "$(bash "$TOPIC/render-plist.sh")" ]
  [ "$(cat "$LAUNCHCTL_LOG")" = "bootout gui/$(id -u) $PLIST
bootstrap gui/$(id -u) $PLIST" ]

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  assert_contains "Private repo already at $PRIVATE_BACKUP_DIR"
  [ "$(grep -c bootstrap "$LAUNCHCTL_LOG")" -eq 2 ]
  [ ! -e "$PLIST.tmp" ]
}

@test "install: stops before touching launchd when the clone fails" {
  export PRIVATE_BACKUP_REMOTE="$BATS_TEST_TMPDIR/missing.git"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 1 ]
  [ ! -e "$PLIST" ]
  [ ! -s "$LAUNCHCTL_LOG" ]
}

@test "update: leaves a current, loaded agent alone and reinstalls on drift" {
  bash "$TOPIC/install.sh" >/dev/null
  : > "$LAUNCHCTL_LOG"

  run bash "$TOPIC/update.sh"
  [ "$status" -eq 0 ]
  assert_contains "private-backup LaunchAgent is current"
  [ "$(cat "$LAUNCHCTL_LOG")" = "print gui/$(id -u)/com.jppferguson.private-backup" ]

  echo ".newrc" >> "$TOPIC/paths.txt"
  run bash "$TOPIC/update.sh"
  [ "$status" -eq 0 ]
  grep -q bootstrap "$LAUNCHCTL_LOG"
  grep -q "$HOME/.newrc" "$PLIST"
}

# Plain [ ] so a failed match trips errexit (bash 3.2 ignores a failed [[ ]])
assert_contains () {
  [ "${output#*"$1"}" != "$output" ] || { echo "expected output to contain: $1"; echo "$output"; return 1; }
}

refute_contains () {
  [ "${output#*"$1"}" = "$output" ] || { echo "expected output not to contain: $1"; echo "$output"; return 1; }
}
