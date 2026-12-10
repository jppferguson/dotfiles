# Rela guard, shared by the codex wrapper and the Claude Code hook. Sourced, not run.
#
# Runs personal-os's rela-guard (apps/rela/dist/guard.js), which refuses an agent in a checkout whose
# .context/policy.yaml denies it. See apps/rela/docs/materialiser.md -> "The guard" in personal-os.
# It stops accidents, not a determined bypass.

# The primary checkout is called personal-os on the Mac mini and PersonalOS on the MacBook Pro: use the first that has
# the guard, else the lowercase path so a "not installed" message names the usual location.
if [ -z "${RELA_GUARD_JS:-}" ]; then
    RELA_GUARD_JS="$HOME/Development/Personal/personal-os/apps/rela/dist/guard.js"
    [ -f "$RELA_GUARD_JS" ] || [ ! -f "$HOME/Development/Personal/PersonalOS/apps/rela/dist/guard.js" ] ||
        RELA_GUARD_JS="$HOME/Development/Personal/PersonalOS/apps/rela/dist/guard.js"
fi
# Seconds the guard may take before it counts as not having run. Kept under the Claude hook's 15 s timeout, since a
# hook that overruns is treated as non-blocking (fail open), and the fallback walk below still needs time.
RELA_GUARD_TIMEOUT="${RELA_GUARD_TIMEOUT:-8}"
# Where client checkouts live. Without a policy there the guard allows but warns (Jamie, doto 09652b58).
RELA_GUARD_CLIENTS_ROOT="${RELA_GUARD_CLIENTS_ROOT:-$HOME/Development/Clients}"

# rela_absolute_path <path> <cwd>: prints a path made absolute against the cwd. A path with a .. segment is resolved
# physically (symlinks followed, as the OS does) where its directory exists, never collapsed lexically: with
# /open/link -> /Clients/acme/sub, /open/link/../.env is /Clients/acme/.env, and a lexical /open/.env would hide that
# client's policy. Where the directory does not exist it is passed uncollapsed and the policy walk climbs to the
# nearest existing directory.
rela_absolute_path() {
    local target=$1 cwd=$2 dir base
    case $target in
        /*) ;;
        ./*) target="$cwd/${target#./}" ;;
        *) target="$cwd/$target" ;;
    esac
    case $target in
        */../* | */.. | */./* | */.) ;;
        *) printf '%s\n' "$target"; return 0 ;;
    esac
    if [ -d "$target" ]; then
        (cd -P -- "$target" >/dev/null 2>&1 && pwd -P) && return 0
    fi
    dir=$(dirname -- "$target")
    base=$(basename -- "$target")
    if [ -d "$dir" ] && dir=$(cd -P -- "$dir" >/dev/null 2>&1 && pwd -P); then
        printf '%s/%s\n' "${dir%/}" "$base"
        return 0
    fi
    printf '%s\n' "$target"
}

# Prints the nearest .context/policy.yaml at or above $1 (a file or directory that may not exist yet).
rela_walk_policy() {
    local dir=$1
    while [ ! -d "$dir" ] && [ "$dir" != / ]; do dir=$(dirname "$dir"); done
    while :; do
        if [ -f "$dir/.context/policy.yaml" ]; then
            printf '%s\n' "$dir/.context/policy.yaml"
            return 0
        fi
        [ "$dir" = / ] && return 1
        dir=$(dirname "$dir")
    done
}

# Prints the primary checkout's root when $1 is inside a linked worktree of another checkout (the materialiser
# only writes policy.yaml into the primary checkout, so a linked worktree must look there too).
rela_primary_checkout() {
    local dir=$1 common gitdir
    while [ ! -d "$dir" ] && [ "$dir" != / ]; do dir=$(dirname "$dir"); done
    common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
    gitdir=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || return 1
    [ "$common" != "$gitdir" ] || return 1
    case $common in */.git) printf '%s\n' "${common%/.git}" ;; *) return 1 ;; esac
}

# Prints the nearest policy at or above $1, else the nearest one at or above the primary checkout of a linked worktree.
rela_find_policy() {
    local primary
    rela_walk_policy "$1" && return 0
    primary=$(rela_primary_checkout "$1") && rela_walk_policy "$primary"
}

# Runs the guard with its arguments, killing it after $RELA_GUARD_TIMEOUT seconds (exit 137).
rela_run_guard() {
    local pid watcher status
    (cd -- "$(dirname -- "$RELA_GUARD_JS")" >/dev/null && exec "${RELA_GUARD_NODE:-node}" "$RELA_GUARD_JS" "$@") &
    pid=$!
    # Detached from stdout so a hook's caller never waits on the watcher's pipe.
    (
        trap 'kill "$sleeper" 2>/dev/null; exit 0' TERM
        sleep "$RELA_GUARD_TIMEOUT" &
        sleeper=$!
        wait "$sleeper" && kill -KILL "$pid" 2>/dev/null
    ) </dev/null >/dev/null 2>&1 &
    watcher=$!
    # Silences only the shell's own "Killed" job report; the guard's stderr is its own.
    wait "$pid" 2>/dev/null
    status=$?
    kill -TERM "$watcher" 2>/dev/null
    wait "$watcher" 2>/dev/null
    return "$status"
}

# rela_unguarded_warning <tool> [path...]: prints a warning for each absolute path under $RELA_GUARD_CLIENTS_ROOT that
# no policy.yaml covers (every laptop, or a client checkout the materialiser has not reached). It never refuses.
rela_unguarded_warning() {
    local tool=$1 target seen=$'\n'
    shift
    for target in "$@"; do
        case $target in "$RELA_GUARD_CLIENTS_ROOT" | "$RELA_GUARD_CLIENTS_ROOT"/*) ;; *) continue ;; esac
        case $seen in *$'\n'"$target"$'\n'*) continue ;; esac
        seen="$seen$target"$'\n'
        rela_find_policy "$target" >/dev/null && continue
        printf 'rela guard: warning: no .context/policy.yaml covers %s, so %s is not guarded there\n' "$target" "$tool"
    done
}

# rela_guard <tool> <cwd> [path...]: returns 0 to proceed, or prints the reason and returns 1 to refuse.
rela_guard() {
    local tool=$1 cwd=$2
    shift 2
    local args=(--tool "$tool" --cwd "$cwd") target status=missing policy

    for target in "$@"; do args+=(--path "$target"); done

    if [ -f "$RELA_GUARD_JS" ]; then
        # Run node from the guard's own directory so mise picks personal-os's pinned Node, not the checkout's.
        local started=$SECONDS
        rela_run_guard "${args[@]}"
        status=$?
        [ "$status" -eq 0 ] && return 0
        [ "$status" -eq 1 ] && return 1
        [ "$status" -eq 137 ] && [ $((SECONDS - started)) -ge "$RELA_GUARD_TIMEOUT" ] &&
            status="timed out after ${RELA_GUARD_TIMEOUT}s"
    fi

    # The guard is not installed (every machine but the Mac mini) or failed to run. That only matters where a
    # policy applies, and there it fails closed.
    local why="exit $status"
    [ "$status" = missing ] && why="not installed"
    case $status in timed*) why=$status ;; esac
    for target in "$cwd" "$@"; do
        case $target in /*) ;; *) target="$cwd/$target" ;; esac
        if policy=$(rela_find_policy "$target"); then
            printf 'rela guard: %s is denied: %s applies here but %s did not run (%s), so failing closed\n' \
                "$tool" "$policy" "$RELA_GUARD_JS" "$why" >&2
            return 1
        fi
    done
    return 0
}
