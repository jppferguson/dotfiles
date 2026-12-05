#!/usr/bin/env bash
#
# Lists blocks that CLI installers appended to the shell rc files, so the
# fold-installer-cruft skill can propose where each one belongs. Read-only.
#
# Usage: scan.sh [rc-file ...]
#   With no arguments, scans ~/.zshrc ~/.zprofile ~/.zshenv ~/.bash_profile
#   ~/.bashrc. Duplicates are looked up in $DOTFILES/src/topics (default
#   ~/.dotfiles).
#
# Output is tab-separated, one record per line:
#   block   <n> <rc-file> <source> <start>-<end> <signature>
#   line    <n> <lineno> <status> <text>
#   unknown <rc-file> <lineno> <reason> <text>
# where <source> is the file the rc path resolves to, <signature> is one of
# added-by, initialize, kimi-code or following-lines, and <status> is marker
# (a signature or closing line), comment, new, or dup:<where> for an exact
# copy (ignoring surrounding whitespace) of a line in a topic file, outside
# the blocks in a scanned rc file, or earlier in another block.
# No output means nothing was found.

set -euo pipefail

DOTFILES="${DOTFILES:-$HOME/.dotfiles}"
DOTFILES="${DOTFILES%/}"

resolve_path() {
  local target="$1" link
  while [ -L "$target" ]; do
    link="$(readlink "$target")"
    case "$link" in
      /*) target="$link" ;;
      *) target="$(dirname "$target")/$link" ;;
    esac
  done
  printf '%s\n' "$target"
}

if [ "$#" -eq 0 ]; then
  set -- "$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.zshenv" "$HOME/.bash_profile" "$HOME/.bashrc"
fi

# One stream for awk: topic lines (T), then each rc file (F) and its lines (L).
# This skill's own files are left out of the topic index, since they quote the
# signatures.
emit_stream() {
  local topic_file rc_file
  if [ -d "$DOTFILES/src/topics" ]; then
    while IFS= read -r topic_file; do
      awk -v where="${topic_file#"$DOTFILES"/}" '{ printf "T\t%s:%d\t%s\n", where, FNR, $0 }' "$topic_file"
    done < <(find "$DOTFILES/src/topics" -type f \( -name '*.zsh' -o -name '*.sh' \) -not -path '*/agentrc.symlink/*' | sort)
  fi
  for rc_file in "$@"; do
    [ -f "$rc_file" ] || continue
    printf 'F\t%s\t%s\n' "$rc_file" "$(resolve_path "$rc_file")"
    awk '{ printf "L\t%s\n", $0 }' "$rc_file"
  done
}

emit_stream "$@" | awk '
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function after_fields(s, n,   i) { for (i = 0; i < n; i++) s = substr(s, index(s, "\t") + 1); return s }
function signature_of(t) {
  if (t ~ /^# >>> .* initialize >>>/) return "initialize"
  if (t ~ /^# Added by /) return "added-by"
  if (t ~ /^# kimi-code/) return "kimi-code"
  if (t ~ /^# The following lines have been added by /) return "following-lines"
  return ""
}
function open_block(sig, text) {
  nb++
  blk_file[nb] = rc; blk_src[nb] = src; blk_sig[nb] = sig
  blk_start[nb] = lineno; blk_end[nb] = lineno; blk_n[nb] = 0
  current = nb
  add_line(text, "marker")
}
function add_line(text, role,   i) {
  i = ++blk_n[nb]
  bl_no[nb, i] = lineno; bl_txt[nb, i] = text; bl_role[nb, i] = role
  blk_end[nb] = lineno
}
function close_block() {
  # an initialize block without its closing marker is not trusted as a block
  if (current && blk_sig[current] == "initialize" && !closed_init) {
    nu++
    un_file[nu] = blk_file[current]; un_no[nu] = blk_start[current]
    un_reason[nu] = "initialize block has no closing marker"; un_txt[nu] = bl_txt[current, 1]
    nb--
  }
  current = 0; closed_init = 0
}
BEGIN { nb = 0; nu = 0; current = 0 }
$1 == "T" { t = trim(after_fields($0, 2)); if (t != "" && !(t in topic)) topic[t] = $2; next }
$1 == "F" { close_block(); rc = $2; src = $3; lineno = 0; next }
$1 == "L" {
  text = after_fields($0, 1); t = trim(text); lineno++
  if (current && blk_sig[current] == "initialize") {
    if (t ~ /^# <<< .* initialize <<</) { add_line(text, "marker"); closed_init = 1; close_block() }
    else add_line(text, "body")
    next
  }
  sig = signature_of(t)
  if (sig != "") { close_block(); open_block(sig, text); next }
  if (current) {
    if (t == "") close_block()
    else add_line(text, "body")
    next
  }
  if (t == "" || t ~ /^#/) next
  if (!(t in outside)) outside[t] = src ":" lineno
  if (t ~ /\/(Users|home)\/[^\/ "$]+\//) {
    nu++
    un_file[nu] = rc; un_no[nu] = lineno
    un_reason[nu] = "hardcoded home path with no installer signature"; un_txt[nu] = text
  }
  next
}
END {
  close_block()
  for (b = 1; b <= nb; b++) {
    printf "block\t%d\t%s\t%s\t%d-%d\t%s\n", b, blk_file[b], blk_src[b], blk_start[b], blk_end[b], blk_sig[b]
    for (i = 1; i <= blk_n[b]; i++) {
      t = trim(bl_txt[b, i])
      if (bl_role[b, i] == "marker") status = "marker"
      else if (t == "") continue
      else if (t ~ /^#/) status = "comment"
      else if (t in topic) status = "dup:" topic[t]
      else if (t in outside) status = "dup:" outside[t]
      else if (t in seen) status = "dup:" seen[t]
      else { status = "new"; seen[t] = blk_src[b] ":" bl_no[b, i] }
      printf "line\t%d\t%d\t%s\t%s\n", b, bl_no[b, i], status, bl_txt[b, i]
    }
  }
  for (u = 1; u <= nu; u++)
    printf "unknown\t%s\t%d\t%s\t%s\n", un_file[u], un_no[u], un_reason[u], un_txt[u]
}
'
