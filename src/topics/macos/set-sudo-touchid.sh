#!/usr/bin/env bash
#
# Enable Touch ID for sudo through /etc/pam.d/sudo_local.
#
# macOS ships /etc/pam.d/sudo with an include of sudo_local and a
# sudo_local.template whose pam_tid.so line is commented out; sudo_local itself
# survives OS updates, which /etc/pam.d/sudo does not. This creates sudo_local
# from the template with that one line enabled. It never edits /etc/pam.d/sudo.
#
# Safe to re-run:
# - not macOS, no include of sudo_local in sudo, or no usable template: no change, exit 0
# - sudo_local already has the active pam_tid.so line: no change, exit 0
# - sudo_local absent: created root:wheel 0444 via a temp file and one sudo call
# - sudo_local present in any other form: no change, guidance printed, exit 1
#   (PAM rules are order-sensitive, so an existing policy is left to its owner)
#
# MANUAL: run by hand (it is called from macos/first-run.sh, never from `dot macos`).
# Rollback: sudo rm /etc/pam.d/sudo_local. The password still works as a fallback.
#
# Test seams (bats runs it against a temp directory, never the real /etc):
#   SUDO_TOUCHID_PAM_DIR   directory holding sudo, sudo_local and the template (default /etc/pam.d)
#   SUDO_TOUCHID_ELEVATE   command that runs the privileged write (default sudo; empty runs it directly)
#   SUDO_TOUCHID_OWNER     owner:group of the created file (default root:wheel)
#   SUDO_TOUCHID_OS        overrides uname -s
#
###############################################################################

DOTFILES="${DOTFILES:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}"

# shellcheck disable=SC1091
. "$DOTFILES/src/functions/general"

pam_dir="${SUDO_TOUCHID_PAM_DIR:-/etc/pam.d}"
elevate="${SUDO_TOUCHID_ELEVATE-sudo}"
owner="${SUDO_TOUCHID_OWNER:-root:wheel}"
os_name="${SUDO_TOUCHID_OS:-$(uname -s)}"

pam_sudo="$pam_dir/sudo"
pam_local="$pam_dir/sudo_local"
pam_template="$pam_dir/sudo_local.template"

enabled_line='^auth[[:space:]]+sufficient[[:space:]]+pam_tid\.so([[:space:]]|$)'
commented_line='^#auth[[:space:]]+sufficient[[:space:]]+pam_tid\.so([[:space:]]|$)'

skip () {
  info "Touch ID for sudo: $1, nothing changed"
  exit 0
}

[ "$os_name" = "Darwin" ] || skip "not macOS"

[ -f "$pam_sudo" ] && grep -Eq '^auth[[:space:]]+include[[:space:]]+sudo_local([[:space:]]|$)' "$pam_sudo" \
  || skip "$pam_sudo does not include sudo_local"

[ -f "$pam_template" ] && grep -Eq "$commented_line" "$pam_template" \
  || skip "$pam_template is missing or has no commented pam_tid.so line"

if [ -e "$pam_local" ]; then
  if grep -Eq "$enabled_line" "$pam_local"; then
    skip "$pam_local already enables pam_tid.so"
  fi
  print_error "$pam_local already exists without the pam_tid.so line, leaving it alone." ""
  echo "Add this line yourself, above any other auth rule that should not run first:"
  echo "  auth       sufficient     pam_tid.so"
  exit 1
fi

staged="$(mktemp "${TMPDIR:-/tmp}/sudo_local.XXXXXX")" || exit 1
trap 'rm -f "$staged"' EXIT

sed -E 's/^#(auth[[:space:]]+sufficient[[:space:]]+pam_tid\.so)/\1/' "$pam_template" > "$staged" || exit 1

# One privileged call: place the file next to its destination, then rename it
# into place, so a failed write never leaves a half-written sudo_local.
# shellcheck disable=SC2016
if ! $elevate sh -c '
  staged="$1"; dest="$2"; owner="$3"; partial="$dest.partial.$$"
  if install -m 0444 -o "${owner%%:*}" -g "${owner##*:}" "$staged" "$partial" && mv "$partial" "$dest"; then
    exit 0
  fi
  rm -f "$partial"
  exit 1
' sh "$staged" "$pam_local" "$owner"; then
  print_error "Could not create $pam_local, nothing was changed" ""
  exit 1
fi

print_success "Touch ID enabled for sudo ($pam_local). Roll back with: sudo rm $pam_local"
