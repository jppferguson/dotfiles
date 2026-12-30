#!/bin/bash
set -f

input=$(cat)

if [ -z "$input" ]; then
    printf "Claude"
    exit 0
fi

# ── Colors ──────────────────────────────────────────────
blue='\033[38;2;0;153;255m'
orange='\033[38;2;255;176;85m'
green='\033[38;2;0;175;80m'
cyan='\033[38;2;86;182;194m'
red='\033[38;2;255;85;85m'
yellow='\033[38;2;230;200;0m'
white='\033[38;2;220;220;220m'
magenta='\033[38;2;180;140;255m'
purple='\033[38;2;198;120;221m'
dim='\033[2m'
reset='\033[0m'

sep=" ${dim}│${reset} "

# ── Helpers ─────────────────────────────────────────────
color_for_pct() {
    local pct=$1
    if [ "$pct" -ge 90 ]; then printf "$red"
    elif [ "$pct" -ge 70 ]; then printf "$yellow"
    elif [ "$pct" -ge 50 ]; then printf "$orange"
    else printf "$green"
    fi
}

# An optional third argument, the percentage of a rate limit window that has
# elapsed, puts a marker in the bar: usage dots beyond it are ahead of pace.
build_bar() {
    local pct=$1
    local width=$2
    local marker_at=-1
    [ -n "$3" ] && marker_at=$(( $3 * width / 100 ))
    [ "$pct" -lt 0 ] 2>/dev/null && pct=0
    [ "$pct" -gt 100 ] 2>/dev/null && pct=100

    local filled=$(( pct * width / 100 ))
    local empty=$(( width - filled ))
    local bar_color
    bar_color=$(color_for_pct "$pct")

    local filled_str="" empty_str=""
    local marker="${reset}${white}┃${reset}${bar_color}"
    for ((i=0; i<filled; i++)); do
        [ "$i" -eq "$marker_at" ] && filled_str+="$marker"
        filled_str+="●"
    done
    for ((i=0; i<empty; i++)); do
        [ $(( filled + i )) -eq "$marker_at" ] && empty_str+="${marker}${dim}"
        empty_str+="○"
    done

    printf "${bar_color}${filled_str}${dim}${empty_str}${reset}"
}

# Percentage of a rate limit window that has elapsed, from its reset time and
# length in seconds. Prints nothing unless now falls inside that window, so a
# stale cache or a missing reset time shows no marker rather than a wrong one.
window_elapsed_pct() {
    local reset_epoch=${1%%.*} window_seconds=$2 remaining
    case "$reset_epoch" in ''|*[!0-9]*) return ;; esac
    remaining=$(( reset_epoch - $(date +%s) ))
    [ "$remaining" -gt 0 ] && [ "$remaining" -le "$window_seconds" ] || return
    printf "%s" $(( (window_seconds - remaining) * 100 / window_seconds ))
}

format_epoch_time() {
    local epoch=$1
    local style=$2
    [ -z "$epoch" ] || [ "$epoch" = "null" ] || [ "$epoch" = "0" ] && return

    local result=""
    case "$style" in
        time)
            result=$(date -j -r "$epoch" +"%l:%M%p" 2>/dev/null)
            [ -z "$result" ] && result=$(date -d "@$epoch" +"%l:%M%P" 2>/dev/null)
            result=$(echo "$result" | sed 's/^ //; s/\.//g' | tr '[:upper:]' '[:lower:]')
            ;;
        datetime)
            result=$(date -j -r "$epoch" +"%b %-d, %l:%M%p" 2>/dev/null)
            [ -z "$result" ] && result=$(date -d "@$epoch" +"%b %-d, %l:%M%P" 2>/dev/null)
            result=$(echo "$result" | sed 's/  / /g; s/^ //; s/\.//g' | tr '[:upper:]' '[:lower:]')
            ;;
        *)
            result=$(date -j -r "$epoch" +"%b %-d" 2>/dev/null)
            [ -z "$result" ] && result=$(date -d "@$epoch" +"%b %-d" 2>/dev/null)
            result=$(echo "$result" | tr '[:upper:]' '[:lower:]')
            ;;
    esac
    printf "%s" "$result"
}

iso_to_epoch() {
    local iso_str="$1"

    local epoch
    epoch=$(date -d "${iso_str}" +%s 2>/dev/null)
    if [ -n "$epoch" ]; then
        echo "$epoch"
        return 0
    fi

    local stripped="${iso_str%%.*}"
    stripped="${stripped%%Z}"
    stripped="${stripped%%+*}"
    stripped="${stripped%%-[0-9][0-9]:[0-9][0-9]}"

    if [[ "$iso_str" == *"Z"* ]] || [[ "$iso_str" == *"+00:00"* ]] || [[ "$iso_str" == *"-00:00"* ]]; then
        epoch=$(env TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%S" "$stripped" +%s 2>/dev/null)
        [ -z "$epoch" ] && epoch=$(env TZ=UTC date -d "${stripped/T/ }" +%s 2>/dev/null)
    else
        epoch=$(date -j -f "%Y-%m-%dT%H:%M:%S" "$stripped" +%s 2>/dev/null)
        [ -z "$epoch" ] && epoch=$(date -d "${stripped/T/ }" +%s 2>/dev/null)
    fi

    if [ -n "$epoch" ]; then
        echo "$epoch"
        return 0
    fi

    return 1
}

# ── Usage cache ─────────────────────────────────────────
# The default cache is per user, never shared in /tmp. A failed refresh leaves
# the last good data alone and drops a marker, so the next renders within
# cache_max_age skip the API (a timed-out call costs seconds on every render).
if [ -n "$CLAUDE_STATUSLINE_USAGE_CACHE" ]; then
    cache_file="$CLAUDE_STATUSLINE_USAGE_CACHE"
    cache_dir_is_default=false
else
    cache_file="${XDG_CACHE_HOME:-$HOME/.cache}/claude/statusline-usage-cache.json"
    cache_dir_is_default=true
fi
fail_marker="${cache_file}.failed"
cache_max_age=60

# Seconds since a file was last modified; prints nothing when it cannot be read.
file_age() {
    local mtime
    mtime=$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null)
    [ -n "$mtime" ] && printf "%s" $(( $(date +%s) - mtime ))
}

# ── Extract JSON data ───────────────────────────────────
# One jq call reads every stdin field and, so that a render with stdin rate
# limits needs no more, the usage cache too: it merges the new limits in and
# returns the extra_usage fields. Its output is a line of @sh-quoted assignments,
# so a cwd with spaces, quotes or $(...) is data, never code. Anything jq cannot
# read (no jq, malformed JSON) leaves these defaults and the layout still
# renders, with nothing on stderr. Only settings.json and the API fallback cost
# further calls.
model_name="Claude"
size=200000
input_tokens=0
cache_create=0
cache_read=0
session_id=""
cwd=""
session_start=""
stdin_five_pct=""
five_hour_reset_epoch=""
stdin_seven_pct=""
seven_day_reset_epoch=""
merged_cache=""

have_jq=true
command -v jq >/dev/null 2>&1 || have_jq=false

if $have_jq; then
    cache_source=/dev/null
    [ -f "$cache_file" ] && [ -r "$cache_file" ] && cache_source="$cache_file"
    cache_stale=true
    cache_age=$(file_age "$cache_file")
    [ -n "$cache_age" ] && [ "$cache_age" -lt "$cache_max_age" ] && cache_stale=false

    parsed=$(printf '%s' "$input" | jq -r --rawfile cached "$cache_source" --argjson stale "$cache_stale" '
        def window($w; $old):
            if ($w.used_percentage // null) == null then $old
            else ($old // {}) + {
                utilization: $w.used_percentage,
                utilization_precise: $w.used_percentage,
                resets_at: (if ($w.resets_at // null) == null then ($old.resets_at // null)
                            else ($w.resets_at | floor | todate) end)
            } end;
        (first($cached | fromjson? | objects) // {}) as $base
        | (if $stale and (.rate_limits.five_hour.used_percentage // "") != "" then
               try (.rate_limits as $r | $base
                    | .five_hour = window($r.five_hour; $base.five_hour)
                    | .seven_day = window($r.seven_day; $base.seven_day)) catch null
           else null end) as $merged
        | (try (($merged // $base).extra_usage // {}
                | {enabled: (.is_enabled // false), pct: (.utilization // 0),
                   used: (.used_credits // 0), limit: (.monthly_limit // 0)}) catch {}) as $extra
        | @sh "merged_cache=\($merged // "" | if type == "object" then tojson else . end)
        uf_extra_enabled=\($extra.enabled // false | tostring)
        uf_extra_pct=\($extra.pct // 0 | tostring)
        uf_extra_used=\($extra.used // 0 | tostring)
        uf_extra_limit=\($extra.limit // 0 | tostring)
        model_name=\(.model.display_name // "Claude" | tostring)
        size=\(.context_window.context_window_size // 200000 | tostring)
        input_tokens=\(.context_window.current_usage.input_tokens // 0 | tostring)
        cache_create=\(.context_window.current_usage.cache_creation_input_tokens // 0 | tostring)
        cache_read=\(.context_window.current_usage.cache_read_input_tokens // 0 | tostring)
        session_id=\(.session_id // "" | tostring)
        cwd=\(.cwd // "" | tostring)
        session_start=\(.session.start_time // "" | tostring)
        stdin_five_pct=\(.rate_limits.five_hour.used_percentage // "" | tostring)
        five_hour_reset_epoch=\(.rate_limits.five_hour.resets_at // "" | tostring)
        stdin_seven_pct=\(.rate_limits.seven_day.used_percentage // "" | tostring)
        seven_day_reset_epoch=\(.rate_limits.seven_day.resets_at // "" | tostring)"' 2>/dev/null)
    [ -n "$parsed" ] && eval "$parsed"
fi

case "$size" in ''|*[!0-9]*) size=200000 ;; esac
[ "$size" -eq 0 ] && size=200000
case "$input_tokens" in ''|*[!0-9]*) input_tokens=0 ;; esac
case "$cache_create" in ''|*[!0-9]*) cache_create=0 ;; esac
case "$cache_read" in ''|*[!0-9]*) cache_read=0 ;; esac
current=$(( input_tokens + cache_create + cache_read ))

if [ "$size" -gt 0 ]; then
    pct_used=$(( current * 100 / size ))
else
    pct_used=0
fi

effort="default"
settings_path="$HOME/.claude/settings.json"
if $have_jq && [ -f "$settings_path" ]; then
    effort=$(jq -r '.effortLevel // "default"' "$settings_path" 2>/dev/null)
fi

# Set by user-prompt-title.sh from the kind Claude hands off with the title.
# Only the kind is shown: Claude Code already displays the session name.
session_kind=""
kind_file="$HOME/.claude/session-titles/$session_id.kind"
[ -n "$session_id" ] && [ -f "$kind_file" ] && session_kind=$(cat "$kind_file")
kind_segment=""
case "$session_kind" in
    bug)      kind_segment="🐛 ${red}bug${reset}" ;;
    feature)  kind_segment="✨ ${green}feature${reset}" ;;
    chore)    kind_segment="🔧 ${blue}chore${reset}" ;;
    research) kind_segment="🔍 ${purple}research${reset}" ;;
esac

# ── LINE 1: Kind │ Model │ Context % │ Directory (branch) │ Duration │ Effort ──
pct_color=$(color_for_pct "$pct_used")
[ -z "$cwd" ] || [ "$cwd" = "null" ] && cwd=$(pwd)
dirname=$(basename "$cwd")

# ── PS1-style identity ──────────────────────────────────
ps1_user=$(whoami)
ps1_host=$(hostname -s)
ps1_dir=$(echo "$cwd" | sed "s|^$HOME|~|")

git_branch=""
git_dirty=""
worktree_name=""
if git -C "$cwd" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git_branch=$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null)
    [ -z "$git_branch" ] && git_branch=$(git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
    # A linked worktree has its own git dir under the main repo's common dir
    git_paths=$(git -C "$cwd" rev-parse --path-format=absolute --git-dir --git-common-dir --show-toplevel 2>/dev/null)
    git_dir=$(sed -n 1p <<< "$git_paths")
    git_common_dir=$(sed -n 2p <<< "$git_paths")
    if [ "$git_dir" != "$git_common_dir" ]; then
        worktree_name=$(basename "$(sed -n 3p <<< "$git_paths")")
        dirname=$(basename "$(dirname "$git_common_dir")")
    fi
    if [ -n "$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null)" ]; then
        git_dirty="*"
    fi
fi

session_duration=""
if [ -n "$session_start" ] && [ "$session_start" != "null" ]; then
    start_epoch=$(iso_to_epoch "$session_start")
    if [ -n "$start_epoch" ]; then
        now_epoch=$(date +%s)
        elapsed=$(( now_epoch - start_epoch ))
        if [ "$elapsed" -ge 3600 ]; then
            session_duration="$(( elapsed / 3600 ))h$(( (elapsed % 3600) / 60 ))m"
        elif [ "$elapsed" -ge 60 ]; then
            session_duration="$(( elapsed / 60 ))m"
        else
            session_duration="${elapsed}s"
        fi
    fi
fi

skip_perms=""
parent_cmd=$(ps -o args= -p "$PPID" 2>/dev/null)
if [[ "$parent_cmd" == *"--dangerously-skip-permissions"* ]]; then
    skip_perms="⚡  "
fi

identity="${magenta}${ps1_user}${reset} ${white}at${reset} ${orange}${ps1_host}${reset} ${white}in${reset} ${green}${ps1_dir}${reset}"
if [ -n "$git_branch" ]; then
    identity+=" ${white}on${reset} ${magenta}${git_branch}${red}${git_dirty}${reset}"
fi

line1=""
if [ -n "$kind_segment" ]; then
    line1+="${kind_segment}${sep}"
fi
line1+="${blue}${model_name}${reset}"
line1+="${sep}"
line1+="✍️ ${pct_color}${pct_used}%${reset}"
line1+="${sep}"
line1+="${skip_perms}${cyan}${dirname}${reset}"
if [ -n "$worktree_name" ]; then
    line1+=" ${orange}⑂ ${worktree_name}${reset}"
fi
if [ -n "$git_branch" ]; then
    line1+=" ${green}(${git_branch}${red}${git_dirty}${green})${reset}"
fi
if [ -n "$session_duration" ]; then
    line1+="${sep}"
    line1+="${dim}⏱ ${reset}${white}${session_duration}${reset}"
fi
line1+="${sep}"
case "$effort" in
    high)   line1+="${magenta}● ${effort}${reset}" ;;
    medium) line1+="${dim}◑ ${effort}${reset}" ;;
    low)    line1+="${dim}◔ ${effort}${reset}" ;;
    *)      line1+="${dim}◑ ${effort}${reset}" ;;
esac
$have_jq || line1+="${sep}${yellow}jq missing${reset}"


# ── Rate limits from stdin (primary) ───────────────────
has_stdin_rates=false
five_hour_pct=""
seven_day_pct=""

if [ -n "$stdin_five_pct" ]; then
    has_stdin_rates=true
    five_hour_pct=$(printf "%.0f" "$stdin_five_pct" 2>/dev/null)
    [ -n "$stdin_seven_pct" ] && seven_day_pct=$(printf "%.0f" "$stdin_seven_pct" 2>/dev/null)
fi

# ── Fallback: API call (cached) ────────────────────────
prepare_cache_dir() {
    local dir="${cache_file%/*}"
    [ "$dir" = "$cache_file" ] && return 0
    (umask 077; mkdir -p "$dir" 2>/dev/null)
    $cache_dir_is_default && chmod 700 "$dir" 2>/dev/null
    return 0
}

# Reads usage_data (one jq call) into uf_* variables; fails when it is not a JSON object.
parse_usage_data() {
    local fields
    uf_five_pct=0 uf_five_reset="" uf_seven_pct=0 uf_seven_reset=""
    uf_extra_enabled=false uf_extra_pct=0 uf_extra_used=0 uf_extra_limit=0
    fields=$(printf '%s' "$usage_data" | jq -r 'select(type == "object") | @sh "uf_five_pct=\(.five_hour.utilization // 0)
        uf_five_reset=\(.five_hour.resets_at // "")
        uf_seven_pct=\(.seven_day.utilization // 0)
        uf_seven_reset=\(.seven_day.resets_at // "")
        uf_extra_enabled=\(.extra_usage.is_enabled // false)
        uf_extra_pct=\(.extra_usage.utilization // 0)
        uf_extra_used=\(.extra_usage.used_credits // 0)
        uf_extra_limit=\(.extra_usage.monthly_limit // 0)"' 2>/dev/null) || return 1
    [ -n "$fields" ] || return 1
    eval "$fields"
}

# When Claude Code passes the rate limits on stdin, the API path never runs and the
# cache would go stale. Saves the merge made above (at most once a minute) so
# other readers, such as personal-os scripts/claude-usage.mjs, keep fresh numbers.
# Only five_hour and seven_day are replaced; extra_usage and the rest are kept.
persist_stdin_rates() {
    local tmp
    [ -n "$merged_cache" ] || return 0
    prepare_cache_dir
    tmp="${cache_file}.tmp.$$"
    (umask 077; printf '%s\n' "$merged_cache" > "$tmp") && mv -f "$tmp" "$cache_file" 2>/dev/null
    rm -f "$tmp" 2>/dev/null
    return 0
}

usage_data=""
extra_enabled="false"

if $have_jq; then
    if ! $has_stdin_rates; then
        needs_refresh=true

        if [ -f "$cache_file" ]; then
            cache_age=$(file_age "$cache_file")
            if [ -n "$cache_age" ] && [ "$cache_age" -lt "$cache_max_age" ]; then
                needs_refresh=false
                usage_data=$(cat "$cache_file" 2>/dev/null)
            fi
        fi

        if $needs_refresh && [ -f "$fail_marker" ]; then
            fail_age=$(file_age "$fail_marker")
            [ -n "$fail_age" ] && [ "$fail_age" -lt "$cache_max_age" ] && needs_refresh=false
        fi

        if $needs_refresh; then
            token=""
            if [ -n "$CLAUDE_CODE_OAUTH_TOKEN" ]; then
                token="$CLAUDE_CODE_OAUTH_TOKEN"
            elif command -v security >/dev/null 2>&1; then
                blob=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null)
                if [ -n "$blob" ]; then
                    token=$(echo "$blob" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
                fi
            fi
            if [ -z "$token" ] || [ "$token" = "null" ]; then
                creds_file="${HOME}/.claude/.credentials.json"
                if [ -f "$creds_file" ]; then
                    token=$(jq -r '.claudeAiOauth.accessToken // empty' "$creds_file" 2>/dev/null)
                fi
            fi
            if [ -z "$token" ] || [ "$token" = "null" ]; then
                if command -v secret-tool >/dev/null 2>&1; then
                    blob=$(timeout 2 secret-tool lookup service "Claude Code-credentials" 2>/dev/null)
                    if [ -n "$blob" ]; then
                        token=$(echo "$blob" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
                    fi
                fi
            fi

            if [ -n "$token" ] && [ "$token" != "null" ]; then
                # The token goes in as a header file on stdin so it never appears in the process list.
                response=$(printf 'Authorization: Bearer %s\n' "$token" | curl -s --max-time 5 \
                    -H @- \
                    -H "Accept: application/json" \
                    -H "Content-Type: application/json" \
                    -H "anthropic-beta: oauth-2025-04-20" \
                    -H "User-Agent: claude-code/2.1.34" \
                    "https://api.anthropic.com/api/oauth/usage" 2>/dev/null)
                prepare_cache_dir
                if [ -n "$response" ] && echo "$response" | jq -e '.five_hour' >/dev/null 2>&1; then
                    usage_data="$response"
                    (umask 077; echo "$response" > "$cache_file") && chmod 600 "$cache_file" 2>/dev/null
                    rm -f "$fail_marker"
                else
                    (umask 077; : > "$fail_marker") 2>/dev/null
                fi
            fi
            if [ -z "$usage_data" ] && [ -f "$cache_file" ]; then
                usage_data=$(cat "$cache_file" 2>/dev/null)
            fi
        fi

        if [ -z "$usage_data" ] && [ -f "$cache_file" ]; then
            usage_data=$(cat "$cache_file" 2>/dev/null)
        fi
    else
        persist_stdin_rates
        [ -f "$cache_file" ] && usage_data=$(cat "$cache_file" 2>/dev/null)
        extra_enabled="${uf_extra_enabled:-false}"
    fi

    if ! $has_stdin_rates && [ -n "$usage_data" ] && parse_usage_data; then
        extra_enabled="$uf_extra_enabled"
        five_hour_pct=$(printf "%.0f" "$uf_five_pct" 2>/dev/null)
        five_hour_reset_epoch=$(iso_to_epoch "$uf_five_reset")
        seven_day_pct=$(printf "%.0f" "$uf_seven_pct" 2>/dev/null)
        seven_day_reset_epoch=$(iso_to_epoch "$uf_seven_reset")
    fi
fi

# ── Rate limit lines ────────────────────────────────────
bar_width=10

five_hour_line=""
if [ -n "$five_hour_pct" ]; then
    five_hour_reset=$(format_epoch_time "$five_hour_reset_epoch" "time")
    five_hour_elapsed=$(window_elapsed_pct "$five_hour_reset_epoch" 18000)
    five_hour_bar=$(build_bar "$five_hour_pct" "$bar_width" "$five_hour_elapsed")
    five_hour_pct_color=$(color_for_pct "$five_hour_pct")
    five_hour_pct_fmt=$(printf "%3d" "$five_hour_pct")

    five_hour_line="${white}current${reset} ${five_hour_bar} ${five_hour_pct_color}${five_hour_pct_fmt}%${reset}"
    [ -n "$five_hour_reset" ] && five_hour_line+=" ${dim}⟳${reset} ${white}${five_hour_reset}${reset}"
    [ -n "$five_hour_elapsed" ] && five_hour_line+=" ${dim}(${five_hour_elapsed}% through)${reset}"
fi

seven_day_line=""
if [ -n "$seven_day_pct" ]; then
    seven_day_reset=$(format_epoch_time "$seven_day_reset_epoch" "datetime")
    seven_day_elapsed=$(window_elapsed_pct "$seven_day_reset_epoch" 604800)
    seven_day_bar=$(build_bar "$seven_day_pct" "$bar_width" "$seven_day_elapsed")
    seven_day_pct_color=$(color_for_pct "$seven_day_pct")
    seven_day_pct_fmt=$(printf "%3d" "$seven_day_pct")

    seven_day_line="${white}weekly${reset}  ${seven_day_bar} ${seven_day_pct_color}${seven_day_pct_fmt}%${reset}"
    [ -n "$seven_day_reset" ] && seven_day_line+=" ${dim}⟳${reset} ${white}${seven_day_reset}${reset}"
    [ -n "$seven_day_elapsed" ] && seven_day_line+=" ${dim}(${seven_day_elapsed}% through)${reset}"
fi

extra_line=""
if [ "$extra_enabled" = "true" ] && [ -n "$usage_data" ]; then
    extra_pct=$(printf "%.0f" "$uf_extra_pct" 2>/dev/null)
    read -r extra_used extra_limit < <(awk -v used="$uf_extra_used" -v limit="$uf_extra_limit" 'BEGIN { printf "%.2f %.2f", used / 100, limit / 100 }')
    extra_bar=$(build_bar "$extra_pct" "$bar_width")
    extra_pct_color=$(color_for_pct "$extra_pct")

    extra_reset=$(date -v+1m -v1d +"%b %-d" 2>/dev/null | tr '[:upper:]' '[:lower:]')
    if [ -z "$extra_reset" ]; then
        extra_reset=$(date -d "$(date +%Y-%m-01) +1 month" +"%b %-d" 2>/dev/null | tr '[:upper:]' '[:lower:]')
    fi

    extra_line="${white}extra${reset}   ${extra_bar} ${extra_pct_color}\$${extra_used}${dim}/${reset}${white}\$${extra_limit}${reset} ${dim}⟳${reset} ${white}${extra_reset}${reset}"
fi

# ── Host memory, swap, disk and load ────────────────────
# Memory used matches Activity Monitor: app (anonymous minus purgeable) + wired + compressed.
memory_segment=""
mem_total_bytes=$(sysctl -n hw.memsize 2>/dev/null)
if [ -n "$mem_total_bytes" ]; then
    mem_used_bytes=$(vm_stat 2>/dev/null | awk '
        /page size of/ { pagesize = $8 }
        /^Anonymous pages/ { anon = $3 }
        /^Pages purgeable/ { purgeable = $3 }
        /^Pages wired down/ { wired = $4 }
        /^Pages occupied by compressor/ { compressed = $5 }
        END { printf "%.0f", (anon - purgeable + wired + compressed) * pagesize }')
    if [ -n "$mem_used_bytes" ] && [ "$mem_used_bytes" -gt 0 ]; then
        mem_pct=$(( mem_used_bytes * 100 / mem_total_bytes ))
        mem_used_gb=$(awk -v b="$mem_used_bytes" 'BEGIN { printf "%4.1f", b / 1073741824 }')
        mem_total_gb=$(( mem_total_bytes / 1073741824 ))
        memory_segment="${white}memory${reset} $(build_bar "$mem_pct" "$bar_width") $(color_for_pct "$mem_pct")$(printf "%3d" "$mem_pct")%${reset} ${white}${mem_used_gb}${dim}/${reset}${white}${mem_total_gb}G${reset}"

        # macOS grows the swap file on demand, so a percentage of its total is
        # meaningless; the amount spilled to disk is the pressure signal.
        swap_used_mb=$(sysctl -n vm.swapusage 2>/dev/null | awk '{ for (i = 1; i <= NF; i++) if ($i == "used") { sub(/M$/, "", $(i + 2)); print int($(i + 2)) } }')
        if [ -n "$swap_used_mb" ]; then
            if [ "$swap_used_mb" -ge 4096 ]; then swap_color=$red
            elif [ "$swap_used_mb" -ge 1024 ]; then swap_color=$yellow
            else swap_color=$green
            fi
            swap_used_gb=$(awk -v mb="$swap_used_mb" 'BEGIN { printf "%4.1f", mb / 1024 }')
            memory_segment+=" ${dim}swap${reset} ${swap_color}${swap_used_gb}G${reset}"
        fi
    fi
fi

# On APFS "/" is the sealed system volume; the Data volume holds the real usage.
disk_segment=""
disk_mount="/System/Volumes/Data"
[ -d "$disk_mount" ] || disk_mount="/"
read -r disk_total_kb disk_avail_kb < <(df -k "$disk_mount" 2>/dev/null | awk 'NR == 2 { print $2, $4 }')
if [ -n "$disk_total_kb" ] && [ "$disk_total_kb" -gt 0 ]; then
    disk_pct=$(( (disk_total_kb - disk_avail_kb) * 100 / disk_total_kb ))
    disk_free_gb=$(awk -v kb="$disk_avail_kb" 'BEGIN { printf "%3.0f", kb / 1048576 }')
    disk_segment="${white}disk${reset}   $(build_bar "$disk_pct" "$bar_width") $(color_for_pct "$disk_pct")$(printf "%3d" "$disk_pct")%${reset} ${white}${disk_free_gb}G${reset} ${dim}free${reset}"
fi

# Load averaged over the last 1, 5 and 15 minutes, as a percentage of the cores
# so machines compare: 100% is every core busy, anything above is queueing.
load_segment=""
read -r load_1 load_5 load_15 < <(sysctl -n hw.ncpu vm.loadavg 2>/dev/null | awk '
    NR == 1 { cores = $1 }
    NR == 2 && cores > 0 { printf "%.0f %.0f %.0f", $2 * 100 / cores, $3 * 100 / cores, $4 * 100 / cores }')
if [ -n "$load_15" ]; then
    load_segment="${white}load${reset} "
    for load_window in "1m:$load_1" "5m:$load_5" "15m:$load_15"; do
        load_pct=${load_window#*:}
        if [ "$load_pct" -ge 200 ]; then load_color=$red
        elif [ "$load_pct" -ge 100 ]; then load_color=$yellow
        else load_color=$green
        fi
        load_segment+="  ${dim}${load_window%%:*}${reset} ${load_color}${load_pct}%${reset}"
    done
fi

# Visible width of a segment: colour codes stripped, multibyte glyphs counted once.
visible_width() {
    local plain
    plain=$(printf "%s" "$1" | sed 's/\\033\[[0-9;]*m//g')
    LC_ALL=en_US.UTF-8 bash -c 'printf "%s" "${#1}"' _ "$plain"
}

# Host stats form the left column so every row starts flush; Claude Code trims
# leading whitespace, which broke alignment when they sat on the right.
host_column_width=0
for segment in "$memory_segment" "$disk_segment" "$load_segment"; do
    [ -z "$segment" ] && continue
    segment_width=$(visible_width "$segment")
    [ "$segment_width" -gt "$host_column_width" ] && host_column_width=$segment_width
done

join_columns() {
    local left=$1 right=$2
    if [ -n "$left" ] && [ -n "$right" ]; then
        local padding=$(( host_column_width - $(visible_width "$left") ))
        printf "%s%${padding}s%s" "$left" "" "${sep}${right}"
    else
        printf "%s" "${left}${right}"
    fi
}

rate_lines=""
for row in "$(join_columns "$memory_segment" "$five_hour_line")" \
           "$(join_columns "$disk_segment" "$seven_day_line")" \
           "$(join_columns "$load_segment" "$extra_line")"; do
    [ -z "$row" ] && continue
    [ -n "$rate_lines" ] && rate_lines+="\n"
    rate_lines+="$row"
done

# ── Output ──────────────────────────────────────────────
printf "%b\n%b" "$identity" "$line1"
[ -n "$rate_lines" ] && printf "\n\n%b" "$rate_lines"

exit 0