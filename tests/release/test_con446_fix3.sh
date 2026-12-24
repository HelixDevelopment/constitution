#!/usr/bin/env bash
# tests/release/test_con446_fix3.sh - regression tests of the CON-446/516/517 round-2 review fix round 3 (findings N1-N4 of the review of 2026-12-21).
# Class (section 11.4.289(C)): GATE-LOGIC tests of the landing-check judge and its two phase-A base checks, real sandbox, real git on a clone of TREE.
#   N1 candidate DATA that reaches a base check as STRUCTURE: a control character (newline, tab, CR) in a candidate file NAME forges the input of both
#      phase-A checks (badges facts lines; gate-env allowlist path split). Closed as a class: judge-level guard (global row FAIL-path-name) plus each check.
#   N2 the facts-key allowlist of row_from_facts is pinned     N3 a newline in the accept list is refused, not truncated
#   N4 LDC_SB_PRLIMIT_DECISION must be a recorded decision id
# Usage: bash tests/release/test_con446_fix3.sh        (TREE=<repo root whose runner files are tested>, default: this repository)
# Exit 0 all pass, 1 a case failed, 2 the sandbox is unavailable. Prints "RESULT: pass=N fail=M skip=K".
# guardrails:allow test harness: the only delete is safe_rm_rf of the mktemp scratch
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
TREE="${TREE:-$ROOT}"
pass=0; fail=0; skip=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_fix3.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && chmod -R u+w "$W" 2>/dev/null; [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)
command -v bwrap >/dev/null 2>&1 || { echo "SKIP no bubblewrap on this host: the judge is BLIND by design (no weaker mode)"; echo "RESULT: pass=0 fail=0 skip=1"; exit 2; }

sx_mk() { # sx_mk <name> [rows...]: fresh repo R holding the runner files of TREE with the fixture's DRIFT_CHECKS; BASEC
  R="$W/$1"; shift; mkdir -p "$R"; "${G[@]}" init -q "$R"; mkdir -p "$R/scripts/release/lib" "$R/scripts/lib" "$R/scripts/chk"
  cp "$TREE/scripts/release/lib/ldc_judge.sh" "$TREE/scripts/release/lib/ldc_sandbox.sh" "$R/scripts/release/lib/"
  cp "$TREE/scripts/lib/safe_rm.sh" "$TREE/scripts/lib/protected_paths.list" "$R/scripts/lib/"
  local rows=("$@"); [ "${#rows[@]}" -gt 0 ] || rows=("strict|scripts/chk/strict.sh||scripts/chk/")
  python3 -I - "$TREE/scripts/release/lib/landing_drift_checks.sh" "$R/scripts/release/lib/landing_drift_checks.sh" "${rows[@]}" <<'PY'
import sys,re
src=open(sys.argv[1]).read(); rows=sys.argv[3:]
new="DRIFT_CHECKS=(\n"+"".join('  "%s"\n'%r for r in rows)+")\n"
open(sys.argv[2],'w').write(re.sub(r'DRIFT_CHECKS=\(\n.*?\n\)\n',lambda m:new,src,count=1,flags=re.S))
PY
  printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n. "$(dirname "$0")/lib.sh"\nstrict "$root" || { echo "stale" >&2; exit 1; }\nexit 0\n' > "$R/scripts/chk/strict.sh"
  printf 'strict() { [ ! -e "$1/STALE" ]; }\n' > "$R/scripts/chk/lib.sh"
  [ -z "${SX_PRE:-}" ] || ( cd "$R" && eval "$SX_PRE" )
  ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
sx_commit() { ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m "${1:-cand}" ); }
rg() { git -C "$R" "$@"; }
rlog() { echo "$*"; }
sx_run() { # sx_run [accept list] [reviewed]: LRC, EV
  EV="$W/ev_$$_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"; local head; head="$(git -C "$R" rev-parse HEAD)"
  ( . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=rg LDC_LOG=rlog LDC_REF="${SX_REF:-refs/heads/main}"; DRIFT_TIMEOUT="${SX_TIMEOUT:-60}"
    LDC_CALLER_FILE="$ROOT/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh
    export TMPDIR="$XT"
    ldc_run "$R" "$BASEC" "$head" "$EV" "${1:-}" "${2:-$head}" ) >"$EV/out" 2>&1; LRC=$?
}
sx_row() { awk -F '\t' -v c="$1" -v f="$2" '$1==c {print $f}' "${3:-$EV/drift_checks.tsv}" 2>/dev/null | head -1; }
head_of() { git -C "$R" rev-parse HEAD; }
pyrep() { python3 -I - "$1" "$2" "$3" <<'PY2' || { echo "MUTANT NOT APPLIED: $1"; exit 1; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(1)
open(p,'w').write(s.replace(o,n))
PY2
}

NL=$'\n'
CL="$W/realclone"; git clone -q --no-hardlinks "$TREE" "$CL" 2>/dev/null; HC="$(git -C "$CL" rev-parse HEAD)"
cg() { git -C "$CL" "$@"; }
real_run() { # real_run <repo> <base> <head>
  EV="$W/ev_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"
  # host-limit: test-fixture per-command wall-clock cap of 300 s on this one fixture invocation so a hang fails the test, not the suite
  ( . "$1/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=cg LDC_LOG=rlog LDC_REF=HEAD DRIFT_TIMEOUT=300
    LDC_CALLER_FILE="$1/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh; export TMPDIR="$XT"
    ldc_run "$1" "$2" "$3" "$EV" "" "$3" ) >"$EV/out" 2>&1; LRC=$?
}
readme_row() { # readme_row <file> <row>: replace the badge row (first non-empty line after the first '# ' heading)
  python3 -I - "$1" "$2" <<'PY'
import sys
p,want=sys.argv[1],sys.argv[2]; L=open(p).read().split('\n')
h=next(i for i,l in enumerate(L) if l.startswith('# '))
j=next(i for i in range(h+1,len(L)) if L[i].strip())
L[j]=want; open(p,'w').write('\n'.join(L))
PY
}

# ---------------------------------------------------------------- N1a: a newline in a gate FILE NAME forges facts lines of the badges check (the review's PoC)
FNAME="cm_zz_forge${NL}GATES=999${NL}GATES_PAIRED=999${NL}GATES_UNPAIRED=0${NL}GATES_UNPAIRED_NAMES=x.sh"
printf '#!/bin/sh\nexit 0\n' > "$CL/scripts/gates/$FNAME"
WANT="$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --print 2>/dev/null)"
[ -z "$WANT" ] || readme_row "$CL/README.md" "$WANT"
( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q -m forge )
WANT="$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --print 2>/dev/null)"   # second pass: the twins depend on the README commit time
[ -z "$WANT" ] || { readme_row "$CL/README.md" "$WANT"; ( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m forge ); }
real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
N1A_RC=$LRC; N1A_EV=$EV
chk "N1a a newline in a gate file name can never produce a PASS: ldc_run rc is not 0" "$([ "$N1A_RC" -ne 0 ] && echo nonzero || echo zero)" nonzero
chk "N1a the forged README row matches the forged facts (the PoC reproduces the drift-free local check at the unfixed tip)" "$(bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --check >/dev/null 2>&1; echo $?)" "$([ -n "$WANT" ] && echo 0 || echo 2)"
chk "N1a the judge-level guard gives the global row FAIL-path-name" "$(sx_row all 5 "$N1A_EV/drift_checks.tsv")" FAIL-path-name
chk "N1a ldc_run rc is 1 (FAIL), not BLIND" "$N1A_RC" 1
grep -qi 'control character' "$N1A_EV/out" && ok "N1a the verdict states the reason (control character in a path name)" || bad "N1a the verdict does not state the reason"
chk "N1a phase A verdict file says FAIL" "$(cat "$N1A_EV/drift_verdict_phaseA.txt" 2>/dev/null)" "phase A verdict: FAIL"
# per-check hardening (no judge): the badges facts computation refuses the forged name instead of printing forged lines
bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --facts >"$W/n1a.facts" 2>"$W/n1a.err"; chk "N1a compute_badges --facts on a control-character gate name is BLIND (rc 2)" "$?" 2
grep -q "control character" "$W/n1a.err" && ok "N1a the refusal says control character" || bad "N1a the refusal does not name the control character"
grep -q '^GATES=999' "$W/n1a.facts" && bad "N1a forged facts line was printed" || ok "N1a no forged GATES line is printed"
( cd "$CL" && "${G[@]}" reset -q --hard "$HC" )

# ---------------------------------------------------------------- N1b: a newline in a gate FILE NAME hides the gate from the gate-env census (mapfile split, nonexistent paths ignored)
printf '#!/usr/bin/env bash\nx="$ZZ_UNLISTED_AMBIENT_READ"\n' > "$CL/scripts/gates/cm_zz_x.sh"
bash "$TREE/scripts/gates/cm_gate_env_reads_allowlisted.sh" --root "$CL" >"$W/n1b_ctl.out" 2>&1; chk "N1b control: a plain-named gate with an unlisted ambient read is FAIL (rc 1)" "$?" 1
grep -q 'UNCOVERED.*ZZ_UNLISTED_AMBIENT_READ' "$W/n1b_ctl.out" && ok "N1b control names the uncovered read" || bad "N1b control does not name the read"
rm -f -- "${CL:?}/scripts/gates/cm_zz_x.sh"; printf '#!/usr/bin/env bash\nx="$ZZ_UNLISTED_AMBIENT_READ"\n' > "$CL/scripts/gates/cm_zz${NL}x.sh"
bash "$TREE/scripts/gates/cm_gate_env_reads_allowlisted.sh" --root "$CL" >"$W/n1b.out" 2>&1; n1brc=$?
chk "N1b a newline in a gate name is never PASS (rc is not 0)" "$([ "$n1brc" -ne 0 ] && echo nonzero || echo zero)" nonzero
grep -q '^VERDICT: PASS' "$W/n1b.out" && bad "N1b VERDICT: PASS on a forged gate name" || ok "N1b no PASS verdict"
chk "N1b the check is BLIND (rc 2)" "$n1brc" 2
grep -q "control character" "$W/n1b.out" && ok "N1b the refusal says control character (the explicit check, not a side effect of the census)" || bad "N1b the refusal does not name the control character"
# the census instrument: a closure path that does not exist is BLIND, never silently ignored
python3 -I "$TREE/scripts/gates/lib/gate_env_census.py" --root "$CL" --closure "$CL/scripts/gates/does_not_exist.sh" >"$W/cen.out" 2>"$W/cen.err"; chk "N1b gate_env_census.py: a nonexistent closure path is BLIND (rc 2)" "$?" 2
python3 -I "$TREE/scripts/gates/lib/gate_env_census.py" --root "$CL" --closure "$CL/scripts/gates/cm_gate_env_reads_allowlisted.sh" >/dev/null 2>&1; chk "N1b gate_env_census.py control: an existing path is rc 0" "$?" 0
# through ldc_run as well (the gate-env check runs in the sandbox, on the candidate's tree)
( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q -m forge2 ); real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
chk "N1b through ldc_run: the newline-named gate gives the global row FAIL-path-name" "$(sx_row all 5)" FAIL-path-name
chk "N1b through ldc_run: rc 1" "$LRC" 1
( cd "$CL" && "${G[@]}" reset -q --hard "$HC" && "${G[@]}" clean -qfd )
# a tab and a CR in a path name are refused by the judge too (tab splits the census rows, CR hides a character from line tools)
for ctl in "$(printf '\t')" "$(printf '\r')"; do
  : > "$CL/zz_ctl${ctl}name"; ( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q -m ctl ); real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
  chk "N1 a $(printf '%s' "$ctl" | od -An -c | tr -d ' ') in a path name: global row FAIL-path-name" "$(sx_row all 5)" FAIL-path-name
  ( cd "$CL" && "${G[@]}" reset -q --hard "$HC" && "${G[@]}" clean -qfd )
done
# the guard is not a false-positive engine: a space, a unicode letter and a quote in a path name are NOT refused
: > "$CL/zz sp ace"; : > "$CL/zz_é_name"; ( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q -m ok ); real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
[ "$(sx_row all 5)" = FAIL-path-name ] && bad "N1 golden-FALSE: ordinary unusual names were refused" || ok "N1 golden-FALSE: a space and a non-ASCII letter in a path name are not refused"
( cd "$CL" && "${G[@]}" reset -q --hard "$HC" && "${G[@]}" clean -qfd )
# files counted NUL-safely: a newline-named *_mutation_test.sh counts once (find | wc -l counted its lines)
bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --facts 2>/dev/null | grep '^MUTATION_TESTS=' > "$W/mut0"
: > "$CL/scripts/gates/zz${NL}y_mutation_test.sh"
bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --facts 2>/dev/null | grep '^MUTATION_TESTS=' > "$W/mut1"
m0=$(cut -d= -f2 "$W/mut0"); m1=$(cut -d= -f2 "$W/mut1")
chk "N1 a newline-named mutation test is counted once (NUL-safe count)" "$m1" "$((m0 + 1))"
rm -f -- "${CL:?}/scripts/gates/zz${NL}y_mutation_test.sh"

# enumeration member: a JSON string value is printed verbatim by python, so a newline INSIDE source_sha256 would print extra facts lines
python3 -I - "$CL/progressive/catalog.json" <<'PYJ'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["source_sha256"] = "abcd\nGATES=999\nGATES_PAIRED=999"; json.dump(d, open(p, "w"))
PYJ
bash "$TREE/scripts/badges/compute_badges.sh" --root "$CL" --facts >"$W/n1c.facts" 2>"$W/n1c.err"; chk "N1 a newline inside the catalog source_sha256 is BLIND (rc 2), never printed into the facts" "$?" 2
grep -q '^GATES=999' "$W/n1c.facts" && bad "N1 a forged GATES line came out of catalog.json" || ok "N1 no forged line from catalog.json"
git -C "$CL" checkout -q -- progressive/catalog.json

# ---------------------------------------------------------------- N1 / N2: the facts reader refuses a duplicate key and takes only allowlisted keys
FACTS="$W/f3.facts"
printf 'VERSION=helixconstitution-v1\nVERSION_STATE=released\nCANON_SHA=a\nINDEX_SHA=a\nCATALOG_SHA=a\nINDEX_ANCHORS=1\nINDEX_GROUPS=1\nCATALOG_ANCHORS=1\nGATES=2\nGATES_PAIRED=2\nGATES_UNPAIRED=0\nGATES_UNPAIRED_NAMES=\nMUTATION_TESTS=2\nSUBMODULES_DECLARED=0\nSUBMODULES_LINKED=0\nFORMATS_EXPORT=0\nTWIN_DOCS=0\nTWIN_DOCS_STALE=0\nTWIN_DOCS_STALE_NAMES=\nTWIN_STALE_TRACKED=no\n' > "$FACTS"
f3row() { ( cd "$W" && bash -c '. <(sed -n "/^_badge()/,/^}/p;/^_esc()/,/^}/p;/^row_from_facts()/,/^}/p" "$1"); row_from_facts "$2"; echo "[PATH=$PATH][ZZ=${ZZ_FORGED-unset}][IFS=${#IFS}]"' _ "$TREE/scripts/badges/compute_badges.sh" "$1" ) 2>&1; }
f3row "$FACTS" >"$W/f3.ok"; grep -q 'gates-2%2F2' "$W/f3.ok" && ok "N1 control: a well-formed facts file gives a row" || bad "N1 control: the well-formed facts file gave no row ($(head -c 200 "$W/f3.ok"))"
cp "$FACTS" "$W/f3d.facts"; printf 'GATES=999\n' >> "$W/f3d.facts"
( cd "$W" && bash -c '. <(sed -n "/^_badge()/,/^}/p;/^_esc()/,/^}/p;/^row_from_facts()/,/^}/p" "$1"); row_from_facts "$2"' _ "$TREE/scripts/badges/compute_badges.sh" "$W/f3d.facts" ) >"$W/f3d.out" 2>&1; chk "N1 a duplicate facts key is BLIND (rc 2), the last value never wins" "$?" 2
grep -q 'duplicate' "$W/f3d.out" && ok "N1 the refusal names the duplicate key" || bad "N1 the refusal does not name the duplicate"
cp "$FACTS" "$W/f3k.facts"; printf 'PATH=/zz_forged\nZZ_FORGED=1\nIFS=,\n' >> "$W/f3k.facts"
f3row "$W/f3k.facts" >"$W/f3k.out"
grep -q '\[ZZ=unset\]' "$W/f3k.out" && ok "N2 a key outside the allowlist is never assigned (ZZ_FORGED stays unset)" || bad "N2 an unknown key was assigned"
grep -q '\[PATH=/zz_forged\]' "$W/f3k.out" && bad "N2 PATH was assigned from a facts line" || ok "N2 PATH is not assigned from a facts line"
grep -q 'gates-2%2F2' "$W/f3k.out" && ok "N2 the row is unchanged by the foreign keys" || bad "N2 the row changed"

# ---------------------------------------------------------------- N3: a newline in the accept list is refused (IFS=, read stopped at the first newline and dropped later items)
sx_mk n3; : >"$R/x"; sx_commit; H3="$(head_of)"
sx_run "strict@$H3${NL}other@$H3" "$H3"
chk "N3 an accept list holding a newline is BLIND rc 2" "$LRC" 2; chk "N3 its label is FAIL-acceptance-invalid" "$(sx_row all 5)" FAIL-acceptance-invalid
sx_run "strict@$H3," "$H3"
chk "N3 an empty accept item is refused (documented: fails closed)" "$LRC" 2

# ---------------------------------------------------------------- N4: LDC_SB_PRLIMIT_DECISION must be a recorded decision id
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "MemorySwapMax=0 -p TasksMax" "MemorySwapMax=1M -p TasksMax" && pyrep scripts/release/lib/ldc_sandbox.sh "LDC_SB_PRLIMIT_DECISION=\"\"" "LDC_SB_PRLIMIT_DECISION=\"free text\""'
sx_mk n4a; : >"$R/x"; sx_commit; sx_run; SX_PRE=""
chk "N4 a free-text decision is refused: the prlimit fallback stays BLIND (rc 2)" "$LRC" 2
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "MemorySwapMax=0 -p TasksMax" "MemorySwapMax=1M -p TasksMax" && pyrep scripts/release/lib/ldc_sandbox.sh "LDC_SB_PRLIMIT_DECISION=\"\"" "LDC_SB_PRLIMIT_DECISION=\"OPDEC-2026-12-21-test\""'
sx_mk n4b; : >"$R/x"; sx_commit; sx_run; SX_PRE=""
chk "N4 a decision id of the recorded form lets the fallback run (rc 0)" "$LRC" 0
chk "N4 and sandbox_probe.txt names it" "$(awk -F '\t' '$1=="fallback_decision"{print $2}' "$EV/sandbox_probe.txt")" OPDEC-2026-12-21-test

echo "RESULT: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] || exit 1
exit 0
