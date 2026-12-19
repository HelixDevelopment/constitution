#!/usr/bin/env bash
# tests/constitution/test_gate_timing_store.sh — behaviour suite for the per-gate
# timing store and the hang-class guard of scripts/verify-all-constitution-rules.sh
# (Roadmap-Item CON-PENDING-GATE-TIMING-STORE).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# Drives the REAL sweep runner (no mocks) over fixture registries whose runners are
# real scripts: one fast, one failing, one that hangs, one that leaves a background
# grandchild holding the capture pipe (the §11.4.201(12) I7 class), and checks:
#   T1 a JSONL record per check (id, kind, tier, verdict, rc, wall_ms, timeout_s);
#      the store is append-only across runs
#   T2 a hanging gate yields an explicit TIMEOUT verdict, exit 1, bounded wall time, never PASS
#   T3 a gate whose background grandchild holds stdout does not stall the sweep
#   T4 an unwritable store is BLIND (exit 2), never PASS; `--timing-store off` is explicit
#   T5 the report script lists the slowest N and per-tier totals; absent store is exit 2
#
# ── Usage / Inputs / Outputs ─────────────────────────────────────────────────
#   bash tests/constitution/test_gate_timing_store.sh        (no inputs)
#   One [ok]/[FAIL] line per case + `RESULT tests=N failures=N`.
#   SWEEP_UNDER_TEST / REPORT_UNDER_TEST / SWEEP_LIB_UNDER_TEST: path overrides used
#   only by the paired mutation test to replay a mutant copy.
# ── Side-effects ─────────────────────────────────────────────────────────────
#   mktemp fixtures only, removed on exit (guarded delete). Leftover `sleep` grandchildren
#   of T3 end by themselves within 6 s.
# ── Dependencies / Exit codes ────────────────────────────────────────────────
#   bash 4+, coreutils, python3. 0 all passed, 1 a case failed.
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.201(7)(12), §11.4.273, §11.4.224(A), docs/guides/shell_instrument_footguns.md I7,
#   docs/findings/agent_type_label_gate_hang.md, guide: docs/scripts/gate_timing_store.md
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SWEEP="${SWEEP_UNDER_TEST:-$ROOT/scripts/verify-all-constitution-rules.sh}"
REPORT="${REPORT_UNDER_TEST:-$ROOT/scripts/gates/gate_timing_report.sh}"

pass=0; fail=0; total=0
ok()  { pass=$((pass + 1)); total=$((total + 1)); printf '[ok]   %s\n' "$1"; }
bad() { fail=$((fail + 1)); total=$((total + 1)); printf '[FAIL] %s\n' "$1"; }
expect_eq() { if [ "$2" = "$3" ]; then ok "$1 (= $2)"; else bad "$1: expected [$3], got [$2]"; fi; }

[ -f "$SWEEP" ] || { printf '[FAIL] sweep missing at %s\n' "$SWEEP"; exit 1; }
tmpd="$(mktemp -d)" || { printf '[FAIL] mktemp failed\n'; exit 1; }
[ -n "$tmpd" ] && [ -d "$tmpd" ] || { printf '[FAIL] mktemp gave no dir\n'; exit 1; }
trap 'rm -rf -- "${tmpd:?}"' EXIT

mk() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$tmpd/$1"; }
mk fast.sh   'printf "PASS fast\n"; exit 0'
mk failing.sh 'printf "FAIL: boom\n"; exit 1'
mk hang.sh   'sleep 20; exit 0'
# grandchild inherits the capture fd and outlives the gate; the gate itself exits 0 at once
mk pipehold.sh '( sleep 6 ) & printf "PASS pipehold\n"; exit 0'

reg() { # <file> id:runner[:args] ...
    local f="$1"; shift
    printf 'check_id\trule\tkind\trunner\tpaired_test\tnotes\targs\n' > "$f"
    local spec
    for spec in "$@"; do
        printf '%s\t§test\tgate\t%s\t-\tfixture\t-\n' "${spec%%:*}" "${spec#*:}" >> "$f"
    done
}
reg "$tmpd/r1.tsv" "ZZ-FAST:$tmpd/fast.sh" "ZZ-FAILING:$tmpd/failing.sh"
reg "$tmpd/r-hang.tsv" "ZZ-HANG:$tmpd/hang.sh"
reg "$tmpd/r-pipe.tsv" "ZZ-PIPE:$tmpd/pipehold.sh"
STORE="$tmpd/store/gate_timing.jsonl"

run() { # <registry> [extra...] -> OUT, RC, WALL (seconds)
    local t0 t1
    t0=$(date +%s)
    OUT="$(bash "$SWEEP" --root "$ROOT" --registry "$1" --quiet "${@:2}" 2>&1 </dev/null)"; RC=$?
    t1=$(date +%s); WALL=$((t1 - t0))
}
jq_py() { python3 -I -c "$1" "$STORE"; }

# ── T1 ────────────────────────────────────────────────────────────────────
run "$tmpd/r1.tsv" --timing-store "$STORE"
expect_eq "T1 two-check sweep exit (FAIL from ZZ-FAILING)" "$RC" "1"
n1="$(wc -l < "$STORE" 2>/dev/null || echo 0)"
expect_eq "T1 one JSONL line per check" "$n1" "2"
chk="$(jq_py '
import json,sys
rows=[json.loads(l) for l in open(sys.argv[1])]
need={"ts","check_id","kind","runner","tier","verdict","rc","wall_ms","timeout_s"}
ok=all(need<=set(r) for r in rows)
m={r["check_id"]:r for r in rows}
ok=ok and m["ZZ-FAST"]["verdict"]=="PASS" and m["ZZ-FAST"]["rc"]==0 and m["ZZ-FAILING"]["verdict"]=="FAIL" and m["ZZ-FAILING"]["rc"]==1
ok=ok and all(isinstance(r["wall_ms"],int) and r["wall_ms"]>=0 for r in rows) and m["ZZ-FAST"]["kind"]=="gate"
print("good" if ok else "bad")' 2>&1)"
expect_eq "T1 records carry the required fields with the right verdict/rc" "$chk" "good"
run "$tmpd/r1.tsv" --timing-store "$STORE"
expect_eq "T1 second run appends (4 lines, none rewritten)" "$(wc -l < "$STORE")" "4"

# ── T2 ────────────────────────────────────────────────────────────────────
rm -f -- "${STORE:?}"
run "$tmpd/r-hang.tsv" --timeout 1 --timing-store "$STORE"
expect_eq "T2 hanging gate -> sweep exit 1 (never 0)" "$RC" "1"
case "$OUT" in *'ZZ-HANG|TIMEOUT|'*) ok "T2 machine line says TIMEOUT" ;; *) bad "T2 no TIMEOUT machine line: $(printf '%s' "$OUT" | head -3)" ;; esac
case "$OUT" in *'SWEEP-RESULT|FAIL|'*'|timeout=1'*) ok "T2 SWEEP-RESULT FAIL with timeout=1" ;; *) bad "T2 SWEEP-RESULT wrong: $(printf '%s' "$OUT" | grep SWEEP-RESULT)" ;; esac
if [ "$WALL" -le 10 ]; then ok "T2 bounded wall time (${WALL}s <= 10s)"; else bad "T2 wall ${WALL}s, the timeout did not bound the run"; fi
v="$(jq_py 'import json,sys;print(json.loads(open(sys.argv[1]).readline())["verdict"])' 2>&1)"
expect_eq "T2 stored verdict" "$v" "TIMEOUT"

# T2b: a TERM-ignoring gate is killed after the grace period and is still TIMEOUT (rc 137 + elapsed budget)
mk termproof.sh 'trap "" TERM; sleep 20; exit 0'
reg "$tmpd/r-term.tsv" "ZZ-TERM:$tmpd/termproof.sh"
rm -f -- "${STORE:?}"
run "$tmpd/r-term.tsv" --timeout 1 --timing-store "$STORE"
expect_eq "T2b TERM-ignoring gate -> exit 1" "$RC" "1"
case "$OUT" in *'ZZ-TERM|TIMEOUT|'*) ok "T2b killed gate reads TIMEOUT, not FAIL" ;; *) bad "T2b wrong verdict: $(printf '%s' "$OUT" | grep 'ZZ-TERM' | head -1)" ;; esac
if [ "$WALL" -le 12 ]; then ok "T2b bounded (${WALL}s <= 12s)"; else bad "T2b wall ${WALL}s"; fi

# ── T3 ────────────────────────────────────────────────────────────────────
rm -f -- "${STORE:?}"
run "$tmpd/r-pipe.tsv" --timeout 30 --timing-store "$STORE"
expect_eq "T3 pipe-holding grandchild: sweep exit 0 (the gate passed)" "$RC" "0"
if [ "$WALL" -le 4 ]; then ok "T3 did not wait for the grandchild (${WALL}s <= 4s)"; else bad "T3 sweep stalled ${WALL}s on the inherited capture fd (I7 class)"; fi

# ── T4 ────────────────────────────────────────────────────────────────────
: > "$tmpd/afile"
run "$tmpd/r1.tsv" --timing-store "$tmpd/afile/sub/store.jsonl"
expect_eq "T4 unwritable store -> BLIND exit 2" "$RC" "2"
case "$OUT" in *'SWEEP-RESULT|PASS'*) bad "T4 reported PASS with a dead store" ;; *) ok "T4 no PASS result with a dead store" ;; esac
run "$tmpd/r1.tsv" --timing-store off
expect_eq "T4 explicit off: sweep proceeds (FAIL from ZZ-FAILING)" "$RC" "1"

# T4b: the store vanishes AFTER the probe (a gate replaces its directory with a file) -> the lost record is BLIND
mk sabotage.sh 'rm -rf -- "${SABDIR:?}"; : > "$SABDIR"; printf "PASS sabotage\n"; exit 0'
reg "$tmpd/r-sab.tsv" "ZZ-SAB:$tmpd/sabotage.sh"
mkdir -p "$tmpd/sab"
SABDIR="$tmpd/sab" run "$tmpd/r-sab.tsv" --timing-store "$tmpd/sab/s.jsonl"
expect_eq "T4b mid-run store loss -> BLIND exit 2, not PASS" "$RC" "2"
case "$OUT" in *'store_fail=1'*) ok "T4b store_fail=1 reported" ;; *) bad "T4b store_fail not reported: $(printf '%s' "$OUT" | grep SWEEP-RESULT)" ;; esac

# ── T5 ────────────────────────────────────────────────────────────────────
rm -f -- "${STORE:?}"
run "$tmpd/r1.tsv" --timing-store "$STORE"
run "$tmpd/r-hang.tsv" --timeout 1 --timing-store "$STORE"
rep="$(bash "$REPORT" --store "$STORE" --top 2 2>&1)"; rrc=$?
expect_eq "T5 report exit on a populated store" "$rrc" "0"
case "$rep" in *ZZ-HANG*) ok "T5 slowest list names the hanging gate" ;; *) bad "T5 slowest list misses ZZ-HANG: $rep" ;; esac
case "$rep" in *TIMEOUT*) ok "T5 report shows the TIMEOUT count" ;; *) bad "T5 report hides TIMEOUT" ;; esac
case "$rep" in *untiered*) ok "T5 per-tier totals present" ;; *) bad "T5 no per-tier totals: $rep" ;; esac
first="$(printf '%s\n' "$rep" | awk '/^SLOWEST\|/{print $0; exit}' | cut -d'|' -f3)"
expect_eq "T5 the slowest entry is first" "$first" "ZZ-HANG"
bash "$REPORT" --store "$tmpd/none.jsonl" >/dev/null 2>&1; expect_eq "T5 absent store -> exit 2 (not an empty success)" "$?" "2"
: > "$tmpd/empty.jsonl"; bash "$REPORT" --store "$tmpd/empty.jsonl" >/dev/null 2>&1; expect_eq "T5 empty store -> exit 2" "$?" "2"

printf '\nRESULT tests=%d failures=%d\n' "$total" "$fail"
[ "$fail" -eq 0 ] || exit 1
exit 0
