#!/usr/bin/env bats
#
# The shared gitconfig includes ~/.gitconfig.local last. A per-client
# includeIf placed after the default [user] block in that file must override
# the identity only inside the matching client directory. Names and addresses
# are synthetic.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export GIT_CONFIG_NOSYSTEM=1
  unset GIT_CONFIG_GLOBAL XDG_CONFIG_HOME
  mkdir -p "$HOME/Development/Clients/acme" "$HOME/Development/Clients/globex" "$HOME/Development/Personal/site"

  cp "$REPO/src/topics/git/gitconfig.symlink" "$HOME/.gitconfig"
  cat > "$HOME/.gitconfig.local" <<'EOF'
[user]
    name = Default Person
    email = default@example.com

[includeIf "gitdir:~/Development/Clients/acme/"]
    path = ~/.gitconfig.acme
EOF
  cat > "$HOME/.gitconfig.acme" <<'EOF'
[user]
    name = Acme Person
    email = person@acme.example.com
EOF

  for repo in Clients/acme/app Clients/globex/app Personal/site; do
    mkdir -p "$HOME/Development/$repo"
    git init -q "$HOME/Development/$repo"
  done
}

identity() {
  git -C "$1" config user.name
  git -C "$1" config user.email
}

@test "client include: the matching client repository uses the client identity" {
  run identity "$HOME/Development/Clients/acme/app"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Acme Person" ]
  [ "${lines[1]}" = "person@acme.example.com" ]
}

@test "client include: a sibling client repository keeps the default identity" {
  run identity "$HOME/Development/Clients/globex/app"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Default Person" ]
  [ "${lines[1]}" = "default@example.com" ]
}

@test "client include: a repository outside the clients directory keeps the default identity" {
  run identity "$HOME/Development/Personal/site"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Default Person" ]
  [ "${lines[1]}" = "default@example.com" ]
}

@test "client include: --show-origin names the client file for the matching repository" {
  run git -C "$HOME/Development/Clients/acme/app" config --show-origin --get user.email
  [ "$status" -eq 0 ]
  [[ "$output" == *".gitconfig.acme"* ]]
}
