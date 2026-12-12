#!/usr/bin/env bats
#
# Covers the yoji check-in at the end of `dot update`. Every external command is a stub on PATH: topgrade, mise,
# curl, hostname, find (so the Homebrew ownership step finds nothing and never reaches sudo) and sudo itself.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup () {
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
  CURL_STDIN="$BATS_TEST_TMPDIR/curl.stdin"
  stub topgrade 'exit "${TOPGRADE_STATUS:-0}"'
  stub mise 'exit 0'
  stub find 'exit 0'
  stub sudo 'echo "sudo must not run" >&2; exit 99'
  stub hostname 'echo MacBook-Pro'
  stub curl 'echo "$@" >> "$CURL_LOG"; cat > "$CURL_STDIN"; exit "${CURL_STATUS:-0}"'
}

stub () {
  printf '#!/bin/sh\n%s\n' "$2" > "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

run_update () {
  run env -i HOME="$BATS_TEST_TMPDIR" PATH="$STUBS:/usr/bin:/bin" DOTFILES="$REPO" CURL_LOG="$CURL_LOG" \
    CURL_STDIN="$CURL_STDIN" "$@" "$REPO/src/bin/dot" update
}

@test "dot update: posts host, finish time and exit status to yoji after topgrade" {
  run_update YOJI_CHECKIN_TOKEN=secret-token
  [ "$status" -eq 0 ]
  grep -q 'https://yoji.personal.os/api/check-ins' "$CURL_LOG"
  grep -q '"host":"MacBook-Pro"' "$CURL_LOG"
  grep -Eq '"finishedAt":"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z"' "$CURL_LOG"
  grep -q '"exitStatus":0' "$CURL_LOG"
}

@test "dot update: sends the token on stdin, not in the arguments" {
  run_update YOJI_CHECKIN_TOKEN=secret-token
  grep -q 'Authorization: Bearer secret-token' "$CURL_STDIN"
  ! grep -q 'secret-token' "$CURL_LOG"
}

@test "dot update: keeps topgrade's exit status as its own and reports it" {
  run_update YOJI_CHECKIN_TOKEN=secret-token TOPGRADE_STATUS=3
  [ "$status" -eq 3 ]
  grep -q '"exitStatus":3' "$CURL_LOG"
}

@test "dot update: honours YOJI_CHECKIN_HOST and YOJI_CHECKIN_URL" {
  run_update YOJI_CHECKIN_TOKEN=secret-token YOJI_CHECKIN_HOST=mini YOJI_CHECKIN_URL=http://127.0.0.1:9654/api/check-ins
  grep -q '"host":"mini"' "$CURL_LOG"
  grep -q 'http://127.0.0.1:9654/api/check-ins' "$CURL_LOG"
}

@test "dot update: an unset token skips the check-in silently" {
  run_update
  [ "$status" -eq 0 ]
  [ ! -e "$CURL_LOG" ]
  [[ "$output" != *"yoji"* ]]
}

@test "dot update: a failed post does not fail the update and prints a one-line warning" {
  run_update YOJI_CHECKIN_TOKEN=secret-token CURL_STATUS=22
  [ "$status" -eq 0 ]
  [[ "$output" == *"Could not post the yoji check-in"* ]]
  [ "$(printf '%s\n' "$output" | grep -c 'yoji check-in')" -eq 1 ]
}

@test "dot update: a failed post leaves a failing update's status alone" {
  run_update YOJI_CHECKIN_TOKEN=secret-token CURL_STATUS=7 TOPGRADE_STATUS=2
  [ "$status" -eq 2 ]
}
