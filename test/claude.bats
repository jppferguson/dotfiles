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
  cp "$REPO/src/topics/claude/install.sh" "$REPO/src/topics/claude/update.sh" "$REPO/src/topics/claude/merge-settings.sh" "$REPO/src/topics/claude/render-plist.sh" "$REPO/src/topics/claude/link-assets.sh" "$REPO/src/topics/claude/agent-sync.sh" "$REPO/src/topics/claude/com.jppferguson.claude-settings-sync.plist.template" "$TOPIC/"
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
  assert_contains "<string>$DOTFILES/src/topics/claude/agent-sync.sh</string>"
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
  assert_contains "<string>$BATS_TEST_TMPDIR/x&amp;y|z/src/topics/claude/agent-sync.sh</string>"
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

# merged_commands <public hooks JSON> <local hooks JSON>: the Stop commands after a merge
merged_commands() {
  jq -n --argjson hooks "$1" '{hooks: {Stop: [{matcher: "*", hooks: $hooks}]}}' > "$TOPIC/settings.json"
  jq -n --argjson hooks "$2" '{hooks: {Stop: [{matcher: "*", hooks: $hooks}]}}' > "$TOPIC/settings.local.json"
  bash "$TOPIC/merge-settings.sh" --print | jq -c '[.hooks.Stop[].hooks[].command]'
}

@test "merge: the same hook written with \$HOME, ~ and an absolute path yields one entry, the public one" {
  local public='[{"type":"command","command":"bash \"$HOME/.claude/hooks/a.sh\""},{"type":"command","command":"bash ~/b.sh"}]'
  local overlay
  overlay="$(jq -nc --arg home "$HOME" --arg q "'" '[{type: "command", command: ("bash " + $q + $home + "/.claude/hooks/a.sh" + $q)},
    {type: "command", command: "bash \"${HOME}/.claude/hooks/a.sh\""},
    {type: "command", command: ("bash " + $home + "/b.sh")}]')"

  run merged_commands "$public" "$overlay"
  [ "$status" -eq 0 ]
  [ "$output" = '["bash \"$HOME/.claude/hooks/a.sh\"","bash ~/b.sh"]' ]
}

@test "merge: hooks that differ in any way besides the spelling of HOME are all kept" {
  local commands
  # Single quotes and a quoted ~ are literal, so these are not the absolute path
  commands="$(jq -nc --arg home "$HOME" --arg q "'" '["bash \"$HOME/a.sh\"", "bash \"$HOME/a.sh\" --flag", "sh \"$HOME/a.sh\"",
    "bash " + $q + "$HOME/a.sh" + $q, "bash \"~/a.sh\"", "bash \"$HOMEDIR/a.sh\"", "bash  \"$HOME/a.sh\"",
    "bash \"$HOME/a.sh $X\"", ("bash " + $q + $home + "/a.sh $X" + $q)] | map({type: "command", command: .})')"

  run merged_commands "$commands" '[]'
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq length)" -eq 9 ]

  run merged_commands '[{"type":"command","command":"a","timeout":10}]' '[{"type":"command","command":"a","timeout":20},{"type":"command","command":"a"},{"type":"prompt","command":"a","timeout":10}]'
  [ "$(echo "$output" | jq length)" -eq 4 ]
}

@test "merge: a hook with args runs without a shell, so its command is compared as written" {
  local overlay
  overlay="$(jq -nc --arg home "$HOME" '[{type: "command", command: ($home + "/guard"), args: []}, {type: "command", command: "$HOME/guard", args: []}]')"

  run merged_commands '[{"type":"command","command":"$HOME/guard","args":[]}]' "$overlay"
  [ "$status" -eq 0 ]
  [ "$output" = "[\"\$HOME/guard\",\"$HOME/guard\"]" ]
}

@test "merge: a ~ touching a quote is not HOME, so that hook is kept beside the absolute one" {
  local public
  public="$(jq -nc --arg home "$HOME" '[{type: "command", command: ("guard " + $home + "/x")}, {type: "command", command: ("guard " + $home)}]')"

  run merged_commands "$public" '[{"type":"command","command":"guard ~\"/x\""},{"type":"command","command":"guard ~\"\"/x"}]'
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq length)" -eq 4 ]
}

# kept_apart <command> <command>: fails when the merge treats the two as one hook
kept_apart() {
  [ "$(merged_commands "$(jq -nc --arg c "$1" '[{type: "command", command: $c}]')" "$(jq -nc --arg c "$2" '[{type: "command", command: $c}]')" | jq length)" -eq 2 ] ||
    { echo "merged into one: $1 | $2"; return 1; }
}

# Each pair does something different in bash 3.2, however alike it looks
@test "merge: a command that is more than plain words is compared as written" {
  kept_apart $'true\n~/x' $'true\n~"/x"'
  kept_apart 'true;~/x' 'true;~"/x"'
  kept_apart 'true|~/x' 'true|~"/x"'
  kept_apart 'p ${U:-~/x}' 'p ${U:-~"/x"}'
  kept_apart 'p ${U:- ~/x}' "p \${U:- $HOME/x}"
  kept_apart 'p $/x' 'p $"/x"'
  kept_apart 'p $$HOME' 'p $"$HOME"'
  kept_apart 'p $HOMEé/x' 'p "$HOME"é/x'
  kept_apart 'p "$HOME/x' 'p $HOME/x'
  kept_apart 'p a"/x' 'p a/x'
  kept_apart 'time /x' '"time" /x'
  kept_apart $'p $HOME/x\n' "p $HOME/x"
  kept_apart 'p $HOME/* ' "p '$HOME/*' "
}

@test "merge: with a space in HOME only the spellings that keep it one word are the same hook" {
  export HOME="$BATS_TEST_TMPDIR/two words"
  mkdir -p "$HOME"
  local overlay
  overlay="$(jq -nc --arg home "$HOME" --arg q "'" '["~/x", "\"$HOME\"/x", "\"${HOME}/x\"", ($q + $home + "/x" + $q), "$HOME/x", ($home + "/x"), "~\"/x\""] | map({type: "command", command: .})')"

  run merged_commands '[{"type":"command","command":"\"$HOME/x\""}]' "$overlay"
  [ "$status" -eq 0 ]
  [ "$output" = "$(jq -nc --arg home "$HOME" '["\"$HOME/x\"", "$HOME/x", ($home + "/x"), "~\"/x\""]')" ]
}

@test "merge: the same hook under another event or matcher is kept" {
  echo '{"hooks": {"Stop": [{"matcher": "*", "hooks": [{"type": "command", "command": "a"}]}]}}' > "$TOPIC/settings.json"
  echo '{"hooks": {"Stop": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "a"}]}, {"hooks": [{"type": "command", "command": "a"}]}, {"matcher": "*", "hooks": [{"type": "command", "command": "a"}]}], "SessionStart": [{"matcher": "*", "hooks": [{"type": "command", "command": "a"}]}]}}' > "$TOPIC/settings.local.json"

  run bash "$TOPIC/merge-settings.sh" --print
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -c '[.hooks.Stop[].matcher]')" = '["*","Bash",null]' ]
  [ "$(echo "$output" | jq '[.hooks.SessionStart[].hooks[]] | length')" -eq 1 ]
}

@test "merge: permissions and autoMode come out byte for byte as the plain merge gives them" {
  jq -n '{permissions: {allow: ["Bash(a:*)", "Bash(a:*)"], deny: ["Read(~/x)", "Read($HOME/x)"]},
    hooks: {Stop: [{matcher: "*", hooks: [{type: "command", command: "bash $HOME/a.sh"}]}]}}' > "$TOPIC/settings.json"
  jq -n --arg home "$HOME" '{permissions: {ask: ["Bash(~/b)"], defaultMode: "auto"},
    autoMode: {allow: ["$HOME and ~", "$HOME and ~"], soft_deny: [($home + "/y")], environment: ["~/z"]},
    hooks: {Stop: [{matcher: "*", hooks: [{type: "command", command: ("bash " + $home + "/a.sh")}]}]}}' > "$TOPIC/settings.local.json"
  jq -s '.[0] * .[1] | del(.hooks)' "$TOPIC/settings.json" "$TOPIC/settings.local.json" > "$BATS_TEST_TMPDIR/plain"

  bash "$TOPIC/merge-settings.sh" --print > "$BATS_TEST_TMPDIR/merged"
  jq 'del(.hooks)' "$BATS_TEST_TMPDIR/merged" | cmp - "$BATS_TEST_TMPDIR/plain"
  [ "$(jq '[.hooks.Stop[].hooks[]] | length' "$BATS_TEST_TMPDIR/merged")" -eq 1 ]
}

# edit_live <jq filter>: changes the live settings.json the way another tool would
edit_live() {
  jq "$1" "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
}

@test "status: hooks another tool added to the live file are not a stale merge" {
  echo '{"hooks": {"Stop": [{"matcher": "*", "hooks": [{"type": "command", "command": "ours"}]}]}}' > "$TOPIC/settings.json"
  bash "$TOPIC/merge-settings.sh"
  edit_live '.hooks.Stop[0].hooks += [{type: "command", command: "tool"}] | .hooks.PreCompact = [{hooks: [{type: "command", command: "tool"}]}]'

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
  assert_contains "ok      $HOME/.claude/settings.json (plus hooks added by other tools)"
}

@test "status: a live file that lost or changed a hook, or another key, is still a stale merge" {
  echo '{"model": "opus", "hooks": {"Stop": [{"matcher": "*", "hooks": [{"type": "command", "command": "ours", "timeout": 10}]}]}}' > "$TOPIC/settings.json"
  local change
  for change in 'del(.hooks.Stop)' '.hooks.Stop[0].hooks[0].timeout = 99' '.hooks.Stop[0].matcher = "Bash"' '.model = "other"' '.permissions.allow = ["x"]'; do
    bash "$TOPIC/merge-settings.sh"
    edit_live "$change"
    run bash "$TOPIC/update.sh" status
    [ "$status" -eq 1 ]
    assert_contains "stale merge"
  done
}

@test "status: a hook removed from the sources but not yet merged is a stale merge" {
  echo '{"hooks": {"Stop": [{"matcher": "*", "hooks": [{"type": "command", "command": "old"}]}]}}' > "$TOPIC/settings.json"
  bash "$TOPIC/merge-settings.sh"
  echo '{"hooks": {}}' > "$TOPIC/settings.json"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "stale merge"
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

@test "link-assets: links a new skill and a new hook without DOTFILES set" {
  mkdir "$AGENTRC/skills/new-skill"
  touch "$TOPIC/hooks/new-hook.sh"

  run env -u DOTFILES bash "$TOPIC/link-assets.sh"
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.claude/skills/new-skill")" = "$AGENTRC/skills/new-skill" ]
  [ "$(readlink "$HOME/.claude/hooks/new-hook.sh")" = "$TOPIC/hooks/new-hook.sh" ]
}

@test "link-assets: prints nothing when every link is current" {
  run bash "$TOPIC/link-assets.sh"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "link-assets: removes links to a skill and a hook the repo no longer has" {
  rmdir "$AGENTRC/skills/some-skill"
  rm "$TOPIC/hooks/user-prompt-title.sh"

  run bash "$TOPIC/link-assets.sh"
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.claude/skills/some-skill" ]
  [ ! -L "$HOME/.claude/hooks/user-prompt-title.sh" ]
  [ -L "$HOME/.claude/hooks/session-start-title.sh" ]
}

@test "link-assets: leaves other tools' entries alone, dangling links included" {
  mkdir "$HOME/.claude/skills/real-skill"
  ln -s ../../.agents/skills/gone "$HOME/.claude/skills/other-tool"
  echo local > "$HOME/.claude/hooks/herdr.sh"

  run bash "$TOPIC/link-assets.sh"
  [ "$status" -eq 0 ]
  [ -d "$HOME/.claude/skills/real-skill" ]
  [ "$(readlink "$HOME/.claude/skills/other-tool")" = ../../.agents/skills/gone ]
  [ "$(cat "$HOME/.claude/hooks/herdr.sh")" = local ]
}

@test "link-assets: does not replace a real skill or another tool's link of the same name" {
  mkdir "$AGENTRC/skills/taken" "$AGENTRC/skills/linked" "$HOME/.claude/skills/taken"
  ln -s /elsewhere "$HOME/.claude/skills/linked"

  run bash "$TOPIC/link-assets.sh"
  [ "$status" -eq 0 ]
  assert_contains "Left $HOME/.claude/skills/taken alone"
  [ ! -L "$HOME/.claude/skills/taken" ]
  [ "$(readlink "$HOME/.claude/skills/linked")" = /elsewhere ]
}

@test "install: replaces a real skill of the same name after backing it up" {
  rm "$HOME/.claude/skills/some-skill"
  mkdir "$HOME/.claude/skills/some-skill"
  touch "$HOME/.claude/skills/some-skill/mine"

  run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.claude/skills/some-skill")" = "$AGENTRC/skills/some-skill" ]
  ls "$HOME"/.claude/backups/*/some-skill/mine
}

@test "agent-sync: merges settings and links a new skill" {
  echo '{"model": "sonnet"}' > "$TOPIC/settings.json"
  mkdir "$AGENTRC/skills/new-skill"

  run env -u DOTFILES -u TERM bash "$TOPIC/agent-sync.sh"
  [ "$status" -eq 0 ]
  [ "$(jq -r .model "$HOME/.claude/settings.json")" = sonnet ]
  [ -L "$HOME/.claude/skills/new-skill" ]
}

@test "agent-sync: a new skill alone leaves tool-added live settings in place" {
  jq '.hooks.Stop = [{"matcher": "*", "hooks": []}]' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/live.json"
  cp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
  mkdir "$AGENTRC/skills/new-skill"

  run bash "$TOPIC/agent-sync.sh"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/live.json" "$HOME/.claude/settings.json"
  [ -L "$HOME/.claude/skills/new-skill" ]
}

# Links made while zshrc exported DOTFILES with a trailing slash hold a //
relink_with_double_slash() {
  local link target
  for link in "$@"; do
    target="$(readlink "$link")"
    ln -sfn "${target/\/src\////src/}" "$link"
    [[ "$(readlink "$link")" == *//src/* ]] || return 1
  done
}

@test "status and diff: links holding a double slash are fine" {
  relink_with_double_slash "$HOME/.claude/statusline.sh" "$HOME/.claude/agents" "$HOME/.claude/CLAUDE.md" "$HOME/.claude/skills/some-skill"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
  refute_contains drift

  run bash "$TOPIC/update.sh" diff
  [ "$status" -eq 0 ]
  refute_contains "points to"
}

@test "status: a link that points somewhere else is still reported, with its target" {
  touch "$BATS_TEST_TMPDIR/elsewhere"
  ln -sfn "$BATS_TEST_TMPDIR/elsewhere" "$HOME/.claude/statusline.sh"

  run bash "$TOPIC/update.sh" status
  [ "$status" -eq 1 ]
  assert_contains "$HOME/.claude/statusline.sh (points at $BATS_TEST_TMPDIR/elsewhere)"
}

@test "link-assets: treats a double-slash link as its own, keeping it and removing a stale one" {
  relink_with_double_slash "$HOME/.claude/skills/some-skill"
  ln -s "$DOTFILES//src/topics/agentrc.symlink/skills/gone" "$HOME/.claude/skills/gone"

  run bash "$TOPIC/link-assets.sh"
  [ "$status" -eq 0 ]
  refute_contains "Left $HOME/.claude/skills/some-skill alone"
  [ ! -L "$HOME/.claude/skills/gone" ]
}

@test "install and status: a trailing slash on DOTFILES does not change the links" {
  DOTFILES="$DOTFILES/" run bash "$TOPIC/install.sh"
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.claude/skills/some-skill")" = "$AGENTRC/skills/some-skill" ]
  [ "$(readlink "$HOME/.claude/statusline.sh")" = "$TOPIC/statusline.sh" ]

  DOTFILES="$DOTFILES/" run bash "$TOPIC/update.sh" status
  [ "$status" -eq 0 ]
}

@test "agent-sync: still links skills, but exits non-zero, when the merge fails" {
  echo '{"model": ' > "$TOPIC/settings.json"
  mkdir "$AGENTRC/skills/new-skill"

  run bash "$TOPIC/agent-sync.sh"
  [ "$status" -ne 0 ]
  [ -L "$HOME/.claude/skills/new-skill" ]
}

@test "render-plist: watches the skills and hooks directories" {
  run bash "$TOPIC/render-plist.sh"
  [ "$status" -eq 0 ]
  assert_contains "<string>$DOTFILES/src/topics/agentrc.symlink/skills</string>"
  assert_contains "<string>$DOTFILES/src/topics/claude/hooks</string>"
}

# ── statusline.sh ───────────────────────────────────────
# Every external dependency of the host stats is stubbed, so output is
# deterministic and no live token, keychain or network is touched. HOME and the
# usage cache are private to each test.

statusline_setup() {
  STUBBIN="$BATS_TEST_TMPDIR/stubbin"
  FIXTURES="$REPO/test/fixtures/claude-statusline"
  mkdir -p "$STUBBIN" "$HOME/.claude"
  rm -f "$HOME/.claude/settings.json"
  cat > "$STUBBIN/sysctl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "-n hw.memsize") echo 17179869184 ;;
  "-n vm.swapusage") echo "total = 2048.00M  used = 512.25M  free = 1535.75M  (encrypted)" ;;
  "-n hw.ncpu vm.loadavg") printf '%s\n' 4 "{ ${STUB_LOADS:-1.50 2.25 3.75} }" ;;
esac
EOF
  cat > "$STUBBIN/vm_stat" <<'EOF'
#!/usr/bin/env bash
cat <<'X'
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Anonymous pages:                          400000.
Pages purgeable:                           10000.
Pages wired down:                         200000.
Pages occupied by compressor:             100000.
X
EOF
  cat > "$STUBBIN/df" <<'EOF'
#!/usr/bin/env bash
printf 'Filesystem 1024-blocks Used Available Capacity Mounted\n/dev/x 971350180 400000000 500000000 45%% /\n'
EOF
  cat > "$STUBBIN/date" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = "+%s" ]; then echo 1765000000; else exec /bin/date "$@"; fi
EOF
  printf '#!/usr/bin/env bash\necho tester\n' > "$STUBBIN/whoami"
  printf '#!/usr/bin/env bash\necho testhost\n' > "$STUBBIN/hostname"
  printf '#!/usr/bin/env bash\necho claude\n' > "$STUBBIN/ps"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBBIN/security"
  chmod +x "$STUBBIN"/*
  REAL_JQ="$(command -v jq)"
  export TZ=UTC
  export CLAUDE_STATUSLINE_USAGE_CACHE="$BATS_TEST_TMPDIR/usage-cache.json"
  unset CLAUDE_CODE_OAUTH_TOKEN XDG_CACHE_HOME
  cd "$BATS_TEST_TMPDIR"
}

# render <payload>: pipes it through statusline.sh with the stubs first on PATH.
render() {
  printf '%s' "$1" | PATH="$STUBBIN:$PATH" bash "$REPO/src/topics/claude/statusline.sh"
}

file_mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

statusline_full_payload='{"model":{"display_name":"Opus 5.5"},"context_window":{"context_window_size":1000000,"current_usage":{"input_tokens":1200,"cache_creation_input_tokens":3400,"cache_read_input_tokens":56000}},"cwd":"/tmp","session_id":"abc","session":{"start_time":"2025-12-06T00:00:00Z"},"rate_limits":{"five_hour":{"used_percentage":37.5,"resets_at":1765020000},"seven_day":{"used_percentage":62,"resets_at":1765400000}}}'
statusline_partial_payload='{"model":{"display_name":"Sonnet"},"cwd":"/tmp"}'
statusline_usage_json='{"five_hour":{"utilization":12.4,"resets_at":"2025-12-11T10:00:00Z"},"seven_day":{"utilization":45.6,"resets_at":"2025-12-15T10:00:00Z"},"extra_usage":{"is_enabled":false}}'

# A curl that logs each call and either fails (timeout) or serves the usage JSON.
stub_curl() {
  CURL_CALLS="$BATS_TEST_TMPDIR/curl-calls"
  export CURL_CALLS CURL_MODE="$1" STATUSLINE_USAGE_JSON="$statusline_usage_json"
  : > "$CURL_CALLS"
  cat > "$STUBBIN/curl" <<'EOF'
#!/usr/bin/env bash
cat > /dev/null
echo call >> "$CURL_CALLS"
[ "$CURL_MODE" = ok ] || exit 28
echo "$STATUSLINE_USAGE_JSON"
EOF
  chmod +x "$STUBBIN/curl"
  export CLAUDE_CODE_OAUTH_TOKEN="fake-token-for-test"
}

curl_calls() { wc -l < "$CURL_CALLS" | tr -d ' '; }

@test "statusline: one render of a full payload calls jq exactly once" {
  statusline_setup
  JQ_CALLS="$BATS_TEST_TMPDIR/jq-calls"
  export JQ_CALLS REAL_JQ
  : > "$JQ_CALLS"
  cat > "$STUBBIN/jq" <<'EOF'
#!/usr/bin/env bash
echo call >> "$JQ_CALLS"
exec "$REAL_JQ" "$@"
EOF
  chmod +x "$STUBBIN/jq"
  run render "$statusline_full_payload"
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$JQ_CALLS" | tr -d ' ')" -eq 1 ]
}

@test "statusline: stdin rates are merged into a stale usage cache in that one jq call" {
  statusline_setup
  printf '%s\n' '{"five_hour":{"utilization":1,"resets_at":null},"extra_usage":{"is_enabled":true,"utilization":25,"used_credits":500,"monthly_limit":2000},"other":"kept"}' > "$CLAUDE_STATUSLINE_USAGE_CACHE"
  touch -t 202001010000 "$CLAUDE_STATUSLINE_USAGE_CACHE"
  JQ_CALLS="$BATS_TEST_TMPDIR/jq-calls"
  export JQ_CALLS REAL_JQ
  : > "$JQ_CALLS"
  cat > "$STUBBIN/jq" <<'EOF'
#!/usr/bin/env bash
echo call >> "$JQ_CALLS"
exec "$REAL_JQ" "$@"
EOF
  chmod +x "$STUBBIN/jq"
  run render "$statusline_full_payload"
  [ "$status" -eq 0 ]
  [[ "$output" == *"\$5.00"* ]]
  [ "$(wc -l < "$JQ_CALLS" | tr -d ' ')" -eq 1 ]
  run "$REAL_JQ" -r '[.five_hour.utilization, .five_hour.resets_at, .seven_day.utilization, .extra_usage.used_credits, .other] | join(" ")' "$CLAUDE_STATUSLINE_USAGE_CACHE"
  [ "$output" = "37.5 2025-12-06T11:20:00Z 62 500 kept" ]
}

@test "statusline: stdin rates leave a fresh usage cache untouched" {
  statusline_setup
  cp "$FIXTURES/usage-cache.json" "$CLAUDE_STATUSLINE_USAGE_CACHE"
  run render "$statusline_full_payload"
  [ "$status" -eq 0 ]
  cmp "$FIXTURES/usage-cache.json" "$CLAUDE_STATUSLINE_USAGE_CACHE"
}

@test "statusline: stdin rates replace a usage cache that is not a JSON object" {
  statusline_setup
  printf 'not json\n' > "$CLAUDE_STATUSLINE_USAGE_CACHE"
  touch -t 202001010000 "$CLAUDE_STATUSLINE_USAGE_CACHE"
  run render "$statusline_full_payload"
  [ "$status" -eq 0 ]
  [ "$(jq -r .seven_day.utilization "$CLAUDE_STATUSLINE_USAGE_CACHE")" = 62 ]
}

@test "statusline: a full payload renders exactly as before the single-parse change" {
  statusline_setup
  run render "$statusline_full_payload"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$FIXTURES/full.out")" ]
}

@test "statusline: a payload with missing optional fields renders exactly as before" {
  statusline_setup
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$FIXTURES/partial.out")" ]
}

@test "statusline: a missing optional field with a fresh usage cache renders exactly as before" {
  statusline_setup
  cp "$FIXTURES/usage-cache.json" "$CLAUDE_STATUSLINE_USAGE_CACHE"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$FIXTURES/partial-with-usage-cache.out")" ]
}

@test "statusline: load is a percentage of cores, yellow from 100% and red from 200%" {
  statusline_setup
  export STUB_LOADS="3.96 4.00 8.00"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  local green=$'\033[38;2;0;175;80m' yellow=$'\033[38;2;230;200;0m' red=$'\033[38;2;255;85;85m'
  [[ "$output" == *"${green}99%"*"${yellow}100%"*"${red}200%"* ]]
}

# rate_payload <five pct> <five reset> <seven pct> <seven reset>
rate_payload() {
  jq -nc --argjson fp "$1" --argjson fr "$2" --argjson sp "$3" --argjson sr "$4" \
    '{model: {display_name: "Test"}, cwd: "/tmp", rate_limits: {five_hour: {used_percentage: $fp, resets_at: $fr}, seven_day: {used_percentage: $sp, resets_at: $sr}}}'
}

render_plain() { render "$1" | sed $'s/\033\\[[0-9;]*m//g'; }

@test "statusline: the usage bars mark how far through each window we are" {
  statusline_setup
  # 62% through the five hours, 41% through the seven days (now is 1765000000).
  run render_plain "$(rate_payload 38 1765006840 62 1765356832)"
  [ "$status" -eq 0 ]
  [[ "$output" == *"current ●●●○○○┃○○○○  38% ⟳ 7:40am (62% through)"* ]]
  [[ "$output" == *"weekly  ●●●●┃●●○○○○  62% ⟳ dec 10, 8:53am (41% through)"* ]]
}

@test "statusline: the marker sits at either end of the bar as a window starts and finishes" {
  statusline_setup
  run render_plain "$(rate_payload 0 1765018000 100 1765000001)"
  [ "$status" -eq 0 ]
  [[ "$output" == *"current ┃○○○○○○○○○○   0% "*"(0% through)"* ]]
  [[ "$output" == *"weekly  ●●●●●●●●●┃● 100% "*"(99% through)"* ]]
}

@test "statusline: a missing, past or too distant reset time shows no window progress" {
  statusline_setup
  local reset
  for reset in null 1764999999 1765000000 1765700000; do
    run render_plain "$(rate_payload 38 "$reset" 62 "$reset")"
    [ "$status" -eq 0 ]
    [[ "$output" == *"current ●●●○○○○○○○  38%"* ]]
    [[ "$output" == *"weekly  ●●●●●●○○○○  62%"* ]]
    [[ "$output" != *"through"* ]]
  done
}

@test "statusline: the session kind from the title hook still shows on line 1" {
  statusline_setup
  mkdir -p "$HOME/.claude/session-titles"
  printf 'bug' > "$HOME/.claude/session-titles/abc.kind"
  run render "$statusline_full_payload"
  [ "$status" -eq 0 ]
  [[ "$output" == *"bug"* ]]
}

@test "statusline: a cwd with spaces, quotes and command substitution renders literally and runs nothing" {
  statusline_setup
  local pwned="$BATS_TEST_TMPDIR/pwned"
  local cwd="/nonexistent/a b \"q\" '\$(touch $pwned)' \$(touch $pwned)"
  local payload
  payload="$(jq -nc --arg cwd "$cwd" '{model: {display_name: "Test"}, cwd: $cwd}')"
  run render "$payload"
  [ "$status" -eq 0 ]
  [ ! -e "$pwned" ]
  [[ "$output" == *"\$(touch $pwned)"* ]]
  [[ "$output" == *"a b \"q\""* ]]
}

@test "statusline: after a failed refresh no curl is made for 60s, then one is made again" {
  statusline_setup
  stub_curl fail
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(curl_calls)" -eq 1 ]
  [ -f "$CLAUDE_STATUSLINE_USAGE_CACHE.failed" ]
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(curl_calls)" -eq 1 ]
  touch -t 202001010000 "$CLAUDE_STATUSLINE_USAGE_CACHE.failed"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(curl_calls)" -eq 2 ]
}

@test "statusline: a successful refresh clears the failure marker" {
  statusline_setup
  stub_curl ok
  : > "$CLAUDE_STATUSLINE_USAGE_CACHE.failed"
  touch -t 202001010000 "$CLAUDE_STATUSLINE_USAGE_CACHE.failed"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(curl_calls)" -eq 1 ]
  [ ! -e "$CLAUDE_STATUSLINE_USAGE_CACHE.failed" ]
  [[ "$output" == *"current"* ]]
}

@test "statusline: a failed refresh leaves the cached usage data intact and still shows it" {
  statusline_setup
  stub_curl fail
  printf '%s\n' "$statusline_usage_json" > "$CLAUDE_STATUSLINE_USAGE_CACHE"
  touch -t 202001010000 "$CLAUDE_STATUSLINE_USAGE_CACHE"
  cp "$CLAUDE_STATUSLINE_USAGE_CACHE" "$BATS_TEST_TMPDIR/cache-before"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(curl_calls)" -eq 1 ]
  cmp "$CLAUDE_STATUSLINE_USAGE_CACHE" "$BATS_TEST_TMPDIR/cache-before"
  [[ "$output" == *"current"* ]]
  [[ "$output" == *" 12%"* ]]
  [[ "$output" == *"weekly"* ]]
  run render "$statusline_partial_payload"
  [ "$(curl_calls)" -eq 1 ]
  cmp "$CLAUDE_STATUSLINE_USAGE_CACHE" "$BATS_TEST_TMPDIR/cache-before"
  [[ "$output" == *" 46%"* ]]
}

@test "statusline: malformed JSON exits 0 with an empty stderr and a readable status line" {
  statusline_setup
  run bash -c 'printf "%s" "{not json" | PATH="$1:$PATH" bash "$2" > "$3/out" 2> "$3/err"' _ "$STUBBIN" "$REPO/src/topics/claude/statusline.sh" "$BATS_TEST_TMPDIR"
  [ "$status" -eq 0 ]
  [ ! -s "$BATS_TEST_TMPDIR/err" ]
  grep -q "Claude" "$BATS_TEST_TMPDIR/out"
  grep -q "0%" "$BATS_TEST_TMPDIR/out"
}

@test "statusline: a missing jq exits 0 with an empty stderr and a jq-missing hint" {
  statusline_setup
  local sysbin="$BATS_TEST_TMPDIR/sysbin" tool
  mkdir -p "$sysbin"
  for tool in bash cat sed awk basename tr git env; do
    ln -s "$(command -v "$tool")" "$sysbin/$tool"
  done
  run bash -c 'printf "%s" "$4" | PATH="$1:$2" /bin/bash "$3" > "$5/out" 2> "$5/err"' _ "$STUBBIN" "$sysbin" "$REPO/src/topics/claude/statusline.sh" "$statusline_full_payload" "$BATS_TEST_TMPDIR"
  [ "$status" -eq 0 ]
  [ ! -s "$BATS_TEST_TMPDIR/err" ]
  grep -q "jq missing" "$BATS_TEST_TMPDIR/out"
  grep -q "Claude" "$BATS_TEST_TMPDIR/out"
}

@test "statusline: empty stdin still prints Claude" {
  statusline_setup
  run render ""
  [ "$status" -eq 0 ]
  [ "$output" = "Claude" ]
}

@test "statusline: the default cache is per user under XDG_CACHE_HOME, mode 0700 for the directory and 0600 for files" {
  statusline_setup
  unset CLAUDE_STATUSLINE_USAGE_CACHE
  stub_curl ok
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg"
  mkdir -p "$XDG_CACHE_HOME/claude"
  chmod 755 "$XDG_CACHE_HOME/claude"
  local old_cache=/tmp/claude/statusline-usage-cache.json old_before=""
  [ -e "$old_cache" ] && old_before="$(stat -c %Y "$old_cache" 2>/dev/null || stat -f %m "$old_cache")"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(file_mode "$XDG_CACHE_HOME/claude")" = 700 ]
  [ "$(file_mode "$XDG_CACHE_HOME/claude/statusline-usage-cache.json")" = 600 ]
  if [ -n "$old_before" ]; then
    [ "$(stat -c %Y "$old_cache" 2>/dev/null || stat -f %m "$old_cache")" = "$old_before" ]
  else
    [ ! -e "$old_cache" ]
  fi
}

@test "statusline: without XDG_CACHE_HOME the cache lives under HOME/.cache/claude, files stay 0600 after a failure marker" {
  statusline_setup
  unset CLAUDE_STATUSLINE_USAGE_CACHE
  stub_curl fail
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ "$(file_mode "$HOME/.cache/claude")" = 700 ]
  [ "$(file_mode "$HOME/.cache/claude/statusline-usage-cache.json.failed")" = 600 ]
}

@test "statusline: CLAUDE_STATUSLINE_USAGE_CACHE still overrides the cache path" {
  statusline_setup
  stub_curl ok
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg"
  export CLAUDE_STATUSLINE_USAGE_CACHE="$BATS_TEST_TMPDIR/elsewhere/usage.json"
  run render "$statusline_partial_payload"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/elsewhere/usage.json" ]
  [ ! -e "$XDG_CACHE_HOME" ]
}
