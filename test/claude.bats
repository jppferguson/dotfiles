#!/usr/bin/env bats
#
# Covers src/topics/claude/update.sh status/backup against a fixture HOME and
# DOTFILES, with launchctl stubbed on PATH so the real LaunchAgent is never
# queried or touched.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTFILES="$BATS_TEST_TMPDIR/dotfiles"
  TOPIC="$DOTFILES/src/topics/claude"
  AGENTRC="$DOTFILES/src/topics/agentrc.symlink"

  mkdir -p "$HOME/.claude" "$TOPIC/agents" "$AGENTRC/skills/some-skill" "$DOTFILES/src/functions"
  cp "$REPO/src/functions/general" "$DOTFILES/src/functions/general"
  cp "$REPO/src/topics/claude/install.sh" "$REPO/src/topics/claude/update.sh" "$REPO/src/topics/claude/merge-settings.sh" "$REPO/src/topics/claude/render-plist.sh" "$REPO/src/topics/claude/com.jppferguson.claude-settings-sync.plist.template" "$TOPIC/"
  mkdir -p "$TOPIC/hooks" "$HOME/.claude/hooks"
  touch "$TOPIC/statusline.sh" "$AGENTRC/AGENTS.md" "$TOPIC/hooks/session-start-title.sh" "$TOPIC/hooks/user-prompt-title.sh"
  echo '{"model": "opus", "env": {"A": "public"}}' > "$TOPIC/settings.json"
  echo '{"env": {"A": "local", "B": "local"}}' > "$TOPIC/settings.local.json"

  ln -s "$TOPIC/statusline.sh" "$HOME/.claude/statusline.sh"
  ln -s "$TOPIC/agents" "$HOME/.claude/agents"
  ln -s "$AGENTRC/AGENTS.md" "$HOME/.claude/CLAUDE.md"
  ln -s "$TOPIC/hooks/session-start-title.sh" "$HOME/.claude/hooks/session-start-title.sh"
  ln -s "$TOPIC/hooks/user-prompt-title.sh" "$HOME/.claude/hooks/user-prompt-title.sh"
  mkdir -p "$HOME/.claude/skills"
  ln -s "$AGENTRC/skills/some-skill" "$HOME/.claude/skills/some-skill"
  bash "$TOPIC/merge-settings.sh"

  PLIST="$HOME/Library/LaunchAgents/com.jppferguson.claude-settings-sync.plist"
  mkdir -p "$HOME/Library/LaunchAgents"
  bash "$TOPIC/render-plist.sh" > "$PLIST"

  # launchctl stub: `print` succeeds unless AGENT_LOADED=false
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/launchctl" <<'EOF'
#!/usr/bin/env bash
[ "$1" = print ] && [ "${AGENT_LOADED:-true}" = true ]
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/launchctl"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "status: exits 0 when the merge is current and the agent is loaded" {
  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
  assert_contains "ok      $HOME/.claude/settings.json"
  assert_contains "ok      claude-settings-sync LaunchAgent"
}

@test "status: reports stale merge when settings.local.json changed since the last merge" {
  echo '{"env": {"A": "edited"}}' > "$TOPIC/settings.local.json"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "stale merge $HOME/.claude/settings.json"
  refute_contains "real file, not a symlink"
}

@test "status: reports invalid JSON rather than ok when repo and live settings both fail to parse" {
  echo '{"env": ' > "$TOPIC/settings.local.json"
  echo '{"model": ' > "$HOME/.claude/settings.json"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "is not valid JSON"
  refute_contains "ok      $HOME/.claude/settings.json"
}

@test "status: reports a live settings.json that is not valid JSON" {
  echo '{"model": ' > "$HOME/.claude/settings.json"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "invalid $HOME/.claude/settings.json is not valid JSON"
}

@test "status: treats a missing settings.local.json as a merge of settings.json alone" {
  rm "$TOPIC/settings.local.json"
  bash "$TOPIC/merge-settings.sh"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
}

@test "status: reports each linked repo hook as ok" {
  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
  assert_contains "ok      $HOME/.claude/hooks/session-start-title.sh"
  assert_contains "ok      $HOME/.claude/hooks/user-prompt-title.sh"
}

@test "status: reports a missing hook link and exits 1" {
  rm "$HOME/.claude/hooks/session-start-title.sh"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "missing $HOME/.claude/hooks/session-start-title.sh"
}

@test "status: flags a hook replaced by a real file" {
  rm "$HOME/.claude/hooks/user-prompt-title.sh"
  echo "#!/bin/sh" > "$HOME/.claude/hooks/user-prompt-title.sh"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "drift   $HOME/.claude/hooks/user-prompt-title.sh (real file, not a symlink)"
}

@test "status: ignores machine-local hooks that are not in the repo" {
  echo "#!/bin/sh" > "$HOME/.claude/hooks/herdr-agent-state.sh"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
  refute_contains "herdr-agent-state.sh"
}

@test "status: picks up a new repo hook without editing update.sh" {
  touch "$TOPIC/hooks/new-hook.sh"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "missing $HOME/.claude/hooks/new-hook.sh"
}

@test "status: reports the LaunchAgent as not loaded" {
  AGENT_LOADED=false run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "agent not loaded"
  assert_contains "ok      $HOME/.claude/settings.json"
}

@test "status: flags a settings.json symlink, since the live file should be a generated merge" {
  rm "$HOME/.claude/settings.json"
  ln -s "$TOPIC/settings.json" "$HOME/.claude/settings.json"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "drift   $HOME/.claude/settings.json (symlink, expected a generated merge)"
}

@test "status: reports a missing settings.json" {
  rm "$HOME/.claude/settings.json"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "missing $HOME/.claude/settings.json"
}

@test "render-plist: resolves the placeholders to this HOME and DOTFILES" {
  run bash "$TOPIC/render-plist.sh"
  [ "$status" -eq 0 ]
  refute_contains "__HOME__"
  refute_contains "__DOTFILES__"
  assert_contains "<string>$DOTFILES/src/topics/claude/merge-settings.sh</string>"
  assert_contains "<string>$HOME/Library/Logs/claude-settings-sync.log</string>"
}

@test "render-plist: keeps sed and XML metacharacters in HOME and DOTFILES literal" {
  local odd_home="$BATS_TEST_TMPDIR/a&b|c\\d<e>"
  local odd_dotfiles="$BATS_TEST_TMPDIR/x&y|z"
  mkdir -p "$odd_dotfiles/src/topics"
  cp -R "$TOPIC" "$odd_dotfiles/src/topics/claude"

  HOME="$odd_home" run bash "$odd_dotfiles/src/topics/claude/render-plist.sh"
  [ "$status" -eq 0 ]
  refute_contains "__HOME__"
  refute_contains "__DOTFILES__"
  assert_contains "<string>$BATS_TEST_TMPDIR/x&amp;y|z/src/topics/claude/merge-settings.sh</string>"
  assert_contains "<string>$BATS_TEST_TMPDIR/a&amp;b|c\\d&lt;e&gt;/Library/Logs/claude-settings-sync.log</string>"
}

@test "install: leaves the live plist untouched when rendering fails" {
  echo "<!-- live -->" > "$PLIST"
  rm "$TOPIC/com.jppferguson.claude-settings-sync.plist.template"

  run bash "$TOPIC/install.sh"
  [ "$status" -ne 0 ]
  assert_contains "Failed to render $PLIST"
  refute_contains "Claude configuration installed"
  [ "$(cat "$PLIST")" = "<!-- live -->" ]
  [ ! -e "$PLIST.tmp" ]
}

@test "install: backs up a live settings.json that differs from the merge" {
  jq '.model = "sonnet"' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]

  local backup
  backup=$(ls "$HOME"/.claude/backups/*/settings.json.*)
  cmp "$BATS_TEST_TMPDIR/live.json" "$backup"
  assert_contains "$backup"
  assert_contains "changes not in settings.json or settings.local.json"
  [ "$(jq -r .model "$HOME/.claude/settings.json")" = "opus" ]
}

@test "install: aborts and leaves the live settings.json untouched when the backup cannot be written" {
  jq '.model = "sonnet"' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
  mkdir "$HOME/.claude/backups"
  chmod 555 "$HOME/.claude/backups"

  run bash "$TOPIC/install.sh"
  chmod 755 "$HOME/.claude/backups"
  [ "$status" -ne 0 ]
  assert_contains "Could not back up $HOME/.claude/settings.json"
  refute_contains "Merged"
  cmp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
}

@test "install: keeps both backups when two syncs land in the same second" {
  date() { echo "2026-10-17-120000"; }
  export -f date
  jq '.model = "first"' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/first.json"
  cp "$BATS_TEST_TMPDIR/first.json" "$HOME/.claude/settings.json"
  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]

  jq '.model = "second"' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/second.json"
  cp "$BATS_TEST_TMPDIR/second.json" "$HOME/.claude/settings.json"
  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]

  [ "$(ls "$HOME"/.claude/backups/2026-10-17-120000/ | wc -l)" -eq 2 ]
  local models
  models=$(jq -r .model "$HOME"/.claude/backups/2026-10-17-120000/settings.json.* | sort | tr '\n' ' ')
  [ "$models" = "first second " ]
}

@test "install: skips the settings.json backup when the live file matches the merge" {
  jq -S . "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/sorted.json"
  cp "$BATS_TEST_TMPDIR/sorted.json" "$HOME/.claude/settings.json"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/backups" ] || [ -z "$(find "$HOME/.claude/backups" -name settings.json)" ]
  refute_contains "backed up to"
}

@test "install: neither backs up nor fails when the live settings.json is missing" {
  rm "$HOME/.claude/settings.json"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ -f "$HOME/.claude/settings.json" ]
  [ ! -e "$HOME/.claude/backups" ] || [ -z "$(find "$HOME/.claude/backups" -name settings.json)" ]
}

@test "install: neither backs up nor fails when the live settings.json is a symlink" {
  mv "$HOME/.claude/settings.json" "$BATS_TEST_TMPDIR/elsewhere.json"
  ln -s "$BATS_TEST_TMPDIR/elsewhere.json" "$HOME/.claude/settings.json"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.claude/settings.json" ]
  [ ! -e "$HOME/.claude/backups" ] || [ -z "$(find "$HOME/.claude/backups" -name settings.json)" ]
}

@test "status: reports the rendered LaunchAgent plist as ok" {
  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
  assert_contains "ok      $PLIST"
}

@test "status: reports a missing LaunchAgent plist" {
  rm "$PLIST"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "missing $PLIST"
}

@test "status: flags a LaunchAgent plist that no longer matches the template" {
  echo "<!-- edited -->" >> "$PLIST"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "drift   $PLIST (differs from the rendered template)"
}

@test "status: flags a LaunchAgent plist that is still a symlink" {
  rm "$PLIST"
  ln -s "$TOPIC/com.jppferguson.claude-settings-sync.plist.template" "$PLIST"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "drift   $PLIST (symlink, expected a rendered file)"
}

@test "backup: copies the live merged settings.json unchanged" {
  run bash "$TOPIC/update.sh" backup
  [ "$status" -eq 0 ]

  local backup
  backup=$(ls -d "$HOME"/.claude/backups/manual-*)
  cmp "$HOME/.claude/settings.json" "$backup/settings.json"
}

plain_output () {
  printf '%s' "$output" | sed $'s/\033\\[[0-9;]*m//g'
}

# Plain [ ] so a failed match trips errexit (bash 3.2 ignores a failed [[ ]])
assert_contains () {
  local plain
  plain=$(plain_output)
  [ "${plain#*"$1"}" != "$plain" ] || { echo "expected output to contain: $1"; echo "$plain"; return 1; }
}

refute_contains () {
  local plain
  plain=$(plain_output)
  [ "${plain#*"$1"}" = "$plain" ] || { echo "expected output not to contain: $1"; echo "$plain"; return 1; }
}

@test "merge: concatenates hook arrays per event, public entries first" {
  echo '{"hooks": {"PreToolUse": [{"matcher": "*", "hooks": [{"type": "command", "command": "rela-guard"}]}], "UserPromptSubmit": [{"matcher": "*", "hooks": [{"type": "command", "command": "rela-guard"}]}]}}' > "$TOPIC/settings.json"
  echo '{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "local-pre"}]}], "UserPromptSubmit": [{"matcher": "*", "hooks": [{"type": "command", "command": "local-prompt"}]}]}}' > "$TOPIC/settings.local.json"
  run bash "$TOPIC/merge-settings.sh" --print
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -c '[.hooks.PreToolUse[].hooks[].command]')" = '["rela-guard","local-pre"]' ]
  [ "$(echo "$output" | jq -c '[.hooks.UserPromptSubmit[].hooks[].command]')" = '["rela-guard","local-prompt"]' ]
}

@test "merge: non-hook keys still merge with local winning, and a local-only hook event survives" {
  echo '{"model": "opus", "env": {"A": "public", "C": "public"}, "hooks": {"PreToolUse": [{"matcher": "*", "hooks": []}]}}' > "$TOPIC/settings.json"
  echo '{"model": "sonnet", "env": {"A": "local"}, "hooks": {"Stop": [{"matcher": "*", "hooks": [{"type": "command", "command": "local-stop"}]}]}}' > "$TOPIC/settings.local.json"
  run bash "$TOPIC/merge-settings.sh" --print
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .model)" = sonnet ]
  [ "$(echo "$output" | jq -c .env)" = '{"A":"local","C":"public"}' ]
  [ "$(echo "$output" | jq -c '[.hooks.Stop[].hooks[].command]')" = '["local-stop"]' ]
  [ "$(echo "$output" | jq '.hooks.PreToolUse | length')" -eq 1 ]
}

@test "merge: --print writes nothing to the live settings.json" {
  echo '{"model": "stale"}' > "$HOME/.claude/settings.json"
  run bash "$TOPIC/merge-settings.sh" --print
  [ "$status" -eq 0 ]
  [ "$(jq -r .model "$HOME/.claude/settings.json")" = stale ]
}

@test "status: reports ok right after a merge where both files define the same hook event" {
  echo '{"hooks": {"PreToolUse": [{"matcher": "*", "hooks": [{"type": "command", "command": "rela-guard"}]}]}}' > "$TOPIC/settings.json"
  echo '{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "local-pre"}]}]}}' > "$TOPIC/settings.local.json"
  bash "$TOPIC/merge-settings.sh"
  [ "$(jq '.hooks.PreToolUse | length' "$HOME/.claude/settings.json")" -eq 2 ]
  run bash "$TOPIC/update.sh" status
  assert_contains "ok      $HOME/.claude/settings.json"
}

@test "statusline: the usage API token is read from stdin and never appears in curl's arguments" {
  mkdir -p "$BATS_TEST_TMPDIR/stubbin"
  cat > "$BATS_TEST_TMPDIR/stubbin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$CURL_ARGS_FILE"
cat > "$CURL_STDIN_FILE"
echo '{"five_hour":{"utilization":12,"resets_at":"2026-12-11T10:00:00Z"},"seven_day":{"utilization":3,"resets_at":"2026-12-15T10:00:00Z"},"extra_usage":{"is_enabled":false}}'
EOF
  chmod +x "$BATS_TEST_TMPDIR/stubbin/curl"
  export CURL_ARGS_FILE="$BATS_TEST_TMPDIR/curl-args" CURL_STDIN_FILE="$BATS_TEST_TMPDIR/curl-stdin"
  export CLAUDE_STATUSLINE_USAGE_CACHE="$BATS_TEST_TMPDIR/usage-cache.json"
  export CLAUDE_CODE_OAUTH_TOKEN="fake-token-for-test"

  run env PATH="$BATS_TEST_TMPDIR/stubbin:$PATH" bash "$REPO/src/topics/claude/statusline.sh" <<< '{"model":{"display_name":"Test"},"cwd":"/tmp"}'
  [ "$status" -eq 0 ]
  [ -f "$CURL_ARGS_FILE" ]
  run grep -q "fake-token-for-test" "$CURL_ARGS_FILE"
  [ "$status" -eq 1 ]
  grep -qx -- "@-" "$CURL_ARGS_FILE"
  grep -qx "Authorization: Bearer fake-token-for-test" "$CURL_STDIN_FILE"
}

@test "merge-settings: backs up a live file changed since the last merge and prints the path" {
  jq '.hooks.Elicitation = [{"matcher": "*", "hooks": []}]' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"

  run bash "$TOPIC/merge-settings.sh"
  [ "$status" -eq 0 ]

  local backup
  backup=$(ls "$HOME"/.claude/backups/*/settings.json.*)
  cmp "$BATS_TEST_TMPDIR/live.json" "$backup"
  assert_contains "$backup"
  [ "$(jq 'has("hooks")' "$HOME/.claude/settings.json")" = "false" ]
}

@test "merge-settings: an edited source with an unchanged live file merges without a backup" {
  echo '{"model": "sonnet", "env": {"A": "public"}}' > "$TOPIC/settings.json"

  run bash "$TOPIC/merge-settings.sh"
  [ "$status" -eq 0 ]
  [ "$(jq -r .model "$HOME/.claude/settings.json")" = "sonnet" ]
  [ ! -e "$HOME/.claude/backups" ]
  refute_contains "backed up to"
}

@test "merge-settings: two source edits in a row make two merges and no backup" {
  echo '{"model": "first"}' > "$TOPIC/settings.json"
  run bash "$TOPIC/merge-settings.sh"
  [ "$status" -eq 0 ]
  echo '{"model": "second"}' > "$TOPIC/settings.json"
  run bash "$TOPIC/merge-settings.sh"
  [ "$status" -eq 0 ]

  [ "$(jq -r .model "$HOME/.claude/settings.json")" = "second" ]
  [ "$(jq -r .model "$HOME/.claude/.settings.last-merge.json")" = "second" ]
  [ ! -e "$HOME/.claude/backups" ]
}

@test "merge-settings: with no last-merge copy, a live file that differs from the new merge is backed up" {
  rm "$HOME/.claude/.settings.last-merge.json"
  jq '.model = "sonnet"' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"

  run bash "$TOPIC/merge-settings.sh"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/live.json" "$(ls "$HOME"/.claude/backups/*/settings.json.*)"
  [ -f "$HOME/.claude/.settings.last-merge.json" ]
}

@test "merge-settings: with no last-merge copy, a live file equal to the new merge is not backed up" {
  rm "$HOME/.claude/.settings.last-merge.json"

  run bash "$TOPIC/merge-settings.sh"
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/backups" ]
  [ -f "$HOME/.claude/.settings.last-merge.json" ]
}

@test "merge-settings: a backup that cannot be written leaves the live file byte-identical and exits non-zero" {
  jq '.model = "sonnet"' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
  mkdir "$HOME/.claude/backups"
  chmod 555 "$HOME/.claude/backups"

  run bash "$TOPIC/merge-settings.sh"
  chmod 755 "$HOME/.claude/backups"
  [ "$status" -ne 0 ]
  assert_contains "Could not back up"
  cmp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
  [ ! -e "$HOME/.claude/.settings.last-merge.json.tmp" ]
}

@test "install: prunes only timestamped backups and keeps named ones" {
  mkdir -p "$HOME/.claude/backups/pre-split-2026-10-17" "$HOME/.claude/backups/pre-symlink-migration" "$HOME/.claude/backups/manual-2026-10-01-000000"
  local day
  for day in 01 02 03 04 05 06 07; do
    mkdir -p "$HOME/.claude/backups/2026-09-$day-120000"
  done

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]

  [ -d "$HOME/.claude/backups/pre-split-2026-10-17" ]
  [ -d "$HOME/.claude/backups/pre-symlink-migration" ]
  [ -d "$HOME/.claude/backups/manual-2026-10-01-000000" ]
  [ "$(ls -d "$HOME"/.claude/backups/2026-09-* | wc -l)" -eq 5 ]
  [ ! -e "$HOME/.claude/backups/2026-09-01-120000" ]
  [ -d "$HOME/.claude/backups/2026-09-07-120000" ]
}
