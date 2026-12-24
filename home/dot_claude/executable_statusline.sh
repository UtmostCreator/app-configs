#!/usr/bin/env bash
# Claude Code statusLine command. Claude Code pipes a JSON object on stdin
# (see `statusLine` in settings.json). Field reference:
# https://code.claude.com/docs/en/statusline#available-data
#
# One row, the same at every width, and a second row only when it has something to say:
#   RC │ ◆ agent │ project ⎇ branch · 49 changed · ↑1 │ Opus 5.6 medium │ Ctx 65% used │ 7d 84% used ↻Tue
#   WT name · PR #184 approved │ Cache 42% cold
# A segment is here because it changes what you do next; healthy values stay hidden:
#   RC               the session is connected to Remote Control
#   49 changed       changed, staged and untracked paths (git status)
#   ↑A ↓B            ahead/behind the upstream as last fetched; this script never fetches
#   Ctx 65% used     real context-window usage (no fixed 200k marker); "Ctx —" when the
#                    payload lacks it, never a fake 0%. Green <75%, yellow <85%, orange
#                    <95%, bold red above
#   7d 84% used      the weekly quota, with its reset time; always shown when reported
#   5h 84% used      only from QUOTA_SHOW percent, with its reset time
#   Cache            only when the hit ratio is below 80% or the cache is cold
# Left out on purpose: token counts and bars (they repeat the percentage; /context),
# cost and session time (/usage), +/- line counts (git diff --stat).
# "│" and "·" become "|" and "-" in a non-UTF-8 locale. NO_COLOR, when set and
# non-empty, removes the escape codes and nothing else.
# Colours (256-colour codes; the names and levels stay as text, NO_COLOR: no codes):
#   model   by price tier on one blue ramp, brighter = dearer: Haiku 62, Sonnet 67,
#           Opus 39, Fable and Mythos 45 (the dearest); an unknown family is neutral
#   effort  the effort word, brighter = more effort: low 96, medium 133,
#           high 170, xhigh 207, max 213
#   agent   "◆ agent" takes the `color:` of its definition file (<current_dir or
#           project_dir>/.claude/agents/<name>.md, then $CLAUDE_CONFIG_DIR or ~/.claude
#           /agents/): red 131, blue 75, green 108, yellow 179, purple 140, orange 173,
#           pink 175, cyan 37. Without a file or a known colour: the fixed table of the
#           Glyphbrace agents, then a stable pick from an 8-colour palette by name.
#   All of these avoid the reserved warning colours of the context and quota scales.
# A row wider than $COLUMNS minus EDGE loses its least important parts first (see set_drops).
# A quota at QUOTA_KEEP percent or more is never dropped, at any width.
# The auto/permission mode is left to Claude Code's own footer.
#
# STATUSLINE_NOW (epoch seconds) pins the clock for tests. Git results are
# cached STATUSLINE_GIT_TTL seconds (default 5, 0 disables) per directory in
# $XDG_RUNTIME_DIR (else $TMPDIR, else /tmp)/claude-statusline-<uid>.
# shellcheck disable=SC2154  # payload variables are assigned by the jq eval below
set -euo pipefail
shopt -s extglob

RED=$'\033[0;31m'
YELLOW=$'\033[0;33m'
GREEN=$'\033[0;32m'
BLUE=$'\033[0;34m'
MAGENTA=$'\033[0;35m'
ORANGE=$'\033[38;5;208m'
BOLD_RED=$'\033[1;31m'
NC=$'\033[0m'
if [[ -n "${NO_COLOR:-}" ]]; then
    RED="" YELLOW="" GREEN="" BLUE="" MAGENTA="" ORANGE="" BOLD_RED="" NC=""
fi
QUOTA_SHOW=70   # the 5h quota is not shown below this percentage; 7d always is
QUOTA_KEEP=85   # quotas from this percentage are never dropped to make a row fit
CACHE_LOW=80    # cache hit ratios from this percentage are not shown
# Columns Claude Code needs for its own spacing: 4, plus twice the statusLine `padding`
# of settings.json (2). A longer row is cut off with "…".
EDGE=8

# level_color <percent> (quotas): green below QUOTA_SHOW, yellow below 85, orange below
# 95 (the QUOTA_KEEP warning band starts at 85), red otherwise.
level_color() {
    if   (( $1 < QUOTA_SHOW )); then printf %s "$GREEN"
    elif (( $1 < 85 )); then printf %s "$YELLOW"
    elif (( $1 < 95 )); then printf %s "$ORANGE"
    else                     printf %s "$RED"
    fi
}

# pressure_color <percent>: green below 75, yellow below 85, orange below 95,
# bold red otherwise (context window pressure).
pressure_color() {
    if   (( $1 < 75 )); then printf %s "$GREEN"
    elif (( $1 < 85 )); then printf %s "$YELLOW"
    elif (( $1 < 95 )); then printf %s "$ORANGE"
    else                     printf %s "$BOLD_RED"
    fi
}

# sgr_set <var> <n>: sets <var> to foreground colour n of the 256-colour palette ("" under
# NO_COLOR); an assignment, not a command substitution, so it costs no fork.
sgr_set() { if [[ -n "${NO_COLOR:-}" ]]; then printf -v "$1" ''; else printf -v "$1" '\033[38;5;%sm' "$2"; fi; }

# Model, effort and agent colours (256-colour codes tuned for dark backgrounds; the
# bright ones fall below 3:1 contrast on light themes. None of them is a reserved
# warning colour of the quota and context scales). Colour is never the only signal: names and levels stay as text.
# subagent-statusline.sh is a separate jq program that chezmoi installs on its own,
# so it carries a copy of these tables (kept in step by the parity tests in
# claude-subagent-statusline.bats).
#
# Model, by price tier on one blue ramp, brighter = dearer:
#   Fable/Mythos 45 (brightest, dearest)  Opus 39  Sonnet 67 (mid)  Haiku 62 (dim, cheapest)
#   An unknown family: neutral (no code; no price is guessed).
# Effort, on one magenta ramp, brighter = more effort (applied to the effort text):
#   low 96  medium 133  high 170  xhigh 207  max 213   (unknown level: neutral)
# Agent, from the agent definition's frontmatter `color:` (Claude Code colour names):
#   red 131  blue 75  green 108  yellow 179  purple 140  orange 173  pink 175  cyan 37
#
# model_color <var> <display name>: sets <var> to the model's colour code ("" = neutral).
model_color() {
    case "${2,,}" in
        fable*|mythos*) sgr_set "$1" 45 ;;
        opus*)   sgr_set "$1" 39 ;;
        sonnet*) sgr_set "$1" 67 ;;
        haiku*)  sgr_set "$1" 62 ;;
        *)       printf -v "$1" '' ;;
    esac
}

# effort_color <var> <level>: sets <var> to the effort's colour code ("" = neutral).
effort_color() {
    case "$2" in
        low)    sgr_set "$1" 96 ;;
        medium) sgr_set "$1" 133 ;;
        high)   sgr_set "$1" 170 ;;
        xhigh)  sgr_set "$1" 207 ;;
        max)    sgr_set "$1" 213 ;;
        *)      printf -v "$1" '' ;;
    esac
}

# colour_name_code <colour name>: the 256-colour code for a Claude Code colour
# name, set in REPLY; returns 1 for any other word.
colour_name_code() {
    case "$1" in
        red) REPLY=131 ;; blue) REPLY=75 ;; green) REPLY=108 ;; yellow) REPLY=179 ;;
        purple) REPLY=140 ;; orange) REPLY=173 ;; pink) REPLY=175 ;; cyan) REPLY=37 ;;
        *) return 1 ;;
    esac
}

# agent_def_color <name>: the colour code from the `color:` line of the agent's
# definition file, set in REPLY (return 1 when there is none). Looked up in
# <current_dir>/.claude/agents, <project_dir>/.claude/agents, then the user-level
# agents directory; the first file that has frontmatter decides. Only the frontmatter
# is read (up to 30 lines of 256 bytes), with builtins only (no fork). The name must be a plain
# file name ([A-Za-z0-9._-], not starting with "."), so it cannot leave agents/.
agent_def_color() {
    local name=$1 dir line n seen
    [[ "$name" =~ ^[A-Za-z0-9_-][A-Za-z0-9._-]*$ ]] || return 1
    # Windows-style paths (Git Bash): backslashes become slashes, which Git Bash accepts
    # (C:/Users/x/proj); anywhere a path does not resolve the file test just fails.
    local cd_=${current_dir//\\//} pd_=${project_dir//\\//}
    for dir in "$cd_/.claude/agents" "$pd_/.claude/agents" "${CLAUDE_CONFIG_DIR:-${HOME:-/nonexistent}/.claude}/agents"; do
        [[ -f "$dir/$name.md" && -r "$dir/$name.md" ]] || continue
        n=0 seen=0
        # Bounded: at most 30 lines of at most 256 bytes each.
        while IFS= read -r -n 256 line && (( ++n <= 30 )); do
            line=${line%$'\r'}
            if [[ "$line" == "---" ]]; then
                (( ++seen >= 2 )) && return 1
            elif (( n == 1 )); then
                break    # no frontmatter fence: not an agent definition, try the next location
            elif [[ "$line" =~ ^color:[[:space:]]*[\"\']?([A-Za-z]+)[\"\']?[[:space:]]*$ ]]; then
                colour_name_code "${BASH_REMATCH[1],,}" && return 0
                return 1
            fi
        done < "$dir/$name.md"
        # The first definition with frontmatter decides, like Claude Code: a project
        # file without a (valid) colour shadows the user-level one.
        (( n > 1 )) && return 1
    done
    return 1
}

# agent_color <var> <name>: sets <var> to the agent's colour code. Order: the agent
# definition's `color:`, then the fixed table of Glyphbrace's agents (the same
# colours as their definition files), then one of eight palette colours picked by
# the sum of the character codes of the lower-cased name (keeping only a-z 0-9 _ -),
# modulo 8: the same name always gets the same colour on every run and host.
# subagent-statusline.sh holds the table and computes the identical sum in jq.
agent_color() {
    local name=${2,,} sum=0 code i cname=""
    if agent_def_color "$2"; then sgr_set "$1" "$REPLY"; return 0; fi
    case "$name" in
        orchestrator)                                                            cname=purple ;;
        architect|plan-writer)                                                   cname=blue ;;
        implementer|super-implementer|configuration-maintainer|local-maintainer) cname=green ;;
        reviewer|agent-definition-reviewer)                                      cname=yellow ;;
        researcher|fleet-assessor|phoenix-analyzer)                              cname=cyan ;;
        release-auditor)                                                         cname=red ;;
        agent-factory)                                                           cname=pink ;;
    esac
    if [[ -n "$cname" ]]; then
        colour_name_code "$cname"; sgr_set "$1" "$REPLY"
        return 0
    fi
    local palette=(74 103 109 116 133 138 143 152) clean=${name//[^a-z0-9_-]/}
    for (( i = 0; i < ${#clean}; i++ )); do
        printf -v code %d "'${clean:i:1}"
        sum=$(( sum + code ))
    done
    sgr_set "$1" "${palette[sum % ${#palette[@]}]}"
}

# UTF-8 locale: "│" and "·" separators; otherwise "|" and "-".
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
    *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) SEP="│" DOT="·" ;;
    *)                                SEP="|" DOT="-" ;;
esac

# width <text>: display columns, ignoring colour codes. Counts UTF-8 characters
# (byte length minus continuation bytes, so it does not depend on the caller's
# locale) and counts two cells for what terminals draw double width. It errs on
# the side of over-counting, which only costs a little padding:
#   - every 3-byte lead from E3 to EF (U+3000-U+FFFF: CJK, Hangul, fullwidth forms,
#     private use) and every 4-byte lead F0-F4 (emoji);
#   - the BMP symbol blocks U+2600-U+27BF and U+2B50/U+2B55 (E2 98-9E, E2 AD 90/95:
#     many are emoji such as U+2728).
width() {
    local plain=${1//$'\033'\[*([0-9;])m/} LC_ALL=C
    local calm=${plain//$'\342\234\232'/}
    local sym=${calm//$'\342'[$'\230'-$'\236']/} star=${calm//$'\342\255'[$'\220\225']/}
    local extra=$(( (${#calm} - ${#sym}) / 2 + (${#calm} - ${#star}) / 3 ))
    plain=${plain//[$'\200'-$'\277']/}
    local wide=${plain//[!$'\343'-$'\364']/}
    printf %s $(( ${#plain} + ${#wide} + extra ))
}

# join <separator> <parts...>: join the non-empty parts.
join() {
    local sep=$1 out="" part
    shift
    for part in "$@"; do
        [[ -z "$part" ]] && continue
        out+="${out:+$sep}$part"
    done
    printf %s "$out"
}

NOW=${STATUSLINE_NOW:-$(date +%s)}

# One jq pass turns the payload into shell variables.
eval "$(jq -r --argjson now "$NOW" '
    def round: . + 0.5 | floor;
    def pad2: tostring | if length < 2 then "0" + . else . end;
    # Weekday when a day or more away, otherwise a countdown.
    def reset_in:
        (. - $now) as $s
        | if $s >= 86400 then strflocaltime("%a")
          elif $s >= 3600 then "\($s / 3600 | floor)h\(($s % 3600) / 60 | floor | pad2)m"
          else "\([($s / 60 | floor), 0] | max)m" end;
    def quota($w):
        ((.rate_limits | objects | .[$w] | objects) // {})
        | if (.used_percentage | type) != "number" then ["", ""]
          else [(.used_percentage | round | tostring),
                (if (.resets_at | type) == "number" then .resets_at | reset_in else "" end)] end;
    # A number as a rounded integer string, otherwise "" (field absent or odd).
    def whole(f): f | if type == "number" then round | tostring else "" end;

    # An object field, or {} when the payload holds anything else (string, null...).
    def obj(f): (f | objects) // {};
    # A string field, or "" for any other type.
    def str(f): f | if type == "string" then . else "" end;

    obj(.context_window) as $cw
    | obj(.workspace) as $ws
    | obj(.model) as $model
    | obj(.effort) as $eff
    | obj(.worktree) as $wt
    | obj(.pr) as $pr
    | obj(.prompt_cache) as $pc
    | (($cw.total_input_tokens | type) == "number") as $has_used
    # No window size in the payload means no size: never assume 200k.
    | (($cw.context_window_size | type) == "number" and $cw.context_window_size > 0) as $has_size
    | (if $has_size then $cw.context_window_size else 0 end) as $size
    | (if $has_used then $cw.total_input_tokens else 0 end) as $used
    | quota("five_hour") as $q5
    | quota("seven_day") as $q7
    | @sh "project_dir=\((str($ws.project_dir) | select(. != "")) // str(.cwd))",
      @sh "session_id=\(str(.session_id))",
      @sh "current_dir=\((str($ws.current_dir) | select(. != "")) // str(.cwd))",
      @sh "model_name=\(str($model.display_name) | select(. != "") // "unknown" | sub(" \\([^)]*context\\)$"; ""))",
      @sh "agent_key=\(.agent | if type == "string" then . elif type == "object" then (.name? // "") else "" end | tostring | gsub("[[:cntrl:]]"; ""))",
      @sh "agent_name=\(.agent | if type == "string" then . elif type == "object" then (.name? // "") else "" end | tostring | gsub("[[:cntrl:]]"; "") | if length > 20 then .[0:19] + "…" else . end)",
      @sh "effort=\(str($eff.level))",
      @sh "ctx_pct=\(if ($cw.used_percentage | type) == "number" then $cw.used_percentage | round
                      elif $has_used and $has_size then $used * 100 / $size | round else "" end)",
      @sh "cache_observed=\($pc.caching_observed == true)",
      @sh "cache_warm=\($pc.warm == true)",
      @sh "cache_hit=\(whole($pc.hit_ratio | if type == "number" then . * 100 else . end))",
      @sh "q5_pct=\($q5[0])", @sh "q5_reset=\($q5[1])",
      @sh "q7_pct=\($q7[0])", @sh "q7_reset=\($q7[1])",
      @sh "worktree=\(str($wt.name) | select(. != "") // str($ws.git_worktree))",
      @sh "pr_number=\(whole($pr.number))",
      @sh "pr_state=\(str($pr.review_state))"
')"

# Remote Control is not in the statusLine payload. Claude Code keeps a state
# file per running session in <config>/sessions/<pid>.json and sets
# bridgeSessionId there while the session is connected. That file is internal,
# so any surprise (no dir, bad JSON, renamed field) just means no tag. When a
# resume left several files for this session, the latest updatedAt wins.
remote_control=""
sessions_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/sessions"
if [[ -n "$session_id" && -d "$sessions_dir" ]]; then
    # grep narrows to this session's files; each is parsed on its own so one
    # malformed file cannot hide the rest.
    grep -lF -- "$session_id" "$sessions_dir"/*.json 2>/dev/null \
        | while IFS= read -r f; do jq -c . "$f" 2>/dev/null || true; done \
        | jq -e -s --arg id "$session_id" '
            map(select(.sessionId == $id)) | sort_by(.updatedAt // 0) | last
            | .bridgeSessionId // "" | length > 0' >/dev/null 2>&1 \
        && remote_control="${GREEN}RC${NC}"
fi

# git_state <dir>: one tab-separated line, "-" standing for an empty branch
# (so `read` never sees an empty field):
#   epoch branch changed ahead behind
# changed counts paths (staged, modified, untracked; each once). ahead and behind
# compare with the upstream as last fetched; nothing here touches the network.
git_state() {
    local dir=$1 status_out head t a b
    status_out=$(git --no-optional-locks -C "$dir" status --porcelain=v2 --branch 2>/dev/null) || true
    if [[ -z "$status_out" ]]; then
        printf '%s\t-\t0\t0\t0\n' "$NOW"
        return
    fi
    read -r head _ t a b < <(awk '
        $1 == "#" && $2 == "branch.head" { head = $3 }
        $1 == "#" && $2 == "branch.oid"  { oid = $3 }
        $1 == "#" && $2 == "branch.ab"   { a = substr($3, 2); b = substr($4, 2) }
        $1 == "1" || $1 == "2" || $1 == "u" || $1 == "?" { t++ }
        END { print head, oid, t + 0, a + 0, b + 0 }' <<<"$status_out")
    if [[ "$head" == "(detached)" ]]; then
        head=$(git --no-optional-locks -C "$dir" rev-parse --short HEAD 2>/dev/null || true)
    fi
    head=${head//[[:cntrl:]]/}
    printf '%s\t%s\t%s\t%s\t%s\n' "$NOW" "${head:--}" "$t" "$a" "$b"
}

# git_cached <dir>: git_state, reused for STATUSLINE_GIT_TTL seconds. The cache
# lives in a per-user directory that must be a real directory (not a symlink)
# owned by us; anything doubtful runs uncached. A cached line is only used when
# the whole line matches the exact shape git_state writes (epoch, branch with
# no control characters, three integers), so planted data is a cache miss and
# is never evaluated; it is also never sourced.
git_cached() {
    local dir=$1 ttl=${STATUSLINE_GIT_TTL:-5} cache_dir key file line ts
    local shape=$'^([0-9]{1,12})\t[^[:cntrl:]]+(\t[0-9]{1,9}){3}$'
    if [[ "$ttl" =~ ^[0-9]+$ ]] && (( ttl > 0 )); then
        cache_dir="${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/claude-statusline-$(id -u)"
        if [[ ! -e "$cache_dir" && ! -L "$cache_dir" ]]; then
            mkdir -m 700 "$cache_dir" 2>/dev/null || true
        fi
        if [[ -d "$cache_dir" && ! -L "$cache_dir" && -O "$cache_dir" ]]; then
            key=$(printf %s "$dir" | cksum)
            file="$cache_dir/${key%% *}"
            if [[ -f "$file" && ! -L "$file" ]] && IFS= read -r line <"$file" \
                && [[ "$line" =~ $shape ]]; then
                ts=${BASH_REMATCH[1]}
                if (( NOW >= ts && NOW - ts < ttl )); then
                    printf '%s\n' "$line"
                    return
                fi
            fi
            line=$(git_state "$dir")
            { printf '%s\n' "$line" >"$file.$$" && mv -f "$file.$$" "$file"; } 2>/dev/null || true
            printf '%s\n' "$line"
            return
        fi
    fi
    git_state "$dir"
}

# Project = the dir Claude was launched in; branch follows current_dir so a
# worktree/`cd` elsewhere shows the branch actually being edited.
project=$(basename "${project_dir:-$PWD}")
branch="" changed=0 ahead=0 behind=0
if [[ -n "$current_dir" ]]; then
    IFS=$'\t' read -r _ branch changed ahead behind < <(git_cached "$current_dir")
    [[ "$branch" == "-" ]] && branch=""
fi

# repo names the count of changed paths; repo_short keeps only the * marker.
repo="${GREEN}${project}${NC}"
repo_short=$repo
if [[ -n "$branch" ]]; then
    repo+=" ${MAGENTA}⎇ ${branch}${NC}"
    repo_short=$repo
    changed_seg="" sync_seg=""
    if (( changed > 0 )); then
        changed_seg="${YELLOW}${changed} changed${NC}"
        repo_short+="${YELLOW}*${NC}"
    fi
    (( ahead > 0 ))  && sync_seg+="↑${ahead}"
    (( behind > 0 )) && sync_seg+="↓${behind}"
    repo=$(join " $DOT " "$repo" "$changed_seg" "${sync_seg:+${BLUE}${sync_seg}${NC}}")
fi

model_color model_col "$model_name"
effort_color effort_col "$effort"
agent_tag="" agent_tag_short=""
if [[ -n "$agent_name" ]]; then
    # The colour is keyed on the full name, not the shortened label.
    agent_color agent_col "$agent_key"
    agent_tag="${agent_col}◆ ${agent_name}${NC}"
    agent_tag_short="${agent_col}◆ ${agent_name:0:4}${NC}"
fi

# Context: pressure colour on the whole segment. A missing field is "—", never 0%.
if [[ -n "$ctx_pct" ]]; then
    ctx_seg="$(pressure_color "$ctx_pct")Ctx ${ctx_pct}% used${NC}"
    ctx_short="$(pressure_color "$ctx_pct")Ctx ${ctx_pct}%${NC}"
else
    ctx_seg="Ctx —" ctx_short="Ctx —"
fi

wt_seg="${worktree:+WT $worktree}"
pr_seg=""
if [[ -n "$pr_number" ]]; then
    case "$pr_state" in
        approved)          pr_color=$GREEN ;;
        changes_requested) pr_color=$RED ;;
        *)                 pr_color=$YELLOW ;;
    esac
    pr_seg="PR #${pr_number}${pr_state:+ ${pr_color}${pr_state}${NC}}"
fi

# Prompt cache: nothing while it is warm and mostly hit.
cache_seg=""
if [[ "$cache_observed" == true ]]; then
    cache_low="" cache_cold=""
    if [[ -n "$cache_hit" ]] && (( cache_hit < CACHE_LOW )); then
        if (( cache_hit >= 50 )); then cache_low="${YELLOW}${cache_hit}%${NC}"
        else                           cache_low="${RED}${cache_hit}%${NC}"
        fi
    fi
    [[ "$cache_warm" != true ]] && cache_cold="${YELLOW}cold${NC}"
    [[ -n "$cache_low$cache_cold" ]] && cache_seg=$(join " " "Cache" "$cache_low" "$cache_cold")
fi

# quota <label> <percent> <reset>: the quota segment, or nothing when it is absent,
# a 5h quota below QUOTA_SHOW, or dropped to make the row fit.
quota() {
    local label=$1 pct=$2 reset=$3 used=" used"
    [[ -n "$pct" ]] || return 0
    [[ "$label" == 7d ]] || (( pct >= QUOTA_SHOW )) || return 0
    if (( pct < QUOTA_KEEP )); then
        if [[ "$label" == 7d ]]; then (( ! drop_7d )) || return 0
        else                          (( ! drop_5h )) || return 0
        fi
    fi
    (( drop_resets )) && reset=""
    (( drop_used )) && used=""
    printf %s "$(level_color "$pct")${label} ${pct}%${used}${NC}${reset:+ ↻$reset}"
}

# set_drops <level>: what row 1 has given up at each level, least important first.
# The weekly quota, the context and the project outlast the model; the agent tag is shortened to
# "◆ orch" first and is dropped last of all.
set_drops() {
    drop_counts=$(( $1 >= 1 )) drop_resets=$(( $1 >= 2 )) drop_rc=$(( $1 >= 3 ))
    drop_effort=$(( $1 >= 4 )) drop_used=$(( $1 >= 5 )) drop_5h=$(( $1 >= 6 ))
    drop_agent_short=$(( $1 >= 7 )) drop_model=$(( $1 >= 8 )) drop_7d=$(( $1 >= 9 ))
    drop_ctx=$(( $1 >= 10 )) drop_repo=$(( $1 >= 11 )) drop_agent=$(( $1 >= 12 ))
}

# render: sets row1 from the drop_* flags.
render() {
    local rc_part=$remote_control agent_part=$agent_tag repo_part=$repo ctx_part=$ctx_seg
    local model_part="${model_col}${model_name}${model_col:+$NC}" quotas
    if [[ -n "$effort" ]] && (( ! drop_effort )); then
        model_part+=" ${effort_col}${effort}${effort_col:+$NC}"
    fi
    (( drop_counts )) && repo_part=$repo_short
    (( drop_rc )) && rc_part=""
    (( drop_agent_short )) && agent_part=$agent_tag_short
    (( drop_model )) && model_part=""
    (( drop_used )) && ctx_part=$ctx_short
    (( drop_ctx )) && ctx_part=""
    (( drop_repo )) && repo_part=""
    (( drop_agent )) && agent_part=""
    quotas=$(join " $DOT " "$(quota 5h "$q5_pct" "$q5_reset")" "$(quota 7d "$q7_pct" "$q7_reset")")
    row1=$(join " $SEP " "$rc_part" "$agent_part" "$repo_part" "$model_part" "$ctx_part" "$quotas")
}

# Unknown width (COLUMNS unset or not a number) is treated as unlimited.
cols=999
[[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && cols=$(( COLUMNS - EDGE ))

for (( level = 0; level <= 12; level++ )); do
    set_drops "$level"
    render
    (( $(width "$row1") <= cols )) && break
done
# Too narrow for anything: print the project rather than an empty line.
[[ -n "$row1" ]] || row1=$repo_short

row2=$(join " $SEP " "$(join " $DOT " "$wt_seg" "$pr_seg")" "$cache_seg")
(( $(width "$row2") <= cols )) || row2=$cache_seg

for r in "$row1" "$row2"; do
    [[ -n "$r" ]] && printf '%s\n' "$r"
done
exit 0
