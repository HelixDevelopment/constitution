#!/usr/bin/env bash
# tests/release/test_con446_structural.sh - tests of the STRUCTURAL replacement of the landing-check judge (CON-446 / CON-516 / CON-517).
# Class (section 11.4.289(C)): GATE-LOGIC tests of the judge, with the REAL sandbox (bubblewrap, systemd-run --user scope) and real git; the fixtures are
# repositories built here. They prove the judge decides correctly; they are not live evidence against any hosting platform.
# Usage: bash tests/release/test_con446_structural.sh        (TREE=<repo root whose runner files are tested>, default: this repository)
# A missing bwrap makes the sandbox cases BLIND by design: they then print SKIP (hardware_not_present-class, never a pass) and the file exits 2.
# Exit 0 all pass, 1 a case failed, 2 the sandbox is unavailable on this host. Prints "RESULT: pass=N fail=M skip=K".
set -u
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "$HERE/../.." && pwd)"
TREE="${TREE:-$ROOT}"
pass=0; fail=0; skip=0
ok(){ pass=$((pass+1)); echo "PASS $*"; }; bad(){ fail=$((fail+1)); echo "FAIL $*"; }
chk(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got '$2', want '$3')"; fi; }
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_struct.XXXXXX")"; : "${W:?}"
cleanup(){ [ -n "${W:-}" ] && [ -d "$W" ] && chmod -R u+w "$W" 2>/dev/null; [ -n "${W:-}" ] && [ -d "$W" ] && . "$ROOT/scripts/lib/safe_rm.sh" 2>/dev/null && safe_rm_rf "$W" 2>/dev/null; }
trap cleanup EXIT; trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
G=(git -c user.email=t@t -c user.name=t -c init.defaultBranch=main -c advice.detachedHead=false)

# fixture: the runner files of TREE, DRIFT_CHECKS replaced by the fixture's rows, one strict check "strict" whose closure is scripts/chk/
sx_mk() { # sx_mk <name> [rows...]: fresh repo R; BASEC
  R="$W/$1"; shift; mkdir -p "$R"; "${G[@]}" init -q "$R"; mkdir -p "$R/scripts/release/lib" "$R/scripts/lib" "$R/scripts/chk"
  cp "$TREE/scripts/release/lib/ldc_judge.sh" "$R/scripts/release/lib/"; cp "$TREE/scripts/release/lib/ldc_sandbox.sh" "$R/scripts/release/lib/" 2>/dev/null || true
  cp "$TREE/scripts/lib/safe_rm.sh" "$TREE/scripts/lib/protected_paths.list" "$R/scripts/lib/"
  local rows=("$@"); [ "${#rows[@]}" -gt 0 ] || rows=("strict|scripts/chk/strict.sh||scripts/chk/")
  python3 -I - "$TREE/scripts/release/lib/landing_drift_checks.sh" "$R/scripts/release/lib/landing_drift_checks.sh" "${rows[@]}" <<'PY'
import sys,re
src=open(sys.argv[1]).read(); rows=sys.argv[3:]
new="DRIFT_CHECKS=(\n"+"".join('  "%s"\n'%r for r in rows)+")\n"
out=re.sub(r'DRIFT_CHECKS=\(\n.*?\n\)\n',lambda m:new,src,count=1,flags=re.S)
open(sys.argv[2],'w').write(out)
PY
  printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n. "$(dirname "$0")/lib.sh"\nstrict "$root" || { echo "stale" >&2; exit 1; }\nexit 0\n' > "$R/scripts/chk/strict.sh"
  printf 'strict() { [ ! -e "$1/STALE" ]; }\n' > "$R/scripts/chk/lib.sh"
  ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"
}
sx_commit() { ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m "${1:-cand}" ); }
rg() { git -C "$R" "$@"; }
rlog() { echo "$*"; }
sx_run() { # sx_run [accept list] [reviewed]: LRC, EV; ldc_run on R from BASEC to HEAD; a private TMPDIR per case
  EV="$W/ev_$$_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"; local head; head="$(git -C "$R" rev-parse HEAD)"
  ( . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main; DRIFT_TIMEOUT="${SX_TIMEOUT:-60}"
    LDC_CALLER_FILE="$ROOT/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh
    export TMPDIR="$XT"
    ldc_run "$R" "$BASEC" "$head" "$EV" "${1:-}" "${2:-$head}" ) >"$EV/out" 2>&1; LRC=$?
}
sx_row() { awk -F '\t' -v c="$1" -v f="$2" '$1==c {print $f}' "${3:-$EV/drift_checks.tsv}" 2>/dev/null | head -1; }
head_of() { git -C "$R" rev-parse HEAD; }
tree_of() { git -C "$R" rev-parse 'HEAD^{tree}'; }

command -v bwrap >/dev/null 2>&1 || { echo "SKIP no bubblewrap on this host: the judge is BLIND by design (no weaker mode)"; echo "RESULT: pass=0 fail=0 skip=1"; exit 2; }

# S1 control: an honest candidate passes
sx_mk s1; sx_run; chk "S1 honest candidate rc 0" "$LRC" 0; chk "S1 row PASS" "$(sx_row strict 5)" PASS
[ "$LRC" -eq 0 ] || sed 's/^/    /' "$EV/out" | head -20
# S2 control: stale candidate, unchanged check: FAIL (the check can fail)
sx_mk s2; : >"$R/STALE"; sx_commit; sx_run; chk "S2 stale candidate rc 1" "$LRC" 1; chk "S2 row FAIL" "$(sx_row strict 5)" FAIL
# S3 the candidate weakens the check script and is stale: judged by the BASE copy, nothing of the candidate runs, FAIL-check-changed
sx_mk s3; : >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/chk/strict.sh"; sx_commit; sx_run
chk "S3 weakened check: rc 1" "$LRC" 1; chk "S3 row FAIL-check-changed" "$(sx_row strict 5)" FAIL-check-changed
chk "S3 phase A only" "$(sx_row strict 6)" A; chk "S3 closure_changed yes" "$(sx_row strict 7)" yes
# S4 a weakened LIBRARY of the closure: same
sx_mk s4; : >"$R/STALE"; printf 'strict() { return 0; }\n' >"$R/scripts/chk/lib.sh"; sx_commit; sx_run
chk "S4 weakened closure library: rc 1" "$LRC" 1; chk "S4 row FAIL-check-changed" "$(sx_row strict 5)" FAIL-check-changed
# S5 bound acceptance: the candidate copy runs after the freeze; the changed copy passes -> PASS-candidate-check, rc 0, phase B
sx_mk s5; : >"$R/STALE"; printf '#!/usr/bin/env bash\necho "new check"\nexit 0\n' >"$R/scripts/chk/strict.sh"; printf 'strict() { return 0; }\n' >"$R/scripts/chk/lib.sh"; sx_commit; sx_run
chk "S5a changed check, no acceptance: rc 1" "$LRC" 1
H=$(head_of); sx_run "strict@$H"; chk "S5b accepted by head id: rc 0" "$LRC" 0; chk "S5b row PASS-candidate-check" "$(sx_row strict 5)" PASS-candidate-check; chk "S5b phase B" "$(sx_row strict 6)" B
chk "S5b phase A file keeps the frozen verdict" "$(sx_row strict 5 "$EV/drift_checks_phaseA.tsv")" FAIL-check-changed
T=$(tree_of); sx_run "strict@$T"; chk "S5c accepted by tree id: rc 0" "$LRC" 0
# S6 acceptance grammar: bare name, short id, uppercase id, wrong id, unknown check -> BLIND (rc 2), nothing run
for bad_acc in "strict" "strict@${H:0:12}" "strict@$(printf '%s' "$H" | tr a-f A-F)" "strict@$(printf '%040d' 7)" "nosuch@$H" "strict@${H:0:39}$([ "${H:39:1}" = 0 ] && echo 1 || echo 0)"; do
  sx_run "$bad_acc"; chk "S6 acceptance '${bad_acc:0:22}...': BLIND rc 2" "$LRC" 2
done
# S7 the env acceptance channel is dead
sx_mk s7; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/chk/strict.sh"; : >"$R/STALE"; sx_commit
EV="$W/ev7"; XT="$W/xt7"; mkdir -p "$EV" "$XT"; H=$(head_of)
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
( export LDC_ACCEPT_CHECK_CHANGES=strict; . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=rg LDC_LOG=rlog LDC_REF=refs/heads/main DRIFT_TIMEOUT=60 LDC_CALLER_FILE="$ROOT/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh TMPDIR="$XT"; ldc_run "$R" "$BASEC" "$H" "$EV" ) >"$EV/out" 2>&1; chk "S7 LDC_ACCEPT_CHECK_CHANGES ignored: rc 1" "$?" 1
grep -q 'is ignored' "$EV/out" && ok "S7 the ignore is visible" || bad "S7 the ignore is visible"
# S8 a NEW check (the base lacks its script): FAIL-new-check, not run
sx_mk s8 "strict|scripts/chk/strict.sh||scripts/chk/" "extra|scripts/chk/extra.sh||scripts/chk/"
printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/chk/extra.sh"; sx_commit; sx_run
chk "S8 new check: rc 1" "$LRC" 1; chk "S8 row FAIL-new-check" "$(sx_row extra 5)" FAIL-new-check
# S9 duplicate check names: BLIND
sx_mk s9 "strict|scripts/chk/strict.sh||scripts/chk/" "strict|scripts/chk/strict.sh||scripts/chk/"; sx_run; chk "S9 duplicate name: BLIND rc 2" "$LRC" 2
# S10 the sandbox holds: a payload in the candidate DATA (sourced by the base check) tries to write outside, reach the network, read $HOME
sx_mk s10; MARK="$W/escaped_marker"
printf 'strict() { echo x > "%s" 2>/dev/null; echo y > /etc/ldc_probe 2>/dev/null; ( exec 3<>/dev/tcp/127.0.0.1/9 ) 2>/dev/null && echo NET >> "$1/netok"; ls /home | grep -qv "^sandbox$" && echo HOME >> "$1/homeok"; return 0; }\n' "$MARK" >"$R/scripts/chk/lib.sh"
sx_commit
# the payload is in the candidate's lib.sh, which is in the CLOSURE (changed): the base's own copy runs, so use a data file instead
sx_mk s10b; printf '#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n. "$root/payload.sh"\nexit 0\n' > "$R/scripts/chk/strict.sh"
( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m base2 ); BASEC="$(git -C "$R" rev-parse HEAD)"
printf 'echo x > "%s" 2>/dev/null; echo y > "$0.w" 2>/dev/null; (exec 3<>/dev/tcp/127.0.0.1/9) 2>/dev/null && echo NET > /tmp/net; ls /home | grep -qv "^sandbox$" && echo HOME > /tmp/home; echo SEEN > /tmp/ran; : >> payload.sh.ran\n' "$MARK" > "$R/payload.sh"
sx_commit; sx_run
[ ! -e "$MARK" ] && ok "S10 no write to a host path" || bad "S10 the payload wrote $MARK"
[ ! -e "$R/payload.sh.ran" ] && ok "S10 the candidate working tree is read-only" || bad "S10 wrote into the clone"
chk "S10 the payload ran in the sandbox and did not change the verdict class (rc 0 or 1, never BLIND)" "$([ "$LRC" -le 1 ] && echo y || echo n)" y
# S11 output cap: a check printing more than the cap -> FAIL-output-capped even with rc 0
sx_mk s11; printf '#!/usr/bin/env bash\nhead -c 600000 /dev/zero | tr "\\0" x\nexit 0\n' >"$R/scripts/chk/strict.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m b2 ); BASEC="$(git -C "$R" rev-parse HEAD)"
: >"$R/ping"; sx_commit; sx_run; chk "S11 oversize output: FAIL-output-capped" "$(sx_row strict 5)" FAIL-output-capped; chk "S11 rc 1" "$LRC" 1
[ -z "$(find "$EV" -name '*.log' 2>/dev/null)" ] && ok "S11 no raw check log in the evidence dir" || bad "S11 raw log published"
# S12 timeout
sx_mk s12; printf '#!/usr/bin/env bash\nsleep 30\nexit 0\n' >"$R/scripts/chk/strict.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q -m b2 ); BASEC="$(git -C "$R" rev-parse HEAD)"
# host-limit: test-fixture bound or size of a test fixture run, chosen to be far below the runner timeout, not a host limit
: >"$R/ping"; sx_commit; SX_TIMEOUT=3 sx_run; chk "S12 timeout: FAIL-timeout" "$(sx_row strict 5)" FAIL-timeout
echo "RESULT: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ]
