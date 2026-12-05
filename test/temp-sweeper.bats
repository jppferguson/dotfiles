#!/usr/bin/env bats
#
# Covers src/topics/temp-sweeper: sweep.sh against fixture temp roots with
# fresh and stale mtimes, and install.sh/update.sh against a fixture HOME with
# launchctl stubbed on PATH, so the real temp dirs and LaunchAgents are never
# touched.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SWEEP="$REPO/src/topics/temp-sweeper/sweep.sh"

setup() {
  SYS_TMP="$BATS_TEST_TMPDIR/private-tmp"
  USER_TMP="$BATS_TEST_TMPDIR/user-tmp"
  OUTSIDE="$BATS_TEST_TMPDIR/outside"
  mkdir -p "$SYS_TMP" "$USER_TMP" "$OUTSIDE"
  export TEMP_SWEEPER_SYSTEM_TMP="$SYS_TMP"
  # Trailing slash, as getconf DARWIN_USER_TEMP_DIR returns it
  export TEMP_SWEEPER_USER_TMP="$USER_TMP/"
}

# Sets the mtime of an entry and everything inside it to $2 hours ago
age_hours() {
  local epoch stamp
  epoch=$(( $(date +%s) - $2 * 3600 ))
  stamp=$(date -u -d "@$epoch" +%Y%m%d%H%M.%S 2>/dev/null || date -u -r "$epoch" +%Y%m%d%H%M.%S)
  find "$1" -exec env TZ=UTC touch -h -t "$stamp" {} +
}

# A Vitest-style build dir: $1/$2 holding a $3 subdirectory with a file in it
make_build_dir() {
  mkdir -p "$1/$2/$3"
  echo "bundle" > "$1/$2/$3/index.js"
}

nanoid=V1StGXR8_Z5jdHi6B-myT
nanoid2=abcdefghijklmnopqrstu

@test "sweep: removes stale nanoid dirs holding client/ or ssr/ in both roots" {
  make_build_dir "$SYS_TMP" "$nanoid" client
  make_build_dir "$USER_TMP" "$nanoid2" ssr
  age_hours "$SYS_TMP/$nanoid" 7
  age_hours "$USER_TMP/$nanoid2" 7

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ ! -e "$SYS_TMP/$nanoid" ]
  [ ! -e "$USER_TMP/$nanoid2" ]
  assert_contains "removed $SYS_TMP/$nanoid ("
  assert_contains "removed $USER_TMP/$nanoid2 ("
  assert_contains "removed 2 entries, freed "
  assert_contains " bytes"
}

@test "sweep: keeps a nanoid dir inside the 6 hour threshold" {
  make_build_dir "$SYS_TMP" "$nanoid" client
  age_hours "$SYS_TMP/$nanoid" 5

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ -d "$SYS_TMP/$nanoid/client" ]
  assert_contains "removed 0 entries"
}

@test "sweep: keeps a stale nanoid dir when a file deep inside is still being written" {
  make_build_dir "$SYS_TMP" "$nanoid" client
  mkdir -p "$SYS_TMP/$nanoid/client/assets"
  age_hours "$SYS_TMP/$nanoid" 48
  echo "still running" > "$SYS_TMP/$nanoid/client/assets/chunk.js"

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ -f "$SYS_TMP/$nanoid/client/assets/chunk.js" ]
}

@test "sweep: leaves stale dirs that do not match the documented patterns" {
  mkdir -p "$SYS_TMP/$nanoid/other"                     # nanoid name, no client/ or ssr/
  make_build_dir "$SYS_TMP" abcdefghijklmnopqrst client  # 20 characters
  make_build_dir "$SYS_TMP" abcdefghijklmnopqrstuv ssr   # 22 characters
  make_build_dir "$SYS_TMP" 'abcdefghij.lmnopqrstu' client
  echo x > "$SYS_TMP/$nanoid2"                           # a file, not a dir
  mkdir -p "$SYS_TMP/com.apple.launchd.XyZ" "$USER_TMP/unrelated-dir" "$USER_TMP/node-compile-cache-old"
  echo x > "$USER_TMP/wdx-not-a-fixture"
  age_hours "$SYS_TMP" 100
  age_hours "$USER_TMP" 100

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ -d "$SYS_TMP/$nanoid/other" ]
  [ -d "$SYS_TMP/abcdefghijklmnopqrst/client" ]
  [ -d "$SYS_TMP/abcdefghijklmnopqrstuv/ssr" ]
  [ -d "$SYS_TMP/abcdefghij.lmnopqrstu/client" ]
  [ -f "$SYS_TMP/$nanoid2" ]
  [ -d "$SYS_TMP/com.apple.launchd.XyZ" ]
  [ -d "$USER_TMP/unrelated-dir" ]
  [ -d "$USER_TMP/node-compile-cache-old" ]
  [ -f "$USER_TMP/wdx-not-a-fixture" ]
  assert_contains "removed 0 entries"
}

@test "sweep: removes node-compile-cache idle for a day in both roots, keeps a fresh small one" {
  mkdir -p "$SYS_TMP/node-compile-cache/v24" "$USER_TMP/node-compile-cache/v24"
  echo x > "$SYS_TMP/node-compile-cache/v24/entry"
  echo x > "$USER_TMP/node-compile-cache/v24/entry"
  age_hours "$SYS_TMP/node-compile-cache" 25
  age_hours "$USER_TMP/node-compile-cache" 23

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ ! -e "$SYS_TMP/node-compile-cache" ]
  [ -f "$USER_TMP/node-compile-cache/v24/entry" ]
}

@test "sweep: removes a fresh node-compile-cache over the size cap" {
  mkdir -p "$USER_TMP/node-compile-cache"
  dd if=/dev/zero of="$USER_TMP/node-compile-cache/blob" bs=1024 count=64 2>/dev/null

  TEMP_SWEEPER_CACHE_MAX_KB=16 run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ ! -e "$USER_TMP/node-compile-cache" ]
}

@test "sweep: removes fixture-prefixed entries idle for 2 days from the user temp dir only" {
  local prefix
  for prefix in wd- watchdog- doc-counts- swap-rate-streak- caddy-host- strip-build-; do
    mkdir -p "$USER_TMP/${prefix}stale/sub"
    echo x > "$USER_TMP/${prefix}stale-file"
    mkdir -p "$SYS_TMP/${prefix}stale"
  done
  mkdir -p "$USER_TMP/wd-fresh"
  age_hours "$USER_TMP" 49
  age_hours "$SYS_TMP" 49
  age_hours "$USER_TMP/wd-fresh" 47

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  for prefix in wd- watchdog- doc-counts- swap-rate-streak- caddy-host- strip-build-; do
    [ ! -e "$USER_TMP/${prefix}stale" ]
    [ ! -e "$USER_TMP/${prefix}stale-file" ]
    [ -d "$SYS_TMP/${prefix}stale" ]
  done
  [ -d "$USER_TMP/wd-fresh" ]
  assert_contains "removed 12 entries"
}

@test "sweep: never follows symlinks out of the temp roots" {
  make_build_dir "$OUTSIDE" "$nanoid" client
  mkdir -p "$OUTSIDE/keep"
  echo precious > "$OUTSIDE/keep/file"
  ln -s "$OUTSIDE/$nanoid" "$SYS_TMP/$nanoid"
  ln -s "$OUTSIDE/keep" "$USER_TMP/wd-link"
  # A sweepable dir whose client/ is a symlink does not qualify
  mkdir -p "$SYS_TMP/$nanoid2"
  ln -s "$OUTSIDE/keep" "$SYS_TMP/$nanoid2/client"
  # A sweepable dir containing a link out: the dir goes, the target stays
  make_build_dir "$USER_TMP" "$nanoid" ssr
  ln -s "$OUTSIDE/keep" "$USER_TMP/$nanoid/ssr/escape"
  age_hours "$OUTSIDE" 100
  age_hours "$SYS_TMP" 100
  age_hours "$USER_TMP" 100

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ -L "$SYS_TMP/$nanoid" ]
  [ -L "$USER_TMP/wd-link" ]
  [ -d "$SYS_TMP/$nanoid2" ]
  [ ! -e "$USER_TMP/$nanoid" ]
  [ -d "$OUTSIDE/$nanoid/client" ]
  [ "$(cat "$OUTSIDE/keep/file")" = precious ]
  assert_contains "removed 1 entries"
}

@test "sweep: --dry-run reports what it would remove and the bytes, and removes nothing" {
  make_build_dir "$SYS_TMP" "$nanoid" client
  dd if=/dev/zero of="$SYS_TMP/$nanoid/client/big.js" bs=1024 count=64 2>/dev/null
  age_hours "$SYS_TMP/$nanoid" 7

  run bash "$SWEEP" --dry-run
  [ "$status" -eq 0 ]
  [ -f "$SYS_TMP/$nanoid/client/big.js" ]
  assert_contains "would remove $SYS_TMP/$nanoid ("
  assert_contains " bytes, "
  assert_contains "dry run: would remove 1 entries, freeing "
  assert_contains " bytes"
  refute_contains "removed $SYS_TMP"
}

@test "sweep: removes .com.openai.codex* entries idle for a day from the user temp dir only" {
  mkdir -p "$USER_TMP/.com.openai.codex.stale-dir/sub"
  echo x > "$USER_TMP/.com.openai.codex.stale-dir/sub/file"
  echo x > "$USER_TMP/.com.openai.codexStaleFile"
  echo x > "$USER_TMP/.com.openai.codex.fresh"
  mkdir -p "$SYS_TMP/.com.openai.codex.stale"
  mkdir -p "$USER_TMP/.com.openai.chatgpt" "$USER_TMP/.hidden"
  age_hours "$USER_TMP" 25
  age_hours "$SYS_TMP" 25
  age_hours "$USER_TMP/.com.openai.codex.fresh" 23

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  [ ! -e "$USER_TMP/.com.openai.codex.stale-dir" ]
  [ ! -e "$USER_TMP/.com.openai.codexStaleFile" ]
  [ -f "$USER_TMP/.com.openai.codex.fresh" ]
  [ -d "$SYS_TMP/.com.openai.codex.stale" ]
  [ -d "$USER_TMP/.com.openai.chatgpt" ]
  [ -d "$USER_TMP/.hidden" ]
  assert_contains "removed $USER_TMP/.com.openai.codex.stale-dir ("
  assert_contains "removed $USER_TMP/.com.openai.codexStaleFile ("
  assert_contains "removed 2 entries, freed "
}

@test "sweep: removes rela-registry, zeb_def_ipc_ and playwright profile entries idle for a day in both roots" {
  local root name
  for root in "$SYS_TMP" "$USER_TMP"; do
    mkdir -p "$root/rela-registry-abc123/sub" "$root/playwright_chromiumdev_profile-XyZ/Default"
    echo x > "$root/zeb_def_ipc_4242"
    mkdir -p "$root/rela-registry-fresh"
    # Near misses on each prefix
    mkdir -p "$root/rela-regist" "$root/zed_ipc_4242" "$root/playwright_firefox_profile-XyZ"
  done
  age_hours "$SYS_TMP" 25
  age_hours "$USER_TMP" 25
  age_hours "$SYS_TMP/rela-registry-fresh" 23
  age_hours "$USER_TMP/rela-registry-fresh" 23

  run bash "$SWEEP"
  [ "$status" -eq 0 ]
  for root in "$SYS_TMP" "$USER_TMP"; do
    for name in rela-registry-abc123 zeb_def_ipc_4242 playwright_chromiumdev_profile-XyZ; do
      [ ! -e "$root/$name" ]
      assert_contains "removed $root/$name ("
    done
    [ -d "$root/rela-registry-fresh" ]
    [ -d "$root/rela-regist" ]
    [ -d "$root/zed_ipc_4242" ]
    [ -d "$root/playwright_firefox_profile-XyZ" ]
  done
  assert_contains "removed 6 entries, freed "
}

@test "sweep: --dry-run lists the new patterns with bytes and removes nothing" {
  mkdir -p "$USER_TMP/.com.openai.codex.run" "$SYS_TMP/playwright_chromiumdev_profile-abc"
  dd if=/dev/zero of="$USER_TMP/.com.openai.codex.run/blob" bs=1024 count=8 2>/dev/null
  echo x > "$SYS_TMP/zeb_def_ipc_1"
  echo x > "$USER_TMP/rela-registry-1"
  age_hours "$USER_TMP" 25
  age_hours "$SYS_TMP" 25

  run bash "$SWEEP" --dry-run
  [ "$status" -eq 0 ]
  [ -f "$USER_TMP/.com.openai.codex.run/blob" ]
  [ -d "$SYS_TMP/playwright_chromiumdev_profile-abc" ]
  [ -f "$SYS_TMP/zeb_def_ipc_1" ]
  [ -f "$USER_TMP/rela-registry-1" ]
  assert_contains "would remove $USER_TMP/.com.openai.codex.run ("
  assert_contains "would remove $SYS_TMP/playwright_chromiumdev_profile-abc ("
  assert_contains "would remove $SYS_TMP/zeb_def_ipc_1 ("
  assert_contains "would remove $USER_TMP/rela-registry-1 ("
  assert_contains "dry run: would remove 4 entries, freeing "
  refute_contains "removed "
}

@test "sweep: rejects unknown arguments" {
  run bash "$SWEEP" --force
  [ "$status" -eq 2 ]
  assert_contains "Usage:"
}

install_fixture() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  TOPIC="$DOTFILES/src/topics/temp-sweeper"
  PLIST="$HOME/Library/LaunchAgents/com.jppferguson.temp-sweeper.plist"
  mkdir -p "$HOME" "$TOPIC" "$DOTFILES/src/functions"
  cp "$REPO/src/functions/general" "$DOTFILES/src/functions/general"
  cp "$REPO"/src/topics/temp-sweeper/* "$TOPIC/"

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
}

@test "render-plist: points at sweep.sh, runs hourly and logs under ~/Library/Logs" {
  install_fixture

  run bash "$TOPIC/render-plist.sh"
  [ "$status" -eq 0 ]
  assert_contains "<string>$DOTFILES/src/topics/temp-sweeper/sweep.sh</string>"
  assert_contains "<key>StartInterval</key>"
  assert_contains "<integer>3600</integer>"
  assert_contains "<string>$HOME/Library/Logs/temp-sweeper.log</string>"
  refute_contains "__"
}

@test "install: renders the plist and boots the agent out and back in, idempotently" {
  install_fixture

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ "$(cat "$PLIST")" = "$(bash "$TOPIC/render-plist.sh")" ]
  [ "$(cat "$LAUNCHCTL_LOG")" = "bootout gui/$(id -u) $PLIST
bootstrap gui/$(id -u) $PLIST" ]

  : > "$LAUNCHCTL_LOG"
  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ "$(cat "$PLIST")" = "$(bash "$TOPIC/render-plist.sh")" ]
  [ "$(grep -c bootstrap "$LAUNCHCTL_LOG")" -eq 1 ]
  [ ! -e "$PLIST.tmp" ]
}

@test "install: leaves the live plist untouched when rendering fails" {
  install_fixture
  mkdir -p "$(dirname "$PLIST")"
  echo "<!-- live -->" > "$PLIST"
  rm "$TOPIC/com.jppferguson.temp-sweeper.plist.template"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 1 ]
  [ "$(cat "$PLIST")" = "<!-- live -->" ]
  [ ! -e "$PLIST.tmp" ]
  [ ! -s "$LAUNCHCTL_LOG" ]
}

@test "update: leaves a current, loaded agent alone" {
  install_fixture
  bash "$TOPIC/install.sh" >/dev/null
  : > "$LAUNCHCTL_LOG"

  run bash "$TOPIC/update.sh"
  [ "$status" -eq 0 ]
  assert_contains "temp-sweeper LaunchAgent is current"
  ! grep -q bootstrap "$LAUNCHCTL_LOG"
}

@test "update: reinstalls when the plist has drifted or the agent is not loaded" {
  install_fixture
  bash "$TOPIC/install.sh" >/dev/null
  echo "<!-- edited -->" >> "$PLIST"
  : > "$LAUNCHCTL_LOG"

  run bash "$TOPIC/update.sh"
  [ "$status" -eq 0 ]
  [ "$(cat "$PLIST")" = "$(bash "$TOPIC/render-plist.sh")" ]
  grep -q bootstrap "$LAUNCHCTL_LOG"

  : > "$LAUNCHCTL_LOG"
  AGENT_LOADED=false run bash "$TOPIC/update.sh"
  [ "$status" -eq 0 ]
  grep -q bootstrap "$LAUNCHCTL_LOG"
}

# Plain [ ] so a failed match trips errexit (bash 3.2 ignores a failed [[ ]])
assert_contains () {
  [ "${output#*"$1"}" != "$output" ] || { echo "expected output to contain: $1"; echo "$output"; return 1; }
}

refute_contains () {
  [ "${output#*"$1"}" = "$output" ] || { echo "expected output not to contain: $1"; echo "$output"; return 1; }
}
