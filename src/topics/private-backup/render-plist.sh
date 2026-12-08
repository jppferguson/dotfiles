#!/usr/bin/env bash
#
# Prints the private-backup LaunchAgent plist to stdout, with the template's
# __HOME__ and __DOTFILES__ placeholders resolved for this machine and
# __WATCH_PATHS__ replaced by one WatchPaths entry per file in paths.txt. Used
# by install.sh to write the live plist and by update.sh to spot drift.
#
set -euo pipefail

TOPIC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$TOPIC_DIR/../../.." && pwd)"

xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# XML-escape the value, then escape it as a sed replacement (\ & and the |
# delimiter); see claude/render-plist.sh for why this is sed rather than
# parameter expansion
escape_replacement() {
  xml_escape "$1" | sed -e 's/[\\&|]/\\&/g'
}

home_escaped="$(escape_replacement "$HOME")"
dotfiles_escaped="$(escape_replacement "$DOTFILES")"

sed -e "s|__HOME__|$home_escaped|g" -e "s|__DOTFILES__|$dotfiles_escaped|g" \
  "$TOPIC_DIR/com.jppferguson.private-backup.plist.template" |
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$line" = "__WATCH_PATHS__" ]; then
      while IFS= read -r rel || [ -n "$rel" ]; do
        case "$rel" in "" | "#"*) continue ;; esac
        printf '        <string>%s</string>\n' "$(xml_escape "$HOME/$rel")"
      done < "$TOPIC_DIR/paths.txt"
    else
      printf '%s\n' "$line"
    fi
  done
