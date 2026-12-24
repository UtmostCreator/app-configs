#!/usr/bin/env bats
# bats file_tags=component:install
# ops/lib/selection-facts.sh: the two evaluations of selection_facts run one
# after the other, or side by side when ops/install.sh sets SEL_FACTS_PARALLEL=1.
# _sel_eval is replaced: "state" is the current selection, "members" the groups.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$HOME" "$BATS_TEST_TMPDIR/work"
    source "$REPO_ROOT/ops/lib/selection.sh"
    source "$REPO_ROOT/ops/lib/selection-facts.sh"
    # After the source: the library sets its own empty defaults.
    SELECTION_WORK="$BATS_TEST_TMPDIR/work"
    SELECTION_HOST=linux-cli
    SELECTION_ARGS=()
    SELECTION_OVERRIDE=()
    LOG="$BATS_TEST_TMPDIR/log"
    lenient=""
    _sel_attr_state() { echo state; }
    _sel_attr_members() { echo members; }
    _sel_expr_state() { echo x; }
    _sel_expr_members() { echo x; }
}

# Each evaluation waits (at most 5 s) until the other one has started.
eval_needs_both() {
    _sel_eval() {
        local other=members
        [ "$3" = members ] && other=state
        : >"$SELECTION_WORK/$3.started"
        for _ in $(seq 100); do
            [ -e "$SELECTION_WORK/$other.started" ] && { echo "$3" >"$1"; return 0; }
            sleep 0.05
        done
        echo "$other never started" >"$2"
        return 1
    }
}

@test "SEL_FACTS_PARALLEL=1: both evaluations are running at the same time" {
    eval_needs_both
    SEL_FACTS_PARALLEL=1 _sel_eval_facts
    [ "$(cat "$SELECTION_WORK/c.tsv")" = state ]
    [ "$(cat "$SELECTION_WORK/m.tsv")" = members ]
}

@test "by default the group members are evaluated first, then the selection" {
    _sel_eval() { echo "start $3" >>"$LOG"; echo "end $3" >>"$LOG"; }
    _sel_eval_facts
    [ "$(paste -sd, "$LOG")" = "start members,end members,start state,end state" ]
}

@test "parallel, lenient: an invalid selection falls back to the committed default" {
    lenient=lenient
    SELECTION_ARGS=(--override-input selection path:/bad)
    _sel_eval() {
        if [ "$3" = state ] && [ "${#SELECTION_ARGS[@]}" -gt 0 ]; then echo "error: bad key" >"$2"; return 1; fi
        echo "$3 default" >"$1"
    }
    SEL_FACTS_PARALLEL=1 _sel_eval_facts 2>"$LOG"
    [ "$SEL_C_INVALID" = 1 ]
    [ "$(cat "$SELECTION_WORK/c.tsv")" = "state default" ]
    grep -q 'current selection is invalid' "$LOG"
    grep -q 'error: bad key' "$LOG"
    [ "${SELECTION_ARGS[2]}" = path:/bad ]
}

@test "parallel, strict: a failed evaluation of either kind fails and shows its error" {
    local bad
    for bad in state members; do
        _sel_eval() { [ "$3" != "$bad" ] || { echo "error: $3 broke" >"$2"; return 1; }; }
        SEL_FACTS_PARALLEL=1 run _sel_eval_facts
        [ "$status" -eq 1 ] || return 1
        [[ "$output" == *"error: $bad broke"* ]] || return 1
    done
}
