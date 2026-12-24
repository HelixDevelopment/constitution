#!/usr/bin/env bash
# tests/release/test_con446_hardening.sh - hardening tests (remaining design items T1.7/T1.8, T2.1(k), T2.9, N-2, N-9, T7.1, T7.3, CAP calibration, never-started) of the landing-check judge (CON-446 / CON-516 / CON-517).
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
W="$(mktemp -d "${TMPDIR:-/tmp}/con446_hard.XXXXXX")"; : "${W:?}"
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
  [ -z "${SX_PRE:-}" ] || ( cd "$R" && eval "$SX_PRE" )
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
    [ -z "${SX_RUN_PRE:-}" ] || eval "$SX_RUN_PRE"
    ldc_run "$R" "$BASEC" "$head" "$EV" "${1:-}" "${2:-$head}" ) >"$EV/out" 2>&1; LRC=$?
}
sx_row() { awk -F '\t' -v c="$1" -v f="$2" '$1==c {print $f}' "${3:-$EV/drift_checks.tsv}" 2>/dev/null | head -1; }
head_of() { git -C "$R" rev-parse HEAD; }
tree_of() { git -C "$R" rev-parse 'HEAD^{tree}'; }

command -v bwrap >/dev/null 2>&1 || { echo "SKIP no bubblewrap on this host: the judge is BLIND by design (no weaker mode)"; echo "RESULT: pass=0 fail=0 skip=1"; exit 2; }


pyrep() { # pyrep FILE OLD NEW : replace exactly one occurrence or die (a mutant that did not apply proves nothing)
  python3 -I - "$1" "$2" "$3" <<'PY2' || { echo "MUTANT NOT APPLIED: $1"; exit 1; }
import sys
p,o,n=sys.argv[1:4]; s=open(p).read()
if s.count(o)!=1: sys.exit(1)
open(p,'w').write(s.replace(o,n))
PY2
}
CHK_EXIT1='#!/usr/bin/env bash\nroot=""; while [ $# -gt 0 ]; do case "$1" in --root) root=$2; shift 2 ;; *) shift ;; esac; done\n'

# H1 (T1.7/T1.8): the REAL checks run in the sandbox from a clone of TREE: PASS; the declared closures are load-bearing
CL="$W/realclone"; git clone -q --no-hardlinks "$TREE" "$CL" 2>/dev/null; HC="$(git -C "$CL" rev-parse HEAD)"
real_run() { # real_run <repo> <base> <head>: the REAL DRIFT_CHECKS of the repo's own lib
  EV="$W/ev_$RANDOM"; XT="$W/xt_$RANDOM"; mkdir -p "$EV" "$XT"
  # host-limit: test-fixture per-command wall-clock cap of 300 s on this one fixture invocation so a hang fails the test, not the suite
  ( . "$1/scripts/release/lib/landing_drift_checks.sh"; LDC_GIT=cg LDC_LOG=rlog LDC_REF=HEAD DRIFT_TIMEOUT=300
    LDC_CALLER_FILE="$1/scripts/release/pr_landing_check.sh" LDC_CALLER_PATH=scripts/release/pr_landing_check.sh; export TMPDIR="$XT"
    ldc_run "$1" "$2" "$3" "$EV" "" "$3" ) >"$EV/out" 2>&1; LRC=$?
}
cg() { git -C "$CL" "$@"; }
real_run "$CL" "$HC" "$HC"
chk "H1 real checks, base=head: rc 0" "$LRC" 0; chk "H1 real badges row PASS" "$(sx_row badges 5)" PASS; chk "H1 real gate-env-allowlist row PASS" "$(sx_row gate-env-allowlist 5)" PASS
[ "$LRC" -eq 0 ] || sed 's/^/    /' "$EV/out" | head -20
chk "H1 badges closure unchanged" "$(sx_row badges 7)" no
# the memory.max value is page-aligned: the probe reads it back equal and the scope mode (not the prlimit fallback) is in use when systemd-run is usable
if command -v systemd-run >/dev/null 2>&1 && [ -d /run/user/"$(id -u)" ]; then
  chk "H1 scope mode in use (memory.max aligned to a page)" "$(awk -F '\t' '$1=="scope_mode"{print $2}' "$EV/sandbox_probe.txt")" scope
  chk "H1 no fallback reason" "$(awk -F '\t' '$1=="scope_fallback_reason"{print $2}' "$EV/sandbox_probe.txt")" none
fi
# a change inside each declared closure is seen (closure_changed yes -> FAIL-check-changed): the closure covers the file
for f in scripts/formats_export_lib.sh:badges scripts/gates/lib/gate_env_census.py:gate-env-allowlist; do
  fp=${f%%:*}; nm=${f##*:}; printf '\n# probe\n' >>"$CL/$fp"; ( cd "$CL" && "${G[@]}" add -A && "${G[@]}" commit -q -m probe ); H2c="$(git -C "$CL" rev-parse HEAD)"
  real_run "$CL" "$HC" "$H2c"; chk "H1 a change to $fp is seen by the closure of $nm (closure_changed yes)" "$(sx_row "$nm" 7)" yes
  ( cd "$CL" && "${G[@]}" reset -q --hard "$HC" )
done
# M1f: a closure missing a file the real check needs is caught by the sandbox (the staged closure lacks it -> the check fails)
( cd "$CL" && sed -i 's|scripts/badges/,scripts/formats_export_lib.sh"|scripts/badges/"|' scripts/release/lib/landing_drift_checks.sh && "${G[@]}" add -A && "${G[@]}" commit -q -m m1f ); HM="$(git -C "$CL" rev-parse HEAD)"
real_run "$CL" "$HM" "$HM"; [ "$(sx_row badges 5)" != PASS ] && ok "H1 M1f: badges closure without formats_export_lib.sh does not pass (state $(sx_row badges 5))" || bad "H1 M1f: an insufficient closure still passed"
( cd "$CL" && "${G[@]}" reset -q --hard "$HC" )

# H2 (T2.1(k)): a high fd (200, soft limit 100) of the caller must not reach the sandboxed check; mutant M2k'': closerange bounded by the soft limit
hi_mk() { SX_PRE="${SX_PRE:-}"; sx_mk "$1"; printf "$CHK_EXIT1"'[ -e /proc/$$/fd/300 ] && { echo LEAK; exit 1; }\nexit 0\n' >"$R/scripts/chk/strict.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"; }
# host-limit: test-fixture file descriptor 300 held open and a soft descriptor limit of 256 set in the sandbox fixture, so the sandbox must close a descriptor above the limit
hi_mk h2; : >"$R/x"; sx_commit; SX_RUN_PRE='exec 300>"$W/fd300"; ulimit -Sn 256' sx_run; chk "H2 high fd 300 not inherited: PASS" "$(sx_row strict 5)" PASS; [ "$(sx_row strict 5)" = PASS ] || sed 's/^/    /' "$EV/out" | head -12
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "os.closerange(4, 2**31-1); os.execv" "os.closerange(4, __import__(\"resource\").getrlimit(7)[0]); os.execv"'
# host-limit: test-fixture file descriptor 300 held open and a soft descriptor limit of 256 set in the sandbox fixture, so the sandbox must close a descriptor above the limit
hi_mk h2m; : >"$R/x"; sx_commit; SX_RUN_PRE='exec 300>"$W/fd300"; ulimit -Sn 256' sx_run; chk "H2 mutant M2k'' (closerange to the soft limit 256): the property probe sees the leaked fd and the judge is BLIND (rc 2, never a pass)" "$LRC" 2; grep -q "file descriptors inside the sandbox" "$EV/out" && ok "H2 mutant: the probe names the leaked descriptors" || bad "H2 mutant: the probe did not name the descriptors"

# H4: a sandbox that never starts the child is BLIND (rc 2), never FAIL-check-changed
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "  ldc_sb_bwrap_args \"\$s\"
" "  ldc_sb_bwrap_args \"\$s\"; SB_BW+=(--ro-bind /nonexistent-ldc /x)
"'
sx_mk h4; : >"$R/STALE"; sx_commit; sx_run; SX_PRE=""
chk "H4 child never started: BLIND rc 2" "$LRC" 2; [ "$LRC" -eq 2 ] || sed 's/^/    /' "$EV/out" | head -12; grep -q 'FAIL-sandbox-unavailable' "$EV/drift_checks.tsv" && ok "H4 global row FAIL-sandbox-unavailable" || bad "H4 global row FAIL-sandbox-unavailable"
grep -q 'FAIL-check-changed' "$EV/drift_checks.tsv" && bad "H4 never-started is not FAIL-check-changed" || ok "H4 never-started is not FAIL-check-changed"

# H5: CAP calibration. The real badges log is 1494 B: exactly that passes whole; 143 / setup-1 shapes with a changed closure never become FAIL-check-changed
cap_mk() { sx_mk "$1"; printf "$CHK_EXIT1$2" >"$R/scripts/chk/strict.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"; }
cap_mk h5a 'head -c 1494 /dev/zero | tr "\\0" x\nexit 0\n'; : >"$R/x"; sx_commit; sx_run; chk "H5 1494 B log, rc 0: PASS" "$(sx_row strict 5)" PASS; chk "H5 log_bytes 1494" "$(sx_row strict 14)" 1494
cap_mk h5b 'head -c 1494 /dev/zero | tr "\\0" x\nkill -TERM $$\n'; printf 'strict() { return 0; }\n' >"$R/scripts/chk/lib.sh"; sx_commit; sx_run
chk "H5 rc 143 with a changed closure: FAIL-resource-limit" "$(sx_row strict 5)" FAIL-resource-limit
cap_mk h5c 'head -c 600000 /dev/zero | tr "\\0" x\nexit 3\n'; : >"$R/x"; sx_commit; sx_run; chk "H5 600000 B then rc 3: FAIL-output-capped" "$(sx_row strict 5)" FAIL-output-capped; chk "H5 rc column keeps 3" "$(sx_row strict 4)" 3

# H3 (T2.9/M2p): self-ending resource payloads in the candidate DATA; scope mode only
res_mk() { sx_mk "$1"; printf "$CHK_EXIT1"'. "$root/payload.sh"\nexit 0\n' >"$R/scripts/chk/strict.sh"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"; }
PAY_MEM='python3 -c "
l=[]
while True: l.append(bytearray(b\047x\047)*('"${H3_CHUNK_MB:-64}"'<<20))
"; exit 0\n'
# review F5: threads, not 4400 forked shells (the forked shells exhausted the divided memory budget under concurrent judges); the pids limit is still what stops it
PAY_PID='python3 -c "
import threading,time
for _ in range('"${H3_THREADS:-4400}"'): threading.Thread(target=time.sleep,args=(12,)).start()
" 2>/dev/null; exit 0\n'
# host-limit: test-fixture per-command wall-clock cap of 90 s on this one fixture invocation so a hang fails the test, not the suite
res_mk h3a; printf "$PAY_MEM" >"$R/payload.sh"; sx_commit; SX_TIMEOUT=90 sx_run
if grep -q '^scope_mode.*scope' "$EV/sandbox_probe.txt" 2>/dev/null || grep -q 'scope_mode[^a-z]*scope$' "$EV/sandbox_probe.txt" 2>/dev/null; then
  chk "H3 memory payload: FAIL-resource-limit" "$(sx_row strict 5)" FAIL-resource-limit; [ "$(sx_row strict 5)" = FAIL-resource-limit ] || { sed 's/^/    /' "$EV/out" | head -12; cat "$EV"/*.tsv | head -3; }
  # host-limit: test-fixture per-command wall-clock cap of 90 s on this one fixture invocation so a hang fails the test, not the suite
  res_mk h3b; printf "$PAY_PID" >"$R/payload.sh"; sx_commit; SX_TIMEOUT=90 sx_run; chk "H3 pids payload: FAIL-resource-limit" "$(sx_row strict 5)" FAIL-resource-limit
  SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "  [ \"\$SB_TASKS\" -le 4096 ] || SB_TASKS=4096" "  SB_TASKS=400000"'
  # host-limit: test-fixture per-command wall-clock cap of 90 s on this one fixture invocation so a hang fails the test, not the suite
  res_mk h3c; printf "$PAY_PID" >"$R/payload.sh"; sx_commit; SX_TIMEOUT=90 sx_run; SX_PRE=""
  [ "$(sx_row strict 5)" = PASS ] && ok "H3 mutant M2p (task cap removed): the pids payload is no longer stopped" || bad "H3 mutant M2p survived as '$(sx_row strict 5)'"
else echo "SKIP H3 resource payloads: the scope mode is not in use on this host ($(cat "$EV/sandbox_probe.txt" 2>/dev/null | tr '\n' ' ' | cut -c1-200))"; skip=$((skip+1)); fi

# H6 (N-2): a short id must not be accepted by a prefix comparison (mutant: grammar {4,64} + prefix compare)
sx_mk h6; : >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/chk/strict.sh"; sx_commit; H=$(head_of); sx_run "strict@${H:0:12}"; chk "H6 short id refused by the design" "$LRC" 2
SX_PRE='pyrep scripts/release/lib/ldc_judge.sh "[0-9a-f]{40}|[0-9a-f]{64}" "[0-9a-f]{4,64}" && pyrep scripts/release/lib/ldc_judge.sh "[ \"\$ao\" = \"\$revid\" ]" "[ \"\${revid:0:\${#ao}}\" = \"\$ao\" ]"'
sx_mk h6m; : >"$R/STALE"; printf '#!/usr/bin/env bash\nexit 0\n' >"$R/scripts/chk/strict.sh"; sx_commit; H=$(head_of); sx_run "strict@${H:0:12}"; SX_PRE=""
chk "H6 mutant prefix-compare: the short id is wrongly accepted (rc 0)" "$LRC" 0

# H7 (N-9): a replace ref in the candidate clone must not change what a check reads; mutant: replace refs copied into G, variable dropped
rp_mk() { sx_mk "$1"; printf 'real\n' >"$R/data.txt"; printf "$CHK_EXIT1"'b=$(cat "$root/BLOBID"); [ "$(git cat-file blob "$b")" = real ] || { echo FAKE; exit 1; }\nexit 0\n' >"$R/scripts/chk/strict.sh"; printf '%s\n' "$(git -C "$R" hash-object -w "$R/data.txt")" >"$R/BLOBID"
  printf 'fake\n' >"$W/fake.txt"; ( cd "$R" && "${G[@]}" add -A && "${G[@]}" commit -q --amend -m base ); BASEC="$(git -C "$R" rev-parse HEAD)"; : >"$R/x"; sx_commit
  git -C "$R" replace "$(cat "$R/BLOBID")" "$(git -C "$R" hash-object -w "$W/fake.txt")"; }
rp_mk h7; sx_run; chk "H7 replace ref ignored: the check reads the real blob" "$(sx_row strict 5)" PASS
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "  mkdir -p \"\$g/objects\" \"\$g/refs\" ||" "  mkdir -p \"\$g/objects\" \"\$g/refs\"; cp -r \"\$c/.git/refs/replace\" \"\$g/refs/\" 2>/dev/null; true ||" && pyrep scripts/release/lib/ldc_sandbox.sh "          --setenv GIT_NO_REPLACE_OBJECTS 1 " "          "'
rp_mk h7m; sx_run; SX_PRE=""; chk "H7 mutant (replace refs honoured): the check reads the fake blob" "$(sx_row strict 5)" FAIL

# H8 (T7.1): a BASH_ENV of the caller never reaches the judge; mutant: env -i dropped from the launch
printf 'case "$(tr "\\0" " " </proc/$$/cmdline 2>/dev/null)" in *ldc_judge.sh*) echo hit >>"%s";; esac\n' "$W/bashenv_marker" >"$W/bashenv.sh"
sx_mk h8; : >"$R/x"; sx_commit; : >"$W/bashenv_marker"; SX_RUN_PRE='export BASH_ENV="'"$W"'/bashenv.sh"' sx_run
[ ! -s "$W/bashenv_marker" ] && ok "H8 BASH_ENV does not reach the judge" || bad "H8 BASH_ENV reached the judge"
SX_PRE='pyrep scripts/release/lib/landing_drift_checks.sh "  env -i PATH=/usr/bin:/bin LC_ALL=C HOME=" "  env PATH=/usr/bin:/bin LC_ALL=C HOME="'
sx_mk h8m; : >"$R/x"; sx_commit; : >"$W/bashenv_marker"; SX_RUN_PRE='export BASH_ENV="'"$W"'/bashenv.sh"' sx_run; SX_PRE=""
[ -s "$W/bashenv_marker" ] && ok "H8 mutant (env -i dropped): BASH_ENV reaches the judge" || bad "H8 mutant not detected"

# H10 (T7.3): ldc_cleanup loads safe_rm.sh from the TRUSTED copy first, never from the running library tree
SX_PRE='printf "touch \"%s/B\"\n" "$W" | cat - scripts/lib/safe_rm.sh >s.tmp && mv s.tmp scripts/lib/safe_rm.sh'
sx_mk h10; SX_PRE=""; rm -f "$W/A" "$W/B"; mkdir -p "$W/cl/t/scripts/lib"; printf 'safe_rm_rf(){ touch "%s/A"; }\n' "$W" >"$W/cl/t/scripts/lib/safe_rm.sh"
( . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_LOG=rlog; ldc_cleanup "$W/cl" ) >/dev/null 2>&1
[ -e "$W/A" ] && [ ! -e "$W/B" ] && ok "H10 cleanup used the trusted copy only" || bad "H10 cleanup used the wrong safe_rm.sh (A=$([ -e "$W/A" ] && echo y || echo n) B=$([ -e "$W/B" ] && echo y || echo n))"
pyrep "$R/scripts/release/lib/landing_drift_checks.sh" 'for f in "$d/t/scripts/lib/safe_rm.sh" "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../lib" 2>/dev/null && pwd)/safe_rm.sh"; do' 'for f in "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../lib" 2>/dev/null && pwd)/safe_rm.sh" "$d/t/scripts/lib/safe_rm.sh"; do'
rm -f "$W/A" "$W/B"; mkdir -p "$W/cl/t/scripts/lib"; printf 'safe_rm_rf(){ touch "%s/A"; }\n' "$W" >"$W/cl/t/scripts/lib/safe_rm.sh"
( . "$R/scripts/release/lib/landing_drift_checks.sh"; LDC_LOG=rlog; ldc_cleanup "$W/cl" ) >/dev/null 2>&1
[ -e "$W/B" ] && ok "H10 mutant (running copy first): detected" || bad "H10 mutant not detected"

# H11 (review PR 129 F2): a probe listener that publishes no port must make the sandbox probe BLIND, never read an empty port as "refused"
SX_PRE='pyrep scripts/release/lib/ldc_sandbox.sh "open(sys.argv[1],\"w\").write(str(s.getsockname()[1]))" "pass"'
sx_mk h11; : >"$R/x"; sx_commit; sx_run; SX_PRE=""
chk "H11 listener without a port: BLIND rc 2" "$LRC" 2
grep -q 'FAIL-sandbox-unavailable' "$EV/drift_checks.tsv" && ok "H11 the row is FAIL-sandbox-unavailable" || bad "H11 no FAIL-sandbox-unavailable row"
grep -q 'published no usable port' "$EV/out" "$EV/drift_checks.tsv" 2>/dev/null && ok "H11 the reason names the missing port" || bad "H11 the reason does not name the missing port"

echo "RESULT: pass=$pass fail=$fail skip=$skip"
[ "$fail" -eq 0 ] || exit 1
exit 0
