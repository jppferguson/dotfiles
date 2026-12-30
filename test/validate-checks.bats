#!/usr/bin/env bats
#
# Covers the actions, lua, js and config checks of src/script/validate against a
# throwaway git repo holding a copy of the script and a few fixture files, so a
# broken fixture never touches the real tree. A test whose tool is not
# installed skips; CI and src/script/test-linux install all three.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  FX="$BATS_TEST_TMPDIR/fx"
  mkdir -p "$FX/src/script"
  cp "$REPO/src/script/validate" "$FX/src/script/validate"
  git -C "$FX" init -q
}

# fx_file <path> <content>: writes and stages a fixture file
fx_file() {
  mkdir -p "$(dirname "$FX/$1")"
  printf '%s\n' "$2" > "$FX/$1"
  git -C "$FX" add "$1"
}

validate() {
  run bash "$FX/src/script/validate" "$@"
}

# A PATH holding only what the script itself needs, so a checker is "missing"
bare_path() {
  mkdir -p "$BATS_TEST_TMPDIR/bare"
  local tool
  for tool in bash git xargs dirname; do
    ln -sf "$(command -v "$tool")" "$BATS_TEST_TMPDIR/bare/$tool"
  done
  echo "$BATS_TEST_TMPDIR/bare"
}

@test "config: passes on the current tree" {
  command -v yq > /dev/null || skip "yq not installed"
  run bash "$REPO/src/script/validate" config
  [ "$status" -eq 0 ]
}

@test "config: fails on a malformed YAML file and names it" {
  command -v yq > /dev/null || skip "yq not installed"
  fx_file ok.toml 'a = 1'
  fx_file bad.yaml $'a: [1, 2\nb: : :'
  validate config
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not parse: bad.yaml"* ]]
  [[ "$output" != *"does not parse: ok.toml"* ]]
}

@test "config: fails on a malformed TOML file, separately from YAML" {
  command -v yq > /dev/null || skip "yq not installed"
  fx_file ok.yaml 'a: 1'
  fx_file bad.toml $'a = \n[b'
  validate config
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not parse: bad.toml"* ]]
  [[ "$output" != *"does not parse: ok.yaml"* ]]
}

@test "config: finds .yaml.symlink, .yml.symlink and .toml.symlink names" {
  command -v yq > /dev/null || skip "yq not installed"
  fx_file topic/a.yaml.symlink $'a: [1, 2'
  fx_file topic/b.yml.symlink $'b: [1, 2'
  fx_file topic/c.toml.symlink $'c = '
  validate config
  [ "$status" -ne 0 ]
  [[ "$output" == *"does not parse: topic/a.yaml.symlink"* ]]
  [[ "$output" == *"does not parse: topic/b.yml.symlink"* ]]
  [[ "$output" == *"does not parse: topic/c.toml.symlink"* ]]
}

@test "config: ignores an untracked malformed file" {
  command -v yq > /dev/null || skip "yq not installed"
  fx_file ok.yaml 'a: 1'
  printf 'a: [1, 2\n' > "$FX/untracked.yaml"
  validate config
  [ "$status" -eq 0 ]
}

@test "actions: fails on a deliberately broken workflow expression, passes a good one" {
  command -v actionlint > /dev/null || skip "actionlint not installed"
  fx_file .github/workflows/ok.yml $'name: ok\non: push\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo hi'
  validate actions
  [ "$status" -eq 0 ]

  fx_file .github/workflows/bad.yml $'name: bad\non: push\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo ${{ nosuchcontext.value }}'
  validate actions
  [ "$status" -ne 0 ]
  [[ "$output" == *"bad.yml"* ]]
}

@test "lua: lints tracked Hammerspoon files with the committed .luacheckrc, ignoring untracked ones" {
  command -v luacheck > /dev/null || skip "luacheck not installed"
  local dir=src/topics/hammerspoon/hammerspoon.symlink
  fx_file $dir/.luacheckrc 'std = "min"'
  fx_file $dir/ok.lua $'local m = {}\nreturn m'
  printf 'local unused = 1\n' > "$FX/$dir/untracked.lua"
  validate lua
  [ "$status" -eq 0 ]

  fx_file $dir/bad.lua $'local unused = 1\nreturn {}'
  validate lua
  [ "$status" -ne 0 ]
  [[ "$output" == *"bad.lua"* ]]
}

@test "js: fails on a syntax error and on a failing test, ignoring untracked files" {
  command -v node > /dev/null || skip "node not installed"
  local dir=src/topics/hammerspoon2/.config/Hammerspoon2.symlink
  fx_file $dir/init.js 'const ok = 1'
  fx_file test/hammerspoon2/ok.test.js 'require("node:test")("passes", () => {})'
  printf 'const = broken\n' > "$FX/$dir/config.js"
  validate js
  [ "$status" -eq 0 ]

  fx_file test/hammerspoon2/bad.test.js 'require("node:test")("fails", () => { throw new Error("no") })'
  validate js
  [ "$status" -ne 0 ]

  git -C "$FX" rm -q --cached test/hammerspoon2/bad.test.js
  fx_file $dir/bad.js 'const = broken'
  validate js
  [ "$status" -ne 0 ]
  [[ "$output" == *"bad.js"* ]]
}

@test "a missing checker is skipped with a note locally and fails in CI" {
  local bare
  bare=$(bare_path)
  fx_file ok.yaml 'a: 1'
  local tool check tool_check
  for tool_check in "actionlint actions" "luacheck lua" "node js" "yq config"; do
    tool=${tool_check% *}
    check=${tool_check#* }
    run env -u CI PATH="$bare" bash "$FX/src/script/validate" "$check"
    [ "$status" -eq 0 ]
    [[ "$output" == *"skipped: $tool is not installed"* ]]

    run env CI=1 PATH="$bare" bash "$FX/src/script/validate" "$check"
    [ "$status" -ne 0 ]
    [[ "$output" == *"$tool is not installed"* ]]
  done
}
