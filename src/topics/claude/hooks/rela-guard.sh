#!/bin/bash
# UserPromptSubmit and PreToolUse hook: refuses to work where a Rela .context/policy.yaml denies Claude Code
# (src/topics/rela). Checks the session cwd, any path the tool names and any absolute path inside a Bash command.
# Exit 2 blocks: a prompt is refused with the message shown to the user, a tool call with the message fed back to
# Claude. Where no policy covers a client checkout it allows, but shows a warning (once per prompt for the cwd).

guard_lib="${DOTFILES:-$HOME/.dotfiles}/src/topics/rela/lib/guard.sh"
[ -f "$guard_lib" ] || exit 0
# shellcheck source=src/topics/rela/lib/guard.sh
. "$guard_lib"

input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
[ -n "$cwd" ] || cwd=$PWD
event=$(printf '%s' "$input" | jq -r '.hook_event_name // empty')

# Paths in a Bash command: quoted or bare words (a quoted part and a bare part with no space between are one word),
# after any --flag= or VAR= prefix, with ~ and $HOME expanded. Absolute paths, and relative ones that start with ./ or
# contain a .. segment (those can leave the cwd), are kept; the shell below makes the relative ones absolute. Other
# relative paths resolve under the cwd, which is checked anyway. Paths built at run time (variables, globs, command
# substitution) are not seen: the guard stops accidents, not a determined bypass.
# shellcheck disable=SC2016
command_paths='
    (.tool_input.command // empty) | strings
    | scan("(?:\"(?:[^\"\\\\]|\\\\.)*\"|'"'"'[^'"'"']*'"'"'|[^\\s;|&()<>`\"'"'"'])+")
    | gsub("[\"'"'"']"; "")
    | sub("^[A-Za-z0-9_-]+="; "")
    | sub("^~(?=/|$)"; $home) | sub("^\\$\\{?HOME\\}?(?=/|$)"; $home)
    | select(startswith("/") or startswith("./") or test("(^|/)\\.\\.(/|$)"))'

paths=()
while IFS= read -r target; do
    [ -n "$target" ] && paths+=("$(rela_absolute_path "$target" "$cwd")")
done < <(printf '%s' "$input" | jq -r --arg home "$HOME" \
    "((.tool_input // {}) | .file_path, .path, .notebook_path | strings), ($command_paths)")

rela_guard claude-code "$cwd" "${paths[@]}" || exit 2

warn_targets=("${paths[@]}")
[ "$event" = UserPromptSubmit ] && warn_targets=("$cwd" "${paths[@]}")
warning=$(rela_unguarded_warning claude-code "${warn_targets[@]}")
[ -n "$warning" ] && jq -n --arg message "$warning" '{systemMessage: $message}'
exit 0
