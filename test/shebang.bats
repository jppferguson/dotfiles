#!/usr/bin/env bats
#
# src/functions/general uses bash-only syntax (process substitution), so any
# script that sources it must not run under a plain sh shebang: bash started as
# sh enters POSIX mode and rejects it with a syntax error.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

@test "no script that sources functions/general has a plain sh shebang" {
  local offenders=() file
  while IFS= read -r file
  do
    case "$(head -n 1 "$file")" in
      "#!/bin/sh"* | "#!/usr/bin/env sh"*) offenders+=("${file#"$REPO"/}") ;;
    esac
  done < <(grep -rlE 'functions/general' "$REPO/src/topics" "$REPO/src/script" "$REPO/src/bin")
  if [ ${#offenders[@]} -gt 0 ]; then
    printf 'sh shebang but sources functions/general: %s\n' "${offenders[@]}" >&2
    return 1
  fi
}

@test "homebrew update.sh runs directly with a stubbed brew and exits 0" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/brew" <<'STUB'
#!/bin/sh
echo "brew $*" >> "$BATS_TEST_TMPDIR/brew.log"
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/brew"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export DOTFILES="$REPO"
  run "$REPO/src/topics/homebrew/update.sh"
  [ "$status" -eq 0 ]
  [[ "$output" != *"syntax error"* ]]
  grep -q "brew bundle --global" "$BATS_TEST_TMPDIR/brew.log"
}
