#!/usr/bin/env bats
#
# Covers src/script/bootstrap's install_dotfiles/link_file symlink mapping.
# The bottom-of-file create_localrc/setup_gitconfig/install_dotfiles calls are
# guarded (BASH_SOURCE == $0) so sourcing this file only defines functions -
# it must never prompt for input or touch the real $HOME.

BOOTSTRAP="$(cd "$BATS_TEST_DIRNAME/.." && pwd)/src/script/bootstrap"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  # bootstrap loads its functions from $DOTFILES, which a login shell points at the installed checkout, not this one
  export DOTFILES="${BOOTSTRAP%/src/script/bootstrap}"
  . "$BOOTSTRAP"
}

# install_dotfiles() <.symlink layout under DOTFILES_TOPIC_ROOT>
#######################################

@test "install_dotfiles(): links a bare name.symlink to \$HOME/.name" {
  DOTFILES_TOPIC_ROOT="$BATS_TEST_TMPDIR/topics"
  mkdir -p "$DOTFILES_TOPIC_ROOT/sometopic"
  echo content > "$DOTFILES_TOPIC_ROOT/sometopic/name.symlink"

  install_dotfiles

  [ -L "$HOME/.name" ]
  [ "$(readlink "$HOME/.name")" = "$DOTFILES_TOPIC_ROOT/sometopic/name.symlink" ]
}

@test "install_dotfiles(): links a nested subdir/file.symlink preserving structure under \$HOME" {
  DOTFILES_TOPIC_ROOT="$BATS_TEST_TMPDIR/topics"
  mkdir -p "$DOTFILES_TOPIC_ROOT/sometopic/subdir"
  echo content > "$DOTFILES_TOPIC_ROOT/sometopic/subdir/file.symlink"

  install_dotfiles

  [ -L "$HOME/subdir/file" ]
  [ "$(readlink "$HOME/subdir/file")" = "$DOTFILES_TOPIC_ROOT/sometopic/subdir/file.symlink" ]
}

@test "install_dotfiles(): symlinks a whole directory when the .symlink itself is a directory" {
  DOTFILES_TOPIC_ROOT="$BATS_TEST_TMPDIR/topics"
  mkdir -p "$DOTFILES_TOPIC_ROOT/sometopic/tool.symlink"
  echo inner > "$DOTFILES_TOPIC_ROOT/sometopic/tool.symlink/innerfile"

  install_dotfiles

  [ -L "$HOME/.tool" ]
  [ -f "$HOME/.tool/innerfile" ]
}

@test "install_dotfiles(): links a depth-4 .config/tool/file.symlink (the ghostty shape)" {
  DOTFILES_TOPIC_ROOT="$BATS_TEST_TMPDIR/topics"
  mkdir -p "$DOTFILES_TOPIC_ROOT/ghostty/.config/ghostty"
  echo content > "$DOTFILES_TOPIC_ROOT/ghostty/.config/ghostty/config.symlink"

  install_dotfiles

  [ "$(readlink "$HOME/.config/ghostty/config")" = "$DOTFILES_TOPIC_ROOT/ghostty/.config/ghostty/config.symlink" ]
}

# link_file() <src> <dst> - pre-existing destination branches
#######################################

@test "link_file(): skip_all leaves an existing destination untouched" {
  local src="$BATS_TEST_TMPDIR/src.symlink"
  local dst="$HOME/existing"
  echo source > "$src"
  echo original > "$dst"

  skip_all=true overwrite_all=false backup_all=false
  link_file "$src" "$dst"

  [ ! -L "$dst" ]
  [ "$(cat "$dst")" = original ]
}

@test "link_file(): overwrite_all replaces an existing destination with a symlink" {
  local src="$BATS_TEST_TMPDIR/src.symlink"
  local dst="$HOME/existing"
  echo source > "$src"
  echo original > "$dst"

  overwrite_all=true backup_all=false skip_all=false
  link_file "$src" "$dst"

  [ -L "$dst" ]
  [ "$(readlink "$dst")" = "$src" ]
}

@test "link_file(): backup_all moves the existing destination into BACKUP_DIR before linking" {
  local src="$BATS_TEST_TMPDIR/src.symlink"
  local dst="$HOME/existing"
  echo source > "$src"
  echo original > "$dst"

  backup_all=true overwrite_all=false skip_all=false
  link_file "$src" "$dst"

  [ -L "$dst" ]
  [ "$(readlink "$dst")" = "$src" ]
  [ "$(cat "$BACKUP_DIR/existing")" = original ]
}

@test "install_dotfiles(): the existing-file prompt reads the answer from stdin, not the find loop" {
  DOTFILES_TOPIC_ROOT="$BATS_TEST_TMPDIR/topics"
  mkdir -p "$DOTFILES_TOPIC_ROOT/sometopic"
  echo content > "$DOTFILES_TOPIC_ROOT/sometopic/existing.symlink"
  echo content > "$DOTFILES_TOPIC_ROOT/sometopic/fresh.symlink"
  echo original > "$HOME/.existing"

  install_dotfiles <<< 'S'

  [ ! -L "$HOME/.existing" ]
  [ "$(cat "$HOME/.existing")" = original ]
  [ -L "$HOME/.fresh" ]
}

@test "link_file(): an existing symlink that already points at src is left alone without prompting" {
  local src="$BATS_TEST_TMPDIR/src.symlink"
  local dst="$HOME/existing"
  echo source > "$src"
  ln -s "$src" "$dst"

  overwrite_all=false backup_all=false skip_all=false
  run link_file "$src" "$dst" < /dev/null

  [ "$status" -eq 0 ]
  # Not [[ != ]]: bash 3.2 (macOS /bin/bash) doesn't trip errexit on a failed [[ ]]
  [ "${output#*File already exists}" = "$output" ]
  [ "$(readlink "$dst")" = "$src" ]
}

@test "link_file(): a link reaching src through a double slash is left alone without prompting" {
  local src="$BATS_TEST_TMPDIR/src/name.symlink"
  mkdir -p "${src%/*}"
  echo content > "$src"
  ln -s "$BATS_TEST_TMPDIR//src/name.symlink" "$HOME/.name"
  overwrite_all=false backup_all=false skip_all=false

  run link_file "$src" "$HOME/.name" < /dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"already linked"* ]]
}

@test "zshrc: the default DOTFILES has no trailing slash" {
  local zshrc="${BOOTSTRAP%/script/bootstrap}/topics/zsh/zshrc.symlink"
  run env -u DOTFILES bash -c 'eval "$(sed -n "/^# add default/,/^fi/p" "$1")"; echo "$DOTFILES"' _ "$zshrc"
  [ "$output" = "$HOME/.dotfiles" ]
}

@test "bootstrap: aborts before creating anything when HOME is unset, empty, relative or missing" {
  cd "$BATS_TEST_TMPDIR"
  local bad_home
  for bad_home in "" "~" "relative/dir" "$BATS_TEST_TMPDIR/does-not-exist"
  do
    run env HOME="$bad_home" bash "$BOOTSTRAP"
    [ "$status" -eq 1 ]
    [[ "$output" == *"HOME is not a valid absolute directory"* ]]
  done

  run env -u HOME bash "$BOOTSTRAP"
  [ "$status" -eq 1 ]
  [[ "$output" == *"HOME is not a valid absolute directory"* ]]

  [ -z "$(ls -A "$BATS_TEST_TMPDIR" | grep -v '^home$')" ]
}

# migrate_git_hooks()
#######################################

@test "migrate_git_hooks(): adds core.hooksPath to an existing gitconfig without one" {
  printf '[user]\n  name = test\n' > "$BATS_TEST_TMPDIR/gitconfig"
  git init -q "$BATS_TEST_TMPDIR/repo"

  migrate_git_hooks "$BATS_TEST_TMPDIR/gitconfig" "$BATS_TEST_TMPDIR/repo"

  [ "$(git config --file "$BATS_TEST_TMPDIR/gitconfig" --get core.hooksPath)" = '~/.dotfiles/src/topics/git/hooks' ]
  [ "$(git config --file "$BATS_TEST_TMPDIR/gitconfig" --get user.name)" = test ]
}

@test "migrate_git_hooks(): leaves an existing core.hooksPath alone" {
  printf '[core]\n  hooksPath = /somewhere/else\n' > "$BATS_TEST_TMPDIR/gitconfig"
  git init -q "$BATS_TEST_TMPDIR/repo"

  migrate_git_hooks "$BATS_TEST_TMPDIR/gitconfig" "$BATS_TEST_TMPDIR/repo"

  [ "$(git config --file "$BATS_TEST_TMPDIR/gitconfig" --get core.hooksPath)" = /somewhere/else ]
}

@test "migrate_git_hooks(): drops the old repo-local .githooks setting but keeps any other" {
  : > "$BATS_TEST_TMPDIR/gitconfig"
  git init -q "$BATS_TEST_TMPDIR/old"
  git init -q "$BATS_TEST_TMPDIR/other"
  git -C "$BATS_TEST_TMPDIR/old" config core.hooksPath .githooks
  git -C "$BATS_TEST_TMPDIR/other" config core.hooksPath .husky/_

  migrate_git_hooks "$BATS_TEST_TMPDIR/gitconfig" "$BATS_TEST_TMPDIR/old"
  migrate_git_hooks "$BATS_TEST_TMPDIR/gitconfig" "$BATS_TEST_TMPDIR/other"

  run git -C "$BATS_TEST_TMPDIR/old" config --local --get core.hooksPath
  [ "$status" -ne 0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/other" config --local --get core.hooksPath)" = .husky/_ ]
}

# setup_gitconfig()
#######################################

@test "setup_gitconfig(): writes only ~/.gitconfig.local with the prompted identity" {
  run setup_gitconfig <<< $'Test Person\ntest@example.com'

  [ "$status" -eq 0 ]
  [ "$(git config --file "$HOME/.gitconfig.local" --get user.name)" = 'Test Person' ]
  [ "$(git config --file "$HOME/.gitconfig.local" --get user.email)" = 'test@example.com' ]
  if [ "$(uname -s)" == Darwin ]
  then
    [ "$(git config --file "$HOME/.gitconfig.local" --get credential.helper)" = osxkeychain ]
  else
    [ "$(git config --file "$HOME/.gitconfig.local" --get credential.helper)" = cache ]
  fi
  [ "$(ls -A "$HOME")" = .gitconfig.local ]
}

@test "setup_gitconfig(): leaves an existing ~/.gitconfig.local alone" {
  printf '[user]\n  name = kept\n' > "$HOME/.gitconfig.local"

  run setup_gitconfig </dev/null

  [ "$status" -eq 0 ]
  [ "$(git config --file "$HOME/.gitconfig.local" --get user.name)" = kept ]
}

@test "bootstrap: the last lines name src/script/install as the next step" {
  local fixture="$BATS_TEST_TMPDIR/dotfiles"
  mkdir -p "$fixture/src/script" "$fixture/src/functions" "$fixture/src/topics/demo"
  cp "$BOOTSTRAP" "$(dirname "$BOOTSTRAP")/init" "$fixture/src/script/"
  cp "$(dirname "$BOOTSTRAP")/../functions/general" "$fixture/src/functions/general"
  echo demo > "$fixture/src/topics/demo/demo.symlink"
  git init -q "$fixture"
  touch "$HOME/.localrc" "$HOME/.gitconfig.local"

  run env -u DOTFILES HOME="$HOME" bash "$fixture/src/script/bootstrap" < /dev/null
  [ "$status" -eq 0 ]
  [ -L "$HOME/.demo" ]
  [[ "$(printf '%s\n' "$output" | tail -n 2)" == *"src/script/install"* ]]
}
