#!/bin/bash
# =============================================================================
# test_multitrack_roster_module.sh - corpus test of the ONE roster parser (scripts/multitrack/lib/roster.sh).
#
# Purpose: every roster spelling the reviews found (round-4 P1..P14, round-5 Q1..Q10 and E1..E5, the OR1..OR5 rejection
#   branches) gives exactly its expected "name:kind" list or is rejected naming its line.  Each grammar mutant must die by
#   the ONE corpus case that pins its branch (named in the mutant table), not by an unrelated case.
# Usage: bash scripts/multitrack/test_multitrack_roster_module.sh
#        RED_ORCH=<old orchestrator> bash ...   -> runs the corpus through the OLD orchestrator `aliases` output instead
#                                                  (RED baseline: the round-5 defects must show as FAIL lines)
# Inputs: RED_ORCH (optional).  Outputs: PASS/FAIL lines, "RESULT: pass=N fail=M".  Exit 0 only when fail=0.
# Side-effects: a mktemp dir under ${TMPDIR:-/tmp}, removed on exit.  Hermetic: no network, no model calls; alias names
#   are data only, nothing is executed by name.
# Cross-references: scripts/multitrack/lib/roster.sh, scripts/multitrack/lib/roster_parse.awk,
#   scripts/multitrack/test_multitrack_roster_parity.sh, docs/qa/claude_live/THREAT_BOUNDARY.md.
# =============================================================================
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
for _v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR; do unset "$_v"; done
DIR=$(cd "$(dirname "$0")" && pwd)
LIB="$DIR/lib"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/rmod.XXXXXX") || exit 2
trap 'chmod -R u+rwx "${WORK:?}" 2>/dev/null; rm -rf "${WORK:?}"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $1"; }
printf 'schema_version: 1\nhost:\n  hostname: rmod-host\ntracks:\n  - id: track-1\n    role: main\n    branch: main\n    mount: /tmp/rmod/track1\n' > "$WORK/base.yaml"

# --- the parser under test: module (default) or the old orchestrator (RED_ORCH) ---------------------------------------
# parse_cfg <cfg> [awkfile] -> stdout "n:k n:k ", stderr in $WORK/err; echoes rc on fd 3
parse_cfg() {
    if [ -n "${RED_ORCH:-}" ]; then
        env -u MT_ALIAS_ROSTER -u MT_ALLOW_NATIVE_CLAUDE_ALIASES MT_SCRIPTS_DIR="$(dirname "$RED_ORCH")" MT_CONFIG="$1" \
            MT_ALIAS_DIR="$WORK/ad.$RANDOM" bash "$RED_ORCH" aliases >"$WORK/raw" 2>"$WORK/err"; _rc=$?
        # the old orchestrator lists the DEFAULT roster when no block is found: that is reported as rc 4 (no key) only when
        # the default appears AND the config really has no aliases key spelled plainly
        awk 'NR>1{printf "%s:%s ", $1, $2}' "$WORK/raw" > "$WORK/out"
        [ "$_rc" = 0 ] || _rc=3
        echo "$_rc" > "$WORK/rc"; return
    fi
    ( MT_ROSTER_AWK="${2:-$LIB/roster_parse.awk}"; . "$LIB/roster.sh"; mt_roster_from_config "$1" ) >"$WORK/raw" 2>"$WORK/err"
    echo $? > "$WORK/rc"
    awk -F'\t' '{printf "%s:%s ", $1, $2}' "$WORK/raw" > "$WORK/out"
}
parse_env() {
    if [ -n "${RED_ORCH:-}" ]; then
        env -u MT_ALLOW_NATIVE_CLAUDE_ALIASES MT_ALIAS_ROSTER="$1" MT_SCRIPTS_DIR="$(dirname "$RED_ORCH")" MT_CONFIG="$WORK/base.yaml" \
            MT_ALIAS_DIR="$WORK/ad.$RANDOM" bash "$RED_ORCH" aliases >"$WORK/raw" 2>"$WORK/err"; _rc=$?
        awk 'NR>1{printf "%s:%s ", $1, $2}' "$WORK/raw" > "$WORK/out"; [ "$_rc" = 0 ] || _rc=3; echo "$_rc" > "$WORK/rc"; return
    fi
    ( MT_ROSTER_AWK="${2:-$LIB/roster_parse.awk}"; . "$LIB/roster.sh"; mt_roster_from_env "$1" ) >"$WORK/raw" 2>"$WORK/err"
    echo $? > "$WORK/rc"
    awk -F'\t' '{printf "%s:%s ", $1, $2}' "$WORK/raw" > "$WORK/out"
}

# --- corpus: name|kind(cfg|cfgbom|env)|body|want   want = ok:<n:k ...> | rej:<line>:<message fragment> | nokey -----------
CASES='scalar|cfg|aliases:\n  - claude2:native\n  - zeta:provider|ok:claude2:native zeta:provider
yaml mapping item|cfg|aliases:\n  - claude2: native\n  - zeta: provider|ok:claude2:native zeta:provider
quoted items|cfg|aliases:\n  - "claude2:native"\n  - '"'"'zeta:provider'"'"'|ok:claude2:native zeta:provider
upper-case kind|cfg|aliases:\n  - claude2:Native\n  - zeta:PROVIDER|ok:claude2:native zeta:provider
flow list|cfg|aliases: [claude2:native, zeta:provider]|ok:claude2:native zeta:provider
P2 flow list without a space|cfg|aliases:[claude2:native, zeta:provider]|ok:claude2:native zeta:provider
column-0 sequence|cfg|aliases:\n- claude2:native\n- zeta:provider|ok:claude2:native zeta:provider
P5 kind before name|cfg|aliases:\n  - kind: native\n    name: claude3\n  - kind: provider\n    name: zeta|ok:claude3:native zeta:provider
P6 flow mapping|cfg|aliases:\n  - {name: claude3, kind: native}\n  - zeta:provider|ok:claude3:native zeta:provider
P7 hyphenated key ends the block|cfg|aliases:\n  - zeta:provider\nexcluded-list:\n  - claude2:native|ok:zeta:provider
P9 CRLF line ends|cfg|aliases:\r\n  - claude2:native\r\n  - zeta:provider\r|ok:claude2:native zeta:provider
P10 inline name, kind|cfg|aliases:\n  - name: claude3, kind: native\n  - zeta:provider|ok:claude3:native zeta:provider
P14 quoted kind|cfg|aliases:\n  - name: "claude3"\n    kind: "Native"|ok:claude3:native
comments and blank lines|cfg|aliases:\n  # note\n\n  - claude2:native  # x\n  - zeta:provider|ok:claude2:native zeta:provider
Q8 OR1 header with a space before the colon|cfg|aliases :\n  - claude2:native\n  - zeta:provider|ok:claude2:native zeta:provider
name under a non-aliases key|cfg|aliases:\n  - name: zeta\n    kind: provider\nnotes:\n  - name: claude4\n    kind: native|ok:zeta:provider
no aliases key at all|cfg|other: 1|nokey
P1 mapping without a list|cfg|aliases:\n  claude2: native\n  zeta: provider|rej:10:not a sequence item
P3 flow list over two lines|cfg|aliases: [claude2:native,\n  zeta:provider]|rej:9:flow list must open
P4 block entry without kind|cfg|aliases:\n  - name: claude3\n  - name: zeta\n    kind: provider|rej:10:without kind
P8 empty flow list|cfg|aliases: []|rej:9:empty aliases list
P11 duplicate alias|cfg|aliases:\n  - claude2:native\n  - claude2:provider|rej:11:duplicate
P12 tab indentation|cfg|aliases:\n\t- claude2:native\n\t- zeta:provider|rej:10:tab
P13 aliases nested under another key|cfg|multitrack:\n  aliases:\n    - claude2:native|rej:10:top-level
unknown kind|cfg|aliases:\n  - claude2:weird\n  - zeta:provider|rej:10:kind must be
scalar without kind|cfg|aliases:\n  - zeta:provider\n  - claude2|rej:11:not name:kind
scalar value|cfg|aliases: foo|rej:9:must be followed
second aliases key|cfg|aliases:\n  - zeta:provider\naliases:\n  - claude2:native|rej:11:second
empty block|cfg|aliases:\nexcluded_aliases: []|rej:9:no entries
unterminated flow mapping|cfg|aliases:\n  - {name: claude3, kind: native|rej:10:flow mapping
unknown mapping key|cfg|aliases:\n  - name: claude3\n    kinds: native|rej:11:unknown key
mapping without name|cfg|aliases:\n  - kind: native|rej:10:without name
Q1 quoted key double|cfg|"aliases":\n  - claude2:native\n  - zeta:provider|rej:9:unsupported spelling
Q2 quoted key single|cfg|'"'"'aliases'"'"':\n  - claude2:native\n  - zeta:provider|rej:9:unsupported spelling
Q3 UTF-8 BOM before aliases|cfgbom|aliases:\n  - claude2:native\n  - zeta:provider|rej:1:byte-order mark
Q4 explicit-key form|cfg|? aliases\n:\n  - claude2:native|rej:9:unsupported spelling
Q5 OR2 invalid name characters|cfg|aliases:\n  - clau de2:native\n  - zeta:provider|rej:10:alias name not valid
Q6 OR3 kind continuation at the dash indent|cfg|aliases:\n  - name: claude3\n  kind: native|rej:11:not a sequence item
Q7 anchor on the header|cfg|aliases: &a\n  - claude2:native|rej:9:must be followed
OR4 name given twice|cfg|aliases:\n  - name: claude3\n    name: zeta\n    kind: provider|rej:11:name given twice
OR5 kind given twice|cfg|aliases:\n  - name: claude3\n    kind: provider\n    kind: native|rej:12:kind given twice
E1 bare name|env|claude2|rej:1:without :kind
E2 unknown kind|env|claude2:weird|rej:1:kind must be
E3 provider kind|env|claude2:provider|ok:claude2:provider
E4 conflicting duplicate|env|claude2:native,claude2:provider|rej:1:duplicate
E5 blank value|env| |rej:1:blank
env comma and space separators|env|deepseek:provider, zeta:Provider  claude3:native|ok:deepseek:provider zeta:provider claude3:native'

# run_case <line> [awkfile] -> 0 when the case gives exactly its expected outcome; sets WHY
run_case() {
    _nm=${1%%|*}; _r=${1#*|}; _kd=${_r%%|*}; _r=${_r#*|}; _body=${_r%|*}; _want=${_r##*|}
    case "$_kd" in
        env) parse_env "$_body" "${2:-}" ;;
        cfg)    { cat "$WORK/base.yaml"; printf "$_body"'\n'; } > "$WORK/c.yaml"; parse_cfg "$WORK/c.yaml" "${2:-}" ;;
        cfgbom) { printf '\357\273\277'; printf "$_body"'\n'; cat "$WORK/base.yaml"; } > "$WORK/c.yaml"; parse_cfg "$WORK/c.yaml" "${2:-}" ;;
    esac
    _rc=$(cat "$WORK/rc"); _got=$(cat "$WORK/out")
    WHY="rc=$_rc got='$_got' err=$(head -c 140 "$WORK/err" | tr '\n' ' ')"
    case "$_want" in
        ok:*)  [ "$_rc" = 0 ] && [ "$_got" = "${_want#ok:} " ] ;;
        nokey) [ "$_rc" = 4 ] && [ -z "$_got" ] ;;
        rej:*) _w=${_want#rej:}; _wl=${_w%%:*}; _wm=${_w#*:}
               [ "$_rc" = 3 ] && [ -z "$_got" ] && grep -q "rejected (line $_wl): .*$_wm" "$WORK/err" ;;
    esac
}

NCASES=0
while IFS= read -r c; do
    [ -n "$c" ] || continue; NCASES=$((NCASES+1))
    if run_case "$c"; then ok "corpus: ${c%%|*}"; else bad "corpus: ${c%%|*}: $WHY"; fi
done <<EOF
$CASES
EOF
[ -n "${RED_ORCH:-}" ] && { echo "RESULT: pass=$PASS fail=$FAIL mode=RED groups=$NCASES"; [ "$FAIL" -eq 0 ]; exit; }

# --- fail-closed environment: unreadable config (Q9), missing awk (Q10) ------------------------------------------------
{ cat "$WORK/base.yaml"; printf 'aliases:\n  - zeta:provider\n'; } > "$WORK/q9.yaml"; chmod 000 "$WORK/q9.yaml"
( . "$LIB/roster.sh"; mt_roster_from_config "$WORK/q9.yaml" ) >"$WORK/o9" 2>"$WORK/e9"; r9=$?
[ "$(id -u)" = 0 ] && ok "Q9 skipped meaningfully: running as root reads 000 files (SKIP-with-reason)" || {
  [ "$r9" = 1 ] && [ ! -s "$WORK/o9" ] && grep -q "not readable" "$WORK/e9" && ok "Q9 unreadable config: rc 1, nothing listed, named on stderr" || bad "Q9 gave rc=$r9"; }
chmod 600 "$WORK/q9.yaml"
mkdir -p "$WORK/noawk"; for t in sh printf cat; do p=$(command -v "$t") && ln -sf "$p" "$WORK/noawk/$t"; done
( PATH="$WORK/noawk"; . "$LIB/roster.sh"; mt_roster_from_config "$WORK/q9.yaml" ) >"$WORK/o10" 2>"$WORK/e10"; r10=$?
[ "$r10" = 1 ] && [ ! -s "$WORK/o10" ] && grep -q "awk not found" "$WORK/e10" && ok "Q10 awk missing: rc 1, nothing listed" || bad "Q10 gave rc=$r10 $(cat "$WORK/e10")"
( unset MT_ROSTER_LIB_DIR MT_ROSTER_AWK; . "$LIB/roster.sh"; [ "$MT_ROSTER_LIB_DIR" = "$LIB" ] ) && ok "sourcing from bash locates the parser next to roster.sh" || bad "MT_ROSTER_LIB_DIR not set from BASH_SOURCE"

# --- D20 filter -------------------------------------------------------------------------------------------------------
d20() { printf 'claude1\tnative\nclaude5\tprovider\nclaude6\tnative\ndeepseek\tprovider\n' | ( . "$LIB/roster.sh"; mt_roster_d20_filter ) 2>"$WORK/ed"; }
got=$(env -u MT_ALLOW_NATIVE_CLAUDE_ALIASES bash -c "$(declare -f d20); LIB='$LIB' WORK='$WORK' d20" | tr '\n\t' ' :')
[ "$got" = "claude6:native deepseek:provider " ] && grep -q "D20: alias claude1 dropped" "$WORK/ed" && grep -q "D20: alias claude5 dropped" "$WORK/ed" \
  && ok "D20 filter drops claude1..5 by name whatever the kind, names each drop, keeps claude6 and providers" || bad "D20 filter gave '$got'"
for v in true yes 01 " 1" "1 " 11 0; do
  got=$(MT_ALLOW_NATIVE_CLAUDE_ALIASES="$v" bash -c "$(declare -f d20); LIB='$LIB' WORK='$WORK' d20" | tr '\n\t' ' :')
  [ "$got" = "claude6:native deepseek:provider " ] && ok "D20 opt-in value $(printf %q "$v") does not enable natives" || bad "opt-in $(printf %q "$v") gave '$got'"
done
got=$(MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 bash -c "$(declare -f d20); LIB='$LIB' WORK='$WORK' d20" | tr '\n\t' ' :')
[ "$got" = "claude1:native claude5:provider claude6:native deepseek:provider " ] && ok "D20 opt-in exactly 1 keeps every alias" || bad "opt-in 1 gave '$got'"

got=$(printf 'zeta\tprovider' | env -u MT_ALLOW_NATIVE_CLAUDE_ALIASES bash -c ". '$LIB/roster.sh'; mt_roster_d20_filter" | tr '\n\t' ' :')
[ "$got" = "zeta:provider " ] && ok "D20 filter keeps a final record without a trailing newline" || bad "D20 filter dropped an unterminated last record: '$got'"

# --- D20 name check (round-2 review F5): blanks around a name are trimmed, a '/' in a name position is fail-closed -------
# One line per name: the expected rc of mt_roster_is_d20_name (0 = treated as claude1..5, dropped without the opt-in),
# then the name as a printf %b string (\040 space, \011 tab, \015 CR, \012 LF; %b reads up to three octal digits after
# \0, so a space followed by a digit is written \00403, never \0403, which is octal 403). Blanks INSIDE a name are not trimmed:
# 'claude 3' is not claude3 (the balancer rejects it by its name grammar, test_multitrack_balance_roster.sh B23).
D20NAMES='0 claude3
0 \040claude3
0 claude3\040
0 \011claude3
0 claude3\015
0 \040\011\040claude5\015\012
0 ./claude3
0 /x/.local/bin/claude3
0 claude3/
0 a/b
0 /
1 claude6
1 deepseek
1 claude3x
1 claude
1 xclaude3
1 claude\00403'
# d20names_check <roster.sh> <shell> -> rc 0 when every name gives its expected rc; WHY names the first mismatches
d20names_check() {
    WHY=$(printf '%s\n' "$D20NAMES" | "$2" -c '. "$1"
        while read -r want enc; do
            n=$(printf "%b_" "$enc"); n=${n%_}
            mt_roster_is_d20_name "$n"; rc=$?
            [ "$rc" = "$want" ] || printf "[%s] rc=%s want=%s; " "$enc" "$rc" "$want"
        done
        mt_roster_is_d20_name ""; [ $? = 1 ] || printf "[empty] not rc 1; "' _ "$1" 2>&1)
    [ -z "$WHY" ]
}
for sh_ in bash dash; do
    command -v "$sh_" >/dev/null 2>&1 || { ok "D20 name check under $sh_ skipped: $sh_ not installed (SKIP-with-reason)"; continue; }
    if d20names_check "$LIB/roster.sh" "$sh_"; then
        ok "D20 name check under $sh_: blanks trimmed, '/' fail-closed, other names untouched ($(printf '%s\n' "$D20NAMES" | wc -l) names + empty)"
    else bad "D20 name check under $sh_: $WHY"; fi
done
got=$(printf ' claude3\tnative\n./claude2\tnative\nclaude6\tnative\n' | env -u MT_ALLOW_NATIVE_CLAUDE_ALIASES bash -c ". '$LIB/roster.sh'; mt_roster_d20_filter" 2>"$WORK/ef5" | tr '\n\t' ' :')
[ "$got" = "claude6:native " ] && grep -q 'D20: alias  claude3 dropped' "$WORK/ef5" && grep -q 'D20: alias ./claude2 dropped' "$WORK/ef5" \
  && ok "D20 filter drops a padded claude3 and a ./claude2 path and names each" || bad "D20 filter on padded/path names gave '$got' ($(tr '\n' ' ' <"$WORK/ef5"))"
# paired mutants of lib/roster.sh: each must make the name check FAIL (the check can see a regression)
rmutate() {  # $1 id $2 old $3 new
    if ! python3 -I -c 'import sys,pathlib; s=pathlib.Path(sys.argv[1]).read_text(); o,n=sys.argv[2],sys.argv[3]
if s.count(o)!=1: sys.exit(3)
pathlib.Path(sys.argv[4]).write_text(s.replace(o,n))' "$LIB/roster.sh" "$2" "$3" "$WORK/rmut.sh"; then
        bad "roster.sh mutant $1: did not apply exactly once (blind)"; return
    fi
    if d20names_check "$WORK/rmut.sh" bash; then bad "roster.sh mutant $1 SURVIVED the D20 name check"
    else ok "roster.sh mutant $1 killed by the D20 name check ($WHY)"; fi
}
rmutate "MR1 leading blanks not trimmed" '[[:space:]]*) _mr_d=${_mr_d#?} ;;' '[[:space:]]*) break ;;'
rmutate "MR2 trailing blanks not trimmed" '*[[:space:]]) _mr_d=${_mr_d%?} ;;' '*[[:space:]]) break ;;'
rmutate "MR3 a path in a name position accepted" '*/*) return 0 ;;' '*/*) return 1 ;;'
rmutate "MR4 the name matched untrimmed" 'case "$_mr_d" in claude1|' 'case "${1:-}" in claude1|'

# --- mutants: each must die by ITS pinning case (the case named in the table), measured on a mutated copy ----------------
mutate() {  # $1 old $2 new $3 out -> rc 0 when applied exactly once
    python3 -I -c 'import sys,pathlib; s=pathlib.Path(sys.argv[1]).read_text(); o,n=sys.argv[2],sys.argv[3]
if s.count(o)!=1: sys.exit(3)
pathlib.Path(sys.argv[4]).write_text(s.replace(o,n))' "$LIB/roster_parse.awk" "$1" "$2" "$3"
}
case_named() { printf '%s\n' "$CASES" | while IFS= read -r c; do [ "${c%%|*}" = "$1" ] && printf '%s\n' "$c"; done; }
# id|pinning case|old|new  (OR1..OR5 are the round-5 reviewer mutants, old/new strings verbatim)
MUTANTS='OR1 header aliases : no longer recognised|Q8 OR1 header with a space before the colon|if (line ~ /^aliases[ \t]*:/) {|if (line ~ /^aliases:/) {
OR2 alias-name character check dropped|Q5 OR2 invalid name characters|if (n !~ /^[A-Za-z0-9._-]+$/) fail(|if (0) fail(
OR3 continuation key accepted at the dash indent|Q6 OR3 kind continuation at the dash indent|if (inmap \&\& ind>itemind \&\& body|if (inmap \&\& ind>=itemind \&\& body
OR4 name given twice accepted|OR4 name given twice|if (mn!="") fail(ln, "name given twice")|if (0) fail(ln, "name given twice")
OR5 kind given twice accepted|OR5 kind given twice|if (mk!="") fail(ln, "kind given twice")|if (0) fail(ln, "kind given twice")
OM2 any kind accepted|unknown kind|(k!="native" \&\& k!="provider")|(0)
OM4 block ends only at [A-Za-z0-9_]+ keys|P7 hyphenated key ends the block|if (state==1) { flush(); state=2 }|if (state==1 \&\& line ~ /^[A-Za-z0-9_]+[ \t]*:/) { flush(); state=2 }
OM5 duplicates accepted|P11 duplicate alias|if (n in seen) fail(|if (0) fail(
OM6 mapping entry without kind accepted|P4 block entry without kind|if (mk=="") fail(ln, "mapping entry without kind")|if (0) fail(ln, "mapping entry without kind")
OM7 empty block accepted|empty block|if (seenhdr \&\& cnt==0)|if (0)
OM9 tabs accepted|P12 tab indentation|if (line ~ /^[ ]*\t/) fail(|if (0) fail(
OM10 nested aliases key ignored|P13 aliases nested under another key|if (line ~ /^[ \t]+aliases[ \t]*:/) fail(|if (0) fail(
QK quoted or explicit-key aliases ignored|Q1 quoted key double|if (line ~ /^("aliases"|\047aliases\047)[ \t]*:/|if (0 \&\& line ~ /^("aliases"|\047aliases\047)[ \t]*:/
BOM byte-order mark skipped silently|Q3 UTF-8 BOM before aliases|if (line ~ /^aliases[ \t]*:/) fail(NR, "an aliases key after|if (0) fail(NR, "an aliases key after
NK no-key result reported as an empty roster|no aliases key at all|if (!seenhdr) exit 4|if (0) exit 4
EB env bare name accepted|E1 bare name|if (index(toks[j],":")<2) fail(1, "entry without :kind: " toks[j]);|
EZ env blank accepted|E5 blank value|if (trim(x)=="") fail(1, "the value is blank")|if (0) fail(1, "the value is blank")'
while IFS= read -r mu; do
    [ -n "$mu" ] || continue
    mid=${mu%%|*}; r=${mu#*|}; pin=${r%%|*}; r=${r#*|}; mo=${r%%|*}; mw=${r#*|}
    mo=$(printf '%s' "$mo" | sed 's/\\&/\&/g'); mw=$(printf '%s' "$mw" | sed 's/\\&/\&/g')
    if ! mutate "$mo" "$mw" "$WORK/mut.awk"; then bad "mutant $mid: did not apply exactly once (blind)"; continue; fi
    pc=$(case_named "$pin")
    [ -n "$pc" ] || { bad "mutant $mid: pinning case '$pin' not in the corpus"; continue; }
    if run_case "$pc" "$WORK/mut.awk"; then bad "mutant $mid SURVIVED its pinning case '$pin'"; else ok "mutant $mid killed by '$pin' ($WHY)"; fi
done <<EOF
$MUTANTS
EOF
# identity control: an unchanged copy must pass every case (the mutation runner itself can see a survivor)
cp "$LIB/roster_parse.awk" "$WORK/id.awk"; idbad=0
while IFS= read -r c; do [ -n "$c" ] || continue; run_case "$c" "$WORK/id.awk" || idbad=$((idbad+1)); done <<EOF
$CASES
EOF
[ "$idbad" = 0 ] && ok "identity control: an unmutated copy passes all $NCASES cases" || bad "identity control failed $idbad cases"
echo "RESULT: pass=$PASS fail=$FAIL groups=$NCASES"
[ "$FAIL" -eq 0 ]
