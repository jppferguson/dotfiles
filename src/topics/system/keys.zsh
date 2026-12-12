# Copy my public key to the clipboard: the ed25519 key the shared ssh config
# names when there is one, else the older RSA key. Success is reported only if
# pbcopy accepted it.
pubkey() {
  local key_file=~/.ssh/id_ed25519.pub
  [[ -r $key_file ]] || key_file=~/.ssh/id_rsa.pub
  if [[ ! -r $key_file ]]; then
    print -u2 -r -- "pubkey: public key not found (looked for ~/.ssh/id_ed25519.pub and ~/.ssh/id_rsa.pub)"
    return 1
  fi
  if ! pbcopy < $key_file; then
    print -u2 -r -- "pubkey: pbcopy failed"
    return 1
  fi
  print -r -- '=> Public key copied to pasteboard.'
}
