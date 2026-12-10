#!/usr/bin/env bats
#
# Covers the pubkey function in src/topics/system/keys.zsh.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME/.ssh" "$BATS_TEST_TMPDIR/bin"
  export PBCOPY_OUT="$BATS_TEST_TMPDIR/pbcopy.out"
  export PBCOPY_CALLS="$BATS_TEST_TMPDIR/pbcopy.calls"
  cat > "$BATS_TEST_TMPDIR/bin/pbcopy" <<'STUB'
#!/bin/sh
echo called >> "$PBCOPY_CALLS"
[ -n "$PBCOPY_FAIL" ] && exit 1
cat > "$PBCOPY_OUT"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/pbcopy"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

# The public key the shared ssh config points at, inside the temp HOME.
identity_pub() {
  local identity
  identity="$(awk '$1 == "IdentityFile" { print $2; exit }' "$REPO/src/topics/ssh/.ssh/config.symlink")"
  printf '%s.pub' "${identity/#\~/$HOME}"
}

run_pubkey() {
  run zsh -f -c '. "$1"; pubkey' _ "$REPO/src/topics/system/keys.zsh"
}

@test "pubkey: copies the exact bytes of the key named by the ssh config" {
  printf 'ssh-ed25519 AAAAC3Nza test@example' > "$(identity_pub)"
  printf 'ssh-rsa LEGACY' > "$HOME/.ssh/id_rsa.pub"
  run_pubkey
  [ "$status" -eq 0 ]
  [ "$output" = "=> Public key copied to pasteboard." ]
  cmp "$PBCOPY_OUT" "$(identity_pub)"
}

@test "pubkey: a missing key errors, returns non-zero and does not call pbcopy" {
  run_pubkey
  [ "$status" -ne 0 ]
  [[ "$output" == *"not found"* ]]
  [[ "$output" != *"copied"* ]]
  [ ! -e "$PBCOPY_CALLS" ]
}

@test "pubkey: a failing pbcopy returns non-zero and prints no success message" {
  printf 'ssh-ed25519 AAAAC3Nza test@example' > "$(identity_pub)"
  PBCOPY_FAIL=1 run_pubkey
  [ "$status" -ne 0 ]
  [[ "$output" != *"copied"* ]]
}
