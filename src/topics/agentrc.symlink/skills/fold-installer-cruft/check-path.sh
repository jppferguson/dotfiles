#!/usr/bin/env bash
#
# Before/after check for the fold-installer-cruft skill: records the login
# shell PATH and where each rc file points, then compares a later run with it.
#
# Usage: check-path.sh snapshot <dir> [rc-file ...]
#        check-path.sh compare <dir> [rc-file ...]
#   rc files default to the five the scanner reads.
#
# PATH comes from zsh -lic 'echo $PATH' in a clean environment (env -i), so
# the result depends only on the dotfiles, not on what this shell inherited.
# compare fails (exit 1) when that shell errors or writes to stderr, when an
# entry from the snapshot is missing, when an entry is duplicated more often
# than before (duplicates already in the snapshot are reported, not failed),
# or when an rc file no longer points where it did.

set -uo pipefail

usage() {
  echo "Usage: check-path.sh snapshot|compare <dir> [rc-file ...]" >&2
  exit 2
}

[ "$#" -ge 2 ] || usage
mode="$1"
state_dir="$2"
shift 2
if [ "$#" -eq 0 ]; then
  set -- "$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.zshenv" "$HOME/.bash_profile" "$HOME/.bashrc"
fi

zsh_bin="$(command -v zsh)" || { echo "zsh not found" >&2; exit 2; }

# Writes PATH entries, one per line, to $1 and the shell's stderr to $2.
# The last stdout line is used, in case interactive start-up prints anything.
capture_path() {
  local stdout status
  # shellcheck disable=SC2016 # $PATH is for the inner zsh to expand
  stdout="$(env -i HOME="$HOME" USER="${USER:-}" LOGNAME="${LOGNAME:-}" TERM="${TERM:-xterm-256color}" SHELL="$zsh_bin" \
    "$zsh_bin" -lic 'echo $PATH' 2>"$2" </dev/null)"
  status=$?
  printf '%s\n' "$stdout" | tail -n 1 | tr ':' '\n' | sed '/^$/d' > "$1"
  return "$status"
}

record_links() {
  local rc_file
  for rc_file in "$@"; do
    if [ -L "$rc_file" ]; then
      printf '%s -> %s\n' "$rc_file" "$(readlink "$rc_file")"
    elif [ -e "$rc_file" ]; then
      printf '%s (regular file)\n' "$rc_file"
    else
      printf '%s (missing)\n' "$rc_file"
    fi
  done
}

case "$mode" in
  snapshot)
    mkdir -p "$state_dir"
    if ! capture_path "$state_dir/path" "$state_dir/path.err" || [ -s "$state_dir/path.err" ]; then
      echo "Login shell already reports errors before any change:" >&2
      cat "$state_dir/path.err" >&2
      exit 1
    fi
    record_links "$@" > "$state_dir/links"
    echo "Snapshot saved to $state_dir ($(wc -l < "$state_dir/path" | tr -d ' ') PATH entries)"
    ;;
  compare)
    [ -f "$state_dir/path" ] && [ -f "$state_dir/links" ] || { echo "No snapshot in $state_dir" >&2; exit 2; }
    failed=0
    if ! capture_path "$state_dir/path.after" "$state_dir/path.after.err"; then
      echo "FAIL: zsh -lic exited non-zero"
      failed=1
    fi
    if [ -s "$state_dir/path.after.err" ]; then
      echo "FAIL: login shell wrote errors:"
      sed 's/^/  /' "$state_dir/path.after.err"
      failed=1
    fi

    lost="$(grep -vxF -f "$state_dir/path.after" "$state_dir/path" || true)"
    if [ -n "$lost" ]; then
      echo "FAIL: PATH lost entries:"
      while IFS= read -r entry; do
        if [ -d "$entry" ]; then echo "  $entry"; else echo "  $entry (directory does not exist)"; fi
      done <<< "$lost"
      failed=1
    fi

    duplicates="$(awk '
      FNR == NR { before[$0]++; next }
      { after[$0]++ }
      END { for (entry in after) if (after[entry] > 1) printf "%s\t%d\t%d\n", entry, (entry in before ? before[entry] : 0), after[entry] }
    ' "$state_dir/path" "$state_dir/path.after" | sort)"
    while IFS=$'\t' read -r entry before_count after_count; do
      [ -n "$entry" ] || continue
      if [ "$after_count" -gt "$before_count" ]; then
        echo "FAIL: duplicate PATH entry introduced: $entry (${before_count}x before, ${after_count}x now)"
        failed=1
      else
        echo "note: $entry was already duplicated before the run (${after_count}x)"
      fi
    done <<< "$duplicates"

    record_links "$@" > "$state_dir/links.after"
    if ! diff -u "$state_dir/links" "$state_dir/links.after" > "$state_dir/links.diff"; then
      echo "FAIL: rc file links changed:"
      sed 's/^/  /' "$state_dir/links.diff"
      failed=1
    fi

    echo
    ls -l "$@" 2>&1
    echo
    if [ "$failed" -eq 0 ]; then
      echo "OK: $(wc -l < "$state_dir/path.after" | tr -d ' ') PATH entries (was $(wc -l < "$state_dir/path" | tr -d ' ')), nothing lost, no duplicates introduced, rc links unchanged"
    fi
    exit "$failed"
    ;;
  *)
    usage
    ;;
esac
