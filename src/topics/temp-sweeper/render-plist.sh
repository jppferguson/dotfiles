#!/usr/bin/env bash
#
# Prints the temp-sweeper LaunchAgent plist to stdout, with the template's
# __HOME__ and __DOTFILES__ placeholders resolved for this machine. Used by
# install.sh to write the live plist and by update.sh to spot drift.
#
set -euo pipefail

TEMP_SWEEPER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$TEMP_SWEEPER_DIR/../../.." && pwd)"

# XML-escape the value (it lands inside <string> elements), then escape it as a
# sed replacement (\ & and the | delimiter); see claude/render-plist.sh for
# why this is sed rather than parameter expansion
escape_replacement() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' \
    -e 's/[\\&|]/\\&/g'
}

home_escaped="$(escape_replacement "$HOME")"
dotfiles_escaped="$(escape_replacement "$DOTFILES")"

sed -e "s|__HOME__|$home_escaped|g" -e "s|__DOTFILES__|$dotfiles_escaped|g" \
  "$TEMP_SWEEPER_DIR/com.jppferguson.temp-sweeper.plist.template"
