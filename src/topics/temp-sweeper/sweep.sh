#!/usr/bin/env bash
#
# Removes the temp entries that test runs leak and never clean up. Run hourly
# by the com.jppferguson.temp-sweeper LaunchAgent, which appends this output to
# ~/Library/Logs/temp-sweeper.log. Only these shapes are swept, each once it has
# been idle past a threshold:
#
# - Vitest/Vite build dirs: 21-character nanoid names holding client/ or ssr/,
#   in /private/tmp and the user temp dir, idle for 6 hours
# - node-compile-cache in both roots, idle for a day or over 1G
# - test fixtures with known prefixes, in the user temp dir only, idle for 2 days
# - Codex CLI's per-run .com.openai.codex* entries, in the user temp dir only,
#   idle for a day
# - rela-registry*, zeb_def_ipc_* (stale Zed IPC sockets) and
#   playwright_chromiumdev_profile* in both roots, idle for a day
#
# Idle means nothing anywhere inside the entry changed within the threshold, so
# a long run that is still writing is never swept. Anything else is left alone,
# and symlinks are never followed out of the temp roots.
#
# Usage: sweep.sh [--dry-run]
#
set -euo pipefail
# dotglob so the hidden .com.openai.codex* entries are seen; no other rule
# matches a name starting with a dot
shopt -s nullglob dotglob

dry_run=false
case "${1:-}" in
  --dry-run) dry_run=true ;;
  "") ;;
  *)
    echo "Usage: $(basename "$0") [--dry-run]" >&2
    exit 2
    ;;
esac

# launchd jobs get a different TMPDIR from an interactive shell, so the user
# temp dir is resolved explicitly. The TEMP_SWEEPER_* overrides are for tests
system_tmp="${TEMP_SWEEPER_SYSTEM_TMP:-/private/tmp}"
user_tmp="${TEMP_SWEEPER_USER_TMP:-$(getconf DARWIN_USER_TEMP_DIR)}"
user_tmp="${user_tmp%/}"
cache_max_kb="${TEMP_SWEEPER_CACHE_MAX_KB:-$((1024 * 1024))}"

nanoid_pattern='^[A-Za-z0-9_-]{21}$'
fixture_prefixes=(wd- watchdog- doc-counts- swap-rate-streak- caddy-host- strip-build-)
leak_prefixes=(rela-registry zeb_def_ipc_ playwright_chromiumdev_profile)

removed_count=0
failed_count=0
freed_kb=0

log_line() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

format_kb() {
  awk -v kb="$1" 'BEGIN { split("K M G T", unit, " "); i = 1; while (kb >= 1024 && i < 4) { kb /= 1024; i++ } printf "%.1f%s", kb, unit[i] }'
}

# du never follows symlinks unless told to, so a link out of the root adds nothing
size_kb() {
  local kb
  kb="$(du -sk "$1" 2>/dev/null | awk '{ print $1 }')" || true
  echo "${kb:-0}"
}

# True when nothing in the entry, itself included, changed in the last $2
# minutes. find does not follow symlinks by default. A find error (say an
# unreadable subdirectory in another user's dir) counts as not idle, since it
# may hide a fresh file
idle_for_minutes() {
  local recent
  recent="$(find "$1" -mmin "-$2" -print -quit 2>/dev/null)" || return 1
  [ -z "$recent" ]
}

has_build_output() {
  local sub
  for sub in client ssr; do
    if [ -d "$1/$sub" ] && [ ! -L "$1/$sub" ]; then
      return 0
    fi
  done
  return 1
}

# True when $1 starts with any of the remaining arguments
has_prefix() {
  local name="$1" prefix
  shift
  for prefix in "$@"; do
    if [[ $name == "$prefix"* ]]; then
      return 0
    fi
  done
  return 1
}

sweep_entry() {
  local path="$1" kb
  kb="$(size_kb "$path")"
  if [ "$dry_run" = true ]; then
    log_line "would remove $path ($((kb * 1024)) bytes, $(format_kb "$kb"))"
  elif rm -rf -- "$path" 2>/dev/null; then
    log_line "removed $path ($((kb * 1024)) bytes, $(format_kb "$kb"))"
  else
    log_line "failed to remove $path"
    failed_count=$((failed_count + 1))
    return 0
  fi
  removed_count=$((removed_count + 1))
  freed_kb=$((freed_kb + kb))
}

sweep_root() {
  local root="$1" entry name
  if [ ! -d "$root" ]; then
    return 0
  fi
  for entry in "$root"/*; do
    # A symlink may point outside the temp root, so it is never swept or entered
    if [ -L "$entry" ]; then
      continue
    fi
    name="${entry##*/}"
    if [ "$name" = node-compile-cache ] && [ -d "$entry" ]; then
      if idle_for_minutes "$entry" $((24 * 60)) || [ "$(size_kb "$entry")" -gt "$cache_max_kb" ]; then
        sweep_entry "$entry"
      fi
    elif [[ $name =~ $nanoid_pattern ]] && [ -d "$entry" ] && has_build_output "$entry"; then
      if idle_for_minutes "$entry" $((6 * 60)); then
        sweep_entry "$entry"
      fi
    elif [ "$root" = "$user_tmp" ] && has_prefix "$name" "${fixture_prefixes[@]}"; then
      if idle_for_minutes "$entry" $((2 * 24 * 60)); then
        sweep_entry "$entry"
      fi
    elif { [ "$root" = "$user_tmp" ] && has_prefix "$name" .com.openai.codex; } ||
      has_prefix "$name" "${leak_prefixes[@]}"; then
      if idle_for_minutes "$entry" $((24 * 60)); then
        sweep_entry "$entry"
      fi
    fi
  done
}

sweep_root "$system_tmp"
sweep_root "$user_tmp"

if [ "$dry_run" = true ]; then
  log_line "dry run: would remove $removed_count entries, freeing $((freed_kb * 1024)) bytes ($(format_kb "$freed_kb"))"
else
  log_line "removed $removed_count entries, freed $((freed_kb * 1024)) bytes ($(format_kb "$freed_kb")), $failed_count failed"
fi
