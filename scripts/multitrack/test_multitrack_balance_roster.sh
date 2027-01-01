#!/usr/bin/env bash
# =============================================================================
# test_multitrack_balance_roster.sh - the RB-06 balancer reads its roster through the shared module (task T4).
#
# Purpose: pins three round-5 re-analysis findings in scripts/multitrack/multitrack_balance.sh:
#   NEW-1  the config-roster fallback called mt_config_aliases, which exists nowhere, so it always failed silently;
#          it now reads lib/roster.sh (mt_roster_from_config), and a rejected roster is named on stderr.
#   NEW-2  a BARE route (no kind tag, no comma) in MT_BALANCE_OPERABLE or operable.cache was taken as `native`; it is
#          now rejected (named on stderr), like an unknown kind tag.
#   D20    every operable-set source (env, cache, config) passes the D20 filter: claude1..claude5 are dropped unless
#          MT_ALLOW_NATIVE_CLAUDE_ALIASES is exactly "1" (conservative reading of OD-3, see lib/roster.sh).
#   Each case calls the real sourced library (`. multitrack_balance.sh; mt_balance_operable_set`) on a private copy.
#   Mutants of the library must each die by a named case.
# Usage: bash scripts/multitrack/test_multitrack_balance_roster.sh
#        RED_BAL=<path to an older multitrack_balance.sh> bash ...   RED polarity (that library, no mutants).
# Outputs: PASS/FAIL lines and "RESULT: pass=N fail=M". Exit 0 only when fail=0.
# Side-effects: a mktemp dir under $TMPDIR (removed at exit). No network (the probe function is never called), no
#   claude, no claude1..5: alias names are labels in synthetic configs and env values.
# Dependencies: bash, sh, awk, sed, python3 (mutant application only).
# Cross-references: scripts/multitrack/multitrack_balance.sh, scripts/multitrack/lib/roster.sh,
#   scripts/multitrack/test_multitrack_roster_parity.sh, docs/qa/claude_live/THREAT_BOUNDARY.md.
# =============================================================================
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK=$(mktemp -d "${TMPDIR:-/tmp}/balroster.XXXXXX") || exit 2
trap 'rm -rf "${WORK:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS: $*"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }

cp -r "$HERE" "$WORK/mt"
if [ -n "${RED_BAL:-}" ]; then
    cp "$RED_BAL" "$WORK/mt/multitrack_balance.sh" || { echo "BLIND: RED_BAL not readable"; exit 2; }
fi
BASE='schema_version: 1\nhost:\n  hostname: bal-host\ntracks:\n  - id: track-1\n    role: main\n    branch: main\n    mount: /tmp/bal/track1\n'
mkcfg() { printf "$BASE$1"'\n' > "$WORK/$2.yaml"; }
mkcfg 'aliases:\n  - name: gamma\n    kind: native\n  - name: zeta\n    kind: provider' plain
mkcfg 'aliases:\n  - name: claude3\n    kind: native\n  - name: zeta\n    kind: provider' d20
mkcfg 'aliases:\n  - name: gamma\n    kind: native\n  - name: gamma\n    kind: provider' dup

# opset <dir> <VAR=value...> -> stdout "kind:route,kind:route"; stderr captured in $WORK/err
opset() {
    local dir=$1; shift
    env -u MT_BALANCE_OPERABLE -u MT_ALLOW_NATIVE_CLAUDE_ALIASES -u MT_CONFIG \
        MT_BALANCE_STATE_DIR="$WORK/state" MT_BALANCE_SELF="$dir/multitrack_balance.sh" MT_REPO_ROOT="$WORK" "$@" \
        sh -c '. "$MT_BALANCE_SELF"; mt_balance_operable_set' 2>"$WORK/err" \
        | awk -F'\t' '{printf "%s%s:%s", (n++?",":""), $1, $2}'
}
run_case() {  # dir id want errre VAR=value...
    local dir=$1 id=$2 want=$3 errre=$4; shift 4
    local got; got=$(opset "$dir" "$@")
    if [ "$got" != "$want" ]; then echo "[$id] want '$want' got '$got' (stderr: $(tr '\n' ' ' <"$WORK/err" | cut -c1-160))"; return 1; fi
    if [ "$errre" != - ] && ! grep -Eq -- "$errre" "$WORK/err"; then echo "[$id] stderr lacks /$errre/"; return 1; fi
    return 0
}
mkdir -p "$WORK/state"

# id ; want ; stderr regex (- = none required) ; VAR=value list (space separated)
TABLE=$(cat <<EOF
B1;native:gamma,provider:zeta;-;MT_CONFIG=$WORK/plain.yaml
B2;provider:zeta;D20: alias claude3 dropped;MT_CONFIG=$WORK/d20.yaml
B3;native:claude3,provider:zeta;-;MT_CONFIG=$WORK/d20.yaml MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B4;;rejected by the roster module;MT_CONFIG=$WORK/dup.yaml
B5;;untagged route;MT_BALANCE_OPERABLE=claude9
B6;native:claude9;-;MT_BALANCE_OPERABLE=native:claude9
B7;provider:zeta,big;-;MT_BALANCE_OPERABLE=zeta,big
B8;;D20: alias claude2 dropped;MT_BALANCE_OPERABLE=native:claude2
B9;native:claude2;-;MT_BALANCE_OPERABLE=native:claude2 MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B10;;unknown kind;MT_BALANCE_OPERABLE=bogus:x
B11;native:gamma;untagged route;MT_BALANCE_OPERABLE=native:gamma|claude9
B12;;D20: alias claude4 dropped;MT_BALANCE_OPERABLE=claude4,x
B13;;D20: alias claude2 dropped;MT_BALANCE_OPERABLE=native:claude2 MT_ALLOW_NATIVE_CLAUDE_ALIASES=01X
B14;;D20: alias claude3 dropped;MT_BALANCE_OPERABLE=native:\040claude3
B15;;D20: alias claude3 dropped;MT_BALANCE_OPERABLE=native\011\040claude3
B16;;path in alias name;MT_BALANCE_OPERABLE=native:./claude3
B17;;path in alias name;MT_BALANCE_OPERABLE=native:./claude3 MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B18;native:claude3;-;MT_BALANCE_OPERABLE=native:\040claude3 MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B19;native:claude3;-;MT_BALANCE_OPERABLE=native\011\040claude3\015 MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B20;;path in alias name;MT_BALANCE_OPERABLE=provider:./claude3,m MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B21;provider:zeta,org/model;-;MT_BALANCE_OPERABLE=zeta,org/model
B22;;path in alias name;MT_BALANCE_OPERABLE=native:/x/.local/bin/claude3
B23;;alias name not valid;MT_BALANCE_OPERABLE=native:claude\00403 MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B24;;alias name not valid;MT_BALANCE_OPERABLE=native:claude3\044x MT_ALLOW_NATIVE_CLAUDE_ALIASES=1
B25;;alias name not valid;MT_BALANCE_OPERABLE=provider:ze\040ta,m
EOF
)
# B12: "claude4,x" is provider-shaped (comma); the D20 drop applies to every tier, so it is dropped too.
# B13: the opt-in is exactly "1"; "01X" is not the opt-in.
# B14..B22 (round-2 review F5): each VAR=value word is decoded with printf %b, so \040 is a space, \011 a tab and \015
#   a carriage return. Blanks after the tag are trimmed before the D20 check (B14, B15) and before the route is emitted
#   (B18, B19). A '/' in the name part of a route (the whole native route, the provider part before the first comma) is
#   a path, not an alias name, and is rejected even with the opt-in (B16, B17, B20, B22). A '/' in the model part of a
#   provider route stays legal (B21, the false-positive guard of §11.4.201(1)). B23..B25: the name part must match the
#   same name grammar the roster parser enforces on config and env rosters ([A-Za-z0-9._-]+, lib/roster_parse.awk), so
#   a blank or a shell character inside a name is rejected too (\044 is '$'; %b reads up to three octal digits after
#   \0, so a space before a digit is written \00403).
run_table() {  # dir label -> T_FAILED (space list of failed ids)
    local dir=$1 label=$2 id want errre envs msg w
    local -a ev
    T_FAILED=""
    while IFS=';' read -r id want errre envs; do
        [ -n "$id" ] || continue
        ev=()
        # shellcheck disable=SC2086
        for w in $envs; do ev+=("$(printf '%b' "$w")"); done
        if msg=$(run_case "$dir" "$id" "$want" "$errre" "${ev[@]}"); then
            [ "$label" = main ] && ok "[$id] ${envs//$WORK\//} -> '${want}'"
        else
            T_FAILED="$T_FAILED $id"; [ "$label" = main ] && bad "$msg"
        fi
    done <<<"$TABLE"
}
run_table "$WORK/mt" main

if [ -z "${RED_BAL:-}" ]; then
    # cache path: a bare word in operable.cache is rejected too (NEW-2 second source)
    printf '#ts=%s\nclaude9\nprovider\tzeta,big\n' "$(date +%s)" > "$WORK/state/operable.cache"
    got=$(opset "$WORK/mt")
    if [ "$got" = "provider:zeta,big" ] && grep -q 'untagged route' "$WORK/err"; then
        ok "[C1] operable.cache bare 'claude9' rejected, tagged provider kept"
    else
        bad "[C1] cache: got '$got'"
    fi
    rm -f "$WORK/state/operable.cache"

    mutate() {  # name old new killer-id [file relative to the multitrack dir; default multitrack_balance.sh]
        local mname=${1:?} old=${2:?} new=${3:?} want_id=${4:?} rel=${5:-multitrack_balance.sh} d n
        d="$WORK/m.$RANDOM"
        cp -r "$WORK/mt" "$d"
        n=$(grep -cF -- "$old" "$d/$rel")
        if [ "$n" != 1 ]; then bad "mutant ${mname} did not apply exactly once ($n): blind"; return; fi
        python3 -I -c 'import sys; p,o,n=sys.argv[1:4]; s=open(p).read(); open(p,"w").write(s.replace(o,n,1))' \
            "$d/$rel" "$old" "$new"
        run_table "$d" mut
        if [[ " ${T_FAILED:-} " == *" ${want_id} "* ]]; then
            ok "mutant ${mname} killed by ${want_id} (failed ids:${T_FAILED:-})"
        else
            bad "mutant ${mname} not killed by ${want_id} (failed ids:${T_FAILED:- none})"
        fi
    }
    mutate "MB1 bare word back to native (NEW-2)" \
        '            *)                 _mt_bal_reject "untagged route" "$_e"; continue ;;' \
        '            *)                 _k=native; _r=$_e ;;' B5
    mutate "MB2 D20 filter removed from the env source" \
        '_mt_bal_norm_operable "$MT_BALANCE_OPERABLE" | _mt_bal_d20; return 0' \
        '_mt_bal_norm_operable "$MT_BALANCE_OPERABLE"; return 0' B8
    mutate "MB3 config fallback back to the dead mt_config_aliases call (NEW-1)" \
        '_recs=$(mt_roster_from_config "$_cfg")' '_recs=$(mt_config_aliases "$_cfg" 2>/dev/null)' B1
    mutate "MB4 rejected config read as empty without a stderr line" \
        'echo "balance: alias roster rejected by the roster module: $_cfg" >&2; return 1' 'return 1' B4
    mutate "MB5 unknown kind tag taken as native" \
        '            *:*)               _mt_bal_reject "unknown kind" "$_e"; continue ;;' \
        '            *:*)               _k=native; _r=${_e#*:} ;;' B10
    mutate "MB6 D20 check on the native tier only" \
        'if mt_roster_is_d20_name "${_r%%,*}"; then' 'if [ "$_k" = native ] && mt_roster_is_d20_name "${_r%%,*}"; then' B12
    mutate "MB7 opt-in accepted as any non-empty value" \
        '[ "${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-}" != "1" ]' '[ -z "${MT_ALLOW_NATIVE_CLAUDE_ALIASES:-}" ]' B13 lib/roster.sh
    # round-2 review F5: one mutant per new rule, each pinned by the row that sees it
    mutate "MB8 route after the tag not trimmed (F5)" \
        "_r=\$(printf '%s' \"\$_r\" | sed 's/^[[:space:]]*//; s/[[:space:]]*\$//')" ':' B18
    mutate "MB9 a path in the name part accepted (F5)" \
        '            */*) _mt_bal_reject "path in alias name" "$_e"; continue ;;' '            */*) ;;' B17
    mutate "MB10 name grammar not checked (F5)" \
        '_mt_bal_reject "alias name not valid" "$_e"; continue ;;' ';;' B23
    mutate "MB11 the whole provider route checked as a name, model ids with '/' refused (F5)" \
        '_n=${_r%%,*}' '_n=$_r' B21
    # Equivalent here (measured, not assumed): removing the blank trim inside mt_roster_is_d20_name survives this suite,
    # because the balancer trims the route itself before the D20 check (MB8 pins that). The library trim protects the
    # other callers and is pinned by its own mutants MR1..MR4 in test_multitrack_roster_module.sh.
fi
echo "RESULT: pass=$PASS fail=$FAIL${RED_BAL:+ mode=RED}"
[ "$FAIL" -eq 0 ]
