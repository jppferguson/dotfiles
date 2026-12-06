#!/usr/bin/env bats
#
# Covers src/topics/mise/install.sh with mise, curl and uname stubbed on a
# minimal PATH and HOME pointed at a scratch dir, so nothing is installed.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export DOTFILES="$REPO"
  export HOME="$BATS_TEST_TMPDIR/home"
  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$HOME" "$STUBS"
  export PATH="$STUBS:/usr/bin:/bin"
}

stub_mise() {
  cat > "$1" <<'STUB'
#!/bin/sh
echo "mise $* (in $PWD)" >> "$BATS_TEST_TMPDIR/mise.log"
STUB
  chmod +x "$1"
}

@test "mise install.sh: moves an unmanaged ~/.tool-versions aside and installs from \$HOME" {
  stub_mise "$STUBS/mise"
  echo "nodejs 24.14.0" > "$HOME/.tool-versions"
  run bash "$REPO/src/topics/mise/install.sh"
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.tool-versions" ]
  grep -q "nodejs 24.14.0" "$HOME/.tool-versions.asdf-backup"
  grep -q "mise install (in $HOME)" "$BATS_TEST_TMPDIR/mise.log"
}

@test "mise install.sh: installs the repo's validate tools from \$DOTFILES" {
  stub_mise "$STUBS/mise"
  run bash "$REPO/src/topics/mise/install.sh"
  [ "$status" -eq 0 ]
  grep -q "mise install (in $REPO)" "$BATS_TEST_TMPDIR/mise.log"
}

@test "mise install.sh: links the tracked global config before installing" {
  stub_mise "$STUBS/mise"
  run bash "$REPO/src/topics/mise/install.sh"
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.config/mise/config.toml")" = "$REPO/src/topics/mise/.config/mise/config.toml.symlink" ]
}

@test "mise install.sh: leaves an existing real config alone and warns" {
  stub_mise "$STUBS/mise"
  mkdir -p "$HOME/.config/mise"
  echo '[tools]' > "$HOME/.config/mise/config.toml"
  run bash "$REPO/src/topics/mise/install.sh"
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.config/mise/config.toml" ]
  [[ "$output" == *"run \`dot symlink\`"* ]]
}

@test "mise install.sh: leaves a symlinked ~/.tool-versions in place" {
  stub_mise "$STUBS/mise"
  echo "node 24" > "$BATS_TEST_TMPDIR/pins"
  ln -s "$BATS_TEST_TMPDIR/pins" "$HOME/.tool-versions"
  run bash "$REPO/src/topics/mise/install.sh"
  [ "$status" -eq 0 ]
  [ -L "$HOME/.tool-versions" ]
  [ ! -e "$HOME/.tool-versions.asdf-backup" ]
}

@test "mise install.sh: on Linux arm64 fetches the release binary into ~/.local/bin" {
  printf '#!/bin/sh\ncase "$1" in -s) echo Linux ;; -m) echo aarch64 ;; esac\n' > "$STUBS/uname"
  cat > "$STUBS/curl" <<'STUB'
#!/bin/sh
echo "curl $*" >> "$BATS_TEST_TMPDIR/curl.log"
while [ "$#" -gt 0 ]; do
  [ "$1" = -o ] && out=$2
  shift
done
printf '#!/bin/sh\necho "mise $* (in $PWD)" >> "$BATS_TEST_TMPDIR/mise.log"\n' > "$out"
STUB
  chmod +x "$STUBS/uname" "$STUBS/curl"
  run bash "$REPO/src/topics/mise/install.sh"
  [ "$status" -eq 0 ]
  grep -q "https://mise.jdx.dev/mise-latest-linux-arm64" "$BATS_TEST_TMPDIR/curl.log"
  [ -x "$HOME/.local/bin/mise" ]
  grep -q "mise install (in $HOME)" "$BATS_TEST_TMPDIR/mise.log"
}

@test "mise install.sh: a failed download leaves no partial binary behind" {
  printf '#!/bin/sh\ncase "$1" in -s) echo Linux ;; -m) echo x86_64 ;; esac\n' > "$STUBS/uname"
  printf '#!/bin/sh\nwhile [ "$#" -gt 0 ]; do [ "$1" = -o ] && : > "$2"; shift; done\nexit 22\n' > "$STUBS/curl"
  chmod +x "$STUBS/uname" "$STUBS/curl"
  run bash "$REPO/src/topics/mise/install.sh"
  [[ "$output" == *"Downloading mise failed"* ]]
  [ ! -e "$HOME/.local/bin/mise" ]
}
