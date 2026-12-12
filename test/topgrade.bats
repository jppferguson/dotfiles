#!/usr/bin/env bats
#
# Covers what topgrade.toml wires into dot update beyond topgrade's own steps.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
CONFIG="$REPO/src/topics/topgrade/.config/topgrade.toml.symlink"

@test "topgrade.toml runs prezto update.sh, which also updates the submodules" {
  grep -q 'src/topics/prezto/update.sh' "$CONFIG"
  grep -q 'git submodule update' "$REPO/src/topics/prezto/update.sh"
}

@test "topgrade.toml pulls the zsh-z clone that the z topic installs" {
  grep -q '"~/.zprezto-contrib/zsh-z"' "$CONFIG"
  grep -q '.zprezto-contrib/zsh-z' "$REPO/src/topics/z/install.sh"
}

@test "topgrade.toml restarts the ollama server after brew upgrades it" {
  grep -q 'kickstart -k "$agent"' "$CONFIG"
  grep -q 'com.jamie.ollama' "$CONFIG"
}

@test "topgrade reads topgrade.toml: an unknown step name would make it fall back to its defaults" {
  command -v topgrade > /dev/null || skip "topgrade not installed"
  run topgrade --config "$CONFIG" --dry-run --only custom_commands
  [[ "$output" != *"Failed to deserialize"* ]]
}
