#!/usr/bin/env bats
# bats file_tags=component:docs
# ADR frontmatter and index contract (docs/architecture/decisions/index.md).
#
# Required, machine-checked: adr (= filename number), status and platforms
# (closed sets), amends/supersedes/superseded_by (positive integers naming
# existing ADRs; a superseded ADR needs superseded_by; the amended file
# must mention the amender), exactly one index row per ADR whose status column
# equals the frontmatter status, and a human "Status:" line that starts with the
# same status. The index row also shows a delivery state that fits the status. areas, permits, forbids and related are optional: their
# format is checked only when present. For ADRs numbered above 19 a windows
# platform needs ADR-0019 in amends or related; earlier ADRs are exempt.
#
# Version 2 records (`format: 2`) have their own statuses, may leave out the
# relation lists and have no "Status:" line; ops/check-adr-layout.py checks the rest.
#
# It checks the ADRs that exist in the tree; an ADR that lands from another
# branch must bring frontmatter and an index row. Seeded tests copy fixed short
# records and their index, inject one defect and check it is caught.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

STATUSES="decided decided-unverified partly-decided proposed trial superseded rejected"
STATUSES_2="proposed accepted rejected superseded retired"
PLATFORMS="linux nixos macos wsl windows cross"

FM_KEYS="adr format status platforms amends supersedes superseded_by areas permits forbids related"

# Read frontmatter and the human status from the same open file.
fm_load() {
    local line key
    FM=()
    word=
    IFS= read -r line && [ "$line" = "---" ] || return 1
    while IFS= read -r line && [ "$line" != "---" ]; do
        key="${line%%:*}"
        [ "$key" != "$line" ] || continue
        [[ " $FM_KEYS " == *" $key "* ]] || continue
        [ -z "${FM[$key]+set}" ] || continue
        line="${line#"$key":}"
        FM[$key]="${line#"${line%%[! ]*}"}"
    done
    while IFS= read -r line; do
        [[ "$line" == '# ADR-'* ]] || continue
        IFS= read -r line || break
        if [[ "$line" =~ ^Status:\ ([A-Za-z-]+) ]]; then word="${BASH_REMATCH[1]}"; fi
        break
    done
}

# Populate the caller's items array without a subshell per frontmatter key.
list_items() {
    local item rest="${1//[][]/},"
    items=()
    while [ -n "$rest" ]; do
        item="${rest%%,*}"; rest="${rest#*,}"
        item="${item#"${item%%[! ]*}"}"
        item="${item%"${item##*[! ]}"}"
        if [ -n "$item" ]; then items+=("$item"); fi
    done
}

in_set() { local x="$1"; shift; local s; for s in "$@"; do [ "$s" = "$x" ] && return 0; done; return 1; }

# mentions TEXT FILE...: true when a file holds TEXT. No process per ADR.
mentions() {
    local text="$1" f body; shift
    for f in "$@"; do
        IFS= read -r -d '' body <"$f" || true
        [[ "$body" != *"$text"* ]] || return 0
    done
    return 1
}

# seed FILE SED-EXPR: apply a sed edit and fail the test if nothing changed.
seed() {
    local before after
    before="$(cksum <"$1")"; sed -i "$2" "$1"; after="$(cksum <"$1")"
    [ "$before" != "$after" ] || { echo "seed did not change $1 ($2)"; return 1; }
}

# check ROOT: one line per violation on stdout.
check() {
    local root="$1" dir f base n num s v k word ref col label row windows leading
    local index_link='^[[:blank:]]+\[([0-9]{4})\]\(([^)]+)\)'
    local -A FM=() index_count=() index_status=()
    local -a items=() platforms=() targets=()
    dir="$root/docs/architecture/decisions"
    while IFS='|' read -r leading label _ col _; do
        [[ -z "$leading" && "$label" =~ $index_link ]] || continue
        row="${BASH_REMATCH[1]}:${BASH_REMATCH[2]}"
        index_count[$row]=$((${index_count[$row]:-0} + 1))
        col="${col#"${col%%[! ]*}"}"
        index_status[$row]="${col%"${col##*[! ]}"}"
    done <"$dir/index.md"
    for f in "$dir"/[0-9]*.md; do
        base="${f##*/}"; n="${base:0:4}"; num=$((10#$n))
        fm_load <"$f" || { echo "$base: no frontmatter"; continue; }
        [ "${FM[adr]-}" = "$num" ] || echo "$base: adr key is not $num"
        s="${FM[status]-}"
        if [ "${FM[format]-}" = 2 ]; then in_set "$s" $STATUSES_2; else in_set "$s" $STATUSES; fi || echo "$base: status '$s' not allowed"
        list_items "${FM[platforms]-}"
        platforms=("${items[@]}")
        ((${#platforms[@]})) || echo "$base: platforms empty"
        for v in "${platforms[@]}"; do
            in_set "$v" $PLATFORMS || echo "$base: platform '$v' not allowed"
        done
        for k in amends supersedes superseded_by; do
            [ -n "${FM[$k]-}" ] || [ "${FM[format]-}" = 2 ] || echo "$base: $k missing"
            list_items "${FM[$k]-}"
            for v in "${items[@]}"; do
                if ! [[ "$v" =~ ^[1-9][0-9]*$ ]]; then echo "$base: $k item '$v' is not a plain ADR number"; continue; fi
                printf -v ref '%04d' "$v"
                targets=("$dir/$ref-"*.md)
                [ -f "${targets[0]}" ] || { echo "$base: $k names missing ADR $v"; continue; }
                if [ "$k" = amends ]; then
                    mentions "ADR-$n" "${targets[@]}" || echo "$base: amends $v but ADR $v never mentions ADR-$n"
                fi
            done
        done
        if [ "$s" = superseded ] && ((${#items[@]} == 0)); then
            echo "$base: superseded without superseded_by"
        fi
        for k in areas permits forbids; do
            list_items "${FM[$k]-}"
            for v in "${items[@]}"; do
                [[ "$v" =~ ^[A-Za-z0-9._-]+$ ]] || echo "$base: $k item '$v' has a bad format"
            done
        done
        list_items "${FM[related]-}"
        for v in "${items[@]}"; do
            [[ "$v" =~ ^(T-[0-9]+|[1-9][0-9]*)$ ]] || echo "$base: related item '$v' has a bad format"
        done
        row="$n:$base"
        case "${index_count[$row]:-0}" in
            0) echo "$base: no index row" ;;
            1) col="${index_status[$row]}"
               [ "$col" = "$s" ] || echo "$base: index status '$col' differs from '$s'" ;;
            *) echo "$base: more than one index row" ;;
        esac
        [ "${FM[format]-}" = 2 ] || [ "$word" = "$s" ] || echo "$base: Status line starts '$word', frontmatter says $s"
        if [ "$num" -gt 19 ] && in_set windows "${platforms[@]}"; then
            windows=0
            for k in amends related; do
                list_items "${FM[$k]-}"
                if in_set 19 "${items[@]}"; then windows=1; break; fi
            done
            ((windows)) || echo "$base: windows tag without ADR-0019 in amends/related"
        fi
    done
}

# states_for STATUS: the delivery states an index row may show for that status,
# one per line. The status says who decided; the state says what exists today.
states_for() {
    case "$1" in
        decided) printf '%s\n' "Implemented" "Built, checks open" "Partly built" "Policy" ;;
        decided-unverified) printf '%s\n' "Built, checks open" "Partly built" "Selected, not built" ;;
        partly-decided) printf '%s\n' "Built, checks open" "Partly built" "Selected, not built" "Policy" ;;
        proposed) printf '%s\n' "Built, needs owner" "Needs owner" "Needs evidence" ;;
        trial) printf '%s\n' "In trial" ;;
        accepted) printf '%s\n' "Implemented" "Built, checks open" "Partly built" "Selected, not built" "In trial" "Policy" ;;
        superseded) printf '%s\n' "Superseded" ;;
        retired) printf '%s\n' "Retired" ;;
        rejected) printf '%s\n' "Rejected" ;;
    esac
}

# check_states ROOT: one line per index row whose state is missing or
# contradicts its status.
check_states() {
    local leading label status state num
    while IFS='|' read -r leading label _ status state _; do
        [[ -z "$leading" && "$label" =~ ^[[:blank:]]+\[([0-9]{4})\]\( ]] || continue
        num="${BASH_REMATCH[1]}"
        status="${status//[[:blank:]]/}"
        state="${state#"${state%%[![:blank:]]*}"}"
        state="${state%"${state##*[![:blank:]]}"}"
        states_for "$status" | grep -qxF -- "$state" ||
            echo "$num: state '$state' is not allowed for status '$status'"
    done <"$1/docs/architecture/decisions/index.md"
}

# check_rows ROOT: one line per index row whose title, date or platforms differ
# from the ADR's frontmatter.
check_rows() {
    local dir row num title date platforms file want key line
    local -A front=()
    dir="$(dir_of "$1")"
    local re='^\| \[([0-9]{4})\]\(([^)]+)\) \| \*\*(.*)\.\*\* .* \| ([^|]+) \| ([^|]+) \|$'
    while IFS= read -r row; do
        [[ "$row" =~ ^\|\ \[[0-9]{4}\]\( ]] || continue
        if ! [[ "$row" =~ $re ]]; then echo "index row has a bad format: ${row:0:60}"; continue; fi
        num="${BASH_REMATCH[1]}"; file="${BASH_REMATCH[2]}"; title="${BASH_REMATCH[3]}"
        date="${BASH_REMATCH[4]}"; platforms="${BASH_REMATCH[5]}"
        # Builtins only: one process per field took seconds for 80 ADRs.
        front=()
        { IFS= read -r line || true
          while IFS= read -r line && [ "$line" != "---" ]; do front["${line%%:*}"]="${line#*: }"; done
          while [ -z "${front[title]-}" ] && IFS= read -r line; do
              [[ "$line" != '# ADR-'* ]] || front[title]="${line#*: }"
          done
        } <"$dir/$file"
        for key in title date platforms; do
            want="${front[$key]-}"
            want="${want#[\"[]}"; want="${want%[\"\]]}"
            [ "${!key}" = "$want" ] || echo "$num: index $key '${!key}' differs from '$want'"
        done
    done <"$dir/index.md"
}

dir_of() { printf '%s/docs/architecture/decisions' "$1"; }

copy_adrs() {
    local dir
    dir="$(dir_of "$1")"
    mkdir -p "$dir"
    cp "$BATS_TEST_DIRNAME"/fixtures/adr/legacy/*.md "$dir/"
}

@test "every ADR has valid frontmatter, one index row and existing references" {
    run check "$REPO_ROOT"
    [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "the checker sees the ADRs (an empty glob would pass)" {
    [ "$(ls "$REPO_ROOT"/docs/architecture/decisions/[0-9]*.md | wc -l)" -ge 18 ]
}

@test "seeded: an ADR without frontmatter is caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"
    seed "$(ls "$(dir_of "$c")"/0004-*.md)" '1,/^---$/d'
    run check "$c"
    [[ "$output" == *"0004-tailscale-on-windows-only.md: no frontmatter"* ]] || { echo "$output"; return 1; }
}

@test "seeded: wrong adr number, bad status and bad platform are caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"; local f
    f="$(ls "$(dir_of "$c")"/0003-*.md)"
    seed "$f" 's/^adr: 3$/adr: 4/; s/^status: .*/status: maybe/; s/^platforms: .*/platforms: [beos]/'
    run check "$c"
    [[ "$output" == *"adr key is not 3"* ]]
    [[ "$output" == *"status 'maybe' not allowed"* ]]
    [[ "$output" == *"platform 'beos' not allowed"* ]]
}

@test "seeded: a missing index row, a stale index status and a duplicate row are caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"; local i; i="$(dir_of "$c")/index.md"
    seed "$i" '/\[0009\](/d'
    seed "$i" 's/^\(| \[0014\].*\)| decided |/\1| trial |/'
    grep '^| \[0001\]' "$i" >>"$i.dup"; sed -i '/^## Layers/e cat '"$i.dup" "$i"
    run check "$c"
    [[ "$output" == *"0009-two-machines-one-history.md: no index row"* ]]
    [[ "$output" == *"0014-tool-stack-recap.md: index status 'trial' differs"* ]]
    [[ "$output" == *"0001-wsl2-base-nixos-wsl.md: more than one index row"* ]]
}

@test "seeded: a Status line that contradicts the frontmatter is caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"
    seed "$(ls "$(dir_of "$c")"/0018-*.md)" 's/^Status: proposed/Status: decided/'
    run check "$c"
    [[ "$output" == *"0018-interactive-config-manager-frontend.md: Status line starts 'decided'"* ]]
}

@test "seeded: a Status line that loosens the frontmatter status is caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"
    seed "$(ls "$(dir_of "$c")"/0038-*.md)" 's/^Status: decided-unverified/Status: decided/'
    run check "$c"
    [[ "$output" == *"0038-disko-nixos-anywhere-fresh-hosts.md: Status line starts 'decided', frontmatter says decided-unverified"* ]] || { echo "$output"; return 1; }
}

@test "every index row shows a delivery state that fits its status" {
    run check_states "$REPO_ROOT"
    [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "seeded: a proposed ADR shown as implemented and a missing state are caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"; local i; i="$(dir_of "$c")/index.md"
    seed "$i" 's/^\(| \[0018\].*| proposed | \)[^|]*|/\1Implemented |/'
    seed "$i" 's/^\(| \[0004\].*| decided-unverified | \)[^|]*|/\1 |/'
    run check_states "$c"
    [[ "$output" == *"0018: state 'Implemented' is not allowed for status 'proposed'"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"0004: state '' is not allowed for status 'decided-unverified'"* ]] || { echo "$output"; return 1; }
}

@test "seeded: dangling amends, octal item and an unmentioned amender are caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"; local d; d="$(dir_of "$c")"
    seed "$(ls "$d"/0016-*.md)" 's/^amends: .*/amends: [9999]/'
    seed "$(ls "$d"/0018-*.md)" 's/^amends: .*/amends: [010]/'
    seed "$(ls "$d"/0015-*.md)" 's/^amends: .*/amends: [3]/'
    run check "$c"
    [[ "$output" == *"0016-native-windows-claude-status-line.md: amends names missing ADR 9999"* ]]
    [[ "$output" == *"amends item '010' is not a plain ADR number"* ]]
    [[ "$output" == *"0015-wsl-distro-selection-nixos-or-ubuntu.md: amends 3 but ADR 3 never mentions ADR-0015"* ]]
}

@test "seeded: superseded without superseded_by and a bad optional tag are caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"; local f
    f="$(ls "$(dir_of "$c")"/0013-*.md)"
    seed "$f" 's/^status: trial/status: superseded/; s/^forbids: .*/forbids: [bad tag]/'
    run check "$c"
    [[ "$output" == *"superseded without superseded_by"* ]]
    [[ "$output" == *"forbids item 'bad tag' has a bad format"* ]]
}

@test "optional fields may be absent" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"; local f
    f="$(ls "$(dir_of "$c")"/0004-*.md)"
    seed "$f" '/^\(areas\|permits\|forbids\|related\|title\|date\):/d'
    run check "$c"
    [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "seeded: a new windows-tagged ADR without ADR-0019 is caught, with it passes" {
    local c="$BATS_TEST_TMPDIR/repo" d f
    copy_adrs "$c"; d="$(dir_of "$c")"; f="$d/9999-seed.md"
    printf -- '---\nadr: 9999\nstatus: proposed\nplatforms: [windows]\namends: []\nsupersedes: []\nsuperseded_by: []\n---\n# ADR-9999: Seed\nStatus: proposed\n' >"$f"
    sed -i 's/^## Layers/| [9999](9999-seed.md) | seed | proposed | 2026-11-17 |\n\n## Layers/' "$d/index.md"
    run check "$c"
    [[ "$output" == *"9999-seed.md: windows tag without ADR-0019"* ]] || { echo "$output"; return 1; }
    seed "$f" 's/^amends: .*/amends: []\nrelated: [19]/'
    run check "$c"
    [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "seeded: a version 2 record needs its own status, an index row and a fitting state" {
    local c="$BATS_TEST_TMPDIR/repo" d f
    copy_adrs "$c"; d="$(dir_of "$c")"; f="$d/9999-example.md"
    cp "$BATS_TEST_DIRNAME/fixtures/adr/version-2.md" "$f"
    run check "$c"
    [ "$output" = "9999-example.md: no index row" ] || { echo "$output"; return 1; }
    sed -i 's/^## Layers/| [9999](9999-example.md) | **Example decision.** Keep one example | accepted | Policy | 2026-01-01 | linux |\n\n## Layers/' "$d/index.md"
    run check "$c"; [ -z "$output" ] || { echo "$output"; return 1; }
    run check_states "$c"; [ -z "$output" ] || { echo "$output"; return 1; }
    run check_rows "$c"; [ -z "$output" ] || { echo "$output"; return 1; }
    seed "$f" 's/^status: .*/status: decided/; s/^platforms: .*/platforms: [windows]/'
    run check "$c"
    [[ "$output" == *"status 'decided' not allowed"* && "$output" == *"windows tag without ADR-0019"* ]] || { echo "$output"; return 1; }
}

@test "every index row repeats the ADR's title, date and platforms" {
    run check_rows "$REPO_ROOT"
    [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "seeded: a wrong title, date and platform list in the index are caught" {
    local c="$BATS_TEST_TMPDIR/repo"; copy_adrs "$c"
    seed "$(dir_of "$c")/index.md" '/^| \[0074\]/{s/Command names/Other names/; s/2026-12-22/2026-12-23/; s/| cross |/| linux |/}'
    run check_rows "$c"
    [[ "$output" == *"0074: index title"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"0074: index date"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"0074: index platforms"* ]] || { echo "$output"; return 1; }
}
