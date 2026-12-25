#!/usr/bin/env bats
#
# Covers the rela topic's callers of personal-os's rela-guard: the codex wrapper, the Claude Code hook and the
# Hermes plugin. `node` is stubbed (RELA_GUARD_NODE), so the real guard is never needed: the stub records its
# arguments and exits with $STUB_GUARD_EXIT, printing a denial message on exit 1.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export DOTFILES="$REPO"
  WORK="$BATS_TEST_TMPDIR"
  export RELA_GUARD_JS="$WORK/guard/guard.js"
  export RELA_GUARD_NODE="$WORK/stub/node"
  export GUARD_ARGS="$WORK/guard-args"
  export STUB_GUARD_EXIT=0

  mkdir -p "$WORK/guard" "$WORK/stub" "$WORK/real" "$WORK/open/src" "$WORK/client/.context" "$WORK/client/src"
  touch "$RELA_GUARD_JS"
  echo "version: 1" > "$WORK/client/.context/policy.yaml"

  cat > "$RELA_GUARD_NODE" <<'EOF'
#!/usr/bin/env bash
shift
printf '%s\n' "$@" > "$GUARD_ARGS"
[ "$STUB_GUARD_EXIT" = 1 ] && echo "rela guard: stub denial" >&2
exit "$STUB_GUARD_EXIT"
EOF
  cat > "$WORK/real/codex" <<'EOF'
#!/usr/bin/env bash
echo "real codex $*"
EOF
  chmod +x "$RELA_GUARD_NODE" "$WORK/real/codex"
  export PATH="$REPO/src/topics/rela/bin:$WORK/real:$PATH"
}

hook_input() {
  printf '{"cwd": "%s", "hook_event_name": "PreToolUse", "tool_input": {"file_path": "%s"}}' "$1" "$2"
}

@test "codex wrapper: runs the real codex with its arguments when the guard allows" {
  cd "$WORK/client/src"
  run codex exec "hello world"
  [ "$status" -eq 0 ]
  [ "$output" = "real codex exec hello world" ]
  run cat "$GUARD_ARGS"
  [ "${lines[0]}" = "--tool" ] && [ "${lines[1]}" = "codex" ]
  [ "${lines[2]}" = "--cwd" ] && [ "${lines[3]}" = "$WORK/client/src" ]
}

@test "codex wrapper: exits 1 with the guard's message and never starts codex when denied" {
  cd "$WORK/client"
  STUB_GUARD_EXIT=1 run codex
  [ "$status" -eq 1 ]
  [ "$output" = "rela guard: stub denial" ]
}

@test "codex wrapper: with the guard not installed, runs as today where no policy applies" {
  rm "$RELA_GUARD_JS"
  cd "$WORK/open/src"
  run codex
  [ "$status" -eq 0 ]
  [ "$output" = "real codex " ]
}

@test "codex wrapper: with the guard not installed, fails closed under a policy" {
  rm "$RELA_GUARD_JS"
  cd "$WORK/client/src"
  run codex
  [ "$status" -eq 1 ]
  [[ "$output" == *"codex is denied: $WORK/client/.context/policy.yaml applies here"*"not installed"* ]]
}

@test "codex wrapper: a crashing guard fails closed only where a policy applies" {
  cd "$WORK/client"
  STUB_GUARD_EXIT=70 run codex
  [ "$status" -eq 1 ]
  [[ "$output" == *"(exit 70), so failing closed"* ]]

  cd "$WORK/open"
  STUB_GUARD_EXIT=70 run codex
  [ "$status" -eq 0 ]
}

make_worktree() {
  git -C "$WORK/client" init -q
  git -C "$WORK/client" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init
  git -C "$WORK/client" worktree add -q "$WORK/client-wt" -b wt
  mkdir -p "$WORK/client-wt/src"
}

@test "codex wrapper: with the guard not installed, fails closed in a linked worktree of a policy checkout" {
  make_worktree
  rm "$RELA_GUARD_JS"
  cd "$WORK/client-wt/src"
  run codex
  [ "$status" -eq 1 ]
  [[ "$output" == *"codex is denied: "*"/client/.context/policy.yaml applies here"* ]]
}

@test "codex wrapper: a crashing guard fails closed in a linked worktree, but not in a worktree of an open repo" {
  make_worktree
  cd "$WORK/client-wt"
  STUB_GUARD_EXIT=70 run codex
  [ "$status" -eq 1 ]

  git -C "$WORK/open" init -q
  git -C "$WORK/open" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init
  git -C "$WORK/open" worktree add -q "$WORK/open-wt" -b wt
  cd "$WORK/open-wt"
  STUB_GUARD_EXIT=70 run codex
  [ "$status" -eq 0 ]
}

@test "claude hook: without the guard, fails closed for a tool path in a linked worktree" {
  make_worktree
  rm "$RELA_GUARD_JS"
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/open" "$WORK/client-wt/src/new.ts")"
  [ "$status" -eq 2 ]
}

@test "claude hook: exit 2 with the guard's message when denied, 0 when allowed" {
  STUB_GUARD_EXIT=1 run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/client" "$WORK/client/a.ts")"
  [ "$status" -eq 2 ]
  [ "$output" = "rela guard: stub denial" ]

  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/open" "")"
  [ "$status" -eq 0 ]
}

@test "claude hook: passes the session cwd and the tool's path to the guard" {
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/open" "$WORK/client/src/new.ts")"
  [ "$status" -eq 0 ]
  run cat "$GUARD_ARGS"
  [ "$output" = "$(printf '%s\n' --tool claude-code --cwd "$WORK/open" --path "$WORK/client/src/new.ts")" ]
}

@test "claude hook: a tool path into a policy checkout fails closed without the guard" {
  rm "$RELA_GUARD_JS"
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/open" "$WORK/client/src/new.ts")"
  [ "$status" -eq 2 ]
  [[ "$output" == *"claude-code is denied"* ]]
}

hermes() {
  python3 - "$@" <<EOF
import importlib.util, json, os, sys
spec = importlib.util.spec_from_file_location("rela_guard", "$REPO/src/topics/rela/hermes/rela-guard/__init__.py")
plugin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin)
$(cat)
EOF
}

@test "hermes plugin: maps the configured provider or model to a vendor, else unknown" {
  command -v python3 >/dev/null || skip "python3 not installed"
  run hermes <<'EOF'
cases = [
  ({"model": {"provider": "openai-codex", "default": "gpt-6-luna"}}, "openai"),
  ({"model": {"provider": "anthropic"}}, "anthropic"),
  ({"model": {"provider": "openrouter", "default": "anthropic/claude-sonnet"}}, "anthropic"),
  ({"model": {"provider": "openrouter", "default": "hermes-4-405b"}}, "nous"),
  ({"model": {"provider": "custom", "default": "mystery-model"}}, "unknown"),
  ({}, "unknown"),
  (None, "unknown"),
]
for config, expected in cases:
    assert plugin.configured_vendor(config) == expected, (config, plugin.configured_vendor(config))
print("ok")
EOF
  [ "$status" -eq 0 ]
  [ "$output" = "ok" ]
}

@test "hermes plugin: blocks with the guard's message, passing hermes, the vendor and the paths" {
  command -v python3 >/dev/null || skip "python3 not installed"
  mkdir -p "$WORK/hermes-home"
  printf 'model:\n  provider: openai-codex\n' > "$WORK/hermes-home/config.yaml"
  python3 -c 'import yaml' 2>/dev/null || skip "PyYAML not installed"
  STUB_GUARD_EXIT=1 HERMES_HOME="$WORK/hermes-home" TERMINAL_CWD="$WORK/open" run hermes <<EOF
print(json.dumps(plugin.pre_tool_call(tool_name="read_file", args={"path": "$WORK/client/a.ts"})))
EOF
  [ "$status" -eq 0 ]
  [ "$output" = '{"action": "block", "message": "rela guard: stub denial"}' ]
  run cat "$GUARD_ARGS"
  [ "$output" = "$(printf '%s\n' --tool hermes --vendor openai --cwd "$WORK/open" --path "$WORK/client/a.ts")" ]
}

@test "hermes plugin: allows when the guard does, and fails closed without it only under a policy" {
  command -v python3 >/dev/null || skip "python3 not installed"
  TERMINAL_CWD="$WORK/client" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={"command": "ls"}))
EOF
  [ "$output" = "None" ]

  rm "$RELA_GUARD_JS"
  TERMINAL_CWD="$WORK/client/src" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={})["message"])
EOF
  [[ "$output" == *"hermes is denied: $WORK/client/.context/policy.yaml applies here"* ]]

  TERMINAL_CWD="$WORK/open" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={}))
EOF
  [ "$output" = "None" ]
}

@test "hermes plugin: without the guard, fails closed in a linked worktree of a policy checkout" {
  command -v python3 >/dev/null || skip "python3 not installed"
  make_worktree
  rm "$RELA_GUARD_JS"
  TERMINAL_CWD="$WORK/client-wt/src" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={})["message"])
EOF
  [[ "$output" == *"hermes is denied: "*"/client/.context/policy.yaml applies here"* ]]
}


bash_input() {
  jq -n --arg cwd "$1" --arg command "$2" --arg event "${3:-PreToolUse}" \
    '{cwd: $cwd, hook_event_name: $event, tool_name: "Bash", tool_input: {command: $command}}'
}

guard_paths() {
  grep -A1 -x -- --path "$GUARD_ARGS" | grep -v -x -- --path | grep -v -x -- --
}

@test "claude hook: passes absolute paths from a Bash command (cat, rg, cd, quoted, flag and home forms) to the guard" {
  mkdir -p "$WORK/home"
  HOME="$WORK/home" run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/open" \
    "cat $WORK/client/a.ts && rg -n foo \"$WORK/client/src\" | head; cd '$WORK/client' ; ls --dir=/opt/x ~/notes 2>/dev/null; sed s/a/b/")"
  [ "$status" -eq 0 ]
  run guard_paths
  [ "$output" = "$(printf '%s\n' "$WORK/client/a.ts" "$WORK/client/src" "$WORK/client" /opt/x "$WORK/home/notes" /dev/null)" ]
}

@test "claude hook: a Bash command naming a denied checkout is blocked, an open one allowed" {
  for command in "cat $WORK/client/a.ts" "rg foo $WORK/client" "cd $WORK/client && ls"; do
    rm "$RELA_GUARD_JS"
    run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/open" "$command")"
    [ "$status" -eq 2 ]
    [[ "$output" == *"claude-code is denied: $WORK/client/.context/policy.yaml applies here"* ]]
    touch "$RELA_GUARD_JS"

    STUB_GUARD_EXIT=1 run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/open" "$command")"
    [ "$status" -eq 2 ]
    [ "$output" = "rela guard: stub denial" ]
  done

  rm "$RELA_GUARD_JS"
  for command in "cat $WORK/open/src/a.ts" "rg foo $WORK/open" "cd $WORK/open && ls"; do
    run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/open" "$command")"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
  done
}

hanging_guard() {
  cat > "$RELA_GUARD_NODE" <<'EOF'
#!/usr/bin/env bash
exec sleep 30
EOF
}

@test "guard timeout: a hanging guard is killed and fails closed under a policy, but not elsewhere" {
  hanging_guard
  export RELA_GUARD_TIMEOUT=1
  SECONDS=0
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/open" "$WORK/client/a.ts")"
  [ "$status" -eq 2 ]
  [[ "$output" == *"did not run (timed out after 1s), so failing closed"* ]]
  [ "$SECONDS" -lt 5 ]

  cd "$WORK/client"
  run codex
  [ "$status" -eq 1 ]
  [[ "$output" == *"timed out after 1s"* ]]

  cd "$WORK/open"
  run codex
  [ "$status" -eq 0 ]
  [ "$output" = "real codex " ]
}

@test "unguarded clients: allows with a warning where no policy covers a client checkout" {
  export RELA_GUARD_CLIENTS_ROOT="$WORK/Clients"
  mkdir -p "$WORK/Clients/acme/site/src" "$WORK/Clients/covered/app/.context"
  echo "version: 1" > "$WORK/Clients/covered/app/.context/policy.yaml"

  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< \
    "$(printf '{"cwd": "%s", "hook_event_name": "UserPromptSubmit"}' "$WORK/Clients/acme/site")"
  [ "$status" -eq 0 ]
  [ "$(jq -r .systemMessage <<< "$output")" = "rela guard: warning: no .context/policy.yaml covers $WORK/Clients/acme/site, so claude-code is not guarded there" ]

  # Tool calls warn only for the paths they name, not for the cwd the prompt already warned about.
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/Clients/acme/site" "ls")"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/open" "cat $WORK/Clients/acme/site/src/a.ts")"
  [ "$status" -eq 0 ]
  [[ "$(jq -r .systemMessage <<< "$output")" == *"covers $WORK/Clients/acme/site/src/a.ts, so claude-code"* ]]

  # Covered by a policy, or outside the clients root: silent.
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< \
    "$(printf '{"cwd": "%s", "hook_event_name": "UserPromptSubmit"}' "$WORK/Clients/covered/app")"
  [ -z "$output" ]
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< \
    "$(printf '{"cwd": "%s", "hook_event_name": "UserPromptSubmit"}' "$WORK/open")"
  [ -z "$output" ]

  rm "$RELA_GUARD_JS"
  cd "$WORK/Clients/acme/site"
  run codex
  [ "$status" -eq 0 ]
  [[ "$output" == *"no .context/policy.yaml covers $WORK/Clients/acme/site, so codex is not guarded there"* ]]
  [[ "$output" == *"real codex"* ]]
}

make_bare_worktree() {
  git init -q --bare "$WORK/bare.git"
  git -C "$WORK/client" push -q "$WORK/bare.git" HEAD:main
  git -C "$WORK/bare.git" worktree add -q "$WORK/bare-wt" main
}

@test "worktree fallback: the primary checkout is found as an absolute path from a missing nested path, never for a bare repo" {
  make_worktree
  make_bare_worktree
  . "$REPO/src/topics/rela/lib/guard.sh"
  cd "$WORK/client-wt/src"
  run rela_primary_checkout "missing/deeper/new.ts"
  [ "$status" -eq 0 ]
  [[ "$output" == /* ]]
  [ "$(cd "$output" && pwd -P)" = "$(cd "$WORK/client" && pwd -P)" ]

  run rela_primary_checkout "$WORK/client/src"
  [ "$status" -eq 1 ]
  run rela_primary_checkout "$WORK/bare-wt"
  [ "$status" -eq 1 ]

  rm "$RELA_GUARD_JS"
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/open" "$WORK/client-wt/src/a/b/new.ts")"
  [ "$status" -eq 2 ]
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(hook_input "$WORK/bare-wt" "$WORK/bare-wt/x.ts")"
  [ "$status" -eq 0 ]
}

@test "hermes plugin: checks absolute paths in a terminal command, blocking a denied checkout" {
  command -v python3 >/dev/null || skip "python3 not installed"
  STUB_GUARD_EXIT=1 TERMINAL_CWD="$WORK/open" run hermes <<EOF
print(json.dumps(plugin.pre_tool_call(tool_name="terminal", args={"command": "cd $WORK/client && rg foo '$WORK/client/src' | cat \"$WORK/client/a.ts\""})))
EOF
  [ "$output" = '{"action": "block", "message": "rela guard: stub denial"}' ]
  run guard_paths
  [ "$output" = "$(printf '%s\n' "$WORK/client" "$WORK/client/src" "$WORK/client/a.ts")" ]

  rm "$RELA_GUARD_JS"
  for command in "cat $WORK/client/a.ts" "rg foo $WORK/client" "cd $WORK/client"; do
    TERMINAL_CWD="$WORK/open" run hermes <<EOF
print(plugin.pre_tool_call(tool_name="terminal", args={"command": "$command"})["message"])
EOF
    [[ "$output" == *"hermes is denied: $WORK/client/.context/policy.yaml applies here"* ]]
  done
  TERMINAL_CWD="$WORK/open" run hermes <<EOF
print(plugin.pre_tool_call(tool_name="terminal", args={"command": "cat $WORK/open/a.ts ~/x --out=/tmp/y"}))
EOF
  [ "$output" = "None" ]
}

@test "hermes plugin: a hanging guard times out and fails closed under a policy" {
  command -v python3 >/dev/null || skip "python3 not installed"
  hanging_guard
  RELA_GUARD_TIMEOUT=1 TERMINAL_CWD="$WORK/client" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={})["message"])
EOF
  [[ "$output" == *"hermes is denied: "*"did not run (TimeoutExpired), so failing closed"* ]]
  RELA_GUARD_TIMEOUT=1 TERMINAL_CWD="$WORK/open" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={}))
EOF
  [ "$output" = "None" ]
}

@test "hermes plugin: with no git binary, or git failing, a linked worktree still fails closed under a policy" {
  command -v python3 >/dev/null || skip "python3 not installed"
  make_worktree
  make_bare_worktree
  rm "$RELA_GUARD_JS"
  TERMINAL_CWD="$WORK/client-wt/src/new" run hermes <<'EOF'
os.environ["PATH"] = "/nonexistent"
print(plugin.pre_tool_call(tool_name="terminal", args={})["message"])
EOF
  [[ "$output" == *"hermes is denied: "*"/client/.context/policy.yaml applies here"* ]]

  TERMINAL_CWD="$WORK/client-wt/src" run hermes <<'EOF'
def failing_run(args, **kwargs):
    raise plugin.subprocess.CalledProcessError(128, args)
plugin.subprocess.run = failing_run
print(plugin.pre_tool_call(tool_name="terminal", args={})["message"])
EOF
  [[ "$output" == *"hermes is denied: "*"/client/.context/policy.yaml applies here"* ]]

  TERMINAL_CWD="$WORK/bare-wt" run hermes <<'EOF'
os.environ["PATH"] = "/nonexistent"
print(plugin._primary_checkout(plugin.Path(os.environ["TERMINAL_CWD"])), plugin.pre_tool_call(tool_name="terminal", args={}))
EOF
  [ "$output" = "None None" ]
}

@test "hermes plugin: logs one warning for an unguarded client checkout, never blocking" {
  command -v python3 >/dev/null || skip "python3 not installed"
  mkdir -p "$WORK/Clients/acme/site"
  RELA_GUARD_CLIENTS_ROOT="$WORK/Clients" TERMINAL_CWD="$WORK/Clients/acme/site" run hermes <<'EOF'
import logging
logging.basicConfig(stream=sys.stdout, format="%(message)s")
print(plugin.pre_tool_call(tool_name="terminal", args={}))
print(plugin.pre_tool_call(tool_name="terminal", args={}))
EOF
  [ "$output" = "$(printf '%s\n' "rela guard: warning: no .context/policy.yaml covers $WORK/Clients/acme/site, so hermes is not guarded there" None None)" ]
}

# A fixture tree shaped like ~/Development: Clients/acme is a denied checkout, Personal/p an open one, open/link a
# symlink into the denied checkout. Paths are physical (pwd -P) because the guard resolves symlinks.
dev_tree() {
  DEV="$WORK/dev"
  mkdir -p "$DEV/Clients/acme/.context" "$DEV/Clients/acme/sub" "$DEV/Personal/p" "$DEV/open" "$DEV/home"
  echo "version: 1" > "$DEV/Clients/acme/.context/policy.yaml"
  ln -s "$DEV/Clients/acme/sub" "$DEV/open/link"
  DEV=$(cd "$DEV" && pwd -P)
}

@test "claude hook: a relative path that leaves the cwd reaches the guard as an absolute path, and a denied checkout is blocked" {
  dev_tree
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$DEV/Personal/p" "cat ../../Clients/acme/.env")"
  [ "$status" -eq 0 ]
  run guard_paths
  [ "$output" = "$DEV/Clients/acme/.env" ]

  rm "$RELA_GUARD_JS"
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$DEV/Personal/p" "cat ../../Clients/acme/.env")"
  [ "$status" -eq 2 ]
  [[ "$output" == *"claude-code is denied: $DEV/Clients/acme/.context/policy.yaml applies here"* ]]

  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$DEV/Personal/p" "cat ./notes.md && ls src")"
  [ "$status" -eq 0 ]
}

@test "claude hook: a symlink into a denied checkout followed by .. is resolved physically and blocked" {
  dev_tree
  touch "$RELA_GUARD_JS"
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$DEV/Personal/p" "cat $DEV/open/link/../.env")"
  [ "$status" -eq 0 ]
  run guard_paths
  [ "$output" = "$DEV/Clients/acme/.env" ]

  rm "$RELA_GUARD_JS"
  run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$DEV/Personal/p" "cat $DEV/open/link/../.env")"
  [ "$status" -eq 2 ]
  [[ "$output" == *"claude-code is denied: $DEV/Clients/acme/.context/policy.yaml applies here"* ]]
}

@test "claude hook: a quoted \$HOME joined to a bare path is one absolute path" {
  dev_tree
  HOME="$DEV/home" run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$DEV/Personal/p" 'cat "$HOME"/Development/Clients/acme/.env')"
  [ "$status" -eq 0 ]
  run guard_paths
  [ "$output" = "$DEV/home/Development/Clients/acme/.env" ]
}

@test "hermes plugin: a relative path that leaves the cwd, or goes through a symlink and .., is passed as an absolute path" {
  command -v python3 >/dev/null || skip "python3 not installed"
  dev_tree
  export DEV
  TERMINAL_CWD="$DEV/Personal/p" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={"command": "cat ../../Clients/acme/.env && cat " + os.environ["DEV"] + "/open/link/../.env && ls ./x"}))
EOF
  [ "$output" = "None" ]
  run guard_paths
  [ "$output" = "$(printf '%s\n' "$DEV/Clients/acme/.env" "$DEV/Clients/acme/.env" "$DEV/Personal/p/x")" ]

  rm "$RELA_GUARD_JS"
  for command in "cat ../../Clients/acme/.env" "cat $DEV/open/link/../.env"; do
    export command
    TERMINAL_CWD="$DEV/Personal/p" run hermes <<'EOF'
print(plugin.pre_tool_call(tool_name="terminal", args={"command": os.environ["command"]})["message"])
EOF
    [[ "$output" == *"hermes is denied: $DEV/Clients/acme/.context/policy.yaml applies here"* ]]
  done
}

@test "hermes plugin: a quoted \$HOME joined to a bare path is one absolute path" {
  command -v python3 >/dev/null || skip "python3 not installed"
  HOME="$WORK/home" run hermes <<'EOF'
print(plugin.command_paths('cat "$HOME"/Development/Clients/acme/.env', "/tmp"))
EOF
  [ "$output" = "['$WORK/home/Development/Clients/acme/.env']" ]
}

@test "guard location: the PersonalOS checkout is used when it is the only one, and RELA_GUARD_JS still overrides" {
  mkdir -p "$WORK/home2/Development/Personal/PersonalOS/apps/rela/dist"
  touch "$WORK/home2/Development/Personal/PersonalOS/apps/rela/dist/guard.js"
  unset RELA_GUARD_JS
  HOME="$WORK/home2" run bash "$REPO/src/topics/claude/hooks/rela-guard.sh" <<< "$(bash_input "$WORK/open" "ls")"
  [ "$status" -eq 0 ]
  [ -f "$GUARD_ARGS" ]
  rm "$GUARD_ARGS"

  # The lowercase checkout wins when both exist
  mkdir -p "$WORK/home2/Development/Personal/personal-os/apps/rela/dist"
  touch "$WORK/home2/Development/Personal/personal-os/apps/rela/dist/guard.js"
  HOME="$WORK/home2" bash -c '. "$1"; printf "%s\n" "$RELA_GUARD_JS"' _ "$REPO/src/topics/rela/lib/guard.sh" > "$WORK/located"
  [ "$(cat "$WORK/located")" = "$WORK/home2/Development/Personal/personal-os/apps/rela/dist/guard.js" ]

  RELA_GUARD_JS="$WORK/guard/guard.js" HOME="$WORK/home2" bash -c '. "$1"; printf "%s\n" "$RELA_GUARD_JS"' _ "$REPO/src/topics/rela/lib/guard.sh" > "$WORK/located"
  [ "$(cat "$WORK/located")" = "$WORK/guard/guard.js" ]
}

@test "guard location: the Hermes plugin finds the PersonalOS checkout too" {
  command -v python3 >/dev/null || skip "python3 not installed"
  mkdir -p "$WORK/home2/Development/Personal/PersonalOS/apps/rela/dist"
  touch "$WORK/home2/Development/Personal/PersonalOS/apps/rela/dist/guard.js"
  unset RELA_GUARD_JS
  HOME="$WORK/home2" run hermes <<'EOF'
print(plugin.GUARD_JS)
EOF
  [ "$output" = "$WORK/home2/Development/Personal/PersonalOS/apps/rela/dist/guard.js" ]
}
