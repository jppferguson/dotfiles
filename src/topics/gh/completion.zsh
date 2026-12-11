# _gh ships in Homebrew's site-functions and is registered by compinit; only
# fall back to generating it where gh was installed another way
if command -v gh >/dev/null && (( ! ${+_comps[gh]} )); then
  eval "$(gh completion -s zsh)"
fi
