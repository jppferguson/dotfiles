# Pipe my public key to my clipboard.
# The ed25519 key when there is one, else the older RSA key.
pubkey() {
  local key="$HOME/.ssh/id_ed25519.pub"
  [[ -f "$key" ]] || key="$HOME/.ssh/id_rsa.pub"
  pbcopy < "$key" && echo "=> Public key copied to pasteboard."
}