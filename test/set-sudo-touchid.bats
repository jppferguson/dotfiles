#!/usr/bin/env bats
#
# Covers src/topics/macos/set-sudo-touchid.sh against a fixture pam.d directory
# with the privileged step run directly, so the real /etc/pam.d is never read
# for writing and sudo is never invoked.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SCRIPT="$REPO/src/topics/macos/set-sudo-touchid.sh"

setup() {
  export DOTFILES="$REPO"
  PAM="$BATS_TEST_TMPDIR/pam.d"
  mkdir -p "$PAM" "$BATS_TEST_TMPDIR/tmp"
  printf '# sudo: auth account password session\nauth       include        sudo_local\nauth       sufficient     pam_smartcard.so\nauth       required       pam_opendirectory.so\n' > "$PAM/sudo"
  printf '# sudo_local: local config file which survives system update and is included for sudo\n# uncomment following line to enable Touch ID for sudo\n#auth       sufficient     pam_tid.so\n' > "$PAM/sudo_local.template"
  export SUDO_TOUCHID_PAM_DIR="$PAM" SUDO_TOUCHID_ELEVATE="" SUDO_TOUCHID_OS="Darwin"
  export SUDO_TOUCHID_OWNER="$(id -un):$(id -gn)" TMPDIR="$BATS_TEST_TMPDIR/tmp"
  cp "$PAM/sudo" "$BATS_TEST_TMPDIR/sudo.orig"
}

@test "set-sudo-touchid: creates sudo_local from the template with the line enabled, mode 0444" {
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ -f "$PAM/sudo_local" ]
  grep -Eq '^auth[[:space:]]+sufficient[[:space:]]+pam_tid\.so$' "$PAM/sudo_local"
  [ "$(grep -c '^#auth' "$PAM/sudo_local")" -eq 0 ]
  [ "$(ls -l "$PAM/sudo_local" | cut -c1-10)" = "-r--r--r--" ]
  cmp "$BATS_TEST_TMPDIR/sudo.orig" "$PAM/sudo"
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
}

@test "set-sudo-touchid: leaves a file that already enables pam_tid.so alone" {
  printf 'auth       sufficient     pam_tid.so\n' > "$PAM/sudo_local"
  cp "$PAM/sudo_local" "$BATS_TEST_TMPDIR/before"

  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/before" "$PAM/sudo_local"
}

@test "set-sudo-touchid: a second run leaves the file byte-identical" {
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  cp "$PAM/sudo_local" "$BATS_TEST_TMPDIR/after-first"

  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/after-first" "$PAM/sudo_local"
}

@test "set-sudo-touchid: an existing sudo_local in another form is untouched, exits non-zero and prints the line to add" {
  printf '# custom policy\nauth       required       pam_deny.so\n' > "$PAM/sudo_local"
  cp "$PAM/sudo_local" "$BATS_TEST_TMPDIR/before"

  run bash "$SCRIPT"
  [ "$status" -ne 0 ]
  cmp "$BATS_TEST_TMPDIR/before" "$PAM/sudo_local"
  [[ "$output" == *"auth       sufficient     pam_tid.so"* ]]
}

@test "set-sudo-touchid: a commented pam_tid.so line in sudo_local does not count as enabled" {
  printf '#auth       sufficient     pam_tid.so\n' > "$PAM/sudo_local"

  run bash "$SCRIPT"
  [ "$status" -ne 0 ]
  [ "$(cat "$PAM/sudo_local")" = "#auth       sufficient     pam_tid.so" ]
}

@test "set-sudo-touchid: does nothing when sudo does not include sudo_local" {
  printf 'auth       required       pam_opendirectory.so\n' > "$PAM/sudo"

  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$PAM/sudo_local" ]
  [ "$(cat "$PAM/sudo")" = "auth       required       pam_opendirectory.so" ]
}

@test "set-sudo-touchid: does nothing when the template is missing" {
  rm "$PAM/sudo_local.template"

  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$PAM/sudo_local" ]
}

@test "set-sudo-touchid: does nothing when the template has no commented pam_tid.so line" {
  printf '# nothing here\n' > "$PAM/sudo_local.template"

  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$PAM/sudo_local" ]
}

@test "set-sudo-touchid: does nothing on a system that is not macOS" {
  run env SUDO_TOUCHID_OS=Linux bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$PAM/sudo_local" ]
}

@test "set-sudo-touchid: a failed privileged write leaves no sudo_local and no partial file" {
  chmod 555 "$PAM"

  run bash "$SCRIPT"
  chmod 755 "$PAM"
  [ "$status" -ne 0 ]
  [ ! -e "$PAM/sudo_local" ]
  [ -z "$(ls "$PAM" | grep partial || true)" ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
}

@test "set-sudo-touchid: never writes /etc/pam.d/sudo" {
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/sudo.orig" "$PAM/sudo"
  [ "$(ls "$PAM" | sort | tr '\n' ' ')" = "sudo sudo_local sudo_local.template " ]
}
