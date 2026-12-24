#!/usr/bin/env bash
# tests/release/test_con446_fix2.sh - regression tests of the CON-446/516/517 round-1 review fixes (findings F1-F10 of the review of 2026-12-21).
# Class (section 11.4.289(C)): GATE-LOGIC tests of the landing-check judge with the REAL sandbox (bubblewrap, systemd-run --user scope) and real git on
# fixture repositories (F1 also on a clone of this repository's HEAD). They prove the judge decides correctly; they are not live evidence against any forge.
#   F1 candidate DATA must never become code inside a base check (the eval PoC of the review)        F2 the prlimit fallback is BLIND without a recorded decision
#   F3 the sandbox working directory is /                                                              F4 the accepted closure of the merge result equals the reviewed head's
#   F6 an outside ref move reaches the final rc                                                        F7 drift_verdict_phaseA.txt carries the real phase-A verdict
#   F8 two-tree cleanup test (pr_landing_check loads the BASE's safe_rm.sh), env-channel test           F9 acceptance errors carry FAIL-acceptance-invalid   F10 no globbing of the accept list
# Usage: bash tests/release/test_con446_fix2.sh        (TREE=<repo root whose runner files are tested>, default: this repository)
# Exit 0 all pass, 1 a case failed, 2 the sandbox is unavailable on this host. Prints "RESULT: pass=N fail=M skip=K".
# guardrails:allow test harness: SX_PRE / SX_RUN_PRE hold fixed mutant strings written in this file; the only delete is safe_rm_rf of the mktemp scratch
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
TREE="${TREE:-$ROOT}"
pass=0; fail=0; skip=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_fix2.XXXXXX")"; : "${W:?}"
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

# ---------------------------------------------------------------- F1: candidate DATA must not become CODE inside the base badges check
CL="$W/realclone"; git clone -q --no-hardlinks "$TREE" "$CL" 2>/dev/null; HC="$(git -C "$CL" rev-parse HEAD)"
cg() { git -C "$CL" "$@"; }
real_run() { # real_run <repo> <base> <head>
  EV="$W/ev_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"
  # host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
  ( . "$1/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=cg LDC_LOG=rlog LDC_REF=HEAD DRIFT_TIMEOUT=300
    LDC_CALLER_FILE="$1/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh; export TMPDIR="$XT"
    ldc_run "$1" "$2" "$3" "$EV" "" "$3" ) >"$EV/out" 2>&1; LRC=$?
}
# the review's PoC: a real README drift plus a first CHANGELOG heading whose text is the injection (VERSION is that heading's first word)
( cd "$CL" && sed -i '3s/version-v74/version-FAKE/' README.md && "${G[@]}" commit -q -am drift ); real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
chk "F1 control: a drifted README without the injection: rc 1" "$LRC" 1; chk "F1 control: badges row FAIL" "$(sx_row badges 5)" FAIL
( cd "$CL" && "${G[@]}" reset -q --hard "$HC" && sed -i '3s/version-v74/version-FAKE/' README.md && python3 -I - CHANGELOG.md <<'PY'
import sys
p=sys.argv[1]; L=open(p).read().split('\n')
i=next(k for k,l in enumerate(L) if l.startswith('## '))
L.insert(i,"## X';sed${IFS}-n${IFS}3p${IFS}$root/README.md;exit;'\n")
open(p,'w').write('\n'.join(L))
PY
  "${G[@]}" commit -q -am inject ); real_run "$CL" "$HC" "$(cg rev-parse HEAD)"
chk "F1 injected CHANGELOG heading cannot hide the README drift: rc 1" "$LRC" 1; chk "F1 badges row FAIL (never PASS)" "$(sx_row badges 5)" FAIL
( cd "$CL" && "${G[@]}" reset -q --hard "$HC" )
# the facts reader itself: a value that is shell text is data (no sandbox): a marker file must not appear
MK="$W/f1_marker"
printf "VERSION=X';touch %s;'\nVERSION_STATE=released\nCANON_SHA=a\nINDEX_SHA=a\nCATALOG_SHA=a\nINDEX_ANCHORS=1\nINDEX_GROUPS=1\nCATALOG_ANCHORS=1\nGATES=1\nGATES_PAIRED=1\nGATES_UNPAIRED=0\nGATES_UNPAIRED_NAMES=\nMUTATION_TESTS=1\nSUBMODULES_DECLARED=0\nSUBMODULES_LINKED=0\nFORMATS_EXPORT=0\nTWIN_DOCS=0\nTWIN_DOCS_STALE=0\nTWIN_DOCS_STALE_NAMES=\nTWIN_STALE_TRACKED=no\n" "$MK" > "$W/f1.facts"
f1row() { ( cd "$W" && bash -c '. <(sed -n "/^_badge()/,/^}/p;/^row_from_facts()/,/^}/p" "$1"); row_from_facts "$2"' _ "$TREE/scripts/badges/compute_badges.sh" "$1" ) 2>&1; }
f1row "$W/f1.facts" >/dev/null
[ ! -e "$MK" ] && ok "F1 a facts value of shell text is never executed (no marker file)" || bad "F1 facts value executed: marker exists"
# a numeric key holding non-numeric text is refused (BLIND, rc 2), never evaluated in arithmetic
sed -i 's/^TWIN_DOCS=0$/TWIN_DOCS=a[$(touch '"${MK//\//\\/}"')]/;s/^FORMATS_EXPORT=0/FORMATS_EXPORT=1/' "$W/f1.facts"
( cd "$W" && bash -c '. <(sed -n "/^_badge()/,/^}/p;/^row_from_facts()/,/^}/p" "$1"); row_from_facts "$2"' _ "$TREE/scripts/badges/compute_badges.sh" "$W/f1.facts" ) >/dev/null 2>&1; frc=$?
[ ! -e "$MK" ] && ok "F1 a non-numeric value in a numeric key is never evaluated in arithmetic" || bad "F1 arithmetic injection executed"
chk "F1 a non-numeric numeric key is BLIND (rc 2)" "$frc" 2
# audit tripwire (control-needled): no eval and no source of a candidate path in the two base checks of phase A
needle="$W/needle.sh"; printf 'eval "$x"\n. "$root/lib.sh"\n' > "$needle"
n_ctl=$(grep -cE '^[[:space:]]*(eval[[:space:]]|\.[[:space:]]+"\$root|source[[:space:]]+"\$root)' "$needle")
n_real=$(grep -cE '^[[:space:]]*(eval[[:space:]]|\.[[:space:]]+"\$root|source[[:space:]]+"\$root)' "$TREE/scripts/badges/compute_badges.sh" "$TREE/scripts/gates/cm_gate_env_reads_allowlisted.sh" | awk -F: '{s+=$2} END{print s+0}')
chk "F1 audit control needle is seen by the instrument" "$n_ctl" 2
chk "F1 audit: no eval and no source of a candidate path in the two phase-A base checks" "$n_real" 0

# ---------------------------------------------------------------- F2: the prlimit fallback is BLIND without a recorded decision
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "MemorySwapMax=0 -p TasksMax" "MemorySwapMax=1M -p TasksMax"'
sx_mk f2; : >"$R/x"; sx_commit; sx_run; SX_PRE=""
chk "F2 the scope probe fails and the prlimit fallback is not permitted: BLIND rc 2 (never a pass)" "$LRC" 2
grep -q 'prlimit' "$EV/out" && grep -qi 'not permitted\|no recorded operator decision' "$EV/out" && ok "F2 the verdict names the fallback mode and why it was refused" || { bad "F2 the verdict does not state the fallback mode"; sed 's/^/    /' "$EV/out" | head -6; }
chk "F2 global row FAIL-sandbox-unavailable" "$(sx_row all 5)" FAIL-sandbox-unavailable
# mutant: a recorded decision lets the fallback run (shows the refusal is load-bearing) and the evidence states the mode
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "MemorySwapMax=0 -p TasksMax" "MemorySwapMax=1M -p TasksMax" && pyrep scripts/release/lib/ldc_sandbox.sh "LDC_SB_PRLIMIT_DECISION=\"\"" "LDC_SB_PRLIMIT_DECISION=\"OPDEC-2026-12-21-fix2\""'
sx_mk f2m; : >"$R/x"; sx_commit; sx_run; SX_PRE=""
chk "F2 mutant (a recorded decision is present): the fallback runs, rc 0" "$LRC" 0
chk "F2 mutant: sandbox_probe.txt states scope_mode prlimit" "$(awk -F '\t' '$1=="scope_mode"{print $2}' "$EV/sandbox_probe.txt")" prlimit
chk "F2 mutant: sandbox_probe.txt names the decision" "$(awk -F '\t' '$1=="fallback_decision"{print $2}' "$EV/sandbox_probe.txt")" OPDEC-2026-12-21-fix2

# ---------------------------------------------------------------- F3: the sandbox working directory is /
sx_mk f3; printf '#!/usr/bin/env bash\n[ "$(pwd)" = / ] || { echo "cwd is $(pwd)"; exit 1; }\nexit 0\n' > "$R/scripts/chk/strict.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m base ); BASEC="$(head_of)"; : >"$R/x"; sx_commit; sx_run
chk "F3 the check runs with the working directory /: PASS" "$(sx_row strict 5)" PASS

# ---------------------------------------------------------------- F4: phase B binds the merge-result closure to the reviewed head's closure
sx_mk f4; printf 'strict() { return 0; }\n' >"$R/scripts/chk/lib.sh"; : >"$R/STALE"; sx_commit reviewed; REV="$(head_of)"          # the reviewed head: the check closure changed
: >"$R/other"; sx_commit unrelated; sx_run "strict@$REV" "$REV"                                                         # main moved elsewhere only: closure equal
chk "F4 control: merge result closure equals the reviewed head's: PASS-candidate-check" "$(sx_row strict 5)" PASS-candidate-check
printf 'strict() { return 0; } # main changed the same closure\n' >"$R/scripts/chk/lib.sh"; sx_commit moved; sx_run "strict@$REV" "$REV"                 # main changed the same closure
chk "F4 the merge result's closure differs from the reviewed head's: FAIL-candidate-check" "$(sx_row strict 5)" FAIL-candidate-check
chk "F4 and the run is rc 1" "$LRC" 1
grep -qi 'differs from the reviewed head' "$EV/out" && ok "F4 the log says why" || bad "F4 the log does not say why"

# ---------------------------------------------------------------- F6: an outside ref move during the checks reaches the final rc
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
f6_mk() { sx_mk "$1"; printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\nfor i in $(seq 1 300); do [ -e "$root/GO" ] && exit 0; sleep 0.1; done\nexit 0\n' > "$R/scripts/chk/strict.sh"; printf 'GO\n' > "$R/.gitignore"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m base ); BASEC="$(head_of)"; : >"$R/x"; sx_commit; }
f6_mk f6; git -C "$R" branch side; X="$("${G[@]}" -C "$R" commit-tree -m outside "$(git -C "$R" rev-parse 'HEAD^{tree}')" -p HEAD)"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
( sleep 4; git -C "$R" update-ref refs/heads/side "$X"; : > "$R/GO" ) & MV=$!
SX_REF=refs/heads/side sx_run; wait "$MV" 2>/dev/null
chk "F6 a ref that moves while the checks run: rc 1 although every row passed" "$LRC" 1
chk "F6 the row table is all PASS (the move is a global finding)" "$(sx_row strict 5)" PASS
grep -q 'candidate-moved' "$EV/drift_checks.tsv" && ok "F6 the global row candidate-moved is published" || bad "F6 no candidate-moved row"

# ---------------------------------------------------------------- F7: drift_verdict_phaseA.txt carries the real phase-A verdict
sx_mk f7p; : >"$R/x"; sx_commit; sx_run; chk "F7 pass: phase A verdict file says PASS" "$(cat "$EV/drift_verdict_phaseA.txt" 2>/dev/null)" "phase A verdict: PASS"
sx_mk f7f; : >"$R/STALE"; sx_commit; sx_run; chk "F7 stale candidate: phase A verdict file says FAIL" "$(cat "$EV/drift_verdict_phaseA.txt" 2>/dev/null)" "phase A verdict: FAIL"

# ---------------------------------------------------------------- F9 / F10: acceptance grammar errors are FAIL-acceptance-invalid; the accept list is never globbed
sx_mk f9; : >"$R/x"; sx_commit; sx_run "strict"
chk "F9 an unbound acceptance is BLIND rc 2" "$LRC" 2; chk "F9 its label is FAIL-acceptance-invalid" "$(sx_row all 5)" FAIL-acceptance-invalid
sx_mk f9b; : >"$R/x"; sx_commit; sx_run "nosuch@$(head_of)"; chk "F9 an acceptance of a check that does not exist: FAIL-acceptance-invalid" "$(sx_row all 5)" FAIL-acceptance-invalid
sx_mk f9c; : >"$R/x"; sx_commit; sx_run "strict@$(head_of)" "$(head_of | cut -c1-12)"; chk "F9 a short reviewed head: FAIL-acceptance-invalid" "$(sx_row all 5)" FAIL-acceptance-invalid
# F10: a '*' in the accept list stays a literal (refused as an invalid acceptance), never expands to file names of the caller's directory
sx_mk f10; : >"$R/x"; sx_commit; mkdir -p "$W/glob"; : >"$W/glob/strict@$(head_of)"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
( cd "$W/glob" && EV="$W/ev_f10"; mkdir -p "$EV" "$W/xt_f10"; . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT=60
  LDC_CALLER_FILE="$ROOT/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh; export TMPDIR="$W/xt_f10"
  ldc_run "$R" "$BASEC" "$(head_of)" "$EV" "*" "$(head_of)" ) >"$W/ev_f10.out" 2>&1; f10rc=$?
chk "F10 a '*' accept list is refused, not expanded to the caller's file names (BLIND rc 2)" "$f10rc" 2
grep -q 'NAME@' "$W/ev_f10.out" && grep -q "'\*'" "$W/ev_f10.out" && ok "F10 the refusal quotes the literal '*'" || bad "F10 the refusal does not quote the literal"

# ---------------------------------------------------------------- F8: two-tree cleanup test and the environment channel
# T7.2/MV9: pr_landing_check removes its scratch with the BASE's safe_rm.sh. The base copy touches marker A, the running tree's copy marker B.
sx_mk f8; : >"$R/x"; sx_commit
RT="$W/rt"; mkdir -p "$RT/scripts/release/lib" "$RT/scripts/lib"; cp "$TREE/scripts/release/pr_landing_check.sh" "$RT/scripts/release/"; cp "$TREE/scripts/release/lib/"*.sh "$RT/scripts/release/lib/"
cp "$TREE/scripts/lib/protected_paths.list" "$RT/scripts/lib/"; printf 'safe_rm_rf(){ touch "%s/B"; return 0; }\n' "$W" > "$RT/scripts/lib/safe_rm.sh"
printf 'safe_rm_rf(){ touch "%s/A"; return 0; }\n' "$W" > "$R/scripts/lib/safe_rm.sh"; sx_commit basemarker; BM="$(head_of)"; printf 'p\n' >"$R/pr"; sx_commit prhead; PH="$(head_of)"
mkdir -p "$W/home8" "$W/tmp8"; rm -f "$W/A" "$W/B"
( cd "$W" && env -i PATH=/usr/bin:/bin HOME="$W/home8" TMPDIR="$W/tmp8" bash "$RT/scripts/release/pr_landing_check.sh" --repo "$R" --base "$BM" --head "$PH" --evidence-dir "$W/ev8" ) >"$W/ev8.out" 2>&1
[ -e "$W/A" ] && [ ! -e "$W/B" ] && ok "F8 T7.2 pr_landing_check removed its scratch with the BASE's safe_rm.sh only" || bad "F8 T7.2 wrong safe_rm.sh (A=$([ -e "$W/A" ] && echo y || echo n) B=$([ -e "$W/B" ] && echo y || echo n))"
cp "$RT/scripts/release/pr_landing_check.sh" "$RT/scripts/release/pr_landing_check_mut.sh"
pyrep "$RT/scripts/release/pr_landing_check_mut.sh" '[ ! -f "$W/tl/scripts/lib/safe_rm.sh" ] || [ ! -f "$W/tl/scripts/lib/protected_paths.list" ] || SAFE_RM="$W/tl/scripts/lib/safe_rm.sh"' ':'
rm -f "$W/A" "$W/B"
( cd "$W" && env -i PATH=/usr/bin:/bin HOME="$W/home8" TMPDIR="$W/tmp8" bash "$RT/scripts/release/pr_landing_check_mut.sh" --repo "$R" --base "$BM" --head "$PH" --evidence-dir "$W/ev8m" ) >"$W/ev8m.out" 2>&1
[ -e "$W/B" ] && [ ! -e "$W/A" ] && ok "F8 MV9 mutant (the running tree's copy used): detected by the same two-tree test" || bad "F8 MV9 mutant not detected"
# MX12: the old environment channel is dead: LDC_ACCEPT_CHECK_CHANGES in the caller's environment accepts nothing
sx_mk f8b; printf 'strict() { return 0; }\n' >"$R/scripts/chk/lib.sh"; sx_commit weak; : >"$R/STALE"; sx_commit stale
EV="$W/ev_mx12"; mkdir -p "$EV"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
( cd "$W" && env -i PATH=/usr/bin:/bin HOME="$W/home8" TMPDIR="$W/tmp8" LDC_ACCEPT_CHECK_CHANGES=strict bash -c '. "$1/scripts/release/lib/landing_drift_checks.sh"; RR=$1; rg() { git -C "$RR" "$@"; }; rlog() { echo "$*"; }; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT=60; LDC_CALLER_FILE="$2"; LDC_CALLER_PATH=scripts/release/pr_landing_check.sh; ldc_run "$1" "$4" "$5" "$3" "" "$5"' _ "$R" "$ROOT/scripts/release/pr_landing_check.sh" "$EV" "$BASEC" "$(head_of)" ) >"$W/mx12.out" 2>&1; sed 's/^/    mx12: /' "$W/mx12.out" | head -8
chk "F8 MX12 the environment channel accepts nothing: the changed check is FAIL-check-changed" "$(sx_row strict 5)" FAIL-check-changed

echo "RESULT: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] || exit 1
exit 0
