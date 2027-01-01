#!/usr/bin/env bash
# =============================================================================
# test_multitrack_roster_parity.sh - the orchestrator and the worktree resolver read ONE roster (IR5-3, task T3).
#
# Purpose: round-5 review measured that the resolver's own tolerant awk and the orchestrator's strict parser
#   disagreed on 12 of 15 configs. Both now parse through scripts/multitrack/lib/roster.sh. This test runs the 15
#   reviewer configs (verbatim from the round-5 divergence probe) through the REAL scripts, black-box:
#     orchestrator: `multitrack_alias_orchestrator.sh aliases` (MT_ALLOW_NATIVE_CLAUDE_ALIASES=1, so the D20 filter,
#                   which only the orchestrator applies, does not hide the natives being compared)
#     resolver:     `multitrack_resolve_worktree.sh map` (its ALIAS column lists the native aliases)
#   Rules per config:
#     LOOSE  (the reviewer's rule): orch rc 0 and the same native list, or orch rejects and the resolver lists none.
#     STRICT (this item's rule):    LOOSE, and a rejection by the orchestrator is ALSO an error (non-zero exit) of the
#                                   resolver - a rejected roster is never read as an empty list.
# Usage: bash scripts/multitrack/test_multitrack_roster_parity.sh
#        RED_RES=<path to an older multitrack_resolve_worktree.sh> bash ...   RED polarity: that resolver is used
#        (with the current orchestrator and config lib); the run reports the divergences and exits 1.
# Outputs: one row per config, mutant results, "RESULT: pass=N fail=M". Exit 0 only when fail=0.
# Side-effects: a mktemp dir under $TMPDIR (removed at exit). Runs no model, no claude, no claude1..5: the alias names
#   are only labels in a synthetic config; `aliases` and `map` only print.
# Dependencies: bash, awk, findmnt (the resolver's validator; a missing mount just shows fallback).
# Cross-references: scripts/multitrack/lib/roster.sh, scripts/multitrack/test_multitrack_roster_module.sh,
#   docs/qa/claude_live/THREAT_BOUNDARY.md.
# =============================================================================
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK=$(mktemp -d "${TMPDIR:-/tmp}/parity.XXXXXX") || exit 2
trap 'rm -rf "${WORK:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS: $*"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }

# a private copy of the multitrack dir, so mutants and RED_RES never touch the tree
cp -r "$HERE" "$WORK/mt"
MT="$WORK/mt"
if [ -n "${RED_RES:-}" ]; then
    cp "$RED_RES" "$MT/multitrack_resolve_worktree.sh" || { echo "BLIND: RED_RES not readable"; exit 2; }
fi

printf 'schema_version: 1\nhost:\n  hostname: div-host\ntracks:\n  - id: track-1\n    role: main\n    branch: main\n    mount: /tmp/div/track1\n' > "$WORK/base.yaml"

orch_natives() {  # $1 dir $2 cfg -> "names... rc=N"
    local out rc
    out=$(env -u MT_ALIAS_ROSTER MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 MT_SCRIPTS_DIR="$1" MT_CONFIG="$2" \
          MT_ALIAS_DIR="$WORK/ad.$RANDOM" bash "$1/multitrack_alias_orchestrator.sh" aliases 2>"$WORK/oerr")
    rc=$?
    printf '%s' "$out" | awk 'NR>1 && $2=="native"{printf "%s ", $1}'
    echo "rc=$rc"
}
res_natives() {  # $1 dir $2 cfg -> "names... rc=N"
    local out rc
    out=$(env -u MT_ALIAS_ROSTER MT_CONFIG="$2" MT_REPO_ROOT="$WORK/repo" MT_ALIAS_DIR="$WORK/rd.$RANDOM" \
          XDG_RUNTIME_DIR="$WORK" bash "$1/multitrack_resolve_worktree.sh" map 2>"$WORK/rerr")
    rc=$?
    printf '%s' "$out" | awk 'NR>1{printf "%s ", $1}'
    echo "rc=$rc"
}
mkdir -p "$WORK/repo"

CASES=$(cat <<'CASES'
control name/kind native|aliases:\n  - name: claude3\n    kind: native\n  - name: zeta\n    kind: provider
scalar form|aliases:\n  - claude2:native\n  - zeta:provider
yaml mapping item|aliases:\n  - claude2: native\n  - zeta: provider
flow list|aliases: [claude2:native, zeta:provider]
P5 kind before name (provider first)|aliases:\n  - kind: provider\n    name: zeta\n  - kind: native\n    name: claude3
P6 flow mapping|aliases:\n  - {name: claude3, kind: native}\n  - zeta:provider
P7 hyphenated key after block|aliases:\n  - name: zeta\n    kind: provider\nexcluded-list:\n  - name: claude2\n    kind: native
P9 CRLF|aliases:\r\n  - name: claude3\r\n    kind: native\r
P14 quoted kind Native|aliases:\n  - name: "claude3"\n    kind: "Native"
upper-case kind|aliases:\n  - name: claude3\n    kind: NATIVE
header with space|aliases :\n  - name: claude3\n    kind: native
P4 missing kind then entry|aliases:\n  - name: claude3\n  - name: zeta\n    kind: provider
P11 conflicting duplicate|aliases:\n  - name: claude2\n    kind: native\n  - name: claude2\n    kind: provider
second aliases key|aliases:\n  - name: zeta\n    kind: provider\naliases:\n  - name: claude2\n    kind: native
name under non-aliases key|aliases:\n  - name: zeta\n    kind: provider\nnotes:\n  - name: claude4\n    kind: native
CASES
)

# run_set <dir> <label> -> prints rows, sets LOOSE_DIV STRICT_DIV N_CASES N_ACCEPTED
run_set() {
    local dir=$1 label=$2 nm body o r orc on rrc rn loose strict
    LOOSE_DIV=0; STRICT_DIV=0; N_CASES=0; N_ACCEPTED=0
    while IFS='|' read -r nm body; do
        [ -n "$nm" ] || continue
        N_CASES=$((N_CASES+1))
        { cat "$WORK/base.yaml"; printf "$body"'\n'; } > "$WORK/c.yaml"
        o=$(orch_natives "$dir" "$WORK/c.yaml"); r=$(res_natives "$dir" "$WORK/c.yaml")
        orc=${o##*rc=}; on=${o%rc=*}; rrc=${r##*rc=}; rn=${r%rc=*}
        [ "$orc" = 0 ] && N_ACCEPTED=$((N_ACCEPTED+1))
        loose=SAME; strict=SAME
        if [ "$orc" = 0 ]; then
            { [ "$rrc" = 0 ] && [ "$on" = "$rn" ]; } || { loose=DIVERGE; strict=DIVERGE; }
        else
            [ -z "$rn" ] || loose=DIVERGE
            { [ -z "$rn" ] && [ "$rrc" != 0 ]; } || strict=DIVERGE
        fi
        [ "$loose" = DIVERGE ] && LOOSE_DIV=$((LOOSE_DIV+1))
        [ "$strict" = DIVERGE ] && STRICT_DIV=$((STRICT_DIV+1))
        [ "$label" = main ] && printf '%-8s %-8s %-38s orch=%-24s resolver=[%s] rc=%s\n' \
            "$loose" "$strict" "$nm" "$( [ "$orc" = 0 ] && echo "[$on]" || echo "REJECTED(rc=$orc)")" "$rn" "$rrc"
    done <<<"$CASES"
}

echo "LOOSE    STRICT   config"
run_set "$MT" main
echo "cases=$N_CASES accepted_by_orchestrator=$N_ACCEPTED loose_diverge=$LOOSE_DIV strict_diverge=$STRICT_DIV"
# control needle: the instrument sees natives at all (the control case lists claude3 on both sides)
[ "$N_CASES" -eq 15 ] && ok "15 reviewer configs read" || bad "expected 15 configs, read $N_CASES"
[ "$N_ACCEPTED" -ge 1 ] && ok "control needle: the orchestrator accepted $N_ACCEPTED config(s)" || bad "orchestrator accepted no config (instrument blind)"
[ "$LOOSE_DIV" -eq 0 ] && ok "loose parity: 0 of $N_CASES diverge" || bad "loose parity: $LOOSE_DIV of $N_CASES diverge"
[ "$STRICT_DIV" -eq 0 ] && ok "strict parity: 0 of $N_CASES diverge" || bad "strict parity: $STRICT_DIV of $N_CASES diverge"

if [ -z "${RED_RES:-}" ]; then
    # mutants of the resolver, each must make parity fail
    mutate() {  # name old new rule(loose|strict)
        local name=$1 old=$2 new=$3 rule=$4 d="$WORK/m.$RANDOM" n
        cp -r "$MT" "$d"
        n=$(grep -cF -- "$old" "$d/multitrack_resolve_worktree.sh")
        if [ "$n" != 1 ]; then bad "mutant $name: did not apply exactly once ($n) - blind"; return; fi
        python3 -I -c 'import sys; p,o,n=sys.argv[1:4]; s=open(p).read(); open(p,"w").write(s.replace(o,n,1))' \
            "$d/multitrack_resolve_worktree.sh" "$old" "$new"
        run_set "$d" mut
        if [ "$rule" = loose ]; then
            [ "$LOOSE_DIV" -gt 0 ] && ok "mutant $name killed (loose_diverge=$LOOSE_DIV)" || bad "mutant $name SURVIVED"
        else
            [ "$STRICT_DIV" -gt 0 ] && ok "mutant $name killed (strict_diverge=$STRICT_DIV)" || bad "mutant $name SURVIVED"
        fi
    }
    TOL='awk '"'"'
        /^[a-zA-Z0-9_]+:/ { inblk = ($1=="aliases:") ? 1 : 0 }
        inblk==1 {
            if (match($0, /name:[ \t]*/)) { s=substr($0,RSTART+RLENGTH); gsub(/[",]/,"",s); split(s,a," "); n=a[1] }
            if (match($0, /kind:[ \t]*/)) { s=substr($0,RSTART+RLENGTH); gsub(/[",]/,"",s); split(s,a," "); k=a[1] }
            if (n!="" && $0 ~ /kind:/) { if (k=="native") print n; n=""; k="" }
        }
    '"'"' "$MRW_CFG" 2>/dev/null; return 0'
    mutate "MP1 restore the old tolerant awk" '[ "$MRW_ROSTER_LOADED" = 1 ] || _mrw_roster_load || return 3' "$TOL" loose
    mutate "MP2 swallow a rejected roster as an empty list" \
        '3) echo "resolve-worktree: alias roster rejected by the roster module: $MRW_CFG" >&2; return 1 ;;' \
        '3) MRW_NATIVES="" ;;' strict
    mutate "MP3 drop the kind==native filter" "'NF==2 && \$2==\"native\"{print \$1}'" "'NF==2{print \$1}'" loose
    mutate "MP4 an accepted roster read as empty" '        0) MRW_NATIVES=' '        0|9) MRW_NATIVES=""; : ' loose
fi
echo "RESULT: pass=$PASS fail=$FAIL${RED_RES:+ mode=RED}"
[ "$FAIL" -eq 0 ]
